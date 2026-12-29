import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

bool _desktopWindowStartupConfigured = false;
bool _desktopWindowRevealed = false;
bool _pendingStartupMaximize = false;
bool _pendingRefreshVisibleWindow = false;
Timer? _desktopWindowRevealFallback;

bool shouldUseDesktopWindowMaximized() =>
    Platform.isWindows || Platform.isLinux || Platform.isMacOS;

bool shouldMaximizeStartupWindow(Size displaySize) =>
    displaySize.width <= 1366 && displaySize.height <= 768;

Offset primaryDisplayWindowPosition({
  required Offset displayPosition,
  required Size displaySize,
  required Size windowSize,
}) {
  final x = ((displaySize.width - windowSize.width) / 2)
      .clamp(0.0, double.infinity)
      .toDouble();
  final y = ((displaySize.height - windowSize.height) / 2)
      .clamp(0.0, double.infinity)
      .toDouble();
  return displayPosition + Offset(x, y);
}

Future<bool> configureDesktopWindowStartup() async {
  if (!shouldUseDesktopWindowMaximized()) return false;

  _desktopWindowStartupConfigured = true;
  _desktopWindowRevealed = false;
  _pendingStartupMaximize = false;
  _pendingRefreshVisibleWindow = false;

  await WindowManager.instance.ensureInitialized();
  if (await WindowManager.instance.isVisible()) {
    return !await WindowManager.instance.isMaximized() &&
        !await WindowManager.instance.isFullScreen() &&
        !await WindowManager.instance.isMinimized();
  }

  const windowSize = Size(1459, 866);
  final primaryDisplay = await ScreenRetriever.instance.getPrimaryDisplay();
  final displayPosition = primaryDisplay.visiblePosition ?? Offset.zero;
  final displaySize = primaryDisplay.visibleSize ?? primaryDisplay.size;
  final shouldMaximize = shouldMaximizeStartupWindow(primaryDisplay.size);
  final initialSize = shouldMaximize ? displaySize : windowSize;
  final windowPosition = shouldMaximize
      ? displayPosition
      : primaryDisplayWindowPosition(
          displayPosition: displayPosition,
          displaySize: displaySize,
          windowSize: windowSize,
        );

  // Jangan pakai backgroundColor: Colors.transparent karena window_manager
  // mengaktifkan ACCENT_ENABLE_TRANSPARENTGRADIENT di Windows yang membuat
  // jendela terlihat tembus pandang sebelum frame pertama Flutter tampil.
  await WindowManager.instance.waitUntilReadyToShow(
    WindowOptions(size: initialSize),
  );
  await WindowManager.instance.setAsFrameless();
  await WindowManager.instance.setResizable(false);
  await WindowManager.instance.setPosition(windowPosition);
  // Tunda maximize sampai frame halaman utama selesai digambar agar
  // SC_MAXIMIZE tidak memunculkan jendela kosong lebih awal.
  _pendingStartupMaximize = shouldMaximize;
  return false;
}

void showDesktopWindowAfterFirstFrame({bool refreshVisibleWindow = false}) {
  if (!shouldUseDesktopWindowMaximized()) return;

  _pendingRefreshVisibleWindow = refreshVisibleWindow;
  _desktopWindowRevealFallback?.cancel();
  if (refreshVisibleWindow) {
    revealDesktopWindowAfterLoad();
    return;
  }
  // Pengaman jika proses load awal terlalu lama atau terhenti.
  _desktopWindowRevealFallback = Timer(const Duration(seconds: 3), () {
    revealDesktopWindowAfterLoad();
  });
}

void revealDesktopWindowAfterLoad() {
  if (!_desktopWindowStartupConfigured || _desktopWindowRevealed) return;
  _desktopWindowRevealed = true;
  _desktopWindowRevealFallback?.cancel();
  _desktopWindowRevealFallback = null;

  WidgetsBinding.instance.addPostFrameCallback((_) {
    // Tunggu satu frame tambahan agar permukaan Flutter sudah terkomposisi
    // dengan data halaman utama sebelum jendela ditampilkan.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_pendingRefreshVisibleWindow) {
        final size = await WindowManager.instance.getSize();
        await WindowManager.instance.setSize(size + const Offset(1, 1));
        await WindowManager.instance.setSize(size);
      }
      if (_pendingStartupMaximize) {
        _pendingStartupMaximize = false;
        await WindowManager.instance.maximize();
        await WindowManager.instance.show();
      } else {
        await WindowManager.instance.show();
      }
      await WindowManager.instance.focus();
    });
  });
}
