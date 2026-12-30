part of 'main.dart';

// Desktop: tekan Enter di kolom isian = klik tombol "Simpan" di dialog.
class _EnterToSave extends StatelessWidget {
  const _EnterToSave({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Platform.isAndroid || Platform.isIOS) return child;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final key = event.logicalKey;
        if (key != LogicalKeyboardKey.enter &&
            key != LogicalKeyboardKey.numpadEnter) {
          return KeyEventResult.ignored;
        }
        // Hanya jalan kalau kursor ada di kolom isian satu baris.
        final editable = FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>();
        if (editable == null || editable.maxLines != 1) {
          return KeyEventResult.ignored;
        }
        final onPressed = _findSaveButton(node.context)?.onPressed;
        if (onPressed == null) return KeyEventResult.ignored;
        onPressed();
        return KeyEventResult.handled;
      },
      child: child,
    );
  }

  _ImportDialogPill? _findSaveButton(BuildContext? context) {
    if (context == null) return null;
    _ImportDialogPill? found;
    void visit(Element element) {
      if (found != null) return;
      final widget = element.widget;
      if (widget is _ImportDialogPill &&
          (widget.label == 'Simpan' || widget.label == 'Simpan perubahan')) {
        found = widget;
        return;
      }
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    return found;
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: [BoxShadow(color: color, blurRadius: size * .5)],
      ),
    ),
  );
}

class _FrostedSurface extends StatelessWidget {
  const _FrostedSurface({
    required this.child,
    required this.borderRadius,
    this.tintColor = Colors.white,
    this.tintOpacity = .38,
    this.padding = EdgeInsets.zero,
    this.shadow = true,
    this.prominentShadow = false,
    this.blurSigma = 20,
    this.backdropBlur = true,
    this.backgroundGradient,
    this.directBackdropBlur = false,
    this.shadowOpacity = 1,
    this.edgeOpacity = 1,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color tintColor;
  final double tintOpacity;
  final EdgeInsetsGeometry padding;
  final bool shadow;
  final bool prominentShadow;
  final double blurSigma;
  final bool backdropBlur;
  final Gradient? backgroundGradient;
  final bool directBackdropBlur;
  final double shadowOpacity;
  final double edgeOpacity;

  @override
  Widget build(BuildContext context) {
    final radius = Platform.isAndroid
        ? BorderRadius.lerp(BorderRadius.zero, borderRadius, .95)!
        : borderRadius;
    final shouldBlur =
        backdropBlur && (tintOpacity < .95 || backgroundGradient != null);
    final shadowAlpha = shadowOpacity.clamp(0.0, 1.0);
    final edgeAlpha = edgeOpacity.clamp(0.0, 1.0);
    final surface = Container(
      padding: Platform.isAndroid ? padding * .92 : padding,
      decoration: BoxDecoration(
        color: backgroundGradient == null
            ? tintColor.withValues(alpha: tintOpacity)
            : null,
        gradient: backgroundGradient,
        borderRadius: radius,
      ),
      child: child,
    );
    return Container(
      margin: Platform.isAndroid ? const EdgeInsets.all(2) : EdgeInsets.zero,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadow && shadowAlpha > 0
            ? prominentShadow
                  ? [
                      BoxShadow(
                        color: const Color(0x3021425b).withValues(
                          alpha: (0x30 / 255) * shadowAlpha,
                        ),
                        blurRadius: 30,
                        offset: const Offset(0, 12),
                      ),
                      BoxShadow(
                        color: const Color(0x263da8cf).withValues(
                          alpha: (0x26 / 255) * shadowAlpha,
                        ),
                        blurRadius: 22,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: const Color(0x1f21425b).withValues(
                          alpha: (0x1f / 255) * shadowAlpha,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, 7),
                      ),
                    ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            directBackdropBlur && shouldBlur
                ? BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: blurSigma,
                      sigmaY: blurSigma,
                    ),
                    child: surface,
                  )
                : _windowAwareBlur(
                    sigmaX: blurSigma,
                    enabled: shouldBlur,
                    child: surface,
                  ),
            if (edgeAlpha > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _GlassEdgePainter(
                      borderRadius: radius,
                      opacity: edgeAlpha,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GlassEdgePainter extends CustomPainter {
  const _GlassEdgePainter({required this.borderRadius, this.opacity = 1});

  final BorderRadius borderRadius;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1 || size.height <= 1 || opacity <= 0) return;
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0x99ffffff).withValues(alpha: (0x99 / 255) * opacity),
          const Color(0x4dffffff).withValues(alpha: (0x4d / 255) * opacity),
          const Color(0x3372c8ed).withValues(alpha: (0x33 / 255) * opacity),
          const Color(0x1affffff).withValues(alpha: (0x1a / 255) * opacity),
        ],
        stops: const [0, .28, .72, 1],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawRRect(borderRadius.toRRect(rect.deflate(.5)), paint);
  }

  @override
  bool shouldRepaint(_GlassEdgePainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.opacity != opacity;
}

class _DashedDivider extends StatelessWidget {
  const _DashedDivider();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 1,
    width: double.infinity,
    child: CustomPaint(
      painter: _DashedLinePainter(color: _ink.withValues(alpha: .14)),
    ),
  );
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset((x + 3.5).clamp(0.0, size.width), size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _SlideUpEntranceOrder {
  int _generation = 0;
  bool _scheduled = false;
  final List<(double, double, void Function(Duration))> _cards = [];

  void reset() {
    _generation++;
    _scheduled = false;
    _cards.clear();
  }

  void register(GlobalKey key, void Function(Duration delay) start) {
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (generation != _generation) return;
      final renderObject = key.currentContext?.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.hasSize) return;
      final position = renderObject.localToGlobal(Offset.zero);
      _cards.add((position.dy, position.dx, start));
      if (_scheduled) return;
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (generation != _generation) return;
        _cards.sort((a, b) {
          final vertical = a.$1.compareTo(b.$1);
          return vertical != 0 ? vertical : a.$2.compareTo(b.$2);
        });
        var row = -1;
        var rowTop = 0.0;
        for (final card in _cards) {
          if (row < 0 || (card.$1 - rowTop).abs() > 20) {
            row++;
            rowTop = card.$1;
          }
          card.$3(
            Duration(
              milliseconds:
                  row.clamp(0, _slideUpMaxStaggerRows) *
                  _slideUpStaggerMilliseconds,
            ),
          );
        }
        _cards.clear();
      });
    });
  }
}

