import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageByteFormat, ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import 'app_localization.dart';
import 'backup.dart';
import 'data.dart';
import 'desktop_smooth_scroll.dart';
import 'finance_database.dart';
import 'finance_excel.dart';
import 'hpp_import.dart';
import 'hpp_template.dart';
import 'import_report_excel.dart';
import 'local_file_archive.dart';
import 'manual_sales_import.dart';
import 'sales_template.dart';
import 'shopee_excel.dart';
import 'tiktok_excel.dart';
import 'window_startup.dart';

part 'app_notifications.dart';
part 'calculator.dart';
part 'charts.dart';
part 'expense_tables.dart';
part 'glass_widgets.dart';
part 'import_widgets.dart';
part 'month_calendar.dart';
part 'notes_dialog.dart';
part 'product_dialogs.dart';
part 'sale_expense_dialogs.dart';
part 'sales_table.dart';
part 'sidebar.dart';
part 'startup_loading_screen.dart';
part 'stock_widgets.dart';
part 'window_chrome.dart';


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    _pendingDesktopFileOpens.addAll(
      Platform.executableArguments.where((argument) {
        return _isSupportedBackupPath(argument) && File(argument).existsSync();
      }),
    );
    _windowStateChannel.setMethodCallHandler((call) async {
      final path = call.arguments;
      if (call.method != 'openFile' ||
          path is! String ||
          !_isSupportedBackupPath(path)) {
        throw PlatformException(
          code: 'invalid_file_open',
          message: 'Path berkas backup PocketR tidak valid.',
        );
      }
      await _queueDesktopFileOpen(path);
    });
    unawaited(_windowStateChannel.invokeMethod<void>('readyForFileOpen'));
  }
  if (Platform.isAndroid) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  final refreshVisibleWindow = await configureDesktopWindowStartup();
  runApp(const PocketRApp());
  showDesktopWindowAfterFirstFrame(refreshVisibleWindow: refreshVisibleWindow);
}

const _blue = Color(0xff2f7de1);
const _appVersion = String.fromEnvironment(
  'FLUTTER_BUILD_NAME',
  defaultValue: '1.5.2',
);
const _ink = Color(0xff10202c);
const _muted = Color(0xff52697b);
const _singleLineInputPadding = EdgeInsets.symmetric(vertical: 8);
const _standardInputTextOffset = 8.0;
const _saleDialogInputOffset = 10.0;
const _inputSearchTextOffset = 4.0;
const _profileDialogInputOffset = _standardInputTextOffset + 1;
const _ownerNameInputOffset = 7.0;
const _ownerPercentageInputOffset = 4.0;
const _expenseDialogInputOffset = _standardInputTextOffset + 1;
const _rateDialogInputOffset = _standardInputTextOffset;
const _productDialogInputOffset = _standardInputTextOffset + 1;
const _stockDialogInputOffset = _standardInputTextOffset;
const _inputErrorCenterCorrection = 10.5;
const _materialDialogInputOffset = _standardInputTextOffset + 1;
const _materialAdderInputOffset = _standardInputTextOffset - 1;
const _green = Color(0xff1f8f4f);
const _red = Color(0xffe5534b);
const _orange = Color(0xffee9b36);
const _popupTintColor = Color(0xffcfe7f3);
const _popupTintOpacity = .96;
// Lama MINIMAL layar logo PocketR tampil saat aplikasi dibuka (HP saja).
// Ganti angkanya sesuka lu, satuannya DETIK. Boleh pakai koma, mis. 0.5 atau 1.5.
// Kalau loading data memang lebih lama dari angka ini, layar logo tetap
// tampil sampai data selesai dimuat.
const _startupScreenSeconds = 0.8;
final _startupScreenMinimumDuration = Duration(
  milliseconds: (_startupScreenSeconds * 1000).round(),
);
const _slideUpDuration = Duration(milliseconds: 420);
const _slideUpDistance = 10.0;
const _slideUpCurve = Curves.easeOutCubic;
const _slideUpStaggerMilliseconds = 40;
const _slideUpMaxStaggerRows = 5;
final _windowTransitionInProgress = ValueNotifier<bool>(false);
final _windowZoomRequest = ValueNotifier<_WindowZoom?>(null);
final _appNotification = ValueNotifier<_AppNotification?>(null);
final _paginationDockCount = ValueNotifier<int>(0);
final Future<Uint8List> _defaultBrandImageBytes = _loadDefaultBrandImageBytes();
const _windowStateChannel = MethodChannel('pocketr/window_state');
const _androidFileSaveChannel = MethodChannel('pocketr/android_file_save');
final List<String> _pendingDesktopFileOpens = [];
Future<void> Function(String path)? _desktopFileOpenHandler;

// Windows: lepas "penutup" native (foto isi lama) yang menggantikan view
// Flutter selama jendela berubah ukuran (lihat flutter_window.cpp). Aman
// dipanggil berkali-kali; build native lama yang belum punya metode ini
// diabaikan.
Future<void> _endNativeWindowTransitionCover() async {
  if (!Platform.isWindows) return;
  try {
    await _windowStateChannel.invokeMethod<bool>('endTransitionCover');
  } on MissingPluginException {
    // Build native lama: tidak ada penutup yang perlu dilepas.
  } on PlatformException catch (error) {
    debugPrint('Could not end window transition cover: $error');
  }
}

// Windows: beri tahu native bahwa Flutter sudah menggambar layout ukuran baru,
// jadi animasi mengecil boleh mulai (foto "baru" diambil setelah ini).
//
// [photo] = isi layout ukuran baru yang digambar Flutter sendiri (RGBA). Native
// memakainya sebagai foto "baru" tanpa PrintWindow, yang kadang gagal / kosong
// sehingga animasi jatuh ke cara cadangan (layout maximize terlihat sampai akhir
// lalu tiba-tiba terpotong).
Future<void> _startNativeShrinkAnimation([Map<String, Object>? photo]) async {
  if (!Platform.isWindows) return;
  try {
    // Hasil: -1 = tidak ada shrink menunggu (timer cadangan native sudah
    // memulai duluan), 1 = foto dari Flutter, 2 = PrintWindow, 3 = cara
    // cadangan (foto lama memudar -> bisa terlihat kepotong), 0/4 = gagal.
    final mode = await _windowStateChannel.invokeMethod<int>(
      'startShrinkAnimation',
      photo,
    );
    debugPrint(
      '[PocketR] shrink foto baru: mode=$mode '
      '(${photo == null ? "tanpa foto Flutter" : "${photo['width']}x${photo['height']}"})',
    );
  } on MissingPluginException {
    // Build native lama: tidak ada animasi mengecil yang perlu dimulai.
  } on PlatformException catch (error) {
    debugPrint('Could not start shrink animation: $error');
  }
}

bool _isSupportedBackupPath(String path) =>
    const {'.pcktr', '.db', '.json'}.contains(p.extension(path).toLowerCase());

Future<void> _queueDesktopFileOpen(String path) async {
  final handler = _desktopFileOpenHandler;
  if (handler == null) {
    _pendingDesktopFileOpens.add(path);
    return;
  }
  await handler(path);
}

bool _isSqliteDatabase(Uint8List bytes) =>
    bytes.length >= 16 &&
    String.fromCharCodes(bytes.take(16)) == 'SQLite format 3\u0000';

Future<Uint8List> _loadDefaultBrandImageBytes() async {
  try {
    final data = await rootBundle.load('assets/images/pocketr_default.png');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } catch (error, stackTrace) {
    debugPrint('Could not load the default profile image: $error\n$stackTrace');
    rethrow;
  }
}

bool _bytesEqual(Uint8List first, Uint8List second) {
  if (first.length != second.length) return false;
  for (var index = 0; index < first.length; index++) {
    if (first[index] != second[index]) return false;
  }
  return true;
}

// Efek memudar popup: cepat muncul saat dibuka, memudar jelas saat ditutup
double _popupFade(Animation<double> animation) {
  final v = animation.value;
  final value = animation.status == AnimationStatus.reverse
      ? (v - 0.15) /
            0.65 // menutup
      : v / 0.5; // membuka
  return value.clamp(0.0, 1.0).toDouble();
}


class _BackupProgressStatus {
  const _BackupProgressStatus({
    this.message = '',
    this.isError = false,
    this.isLoading = false,
  });

  final String message;
  final bool isError;
  final bool isLoading;
}

String _backupNameForOpenedFile(String name) {
  return '${p.basenameWithoutExtension(backupFileNameFromPath(name))}.pcktr';
}

Future<String> _writeRecentBackupCopy(Uint8List bytes, String name) async {
  final fileName = backupFileNameFromPath(name);
  if (fileName.isEmpty || fileName == '.' || fileName == '..') {
    throw const FormatException('Nama berkas cadangan tidak valid.');
  }
  final supportDirectory = await getApplicationSupportDirectory();
  final directory = Directory(p.join(supportDirectory.path, 'recent_backups'));
  await directory.create(recursive: true);
  final path = p.join(directory.path, fileName);
  await File(path).writeAsBytes(bytes, flush: true);
  return path;
}

Future<T> _withOutsideDismissedPicker<T>(
  Future<T> Function() showPicker,
) async {
  if (!Platform.isWindows) return showPicker();

  final hookInstalled =
      await _windowStateChannel.invokeMethod<bool>(
        'dismissDialogOnOutsideClick',
      ) ??
      false;
  if (!hookInstalled) {
    throw StateError('Gagal mengaktifkan penutup dialog file.');
  }
  try {
    return await showPicker();
  } finally {
    await _windowStateChannel.invokeMethod<void>('stopDismissDialog');
  }
}


Widget _smoothScroll({
  required Widget child,
  ScrollController? controller,
  bool reverse = false,
  EdgeInsetsGeometry padding = EdgeInsets.zero,
}) => !Platform.isAndroid
    ? DesktopSmoothScroll(
        controller: controller,
        builder: (context, activeController, wrapChild) =>
            SingleChildScrollView(
              controller: activeController,
              reverse: reverse,
              padding: EdgeInsets.zero,
              child: wrapChild(
                padding == EdgeInsets.zero
                    ? child
                    : Padding(padding: padding, child: child),
              ),
            ),
      )
    : SingleChildScrollView(
        controller: controller,
        reverse: reverse,
        padding: padding,
        child: child,
      );

class _FlatBackdropScope extends InheritedWidget {
  const _FlatBackdropScope({required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_FlatBackdropScope>() != null;

  @override
  bool updateShouldNotify(_FlatBackdropScope oldWidget) => false;
}

Widget _windowAwareBlur({
  required Widget child,
  required double sigmaX,
  double? sigmaY,
  bool enabled = true,
}) => ValueListenableBuilder<bool>(
  valueListenable: _windowTransitionInProgress,
  child: child,
  builder: (context, transitioning, content) {
    // Backdrop blur on many cards inside a scroll view flickers on phone GPUs
    // and wastes full-screen blur passes on flat solid desktop page surfaces.
    if (transitioning ||
        !enabled ||
        Platform.isAndroid ||
        _FlatBackdropScope.of(context) ||
        ModalRoute.of(context) is PopupRoute) {
      return content!;
    }
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: sigmaX, sigmaY: sigmaY ?? sigmaX),
      child: content,
    );
  },
);

final Map<String, MemoryImage> _decodedImageCache = <String, MemoryImage>{};
const int _maxDecodedImageCacheEntries = 64;

ImageProvider<Object>? _imageFromData(String source) {
  if (source.isEmpty) return null;
  final cached = _decodedImageCache.remove(source);
  if (cached != null) {
    _decodedImageCache[source] = cached;
    return cached;
  }
  try {
    final separator = source.indexOf(',');
    final image = MemoryImage(
      base64Decode(separator < 0 ? source : source.substring(separator + 1)),
    );
    if (_decodedImageCache.length >= _maxDecodedImageCacheEntries) {
      _decodedImageCache.remove(_decodedImageCache.keys.first);
    }
    _decodedImageCache[source] = image;
    return image;
  } on FormatException {
    return null;
  }
}

String _imageMimeFromName(String name) =>
    switch (p.extension(name).toLowerCase()) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.webp' => 'image/webp',
      _ => 'image/png',
    };


Widget _normalDialogTransition(Animation<double> animation, Widget child) {
  final transition = CurvedAnimation(
    parent: animation,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeIn,
  );
  return FadeTransition(
    opacity: transition,
    child: RepaintBoundary(child: _EnterToSave(child: child)),
  );
}

// Shrinks the whole phone UI uniformly; lower the value to shrink further.
const _androidUiScale = 0.85;
const _mobileQtyWidth = 70.0;
const _mobileCardBadgeSize = 40.0;
const _mobileCardIconSize = 18.0;
const _desktopCardBadgeSize = 34.0; // lingkaran icon kartu di desktop
const _desktopCardIconSize = 18.0; // gambar icon di dalam lingkaran
const _mobileCardTitleSize = 17.0;
const _mobileKpiTitleSize = 14.0;

Widget _scaledForAndroid(BuildContext context, Widget child) {
  final media = MediaQuery.of(context);
  const scale = _androidUiScale;
  final size = Size(media.size.width / scale, media.size.height / scale);
  return ClipRect(
    child: _AndroidScaledViewport(
      scale: scale,
      child: MediaQuery(
        data: media.copyWith(
          size: size,
          padding: media.padding / scale,
          viewPadding: media.viewPadding / scale,
          viewInsets: media.viewInsets / scale,
          systemGestureInsets: media.systemGestureInsets / scale,
        ),
        child: child,
      ),
    ),
  );
}


// Permukaan kaca gaya nav bar, dipakai lintas class (mis. sales_table.dart).
Widget _navGlassSurface({required Widget child, double opacity = 1}) {
  final radius = BorderRadius.circular(99);
  final alpha =
      (Platform.isAndroid ? _FinanceHomeState._mobileNavOpacity : .3) * opacity;
  final surface = DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: radius,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: alpha),
          const Color(0xffd8edf4).withValues(alpha: alpha),
        ],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: .5)),
    ),
    child: child,
  );
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: radius,
      boxShadow: const [
        BoxShadow(
          color: Color(0x2221425b),
          blurRadius: 14,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: radius,
      child: Platform.isAndroid
          ? BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: _FinanceHomeState._mobileNavBlur,
                sigmaY: _FinanceHomeState._mobileNavBlur,
              ),
              child: surface,
            )
          : _windowAwareBlur(sigmaX: 18, child: surface),
    ),
  );
}

class PocketRApp extends StatelessWidget {
  const PocketRApp({super.key, this.startWithBlankSession = false});

  final bool startWithBlankSession;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: appLanguageCode,
    builder: (context, languageCode, _) => MaterialApp(
      title: 'PocketR',
      locale: Locale(languageCode),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('id'), Locale('en')],
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        final content = _UnfocusOnKeyboardClose(
          child: TooltipVisibility(
            visible: false,
            child: _AppNotificationLayer(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
        final appContent = Platform.isAndroid
            ? _scaledForAndroid(context, content)
            : content;
        if (!Platform.isAndroid) return appContent;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            systemStatusBarContrastEnforced: false,
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarDividerColor: Colors.transparent,
            systemNavigationBarContrastEnforced: false,
            systemNavigationBarIconBrightness: Brightness.dark,
          ),
          child: appContent,
        );
      },
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _blue,
          brightness: Brightness.light,
          surface: const Color(0xffeef6fb),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: _popupTintColor.withValues(alpha: _popupTintOpacity),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
        ),
        scaffoldBackgroundColor: Colors.transparent,
        hoverColor: Colors.transparent,
        focusColor: Colors.transparent,
        highlightColor: Colors.transparent,
        splashColor: Colors.transparent,
        fontFamily: 'Inter',
        iconTheme: const IconThemeData(color: _ink),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
            foregroundColor: _ink,
            backgroundColor: Colors.white.withValues(alpha: .32),
            shape: const StadiumBorder(),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: ButtonStyle(
            iconColor: WidgetStatePropertyAll(_ink),
            backgroundColor: WidgetStatePropertyAll(
              Colors.white.withValues(alpha: .42),
            ),
            shape: WidgetStatePropertyAll(StadiumBorder()),
            side: WidgetStatePropertyAll(
              BorderSide(color: Colors.white.withValues(alpha: .58)),
            ),
            overlayColor: _pillFocusOverlay,
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: ButtonStyle(
            iconColor: WidgetStatePropertyAll(_ink),
            backgroundColor: WidgetStatePropertyAll(
              Colors.white.withValues(alpha: .3),
            ),
            shape: WidgetStatePropertyAll(StadiumBorder()),
            side: WidgetStatePropertyAll(
              BorderSide(color: Colors.white.withValues(alpha: .58)),
            ),
            overlayColor: _pillFocusOverlay,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: ButtonStyle(
            foregroundColor: WidgetStatePropertyAll(Colors.white),
            backgroundColor: WidgetStatePropertyAll(
              _blue.withValues(alpha: .88),
            ),
            shape: WidgetStatePropertyAll(StadiumBorder()),
            side: const WidgetStatePropertyAll(BorderSide.none),
            shadowColor: WidgetStatePropertyAll(_blue.withValues(alpha: .24)),
            overlayColor: _pillFocusOverlay,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ButtonStyle(
            shape: WidgetStatePropertyAll(StadiumBorder()),
            side: _pillFocusSide,
            overlayColor: _pillFocusOverlay,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          isDense: true,
          constraints: const BoxConstraints(minHeight: 40),
          filled: true,
          fillColor: Colors.white.withValues(alpha: .55),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(99),
            borderSide: BorderSide(color: Colors.white.withValues(alpha: .48)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(99),
            borderSide: BorderSide(color: Colors.white.withValues(alpha: .48)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(99),
            borderSide: const BorderSide(color: _blue, width: 1.5),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 8,
          ),
        ),
      ),
      home: FinanceHome(startWithBlankSession: startWithBlankSession),
    ),
  );
}


class FinanceHome extends StatefulWidget {
  const FinanceHome({super.key, this.startWithBlankSession = false});

  final bool startWithBlankSession;

  @override
  State<FinanceHome> createState() => _FinanceHomeState();
}

class _FinanceHomeState extends State<FinanceHome> with WindowListener {
  static const _storageKey = 'pocketr_v1';
  static const _legacyStorageKey = 'rochinku_v1';
  static const _selectedMonthStorageKey = 'pocketr_selected_month_v1';
  static const _autoSaveEnabledStorageKey = 'pocketr_auto_save_enabled_v1';
  static const _autoSaveIntervalStorageKey = 'pocketr_auto_save_interval_v1';
  static const _autoSaveDirectoryStorageKey = 'pocketr_auto_save_directory_v1';
  static const _recentBackupPathsStorageKey = 'pocketr_recent_backup_paths_v1';
  static const _autoSaveIntervals = [1, 2, 4, 5, 10, 15, 30, 60];
  final _pageNavigatorKey = GlobalKey<NavigatorState>();
  final _stockTitleKey = GlobalKey();
  final _navigationRefresh = ValueNotifier<int>(0);
  FinanceData _data = FinanceData();
  bool _loading = true;
  String? _loadError;
  String _month = monthKey(DateTime.now());
  String _tab = 'ringkasan';
  String _expenseTab = 'operasional';
  String _productTab = 'produk';
  String _productVariantTab = 'warna';
  String _languageCode = 'id';
  String? _selectedProductId;
  String _marketFilter = 'all';
  String _search = '';
  String _productSalesSortColumn = 'product';
  bool _productSalesSortAscending = true;
  String? _sidebarProfileImageData;
  ImageProvider<Object>? _sidebarProfileImage;
  bool _calculatorOpen = false;
  bool _calculatorMounted = false;
  bool _calculatorCollapsed = false;
  bool _windowIsMaximized = false;
  bool _windowIsFullScreen = false;
  bool _fullScreenToggleInProgress = false;
  bool _windowWasMaximizedBeforeFullScreen = false;
  bool _autoSaveEnabled = false;
  int _autoSaveIntervalMinutes = 5;
  String? _autoSaveDirectory;
  bool _autoSaveInProgress = false;
  bool _autoSaveErrorNotified = false;
  bool _drainingDesktopFileOpens = false;
  DateTime? _autoSaveLastSavedAt;
  String? _autoSaveLastError;
  String? _openedBackupFileName;
  String? _openedBackupFilePath;
  List<String> _recentBackupPaths = [];
  MemoryImage? _defaultBrandImageProvider;
  final _calculatorPosition = ValueNotifier<Offset?>(null);
  Offset? _calculatorGrabOffset;
  Timer? _calculatorCloseTimer;
  Timer? _autoSaveTimer;
  Timer? _notificationTimer;
  final _calculatorLayerKey = GlobalKey();
  final _calculatorButtonKey = GlobalKey();
  final Map<String, String> _productImageSources = {};
  final Map<String, ImageProvider<Object>> _productImageProviders = {};
  final _searchController = TextEditingController();
  final _salesScrollController = ScrollController();
  final _productPickerScrollController = ScrollController();
  final _productSearchController = TextEditingController();
  bool _productSearchOpen = false;
  bool _salesSearchOpen = false;
  TapDownDetails? _profileTapDetails;
  Timer? _windowTransitionResetTimer;
  Timer? _coverFallbackTimer;
  // Klik maximize/restore yang datang saat animasi sebelumnya masih jalan
  // diabaikan, supaya dua permintaan tidak saling menimpa.
  DateTime? _lastMaximizeToggleAt;
  static const _maximizeToggleCooldown = Duration(milliseconds: 700);
  final _slideUpEntranceOrder = _SlideUpEntranceOrder();

  bool get _isDesktop =>
      shouldUseDesktopWindowMaximized() ||
      MediaQuery.sizeOf(context).width >= 850;

  ImageProvider<Object>? _profileImage(String source) {
    if (source.isEmpty) return _defaultBrandImageProvider;
    if (_sidebarProfileImageData != source) {
      _sidebarProfileImageData = source;
      _sidebarProfileImage = _imageFromData(source);
    }
    return _sidebarProfileImage ?? _defaultBrandImageProvider;
  }

  ImageProvider<Object>? _productImage(Product product) {
    final source = product.img;
    if (source.isEmpty) {
      _productImageSources.remove(product.id);
      _productImageProviders.remove(product.id);
      return _defaultBrandImageProvider;
    }
    if (_productImageSources[product.id] != source) {
      _productImageSources[product.id] = source;
      final image = _imageFromData(source);
      if (image == null) {
        _productImageProviders.remove(product.id);
      } else {
        _productImageProviders[product.id] = image;
      }
    }
    return _productImageProviders[product.id] ?? _defaultBrandImageProvider;
  }

  @override
  void initState() {
    super.initState();
    _desktopFileOpenHandler = (path) async {
      _pendingDesktopFileOpens.add(path);
      await _drainDesktopFileOpens();
    };
    unawaited(_initializeDefaultBrandImage());
    if (shouldUseDesktopWindowMaximized()) {
      HardwareKeyboard.instance.addHandler(_handleGlobalShortcut);
      WindowManager.instance.addListener(this);
      unawaited(_refreshWindowMaximizedState());
    }
    _load();
  }

  Future<void> _initializeDefaultBrandImage() async {
    try {
      final bytes = await _defaultBrandImageBytes;
      if (!mounted) return;
      setState(() => _defaultBrandImageProvider = MemoryImage(bytes));
    } catch (error) {
      if (mounted) {
        _message('Logo PocketR gagal dimuat: $error', isError: true);
      }
    }
  }

  Future<void> _refreshWindowMaximizedState() async {
    final isMaximized = await WindowManager.instance.isMaximized();
    if (mounted && _windowIsMaximized != isMaximized) {
      setState(() => _windowIsMaximized = isMaximized);
    }
  }

  @override
  void onWindowRestore() {
    _beginWindowTransition();
    _finishWindowTransition();
  }

  @override
  void onWindowMaximize() {
    if (mounted) setState(() => _windowIsMaximized = true);
    _finishWindowTransition();
  }

  @override
  void onWindowUnmaximize() {
    if (mounted) setState(() => _windowIsMaximized = false);
    _finishWindowTransition();
  }

  void _beginWindowTransition() {
    _windowTransitionResetTimer?.cancel();
    _windowTransitionInProgress.value = true;
    _windowTransitionResetTimer = Timer(
      const Duration(seconds: 1),
      _endWindowTransition,
    );
  }

  void _finishWindowTransition() {
    _windowTransitionResetTimer?.cancel();
    // Harus lebih lama dari animasi zoom terpanjang (450 ms animasi native + serah-terima
    // overlay), kalau tidak blur menyala lagi di tengah animasi.
    _windowTransitionResetTimer = Timer(
      const Duration(milliseconds: 700),
      _endWindowTransition,
    );
  }

  void _endWindowTransition() {
    _windowTransitionInProgress.value = false;
    _windowTransitionResetTimer = null;
  }

  bool _handleGlobalShortcut(KeyEvent event) {
    if (!shouldUseDesktopWindowMaximized() ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.f12) {
      return false;
    }
    unawaited(_toggleFullScreenWindow());
    return true;
  }

  Future<void> _toggleMaximizeWindow() async {
    if (_fullScreenToggleInProgress) return;
    if (_windowIsFullScreen) {
      _fullScreenToggleInProgress = true;
      _beginWindowTransition();
      try {
        if (Platform.isWindows) {
          await _windowStateChannel.invokeMethod<void>('setFullScreen', {
            'isFullScreen': false,
            'maximize': true,
          });
        } else {
          await WindowManager.instance.setFullScreen(false);
        }
        _windowIsFullScreen = false;
        _windowWasMaximizedBeforeFullScreen = false;
        if (mounted) setState(() => _windowIsMaximized = true);
      } on PlatformException catch (error) {
        debugPrint('Could not leave full screen for maximize: $error');
        _message('Gagal mengubah mode layar penuh', isError: true);
      } finally {
        _fullScreenToggleInProgress = false;
        _finishWindowTransition();
      }
      return;
    }
    final toggleNow = DateTime.now();
    final lastToggle = _lastMaximizeToggleAt;
    if (lastToggle != null &&
        toggleNow.difference(lastToggle) < _maximizeToggleCooldown) {
      return;
    }
    _lastMaximizeToggleAt = toggleNow;
    // Timer cadangan dari toggle sebelumnya tidak boleh melepas penutup toggle ini.
    _coverFallbackTimer?.cancel();
    _beginWindowTransition();
    try {
      final wasMaximized = await WindowManager.instance.isMaximized();
      _windowZoomRequest.value = _WindowZoom(
        from: await WindowManager.instance.getSize(),
        maximizing: !wasMaximized,
      );
      // Windows: jendela langsung berubah ukuran tanpa animasi bawaan (lihat
      // flutter_window.cpp); animasinya dibuat oleh _WindowZoomAnimation.
      var animated = false;
      if (Platform.isWindows) {
        try {
          animated =
              await _windowStateChannel.invokeMethod<bool>('animateMaximize', {
                'maximize': !wasMaximized,
              }) ??
              false;
        } on MissingPluginException {
          // Build native lama belum punya animasi ini: pakai cara biasa.
          animated = false;
        }
      }
      if (animated) {
        // Cadangan: kalau zoom tidak pernah terpicu (ukuran layout tidak
        // berubah), penutup native tetap dilepas.
        _coverFallbackTimer?.cancel();
        _coverFallbackTimer = Timer(
          const Duration(milliseconds: 800),
          () => unawaited(_endNativeWindowTransitionCover()),
        );
      }
      if (!animated) {
        if (wasMaximized) {
          await WindowManager.instance.unmaximize();
        } else {
          await WindowManager.instance.maximize();
        }
      }
    } catch (_) {
      _lastMaximizeToggleAt = null;
      _windowTransitionResetTimer?.cancel();
      _endWindowTransition();
      rethrow;
    }
  }

  Future<void> _toggleFullScreenWindow() async {
    if (_fullScreenToggleInProgress) return;
    _fullScreenToggleInProgress = true;
    _beginWindowTransition();
    try {
      if (!Platform.isWindows) {
        final isFullScreen = !_windowIsFullScreen;
        await WindowManager.instance.setFullScreen(isFullScreen);
        _windowIsFullScreen = isFullScreen;
      } else {
        final isFullScreen = !_windowIsFullScreen;
        if (isFullScreen) {
          _windowWasMaximizedBeforeFullScreen = await WindowManager.instance
              .isMaximized();
        }
        await _windowStateChannel.invokeMethod<void>('setFullScreen', {
          'isFullScreen': isFullScreen,
          'maximize': !isFullScreen && _windowWasMaximizedBeforeFullScreen,
        });
        _windowIsFullScreen = isFullScreen;
        final maximizedAfterExit =
            !isFullScreen && _windowWasMaximizedBeforeFullScreen;
        if (!isFullScreen) _windowWasMaximizedBeforeFullScreen = false;
        if (mounted) {
          setState(() => _windowIsMaximized = maximizedAfterExit);
        }
      }
    } on PlatformException catch (error) {
      debugPrint('Could not toggle full screen: $error');
      _message('Gagal mengubah mode layar penuh', isError: true);
    } finally {
      _fullScreenToggleInProgress = false;
      _finishWindowTransition();
    }
  }

  Future<void> _minimizeWindow() async {
    await WindowManager.instance.minimize();
  }

  void _openCalculator() {
    _calculatorCloseTimer?.cancel();
    _calculatorCloseTimer = null;
    final layer = _calculatorLayerKey.currentContext?.findRenderObject();
    final button = _calculatorButtonKey.currentContext?.findRenderObject();
    if (layer is RenderBox && button is RenderBox) {
      final buttonPosition = layer.globalToLocal(
        button.localToGlobal(Offset.zero),
      );
      const calcWidth = 315.0;
      const calcHeight = 433.0;
      const bottomMargin = 30.0;
      final maxLeft = (layer.size.width - calcWidth).clamp(0.0, layer.size.width);
      final maxTop = (layer.size.height - calcHeight - bottomMargin)
          .clamp(0.0, layer.size.height);
      _calculatorPosition.value = Offset(
        (buttonPosition.dx + button.size.width + 12)
            .clamp(0.0, maxLeft)
            .toDouble(),
        (buttonPosition.dy + button.size.height / 2 - calcHeight / 2)
            .clamp(0.0, maxTop)
            .toDouble(),
      );
    }
    setState(() {
      _calculatorMounted = true;
      _calculatorOpen = true;
    });
  }

  void _closeCalculator() {
    setState(() => _calculatorOpen = false);
    _calculatorCloseTimer?.cancel();
    _calculatorCloseTimer = Timer(const Duration(milliseconds: 220), () {
      if (mounted && !_calculatorOpen) {
        setState(() => _calculatorMounted = false);
      }
      _calculatorCloseTimer = null;
    });
  }

  @override
  void dispose() {
    if (shouldUseDesktopWindowMaximized()) {
      HardwareKeyboard.instance.removeHandler(_handleGlobalShortcut);
      WindowManager.instance.removeListener(this);
    }
    _windowTransitionResetTimer?.cancel();
    _coverFallbackTimer?.cancel();
    _calculatorCloseTimer?.cancel();
    _autoSaveTimer?.cancel();
    _dismissNotification();
    _windowTransitionInProgress.value = false;
    _navigationRefresh.dispose();
    _calculatorPosition.dispose();
    _searchController.dispose();
    _salesScrollController.dispose();
    _productPickerScrollController.dispose();
    _productSearchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final loadingStartedAt = DateTime.now();
    if (mounted && !_loading) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!widget.startWithBlankSession) {
        final savedData = await FinanceSqliteStore.instance.load();
        if (savedData != null) {
          _data = savedData;
          await _hydrateApplicationImages(_data);
          await _archiveLegacyJsonStorage(prefs);
        } else {
          final stored =
              prefs.getString(_storageKey) ??
              prefs.getString(_legacyStorageKey);
          if (stored != null) {
            _data = FinanceData.fromBackup(stored);
            await _hydrateApplicationImages(_data);
            await FinanceSqliteStore.instance.save(_data);
            final migratedData = await FinanceSqliteStore.instance.load();
            if (migratedData == null) {
              throw StateError('Migrasi penyimpanan lokal gagal diverifikasi.');
            }
            await _archiveLegacyJsonStorage(prefs);
          }
        }
      }
      _recentBackupPaths =
          prefs.getStringList(_recentBackupPathsStorageKey) ?? [];
      if (Platform.isAndroid) {
        final validRecentPaths = _recentBackupPaths
            .where((path) => File(path).existsSync())
            .toList();
        if (validRecentPaths.length != _recentBackupPaths.length) {
          if (!await prefs.setStringList(
            _recentBackupPathsStorageKey,
            validRecentPaths,
          )) {
            throw StateError('Riwayat berkas gagal diperbarui.');
          }
          _recentBackupPaths = validRecentPaths;
        }
      }
      _languageCode = prefs.getString(appLanguagePreferenceKey) == 'en'
          ? 'en'
          : 'id';
      appLanguageCode.value = _languageCode;
      _autoSaveEnabled = prefs.getBool(_autoSaveEnabledStorageKey) ?? false;
      final savedAutoSaveInterval = prefs.getInt(_autoSaveIntervalStorageKey);
      if (_autoSaveIntervals.contains(savedAutoSaveInterval)) {
        _autoSaveIntervalMinutes = savedAutoSaveInterval!;
      }
      _autoSaveDirectory = prefs.getString(_autoSaveDirectoryStorageKey);
      final savedMonth = prefs.getString(_selectedMonthStorageKey);
      if (_isValidMonthKey(savedMonth)) {
        _month = savedMonth!;
      } else {
        String? latestSaleMonth;
        for (final sale in _data.sales) {
          if (sale.date.length < 7) continue;
          final saleMonth = sale.date.substring(0, 7);
          if (_isValidMonthKey(saleMonth) &&
              (latestSaleMonth == null ||
                  saleMonth.compareTo(latestSaleMonth) > 0)) {
            latestSaleMonth = saleMonth;
          }
        }
        if (latestSaleMonth != null) _month = latestSaleMonth;
      }
      await _waitForStartupScreen(loadingStartedAt);
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = null;
        });
        revealDesktopWindowAfterLoad();
        unawaited(_drainDesktopFileOpens());
        if (_autoSaveEnabled && (_autoSaveDirectory?.isNotEmpty ?? false)) {
          _configureAutoSaveTimer(
            saveImmediately: !widget.startWithBlankSession,
          );
        }
      }
    } catch (error) {
      await _waitForStartupScreen(loadingStartedAt);
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = 'Data tidak bisa dibuka: $error';
        });
        revealDesktopWindowAfterLoad();
        unawaited(_drainDesktopFileOpens());
      }
    }
  }

  Future<void> _waitForStartupScreen(DateTime startedAt) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    final remaining =
        _startupScreenMinimumDuration - DateTime.now().difference(startedAt);
    if (remaining > Duration.zero) await Future<void>.delayed(remaining);
  }

  Future<void> _archiveLegacyJsonStorage(SharedPreferences prefs) async {
    final directory = Directory(
      p.join(
        (await FinanceSqliteStore.instance.supportDirectory()).path,
        'legacy_backup',
      ),
    );
    await directory.create(recursive: true);
    for (final key in [_storageKey, _legacyStorageKey]) {
      final source = prefs.getString(key);
      if (source == null) continue;
      final file = File(p.join(directory.path, '$key.json'));
      if (await file.exists() && await file.readAsString() != source) {
        throw FileSystemException(
          'Arsip JSON lama sudah ada dengan isi berbeda.',
          file.path,
        );
      }
      if (!await file.exists()) {
        await file.writeAsString(source, flush: true);
      }
      if (file.readAsStringSync() != source) {
        throw FileSystemException(
          'Verifikasi arsip JSON lama gagal.',
          file.path,
        );
      }
      final removed = await prefs.remove(key);
      if (!removed) {
        throw StateError('Penyimpanan JSON lama gagal dipindahkan ke arsip.');
      }
    }
  }

  bool _isValidMonthKey(String? value) {
    final match = value == null
        ? null
        : RegExp(r'^(\d{4})-(\d{2})$').firstMatch(value);
    if (match == null) return false;
    final year = int.tryParse(match[1]!);
    final month = int.tryParse(match[2]!);
    return year != null &&
        month != null &&
        month >= 1 &&
        month <= 12 &&
        monthKey(DateTime(year, month)) == value;
  }

  Future<void> _persistSelectedMonth(String month) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = await prefs.setString(_selectedMonthStorageKey, month);
      if (!saved) throw StateError('Bulan yang dipilih gagal disimpan.');
    } catch (error) {
      if (mounted) {
        _message('Bulan yang dipilih gagal disimpan: $error', isError: true);
      }
    }
  }

  void _setMonth(String month) {
    setState(() => _month = month);
    unawaited(_persistSelectedMonth(month));
  }

  Future<String?> _saveFileWithExtension({
    required BuildContext context,
    required String dialogTitle,
    required String fileName,
    required List<String> allowedExtensions,
    required Uint8List bytes,
  }) async {
    if (Platform.isAndroid) {
      if (!context.mounted) return null;
      return _androidFileSaveChannel.invokeMethod<String>('saveFile', {
        'fileName': fileName,
        'extension': allowedExtensions.first,
        'bytes': bytes,
      });
    }
    final path = await _pickSavePath(
      context: context,
      dialogTitle: dialogTitle,
      fileName: fileName,
      allowedExtensions: allowedExtensions,
    );
    if (path == null) return null;
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }

  Future<String?> _pickSavePath({
    required BuildContext context,
    required String dialogTitle,
    required String fileName,
    required List<String> allowedExtensions,
  }) async {
    var path = await _withOutsideDismissedPicker(
      () => FilePicker.platform.saveFile(
        dialogTitle: dialogTitle,
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: allowedExtensions,
        bytes: null,
        lockParentWindow: true,
      ),
    );
    if (path == null) return null;
    final lower = path.toLowerCase();
    if (!allowedExtensions.any((ext) => lower.endsWith('.$ext'))) {
      path = '$path.${allowedExtensions.first}';
    }
    return path;
  }

  Future<void> _downloadHppTemplate() async {
    try {
      final path = await _saveFileWithExtension(
        context: context,
        dialogTitle: 'Simpan template impor HPP',
        fileName: 'pocketr-template-hpp.xlsx',
        allowedExtensions: ['xlsx'],
        bytes: Uint8List.fromList(createHppTemplateBytes()),
      );
      if (path != null) _message('Template HPP berhasil disimpan.');
    } catch (error) {
      _message('Template HPP gagal dibuat: $error', isError: true);
    }
  }

  Future<void> _showHppImportMenu() async {
    final action = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x300f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogContext, animation, secondaryAnimation) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _FrostedSurface(
              borderRadius: BorderRadius.circular(26),
              tintColor: _popupTintColor,
              tintOpacity: _popupTintOpacity,
              padding: const EdgeInsets.all(22),
              blurSigma: 18,
              prominentShadow: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: _blue.withValues(alpha: .1),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(
                          Icons.inventory_2_outlined,
                          color: _blue,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppText(
                              'Impor HPP',
                              style: TextStyle(
                                color: _ink,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.none,
                              ),
                            ),
                            SizedBox(height: 2),
                            AppText(
                              'Bahan baku dan ongkos per produk',
                              style: TextStyle(
                                color: _muted,
                                fontSize: 12,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                      _PopIconButton(
                        tooltip: localizeAppText('Tutup'),
                        onPressed: () => Navigator.pop(dialogContext),
                        style: IconButton.styleFrom(
                          foregroundColor: _muted,
                          backgroundColor: Colors.white.withValues(alpha: .5),
                          minimumSize: const Size(34, 34),
                          padding: EdgeInsets.zero,
                        ),
                        icon: const Icon(Icons.close, size: 17),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _HppImportAction(
                    icon: Icons.upload_file_outlined,
                    title: 'Impor dari Excel',
                    detail: 'Pilih file template yang sudah diisi',
                    primary: true,
                    onTap: () => Navigator.pop(dialogContext, 'import'),
                  ),
                  const SizedBox(height: 10),
                  _HppImportAction(
                    icon: Icons.download_outlined,
                    title: 'Unduh template Excel',
                    detail: 'Lihat format dan contoh pengisian HPP',
                    onTap: () => Navigator.pop(dialogContext, 'template'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
    if (!mounted) return;
    if (action == 'import') {
      await _importHppExcel();
    } else if (action == 'template') {
      await _downloadHppTemplate();
    }
  }

  Future<void> _importHppExcel() async {
    try {
      final result = await _withOutsideDismissedPicker(
        () => FilePicker.platform.pickFiles(
          dialogTitle: 'Pilih file impor HPP',
          type: FileType.custom,
          allowedExtensions: ['xlsx'],
          withData: true,
          lockParentWindow: true,
        ),
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes =
          file.bytes ??
          (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null || bytes.isEmpty) {
        throw FormatException('Isi berkas "${file.name}" tidak terbaca.');
      }
      final rows = await compute(parseHppWorkbook, bytes);
      final rowsByProduct = <String, List<HppImportRow>>{};
      final productNames = <String, String>{};
      String normalize(String value) =>
          value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      for (final row in rows) {
        final key = normalize(row.productName);
        rowsByProduct.putIfAbsent(key, () => []).add(row);
        productNames.putIfAbsent(key, () => row.productName.trim());
      }

      final existingByName = <String, List<Product>>{};
      for (final product in _data.products) {
        existingByName
            .putIfAbsent(normalize(product.name), () => [])
            .add(product);
      }
      for (final key in rowsByProduct.keys) {
        if ((existingByName[key]?.length ?? 0) > 1) {
          throw FormatException(
            'Ada lebih dari satu produk bernama "${productNames[key]}". '
            'Ubah nama produk agar impor tidak salah sasaran.',
          );
        }
      }

      final newProducts = rowsByProduct.keys
          .where((key) => existingByName[key] == null)
          .length;
      final replaceProducts = rowsByProduct.length - newProducts;
      final newProductDetails = rowsByProduct.keys
          .where((key) => existingByName[key] == null)
          .map((key) => productNames[key]!)
          .toList();
      final replacedProductDetails = rowsByProduct.keys
          .where((key) => existingByName[key] != null)
          .map((key) {
            final itemCount = rowsByProduct[key]!.length;
            return '${productNames[key]} · $itemCount rincian HPP baru';
          })
          .toList();
      final confirmed = await _confirmHppImport(
        productCount: rowsByProduct.length,
        detailCount: rows.length,
        newProducts: newProducts,
        replaceProducts: replaceProducts,
        newProductDetails: newProductDetails,
        replacedProductDetails: replacedProductDetails,
      );
      if (!confirmed || !mounted) return;

      setState(() {
        for (final entry in rowsByProduct.entries) {
          final materials = entry.value
              .map(
                (row) => MaterialCost(
                  name: row.itemName,
                  qty: row.qty,
                  unit: row.unit,
                  price: row.price,
                  category: row.category,
                ),
              )
              .toList();
          final sell = entry.value
              .map((row) => row.sellPrice)
              .whereType<double>()
              .firstOrNull;
          final existing = existingByName[entry.key]?.singleOrNull;
          if (existing == null) {
            _data.products.add(
              Product(
                name: productNames[entry.key]!,
                materials: materials,
                price: sell ?? 0,
              ),
            );
          } else {
            existing.materials = materials;
            if (sell != null) existing.price = sell;
          }
        }
      });
      if (!await _save()) return;
      _message(
        'Impor HPP berhasil: ${rowsByProduct.length} produk, ${rows.length} rincian.',
      );
    } catch (error) {
      _message('Impor HPP gagal: $error', isError: true);
    }
  }

  Future<bool> _confirmHppImport({
    required int productCount,
    required int detailCount,
    required int newProducts,
    required int replaceProducts,
    required List<String> newProductDetails,
    required List<String> replacedProductDetails,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        Future<void> showProductDetails(
          String title,
          List<String> details,
        ) async {
          await showDialog<void>(
            context: dialogContext,
            builder: (detailsContext) => AlertDialog(
              title: AppText(
                title,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: SizedBox(
                width: 360,
                child: details.isEmpty
                    ? const SizedBox(
                        height: 42,
                        child: Center(
                          child: AppText(
                            'Tidak ada produk pada bagian ini.',
                            style: TextStyle(color: _muted, fontSize: 13),
                          ),
                        ),
                      )
                    : ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight:
                              (MediaQuery.sizeOf(detailsContext).height * .48)
                                  .clamp(100.0, 420.0)
                                  .toDouble(),
                        ),
                        child: !Platform.isAndroid
                            ? DesktopSmoothScroll(
                                builder: (context, controller, wrapChild) =>
                                    ListView.builder(
                                      controller: controller,
                                      shrinkWrap: true,
                                      itemCount: details.length,
                                      physics: const ClampingScrollPhysics(),
                                      itemBuilder: (context, index) => wrapChild(
                                        Padding(
                                          padding: EdgeInsets.only(
                                            bottom: index == details.length - 1
                                                ? 0
                                                : 6,
                                          ),
                                          child: Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: _blue.withValues(
                                                alpha: .07,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: SelectableText(
                                              details[index],
                                              style: const TextStyle(
                                                color: _ink,
                                                fontSize: 12,
                                                height: 1.4,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                              )
                            : ListView.separated(
                                shrinkWrap: true,
                                itemCount: details.length,
                                physics: const ClampingScrollPhysics(),
                                separatorBuilder: (context, index) =>
                                    const SizedBox(height: 6),
                                itemBuilder: (context, index) => Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: _blue.withValues(alpha: .07),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: SelectableText(
                                    details[index],
                                    style: const TextStyle(
                                      color: _ink,
                                      fontSize: 12,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ),
                      ),
              ),
              actions: [
                _PopTextButton(
                  onPressed: () => Navigator.pop(detailsContext),
                  child: const AppText(
                    'Tutup',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        Widget metricCard({
          required String label,
          required int value,
          required IconData icon,
          required List<String> details,
        }) => Expanded(
          child: SizedBox(
            height: 72,
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(15),
              child: InkWell(
                onTap: () => showProductDetails(label, details),
                borderRadius: BorderRadius.circular(15),
                splashFactory: NoSplash.splashFactory,
                overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                child: Ink(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .42),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .6),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(icon, color: _blue, size: 18),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppText(
                              '$value',
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            AppText(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: _muted.withValues(alpha: .8),
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        return AlertDialog(
          title: const AppText('Konfirmasi impor HPP'),
          content: SizedBox(
            width: 420,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(dialogContext).height * .68,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: _blue.withValues(alpha: .09),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _blue.withValues(alpha: .14)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: _blue.withValues(alpha: .13),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.inventory_2_outlined,
                              color: _blue,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppText(
                                  '$productCount produk · $detailCount rincian',
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                const AppText(
                                  'Siap ditambahkan dari file Excel.',
                                  style: TextStyle(color: _muted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        metricCard(
                          label: 'Produk baru',
                          value: newProducts,
                          icon: Icons.add_box_outlined,
                          details: newProductDetails,
                        ),
                        const SizedBox(width: 8),
                        metricCard(
                          label: 'HPP diganti',
                          value: replaceProducts,
                          icon: Icons.edit_note_outlined,
                          details: replacedProductDetails,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _orange.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline, color: _orange, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: AppText(
                              'Foto, varian, dan stok tetap. Rincian HPP produk yang sudah ada akan diganti; katalog bahan baku tidak berubah.',
                              style: TextStyle(
                                color: _ink,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            _PopTextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const AppText('Batal'),
            ),
            _PopFilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const AppText('Impor'),
            ),
          ],
        );
      },
    );
    return confirmed == true;
  }

  Future<bool> _save({bool rebuild = true}) async {
    try {
      await FinanceSqliteStore.instance.save(_data);
      await _persistSelectedMonth(_month);
      if (mounted && rebuild) setState(() {});
      return true;
    } catch (error) {
      _message('Gagal menyimpan data: $error', isError: true);
      return false;
    }
  }

  void _message(String message, {bool isError = false}) {
    if (!mounted) return;
    _dismissNotification();
    final isLongMessage = message.length > 60;
    final snackWidth = (_isDesktop && isLongMessage)
        ? (MediaQuery.sizeOf(context).width - 32).clamp(300.0, 560.0).toDouble()
        : null;
    _appNotification.value = _AppNotification(
      message: message,
      isError: isError,
      width: snackWidth,
      aboveBottomNavigation: !_isDesktop,
    );
    _notificationTimer = Timer(
      const Duration(seconds: 4),
      _dismissNotification,
    );
  }

  void _dismissNotification() {
    _notificationTimer?.cancel();
    _notificationTimer = null;
    _appNotification.value = null;
  }

  Future<void> _copyOrderNumber(String orderNo) async {
    try {
      await Clipboard.setData(ClipboardData(text: orderNo));
      if (mounted) _message('Nomor pesanan disalin.');
    } catch (error) {
      if (mounted) {
        _message('Nomor pesanan gagal disalin: $error', isError: true);
      }
    }
  }

  Future<bool> _confirm(
    String title,
    String body, {
    bool translateBody = true,
    String confirmLabel = 'Hapus',
    bool confirmBlue = false,
  }) async =>
      await showGeneralDialog<bool>(
        context: context,
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(context)
            .modalBarrierDismissLabel,
        barrierColor: const Color(0x180f202c),
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (context, animation, secondaryAnimation) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _FrostedSurface(
              borderRadius: BorderRadius.circular(26),
              tintColor: _popupTintColor,
              tintOpacity: _popupTintOpacity,
              padding: const EdgeInsets.all(24),
              blurSigma: 18,
              prominentShadow: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(
                    title,
                    style: TextStyle(
                      color: _ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  translateBody
                      ? AppText(
                          body,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        )
                      : AppText.raw(
                          body,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _ImportDialogPill(
                        label: 'Batal',
                        labelOffset: -1,
                        onPressed: () => Navigator.pop(context, false),
                      ),
                      const SizedBox(width: 4),
                      _ImportDialogPill(
                        label: confirmLabel,
                        blue: confirmBlue,
                        danger: !confirmBlue,
                        labelOffset: -1,
                        onPressed: () => Navigator.pop(context, true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        transitionBuilder: (context, animation, secondaryAnimation, child) =>
            _normalDialogTransition(animation, child),
      ) ??
      false;

  String _backupDateStamp(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}'
      '${date.month.toString().padLeft(2, '0')}'
      '${date.day.toString().padLeft(2, '0')}-'
      '${date.hour.toString().padLeft(2, '0')}'
      '${date.minute.toString().padLeft(2, '0')}'
      '${date.second.toString().padLeft(2, '0')}-'
      '${date.millisecond.toString().padLeft(3, '0')}';

  Future<bool> _backup() async {
    try {
      final bytes = await _createBackupBytes();
      if (!mounted) return false;
      final backupFileName =
          _openedBackupFileName ??
          'pocketr-${_backupDateStamp(DateTime.now())}.pcktr';
      final path = await _saveFileWithExtension(
        context: context,
        dialogTitle: localizeAppText('Simpan cadangan PocketR'),
        fileName: backupFileName,
        allowedExtensions: ['pcktr'],
        bytes: bytes,
      );
      if (path == null) return false;
      _openedBackupFilePath = Platform.isAndroid ? null : path;
      final savedFileName = Platform.isAndroid
          ? backupFileNameFromPath(path)
          : p.basename(path);
      _openedBackupFileName = _backupNameForOpenedFile(savedFileName);
      _message('Cadangan berhasil disimpan.');
      if (Platform.isAndroid) {
        try {
          final recentPath = await _writeRecentBackupCopy(bytes, savedFileName);
          await _recordRecentBackupPath(recentPath);
        } catch (error) {
          _message(
            'Cadangan berhasil disimpan, tetapi riwayat berkas gagal diperbarui: $error',
            isError: true,
          );
        }
      } else {
        await _recordRecentBackupPath(path);
      }
      return true;
    } catch (error) {
      _message('Cadangan gagal dibuat: $error', isError: true);
      return false;
    }
  }

  bool get _hasCurrentData =>
      _data.businessName != 'PocketR' ||
      _data.tagline.isNotEmpty ||
      _data.logo.isNotEmpty ||
      _data.zakatPct != 2.5 ||
      _data.ppnPct != 11 ||
      _data.targetRevenue != 0 ||
      _data.stockWarningThreshold != 5 ||
      _data.products.isNotEmpty ||
      _data.materials.isNotEmpty ||
      _data.sales.isNotEmpty ||
      _data.expenses.isNotEmpty ||
      _data.paid.isNotEmpty ||
      _data.shopeeProductMappings.isNotEmpty ||
      _data.owners.asMap().entries.any(
        (entry) =>
            entry.key >= 4 ||
            entry.value.id != 'o${entry.key + 1}' ||
            entry.value.name != 'Pemilik ${entry.key + 1}' ||
            entry.value.pct != 25,
      );

  Future<String?> _confirmReplaceCurrentFile(
    String fileName, {
    required bool currentAlreadySaved,
  }) async => showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (dialogContext, animation, secondaryAnimation) => Center(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: _FrostedSurface(
              borderRadius: BorderRadius.circular(26),
              tintColor: _popupTintColor,
              tintOpacity: _popupTintOpacity,
              padding: const EdgeInsets.all(24),
              blurSigma: 18,
              prominentShadow: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppText(
                    'Ganti file yang sedang dibuka?',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 18,
                      height: 1.25,
                      letterSpacing: -.1,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppText(
                    currentAlreadySaved
                        ? 'File saat ini sudah disimpan. Data yang sedang '
                              'dibuka akan diganti dengan "$fileName".'
                        : 'Data yang sedang dibuka akan diganti dengan '
                              '"$fileName". Simpan dulu jika ingin '
                              'mempertahankannya.',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 14,
                      height: 1.45,
                      fontWeight: FontWeight.w400,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ImportDialogPill(
                          label: 'Batal',
                          labelOffset: -1,
                          onPressed: () =>
                              Navigator.pop(dialogContext, 'cancel'),
                        ),
                        if (!currentAlreadySaved)
                          _ImportDialogPill(
                            label: 'Buka tanpa menyimpan',
                            danger: true,
                            labelOffset: -1,
                            onPressed: () =>
                                Navigator.pop(dialogContext, 'discard'),
                          ),
                        _ImportDialogPill(
                          label: currentAlreadySaved
                              ? 'Buka file'
                              : 'Simpan & buka',
                          blue: true,
                          labelOffset: -1,
                          onPressed: () => Navigator.pop(
                            dialogContext,
                            currentAlreadySaved ? 'discard' : 'save',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (context, animation, secondaryAnimation, child) =>
        _normalDialogTransition(animation, child),
  );

  Future<bool> _saveCurrentBackupBeforeReplacement() async {
    final path = _openedBackupFilePath;
    if (path == null) return _backup();
    try {
      final bytes = await _createBackupBytes();
      await writeOverwriteBackup(path, bytes);
      _message('File yang sedang dibuka berhasil disimpan.');
      return true;
    } catch (error) {
      _message('File yang sedang dibuka gagal disimpan: $error', isError: true);
      return false;
    }
  }

  Future<void> _backupAllData({
    void Function(String message, {bool isError, bool isLoading})? onStatus,
  }) async {
    try {
      final fileName =
          'pocketr-lengkap-${_backupDateStamp(DateTime.now())}.pcktr';
      onStatus?.call(
        localizeAppText('Pilih lokasi cadangan lengkap PocketR...'),
        isLoading: true,
      );
      String? path;
      if (Platform.isAndroid) {
        final notesJson = await _readNotesJsonForBackup();
        final bytes = await createFullBackupBytesInBackground(
          _data,
          notesJson: notesJson,
        );
        if (!mounted) return;
        path = await _saveFileWithExtension(
          context: context,
          dialogTitle: localizeAppText('Simpan cadangan lengkap PocketR'),
          fileName: fileName,
          allowedExtensions: ['pcktr'],
          bytes: bytes,
        );
      } else {
        path = await _pickSavePath(
          context: context,
          dialogTitle: localizeAppText('Simpan cadangan lengkap PocketR'),
          fileName: fileName,
          allowedExtensions: ['pcktr'],
        );
        if (path == null) {
          onStatus?.call('', isLoading: false);
          return;
        }
        onStatus?.call('Membuat cadangan lengkap PocketR...', isLoading: true);
        _message('Membuat cadangan lengkap PocketR...');
        final notesJson = await _readNotesJsonForBackup();
        final bytes = await createFullBackupBytesInBackground(
          _data,
          notesJson: notesJson,
        );
        if (!mounted) return;
        await File(path).writeAsBytes(bytes, flush: true);
      }
      if (path == null) {
        onStatus?.call('', isLoading: false);
        return;
      }
      onStatus?.call(
        'Cadangan lengkap beserta foto berhasil disimpan.',
        isLoading: false,
      );
      _message('Cadangan lengkap beserta foto berhasil disimpan.');
    } catch (error) {
      onStatus?.call(
        'Cadangan lengkap gagal dibuat: $error',
        isError: true,
        isLoading: false,
      );
      _message('Cadangan lengkap gagal dibuat: $error', isError: true);
    }
  }

  Future<Uint8List> _createBackupBytes() async {
    final notesJson = await _readNotesJsonForBackup();
    return createBackupBytes(_data, notesJson: notesJson);
  }

  Future<void> _recordRecentBackupPath(String path) async {
    if (path.isEmpty ||
        path.startsWith('content://') ||
        (Platform.isAndroid && path.contains(':'))) {
      return;
    }
    try {
      final normalizedPath = p.normalize(p.absolute(path));
      final comparisonPath = Platform.isWindows
          ? normalizedPath.toLowerCase()
          : normalizedPath;
      final recentPaths = [
        normalizedPath,
        ..._recentBackupPaths.where((recentPath) {
          final recentComparisonPath = Platform.isWindows
              ? p.normalize(p.absolute(recentPath)).toLowerCase()
              : p.normalize(p.absolute(recentPath));
          return recentComparisonPath != comparisonPath;
        }),
      ].take(12).toList();
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setStringList(
        _recentBackupPathsStorageKey,
        recentPaths,
      )) {
        throw StateError('Riwayat berkas gagal disimpan.');
      }
      if (mounted) setState(() => _recentBackupPaths = recentPaths);
    } catch (error) {
      _message('Riwayat berkas gagal disimpan: $error', isError: true);
    }
  }

  void _configureAutoSaveTimer({bool saveImmediately = false}) {
    _autoSaveTimer?.cancel();
    final directory = _autoSaveDirectory;
    if (!mounted ||
        !_autoSaveEnabled ||
        directory == null ||
        directory.isEmpty) {
      return;
    }
    if (saveImmediately) unawaited(_runAutoSave());
    _autoSaveTimer = Timer.periodic(
      Duration(minutes: _autoSaveIntervalMinutes),
      (_) => unawaited(_runAutoSave()),
    );
  }

  Future<void> _runAutoSave() async {
    final directoryPath = _autoSaveDirectory;
    if (!mounted ||
        !_autoSaveEnabled ||
        _autoSaveInProgress ||
        directoryPath == null ||
        directoryPath.isEmpty ||
        !_hasCurrentData) {
      return;
    }
    _autoSaveInProgress = true;
    try {
      final directory = Directory(directoryPath);
      if (!await directory.exists()) {
        throw FileSystemException(
          'Direktori auto-save tidak ditemukan.',
          directoryPath,
        );
      }
      final bytes = await _createBackupBytes();
      if (!mounted ||
          !_autoSaveEnabled ||
          _autoSaveDirectory != directoryPath) {
        return;
      }
      await writeOverwriteBackup(
        p.join(directoryPath, 'pocketr-autosave.pcktr'),
        bytes,
      );
      _autoSaveErrorNotified = false;
      if (mounted) {
        setState(() {
          _autoSaveLastSavedAt = DateTime.now();
          _autoSaveLastError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _autoSaveLastError = error.toString());
        if (!_autoSaveErrorNotified) {
          _message('Auto-save gagal: $error', isError: true);
        }
      }
      _autoSaveErrorNotified = true;
    } finally {
      _autoSaveInProgress = false;
    }
  }

  Future<void> _selectAutoSaveDirectory() async {
    try {
      // A missing folder makes the native picker fail, so start from the
      // nearest existing ancestor instead.
      String? initialDirectory = _autoSaveDirectory;
      if (initialDirectory != null && initialDirectory.isNotEmpty) {
        var current = Directory(initialDirectory);
        while (!current.existsSync() && current.parent.path != current.path) {
          current = current.parent;
        }
        initialDirectory = current.existsSync() ? current.path : null;
      } else {
        initialDirectory = null;
      }
      final directory = await _withOutsideDismissedPicker(
        () => FilePicker.platform.getDirectoryPath(
          dialogTitle: localizeAppText('Pilih direktori auto-save PocketR'),
          initialDirectory: initialDirectory,
          lockParentWindow: true,
        ),
      );
      if (directory == null) return;
      if (directory.isEmpty || !await Directory(directory).exists()) {
        throw FileSystemException(
          'Direktori yang dipilih tidak dapat diakses.',
          directory,
        );
      }
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(_autoSaveDirectoryStorageKey, directory)) {
        throw StateError('Direktori auto-save gagal disimpan.');
      }
      if (!mounted) return;
      setState(() {
        _autoSaveDirectory = directory;
        _autoSaveLastError = null;
      });
      _autoSaveErrorNotified = false;
      if (_autoSaveEnabled) {
        _configureAutoSaveTimer();
        await _runAutoSave();
      }
    } catch (error) {
      _message('Direktori auto-save gagal dipilih: $error', isError: true);
    }
  }

  Future<void> _setAutoSaveEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setBool(_autoSaveEnabledStorageKey, enabled)) {
        throw StateError('Pengaturan auto-save gagal disimpan.');
      }
      if (!mounted) return;
      setState(() {
        _autoSaveEnabled = enabled;
        if (!enabled) _autoSaveLastError = null;
      });
      if (enabled) {
        _autoSaveErrorNotified = false;
        _configureAutoSaveTimer();
        await _runAutoSave();
      } else {
        _autoSaveTimer?.cancel();
        _autoSaveTimer = null;
      }
    } catch (error) {
      _message('Pengaturan auto-save gagal diubah: $error', isError: true);
    }
  }

  Future<void> _setAutoSaveInterval(int minutes) async {
    if (!_autoSaveIntervals.contains(minutes)) {
      throw ArgumentError.value(minutes, 'minutes', 'Interval tidak tersedia.');
    }
    final previousInterval = _autoSaveIntervalMinutes;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setInt(_autoSaveIntervalStorageKey, minutes)) {
        throw StateError('Interval auto-save gagal disimpan.');
      }
      if (!mounted) return;
      setState(() => _autoSaveIntervalMinutes = minutes);
      if (_autoSaveEnabled) _configureAutoSaveTimer();
    } catch (error) {
      if (mounted) setState(() => _autoSaveIntervalMinutes = previousInterval);
      _message('Interval auto-save gagal diubah: $error', isError: true);
    }
  }

  Future<void> _setLanguageCode(String languageCode) async {
    if (languageCode != 'id' && languageCode != 'en') {
      throw ArgumentError.value(languageCode, 'languageCode');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(appLanguagePreferenceKey, languageCode)) {
        throw StateError('Bahasa aplikasi gagal disimpan.');
      }
      if (!mounted) return;
      setState(() => _languageCode = languageCode);
      appLanguageCode.value = languageCode;
    } catch (error) {
      _message('Bahasa aplikasi gagal disimpan: $error', isError: true);
    }
  }

  Future<void> _archiveLegacyJsonBackup(String name, Uint8List bytes) async {
    final directory = Directory(
      p.join(
        (await FinanceSqliteStore.instance.supportDirectory()).path,
        'legacy_backup',
      ),
    );
    await directory.create(recursive: true);
    final basename = p.basenameWithoutExtension(name);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final archivedFile = File(p.join(directory.path, '$basename-$stamp.json'));
    await archivedFile.writeAsBytes(bytes, flush: true);
    final archivedBytes = archivedFile.readAsBytesSync();
    if (!_bytesEqual(archivedBytes, bytes)) {
      throw FileSystemException(
        'Verifikasi arsip JSON lama gagal.',
        archivedFile.path,
      );
    }
  }

  Future<void> _saveApplicationImage(
    String key,
    String source,
    Uint8List? bytes,
  ) async {
    if (bytes == null) {
      await LocalFileArchive.instance.deleteApplicationImage(key);
      return;
    }
    final separator = source.indexOf(',');
    final mimeEnd = source.indexOf(';');
    if (!source.startsWith('data:') ||
        separator < 0 ||
        mimeEnd < 5 ||
        mimeEnd > separator) {
      throw const FormatException('Format foto internal tidak valid.');
    }
    final mime = source.substring(5, mimeEnd);
    await LocalFileArchive.instance.saveApplicationImage(
      key: key,
      mime: mime,
      bytes: bytes,
    );
  }

  Future<void> _hydrateApplicationImages(FinanceData data) async {
    Future<String> restoreImage(String key, String source) async {
      if (source.startsWith('data:')) {
        final separator = source.indexOf(',');
        final mimeEnd = source.indexOf(';');
        if (separator < 0 || mimeEnd < 5 || mimeEnd > separator) {
          throw const FormatException('Format foto tersimpan tidak valid.');
        }
        final bytes = base64Decode(source.substring(separator + 1));
        await LocalFileArchive.instance.saveApplicationImage(
          key: key,
          mime: source.substring(5, mimeEnd),
          bytes: bytes,
        );
        return source;
      }
      final image = await LocalFileArchive.instance.applicationImage(key);
      return image == null
          ? ''
          : 'data:${image.mime};base64,${base64Encode(image.bytes)}';
    }

    data.logo = await restoreImage('profile_logo', data.logo);
    for (final product in data.products) {
      product.img = await restoreImage('product:${product.id}', product.img);
    }
  }

  List<ArchivedFile> _archivedFilesFromBackup(Object? decoded) {
    if (decoded is! Map<String, dynamic> || decoded['files'] == null) {
      return [];
    }
    final files = decoded['files'];
    if (files is! List) {
      throw const FormatException('Daftar berkas cadangan tidak valid.');
    }
    return files.map((file) {
      if (file is! Map) {
        throw const FormatException('Metadata berkas cadangan tidak valid.');
      }
      return ArchivedFile.fromJson(Map<String, dynamic>.from(file));
    }).toList();
  }

  Future<void> _drainDesktopFileOpens() async {
    if (!mounted || _loading || _drainingDesktopFileOpens) return;
    _drainingDesktopFileOpens = true;
    try {
      while (mounted && !_loading && _pendingDesktopFileOpens.isNotEmpty) {
        final path = _pendingDesktopFileOpens.removeAt(0);
        await _restore(filePath: path, autoSaveCurrent: true);
      }
    } finally {
      _drainingDesktopFileOpens = false;
    }
  }

  Future<void> _restore({
    bool closeSettingsOnSuccess = false,
    String? filePath,
    bool autoSaveCurrent = false,
  }) async {
    try {
      final String fileName;
      final Uint8List? bytes;
      String? sourcePath = filePath;
      if (filePath == null) {
        final result = await _withOutsideDismissedPicker(
          () => FilePicker.platform.pickFiles(
            dialogTitle: localizeAppText('Pilih berkas cadangan PocketR'),
            type: FileType.custom,
            allowedExtensions: ['pcktr', 'db', 'json'],
            withData: true,
            lockParentWindow: true,
          ),
        );
        if (result == null || result.files.isEmpty) return;
        final file = result.files.single;
        fileName = file.name;
        sourcePath = file.path;
        bytes =
            file.bytes ??
            (file.path == null ? null : await File(file.path!).readAsBytes());
      } else {
        fileName = p.basename(filePath);
        if (!await File(filePath).exists()) {
          _message(
            'Berkas tidak ditemukan di lokasi terakhir. Pilih Buka file baru '
            'atau pastikan lokasi berkas tersedia.',
            isError: true,
          );
          return;
        }
        bytes = await File(filePath).readAsBytes();
      }
      if (bytes == null) {
        throw const FormatException('Isi berkas tidak terbaca.');
      }
      final SqliteBackupContents? sqliteBackup = _isSqliteDatabase(bytes)
          ? await FinanceSqliteStore.readBackupBytes(bytes)
          : null;
      final FinanceData restored;
      final List<ArchivedFile> restoredFiles;
      if (sqliteBackup != null) {
        restored = sqliteBackup.data;
        restoredFiles = sqliteBackup.files;
      } else {
        final backupSource = utf8.decode(bytes, allowMalformed: false);
        final decodedBackup = jsonDecode(backupSource);
        restored = FinanceData.fromBackup(backupSource);
        restoredFiles = _archivedFilesFromBackup(decodedBackup);
      }
      if (_hasCurrentData) {
        if (!mounted) return;
        final automaticallySaved =
            autoSaveCurrent &&
            _openedBackupFilePath != null &&
            await _saveCurrentBackupBeforeReplacement();
        if (autoSaveCurrent &&
            _openedBackupFilePath != null &&
            !automaticallySaved) {
          return;
        }
        final decision = await _confirmReplaceCurrentFile(
          fileName,
          currentAlreadySaved: automaticallySaved,
        );
        if (decision == null || decision == 'cancel') return;
        if (decision == 'save' &&
            !automaticallySaved &&
            !await _saveCurrentBackupBeforeReplacement()) {
          return;
        }
      }
      if (sqliteBackup == null) {
        await _archiveLegacyJsonBackup(fileName, bytes);
      }
      await _hydrateApplicationImages(restored);
      if (!mounted) return;
      setState(() {
        _data = restored;
        _selectedProductId = null;
      });
      await LocalFileArchive.instance.addRestoredFiles(restoredFiles);
      if (!await _save()) return;
      // Catatan (sticky notes) di dalam berkas digabung ke catatan perangkat.
      await _mergeNotesFromBackup(sqliteBackup?.notesJson);
      _openedBackupFileName = _backupNameForOpenedFile(fileName);
      _openedBackupFilePath = Platform.isAndroid ? null : sourcePath;
      if (closeSettingsOnSuccess && mounted) Navigator.of(context).pop();
      _message('Berkas berhasil dibuka.');
      if (Platform.isAndroid) {
        try {
          final recentPath = await _writeRecentBackupCopy(bytes, fileName);
          await _recordRecentBackupPath(recentPath);
        } catch (error) {
          _message(
            'Berkas berhasil dibuka, tetapi riwayat berkas gagal diperbarui: $error',
            isError: true,
          );
        }
      } else if (sourcePath != null) {
        await _recordRecentBackupPath(sourcePath);
      }
    } catch (error) {
      _message('Pemulihan cadangan gagal: $error', isError: true);
    }
  }

  Future<void> _showSalesImportDialog() async {
    final selectedSalesFiles =
        await showGeneralDialog<({String platform, List<PlatformFile> files})>(
          context: context,
          barrierDismissible: true,
          barrierLabel: MaterialLocalizations.of(context)
              .modalBarrierDismissLabel,
          barrierColor: const Color(0x180f202c),
          transitionDuration: const Duration(milliseconds: 300),
          pageBuilder: (dialogContext, animation, secondaryAnimation) =>
              StatefulBuilder(
                builder: (context, _) {
                  Future<void> pickSalesFiles({
                    required String platform,
                    required String platformName,
                    required String filesHint,
                  }) async {
                    try {
                      _beginWindowTransition();
                      final FilePickerResult? result;
                      try {
                        result = await _withOutsideDismissedPicker(
                          () => FilePicker.platform.pickFiles(
                            dialogTitle: localizeAppText(
                              'Pilih dua berkas ekspor $platformName',
                            ),
                            type: FileType.custom,
                            allowedExtensions: ['xlsx'],
                            allowMultiple: true,
                            withData: true,
                            withReadStream: true,
                            lockParentWindow: true,
                          ),
                        );
                      } finally {
                        _finishWindowTransition();
                      }
                      if (result == null || result.files.isEmpty) return;
                      final pickedFiles = result.files;
                      if (pickedFiles.length != 2) {
                        _message(
                          'Pilih tepat 2 berkas: $filesHint.',
                          isError: true,
                        );
                        return;
                      }
                      if (!dialogContext.mounted) return;
                      Navigator.pop(dialogContext, (
                        platform: platform,
                        files: pickedFiles,
                      ));
                    } catch (error) {
                      _message(
                        'Berkas Excel $platformName gagal dipilih: $error',
                        isError: true,
                      );
                    }
                  }

                  Future<void> pickShopeeFiles() => pickSalesFiles(
                    platform: 'shopee',
                    platformName: 'Shopee',
                    filesHint:
                        'rincian pesanan selesai dan laporan saldo Shopee',
                  );

                  Future<void> pickTiktokFiles() => pickSalesFiles(
                    platform: 'tiktok',
                    platformName: 'TikTok',
                    filesHint:
                        'daftar pesanan selesai dan laporan penghasilan TikTok',
                  );

                  return Dialog(
                    backgroundColor: Colors.transparent,
                    insetPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 760,
                        maxHeight: (MediaQuery.sizeOf(context).height - 48)
                            .clamp(320.0, 900.0)
                            .toDouble(),
                      ),
                      child: _FrostedSurface(
                        borderRadius: BorderRadius.circular(28),
                        tintColor: _popupTintColor,
                        tintOpacity: _popupTintOpacity,
                        padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
                        blurSigma: 12,
                        prominentShadow: true,
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  const Expanded(
                                    child: AppText(
                                      'Impor penjualan dari Excel',
                                      style: TextStyle(
                                        color: _ink,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  _PopIconButton(
                                    tooltip: localizeAppText('Tutup'),
                                    onPressed: () =>
                                        Navigator.pop(dialogContext),
                                    style: IconButton.styleFrom(
                                      foregroundColor: _muted,
                                      backgroundColor: Colors.white.withValues(
                                        alpha: .5,
                                      ),
                                      minimumSize: const Size(32, 32),
                                      padding: EdgeInsets.zero,
                                    ),
                                    icon: const Icon(Icons.close, size: 17),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              const AppText(
                                'Pilih platform penjualan untuk impor. Saat ini format Shopee dan TikTok Shop tersedia; '
                                'platform lain akan menyusul karena format Excel berbeda.',
                                style: TextStyle(
                                  color: _muted,
                                  fontSize: 13,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 15),
                              if (Platform.isAndroid)
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _SalesPlatformCompactCard(
                                      title: 'Shopee',
                                      description: 'Pilih dua berkas ekspor: rincian pesanan selesai dan laporan saldo.',
                                      icon: Icons.shopping_bag_outlined,
                                      available: true,
                                      accent: const Color(0xffee6f35),
                                      action: _ImportDialogPill(
                                        icon: Icons.folder_open_outlined,
                                        label: 'Pilih 2 berkas',
                                        labelOffset: 0,
                                        onPressed: pickShopeeFiles,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    _SalesPlatformCompactCard(
                                      title: 'TikTok Shop',
                                      description: 'Pilih dua berkas ekspor: daftar pesanan selesai dan laporan penghasilan.',
                                      icon: Icons.music_note_rounded,
                                      available: true,
                                      accent: _ink,
                                      action: _ImportDialogPill(
                                        icon: Icons.folder_open_outlined,
                                        label: 'Pilih 2 berkas',
                                        labelOffset: 0,
                                        onPressed: pickTiktokFiles,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    const _SalesPlatformCompactCard(
                                      title: 'Tokopedia',
                                      icon: Icons.storefront_outlined,
                                      available: false,
                                      accent: _green,
                                    ),
                                    const SizedBox(height: 8),
                                    const _SalesPlatformCompactCard(
                                      title: 'Lazada',
                                      icon: Icons.local_mall_outlined,
                                      available: false,
                                      accent: _orange,
                                    ),
                                  ],
                                )
                              else
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final columns = constraints.maxWidth >= 520
                                        ? 2
                                        : 1;
                                    final gap = 12.0;
                                    final cardWidth =
                                        (constraints.maxWidth -
                                            gap * (columns - 1)) /
                                        columns;
                                    return Wrap(
                                      spacing: gap,
                                      runSpacing: gap,
                                      children: [
                                        SizedBox(
                                          width: cardWidth,
                                          height: 210,
                                          child: _SalesPlatformCard(
                                            title: 'Shopee',
                                            description: 'Pilih dua berkas ekspor: rincian pesanan selesai dan laporan saldo.',
                                            icon: Icons.shopping_bag_outlined,
                                            available: true,
                                            accent: const Color(0xffee6f35),
                                            action: _ImportDialogPill(
                                              icon: Icons.folder_open_outlined,
                                              label: 'Pilih 2 berkas',
                                              labelOffset: 0,
                                              onPressed: pickShopeeFiles,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: cardWidth,
                                          height: 210,
                                          child: _SalesPlatformCard(
                                            title: 'TikTok Shop',
                                            description: 'Pilih dua berkas ekspor: daftar pesanan selesai dan laporan penghasilan.',
                                            icon: Icons.music_note_rounded,
                                            available: true,
                                            accent: _ink,
                                            action: _ImportDialogPill(
                                              icon: Icons.folder_open_outlined,
                                              label: 'Pilih 2 berkas',
                                              labelOffset: 0,
                                              onPressed: pickTiktokFiles,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: cardWidth,
                                          height: 210,
                                          child: _SalesPlatformCard(
                                            title: 'Tokopedia',
                                            description: 'Format berkas Tokopedia berbeda dan dukungan impor sedang disiapkan.',
                                            icon: Icons.storefront_outlined,
                                            available: false,
                                            accent: _green,
                                            action: const _ImportDialogPill(
                                              icon: Icons.schedule_outlined,
                                              label: 'Segera hadir',
                                              labelOffset: 0,
                                              onPressed: null,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: cardWidth,
                                          height: 210,
                                          child: _SalesPlatformCard(
                                            title: 'Lazada',
                                            description: 'Format berkas Lazada berbeda dan dukungan impor sedang disiapkan.',
                                            icon: Icons.local_mall_outlined,
                                            available: false,
                                            accent: _orange,
                                            action: const _ImportDialogPill(
                                              icon: Icons.schedule_outlined,
                                              label: 'Segera hadir',
                                              labelOffset: 0,
                                              onPressed: null,
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              const SizedBox(height: 12),
                              if (Platform.isAndroid)
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: .34),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: .58,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const Row(
                                        children: [
                                          Icon(
                                            Icons.table_view_outlined,
                                            color: _blue,
                                            size: 18,
                                          ),
                                          SizedBox(width: 8),
                                          Expanded(
                                            child: AppText(
                                              'Template input manual',
                                              style: TextStyle(
                                                color: _ink,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      const Padding(
                                        padding: EdgeInsets.only(left: 26),
                                        child: AppText(
                                          'Lembar pencatatan umum, bukan format ekspor platform.',
                                          style: TextStyle(
                                            color: _muted,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        alignment: WrapAlignment.end,
                                        children: [
                                          _ImportDialogPill(
                                            icon: Icons.download_outlined,
                                            label: 'Unduh template',
                                            labelOffset: 0,
                                            onPressed: _downloadSalesTemplate,
                                          ),
                                          _ImportDialogPill(
                                            icon: Icons.upload_file_outlined,
                                            label: 'Impor Excel',
                                            labelOffset: 0,
                                            blue: true,
                                            onPressed: () =>
                                                _importManualSalesExcel(
                                                  context,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: .34),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: .58,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.table_view_outlined,
                                        color: _blue,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            AppText(
                                              'Template input manual',
                                              style: TextStyle(
                                                color: _ink,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            SizedBox(height: 2),
                                            AppText(
                                              'Lembar pencatatan umum, bukan format ekspor platform.',
                                              style: TextStyle(
                                                color: _muted,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        alignment: WrapAlignment.end,
                                        children: [
                                          _ImportDialogPill(
                                            icon: Icons.download_outlined,
                                            label: 'Unduh template',
                                            labelOffset: 0,
                                            onPressed: _downloadSalesTemplate,
                                          ),
                                          _ImportDialogPill(
                                            icon: Icons.upload_file_outlined,
                                            label: 'Impor Excel',
                                            labelOffset: 0,
                                            blue: true,
                                            onPressed: () =>
                                                _importManualSalesExcel(
                                                  context,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          transitionBuilder: (context, animation, secondaryAnimation, child) =>
              _normalDialogTransition(animation, child),
        );
    if (!mounted || selectedSalesFiles == null) return;
    if (selectedSalesFiles.platform == 'tiktok') {
      await _importTiktokSalesExcel(selectedSalesFiles.files);
    } else {
      await _importShopeeSalesExcel(selectedSalesFiles.files);
    }
  }

  Future<void> _downloadSalesTemplate() async {
    try {
      final path = await _saveFileWithExtension(
        context: context,
        dialogTitle: localizeAppText('Simpan templat impor Excel'),
        fileName: 'pocketr-template-penjualan.xlsx',
        allowedExtensions: ['xlsx'],
        bytes: Uint8List.fromList(
          createSalesTemplateBytes(languageCode: appLanguageCode.value),
        ),
      );
      if (path != null) _message('Template Excel berhasil disimpan.');
    } catch (error) {
      _message('Template Excel gagal dibuat: $error', isError: true);
    }
  }

  Future<void> _importManualSalesExcel(
    BuildContext salesImportDialogContext,
  ) async {
    try {
      final result = await _withOutsideDismissedPicker(
        () => FilePicker.platform.pickFiles(
          dialogTitle: localizeAppText('Pilih template penjualan manual'),
          type: FileType.custom,
          allowedExtensions: ['xlsx'],
          withData: true,
          lockParentWindow: true,
        ),
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes =
          file.bytes ??
          (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null || bytes.isEmpty) {
        throw FormatException('Isi berkas "${file.name}" tidak terbaca.');
      }

      final importedRows = await compute(parseManualSalesWorkbook, bytes);
      String normalizeProductName(String value) =>
          value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      final productsByName = <String, Product>{};
      final existingProductIds = <String>{};
      for (final product in _data.products) {
        productsByName.putIfAbsent(
          normalizeProductName(product.name),
          () => Product.fromJson(product.toJson()),
        );
        existingProductIds.add(product.id);
      }
      final newProductIds = <String>{};
      final newProductDetails = <String>[];
      final newVariantDetails = <String>[];
      for (final row in importedRows) {
        // Platform Manual (jasa, dll.) tidak membuat produk di katalog.
        if (row.platform == 'manual') continue;
        final productKey = normalizeProductName(row.productName);
        var product = productsByName[productKey];
        if (product == null) {
          product = Product(name: row.productName);
          productsByName[productKey] = product;
          newProductIds.add(product.id);
          newProductDetails.add(product.name);
        }
        for (final entry
            in row.variant
                .split('/')
                .map((part) => part.trim())
                .where((part) => part.isNotEmpty)
                .indexed) {
          final variant = entry.$2;
          final normalizedVariant = variant.toLowerCase();
          if (product.colors.any(
                (color) => color.toLowerCase() == normalizedVariant,
              ) ||
              product.sizes.any(
                (size) => size.toLowerCase() == normalizedVariant,
              ) ||
              product.variants.any(
                (item) => item.toLowerCase() == normalizedVariant,
              )) {
            continue;
          }
          switch (entry.$1) {
            case 0:
              product.colors.add(variant);
            case 1:
              product.sizes.add(variant);
            default:
              product.variants.add(variant);
          }
          newVariantDetails.add('${product.name} · $variant');
        }
      }

      String saleKey(Sale sale) =>
          '${sale.platform}|${sale.orderNo}|${sale.productId}|'
          '${sale.platform == 'manual' ? sale.productName : ''}|'
          '${sale.variant}|${sale.date}';
      final known = <String>{
        for (final sale in _data.sales)
          if (sale.orderNo.trim().isNotEmpty) saleKey(sale),
      };
      final additions = <Sale>[];
      final duplicateDetails = <String>[];
      var duplicates = 0;
      for (final row in importedRows) {
        if (row.platform == 'manual') {
          final manualSale = Sale(
            date: row.date,
            platform: 'manual',
            productId: '',
            productName: row.productName,
            qty: row.qty,
            orderNo: row.orderNo,
            received: row.amountReceived,
            hpp: row.hppPerUnit ?? 0,
          );
          if (manualSale.orderNo.trim().isNotEmpty &&
              !known.add(saleKey(manualSale))) {
            duplicates++;
            duplicateDetails.add(
              'Pesanan ${manualSale.orderNo}\n'
              '${manualSale.productName} · Qty ${formatNumber(manualSale.qty)}',
            );
            continue;
          }
          additions.add(manualSale);
          continue;
        }
        final product = productsByName[normalizeProductName(row.productName)]!;
        final variantParts = row.variant
            .split('/')
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty)
            .toList();
        final sale = Sale(
          date: row.date,
          platform: row.platform,
          productId: product.id,
          productName: product.name,
          qty: row.qty,
          orderNo: row.orderNo,
          received: row.amountReceived,
          hpp: row.hppPerUnit ?? _data.productHpp(product),
          color: variantParts.isEmpty ? '' : variantParts.first,
          size: variantParts.length < 2 ? '' : variantParts[1],
          other: variantParts.length < 3
              ? ''
              : variantParts.skip(2).join(' / '),
        );
        if (sale.orderNo.trim().isNotEmpty && !known.add(saleKey(sale))) {
          duplicates++;
          duplicateDetails.add(
            'Pesanan ${sale.orderNo}\n'
            '${sale.productName}${sale.variant.isEmpty ? '' : ' · ${sale.variant}'}'
            ' · Qty ${formatNumber(sale.qty)}',
          );
          continue;
        }
        additions.add(sale);
      }
      final hasCatalogChanges =
          newProductIds.isNotEmpty || newVariantDetails.isNotEmpty;
      if (additions.isEmpty && !hasCatalogChanges) {
        _message(
          duplicates > 0
              ? 'Semua baris sudah tercatat; $duplicates duplikat dilewati.'
              : 'Tidak ada penjualan baru untuk diimpor.',
        );
        return;
      }

      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        barrierColor: const Color(0x180f202c),
        builder: (context) {
          // Android: sesuaikan dengan padding AlertDialog (inset 16 + isi 24)
          final dialogWidth =
              (MediaQuery.sizeOf(context).width -
                      (Platform.isAndroid ? 80 : 48))
                  .clamp(280.0, 620.0)
                  .toDouble();
          final metricColumns = Platform.isAndroid
              ? 2
              : dialogWidth >= 520
              ? 3
              : dialogWidth >= 360
              ? 2
              : 1;
          final metricWidth =
              (dialogWidth - 8 * (metricColumns - 1)) / metricColumns;
          final addedSaleDetails = additions.map((sale) {
            final variant = sale.variant.isEmpty ? '' : ' · ${sale.variant}';
            return '${sale.productName}$variant · Qty ${formatNumber(sale.qty)}'
                ' · ${sale.date} · ${formatMoney(sale.received)}';
          }).toList();
          final importNote = newProductDetails.isEmpty
              ? ''
              : 'Produk baru belum memiliki bahan/HPP. HPP penjualan awal Rp0; '
                    'lengkapi HPP di katalog setelah impor.';

          Future<void> showImportDetails(
            String title,
            String description,
            List<String> entries,
          ) async {
            final detailsWidth = (dialogWidth - 40)
                .clamp(220.0, 520.0)
                .toDouble();
            final detailsHeight = (MediaQuery.sizeOf(context).height * .48)
                .clamp(140.0, 420.0)
                .toDouble();
            await showDialog<void>(
              context: context,
              barrierColor: const Color(0x180f202c),
              builder: (detailsContext) => AlertDialog(
                title: AppText(title),
                content: SizedBox(
                  width: detailsWidth,
                  height: detailsHeight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        description,
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: entries.isEmpty
                            ? const Center(
                                child: AppText(
                                  'Tidak ada data pada bagian ini.',
                                  style: TextStyle(color: _muted),
                                ),
                              )
                            : !Platform.isAndroid
                            ? DesktopSmoothScroll(
                                builder: (context, controller, wrapChild) =>
                                    ListView.builder(
                                      controller: controller,
                                      itemCount: entries.length,
                                      itemBuilder: (context, index) => wrapChild(
                                        Padding(
                                          padding: EdgeInsets.only(
                                            bottom: index == entries.length - 1
                                                ? 0
                                                : 6,
                                          ),
                                          child: Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: _blue.withValues(
                                                alpha: .07,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: SelectableText(
                                              entries[index],
                                              style: const TextStyle(
                                                color: _ink,
                                                fontSize: 12,
                                                height: 1.4,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                              )
                            : ListView.separated(
                                itemCount: entries.length,
                                separatorBuilder: (context, index) =>
                                    const SizedBox(height: 6),
                                itemBuilder: (context, index) => Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: _blue.withValues(alpha: .07),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: SelectableText(
                                    entries[index],
                                    style: const TextStyle(
                                      color: _ink,
                                      fontSize: 12,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  _PopTextButton(
                    onPressed: () => Navigator.pop(detailsContext),
                    child: const AppText('Tutup'),
                  ),
                ],
              ),
            );
          }

          Widget metricCard(
            String label,
            int value,
            IconData icon, {
            Color color = _blue,
            required VoidCallback onTap,
          }) => SizedBox(
            width: metricWidth,
            height: 72,
            child: Tooltip(
              message: localizeAppText('Klik untuk melihat detail: $label'),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onTap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .38),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .62),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(icon, color: color, size: 19),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(
                                '$value',
                                style: TextStyle(
                                  color: color,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              AppText(
                                label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 11,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );

          return AlertDialog(
            insetPadding: Platform.isAndroid
                ? const EdgeInsets.symmetric(horizontal: 16, vertical: 24)
                : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
            title: const AppText('Konfirmasi impor manual'),
            content: SizedBox(
              width: dialogWidth,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .68,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Tooltip(
                        message: localizeAppText(
                          'Klik untuk melihat daftar penjualan',
                        ),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () => showImportDetails(
                              'Penjualan siap diimpor',
                              'Rincian setiap baris penjualan yang akan ditambahkan.',
                              addedSaleDetails,
                            ),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                color: _blue.withValues(alpha: .09),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: _blue.withValues(alpha: .14),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: _blue.withValues(alpha: .13),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.receipt_long_outlined,
                                      color: _blue,
                                      size: 21,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        AppText(
                                          '${additions.length} baris penjualan',
                                          style: const TextStyle(
                                            color: _ink,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        const AppText(
                                          'Siap ditambahkan dari template manual.',
                                          style: TextStyle(
                                            color: _muted,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          metricCard(
                            'Produk baru',
                            newProductDetails.length,
                            Icons.inventory_2_outlined,
                            onTap: () => showImportDetails(
                              'Produk baru',
                              'Produk dari Excel yang belum ada di katalog dan akan ditambahkan.',
                              newProductDetails,
                            ),
                          ),
                          metricCard(
                            'Varian baru',
                            newVariantDetails.length,
                            Icons.palette_outlined,
                            onTap: () => showImportDetails(
                              'Varian baru',
                              'Varian dari Excel yang belum ada di katalog dan akan ditambahkan.',
                              newVariantDetails,
                            ),
                          ),
                          metricCard(
                            'Duplikat',
                            duplicates,
                            Icons.content_copy_outlined,
                            color: duplicates > 0 ? _orange : _muted,
                            onTap: () => showImportDetails(
                              'Duplikat',
                              'Baris berikut sudah tercatat sebelumnya dan tidak akan ditambahkan lagi.',
                              duplicateDetails,
                            ),
                          ),
                        ],
                      ),
                      if (importNote.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _orange.withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.info_outline,
                                color: _orange,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: AppText(
                                  importNote,
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              _PopTextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const AppText('Batal'),
              ),
              _PopFilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const AppText('Impor'),
              ),
            ],
          );
        },
      );
      if (!mounted || confirmed != true) return;
      final productsToAdd = productsByName.values
          .where((product) => newProductIds.contains(product.id))
          .toList();
      final productUpdates = <(Product, Product)>[];
      for (final product in productsByName.values) {
        if (newProductIds.contains(product.id)) continue;
        if (!existingProductIds.contains(product.id)) {
          throw StateError('Produk "${product.name}" tidak lagi tersedia.');
        }
        final existingProduct = _data.products
            .where((item) => item.id == product.id)
            .firstOrNull;
        if (existingProduct == null) {
          throw StateError('Produk "${product.name}" tidak lagi tersedia.');
        }
        productUpdates.add((existingProduct, product));
      }
      setState(() {
        for (final update in productUpdates) {
          update.$1.colors
            ..clear()
            ..addAll(update.$2.colors);
          update.$1.sizes
            ..clear()
            ..addAll(update.$2.sizes);
          update.$1.variants
            ..clear()
            ..addAll(update.$2.variants);
        }
        _data.products.addAll(productsToAdd);
        _data.sales.addAll(additions);
        if (additions.isNotEmpty) {
          _month = additions.last.date.substring(0, 7);
        }
      });
      _resetProductPickerAfterImport();
      if (!await _save()) return;
      if (!mounted) return;
      if (salesImportDialogContext.mounted) {
        Navigator.pop(salesImportDialogContext);
      }
      if (additions.isEmpty) {
        _message('Katalog produk berhasil diperbarui.');
      } else {
        final importDetails = <String>[
          if (newProductDetails.isNotEmpty)
            '${newProductDetails.length} produk baru ditambahkan.',
          if (newVariantDetails.isNotEmpty)
            '${newVariantDetails.length} varian baru ditambahkan.',
          if (newProductDetails.isNotEmpty)
            'HPP produk baru Rp0; lengkapi di katalog.',
          if (duplicates > 0) '$duplicates duplikat dilewati.',
        ];
        _message(
          '${additions.length} penjualan manual berhasil diimpor.'
          '${importDetails.isEmpty ? '' : ' ${importDetails.join(' ')}'}',
        );
      }
    } catch (error) {
      _message('Impor Excel manual gagal: $error', isError: true);
    }
  }

  Future<void> _exportExcel() async {
    try {
      final bytes = createFinanceExcelBytes(
        _data,
        _month,
        languageCode: appLanguageCode.value,
      );
      final path = await _saveFileWithExtension(
        context: context,
        dialogTitle: localizeAppText('Ekspor data PocketR ke Excel'),
        fileName: 'pocketr-data-$_month.xlsx',
        allowedExtensions: ['xlsx'],
        bytes: Uint8List.fromList(bytes),
      );
      if (path != null) _message('Data Excel berhasil diekspor.');
    } catch (error) {
      _message('Ekspor Excel gagal: $error', isError: true);
    }
  }

  Future<void> _exportImportReport(
    BuildContext context, {
    required String title,
    required String description,
    required List<List<Object?>> rows,
  }) async {
    try {
      final now = DateTime.now();
      final stamp =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final bytes = createImportReportBytes(
        title: title,
        description: description,
        headers: const [
          'No. pesanan',
          'Status',
          'Produk (SKU)',
          'Varian',
          'Qty',
          'Subtotal (Rp)',
          'Waktu pesanan dibuat',
          'Waktu diterima/selesai',
        ],
        rows: rows,
      );
      final path = await _saveFileWithExtension(
        context: context,
        dialogTitle: localizeAppText('Simpan daftar $title'),
        fileName: 'pocketr-status-belum-selesai-$stamp.xlsx',
        allowedExtensions: ['xlsx'],
        bytes: Uint8List.fromList(bytes),
      );
      if (path != null) _message('Daftar XLSX berhasil disimpan.');
    } catch (error) {
      _message('Gagal menyimpan XLSX: $error', isError: true);
    }
  }

  Future<void> _importShopeeSalesExcel(List<PlatformFile> files) async {
    try {
      if (files.length != 2) {
        throw const FormatException('Pilih kedua berkas ekspor Shopee.');
      }

      Future<List<List<List<String>>>> readSheets(PlatformFile file) =>
          _readImportWorkbook(file);

      String normalize(String value) => value
          .replaceAll('\ufeff', '')
          .toLowerCase()
          .replaceAll(RegExp('[^a-z0-9]'), '');
      String normalizeProductName(String value) =>
          value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

      final loadedSheets = <List<List<List<String>>>>[];
      for (final file in files) {
        loadedSheets.add(await readSheets(file));
      }

      ({List<List<String>> rows, int headerIndex})? findTable(
        List<String> requiredHeaders,
      ) {
        for (final sheets in loadedSheets) {
          for (final rows in sheets) {
            for (var index = 0; index < rows.length; index++) {
              final header = rows[index].map(normalize).toSet();
              if (requiredHeaders.every(header.contains)) {
                return (rows: rows, headerIndex: index);
              }
            }
          }
        }
        return null;
      }

      final orderTable = findTable([
        'nopesanan',
        'statuspesanan',
        'jumlah',
        'subtotalpesanan',
      ]);
      if (orderTable == null) {
        throw const FormatException(
          'Tidak menemukan lembar rincian pesanan selesai Shopee.',
        );
      }
      final balanceTable = findTable([
        'tipetransaksi',
        'nopesanan',
        'jenistransaksi',
        'jumlah',
        'status',
      ]);
      if (balanceTable == null) {
        throw const FormatException(
          'Tidak menemukan lembar laporan saldo Shopee.',
        );
      }

      Map<String, int> columnsFor(
        List<String> header, {
        required Map<String, List<String>> aliases,
      }) {
        final columns = <String, int>{};
        final normalizedHeader = header.map(normalize).toList();
        for (final entry in aliases.entries) {
          final index = normalizedHeader.indexWhere(
            (value) => entry.value.contains(value),
          );
          if (index >= 0) columns[entry.key] = index;
        }
        return columns;
      }

      final orderHeader = orderTable.rows[orderTable.headerIndex];
      final orderColumns = columnsFor(
        orderHeader,
        aliases: const {
          'order': ['nopesanan'],
          'status': ['statuspesanan'],
          'sku': ['sku', 'nomorreferensisku', 'referencesku', 'productsku'],
          'parentSku': ['skuinduk', 'parentsku'],
          'variant': ['namavariasi'],
          'qty': ['jumlah'],
          'returned': ['returnedquantity'],
          'subtotal': ['subtotalpesanan'],
          'created': ['waktupesanandibuat'],
        },
      );
      if (!orderColumns.containsKey('sku') &&
          !orderColumns.containsKey('parentSku')) {
        throw const FormatException(
          'Kolom SKU atau SKU Induk tidak ditemukan di berkas rincian pesanan selesai.',
        );
      }
      final dateColumnIndex = findShopeeOrderDateColumnIndex(orderHeader);
      if (dateColumnIndex == null) {
        throw const FormatException(
          'Kolom Waktu Pesanan Selesai tidak ditemukan.',
        );
      }
      orderColumns['date'] = dateColumnIndex;
      final balanceHeader = balanceTable.rows[balanceTable.headerIndex];
      final balanceColumns = columnsFor(
        balanceHeader,
        aliases: const {
          'transaction': ['tipetransaksi'],
          'order': ['nopesanan'],
          'direction': ['jenistransaksi'],
          'amount': ['jumlah'],
          'status': ['status'],
        },
      );

      String cell(List<String> row, Map<String, int> columns, String key) {
        final index = columns[key];
        return index == null || index >= row.length ? '' : row[index].trim();
      }

      String productTitleFromSku(List<String> row) {
        final sku = cell(row, orderColumns, 'sku');
        return sku.isNotEmpty ? sku : cell(row, orderColumns, 'parentSku');
      }

      double? parseAmount(String value) {
        var input = value.replaceAll(RegExp(r'[^0-9,.\-]'), '');
        if (input.isEmpty || input == '-') return null;
        final lastComma = input.lastIndexOf(',');
        final lastDot = input.lastIndexOf('.');
        if (lastComma >= 0 && lastDot >= 0) {
          if (lastComma > lastDot) {
            input = input.replaceAll('.', '').replaceFirst(',', '.');
          } else {
            input = input.replaceAll(',', '');
          }
        } else if (lastComma >= 0) {
          final decimals = input.length - lastComma - 1;
          input = decimals == 1 || decimals == 2
              ? input.replaceFirst(',', '.')
              : input.replaceAll(',', '');
        } else if (lastDot >= 0) {
          final decimals = input.length - lastDot - 1;
          input = decimals == 1 || decimals == 2
              ? input
              : input.replaceAll('.', '');
        }
        return double.tryParse(input);
      }

      double parseQuantity(String value) =>
          double.tryParse(value.replaceAll(',', '.')) ?? 0;

      String? parseDate(String value) {
        final dateInput = value.trim().split(RegExp(r'[ T]')).first;
        final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$')
            .firstMatch(dateInput);
        final local = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$')
            .firstMatch(dateInput);
        List<int>? parts;
        if (iso != null) {
          final year = iso[1];
          final month = iso[2];
          final day = iso[3];
          if (year == null || month == null || day == null) return null;
          parts = [int.parse(year), int.parse(month), int.parse(day)];
        } else if (local != null) {
          final day = local[1];
          final month = local[2];
          final year = local[3];
          if (year == null || month == null || day == null) return null;
          parts = [int.parse(year), int.parse(month), int.parse(day)];
        }
        if (parts == null) return null;
        final date = DateTime(parts[0], parts[1], parts[2]);
        if (date.year != parts[0] ||
            date.month != parts[1] ||
            date.day != parts[2]) {
          return null;
        }
        return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      }

      final productNamesByTitle = <String, String>{};
      final variantsByTitle = <String, Map<String, String>>{};
      final orderRows = orderTable.rows;
      for (
        var index = orderTable.headerIndex + 1;
        index < orderRows.length;
        index++
      ) {
        final row = orderRows[index];
        if (cell(row, orderColumns, 'order').isEmpty ||
            !(normalize(cell(row, orderColumns, 'status')) == 'selesai' ||
                normalize(cell(row, orderColumns, 'status'))
                    .startsWith('pesananditerima'))) {
          continue;
        }
        final qty =
            parseQuantity(cell(row, orderColumns, 'qty')) -
            parseQuantity(cell(row, orderColumns, 'returned'));
        final productTitle = productTitleFromSku(row);
        if (qty <= 0 || productTitle.isEmpty) continue;
        final titleKey = normalizeProductName(productTitle);
        productNamesByTitle.putIfAbsent(titleKey, () => productTitle);
        final productVariants = variantsByTitle.putIfAbsent(titleKey, () => {});
        final variants = cell(row, orderColumns, 'variant')
            .split('/')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList();
        for (final variant in variants) {
          productVariants.putIfAbsent(variant.toLowerCase(), () => variant);
        }
      }

      var newlyAddedProducts = 0;
      var newlyAddedColors = 0;
      final newProductDetails = <String>[];
      final newColorDetails = <String>[];
      final productsByTitle = <String, Product>{};
      final newProductIds = <String>{};
      for (final entry in productNamesByTitle.entries) {
        final existingProduct =
            _data.products
                .where((item) => normalizeProductName(item.name) == entry.key)
                .firstOrNull ??
            _data.products
                .where(
                  (item) =>
                      normalizeProductName(item.name) ==
                      normalizeProductName(entry.value),
                )
                .firstOrNull;
        final product = existingProduct == null
            ? Product(name: entry.value)
            : Product.fromJson(existingProduct.toJson());
        if (existingProduct == null) {
          newProductIds.add(product.id);
          newlyAddedProducts++;
          newProductDetails.add(product.name);
        }
        productsByTitle[entry.key] = product;
        for (final variant
            in variantsByTitle[entry.key]?.values ?? const <String>[]) {
          final lowerVariant = variant.toLowerCase();
          if (product.colors.any(
                (color) => color.toLowerCase() == lowerVariant,
              ) ||
              product.sizes.any((size) => size.toLowerCase() == lowerVariant)) {
            continue;
          }
          product.variants.removeWhere(
            (value) => value.toLowerCase() == lowerVariant,
          );
          product.colors.add(variant);
          newlyAddedColors++;
          newColorDetails.add('${product.name} · $variant');
        }
      }

      final incomeByOrder = <String, double>{};
      final balanceRows = balanceTable.rows;
      for (
        var index = balanceTable.headerIndex + 1;
        index < balanceRows.length;
        index++
      ) {
        final row = balanceRows[index];
        if (normalize(cell(row, balanceColumns, 'transaction')) !=
                'penghasilandaripesanan' ||
            normalize(cell(row, balanceColumns, 'direction')) !=
                'transaksimasuk' ||
            normalize(cell(row, balanceColumns, 'status')) !=
                'transaksiselesai') {
          continue;
        }
        final orderNo = cell(row, balanceColumns, 'order');
        final amount = parseAmount(cell(row, balanceColumns, 'amount'));
        if (orderNo.isEmpty || amount == null) continue;
        incomeByOrder.update(
          orderNo,
          (total) => total + amount,
          ifAbsent: () => amount,
        );
      }

      final linesByOrder = <String, List<_SalesImportLine>>{};
      final invalidOrders = <String>{};
      final invalidOrderDetails = <String, List<String>>{};
      final issues = <String>[];
      final ignoredStatusDetails = <String>[];
      final ignoredStatusRows = <List<Object?>>[];
      final returnedDetails = <String>[];
      var ignoredStatuses = 0;
      var returnedRows = 0;
      for (
        var index = orderTable.headerIndex + 1;
        index < orderRows.length;
        index++
      ) {
        final row = orderRows[index];
        final orderNo = cell(row, orderColumns, 'order');
        if (orderNo.isEmpty) continue;
        final status = cell(row, orderColumns, 'status');
        if (!(normalize(status) == 'selesai' ||
            normalize(status).startsWith('pesananditerima'))) {
          ignoredStatuses++;
          ignoredStatusRows.add([
            orderNo,
            status,
            productTitleFromSku(row),
            cell(row, orderColumns, 'variant'),
            parseQuantity(cell(row, orderColumns, 'qty')),
            parseAmount(cell(row, orderColumns, 'subtotal')),
            cell(row, orderColumns, 'created'),
            cell(row, orderColumns, 'date'),
          ]);
          ignoredStatusDetails.add(
            'Pesanan $orderNo · status ${status.isEmpty ? '(kosong)' : status}\n'
            '${productTitleFromSku(row)} · '
            'Qty ${cell(row, orderColumns, 'qty')}',
          );
          continue;
        }

        final excelRow = index + 1;
        final date = parseDate(cell(row, orderColumns, 'date'));
        final soldQty = parseQuantity(cell(row, orderColumns, 'qty'));
        final returnedQty = parseQuantity(cell(row, orderColumns, 'returned'));
        final qty = soldQty - returnedQty;
        if (qty <= 0) {
          returnedRows++;
          returnedDetails.add(
            'Pesanan $orderNo\n'
            '${productTitleFromSku(row)} · '
            'Terjual ${formatNumber(soldQty)} · Dikembalikan ${formatNumber(returnedQty)}',
          );
          continue;
        }
        final productTitle = productTitleFromSku(row);
        final product = productsByTitle[normalizeProductName(productTitle)];
        if (date == null ||
            soldQty <= 0 ||
            productTitle.isEmpty ||
            product == null) {
          invalidOrders.add(orderNo);
          final problem = date == null
              ? 'tanggal selesai tidak valid'
              : soldQty <= 0
              ? 'jumlah tidak valid'
              : productTitle.isEmpty
              ? 'SKU produk kosong'
              : 'SKU "$productTitle" tidak bisa ditambahkan ke katalog';
          invalidOrderDetails
              .putIfAbsent(orderNo, () => [])
              .add('Baris $excelRow: $problem.');
          if (issues.length < 8) {
            issues.add('Baris $excelRow: $problem.');
          }
          continue;
        }

        var color = '';
        var size = '';
        var other = '';
        final variant = cell(row, orderColumns, 'variant');
        var invalidVariant = false;
        for (final part in variant.split('/').map((value) => value.trim())) {
          if (part.isEmpty) continue;
          final colorMatch = product.colors
              .where((value) => value.toLowerCase() == part.toLowerCase())
              .firstOrNull;
          final sizeMatch = product.sizes
              .where((value) => value.toLowerCase() == part.toLowerCase())
              .firstOrNull;
          final otherMatch = product.variants
              .where((value) => value.toLowerCase() == part.toLowerCase())
              .firstOrNull;
          if (colorMatch != null) {
            color = colorMatch;
          } else if (sizeMatch != null) {
            size = sizeMatch;
          } else if (otherMatch != null) {
            other = otherMatch;
          } else {
            invalidVariant = true;
            final detail =
                'Baris $excelRow: varian "$part" belum ada di katalog.';
            invalidOrderDetails.putIfAbsent(orderNo, () => []).add(detail);
            if (issues.length < 8) {
              issues.add(detail);
            }
          }
        }
        if (invalidVariant) {
          invalidOrders.add(orderNo);
          continue;
        }

        final subtotal =
            parseAmount(cell(row, orderColumns, 'subtotal')) ?? 0.0;
        final weight = soldQty > 0
            ? (subtotal > 0 ? subtotal : qty) * qty / soldQty
            : 0.0;
        linesByOrder
            .putIfAbsent(orderNo, () => [])
            .add(
              _SalesImportLine(
                date: date,
                product: product,
                productName: productTitle,
                qty: qty,
                color: color,
                size: size,
                other: other,
                weight: weight,
              ),
            );
      }

      final known = _data.sales
          .map(
            (sale) =>
                '${sale.platform}|${sale.orderNo}|${sale.productId}|${sale.variant}|${sale.date}',
          )
          .toSet();
      final additionsByKey = <String, Sale>{};
      var missingBalanceOrders = 0;
      var duplicates = 0;
      var skippedInvalidOrders = invalidOrders.length;
      final missingBalanceDetails = <String>[];
      final duplicateDetails = <String>[];
      final skippedDetails = invalidOrderDetails.entries
          .map((entry) => 'Pesanan ${entry.key}\n${entry.value.join('\n')}')
          .toList();

      String describeLine(_SalesImportLine line) {
        final variant = [
          line.color,
          line.size,
          line.other,
        ].where((value) => value.isNotEmpty).join(' / ');
        return '${line.productName}'
            '${variant.isEmpty ? '' : ' · $variant'}'
            ' · Qty ${formatNumber(line.qty)}';
      }

      for (final entry in linesByOrder.entries) {
        final orderNo = entry.key;
        final lines = entry.value;
        final orderIncome = incomeByOrder[orderNo];
        if (orderIncome == null) {
          missingBalanceOrders++;
          missingBalanceDetails.add(
            'Pesanan $orderNo\n${lines.map(describeLine).join('\n')}',
          );
          continue;
        }
        if (invalidOrders.contains(orderNo)) {
          continue;
        }
        final totalWeight = lines.fold<double>(
          0,
          (total, line) => total + line.weight,
        );
        if (totalWeight <= 0) {
          skippedInvalidOrders++;
          skippedDetails.add('Pesanan $orderNo: subtotal produk tidak valid.');
          if (issues.length < 8) {
            issues.add('Pesanan $orderNo: subtotal produk tidak valid.');
          }
          continue;
        }

        var remainingAmount = orderIncome;
        for (var index = 0; index < lines.length; index++) {
          final line = lines[index];
          final amount = index == lines.length - 1
              ? remainingAmount
              : (orderIncome * line.weight / totalWeight).roundToDouble();
          remainingAmount -= amount;
          final sale = Sale(
            date: line.date,
            platform: 'shopee',
            productId: line.product.id,
            productName: line.productName,
            qty: line.qty,
            orderNo: orderNo,
            received: amount,
            hpp: _data.productHpp(line.product),
            color: line.color,
            size: line.size,
            other: line.other,
          );
          final key =
              '${sale.platform}|${sale.orderNo}|${sale.productId}|${sale.variant}|${sale.date}';
          final existing = additionsByKey[key];
          if (existing != null) {
            existing
              ..qty += sale.qty
              ..received += sale.received;
            continue;
          }
          if (known.contains(key)) {
            duplicates++;
            final variant = sale.variant.isEmpty ? '' : ' · ${sale.variant}';
            duplicateDetails.add(
              'Pesanan ${sale.orderNo}\n'
              '${sale.productName}$variant · Qty ${formatNumber(sale.qty)}',
            );
            continue;
          }
          additionsByKey[key] = sale;
          known.add(key);
        }
      }

      await _confirmAndCommitSalesImport(
        _SalesImportPreview(
          platformName: 'Shopee',
          reportName: 'laporan saldo',
          confirmTitle: 'Konfirmasi impor Shopee',
          readyCaption: 'Siap ditambahkan dari berkas Shopee.',
          additions: additionsByKey.values.toList(),
          productsByTitle: productsByTitle,
          newProductIds: newProductIds,
          newlyAddedProducts: newlyAddedProducts,
          newlyAddedColors: newlyAddedColors,
          newProductDetails: newProductDetails,
          newColorDetails: newColorDetails,
          missingBalanceOrders: missingBalanceOrders,
          missingBalanceDetails: missingBalanceDetails,
          skippedInvalidOrders: skippedInvalidOrders,
          skippedDetails: skippedDetails,
          duplicates: duplicates,
          duplicateDetails: duplicateDetails,
          issues: issues,
          ignoredStatuses: ignoredStatuses,
          ignoredStatusDetails: ignoredStatusDetails,
          ignoredStatusRows: ignoredStatusRows,
          returnedRows: returnedRows,
          returnedDetails: returnedDetails,
        ),
      );
    } catch (error) {
      _message('Impor Excel Shopee gagal: $error', isError: true);
    }
  }

  Future<void> _confirmAndCommitSalesImport(_SalesImportPreview preview) async {
    try {
      final platformName = preview.platformName;
      final reportName = preview.reportName;
      final reportLabel = preview.shortReportName ?? reportName;
      final confirmTitle = preview.confirmTitle;
      final readyCaption = preview.readyCaption;
      final additions = preview.additions;
      final productsByTitle = preview.productsByTitle;
      final newProductIds = preview.newProductIds;
      final newlyAddedProducts = preview.newlyAddedProducts;
      final newlyAddedColors = preview.newlyAddedColors;
      final newProductDetails = preview.newProductDetails;
      final newColorDetails = preview.newColorDetails;
      final missingBalanceOrders = preview.missingBalanceOrders;
      final missingBalanceDetails = preview.missingBalanceDetails;
      final skippedInvalidOrders = preview.skippedInvalidOrders;
      final skippedDetails = preview.skippedDetails;
      final duplicates = preview.duplicates;
      final duplicateDetails = preview.duplicateDetails;
      final issues = preview.issues;
      final ignoredStatuses = preview.ignoredStatuses;
      final ignoredStatusDetails = preview.ignoredStatusDetails;
      final ignoredStatusRows = preview.ignoredStatusRows;
      final returnedRows = preview.returnedRows;
      final returnedDetails = preview.returnedDetails;
      final addedSaleDetails = additions.map((sale) {
        final variant = sale.variant.isEmpty ? '' : ' · ${sale.variant}';
        return 'Pesanan ${sale.orderNo}\n'
            '${sale.productName}$variant · Qty ${formatNumber(sale.qty)} · '
            '${sale.date} · ${formatMoney(sale.received)}';
      }).toList();
      if (additions.isEmpty) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          barrierColor: const Color(0x180f202c),
          builder: (context) => AlertDialog(
            title: const AppText('Tidak ada penjualan yang bisa diimpor'),
            content: AppText(
              'Tidak ada baris penjualan yang bisa ditambahkan. '
              '${newlyAddedProducts > 0 || newlyAddedColors > 0 ? '$newlyAddedProducts produk baru dan $newlyAddedColors warna dari Excel tetap disimpan. HPP produk baru Rp0; lengkapi di katalog. ' : ''}'
              '${missingBalanceOrders > 0 ? '$missingBalanceOrders pesanan belum ditemukan di $reportName. ' : ''}'
              '${skippedInvalidOrders > 0 ? '$skippedInvalidOrders pesanan dilewati karena data produk/varian. ' : ''}'
              '${duplicates > 0 ? '$duplicates duplikat dilewati. ' : ''}'
              '${issues.isEmpty ? '' : '\n\n${issues.take(5).join('\n')}'}',
            ),
            actions: [
              _PopTextButton(
                onPressed: () => Navigator.pop(context),
                child: const AppText('Tutup'),
              ),
            ],
          ),
        );
        return;
      }
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        barrierColor: const Color(0x180f202c),
        builder: (context) {
          final dialogWidth =
              (MediaQuery.sizeOf(context).width -
                      (Platform.isAndroid ? 80 : 48))
                  .clamp(280.0, 620.0)
                  .toDouble();
          final metricColumns = Platform.isAndroid
              ? 2
              : dialogWidth >= 520
              ? 3
              : dialogWidth >= 360
              ? 2
              : 1;
          final metricWidth =
              (dialogWidth - 8 * (metricColumns - 1)) / metricColumns;
          final importNotes = [
            if (returnedRows > 0)
              '$returnedRows baris dengan semua qty dikembalikan akan diabaikan.',
            if (newlyAddedProducts > 0)
              'Produk baru belum memiliki bahan/HPP. HPP penjualan awal Rp0; '
                  'lengkapi HPP di katalog setelah impor.',
          ].join(' ');

          Future<void> showImportDetails(
            String title,
            String description,
            List<String> entries, {
            List<List<Object?>>? exportRows,
          }) async {
            final detailsWidth = (dialogWidth - 40)
                .clamp(220.0, 520.0)
                .toDouble();
            final detailsHeight = (MediaQuery.sizeOf(context).height * .48)
                .clamp(140.0, 420.0)
                .toDouble();
            await showDialog<void>(
              context: context,
              barrierColor: const Color(0x180f202c),
              builder: (detailsContext) => AlertDialog(
                title: AppText(title),
                content: SizedBox(
                  width: detailsWidth,
                  height: detailsHeight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        description,
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: entries.isEmpty
                            ? const Center(
                                child: AppText(
                                  'Tidak ada data pada bagian ini.',
                                  style: TextStyle(color: _muted),
                                ),
                              )
                            : ListView.separated(
                                itemCount: entries.length,
                                separatorBuilder: (context, index) =>
                                    const SizedBox(height: 6),
                                itemBuilder: (context, index) => Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: _blue.withValues(alpha: .07),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: ValueListenableBuilder<String>(
                                    valueListenable: appLanguageCode,
                                    builder: (context, languageCode, _) =>
                                        SelectableText(
                                          localizeShopeeImportDetail(
                                            entries[index],
                                            languageCode: languageCode,
                                          ),
                                          style: const TextStyle(
                                            color: _ink,
                                            fontSize: 12,
                                            height: 1.4,
                                          ),
                                        ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  if (exportRows != null && exportRows.isNotEmpty)
                    _PopTextButton(
                      onPressed: () => _exportImportReport(
                        detailsContext,
                        title: title,
                        description: description,
                        rows: exportRows,
                      ),
                      child: const AppText('Unduh XLSX'),
                    ),
                  _PopTextButton(
                    onPressed: () => Navigator.pop(detailsContext),
                    child: const AppText('Tutup'),
                  ),
                ],
              ),
            );
          }

          Widget metricCard(
            String label,
            int value,
            IconData icon, {
            Color color = _blue,
            required VoidCallback onTap,
          }) => SizedBox(
            width: metricWidth,
            height: 72,
            child: Tooltip(
              message: localizeAppText('Klik untuk melihat detail: $label'),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onTap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .38),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .62),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(icon, color: color, size: 19),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(
                                '$value',
                                style: TextStyle(
                                  color: color,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              AppText(
                                label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 11,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );

          return AlertDialog(
            insetPadding: Platform.isAndroid
                ? const EdgeInsets.symmetric(horizontal: 16, vertical: 24)
                : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
            title: AppText(confirmTitle),
            content: SizedBox(
              width: dialogWidth,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .68,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Tooltip(
                        message: localizeAppText(
                          'Klik untuk melihat daftar penjualan',
                        ),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () => showImportDetails(
                              'Penjualan siap diimpor',
                              'Rincian setiap baris penjualan yang akan ditambahkan.',
                              addedSaleDetails,
                            ),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                color: _blue.withValues(alpha: .09),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: _blue.withValues(alpha: .14),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: _blue.withValues(alpha: .13),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.receipt_long_outlined,
                                      color: _blue,
                                      size: 21,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        AppText(
                                          '${additions.length} baris penjualan',
                                          style: const TextStyle(
                                            color: _ink,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        AppText(
                                          readyCaption,
                                          style: const TextStyle(
                                            color: _muted,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          metricCard(
                            'Produk baru',
                            newlyAddedProducts,
                            Icons.inventory_2_outlined,
                            onTap: () => showImportDetails(
                              'Produk baru',
                              'Produk dari Excel yang belum ada di katalog dan akan ditambahkan.',
                              newProductDetails,
                            ),
                          ),
                          metricCard(
                            'Warna baru',
                            newlyAddedColors,
                            Icons.palette_outlined,
                            onTap: () => showImportDetails(
                              'Warna baru',
                              'Varian warna yang akan ditambahkan ke produk terkait.',
                              newColorDetails,
                            ),
                          ),
                          metricCard(
                            'Tidak ada di $reportLabel',
                            missingBalanceOrders,
                            Icons.receipt_outlined,
                            color: missingBalanceOrders > 0 ? _orange : _muted,
                            onTap: () => showImportDetails(
                              'Tidak ada di $reportName',
                              'Pesanan ditemukan di rincian pesanan selesai, tetapi tidak ada transaksi masuk yang cocok di $reportName.',
                              missingBalanceDetails,
                            ),
                          ),
                          metricCard(
                            'Produk/varian dilewati',
                            skippedInvalidOrders,
                            Icons.warning_amber_rounded,
                            color: skippedInvalidOrders > 0 ? _red : _muted,
                            onTap: () => showImportDetails(
                              'Produk/varian dilewati',
                              'Pesanan yang tidak diimpor karena data produk, varian, tanggal, jumlah, atau subtotal bermasalah.',
                              skippedDetails,
                            ),
                          ),
                          metricCard(
                            'Duplikat',
                            duplicates,
                            Icons.content_copy_outlined,
                            color: duplicates > 0 ? _orange : _muted,
                            onTap: () => showImportDetails(
                              'Duplikat',
                              'Baris berikut sudah tercatat sebelumnya dan tidak akan ditambahkan lagi.',
                              duplicateDetails,
                            ),
                          ),
                          metricCard(
                            'Status belum selesai',
                            ignoredStatuses,
                            Icons.pending_outlined,
                            onTap: () => showImportDetails(
                              'Status belum selesai',
                              'Baris ini diabaikan karena status pesanan belum selesai.',
                              ignoredStatusDetails,
                              exportRows: ignoredStatusRows,
                            ),
                          ),
                        ],
                      ),
                      if (importNotes.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Tooltip(
                          message: localizeAppText(
                            'Klik untuk melihat detail catatan impor',
                          ),
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: () => showImportDetails(
                                'Catatan impor',
                                importNotes,
                                [
                                  ...returnedDetails,
                                  if (newProductDetails.isNotEmpty)
                                    'Produk baru belum memiliki bahan/HPP. '
                                        'HPP penjualan awal Rp0; lengkapi HPP di katalog.',
                                  ...newProductDetails,
                                ],
                              ),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: _orange.withValues(alpha: .1),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.info_outline,
                                      color: _orange,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: AppText(
                                        importNotes,
                                        style: const TextStyle(
                                          color: _ink,
                                          fontSize: 12,
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (issues.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        AppText(
                          'Contoh data yang perlu diperiksa',
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final issue in issues.take(5))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: AppText(
                              '• $issue',
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 11,
                                height: 1.35,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              _PopTextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const AppText('Batal'),
              ),
              _PopFilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const AppText('Impor'),
              ),
            ],
          );
        },
      );
      if (!mounted || confirmed != true) return;
      final productsToAdd = <Product>[];
      final productUpdates = <(Product, Product)>[];
      for (final product in productsByTitle.values) {
        if (newProductIds.contains(product.id)) {
          productsToAdd.add(product);
          continue;
        }
        final existingProduct = _data.products
            .where((item) => item.id == product.id)
            .firstOrNull;
        if (existingProduct == null) {
          throw StateError('Produk "${product.name}" tidak lagi tersedia.');
        }
        productUpdates.add((existingProduct, product));
      }
      setState(() {
        for (final update in productUpdates) {
          update.$1.colors
            ..clear()
            ..addAll(update.$2.colors);
          update.$1.variants
            ..clear()
            ..addAll(update.$2.variants);
        }
        _data.products.addAll(productsToAdd);
        _data.sales.addAll(additions);
        _month = additions.last.date.substring(0, 7);
      });
      _resetProductPickerAfterImport();
      if (!await _save()) return;
      _message(
        '${additions.length} penjualan $platformName berhasil diimpor.'
        '${newlyAddedProducts > 0 || newlyAddedColors > 0 ? ' $newlyAddedProducts produk baru dan $newlyAddedColors warna ditambahkan. Lengkapi HPP produk baru di katalog.' : ''}',
      );
    } catch (error) {
      _message(
        'Impor Excel ${preview.platformName} gagal: $error',
        isError: true,
      );
    }
  }

  Future<List<List<List<String>>>> _readImportWorkbook(
    PlatformFile file, {
    Future<List<List<List<String>>>> Function(Uint8List bytes)? decoder,
  }) async {
    final selectedBytes = file.bytes;
    final readStream = file.readStream;
    if (selectedBytes == null && readStream == null) {
      throw FormatException('Isi berkas "${file.name}" tidak terbaca.');
    }
    late final Uint8List bytes;
    if (selectedBytes != null) {
      bytes = Uint8List.fromList(selectedBytes);
    } else {
      final stream = readStream;
      if (stream == null) {
        throw FormatException('Isi berkas "${file.name}" tidak terbaca.');
      }
      bytes = Uint8List.fromList(
        await stream.fold<List<int>>(
          <int>[],
          (allBytes, chunk) => allBytes..addAll(chunk),
        ),
      );
    }
    return (decoder ?? decodeShopeeWorkbookRows)(bytes);
  }

  /// Impor penjualan TikTok Shop dari dua berkas:
  /// 1. Daftar pesanan selesai (sheet OrderSKUList) -> produk, varian, qty.
  /// 2. Laporan penghasilan / income (sheet "Detail pesanan") -> nominal yang
  ///    diterima penjual dan tanggal pesanan selesai (waktu pembayaran pesanan).
  Future<void> _importTiktokSalesExcel(List<PlatformFile> files) async {
    try {
      if (files.length != 2) {
        throw const FormatException('Pilih kedua berkas ekspor TikTok.');
      }

      String normalize(String value) => value
          .replaceAll('\ufeff', '')
          .toLowerCase()
          .replaceAll(RegExp('[^a-z0-9]'), '');
      String normalizeProductName(String value) =>
          value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

      final loadedSheets = <List<List<List<String>>>>[];
      for (final file in files) {
        loadedSheets.add(
          await _readImportWorkbook(file, decoder: decodeTiktokWorkbookRows),
        );
      }

      ({List<List<String>> rows, int headerIndex})? findTable(
        List<String> requiredHeaders,
      ) {
        for (final sheets in loadedSheets) {
          for (final rows in sheets) {
            for (var index = 0; index < rows.length; index++) {
              final header = rows[index].map(normalize).toSet();
              if (requiredHeaders.every(header.contains)) {
                return (rows: rows, headerIndex: index);
              }
            }
          }
        }
        return null;
      }

      final orderTable = findTable(tiktokOrderRequiredHeaders);
      if (orderTable == null) {
        throw const FormatException(
          'Tidak menemukan lembar daftar pesanan selesai TikTok.',
        );
      }
      final incomeTable = findTable(tiktokIncomeRequiredHeaders);
      if (incomeTable == null) {
        throw const FormatException(
          'Tidak menemukan lembar "Detail pesanan" di laporan penghasilan TikTok.',
        );
      }

      Map<String, int> columnsFor(
        List<String> header, {
        required Map<String, List<String>> aliases,
      }) {
        final columns = <String, int>{};
        final normalizedHeader = header.map(normalize).toList();
        for (final entry in aliases.entries) {
          final index = normalizedHeader.indexWhere(
            (value) => entry.value.contains(value),
          );
          if (index >= 0) columns[entry.key] = index;
        }
        return columns;
      }

      final orderRows = orderTable.rows;
      final orderColumns = columnsFor(
        orderRows[orderTable.headerIndex],
        aliases: const {
          'order': ['orderid'],
          'status': ['orderstatus'],
          'sku': ['sellersku'],
          'productName': ['productname'],
          'variant': ['variation'],
          'qty': ['quantity'],
          'returned': ['skuquantityofreturn'],
          'subtotal': ['skusubtotalafterdiscount'],
          'created': ['createdtime'],
          'delivered': ['deliveredtime'],
        },
      );
      if (!orderColumns.containsKey('sku') &&
          !orderColumns.containsKey('productName')) {
        throw const FormatException(
          'Kolom Seller SKU atau Product Name tidak ditemukan di berkas pesanan TikTok.',
        );
      }
      final incomeRows = incomeTable.rows;
      final incomeColumns = columnsFor(
        incomeRows[incomeTable.headerIndex],
        aliases: const {
          'order': ['idpesananpenyesuaian'],
          'type': ['jenistransaksi'],
          'paid': ['waktupembayaranpesanan'],
          'amount': ['jumlahpenyelesaianpembayaran'],
        },
      );

      String cell(List<String> row, Map<String, int> columns, String key) {
        final index = columns[key];
        return index == null || index >= row.length ? '' : row[index].trim();
      }

      // Seller SKU dipakai sebagai nama produk (sama seperti impor Shopee);
      // kalau kosong pakai nama produk dari marketplace.
      String productTitleFromRow(List<String> row) {
        final sku = cell(row, orderColumns, 'sku');
        return sku.isNotEmpty ? sku : cell(row, orderColumns, 'productName');
      }

      List<String> splitVariants(String value) => value
          .split(RegExp(r'[/,]'))
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .toList();

      bool isOrderNumber(String value) => RegExp(r'^\d+$').hasMatch(value);
      bool isCompletedStatus(String value) =>
          isTiktokOrderCompleted(normalize(value));

      double? parseAmount(String value) {
        var input = value.replaceAll(RegExp(r'[^0-9,.\-]'), '');
        if (input.isEmpty || input == '-') return null;
        final lastComma = input.lastIndexOf(',');
        final lastDot = input.lastIndexOf('.');
        if (lastComma >= 0 && lastDot >= 0) {
          if (lastComma > lastDot) {
            input = input.replaceAll('.', '').replaceFirst(',', '.');
          } else {
            input = input.replaceAll(',', '');
          }
        } else if (lastComma >= 0) {
          final decimals = input.length - lastComma - 1;
          input = decimals == 1 || decimals == 2
              ? input.replaceFirst(',', '.')
              : input.replaceAll(',', '');
        } else if (lastDot >= 0) {
          final decimals = input.length - lastDot - 1;
          input = decimals == 1 || decimals == 2
              ? input
              : input.replaceAll('.', '');
        }
        return double.tryParse(input);
      }

      double parseQuantity(String value) =>
          double.tryParse(value.replaceAll(',', '.')) ?? 0;

      // Nominal diterima + tanggal selesai per nomor pesanan dari laporan
      // penghasilan. Hanya baris "Pesanan"; pesanan yang nilainya 0 atau
      // minus (refund) dianggap belum ada penghasilan.
      final incomeByOrder = <String, double>{};
      final dateByOrder = <String, String>{};
      for (
        var index = incomeTable.headerIndex + 1;
        index < incomeRows.length;
        index++
      ) {
        final row = incomeRows[index];
        final type = normalize(cell(row, incomeColumns, 'type'));
        if (type != 'pesanan' && type != 'order') continue;
        final orderNo = cell(row, incomeColumns, 'order');
        final amount = parseAmount(cell(row, incomeColumns, 'amount'));
        if (!isOrderNumber(orderNo) || amount == null) continue;
        incomeByOrder.update(
          orderNo,
          (total) => total + amount,
          ifAbsent: () => amount,
        );
        final paidDate = parseTiktokReportDate(
          cell(row, incomeColumns, 'paid'),
        );
        if (paidDate != null) dateByOrder.putIfAbsent(orderNo, () => paidDate);
      }
      incomeByOrder.removeWhere((_, amount) => amount <= 0);

      // Katalog: hanya dari pesanan selesai yang sudah punya penghasilan.
      final productNamesByTitle = <String, String>{};
      final variantsByTitle = <String, Map<String, String>>{};
      for (
        var index = orderTable.headerIndex + 1;
        index < orderRows.length;
        index++
      ) {
        final row = orderRows[index];
        final orderNo = cell(row, orderColumns, 'order');
        if (!isOrderNumber(orderNo) ||
            !isCompletedStatus(cell(row, orderColumns, 'status')) ||
            !incomeByOrder.containsKey(orderNo)) {
          continue;
        }
        final qty =
            parseQuantity(cell(row, orderColumns, 'qty')) -
            parseQuantity(cell(row, orderColumns, 'returned'));
        final productTitle = productTitleFromRow(row);
        if (qty <= 0 || productTitle.isEmpty) continue;
        final titleKey = normalizeProductName(productTitle);
        productNamesByTitle.putIfAbsent(titleKey, () => productTitle);
        final productVariants = variantsByTitle.putIfAbsent(titleKey, () => {});
        for (final variant in splitVariants(
          cell(row, orderColumns, 'variant'),
        )) {
          productVariants.putIfAbsent(variant.toLowerCase(), () => variant);
        }
      }

      var newlyAddedProducts = 0;
      var newlyAddedColors = 0;
      final newProductDetails = <String>[];
      final newColorDetails = <String>[];
      final productsByTitle = <String, Product>{};
      final newProductIds = <String>{};
      for (final entry in productNamesByTitle.entries) {
        final existingProduct =
            _data.products
                .where((item) => normalizeProductName(item.name) == entry.key)
                .firstOrNull ??
            _data.products
                .where(
                  (item) =>
                      normalizeProductName(item.name) ==
                      normalizeProductName(entry.value),
                )
                .firstOrNull;
        final product = existingProduct == null
            ? Product(name: entry.value)
            : Product.fromJson(existingProduct.toJson());
        if (existingProduct == null) {
          newProductIds.add(product.id);
          newlyAddedProducts++;
          newProductDetails.add(product.name);
        }
        productsByTitle[entry.key] = product;
        for (final variant
            in variantsByTitle[entry.key]?.values ?? const <String>[]) {
          final lowerVariant = variant.toLowerCase();
          if (product.colors.any(
                (color) => color.toLowerCase() == lowerVariant,
              ) ||
              product.sizes.any((size) => size.toLowerCase() == lowerVariant)) {
            continue;
          }
          product.variants.removeWhere(
            (value) => value.toLowerCase() == lowerVariant,
          );
          product.colors.add(variant);
          newlyAddedColors++;
          newColorDetails.add('${product.name} · $variant');
        }
      }

      final linesByOrder = <String, List<_SalesImportLine>>{};
      final missingLinesByOrder = <String, List<String>>{};
      final invalidOrders = <String>{};
      final invalidOrderDetails = <String, List<String>>{};
      final issues = <String>[];
      final ignoredStatusDetails = <String>[];
      final ignoredStatusRows = <List<Object?>>[];
      final returnedDetails = <String>[];
      var ignoredStatuses = 0;
      var returnedRows = 0;
      for (
        var index = orderTable.headerIndex + 1;
        index < orderRows.length;
        index++
      ) {
        final row = orderRows[index];
        final orderNo = cell(row, orderColumns, 'order');
        // Lewati baris deskripsi kolom dan baris kosong.
        if (!isOrderNumber(orderNo)) continue;
        final status = cell(row, orderColumns, 'status');
        if (!isCompletedStatus(status)) {
          ignoredStatuses++;
          ignoredStatusRows.add([
            orderNo,
            status,
            productTitleFromRow(row),
            cell(row, orderColumns, 'variant'),
            parseQuantity(cell(row, orderColumns, 'qty')),
            parseAmount(cell(row, orderColumns, 'subtotal')),
            cell(row, orderColumns, 'created'),
            cell(row, orderColumns, 'delivered'),
          ]);
          ignoredStatusDetails.add(
            'Pesanan $orderNo · status ${status.isEmpty ? '(kosong)' : status}\n'
            '${productTitleFromRow(row)} · '
            'Qty ${cell(row, orderColumns, 'qty')}',
          );
          continue;
        }

        final excelRow = index + 1;
        final soldQty = parseQuantity(cell(row, orderColumns, 'qty'));
        final returnedQty = parseQuantity(cell(row, orderColumns, 'returned'));
        final qty = soldQty - returnedQty;
        final productTitle = productTitleFromRow(row);
        final variantText = cell(row, orderColumns, 'variant');
        if (qty <= 0) {
          returnedRows++;
          returnedDetails.add(
            'Pesanan $orderNo\n'
            '$productTitle · '
            'Terjual ${formatNumber(soldQty)} · Dikembalikan ${formatNumber(returnedQty)}',
          );
          continue;
        }
        if (!incomeByOrder.containsKey(orderNo)) {
          missingLinesByOrder
              .putIfAbsent(orderNo, () => [])
              .add(
                '${productTitle.isEmpty ? '(tanpa SKU)' : productTitle}'
                '${variantText.isEmpty ? '' : ' · $variantText'}'
                ' · Qty ${formatNumber(qty)}',
              );
          continue;
        }

        final date = dateByOrder[orderNo];
        final product = productsByTitle[normalizeProductName(productTitle)];
        if (date == null ||
            soldQty <= 0 ||
            productTitle.isEmpty ||
            product == null) {
          invalidOrders.add(orderNo);
          final problem = date == null
              ? 'tanggal pembayaran pesanan tidak valid'
              : soldQty <= 0
              ? 'jumlah tidak valid'
              : productTitle.isEmpty
              ? 'Seller SKU kosong'
              : 'SKU "$productTitle" tidak bisa ditambahkan ke katalog';
          invalidOrderDetails
              .putIfAbsent(orderNo, () => [])
              .add('Baris $excelRow: $problem.');
          if (issues.length < 8) {
            issues.add('Baris $excelRow: $problem.');
          }
          continue;
        }

        var color = '';
        var size = '';
        var other = '';
        var invalidVariant = false;
        for (final part in splitVariants(variantText)) {
          final colorMatch = product.colors
              .where((value) => value.toLowerCase() == part.toLowerCase())
              .firstOrNull;
          final sizeMatch = product.sizes
              .where((value) => value.toLowerCase() == part.toLowerCase())
              .firstOrNull;
          final otherMatch = product.variants
              .where((value) => value.toLowerCase() == part.toLowerCase())
              .firstOrNull;
          if (colorMatch != null) {
            color = colorMatch;
          } else if (sizeMatch != null) {
            size = sizeMatch;
          } else if (otherMatch != null) {
            other = otherMatch;
          } else {
            invalidVariant = true;
            final detail =
                'Baris $excelRow: varian "$part" belum ada di katalog.';
            invalidOrderDetails.putIfAbsent(orderNo, () => []).add(detail);
            if (issues.length < 8) {
              issues.add(detail);
            }
          }
        }
        if (invalidVariant) {
          invalidOrders.add(orderNo);
          continue;
        }

        // Bobot pembagian penghasilan pesanan multi-produk.
        final subtotal =
            parseAmount(cell(row, orderColumns, 'subtotal')) ?? 0.0;
        final weight = soldQty > 0
            ? (subtotal > 0 ? subtotal : qty) * qty / soldQty
            : 0.0;
        linesByOrder
            .putIfAbsent(orderNo, () => [])
            .add(
              _SalesImportLine(
                date: date,
                product: product,
                productName: productTitle,
                qty: qty,
                color: color,
                size: size,
                other: other,
                weight: weight,
              ),
            );
      }

      final known = _data.sales
          .map(
            (sale) =>
                '${sale.platform}|${sale.orderNo}|${sale.productId}|${sale.variant}|${sale.date}',
          )
          .toSet();
      final additionsByKey = <String, Sale>{};
      var duplicates = 0;
      var skippedInvalidOrders = invalidOrders.length;
      final duplicateDetails = <String>[];
      final skippedDetails = invalidOrderDetails.entries
          .map((entry) => 'Pesanan ${entry.key}\n${entry.value.join('\n')}')
          .toList();
      final missingBalanceDetails = missingLinesByOrder.entries
          .map((entry) => 'Pesanan ${entry.key}\n${entry.value.join('\n')}')
          .toList();

      for (final entry in linesByOrder.entries) {
        final orderNo = entry.key;
        final lines = entry.value;
        final orderIncome = incomeByOrder[orderNo];
        if (orderIncome == null || invalidOrders.contains(orderNo)) {
          continue;
        }
        final totalWeight = lines.fold<double>(
          0,
          (total, line) => total + line.weight,
        );
        if (totalWeight <= 0) {
          skippedInvalidOrders++;
          skippedDetails.add('Pesanan $orderNo: subtotal produk tidak valid.');
          if (issues.length < 8) {
            issues.add('Pesanan $orderNo: subtotal produk tidak valid.');
          }
          continue;
        }

        var remainingAmount = orderIncome;
        for (var index = 0; index < lines.length; index++) {
          final line = lines[index];
          final amount = index == lines.length - 1
              ? remainingAmount
              : (orderIncome * line.weight / totalWeight).roundToDouble();
          remainingAmount -= amount;
          final sale = Sale(
            date: line.date,
            platform: 'tiktok',
            productId: line.product.id,
            productName: line.productName,
            qty: line.qty,
            orderNo: orderNo,
            received: amount,
            hpp: _data.productHpp(line.product),
            color: line.color,
            size: line.size,
            other: line.other,
          );
          final key =
              '${sale.platform}|${sale.orderNo}|${sale.productId}|${sale.variant}|${sale.date}';
          final existing = additionsByKey[key];
          if (existing != null) {
            existing
              ..qty += sale.qty
              ..received += sale.received;
            continue;
          }
          if (known.contains(key)) {
            duplicates++;
            final variant = sale.variant.isEmpty ? '' : ' · ${sale.variant}';
            duplicateDetails.add(
              'Pesanan ${sale.orderNo}\n'
              '${sale.productName}$variant · Qty ${formatNumber(sale.qty)}',
            );
            continue;
          }
          additionsByKey[key] = sale;
          known.add(key);
        }
      }

      await _confirmAndCommitSalesImport(
        _SalesImportPreview(
          platformName: 'TikTok',
          reportName: 'laporan penghasilan',
          shortReportName: 'penghasilan',
          confirmTitle: 'Konfirmasi impor TikTok',
          readyCaption: 'Siap ditambahkan dari berkas TikTok.',
          additions: additionsByKey.values.toList(),
          productsByTitle: productsByTitle,
          newProductIds: newProductIds,
          newlyAddedProducts: newlyAddedProducts,
          newlyAddedColors: newlyAddedColors,
          newProductDetails: newProductDetails,
          newColorDetails: newColorDetails,
          missingBalanceOrders: missingLinesByOrder.length,
          missingBalanceDetails: missingBalanceDetails,
          skippedInvalidOrders: skippedInvalidOrders,
          skippedDetails: skippedDetails,
          duplicates: duplicates,
          duplicateDetails: duplicateDetails,
          issues: issues,
          ignoredStatuses: ignoredStatuses,
          ignoredStatusDetails: ignoredStatusDetails,
          ignoredStatusRows: ignoredStatusRows,
          returnedRows: returnedRows,
          returnedDetails: returnedDetails,
        ),
      );
    } catch (error) {
      _message('Impor Excel TikTok gagal: $error', isError: true);
    }
  }

  void _resetProductPickerAfterImport() {
    _selectedProductId = null;
    if (_productPickerScrollController.hasClients) {
      _productPickerScrollController.jumpTo(0);
    }
  }

  Future<void> _reset() async {
    final ok = await _confirm(
      'Hapus semua data?',
      'Produk, bahan, penjualan, pengeluaran, dan pengaturan akan dihapus permanen.',
    );
    if (!ok) return;
    if (_data.logo.isNotEmpty) {
      try {
        await LocalFileArchive.instance.deleteApplicationImage('profile_logo');
      } catch (error) {
        _message('Foto profil gagal dihapus saat reset: $error', isError: true);
        return;
      }
    }
    try {
      await FinanceSqliteStore.instance.clearData();
      await _persistSelectedMonth(_month);
    } catch (error) {
      _message('Data gagal dihapus: $error', isError: true);
      return;
    }
    Object? recentHistoryError;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.remove(_recentBackupPathsStorageKey)) {
        throw StateError('Riwayat berkas gagal dihapus dari penyimpanan.');
      }
      final recentBackupDirectory = Directory(
        p.join(
          (await FinanceSqliteStore.instance.supportDirectory()).path,
          'recent_backups',
        ),
      );
      if (await recentBackupDirectory.exists()) {
        await recentBackupDirectory.delete(recursive: true);
      }
    } catch (error) {
      recentHistoryError = error;
    }
    setState(() {
      _data = FinanceData();
      _selectedProductId = null;
      _recentBackupPaths = [];
      _sidebarProfileImageData = null;
      _sidebarProfileImage = null;
      _productImageSources.clear();
      _productImageProviders.clear();
    });
    _message(
      recentHistoryError == null
          ? 'Semua data telah dihapus.'
          : 'Data telah dihapus, tetapi riwayat berkas gagal dibersihkan: '
                '$recentHistoryError',
      isError: recentHistoryError != null,
    );
  }

  void _navigate(String tab) {
    final navigator = _pageNavigatorKey.currentState;
    if (tab == _tab || navigator == null) return;

    _tab = tab;
    _search = '';
    _salesSearchOpen = false;
    _searchController.clear();
    _slideUpEntranceOrder.reset();
    _navigationRefresh.value++;
    unawaited(navigator.pushReplacement<void, void>(_pageRoute(tab)));
  }

  Future<void> _editSidebarProfile() async {
    final business = TextEditingController(text: _data.businessName);
    final tagline = TextEditingController(text: _data.tagline);
    final navigator = Navigator.of(context);
    var saveScheduled = false;
    void submitProfile() {
      if (saveScheduled) return;
      saveScheduled = true;
      FocusManager.instance.primaryFocus?.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigator.mounted) navigator.pop(true);
      });
    }

    var selectedLogo = _data.logo;
    Uint8List? pendingLogoBytes;
    String? pendingLogoMime;
    final tapDetails = _profileTapDetails;
    _profileTapDetails = null;
    final viewportSize = MediaQuery.sizeOf(context);
    final profilePosition = tapDetails == null
        ? null
        : tapDetails.globalPosition - tapDetails.localPosition;
    const profileButtonSize = 30.0;
    const popupGap = 8.0;
    final popupLeft = profilePosition == null
        ? 0.0
        : profilePosition.dx.clamp(16.0, viewportSize.width - 456);
    final popupTop = profilePosition == null
        ? 0.0
        : (profilePosition.dy + profileButtonSize + popupGap).clamp(
            16.0,
            (viewportSize.height - 636).clamp(16.0, double.infinity),
          );
    final ok = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final dialog = Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: profilePosition == null
              ? const EdgeInsets.all(24)
              : EdgeInsets.zero,
          child: StatefulBuilder(
            builder: (context, setDialogState) => ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440, maxHeight: 620),
              child: SizedBox(
                width: 440,
                child: _FrostedSurface(
                  borderRadius: BorderRadius.circular(28),
                  tintColor: _popupTintColor,
                  tintOpacity: _popupTintOpacity,
                  padding: const EdgeInsets.all(24),
                  blurSigma: 10,
                  prominentShadow: true,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: AppText(
                                'Profil bisnis',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            _PopIconButton(
                              tooltip: localizeAppText('Tutup'),
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white.withValues(
                                  alpha: .42,
                                ),
                                foregroundColor: _muted,
                                minimumSize: const Size(32, 32),
                                padding: EdgeInsets.zero,
                              ),
                              icon: const Icon(Icons.close, size: 18),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _ProfileAvatar(
                              image:
                                  _imageFromData(selectedLogo) ??
                                  _defaultBrandImageProvider,
                              size: 68,
                              framed: false,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _ButtonPop(
                                    intensity: .5,
                                    child: _FrostedSurface(
                                      borderRadius: BorderRadius.circular(99),
                                      tintColor: Colors.white,
                                      tintOpacity: .48,
                                      blurSigma: 14,
                                      shadow: false,
                                      child: TextButton.icon(
                                        onPressed: () async {
                                          try {
                                            final picked =
                                                await _withOutsideDismissedPicker(
                                                  () => FilePicker.platform
                                                      .pickFiles(
                                                        dialogTitle:
                                                            localizeAppText(
                                                              'Pilih logo usaha',
                                                            ),
                                                        type: FileType.custom,
                                                        allowedExtensions: [
                                                          'png',
                                                          'jpg',
                                                          'jpeg',
                                                          'webp',
                                                        ],
                                                        withData: true,
                                                        lockParentWindow: true,
                                                      ),
                                                );
                                            if (picked == null ||
                                                picked.files.isEmpty) {
                                              return;
                                            }
                                            final file = picked.files.single;
                                            final bytes = file.bytes;
                                            if (bytes == null) {
                                              throw const FormatException(
                                                'Isi berkas foto tidak terbaca.',
                                              );
                                            }
                                            final mime = _imageMimeFromName(
                                              file.name,
                                            );
                                            final logo =
                                                'data:$mime;base64,${base64Encode(bytes)}';
                                            setDialogState(() {
                                              selectedLogo = logo;
                                              pendingLogoBytes = bytes;
                                              pendingLogoMime = mime;
                                            });
                                          } catch (error) {
                                            _message(
                                              'Foto profil tidak bisa dibuka: $error',
                                              isError: true,
                                            );
                                          }
                                        },
                                        style: TextButton.styleFrom(
                                          foregroundColor: _ink,
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 9,
                                          ),
                                          shape: const StadiumBorder(),
                                          textStyle: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        icon: const Icon(
                                          Icons.image_outlined,
                                          size: 16,
                                        ),
                                        label: const AppText(
                                          'Pilih logo dari komputer',
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (selectedLogo.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: _ButtonPop(
                                        intensity: .5,
                                        child: _FrostedSurface(
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                          tintColor: Colors.white,
                                          tintOpacity: .48,
                                          blurSigma: 14,
                                          shadow: false,
                                          child: TextButton.icon(
                                            onPressed: () async {
                                              setDialogState(() {
                                                selectedLogo = '';
                                                pendingLogoBytes = null;
                                                pendingLogoMime = null;
                                              });
                                            },
                                            style: TextButton.styleFrom(
                                              foregroundColor: _red,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 9,
                                                  ),
                                              shape: const StadiumBorder(),
                                              textStyle: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              size: 16,
                                            ),
                                            label: const AppText('Hapus logo'),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _profileDialogField(
                          business,
                          'Nama bisnis',
                          onSubmitted: (_) => submitProfile(),
                        ),
                        const SizedBox(height: 12),
                        _profileDialogField(
                          tagline,
                          'Tulisan di bawah nama',
                          onSubmitted: (_) => submitProfile(),
                        ),
                        const SizedBox(height: 22),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            _ImportDialogPill(
                              label: 'Batal',
                              labelOffset: -1,
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                            ),
                            const SizedBox(width: 8),
                            _ImportDialogPill(
                              label: 'Simpan',
                              blue: true,
                              labelOffset: -1,
                              onPressed: () =>
                                  Navigator.pop(dialogContext, true),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final animatedDialog = dialog;
        if (profilePosition == null) return animatedDialog;
        return Stack(
          children: [
            Positioned(left: popupLeft, top: popupTop, child: animatedDialog),
          ],
        );
      },
    );
    if (ok == true) {
      if (pendingLogoBytes != null && pendingLogoMime != null) {
        try {
          await LocalFileArchive.instance.saveApplicationImage(
            key: 'profile_logo',
            mime: pendingLogoMime!,
            bytes: pendingLogoBytes!,
          );
        } catch (error) {
          _message('Foto profil tidak bisa disimpan: $error', isError: true);
          business.dispose();
          tagline.dispose();
          return;
        }
      }
      setState(() {
        _data
          ..businessName = business.text.trim().isEmpty
              ? 'PocketR'
              : business.text.trim()
          ..tagline = tagline.text.trim()
          ..logo = selectedLogo;
      });
      if (selectedLogo.isEmpty && pendingLogoBytes == null) {
        await _saveApplicationImage('profile_logo', '', null);
      }
      await _save();
      _message('Profil berhasil diperbarui.');
    }
    Future<void>.delayed(const Duration(milliseconds: 260), () {
      business.dispose();
      tagline.dispose();
    });
  }

  Widget _profileDialogField(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    bool percentage = false,
    bool showLabel = true,
    ValueChanged<String>? onSubmitted,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (showLabel)
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 5),
          child: AppText(
            label,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        )
      else
        const SizedBox.shrink(),
      DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1421423a),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: _windowAwareBlur(
            sigmaX: 18,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: .72),
                    const Color(0xffe6f4fb).withValues(alpha: .68),
                  ],
                ),
                border: Border.all(color: Colors.white.withValues(alpha: .48)),
              ),
              child: SizedBox(
                height: 40,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: _offsetInputText(
                    TextField(
                      controller: controller,
                      textInputAction: onSubmitted == null
                          ? null
                          : TextInputAction.done,
                      onSubmitted: onSubmitted,
                      keyboardType: percentage
                          ? TextInputType.number
                          : keyboard,
                      textAlign: percentage
                          ? TextAlign.center
                          : TextAlign.start,
                      textAlignVertical: TextAlignVertical.center,
                      inputFormatters: percentage
                          ? [FilteringTextInputFormatter.digitsOnly]
                          : keyboard == null
                          ? null
                          : [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9.,]'),
                              ),
                            ],
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 13,
                        height: 1,
                      ),
                      decoration: InputDecoration(
                        filled: false,
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: _singleLineInputPadding,
                        suffixText: percentage ? '%' : null,
                        suffixStyle: const TextStyle(
                          color: _muted,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    _profileDialogInputOffset,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Future<void> _showSettings() async {
    final navigator = Navigator.of(context);
    var closeScheduled = false;
    final backupStatus = ValueNotifier(const _BackupProgressStatus());
    void closeSettings() {
      if (closeScheduled) return;
      closeScheduled = true;
      FocusManager.instance.primaryFocus?.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigator.mounted) navigator.pop();
      });
    }

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 480,
            maxHeight: MediaQuery.sizeOf(context).height * .85,
          ),
          child: Focus(
            canRequestFocus: false,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.escape) {
                closeSettings();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: _FrostedSurface(
              borderRadius: BorderRadius.circular(28),
              tintColor: _popupTintColor,
              tintOpacity: _popupTintOpacity,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              blurSigma: 12,
              prominentShadow: true,
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context)
                    .copyWith(scrollbars: false),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: AppText(
                              'Pengaturan',
                              style: TextStyle(
                                color: _ink,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          _PopIconButton(
                            tooltip: localizeAppText('Tutup'),
                            onPressed: closeSettings,
                            style: IconButton.styleFrom(
                              foregroundColor: _muted,
                              backgroundColor: Colors.white.withValues(
                                alpha: .5,
                              ),
                              minimumSize: const Size(32, 32),
                              padding: EdgeInsets.zero,
                            ),
                            icon: const Icon(Icons.close, size: 17),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      _languageSettingsCard(),
                      const SizedBox(height: 14),
                      _autoSaveSettingsCard(),
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .48),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .78),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const AppText(
                              'Backup seluruh data',
                              style: TextStyle(
                                color: _ink,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 5),
                            AppText(
                              'Simpan data, foto profil dan produk, serta berkas impor agar bisa dipulihkan di perangkat lain.',
                              style: TextStyle(
                                color: _muted,
                                fontSize: 12,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ValueListenableBuilder<_BackupProgressStatus>(
                              valueListenable: backupStatus,
                              builder: (context, status, _) => Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: Wrap(
                                      alignment: WrapAlignment.end,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        _ImportDialogPill(
                                          icon: Icons.restore_outlined,
                                          label: 'Restore Settings',
                                          labelOffset: -1,
                                          onPressed: () => unawaited(
                                            _restore(
                                              closeSettingsOnSuccess: true,
                                            ),
                                          ),
                                        ),
                                        _ImportDialogPill(
                                          icon: Icons.backup_outlined,
                                          label: 'Backup Settings',
                                          blue: true,
                                          labelOffset: -1,
                                          onPressed: status.isLoading
                                              ? null
                                              : () => unawaited(
                                                  _backupAllData(
                                                    onStatus:
                                                        (
                                                          message, {
                                                          isError = false,
                                                          isLoading = false,
                                                        }) {
                                                          if (!context
                                                              .mounted) {
                                                            return;
                                                          }
                                                          backupStatus.value =
                                                              _BackupProgressStatus(
                                                                message:
                                                                    message,
                                                                isError:
                                                                    isError,
                                                                isLoading:
                                                                    isLoading,
                                                              );
                                                        },
                                                  ),
                                                ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (status.message.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        if (status.isLoading) ...[
                                          const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: _blue,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                        ],
                                        Flexible(
                                          child: AppText(
                                            status.message,
                                            style: TextStyle(
                                              color: status.isError
                                                  ? _red
                                                  : const Color(0xff188a53),
                                              fontSize: 11,
                                              height: 1.4,
                                            ),
                                            textAlign: TextAlign.right,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      _resetWarningCard(
                        onReset: () {
                          closeSettings();
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) unawaited(_reset());
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
  }

  Future<void> _showAbout() async {
    final navigator = Navigator.of(context);
    var closeScheduled = false;
    void closeAbout() {
      if (closeScheduled) return;
      closeScheduled = true;
      FocusManager.instance.primaryFocus?.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigator.mounted) navigator.pop();
      });
    }

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 960,
            maxHeight: MediaQuery.sizeOf(context).height * .9,
          ),
          child: Focus(
            canRequestFocus: false,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.escape) {
                closeAbout();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: _FrostedSurface(
              borderRadius: BorderRadius.circular(28),
              tintColor: _popupTintColor,
              tintOpacity: _popupTintOpacity,
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 22),
              blurSigma: 12,
              prominentShadow: true,
              child: Column(
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: AppText(
                          'Tentang PocketR',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      _PopIconButton(
                        tooltip: localizeAppText('Tutup'),
                        onPressed: closeAbout,
                        style: IconButton.styleFrom(
                          foregroundColor: _muted,
                          backgroundColor: Colors.white.withValues(alpha: .5),
                          minimumSize: const Size(32, 32),
                          padding: EdgeInsets.zero,
                        ),
                        icon: const Icon(Icons.close, size: 17),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Expanded(child: _smoothScroll(child: _aboutPage())),
                ],
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
  }

  Future<void> _openFullPage(
    String title,
    Widget Function(BuildContext pageContext) body,
  ) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (pageContext) => Scaffold(
          body: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xffb8ddf4),
                  Color(0xff76c7d8),
                  Color(0xffa7d6df),
                ],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
                    child: Row(
                      children: [
                        _PopIconButton(
                          tooltip: localizeAppText('Kembali'),
                          onPressed: () => Navigator.pop(pageContext),
                          style: IconButton.styleFrom(
                            foregroundColor: _ink,
                            backgroundColor: Colors.white.withValues(alpha: .5),
                            minimumSize: const Size(38, 38),
                            padding: EdgeInsets.zero,
                          ),
                          icon: const Icon(Icons.arrow_back_rounded, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AppText(
                            title,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(pageContext)
                          .copyWith(scrollbars: false),
                      child: SingleChildScrollView(
                        physics: const _LightBouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                        child: body(pageContext),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showAboutPage() =>
      _openFullPage('Tentang PocketR', (pageContext) => _aboutPage());

  Future<void> _showSettingsPage() {
    final backupStatus = ValueNotifier(const _BackupProgressStatus());
    return _openFullPage('Pengaturan', (pageContext) {
      return Column(
        children: [
          _languageSettingsCard(),
          const SizedBox(height: 14),
          _autoSaveSettingsCard(),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .48),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: .78)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppText(
                  'Backup seluruh data',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                const AppText(
                  'Simpan data, foto profil dan produk, serta berkas impor agar bisa dipulihkan di perangkat lain.',
                  style: TextStyle(color: _muted, fontSize: 12, height: 1.45),
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<_BackupProgressStatus>(
                  valueListenable: backupStatus,
                  builder: (context, status, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _ImportDialogPill(
                              icon: Icons.restore_outlined,
                              label: 'Restore Settings',
                              labelOffset: -1,
                              onPressed: () => unawaited(
                                _restore(closeSettingsOnSuccess: true),
                              ),
                            ),
                            _ImportDialogPill(
                              icon: Icons.backup_outlined,
                              label: 'Backup Settings',
                              blue: true,
                              labelOffset: -1,
                              onPressed: status.isLoading
                                  ? null
                                  : () => unawaited(
                                      _backupAllData(
                                        onStatus:
                                            (
                                              message, {
                                              isError = false,
                                              isLoading = false,
                                            }) {
                                              if (!pageContext.mounted) return;
                                              backupStatus.value =
                                                  _BackupProgressStatus(
                                                    message: message,
                                                    isError: isError,
                                                    isLoading: isLoading,
                                                  );
                                            },
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                      if (status.message.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (status.isLoading) ...[
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _blue,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Flexible(
                              child: AppText(
                                status.message,
                                style: TextStyle(
                                  color: status.isError
                                      ? _red
                                      : const Color(0xff188a53),
                                  fontSize: 11,
                                  height: 1.4,
                                ),
                                textAlign: TextAlign.right,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _resetWarningCard(
            onReset: () {
              Navigator.pop(pageContext);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) unawaited(_reset());
              });
            },
          ),
        ],
      );
    });
  }

  Widget _languageSettingsCard() => StatefulBuilder(
    builder: (context, setCardState) {
      Future<void> selectLanguage(String languageCode) async {
        await _setLanguageCode(languageCode);
        if (context.mounted) setCardState(() {});
      }

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .48),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: .78)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: _blue.withValues(alpha: .1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.language_rounded,
                    color: _blue,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AppText(
                        'Bahasa aplikasi',
                        style: TextStyle(
                          color: _ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      AppText(
                        'Pilih bahasa untuk seluruh tampilan aplikasi.',
                        style: TextStyle(
                          color: _muted,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                Expanded(
                  child: _frostedChoicePill(
                    label: _languageCode == 'en'
                        ? 'Indonesian'
                        : 'Bahasa Indonesia',
                    selected: _languageCode == 'id',
                    fontSize: 12,
                    onPressed: () => unawaited(selectLanguage('id')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _frostedChoicePill(
                    label: 'English',
                    selected: _languageCode == 'en',
                    fontSize: 12,
                    onPressed: () => unawaited(selectLanguage('en')),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );

  Widget _resetWarningCard({required VoidCallback onReset}) {
    final mobile = Platform.isAndroid;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(mobile ? 16 : 14),
      decoration: BoxDecoration(
        color: _red.withValues(alpha: mobile ? .16 : .14),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _red.withValues(alpha: mobile ? .7 : .55),
          width: mobile ? 1.6 : 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: _red.withValues(alpha: mobile ? .18 : .12),
            blurRadius: mobile ? 14 : 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: mobile ? 40 : 34,
                height: mobile ? 40 : 34,
                decoration: const BoxDecoration(
                  color: _red,
                  shape: BoxShape.circle,
                ),
                child: Transform.translate(
                  offset: const Offset(0, -1),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.white,
                    size: mobile ? 24 : 20,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      'Peringatan',
                      style: TextStyle(
                        color: _red,
                        fontSize: mobile ? 15 : 14,
                        fontWeight: FontWeight.w800,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AppText(
                      'Atur ulang akan menghapus ringkasan, penjualan, '
                      'pengeluaran, produk, bahan baku/HPP, dan '
                      'pengaturan secara permanen. Pastikan data '
                      'yang masih dibutuhkan sudah dicadangkan.',
                      style: TextStyle(
                        color: _ink,
                        fontSize: mobile ? 13 : 12,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (mobile)
            SizedBox(
              width: double.infinity,
              child: _PocketRActionButton(
                danger: true,
                expand: true,
                icon: Icons.delete_outline,
                label: 'Atur ulang semua data',
                labelOffset: -1,
                onPressed: onReset,
              ),
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: _ImportDialogPill(
                icon: Icons.delete_outline,
                label: 'Atur ulang semua data',
                labelOffset: 0,
                danger: true,
                onPressed: onReset,
              ),
            ),
        ],
      ),
    );
  }

  Widget _autoSaveSettingsCard() => StatefulBuilder(
    builder: (context, setCardState) {
      final directory = _autoSaveDirectory;
      final lastSavedAt = _autoSaveLastSavedAt;
      final savedTime = lastSavedAt == null
          ? null
          : '${lastSavedAt.hour.toString().padLeft(2, '0')}:'
                '${lastSavedAt.minute.toString().padLeft(2, '0')}';
      final status = _autoSaveLastError != null
          ? 'Gagal: $_autoSaveLastError'
          : !_autoSaveEnabled
          ? 'Auto-save nonaktif'
          : directory?.isNotEmpty != true
          ? 'Pilih folder untuk memulai auto-save'
          : savedTime == null
          ? 'Auto-save aktif · menunggu pencadangan pertama'
          : 'File terakhir diperbarui pukul $savedTime';
      final statusColor = _autoSaveLastError != null
          ? _red
          : _autoSaveEnabled && directory?.isNotEmpty != true
          ? _red
          : _autoSaveEnabled
          ? _green
          : _muted;
      final intervalRows = <List<int>>[
        for (var start = 0; start < _autoSaveIntervals.length; start += 4)
          _autoSaveIntervals.sublist(
            start,
            start + 4 < _autoSaveIntervals.length
                ? start + 4
                : _autoSaveIntervals.length,
          ),
      ];

      Future<void> toggleAutoSave() async {
        await _setAutoSaveEnabled(!_autoSaveEnabled);
        if (context.mounted) setCardState(() {});
      }

      Future<void> selectAutoSaveDirectory() async {
        await _selectAutoSaveDirectory();
        if (context.mounted) setCardState(() {});
      }

      Future<void> selectAutoSaveInterval(int minutes) async {
        await _setAutoSaveInterval(minutes);
        if (context.mounted) setCardState(() {});
      }

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .48),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: .78)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: AppText(
                    'Auto-save lokal',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _frostedAutoSaveToggle(
                  onPressed: () => unawaited(toggleAutoSave()),
                ),
              ],
            ),
            const SizedBox(height: 1),
            AppText(
              'Satu file cadangan akan ditimpa setiap interval.',
              style: TextStyle(color: _muted, fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 14),
            const AppText(
              'Interval',
              style: TextStyle(
                color: _ink,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 7),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 8.0;
                final pillWidth = (constraints.maxWidth - spacing * 3) / 4;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (
                      var rowIndex = 0;
                      rowIndex < intervalRows.length;
                      rowIndex++
                    )
                      Padding(
                        padding: EdgeInsets.only(top: rowIndex == 0 ? 0 : 6),
                        child: Wrap(
                          spacing: spacing,
                          children: [
                            for (final minutes in intervalRows[rowIndex])
                              SizedBox(
                                width: pillWidth,
                                child: _frostedChoicePill(
                                  label: minutes == 60
                                      ? '1 jam'
                                      : '$minutes mnt',
                                  selected: _autoSaveIntervalMinutes == minutes,
                                  onPressed: () => unawaited(
                                    selectAutoSaveInterval(minutes),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Icon(Icons.folder_outlined, color: _muted, size: 18),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AppText(
                        'Direktori penyimpanan',
                        style: TextStyle(
                          color: _ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      AppText(
                        directory ?? 'Belum dipilih',
                        translate: directory == null,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _muted,
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _ImportDialogPill(
                  label: 'Pilih folder',
                  icon: Icons.folder_open_rounded,
                  labelOffset: -1,
                  onPressed: () => unawaited(selectAutoSaveDirectory()),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _autoSaveLastError != null
                      ? Icons.error_outline_rounded
                      : _autoSaveEnabled && directory?.isNotEmpty == true
                      ? Icons.check_circle_outline_rounded
                      : Icons.info_outline_rounded,
                  color: statusColor,
                  size: 15,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: AppText(
                    status,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (_autoSaveEnabled && directory?.isNotEmpty == true) ...[
              const SizedBox(height: 4),
              AppText(
                'File: pocketr-autosave.pcktr',
                style: TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          ],
        ),
      );
    },
  );

  Widget _frostedAutoSaveToggle({required VoidCallback onPressed}) {
    final enabled = _autoSaveEnabled;
    const radius = BorderRadius.all(Radius.circular(99));
    return Semantics(
      button: true,
      toggled: enabled,
      label: 'Auto-save lokal',
      child: Tooltip(
        message: localizeAppText(
          enabled ? 'Nonaktifkan auto-save' : 'Aktifkan auto-save',
        ),
        child: _ButtonPop(
          intensity: 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: enabled
                      ? _blue.withValues(alpha: .22)
                      : const Color(0x1821425b),
                  blurRadius: 9,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                borderRadius: radius,
                splashFactory: NoSplash.splashFactory,
                overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                child: SizedBox(
                  width: 50,
                  height: 30,
                  child: ClipRRect(
                    borderRadius: radius,
                    clipBehavior: Clip.antiAliasWithSaveLayer,
                    child: _windowAwareBlur(
                      sigmaX: 12,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: radius,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: enabled
                                ? [
                                    _blue.withValues(alpha: .58),
                                    _blue.withValues(alpha: .38),
                                  ]
                                : [
                                    Colors.white.withValues(alpha: .7),
                                    const Color(0xffe6f0f8)
                                        .withValues(alpha: .54),
                                  ],
                          ),
                          border: Border.all(
                            color: enabled
                                ? _blue.withValues(alpha: .45)
                                : Colors.white.withValues(alpha: .88),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: AnimatedAlign(
                            alignment: enabled
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x2421425b),
                                    blurRadius: 5,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                clipBehavior: Clip.antiAliasWithSaveLayer,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Colors.white.withValues(alpha: .98),
                                        Colors.white.withValues(alpha: .78),
                                      ],
                                    ),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: .94,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _frostedChoicePill({
    required String label,
    required bool selected,
    required VoidCallback onPressed,
    double fontSize = 11,
  }) {
    const radius = BorderRadius.all(Radius.circular(99));
    return _ButtonPop(
      intensity: .55,
      child: _PillFocusIndicator(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: selected
                    ? _blue.withValues(alpha: .13)
                    : const Color(0x1021425b),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: _windowAwareBlur(
              sigmaX: 10,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onPressed,
                  borderRadius: radius,
                  splashFactory: NoSplash.splashFactory,
                  overlayColor: const WidgetStatePropertyAll(
                    Colors.transparent,
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: selected
                            ? [
                                _blue.withValues(alpha: .2),
                                _blue.withValues(alpha: .11),
                              ]
                            : [
                                Colors.white.withValues(alpha: .7),
                                const Color(0xfff5faff).withValues(alpha: .58),
                              ],
                      ),
                      border: Border.all(
                        color: selected
                            ? _blue.withValues(alpha: .34)
                            : Colors.white.withValues(alpha: .86),
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (selected) ...[
                            Icon(Icons.check_rounded, color: _blue, size: 13),
                            const SizedBox(width: 4),
                          ],
                          AppText(
                            label,
                            style: TextStyle(
                              color: selected ? _blue : _ink,
                              fontSize: fontSize,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editOwners() async {
    final owners = _data.owners
        .map((owner) => Owner(id: owner.id, name: owner.name, pct: owner.pct))
        .toList();
    final nameControllers = owners
        .map((owner) => TextEditingController(text: owner.name))
        .toList();
    final pctControllers = owners
        .map(
          (owner) => TextEditingController(
            text: owner.pct.toString().replaceAll('.', ','),
          ),
        )
        .toList();
    String? error;
    try {
      final updatedOwners = await _showAppDialog<List<Owner>>(
        context: context,
        barrierColor: const Color(0x180f202c),
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            var totalPct = 0.0;
            for (final controller in pctControllers) {
              totalPct +=
                  double.tryParse(
                    controller.text.trim().replaceAll(',', '.'),
                  ) ??
                  0;
            }
            final canSave = (totalPct - 100).abs() < .0001;
            String nextOwnerName() {
              final names = nameControllers
                  .map((controller) => controller.text.trim().toLowerCase())
                  .toSet();
              var number = 1;
              while (names.contains('pemilik $number')) {
                number++;
              }
              return 'Pemilik $number';
            }

            void submitOwners() {
              if (!canSave) {
                setDialogState(
                  () => error =
                      'Total pembagian harus tepat 100% untuk menyimpan.',
                );
                return;
              }
              final updated = <Owner>[];
              for (var index = 0; index < owners.length; index++) {
                final name = nameControllers[index].text.trim();
                final pct = double.tryParse(
                  pctControllers[index].text.trim().replaceAll(',', '.'),
                );
                if (name.isEmpty) {
                  setDialogState(
                    () =>
                        error = 'Nama pemilik ${index + 1} tidak boleh kosong.',
                  );
                  return;
                }
                if (pct == null || pct < 0 || pct > 100) {
                  setDialogState(
                    () => error =
                        'Persentase harus berupa angka antara 0 sampai 100.',
                  );
                  return;
                }
                updated.add(Owner(id: owners[index].id, name: name, pct: pct));
              }
              Navigator.pop(dialogContext, updated);
            }

            Widget ownerInput({
              required TextEditingController controller,
              required bool percentage,
              required VoidCallback onChanged,
              bool isLast = false,
            }) => SizedBox(
              height: 35,
              child: _liquidInputSurface(
                minHeight: 35,
                verticalPadding: 0,
                child: _offsetInputText(
                  TextField(
                    controller: controller,
                    keyboardType: percentage
                        ? const TextInputType.numberWithOptions(decimal: true)
                        : TextInputType.text,
                    textInputAction: percentage
                        ? TextInputAction.done
                        : TextInputAction.done,
                    textAlign: percentage ? TextAlign.center : TextAlign.start,
                    textAlignVertical: TextAlignVertical.center,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 13,
                      height: 1,
                    ),
                    decoration: InputDecoration(
                      filled: false,
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: _singleLineInputPadding,
                      hintText: percentage
                          ? null
                          : localizeAppText('Nama pemilik'),
                      hintStyle: const TextStyle(
                        color: Color(0xff8da0ae),
                        fontSize: 13,
                      ),
                      suffixText: percentage ? '%' : null,
                      suffixStyle: const TextStyle(color: _muted, fontSize: 13),
                    ),
                    onChanged: (_) => onChanged(),
                    onSubmitted: (_) => percentage && isLast
                        ? submitOwners()
                        : FocusScope.of(context).nextFocus(),
                  ),
                  percentage
                      ? _ownerPercentageInputOffset
                      : _ownerNameInputOffset,
                ),
              ),
            );

            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 24,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 480,
                  maxHeight: MediaQuery.sizeOf(context).height * .82,
                ),
                child: _FrostedSurface(
                  borderRadius: BorderRadius.circular(26),
                  tintColor: _popupTintColor,
                  tintOpacity: _popupTintOpacity,
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
                  blurSigma: 18,
                  prominentShadow: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: AppText(
                              'Ubah pemilik',
                              style: TextStyle(
                                color: _ink,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          _PopIconButton(
                            tooltip: localizeAppText('Tutup'),
                            onPressed: () => Navigator.pop(dialogContext),
                            style: IconButton.styleFrom(
                              foregroundColor: _muted,
                              backgroundColor: Colors.white.withValues(
                                alpha: .5,
                              ),
                              minimumSize: const Size(32, 32),
                              padding: EdgeInsets.zero,
                            ),
                            icon: const Icon(Icons.close, size: 17),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const AppText(
                        'Atur nama dan porsi pembagian untuk setiap pemilik.',
                        style: TextStyle(
                          color: _muted,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _ImportDialogPill(
                          icon: Icons.person_add_alt_1_outlined,
                          label: 'Tambah pemilik',
                          labelOffset: 0,
                          onPressed: () {
                            setDialogState(() {
                              final name = nextOwnerName();
                              owners.add(
                                Owner(id: makeId(), name: name, pct: 0),
                              );
                              nameControllers.add(
                                TextEditingController(text: name),
                              );
                              pctControllers.add(
                                TextEditingController(text: '0'),
                              );
                              error = null;
                            });
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (owners.isNotEmpty)
                                const Padding(
                                  padding: EdgeInsets.fromLTRB(8, 0, 0, 6),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: AppText(
                                          'Nama pemilik',
                                          style: TextStyle(
                                            color: _muted,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: AppText(
                                          'Persentase',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: _muted,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      SizedBox(width: 4),
                                      SizedBox(width: 35),
                                    ],
                                  ),
                                ),
                              for (
                                var index = 0;
                                index < owners.length;
                                index++
                              )
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: ownerInput(
                                          controller: nameControllers[index],
                                          percentage: false,
                                          onChanged: () {
                                            if (error != null) {
                                              setDialogState(
                                                () => error = null,
                                              );
                                            }
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: ownerInput(
                                          controller: pctControllers[index],
                                          percentage: true,
                                          isLast: index == owners.length - 1,
                                          onChanged: () {
                                            setDialogState(() => error = null);
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      SizedBox(
                                        width: 35,
                                        height: 35,
                                        child: _FrostedSurface(
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                          tintColor: const Color(0xffffe8e6),
                                          tintOpacity: .9,
                                          padding: EdgeInsets.zero,
                                          shadow: false,
                                          blurSigma: 14,
                                          child: _PopIconButton(
                                            tooltip: localizeAppText(
                                              'Hapus pemilik ${index + 1}',
                                            ),
                                            onPressed: () {
                                              final nameController =
                                                  nameControllers[index];
                                              final pctController =
                                                  pctControllers[index];
                                              setDialogState(() {
                                                owners.removeAt(index);
                                                nameControllers.removeAt(index);
                                                pctControllers.removeAt(index);
                                                error = null;
                                              });
                                              nameController.dispose();
                                              pctController.dispose();
                                            },
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              color: _red,
                                              size: 17,
                                            ),
                                            style: IconButton.styleFrom(
                                              minimumSize: const Size(35, 35),
                                              padding: EdgeInsets.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                              shape: const CircleBorder(),
                                              backgroundColor:
                                                  Colors.transparent,
                                              overlayColor: Colors.transparent,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: AppText(
                          'Total pembagian ${formatNumber(totalPct, decimals: 2)}%'
                          '${canSave ? ' · sudah 100%' : ' · harus 100% untuk menyimpan'}',
                          style: TextStyle(
                            color: canSave ? _green : _orange,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 8),
                        AppText(
                          error!,
                          style: const TextStyle(color: _red, fontSize: 12),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          _ImportDialogPill(
                            label: 'Batal',
                            labelOffset: 0,
                            onPressed: () => Navigator.pop(dialogContext),
                          ),
                          const SizedBox(width: 8),
                          _ImportDialogPill(
                            label: 'Simpan',
                            labelOffset: 0,
                            blue: true,
                            onPressed: canSave ? submitOwners : null,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
      if (updatedOwners == null || !mounted) return;
      setState(() => _data.owners = updatedOwners);
      if (await _save()) _message('Data pemilik berhasil diperbarui.');
    } finally {
      // Dialog masih beranimasi tutup; tunggu sebelum dispose controller.
      final controllers = [...nameControllers, ...pctControllers];
      Future<void>.delayed(const Duration(milliseconds: 500), () {
        for (final controller in controllers) {
          controller.dispose();
        }
      });
    }
  }

  Future<void> _addSale([Sale? existing]) async {
    final initialPlatform =
        existing?.platform ?? (_marketFilter == 'all' ? null : _marketFilter);
    Future<bool> saveSale(Sale sale) async {
      setState(() {
        _data.sales.add(sale);
        _month = sale.date.substring(0, 7);
      });
      final saved = await _save();
      if (saved) _message('Penjualan tersimpan.');
      return saved;
    }

    final result = await showGeneralDialog<Sale>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => _SaleDialog(
        data: _data,
        initial: existing,
        initialPlatform: initialPlatform,
        onSaveAndAdd: existing == null ? saveSale : null,
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
    if (result == null) return;
    final oldMonth = _month;
    final index = _data.sales.indexWhere((sale) => sale.id == result.id);
    setState(() {
      if (index < 0) {
        _data.sales.add(result);
      } else {
        _data.sales[index] = result;
      }
      _month = result.date.substring(0, 7);
    });
    await _save();
    var message = existing == null
        ? 'Penjualan tersimpan.'
        : 'Penjualan diperbarui.';
    if (oldMonth != _month) {
      message += ' Periode ${monthLabel(_month)}.';
    }
    _message(message);
  }

  Future<void> _deleteSale(Sale sale) async {
    if (!await _confirm(
      'Hapus penjualan?',
      'Catatan penjualan ini akan dihapus.',
    )) {
      return;
    }
    setState(() => _data.sales.removeWhere((item) => item.id == sale.id));
    await _save();
  }

  Future<void> _deleteAllSales(List<Sale> sales) async {
    if (sales.isEmpty) return;
    final count = formatNumber(sales.length);
    final periode = monthLabel(_month);
    // Peringatan 1
    final first = await _confirm(
      'Hapus semua penjualan?',
      '$count catatan penjualan di daftar $periode akan dihapus.',
      translateBody: false,
      confirmLabel: 'Lanjutkan',
    );
    if (!first || !mounted) return;
    // Peringatan 2
    final second = await _confirm(
      'Yakin hapus semua?',
      'Tindakan ini tidak bisa dibatalkan. $count catatan penjualan akan hilang permanen.',
      translateBody: false,
      confirmLabel: 'Ya, hapus semua',
    );
    if (!second || !mounted) return;
    final ids = sales.map((sale) => sale.id).toSet();
    setState(() => _data.sales.removeWhere((sale) => ids.contains(sale.id)));
    await _save();
    _message('$count catatan penjualan dihapus.');
  }

  Future<void> _addExpense(String category, [Expense? existing]) async {
    Future<bool> saveExpense(Expense result) async {
      final index = _data.expenses.indexWhere(
        (expense) => expense.id == result.id,
      );
      setState(() {
        if (index < 0) {
          _data.expenses.add(result);
        } else {
          _data.expenses[index] = result;
        }
        if (category == 'thr') _month = result.month;
      });
      return _save();
    }

    final result = await showGeneralDialog<Expense>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => _ExpenseDialog(
        category: category,
        products: _data.products,
        ppnPct: _data.ppnPct,
        month: _month,
        isWindowMaximized: _windowIsMaximized,
        initial: existing,
        onSaveAndAdd: saveExpense,
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
    if (result == null) return;
    if (!await saveExpense(result)) return;
    _message('Pengeluaran tersimpan.');
  }

  String _previousMonthOf(String month) {
    final parts = month.split('-');
    final date = DateTime(int.parse(parts[0]), int.parse(parts[1]) - 1);
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}';
  }

  Future<void> _copyExpensesFromLastMonth(String category) async {
    final previous = _previousMonthOf(_month);
    final source = _data.expenses
        .where((e) => e.month == previous && e.category == category)
        .toList();
    if (source.isEmpty) {
      _message('Tidak ada data di ${monthLabel(previous)}.', isError: true);
      return;
    }
    String keyOf(Expense e) =>
        '${e.name}|${e.amount}|${e.platform}|${e.productId}';
    final already = _data.expenses
        .where((e) => e.month == _month && e.category == category)
        .map(keyOf)
        .toSet();
    final toCopy = source.where((e) => !already.contains(keyOf(e))).toList();
    if (toCopy.isEmpty) {
      _message(
        'Semua data dari ${monthLabel(previous)} sudah ada di bulan ini.',
      );
      return;
    }
    final ok = await _confirm(
      'Salin dari bulan lalu?',
      '${toCopy.length} catatan dari ${monthLabel(previous)} '
          'akan disalin ke ${monthLabel(_month)}.',
      confirmLabel: 'Salin',
      confirmBlue: true,
    );
    if (!ok) return;
    final lastDay = DateTime(
      int.parse(_month.substring(0, 4)),
      int.parse(_month.substring(5, 7)) + 1,
      0,
    ).day;
    String dateFor(Expense e) {
      if (category != 'thr') return '';
      final day = e.date.length >= 10
          ? (int.tryParse(e.date.substring(8, 10)) ?? 1)
          : 1;
      return '$_month-${day.clamp(1, lastDay).toString().padLeft(2, '0')}';
    }

    setState(() {
      for (final e in toCopy) {
        _data.expenses.add(
          Expense(
            category: category,
            date: dateFor(e),
            month: _month,
            name: e.name,
            amount: e.amount,
            note: e.note,
            platform: e.platform,
            productId: e.productId,
            productName: e.productName,
            ppn: e.ppn,
          ),
        );
      }
    });
    if (!await _save()) return;
    _message('${toCopy.length} catatan disalin dari ${monthLabel(previous)}.');
  }

  Widget _copyLastMonthButton(String category) {
    void onPressed() => _copyExpensesFromLastMonth(category);
    // Desktop: tombol teks.
    if (!Platform.isAndroid && !Platform.isIOS) {
      return _PocketRActionButton(
        icon: Icons.event_repeat_outlined,
        label: 'Salin dari bulan lalu',
        labelOffset: -1,
        onPressed: onPressed,
      );
    }
    // Mobile: tombol bulat, icon saja.
    return _ButtonPop(
      child: Tooltip(
        message: localizeAppText('Salin dari bulan lalu'),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: .62),
                const Color(0xfff5faff).withValues(alpha: .58),
              ],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1421425b),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(Icons.event_repeat, size: 18, color: _blue),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _deleteExpense(Expense expense) async {
    if (!await _confirm('Hapus data?', 'Catatan ini akan dihapus.')) return;
    setState(() => _data.expenses.removeWhere((item) => item.id == expense.id));
    await _save();
  }

  Future<void> _addProduct([Product? existing]) async {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) =>
          _ProductDialog(initial: existing, onSave: _saveProduct),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
  }

  Future<void> _editProductPrice(Product product) async {
    final value = await showGeneralDialog<double>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) =>
          _ProductPriceDialog(initialPrice: product.price),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
    if (value == null || !mounted || value == product.price) return;
    setState(() => product.price = value);
    if (await _save()) _message('Harga jual tersimpan.');
  }

  Future<void> _saveProduct(Product product) async {
    final index = _data.products.indexWhere((item) => item.id == product.id);
    setState(() {
      if (index < 0) {
        _data.products.add(product);
      } else {
        _data.products[index] = product;
      }
      _selectedProductId = product.id;
    });
    await _save();
    _message('Produk tersimpan.');
  }

  Future<void> _deleteProduct(Product product) async {
    final confirmed = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogContext, animation, secondaryAnimation) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: _FrostedSurface(
              borderRadius: BorderRadius.circular(26),
              tintColor: _popupTintColor,
              tintOpacity: _popupTintOpacity,
              padding: const EdgeInsets.all(24),
              blurSigma: 18,
              prominentShadow: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: _red.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.delete_outline,
                          color: _red,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: AppText(
                          'Hapus produk?',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      _PopIconButton(
                        tooltip: localizeAppText('Tutup'),
                        onPressed: () => Navigator.pop(dialogContext, false),
                        style: IconButton.styleFrom(
                          foregroundColor: _muted,
                          backgroundColor: Colors.white.withValues(alpha: .44),
                          minimumSize: const Size(32, 32),
                          padding: EdgeInsets.zero,
                        ),
                        icon: const Icon(Icons.close, size: 17),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  AppText(
                    '“${product.name}” akan dihapus. Riwayat penjualan produk tetap tersimpan.',
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 13,
                      height: 1.5,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _ImportDialogPill(
                        label: 'Batal',
                        labelOffset: 0,
                        onPressed: () => Navigator.pop(dialogContext, false),
                      ),
                      const SizedBox(width: 8),
                      _ImportDialogPill(
                        label: 'Hapus',
                        danger: true,
                        labelOffset: 0,
                        onPressed: () => Navigator.pop(dialogContext, true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
    if (confirmed != true) {
      return;
    }
    setState(() {
      _data.products.removeWhere((item) => item.id == product.id);
      _productImageSources.remove(product.id);
      _productImageProviders.remove(product.id);
      _selectedProductId = _data.products.firstOrNull?.id;
    });
    await _saveApplicationImage('product:${product.id}', '', null);
    await _save();
  }

  Future<void> _removeProductImage(Product product) async {
    setState(() {
      product.img = '';
      _productImageSources.remove(product.id);
      _productImageProviders.remove(product.id);
    });
    await _saveApplicationImage('product:${product.id}', '', null);
    await _save(rebuild: false);
  }

  Future<void> _pickProductImage(Product product) async {
    try {
      final picked = await _withOutsideDismissedPicker(
        () => FilePicker.platform.pickFiles(
          dialogTitle: localizeAppText('Pilih gambar produk'),
          type: FileType.custom,
          allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
          withData: true,
          lockParentWindow: true,
        ),
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null) {
        throw const FormatException('Isi berkas foto tidak terbaca.');
      }
      final mime = _imageMimeFromName(file.name);
      await LocalFileArchive.instance.saveApplicationImage(
        key: 'product:${product.id}',
        mime: mime,
        bytes: bytes,
      );
      setState(() => product.img = 'data:$mime;base64,${base64Encode(bytes)}');
      await _save(rebuild: false);
    } catch (error) {
      _message('Foto produk tidak bisa dibuka: $error', isError: true);
    }
  }

  Future<void> _addProductMaterial(
    Product product, [
    MaterialCost? existing,
  ]) async {
    final result = await showGeneralDialog<MaterialCost>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) =>
          _MaterialDialog(initial: existing, catalog: _data.materials),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
    if (result == null) return;
    await _saveProductMaterial(product, result);
  }

  Future<void> _saveProductMaterial(
    Product product,
    MaterialCost result,
  ) async {
    final index = product.materials.indexWhere((item) => item.id == result.id);
    setState(() {
      if (index < 0) {
        product.materials.add(result);
      } else {
        product.materials[index] = result;
      }
    });
    await _save();
  }

  Future<void> _addCatalogMaterial({
    MaterialCost? existing,
    MaterialCategory category = MaterialCategory.bahanBaku,
  }) async {
    Future<bool> saveAndAdd(MaterialCost material) async {
      setState(() => _data.materials.add(material));
      if (await _save()) return true;
      if (mounted) {
        setState(() => _data.materials.remove(material));
      }
      return false;
    }

    final result = await showGeneralDialog<MaterialCost>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => _MaterialDialog(
        initial: existing,
        category: existing?.category ?? category,
        onSaveAndAdd: existing == null ? saveAndAdd : null,
        onError: (error) =>
            _message('Bahan gagal disimpan: $error', isError: true),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
    if (result == null) return;
    final index = _data.materials.indexWhere((item) => item.id == result.id);
    setState(() {
      if (index < 0) {
        _data.materials.add(result);
      } else {
        _data.materials[index] = result;
      }
    });
    await _save();
  }

  Future<void> _deleteAllProducts() async {
    final products = List<Product>.of(_data.products);
    if (products.isEmpty) return;
    final count = formatNumber(products.length);
    // Peringatan 1
    final first = await _confirm(
      'Hapus semua produk?',
      '$count produk beserta stoknya akan dihapus. Riwayat penjualan tetap tersimpan.',
      translateBody: false,
      confirmLabel: 'Lanjutkan',
    );
    if (!first || !mounted) return;
    // Peringatan 2
    final second = await _confirm(
      'Yakin hapus semua produk?',
      'Tindakan ini tidak bisa dibatalkan. $count produk akan hilang permanen.',
      translateBody: false,
      confirmLabel: 'Ya, hapus semua',
    );
    if (!second || !mounted) return;
    setState(() {
      for (final product in products) {
        _productImageSources.remove(product.id);
        _productImageProviders.remove(product.id);
      }
      _data.products.clear();
      _selectedProductId = null;
    });
    for (final product in products) {
      await _saveApplicationImage('product:${product.id}', '', null);
    }
    await _save();
    _message('$count produk dihapus.');
  }

  Future<void> _deleteAllMaterials() async {
    // Hapus semua rincian bahan baku HANYA pada produk yang sedang dipilih.
    final product = _data.productById(_selectedProductId ?? '');
    if (product == null) return;
    if (product.materials.isEmpty) {
      _message('Produk ini belum punya rincian bahan baku.');
      return;
    }
    final count = formatNumber(product.materials.length);
    // Peringatan 1
    final first = await _confirm(
      'Hapus semua bahan baku?',
      '$count rincian bahan baku pada "${product.name}" akan dihapus. HPP produk ini menjadi Rp 0. Produk lain tidak terpengaruh.',
      translateBody: false,
      confirmLabel: 'Lanjutkan',
    );
    if (!first || !mounted) return;
    // Peringatan 2
    final second = await _confirm(
      'Yakin hapus semua bahan baku?',
      'Tindakan ini tidak bisa dibatalkan. $count rincian bahan baku pada "${product.name}" akan hilang permanen.',
      translateBody: false,
      confirmLabel: 'Ya, hapus semua',
    );
    if (!second || !mounted) return;
    setState(() => product.materials.clear());
    await _save();
    _message('$count rincian bahan baku "${product.name}" dihapus.');
  }

  Future<void> _deleteAllCatalogMaterials(MaterialCategory category) async {
    final isCost = category == MaterialCategory.ongkosJahit;
    final items = _data.materials
        .where((item) => item.category == category)
        .toList();
    if (items.isEmpty) return;
    final label = isCost ? 'ongkos' : 'bahan baku';
    final count = formatNumber(items.length);
    final first = await _confirm(
      'Hapus semua $label?',
      '$count $label di daftar akan dihapus. Rincian HPP di setiap produk tetap tersimpan.',
      translateBody: false,
      confirmLabel: 'Lanjutkan',
    );
    if (!first || !mounted) return;
    final second = await _confirm(
      'Yakin hapus semua $label?',
      'Tindakan ini tidak bisa dibatalkan. $count $label akan hilang permanen.',
      translateBody: false,
      confirmLabel: 'Ya, hapus semua',
    );
    if (!second || !mounted) return;
    setState(() {
      final byId = {for (final item in items) item.id: item};
      for (final product in _data.products) {
        for (final detail in product.materials) {
          final material = byId[detail.ref];
          if (material != null) {
            detail
              ..name = material.name
              ..unit = material.unit
              ..price = material.price
              ..category = material.category
              ..ref = null;
          }
        }
      }
      _data.materials.removeWhere((item) => item.category == category);
    });
    await _save();
    _message('$count $label dihapus.');
  }

  Future<void> _deleteCatalogMaterial(MaterialCost material) async {
    if (!await _confirm(
      'Hapus bahan baku?',
      material.name,
      translateBody: false,
    )) {
      return;
    }
    setState(() {
      for (final product in _data.products) {
        for (final item in product.materials) {
          if (item.ref == material.id) {
            item
              ..name = material.name
              ..unit = material.unit
              ..price = material.price
              ..category = material.category
              ..ref = null;
          }
        }
      }
      _data.materials.removeWhere((item) => item.id == material.id);
    });
    await _save();
  }

  Future<void> _editStock(
    Product product, {
    bool editCurrentBalance = false,
  }) async {
    final result = await _showAppDialog<_StockDialogResult>(
      context: context,
      barrierColor: const Color(0x180f202c),
      builder: (dialogContext) => Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(dialogContext).bottom,
          ),
          child: _StockDialog(
            products: _data.products,
            initialProduct: product,
            editCurrentBalance: editCurrentBalance,
            initialBalances: editCurrentBalance
                ? _data.stockByColor(product)
                : const {},
            onSaveAndAdd: _saveStockEntry,
          ),
        ),
      ),
    );
    if (result == null) return;
    await _saveStockEntry(result);
  }

  Future<void> _deleteProductStock(Product product) async {
    if (product.stock == null) return;
    final first = await _confirm(
      'Hapus semua stok?',
      'Seluruh catatan stok "${product.name}" akan dihapus. Produk dan riwayat penjualan tetap tersimpan.',
      translateBody: false,
      confirmLabel: 'Lanjutkan',
    );
    if (!first || !mounted) return;
    final second = await _confirm(
      'Yakin hapus semua stok?',
      'Tindakan ini tidak bisa dibatalkan. Stok "${product.name}" akan hilang permanen.',
      translateBody: false,
      confirmLabel: 'Ya, hapus semua',
    );
    if (!second || !mounted) return;
    setState(() => product.stock = null);
    await _save();
    _message('Stok "${product.name}" dihapus.');
  }

  Future<void> _saveStockEntry(_StockDialogResult result) async {
    final selectedProduct = _data.products
        .where((item) => item.id == result.productId)
        .firstOrNull;
    if (selectedProduct == null) {
      _message('Produk stok tidak ditemukan.', isError: true);
      return;
    }
    setState(() {
      selectedProduct.stock = result.stock;
      _selectedProductId = selectedProduct.id;
      _productTab = 'produk';
    });
    await _save();
    _message('Stok tersimpan.');
  }

  Future<void> _selectMonth(Rect? anchorRect) async {
    final current = _month.split('-');
    final screenSize = MediaQuery.sizeOf(context);

    // Ubah posisi tombol ke koordinat layar aplikasi (penting di Android
    // karena tampilannya diskalakan 0.85)
    final overlayBox = Overlay.of(
      context,
      rootOverlay: true,
    ).context.findRenderObject();
    final anchor = (anchorRect != null && overlayBox is RenderBox)
        ? Rect.fromPoints(
            overlayBox.globalToLocal(anchorRect.topLeft),
            overlayBox.globalToLocal(anchorRect.bottomRight),
          )
        : anchorRect;

    final pickerWidth = (screenSize.width - 32).clamp(0.0, 340.0);
    final pickerLeft = anchor == null
        ? (screenSize.width - pickerWidth) / 2
        : (anchor.center.dx - pickerWidth / 2).clamp(
            16.0,
            screenSize.width - pickerWidth - 16,
          );
    const estimatedPickerHeight = 260.0;
    final pickerTop = anchor == null
        ? MediaQuery.paddingOf(context).top + 72
        : (anchor.bottom + 8).clamp(
            12.0,
            (screenSize.height - estimatedPickerHeight - 12).clamp(
              12.0,
              double.infinity,
            ),
          );
    // Pusat animasi = tengah tombol bulan (relatif ke popup)
    final pivot = anchor == null
        ? Offset(pickerWidth / 2, 0)
        : Offset(anchor.center.dx - pickerLeft, anchor.center.dy - pickerTop);

    final result = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent, // tanpa layer gelap
      transitionDuration: const Duration(milliseconds: 300),
      // Penting: matikan fade bawaan (penyebab blur kedip)
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          child,
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final selectedYear = int.parse(current[0]);
        var year = selectedYear;
        var selectedMonth = int.parse(current[1]);
        var yearSlideDirection = 1.0;
        final pickerAnimation = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Stack(
              children: [
                Positioned(
                  left: pickerLeft,
                  top: pickerTop,
                  width: pickerWidth,
                  child: AnimatedBuilder(
                    animation: pickerAnimation,
                    child: RepaintBoundary(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 340,
                          maxHeight: screenSize.height * .62,
                        ),
                        child: _FrostedSurface(
                          borderRadius: BorderRadius.circular(28),
                          tintColor: const Color(0xffe8f4fa),
                          tintOpacity: .98,
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                          blurSigma: 14,
                          prominentShadow: true,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                height: 40,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _CalendarHeaderButton(
                                          key: const ValueKey(
                                            'month-year-previous',
                                          ),
                                          surfaceKey: const ValueKey(
                                            'month-year-previous-surface',
                                          ),
                                          icon: Icons.chevron_left,
                                          tooltip: 'Tahun sebelumnya',
                                          baseColor: _blue,
                                          onPressed: () => setDialogState(() {
                                            year--;
                                            yearSlideDirection = -1;
                                          }),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                          ),
                                          child: AppText(
                                            '$year',
                                            style: const TextStyle(
                                              color: _ink,
                                              fontSize: 20,
                                              fontWeight: FontWeight.w700,
                                              decoration: TextDecoration.none,
                                            ),
                                          ),
                                        ),
                                        _CalendarHeaderButton(
                                          key: const ValueKey(
                                            'month-year-next',
                                          ),
                                          surfaceKey: const ValueKey(
                                            'month-year-next-surface',
                                          ),
                                          icon: Icons.chevron_right,
                                          tooltip: 'Tahun berikutnya',
                                          baseColor: _blue,
                                          onPressed: () => setDialogState(() {
                                            year++;
                                            yearSlideDirection = 1;
                                          }),
                                        ),
                                      ],
                                    ),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: _CalendarHeaderButton(
                                        key: const ValueKey(
                                          'month-picker-close',
                                        ),
                                        surfaceKey: const ValueKey(
                                          'month-picker-close-surface',
                                        ),
                                        icon: Icons.close,
                                        tooltip: 'Tutup',
                                        onPressed: () =>
                                            Navigator.pop(dialogContext),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 15),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 280),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                layoutBuilder: (currentChild, _) =>
                                    currentChild ?? const SizedBox.shrink(),
                                transitionBuilder: (child, animation) {
                                  final isCurrentYear =
                                      child.key == ValueKey<int>(year);
                                  final horizontalDirection = isCurrentYear
                                      ? yearSlideDirection
                                      : -yearSlideDirection;
                                  final slide = Tween<Offset>(
                                    begin: Offset(horizontalDirection, 0),
                                    end: Offset.zero,
                                  ).animate(animation);
                                  return ClipRect(
                                    child: SlideTransition(
                                      position: slide,
                                      child: FadeTransition(
                                        opacity: animation,
                                        child: child,
                                      ),
                                    ),
                                  );
                                },
                                child: _PocketRMonthGrid(
                                  key: ValueKey<int>(year),
                                  year: year,
                                  selectedMonth: year == selectedYear
                                      ? selectedMonth
                                      : null,
                                  columns: 3,
                                  onSelected: (month) => Navigator.pop(
                                    dialogContext,
                                    '$year-${month.toString().padLeft(2, '0')}',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    builder: (context, child) => Opacity(
                      opacity: Platform.isAndroid ? _popupFade(animation) : 1,
                      child: Transform.scale(
                        scale: pickerAnimation.value.clamp(0.0, 1.2),
                        alignment: Alignment.topLeft,
                        origin: pivot,
                        child: child,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    if (result != null) {
      _setMonth(result);
    }
  }

  @override
  Widget build(BuildContext context) =>
      _WindowZoomAnimation(child: _buildContent(context));

  Widget _buildContent(BuildContext context) {
    if (_loading && (Platform.isAndroid || Platform.isIOS)) {
      return const _StartupLoadingScreen();
    }
    if (_loadError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 42),
                const SizedBox(height: 12),
                AppText(_loadError!, textAlign: TextAlign.center),
                const SizedBox(height: 14),
                _PocketRActionButton(
                  icon: null,
                  blue: true,
                  label: 'Coba lagi',
                  onPressed: _load,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      resizeToAvoidBottomInset: false,
      body: DecoratedBox(
        decoration: BoxDecoration(
          color: _isDesktop ? const Color(0xffc8e0e8) : null,
          gradient: _isDesktop
              ? null
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xffb8ddf4),
                    Color(0xff76c7d8),
                    Color(0xffa7d6df),
                  ],
                ),
        ),
        child: RepaintBoundary(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final calculatorCollapsed = _calculatorCollapsed;
              const calculatorWidthFull = 315.0;
              const calculatorHeightFull = 433.0;
              const calculatorBottomMargin = 30.0;
              final calculatorWidth = calculatorCollapsed
                  ? 240.0
                  : calculatorWidthFull;
              final calculatorHeight = calculatorCollapsed
                  ? 48.0
                  : calculatorHeightFull;
              const desktopSidebarWidth =
                  230.0; // <-- baris yang hilang, tambahin lagi
              final maxLeft = (constraints.maxWidth - calculatorWidth).clamp(
                0.0,
                constraints.maxWidth,
              );
              final maxTop =
                  (constraints.maxHeight -
                          calculatorHeight -
                          calculatorBottomMargin)
                      .clamp(0.0, constraints.maxHeight);
              Offset calculatorLocalPosition(Offset globalPosition) {
                final renderObject = _calculatorLayerKey.currentContext
                    ?.findRenderObject();
                if (renderObject is! RenderBox) return globalPosition;
                return renderObject.globalToLocal(globalPosition);
              }

              return Stack(
                key: _calculatorLayerKey,
                children: [
                  const Positioned(
                    top: -110,
                    left: -80,
                    child: _Glow(color: Color(0x66e6f6ff), size: 360),
                  ),
                  const Positioned(
                    bottom: -170,
                    right: -100,
                    child: _Glow(color: Color(0x6678a8d6), size: 420),
                  ),
                  SafeArea(
                    child: _isDesktop
                        ? Row(
                            children: [
                              SizedBox(
                                width: desktopSidebarWidth,
                                child: RepaintBoundary(
                                  child: Container(
                                    color: Colors.white.withValues(alpha: .1),
                                    child: _sidebar(),
                                  ),
                                ),
                              ),
                              Container(
                                width: 1,
                                color: _ink.withValues(alpha: .08),
                              ),
                              Expanded(
                                child: RepaintBoundary(
                                  child: Container(
                                    color: Colors.white.withValues(alpha: .08),
                                    child: _page(),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : _page(),
                  ),
                  if (Platform.isAndroid)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: MediaQuery.viewPaddingOf(context).top,
                      child: const IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: [
                                Color(0xffb9ddf4),
                                Color(0xffb4dbf2),
                                Color(0xffaed9ef),
                                Color(0xffabd8ee),
                                Color(0xffa5d6e8),
                                Color(0xffa0d4ee),
                              ],
                              stops: [0, .2, .4, .6, .8, 1],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (Platform.isAndroid)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: MediaQuery.viewPaddingOf(context).bottom,
                      child: const IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: [
                                Color(0xff94d0dc),
                                Color(0xff95ceda),
                                Color(0xff9acedd),
                                Color(0xff9fd4db),
                                Color(0xff9ed3dd),
                                Color(0xffa7d6e0),
                              ],
                              stops: [0, .2, .4, .6, .8, 1],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_isDesktop)
                    Positioned(
                      top: 0,
                      left: desktopSidebarWidth + 1,
                      right: 0,
                      child: Center(child: _desktopDragZone()),
                    ),
                  if (!_isDesktop)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: _mobileNavigationDock(),
                    ),
                  if (_calculatorMounted)
                    ValueListenableBuilder<Offset?>(
                      valueListenable: _calculatorPosition,
                      builder: (context, savedPosition, _) {
                        final calculatorPosition =
                            savedPosition ??
                            Offset(
                              260,
                              (constraints.maxHeight - calculatorHeightFull) /
                                  2,
                            );
                        final visibleCalculatorPosition = Offset(
                          calculatorPosition.dx.clamp(0.0, maxLeft),
                          calculatorPosition.dy.clamp(0.0, maxTop),
                        );
                        return Positioned(
                          left: 0,
                          top: 0,
                          child: Transform.translate(
                            offset: Offset(
                              visibleCalculatorPosition.dx,
                              visibleCalculatorPosition.dy,
                            ),
                            child: IgnorePointer(
                              ignoring: !_calculatorOpen,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(
                                  begin: 0,
                                  end: _calculatorOpen ? 1 : 0,
                                ),
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                builder: (context, progress, child) => Opacity(
                                  opacity: progress,
                                  child: Transform.scale(
                                    scale: .9 + (.1 * progress),
                                    alignment: Alignment.centerLeft,
                                    child: child,
                                  ),
                                ),
                                child: RepaintBoundary(
                                  child: _CalculatorWindow(
                                    onClose: _closeCalculator,
                                    collapsed: calculatorCollapsed,
                                    canCollapse: true,
                                    onToggleCollapsed: () {
                                      // Kunci posisi tampilan saat ini (sudah
                                      // ter-clamp) agar top-left tidak loncat
                                      // ke bawah saat minimize.
                                      _calculatorPosition.value =
                                          visibleCalculatorPosition;
                                      setState(
                                        () => _calculatorCollapsed =
                                            !_calculatorCollapsed,
                                      );
                                    },
                                    onDragStart: (globalPosition) {
                                      _calculatorGrabOffset =
                                          calculatorLocalPosition(
                                            globalPosition,
                                          ) -
                                          visibleCalculatorPosition;
                                    },
                                    onDrag: (globalPosition) {
                                      final grabOffset =
                                          _calculatorGrabOffset ?? Offset.zero;
                                      final position =
                                          calculatorLocalPosition(
                                            globalPosition,
                                          ) -
                                          grabOffset;
                                      final clamped = Offset(
                                        position.dx.clamp(0.0, maxLeft),
                                        position.dy.clamp(0.0, maxTop),
                                      );
                                      _calculatorPosition.value = clamped;
                                    },
                                    onDragEnd: () =>
                                        _calculatorGrabOffset = null,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _sidebar() => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 12, 14),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 14, top: 8, bottom: 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: _MacTrafficLights(
              onMinimize: _minimizeWindow,
              onToggleMaximize: _toggleMaximizeWindow,
            ),
          ),
        ),
        const SizedBox(height: 8),
        _SidebarProfile(
          businessName: _data.businessName,
          image: _profileImage(_data.logo),
          subtitle: _data.tagline,
          onTap: _editSidebarProfile,
          onTapDown: (details) => _profileTapDetails = details,
        ),
        const SizedBox(height: 18),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: ValueListenableBuilder<int>(
              valueListenable: _navigationRefresh,
              builder: (context, _, _) => _NavMenu(
                items: _navigation,
                utilityItems: _sidebarUtilities,
                calculatorButtonKey: _calculatorButtonKey,
                selectedValue: _tab,
                onSelected: _navigate,
                onUtilitySelected: _runUtility,
              ),
            ),
          ),
        ),
      ],
    ),
  );
  Future<void> _showNotes() {
    // Mobile: halaman penuh. Desktop: dialog.
    if (!_isDesktop) {
      return _openFullPage(
        'Catatan',
        (pageContext) => const _NotesDialog(fullPage: true),
      );
    }
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogContext, animation, secondaryAnimation) =>
          _NotesDialog(onClose: () => Navigator.pop(dialogContext)),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
  }

  void _runUtility(String action) {
    if (action == 'open-file') unawaited(_restore());
    if (action == 'save-file') _backup();
    if (action == 'export-excel') _exportExcel();
    if (action == 'calculator') _openCalculator();
    if (action == 'notes') _showNotes();
    if (action == 'settings') {
      if (_isDesktop) {
        _showSettings();
      } else {
        _showSettingsPage();
      }
    }
    if (action == 'about') {
      if (_isDesktop) {
        _showAbout();
      } else {
        _showAboutPage();
      }
    }
  }

  void _showMobileMenu() {
    final bottomGap = MediaQuery.of(context).padding.bottom + 12 + 70 + 10;

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 300),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          child,
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        return Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: EdgeInsets.only(right: 15, bottom: bottomGap),
            child: AnimatedBuilder(
              animation: curved,
              child: _mobileMenuPopup(dialogContext),
              builder: (context, child) => Transform.scale(
                scale: curved.value.clamp(0.0, 1.2),
                alignment: Alignment.bottomRight,
                origin: const Offset(-30, 45),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _mobileMenuPopup(BuildContext dialogContext) {
    final radius = BorderRadius.circular(28);
    return SizedBox(
      width: 232,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x3021425b),
              blurRadius: 30,
              offset: Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Stack(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: .62),
                        const Color(0xffd8edf4).withValues(alpha: .45),
                      ],
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final item in _sidebarUtilities)
                          InkWell(
                            borderRadius: BorderRadius.circular(18),
                            splashFactory: NoSplash.splashFactory,
                            highlightColor: Colors.white.withValues(alpha: .5),
                            onTap: () {
                              Navigator.pop(dialogContext);
                              _runUtility(item.$1);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 11,
                              ),
                              child: Row(
                                children: [
                                  Icon(item.$3, size: 21, color: _ink),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: AppText(
                                      item.$2,
                                      style: const TextStyle(
                                        color: _ink,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _GlassEdgePainter(borderRadius: radius),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mobileNavigationDock() => SafeArea(child: _bottomNavigation());
  Widget _navGlass({required Widget child, double opacity = 1}) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(99),
      boxShadow: const [
        BoxShadow(
          color: Color(0x2221425b),
          blurRadius: 14,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: _navGlassBlur(
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(
                  alpha: (Platform.isAndroid ? _mobileNavOpacity : .3) * opacity,
                ),
                const Color(0xffd8edf4).withValues(
                  alpha: (Platform.isAndroid ? _mobileNavOpacity : .3) * opacity,
                ),
              ],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: .5)),
          ),
          child: child,
        ),
      ),
    ),
  );

  // Efek frosted glass nav bar. HP (Android): blur selalu nyala supaya teks di
  // belakang bar nggak tembus. Desktop: tetap pakai perilaku lama.
  // Ubah _mobileNavBlur (makin besar = makin buram) dan _mobileNavOpacity
  // (0-1, makin besar = makin pekat) di bawah ini sesuai selera.
  static const _mobileNavBlur = 24.0;
  static const _mobileNavOpacity = .82;

  Widget _navGlassBlur(Widget content) => Platform.isAndroid
      ? BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: _mobileNavBlur,
            sigmaY: _mobileNavBlur,
          ),
          child: content,
        )
      : _windowAwareBlur(sigmaX: 18, child: content);

  Widget _bottomNavigation() => SafeArea(
    top: false,
    bottom: false,
    child: Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 0, 15, 12),
        child: SizedBox(
          height: 70,
          child: ValueListenableBuilder<int>(
            valueListenable: _navigationRefresh,
            builder: (context, _, _) => Row(
              children: [
                Expanded(
                  child: _navGlass(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final selectedIndex = _navigation.indexWhere(
                          (item) => item.$1 == _tab,
                        );
                        final itemWidth =
                            constraints.maxWidth / _navigation.length;
                        return Stack(
                          children: [
                            if (selectedIndex >= 0)
                              AnimatedPositioned(
                                duration: const Duration(milliseconds: 480),
                                curve: Curves.easeInOutCubicEmphasized,
                                left: selectedIndex * itemWidth + 4,
                                top: 5,
                                bottom: 5,
                                width: itemWidth - 8,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(99),
                                    color: Colors.white.withValues(alpha: .85),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: .9),
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x1821425b),
                                        blurRadius: 7,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            Row(
                              children: [
                                for (final item in _navigation)
                                  Expanded(
                                    child: Material(
                                      color: Colors.transparent,
                                      child: _ButtonPop(
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                          splashFactory: NoSplash.splashFactory,
                                          overlayColor:
                                              const WidgetStatePropertyAll(
                                                Colors.transparent,
                                              ),
                                          onTap: () => _navigate(item.$1),
                                          child: Center(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  item.$3,
                                                  size: 22,
                                                  color: _tab == item.$1
                                                      ? _blue
                                                      : _ink,
                                                ),
                                                const SizedBox(height: 2),
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 3,
                                                      ),
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: AppText(
                                                      item.$2,
                                                      maxLines: 1,
                                                      style: TextStyle(
                                                        color: _tab == item.$1
                                                            ? _blue
                                                            : _muted,
                                                        fontSize: 10,
                                                        fontWeight:
                                                            _tab == item.$1
                                                            ? FontWeight.w700
                                                            : FontWeight.w500,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 70,
                  height: 70,
                  child: _navGlass(
                    opacity: .7,
                    child: Material(
                      color: Colors.transparent,
                      child: _ButtonPop(
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          splashFactory: NoSplash.splashFactory,
                          overlayColor: const WidgetStatePropertyAll(
                            Colors.transparent,
                          ),
                          onTap: _showMobileMenu,
                          child: const Center(
                            child: Icon(
                              Icons.menu_rounded,
                              size: 26,
                              color: _ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  static const _navigation = <(String, String, IconData)>[
    ('ringkasan', 'Ringkasan', Icons.bar_chart_outlined),
    ('penjualan', 'Penjualan', Icons.shopping_bag_outlined),
    ('pengeluaran', 'Pengeluaran', Icons.account_balance_wallet_outlined),
    ('produk', 'Produk & HPP', Icons.inventory_2_outlined),
  ];
  static const _sidebarUtilities = <(String, String, IconData)>[
    ('open-file', 'Buka berkas', Icons.folder_open_outlined),
    ('save-file', 'Simpan berkas', Icons.save_outlined),
    ('export-excel', 'Ekspor Excel', Icons.table_view_outlined),
    ('calculator', 'Kalkulator', Icons.calculate_outlined),
    ('notes', 'Catatan', Icons.sticky_note_2_outlined),
    ('settings', 'Pengaturan', Icons.settings_outlined),
    ('about', 'Tentang', Icons.info_outline),
  ];

  PageRouteBuilder<void> _pageRoute(String tab) => PageRouteBuilder<void>(
    settings: RouteSettings(name: tab),
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (context, animation, secondaryAnimation) =>
        _pageRouteSurface(_pageContent(tab)),
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        child,
  );

  Widget _pageRouteSurface(Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      color: _isDesktop ? const Color(0xffcbe2e9) : null,
      gradient: _isDesktop
          ? null
          : const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xffb8ddf4), Color(0xff76c7d8), Color(0xffa7d6df)],
            ),
    ),
    child: child,
  );

  Widget _page() => Stack(
    children: [
      Positioned.fill(
        child: Navigator(
          key: _pageNavigatorKey,
          initialRoute: _tab,
          onGenerateInitialRoutes: (navigator, initialRoute) => [
            _pageRoute(initialRoute),
          ],
          onGenerateRoute: (settings) =>
              _pageRoute(settings.name ?? 'ringkasan'),
        ),
      ),
      if (_isDesktop)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: RepaintBoundary(
            child: ValueListenableBuilder<int>(
              valueListenable: _navigationRefresh,
              builder: (context, _, _) => _desktopPageHeader(_tab),
            ),
          ),
        ),
    ],
  );

  Widget _pageContent(String tab) {
    final content = switch (tab) {
      'penjualan' => _salesPage(),
      'pengeluaran' => _expensesPage(),
      'produk' => _productsPage(),
      _ => _dashboardPage(),
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final bottomPadding = tab == 'penjualan'
            ? (_isDesktop ? 80.0 : (constraints.maxWidth < 440 ? 200.0 : 152.0))
            : (_isDesktop ? 36.0 : 112.0);
        const desktopTitleHeight = 51.0;
        // Jarak judul ke isi. Makin kecil, makin rapat.
        const desktopTitleToContentGap = 36.0;
        final edgePadding = EdgeInsets.fromLTRB(
          _isDesktop ? 32 : 16,
          _isDesktop
              ? 38 + desktopTitleHeight + desktopTitleToContentGap
              : 55,
          _isDesktop ? 32 : 16,
          bottomPadding +
              (_isDesktop ? 0 : MediaQuery.viewInsetsOf(context).bottom),
        );
        final scrollContent = _isDesktop
            ? DesktopSmoothScroll(
                controller: tab == 'penjualan' ? _salesScrollController : null,
                builder: (context, controller, wrapChild) =>
                    SingleChildScrollView(
                      controller: controller,
                      padding: EdgeInsets.zero,
                      child: wrapChild(
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Padding(
                            padding: edgePadding,
                            child: _FlatBackdropScope(child: content),
                          ),
                        ),
                      ),
                    ),
              )
            : SingleChildScrollView(
                controller: tab == 'penjualan' ? _salesScrollController : null,
                physics: const _LightBouncingScrollPhysics(),
                padding: edgePadding,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 70).clamp(
                      0.0,
                      double.infinity,
                    ),
                  ),
                  child: content,
                ),
              );
        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: scrollContent,
        );
      },
    );
  }

  Widget _desktopDragZone() {
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) async {
          await WindowManager.instance.startDragging();
        },
        child: SizedBox(width: double.infinity, height: 39),
      ),
    );
  }

  Widget _desktopPageHeader(String tab) {
    final title = switch (tab) {
      'penjualan' => 'Penjualan',
      'pengeluaran' => 'Pengeluaran',
      'produk' => 'Produk dan HPP',
      _ => 'Ringkasan Bulanan',
    };
    final actions = <Widget>[
      if (tab == 'ringkasan' || tab == 'penjualan' || tab == 'pengeluaran') ...[
        if (_hasLowStock) _lowStockWarning(animate: false),
      ],
      if (tab != 'produk') _monthSelector(),
      if (tab == 'penjualan') ...[
        _PocketRActionButton(
          icon: Icons.file_upload_outlined,
          label: 'Impor Penjualan',
          labelOffset: -1,
          onPressed: _showSalesImportDialog,
          blue: true,
        ),
      ],
    ];
    final pageTitle = Padding(
      padding: const EdgeInsets.only(left: 3),
      child: AppText(
        localizeAppText(title),
        translate: false,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: _ink,
          fontSize: 50,
          fontWeight: FontWeight.w700,
          letterSpacing: -.6,
          height: 1.02,
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRect(
          child: Stack(
            fit: StackFit.loose,
            children: [
              Positioned.fill(
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xd9e1f0f5),
                        Color(0xb3e1f0f5),
                        Color(0x8ce1f0f5),
                        Color(0x59e1f0f5),
                        Color(0x26e1f0f5),
                        Color(0x00e1f0f5),
                      ],
                      stops: [0, .28, .56, .82, .94, 1],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 38, 32, 36),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: KeyedSubtree(
                          key: ValueKey('judul-$tab'),
                          child: _SlideUpEntrance(
                            order: _slideUpEntranceOrder,
                            child: pageTitle,
                          ),
                        ),
                      ),
                    ),
                    if (actions.isNotEmpty) ...[
                      const SizedBox(width: 16),
                      KeyedSubtree(
                        key: ValueKey('tombol-$tab'),
                        child: _SlideUpEntrance(
                          order: _slideUpEntranceOrder,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < actions.length; i++) ...[
                                if (i > 0) const SizedBox(width: 8),
                                actions[i],
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _breakTitle(String text) {
    if (text == 'Produk dan HPP' || text == 'Products and COGS') {
      final lastSpace = text.lastIndexOf(' ');
      return text.replaceRange(lastSpace, lastSpace + 1, '\n');
    }
    return text.replaceFirst(' ', '\n');
  }

  Widget _pageTitle(String title, TextStyle style) {
    return AppText.raw(
      _breakTitle(localizeAppText(title)),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.left,
      style: style,
    );
  }

  Widget _pageHeading(
    String title, {
    Widget? action,
    bool monthStepper = false,
    bool showLowStockWarning = false,
  }) {
    if (_isDesktop) return const SizedBox.shrink();
    final heading = _pageTitle(
      title,
      const TextStyle(
        color: _ink,
        fontSize: 55,
        fontWeight: FontWeight.w800,
        letterSpacing: 0,
        height: 1.02,
      ),
    );
    final controls = Wrap(
      alignment: WrapAlignment.end,
      spacing: 6,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (showLowStockWarning && _hasLowStock) _lowStockWarning(),
        if (action != null)
          _SlideUpEntrance(order: _slideUpEntranceOrder, child: action),
        if (monthStepper)
          _SlideUpEntrance(
            order: _slideUpEntranceOrder,
            child: _monthSelector(),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SlideUpEntrance(order: _slideUpEntranceOrder, child: heading),
          SizedBox(
            height: monthStepper && title == 'Ringkasan Bulanan' ? 34 : 38,
          ),
          SizedBox(width: double.infinity, child: controls),
        ],
      ),
    );
  }

  Widget _monthSelector() {
    return _ButtonPop(
      child: Builder(
        builder: (buttonContext) => Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            splashFactory: NoSplash.splashFactory,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            onTap: () {
              final renderObject = buttonContext.findRenderObject();
              final anchorRect = renderObject is RenderBox
                  ? renderObject.localToGlobal(Offset.zero) & renderObject.size
                  : null;
              _selectMonth(anchorRect);
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1421425b),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: _windowAwareBlur(
                  sigmaX: 18,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withValues(alpha: .62),
                          const Color(0xfff5faff).withValues(alpha: .58),
                        ],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .5),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(11, 8, 8, 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_month_outlined,
                            size: 16,
                            color: _blue,
                          ),
                          const SizedBox(width: 6),
                          AppText(
                            monthLabel(_month),
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.expand_more_rounded,
                            size: 18,
                            color: _muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dashboardPage() {
    final summary = _data.summary(_month);
    final sales = _data.sales.where((sale) => sale.date.startsWith(_month));
    final previous = _data.summary(shiftMonth(_month, -1));
    final growth = previous.revenue == 0
        ? null
        : (summary.revenue - previous.revenue) / previous.revenue * 100;
    final byPlatform = {
      for (final key in [
        ...marketplaceNames.keys.where((key) => key != 'lainnya'),
        'manual',
      ])
        key: sales
            .where((sale) => sale.platform == key)
            .fold<double>(0, (total, sale) => total + sale.received),
    };
    final breakdownCard = _glassCard(
      title: 'Perhitungan laba',
      icon: Icons.receipt_long_outlined,
      child: _breakdown(summary),
    );
    final annualCard = _annualSummary();
    final dailyCard = _glassCard(
      title: 'Omzet harian',
      icon: Icons.show_chart_rounded,
      child: SizedBox(
        height: 200,
        child: _DailyChart(sales: sales.toList(), month: _month),
      ),
    );
    final marketplaceCard = _glassCard(
      title: 'Platform penjualan',
      icon: Icons.storefront_outlined,
      child: Column(
        children: [
          for (final entry in byPlatform.entries)
            _progressLine(
              entry.key == 'manual' ? 'Manual' : marketplaceNames[entry.key]!,
              entry.value,
              summary.revenue,
              _marketColor(entry.key),
            ),
        ],
      ),
    );
    final productSalesCard = _glassCard(
      title: 'Produk terjual',
      icon: Icons.inventory_2_outlined,
      child: _productSalesSummary(sales.toList(), summary),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _pageHeading(
          'Ringkasan Bulanan',
          monthStepper: true,
          showLowStockWarning: true,
        ),
        _kpiGrid([
          _Kpi(
            'Omzet (uang diterima)',
            formatMoney(summary.revenue),
            '${summary.orders} pesanan · ${formatNumber(summary.pcs)} pcs${growth == null ? '' : ' · ${growth >= 0 ? '▲' : '▼'} ${growth.abs().toStringAsFixed(0)}% vs bulan lalu'}',
            Icons.payments_outlined,
            _blue,
          ),
          _Kpi(
            'Laba bersih',
            formatMoney(summary.net),
            'Margin ${formatNumber(_percent(summary.net, summary.revenue), decimals: 1)}%',
            Icons.trending_up,
            summary.net < 0 ? _red : _green,
          ),
          _Kpi(
            'Total HPP',
            formatMoney(summary.hpp),
            '${formatNumber(_percent(summary.hpp, summary.revenue), decimals: 1)}% dari omzet',
            Icons.sell_outlined,
            _orange,
          ),
          _Kpi(
            'Total pengeluaran',
            formatMoney(summary.costs),
            'Operasional, iklan, gaji, THR, zakat',
            Icons.account_balance_wallet_outlined,
            _red,
          ),
        ], equalCardHeight: true),
        if (_data.targetRevenue > 0) ...[
          const SizedBox(height: 14),
          _targetCard(summary),
        ],
        const SizedBox(height: 14),
        _ownerCard(summary),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 720) {
              return Column(
                children: [
                  breakdownCard,
                  const SizedBox(height: 12),
                  dailyCard,
                  const SizedBox(height: 12),
                  annualCard,
                  const SizedBox(height: 12),
                  marketplaceCard,
                  const SizedBox(height: 12),
                  productSalesCard,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      breakdownCard,
                      const SizedBox(height: 14),
                      dailyCard,
                      const SizedBox(height: 14),
                      marketplaceCard,
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    children: [
                      annualCard,
                      const SizedBox(height: 14),
                      productSalesCard,
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _targetCard(MonthSummary summary) {
    final progress = summary.revenue <= 0
        ? 0.0
        : (summary.revenue / _data.targetRevenue).clamp(0.0, 1.0);
    return _glassCard(
      title: 'Target omzet ${monthLabel(_month)}',
      icon: Icons.flag_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              AppText(formatMoney(summary.revenue)),
              AppText('dari ${formatMoney(_data.targetRevenue)}'),
            ],
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              minHeight: 9,
              value: progress,
              color: progress >= 1 ? _green : _blue,
              backgroundColor: Colors.white.withValues(alpha: .58),
            ),
          ),
          const SizedBox(height: 6),
          AppText('${(progress * 100).toStringAsFixed(0)}% tercapai'),
        ],
      ),
    );
  }

  Widget _ownerCard(MonthSummary summary) {
    final totalPct = _data.owners.fold<double>(
      0,
      (sum, owner) => sum + owner.pct,
    );
    return _glassCard(
      title: 'Pembagian laba pemilik',
      icon: Icons.groups_2_outlined,
      trailing: _PocketRActionButton(
        icon: Icons.edit_outlined,
        label: 'Ubah pemilik',
        labelOffset: -1,
        onPressed: _editOwners,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 800 ? 4 : 2;
          const spacing = 10.0;
          final width =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          return Column(
            children: [
              Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (var index = 0; index < _data.owners.length; index++)
                    SizedBox(
                      width: width,
                      child: _ownerShareTile(index, summary),
                    ),
                ],
              ),
              if (totalPct != 100)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: AppText(
                      'Total persentase ${formatNumber(totalPct, decimals: 1)}% (idealnya 100%).',
                      style: const TextStyle(color: _red, fontSize: 12),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _ownerShareTile(int index, MonthSummary summary) {
    final owner = _data.owners[index];
    final key = '$_month:${owner.id}';
    final isPaid = _data.paid[key] ?? false;
    final statusColor = isPaid ? _green : _red;
    Widget ownerText({
      required bool initial,
      required TextStyle style,
      String suffix = '',
      int? maxLines,
      TextOverflow? overflow,
    }) => ValueListenableBuilder<String>(
      valueListenable: appLanguageCode,
      builder: (context, languageCode, _) {
        final name = localizeOwnerName(owner.name, languageCode: languageCode);
        return Text(
          initial
              ? (name.isEmpty ? '?' : name.characters.first.toUpperCase())
              : '$name$suffix',
          style: style,
          maxLines: maxLines,
          overflow: overflow,
        );
      },
    );

    return _FrostedSurface(
      borderRadius: BorderRadius.circular(16),
      tintColor: const Color(0xffe7f7fd),
      tintOpacity: .64,
      padding: const EdgeInsets.fromLTRB(11, 10, 10, 10),
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: Colors.white.withValues(alpha: .46),
                child: ownerText(
                  initial: true,
                  style: const TextStyle(
                    color: Color(0xff354f60),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ownerText(
                  initial: false,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 11,
                    height: 1.2,
                  ),
                  suffix: ' · ${formatNumber(owner.pct.round())}%',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AppText(
                    formatMoney(summary.net * owner.pct / 100),
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _ButtonPop(
                child: Material(
                  key: ValueKey('owner-paid-status-${owner.id}'),
                  color: statusColor,
                  borderRadius: BorderRadius.circular(99),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () async {
                      setState(() => _data.paid[key] = !isPaid);
                      await _save();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: AppText(
                        isPaid ? 'Lunas' : 'Belum',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _breakdown(MonthSummary summary) {
    final rows = <(String, double, bool, int, bool, bool)>[
      ('Uang diterima (omzet)', summary.revenue, true, 0, false, false),
      ('HPP produk terjual', -summary.hpp, true, 0, false, false),
      (
        'Biaya iklan (+PPN)',
        -(summary.ads + summary.ppn),
        true,
        0,
        false,
        false,
      ),
      ('Iklan', -summary.ads, false, 14, false, false),
      (
        'PPN iklan ${formatNumber(_data.ppnPct, decimals: 1)}%',
        -summary.ppn,
        false,
        14,
        false,
        false,
      ),
      (
        'Biaya operasional',
        -(summary.operations + summary.salary + summary.thr),
        true,
        0,
        false,
        true,
      ),
      ('Operasional lain', -summary.operations, false, 14, false, false),
      ('Gaji pegawai', -summary.salary, false, 14, false, false),
      ('Persiapan THR Lebaran', -summary.thr, false, 14, false, false),
      if (summary.retur > 0)
        ('Retur pesanan', -summary.retur, true, 0, false, false),
      ('Laba', summary.preTax, true, 0, false, false),
      (
        'Zakat ${formatNumber(_data.zakatPct, decimals: 1)}%',
        -summary.zakat,
        true,
        0,
        false,
        true,
      ),
      ('Laba bersih', summary.net, true, 0, true, false),
    ];
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _breakdownRow(rows[i], summary),
          ),
          if (i < rows.length - 1)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 1),
              child: _DashedDivider(),
            ),
        ],
      ],
    );
  }

  Future<void> _saveZakatPct() async {
    final rate = await showGeneralDialog<double>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogContext, animation, secondaryAnimation) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: _ZakatPctDialog(initialValue: _data.zakatPct),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
    if (rate == null || !mounted) return;
    setState(() => _data.zakatPct = rate);
    await _save();
  }

  Future<void> _savePpnPct() async {
    final rate = await showGeneralDialog<double>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogContext, animation, secondaryAnimation) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: _ZakatPctDialog(
            initialValue: _data.ppnPct,
            title: 'Persentase PPN iklan',
            fieldLabel: 'PPN iklan (%)',
            errorText: 'Persentase PPN harus antara 0 dan 100%.',
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
    if (rate == null || !mounted) return;
    setState(() => _data.ppnPct = rate);
    await _save();
  }

  Widget _breakdownRow(
    (String, double, bool, int, bool, bool) row,
    MonthSummary summary,
  ) {
    final (label, value, isBold, indent, isNet, isQualifierLabel) = row;
    final valueColor = isNet
        ? (summary.net < 0 ? _red : _green)
        : value < 0
        ? _muted
        : _ink;
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: Padding(
            padding: EdgeInsets.only(left: indent.toDouble()),
            child:
                (label.startsWith('Zakat ') || label.startsWith('PPN iklan '))
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(
                        label,
                        style: TextStyle(
                          fontWeight: isBold
                              ? FontWeight.w700
                              : FontWeight.normal,
                        ),
                      ),
                      const SizedBox(width: 4),
                      _ButtonPop(
                        child: Material(
                          color: Colors.transparent,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: label.startsWith('Zakat ')
                                ? _saveZakatPct
                                : _savePpnPct,
                            child: const Padding(
                              padding: EdgeInsets.all(6),
                              child: Icon(
                                Icons.edit_outlined,
                                size: 15,
                                color: _blue,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : isQualifierLabel && label == 'Biaya operasional'
                ? AppText.rich(
                    TextSpan(
                      style: TextStyle(
                        color: _ink,
                        fontWeight: isBold
                            ? FontWeight.w700
                            : FontWeight.normal,
                      ),
                      children: [
                        TextSpan(text: '$label '),
                        TextSpan(
                          text: '(termasuk gaji & THR)',
                          style: TextStyle(
                            color: _muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  )
                : AppText(
                    label,
                    style: TextStyle(
                      fontWeight: isBold ? FontWeight.w700 : FontWeight.normal,
                    ),
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: AppText(
                '${value < 0 ? '− ' : ''}${formatMoney(value.abs())}',
                maxLines: 1,
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: valueColor,
                  fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _productSalesSummary(List<Sale> sales, MonthSummary summary) {
    final totals = aggregateProductSales(sales);
    if (totals.isEmpty) {
      return const _EmptyState(
        title: 'Belum ada penjualan',
        detail: 'Catat penjualan di menu Penjualan.',
      );
    }
    final rows = totals.values.toList()
      ..sort((a, b) {
        final comparison = switch (_productSalesSortColumn) {
          'qty' => a.$2.compareTo(b.$2),
          'revenue' => a.$3.compareTo(b.$3),
          'hpp' => a.$4.compareTo(b.$4),
          'gross' => (a.$3 - a.$4).compareTo(b.$3 - b.$4),
          _ => a.$1.toLowerCase().compareTo(b.$1.toLowerCase()),
        };
        return _productSalesSortAscending ? comparison : -comparison;
      });
    final hppTotal = rows.fold<double>(0, (sum, row) => sum + row.$4);
    const columns = [
      ('product', 'Produk', 3),
      ('qty', 'Qty', 2),
      ('revenue', 'Omzet', 3),
      ('hpp', 'HPP', 3),
      ('gross', 'Laba kotor', 3),
    ];
    Widget columnHeader(
      String key,
      String label,
      int flex, {
      bool first = false,
    }) {
      final isSorted = _productSalesSortColumn == key;
      return Expanded(
        flex: flex,
        child: InkWell(
          onTap: () => setState(() {
            if (isSorted) {
              _productSalesSortAscending = !_productSalesSortAscending;
            } else {
              _productSalesSortColumn = key;
              _productSalesSortAscending = true;
            }
          }),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: EdgeInsets.only(left: first ? 0 : 6, right: 3),
            child: Row(
              mainAxisAlignment: first
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.end,
              children: [
                Flexible(
                  child: AppText(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  isSorted
                      ? _productSalesSortAscending
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded
                      : Icons.unfold_more_rounded,
                  size: 14,
                  color: const Color(0xff7893a3),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget valueCell(
      String value,
      int flex, {
      bool first = false,
      bool centered = false,
      Color? color,
      FontWeight fontWeight = FontWeight.normal,
    }) => Expanded(
      flex: flex,
      child: Padding(
        padding: EdgeInsets.only(left: first ? 0 : 6, right: 3),
        child: Align(
          alignment: first
              ? Alignment.centerLeft
              : centered
              ? Alignment.center
              : Alignment.centerRight,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: first
                ? Alignment.centerLeft
                : centered
                ? Alignment.center
                : Alignment.centerRight,
            child: AppText(
              value,
              maxLines: 1,
              style: TextStyle(color: color ?? _ink, fontWeight: fontWeight),
            ),
          ),
        ),
      ),
    );

    Widget productRow((String, double, double, double) row) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: _ink.withValues(alpha: .1), width: .7),
        ),
      ),
      child: Row(
        children: [
          valueCell(row.$1, columns[0].$3, first: true),
          valueCell(
            formatNumber(row.$2),
            columns[1].$3,
            centered: !Platform.isAndroid,
          ),
          valueCell(formatMoney(row.$3), columns[2].$3),
          valueCell(formatMoney(row.$4), columns[3].$3, color: _muted),
          valueCell(
            formatMoney(row.$3 - row.$4),
            columns[4].$3,
            fontWeight: FontWeight.w700,
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 700.0;
        final tableWidth = Platform.isAndroid && availableWidth < 680
            ? 680.0
            : availableWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xffe4f2f9).withValues(alpha: .72),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      for (final column in columns)
                        columnHeader(
                          column.$1,
                          column.$2,
                          column.$3,
                          first: column == columns.first,
                        ),
                    ],
                  ),
                ),
                if (rows.length <= 10)
                  for (final row in rows) productRow(row)
                else
                  SizedBox(
                    height: 400,
                    child: () {
                      if (!Platform.isAndroid) {
                        return DesktopSmoothScroll(
                          builder: (context, controller, wrapChild) =>
                              ListView.builder(
                                controller: controller,
                                primary: false,
                                itemCount: rows.length,
                                itemExtent: 40,
                                itemBuilder: (context, index) =>
                                    wrapChild(productRow(rows[index])),
                              ),
                        );
                      }
                      final list = ListView.builder(
                        primary: false,
                        physics: const ClampingScrollPhysics(),
                        itemCount: rows.length,
                        itemExtent: 40,
                        itemBuilder: (context, index) =>
                            productRow(rows[index]),
                      );
                      return _ScrollHandoff(child: list);
                    }(),
                  ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xffa8cfe2).withValues(alpha: .52),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      valueCell(
                        'Total',
                        columns[0].$3,
                        first: true,
                        fontWeight: FontWeight.w700,
                      ),
                      valueCell(
                        formatNumber(summary.pcs),
                        columns[1].$3,
                        centered: !Platform.isAndroid,
                        fontWeight: FontWeight.w700,
                      ),
                      valueCell(
                        formatMoney(summary.revenue),
                        columns[2].$3,
                        fontWeight: FontWeight.w700,
                      ),
                      valueCell(
                        formatMoney(hppTotal),
                        columns[3].$3,
                        fontWeight: FontWeight.w700,
                      ),
                      valueCell(
                        formatMoney(summary.revenue - hppTotal),
                        columns[4].$3,
                        fontWeight: FontWeight.w700,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _annualSummary() {
    final year = int.parse(_month.substring(0, 4));
    final rows = List.generate(12, (index) {
      final ym = '$year-${(index + 1).toString().padLeft(2, '0')}';
      return (monthLabel(ym).split(' ').first, _data.summary(ym));
    });
    final totalRevenue = rows.fold<double>(
      0,
      (total, row) => total + row.$2.revenue,
    );
    final totalCosts = rows.fold<double>(
      0,
      (total, row) => total + row.$2.costs,
    );
    final totalNet = rows.fold<double>(0, (total, row) => total + row.$2.net);
    final table = Column(
      children: [
        Container(
          key: const ValueKey('annual-summary-header'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xffe4f2f9).withValues(alpha: .72),
            borderRadius: BorderRadius.circular(14),
          ),
          child: _annualSummaryRow(const [
            'Bulan',
            'Omzet',
            'Pengeluaran',
            'Laba bersih',
          ], isHeader: true),
        ),
        for (var i = 0; i < rows.length; i++) ...[
          _annualSummaryRow([
            rows[i].$1,
            formatMoney(rows[i].$2.revenue),
            formatMoney(rows[i].$2.costs),
            formatMoney(rows[i].$2.net),
          ], isNetNegative: rows[i].$2.net < 0),
          if (i < rows.length - 1)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Divider(
                height: 1,
                thickness: 1,
                color: _ink.withValues(alpha: .1),
              ),
            ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Divider(
            height: 1,
            thickness: 1,
            color: _ink.withValues(alpha: .1),
          ),
        ),
        Container(
          key: const ValueKey('annual-total-row'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: const Color(0xffa8cfe2).withValues(alpha: .52),
            borderRadius: BorderRadius.circular(14),
          ),
          child: _annualSummaryRow(
            [
              'Total',
              formatMoney(totalRevenue),
              formatMoney(totalCosts),
              formatMoney(totalNet),
            ],
            isTotal: true,
            isNetNegative: totalNet < 0,
          ),
        ),
      ],
    );
    return _glassCard(
      title: 'Laba tahunan · $year',
      icon: Icons.calendar_month_outlined,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (!Platform.isAndroid) return table;
          final width = constraints.maxWidth > 600
              ? constraints.maxWidth
              : 600.0;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            child: SizedBox(width: width, child: table),
          );
        },
      ),
    );
  }

  Widget _annualSummaryRow(
    List<String> values, {
    bool isHeader = false,
    bool isTotal = false,
    bool isNetNegative = false,
  }) {
    const flexes = [12, 10, 14, 12];
    return Padding(
      padding: EdgeInsets.symmetric(vertical: isHeader || isTotal ? 0 : 6),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: isTotal ? 0 : 12),
        child: Row(
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                flex: flexes[i],
                child: Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 6, right: 3),
                  child: Align(
                    alignment: i == 0
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: i == 0
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: AppText(
                        values[i],
                        style: TextStyle(
                          color: isHeader
                              ? _muted
                              : i == values.length - 1
                              ? (isNetNegative ? _red : _ink)
                              : _ink,
                          fontSize: isHeader ? 11 : 13,
                          fontWeight: isHeader
                              ? FontWeight.w600
                              : isTotal
                              ? FontWeight.w700
                              : i == values.length - 1
                              ? FontWeight.w700
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _salesPage() {
    final indexedSales =
        _data.sales.asMap().entries.where((entry) {
          final sale = entry.value;
          return sale.date.startsWith(_month) &&
              (_marketFilter == 'all' || sale.platform == _marketFilter) &&
              (_search.isEmpty ||
                  '${sale.productName} ${sale.variant} ${sale.orderNo}'
                      .toLowerCase()
                      .contains(_search.toLowerCase()));
        }).toList()..sort((first, second) {
          final dateOrder = second.value.date.compareTo(first.value.date);
          return dateOrder != 0 ? dateOrder : second.key.compareTo(first.key);
        });
    final sales = indexedSales
        .map((entry) => entry.value)
        .toList(growable: false);
    final monthSales = _data.sales.where(
      (sale) =>
          sale.date.startsWith(_month) &&
          (_marketFilter == 'all' || sale.platform == _marketFilter),
    );
    final revenue = monthSales.fold<double>(
      0,
      (sum, sale) => sum + sale.received,
    );
    final orders = monthSales
        .map((sale) => sale.orderNo.isEmpty ? sale.id : sale.orderNo)
        .toSet()
        .length;
    final pcs = monthSales.fold<double>(0, (sum, sale) => sum + sale.qty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageHeading(
          'Penjualan',
          monthStepper: true,
          showLowStockWarning: true,
          action: _PocketRActionButton(
            icon: Icons.file_upload_outlined,
            label: 'Impor Penjualan',
            labelOffset: -1,
            onPressed: _showSalesImportDialog,
            blue: true,
          ),
        ),
        _kpiGrid([
          _Kpi(
            'Uang diterima',
            formatMoney(revenue),
            'bulan ini',
            Icons.payments_outlined,
            _green,
          ),
          _Kpi(
            'Pesanan',
            formatNumber(orders),
            'pesanan tercatat',
            Icons.receipt_long_outlined,
            _blue,
          ),
          _Kpi(
            'Produk terjual',
            formatNumber(pcs),
            'kuantitas bulan ini',
            Icons.shopping_bag_outlined,
            _orange,
          ),
        ], swipe: true),
        const SizedBox(height: 14),
        _marketplaceSalesCards(),
        const SizedBox(height: 14),
        _glassCard(
          title: 'Daftar penjualan · ${monthLabel(_month)}',
          icon: Icons.list_alt,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final tabs = _LiquidGlassTabBar(
                    tabs: <(String, String)>[
                      ('all', 'Semua'),
                      ...marketplaceNames.entries
                          .where((item) => item.key != 'lainnya')
                          .map((item) => (item.key, item.value)),
                      ('manual', 'Manual'),
                    ],
                    selectedValue: _marketFilter,
                    onSelected: (value) =>
                        setState(() => _marketFilter = value),
                  );

                  Widget addSaleButton({double? width}) => _PocketRActionButton(
                    icon: Icons.add,
                    label: 'Tambah penjualan',
                    labelOffset: -1,
                    onPressed: () => _addSale(),
                    blue: true,
                    fixedWidth: width,
                  );

                  if (constraints.maxWidth >= 1020) {
                    return Row(
                      children: [
                        Expanded(child: tabs),
                        const SizedBox(width: 12),
                        _salesSearchBar(width: 220),
                        const SizedBox(width: 8),
                        addSaleButton(width: 190),
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      tabs,
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: _salesSearchBar(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          addSaleButton(),
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              _SalesTable(
                sales: sales,
                emptyState: _search.isEmpty
                    ? const _EmptyState(
                        title: 'Belum ada penjualan',
                        detail: 'Tambah penjualan untuk mencatat pesanan di bulan ini.',
                      )
                    : const _EmptyState(
                        title: 'Tidak ada hasil pencarian',
                        detail: 'Coba kata kunci pencarian yang lain.',
                      ),
                hasBottomNavigation: !_isDesktop,
                total: sales.fold<double>(
                  0,
                  (sum, sale) => sum + sale.received,
                ),
                onEdit: (sale) => _addSale(sale),
                onDelete: _deleteSale,
                onCopyOrder: _copyOrderNumber,
              ),
            ],
          ),
        ),
        if (sales.isNotEmpty) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: _PocketRActionButton(
              icon: Icons.delete_sweep_outlined,
              label: 'Hapus semua penjualan',
              labelOffset: -1,
              danger: true,
              onPressed: () => _deleteAllSales(sales),
            ),
          ),
          // Mobile: halaman sudah menyisakan ruang untuk navigasi halaman,
          // jadi cukup jarak kecil. Naikkan angka ini kalau tombol kena pil.
          if (!_isDesktop) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _salesSearchBar({double? width}) {
    final Widget content;
    if (_salesSearchOpen) {
      content = Container(
        key: const ValueKey('sales-search'),
        width: width ?? double.infinity,
        height: 36,
        padding: const EdgeInsets.only(left: 10, right: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .55),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _ink.withValues(alpha: .12)),
        ),
        child: Row(
          children: [
            Icon(
              Icons.search_rounded,
              size: 17,
              color: _ink.withValues(alpha: .6),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Focus(
                onFocusChange: (hasFocus) {
                  if (!Platform.isAndroid &&
                      !hasFocus &&
                      _searchController.text.trim().isEmpty) {}
                },
                child: _offsetInputText(
                  TextField(
                    controller: _searchController,
                    autofocus: true,
                    scrollPadding: Platform.isAndroid
                        ? EdgeInsets.only(
                            bottom:
                                MediaQuery.viewInsetsOf(context).bottom + 24,
                          )
                        : const EdgeInsets.all(20),
                    cursorColor: _ink,
                    textAlignVertical: TextAlignVertical.center,
                    style: const TextStyle(color: _ink, fontSize: 13),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      hintText: localizeAppText('Cari produk / pesanan'),
                      hintStyle: TextStyle(color: _ink.withValues(alpha: .45)),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: _singleLineInputPadding,
                    ),
                    onChanged: (value) {
                      setState(() => _search = value);
                      if (!Platform.isAndroid &&
                          _salesScrollController.hasClients) {
                        _salesScrollController.jumpTo(0);
                      }
                    },
                  ),
                  _inputSearchTextOffset,
                ),
              ),
            ),
            _PopIconButton(
              onPressed: () {
                _searchController.clear();
                setState(() {
                  _search = '';
                  _salesSearchOpen = false;
                });
              },
              icon: const Icon(Icons.close_rounded, size: 16, color: _ink),
              style: IconButton.styleFrom(
                minimumSize: const Size(28, 28),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      );
    } else {
      content = Tooltip(
        key: const ValueKey('sales-search-button'),
        message: localizeAppText('Cari produk / pesanan'),
        child: _ButtonPop(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _salesSearchOpen = true),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: _LiquidIconBadge(
                icon: Icons.search_rounded,
                size: 36,
                iconSize: 17,
              ),
            ),
          ),
        ),
      );
    }

    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        switchInCurve: const Interval(0.5, 1.0, curve: Curves.easeOutCubic),
        switchOutCurve: const Interval(0.5, 1.0, curve: Curves.easeInCubic),
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.centerRight,
          children: [...previousChildren, ?currentChild],
        ),
        transitionBuilder: (child, animation) {
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          );
        },
        child: content,
      ),
    );
  }

  Widget _marketplaceSalesCards() {
    final monthSales = _data.sales
        .where((sale) => sale.date.startsWith(_month))
        .toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 1100
            ? 5
            : constraints.maxWidth > 700
            ? 3
            : 2;
        final useSwipe = Platform.isAndroid;
        final width = useSwipe
            ? constraints.maxWidth * .57
            : (constraints.maxWidth - (columns - 1) * 10) / columns;
        final grid = Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final entry
                in Platform.isAndroid
                    ? [
                        for (final key in const [
                          'shopee',
                          'tiktok',
                          'lazada',
                          'tokopedia',
                        ])
                          if (marketplaceNames.containsKey(key))
                            MapEntry(key, marketplaceNames[key]!),
                        const MapEntry('manual', 'Manual'),
                      ]
                    : [
                        ...marketplaceNames.entries.where(
                          (item) => item.key != 'lainnya',
                        ),
                        const MapEntry('manual', 'Manual'),
                      ])
              Builder(
                builder: (context) {
                  final sales = monthSales.where(
                    (sale) => sale.platform.toLowerCase() == entry.key,
                  );
                  final revenue = sales.fold<double>(
                    0,
                    (total, sale) => total + sale.received,
                  );
                  final pcs = sales.fold<double>(
                    0,
                    (total, sale) => total + sale.qty,
                  );
                  return SizedBox(
                    width: width,
                    child: _glassCard(
                      title: entry.value,
                      titleLeading: _marketplaceCardBadge(entry.key),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const AppText(
                            'Total omzet',
                            style: TextStyle(color: _muted, fontSize: 12),
                          ),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: AppText(
                              formatMoney(revenue),
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          AppText(
                            '${formatNumber(pcs)} pcs terjual',
                            style: const TextStyle(color: _muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        );
        if (!useSwipe) return grid;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          clipBehavior: Clip.none,
          child: grid,
        );
      },
    );
  }

  Widget _marketplaceCardBadge(String platform) {
    final (icon, color) = switch (platform) {
      'lazada' => (Icons.local_mall_outlined, const Color(0xff0f146d)),
      'shopee' => (Icons.shopping_bag_outlined, const Color(0xffee4d2d)),
      'tiktok' => (Icons.music_note_rounded, const Color(0xff000000)),
      'tokopedia' => (Icons.storefront_outlined, const Color(0xff03ac0e)),
      'manual' => (Icons.edit_note_rounded, const Color(0xff0f766e)),
      _ => (Icons.more_horiz_rounded, const Color(0xff808080)),
    };
    return Container(
      width: Platform.isAndroid ? _mobileCardBadgeSize : _desktopCardBadgeSize,
      height: Platform.isAndroid ? _mobileCardBadgeSize : _desktopCardBadgeSize,
      margin: const EdgeInsets.only(right: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: Platform.isAndroid ? _mobileCardIconSize : _desktopCardIconSize,
        color: color,
      ),
    );
  }

  Widget _aboutPage() {
    const features = <(IconData, String, String)>[
      (
        Icons.insights_outlined,
        'Ringkasan usaha',
        'Pantau omzet, pengeluaran, laba bersih, dan performa usaha setiap bulan.',
      ),
      (
        Icons.shopping_bag_outlined,
        'Penjualan & HPP',
        'Catat transaksi dan hitung HPP per produk dengan lebih mudah.',
      ),
      (
        Icons.inventory_2_outlined,
        'Stok & pengeluaran',
        'Pantau persediaan dan biaya usaha dalam satu alur.',
      ),
      (
        Icons.phonelink_lock_outlined,
        'Data tetap di perangkat',
        'Data disimpan secara lokal. Ekspor ke Excel atau buat cadangan saat dibutuhkan.',
      ),
    ];

    Widget featureCard((IconData, String, String) feature) => Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .34),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: .4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _blue.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(feature.$1, size: 15, color: _blue),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(
                  feature.$2,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                AppText(
                  feature.$3,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    Widget metadata(
      String label,
      String value,
      IconData icon, {
      Widget? leading,
      VoidCallback? onTap,
    }) => Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .34),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.white.withValues(alpha: .4)),
          ),
          child: Row(
            children: [
              leading ?? Icon(icon, size: 19, color: _blue),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      label,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 11,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 3),
                    AppText.raw(
                      value,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    Future<void> openSocialProfile(BuildContext dialogContext, Uri uri) async {
      Navigator.of(dialogContext).pop();
      try {
        final opened = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (!opened && mounted) {
          _message('Profil tidak bisa dibuka');
        }
      } on PlatformException catch (error) {
        debugPrint('Could not open social profile (${uri.host}): $error');
        if (mounted) {
          _message('Profil tidak bisa dibuka');
        }
      }
    }

    Future<void> openUpdatePage() async {
      final uri = Uri.parse('https://github.com/cuoraex/pocketr/');
      try {
        final opened = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (!opened && mounted) {
          _message('Tautan repositori tidak bisa dibuka.', isError: true);
        }
      } on PlatformException catch (error) {
        debugPrint('Could not open update page (${uri.host}): $error');
        if (mounted) {
          _message('Tautan repositori tidak bisa dibuka.', isError: true);
        }
      }
    }

    void showCreatorSocials() {
      showDialog<void>(
        animationStyle: AnimationStyle(
          duration: const Duration(milliseconds: 300),
          reverseDuration: const Duration(milliseconds: 300),
        ),
        context: context,
        barrierColor: const Color(0x180f202c),
        builder: (dialogContext) {
          Widget socialLink(String name, String handle, Widget logo, Uri uri) =>
              Material(
                color: Colors.white.withValues(alpha: .38),
                borderRadius: BorderRadius.circular(15),
                child: InkWell(
                  borderRadius: BorderRadius.circular(15),
                  onTap: () => openSocialProfile(dialogContext, uri),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: logo,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                handle,
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.open_in_new_rounded,
                          size: 17,
                          color: _muted,
                        ),
                      ],
                    ),
                  ),
                ),
              );

          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: _popupTintColor.withValues(alpha: .98),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white.withValues(alpha: .8)),
                  boxShadow: [
                    BoxShadow(
                      color: _ink.withValues(alpha: .13),
                      blurRadius: 32,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        ClipOval(
                          child: Image.asset(
                            'assets/images/cuoraex_profile.jpg',
                            width: 42,
                            height: 42,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 11),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(
                                'Ikuti Cuoraex',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: 3),
                              AppText(
                                'Pilih media sosial untuk melihat profil',
                                style: TextStyle(color: _muted, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        _PopIconButton(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          tooltip: localizeAppText('Tutup'),
                          icon: const Icon(Icons.close_rounded, size: 19),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    socialLink(
                      'GitHub',
                      'cuoraex',
                      Image.asset(
                        'assets/images/github-logo.png',
                        width: 24,
                        height: 24,
                        fit: BoxFit.contain,
                      ),
                      Uri.parse('https://github.com/cuoraex'),
                    ),
                    const SizedBox(height: 8),
                    socialLink(
                      'Facebook',
                      'cuoraex',
                      const Icon(Icons.facebook, size: 24, color: _blue),
                      Uri.parse('https://www.facebook.com/Cuoraex/'),
                    ),
                    const SizedBox(height: 8),
                    socialLink(
                      'Instagram',
                      '@cuoraex',
                      ClipOval(
                        child: Image.asset(
                          'assets/images/instagram_logo.png',
                          width: 24,
                          height: 24,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Uri.parse('https://www.instagram.com/cuoraex/'),
                    ),
                    const SizedBox(height: 8),
                    socialLink(
                      'Threads',
                      '@cuoraex',
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: Image.asset(
                          'assets/images/threads_logo.png',
                          width: 24,
                          height: 24,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Uri.parse('https://www.threads.com/@cuoraex'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    final featureSection = _glassCard(
      title: 'Fitur utama',
      icon: Icons.auto_awesome_outlined,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 520 ? 2 : 1;
          final cardHeight = Platform.isAndroid
              ? (constraints.maxWidth < 260 ? 110.0 : 84.0)
              : (constraints.maxWidth < 260 ? 148.0 : 100.0);
          final rows = <Widget>[];
          for (var start = 0; start < features.length; start += columns) {
            final rowFeatures = features.skip(start).take(columns).toList();
            rows.add(
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (
                      var index = 0;
                      index < rowFeatures.length;
                      index++
                    ) ...[
                      if (index > 0) const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: cardHeight,
                          child: featureCard(rowFeatures[index]),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
            if (start + columns < features.length) {
              rows.add(const SizedBox(height: 10));
            }
          }
          return ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: Platform.isAndroid ? 0 : 220,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
          );
        },
      ),
    );
    final informationSection = _glassCard(
      title: 'Informasi aplikasi',
      icon: Icons.info_outline,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const spacing = 10.0;
          final columns = constraints.maxWidth >= 440 ? 2 : 1;
          final width =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  SizedBox(
                    width: width,
                    child: metadata(
                      'Dibuat oleh',
                      'Cuoraex',
                      Icons.person_outline_rounded,
                      onTap: showCreatorSocials,
                      leading: ClipOval(
                        child: Image.asset(
                          'assets/images/cuoraex_profile.jpg',
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: metadata(
                      'Versi',
                      'v$_appVersion',
                      Icons.sell_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(15),
                child: InkWell(
                  onTap: openUpdatePage,
                  borderRadius: BorderRadius.circular(15),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .34),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.system_update_alt_rounded,
                          size: 20,
                          color: _blue,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(
                                'Check for update',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: 3),
                              AppText(
                                'Lihat versi terbaru di GitHub',
                                style: TextStyle(color: _muted, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.open_in_new_rounded,
                          size: 17,
                          color: _muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final sections = constraints.maxWidth >= 760
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: featureSection),
                  const SizedBox(width: 14),
                  Expanded(child: informationSection),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  featureSection,
                  const SizedBox(height: 14),
                  informationSection,
                ],
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) => Align(
                alignment: Alignment.center,
                child: SizedBox(
                  width: constraints.maxWidth * .5,
                  child: _glassCard(
                    padding: EdgeInsets.zero,
                    cornerRadius: 32,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(32),
                      child: AspectRatio(
                        aspectRatio: 2030 / 768,
                        child: Image.asset(
                          'assets/images/pocketr_about_banner.png',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: _glassCard(
                padding: const EdgeInsets.all(20),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      'Kelola keuangan usaha dengan lebih rapi.',
                      style: TextStyle(
                        color: _blue,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 8),
                    AppText(
                      'PocketR membantu mencatat penjualan dan pengeluaran, menghitung HPP dan laba, serta memantau stok dan pembagian laba dalam satu aplikasi.',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            sections,
          ],
        );
      },
    );
  }

  Widget _expensesPage() {
    const tabs = <(String, String)>[
      ('operasional', 'Operasional'),
      ('iklan', 'Iklan'),
      ('gaji', 'Gaji'),
      ('thr', 'THR'),
      ('retur', 'Retur'),
      ('zakat', 'Zakat'),
    ];
    final summary = _data.summary(_month);
    final expenses = _data.expenses
        .where(
          (expense) =>
              expense.month == _month && expense.category == _expenseTab,
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageHeading(
          'Pengeluaran',
          monthStepper: true,
          showLowStockWarning: true,
        ),
        _kpiGrid([
          _Kpi(
            'Total pengeluaran',
            formatMoney(summary.costs),
            'bulan ini',
            Icons.account_balance_wallet_outlined,
            _red,
          ),
          _Kpi(
            'Operasional',
            formatMoney(summary.operations),
            'biaya rutin',
            Icons.home_outlined,
            _orange,
          ),
          _Kpi(
            'Iklan (+PPN)',
            formatMoney(summary.ads + summary.ppn),
            'platform',
            Icons.campaign_outlined,
            const Color(0xffca5e90),
          ),
          _Kpi(
            'Gaji + THR',
            formatMoney(summary.salary + summary.thr),
            'pegawai & cadangan',
            Icons.groups_outlined,
            _blue,
          ),
        ]),
        const SizedBox(height: 12),
        _SlideUpEntrance(
          order: _slideUpEntranceOrder,
          child: _LiquidGlassTabBar(
            tabs: tabs,
            selectedValue: _expenseTab,
            onSelected: (value) => setState(() => _expenseTab = value),
          ),
        ),
        const SizedBox(height: 12),
        if (_expenseTab == 'zakat')
          _zakatTab(summary)
        else
          _expenseList(expenses),
      ],
    );
  }

  Widget _expenseList(List<Expense> expenses) {
    final title = categoryNames[_expenseTab] ?? 'Pengeluaran';
    final addable = _expenseTab != 'zakat';
    final total = expenses.fold<double>(
      0,
      (sum, expense) => sum + _data.expenseTotal(expense),
    );
    if (_expenseTab == 'operasional' ||
        _expenseTab == 'iklan' ||
        _expenseTab == 'gaji' ||
        _expenseTab == 'thr' ||
        _expenseTab == 'retur') {
      final isOperations = _expenseTab == 'operasional';
      return _glassCard(
        title: isOperations ? 'Biaya operasional' : title,
        icon: _expenseIcon(_expenseTab),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_expenseTab != 'retur') ...[
              _copyLastMonthButton(_expenseTab),
              const SizedBox(width: 8),
            ],
            _PocketRActionButton(
              icon: Icons.add,
              blue: true,
              label: isOperations ? 'Tambah biaya' : 'Tambah $title',
              labelOffset: -1,
              onPressed: () => _addExpense(_expenseTab),
            ),
          ],
        ),
        padding: const EdgeInsets.all(16),
        child: expenses.isEmpty
            ? const _EmptyState(
                title: 'Belum ada data bulan ini',
                detail:
                    'Tambah catatan pengeluaran menggunakan tombol di atas.',
              )
            : _OperationalExpenseTable(
                expenses: expenses,
                total: total,
                getTotal: _data.expenseTotal,
                onEdit: (expense) => _addExpense(_expenseTab, expense),
                onDelete: _deleteExpense,
              ),
      );
    }
    return _glassCard(
      title: title,
      icon: _expenseIcon(_expenseTab),
      trailing: addable
          ? _PocketRActionButton(
              icon: Icons.add,
              blue: true,
              label: 'Tambah $title',
              labelOffset: -1,
              onPressed: () => _addExpense(_expenseTab),
            )
          : null,
      child: expenses.isEmpty
          ? const _EmptyState(
              title: 'Belum ada data bulan ini',
              detail: 'Tambah catatan pengeluaran menggunakan tombol di atas.',
            )
          : Column(
              children: [
                for (final expense in expenses)
                  _ExpenseTile(
                    expense: expense,
                    total: _data.expenseTotal(expense),
                    onEdit: () => _addExpense(_expenseTab, expense),
                    onDelete: () => _deleteExpense(expense),
                  ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const AppText(
                      'Total',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    AppText(
                      formatMoney(total),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _zakatTab(MonthSummary summary) => _glassCard(
    title: 'Zakat mal · ${monthLabel(_month)}',
    icon: Icons.volunteer_activism_outlined,
    child: Column(
      children: [
        _breakdown(summary),
        const SizedBox(height: 10),
        Divider(height: 1, color: _ink.withValues(alpha: .12)),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              const Expanded(
                child: AppText(
                  'Nominal zakat terhitung',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              AppText(
                formatMoney(-summary.zakat),
                style: const TextStyle(
                  color: _muted,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        const AppText(
          'Zakat dihitung dari laba sebelum zakat. Laba bersih adalah nilai setelah zakat dan menjadi dasar pembagian untuk pemilik.',
          style: TextStyle(color: _muted),
        ),
      ],
    ),
  );

  Widget _productsPage() {
    final products = [..._data.products]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    if (_selectedProductId == null ||
        !products.any((product) => product.id == _selectedProductId)) {
      _selectedProductId = products.firstOrNull?.id;
    }
    final selected = products
        .where((product) => product.id == _selectedProductId)
        .firstOrNull;
    final hasLowStock = _hasLowStock;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _pageHeading('Produk dan HPP'),
        LayoutBuilder(
          builder: (context, constraints) {
            final tabs = _SlideUpEntrance(
              order: _slideUpEntranceOrder,
              child: _LiquidGlassTabBar(
                tabs: const [('produk', 'Produk'), ('bahan', 'Bahan baku')],
                selectedValue: _productTab,
                onSelected: (value) {
                  _slideUpEntranceOrder.reset();
                  setState(() => _productTab = value);
                },
              ),
            );
            final showProductAdd = _productTab == 'produk';
            final addButton = _PocketRActionButton(
              icon: Icons.add,
              label: 'Tambah produk',
              labelOffset: -1,
              onPressed: () => _addProduct(),
              blue: true,
            );
            final productActions = Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                _SlideUpEntrance(
                  order: _slideUpEntranceOrder,
                  child: _PocketRActionButton(
                    icon: Icons.upload_file_outlined,
                    label: 'Impor HPP',
                    labelOffset: -1,
                    onPressed: _showHppImportMenu,
                    blue: true,
                  ),
                ),
                if (constraints.maxWidth >= 900)
                  _SlideUpEntrance(
                    order: _slideUpEntranceOrder,
                    child: addButton,
                  ),
              ],
            );
            final lowStockWarning = _lowStockWarning();
            if (constraints.maxWidth >= 900 &&
                (!hasLowStock || constraints.maxWidth >= 1100)) {
              return Row(
                children: [
                  tabs,
                  if (showProductAdd || hasLowStock) const Spacer(),
                  if (hasLowStock) ...[
                    lowStockWarning,
                    const SizedBox(width: 8),
                  ],
                  if (showProductAdd) productActions,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(child: tabs),
                const SizedBox(width: 8),
                Expanded(
                  child: Transform.translate(
                    offset: const Offset(47, 0),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.end, // rata kanan per baris
                      runAlignment:
                          WrapAlignment.end, // rata kanan kalau turun baris
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (hasLowStock) lowStockWarning,
                        if (showProductAdd) productActions,
                      ],
                    ), // Wrap
                  ), // Transform
                ), // Expanded
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        if (_productTab == 'bahan')
          _catalogList()
        else
          _productDetails(products, selected),
      ],
    );
  }

  bool get _hasLowStock => _data.products.any((product) {
    if (product.stock == null) return false;
    final balances = _data.stockByColor(product);
    return balances.isEmpty
        ? (_data.stockOf(product) ?? 0) <= 5
        : balances.values.any((quantity) => quantity <= 5);
  });

  Widget _lowStockWarning({bool animate = true}) {
    final warning = Tooltip(
      message: localizeAppText(
        'Ada varian produk dengan stok 5 pcs atau kurang',
      ),
      child: _ButtonPop(
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(99),
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            onTap: _scrollToStock,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _red.withValues(alpha: .09),
                border: Border.all(color: _red.withValues(alpha: .16)),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: _red,
                  ),
                  const SizedBox(width: 6),
                  AppText(
                    Platform.isAndroid ? 'Stok' : 'Stok menipis',
                    style: const TextStyle(
                      color: _red,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      height: 40,
      child: Center(
        widthFactor: 1,
        child: animate
            ? _SlideUpEntrance(order: _slideUpEntranceOrder, child: warning)
            : warning,
      ),
    );
  }

  Future<void> _scrollToStock() async {
    final alignment = _isDesktop ? .15 : .06;
    if (_tab != 'produk') {
      _navigate('produk');
    }
    if (_productTab != 'produk') {
      setState(() => _productTab = 'produk');
    }
    await WidgetsBinding.instance.endOfFrame;
    var targetContext = _stockTitleKey.currentContext;
    if (targetContext == null) {
      await WidgetsBinding.instance.endOfFrame;
      targetContext = _stockTitleKey.currentContext;
    }
    if (!mounted || targetContext == null || !targetContext.mounted) return;
    final scrollable = Scrollable.maybeOf(targetContext, axis: Axis.vertical);
    final targetBox = targetContext.findRenderObject();
    final scrollBox = scrollable?.context.findRenderObject();
    if (scrollable == null ||
        targetBox is! RenderBox ||
        scrollBox is! RenderBox) {
      return;
    }

    final position = scrollable.position;
    final targetTop = targetBox
        .localToGlobal(Offset.zero, ancestor: scrollBox)
        .dy;
    final destination =
        (position.pixels + targetTop - scrollBox.size.height * alignment)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble();
    await position.animateTo(
      destination,
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeInOutCubic,
    );
  }

  Widget _catalogList() => LayoutBuilder(
    builder: (context, constraints) {
      final materials = _data.materials
          .where((item) => item.category == MaterialCategory.bahanBaku)
          .toList();
      final sewingCosts = _data.materials
          .where((item) => item.category == MaterialCategory.ongkosJahit)
          .toList();
      final materialCard = _materialCatalogCard(
        title: 'Daftar bahan baku',
        icon: Icons.category_outlined,
        category: MaterialCategory.bahanBaku,
        materials: materials,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!Platform.isAndroid && materials.isNotEmpty) ...[
              _PocketRActionButton(
                icon: Icons.delete_sweep_outlined,
                label: 'Hapus semua',
                compact: true,
                labelOffset: -1,
                danger: true,
                onPressed: () =>
                    _deleteAllCatalogMaterials(MaterialCategory.bahanBaku),
              ),
              const SizedBox(width: 8),
            ],
            _PocketRActionButton(
              icon: Icons.add,
              label: 'Tambah',
              compact: true,
              labelOffset: -1,
              onPressed: () =>
                  _addCatalogMaterial(category: MaterialCategory.bahanBaku),
              blue: true,
            ),
          ],
        ),
      );
      final sewingCard = _materialCatalogCard(
        title: 'Daftar ongkos',
        icon: Icons.content_cut_outlined,
        category: MaterialCategory.ongkosJahit,
        materials: sewingCosts,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!Platform.isAndroid && sewingCosts.isNotEmpty) ...[
              _PocketRActionButton(
                icon: Icons.delete_sweep_outlined,
                label: 'Hapus semua',
                compact: true,
                labelOffset: -1,
                danger: true,
                onPressed: () =>
                    _deleteAllCatalogMaterials(MaterialCategory.ongkosJahit),
              ),
              const SizedBox(width: 8),
            ],
            _PocketRActionButton(
              icon: Icons.add,
              label: 'Tambah',
              compact: true,
              labelOffset: -1,
              onPressed: () =>
                  _addCatalogMaterial(category: MaterialCategory.ongkosJahit),
              blue: true,
            ),
          ],
        ),
      );
      // Mobile: tombol "Hapus semua" ditaruh di bawah masing-masing card.
      Widget withDeleteAll(
        Widget card,
        MaterialCategory category,
        List<MaterialCost> items, {
        double gap = 11,
      }) {
        if (!Platform.isAndroid || items.isEmpty) return card;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            card,
            SizedBox(height: gap),
            Align(
              alignment: Alignment.centerRight,
              child: _PocketRActionButton(
                icon: Icons.delete_sweep_outlined,
                label: 'Hapus semua',
                labelOffset: -1,
                danger: true,
                onPressed: () => _deleteAllCatalogMaterials(category),
              ),
            ),
          ],
        );
      }

      final materialSection = withDeleteAll(
        materialCard,
        MaterialCategory.bahanBaku,
        materials,
      );
      final sewingSection = withDeleteAll(
        sewingCard,
        MaterialCategory.ongkosJahit,
        sewingCosts,
        gap: 17,
      );
      if (constraints.maxWidth >= 820) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: materialSection),
            const SizedBox(width: 12),
            Expanded(child: sewingSection),
          ],
        );
      }
      return Column(
        children: [
          materialSection,
          SizedBox(height: Platform.isAndroid ? 22 : 12),
          sewingSection,
        ],
      );
    },
  );

  Widget _materialCatalogCard({
    required String title,
    required IconData icon,
    required MaterialCategory category,
    required List<MaterialCost> materials,
    Widget? trailing,
  }) => _glassCard(
    title: title,
    icon: icon,
    trailing: trailing,
    padding: const EdgeInsets.all(16),
    child: materials.isEmpty
        ? _EmptyState(
            title: category == MaterialCategory.ongkosJahit
                ? 'Belum ada ongkos'
                : 'Belum ada bahan baku',
            detail: category == MaterialCategory.ongkosJahit
                ? 'Tambahkan ongkos jahit untuk dipakai dalam HPP produk.'
                : 'Tambahkan kain, resleting, atau komponen produk.',
          )
        : _materialCatalogTable(materials),
  );

  Widget _materialCatalogTable(List<MaterialCost> materials) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 440;
      final rowExtent = compact ? 88.0 : 44.0;
      final maxVisible = (compact || Platform.isAndroid) ? 6 : 15;
      final visibleItemCount = materials.length < maxVisible
          ? materials.length
          : maxVisible;
      return Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .28),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: compact ? 3 : 4,
                  child: const AppText('Nama', style: _headerStyle),
                ),
                if (!compact)
                  const Expanded(
                    flex: 3,
                    child: AppText(
                      'Satuan',
                      textAlign: TextAlign.center,
                      style: _headerStyle,
                    ),
                  ),
                Expanded(
                  flex: 3,
                  child: AppText(
                    compact ? 'Harga' : 'Harga satuan',
                    textAlign: TextAlign.center,
                    style: _headerStyle,
                  ),
                ),
                if (!compact) const SizedBox(width: 128),
              ],
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            height: visibleItemCount * rowExtent,
            child: _ScrollHandoff(
              child: !Platform.isAndroid
                  ? DesktopSmoothScroll(
                      builder: (context, controller, wrapChild) =>
                          ListView.builder(
                            controller: controller,
                            primary: false,
                            physics: const ClampingScrollPhysics(),
                            itemCount: materials.length,
                            itemExtent: rowExtent,
                            itemBuilder: (context, index) {
                              final material = materials[index];
                              return wrapChild(
                                Column(
                                  children: [
                                    Expanded(
                                      child: _MaterialTile(
                                        material: material,
                                        compact: compact,
                                        onEdit: () => _addCatalogMaterial(
                                          existing: material,
                                        ),
                                        onDelete: () =>
                                            _deleteCatalogMaterial(material),
                                      ),
                                    ),
                                    if (index < materials.length - 1)
                                      Divider(
                                        height: 1,
                                        color: _ink.withValues(alpha: .1),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                    )
                  : ListView.builder(
                      primary: false,
                      physics: const ClampingScrollPhysics(),
                      itemCount: materials.length,
                      itemExtent: rowExtent,
                      itemBuilder: (context, index) {
                        final material = materials[index];
                        return Column(
                          children: [
                            Expanded(
                              child: _MaterialTile(
                                material: material,
                                compact: compact,
                                onEdit: () =>
                                    _addCatalogMaterial(existing: material),
                                onDelete: () =>
                                    _deleteCatalogMaterial(material),
                              ),
                            ),
                            if (index < materials.length - 1)
                              Divider(
                                height: 1,
                                color: _ink.withValues(alpha: .1),
                              ),
                          ],
                        );
                      },
                    ),
            ),
          ),
        ],
      );
    },
  );

  Widget _productDetails(List<Product> products, Product? selected) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final query = _productSearchController.text.trim().toLowerCase();
          final shownProducts = query.isEmpty
              ? products
              : products
                    .where(
                      (product) => product.name.toLowerCase().contains(query),
                    )
                    .toList();
          final productList = _productPicker(
            shownProducts,
            selected,
            searching: query.isNotEmpty,
          );
          final productListFill = _productPicker(
            shownProducts,
            selected,
            fill: true,
            searching: query.isNotEmpty,
          );
          final productEditor = selected == null
              ? _emptyProductEditor()
              : _productDetailCard(
                  selected,
                  _data.sales
                      .where((sale) => sale.productId == selected.id)
                      .fold<double>(0, (sum, sale) => sum + sale.qty),
                );
          if (constraints.maxWidth < 650) {
            return _productSwipePanels(
              products,
              selected,
              productList,
              productEditor,
            );
          }
          final productPanel = _SlideUpEntrance(
            order: _slideUpEntranceOrder,
            child: _FrostedSurface(
              borderRadius: BorderRadius.circular(22),
              tintColor: const Color(0xfff7f9fb),
              tintOpacity: .48,
              prominentShadow: true,
              child: LayoutBuilder(
                builder: (context, panelConstraints) {
                  final sidePanelWidth = (panelConstraints.maxWidth * .24)
                      .clamp(258.0, 360.0)
                      .toDouble();
                  if (panelConstraints.maxWidth < 650) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 22, 16, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _productListHeader(),
                              const SizedBox(height: 22),
                              productList,
                            ],
                          ),
                        ),
                        Divider(height: 1, color: _ink.withValues(alpha: .1)),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _LiquidIconBadge(
                                    icon: Icons.inventory_2_outlined,
                                    size: Platform.isAndroid
                                        ? _mobileCardBadgeSize
                                        : 40,
                                    iconSize: Platform.isAndroid
                                        ? _mobileCardIconSize
                                        : 18,
                                  ),
                                  const SizedBox(width: 9),
                                  AppText(
                                    'Edit produk',
                                    style: TextStyle(
                                      color: _ink,
                                      fontSize: Platform.isAndroid
                                          ? _mobileCardTitleSize
                                          : 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              productEditor,
                            ],
                          ),
                        ),
                      ],
                    );
                  }
                  // The card height follows the editor; the list fills that
                  // height and scrolls on its own.
                  const listBottomPadding = 21.0;
                  return Stack(
                    children: [
                      Padding(
                        padding: EdgeInsets.only(left: sidePanelWidth),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 460),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    _LiquidIconBadge(
                                      icon: Icons.inventory_2_outlined,
                                      size: _desktopCardBadgeSize,
                                      iconSize: _desktopCardIconSize,
                                    ),
                                    SizedBox(width: 9),
                                    AppText(
                                      'Edit produk',
                                      style: TextStyle(
                                        color: _ink,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                productEditor,
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: sidePanelWidth,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            22,
                            22,
                            17,
                            listBottomPadding,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _productListHeader(),
                              const SizedBox(height: 22),
                              Expanded(child: productListFill),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: sidePanelWidth,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          width: 1,
                          color: _ink.withValues(alpha: .1),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              productPanel,
              if (!Platform.isAndroid && products.isNotEmpty) ...[
                const SizedBox(height: 12),
                _SlideUpEntrance(
                  order: _slideUpEntranceOrder,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      children: [
                        if (products.isNotEmpty)
                          _PocketRActionButton(
                            icon: Icons.delete_sweep_outlined,
                            label: 'Hapus semua produk',
                            labelOffset: -1,
                            danger: true,
                            onPressed: _deleteAllProducts,
                          ),
                        if (selected != null && selected.materials.isNotEmpty)
                          _PocketRActionButton(
                            icon: Icons.delete_sweep_outlined,
                            label: 'Hapus semua bahan baku',
                            labelOffset: -1,
                            danger: true,
                            onPressed: _deleteAllMaterials,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              if (selected != null) ...[
                const SizedBox(height: 12),
                _stockDetails(products, selected),
              ],
            ],
          );
        },
      );
  // HP: List produk dan Edit produk jadi 2 kartu terpisah, geser kiri/kanan.
  Widget _productSwipePanels(
    List<Product> products,
    Product? selected,
    Widget productList,
    Widget productEditor,
  ) {
    Widget card(Widget child, EdgeInsets padding) => _FrostedSurface(
      borderRadius: BorderRadius.circular(22),
      tintColor: const Color(0xfff7f9fb),
      tintOpacity: .48,
      prominentShadow: true,
      child: Padding(padding: padding, child: child),
    );

    final listCard = card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _productListHeader(),
          const SizedBox(height: 22),
          productList,
        ],
      ),
      const EdgeInsets.fromLTRB(22, 22, 16, 16),
    );

    final editCard = card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _LiquidIconBadge(
                icon: Icons.inventory_2_outlined,
                size: Platform.isAndroid
                    ? _mobileCardBadgeSize
                    : _desktopCardBadgeSize,
                iconSize: Platform.isAndroid
                    ? _mobileCardIconSize
                    : _desktopCardIconSize,
              ),
              const SizedBox(width: 9),
              AppText(
                'Edit produk',
                style: TextStyle(
                  color: _ink,
                  fontSize: Platform.isAndroid ? _mobileCardTitleSize : 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          productEditor,
        ],
      ),
      const EdgeInsets.fromLTRB(22, 22, 22, 16),
    );

    return _SlideUpEntrance(
      order: _slideUpEntranceOrder,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cardWidth = constraints.maxWidth * .95;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            clipBehavior: Clip.none,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: cardWidth,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      listCard,
                      if (products.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: _PocketRActionButton(
                            icon: Icons.delete_sweep_outlined,
                            label: 'Hapus semua produk',
                            labelOffset: -1,
                            danger: true,
                            onPressed: _deleteAllProducts,
                          ),
                        ),
                      ],
                      if (selected != null) ...[
                        const SizedBox(height: 12),
                        _stockDetails(products, selected),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: cardWidth,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      editCard,
                      if (selected != null &&
                          selected.materials.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: _PocketRActionButton(
                            icon: Icons.delete_sweep_outlined,
                            label: 'Hapus semua bahan baku',
                            labelOffset: -1,
                            danger: true,
                            onPressed: _deleteAllMaterials,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _productListHeader() => ClipRect(
    child: AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previousChildren, ?currentChild],
      ),
      transitionBuilder: (child, animation) {
        final isSearch = child.key == const ValueKey('search');
        return SlideTransition(
          position: Tween<Offset>(
            begin: isSearch ? const Offset(1, 0) : const Offset(-1, 0),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        );
      },
      child: _productListHeaderContent(),
    ),
  );
  Widget _productListHeaderContent() {
    if (_productSearchOpen) {
      return Container(
        key: const ValueKey('search'),
        height: 36,
        padding: const EdgeInsets.only(left: 10, right: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .55),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _ink.withValues(alpha: .12)),
        ),
        child: Row(
          children: [
            Icon(
              Icons.search_rounded,
              size: 17,
              color: _ink.withValues(alpha: .6),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Focus(
                onFocusChange: (hasFocus) {
                  if (!Platform.isAndroid &&
                      !hasFocus &&
                      _productSearchController.text.trim().isEmpty) {}
                },
                child: _offsetInputText(
                  TextField(
                    controller: _productSearchController,
                    autofocus: true,
                    scrollPadding: Platform.isAndroid
                        ? EdgeInsets.only(
                            bottom:
                                MediaQuery.viewInsetsOf(context).bottom + 24,
                          )
                        : const EdgeInsets.all(20),
                    cursorColor: _ink,
                    textAlignVertical: TextAlignVertical.center,
                    style: const TextStyle(color: _ink, fontSize: 13),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      hintText: localizeAppText('Cari produk'),
                      hintStyle: TextStyle(color: _ink.withValues(alpha: .45)),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: _singleLineInputPadding,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  _inputSearchTextOffset,
                ),
              ),
            ),
            _PopIconButton(
              onPressed: () => setState(() {
                _productSearchOpen = false;
                _productSearchController.clear();
              }),
              icon: const Icon(Icons.close_rounded, size: 16, color: _ink),
              style: IconButton.styleFrom(
                minimumSize: const Size(28, 28),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      key: const ValueKey('title'),
      height: Platform.isAndroid ? _mobileCardBadgeSize : 36,
      child: Row(
        children: [
          _LiquidIconBadge(
            icon: Icons.list_alt_outlined,
            size: Platform.isAndroid
                ? _mobileCardBadgeSize
                : _desktopCardBadgeSize,
            iconSize: Platform.isAndroid
                ? _mobileCardIconSize
                : _desktopCardIconSize,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: AppText(
              'List produk',
              style: TextStyle(
                color: _ink,
                fontSize: Platform.isAndroid ? _mobileCardTitleSize : 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Tooltip(
            message: localizeAppText('Cari produk'),
            child: _ButtonPop(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _productSearchOpen = true),
                child: const MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: _LiquidIconBadge(
                    icon: Icons.search_rounded,
                    size: 40,
                    iconSize: 18,
                  ),
                ),
              ),
            ),
          ),
          if (!_isDesktop) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: localizeAppText('Tambah produk'),
              child: _ButtonPop(
                child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _addProduct(),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          const Color(0xff75bdff).withValues(alpha: .82),
                          const Color(0xff2478e5).withValues(alpha: .8),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _blue.withValues(alpha: .2),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      size: 17,
                      color: Colors.white,
                    ),
                  ),
                ), // MouseRegion
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _productPicker(
    List<Product> products,
    Product? selected, {
    bool fill = false,
    bool searching = false,
  }) {
    if (products.isEmpty && searching) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: _EmptyState(
          centerTitle: true,
          title: 'Produk tidak ditemukan',
          detail: 'Coba kata kunci lain.',
        ),
      );
    }
    if (products.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: _EmptyState(
          centerTitle: true,
          title: 'Belum ada produk',
          detail: 'Tambahkan produk untuk mengelola varian dan bahan.',
        ),
      );
    }
    const itemHeight = 65.0;
    const pillHeight = 63.0;
    const bottomShadowSpace = 14.0;
    final selectedIndex = products.indexWhere(
      (product) => product.id == selected?.id,
    );
    if (selectedIndex >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_productPickerScrollController.hasClients) return;
        final position = _productPickerScrollController.position;
        final itemTop = selectedIndex * itemHeight;
        final itemBottom = itemTop + pillHeight;
        final visibleTop = position.pixels;
        final visibleBottom = visibleTop + position.viewportDimension;
        final target = itemBottom <= visibleTop
            ? itemTop
            : itemTop >= visibleBottom
            ? itemBottom + bottomShadowSpace - position.viewportDimension
            : null;
        if (target != null) {
          _productPickerScrollController.animateTo(
            target.clamp(0.0, position.maxScrollExtent),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
    final listHeight = products.length * itemHeight;
    // Mobile (kartu List Produk): tampil maksimal 10 produk, sisanya di-scroll.
    final maxVisible = fill ? 6 : 10;
    final visibleHeight =
        (products.length > maxVisible ? maxVisible * itemHeight : listHeight) +
        bottomShadowSpace;
    final pickerBody = SizedBox(
      height: listHeight + bottomShadowSpace,
      child: Stack(
        children: [
          if (selectedIndex >= 0)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeInOutCubicEmphasized,
              top: selectedIndex * itemHeight,
              left: 0,
              right: 0,
              height: pillHeight,
              child: IgnorePointer(
                child: _FrostedSurface(
                  borderRadius: BorderRadius.circular(22),
                  tintColor: const Color(0xfff2faff),
                  tintOpacity: .62,
                  blurSigma: 18,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final product in products)
                SizedBox(
                  height: itemHeight,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      width: double.infinity,
                      height: pillHeight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(
                          () => _selectedProductId = product.id,
                        ),
                        child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 7,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          AppText.raw(
                                            product.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: _ink,
                                              fontSize: Platform.isAndroid
                                                  ? 19.5
                                                  : 18,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          AppText(
                                            'HPP ${formatMoney(_data.productHpp(product))}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: _muted,
                                              fontSize: Platform.isAndroid
                                                  ? 9.5
                                                  : 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );
    final picker = ClipRect(
      clipper: const _ProductPickerClipper(),
      child: SizedBox(
        height: fill ? null : visibleHeight,
        child: _isDesktop
            ? DesktopSmoothScroll(
                controller: _productPickerScrollController,
                builder: (context, controller, wrapChild) =>
                    SingleChildScrollView(
                      clipBehavior: Clip.none,
                      controller: controller,
                      child: wrapChild(pickerBody),
                    ),
              )
            : SingleChildScrollView(
                clipBehavior: Clip.none,
                controller: _productPickerScrollController,
                child: pickerBody,
              ),
      ),
    );
    return fill ? picker : _ScrollHandoff(child: picker);
  }

  Widget _emptyProductEditor() => const Center(
    child: _EmptyState(
      title: 'Pilih produk untuk diedit',
      detail: 'Tambahkan produk, lalu pilih dari daftar untuk mengelola varian dan bahan baku.',
    ),
  );

  Future<void> _showProductImage(Product product) async {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final screenSize = MediaQuery.sizeOf(dialogContext);
        final image = _productImage(product);
        return SafeArea(
          child: Center(
            child: _FrostedSurface(
              borderRadius: BorderRadius.circular(28),
              tintColor: Colors.white,
              padding: const EdgeInsets.all(14),
              blurSigma: 20,
              child: Stack(
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: screenSize.width * .45,
                      maxHeight: screenSize.height * .425,
                    ),
                    child: InteractiveViewer(
                      child: image != null
                          ? Image(image: image, fit: BoxFit.contain)
                          : const _ProfileAvatar(
                              image: null,
                              size: 116,
                              framed: false,
                            ),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: _FrostedSurface(
                      borderRadius: BorderRadius.circular(99),
                      tintOpacity: .58,
                      padding: const EdgeInsets.all(1),
                      blurSigma: 14,
                      backdropBlur: false,
                      shadow: false,
                      child: _PopIconButton(
                        tooltip: localizeAppText('Tutup foto'),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, size: 19),
                        style: IconButton.styleFrom(
                          foregroundColor: _ink,
                          minimumSize: const Size(36, 36),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
  }

  Widget _productDetailCard(Product product, double sold) {
    const avatarSize = 116.0;
    final materials = product.materials.map(_data.effectiveMaterial).toList();
    final variantValues = switch (_productVariantTab) {
      'ukuran' => product.sizes,
      _ => product.colors,
    };
    final variantType = _productVariantTab == 'ukuran' ? 'Ukuran' : 'Warna';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Builder(
          builder: (context) {
            final info = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: AppText.raw(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.left,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.4,
                        ),
                      ),
                    ),
                    SizedBox(width: Platform.isAndroid ? 2 : 3),
                    _PopIconButton(
                      tooltip: localizeAppText('Ubah nama'),
                      onPressed: () => _addProduct(product),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      style: ButtonStyle(
                        foregroundColor: WidgetStateProperty.resolveWith(
                          (states) => states.contains(WidgetState.pressed)
                              ? _blue
                              : _ink,
                        ),
                        overlayColor: const WidgetStatePropertyAll(
                          Colors.transparent,
                        ),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                AppText(
                  '${product.materials.length} bahan · terjual ${formatNumber(sold)} pcs',
                  textAlign: TextAlign.left,
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            );
            Widget deleteCircle(
              IconData icon,
              String tooltip,
              VoidCallback onTap,
            ) => Tooltip(
              message: localizeAppText(tooltip),
              child: _ButtonPop(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xfff06f68), Color(0xffdc4b45)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xffdc4b45)
                                .withValues(alpha: .25),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(icon, size: 18, color: Colors.white),
                    ),
                  ),
                ),
              ),
            );
            final photoCircle = Tooltip(
              message: localizeAppText('Lihat foto besar'),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _showProductImage(product),
                  child: CircleAvatar(
                    radius: avatarSize / 2,
                    backgroundColor: Colors.white.withValues(alpha: .62),
                    backgroundImage: _productImage(product),
                    child: _productImage(product) == null
                        ? AppText(
                            product.name.isEmpty
                                ? '?'
                                : product.name.characters.first.toUpperCase(),
                            style: const TextStyle(
                              color: _blue,
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            );
            final photo = Stack(
              children: [
                photoCircle,
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Tooltip(
                    message: localizeAppText(
                      product.img.isEmpty ? 'Pilih gambar' : 'Ganti gambar',
                    ),
                    child: _ButtonPop(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _pickProductImage(product),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xff75bdff), Color(0xff2478e5)],
                            ),
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: _blue.withValues(alpha: .25),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.photo_camera_outlined,
                            size: 17,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
            final deleteActions = SizedBox(
              height: avatarSize,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (product.img.isNotEmpty) ...[
                      deleteCircle(
                        Icons.hide_image_outlined,
                        'Hapus gambar',
                        () => _removeProductImage(product),
                      ),
                      const SizedBox(height: 8),
                    ],
                    deleteCircle(
                      Icons.delete_outline_rounded,
                      'Hapus produk',
                      () => _deleteProduct(product),
                    ),
                  ],
                ),
              ),
            );
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                photo,
                const SizedBox(width: 14),
                Expanded(child: info),
                const SizedBox(width: 8),
                deleteActions,
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: _FrostedSurface(
            borderRadius: BorderRadius.circular(20),
            tintColor: const Color(0xfff4fbff),
            tintOpacity: .42,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
            shadow: false,
            child: SizedBox(
              width: double.infinity,
              child: _isDesktop
                  ? Builder(
                      builder: (context) {
                        final hpp = _data.productHpp(product);
                        // Harga jual diisi manual di dialog produk (default 0).
                        final price = product.price;
                        final hasPrice = price > 0;
                        final profit = price - hpp;
                        final margin = hasPrice ? profit / price * 100 : 0.0;

                        Widget metric(
                          String label,
                          String value,
                          String note,
                          Color color, {
                          Widget? trailing,
                        }) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 28,
                              child: Row(
                                children: [
                                  AppText(
                                    label,
                                    style: const TextStyle(
                                      color: _muted,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: AppText(
                                      value,
                                      style: TextStyle(
                                        color: color,
                                        fontSize: 32,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                                // Ikon pensil di sebelah angka (mis. harga jual).
                                if (trailing != null) ...[
                                  const SizedBox(width: 4),
                                  trailing,
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            AppText(
                              note,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        );

                        final editPrice = _PopIconButton(
                          tooltip: localizeAppText('Ubah harga jual'),
                          onPressed: () => _editProductPrice(product),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          style: ButtonStyle(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.pressed)
                                  ? _blue
                                  : _muted,
                            ),
                            overlayColor: const WidgetStatePropertyAll(
                              Colors.transparent,
                            ),
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                        );

                        final divider = Container(
                          width: 1,
                          height: 70,
                          margin: const EdgeInsets.symmetric(horizontal: 18),
                          color: _ink.withValues(alpha: .1),
                        );

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: metric(
                                'HPP per pcs',
                                formatMoney(hpp),
                                'dari ${product.materials.length} bahan',
                                _ink,
                              ),
                            ),
                            divider,
                            Expanded(
                              child: metric(
                                'Harga jual',
                                formatMoney(price),
                                hasPrice ? 'per pcs' : 'belum diisi',
                                _ink,
                                trailing: editPrice,
                              ),
                            ),
                            divider,
                            Expanded(
                              child: metric(
                                'Laba per pcs',
                                hasPrice ? formatMoney(profit) : '-',
                                hasPrice
                                    ? 'margin ${formatNumber(margin, decimals: 1)}%'
                                    : 'isi harga jual dulu',
                                !hasPrice ? _ink : (profit < 0 ? _red : _green),
                              ),
                            ),
                          ],
                        );
                      },
                    )
                  : Builder(
                      builder: (context) {
                        final hpp = _data.productHpp(product);
                        // Harga jual diisi manual di dialog produk (default 0).
                        final price = product.price;
                        final hasPrice = price > 0;
                        final profit = price - hpp;

                        // Ukuran font: angka 25, label 13.
                        Widget stackedMetric(
                          String label,
                          String value,
                          Color color, {
                          Widget? trailing,
                        }) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 22,
                              child: Row(
                                children: [
                                  AppText(
                                    label,
                                    style: const TextStyle(
                                      color: _muted,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: AppText(
                                      value,
                                      style: TextStyle(
                                        color: color,
                                        fontSize: 25,
                                        fontWeight: FontWeight.w800,
                                        height: 1.1,
                                      ),
                                    ),
                                  ),
                                ),
                                // Ikon pensil di sebelah angka (mis. harga jual).
                                if (trailing != null) ...[
                                  const SizedBox(width: 4),
                                  trailing,
                                ],
                              ],
                            ),
                          ],
                        );

                        final editPrice = _PopIconButton(
                          tooltip: localizeAppText('Ubah harga jual'),
                          onPressed: () => _editProductPrice(product),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 22,
                          ),
                          style: ButtonStyle(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.pressed)
                                  ? _blue
                                  : _muted,
                            ),
                            overlayColor: const WidgetStatePropertyAll(
                              Colors.transparent,
                            ),
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                        );

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            stackedMetric(
                              'HPP per pcs',
                              formatMoney(hpp),
                              _ink,
                            ),
                            const SizedBox(height: 4),
                            stackedMetric(
                              'Harga jual',
                              formatMoney(price),
                              _ink,
                              trailing: editPrice,
                            ),
                            const SizedBox(height: 4),
                            stackedMetric(
                              'Laba per pcs',
                              hasPrice ? formatMoney(profit) : '-',
                              !hasPrice ? _ink : (profit < 0 ? _red : _green),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Divider(height: 1, color: _ink.withValues(alpha: .1)),
        const SizedBox(height: 14),
        Row(
          children: [
            _LiquidIconBadge(
              icon: Icons.category_outlined,
              size: Platform.isAndroid
                  ? _mobileCardBadgeSize
                  : _desktopCardBadgeSize,
              iconSize: Platform.isAndroid
                  ? _mobileCardIconSize
                  : _desktopCardIconSize,
            ),
            const SizedBox(width: 9),
            AppText(
              'Varian',
              style: TextStyle(
                color: _ink,
                fontWeight: FontWeight.w700,
                fontSize: Platform.isAndroid ? _mobileCardTitleSize : 17,
              ),
            ),
            const Spacer(),
            _PocketRActionButton(
              icon: Icons.add,
              label: 'Tambah $variantType',
              labelOffset: -1,
              blue: true,
              onPressed: () => _editVariants(product),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _LiquidGlassTabBar(
          tabs: const [('warna', 'Warna'), ('ukuran', 'Ukuran')],
          selectedValue: _productVariantTab == 'ukuran' ? 'ukuran' : 'warna',
          onSelected: (value) => setState(() => _productVariantTab = value),
        ),
        const SizedBox(height: 9),
        if (variantValues.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 5),
            child: AppText(
              'Belum ada varian.',
              style: TextStyle(color: _muted),
            ),
          )
        else
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final value in variantValues)
                _productVariantPill(
                  value,
                  onRemove: () =>
                      _removeProductVariant(product, value, _productVariantTab),
                ),
            ],
          ),
        const SizedBox(height: 13),

        const SizedBox(height: 13),
        Divider(height: 1, color: _ink.withValues(alpha: .1)),
        const SizedBox(height: 13),
        Row(
          children: [
            _LiquidIconBadge(
              icon: Icons.sell_outlined,
              size: Platform.isAndroid
                  ? _mobileCardBadgeSize
                  : _desktopCardBadgeSize,
              iconSize: Platform.isAndroid
                  ? _mobileCardIconSize
                  : _desktopCardIconSize,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: AppText(
                'Rincian bahan baku',
                style: TextStyle(
                  color: _ink,
                  fontWeight: FontWeight.w700,
                  fontSize: Platform.isAndroid ? _mobileCardTitleSize : 17,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _ProductMaterialAdder(
          catalog: _data.materials,
          onAdd: (material) => _saveProductMaterial(product, material),
        ),
        const SizedBox(height: 10),
        const SizedBox(height: 8),
        _productMaterialsTable(product, materials),
      ],
    );
  }

  Widget _productVariantPill(String value, {required VoidCallback onRemove}) =>
      Container(
        padding: const EdgeInsets.only(left: 9, right: 3, top: 3, bottom: 3),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .48),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(radius: 3, backgroundColor: _blue),
            const SizedBox(width: 6),
            AppText.raw(value, style: const TextStyle(fontSize: 11)),
            const SizedBox(width: 3),
            _PopIconButton(
              onPressed: onRemove,
              icon: const Icon(Icons.close, size: 13, color: _muted),
              style: IconButton.styleFrom(
                minimumSize: const Size(20, 20),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      );

  Future<void> _removeProductVariant(
    Product product,
    String value,
    String variantType,
  ) async {
    setState(() {
      switch (variantType) {
        case 'warna':
          product.colors.remove(value);
        case 'ukuran':
          product.sizes.remove(value);
        case 'lainnya':
          product.variants.remove(value);
      }
    });
    await _save();
  }

  Widget _productMaterialsTable(
    Product product,
    List<MaterialCost> materials,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 620;
      const maxRows = 6;
      const rowHeight = 84.0; // tinggi 1 baris bahan (perkiraan)
      const dividerGap = 11.0; // jarak garis pemisah antar baris
      final rows = <Widget>[
        for (var index = 0; index < materials.length; index++) ...[
          if (index > 0) ...[
            const SizedBox(height: 5),
            Divider(height: 1, color: _ink.withValues(alpha: .1)),
            const SizedBox(height: 5),
          ],
          _productMaterialListRow(product, materials[index], compact),
        ],
      ];
      return Column(
        children: [
          _productMaterialsHeader(compact),
          const SizedBox(height: 5),
          if (compact && materials.length > maxRows)
            SizedBox(
              height: maxRows * rowHeight + (maxRows - 1) * dividerGap,
              child: _ScrollHandoff(
                child: ListView(
                  padding: EdgeInsets.zero,
                  physics: const ClampingScrollPhysics(),
                  children: rows,
                ),
              ),
            )
          else
            ...rows,
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _blue.withValues(alpha: .13),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                if (compact) ...[
                  const Expanded(
                    child: AppText(
                      'Total HPP',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  AppText(
                    formatMoney(_data.productHpp(product)),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ] else ...[
                  const Expanded(
                    flex: 6,
                    child: AppText(
                      'Total HPP',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: AppText(
                      formatMoney(_data.productHpp(product)),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 128),
                ],
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _productMaterialsHeader(bool compact) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .28),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Row(
      children: [
        Expanded(
          flex: 3,
          child: const AppText('Bahan / biaya', style: _headerStyle),
        ),
        if (!compact)
          const Expanded(
            flex: 7,
            child: AppText(
              'Catatan',
              textAlign: TextAlign.center,
              style: _headerStyle,
            ),
          ),
        Expanded(
          flex: 2,
          child: AppText(
            'Subtotal',
            textAlign: compact ? TextAlign.end : TextAlign.center,
            style: _headerStyle,
          ),
        ),
        SizedBox(width: compact ? 64 : 128),
      ],
    ),
  );

  Widget _productMaterialListRow(
    Product product,
    MaterialCost material,
    bool compact,
  ) {
    final details =
        'Qty ${formatNumber(material.qty.round())} · '
        '${material.unit.isEmpty ? 'Tanpa satuan' : material.unit} · '
        '${formatMoney(material.price)}';
    final editButton = _PocketRActionButton(
      icon: null,
      label: 'Ubah',
      compact: true,
      fixedWidth: compact ? 64 : null,
      labelOffset: -1,
      foregroundColor: _blue,
      onPressed: () => _addProductMaterial(product, material),
    );
    final deleteButton = _PocketRActionButton(
      icon: null,
      label: 'Hapus',
      danger: true,
      compact: true,
      fixedWidth: compact ? 64 : null,
      labelOffset: -1,
      onPressed: () async {
        if (!await _confirm(
          'Hapus rincian bahan?',
          material.name,
          translateBody: false,
        )) {
          return;
        }
        setState(
          () => product.materials.removeWhere((item) => item.id == material.id),
        );
        await _save();
      },
    );
    // desktop: tombol sejajar ke samping
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [editButton, const SizedBox(width: 4), deleteButton],
    );
    // HP: tombol ditumpuk, Ubah di atas
    final controlsStacked = Column(
      mainAxisSize: MainAxisSize.min,
      children: [editButton, const SizedBox(height: 6), deleteButton],
    );
    final subtotal = AppText(
      formatMoney(material.subtotal),
      textAlign: TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.w800),
    );

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _productMaterialName(material.name),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(left: 40),
                    child: AppText(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            subtotal,
            const SizedBox(width: 8),
            controlsStacked,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(
        children: [
          Expanded(flex: 3, child: _productMaterialName(material.name)),
          Expanded(
            flex: 3,
            child: AppText(
              details,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ),
          Expanded(flex: 2, child: subtotal),
          SizedBox(
            width: 128,
            child: Align(alignment: Alignment.centerRight, child: controls),
          ),
        ],
      ),
    );
  }

  Widget _productMaterialName(String name) => Row(
    children: [
      CircleAvatar(
        radius: 15,
        backgroundColor: Colors.white.withValues(alpha: .55),
        child: AppText(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: const TextStyle(
            color: _muted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: AppText.raw(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
      ),
    ],
  );

  Widget _stockDetails(List<Product> products, Product? selectedProduct) {
    final stockedProducts = products
        .where((product) => product.stock != null)
        .toList();
    final totalStock = stockedProducts.fold<double>(
      0,
      (total, product) => total + (_data.stockOf(product) ?? 0),
    );
    final initialProduct =
        selectedProduct ?? (products.isEmpty ? null : products.first);
    return _glassCard(
      title: 'Stok',
      titleKey: _stockTitleKey,
      icon: Icons.inventory_2_outlined,
      trailing: initialProduct == null
          ? null
          : _PocketRActionButton(
              icon: Icons.add,
              label: stockedProducts.isEmpty ? 'Aktifkan stok' : 'Tambah stok',
              labelOffset: -1,
              blue: true,
              onPressed: () => _editStock(initialProduct),
            ),
      padding: const EdgeInsets.all(16),
      child: stockedProducts.isEmpty
          ? const _EmptyState(
              title: 'Belum ada stok',
              detail: 'Catat stok awal agar jumlah tersedia otomatis berkurang saat penjualan dicatat.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _blue.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: AppText(
                          'Total stok',
                          style: TextStyle(
                            color: _muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      AppText(
                        '${formatNumber(totalStock)} pcs',
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                _StockProductsGrid(
                  products: [
                    for (final product in stockedProducts)
                      _StockProductSummary(
                        product: product,
                        balances: _data.stockByColor(product).entries.toList()
                          ..sort((a, b) => a.key.compareTo(b.key)),
                        total: _data.stockOf(product) ?? 0,
                      ),
                  ],
                  onEdit: (product) =>
                      _editStock(product, editCurrentBalance: true),
                  onDelete: _deleteProductStock,
                ),
              ],
            ),
    );
  }

  Future<void> _editVariants(Product product) async {
    final colors = TextEditingController();
    final sizes = TextEditingController();
    final error = ValueNotifier<String?>(null);
    void clearError() => error.value = null;
    colors.addListener(clearError);
    sizes.addListener(clearError);
    final ok = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogContext, animation, secondaryAnimation) => Center(
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.viewInsetsOf(dialogContext).bottom,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Material(
                color: Colors.transparent,
                child: _FrostedSurface(
                  borderRadius: BorderRadius.circular(26),
                  tintColor: _popupTintColor,
                  tintOpacity: _popupTintOpacity,
                  padding: const EdgeInsets.all(24),
                  blurSigma: 18,
                  prominentShadow: true,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: AppText(
                                'Varian produk',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                            _PopIconButton(
                              tooltip: localizeAppText('Tutup'),
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              style: IconButton.styleFrom(
                                foregroundColor: _muted,
                                backgroundColor: Colors.white.withValues(
                                  alpha: .44,
                                ),
                                minimumSize: const Size(32, 32),
                                padding: EdgeInsets.zero,
                              ),
                              icon: const Icon(Icons.close, size: 17),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _textField(colors, 'Warna (pisahkan dengan koma)'),
                        const SizedBox(height: 10),
                        _textField(sizes, 'Ukuran (pisahkan dengan koma)'),
                        const SizedBox(height: 8),
                        const AppText(
                          'Contoh: Hitam, Cokelat. Hindari tanda garis miring.',
                          style: TextStyle(
                            color: _muted,
                            fontSize: 12,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        ValueListenableBuilder<String?>(
                          valueListenable: error,
                          builder: (context, message, _) => message == null
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: AppText(
                                    message,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error,
                                      fontSize: 12,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                        ),
                        const SizedBox(height: 22),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            _ImportDialogPill(
                              label: 'Batal',
                              labelOffset: -1,
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                            ),
                            const SizedBox(width: 8),
                            _ImportDialogPill(
                              label: 'Simpan',
                              blue: true,
                              labelOffset: -1,
                              onPressed: () {
                                if (colors.text.trim().isEmpty &&
                                    sizes.text.trim().isEmpty) {
                                  error.value =
                                      'Isi minimal satu warna atau ukuran';
                                  return;
                                }
                                Navigator.pop(dialogContext, true);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          _normalDialogTransition(animation, child),
    );
    if (ok == true) {
      List<String> parse(String text) => text
          .split(',')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toSet()
          .toList();
      final values = [...parse(colors.text), ...parse(sizes.text)];
      if (values.any((value) => value.contains('/'))) {
        _message('Nama varian tidak boleh memakai tanda “/”.', isError: true);
      } else {
        setState(() {
          product
            ..colors = {...product.colors, ...parse(colors.text)}.toList()
            ..sizes = {...product.sizes, ...parse(sizes.text)}.toList();
        });
        await _save();
      }
    }
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      colors.dispose();
      sizes.dispose();
    });
  }

  Widget _kpiGrid(
    List<_Kpi> items, {
    bool swipe = false,
    bool equalCardHeight = false,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final maxColumns = constraints.maxWidth > 1050 ? 4 : 2;
      final columns = items.isEmpty
          ? 1
          : items.length < maxColumns
          ? items.length
          : maxColumns;
      final useSwipe = swipe && Platform.isAndroid;
      final width = useSwipe
          ? constraints.maxWidth * .57
          : (constraints.maxWidth - (columns - 1) * 10) / columns;
      final titleFontSize = Platform.isAndroid ? _mobileKpiTitleSize : 13.0;
      final titleMinHeight = equalCardHeight
          ? (TextPainter(
              text: TextSpan(
                text: 'A\nA',
                style: DefaultTextStyle.of(context).style.merge(
                  TextStyle(
                    fontSize: titleFontSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              textDirection: TextDirection.ltr,
              textScaler: MediaQuery.textScalerOf(context),
            )..layout()).height
          : 0.0;
      final reserveDetailHeight = Platform.isAndroid || equalCardHeight;
      final detailMinHeight = reserveDetailHeight
          ? (TextPainter(
              text: TextSpan(
                text: 'A\nA',
                style: DefaultTextStyle.of(context).style
                    .merge(const TextStyle(color: _muted, fontSize: 12)),
              ),
              textDirection: TextDirection.ltr,
              textScaler: MediaQuery.textScalerOf(context),
            )..layout()).height
          : 0.0;
      final grid = Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final item in items)
            SizedBox(
              width: width,
              child: _glassCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(minHeight: titleMinHeight),
                      child: Row(
                        children: [
                          _LiquidIconBadge(
                            icon: item.icon,
                            size: Platform.isAndroid
                                ? _mobileCardBadgeSize
                                : _desktopCardBadgeSize,
                            iconSize: Platform.isAndroid
                                ? _mobileCardIconSize
                                : _desktopCardIconSize,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AppText(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _muted,
                                fontSize: titleFontSize,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 9),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: AppText(
                        item.value,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (reserveDetailHeight)
                      ConstrainedBox(
                        constraints: BoxConstraints(minHeight: detailMinHeight),
                        child: AppText(
                          item.detail,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _muted, fontSize: 12),
                        ),
                      )
                    else
                      AppText(
                        item.detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
      if (!useSwipe) return grid;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        clipBehavior: Clip.none,
        child: grid,
      );
    },
  );

  Widget _glassCard({
    String? title,
    Key? titleKey,
    IconData? icon,
    Widget? titleLeading,
    Widget? trailing,
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(22),
    double cornerRadius = 22,
  }) => _SlideUpEntrance(
    order: _slideUpEntranceOrder,
    child: RepaintBoundary(
      child: _FrostedSurface(
      borderRadius: BorderRadius.circular(cornerRadius),
      tintColor: const Color(0xfff7f9fb),
      tintOpacity: .48,
      prominentShadow: true,
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                if (titleLeading != null)
                  titleLeading
                else if (icon != null) ...[
                  _LiquidIconBadge(
                    icon: icon,
                    size: Platform.isAndroid
                        ? _mobileCardBadgeSize
                        : _desktopCardBadgeSize,
                    iconSize: Platform.isAndroid
                        ? _mobileCardIconSize
                        : _desktopCardIconSize,
                  ),
                  const SizedBox(width: 9),
                ],
                Expanded(
                  child: AppText(
                    title,
                    key: titleKey,
                    style: TextStyle(
                      color: _ink,
                      fontSize: Platform.isAndroid ? _mobileCardTitleSize : 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
          ],
          DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 13),
            child: child,
          ),
        ],
      ),
    ),
    ),
  );

  Widget _progressLine(String label, double value, double total, Color color) {
    final progress = total <= 0 ? 0.0 : (value / total).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: AppText(label)),
              AppText(
                formatMoney(value),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              minHeight: 7,
              value: progress,
              color: color,
              backgroundColor: Colors.white.withValues(alpha: .5),
            ),
          ),
        ],
      ),
    );
  }

  // Kept for the replacement backup entry point.
  // ignore: unused_element
  void _backupMenu() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xffedf6fb),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppText(
                'Cadangkan data',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const AppText(
                'Data tersimpan otomatis di perangkat ini. Buat cadangan berkala agar mudah dipindahkan atau dipulihkan.',
                style: TextStyle(color: _muted),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: _PocketRActionButton(
                  blue: true,
                  expand: true,
                  icon: Icons.download_outlined,
                  label: 'Simpan cadangan PocketR',
                  onPressed: () {
                    Navigator.pop(context);
                    _backup();
                  },
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _restore();
                  },
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const AppText('Pulihkan dari cadangan'),
                ),
              ),
              _PopTextButton(
                onPressed: () {
                  Navigator.pop(context);
                  _reset();
                },
                child: const AppText(
                  'Hapus semua data',
                  style: TextStyle(color: _red),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Kept for the replacement calculator entry point.
  // ignore: unused_element
  Future<void> _calculator() => showDialog<void>(
    context: context,
    builder: (context) => const _CalculatorDialog(),
  );

  double _percent(double value, double total) =>
      total <= 0 ? 0 : value / total * 100;

  Color _marketColor(String platform) => switch (platform) {
    'lazada' => const Color(0xff0f146d),
    'shopee' => const Color(0xffee4d2d),
    'tiktok' => const Color(0xfffe2c55),
    'manual' => const Color(0xff0f766e),
    _ => _blue,
  };

  IconData _expenseIcon(String category) => switch (category) {
    'iklan' => Icons.campaign_outlined,
    'gaji' => Icons.groups_outlined,
    'thr' => Icons.card_giftcard_outlined,
    'retur' => Icons.assignment_return_outlined,
    _ => Icons.home_outlined,
  };
}


const _submenuGlassStyle = _SubmenuGlassStyle(
  backgroundColor: Color(0xffd8edf4),
  backgroundOpacity: .72,
  selectionColor: Colors.white,
  selectionOpacity: .56,
  borderColor: Colors.white,
  borderOpacity: .56,
  backgroundBlur: 18,
  selectionBlur: 12,
  borderRadius: 99,
  trackShadow: BoxShadow(
    color: Color(0x1421425b),
    blurRadius: 12,
    offset: Offset(0, 4),
  ),
  selectionShadow: BoxShadow(
    color: Color(0x1821425b),
    blurRadius: 7,
    offset: Offset(0, 2),
  ),
);


String _formatCalculatorNumber(double value) {
  return _formatCalculatorExpression(_calculatorNumberSource(value));
}

String _calculatorNumberSource(double value) {
  if (!value.isFinite) throw UnsupportedError('Hasil tidak valid.');
  return value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsPrecision(10).replaceFirst(RegExp(r'\.?0+$'), '');
}

String _formatCalculatorExpression(String expression) {
  return expression.replaceAllMapped(RegExp(r'\d+(?:\.\d*)?'), (match) {
    final number = match[0]!;
    final decimalIndex = number.indexOf('.');
    final integer = decimalIndex < 0
        ? number
        : number.substring(0, decimalIndex);
    final fraction = decimalIndex < 0
        ? null
        : number.substring(decimalIndex + 1);
    final groupedInteger = integer.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (match) => '${match[1]}.',
    );
    return fraction == null ? groupedInteger : '$groupedInteger,$fraction';
  });
}


const _headerStyle = TextStyle(color: _muted, fontSize: 11);

String _formatExpenseDate(String date) {
  final parsed = DateTime.tryParse(date);
  if (parsed == null) return '—';
  return '${parsed.day.toString().padLeft(2, '0')}/${parsed.month.toString().padLeft(2, '0')}/${parsed.year}';
}


final _pillFocusSide = WidgetStateProperty.resolveWith<BorderSide?>((states) {
  if (states.contains(WidgetState.focused)) {
    return const BorderSide(color: _blue, width: 1.5);
  }
  return BorderSide.none;
});

final _pillFocusOverlay = WidgetStateProperty.resolveWith<Color?>((states) {
  if (states.contains(WidgetState.focused)) {
    return _blue.withValues(alpha: .12);
  }
  return Colors.transparent;
});


// Koreksi posisi teks kolom isian KHUSUS HP: teks di HP terukur ~3 dp terlalu
// ke bawah dibanding tengah kolom. Naikkan angkanya kalau teks masih terlalu
// ke bawah, turunkan kalau jadi terlalu ke atas. Desktop tidak terpengaruh.
const _mobileInputTextLift = 3.0;

Widget _offsetInputText(Widget child, double offset) => Transform.translate(
  offset: Offset(
    0,
    offset - (Platform.isAndroid || Platform.isIOS ? _mobileInputTextLift : 0),
  ),
  child: child,
);

bool get _isMobilePlatform => Platform.isAndroid || Platform.isIOS;

// Teks error ("Wajib diisi", dll.) KHUSUS HP. Tinggi widget-nya 0, jadi kolom
// isian TIDAK ikut melebar saat error. Labelnya digambar tepat di baris teks
// ketikan, sehingga otomatis rata tengah vertikal sama seperti teks isian.
// (Baris isian = padding atas+bawah 8+8 + tinggi teks = 16 + fontSize.)
Widget _mobileInputErrorLabel(
  BuildContext context,
  String errorText, {
  required double fontSize,
  double inputTextOffset = _standardInputTextOffset,
}) {
  final rowHeight = 16 + fontSize;
  // Kolom isian (termasuk label error) digeser turun sebesar fieldShift.
  final fieldShift = inputTextOffset == 0
      ? 0.0
      : inputTextOffset - _mobileInputTextLift;
  // 2 = setengah jarak 4px yang ditambahkan Flutter di atas teks error.
  return Transform.translate(
    offset: Offset(0, -(fieldShift + 2)),
    child: SizedBox(
    height: 0,
    child: OverflowBox(
      alignment: Alignment.bottomLeft,
      minHeight: 0,
      maxHeight: rowHeight,
      child: SizedBox(
        height: rowHeight,
        child: Align(
          alignment: Alignment.centerLeft,
          child: AppText(
            errorText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontSize: 12,
            ),
          ),
        ),
      ),
    ),
  ),
  );
}

Widget _inputErrorLabel(
  BuildContext context,
  String errorText, {
  required double baseOffset,
  double additionalOffset = 0,
}) => Transform.translate(
  offset: Offset(
    0,
    baseOffset + additionalOffset - _inputErrorCenterCorrection,
  ),
  child: AppText(
    errorText,
    style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12),
  ),
);

Widget _liquidInputSurface({
  required Widget child,
  bool showBorder = true,
  double minHeight = 40,
  double verticalPadding = 8,
  double inputTextOffset = 0,
}) => _LiquidInputSurface(
  showBorder: showBorder,
  minHeight: minHeight,
  verticalPadding: verticalPadding,
  inputTextOffset: inputTextOffset,
  child: child,
);


Widget _textField(
  TextEditingController controller,
  String? label, {
  TextInputType? keyboard,
  bool groupThousands = false,
  bool integerOnly = false,
  bool positiveDecimalOnly = false,
  String? suffixText,
  String? hint,
  bool autofocus = false,
  FocusNode? focusNode,
  double fontSize = 13,
  String? helper,
  String? Function(String?)? validator,
  FormFieldErrorBuilder? errorBuilder,
  VoidCallback? onSubmitted,
  double inputTextOffset = _standardInputTextOffset,
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    if (label != null)
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 5),
        child: AppText(
          label,
          style: const TextStyle(
            color: _muted,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    _liquidInputSurface(
      minHeight: 40,
      verticalPadding: 0,
      inputTextOffset: inputTextOffset,
      child: TextFormField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        keyboardType: keyboard,
        textInputAction: onSubmitted == null ? null : TextInputAction.done,
        onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
        textAlignVertical: TextAlignVertical.center,
        style: TextStyle(color: _ink, fontSize: fontSize, height: 1),
        validator: validator,
        errorBuilder: errorBuilder != null && _isMobilePlatform
            ? (context, errorText) =>
                  _mobileInputErrorLabel(
                    context,
                    errorText,
                    fontSize: fontSize,
                    inputTextOffset: inputTextOffset,
                  )
            : errorBuilder,
        decoration: InputDecoration(
          hintText: hint == null ? null : localizeAppText(hint),
          hintStyle: TextStyle(
            color: const Color(0xff8da0ae),
            fontSize: fontSize,
          ),
          suffixText: suffixText,
          suffixStyle: TextStyle(
            color: _muted,
            fontSize: suffixText == '%' ? fontSize : 12,
            fontWeight: FontWeight.w600,
          ),
          filled: false,
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          contentPadding: _singleLineInputPadding,
        ),
        inputFormatters: groupThousands
            ? [_GroupedIntegerInputFormatter()]
            : integerOnly
            ? [FilteringTextInputFormatter.digitsOnly]
            : positiveDecimalOnly
            ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
            : null,
      ),
    ),
    if (helper != null) ...[
      const SizedBox(height: 4),
      Padding(
        padding: const EdgeInsets.only(left: 4),
        child: AppText(
          helper,
          style: const TextStyle(color: _muted, fontSize: 11),
        ),
      ),
    ],
  ],
);


Widget _stockDropdown({
  required String? label,
  required String value,
  required List<(String, String)> options,
  required ValueChanged<String> onChanged,
  double height = 44,
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    if (label != null)
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 5),
        child: AppText(
          label,
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
      ),
    SizedBox(
      height: height,
      child: Builder(
        builder: (fieldContext) => _ButtonPop(
          enabled: options.isNotEmpty,
          intensity: .5,
          normalizeScaleByWidth: true,
          animateHoverScale: false,
          animatePressScale: false,
          child: _liquidInputSurface(
            showBorder: false,
            minHeight: height,
            verticalPadding: 0,
            child: SizedBox.expand(
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: options.isEmpty
                    ? null
                    : () async {
                        final renderObject = fieldContext.findRenderObject();
                        final overlayObject = Overlay.of(fieldContext).context
                            .findRenderObject();
                        if (renderObject is! RenderBox ||
                            overlayObject is! RenderBox) {
                          throw StateError(
                            'Tidak bisa menentukan posisi pilihan $label.',
                          );
                        }
                        final origin = renderObject.localToGlobal(
                          Offset.zero,
                          ancestor: overlayObject,
                        );
                        final rect = origin & renderObject.size;
                        final availableHeight =
                            overlayObject.size.height - rect.bottom - 8;
                        if (availableHeight <= 0) {
                          throw StateError(
                            'Tidak ada ruang untuk membuka pilihan ${label ?? value}.',
                          );
                        }
                        final menuWidth = renderObject.size.width
                            .clamp(0.0, overlayObject.size.width - 16)
                            .toDouble();
                        final menuLeft = (rect.center.dx - menuWidth / 2)
                            .clamp(
                              8.0,
                              overlayObject.size.width - menuWidth - 8,
                            )
                            .toDouble();
                        final selected = await showGeneralDialog<String>(
                          context: fieldContext,
                          useRootNavigator: false,
                          barrierDismissible: true,
                          barrierLabel: MaterialLocalizations.of(fieldContext)
                              .modalBarrierDismissLabel,
                          barrierColor: Colors.transparent,
                          transitionDuration: const Duration(milliseconds: 260),
                          // Tanpa ini Flutter otomatis pakai fade, dan blur jadi telat muncul.
                          transitionBuilder: (_, _, _, child) => child,
                          pageBuilder:
                              (
                                dialogContext,
                                animation,
                                secondaryAnimation,
                              ) => Stack(
                                children: [
                                  Positioned(
                                    left: menuLeft,
                                    top: rect.bottom,
                                    width: menuWidth,
                                    child: _GlassMenuReveal(
                                      animation: animation,
                                      // 44 = tinggi 1 pilihan, 8 = padding atas + bawah
                                      height: (options.length * 44.0 + 8)
                                          .clamp(0.0, availableHeight)
                                          .toDouble(),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (final option in options)
                                            _FrostedDropdownOption(
                                              label: option.$2,
                                              onTap: () =>
                                                  Navigator.pop(
                                                    dialogContext,
                                                    option.$1,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                        );
                        if (selected == null || !fieldContext.mounted) return;
                        onChanged(selected);
                      },
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: AppText(
                        options
                                .where((option) => option.$1 == value)
                                .firstOrNull
                                ?.$2 ??
                            '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _ink, fontSize: 13),
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, color: _muted),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ],
);

String _formatAmountInput(String value) {
  final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (match) => '${match[1]}.',
  );
}


double _parseDecimal(String value) =>
    double.tryParse(value.replaceAll(',', '.').trim()) ?? 0;

double _parseAmount(String value) =>
    double.tryParse(value.replaceAll('.', '').replaceAll(',', '').trim()) ?? 0;


Future<T?> _showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color barrierColor = Colors.black54,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: barrierColor,
  transitionDuration: const Duration(milliseconds: 300),
  pageBuilder: (dialogContext, animation, secondaryAnimation) =>
      SafeArea(child: builder(dialogContext)),
  transitionBuilder: (context, animation, secondaryAnimation, child) =>
      _normalDialogTransition(animation, child),
);


const _notesStorageKey = 'pocketr_notes_v1';

/// Mengambil isi catatan (JSON) dari penyimpanan perangkat supaya ikut masuk
/// ke berkas cadangan .pcktr. Mengembalikan null jika belum ada catatan.
Future<String?> _readNotesJsonForBackup() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notesStorageKey);
    if (raw == null || raw.trim().isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! List || decoded.isEmpty) return null;
    return raw;
  } catch (_) {
    return null;
  }
}

/// Menggabungkan catatan dari berkas cadangan ke catatan di perangkat.
/// - Catatan dengan id yang sama: versi dari berkas yang dipakai.
/// - Catatan lain yang sudah ada di perangkat tidak dihapus.
/// Mengembalikan jumlah catatan dari berkas yang dipulihkan.
Future<int> _mergeNotesFromBackup(String? notesJson) async {
  if (notesJson == null || notesJson.trim().isEmpty) return 0;
  try {
    final decodedBackup = jsonDecode(notesJson);
    if (decodedBackup is! List) return 0;
    final restored = <_StickyNote>[];
    for (final item in decodedBackup) {
      final note = _StickyNote.fromJson(item);
      if (note != null) restored.add(note);
    }
    if (restored.isEmpty) return 0;

    final prefs = await SharedPreferences.getInstance();
    final existing = <_StickyNote>[];
    final raw = prefs.getString(_notesStorageKey);
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final item in decoded) {
          final note = _StickyNote.fromJson(item);
          if (note != null) existing.add(note);
        }
      }
    }
    final restoredIds = {for (final note in restored) note.id};
    final merged = [
      ...restored,
      for (final note in existing)
        if (!restoredIds.contains(note.id)) note,
    ];
    await prefs.setString(
      _notesStorageKey,
      jsonEncode([for (final note in merged) note.toJson()]),
    );
    return restored.length;
  } catch (_) {
    return 0;
  }
}

