part of 'main.dart';

class _AndroidScaledViewport extends SingleChildRenderObjectWidget {
  const _AndroidScaledViewport({required this.scale, required super.child});

  final double scale;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderAndroidScaledViewport(scale);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAndroidScaledViewport renderObject,
  ) {
    renderObject.scale = scale;
  }
}

class _RenderAndroidScaledViewport extends RenderProxyBox {
  _RenderAndroidScaledViewport(this._scale);

  double _scale;

  set scale(double value) {
    if (_scale == value) return;
    _scale = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    child?.layout(
      BoxConstraints.tight(Size(size.width / _scale, size.height / _scale)),
      parentUsesSize: true,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    context.pushTransform(
      needsCompositing,
      offset,
      Matrix4.diagonal3Values(_scale, _scale, 1),
      (context, offset) => context.paintChild(child, offset),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return result.addWithPaintTransform(
      transform: Matrix4.diagonal3Values(_scale, _scale, 1),
      position: position,
      hitTest: (result, transformed) =>
          child.hitTest(result, position: transformed),
    );
  }

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    transform.scaleByDouble(_scale, _scale, 1, 1);
  }
}

// Animasi zoom isi aplikasi saat jendela di-maximize / restore. Jendela langsung
// berubah ukuran, lalu isi aplikasi "tumbuh" dari ukuran jendela sebelumnya.
// Zoom dipasang tepat pada frame pertama ukuran baru (tanpa menunggu), jadi
// tidak ada frame isi berukuran penuh yang berkedip lebih dulu.
class _WindowZoom {
  const _WindowZoom({required this.from, required this.maximizing});

  /// Ukuran jendela sebelum berubah.
  final Size from;

  /// true = restore -> maximize (membesar), false = maximize -> restore.
  /// Arah TIDAK boleh ditebak dari lebar jendela: di layar potrait, maximize
  /// justru membuat jendela lebih sempit (lebar 1459 -> lebar layar).
  final bool maximizing;
}

class _WindowZoomAnimation extends StatefulWidget {
  const _WindowZoomAnimation({required this.child});

  final Widget child;

  @override
  State<_WindowZoomAnimation> createState() => _WindowZoomAnimationState();
}

class _WindowZoomAnimationState extends State<_WindowZoomAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _growDuration,
    value: 1,
  );
  // Zoom ini hanya dipakai saat membesar (restore -> maximize). Mengecil
  // dianimasikan native; lihat catatan di build.
  static const _growDuration = Duration(milliseconds: 300);
  static const _growCurve = Curves.easeOutCubic;
  final GlobalKey _contentBoundaryKey = GlobalKey();
  _WindowZoom? _armed;
  Timer? _armTimer;
  Size? _lastSize;
  Size? _fromSize;
  Size? _toSize;
  bool _fresh = false;

  @override
  void initState() {
    super.initState();
    _windowZoomRequest.addListener(_arm);
  }

  // Dipanggil sebelum jendela berubah ukuran; zoom mulai saat ukuran baru
  // benar-benar terlihat di layout.
  void _arm() {
    final request = _windowZoomRequest.value;
    if (request == null) return;
    _armed = request;
    _armTimer?.cancel();
    _armTimer = Timer(const Duration(seconds: 1), () => _armed = null);
  }

  @override
  void dispose() {
    _windowZoomRequest.removeListener(_arm);
    _armTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) => LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final last = _lastSize;
        _lastSize = size;
        final armed = _armed;
        if (armed != null && last != null && last != size) {
          _armed = null;
          _armTimer?.cancel();
          // Maximize maupun restore dianimasikan oleh overlay native
          // (flutter_window.cpp) dengan latar luar transparan sehingga tidak
          // muncul layar biru penuh di belakang jendela yang sedang berubah
          // ukuran.
          _fromSize = null;
          _toSize = null;
          _fresh = false;
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            // Tunggu satu frame lagi supaya frame layout baru pasti sudah
            // sampai di layar sebelum native mengambil foto.
            WidgetsBinding.instance.scheduleFrame();
            await WidgetsBinding.instance.endOfFrame;
            await Future<void>.delayed(const Duration(milliseconds: 40));
            final photo = await _captureContentPhoto();
            await _startNativeShrinkAnimation(photo);
          });
          return _buildScaled(child, 1, 1);
        }
        final from = _fromSize;
        final to = _toSize;
        var scaleX = 1.0;
        var scaleY = 1.0;
        var animating = false;
        if (from != null &&
            to != null &&
            to.width > 0 &&
            to.height > 0 &&
            (_fresh || !_controller.isCompleted)) {
          animating = true;
          final t = _fresh ? 0.0 : _growCurve.transform(_controller.value);
          var startX = from.width / to.width;
          var startY = from.height / to.height;
          // Kalau bentuk jendela lama dan baru sangat beda (misalnya layar
          // potrait), skala X dan Y yang berbeda membuat isi sangat gepeng.
          // Pakai satu skala seragam yang lebih kecil.
          final stretch = startX / startY;
          if (stretch < 0.7 || stretch > 1.43) {
            // Jangan mulai terlalu kecil: area yang berubah makin luas, makin
            // berat digambar, dan gerakannya terlihat terlalu dramatis.
            final uniform = (startX < startY ? startX : startY)
                .clamp(0.75, 1.0)
                .toDouble();
            startX = uniform;
            startY = uniform;
          }
          scaleX = startX + (1 - startX) * t;
          scaleY = startY + (1 - startY) * t;
        }
        return _buildScaled(child, scaleX, scaleY, animating: animating);
      },
    ),
  );

  // Foto isi aplikasi pada ukuran saat ini, digambar langsung oleh Flutter
  // (bukan tangkapan layar), dalam piksel fisik jendela.
  Future<Map<String, Object>?> _captureContentPhoto() async {
    try {
      final boundary = _contentBoundaryKey.currentContext?.findRenderObject();
      if (!mounted || boundary is! RenderRepaintBoundary) return null;
      final ratio = MediaQuery.devicePixelRatioOf(context);
      final image = await boundary.toImage(pixelRatio: ratio);
      final width = image.width;
      final height = image.height;
      final data = await image.toByteData(format: ImageByteFormat.rawRgba);
      image.dispose();
      if (data == null || width <= 0 || height <= 0) return null;
      return {
        'width': width,
        'height': height,
        'pixels': data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        ),
      };
    } catch (error) {
      debugPrint('Could not capture window content photo: $error');
      return null;
    }
  }

  // Struktur widget selalu sama (tidak berganti saat animasi mulai atau
  // selesai) supaya isi aplikasi tidak dibangun ulang.
  Widget _buildScaled(
    Widget? child,
    double scaleX,
    double scaleY, {
    bool animating = false,
  }) => ColoredBox(
    color: const Color(0xffc8e0e8),
    child: ClipRect(
      child: Transform(
        transform: Matrix4.identity()..scaleByDouble(scaleX, scaleY, 1, 1),
        alignment: Alignment.center,
        // Selama zoom, isi aplikasi digambar sekali lalu diskala sebagai
        // gambar (murah), bukan digambar ulang di setiap frame. Setelah zoom
        // selesai kembali normal supaya teks tajam dan tidak ada lapisan
        // tambahan yang terus dirender.
        filterQuality: animating ? FilterQuality.low : null,
        // RepaintBoundary: isi aplikasi tidak perlu di-paint ulang oleh Dart
        // di setiap frame zoom; hanya matriksnya yang berubah.
        child: RepaintBoundary(key: _contentBoundaryKey, child: child),
      ),
    ),
  );
}