/// Canonical entrance for cards and pills; reuse this for consistent slide-up.
class _SlideUpEntrance extends StatefulWidget {
  const _SlideUpEntrance({required this.child, required this.order});

  final Widget child;
  final _SlideUpEntranceOrder order;

  @override
  State<_SlideUpEntrance> createState() => _SlideUpEntranceState();
}

class _SlideUpEntranceState extends State<_SlideUpEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _position;
  final GlobalKey _positionKey = GlobalKey();
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _slideUpDuration);
    final transition = CurvedAnimation(
      parent: _controller,
      curve: _slideUpCurve,
    );
    _position = Tween<Offset>(
      begin: const Offset(0, _slideUpDistance),
      end: Offset.zero,
    ).animate(transition);
    widget.order.register(_positionKey, (delay) {
      _delayTimer = Timer(delay, () {
        if (mounted) _controller.forward();
      });
    });
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _position,
    child: KeyedSubtree(key: _positionKey, child: widget.child),
    builder: (context, child) =>
        Transform.translate(offset: _position.value, child: child),
  );
}

class _RowIconActionButton extends StatelessWidget {
  const _RowIconActionButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.danger = false,
    this.size = 32,
    this.iconSize = 16,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool danger;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final fg = danger ? const Color(0xffd94e56) : _blue;
    final hoverBg = danger
        ? const Color(0xfffbe7e9).withValues(alpha: .88)
        : Colors.white.withValues(alpha: .35);
    return Tooltip(
      message: localizeAppText(tooltip),
      child: _ButtonPop(
        child: SizedBox(
          width: size,
          height: size,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: .68),
                  Colors.white.withValues(alpha: .36),
                ],
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1421425b),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                hoverColor: hoverBg,
                splashColor: fg.withValues(alpha: .16),
                onTap: onPressed,
                child: Center(
                  child: Icon(icon, size: iconSize, color: fg),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TableRowHover extends StatefulWidget {
  const _TableRowHover({required this.child});

  final Widget child;

  @override
  State<_TableRowHover> createState() => _TableRowHoverState();
}

class _TableRowHoverState extends State<_TableRowHover> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (Platform.isAndroid || Platform.isIOS) return widget.child;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _hovered
              ? const Color(0xff16242f).withValues(alpha: .045)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: widget.child,
      ),
    );
  }
}

