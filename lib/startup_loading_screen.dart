part of 'main.dart';

class _StartupLoadingScreen extends StatefulWidget {
  const _StartupLoadingScreen();

  @override
  State<_StartupLoadingScreen> createState() => _StartupLoadingScreenState();
}

class _StartupLoadingScreenState extends State<_StartupLoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5200),
  )..repeat();

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const ValueKey('app-startup-loading'),
    body: AnimatedBuilder(
      animation: _animationController,
      builder: (context, _) => CustomPaint(
        painter: _LiquidLoadingPainter(_animationController.value),
        child: SizedBox.expand(
          child: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 92,
                    height: 92,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .24),
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .45),
                        width: .8,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(21),
                      child: Image.asset(
                        'assets/images/pocketr_app_icon.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const AppText(
                    'PocketR',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _LiquidLoadingPainter extends CustomPainter {
  const _LiquidLoadingPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final background = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xfff5fbff), Color(0xffdff1fa), Color(0xffc9e8f5)],
      ).createShader(bounds);
    canvas.drawRect(bounds, background);

    canvas.saveLayer(
      bounds,
      Paint()..imageFilter = ImageFilter.blur(sigmaX: 34, sigmaY: 34),
    );
    final phase = progress * math.pi * 2;
    final shift = math.sin(phase) * size.height * .045;
    final upperWave = Path()
      ..moveTo(-size.width * .12, size.height * .17 + shift)
      ..cubicTo(
        size.width * .2,
        size.height * .02 + shift,
        size.width * .3,
        size.height * .42 + shift,
        size.width * .62,
        size.height * .2 + shift,
      )
      ..cubicTo(
        size.width * .82,
        size.height * .06 + shift,
        size.width,
        size.height * .11 + shift,
        size.width * 1.12,
        size.height * .24 + shift,
      )
      ..lineTo(size.width * 1.12, -size.height * .12)
      ..lineTo(-size.width * .12, -size.height * .12)
      ..close();
    final lowerWave = Path()
      ..moveTo(-size.width * .12, size.height * .8 - shift)
      ..cubicTo(
        size.width * .18,
        size.height * .62 - shift,
        size.width * .4,
        size.height * .98 - shift,
        size.width * .72,
        size.height * .78 - shift,
      )
      ..cubicTo(
        size.width * .92,
        size.height * .64 - shift,
        size.width * 1.04,
        size.height * .72 - shift,
        size.width * 1.12,
        size.height * .8 - shift,
      )
      ..lineTo(size.width * 1.12, size.height * 1.12)
      ..lineTo(-size.width * .12, size.height * 1.12)
      ..close();
    canvas.drawPath(
      upperWave,
      Paint()..color = const Color(0xff9bd7ed).withValues(alpha: .52),
    );
    canvas.drawPath(
      lowerWave,
      Paint()..color = const Color(0xff79bce6).withValues(alpha: .38),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LiquidLoadingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