class _MacTrafficLights extends StatelessWidget {
  const _MacTrafficLights({
    required this.onMinimize,
    required this.onToggleMaximize,
  });

  final Future<void> Function() onMinimize;
  final Future<void> Function() onToggleMaximize;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _WindowControlButton(
        color: const Color(0xfffa6058),
        icon: Icons.close,
        onPressed: () async => WindowManager.instance.close(),
      ),
      const SizedBox(width: 8),
      _WindowControlButton(
        color: const Color(0xfff5bd4f),
        icon: Icons.remove,
        onPressed: onMinimize,
      ),
      const SizedBox(width: 8),
      _WindowControlButton(
        color: const Color(0xff35c85a),
        icon: Icons.open_in_full,
        onPressed: onToggleMaximize,
      ),
    ],
  );
}

class _WindowControlButton extends StatefulWidget {
  const _WindowControlButton({
    required this.color,
    required this.icon,
    required this.onPressed,
  });

  final Color color;
  final IconData icon;
  final Future<void> Function() onPressed;

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _hovered = false;
  bool _pressed = false;

  bool _safeSetState(VoidCallback callback) {
    if (!mounted) return false;
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox && !renderObject.hasSize) return false;
    setState(callback);
    return true;
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) {
      if (!_safeSetState(() => _hovered = true)) return;
    },
    onExit: (_) {
      if (!_safeSetState(() {
        _hovered = false;
        _pressed = false;
      })) {
        return;
      }
    },
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => widget.onPressed(),
        onTapDown: (_) {
          if (!_safeSetState(() => _pressed = true)) return;
        },
        onTapUp: (_) {
          if (!_safeSetState(() => _pressed = false)) return;
        },
        onTapCancel: () {
          if (!_safeSetState(() => _pressed = false)) return;
        },
        borderRadius: BorderRadius.circular(99),
        child: SizedBox(
          width: 23,
          height: 23,
          child: Center(
            child: AnimatedScale(
              scale: _pressed
                  ? 1.25
                  : _hovered
                  ? 1.12
                  : 1,
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutBack,
              child: Container(
                width: 19,
                height: 19,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: .4)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: AnimatedOpacity(
                  opacity: _hovered ? 1 : 0,
                  duration: const Duration(milliseconds: 100),
                  child: Icon(
                    widget.icon,
                    size: 10,
                    color: const Color(0x99000000),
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
