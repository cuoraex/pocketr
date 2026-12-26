/// Helper impor penjualan TikTok Shop.
///
/// Berkas ekspor TikTok tidak bisa dibaca andal oleh package `excel`:
/// berkas pesanan menulis tiap sel dalam elemen `<row>`-nya sendiri dan banyak
/// sel kosong bertipe `str` tanpa nilai, sehingga pembacaan gagal dengan
/// "Bad state: No element". Karena itu TikTok memakai pembaca xlsx sendiri
/// (`decodeTiktokWorkbookRows`) yang toleran terhadap struktur tersebut.
library;

import 'dart:convert';

import 'package:archive/archive.dart' as archive;
import 'package:flutter/foundation.dart';

/// Membaca semua lembar kerja xlsx menjadi daftar lembar -> baris -> sel.
/// Nomor baris dipertahankan (indeks 0 = baris 1), sel kosong menjadi ''.
Future<List<List<List<String>>>> decodeTiktokWorkbookRows(Uint8List bytes) =>
    compute(_decodeTiktokWorkbookRows, bytes);

/// Header (sudah dinormalisasi: huruf kecil, hanya a-z dan 0-9) yang harus ada
/// pada lembar daftar pesanan selesai (sheet OrderSKUList).
const tiktokOrderRequiredHeaders = <String>[
  'orderid',
  'orderstatus',
  'quantity',
  'skusubtotalafterdiscount',
];

/// Header yang harus ada pada lembar "Detail pesanan" di laporan penghasilan.
const tiktokIncomeRequiredHeaders = <String>[
  'idpesananpenyesuaian',
  'jenistransaksi',
  'waktupembayaranpesanan',
  'jumlahpenyelesaianpembayaran',
];

/// Status pesanan yang dihitung sebagai penjualan. [normalizedStatus] harus
/// sudah dinormalisasi (huruf kecil, hanya a-z dan 0-9).
bool isTiktokOrderCompleted(String normalizedStatus) =>
    normalizedStatus == 'selesai' || normalizedStatus == 'completed';

/// Mengubah tanggal laporan TikTok (mis. `2026/11/27`) menjadi `2026-11-27`.
/// Format `27/11/2026` juga diterima. Mengembalikan null jika tidak valid.
String? parseTiktokReportDate(String value) {
  final dateInput = value.trim().split(RegExp(r'[ T]')).first;
  final yearFirst = RegExp(
    r'^(\d{4})[/.-](\d{1,2})[/.-](\d{1,2})$',
  ).firstMatch(dateInput);
  final dayFirst = RegExp(
    r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$',
  ).firstMatch(dateInput);
  int? year;
  int? month;
  int? day;
  if (yearFirst != null) {
    year = int.tryParse(yearFirst[1] ?? '');
    month = int.tryParse(yearFirst[2] ?? '');
    day = int.tryParse(yearFirst[3] ?? '');
  } else if (dayFirst != null) {
    day = int.tryParse(dayFirst[1] ?? '');
    month = int.tryParse(dayFirst[2] ?? '');
    year = int.tryParse(dayFirst[3] ?? '');
  }
  if (year == null || month == null || day == null) return null;
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    return null;
  }
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

List<List<List<String>>> _decodeTiktokWorkbookRows(Uint8List bytes) {
  final zip = archive.ZipDecoder().decodeBytes(bytes);
  final workbook = _readZipText(zip, 'xl/workbook.xml');
  final relationships = _readZipText(zip, 'xl/_rels/workbook.xml.rels');
  if (workbook == null || relationships == null) {
    throw const FormatException(
      'Berkas Excel tidak memiliki struktur buku kerja.',
    );
  }

  final targets = <String, String>{};
  for (final match in RegExp(
    r'<Relationship\b([^>]*?)/?>',
  ).allMatches(relationships)) {
    final attributes = match[1] ?? '';
    final id = _xmlAttribute(attributes, 'Id');
    final target = _xmlAttribute(attributes, 'Target');
    if (id != null && target != null) targets[id] = target;
  }

  final sharedStrings = <String>[];
  final sharedXml = _readZipText(zip, 'xl/sharedStrings.xml');
  if (sharedXml != null) {
    for (final match in RegExp(
      r'<si\b[^>]*?(?:/>|>(.*?)</si>)',
      dotAll: true,
    ).allMatches(sharedXml)) {
      final block = match[1];
      sharedStrings.add(block == null ? '' : _xmlText(block));
    }
  }

  final sheets = <List<List<String>>>[];
  for (final match in RegExp(r'<sheet\b([^>]*?)/?>').allMatches(workbook)) {
    final target = targets[_xmlAttribute(match[1] ?? '', 'r:id') ?? ''];
    if (target == null) continue;
    final path = target.startsWith('/')
        ? target.substring(1)
        : target.startsWith('xl/')
        ? target
        : 'xl/$target';
    final sheetXml = _readZipText(zip, path);
    if (sheetXml == null) continue;
    sheets.add(_parseSheetRows(sheetXml, sharedStrings));
  }
  if (sheets.isEmpty) {
    throw const FormatException(
      'Berkas Excel tidak memiliki lembar kerja yang bisa dibaca.',
    );
  }
  return sheets;
}

