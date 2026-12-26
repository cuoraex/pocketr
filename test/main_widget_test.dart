import 'dart:convert';
import 'dart:io';

import 'package:excel/excel.dart' as xlsx;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pocketr/app_localization.dart';
import 'package:pocketr/data.dart';
import 'package:pocketr/finance_database.dart';
import 'package:pocketr/local_file_archive.dart';
import 'package:pocketr/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';

const _windowManagerChannel = MethodChannel('window_manager');
const _windowStateChannel = MethodChannel('pocketr/window_state');

Uint8List _workbookBytes(List<String> headers) {
  final workbook = xlsx.Excel.createExcel();
  workbook.tables.values.first.appendRow(
    headers.map(xlsx.TextCellValue.new).toList(),
  );
  return Uint8List.fromList(workbook.encode()!);
}

Future<void> _pumpUi(WidgetTester tester) async {
  for (var frame = 0; frame < 12; frame++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 250));
  }
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory databaseDirectory;

  setUp(() async {
    databaseDirectory = await Directory.systemTemp.createTemp(
      'pocketr-widget-database-',
    );
    FinanceSqliteStore.instance = FinanceSqliteStore.withDirectory(
      databaseDirectory,
    );
    LocalFileArchive.instance = LocalFileArchive.inMemory();
    SharedPreferences.setMockInitialValues({});
    appLanguageCode.value = 'id';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_windowManagerChannel, (call) async {
          if (call.method == 'isMaximized') return false;
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_windowStateChannel, (call) async {
          if (call.method == 'dismissDialogOnOutsideClick') return true;
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_windowManagerChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_windowStateChannel, null);
    appLanguageCode.value = 'id';
  });

  tearDown(() async {
    await FinanceSqliteStore.instance.close();
    await databaseDirectory.delete(recursive: true);
    await LocalFileArchive.instance.close();
    FinanceSqliteStore.instance = FinanceSqliteStore();
    LocalFileArchive.instance = LocalFileArchive();
  });

  test('logo and About images are available in the asset bundle', () async {
    final assets = [
      'AssetManifest.bin',
      'assets/images/pocketr_logo.png',
      'assets/images/pocketr_app_icon.png',
      'assets/images/pocketr_default.png',
      'assets/images/pocketr_about_banner.png',
      'assets/images/cuoraex_profile.jpg',
      'assets/images/github-logo.png',
      'assets/images/instagram_logo.png',
      'assets/images/threads_logo.png',
    ];

    for (final asset in assets) {
      final data = await rootBundle.load(asset);
      expect(data.lengthInBytes, greaterThan(0), reason: asset);
    }
  });

  Future<void> pumpFinanceHome(
    WidgetTester tester, {
    bool includeAppNotificationLayer = false,
    bool startWithBlankSession = false,
  }) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      includeAppNotificationLayer
          ? PocketRApp(startWithBlankSession: startWithBlankSession)
          : MaterialApp(
              home: FinanceHome(startWithBlankSession: startWithBlankSession),
            ),
    );
    await _pumpUi(tester);
  }

  testWidgets('startup loading screen is limited to mobile platforms', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: FinanceHome()));

    final isMobile = Platform.isAndroid || Platform.isIOS;
    expect(
      find.byKey(const ValueKey('app-startup-loading')),
      isMobile ? findsOneWidget : findsNothing,
    );
    if (isMobile) {
      expect(find.text('PocketR'), findsOneWidget);
      expect(find.text('Menyiapkan data usaha...'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Image && widget.image is AssetImage,
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 1499));
      expect(find.byKey(const ValueKey('app-startup-loading')), findsOneWidget);
    }
    await _pumpUi(tester);
    expect(find.byKey(const ValueKey('app-startup-loading')), findsNothing);
  });

  testWidgets('blank startup leaves previously saved local data untouched', (
    tester,
  ) async {
    await FinanceSqliteStore.instance.save(
      FinanceData(
        products: [Product(id: 'saved-product', name: 'Saved item')],
      ),
    );

    await pumpFinanceHome(tester, startWithBlankSession: true);

    expect(find.text('Saved item'), findsNothing);
    expect(
      (await FinanceSqliteStore.instance.load())?.products.single.name,
      'Saved item',
    );
  });

  testWidgets('default startup restores previously saved local data', (
    tester,
  ) async {
    await FinanceSqliteStore.instance.save(
      FinanceData(
        products: [Product(id: 'saved-product', name: 'Saved item')],
      ),
    );

    await pumpFinanceHome(tester);

    expect(find.text('Saved item'), findsOneWidget);
  });

  testWidgets('open file menu lists and opens a recent file', (tester) async {
    final recentFile = File(p.join(databaseDirectory.path, 'recent.pcktr'));
    await recentFile.writeAsString(
      FinanceData(
        products: [Product(id: 'recent-product', name: 'Recent item')],
      ).toBackup(),
    );
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList('pocketr_recent_backup_paths_v1', [
      recentFile.path,
    ]);
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Buka berkas').last);
    await _pumpUi(tester);
    expect(find.text('recent.pcktr'), findsOneWidget);

    await tester.tap(find.text('recent.pcktr'));
    await _pumpUi(tester);

    expect(
      (await FinanceSqliteStore.instance.load())?.products.single.name,
      'Recent item',
    );
  });

  testWidgets('missing recent file shows an error instead of crashing', (
    tester,
  ) async {
    final missingPath = p.join(databaseDirectory.path, 'missing.pcktr');
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList('pocketr_recent_backup_paths_v1', [
      missingPath,
    ]);
    await pumpFinanceHome(tester, includeAppNotificationLayer: true);

    await tester.tap(find.text('Buka berkas').last);
    await _pumpUi(tester);
    await tester.tap(find.text('missing.pcktr'));
    await _pumpUi(tester);

    expect(
      find.textContaining('Berkas tidak ditemukan di lokasi terakhir'),
      findsOneWidget,
    );
    expect(await FinanceSqliteStore.instance.load(), isNull);
  });

  testWidgets('desktop navigation opens each primary section', (tester) async {
    await pumpFinanceHome(tester);
    expect(tester.takeException(), isNull, reason: 'initial summary layout');
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is MemoryImage,
      ),
      findsOneWidget,
    );

    expect(find.text('Ringkasan\nBulanan'), findsOneWidget);

    await tester.tap(find.text('Penjualan').first);
    await _pumpUi(tester);
    expect(tester.takeException(), isNull, reason: 'sales page layout');
    expect(find.text('Impor Penjualan'), findsOneWidget);

    await tester.tap(find.text('Pengeluaran').first);
    await _pumpUi(tester);
    expect(tester.takeException(), isNull, reason: 'expenses page layout');
    expect(find.text('Pengeluaran').last, findsOneWidget);

    await tester.tap(find.text('Produk dan HPP').first);
    await _pumpUi(tester);
    expect(tester.takeException(), isNull, reason: 'products page layout');
    expect(find.text('Produk\ndan HPP').last, findsOneWidget);

    await tester.tap(find.text('Ringkasan').first);
    await _pumpUi(tester);
    expect(tester.takeException(), isNull, reason: 'return to summary layout');
    expect(find.text('Ringkasan\nBulanan'), findsOneWidget);
  });

  testWidgets('sidebar utility item highlights when hovered', (tester) async {
    await pumpFinanceHome(tester);

    final item = find.byKey(const ValueKey('sidebar-utility-Simpan berkas'));
    final highlight = find.byKey(const ValueKey('sidebar-utility-highlight'));
    final highlightPosition = find.byKey(
      const ValueKey('sidebar-utility-highlight-position'),
    );
    expect(item, findsOneWidget);
    expect(tester.widget<AnimatedOpacity>(highlight).opacity, 0);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(item));
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.widget<AnimatedOpacity>(highlight).opacity, 1);
    expect(tester.widget<AnimatedPositioned>(highlightPosition).top, 40);
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.widget<AnimatedOpacity>(highlight).opacity, 1);

    await mouse.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.widget<AnimatedOpacity>(highlight).opacity, 0);
    expect(tester.widget<AnimatedPositioned>(highlightPosition).top, 40);
    await mouse.removePointer();
  });

  testWidgets('month picker header buttons animate on hover', (tester) async {
    await pumpFinanceHome(tester);

    final currentMonth =
        '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}';
    await tester.tap(find.text(monthLabel(currentMonth)).first);
    await _pumpUi(tester);

    final nextYear = find.byKey(const ValueKey('month-year-next-surface'));
    final close = find.byKey(const ValueKey('month-picker-close-surface'));
    expect(nextYear, findsOneWidget);
    expect(close, findsOneWidget);
    final nextYearStyle = tester.widget<IconButton>(nextYear).style!;
    final baseColor = nextYearStyle.backgroundColor!.resolve({});

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(nextYear));
    await tester.pump(const Duration(milliseconds: 220));

    final hoveredColor = tester
        .widget<IconButton>(nextYear)
        .style!
        .backgroundColor!
        .resolve({WidgetState.hovered});
    expect(hoveredColor, isNot(baseColor));
    expect(
      tester
          .widget<AnimatedSlide>(
            find.descendant(of: nextYear, matching: find.byType(AnimatedSlide)),
          )
          .offset,
      const Offset(.08, 0),
    );

    await mouse.moveTo(tester.getCenter(close));
    await tester.pump(const Duration(milliseconds: 220));
    final closeScale = find.ancestor(
      of: close,
      matching: find.byType(AnimatedScale),
    );
    expect(
      tester.widget<AnimatedScale>(closeScale.first).scale,
      greaterThan(1),
    );
    expect(
      tester
          .widget<AnimatedRotation>(
            find.descendant(of: close, matching: find.byType(AnimatedRotation)),
          )
          .turns,
      .025,
    );

    await tester.tap(find.byKey(const ValueKey('month-picker-close')));
    await _pumpUi(tester);
    expect(find.byKey(const ValueKey('month-picker-close')), findsNothing);
    await mouse.removePointer();
  });

  testWidgets('month choices highlight with an outline on hover', (
    tester,
  ) async {
    await pumpFinanceHome(tester);

    final year = DateTime.now().year;
    final month = DateTime.now().month == 1 ? 2 : 1;
    final currentMonth =
        '$year-${DateTime.now().month.toString().padLeft(2, '0')}';
    await tester.tap(find.text(monthLabel(currentMonth)).first);
    await _pumpUi(tester);

    final pill = find.byKey(ValueKey('month-choice-$year-$month'));
    expect(pill, findsOneWidget);
    final surface = find.descendant(
      of: pill,
      matching: find.byType(AnimatedContainer),
    );
    final baseDecoration =
        tester.widget<AnimatedContainer>(surface.first).decoration
            as BoxDecoration;
    final baseColor = baseDecoration.color;
    final baseBorderColor = baseDecoration.border!.top.color;

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(pill));
    await tester.pump(const Duration(milliseconds: 220));
    final hoveredDecoration =
        tester.widget<AnimatedContainer>(surface.first).decoration
            as BoxDecoration;
    expect(hoveredDecoration.color, baseColor);
    expect(hoveredDecoration.border!.top.color, isNot(baseBorderColor));
    expect(
      find.descendant(of: pill, matching: find.byType(AnimatedScale)),
      findsNothing,
    );
    expect(hoveredDecoration.boxShadow, isNull);
    await mouse.removePointer();

    await tester.tap(find.byKey(const ValueKey('month-picker-close')));
    await _pumpUi(tester);
  });

  testWidgets('selected current month keeps its filled highlight', (
    tester,
  ) async {
    await pumpFinanceHome(tester);

    final today = DateTime.now();
    final currentMonth =
        '${today.year}-${today.month.toString().padLeft(2, '0')}';
    await tester.tap(find.text(monthLabel(currentMonth)).first);
    await _pumpUi(tester);

    final currentPill = find.byKey(
      ValueKey('month-choice-${today.year}-${today.month}'),
    );
    final currentDecoration =
        tester
                .widget<AnimatedContainer>(
                  find.descendant(
                    of: currentPill,
                    matching: find.byType(AnimatedContainer),
                  ),
                )
                .decoration
            as BoxDecoration;
    expect(currentDecoration.color, const Color(0xff2f7de1));
    expect(currentDecoration.border!.top.width, 2);
    expect(currentDecoration.border!.top.color, const Color(0xff2f7de1));
    expect(
      find.descendant(
        of: currentPill,
        matching: find.byKey(const ValueKey('current-month-dot')),
      ),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('month-picker-close')));
    await _pumpUi(tester);
  });

  testWidgets('selected month is highlighted only in its selected year', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'pocketr_selected_month_v1': '2027-12',
    });
    await pumpFinanceHome(tester);

    await tester.tap(find.text(monthLabel('2027-12')).first);
    await _pumpUi(tester);

    Color monthFill(int year) {
      final pill = find.byKey(ValueKey('month-choice-$year-12'));
      return (tester
                  .widget<AnimatedContainer>(
                    find.descendant(
                      of: pill,
                      matching: find.byType(AnimatedContainer),
                    ),
                  )
                  .decoration
              as BoxDecoration)
          .color!;
    }

    expect(monthFill(2027), const Color(0xff2f7de1));
    await tester.tap(find.byKey(const ValueKey('month-year-previous')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey<int>(2027)), findsNothing);
    expect(monthFill(2026), isNot(const Color(0xff2f7de1)));

    await tester.tap(find.byKey(const ValueKey('month-year-next')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey<int>(2026)), findsNothing);
    expect(monthFill(2027), const Color(0xff2f7de1));

    await tester.tap(find.byKey(const ValueKey('month-picker-close')));
    await _pumpUi(tester);
  });

  testWidgets('month picker grid slides with year changes', (tester) async {
    await pumpFinanceHome(tester);

    final year = DateTime.now().year;
    final currentMonth =
        '$year-${DateTime.now().month.toString().padLeft(2, '0')}';
    await tester.tap(find.text(monthLabel(currentMonth)).first);
    await _pumpUi(tester);

    double gridOffsetX(int gridYear) {
      final grid = find.byKey(ValueKey<int>(gridYear));
      final transition = find.ancestor(
        of: grid,
        matching: find.byType(SlideTransition),
      );
      return tester.widget<SlideTransition>(transition.first).position.value.dx;
    }

    await tester.tap(find.byKey(const ValueKey('month-year-next')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(gridOffsetX(year + 1), greaterThan(0));
    expect(find.byKey(ValueKey<int>(year)), findsNothing);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('month-year-previous')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(gridOffsetX(year), lessThan(0));
    expect(find.byKey(ValueKey<int>(year + 1)), findsNothing);

    await tester.tap(find.byKey(const ValueKey('month-picker-close')));
    await _pumpUi(tester);
  });

  testWidgets('monthly summary KPI cards share one size', (tester) async {
    await pumpFinanceHome(tester);

    Size cardSize(String title) {
      final surface = find.ancestor(
        of: find.text(title).first,
        matching: find.byWidgetPredicate(
          (widget) => widget.runtimeType.toString() == '_FrostedSurface',
        ),
      );
      expect(surface, findsOneWidget);
      return tester.getSize(surface);
    }

    final omzetSize = cardSize('Omzet (uang diterima)');
    for (final title in ['Laba bersih', 'Total HPP', 'Total pengeluaran']) {
      expect(cardSize(title), omzetSize, reason: '$title should match Omzet');
    }
  });

  testWidgets('calculator groups thousands and uses comma decimals', (
    tester,
  ) async {
    await pumpFinanceHome(tester);
    await tester.tap(find.text('Kalkulator').first);
    await _pumpUi(tester);

    Future<void> tapCalculatorKey(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pump();
    }

    await tapCalculatorKey('5');
    for (var index = 0; index < 4; index++) {
      await tapCalculatorKey('0');
    }
    expect(find.text('50.000'), findsWidgets);

    await tapCalculatorKey(',');
    await tapCalculatorKey('5');
    expect(find.text('50.000,5'), findsWidgets);

    await tapCalculatorKey('=');
    expect(find.text('50.000,5'), findsOneWidget);

    await tapCalculatorKey('+');
    await tapCalculatorKey('1');
    await tapCalculatorKey('=');
    expect(find.text('50.001,5'), findsOneWidget);

    await tapCalculatorKey('AC');
    await tapCalculatorKey(',');
    await tapCalculatorKey('5');
    expect(find.text('0,5'), findsWidgets);
  });

  testWidgets('annual summary displays totals for the selected year', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final data = FinanceData(
      sales: [
        Sale(
          date: '2026-01-10',
          platform: 'shopee',
          productId: '',
          productName: 'Bag',
          received: 1000,
          hpp: 100,
        ),
        Sale(
          date: '2026-02-10',
          platform: 'shopee',
          productId: '',
          productName: 'Hat',
          received: 2000,
          hpp: 200,
        ),
      ],
      expenses: [
        Expense(
          month: '2026-01',
          category: 'operasional',
          name: 'Packing',
          amount: 100,
        ),
      ],
    );
    await preferences.setString('pocketr_v1', data.toBackup());
    await preferences.setString('pocketr_selected_month_v1', '2026-02');
    await pumpFinanceHome(tester);

    expect(preferences.getString('pocketr_v1'), isNull);
    expect((await FinanceSqliteStore.instance.load())?.sales, hasLength(2));
    final legacyArchive = File(
      p.join(
        (await FinanceSqliteStore.instance.supportDirectory()).path,
        'legacy_backup',
        'pocketr_v1.json',
      ),
    );
    expect(legacyArchive.readAsStringSync(), data.toBackup());
    final annualNet = data.summary('2026-01').net + data.summary('2026-02').net;
    expect(find.text('Laba tahunan · 2026'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annual-total-row')),
        matching: find.text('Total'),
      ),
      findsOneWidget,
    );
    expect(find.text(formatMoney(annualNet)), findsOneWidget);
  });

  testWidgets('sales import offers the manual Excel template flow', (
    tester,
  ) async {
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Penjualan').first);
    await _pumpUi(tester);
    await tester.tap(find.text('Impor Penjualan').last);
    await _pumpUi(tester);

    expect(find.text('Template input manual'), findsOneWidget);
    expect(find.text('Impor Excel'), findsOneWidget);
    expect(find.text('Unduh template'), findsOneWidget);
  });

  testWidgets('Shopee import starts after selecting two files', (tester) async {
    final orderWorkbook = _workbookBytes([
      'No. Pesanan',
      'Status Pesanan',
      'Jumlah',
      'Subtotal Pesanan',
    ]);
    final balanceWorkbook = _workbookBytes([
      'Tipe Transaksi',
      'No. Pesanan',
      'Jenis Transaksi',
      'Jumlah',
      'Status',
    ]);
    FilePicker.platform = _FixedFilePicker.withFiles([
      PlatformFile(
        name: 'orders.xlsx',
        size: orderWorkbook.length,
        bytes: orderWorkbook,
      ),
      PlatformFile(
        name: 'balance.xlsx',
        size: balanceWorkbook.length,
        bytes: balanceWorkbook,
      ),
    ]);
    addTearDown(() => FilePicker.platform = _FixedFilePicker(null));
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Penjualan').first);
    await _pumpUi(tester);
    await tester.tap(find.text('Impor Penjualan').last);
    await _pumpUi(tester);

    expect(find.text('Batal'), findsNothing);
    expect(find.text('Impor'), findsNothing);
    await tester.tap(find.byIcon(Icons.close).last);
    await _pumpUi(tester);
    expect(find.text('Impor penjualan dari Excel'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Impor Penjualan').last);
    await _pumpUi(tester);
    await tester.tap(find.text('Pilih 2 berkas'));
    await _pumpUi(tester);

    expect(find.text('Impor penjualan dari Excel'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual Excel import creates missing products and variants', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'pocketr_v1',
      FinanceData(
        products: [Product(id: 'existing-product', name: 'Keep product')],
      ).toBackup(),
    );
    final workbook = xlsx.Excel.createExcel();
    workbook.rename(workbook.tables.keys.first, 'Penjualan');
    final sheet = workbook.tables['Penjualan']!;
    sheet.appendRow(
      const [
        'Tanggal',
        'Platform',
        'Produk',
        'Varian',
        'Qty',
        'No Pesanan',
        'Uang Diterima',
        'HPP/Pcs',
      ].map(xlsx.TextCellValue.new).toList(),
    );
    final values = [
      xlsx.TextCellValue('2026-10-15'),
      xlsx.TextCellValue('Shopee'),
      xlsx.TextCellValue('Audit bag'),
      xlsx.TextCellValue('Biru / M'),
      xlsx.IntCellValue(1),
      xlsx.TextCellValue('MANUAL-1'),
      xlsx.IntCellValue(25000),
      xlsx.TextCellValue(''),
    ];
    sheet.appendRow(values);
    sheet.appendRow([
      xlsx.TextCellValue('2026-10-15'),
      xlsx.TextCellValue('Shopee'),
      xlsx.TextCellValue('Audit pouch'),
      xlsx.TextCellValue('Merah / S'),
      xlsx.IntCellValue(1),
      xlsx.TextCellValue('MANUAL-2'),
      xlsx.IntCellValue(30000),
      xlsx.TextCellValue(''),
    ]);
    FilePicker.platform = _FixedFilePicker(
      Uint8List.fromList(workbook.encode()!),
    );
    addTearDown(() => FilePicker.platform = _FixedFilePicker(null));
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Penjualan').first);
    await _pumpUi(tester);
    await tester.tap(find.text('Impor Penjualan').last);
    await _pumpUi(tester);
    await tester.tap(find.text('Impor Excel'));
    await tester.pump();
    expect(find.text('Membaca berkas Excel...'), findsNothing);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await _pumpUi(tester);

    expect(find.text('2 baris penjualan'), findsOneWidget);
    expect(find.text('Produk baru'), findsOneWidget);
    expect(find.text('Varian baru'), findsOneWidget);
    expect(
      find.text(
        'Produk baru belum memiliki bahan/HPP. HPP penjualan awal Rp0; '
        'lengkapi HPP di katalog setelah impor.',
      ),
      findsOneWidget,
    );
    expect(
      tester.takeException(),
      isNull,
      reason: 'manual import confirmation layout',
    );
    await tester.tap(find.text('Impor').last);
    await _pumpUi(tester);
    expect(find.text('Impor penjualan dari Excel'), findsNothing);

    final savedData = (await FinanceSqliteStore.instance.load())!;
    expect(savedData.products, hasLength(3));
    expect(
      savedData.products.map((product) => product.id).toSet(),
      hasLength(3),
    );
    final importedProduct = savedData.products.singleWhere(
      (product) => product.name == 'Audit bag',
    );
    final importedPouch = savedData.products.singleWhere(
      (product) => product.name == 'Audit pouch',
    );
    expect(importedProduct.colors, ['Biru']);
    expect(importedProduct.sizes, ['M']);
    expect(importedPouch.colors, ['Merah']);
    expect(importedPouch.sizes, ['S']);
    expect(savedData.sales, hasLength(2));
    expect(
      savedData.sales
          .singleWhere((sale) => sale.productName == importedProduct.name)
          .productId,
      importedProduct.id,
    );
    expect(
      savedData.sales
          .singleWhere((sale) => sale.productName == importedPouch.name)
          .productId,
      importedPouch.id,
    );

    await tester.tap(find.text('Produk dan HPP').first);
    await _pumpUi(tester);
    expect(find.text('Audit bag'), findsNWidgets(2));
    await tester.tap(find.text('Keep product').first);
    await _pumpUi(tester);
    expect(find.text('Keep product'), findsNWidgets(2));
    await tester.tap(find.text('Audit pouch').first);
    await _pumpUi(tester);
    expect(find.text('Audit pouch'), findsNWidgets(2));
    await tester.tap(find.text('Audit bag').first);
    await _pumpUi(tester);
    expect(find.text('Audit bag'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings warns before reset and allows cancellation', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'pocketr_v1',
      FinanceData(products: [Product(name: 'Keep this product')]).toBackup(),
    );
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Pengaturan').last);
    await _pumpUi(tester);
    expect(find.text('Peringatan'), findsOneWidget);
    expect(find.text('Restore Settings'), findsOneWidget);
    expect(find.text('Backup Settings'), findsOneWidget);

    final resetButton = find.text('Atur ulang semua data');
    await tester.ensureVisible(resetButton);
    await tester.tap(resetButton);
    await _pumpUi(tester);
    expect(find.text('Hapus semua data?'), findsOneWidget);

    await tester.tap(find.text('Batal'));
    await _pumpUi(tester);
    expect(find.text('Hapus semua data?'), findsNothing);
    expect((await FinanceSqliteStore.instance.load())!.products, hasLength(1));
  });

  testWidgets('Restore Settings opens the backup file picker', (tester) async {
    final picker = _FixedFilePicker(null);
    FilePicker.platform = picker;
    addTearDown(() => FilePicker.platform = _FixedFilePicker(null));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_windowStateChannel, (call) async {
          if (call.method == 'dismissDialogOnOutsideClick') return true;
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_windowStateChannel, null),
    );
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Pengaturan').last);
    await _pumpUi(tester);
    expect(find.text('Restore Settings'), findsOneWidget);
    expect(find.text('Backup Settings'), findsOneWidget);
    final buttonsAlignment = find
        .ancestor(
          of: find.text('Backup Settings'),
          matching: find.byType(Align),
        )
        .first;
    final backupButton = find
        .ancestor(
          of: find.text('Backup Settings'),
          matching: find.byType(InkWell),
        )
        .first;
    expect(
      tester.getRect(backupButton).right,
      closeTo(tester.getRect(buttonsAlignment).right, 0.5),
    );

    await tester.tap(find.text('Restore Settings'));
    await _pumpUi(tester);

    expect(picker.pickFilesRequested, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('restores legacy JSON and archives it outside SQLite', (
    tester,
  ) async {
    final data = FinanceData(
      products: [Product(id: 'legacy-product', name: 'Legacy bag')],
      sales: [
        Sale(
          id: 'legacy-sale',
          date: '2026-10-16',
          platform: 'shopee',
          productId: 'legacy-product',
          productName: 'Legacy bag',
          received: 50000,
        ),
      ],
    );
    final backupBytes = Uint8List.fromList(utf8.encode(data.toBackup()));
    FilePicker.platform = _FixedFilePicker.withFiles([
      PlatformFile(
        name: 'legacy-backup.json',
        size: backupBytes.length,
        bytes: backupBytes,
      ),
    ]);
    addTearDown(() => FilePicker.platform = _FixedFilePicker(null));
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Pengaturan').last);
    await _pumpUi(tester);
    await tester.tap(find.text('Restore Settings'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await _pumpUi(tester);

    final restored = await FinanceSqliteStore.instance.load();
    expect(restored?.products.single.name, 'Legacy bag');
    expect(restored?.sales.single.received, 50000);
    expect(
      await tester.runAsync(() => LocalFileArchive.instance.listFiles()),
      isEmpty,
    );
    final legacyFiles = Directory(
      p.join(
        (await FinanceSqliteStore.instance.supportDirectory()).path,
        'legacy_backup',
      ),
    ).listSync();
    expect(legacyFiles, hasLength(1));
    expect(File(legacyFiles.single.path).readAsBytesSync(), backupBytes);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saves the open backup before replacing it with another file', (
    tester,
  ) async {
    final currentFile = File(p.join(databaseDirectory.path, 'current.pcktr'));
    final nextFile = File(p.join(databaseDirectory.path, 'next.pcktr'));
    final currentBytes = Uint8List.fromList(
      utf8.encode(
        FinanceData(
          products: [Product(id: 'current', name: 'Current file data')],
        ).toBackup(),
      ),
    );
    final nextBytes = Uint8List.fromList(
      utf8.encode(
        FinanceData(
          products: [Product(id: 'next', name: 'Next file data')],
        ).toBackup(),
      ),
    );
    await currentFile.writeAsBytes(currentBytes);
    await nextFile.writeAsBytes(nextBytes);
    final picker = _FixedFilePicker.withFiles([
      PlatformFile(
        name: p.basename(currentFile.path),
        path: currentFile.path,
        size: currentBytes.length,
        bytes: currentBytes,
      ),
    ]);
    FilePicker.platform = picker;
    addTearDown(() => FilePicker.platform = _FixedFilePicker(null));
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Pengaturan').last);
    await _pumpUi(tester);
    await tester.tap(find.text('Restore Settings'));
    await _pumpUi(tester);
    expect(
      (await FinanceSqliteStore.instance.load())?.products.single.name,
      'Current file data',
    );

    picker.setFiles([
      PlatformFile(
        name: p.basename(nextFile.path),
        path: nextFile.path,
        size: nextBytes.length,
        bytes: nextBytes,
      ),
    ]);
    await tester.tap(find.text('Pengaturan').last);
    await _pumpUi(tester);
    await tester.tap(find.text('Restore Settings'));
    await _pumpUi(tester);
    expect(find.text('Ganti file yang sedang dibuka?'), findsOneWidget);
    await tester.tap(find.text('Simpan & buka'));
    await _pumpUi(tester);

    final savedCurrent = await FinanceSqliteStore.readBackupBytes(
      await currentFile.readAsBytes(),
    );
    expect(savedCurrent.data.products.single.name, 'Current file data');
    expect(
      (await FinanceSqliteStore.instance.load())?.products.single.name,
      'Next file data',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('catalog material editor can save and add another item', (
    tester,
  ) async {
    await pumpFinanceHome(tester);
    await tester.tap(find.text('Produk dan HPP').first);
    await _pumpUi(tester);
    await tester.tap(find.text('Bahan baku').last);
    await _pumpUi(tester);

    await tester.tap(find.text('Tambah').first);
    await _pumpUi(tester);
    expect(find.text('Tambah bahan'), findsOneWidget);
    expect(find.text('Simpan & tambah lagi'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Kain katun');
    await tester.tap(find.text('Simpan & tambah lagi'));
    await _pumpUi(tester);

    expect(find.text('Tambah bahan'), findsOneWidget);
    expect(find.text('Kain katun'), findsNothing);
    expect(
      (await FinanceSqliteStore.instance.load())!.materials.single.name,
      'Kain katun',
    );
    await tester.tap(find.text('Batal'));
    await _pumpUi(tester);

    await tester.tap(find.text('Tambah').last);
    await _pumpUi(tester);
    expect(find.text('Tambah ongkos'), findsOneWidget);
    expect(find.text('Tambah ongkos jahit'), findsNothing);
    expect(find.text('Simpan & tambah lagi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Backup Settings opens the save dialog before preparing data', (
    tester,
  ) async {
    final picker = _FixedFilePicker(null);
    FilePicker.platform = picker;
    addTearDown(() => FilePicker.platform = _FixedFilePicker(null));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_windowStateChannel, (call) async {
          if (call.method == 'dismissDialogOnOutsideClick') return true;
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_windowStateChannel, null),
    );
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Pengaturan').last);
    await _pumpUi(tester);
    await tester.tap(find.text('Backup Settings'));
    await _pumpUi(tester);

    expect(picker.saveFileRequested, isTrue);
    expect(picker.saveFileBytes, isNull);
    expect(picker.saveFileName, endsWith('.pcktr'));
    expect(picker.saveFileAllowedExtensions, ['pcktr']);
    expect(find.text('Pengaturan').last, findsOneWidget);
    expect(find.text('Restore Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('notifications render over the settings dialog', (tester) async {
    final picker = _FixedFilePicker(null)..directoryPickerShouldThrow = true;
    FilePicker.platform = picker;
    addTearDown(() => FilePicker.platform = _FixedFilePicker(null));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_windowStateChannel, (call) async {
          if (call.method == 'dismissDialogOnOutsideClick') return true;
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_windowStateChannel, null),
    );
    await pumpFinanceHome(tester, includeAppNotificationLayer: true);

    await tester.tap(find.text('Pengaturan').last);
    await _pumpUi(tester);
    await tester.tap(find.text('Pilih folder'));
    await _pumpUi(tester);

    final notificationFinder = find.textContaining(
      'Direktori auto-save gagal dipilih',
    );
    expect(notificationFinder, findsOneWidget);
    final notificationText = tester.widget<Text>(notificationFinder);
    expect(notificationText.style?.fontSize, 13);
    expect(notificationText.style?.decoration, TextDecoration.none);
    expect(tester.getRect(notificationFinder).height, lessThan(80));
    expect(find.text('Restore Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirmed reset clears and persists finance data', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'pocketr_v1',
      FinanceData(products: [Product(name: 'Delete this product')]).toBackup(),
    );
    await preferences.setStringList('pocketr_recent_backup_paths_v1', [
      p.join(databaseDirectory.path, 'recent.pcktr'),
    ]);
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Pengaturan').last);
    await _pumpUi(tester);
    final resetButton = find.text('Atur ulang semua data');
    await tester.ensureVisible(resetButton);
    await tester.tap(resetButton);
    await _pumpUi(tester);
    await tester.tap(find.text('Hapus'));
    await _pumpUi(tester);

    expect(await FinanceSqliteStore.instance.load(), isNull);
    expect(preferences.getStringList('pocketr_recent_backup_paths_v1'), isNull);
    await tester.tap(find.text('Buka berkas').last);
    await _pumpUi(tester);
    expect(find.text('Belum ada berkas yang pernah dibuka.'), findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await _pumpUi(tester);
    await FinanceSqliteStore.instance.close();
    final database = sqlite3.open(
      p.join(databaseDirectory.path, 'pocketr.db'),
      mode: OpenMode.readOnly,
    );
    try {
      for (final table in [
        'app_settings',
        'products',
        'product_materials',
        'product_attributes',
        'stock_entries',
        'materials',
        'sales',
        'expenses',
        'owners',
        'paid',
        'shopee_product_mappings',
        'archived_files',
      ]) {
        expect(
          database
              .select('SELECT COUNT(*) AS count FROM $table')
              .single['count'],
          0,
          reason: '$table should be empty after reset',
        );
      }
    } finally {
      database.close();
    }
  });

  testWidgets('new product is saved to local storage', (tester) async {
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Produk dan HPP').first);
    await _pumpUi(tester);
    await tester.tap(find.text('Tambah produk').last);
    await _pumpUi(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Audit product');
    await tester.tap(find.text('Simpan').last);
    await _pumpUi(tester);

    final savedData = (await FinanceSqliteStore.instance.load())!;
    expect(savedData.products.map((product) => product.name), [
      'Audit product',
    ]);
  });

  testWidgets('new sale is linked to a product and saved locally', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'pocketr_v1',
      FinanceData(
        products: [Product(id: 'audit-product', name: 'Audit bag')],
      ).toBackup(),
    );
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Penjualan').first);
    await _pumpUi(tester);
    await tester.tap(find.text('Tambah penjualan').last);
    await _pumpUi(tester);
    await tester.enterText(find.byType(TextFormField).at(1), '25000');
    await tester.tap(find.text('Simpan').last);
    await _pumpUi(tester);

    final savedData = (await FinanceSqliteStore.instance.load())!;
    expect(savedData.sales, hasLength(1));
    expect(savedData.sales.single.productId, 'audit-product');
    expect(savedData.sales.single.received, 25000);
  });

  testWidgets('sales pagination arrows keep fixed positions across pages', (
    tester,
  ) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'pocketr_v1',
      FinanceData(
        sales: [
          for (var index = 0; index < 26; index++)
            Sale(
              date: today,
              platform: 'shopee',
              productId: '',
              productName: 'Pagination test $index',
              received: 1000,
            ),
        ],
      ).toBackup(),
    );
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Penjualan').first);
    await _pumpUi(tester);

    final previous = find.byTooltip('Halaman sebelumnya');
    final next = find.byTooltip('Halaman berikutnya');
    expect(previous, findsOneWidget);
    expect(next, findsOneWidget);
    final salesCard = find
        .ancestor(
          of: find.textContaining('Daftar penjualan ·').first,
          matching: find.byWidgetPredicate(
            (widget) => widget.runtimeType.toString() == '_FrostedSurface',
          ),
        )
        .first;
    final paginationSurface = find
        .ancestor(
          of: find.text('1 / 2'),
          matching: find.byWidgetPredicate(
            (widget) => widget.runtimeType.toString() == '_FrostedSurface',
          ),
        )
        .first;
    expect(
      tester.getRect(paginationSurface).left - tester.getRect(salesCard).left,
      closeTo(-2, 1),
    );
    final previousPosition = tester.getCenter(previous);
    final nextPosition = tester.getCenter(next);

    await tester.tap(next);
    await _pumpUi(tester);

    expect(find.text('2 / 2'), findsOneWidget);
    expect(tester.getCenter(previous), previousPosition);
    expect(tester.getCenter(next), nextPosition);

    await tester.tap(previous);
    await _pumpUi(tester);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(tester.getCenter(previous), previousPosition);
    expect(tester.getCenter(next), nextPosition);
  });

  testWidgets('sale product dropdown text and arrow are vertically centered', (
    tester,
  ) async {
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Penjualan').first);
    await _pumpUi(tester);
    await tester.tap(find.text('Tambah penjualan').last);
    await _pumpUi(tester);

    final noProduct = find.text('Tanpa produk');
    expect(noProduct, findsOneWidget);
    final dropdownSurface = find
        .ancestor(of: noProduct, matching: find.byType(ClipRRect))
        .first;
    final dropdownIcon = find.descendant(
      of: dropdownSurface,
      matching: find.byWidgetPredicate(
        (widget) => widget is Icon && widget.icon == Icons.arrow_drop_down,
      ),
    );
    expect(
      (tester.getRect(noProduct).center.dy -
              tester.getRect(dropdownSurface).center.dy)
          .abs(),
      lessThanOrEqualTo(1),
    );
    expect(
      (tester.getRect(dropdownIcon).center.dy -
              tester.getRect(dropdownSurface).center.dy)
          .abs(),
      lessThanOrEqualTo(1),
    );

    await tester.tap(find.text('Batal').last);
    await _pumpUi(tester);
  });

  testWidgets('sale validation text is vertically centered in its field', (
    tester,
  ) async {
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Penjualan').first);
    await _pumpUi(tester);
    await tester.tap(find.text('Tambah penjualan').last);
    await _pumpUi(tester);
    await tester.tap(find.text('Simpan').last);
    await _pumpUi(tester);

    final quantityLabel = find.text('Kuantitas');
    final receivedLabel = find.text('Uang diterima (Rp)');
    expect(
      (tester.getTopLeft(quantityLabel).dy -
              tester.getTopLeft(receivedLabel).dy)
          .abs(),
      lessThan(1),
    );

    final error = find.text('Wajib diisi');
    expect(error, findsWidgets);
    final nameField = find.byType(TextFormField).first;
    final editableText = find.descendant(
      of: nameField,
      matching: find.byType(EditableText),
    );
    final inputSurface = find
        .ancestor(of: editableText, matching: find.byType(ClipRRect))
        .first;
    expect(
      tester.getRect(error.first).center.dy -
          tester.getRect(inputSurface).center.dy,
      closeTo(3, .5),
    );
  });

  testWidgets('saving and adding a manual sale focuses the item name', (
    tester,
  ) async {
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Penjualan').first);
    await _pumpUi(tester);
    await tester.tap(find.text('Tambah penjualan').last);
    await _pumpUi(tester);

    final fields = find.byType(TextFormField);
    final fieldCount = fields.evaluate().length;
    expect(fieldCount, greaterThan(0));
    for (var index = 0; index < fieldCount; index++) {
      final field = fields.at(index);
      final editableText = find.descendant(
        of: field,
        matching: find.byType(EditableText),
      );
      final inputSurface = find
          .ancestor(of: editableText.first, matching: find.byType(ClipRRect))
          .first;
      expect(tester.getRect(inputSurface).height, 40);
      expect(
        (tester.getRect(editableText.first).center.dy -
                tester.getRect(inputSurface).center.dy -
                9)
            .abs(),
        lessThan(1),
      );
    }

    await tester.enterText(find.byType(TextFormField).first, 'Servis laptop');
    await tester.enterText(find.byType(TextFormField).at(2), '150000');
    await tester.tap(find.text('Simpan & tambah lagi'));
    await _pumpUi(tester);

    final nameField = tester.widget<TextFormField>(
      find.byType(TextFormField).first,
    );
    expect(
      Focus.of(tester.element(find.byType(TextFormField).first)).hasFocus,
      isTrue,
    );
    expect(nameField.controller!.text, isEmpty);
    expect(
      (await FinanceSqliteStore.instance.load())!.sales.single.productName,
      'Servis laptop',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('sales search text aligns within its search pill', (
    tester,
  ) async {
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Penjualan').first);
    await _pumpUi(tester);
    final searchButton = find.byKey(const ValueKey('sales-search-button'));
    await tester.ensureVisible(searchButton);
    await tester.tap(searchButton);
    await _pumpUi(tester);

    final searchPill = find.byKey(const ValueKey('sales-search'));
    final editableText = find.descendant(
      of: searchPill,
      matching: find.byType(EditableText),
    );
    expect(tester.getRect(searchPill).height, 36);
    expect(
      tester.getRect(editableText.first).center.dy -
          tester.getRect(searchPill).center.dy,
      inInclusiveRange(0, 6),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner editor inputs stay compact and vertically centered', (
    tester,
  ) async {
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Ubah pemilik').first);
    await _pumpUi(tester);

    final percentageField = tester.widget<TextField>(
      find.byType(TextField).at(1),
    );
    final percentageDecoration = percentageField.decoration!;
    expect(percentageDecoration.suffixText, '%');
    expect(
      percentageDecoration.suffixStyle?.fontSize,
      percentageField.style?.fontSize,
    );

    final editableTexts = find.byType(EditableText);
    expect(editableTexts, findsWidgets);
    for (var index = 0; index < editableTexts.evaluate().length; index++) {
      final editableText = editableTexts.at(index);
      final inputSurface = find
          .ancestor(of: editableText, matching: find.byType(ClipRRect))
          .first;
      expect(tester.getRect(inputSurface).height, 35);
      final expectedOffset = index.isEven ? 7 : 4;
      expect(
        (tester.getRect(editableText).center.dy -
                tester.getRect(inputSurface).center.dy -
                expectedOffset)
            .abs(),
        lessThan(1),
      );
    }

    expect(tester.takeException(), isNull);
  });

  testWidgets('primary action buttons animate when hovered', (tester) async {
    await pumpFinanceHome(tester);
    await tester.tap(find.text('Penjualan').first);
    await _pumpUi(tester);

    final addSale = find.text('Tambah penjualan').last;
    final buttonScale = find.ancestor(
      of: addSale,
      matching: find.byType(AnimatedScale),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(addSale));
    await tester.pump(const Duration(milliseconds: 220));

    expect(
      tester.widget<AnimatedScale>(buttonScale.first).scale,
      greaterThan(1),
    );
    await mouse.removePointer();
  });

  testWidgets('owner paid status pill animates when hovered', (tester) async {
    await pumpFinanceHome(tester);

    final statusPill = find.byKey(const ValueKey('owner-paid-status-o1'));
    expect(statusPill, findsOneWidget);
    final scale = find.ancestor(
      of: statusPill,
      matching: find.byType(AnimatedScale),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(statusPill));
    await tester.pump(const Duration(milliseconds: 220));

    expect(tester.widget<AnimatedScale>(scale.first).scale, greaterThan(1));
    expect(tester.takeException(), isNull);
    await mouse.removePointer();
  });

  testWidgets('new operating expense is saved locally', (tester) async {
    await pumpFinanceHome(tester);

    await tester.tap(find.text('Pengeluaran').first);
    await _pumpUi(tester);
    await tester.tap(find.text('Tambah biaya').last);
    await _pumpUi(tester);
    final expenseFields = find.byType(TextFormField);
    expect(expenseFields, findsNWidgets(3));
    for (var index = 0; index < expenseFields.evaluate().length; index++) {
      final editableText = find.descendant(
        of: expenseFields.at(index),
        matching: find.byType(EditableText),
      );
      final inputSurface = find
          .ancestor(of: editableText.first, matching: find.byType(ClipRRect))
          .first;
      expect(tester.getRect(inputSurface).height, 40);
      expect(
        (tester.getRect(editableText.first).center.dy -
                tester.getRect(inputSurface).center.dy -
                8)
            .abs(),
        lessThan(1),
      );
    }

    await tester.enterText(find.byType(TextFormField).first, 'Packaging');
    await tester.enterText(find.byType(TextFormField).at(1), '5000');
    await tester.tap(find.text('Simpan').last);
    await _pumpUi(tester);

    final savedData = (await FinanceSqliteStore.instance.load())!;
    expect(savedData.expenses, hasLength(1));
    expect(savedData.expenses.single.name, 'Packaging');
    expect(savedData.expenses.single.amount, 5000);
    expect(savedData.expenses.single.category, 'operasional');
  });
}

class _FixedFilePicker extends FilePicker {
  _FixedFilePicker(Uint8List? bytes)
    : _result = bytes == null
          ? null
          : FilePickerResult([
              PlatformFile(
                name: 'manual.xlsx',
                size: bytes.length,
                bytes: bytes,
              ),
            ]);

  _FixedFilePicker.withFiles(List<PlatformFile> files)
    : _result = FilePickerResult(files);

  FilePickerResult? _result;
  bool pickFilesRequested = false;
  bool saveFileRequested = false;
  bool directoryPickerShouldThrow = false;
  Uint8List? saveFileBytes;
  String? saveFileName;
  List<String>? saveFileAllowedExtensions;

  void setFiles(List<PlatformFile> files) {
    _result = FilePickerResult(files);
  }

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    pickFilesRequested = true;
    return _result;
  }

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    saveFileRequested = true;
    saveFileBytes = bytes;
    saveFileName = fileName;
    saveFileAllowedExtensions = allowedExtensions;
    return null;
  }

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    bool lockParentWindow = false,
    String? initialDirectory,
  }) async {
    if (directoryPickerShouldThrow) {
      throw StateError('Test directory picker failure');
    }
    return null;
  }
}
