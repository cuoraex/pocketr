part of 'main.dart';

class _SalesTable extends StatefulWidget {
  const _SalesTable({
    required this.sales,
    required this.emptyState,
    required this.hasBottomNavigation,
    required this.total,
    required this.onEdit,
    required this.onDelete,
    required this.onCopyOrder,
  });
  final List<Sale> sales;
  final Widget emptyState;
  final bool hasBottomNavigation;
  final double total;
  final ValueChanged<Sale> onEdit;
  final ValueChanged<Sale> onDelete;
  final ValueChanged<String> onCopyOrder;

  @override
  State<_SalesTable> createState() => _SalesTableState();
}

class _SalesTableState extends State<_SalesTable> {
  static const _actionsColumnWidth = 132.0;
  // Lebar relatif kolom tabel desktop (dipakai header, baris, dan total).
  static const _flexProduct = 11;
  static const _flexOrder = 8;
  static const _flexColumn = 7;
  static const _pageSizes = [25, 50, 100];
  static const _rowsPerPageMenuDropup = true;
  OverlayEntry? _paginationOverlayEntry;
  bool _dockInsertScheduled = false;
  bool _paginationOverlayUpdateScheduled = false;
  bool _rowsPerPageMenuOpen = false;
  final ValueNotifier<bool> _dockShown = ValueNotifier<bool>(false);
  int _rowsPerPage = 25;
  int _pageIndex = 0;

  List<Sale> get sales => widget.sales;
  double get total => widget.total;
  ValueChanged<Sale> get onEdit => widget.onEdit;
  ValueChanged<Sale> get onDelete => widget.onDelete;
  ValueChanged<String> get onCopyOrder => widget.onCopyOrder;

