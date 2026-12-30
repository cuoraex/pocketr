part of 'main.dart';

class _ProductPickerClipper extends CustomClipper<Rect> {
  const _ProductPickerClipper();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-18, 0, size.width + 18, size.height);

  @override
  bool shouldReclip(covariant _ProductPickerClipper oldClipper) => false;
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({this.initial, required this.onSave});
  final Product? initial;
  final Future<void> Function(Product product) onSave;

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _colors;
  late final TextEditingController _sizes;
  final _nameFocusNode = FocusNode();
  bool _saving = false;
  bool _showNameError = false;

  @override
  void initState() {
    super.initState();
    _nameFocusNode.addListener(() {
      if (_nameFocusNode.hasFocus && _showNameError) {
        _showNameError = false;
        _formKey.currentState?.validate();
      }
    });
    _name = TextEditingController(text: widget.initial?.name ?? '');
    _colors = TextEditingController(
      text: widget.initial?.colors.join(', ') ?? '',
    );
    _sizes = TextEditingController(
      text: widget.initial?.sizes.join(', ') ?? '',
    );
  }

  @override
  void dispose() {
    _nameFocusNode.dispose();
    _name.dispose();
    _colors.dispose();
    _sizes.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await Future.delayed(const Duration(milliseconds: 300));
    if (mounted) Navigator.pop(context);
  }

  Future<void> _submit({required bool addAnother}) async {
    _showNameError = true;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    List<String> parse(TextEditingController controller) => controller.text
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList();
    final product = Product(
      id: widget.initial?.id,
      name: _name.text.trim(),
      materials: widget.initial?.materials ?? [],
      colors: widget.initial?.colors ?? parse(_colors),
      sizes: widget.initial?.sizes ?? parse(_sizes),
      variants: widget.initial?.variants ?? [],
      img: widget.initial?.img ?? '',
      stock: widget.initial?.stock,
      price: widget.initial?.price ?? 0,
    );
    try {
      await widget.onSave(product);
      if (!mounted) return;
      if (addAnother) {
        _name.clear();
        _colors.clear();
        _sizes.clear();
        _formKey.currentState!.reset();
      } else {
        await _close();
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        if (addAnother) _nameFocusNode.requestFocus();
      }
    }
  }

  Widget _variantField({
    required TextEditingController controller,
    required String hint,
    required VoidCallback onSubmit,
  }) => _liquidInputSurface(
    showBorder: false,
    minHeight: 40,
    verticalPadding: 0,
    inputTextOffset: _productDialogInputOffset,
    child: TextField(
      controller: controller,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => onSubmit(),
      textAlignVertical: TextAlignVertical.center,
      style: const TextStyle(color: _ink, fontSize: 13, height: 1),
      decoration: InputDecoration(
        hintText: localizeAppText(hint),
        hintStyle: const TextStyle(color: Color(0xff8da0ae), fontSize: 13),
        filled: false,
        isDense: true,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        contentPadding: _singleLineInputPadding,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isNew = widget.initial == null;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 440,
          maxHeight: MediaQuery.sizeOf(context).height * .9,
        ),
        child: _FrostedSurface(
          borderRadius: BorderRadius.circular(26),
          tintColor: _popupTintColor,
          tintOpacity: _popupTintOpacity,
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
          blurSigma: 26,
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: AppText(
                          isNew ? 'Produk baru' : 'Ubah produk',
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      _PopIconButton(
                        tooltip: localizeAppText('Tutup'),
                        visualDensity: VisualDensity.compact,
                        onPressed: _saving ? null : _close,
                        icon: const Icon(Icons.close, size: 18),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: .56),
                          foregroundColor: _muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _textField(
                    _name,
                    'Nama produk',
                    hint: '',
                    inputTextOffset: _productDialogInputOffset,
                    focusNode: _nameFocusNode,
                    onSubmitted: () => FocusScope.of(context).nextFocus(),
                    errorBuilder: (context, errorText) => _inputErrorLabel(
                      context,
                      errorText,
                      baseOffset: Platform.isAndroid ? -17 : -13,
                    ),
                    validator: (value) =>
                        (_showNameError && (value ?? '').trim().isEmpty)
                        ? 'Wajib diisi'
                        : null,
                  ),
                  if (isNew) ...[
                    const SizedBox(height: 12),
                    const AppText(
                      'Warna',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                    const SizedBox(height: 5),
                    _variantField(
                      controller: _colors,
                      hint: 'mis. Hitam, Cokelat',
                      onSubmit: () => FocusScope.of(context).nextFocus(),
                    ),
                    const SizedBox(height: 10),
                    const AppText(
                      'Ukuran',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                    const SizedBox(height: 5),
                    _variantField(
                      controller: _sizes,
                      hint: 'mis. L, XL atau 38, 40',
                      onSubmit: () => _submit(addAnother: false),
                    ),
                    const SizedBox(height: 12),
                    const AppText(
                      'Varian opsional. Pisahkan beberapa warna atau ukuran dengan koma. Bisa diubah nanti di detail produk.',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ImportDialogPill(
                          label: 'Batal',
                          labelOffset: -1,
                          onPressed: _saving ? null : _close,
                        ),
                        if (isNew)
                          _ImportDialogPill(
                            label: 'Simpan & tambah lagi',
                            labelOffset: -1,
                            onPressed: _saving
                                ? null
                                : () => _submit(addAnother: true),
                          ),
                        _ImportDialogPill(
                          label: 'Simpan',
                          blue: true,
                          labelOffset: -1,
                          onPressed: _saving
                              ? null
                              : () => _submit(addAnother: false),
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
  }
}

class _ProductPriceDialog extends StatefulWidget {
  const _ProductPriceDialog({required this.initialPrice});

  final double initialPrice;

  @override
  State<_ProductPriceDialog> createState() => _ProductPriceDialogState();
}

class _ProductPriceDialogState extends State<_ProductPriceDialog> {
  late final TextEditingController _price;

  @override
  void initState() {
    super.initState();
    _price = TextEditingController(
      text: widget.initialPrice > 0
          ? _formatAmountInput('${widget.initialPrice.round()}')
          : '',
    );
  }

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _close([double? result]) async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (Platform.isAndroid) {
      await Future.delayed(const Duration(milliseconds: 300));
    }
    if (mounted) Navigator.pop(context, result);
  }

  void _submit() {
    _close(_parseAmount(_price.text));
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: _FrostedSurface(
        borderRadius: BorderRadius.circular(26),
        tintColor: _popupTintColor,
        tintOpacity: _popupTintOpacity,
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
        blurSigma: 26,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: AppText(
                    'Ubah harga produk',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _PopIconButton(
                  tooltip: localizeAppText('Tutup'),
                  visualDensity: VisualDensity.compact,
                  onPressed: _close,
                  icon: const Icon(Icons.close, size: 18),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: .56),
                    foregroundColor: _muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _textField(
              _price,
              'Harga jual per pcs (Rp)',
              inputTextOffset: _productDialogInputOffset,
              autofocus: true,
              keyboard: TextInputType.number,
              groupThousands: true,
              onSubmitted: _submit,
            ),
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ImportDialogPill(
                    label: 'Batal',
                    labelOffset: -1,
                    onPressed: _close,
                  ),
                  _ImportDialogPill(
                    label: 'Simpan',
                    blue: true,
                    labelOffset: -1,
                    onPressed: _submit,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ProductMaterialAdder extends StatefulWidget {
  const _ProductMaterialAdder({
    required this.catalog,
    required this.onAdd,
    this.header,
  });

  final List<MaterialCost> catalog;
  final Future<void> Function(MaterialCost material) onAdd;
  final Widget? header;

  @override
  State<_ProductMaterialAdder> createState() => _ProductMaterialAdderState();
}

class _ProductMaterialAdderState extends State<_ProductMaterialAdder> {
  final _name = TextEditingController();
  final _nameFocusNode = FocusNode();
  final _unit = TextEditingController();
  final _price = TextEditingController();
  final _qty = TextEditingController();
  String? _selectedId;
  bool _manual = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _manual = widget.catalog.isEmpty;
    _selectedId = widget.catalog.firstOrNull?.id;
  }

  @override
  void dispose() {
    _nameFocusNode.dispose();
    _name.dispose();
    _unit.dispose();
    _price.dispose();
    _qty.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final qty = _parseDecimal(_qty.text);
    if (qty <= 0) return;
    MaterialCost material;
    if (_manual) {
      final name = _name.text.trim();
      if (name.isEmpty) return;
      material = MaterialCost(
        name: name,
        qty: qty,
        unit: _unit.text.trim(),
        price: _parseAmount(_price.text),
      );
    } else {
      final selected = widget.catalog
          .where((item) => item.id == _selectedId)
          .firstOrNull;
      if (selected == null) return;
      material = MaterialCost(
        name: selected.name,
        qty: qty,
        unit: selected.unit,
        price: selected.price,
        ref: selected.id,
      );
    }

    setState(() => _saving = true);
    try {
      await widget.onAdd(material);
      if (!mounted) return;
      _qty.clear();
      if (_manual) {
        _name.clear();
        _unit.clear();
        _price.clear();
        if (shouldUseDesktopWindowMaximized()) {
          _nameFocusNode.requestFocus();
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _quantityField() => SizedBox(
    height: 35,
    child: _liquidInputSurface(
      minHeight: 35,
      verticalPadding: 0,
      inputTextOffset: _materialAdderInputOffset,
      child: TextField(
        controller: _qty,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => FocusScope.of(context).unfocus(),
        textAlign: TextAlign.end,
        textAlignVertical: TextAlignVertical.center,
        style: const TextStyle(color: _ink, fontSize: 13, height: 1),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          constraints: BoxConstraints(minHeight: 35),
          hintText: localizeAppText('Qty'),
          hintStyle: TextStyle(color: Color(0xff8da0ae), fontSize: 13),
          filled: false,
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: _singleLineInputPadding,
        ),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
      ),
    ),
  );

  Widget _catalogField() => _stockDropdown(
    value: _selectedId ?? '',
    label: null,
    height: 35,
    options: [
      for (final material in widget.catalog)
        (
          material.id,
          '${material.name} · ${material.unit} · ${formatMoney(material.price)}',
        ),
    ],
    onChanged: (value) => setState(() => _selectedId = value),
  );

  bool get _canAdd {
    if (_saving || _parseDecimal(_qty.text) <= 0) return false;
    if (_manual) return _name.text.trim().isNotEmpty;
    return widget.catalog.any((item) => item.id == _selectedId);
  }

  Widget _manualField(
    TextEditingController controller,
    String hint, {
    TextInputType? keyboard,
    TextAlign textAlign = TextAlign.start,
    bool groupThousands = false,
    VoidCallback? onSubmitted,
    FocusNode? focusNode,
  }) => SizedBox(
    height: 35,
    child: _liquidInputSurface(
      minHeight: 35,
      verticalPadding: 0,
      inputTextOffset: _materialAdderInputOffset,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: keyboard,
        textAlign: textAlign,
        textInputAction: onSubmitted == null ? null : TextInputAction.done,
        onSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
        textAlignVertical: TextAlignVertical.center,
        style: const TextStyle(color: _ink, fontSize: 13, height: 1),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          constraints: const BoxConstraints(minHeight: 35),
          hintText: localizeAppText(hint),
          hintStyle: const TextStyle(color: Color(0xff8da0ae), fontSize: 13),
          filled: false,
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: _singleLineInputPadding,
        ),
        inputFormatters: groupThousands
            ? [_GroupedIntegerInputFormatter()]
            : null,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tabBar = _LiquidGlassTabBar(
      tabs: const [
        ('catalog', 'Pilih dari Bahan Baku'),
        ('manual', 'Tambah manual'),
      ],
      equalWidths: true,
      selectedValue: _manual ? 'manual' : 'catalog',
      onSelected: (value) {
        final isManual = value == 'manual';
        setState(() => _manual = isManual);
        if (isManual && shouldUseDesktopWindowMaximized()) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _nameFocusNode.requestFocus();
          });
        }
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.header != null) ...[
          widget.header!,
          const SizedBox(height: 8),
        ],
        tabBar,
        const SizedBox(height: 8),
      LayoutBuilder(
        builder: (context, constraints) {
          final canFitManualRow = constraints.maxWidth >= 500;
          final canFitCatalogRow = constraints.maxWidth >= 540;
          final addButton = SizedBox(
            height: 38,
            child: _ImportDialogPill(
              label: 'Tambah',
              labelOffset: -1,
              onPressed: _canAdd ? _add : null,
              blue: true,
            ),
          );
          if (_manual) {
            final fields = canFitManualRow
                ? Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            flex: 159,
                            child: _manualField(
                              _name,
                              'Nama bahan / biaya',
                              focusNode: _nameFocusNode,
                              onSubmitted: () =>
                                  FocusScope.of(context).nextFocus(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 35,
                            child: _manualField(
                              _qty,
                              'Qty',
                              textAlign: TextAlign.center,
                              keyboard: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              onSubmitted: () =>
                                  FocusScope.of(context).nextFocus(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 53,
                            child: _manualField(
                              _unit,
                              'Satuan',
                              onSubmitted: () =>
                                  FocusScope.of(context).nextFocus(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 53,
                            child: _manualField(
                              _price,
                              'Harga satuan',
                              keyboard: TextInputType.number,
                              groupThousands: true,
                              onSubmitted: () =>
                                  FocusScope.of(context).nextFocus(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          addButton,
                        ],
                      ),
                    ],
                  )
                : Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _manualField(
                              _name,
                              'Nama bahan / biaya',
                              focusNode: _nameFocusNode,
                              onSubmitted: () =>
                                  FocusScope.of(context).nextFocus(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _manualField(
                              _unit,
                              'Satuan',
                              onSubmitted: () =>
                                  FocusScope.of(context).nextFocus(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _manualField(
                              _price,
                              'Harga satuan',
                              keyboard: TextInputType.number,
                              groupThousands: true,
                              onSubmitted: () =>
                                  FocusScope.of(context).nextFocus(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: _mobileQtyWidth,
                            child: _manualField(
                              _qty,
                              'Qty',
                              textAlign: TextAlign.center,
                              keyboard: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              onSubmitted: () =>
                                  FocusScope.of(context).nextFocus(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          addButton,
                        ],
                      ),
                    ],
                  );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [fields],
            );
          }
          final catalogField = Platform.isAndroid
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(width: 200, child: _catalogField()),
                )
              : _catalogField();
          final quantityField = _quantityField();
          if (canFitCatalogRow) {
            return Row(
              children: [
                Expanded(child: catalogField),
                const SizedBox(width: 8),
                SizedBox(width: 155, child: quantityField),
                const SizedBox(width: 8),
                addButton,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: _catalogField()),
              const SizedBox(width: 8),
              SizedBox(width: 70, child: quantityField),
              const SizedBox(width: 8),
              addButton,
            ],
          );
        },
      ),
    ],
    );
  }
}

class _MaterialDialog extends StatefulWidget {
  const _MaterialDialog({
    this.initial,
    this.catalog = const [],
    this.category = MaterialCategory.bahanBaku,
    this.onSaveAndAdd,
    this.onError,
  });

  final MaterialCost? initial;
  final List<MaterialCost> catalog;
  final MaterialCategory category;
  final Future<bool> Function(MaterialCost material)? onSaveAndAdd;
  final ValueChanged<Object>? onError;

  @override
  State<_MaterialDialog> createState() => _MaterialDialogState();
}

class _MaterialDialogState extends State<_MaterialDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _qty;
  late final TextEditingController _unit;
  late final TextEditingController _price;
  String _ref = '';
  final _nameFocus = FocusNode();
  final _qtyFocus = FocusNode();
  bool _nameErr = false;
  bool _qtyErr = false;
  bool _savingAndAdding = false;

  // Desktop: Enter = Simpan. Mobile: Enter pindah ke kolom berikutnya.
  void _onEnter() {
    if (Platform.isAndroid || Platform.isIOS) {
      FocusScope.of(context).nextFocus();
    } else if (!_savingAndAdding) {
      _submit();
    }
  }

  @override
  void initState() {
    super.initState();
    final material = widget.initial;
    _name = TextEditingController(text: material?.name ?? '');
    _qty = TextEditingController(text: '${material?.qty.round() ?? 1}');
    _unit = TextEditingController(text: material?.unit ?? '');
    _price = TextEditingController(
      text: material == null
          ? ''
          : _formatAmountInput('${material.price.round()}'),
    );
    _ref = material?.ref ?? '';
    _nameFocus.addListener(() {
      if (_nameFocus.hasFocus && _nameErr) {
        _nameErr = false;
        _formKey.currentState?.validate();
      }
    });
    _qtyFocus.addListener(() {
      if (_qtyFocus.hasFocus && _qtyErr) {
        _qtyErr = false;
        _formKey.currentState?.validate();
      }
    });
    _name.addListener(() {
      if (_nameErr) {
        _nameErr = false;
        _formKey.currentState?.validate();
      }
    });
    _qty.addListener(() {
      if (_qtyErr) {
        _qtyErr = false;
        _formKey.currentState?.validate();
      }
    });
  }

  @override
  void dispose() {
    _nameFocus.dispose();
    _qtyFocus.dispose();
    _name.dispose();
    _qty.dispose();
    _unit.dispose();
    _price.dispose();
    super.dispose();
  }

  MaterialCost _materialFromForm() {
    final selected = widget.catalog
        .where((item) => item.id == _ref)
        .firstOrNull;
    // Kalau nama/satuan/harga diubah manual, anggap bahan manual (lepas dari katalog)
    final catalogItem =
        (selected != null &&
            _name.text.trim() == selected.name &&
            _unit.text.trim() == selected.unit &&
            _parseAmount(_price.text) == selected.price.roundToDouble())
        ? selected
        : null;
    return MaterialCost(
      id: widget.initial?.id,
      name: catalogItem?.name ?? _name.text.trim(),
      qty: _parseDecimal(_qty.text),
      unit: catalogItem?.unit ?? _unit.text.trim(),
      price: catalogItem?.price ?? _parseAmount(_price.text),
      ref: catalogItem?.id,
      category:
          catalogItem?.category ?? widget.initial?.category ?? widget.category,
    );
  }

  void _submit() {
    FocusManager.instance.primaryFocus?.unfocus();
    _nameErr = true;
    _qtyErr = true;
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _materialFromForm());
  }

  Future<void> _submitAndAddAgain() async {
    if (_savingAndAdding || widget.onSaveAndAdd == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _nameErr = true;
      _qtyErr = true;
    });
    if (!_formKey.currentState!.validate()) return;
    setState(() => _savingAndAdding = true);
    try {
      if (!await widget.onSaveAndAdd!(_materialFromForm()) || !mounted) return;
      _name.clear();
      _qty.text = '1';
      _unit.clear();
      _price.clear();
      _ref = '';
      _nameErr = false;
      _qtyErr = false;
      _formKey.currentState?.reset();
      if (shouldUseDesktopWindowMaximized()) {
        _nameFocus.requestFocus();
      }
    } catch (error) {
      widget.onError?.call(error);
    } finally {
      if (mounted) setState(() => _savingAndAdding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.initial?.category ?? widget.category;
    final itemName = category == MaterialCategory.ongkosJahit
        ? 'ongkos'
        : 'bahan';
    final title = '${widget.initial == null ? 'Tambah' : 'Ubah'} $itemName';
    return Center(
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 440,
              maxHeight: MediaQuery.sizeOf(context).height * .9,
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
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: AppText(
                                title,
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
                              onPressed: () => Navigator.pop(context),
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
                        if (widget.catalog.isNotEmpty)
                          _stockDropdown(
                            label: 'Pilih bahan tersimpan',
                            value: widget.catalog.any((item) => item.id == _ref)
                                ? _ref
                                : '',
                            options: [
                              ('', 'Isi bahan secara manual'),
                              for (final material in widget.catalog)
                                (
                                  material.id,
                                  '${material.name} · ${formatMoney(material.price)}',
                                ),
                            ],
                            onChanged: (value) {
                              setState(() {
                                _ref = value;
                                if (_ref.isNotEmpty) {
                                  final item = widget.catalog.firstWhere(
                                    (entry) => entry.id == _ref,
                                  );
                                  _name.text = item.name;
                                  _unit.text = item.unit;
                                  _price.text = _formatAmountInput(
                                    '${item.price.round()}',
                                  );
                                }
                              });
                            },
                          ),
                        if (widget.catalog.isNotEmpty)
                          const SizedBox(height: 20),
                        _textField(
                          _name,
                          'Nama bahan / biaya',
                          inputTextOffset: _materialDialogInputOffset,
                          onSubmitted: () => FocusScope.of(context).nextFocus(),

                          errorBuilder: (context, errorText) =>
                              _inputErrorLabel(
                                context,
                                errorText,
                                baseOffset: -15,
                              ),
                          validator: (value) =>
                              (_nameErr && (value ?? '').trim().isEmpty)
                              ? 'Wajib diisi'
                              : null,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _textField(
                                _qty,
                                'Qty',
                                inputTextOffset: _materialDialogInputOffset,
                                keyboard: TextInputType.number,
                                integerOnly: true,
                                onSubmitted: () =>
                                    FocusScope.of(context).nextFocus(),
                                validator: (value) =>
                                    (_qtyErr && _parseDecimal(value ?? '') <= 0)
                                    ? 'Qty > 0'
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _textField(
                                _unit,
                                'Satuan',
                                inputTextOffset: _materialDialogInputOffset,
                                onSubmitted: () =>
                                    FocusScope.of(context).nextFocus(),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _textField(
                          _price,
                          'Harga satuan (Rp)',
                          inputTextOffset: _materialDialogInputOffset,
                          keyboard: TextInputType.number,
                          groupThousands: true,
                          onSubmitted: _onEnter,
                        ),
                        const SizedBox(height: 22),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            _ImportDialogPill(
                              label: 'Batal',
                              labelOffset: -2,
                              onPressed: _savingAndAdding
                                  ? null
                                  : () => Navigator.pop(context),
                            ),
                            if (widget.onSaveAndAdd != null) ...[
                              const SizedBox(width: 8),
                              _ImportDialogPill(
                                label: 'Simpan & tambah lagi',
                                labelOffset: -2,
                                onPressed: _savingAndAdding
                                    ? null
                                    : _submitAndAddAgain,
                              ),
                            ],
                            const SizedBox(width: 8),
                            _ImportDialogPill(
                              label: 'Simpan',
                              blue: true,
                              labelOffset: -2,
                              onPressed: _savingAndAdding ? null : _submit,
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
    );
  }
}