class _ButtonPop extends StatefulWidget {
  const _ButtonPop({
    required this.child,
    this.enabled = true,
    this.intensity = 1,
    this.normalizeScaleByWidth = false,
    this.animateHoverScale = true,
    this.animatePressScale = true,
    this.onHoverChanged,
  });

  final Widget child;
  final bool enabled;
  final double intensity;
  final bool normalizeScaleByWidth;
  final bool animateHoverScale;
  final bool animatePressScale;
  final ValueChanged<bool>? onHoverChanged;

  @override
  State<_ButtonPop> createState() => _ButtonPopState();
}

class _ButtonPopState extends State<_ButtonPop> {
  bool _hovered = false;
  bool _pressed = false;

  bool _hasUsableSize() {
    final renderObject = context.findRenderObject();
    return renderObject is RenderBox &&
        renderObject.hasSize &&
        !renderObject.size.isEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final intensity = widget.intensity.clamp(.6, 1.15).toDouble();
    return MouseRegion(
      onEnter: (_) {
        if (!widget.enabled || !mounted || !_hasUsableSize()) return;
        setState(() => _hovered = true);
        widget.onHoverChanged?.call(true);
      },
      onExit: (_) {
        if (!mounted) return;
        final renderObject = context.findRenderObject();
        if (renderObject is RenderBox && !renderObject.hasSize) return;
        setState(() {
          _hovered = false;
          _pressed = false;
        });
        widget.onHoverChanged?.call(false);
      },
      child: Listener(
        onPointerDown: widget.enabled
            ? (_) {
                if (!mounted || !_hasUsableSize()) return;
                setState(() => _pressed = true);
              }
            : null,
        onPointerUp: widget.enabled
            ? (_) {
                if (!mounted) return;
                setState(() => _pressed = false);
              }
            : null,
        onPointerCancel: widget.enabled
            ? (_) {
                if (!mounted) return;
                setState(() => _pressed = false);
              }
            : null,
        child: AnimatedScale(
          scale: !widget.enabled
              ? 1
              : _pressed
              ? widget.animatePressScale
                    ? 1 - (.04 * intensity)
                    : 1
              : _hovered && widget.animateHoverScale
              ? 1 + (.04 * intensity)
              : 1,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
      ),
    );
  }
}

class _PopIconButton extends StatefulWidget {
  const _PopIconButton({
    required this.onPressed,
    required this.icon,
    this.tooltip,
    this.style,
    this.padding,
    this.constraints,
    this.visualDensity,
    this.buttonKey,
  });

  final VoidCallback? onPressed;
  final Widget icon;
  final String? tooltip;
  final ButtonStyle? style;
  final EdgeInsetsGeometry? padding;
  final BoxConstraints? constraints;
  final VisualDensity? visualDensity;
  final Key? buttonKey;

  @override
  State<_PopIconButton> createState() => _PopIconButtonState();
}

class _PopIconButtonState extends State<_PopIconButton> {
  bool _hovered = false;
  bool _pressed = false;

  IconData? get _iconData {
    final child = widget.icon is Center
        ? (widget.icon as Center).child
        : widget.icon;
    return child is Icon ? child.icon : null;
  }

  bool get _isCloseIcon {
    const closeIcons = <IconData>[
      Icons.close,
      Icons.close_rounded,
      Icons.close_sharp,
    ];
    return closeIcons.contains(_iconData);
  }

  Offset get _hoverOffset {
    const leftIcons = <IconData>[
      Icons.chevron_left,
      Icons.chevron_left_rounded,
      Icons.arrow_back,
      Icons.arrow_back_rounded,
      Icons.navigate_before,
    ];
    const rightIcons = <IconData>[
      Icons.chevron_right,
      Icons.chevron_right_rounded,
      Icons.arrow_forward,
      Icons.arrow_forward_rounded,
      Icons.navigate_next,
    ];
    if (leftIcons.contains(_iconData)) return const Offset(-.08, 0);
    if (rightIcons.contains(_iconData)) return const Offset(.08, 0);
    return Offset.zero;
  }

