part of 'main.dart';

class _StockDialogResult {
  const _StockDialogResult({required this.productId, required this.stock});

  final String productId;
  final StockData stock;
}

class _StockEditIconButton extends StatefulWidget {
  const _StockEditIconButton({required this.onPressed});

  final Future<void> Function() onPressed;

  @override
  State<_StockEditIconButton> createState() => _StockEditIconButtonState();
}

class _StockEditIconButtonState extends State<_StockEditIconButton> {
  bool _highlighted = false;
  bool _editorOpen = false;

  Future<void> _openEditor() async {
    setState(() => _editorOpen = true);
    try {
      await widget.onPressed();
    } finally {
      if (mounted) setState(() => _editorOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) => _ButtonPop(
    child: Tooltip(
      message: localizeAppText('Edit stok'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onHighlightChanged: (value) {
              if (!mounted) return;
              final renderObject = context.findRenderObject();
              if (renderObject is RenderBox && !renderObject.hasSize) return;
              setState(() => _highlighted = value);
            },
            onTap: _openEditor,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: _highlighted || _editorOpen
                    ? _blue.withValues(alpha: .12)
                    : Colors.transparent,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.edit_outlined,
                size: 16,
                color: _highlighted || _editorOpen ? _blue : _ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _StockProductSummary {
  const _StockProductSummary({
    required this.product,
    required this.balances,
    required this.total,
  });

  final Product product;
  final List<MapEntry<String, double>> balances;
  final double total;
}

class _StockProductsGrid extends StatefulWidget {
  const _StockProductsGrid({
    required this.products,
    required this.onEdit,
    required this.onDelete,
  });

  final List<_StockProductSummary> products;
  final ValueChanged<Product> onEdit;
  final ValueChanged<Product> onDelete;

  @override
  State<_StockProductsGrid> createState() => _StockProductsGridState();
}

class _StockProductsGridState extends State<_StockProductsGrid> {
  final _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Drag? _pageDrag;

  bool _passScrollToPage(ScrollNotification n) {
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (position == null) return false;

    if (n is OverscrollNotification && n.dragDetails != null) {
      // Jari masih nempel & list udah mentok: halaman ikut digeser.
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
      // List dilempar lalu mentok: lanjutin luncurannya di halaman.
      position.goBallistic(n.velocity);
    } else if (n is ScrollUpdateNotification && _pageDrag != null) {
      // Jari balik arah, list gerak lagi: lepas halaman.
      _endPageDrag(0);
    } else if (n is ScrollEndNotification && _pageDrag != null) {
      // Jari diangkat: halaman meluncur sesuai kecepatan jari.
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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 900
          ? 5
          : constraints.maxWidth >= 500
          ? 2
          : 1;
      const tileHeight = 224.0;
      const rowSpacing = 9.0;

      if (columns == 1) {
        final count = widget.products.length;
        final visible = count < 3 ? count : 3;
        return SizedBox(
          height: tileHeight * visible + rowSpacing * (visible - 1),
          child: NotificationListener<ScrollNotification>(
            onNotification: _passScrollToPage,
            child: !Platform.isAndroid
                ? DesktopSmoothScroll(
                    builder: (context, controller, wrapChild) =>
                        ListView.builder(
                          controller: controller,
                          padding: EdgeInsets.zero,
                          physics: const ClampingScrollPhysics(),
                          itemCount: count,
                          itemBuilder: (context, index) => wrapChild(
                            Padding(
                              padding: EdgeInsets.only(
                                bottom: index == count - 1 ? 0 : rowSpacing,
                              ),
                              child: SizedBox(
                                height: tileHeight,
                                child: _StockProductTile(
                                  summary: widget.products[index],
                                  onEdit: () => widget.onEdit(
                                    widget.products[index].product,
                                  ),
                                  onDelete: () => widget.onDelete(
                                    widget.products[index].product,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    physics: const ClampingScrollPhysics(),
                    itemCount: count,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: rowSpacing),
                    itemBuilder: (context, index) => SizedBox(
                      height: tileHeight,
                      child: _StockProductTile(
                        summary: widget.products[index],
                        onEdit: () =>
                            widget.onEdit(widget.products[index].product),
                        onDelete: () =>
                            widget.onDelete(widget.products[index].product),
                      ),
                    ),
                  ),
          ),
        );
      }
      final pageSize = columns * 3;
      final pageCount = (widget.products.length / pageSize).ceil();
      final page = pageCount == 0 ? 0 : _currentPage.clamp(0, pageCount - 1);
      if (page != _currentPage) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_pageController.hasClients) return;
          _pageController.jumpToPage(page);
          setState(() => _currentPage = page);
        });
      }
      final gridHeight = tileHeight * 3 + rowSpacing * 2;
      return Column(
        children: [
          SizedBox(
            height: gridHeight,
            child: PageView.builder(
              controller: _pageController,
              itemCount: pageCount,
              onPageChanged: (index) => setState(() => _currentPage = index),
              itemBuilder: (context, pageIndex) {
                final start = pageIndex * pageSize;
                final end = (start + pageSize)
                    .clamp(0, widget.products.length)
                    .toInt();
                final pageProducts = widget.products.sublist(start, end);
                return GridView.builder(
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: pageProducts.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent: tileHeight,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: rowSpacing,
                  ),
                  itemBuilder: (context, index) => _StockProductTile(
                    summary: pageProducts[index],
                    onEdit: () => widget.onEdit(pageProducts[index].product),
                    onDelete: () =>
                        widget.onDelete(pageProducts[index].product),
                  ),
                );
              },
            ),
          ),
          if (pageCount > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _PopIconButton(
                  tooltip: localizeAppText('Halaman sebelumnya'),
                  onPressed: page > 0
                      ? () => _pageController.previousPage(
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeInOutCubic,
                        )
                      : null,
                  style: IconButton.styleFrom(
                    foregroundColor: page > 0 ? _blue : _muted,
                    backgroundColor: Colors.white.withValues(alpha: .38),
                    minimumSize: const Size(30, 30),
                    padding: EdgeInsets.zero,
                  ),
                  icon: const Icon(Icons.chevron_left, size: 19),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: AppText(
                    'Halaman ${page + 1} dari $pageCount',
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _PopIconButton(
                  tooltip: localizeAppText('Halaman berikutnya'),
                  onPressed: page + 1 < pageCount
                      ? () => _pageController.nextPage(
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeInOutCubic,
                        )
                      : null,
                  style: IconButton.styleFrom(
                    foregroundColor: page + 1 < pageCount ? _blue : _muted,
                    backgroundColor: Colors.white.withValues(alpha: .38),
                    minimumSize: const Size(30, 30),
                    padding: EdgeInsets.zero,
                  ),
                  icon: const Icon(Icons.chevron_right, size: 19),
                ),
              ],
            ),
          ],
        ],
      );
    },
  );
}

class _StockProductTile extends StatelessWidget {
  const _StockProductTile({
    required this.summary,
    required this.onEdit,
    required this.onDelete,
  });

  final _StockProductSummary summary;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    bool isLowStock(num quantity) => quantity <= 5;
    final sortedBalances = [...summary.balances]
      ..sort((a, b) => a.value.compareTo(b.value));
    final hasColorRows = sortedBalances.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .44),
        border: Border.all(color: _ink.withValues(alpha: .09)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: AppText.raw(
                  summary.product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 3),
              _StockEditIconButton(onPressed: () async => onEdit()),
              _PopIconButton(
                tooltip: localizeAppText('Hapus semua stok'),
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded, size: 17),
                style: IconButton.styleFrom(
                  foregroundColor: _red,
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  minimumSize: const Size(28, 28),
                  padding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Divider(height: 1, thickness: 1, color: _ink.withValues(alpha: .08)),
          const SizedBox(height: 4),
          if (hasColorRows)
            Expanded(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Row(
                      children: [
                        const Expanded(
                          child: AppText(
                            'VARIAN',
                            style: TextStyle(
                              color: _muted,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: .35,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 70,
                          child: AppText(
                            'STOK',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _muted,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: .35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _smoothScroll(
                      child: Column(
                        children: [
                          for (
                            var index = 0;
                            index < sortedBalances.length;
                            index++
                          )
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 1),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: AppText(
                                          sortedBalances[index].key.isEmpty
                                              ? 'Tanpa warna'
                                              : sortedBalances[index].key,
                                          translate:
                                              sortedBalances[index].key.isEmpty,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: _ink,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        width: 70,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                (isLowStock(
                                                          sortedBalances[index]
                                                              .value,
                                                        )
                                                        ? _red
                                                        : _ink)
                                                    .withValues(alpha: .1),
                                            borderRadius: BorderRadius.circular(
                                              7,
                                            ),
                                          ),
                                          child: AppText(
                                            '${formatNumber(sortedBalances[index].value)} pcs',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color:
                                                  isLowStock(
                                                    sortedBalances[index].value,
                                                  )
                                                  ? _red
                                                  : _ink,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (index < sortedBalances.length - 1)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: 2,
                                        bottom: 1,
                                      ),
                                      child: Divider(
                                        height: 1,
                                        thickness: 1,
                                        color: _ink.withValues(alpha: .06),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (sortedBalances.length > 7)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.keyboard_double_arrow_down_rounded,
                        size: 15,
                        color: _muted.withValues(alpha: .75),
                      ),
                    ),
                ],
              ),
            )
          else
            Expanded(
              child: Align(
                alignment: Alignment.topLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: (isLowStock(summary.total) ? _red : _muted)
                        .withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: AppText(
                    '${formatNumber(summary.total)} pcs',
                    style: TextStyle(
                      color: isLowStock(summary.total) ? _red : _muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StockDialog extends StatefulWidget {
  const _StockDialog({
    required this.products,
    required this.initialProduct,
    required this.onSaveAndAdd,
    this.editCurrentBalance = false,
    this.initialBalances = const {},
  });

  final List<Product> products;
  final Product initialProduct;
  final Future<void> Function(_StockDialogResult result) onSaveAndAdd;
  final bool editCurrentBalance;
  final Map<String, double> initialBalances;

  @override
  State<_StockDialog> createState() => _StockDialogState();
}

class _StockDialogState extends State<_StockDialog> {
  int get _rowCount =>
      _availableColors.length > 6 ? _availableColors.length : 6;

  final _formKey = GlobalKey<FormState>();
  late List<TextEditingController> _quantities;
  late Product _selectedProduct;
  late List<String?> _selectedColors;
  late String _date;
  bool _saving = false;
  bool _emptyBulkError = false;

  bool get _isFirst => _selectedProduct.stock == null;
  StockData? get _initial => _selectedProduct.stock;

  @override
  void initState() {
    super.initState();
    _selectedProduct = widget.initialProduct;
    _quantities = List.generate(_rowCount, (_) => TextEditingController());
    _selectedColors = _defaultSelectedColors();
    if (widget.editCurrentBalance) {
      final colors = _availableColors;
      for (var index = 0; index < _rowCount && index < colors.length; index++) {
        _quantities[index].text = _formatStockInput(
          _balanceForColor(colors[index]),
        );
      }
    }
    _date = DateTime.now().toIso8601String().substring(0, 10);
  }

  List<String?> _defaultSelectedColors() {
    final colors = _availableColors;
    return List.generate(
      _rowCount,
      (index) => colors.isEmpty
          ? ''
          : index < colors.length
          ? colors[index]
          : null,
    );
  }

  List<String> get _availableColors => {
    ..._selectedProduct.colors,
    if (widget.editCurrentBalance) ...widget.initialBalances.keys,
  }.where((color) => color.isNotEmpty).toList();

  void _resizeQuantityControllers() {
    while (_quantities.length < _rowCount) {
      _quantities.add(TextEditingController());
    }
    while (_quantities.length > _rowCount) {
      _quantities.removeLast().dispose();
    }
  }

  double _balanceForColor(String? color) =>
      widget.initialBalances[color ?? ''] ?? 0;

  double _quantityAt(int index) => _parseDecimal(_quantities[index].text);

  String _formatStockInput(double value) {
    final raw = value.toString();
    return raw.endsWith('.0')
        ? raw.substring(0, raw.length - 2)
        : raw.replaceAll('.', ',');
  }

  void _selectProduct(String? productId) {
    final product = widget.products
        .where((item) => item.id == productId)
        .firstOrNull;
    if (product == null) return;
    setState(() {
      _selectedProduct = product;
      _resizeQuantityControllers();
      _selectedColors = _defaultSelectedColors();
      for (final quantity in _quantities) {
        quantity.clear();
      }
    });
  }

  void _selectColor(int index, String? color) {
    setState(() {
      _selectedColors[index] = color;
      if (widget.editCurrentBalance && color != null) {
        _quantities[index].text = _formatStockInput(_balanceForColor(color));
      }
    });
  }

  Future<void> _submit({required bool addAnother}) async {
    final activeRows = [
      for (var index = 0; index < _rowCount; index++)
        if (_quantities[index].text.trim().isNotEmpty) index,
    ];
    if (activeRows.isEmpty) {
      setState(() => _emptyBulkError = true);
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final entries = <StockEntry>[];
    for (final index in activeRows) {
      final color = _selectedColors[index];
      if (color == null) continue;
      final quantity = _quantityAt(index);
      final currentBalance = _balanceForColor(color);
      final stockChange = widget.editCurrentBalance
          ? quantity - currentBalance
          : quantity;
      if (stockChange == 0) continue;
      entries.add(
        StockEntry(
          date: _date,
          qty: stockChange,
          note: widget.editCurrentBalance
              ? 'Penyesuaian stok'
              : _isFirst
              ? 'Stok awal'
              : 'Tambah stok',
          color: color,
        ),
      );
    }
    if (entries.isEmpty && widget.editCurrentBalance) {
      Navigator.pop(context);
      return;
    }
    final result = _StockDialogResult(
      productId: _selectedProduct.id,
      stock: StockData(log: [...?_initial?.log, ...entries]),
    );
    if (!addAnother) {
      Navigator.pop(context, result);
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.onSaveAndAdd(result);
      if (!mounted) return;
      for (final quantity in _quantities) {
        quantity.clear();
      }
      setState(() {
        _selectedColors = _defaultSelectedColors();
        _emptyBulkError = false;
      });
      setState(() => _saving = false);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      rethrow;
    }
  }

  Widget _quantityField(int index) => _textField(
    _quantities[index],
    index > 0
        ? null
        : widget.editCurrentBalance
        ? 'Stok'
        : 'Jumlah',
    inputTextOffset: _stockDialogInputOffset,
    keyboard: const TextInputType.numberWithOptions(decimal: true),
    positiveDecimalOnly: true,
    suffixText: 'pcs',
    errorBuilder: (context, errorText) =>
        _inputErrorLabel(context, errorText, baseOffset: -13),
    validator: (value) {
      if (value == null || value.trim().isEmpty) return null;
      final quantity = _parseDecimal(value);
      if (_selectedColors[index] == null) return 'Warna wajib diisi';
      if (List.generate(_rowCount, (otherIndex) => otherIndex).any(
        (otherIndex) =>
            otherIndex != index &&
            _selectedColors[otherIndex] == _selectedColors[index] &&
            _selectedColors[index]?.isNotEmpty == true,
      )) {
        return 'Warna sudah dipilih';
      }
      if (!widget.editCurrentBalance && quantity < 0) {
        return 'Jumlah tidak boleh negatif';
      }
      if (!widget.editCurrentBalance && !_isFirst && quantity == 0) {
        return 'Jumlah tidak boleh 0';
      }
      return null;
    },
  );

  Widget _colorDropdown(int index) => _stockDropdown(
    label: index == 0 ? 'Warna' : null,
    value: _selectedColors[index] ?? '',
    options: [
      for (final color in _availableColors)
        if (color == _selectedColors[index] ||
            !_selectedColors.asMap().entries.any(
              (entry) => entry.key != index && entry.value == color,
            ))
          (color, color),
    ],
    onChanged: (value) => _selectColor(index, value),
  );

  Widget _bulkRow(int index) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: _quantityField(index)),
      if (_availableColors.isNotEmpty) ...[
        const SizedBox(width: 10),
        Expanded(child: _colorDropdown(index)),
      ],
    ],
  );

  @override
  void dispose() {
    for (final quantity in _quantities) {
      quantity.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 480, maxHeight: 680),
    child: Material(
      color: Colors.transparent,
      child: _FrostedSurface(
        borderRadius: BorderRadius.circular(26),
        tintColor: _popupTintColor,
        tintOpacity: _popupTintOpacity,
        padding: const EdgeInsets.all(24),
        blurSigma: 12,
        prominentShadow: true,
        child: Form(
          key: _formKey,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: AppText(
                          widget.editCurrentBalance
                              ? 'Edit stok'
                              : _isFirst
                              ? 'Aktifkan stok'
                              : 'Tambah stok',
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      _PopIconButton(
                        tooltip: localizeAppText('Tutup'),
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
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
                  const SizedBox(height: 10),
                  if (!widget.editCurrentBalance) ...[
                    _stockDropdown(
                      label: 'Produk',
                      value: _selectedProduct.id,
                      options: [
                        for (final product in widget.products)
                          (product.id, product.name),
                      ],
                      onChanged: _selectProduct,
                    ),
                    const SizedBox(height: 10),
                  ],
                  for (var index = 0; index < _rowCount; index++) ...[
                    if (index > 0) const SizedBox(height: 8),
                    _bulkRow(index),
                  ],
                  if (_emptyBulkError) ...[
                    const SizedBox(height: 6),
                    const AppText(
                      'Isi minimal satu jumlah stok.',
                      style: TextStyle(
                        color: _red,
                        fontSize: 12,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                  if (_isFirst) ...[
                    const SizedBox(height: 8),
                    const AppText(
                      'Penjualan pada tanggal stok awal dan sesudahnya akan mengurangi jumlah tersedia.',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 12,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Align(
                      alignment: Alignment.bottomRight,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _ImportDialogPill(
                            label: 'Batal',
                            labelOffset: -1,
                            onPressed: _saving
                                ? null
                                : () => Navigator.pop(context),
                          ),
                          if (!widget.editCurrentBalance)
                            _ImportDialogPill(
                              label: 'Simpan & tambah lagi',
                              labelOffset: -1,
                              onPressed: _saving
                                  ? null
                                  : () => _submit(addAnother: true),
                            ),
                          _ImportDialogPill(
                            label: widget.editCurrentBalance
                                ? 'Simpan perubahan'
                                : 'Simpan',
                            blue: true,
                            labelOffset: -1,
                            onPressed: _saving
                                ? null
                                : () => _submit(addAnother: false),
                          ),
                        ],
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
  );
}