List<List<String>> _parseSheetRows(String xml, List<String> sharedStrings) {
  final cellPattern = RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true);
  final refPattern = RegExp(r"""(?:^|\s)r\s*=\s*["']([A-Za-z]+)(\d+)["']""");
  final valuePattern = RegExp(r'<v\b[^>]*>(.*?)</v>', dotAll: true);
  final data = <int, Map<int, String>>{};
  var maxRow = 0;
  var maxColumn = 0;
  for (final cell in cellPattern.allMatches(xml)) {
    final attributes = cell[1] ?? '';
    final body = cell[2] ?? '';
    final ref = refPattern.firstMatch(attributes);
    if (ref == null) continue;
    final rawValue = valuePattern.firstMatch(body)?.group(1);
    final String value;
    switch (_xmlAttribute(attributes, 't')) {
      case 's':
        final index = int.tryParse((rawValue ?? '').trim());
        value = index != null && index >= 0 && index < sharedStrings.length
            ? sharedStrings[index]
            : '';
      case 'inlineStr':
        value = _xmlText(body);
      case 'b':
        value = rawValue == null
            ? ''
            : rawValue.trim() == '1'
            ? 'TRUE'
            : 'FALSE';
      default:
        value = _xmlUnescape(rawValue ?? '');
    }
    final text = value.trim();
    if (text.isEmpty) continue;
    final row = int.tryParse(ref[2] ?? '');
    if (row == null || row < 1) continue;
    final column = _columnIndex(ref[1] ?? '');
    (data[row] ??= <int, String>{})[column] = text;
    if (row > maxRow) maxRow = row;
    if (column + 1 > maxColumn) maxColumn = column + 1;
  }
  return List<List<String>>.generate(maxRow, (rowIndex) {
    final cells = data[rowIndex + 1];
    return List<String>.generate(maxColumn, (column) => cells?[column] ?? '');
  });
}

String? _readZipText(archive.Archive zip, String name) {
  final file = zip.findFile(name);
  if (file == null) return null;
  final content = file.content;
  if (content is! List<int>) return null;
  return utf8.decode(content, allowMalformed: true);
}

String? _xmlAttribute(String attributes, String name) => RegExp(
  r'(?:^|\s)' + RegExp.escape(name) + r"""\s*=\s*["']([^"']*)["']""",
).firstMatch(attributes)?.group(1);

int _columnIndex(String letters) {
  var index = 0;
  for (final unit in letters.toUpperCase().codeUnits) {
    index = index * 26 + (unit - 64);
  }
  return index - 1;
}

/// Gabungan semua teks `<t>` dalam [block] (mendukung rich text), tanpa
/// anotasi fonetik `<rPh>`.
String _xmlText(String block) {
  final cleaned = block.replaceAll(
    RegExp(r'<rPh\b.*?</rPh>', dotAll: true),
    '',
  );
  final buffer = StringBuffer();
  for (final match in RegExp(
    r'<t\b[^>]*>(.*?)</t>',
    dotAll: true,
  ).allMatches(cleaned)) {
    buffer.write(_xmlUnescape(match[1] ?? ''));
  }
  return buffer.toString();
}

String _xmlUnescape(String value) {
  if (!value.contains('&')) return value;
  String codePoint(Match match, int? code) =>
      code == null || code < 0 || code > 0x10FFFF
      ? match[0] ?? ''
      : String.fromCharCode(code);
  return value
      .replaceAllMapped(
        RegExp(r'&#x([0-9a-fA-F]+);'),
        (match) => codePoint(match, int.tryParse(match[1] ?? '', radix: 16)),
      )
      .replaceAllMapped(
        RegExp(r'&#(\d+);'),
        (match) => codePoint(match, int.tryParse(match[1] ?? '')),
      )
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
}
