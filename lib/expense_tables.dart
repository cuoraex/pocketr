part of 'main.dart';

class _OperationalExpenseTable extends StatelessWidget {
  const _OperationalExpenseTable({
    required this.expenses,
    required this.total,
    required this.getTotal,
    required this.onEdit,
    required this.onDelete,
  });

  final List<Expense> expenses;
  final double total;
  final double Function(Expense) getTotal;
  final ValueChanged<Expense> onEdit;
  final ValueChanged<Expense> onDelete;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 620;
      final hasDateColumn = expenses.any(
        (expense) => expense.category == 'thr',
      );
      return Column(
        children: [
          _header(compact, hasDateColumn),
          const SizedBox(height: 5),
          for (var index = 0; index < expenses.length; index++) ...[
            if (index > 0) ...[
              const SizedBox(height: 5),
              Divider(height: 1, color: _ink.withValues(alpha: .1)),
              const SizedBox(height: 5),
            ],
            _row(expenses[index], compact, hasDateColumn),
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
                      'Total',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: AppText(
                        formatMoney(total),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const SizedBox(width: 64),
                ] else ...[
                  Expanded(
                    flex: hasDateColumn ? 7 : 6,
                    child: AppText(
                      'Total',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: AppText(
                      formatMoney(total),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 128),
                ],
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _header(bool compact, bool hasDateColumn) => Container(
    padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 12, vertical: 9),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .28),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Row(
      children: [
        Expanded(
          flex: compact
              ? 1
              : hasDateColumn
              ? 3
              : 4,
          child: const AppText('Biaya', style: _headerStyle),
        ),
        if (!compact && hasDateColumn)
          const Expanded(
            flex: 2,
            child: AppText(
              'Tanggal',
              textAlign: TextAlign.center,
              style: _headerStyle,
            ),
          ),
        if (!compact)
          const Expanded(
            flex: 2,
            child: AppText(
              'Catatan',
              textAlign: TextAlign.center,
              style: _headerStyle,
            ),
          ),
        if (compact) const SizedBox(width: 8),
        Expanded(
          flex: compact ? 1 : 2,
          child: AppText(
            'Jumlah',
            textAlign: compact ? TextAlign.end : TextAlign.center,
            style: _headerStyle,
          ),
        ),
        if (compact) ...[
          const SizedBox(width: 8),
          const SizedBox(width: 64),
        ] else
          const SizedBox(width: 128),
      ],
    ),
  );

  Widget _row(Expense expense, bool compact, bool hasDateColumn) {
    final controls = compact
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PocketRActionButton(
                icon: null,
                label: 'Ubah',
                compact: true,
                fixedWidth: 64,
                labelOffset: -1,
                foregroundColor: _blue,
                onPressed: () => onEdit(expense),
              ),
              const SizedBox(height: 6),
              _PocketRActionButton(
                icon: null,
                label: 'Hapus',
                danger: true,
                compact: true,
                fixedWidth: 64,
                labelOffset: -1,
                onPressed: () => onDelete(expense),
              ),
            ],
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PocketRActionButton(
                icon: null,
                label: 'Ubah',
                compact: true,
                labelOffset: -1,
                foregroundColor: _blue,
                onPressed: () => onEdit(expense),
              ),
              const SizedBox(width: 6),
              _PocketRActionButton(
                icon: null,
                label: 'Hapus',
                danger: true,
                compact: true,
                labelOffset: -1,
                onPressed: () => onDelete(expense),
              ),
            ],
          );
    final amount = AppText(
      formatMoney(getTotal(expense)),
      textAlign: compact ? TextAlign.end : TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.w800),
    );
    final date = _formatExpenseDate(expense.date);

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _name(expense),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(left: 40),
                    child: _noteText(
                      expense,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  amount,
                  if (hasDateColumn) ...[
                    const SizedBox(height: 2),
                    AppText(
                      date,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            controls,
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(
        children: [
          Expanded(flex: hasDateColumn ? 3 : 4, child: _name(expense)),
          if (hasDateColumn)
            Expanded(
              flex: 2,
              child: AppText(
                date,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ),
          Expanded(
            flex: 2,
            child: _noteText(
              expense,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(flex: 2, child: amount),
          SizedBox(
            width: 128,
            child: FittedBox(
              alignment: Alignment.centerRight,
              fit: BoxFit.scaleDown,
              child: controls,
            ),
          ),
        ],
      ),
    );
  }

  Widget _noteText(
    Expense expense, {
    String? prefix,
    TextAlign? textAlign,
    int? maxLines,
    TextOverflow? overflow,
  }) => ValueListenableBuilder<String>(
    valueListenable: appLanguageCode,
    builder: (context, languageCode, _) {
      final note = expense.category == 'iklan'
          ? [
              localizeAppText(
                marketplaceNames[expense.platform] ?? expense.platform,
                languageCode: languageCode,
              ),
              expense.productName.isEmpty
                  ? localizeAppText(
                      'Semua produk / umum',
                      languageCode: languageCode,
                    )
                  : expense.productName,
              if (expense.note.isNotEmpty) expense.note,
            ].join(' · ')
          : expense.note.isEmpty
          ? '—'
          : expense.note;
      return Text(
        prefix == null ? note : '$prefix · $note',
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
        style: const TextStyle(color: _muted, fontSize: 12),
      );
    },
  );

  Widget _name(Expense expense) => Row(
    children: [
      CircleAvatar(
        radius: 15,
        backgroundColor: Colors.white.withValues(alpha: .55),
        child: AppText.raw(
          expense.name.isEmpty
              ? '?'
              : expense.name.characters.first.toUpperCase(),
          style: const TextStyle(
            color: _muted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: AppText.raw(
          expense.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
      ),
    ],
  );
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({
    required this.expense,
    required this.total,
    required this.onEdit,
    required this.onDelete,
  });
  final Expense expense;
  final double total;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: _FrostedSurface(
      borderRadius: BorderRadius.circular(14),
      tintOpacity: .2,
      shadow: false,
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 12, right: 2),
        leading: CircleAvatar(
          backgroundColor: _orange.withValues(alpha: .14),
          child: AppText(
            expense.name.isEmpty
                ? '?'
                : expense.name.characters.first.toUpperCase(),
            style: const TextStyle(color: _orange, fontWeight: FontWeight.w700),
          ),
        ),
        title: AppText(
          expense.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: ValueListenableBuilder<String>(
          valueListenable: appLanguageCode,
          builder: (context, languageCode, _) {
            final subtitle = expense.category == 'iklan'
                ? '${localizeAppText(marketplaceNames[expense.platform] ?? expense.platform, languageCode: languageCode)} · ${expense.productName.isEmpty ? localizeAppText('Semua produk / umum', languageCode: languageCode) : expense.productName}${expense.note.isEmpty ? '' : ' · ${expense.note}'}'
                : expense.note.isEmpty
                ? localizeAppText(
                    'Biaya ${categoryNames[expense.category]?.toLowerCase() ?? 'lainnya'}',
                    languageCode: languageCode,
                  )
                : expense.note;
            return Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis);
          },
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppText(
              formatMoney(total),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            PopupMenuButton<String>(
              onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'edit', child: AppText('Ubah')),
                PopupMenuItem(value: 'delete', child: AppText('Hapus')),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _MaterialTile extends StatelessWidget {
  const _MaterialTile({
    required this.material,
    required this.compact,
    required this.onEdit,
    required this.onDelete,
  });

  final MaterialCost material;
  final bool compact;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  Widget _name() => Row(
    children: [
      CircleAvatar(
        radius: 15,
        backgroundColor: Colors.white.withValues(alpha: .55),
        child: AppText(
          material.name.isEmpty
              ? '?'
              : material.name.characters.first.toUpperCase(),
          style: const TextStyle(
            color: _muted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: AppText.raw(
          material.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
      ),
    ],
  );

  // Desktop: tombol sejajar ke samping
  Widget _controls() => Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      _PocketRActionButton(
        icon: null,
        label: 'Ubah',
        compact: true,
        labelOffset: -1,
        foregroundColor: _blue,
        onPressed: onEdit,
      ),
      const SizedBox(width: 4),
      _PocketRActionButton(
        icon: null,
        label: 'Hapus',
        danger: true,
        compact: true,
        labelOffset: -1,
        onPressed: onDelete,
      ),
    ],
  );

  // HP: tombol ditumpuk, Ubah di atas
  Widget _controlsStacked() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _PocketRActionButton(
        icon: null,
        label: 'Ubah',
        compact: true,
        fixedWidth: 64,
        labelOffset: -1,
        foregroundColor: _blue,
        onPressed: onEdit,
      ),
      const SizedBox(height: 6),
      _PocketRActionButton(
        icon: null,
        label: 'Hapus',
        danger: true,
        compact: true,
        fixedWidth: 64,
        labelOffset: -1,
        onPressed: onDelete,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final unit = AppText.raw(
      '${formatNumber(material.qty)} · ${material.unit.isEmpty ? '—' : material.unit}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: _muted, fontSize: 12),
    );
    final price = AppText(
      formatMoney(material.price),
      textAlign: TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.w800),
    );

    if (compact) {
      // Sama seperti rincian bahan: nama + satuan | harga | tombol ditumpuk
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _name(),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(left: 40),
                    child: unit,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            price,
            const SizedBox(width: 8),
            _controlsStacked(),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(
        children: [
          Expanded(flex: 4, child: _name()),
          Expanded(flex: 3, child: Center(child: unit)),
          Expanded(flex: 3, child: price),
          SizedBox(width: 128, child: _controls()),
        ],
      ),
    );
  }
}