  @override
  void didUpdateWidget(covariant _SalesTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameSales(oldWidget.sales, widget.sales)) {
      _pageIndex = 0;
      _schedulePaginationOverlayUpdate();
    }
  }

  void _schedulePaginationOverlayUpdate() {
    if (_paginationOverlayEntry == null || _paginationOverlayUpdateScheduled) {
      return;
    }
    _paginationOverlayUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _paginationOverlayUpdateScheduled = false;
      if (!mounted) return;
      _paginationOverlayEntry?.markNeedsBuild();
    });
  }

  void _schedulePaginationDockSync() {
    if (_paginationOverlayEntry != null || _dockInsertScheduled) return;
    _dockInsertScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _dockInsertScheduled = false;
      if (!mounted || sales.isEmpty) return;
      _insertPaginationDock();
    });
  }

  void _insertPaginationDock() {
    if (_paginationOverlayEntry != null) return;
    final salesContext = context;
    final entry = OverlayEntry(
      builder: (overlayContext) {
        final pageCount = sales.isEmpty
            ? 1
            : (sales.length + _rowsPerPage - 1) ~/ _rowsPerPage;
        final pageIndex = _pageIndex.clamp(0, pageCount - 1);
        final startIndex = pageIndex * _rowsPerPage;
        final pageLength = (sales.length - startIndex)
            .clamp(0, _rowsPerPage)
            .toInt();
        var dockLeft = 0.0;
        if (!widget.hasBottomNavigation) {
          final salesObject = salesContext.findRenderObject();
          final overlayObject = Overlay.of(overlayContext).context
              .findRenderObject();
          if (salesObject is! RenderBox || overlayObject is! RenderBox) {
            throw StateError('Tidak bisa menentukan posisi daftar penjualan.');
          }
          dockLeft =
              overlayObject
                  .globalToLocal(salesObject.localToGlobal(Offset.zero))
                  .dx -
              24;
        }
        // HP: versi compact dengan kaca yang sama persis dengan nav bar bawah.
        final paginationSurface = widget.hasBottomNavigation
            ? Material(
                color: Colors.transparent,
                child: _navGlassSurface(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4.5,
                    ),
                    child: _paginationControlsCompact(
                      start: startIndex + 1,
                      end: startIndex + pageLength,
                      total: sales.length,
                      pageIndex: pageIndex,
                      pageCount: pageCount,
                    ),
                  ),
                ),
              )
            : Transform.scale(
          scale: .9,
          alignment: Alignment.centerLeft,
          child: Material(
            color: Colors.transparent,
            child: SizedBox(
              // Lebar tetap khusus desktop agar bentuk kapsul tidak berubah
              // saat jumlah halaman / digit angka membesar.
              width: 560,
              child: _FrostedSurface(
                borderRadius: BorderRadius.circular(99),
                tintColor: const Color(0xfff5faff),
                tintOpacity: .66,
                blurSigma: 18,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: _paginationControls(
                  start: startIndex + 1,
                  end: startIndex + pageLength,
                  total: sales.length,
                  pageIndex: pageIndex,
                  pageCount: pageCount,
                ),
              ),
            ),
          ),
        );
        // Animasi: naik/turun mulus tanpa AnimatedOpacity supaya BackdropFilter
        // (frosted glass) langsung aktif sejak frame pertama tanpa berkedip.
        final animatedSurface = ValueListenableBuilder<bool>(
          valueListenable: _dockShown,
          child: paginationSurface,
          builder: (context, shown, child) => IgnorePointer(
            ignoring: !shown,
            child: AnimatedSlide(
              offset: shown ? Offset.zero : const Offset(0, 1.4),
              duration: const Duration(milliseconds: 300),
              curve: shown
                  ? const Cubic(0.22, 1.0, 0.36, 1.0)
                  : Curves.easeInCubic,
              child: child!,
            ),
          ),
        );
        return Positioned(
          left: dockLeft,
          right: widget.hasBottomNavigation ? 0 : null,
          bottom: widget.hasBottomNavigation ? 88 : 12,
          child: Offstage(
            offstage: sales.isEmpty,
            child: widget.hasBottomNavigation
                ? Padding(
                    // 15 = sama dengan jarak tepi nav bar bawah
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                    child: animatedSurface,
                  )
                : animatedSurface,
          ),
        );
      },
    );
    _paginationOverlayEntry = entry;
    Overlay.of(context).insert(entry);
    _paginationDockCount.value++;
    // Mulai animasi muncul setelah frame pertama selesai
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _dockShown.value = true;
    });
  }

  void _removePaginationDock() {
    final hadEntry = _paginationOverlayEntry != null;
    _paginationOverlayEntry?.remove();
    _paginationOverlayEntry?.dispose();
    _paginationOverlayEntry = null;
    if (hadEntry) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _paginationDockCount.value--;
      });
    }
  }

  void _updatePaginationState(VoidCallback update) {
    setState(update);
    _paginationOverlayEntry?.markNeedsBuild();
  }

  void _changePage(int pageIndex) {
    _updatePaginationState(() => _pageIndex = pageIndex);
  }

  @override
  void dispose() {
    _removePaginationDock();
    super.dispose();
  }

  bool _sameSales(List<Sale> first, List<Sale> second) {
    if (identical(first, second)) return true;
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (first[index].id != second[index].id) return false;
    }
    return true;
  }

  Future<void> _showRowsPerPageMenu(BuildContext buttonContext) async {
    if (_rowsPerPageMenuOpen) {
      Navigator.of(buttonContext).maybePop();
      return;
    }
    _rowsPerPageMenuOpen = true;
    try {
      final selected = await _showFrostedOptionsMenu(
        buttonContext,
        values: _pageSizes,
        selectedValue: _rowsPerPage,
        labelFor: (size) => '$size baris',
      );
      if (selected == null || !mounted) return;
      _updatePaginationState(() {
        _rowsPerPage = selected;
        _pageIndex = 0;
      });
    } finally {
      _rowsPerPageMenuOpen = false;
    }
  }

  Future<int?> _showFrostedOptionsMenu(
    BuildContext buttonContext, {
    required List<int> values,
    required int selectedValue,
    required String Function(int) labelFor,
  }) async {
    final buttonObject = buttonContext.findRenderObject();
    final overlayObject = Overlay.of(buttonContext).context.findRenderObject();
    if (buttonObject is! RenderBox || overlayObject is! RenderBox) {
      throw StateError('Tidak bisa menentukan posisi menu pagination.');
    }

    final origin = buttonObject.localToGlobal(
      Offset.zero,
      ancestor: overlayObject,
    );
    final rect = origin & buttonObject.size;
    final preferredHeight = values.length * 44.0 + 8;
    final spaceAbove = (rect.top - 8).clamp(0.0, overlayObject.size.height);
    final spaceBelow = (overlayObject.size.height - rect.bottom - 8).clamp(
      0.0,
      overlayObject.size.height,
    );
    final availableHeight = _rowsPerPageMenuDropup ? spaceAbove - 10 : spaceBelow;
    if (availableHeight <= 0) {
      throw StateError('Tidak ada ruang untuk membuka menu pagination.');
    }

    final menuHeight = preferredHeight.clamp(0.0, availableHeight).toDouble();
    final maxWidth = (overlayObject.size.width - 16).clamp(
      0.0,
      double.infinity,
    );
    final menuWidth =
        (buttonObject.size.width < 112 ? 112.0 : buttonObject.size.width)
            .clamp(0.0, maxWidth)
            .toDouble();
    final menuLeft = (rect.center.dx - menuWidth / 2)
        .clamp(8.0, overlayObject.size.width - menuWidth - 8)
        .toDouble();
    final menuTop = _rowsPerPageMenuDropup
        ? rect.top - menuHeight - 10
        : rect.bottom;

    final selected = await showGeneralDialog<int>(
      context: buttonContext,
      useRootNavigator: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(buttonContext)
          .modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 260),
      // Tanpa ini Flutter otomatis pakai fade, dan blur jadi telat muncul.
      transitionBuilder: (_, _, _, child) => child,
      pageBuilder: (dialogContext, animation, secondaryAnimation) => Stack(
        children: [
          Positioned(
            left: menuLeft,
            top: menuTop,
            width: menuWidth,
            child: _GlassMenuReveal(
              animation: animation,
              height: menuHeight,
              dropUp: _rowsPerPageMenuDropup,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final value in values)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          hoverColor: Colors.white.withValues(
                            alpha: .48,
                          ),
                          splashColor: Colors.white.withValues(
                            alpha: .3,
                          ),
                          onTap: () =>
                              Navigator.pop(dialogContext, value),
                          child: SizedBox(
                            height: 40,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: AppText(
                                      labelFor(value),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _ink,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  if (value == selectedValue)
                                    const Icon(
                                      Icons.check_rounded,
                                      color: _blue,
                                      size: 17,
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
            ),
          ),
        ],
      ),
    );
    return selected;
  }

  @override
  Widget build(BuildContext context) {
    if (sales.isEmpty) return widget.emptyState;
    return LayoutBuilder(
      builder: (context, constraints) {
        _schedulePaginationDockSync();
        final compact = constraints.maxWidth < 620;
        final pageCount = (sales.length + _rowsPerPage - 1) ~/ _rowsPerPage;
        final pageIndex = _pageIndex.clamp(0, pageCount - 1);
        final startIndex = pageIndex * _rowsPerPage;
        final pageSales = sales
            .skip(startIndex)
            .take(_rowsPerPage)
            .toList(growable: false);
        final totalHpp = sales.fold<double>(
          0,
          (sum, sale) => sum + sale.qty * sale.hpp,
        );
        final totalProfit = total - totalHpp;
        Widget footerMoney(String text, {Color? color}) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: AppText(
            text,
            maxLines: 1,
            textAlign: TextAlign.end,
            style: TextStyle(fontWeight: FontWeight.w800, color: color),
          ),
        );
        return Column(
          children: [
            _header(compact),
            const SizedBox(height: 5),
            for (var index = 0; index < pageSales.length; index++) ...[
              if (index > 0) ...[
                const SizedBox(height: 5),
                Divider(height: 1, color: _ink.withValues(alpha: .1)),
                const SizedBox(height: 5),
              ],
              _row(pageSales[index], compact),
            ],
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
                        'Total harga produk · semua halaman',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    AppText(
                      formatMoney(total),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ] else ...[
                    const Expanded(
                      flex: _flexProduct,
                      child: AppText(
                        'Total · semua halaman',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Spacer(flex: _flexOrder),
                    const Spacer(flex: _flexColumn),
                    const Spacer(flex: _flexColumn),
                    Expanded(
                      flex: _flexColumn,
                      child: footerMoney(formatMoney(total)),
                    ),
                    Expanded(
                      flex: _flexColumn,
                      child: footerMoney(formatMoney(totalHpp)),
                    ),
                    Expanded(
                      flex: _flexColumn,
                      child: footerMoney(
                        formatMoney(totalProfit),
                        color: totalProfit < 0 ? _red : _green,
                      ),
                    ),
                    const SizedBox(width: _actionsColumnWidth),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _paginationControls({
    required int start,
    required int end,
    required int total,
    required int pageIndex,
    required int pageCount,
  }) => Row(
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppText(
            'Baris per halaman',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 34,
            child: Builder(
              builder: (buttonContext) => _ButtonPop(
                animateHoverScale: false,
                animatePressScale: false,
                child: InkWell(
                  onTap: () => _showRowsPerPageMenu(buttonContext),
                  borderRadius: BorderRadius.circular(99),
                  child: _FrostedSurface(
                    borderRadius: BorderRadius.circular(99),
                    tintColor: const Color(0xfff5faff),
                    tintOpacity: .62,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    shadow: false,
                    blurSigma: 18,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(
                          '$_rowsPerPage',
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 5),
                        const Icon(Icons.expand_more_rounded, size: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: AppText(
              '$start–$end dari $total',
              maxLines: 1,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ),
        ),
      ),
      const SizedBox(width: 12),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _paginationArrow(
            icon: Icons.chevron_left_rounded,
            tooltip: localizeAppText('Halaman sebelumnya'),
            enabled: pageIndex > 0,
            onPressed: () => _changePage(pageIndex - 1),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 76,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AppText(
                '${pageIndex + 1} / $pageCount',
                maxLines: 1,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _paginationArrow(
            icon: Icons.chevron_right_rounded,
            tooltip: localizeAppText('Halaman berikutnya'),
            enabled: pageIndex + 1 < pageCount,
            onPressed: () => _changePage(pageIndex + 1),
          ),
        ],
      ),
    ],
  );

  // Navigasi halaman versi compact (HP). Semua ukuran di sini bisa dikecilkan
  // atau dibesarkan sesuai selera: tinggi tombol 28, font 11.
  Widget _paginationControlsCompact({
    required int start,
    required int end,
    required int total,
    required int pageIndex,
    required int pageCount,
  }) => Row(
    children: [
      Builder(
        builder: (buttonContext) => _ButtonPop(
          animateHoverScale: false,
          animatePressScale: false,
          child: InkWell(
            onTap: () => _showRowsPerPageMenu(buttonContext),
            borderRadius: BorderRadius.circular(99),
            child: Container(
              width: 100, // lebar tetap, muat "100 baris"
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .5),
                borderRadius: BorderRadius.circular(99),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(
                      '$_rowsPerPage baris',
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(Icons.expand_more_rounded, size: 17),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 6),
      // Kotak teks lebarnya tetap; cuma teksnya yang mengecil kalau kepanjangan.
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: AppText(
            '$start–$end dari $total',
            maxLines: 1,
            style: const TextStyle(color: _muted, fontSize: 13),
          ),
        ),
      ),
      const SizedBox(width: 4),
      _paginationArrowCompact(
        icon: Icons.chevron_left_rounded,
        tooltip: localizeAppText('Halaman sebelumnya'),
        enabled: pageIndex > 0,
        onPressed: () => _changePage(pageIndex - 1),
      ),
      SizedBox(
        width: 50,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: AppText(
            '${pageIndex + 1} / $pageCount',
            maxLines: 1,
            style: const TextStyle(
              color: _ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      _paginationArrowCompact(
        icon: Icons.chevron_right_rounded,
        tooltip: localizeAppText('Halaman berikutnya'),
        enabled: pageIndex + 1 < pageCount,
        onPressed: () => _changePage(pageIndex + 1),
      ),
    ],
  );

  Widget _paginationArrowCompact({
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback onPressed,
  }) => SizedBox(
    width: 30,
    height: 30,
    child: _PopIconButton(
      onPressed: enabled ? onPressed : null,
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        foregroundColor: enabled ? _ink : _muted.withValues(alpha: .45),
        backgroundColor: Colors.white.withValues(alpha: .5),
        minimumSize: const Size(30, 30),
        padding: const EdgeInsets.all(5),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const CircleBorder(),
        overlayColor: Colors.transparent,
      ),
    ),
  );

  Widget _paginationArrow({
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback onPressed,
  }) => SizedBox(
    width: 34,
    height: 34,
    child: _PopIconButton(
      onPressed: enabled ? onPressed : null,
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        foregroundColor: enabled ? _ink : _muted.withValues(alpha: .45),
        backgroundColor: Colors.white.withValues(alpha: .62),
        minimumSize: const Size(34, 34),
        padding: const EdgeInsets.all(7),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const CircleBorder(),
        overlayColor: Colors.transparent,
      ),
    ),
  );

  Widget _header(bool compact) => Container(
    padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 12, vertical: 9),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .28),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Row(
      children: [
        Expanded(
          flex: compact ? 1 : _flexProduct,
          child: Padding(
            padding: EdgeInsets.only(right: compact ? 0 : 14),
            child: Row(
              children: [const AppText('Produk', style: _headerStyle)],
            ),
          ),
        ),
        if (compact) const SizedBox(width: 8),
        if (!compact)
          const Expanded(
            flex: _flexOrder,
            child: AppText(
              'Nomor pesanan',
              textAlign: TextAlign.center,
              style: _headerStyle,
            ),
          ),
        if (!compact)
          const Expanded(
            flex: _flexColumn,
            child: AppText(
              'Tanggal dipesan',
              textAlign: TextAlign.center,
              style: _headerStyle,
            ),
          ),
        if (!compact)
          const Expanded(
            flex: _flexColumn,
            child: AppText(
              'Rincian',
              textAlign: TextAlign.end,
              style: _headerStyle,
            ),
          ),
        Expanded(
          flex: compact ? 1 : _flexColumn,
          child: AppText(
            'Harga produk',
            textAlign: TextAlign.end,
            style: _headerStyle,
          ),
        ),
        if (!compact)
          const Expanded(
            flex: _flexColumn,
            child: AppText(
              'HPP',
              textAlign: TextAlign.end,
              style: _headerStyle,
            ),
          ),
        if (!compact)
          const Expanded(
            flex: _flexColumn,
            child: AppText(
              'Laba',
              textAlign: TextAlign.end,
              style: _headerStyle,
            ),
          ),
        if (compact) ...[
          const SizedBox(width: 8),
          const SizedBox(width: 64),
        ] else
          const SizedBox(width: _actionsColumnWidth),
      ],
    ),
  );

  Widget _row(Sale sale, bool compact) => InkWell(
    onTap: () => _showSaleDetail(sale),
    borderRadius: BorderRadius.circular(14),
    child: _rowContent(sale, compact),
  );

  Widget _rowContent(Sale sale, bool compact) {
    final orderNo = sale.orderNo.trim();
    final orderNoText = orderNo.isEmpty ? '—' : orderNo;
    final dateParts = sale.date.split('-');
    final date = dateParts.length == 3
        ? '${dateParts[2]}/${dateParts[1]}/${dateParts[0]}'
        : sale.date;
    final details = [
      '${formatNumber(sale.qty)} pcs',
      if (compact) date,
      if (sale.variant.isNotEmpty) sale.variant,
    ].join(' · ');
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PocketRActionButton(
          icon: null,
          label: 'Ubah',
          compact: true,
          labelOffset: -1,
          foregroundColor: _blue,
          onPressed: () => onEdit(sale),
        ),
        const SizedBox(width: 4),
        _PocketRActionButton(
          icon: null,
          label: 'Hapus',
          danger: true,
          compact: true,
          labelOffset: -1,
          onPressed: () => onDelete(sale),
        ),
      ],
    );
    final amount = AppText(
      formatMoney(sale.received),
      textAlign: TextAlign.end,
      style: const TextStyle(color: _ink, fontWeight: FontWeight.w800),
    );
    // HPP di data penjualan = per pcs, jadi total HPP = qty x HPP.
    final hppTotal = sale.qty * sale.hpp;
    final profit = sale.received - hppTotal;
    final profitColor = profit < 0 ? _red : _green;
    Widget money(
      String text,
      Color color, {
      FontWeight weight = FontWeight.w800,
    }) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: AppText(
        text,
        maxLines: 1,
        textAlign: TextAlign.end,
        style: TextStyle(color: color, fontWeight: weight),
      ),
    );

    if (compact) {
      final stackedControls = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PocketRActionButton(
            icon: null,
            label: 'Ubah',
            compact: true,
            fixedWidth: 64,
            labelOffset: -1,
            foregroundColor: _blue,
            onPressed: () => onEdit(sale),
          ),
          const SizedBox(height: 6),
          _PocketRActionButton(
            icon: null,
            label: 'Hapus',
            danger: true,
            compact: true,
            fixedWidth: 64,
            labelOffset: -1,
            onPressed: () => onDelete(sale),
          ),
        ],
      );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        // Kolom kiri & kanan dirata-bawahkan agar Harga/HPP/Laba sejajar
        // dengan baris qty dan tanggal.
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _name(sale, compact: true),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _orderNumber(orderNoText),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: AppText(
                            details,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: _muted, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    amount,
                    const SizedBox(height: 2),
                    AppText(
                      'HPP ${formatMoney(hppTotal)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                    AppText(
                      'Laba ${formatMoney(profit)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: profitColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Center(child: stackedControls),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(
        children: [
          Expanded(
            flex: _flexProduct,
            child: Padding(
              padding: const EdgeInsets.only(right: 14),
              child: _name(sale),
            ),
          ),
          Expanded(flex: _flexOrder, child: _orderNumber(orderNoText)),
          Expanded(
            flex: _flexColumn,
            child: AppText(
              date,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ),
          Expanded(
            flex: _flexColumn,
            child: AppText.raw(
              details,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ),
          Expanded(
            flex: _flexColumn,
            child: money(formatMoney(sale.received), _ink),
          ),
          Expanded(
            flex: _flexColumn,
            child: money(formatMoney(hppTotal), _ink, weight: FontWeight.w600),
          ),
          Expanded(
            flex: _flexColumn,
            child: money(formatMoney(profit), profitColor),
          ),
          SizedBox(
            width: _actionsColumnWidth,
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                alignment: Alignment.centerRight,
                fit: BoxFit.scaleDown,
                child: controls,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showSaleDetail(Sale sale) async {
    final orderNo = sale.orderNo.trim();
    final dateParts = sale.date.split('-');
    final date = dateParts.length == 3
        ? '${dateParts[2]}/${dateParts[1]}/${dateParts[0]}'
        : sale.date;
    final platform = switch (sale.platform.toLowerCase()) {
      'lazada' => 'Lazada',
      'shopee' => 'Shopee',
      'tiktok' => 'TikTok',
      'tokopedia' => 'Tokopedia',
      'manual' => 'Manual',
      _ => sale.platform.isEmpty ? 'Lainnya' : sale.platform,
    };
    final hppTotal = sale.qty * sale.hpp;
    final profit = sale.received - hppTotal;

    Widget line(
      String label,
      String value, {
      Color? color,
      bool bold = false,
      VoidCallback? onTap,
    }) {
      final valueText = AppText.raw(
        value,
        textAlign: TextAlign.end,
        style: TextStyle(
          color: color ?? _ink,
          fontSize: 13,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
        ),
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              child: AppText(
                label,
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ),
            Expanded(
              child: onTap == null
                  ? valueText
                  : InkWell(
                      onTap: onTap,
                      borderRadius: BorderRadius.circular(6),
                      child: valueText,
                    ),
            ),
          ],
        ),
      );
    }

    Widget divider() => Divider(height: 1, color: _ink.withValues(alpha: .1));

    final action = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x180f202c),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogContext, animation, secondaryAnimation) => Center(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 440,
                maxHeight: MediaQuery.sizeOf(dialogContext).height * .9,
              ),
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
                                'Detail pesanan',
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
                              onPressed: () => Navigator.pop(dialogContext),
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
                        const SizedBox(height: 8),
                        line('Marketplace', platform),
                        divider(),
                        line(
                          'Nomor pesanan',
                          orderNo.isEmpty ? '—' : orderNo,
                          color: orderNo.isEmpty ? _muted : _blue,
                          onTap: orderNo.isEmpty
                              ? null
                              : () => onCopyOrder(orderNo),
                        ),
                        divider(),
                        line('Tanggal', date),
                        divider(),
                        line('Produk', sale.productName),
                        divider(),
                        if (sale.variant.isNotEmpty) ...[
                          line('Varian', sale.variant),
                          divider(),
                        ],
                        line('Jumlah', '${formatNumber(sale.qty)} pcs'),
                        divider(),
                        line(
                          'Harga produk',
                          formatMoney(sale.received),
                          bold: true,
                        ),
                        divider(),
                        line('HPP', formatMoney(hppTotal)),
                        divider(),
                        line(
                          'Laba',
                          formatMoney(profit),
                          color: profit < 0 ? _red : _green,
                          bold: true,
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
    if (!mounted || action == null) return;
    if (action == 'edit') {
      onEdit(sale);
    } else if (action == 'delete') {
      onDelete(sale);
    }
  }

  Widget _orderNumber(String value) {
    final hasOrderNumber = value != '—';
    return Tooltip(
      message: localizeAppText(
        hasOrderNumber
            ? 'Klik untuk menyalin nomor pesanan'
            : 'Nomor pesanan kosong',
      ),
      child: InkWell(
        onTap: hasOrderNumber ? () => onCopyOrder(value) : null,
        mouseCursor: hasOrderNumber
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: AppText(
            value,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: hasOrderNumber ? _blue : _muted,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }

  Widget _name(Sale sale, {bool compact = false}) {
    final platform = sale.platform.toLowerCase();
    final color = switch (platform) {
      'lazada' => const Color(0xff0f146d),
      'shopee' => const Color(0xffee4d2d),
      'tiktok' => const Color(0xff000000),
      'tokopedia' => const Color(0xff03ac0e),
      'manual' => const Color(0xff0f766e),
      _ => const Color(0xff808080),
    };
    final avatarLabel = switch (platform) {
      'lazada' => 'L',
      'shopee' => 'S',
      'tiktok' => 'Tt',
      'tokopedia' => 'T',
      'manual' => 'M',
      _ => 'etc.',
    };
    return Row(
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: color,
          child: AppText(
            avatarLabel,
            style: TextStyle(
              color: Colors.white,
              fontSize: avatarLabel.length > 1 ? 9 : 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AppText.raw(
            sale.productName,
            maxLines: compact ? 1 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
            softWrap: !compact,
            style: const TextStyle(fontWeight: FontWeight.w500, height: 1.2),
          ),
        ),
      ],
    );
  }
}