  double get _hoverTurns => _isCloseIcon ? .025 : 0;

  Widget _resolveIcon() {
    if (!_isCloseIcon) return widget.icon;
    final raw = widget.icon is Center
        ? (widget.icon as Center).child
        : widget.icon;
    if (raw is Icon) {
      final whiteIcon = Icon(
        raw.icon,
        size: raw.size,
        color: Colors.white,
        semanticLabel: raw.semanticLabel,
      );
      return widget.icon is Center ? Center(child: whiteIcon) : whiteIcon;
    }
    return widget.icon;
  }

  ButtonStyle? _resolveStyle() {
    if (!_isCloseIcon) return widget.style;
    final bgColor = _pressed
        ? const Color(0xffd24e52)
        : _hovered
        ? const Color(0xffe05c60)
        : const Color(0xffe86c6f);
    final elevation = _pressed ? 0.5 : (_hovered ? 3.5 : 2.0);
    const shadowColor = Color(0x40e05c60);
    final base = widget.style;
    final override = ButtonStyle(
      backgroundColor: WidgetStatePropertyAll(bgColor),
      foregroundColor: const WidgetStatePropertyAll(Colors.white),
      elevation: WidgetStatePropertyAll(elevation),
      shadowColor: const WidgetStatePropertyAll(shadowColor),
      shape: const WidgetStatePropertyAll(CircleBorder()),
    );
    return base == null
        ? override
        : base.copyWith(
            backgroundColor: WidgetStatePropertyAll(bgColor),
            foregroundColor: const WidgetStatePropertyAll(Colors.white),
            elevation: WidgetStatePropertyAll(elevation),
            shadowColor: const WidgetStatePropertyAll(shadowColor),
            shape: const WidgetStatePropertyAll(CircleBorder()),
          );
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) {
      if (widget.onPressed == null) return;
      setState(() => _hovered = true);
    },
    onExit: (_) => setState(() {
      _hovered = false;
      _pressed = false;
    }),
    child: Listener(
      onPointerDown: widget.onPressed == null
          ? null
          : (_) => setState(() => _pressed = true),
      onPointerUp: widget.onPressed == null
          ? null
          : (_) => setState(() => _pressed = false),
      onPointerCancel: widget.onPressed == null
          ? null
          : (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed
            ? .96
            : _hovered
            ? 1.04
            : 1,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: IconButton(
          key: widget.buttonKey,
          onPressed: widget.onPressed,
          icon: AnimatedSlide(
            offset: _hovered ? _hoverOffset : Offset.zero,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: AnimatedRotation(
              turns: _hovered ? _hoverTurns : 0,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: _resolveIcon(),
            ),
          ),
          tooltip: widget.tooltip == null
              ? null
              : localizeAppText(widget.tooltip!),
          style: _resolveStyle(),
          padding: widget.padding,
          constraints: widget.constraints,
          visualDensity: widget.visualDensity,
        ),
      ),
    ),
  );
}

class _PopTextButton extends StatelessWidget {
  const _PopTextButton({required this.onPressed, required this.child});

  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => _ButtonPop(
    enabled: onPressed != null,
    child: TextButton(onPressed: onPressed, child: child),
  );
}

class _PopFilledButton extends StatelessWidget {
  const _PopFilledButton({
    required this.onPressed,
    required this.child,
    this.style,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) => _ButtonPop(
    enabled: onPressed != null,
    child: FilledButton(onPressed: onPressed, style: style, child: child),
  );
}

class _LiquidIconBadge extends StatelessWidget {
  const _LiquidIconBadge({
    required this.icon,
    required this.size,
    required this.iconSize,
  });

  final IconData icon;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: ClipOval(
      child: _windowAwareBlur(
        sigmaX: 10,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: .68),
                Colors.white.withValues(alpha: .36),
              ],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1421425b),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Icon(icon, size: iconSize, color: const Color(0xff2d4656)),
          ),
        ),
      ),
    ),
  );
}

