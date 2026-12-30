part of 'main.dart';

class _CalendarHeaderButton extends StatelessWidget {
  const _CalendarHeaderButton({
    super.key,
    required this.surfaceKey,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.baseColor = _muted,
  });

  final Key surfaceKey;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color baseColor;

  @override
  Widget build(BuildContext context) => _PopIconButton(
    buttonKey: surfaceKey,
    onPressed: onPressed,
    tooltip: tooltip,
    icon: Icon(icon, size: 19),
    style:
        IconButton.styleFrom(
          foregroundColor: baseColor,
          backgroundColor: Colors.white.withValues(alpha: .76),
          side: BorderSide(color: Colors.white.withValues(alpha: .82)),
          minimumSize: const Size(36, 36),
          padding: EdgeInsets.zero,
          shape: const CircleBorder(),
          overlayColor: Colors.transparent,
        ).copyWith(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered)) return _blue;
            return baseColor;
          }),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            final hovered = states.contains(WidgetState.hovered);
            return Colors.white.withValues(alpha: hovered ? .82 : .48);
          }),
          side: WidgetStateProperty.resolveWith((states) {
            final hovered = states.contains(WidgetState.hovered);
            return BorderSide(
              color: Colors.white.withValues(alpha: hovered ? .9 : .6),
            );
          }),
        ),
  );
}

class _PocketRMonthGrid extends StatelessWidget {
  const _PocketRMonthGrid({
    super.key,
    required this.year,
    required this.selectedMonth,
    required this.columns,
    required this.onSelected,
  });

  final int year;
  final int? selectedMonth;
  final ValueChanged<int> onSelected;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      crossAxisCount: columns,
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      childAspectRatio: 2.45,
      children: [
        for (var month = 1; month <= 12; month++)
          _MonthChoicePill(
            key: ValueKey('month-choice-$year-$month'),
            label: monthLabel('$year-${month.toString().padLeft(2, '0')}')
                .split(' ')
                .first,
            selected: selectedMonth == month,
            isCurrentMonth: year == today.year && month == today.month,
            onTap: () => onSelected(month),
          ),
      ],
    );
  }
}

class _MonthChoicePill extends StatefulWidget {
  const _MonthChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.isCurrentMonth,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isCurrentMonth;
  final VoidCallback onTap;

  @override
  State<_MonthChoicePill> createState() => _MonthChoicePillState();
}

class _MonthChoicePillState extends State<_MonthChoicePill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 190),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: widget.selected
                ? _blue
                : Colors.white.withValues(alpha: _hovered ? .68 : .38),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.selected
                  ? _blue
                  : widget.isCurrentMonth
                  ? _blue.withValues(alpha: .72)
                  : _hovered
                  ? _blue.withValues(alpha: .5)
                  : Colors.white.withValues(alpha: .55),
              width: widget.isCurrentMonth && !widget.selected ? 1.5 : 1,
            ),
          ),
          child: Center(
            child: AppText(
              widget.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: widget.selected
                    ? Colors.white
                    : widget.isCurrentMonth
                    ? _blue
                    : _ink,
                fontSize: 14,
                fontWeight: widget.selected || widget.isCurrentMonth
                    ? FontWeight.w700
                    : FontWeight.w500,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _FrostedCalendarDialog extends StatefulWidget {
  const _FrostedCalendarDialog({required this.initialDate});

  final DateTime initialDate;

  @override
  State<_FrostedCalendarDialog> createState() => _FrostedCalendarDialogState();
}

class _FrostedCalendarDialogState extends State<_FrostedCalendarDialog> {
  late DateTime _selectedDate;
  late DateTime _visibleMonth;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.initialDate;
    _visibleMonth = DateTime(widget.initialDate.year, widget.initialDate.month);
  }

  void _changeMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) => _FrostedSurface(
    borderRadius: BorderRadius.circular(28),
    tintColor: _popupTintColor,
    tintOpacity: _popupTintOpacity,
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
    blurSigma: 14,
    prominentShadow: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: AppText(
                MaterialLocalizations.of(context)
                    .formatMonthYear(_visibleMonth),
                style: const TextStyle(
                  color: _ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _PopIconButton(
              tooltip: localizeAppText('Bulan sebelumnya'),
              onPressed: () => _changeMonth(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            const SizedBox(width: 4),
            _PopIconButton(
              tooltip: localizeAppText('Bulan berikutnya'),
              onPressed: () => _changeMonth(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final day in ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'])
              Expanded(
                child: Center(
                  child: AppText(
                    day,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        _buildMonthGrid(),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _ImportDialogPill(
              label: 'Batal',
              labelOffset: 0,
              onPressed: () => Navigator.pop(context),
            ),
            const SizedBox(width: 8),
            _ImportDialogPill(
              label: 'Pilih',
              blue: true,
              labelOffset: 0,
              onPressed: () => Navigator.pop(context, _selectedDate),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _buildMonthGrid() {
    final firstWeekday = DateTime(
      _visibleMonth.year,
      _visibleMonth.month,
      1,
    ).weekday;
    final daysInMonth = DateTime(
      _visibleMonth.year,
      _visibleMonth.month + 1,
      0,
    ).day;
    final cellCount = ((firstWeekday - 1 + daysInMonth + 6) ~/ 7) * 7;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisExtent: 42,
      ),
      itemCount: cellCount,
      itemBuilder: (context, index) {
        final day = index - firstWeekday + 2;
        if (day < 1 || day > daysInMonth) return const SizedBox.shrink();
        final date = DateTime(_visibleMonth.year, _visibleMonth.month, day);
        final selected =
            date.year == _selectedDate.year &&
            date.month == _selectedDate.month &&
            date.day == _selectedDate.day;
        return Padding(
          padding: const EdgeInsets.all(2),
          child: _ButtonPop(
            intensity: .45,
            child: Material(
              color: selected ? _blue : Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                hoverColor: selected
                    ? Colors.white.withValues(alpha: .18)
                    : _blue.withValues(alpha: .14),
                highlightColor: selected
                    ? Colors.white.withValues(alpha: .22)
                    : _blue.withValues(alpha: .18),
                splashColor: selected
                    ? Colors.white.withValues(alpha: .24)
                    : _blue.withValues(alpha: .20),
                onTap: () => setState(() => _selectedDate = date),
                child: Center(
                  child: AppText(
                    '$day',
                    style: TextStyle(
                      color: selected ? Colors.white : _ink,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
