part of 'main.dart';

class _ZakatPctDialog extends StatefulWidget {
  const _ZakatPctDialog({
    required this.initialValue,
    this.title = 'Persentase zakat',
    this.fieldLabel = 'Zakat (%)',
    this.errorText = 'Persentase zakat harus antara 0 dan 100%.',
  });

  final double initialValue;
  final String title;
  final String fieldLabel;
  final String errorText;

  @override
  State<_ZakatPctDialog> createState() => _ZakatPctDialogState();
}

class _ZakatPctDialogState extends State<_ZakatPctDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: formatNumber(widget.initialValue, decimals: 1),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _close([double? rate]) {
    Navigator.of(context).pop(rate);
  }

  void _submit() {
    final text = _controller.text.trim();
    final value = _parseDecimal(text);
    if (text.isEmpty || value < 0 || value > 100) {
      setState(() => _error = widget.errorText);
      return;
    }
    _close(value);
  }

  @override
  Widget build(BuildContext context) => _FrostedSurface(
    borderRadius: BorderRadius.circular(26),
    tintColor: _popupTintColor,
    tintOpacity: _popupTintOpacity,
    padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
    blurSigma: 12,
    prominentShadow: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(
          widget.title,
          style: const TextStyle(
            color: _ink,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: AppText(
            widget.fieldLabel,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        _liquidInputSurface(
          minHeight: 40,
          verticalPadding: 0,
          inputTextOffset: _rateDialogInputOffset,
          child: TextField(
            controller: _controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.start,
            textAlignVertical: TextAlignVertical.center,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              TextInputFormatter.withFunction((oldValue, newValue) {
                return RegExp(r'^\d*(?:[,.]\d{0,1})?$').hasMatch(newValue.text)
                    ? newValue
                    : oldValue;
              }),
            ],
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
            style: const TextStyle(color: _ink, fontSize: 13, height: 1),
            decoration: InputDecoration(
              filled: false,
              isDense: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: _singleLineInputPadding,
              hintText: localizeAppText('Contoh: 2,5'),
              hintStyle: TextStyle(color: Color(0xff8da0ae), fontSize: 13),
              suffixText: '%',
              suffixStyle: const TextStyle(
                color: _muted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: AppText(
            _error ?? 'Masukkan nilai dari 0 sampai 100%.',
            style: TextStyle(
              color: _error == null ? _muted : _red,
              fontSize: 11,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _ImportDialogPill(
              label: 'Batal',
              labelOffset: 0,
              onPressed: _close,
            ),
            const SizedBox(width: 8),
            _ImportDialogPill(
              label: 'Simpan',
              blue: true,
              labelOffset: 0,
              onPressed: _submit,
            ),
          ],
        ),
      ],
    ),
  );
}

class _SaleDialog extends StatefulWidget {
  const _SaleDialog({
    required this.data,
    this.initial,
    this.initialPlatform,
    this.onSaveAndAdd,
  });
  final FinanceData data;
  final Sale? initial;
  final String? initialPlatform;
  final Future<bool> Function(Sale sale)? onSaveAndAdd;

  @override
  State<_SaleDialog> createState() => _SaleDialogState();
}

class _SaleDialogState extends State<_SaleDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _qty;
  late final TextEditingController _received;
  late final TextEditingController _order;
  late final TextEditingController _hpp;
  late final TextEditingController _name;
  late String _date;
  late String _platform;
  late String _productId;
  String _color = '';
  String _size = '';
  String _other = '';
  bool _savingAndAdding = false;
  final _nameFocus = FocusNode();
  final _receivedFocus = FocusNode();
  final _qtyFocus = FocusNode();
  bool _qtyErr = false;
  bool _receivedErr = false;
  bool _receivedTouched = false;
  String _autoReceivedText = '';

  static final Product _noProduct = Product(id: '', name: '');
  bool get _hasProducts => widget.data.products.isNotEmpty;
  bool get _isManual => _platform == 'manual';

  Product get _product => !_hasProducts || (_isManual && _productId.isEmpty)
      ? _noProduct
      : widget.data.products.firstWhere(
          (product) => product.id == _productId,
          orElse: () => widget.data.products.first,
        );

  double _calculatedHpp(Product product) => widget.data.productHpp(product);

  // Isi "Uang diterima" otomatis = harga jual produk x qty.
  // Berhenti otomatis kalau kolomnya sudah diubah/dihapus manual.
  void _applyAutoReceived() {
    if (_receivedTouched || widget.initial != null) return;
    final price = _product.price;
    final qty = _parseDecimal(_qty.text);
    final text = price > 0 && qty > 0
        ? _formatAmountInput('${(price * qty).round()}')
        : '';
    _autoReceivedText = text;
    if (_received.text == text) return;
    _received.text = text;
  }

  @override
  void initState() {
    super.initState();
    _qtyFocus.addListener(() {
      if (_qtyFocus.hasFocus && _qtyErr) {
        _qtyErr = false;
        _formKey.currentState?.validate();
      }
    });
    _receivedFocus.addListener(() {
      if (_receivedFocus.hasFocus && _receivedErr) {
        _receivedErr = false;
        _formKey.currentState?.validate();
      }
    });
    final sale = widget.initial;
    _date = sale?.date ?? DateTime.now().toIso8601String().substring(0, 10);
    _platform =
        sale?.platform ??
        widget.initialPlatform ??
        (_hasProducts ? 'shopee' : 'manual');
    _productId =
        widget.data.products.any((product) => product.id == sale?.productId)
        ? sale!.productId
        : (_hasProducts && _platform != 'manual'
              ? widget.data.products.first.id
              : '');
    _name = TextEditingController(
      text: sale?.platform == 'manual' ? sale!.productName : '',
    );
    _color = _product.colors.contains(sale?.color)
        ? sale!.color
        : _product.colors.firstOrNull ?? '';
    _size = sale?.size ?? '';
    _other = sale?.other ?? '';
    _qty = TextEditingController(text: '${sale?.qty.round() ?? 1}');
    _received = TextEditingController(
      text: sale == null ? '' : _formatAmountInput('${sale.received.round()}'),
    );
    _order = TextEditingController(text: sale?.orderNo ?? '');
    _hpp = TextEditingController(
      text: _platform == 'manual'
          ? (sale == null || sale.hpp <= 0
                ? ''
                : _formatAmountInput('${sale.hpp.round()}'))
          : _formatAmountInput(
              '${sale?.hpp.round() ?? _calculatedHpp(_product).round()}',
            ),
    );
    _received.addListener(() {
      if (_received.text != _autoReceivedText) _receivedTouched = true;
    });
    _qty.addListener(_applyAutoReceived);
    _applyAutoReceived();
  }

  @override
  void dispose() {
    _qty.dispose();
    _received.dispose();
    _order.dispose();
    _hpp.dispose();
    _name.dispose();
    _receivedFocus.dispose();
    _qtyFocus.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Sale _saleFromForm() => Sale(
    id: widget.initial?.id,
    date: _date,
    platform: _platform,
    productId: _product.id,
    productName: _isManual && _name.text.trim().isNotEmpty
        ? _name.text.trim()
        : _product.name,
    qty: _parseDecimal(_qty.text),
    orderNo: _order.text.trim(),
    received: _parseAmount(_received.text),
    hpp: _parseAmount(_hpp.text),
    color: _product.id.isEmpty ? '' : _color,
    size: _product.id.isEmpty ? '' : _size,
    other: _product.id.isEmpty ? '' : _other,
  );

  bool _canSubmit() {
    if (!_isManual && !_hasProducts) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: AppText(
            'Belum ada produk. Tambahkan di menu Produk dan HPP, atau pilih Manual.',
          ),
        ),
      );
      return false;
    }
    return true;
  }

  void _selectPlatform(String value) {
    final wasManual = _isManual;
    setState(() {
      _platform = value;
      if (value == 'manual' && !wasManual) {
        _productId = '';
        _color = '';
        _size = '';
        _other = '';
        _hpp.clear();
      } else if (value != 'manual' && wasManual) {
        if (_productId.isEmpty && _hasProducts) {
          _productId = widget.data.products.first.id;
          _color = _product.colors.firstOrNull ?? '';
        }
        _hpp.text = _formatAmountInput('${_calculatedHpp(_product).round()}');
      }
      _applyAutoReceived();
    });
  }

  void _submit() {
    setState(() {
      _qtyErr = true;
      _receivedErr = true;
    });
    if (!_formKey.currentState!.validate()) return;
    if (!_canSubmit()) return;
    Navigator.pop(context, _saleFromForm());
  }

  Future<void> _saveAndAddAgain() async {
    if (_savingAndAdding || widget.onSaveAndAdd == null) return;
    setState(() {
      _qtyErr = true;
      _receivedErr = true;
    });
    if (!_formKey.currentState!.validate()) return;
    if (!_canSubmit()) return;
    setState(() => _savingAndAdding = true);
    try {
      final saved = await widget.onSaveAndAdd!(_saleFromForm());
      if (!mounted || !saved) return;
      final hpp = _hpp.text; // HPP dipertahankan
      if (_isManual) _name.clear();
      _qtyErr = false;
      _receivedErr = false;
      _formKey.currentState?.reset(); // hapus pesan error
      _receivedTouched = false;
      _qty.text = '1';
      _applyAutoReceived();
      _order.clear();
      _hpp.text = hpp;
      if (_isManual) _nameFocus.requestFocus();
    } finally {
      if (mounted) setState(() => _savingAndAdding = false);
    }
  }

  Widget _productField() => _stockDropdown(
    label: _isManual ? 'Produk (opsional)' : 'Produk',
    value: _productId,
    options: [
      if (_isManual) ('', 'Tanpa produk'),
      for (final product in widget.data.products) (product.id, product.name),
    ],
    onChanged: (selected) {
      setState(() {
        _productId = selected;
        _hpp.text = _product.id.isEmpty
            ? ''
            : _formatAmountInput('${_calculatedHpp(_product).round()}');
        _color = _product.colors.firstOrNull ?? '';
        _size = '';
        _other = '';
        _applyAutoReceived();
      });
    },
  );

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: Platform.isAndroid ? 480 : 620,
        maxHeight: MediaQuery.sizeOf(context).height * .9,
      ),
      child: _FrostedSurface(
        borderRadius: BorderRadius.circular(26),
        tintColor: _popupTintColor,
        tintOpacity: _popupTintOpacity,
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
        blurSigma: 12,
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
                        widget.initial == null
                            ? 'Tambah penjualan'
                            : 'Ubah penjualan',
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
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, size: 18),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: .56),
                        foregroundColor: _muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _MarketplacePills(
                  selectedValue: _platform,
                  includeManual: true,
                  includeOther: false,
                  onSelected: _selectPlatform,
                ),
                const SizedBox(height: 10),
                if (_hasProducts || _isManual) ...[
                  _productField(),
                  if (_isManual) const SizedBox(height: 10),
                ] else if (!_isManual)
                  const AppText(
                    'Belum ada produk. Tambahkan di menu Produk dan HPP, atau pilih Manual.',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                if (_isManual)
                  _textField(
                    _name,
                    _product.id.isEmpty
                        ? 'Nama jasa / item'
                        : 'Nama jasa / item (opsional)',
                    inputTextOffset: _saleDialogInputOffset,
                    focusNode: _nameFocus,
                    onSubmitted: () => FocusScope.of(context).nextFocus(),
                    errorBuilder: (context, errorText) => _inputErrorLabel(
                      context,
                      errorText,
                      baseOffset: Platform.isAndroid ? -17 : -14,
                      additionalOffset: 1,
                    ),
                    validator: (value) =>
                        (_isManual &&
                            _product.id.isEmpty &&
                            (value ?? '').trim().isEmpty)
                        ? 'Wajib diisi'
                        : null,
                  ),
                if (_product.colors.isNotEmpty || _product.sizes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        if (_product.colors.isNotEmpty)
                          Expanded(
                            child: _stockDropdown(
                              label: 'Warna',
                              value: _product.colors.contains(_color)
                                  ? _color
                                  : _product.colors.first,
                              options: [
                                for (final color in _product.colors)
                                  (color, color),
                              ],
                              onChanged: (value) =>
                                  setState(() => _color = value),
                            ),
                          ),
                        if (_product.sizes.isNotEmpty) ...[
                          if (_product.colors.isNotEmpty)
                            const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('size-$_productId'),
                              initialValue: _product.sizes.contains(_size)
                                  ? _size
                                  : '',
                              decoration: InputDecoration(
                                labelText: localizeAppText('Ukuran'),
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: AppText('Tanpa ukuran'),
                                ),
                                for (final value in [..._product.sizes]
                                  ..sort(
                                    (a, b) => a.toLowerCase().compareTo(
                                      b.toLowerCase(),
                                    ),
                                  ))
                                  DropdownMenuItem(
                                    value: value,
                                    child: AppText.raw(value),
                                  ),
                              ],
                              onChanged: (value) =>
                                  setState(() => _size = value ?? ''),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                if (_product.variants.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('variant-$_productId'),
                      initialValue: _product.variants.contains(_other)
                          ? _other
                          : '',
                      decoration: InputDecoration(
                        labelText: localizeAppText('Varian lain'),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: AppText('Tanpa varian'),
                        ),
                        for (final value in [..._product.variants]
                          ..sort(
                            (a, b) =>
                                a.toLowerCase().compareTo(b.toLowerCase()),
                          ))
                          DropdownMenuItem(
                            value: value,
                            child: AppText.raw(value),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _other = value ?? ''),
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _textField(
                        _qty,
                        'Kuantitas',
                        inputTextOffset: _saleDialogInputOffset,
                        keyboard: TextInputType.number,
                        integerOnly: true,
                        onSubmitted: () => FocusScope.of(context).nextFocus(),
                        errorBuilder: (context, errorText) => _inputErrorLabel(
                          context,
                          errorText,
                          baseOffset: -15,
                        ),
                        validator: (value) =>
                            (_qtyErr && _parseDecimal(value ?? '') <= 0)
                            ? 'Qty harus lebih dari 0'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _textField(
                        _received,
                        'Uang diterima (Rp)',
                        inputTextOffset: _saleDialogInputOffset,
                        focusNode: _receivedFocus,
                        keyboard: TextInputType.number,
                        groupThousands: true,
                        onSubmitted: () => FocusScope.of(context).nextFocus(),
                        errorBuilder: (context, errorText) => _inputErrorLabel(
                          context,
                          errorText,
                          baseOffset: Platform.isAndroid ? -15 : -12,
                        ),
                        validator: (value) =>
                            (_receivedErr && (value ?? '').trim().isEmpty)
                            ? 'Wajib diisi'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _textField(
                  _order,
                  _isManual
                      ? 'Keterangan / nomor pesanan (opsional)'
                      : 'Nomor pesanan (opsional)',
                  inputTextOffset: _saleDialogInputOffset,
                  onSubmitted: () => FocusScope.of(context).nextFocus(),
                ),
                const SizedBox(height: 10),
                _textField(
                  _hpp,
                  _isManual ? 'Modal per pcs (opsional)' : 'HPP per pcs (Rp)',
                  inputTextOffset: _saleDialogInputOffset,
                  keyboard: TextInputType.number,
                  groupThousands: true,
                  helper: _isManual
                      ? 'Kosongkan jika jasa tanpa modal.'
                      : 'Nilai HPP tersimpan pada catatan penjualan ini.',
                  onSubmitted: () => FocusScope.of(context).nextFocus(),
                ),
                const SizedBox(height: 18),
                Builder(
                  builder: (context) {
                    final buttons = <Widget>[
                      _ImportDialogPill(
                        label: 'Batal',
                        labelOffset: -1,
                        onPressed: () => Navigator.pop(context),
                      ),
                      if (widget.onSaveAndAdd != null)
                        _ImportDialogPill(
                          label: 'Simpan & tambah lagi',
                          labelOffset: -1,
                          onPressed: _savingAndAdding ? null : _saveAndAddAgain,
                        ),
                      _ImportDialogPill(
                        label: 'Simpan',
                        blue: true,
                        labelOffset: -1,
                        onPressed: _savingAndAdding ? null : _submit,
                      ),
                    ];
                    // Mobile: tiga tombol satu baris, rata kanan.
                    if (Platform.isAndroid) {
                      return SizedBox(
                        width: double.infinity,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < buttons.length; i++) ...[
                                if (i > 0) const SizedBox(width: 8),
                                buttons[i],
                              ],
                            ],
                          ),
                        ),
                      );
                    }
                    return SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        runSpacing: 8,
                        children: buttons,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _MarketplacePills extends StatelessWidget {
  const _MarketplacePills({
    required this.selectedValue,
    required this.onSelected,
    this.includeManual = false,
    this.includeOther = true,
  });

  final String selectedValue;
  final ValueChanged<String> onSelected;
  final bool includeManual;
  final bool includeOther;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.only(left: 4, bottom: 5),
        child: AppText(
          'Platform penjualan',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
      ),
      _LiquidGlassTabBar(
        tabs: [
          for (final entry in marketplaceNames.entries)
            if (includeOther || entry.key != 'lainnya')
              (entry.key, entry.value),
          if (includeManual) ('manual', 'Manual'),
        ],
        selectedValue: selectedValue,
        onSelected: onSelected,
      ),
    ],
  );
}

class _ExpenseDialog extends StatefulWidget {
  const _ExpenseDialog({
    required this.category,
    required this.products,
    required this.ppnPct,
    required this.month,
    required this.onSaveAndAdd,
    required this.isWindowMaximized,
    this.initial,
  });
  final String category;
  final List<Product> products;
  final double ppnPct;
  final String month;
  final Future<bool> Function(Expense expense) onSaveAndAdd;
  final bool isWindowMaximized;
  final Expense? initial;

  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  final _formKey = GlobalKey<FormState>();
  late final FocusNode _nameFocusNode;
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late String _platform;
  late String _productId;
  late bool _ppn;
  late DateTime _date;
  bool _savingAndAdding = false;
  final _amountFocusNode = FocusNode();
  bool _nameErr = false;
  bool _amountErr = false;

  @override
  void initState() {
    super.initState();
    _nameFocusNode = FocusNode();
    _nameFocusNode.addListener(() {
      if (_nameFocusNode.hasFocus && _nameErr) {
        _nameErr = false;
        _formKey.currentState?.validate();
      }
    });
    _amountFocusNode.addListener(() {
      if (_amountFocusNode.hasFocus && _amountErr) {
        _amountErr = false;
        _formKey.currentState?.validate();
      }
    });
    final expense = widget.initial;
    final savedDate = DateTime.tryParse(expense?.date ?? '');
    _date =
        savedDate ?? DateTime.tryParse('${widget.month}-01') ?? DateTime.now();
    _name = TextEditingController(
      text:
          expense?.name ??
          (widget.category == 'thr'
              ? localizeAppText('Persiapan THR Lebaran')
              : ''),
    );
    _amount = TextEditingController(
      text: expense == null
          ? ''
          : _formatAmountInput('${expense.amount.round()}'),
    );
    _note = TextEditingController(text: expense?.note ?? '');
    _platform = expense?.platform ?? 'shopee';
    _productId = expense?.productId ?? '';
    _ppn = expense?.ppn ?? true;
  }

  @override
  void dispose() {
    _nameFocusNode.dispose();
    _amountFocusNode.dispose();
    _name.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Expense _expenseFromForm() {
    final ads = widget.category == 'iklan';
    final product = widget.products
        .where((item) => item.id == _productId)
        .firstOrNull;
    return Expense(
      id: widget.initial?.id,
      category: widget.category,
      date: widget.category == 'thr'
          ? '${_date.year.toString().padLeft(4, '0')}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}'
          : widget.initial?.date ?? '',
      month: widget.category == 'thr'
          ? '${_date.year.toString().padLeft(4, '0')}-${_date.month.toString().padLeft(2, '0')}'
          : widget.month,
      name: ads ? 'Iklan' : _name.text.trim(),
      amount: _parseAmount(_amount.text),
      note: _note.text.trim(),
      platform: _platform,
      productId: ads ? _productId : '',
      productName: ads ? product?.name ?? '' : '',
      ppn: ads && _ppn,
    );
  }

  void _submit() {
    setState(() {
      _nameErr = true;
      _amountErr = true;
    });
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _expenseFromForm());
  }

  Future<void> _saveAndAddAgain() async {
    if (_savingAndAdding) return;
    setState(() {
      _nameErr = true;
      _amountErr = true;
    });
    if (!_formKey.currentState!.validate()) return;
    setState(() => _savingAndAdding = true);
    try {
      final saved = await widget.onSaveAndAdd(_expenseFromForm());
      if (!mounted || !saved) return;
      final ads = widget.category == 'iklan';
      final thr = widget.category == 'thr';
      _name.clear();
      _amount.clear();
      _note.clear();
      _nameErr = false;
      _amountErr = false;
      _formKey.currentState?.reset();
      if (thr) _name.text = localizeAppText('Persiapan THR Lebaran');
      if (ads || thr) {
        _amountFocusNode.requestFocus();
      } else {
        _nameFocusNode.requestFocus();
      }
    } finally {
      if (mounted) setState(() => _savingAndAdding = false);
    }
  }

  final _dateFieldKey = GlobalKey(); // penanda posisi kolom tanggal

  Future<void> _pickDate() async {
    // Cari posisi kolom tanggal di layar (titik asal animasi)
    final fieldBox = _dateFieldKey.currentContext?.findRenderObject();
    final overlayBox = Overlay.of(
      context,
      rootOverlay: true,
    ).context.findRenderObject();
    Rect? anchor;
    if (fieldBox is RenderBox && overlayBox is RenderBox && fieldBox.hasSize) {
      anchor =
          fieldBox.localToGlobal(Offset.zero, ancestor: overlayBox) &
          fieldBox.size;
    }

    final selected = await showGeneralDialog<DateTime>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent, // tanpa layer gelap
      transitionDuration: const Duration(milliseconds: 300),
      // Dikosongkan: animasi ada di dalam pageBuilder
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          child,
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final media = MediaQuery.of(dialogContext);
        final screenW = media.size.width;
        final availableH =
            media.size.height - media.viewInsets.bottom - media.padding.bottom;
        const popupH = 420.0; // perkiraan tinggi kalender
        final popupW = (screenW - 32).clamp(0.0, 380.0).toDouble();
        final a =
            anchor ??
            Rect.fromLTWH(screenW / 2 - 1, availableH / 2 - popupH / 2, 2, 2);

        // Posisi: tepat di bawah kolom tanggal (kalau nggak muat, di atasnya)
        final left = a.left
            .clamp(16.0, (screenW - popupW - 16).clamp(16.0, screenW))
            .toDouble();
        var top = a.bottom + 8;
        if (top + popupH > availableH - 12) top = a.top - 8 - popupH;
        final minTop = media.padding.top + 12;
        top = top
            .clamp(minTop, (availableH - popupH - 12).clamp(minTop, availableH))
            .toDouble();

        // Pusat animasi = tengah kolom tanggal (relatif ke kalender)
        final pivot = Offset(a.center.dx - left, a.center.dy - top);

        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: popupW,
              child: AnimatedBuilder(
                animation: curved,
                child: Material(
                  type: MaterialType.transparency,
                  child: _FrostedCalendarDialog(initialDate: _date),
                ),
                builder: (context, child) => Opacity(
                  opacity: Platform.isAndroid ? _popupFade(animation) : 1,
                  child: Transform.scale(
                    scale: curved.value.clamp(0.0, 1.2),
                    alignment: Alignment.topLeft,
                    origin: pivot,
                    child: child,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    if (selected != null && mounted) setState(() => _date = selected);
  }

  Widget _dateField() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.only(left: 4, bottom: 5),
        child: AppText(
          'Tanggal',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
      ),
      SizedBox(
        key: _dateFieldKey,
        height: 40,
        child: _ButtonPop(
          child: _liquidInputSurface(
            minHeight: 40,
            verticalPadding: 0,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: _pickDate,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: AppText(
                          '${_date.day.toString().padLeft(2, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.year}',
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 13,
                            height: 1,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.calendar_month_outlined,
                        size: 17,
                        color: _muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
  Widget _dropdownField({
    required String label,
    required String value,
    required List<(String, String)> options,
    required ValueChanged<String> onSelected,
  }) {
    Widget optionText(
      String text, {
      int? maxLines,
      TextOverflow? overflow,
      TextStyle? style,
    }) => text == 'Semua produk / umum'
        ? AppText(text, maxLines: maxLines, overflow: overflow, style: style)
        : AppText.raw(
            text,
            maxLines: maxLines,
            overflow: overflow,
            style: style,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 5),
          child: AppText(
            label,
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
        ),
        SizedBox(
          height: 44,
          child: Builder(
            builder: (context) => _ButtonPop(
              intensity: .5,
              normalizeScaleByWidth: true,
              animateHoverScale: false,
              animatePressScale: false,
              child: _liquidInputSurface(
                showBorder: false,
                minHeight: 44,
                verticalPadding: 0,
                child: SizedBox.expand(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () async {
                      final anchor = context.findRenderObject()! as RenderBox;
                      final overlay =
                          Overlay.of(context).context.findRenderObject()!
                              as RenderBox;
                      final origin = anchor.localToGlobal(
                        Offset.zero,
                        ancestor: overlay,
                      );
                      final rect = origin & anchor.size;
                      final availableHeight =
                          overlay.size.height - rect.bottom - 8;
                      if (availableHeight <= 0) return;
                      final menuHeight = (options.length * 44.0 + 8)
                          .clamp(0.0, availableHeight)
                          .toDouble();
                      final selected = await showGeneralDialog<String>(
                        context: context,
                        barrierDismissible: true,
                        barrierLabel: 'Tutup',
                        barrierColor: Colors.transparent,
                        transitionDuration: const Duration(milliseconds: 260),
                        transitionBuilder: (_, _, _, child) => child,
                        pageBuilder: (dialogContext, animation, secondary) =>
                            Stack(
                              children: [
                                Positioned(
                                  left: rect.left,
                                  top: rect.bottom,
                                  width: anchor.size.width,
                                  child: _GlassMenuReveal(
                                    animation: animation,
                                    height: menuHeight,
                                    child: Material(
                                      color: Colors.transparent,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (final option in options)
                                            InkWell(
                                              onTap: () =>
                                                  Navigator.of(dialogContext)
                                                      .pop(option.$1),
                                              child: SizedBox(
                                                height: 44,
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                      ),
                                                  child: Align(
                                                    alignment:
                                                        Alignment.centerLeft,
                                                    child: optionText(
                                                      option.$2,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        color: _ink,
                                                        fontSize: 14,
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
                                ),
                              ],
                            ),
                      );
                      if (selected != null) onSelected(selected);
                    },
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: optionText(
                            options
                                .firstWhere((option) => option.$1 == value)
                                .$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: _ink, fontSize: 14),
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down, color: _muted),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _marketplacePills() => _MarketplacePills(
    selectedValue: _platform,
    onSelected: (value) => setState(() => _platform = value),
  );

  @override
  Widget build(BuildContext context) {
    final ads = widget.category == 'iklan';
    final inputFontSize = widget.isWindowMaximized ? 13.0 : 14.0;
    final nameLabel = switch (widget.category) {
      'gaji' => 'Nama pegawai',
      'thr' => 'Keterangan',
      'retur' => 'Nomor pesanan / keterangan',
      _ => 'Nama biaya',
    };
    final title =
        '${widget.initial == null ? 'Tambah' : 'Ubah'} ${categoryNames[widget.category]?.toLowerCase() ?? 'pengeluaran'}';
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: MediaQuery.sizeOf(context).height * .9,
        ),
        child: _FrostedSurface(
          borderRadius: BorderRadius.circular(28),
          tintColor: _popupTintColor,
          tintOpacity: _popupTintOpacity,
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
          blurSigma: 12,
          prominentShadow: true,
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
                          title,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      _PopIconButton(
                        tooltip: localizeAppText('Tutup'),
                        onPressed: () => Navigator.pop(context),
                        style: IconButton.styleFrom(
                          foregroundColor: _muted,
                          backgroundColor: Colors.white.withValues(alpha: .5),
                          minimumSize: const Size(32, 32),
                          padding: EdgeInsets.zero,
                        ),
                        icon: const Icon(Icons.close, size: 17),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (ads) ...[
                    _marketplacePills(),
                    const SizedBox(height: 10),
                    _dropdownField(
                      label: 'Iklan untuk produk',
                      value:
                          widget.products.any((item) => item.id == _productId)
                          ? _productId
                          : '',
                      options: [
                        ('', 'Semua produk / umum'),
                        for (final product in widget.products)
                          (product.id, product.name),
                      ],
                      onSelected: (value) => setState(() => _productId = value),
                    ),
                    const SizedBox(height: 10),
                  ] else ...[
                    if (widget.category == 'thr') ...[
                      _dateField(),
                      const SizedBox(height: 10),
                    ],
                    _textField(
                      _name,
                      nameLabel,
                      inputTextOffset: _expenseDialogInputOffset,
                      focusNode: _nameFocusNode,
                      fontSize: inputFontSize,
                      onSubmitted: () => FocusScope.of(context).nextFocus(),
                      errorBuilder: (context, errorText) => _inputErrorLabel(
                        context,
                        errorText,
                        baseOffset: Platform.isAndroid ? -18 : -13,
                      ),
                      validator: (value) =>
                          (_nameErr && (value ?? '').trim().isEmpty)
                          ? 'Wajib diisi'
                          : null,
                    ),
                    const SizedBox(height: 10),
                  ],
                  _textField(
                    _amount,
                    ads ? 'Biaya iklan sebelum PPN (Rp)' : 'Jumlah (Rp)',
                    inputTextOffset: _expenseDialogInputOffset,
                    focusNode: _amountFocusNode,
                    fontSize: inputFontSize,
                    keyboard: TextInputType.number,
                    groupThousands: true,
                    onSubmitted: () => FocusScope.of(context).nextFocus(),
                    errorBuilder: (context, errorText) => _inputErrorLabel(
                      context,
                      errorText,
                      baseOffset: Platform.isAndroid ? -18 : -13,
                    ),
                    validator: (value) =>
                        (_amountErr && (value ?? '').trim().isEmpty)
                        ? 'Wajib diisi'
                        : null,
                  ),
                  if (ads) ...[
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppText(
                                    'Tambahkan PPN ${formatNumber(widget.ppnPct, decimals: 1)}%',
                                    style: const TextStyle(
                                      color: _ink,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  AppText(
                                    'Total dibayar: ${formatMoney(_parseAmount(_amount.text) * (_ppn ? 1 + widget.ppnPct / 100 : 1))}',
                                    style: const TextStyle(
                                      color: _muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          CupertinoSwitch(
                            value: _ppn,
                            activeTrackColor: _blue,
                            onChanged: (value) => setState(() => _ppn = value),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  _textField(
                    _note,
                    'Catatan (opsional)',
                    inputTextOffset: _expenseDialogInputOffset,
                    fontSize: inputFontSize,
                    onSubmitted: () => FocusScope.of(context).nextFocus(),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ImportDialogPill(
                          label: 'Batal',
                          labelOffset: -1,
                          onPressed: () => Navigator.pop(context),
                        ),
                        if ((widget.category == 'operasional' ||
                                widget.category == 'iklan' ||
                                widget.category == 'gaji' ||
                                widget.category == 'thr') &&
                            widget.initial == null)
                          _ImportDialogPill(
                            label: 'Simpan & tambah lagi',
                            labelOffset: -1,
                            onPressed: _savingAndAdding
                                ? null
                                : _saveAndAddAgain,
                          ),
                        _ImportDialogPill(
                          label: 'Simpan',
                          blue: true,
                          labelOffset: -1,
                          onPressed: _savingAndAdding ? null : _submit,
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
