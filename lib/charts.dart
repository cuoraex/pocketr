part of 'main.dart';

class _DailyChart extends StatefulWidget {
  const _DailyChart({required this.sales, required this.month});
  final List<Sale> sales;
  final String month;

  @override
  State<_DailyChart> createState() => _DailyChartState();
}

class _DailyChartState extends State<_DailyChart> {
  static const _leftInset = 34.0;
  static const _topInset = 12.0;
  static const _bottomInset = 25.0;
  static const _tooltipWidth = 190.0;
  static const _minDayWidth =
      24.0; // lebar tiap hari di HP (makin besar = bar makin lebar)
  int? _hoveredDay;

  // Lebar bar: lebih besar di HP, tetap seperti semula di desktop.
  static double barWidthFor(double groupWidth) {
    if (Platform.isAndroid) {
      return (groupWidth * .72).clamp(2.0, 20.0).toDouble();
    }
    return (groupWidth * .62).clamp(2.0, 14.0).toDouble();
  }

  @override
  void didUpdateWidget(covariant _DailyChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.month != widget.month) _hoveredDay = null;
  }

  void _updateHoveredDay(Offset position, Size size, List<double> values) {
    const rightInset = 4.0;
    final plotWidth = size.width - _leftInset - rightInset;
    final plotHeight = size.height - _topInset - _bottomInset;
    final maximum = values.fold<double>(0, (a, b) => a > b ? a : b);
    int? hoveredDay;

    if (plotWidth > 0 &&
        plotHeight > 0 &&
        maximum > 0 &&
        position.dx >= _leftInset &&
        position.dx <= size.width - rightInset &&
        position.dy >= _topInset &&
        position.dy <= _topInset + plotHeight) {
      final groupWidth = plotWidth / values.length;
      final index = ((position.dx - _leftInset) / groupWidth).floor();
      if (index >= 0 && index < values.length) {
        final barWidth = barWidthFor(groupWidth);
        final barHeight = values[index] / maximum * plotHeight;
        final barLeft =
            _leftInset + groupWidth * index + (groupWidth - barWidth) / 2;
        final barTop = _topInset + plotHeight - barHeight;
        final hitArea =
            Rect.fromLTWH(
              barLeft - 3,
              barTop - 3,
              barWidth + 6,
              barHeight + 6,
            ).intersect(
              Rect.fromLTRB(
                _leftInset,
                _topInset,
                size.width - rightInset,
                _topInset + plotHeight,
              ),
            );
        if (hitArea.contains(position)) hoveredDay = index;
      }
    }

    if (hoveredDay != _hoveredDay) {
      setState(() => _hoveredDay = hoveredDay);
    }
  }

  void _selectDayAt(Offset position, Size size, List<double> values) {
    const rightInset = 4.0;
    final plotWidth = size.width - _leftInset - rightInset;
    final plotHeight = size.height - _topInset - _bottomInset;
    final maximum = values.fold<double>(0, (a, b) => a > b ? a : b);
    int? selectedDay;

    if (values.isNotEmpty &&
        maximum > 0 &&
        plotWidth > 0 &&
        plotHeight > 0 &&
        position.dx >= _leftInset &&
        position.dx <= size.width - rightInset &&
        position.dy >= _topInset &&
        position.dy <= _topInset + plotHeight) {
      final groupWidth = plotWidth / values.length;
      final index = ((position.dx - _leftInset) / groupWidth).floor();
      if (index >= 0 && index < values.length) {
        final barWidth = barWidthFor(groupWidth);
        final barHeight = values[index] / maximum * plotHeight;
        final barLeft =
            _leftInset + groupWidth * index + (groupWidth - barWidth) / 2;
        final barTop = _topInset + plotHeight - barHeight;
        final barRect = Rect.fromLTWH(barLeft, barTop, barWidth, barHeight);
        if (barRect.contains(position)) selectedDay = index;
      }
    }

    if (selectedDay != _hoveredDay) {
      setState(() => _hoveredDay = selectedDay);
    }
  }

  @override
  Widget build(BuildContext context) {
    final groupedRevenue = <int, double>{};
    final groupedQuantity = <int, double>{};
    for (final sale in widget.sales) {
      final day = int.tryParse(sale.date.substring(8)) ?? 1;
      groupedRevenue[day] = (groupedRevenue[day] ?? 0) + sale.received;
      groupedQuantity[day] = (groupedQuantity[day] ?? 0) + sale.qty;
    }
    final parts = widget.month.split('-').map(int.parse).toList();
    final days = DateTime(parts[0], parts[1], 1);
    final daysInMonth = DateTime(days.year, days.month + 1, 0).day;
    final revenues = List.generate(
      daysInMonth,
      (index) => groupedRevenue[index + 1] ?? 0,
    );
    final quantities = List.generate(
      daysInMonth,
      (index) => groupedQuantity[index + 1] ?? 0,
    );
    final hoveredDay = _hoveredDay;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewWidth = constraints.maxWidth;
        final size = Size(
          Platform.isAndroid
              ? math.max(viewWidth, _leftInset + 4 + daysInMonth * _minDayWidth)
              : viewWidth,
          constraints.maxHeight,
        );
        final chart = MouseRegion(
          onHover: (event) =>
              _updateHoveredDay(event.localPosition, size, revenues),
          onExit: (_) {
            if (_hoveredDay != null) setState(() => _hoveredDay = null);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: Platform.isAndroid
                ? null
                : (event) => _selectDayAt(event.localPosition, size, revenues),
            onTapUp: Platform.isAndroid
                ? (event) => _selectDayAt(event.localPosition, size, revenues)
                : null,
            child: Stack(
              children: [
                CustomPaint(
                  painter: _ChartPainter(values: revenues),
                  child: const SizedBox.expand(),
                ),
                if (hoveredDay != null && hoveredDay < revenues.length)
                  Positioned(
                    left: _tooltipLeft(hoveredDay, revenues.length, size.width),
                    top: _tooltipTop(hoveredDay, revenues, size.height),
                    child: IgnorePointer(
                      child: Container(
                        width: _tooltipWidth,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xf5222b3a),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .16),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: .2),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppText(
                              '${hoveredDay + 1} ${monthLabel(widget.month).split(' ').first} ${parts[0]}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            AppText(
                              'Penjualan ${formatNumber(quantities[hoveredDay])} pcs',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .85),
                                fontSize: 11,
                              ),
                            ),
                            AppText(
                              'Omzet ${formatMoney(revenues[hoveredDay])}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .85),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
        // Desktop: grafik apa adanya. HP: grafik bisa digeser ke samping.
        if (!Platform.isAndroid) return chart;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: size.width,
            height: constraints.maxHeight,
            child: chart,
          ),
        );
      },
    );
  }

  double _tooltipLeft(int dayIndex, int dayCount, double width) {
    final plotWidth = width - _leftInset - 4;
    final groupWidth = plotWidth / dayCount;
    final center = _leftInset + groupWidth * (dayIndex + .5);
    final maxLeft = (width - _tooltipWidth).clamp(0.0, width).toDouble();
    return (center - _tooltipWidth / 2).clamp(0.0, maxLeft).toDouble();
  }

  double _tooltipTop(int dayIndex, List<double> values, double height) {
    const tooltipHeight = 76.0;
    final plotHeight = height - _topInset - _bottomInset;
    final maximum = values.fold<double>(0, (a, b) => a > b ? a : b);
    final barTop = maximum == 0
        ? _topInset + plotHeight
        : _topInset + plotHeight - values[dayIndex] / maximum * plotHeight;
    return (barTop - tooltipHeight - 6)
        .clamp(0.0, (height - tooltipHeight).clamp(0.0, height))
        .toDouble();
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({required this.values});
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const left = _DailyChartState._leftInset;
    const top = _DailyChartState._topInset;
    const bottom = _DailyChartState._bottomInset;
    final plotWidth = size.width - left - 4;
    final plotHeight = size.height - top - bottom;
    final maximum = values.fold<double>(0, (a, b) => a > b ? a : b);
    final grid = Paint()
      ..color = _ink.withValues(alpha: .09)
      ..strokeWidth = 1;
    final text = TextStyle(
      color: _muted,
      fontSize: 9,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    for (var i = 0; i <= 3; i++) {
      final y = top + plotHeight * i / 3;
      canvas.drawLine(Offset(left, y), Offset(size.width - 3, y), grid);
      final amount = maximum * (3 - i) / 3;
      final label = amount >= 1000000
          ? '${(amount / 1000000).toStringAsFixed(0)}jt'
          : amount >= 1000
          ? '${(amount / 1000).toStringAsFixed(0)}rb'
          : amount.toStringAsFixed(0);
      final painter = TextPainter(
        text: TextSpan(text: label, style: text),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: left - 4);
      painter.paint(canvas, Offset(left - painter.width - 5, y - 6));
    }
    if (values.isEmpty) return;
    final groupWidth = plotWidth / values.length;
    final barWidth = _DailyChartState.barWidthFor(groupWidth);
    final paint = Paint()..color = _blue.withValues(alpha: .82);
    for (var i = 0; i < values.length; i++) {
      final height = maximum == 0 ? 0.0 : values[i] / maximum * plotHeight;
      final x = left + groupWidth * i + (groupWidth - barWidth) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, top + plotHeight - height, barWidth, height),
          const Radius.circular(3),
        ),
        paint,
      );
    }
    for (final day in [1, 5, 10, 15, 20, 25, values.length]) {
      if (day > values.length) continue;
      final painter = TextPainter(
        text: TextSpan(text: '$day', style: text),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = left + groupWidth * (day - .5) - painter.width / 2;
      painter.paint(canvas, Offset(x, size.height - bottom + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) =>
      oldDelegate.values != values;
}
