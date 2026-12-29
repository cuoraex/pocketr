part of 'main.dart';

class _CalculatorWindow extends StatefulWidget {
  const _CalculatorWindow({
    required this.onClose,
    required this.onDragStart,
    required this.onDrag,
    required this.onDragEnd,
    required this.collapsed,
    required this.canCollapse,
    required this.onToggleCollapsed,
  });

  final VoidCallback onClose;
  final ValueChanged<Offset> onDragStart;
  final ValueChanged<Offset> onDrag;
  final VoidCallback onDragEnd;
  final bool collapsed;
  final bool canCollapse;
  final VoidCallback onToggleCollapsed;

  @override
  State<_CalculatorWindow> createState() => _CalculatorWindowState();
}

class _CalculatorWindowState extends State<_CalculatorWindow>
    with SingleTickerProviderStateMixin {
  static const double _compactWidth = 240.0;
  static const double _compactHeight = 48.0;
  static const double _fullWidth = 315.0;
  static const double _fullHeight = 433.0;

  String _expression = '';
  String? _preview;
  bool _justEvaluated = false;
  bool _dragging = false;
  int? _dragPointer;
  late final AnimationController _morphController = AnimationController(
    vsync: this,
    value: widget.collapsed ? 0.0 : 1.0,
    duration: const Duration(milliseconds: 380),
    reverseDuration: const Duration(milliseconds: 300),
  );
  late final Animation<double> _morphProgress = CurvedAnimation(
    parent: _morphController,
    curve: const Cubic(0.16, 1.0, 0.3, 1.0),
    reverseCurve: Curves.easeOutCubic,
  );
  late final Animation<double> _compactOpacity = CurvedAnimation(
    parent: _morphController,
    curve: const Interval(0.0, 0.28, curve: Curves.easeOut),
    reverseCurve: const Interval(0.0, 0.55, curve: Curves.easeOut),
  ).drive(Tween<double>(begin: 1.0, end: 0.0));
  late final Animation<double> _fullOpacity = CurvedAnimation(
    parent: _morphController,
    curve: const Interval(0.14, 0.88, curve: Curves.easeOut),
    reverseCurve: const Interval(0.28, 1.0, curve: Curves.easeOut),
  );
  late final Animation<double> _fullScale = Tween<double>(
    begin: 0.95,
    end: 1.0,
  ).animate(_morphProgress);

  @override
  void didUpdateWidget(covariant _CalculatorWindow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.collapsed != widget.collapsed) {
      if (widget.collapsed) {
        _morphController.reverse();
      } else {
        _morphController.forward();
      }
    }
  }

  @override
  void dispose() {
    _morphController.dispose();
    super.dispose();
  }

  void _startDragging(PointerDownEvent event) {
    if (_dragPointer != null) return;
    _dragPointer = event.pointer;
    widget.onDragStart(event.position);
  }

  void _updateDragging(PointerMoveEvent event) {
    if (_dragPointer != event.pointer) return;
    if (!_dragging) setState(() => _dragging = true);
    widget.onDrag(event.position);
  }

  void _finishDragging(PointerEvent event) {
    if (_dragPointer != event.pointer) return;
    _dragPointer = null;
    if (_dragging) setState(() => _dragging = false);
    widget.onDragEnd();
  }

  static const _keyRows = [
    ['AC', '⌫', '%', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '-'],
    ['1', '2', '3', '+'],
    ['0', ',', '='],
  ];

  void _press(String key) {
    setState(() {
      final previousPreview = _preview;
      var preservePreviewWhenIncomplete = false;
      if (key == 'AC') {
        _expression = '';
        _preview = null;
        _justEvaluated = false;
        return;
      }
      if (key == '⌫') {
        if (_expression.isNotEmpty) {
          _expression = _expression.substring(0, _expression.length - 1);
        }
        _justEvaluated = false;
      } else if (key == '=') {
        var sanitized = _expression;
        while (sanitized.isNotEmpty &&
            '+-*/.'.contains(sanitized[sanitized.length - 1])) {
          sanitized = sanitized.substring(0, sanitized.length - 1);
        }
        if (sanitized.isEmpty) {
          _expression = '';
          _preview = null;
          _justEvaluated = false;
          return;
        }
        try {
          _expression = _calculatorNumberSource(
            _CalculatorExpressionParser(sanitized).parse(),
          );
          _justEvaluated = true;
          _preview = null;
          return;
        } on FormatException {
          _preview = 'Input belum lengkap';
          return;
        } on UnsupportedError {
          _preview = 'Tidak bisa dibagi nol';
          return;
        }
      } else {
        final value = switch (key) {
          '×' => '*',
          '÷' => '/',
          ',' => '.',
          _ => key,
        };
        final isDigit = value.length == 1 &&
            value.codeUnitAt(0) >= 0x30 &&
            value.codeUnitAt(0) <= 0x39;
        final isOperator = '+-*/'.contains(value);

        if (_justEvaluated && (isDigit || key == ',')) {
          _expression = '';
        }
        _justEvaluated = false;

        final lastChar = _expression.isEmpty
            ? ''
            : _expression[_expression.length - 1];

        if (isOperator) {
          preservePreviewWhenIncomplete = true;
          if (_expression.isEmpty) {
            if (value == '-') {
              _expression = '-';
            } else {
              return;
            }
          } else if (_expression == '-') {
            // Jangan biarkan "--", "-+", "-*", atau "-/" di awal.
            return;
          } else if (lastChar == '.') {
            _expression =
                _expression.substring(0, _expression.length - 1) + value;
          } else if ('+-*/'.contains(lastChar)) {
            final secondLastChar = _expression.length >= 2
                ? _expression[_expression.length - 2]
                : '';
            if (value == '-' &&
                (lastChar == '*' || lastChar == '/') &&
                !'+-*/('.contains(secondLastChar)) {
              // Boleh satu tanda minus setelah × atau ÷ (mis. 5×-3).
              _expression += '-';
            } else {
              // Ganti seluruh operator di ujung agar tidak bertumpuk (mis. 5×- lalu + -> 5+).
              var end = _expression.length;
              while (end > 0 && '+-*/'.contains(_expression[end - 1])) {
                end--;
              }
              if (end == 0) {
                return;
              }
              _expression = _expression.substring(0, end) + value;
            }
          } else {
            _expression += value;
          }
        } else if (key == ',') {
          if (lastChar == '%') {
            // Seperti kalkulator HP: koma setelah % otomatis sisipkan × (mis. 50%,5 -> 50%×0,5).
            _expression += '*0.';
          } else {
            final currentNumber = _expression
                .split(RegExp(r'[+\-*/()]'))
                .last;
            if (currentNumber.contains('.')) return;
            _expression += currentNumber.isEmpty ? '0.' : '.';
          }
        } else if (key == '%') {
          if (_expression.isEmpty || '+-*/.('.contains(lastChar)) return;
          if (lastChar == '%') return;
          _expression += '%';
        } else if (isDigit) {
          if (lastChar == '%') {
            // Seperti kalkulator HP: angka setelah % otomatis sisipkan × (mis. 50%2 -> 50%×2).
            _expression += '*$value';
          } else {
            final currentNumber = _expression
                .split(RegExp(r'[+\-*/()]'))
                .last;
            if (currentNumber == '0') {
              if (value == '0') return;
              _expression =
                  _expression.substring(0, _expression.length - 1) + value;
            } else {
              _expression += value;
            }
          }
        }
      }
      final preview = _calculatePreview();
      _preview =
          preview ?? (preservePreviewWhenIncomplete ? previousPreview : null);
    });
  }

  String? _calculatePreview() {
    if (_expression.isEmpty) return null;
    try {
      return _formatCalculatorNumber(
        _CalculatorExpressionParser(_expression).parse(),
      );
    } on FormatException {
      return null;
    } on UnsupportedError {
      return 'Tidak bisa dibagi nol';
    }
  }

  // Teks yang tampil di mode kecil
  String get _displayExpression => _expression.isEmpty
      ? '0'
      : _formatCalculatorExpression(
          _expression.replaceAll('*', '×').replaceAll('/', '÷'),
        );

  // Tombol bulat kecil (dipakai di header kalkulator)
  Widget _headerButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Color? iconColor,
    Color? tintColor,
    double tintOpacity = .78,
  }) => _FrostedSurface(
    borderRadius: BorderRadius.circular(99),
    tintColor: tintColor ?? Colors.white,
    tintOpacity: tintOpacity,
    padding: EdgeInsets.zero,
    shadow: false,
    blurSigma: 12,
    child: SizedBox(
      width: 24,
      height: 24,
      child: _PopIconButton(
        onPressed: onTap,
        tooltip: tooltip,
        icon: Center(child: Icon(icon, size: 15, color: iconColor ?? _muted)),
        style: IconButton.styleFrom(
          minimumSize: const Size(24, 24),
          fixedSize: const Size(24, 24),
          padding: EdgeInsets.zero,
          alignment: Alignment.center,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const CircleBorder(),
          backgroundColor: Colors.transparent,
          hoverColor: Colors.transparent,
          overlayColor: Colors.transparent,
        ),
      ),
    ),
  );

  // Tampilan kecil: pil berisi angka + tombol perbesar + tutup
  Widget _buildCompactContent() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: SizedBox(
      width: _compactWidth - 16,
      height: _compactHeight,
      child: Row(
        children: [
          Expanded(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _startDragging,
              onPointerMove: _updateDragging,
              onPointerUp: _finishDragging,
              onPointerCancel: _finishDragging,
              child: Row(
                children: [
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.calculate_outlined,
                    size: 20,
                    color: _muted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            reverse: true,
                            child: AppText(
                              _displayExpression,
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (_preview != null)
                            AppText(
                              _preview!,
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 10,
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
          const SizedBox(width: 8),
          _headerButton(
            icon: Icons.open_in_full_rounded,
            tooltip: localizeAppText('Perbesar kalkulator'),
            onTap: widget.onToggleCollapsed,
          ),
          const SizedBox(width: 6),
          _headerButton(
            icon: Icons.close_rounded,
            tooltip: localizeAppText('Tutup kalkulator'),
            onTap: widget.onClose,
            iconColor: const Color(0xffd64545),
            tintColor: Colors.transparent,
            tintOpacity: 0.0,
          ),
        ],
      ),
    ),
  );

  // Morph satu kontainer kaca antara mode kecil (240x48) dan penuh (315x433).
  @override
  Widget build(BuildContext context) {
    final compactLayer = RepaintBoundary(
      child: OverflowBox(
        minWidth: _compactWidth,
        maxWidth: _compactWidth,
        minHeight: _compactHeight,
        maxHeight: _compactHeight,
        alignment: Alignment.topLeft,
        child: _buildCompactContent(),
      ),
    );
    final fullLayer = RepaintBoundary(
      child: OverflowBox(
        minWidth: _fullWidth,
        maxWidth: _fullWidth,
        minHeight: _fullHeight,
        maxHeight: _fullHeight,
        alignment: Alignment.topLeft,
        child: _buildFullContent(context),
      ),
    );
    return AnimatedBuilder(
      animation: _morphController,
      builder: (context, _) {
        final t = _morphProgress.value.clamp(0.0, 1.0);
        final width = _compactWidth + (_fullWidth - _compactWidth) * t;
        final height = _compactHeight + (_fullHeight - _compactHeight) * t;

        return SizedBox(
          width: width,
          height: height,
          child: _FrostedSurface(
            borderRadius: BorderRadius.circular(28),
            tintColor: const Color(0xffe7f3fa),
            tintOpacity: .96,
            blurSigma: 24,
            prominentShadow: true,
            padding: EdgeInsets.zero,
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (t < 0.35)
                    IgnorePointer(
                      ignoring: !widget.collapsed,
                      child: FadeTransition(
                        opacity: _compactOpacity,
                        child: compactLayer,
                      ),
                    ),
                  if (t > 0.01)
                    IgnorePointer(
                      ignoring: widget.collapsed,
                      child: FadeTransition(
                        opacity: _fullOpacity,
                        child: ScaleTransition(
                          scale: _fullScale,
                          alignment: Alignment.topCenter,
                          child: fullLayer,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFullContent(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
    child: SizedBox(
      width: _fullWidth - 32,
      height: _fullHeight - 24,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 26,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: MouseRegion(
                    cursor: _dragging
                        ? SystemMouseCursors.grabbing
                        : SystemMouseCursors.grab,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _startDragging,
                      onPointerMove: _updateDragging,
                      onPointerUp: _finishDragging,
                      onPointerCancel: _finishDragging,
                      child: Center(
                        child: Container(
                          width: 42,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: _muted.withValues(alpha: .32),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.canCollapse)
                  Positioned(
                    top: 1,
                    right: 30,
                    child: _headerButton(
                      icon: Icons.remove_rounded,
                      tooltip: localizeAppText('Perkecil kalkulator'),
                      onTap: widget.onToggleCollapsed,
                    ),
                  ),
                Positioned(
                  top: 1,
                  right: 0,
                  child: _headerButton(
                    icon: Icons.close_rounded,
                    tooltip: localizeAppText('Tutup kalkulator'),
                    onTap: widget.onClose,
                    iconColor: const Color(0xffd64545),
                    tintColor: Colors.transparent,
                    tintOpacity: 0.0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            height: 79,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(alpha: .78),
                  const Color(0xfff4faff).withValues(alpha: .66),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: .88),
                width: 1.2,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1221425b),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: AppText(
                        _displayExpression,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.6,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
                if (_preview != null) ...[
                  const SizedBox(height: 2),
                  AppText(
                    _preview!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _preview == 'Input belum lengkap' ||
                              _preview == 'Tidak bisa dibagi nol'
                          ? _red
                          : _blue.withValues(alpha: .9),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final row in _keyRows) ...[
            Row(
              children: [
                for (var index = 0; index < row.length; index++) ...[
                  if (index > 0) const SizedBox(width: 8),
                  Expanded(
                    flex: row == _keyRows.last && row[index] == '0' ? 2 : 1,
                    child: _CalculatorKey(
                      label: row[index],
                      kind: _calculatorKeyKind(row[index]),
                      onPressed: () => _press(row[index]),
                    ),
                  ),
                ],
              ],
            ),
            if (row != _keyRows.last) const SizedBox(height: 8),
          ],
        ],
      ),
    ),
  );
}

enum _CalculatorKeyKind { number, utility, clear, operator, equals }

_CalculatorKeyKind _calculatorKeyKind(String label) => switch (label) {
  '=' => _CalculatorKeyKind.equals,
  'AC' => _CalculatorKeyKind.clear,
  '⌫' || '%' => _CalculatorKeyKind.utility,
  '+' || '-' || '×' || '÷' => _CalculatorKeyKind.operator,
  _ => _CalculatorKeyKind.number,
};

class _CalculatorKey extends StatefulWidget {
  const _CalculatorKey({
    required this.label,
    required this.kind,
    required this.onPressed,
  });

  final String label;
  final _CalculatorKeyKind kind;
  final VoidCallback onPressed;

  @override
  State<_CalculatorKey> createState() => _CalculatorKeyState();
}

class _CalculatorKeyState extends State<_CalculatorKey> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final isEquals = widget.kind == _CalculatorKeyKind.equals;
    final isOperator = widget.kind == _CalculatorKeyKind.operator;
    final isUtility = widget.kind == _CalculatorKeyKind.utility;
    final isClear = widget.kind == _CalculatorKeyKind.clear;
    final isBackspace = widget.label == '⌫';

    final Color bgColor = switch (widget.kind) {
      _CalculatorKeyKind.equals => Colors.transparent,
      _CalculatorKeyKind.operator =>
        _pressed ? _blue.withValues(alpha: .28) : _blue.withValues(alpha: .15),
      _CalculatorKeyKind.clear =>
        _pressed
            ? const Color(0xffe7c5c9).withValues(alpha: .88)
            : const Color(0xfff7e6e8).withValues(alpha: .82),
      _CalculatorKeyKind.utility =>
        _pressed
            ? const Color(0xffc9dce8).withValues(alpha: .92)
            : const Color(0xffddebf4).withValues(alpha: .82),
      _CalculatorKeyKind.number =>
        _pressed
            ? const Color(0xffe1eef6).withValues(alpha: .96)
            : Colors.white.withValues(alpha: .82),
    };

    final Color fgColor = switch (widget.kind) {
      _CalculatorKeyKind.equals => Colors.white,
      _CalculatorKeyKind.operator => const Color(0xff1e66c5),
      _CalculatorKeyKind.clear => const Color(0xffc94955),
      _CalculatorKeyKind.utility => const Color(0xff355064),
      _CalculatorKeyKind.number => _ink,
    };

    final double scale = _pressed ? 0.92 : 1.0;

    final fontSize = isOperator || isEquals
        ? 21.0
        : isUtility || isClear
        ? 16.0
        : 18.0;

    final borderColor = isEquals
        ? Colors.white.withValues(alpha: .35)
        : isClear
        ? Colors.white.withValues(alpha: .55)
        : Colors.white.withValues(alpha: .68);

    final shadows = _pressed
        ? const <BoxShadow>[]
        : isEquals
        ? [
            BoxShadow(
              color: _blue.withValues(alpha: .30),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ]
        : [
            BoxShadow(
              color: const Color(0x1421425b).withValues(alpha: .07),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ];

    return SizedBox(
      height: 50,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) => _setPressed(true),
          onPointerUp: (_) => _setPressed(false),
          onPointerCancel: (_) => _setPressed(false),
          child: AnimatedScale(
            scale: scale,
            duration: Duration(milliseconds: _pressed ? 75 : 170),
            curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
            child: AnimatedContainer(
              duration: Duration(milliseconds: _pressed ? 75 : 160),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color: isEquals ? null : bgColor,
                gradient: isEquals
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: _pressed
                            ? const [Color(0xff2978d8), Color(0xff1a58b0)]
                            : const [Color(0xff4094f5), Color(0xff1f68cc)],
                      )
                    : null,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor, width: 1),
                boxShadow: shadows,
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  splashColor: (isEquals ? Colors.white : _blue).withValues(
                    alpha: .16,
                  ),
                  highlightColor: Colors.transparent,
                  hoverColor: Colors.transparent,
                  onTap: widget.onPressed,
                  child: Center(
                    child: isBackspace
                        ? Icon(
                            Icons.backspace_outlined,
                            size: 19,
                            color: fgColor,
                          )
                        : AppText(
                            widget.label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: fgColor,
                              fontSize: fontSize,
                              height: 1.0,
                              fontWeight: isEquals || isOperator || isClear
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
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
}

class _CalculatorExpressionParser {
  _CalculatorExpressionParser(this.source);

  final String source;
  int _index = 0;

  double parse() {
    final result = _sum();
    if (_index != source.length) {
      throw const FormatException('Ekspresi tidak valid.');
    }
    if (!result.isFinite) throw UnsupportedError('Hasil tidak valid.');
    return result;
  }

  double _sum() {
    var value = _productWithPercentInfo().$1;
    while (_index < source.length) {
      final operator = source[_index];
      if (operator != '+' && operator != '-') break;
      _index++;
      final (next, isStandalonePercent) = _productWithPercentInfo();
      // Seperti kalkulator HP: 100 + 10% = 110, 100 - 10% = 90.
      final delta = isStandalonePercent ? value * next : next;
      value = operator == '+' ? value + delta : value - delta;
    }
    return value;
  }

  (double, bool) _productWithPercentInfo() {
    final first = _factorWithPercentInfo();
    var value = first.$1;
    var hasMultiplyOrDivide = false;
    while (_index < source.length) {
      final operator = source[_index];
      if (operator != '*' && operator != '/') break;
      hasMultiplyOrDivide = true;
      _index++;
      final next = _factorWithPercentInfo().$1;
      if (operator == '/' && next == 0) {
        throw UnsupportedError('Tidak bisa dibagi nol.');
      }
      value = operator == '*' ? value * next : value / next;
    }
    return (value, !hasMultiplyOrDivide && first.$2);
  }

  (double, bool) _factorWithPercentInfo() {
    if (_index >= source.length) {
      throw const FormatException('Ekspresi belum lengkap.');
    }
    final sign = source[_index] == '-' || source[_index] == '+'
        ? source[_index++]
        : null;
    final value = _index < source.length && source[_index] == '('
        ? _parenthesized()
        : _number();
    var result = sign == '-' ? -value : value;
    var hadPercent = false;
    while (_index < source.length && source[_index] == '%') {
      _index++;
      result /= 100;
      hadPercent = true;
    }
    return (result, hadPercent);
  }

  double _parenthesized() {
    _index++;
    final value = _sum();
    if (_index >= source.length || source[_index] != ')') {
      throw const FormatException('Kurung belum ditutup.');
    }
    _index++;
    return value;
  }

  double _number() {
    final start = _index;
    var hasDigit = false;
    while (_index < source.length &&
        (source[_index].contains(RegExp(r'\d')) || source[_index] == '.')) {
      if (source[_index].contains(RegExp(r'\d'))) hasDigit = true;
      _index++;
    }
    if (!hasDigit) throw const FormatException('Angka tidak valid.');
    final value = double.tryParse(source.substring(start, _index));
    if (value == null) throw const FormatException('Angka tidak valid.');
    return value;
  }
}

class _CalculatorDialog extends StatefulWidget {
  const _CalculatorDialog();

  @override
  State<_CalculatorDialog> createState() => _CalculatorDialogState();
}

class _CalculatorDialogState extends State<_CalculatorDialog> {
  String _display = '0';
  double? _stored;
  String? _operator;
  bool _replaceDisplay = false;

  void _input(String key) {
    setState(() {
      if (key == 'C') {
        _display = '0';
        _stored = null;
        _operator = null;
        _replaceDisplay = false;
      } else if (key == '⌫') {
        _display = _display.length <= 1
            ? '0'
            : _display.substring(0, _display.length - 1);
      } else if (key == '+/-') {
        if (_display != '0') {
          _display = _display.startsWith('-')
              ? _display.substring(1)
              : '-$_display';
        }
      } else if (key == '%') {
        _display = ((_readDisplay()) / 100).toString();
        _replaceDisplay = true;
      } else if (['+', '−', '×', '÷'].contains(key)) {
        _stored = _readDisplay();
        _operator = key;
        _replaceDisplay = true;
      } else if (key == '=') {
        final left = _stored;
        final right = _readDisplay();
        if (left != null && _operator != null) {
          final result = switch (_operator) {
            '+' => left + right,
            '−' => left - right,
            '×' => left * right,
            '÷' => right == 0 ? double.nan : left / right,
            _ => right,
          };
          _display = result.isFinite ? result.toString() : 'Tidak terdefinisi';
          _stored = null;
          _operator = null;
          _replaceDisplay = true;
        }
      } else {
        if (!_display.contains(key)) {
          _display = _replaceDisplay || _display == '0'
              ? key == '.'
                    ? '0.'
                    : key
              : '$_display$key';
          _replaceDisplay = false;
        }
      }
    });
  }

  double _readDisplay() => double.tryParse(_display) ?? 0;

  @override
  Widget build(BuildContext context) {
    const keys = [
      'C',
      '+/-',
      '%',
      '÷',
      '7',
      '8',
      '9',
      '×',
      '4',
      '5',
      '6',
      '−',
      '1',
      '2',
      '3',
      '+',
      '⌫',
      '0',
      '.',
      '=',
    ];
    return AlertDialog(
      title: const AppText('Kalkulator'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .7),
                borderRadius: BorderRadius.circular(17),
              ),
              child: AppText(
                _display,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.fade,
                style: const TextStyle(
                  fontSize: 30,
                  color: _ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            GridView.count(
              crossAxisCount: 4,
              mainAxisSpacing: 7,
              crossAxisSpacing: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final key in keys)
                  _PopFilledButton(
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor: key == '='
                          ? _blue.withValues(alpha: .88)
                          : ['÷', '×', '−', '+'].contains(key)
                          ? _blue.withValues(alpha: .15)
                          : ['C', '+/-', '%', '⌫'].contains(key)
                          ? Colors.blueGrey.withValues(alpha: .15)
                          : Colors.white.withValues(alpha: .85),
                      foregroundColor: key == '='
                          ? Colors.white
                          : ['÷', '×', '−', '+'].contains(key)
                          ? _blue
                          : _ink,
                      side: key == '='
                          ? BorderSide(
                              color: Colors.white.withValues(alpha: .72),
                            )
                          : BorderSide.none,
                      elevation: key == '=' ? 2 : 0,
                      shadowColor: _blue.withValues(alpha: .24),
                    ),
                    onPressed: () => _input(key),
                    child: AppText(key, style: const TextStyle(fontSize: 19)),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        _PopTextButton(
          onPressed: () => Navigator.pop(context),
          child: const AppText('Selesai'),
        ),
      ],
    );
  }
}