class _PocketRActionButton extends StatefulWidget {
  const _PocketRActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.blue = false,
    this.danger = false,
    this.foregroundColor,
    this.labelOffset = -4,
    this.fixedWidth,
    this.compact = false,
    this.expand = false,
    this.height, // baru: tinggi tombol (kosong = ukuran biasa)
  });

  final IconData? icon;
  final String label;
  final VoidCallback onPressed;
  final bool blue;
  final bool danger;
  final Color? foregroundColor;
  final double labelOffset;
  final double? fixedWidth;
  final bool compact;
  final bool expand;
  final double? height;

  @override
  State<_PocketRActionButton> createState() => _PocketRActionButtonState();
}

class _PocketRActionButtonState extends State<_PocketRActionButton> {
  @override
  Widget build(BuildContext context) => _ButtonPop(
    child: _PillFocusIndicator(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          boxShadow: [
            BoxShadow(
              color: widget.blue
                  ? _blue.withValues(alpha: .2)
                  : const Color(0x1421425b),
              blurRadius: widget.blue ? 16 : 12,
              offset: const Offset(0, 4),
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
                  colors: widget.blue
                      ? [
                          const Color(0xff75bdff).withValues(alpha: .82),
                          const Color(0xff378eea).withValues(alpha: .76),
                          const Color(0xff2478e5).withValues(alpha: .8),
                        ]
                      : widget.danger
                      ? [const Color(0xfff06f68), const Color(0xffdc4b45)]
                      : [
                          Colors.white.withValues(alpha: .62),
                          const Color(0xfff5faff).withValues(alpha: .58),
                        ],
                ),
                border: widget.blue || widget.danger
                    ? null
                    : Border.all(color: Colors.white.withValues(alpha: .62)),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(99),
                  splashFactory: NoSplash.splashFactory,
                  overlayColor: const WidgetStatePropertyAll(
                    Colors.transparent,
                  ),
                  onTap: widget.onPressed,
                  child: SizedBox(
                    width: widget.expand ? double.infinity : widget.fixedWidth,
                    height: widget.height ?? (widget.compact ? 30 : 36),
                    child: Center(
                      widthFactor: 1,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.compact ? 11 : 13,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (widget.icon != null) ...[
                                Icon(
                                  widget.icon,
                                  size: widget.height == null ? 17 : 20,
                                  color:
                                      widget.foregroundColor ??
                                      (widget.blue || widget.danger
                                          ? Colors.white
                                          : _blue),
                                ),
                                const SizedBox(width: 7),
                              ],
                              Transform.translate(
                                offset: Offset(0, widget.labelOffset),
                                child: AppText(
                                  widget.label,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color:
                                        widget.foregroundColor ??
                                        (widget.blue || widget.danger
                                            ? Colors.white
                                            : _ink),
                                    fontSize: widget.compact
                                        ? 11
                                        : (widget.height == null ? 12 : 14),
                                    fontWeight: widget.compact
                                        ? FontWeight.w600
                                        : FontWeight.w700,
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
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SubmenuGlassStyle {
  const _SubmenuGlassStyle({
    required this.backgroundColor,
    required this.backgroundOpacity,
    required this.selectionColor,
    required this.selectionOpacity,
    required this.borderColor,
    required this.borderOpacity,
    required this.backgroundBlur,
    required this.selectionBlur,
    required this.borderRadius,
    required this.trackShadow,
    required this.selectionShadow,
  });

  final Color backgroundColor;
  final double backgroundOpacity;
  final Color selectionColor;
  final double selectionOpacity;
  final Color borderColor;
  final double borderOpacity;
  final double backgroundBlur;
  final double selectionBlur;
  final double borderRadius;
  final BoxShadow trackShadow;
  final BoxShadow selectionShadow;
}

class _LiquidGlassTabBar extends StatelessWidget {
  const _LiquidGlassTabBar({
    required this.tabs,
    required this.selectedValue,
    required this.onSelected,
    this.equalWidths = false,
  });

  final List<(String, String)> tabs;
  final String selectedValue;
  final ValueChanged<String> onSelected;
  final bool equalWidths;

  @override
  Widget build(BuildContext context) {
    final style = _submenuGlassStyle;
    final tabs = this.tabs;
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    final measuredWidths = [
      for (final tab in tabs)
        (TextPainter(
              text: TextSpan(
                text: tab.$2,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              textDirection: textDirection,
              textScaler: textScaler,
            )..layout()).width +
            28,
    ];
    final widths = equalWidths
        ? List<double>.filled(
            measuredWidths.length,
            measuredWidths.reduce((a, b) => a > b ? a : b),
          )
        : measuredWidths;
    final totalWidth = widths.fold<double>(0, (sum, width) => sum + width);
    final selectedIndex = tabs.indexWhere((tab) => tab.$1 == selectedValue);
    var selectedLeft = 3.0;
    if (selectedIndex > 0) {
      for (var index = 0; index < selectedIndex; index++) {
        selectedLeft += widths[index];
      }
    }
    final selectedWidth = selectedIndex < 0 ? 0.0 : widths[selectedIndex];

    // Viewport diberi ruang ekstra agar bayangan tab tidak terpotong.
    return ClipRect(
      clipper: const _TabShadowClipper(),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: SizedBox(
          width: totalWidth + 6,
          height: 38,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(style.borderRadius),
              boxShadow: [style.trackShadow],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(style.borderRadius),
              child: _windowAwareBlur(
                sigmaX: style.backgroundBlur,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(style.borderRadius),
                    color: style.backgroundColor.withValues(
                      alpha: style.backgroundOpacity,
                    ),
                    border: Border.all(
                      color: style.borderColor.withValues(
                        alpha: style.borderOpacity,
                      ),
                    ),
                  ),
                  child: Stack(
                    children: [
                      if (selectedIndex >= 0)
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 480),
                          curve: Curves.easeInOutCubicEmphasized,
                          left: selectedLeft,
                          top: 3,
                          bottom: 3,
                          width: selectedWidth,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              style.borderRadius,
                            ),
                            child: _windowAwareBlur(
                              sigmaX: style.selectionBlur,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    style.borderRadius,
                                  ),
                                  color: style.selectionColor.withValues(
                                    alpha: style.selectionOpacity,
                                  ),
                                  border: Border.all(
                                    color: style.borderColor.withValues(
                                      alpha: style.borderOpacity,
                                    ),
                                  ),
                                  boxShadow: [style.selectionShadow],
                                ),
                              ),
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Row(
                          children: [
                            for (var index = 0; index < tabs.length; index++)
                              SizedBox(
                                width: widths[index],
                                height: double.infinity,
                                child: Material(
                                  color: Colors.transparent,
                                  child: _PillFocusIndicator(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(99),
                                      splashFactory: NoSplash.splashFactory,
                                      overlayColor:
                                          const WidgetStatePropertyAll(
                                            Colors.transparent,
                                          ),
                                      onTap: () => onSelected(tabs[index].$1),
                                      child: Align(
                                        alignment: Alignment.center,
                                        child: Transform.translate(
                                          offset: const Offset(0, -1),
                                          child: SizedBox(
                                            width: double.infinity,
                                            child: AppText(
                                              tabs[index].$2,
                                              maxLines: 1,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: const Color(0xff172d39),
                                                fontSize: 12,
                                                fontWeight:
                                                    selectedIndex == index
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                              ),
                                            ),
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
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabShadowClipper extends CustomClipper<Rect> {
  const _TabShadowClipper();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-10, -10, size.width + 10, size.height + 22);

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}

class _Kpi {
  const _Kpi(
    this.title,
    this.value,
    this.detail,
    this.icon,
    this.color, {
    this.valueColor,
  });
  final String title;
  final String value;
  final String detail;
  final IconData icon;
  final Color color;
  final Color? valueColor;
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.title,
    required this.detail,
    this.centerTitle = false,
  });
  final String title;
  final String detail;
  final bool centerTitle;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.symmetric(
      vertical: centerTitle ? 16 : 22,
      horizontal: 12,
    ),
    decoration: BoxDecoration(
      border: Border.all(
        color: _ink.withValues(alpha: .13),
        style: BorderStyle.solid,
      ),
      borderRadius: BorderRadius.circular(17),
      color: Colors.white.withValues(alpha: .2),
    ),
    child: Column(
      children: [
        AppText(
          title,
          textAlign: centerTitle ? TextAlign.center : TextAlign.start,
          style: TextStyle(
            color: _ink,
            fontSize: centerTitle ? 13.5 : null,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        AppText(
          detail,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _muted),
        ),
      ],
    ),
  );
}

class _ScrollHandoff extends StatefulWidget {
  const _ScrollHandoff({required this.child});

  final Widget child;

  @override
  State<_ScrollHandoff> createState() => _ScrollHandoffState();
}

class _ScrollHandoffState extends State<_ScrollHandoff> {
  Drag? _pageDrag;

  @override
  void dispose() {
    _pageDrag?.cancel();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (position == null) return false;

    if (n is OverscrollNotification && n.dragDetails != null) {
      _pageDrag ??= position.drag(DragStartDetails(), () => _pageDrag = null);
      _pageDrag?.update(
        DragUpdateDetails(
          globalPosition: Offset.zero,
          delta: Offset(0, -n.overscroll),
          primaryDelta: -n.overscroll,
        ),
      );
    } else if (n is OverscrollNotification &&
        n.velocity != 0 &&
        position is ScrollPositionWithSingleContext) {
      position.goBallistic(n.velocity);
    } else if (n is ScrollUpdateNotification && _pageDrag != null) {
      _endPageDrag(0);
    } else if (n is ScrollEndNotification && _pageDrag != null) {
      _endPageDrag(n.dragDetails?.primaryVelocity ?? 0);
    }
    return false;
  }

  void _endPageDrag(double velocity) {
    final drag = _pageDrag;
    _pageDrag = null;
    drag?.end(
      DragEndDetails(
        velocity: Velocity(pixelsPerSecond: Offset(0, velocity)),
        primaryVelocity: velocity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: widget.child,
      );
}

class _PillFocusIndicator extends StatefulWidget {
  const _PillFocusIndicator({required this.child});

  final Widget child;

  @override
  State<_PillFocusIndicator> createState() => _PillFocusIndicatorState();
}

class _PillFocusIndicatorState extends State<_PillFocusIndicator> {
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(canRequestFocus: false, skipTraversal: true)
      ..addListener(_handleFocusChange);
  }

  void _handleFocusChange() => setState(() {});

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focusNode,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: _focusNode.hasFocus ? _blue : Colors.transparent,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _LiquidInputSurface extends StatefulWidget {
  const _LiquidInputSurface({
    required this.child,
    required this.showBorder,
    required this.minHeight,
    required this.verticalPadding,
    required this.inputTextOffset,
  });

  final Widget child;
  final bool showBorder;
  final double minHeight;
  final double verticalPadding;
  final double inputTextOffset;

  @override
  State<_LiquidInputSurface> createState() => _LiquidInputSurfaceState();
}

class _LiquidInputSurfaceState extends State<_LiquidInputSurface> {
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(canRequestFocus: false, skipTraversal: true)
      ..addListener(_handleFocusChange);
  }

  void _handleFocusChange() => setState(() {});

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focusNode,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radius.circular(99)),
        boxShadow: [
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
              border: Border.all(
                color: _focusNode.hasFocus
                    ? _blue
                    : widget.showBorder
                    ? Colors.white.withValues(alpha: .48)
                    : Colors.transparent,
                width: _focusNode.hasFocus ? 1.5 : 1,
              ),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: widget.minHeight),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: widget.verticalPadding,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: widget.inputTextOffset == 0
                      ? widget.child
                      : _offsetInputText(widget.child, widget.inputTextOffset),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Animasi menu dropdown: panel kaca menggulir halus ke bawah (atau ke atas
/// untuk dropUp) langsung dari sisi tombol, tanpa distorsi teks.
class _GlassMenuReveal extends StatelessWidget {
  const _GlassMenuReveal({
    required this.animation,
    required this.height,
    required this.child,
    this.dropUp = false,
  });

  final Animation<double> animation;
  final double height;
  final Widget child;
  final bool dropUp;

  @override
  Widget build(BuildContext context) {
    final roll = CurvedAnimation(
      parent: animation,
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
      // Di mode reverse Flutter menghitung 1 - reverseCurve(1 - t), jadi
      // easeOutCubic langsung merespons saat ditutup dan berhenti lembut.
      reverseCurve: Curves.easeOutCubic,
    );
    final contentFade = CurvedAnimation(
      parent: animation,
      curve: const Interval(.06, .72, curve: Curves.easeOut),
      reverseCurve: const Interval(0, .65, curve: Curves.easeOut),
    );
    final alignment = dropUp ? Alignment.bottomCenter : Alignment.topCenter;
    return SizedBox(
      height: height,
      child: AnimatedBuilder(
        animation: roll,
        child: FadeTransition(
          opacity: contentFade,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _smoothScroll(reverse: dropUp, child: child),
          ),
        ),
        builder: (context, content) {
          final progress = roll.value.clamp(0.0, 1.0);
          if (progress <= 0.001) {
            return const SizedBox.shrink();
          }
          // Redam tepi, tint, blur, dan bayangan hanya saat tinggi mendekati 0
          // supaya tidak ada pop kotak tipis di frame awal/akhir.
          final chromeFade = (progress / 0.25).clamp(0.0, 1.0);
          return Align(
            alignment: alignment,
            child: SizedBox(
              width: double.infinity,
              height: height * progress,
              child: _FrostedSurface(
                borderRadius: BorderRadius.circular(14),
                tintColor: _popupTintColor,
                tintOpacity: .62 * chromeFade,
                directBackdropBlur: true,
                blurSigma: (18 * chromeFade).clamp(0.01, 18.0),
                shadowOpacity: chromeFade,
                edgeOpacity: chromeFade,
                child: ClipRect(
                  child: OverflowBox(
                    minHeight: height,
                    maxHeight: height,
                    alignment: alignment,
                    child: content!,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FrostedDropdownOption extends StatelessWidget {
  const _FrostedDropdownOption({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          borderRadius: BorderRadius.circular(10),
          hoverColor: Colors.white.withValues(alpha: .48),
          splashColor: Colors.white.withValues(alpha: .3),
          onTap: onTap,
          child: SizedBox(
            width: double.infinity,
            height: 40,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: AppText.raw(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _ink, fontSize: 13),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _GroupedIntegerInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final formatted = _formatAmountInput(newValue.text);
    if (!newValue.selection.isValid) {
      return TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }

    int formattedOffset(int originalOffset) {
      final safeOffset = originalOffset.clamp(0, newValue.text.length);
      final digitCount = newValue.text
          .substring(0, safeOffset)
          .replaceAll(RegExp(r'[^0-9]'), '')
          .length;
      if (digitCount == 0) return 0;

      var foundDigits = 0;
      for (var index = 0; index < formatted.length; index++) {
        if (formatted.codeUnitAt(index) >= 48 &&
            formatted.codeUnitAt(index) <= 57) {
          foundDigits++;
        }
        if (foundDigits == digitCount) return index + 1;
      }
      return formatted.length;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection(
        baseOffset: formattedOffset(newValue.selection.baseOffset),
        extentOffset: formattedOffset(newValue.selection.extentOffset),
        affinity: newValue.selection.affinity,
        isDirectional: newValue.selection.isDirectional,
      ),
      composing: TextRange.empty,
    );
  }
}

class _UnfocusOnKeyboardClose extends StatefulWidget {
  const _UnfocusOnKeyboardClose({required this.child});

  final Widget child;

  @override
  State<_UnfocusOnKeyboardClose> createState() =>
      _UnfocusOnKeyboardCloseState();
}

class _UnfocusOnKeyboardCloseState extends State<_UnfocusOnKeyboardClose>
    with WidgetsBindingObserver {
  double _lastInset = 0;
  FocusNode? _focusWhenKeyboardOpened;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    final inset = View.of(context).viewInsets.bottom;
    final primary = FocusManager.instance.primaryFocus;
    if (inset > _lastInset) {
      // Keyboard sedang naik: catat kolom yang sedang fokus
      _focusWhenKeyboardOpened = primary;
    } else if (_lastInset > 0 && inset == 0) {
      // Keyboard menutup: lepas fokus hanya kalau masih kolom yang sama
      if (primary != null && identical(primary, _focusWhenKeyboardOpened)) {
        primary.unfocus();
      }
      _focusWhenKeyboardOpened = null;
    }
    _lastInset = inset;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _LightBouncingScrollPhysics extends BouncingScrollPhysics {
  const _LightBouncingScrollPhysics({super.parent});

  @override
  _LightBouncingScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _LightBouncingScrollPhysics(parent: buildParent(ancestor));

  // Makin kecil angkanya, makin pendek tarikannya (iOS asli = 0.52)
  @override
  double frictionFactor(double overscrollFraction) =>
      0.2 * (1 - overscrollFraction) * (1 - overscrollFraction);
}
