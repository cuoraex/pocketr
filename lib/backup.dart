import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'data.dart';
import 'finance_database.dart';
import 'local_file_archive.dart';

String ensureBackupFileExtension(String path) {
  final extension = p.extension(path).toLowerCase();
  if (extension == '.pcktr' || extension == '.db') return path;
  final withoutJsonExtension = extension == '.json'
      ? path.substring(0, path.length - p.extension(path).length)
      : path;
  return '$withoutJsonExtension.pcktr';
}

/// [notesJson] = isi catatan (sticky notes) dalam bentuk JSON, supaya catatan
/// ikut tersimpan di dalam berkas cadangan.
Uint8List createBackupBytes(
  FinanceData data, {
  String? notesJson,
  bool includeImages = false,
}) => FinanceSqliteStore.createBackupBytes(
  data,
  includeFiles: false,
  includeImages: includeImages,
  notesJson: notesJson,
);

String backupFileNameFromPath(String path) {
  final name = p.basename(path);
  final providerSeparator = name.indexOf(':');
  return providerSeparator < 0 ? name : name.substring(providerSeparator + 1);
}

Uint8List createFullBackupBytes(
  FinanceData data,
  Iterable<ArchivedFile> files, {
  String? notesJson,
}) => FinanceSqliteStore.createBackupBytes(
  data,
  files: files.toList(growable: false),
  includeFiles: true,
  notesJson: notesJson,
);

Future<Uint8List> createFullBackupBytesInBackground(
  FinanceData data, {
  String? notesJson,
}) async {
  final archiveDatabasePath = await LocalFileArchive.instance
      .backupDatabasePath();
  final files = archiveDatabasePath == null
      ? await LocalFileArchive.instance.listFiles(includeRestoredBackups: false)
      : null;
  return compute(
    _createFullBackupBytesInBackground,
    _FullBackupRequest(
      data: data,
      notesJson: notesJson,
      archiveDatabasePath: archiveDatabasePath,
      files: files,
    ),
  );
}

class _FullBackupRequest {
  const _FullBackupRequest({
    required this.data,
    required this.notesJson,
    required this.archiveDatabasePath,
    required this.files,
  });

  final FinanceData data;
  final String? notesJson;
  final String? archiveDatabasePath;
  final List<ArchivedFile>? files;
}

Uint8List _createFullBackupBytesInBackground(_FullBackupRequest request) {
  final files = request.archiveDatabasePath == null
      ? request.files!
      : _readBackupFiles(request.archiveDatabasePath!);
  return createFullBackupBytes(
    request.data,
    files,
    notesJson: request.notesJson,
  );
}

List<ArchivedFile> _readBackupFiles(String databasePath) {
  final database = sqlite3.open(databasePath, mode: OpenMode.readOnly);
  try {
    final rows = database.select('''
      SELECT name, extension, content_type, source, imported_at, size_bytes, bytes
      FROM imported_files
      WHERE source NOT IN ('backup_restore', 'restored_backup')
      ORDER BY id
      ''');
    return [
      for (final row in rows)
        ArchivedFile(
          name: row['name'] as String,
          extension: row['extension'] as String,
          contentType: row['content_type'] as String,
          source: row['source'] as String,
          importedAt: row['imported_at'] as String,
          sizeBytes: row['size_bytes'] as int,
          bytes: Uint8List.fromList(row['bytes'] as List<int>),
        ),
    ];
  } finally {
    database.close();
  }
}

Future<File> writeOverwriteBackup(String targetPath, Uint8List bytes) async {
  final directory = Directory(p.dirname(targetPath));
  if (!await directory.exists()) {
    throw FileSystemException('Folder backup tidak ditemukan.', directory.path);
  }
  // Write to a temp file first so a failed write never corrupts the last good
  // auto-save.
  final temp = File('$targetPath.tmp');
  await temp.writeAsBytes(bytes, flush: true);
  final target = File(targetPath);
  try {
    return await temp.rename(targetPath);
  } on FileSystemException {
    if (await target.exists()) await target.delete();
    return temp.rename(targetPath);
  }
}

Future<File> writeTimestampedBackup(
  String selectedPath,
  Uint8List bytes, {
  required String prefix,
  DateTime? now,
}) async {
  final directory = Directory(p.dirname(selectedPath));
  if (!await directory.exists()) {
    throw FileSystemException('Folder backup tidak ditemukan.', directory.path);
  }
  final date = now ?? DateTime.now();
  final timestamp =
      '${date.year.toString().padLeft(4, '0')}'
      '${date.month.toString().padLeft(2, '0')}'
      '${date.day.toString().padLeft(2, '0')}-'
      '${date.hour.toString().padLeft(2, '0')}'
      '${date.minute.toString().padLeft(2, '0')}'
      '${date.second.toString().padLeft(2, '0')}-'
      '${date.millisecond.toString().padLeft(3, '0')}';
  var suffix = 0;
  var backup = File('');
  do {
    backup = File(
      p.join(
        directory.path,
        '$prefix$timestamp-${suffix.toString().padLeft(4, '0')}.pcktr',
      ),
    );
    suffix++;
  } while (await backup.exists());
  await backup.writeAsBytes(bytes, flush: true);

  final versionPattern = RegExp(
    '^${RegExp.escape(prefix)}\\d{8}-\\d{6}-\\d{3}-\\d{4}\\.pcktr\$',
  );
  final versions = <File>[];
  await for (final entry in directory.list(followLinks: false)) {
    if (entry is File && versionPattern.hasMatch(p.basename(entry.path))) {
      versions.add(entry);
    }
  }
  versions.sort(
    (first, second) =>
        p.basename(second.path).compareTo(p.basename(first.path)),
  );
  for (final oldVersion in versions.skip(7)) {
    await oldVersion.delete();
  }
  return backup;
}
