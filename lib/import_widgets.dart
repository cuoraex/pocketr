part of 'main.dart';

class _SalesImportLine {
  const _SalesImportLine({
    required this.date,
    required this.product,
    required this.productName,
    required this.qty,
    required this.color,
    required this.size,
    required this.other,
    required this.weight,
  });

  final String date;
  final Product product;
  final String productName;
  final double qty;
  final String color;
  final String size;
  final String other;
  final double weight;
}

class _SalesImportPreview {
  const _SalesImportPreview({
    required this.platformName,
    required this.reportName,
    this.shortReportName,
    required this.confirmTitle,
    required this.readyCaption,
    required this.additions,
    required this.productsByTitle,
    required this.newProductIds,
    required this.newlyAddedProducts,
    required this.newlyAddedColors,
    required this.newProductDetails,
    required this.newColorDetails,
    required this.missingBalanceOrders,
    required this.missingBalanceDetails,
    required this.skippedInvalidOrders,
    required this.skippedDetails,
    required this.duplicates,
    required this.duplicateDetails,
    required this.issues,
    required this.ignoredStatuses,
    required this.ignoredStatusDetails,
    required this.ignoredStatusRows,
    required this.returnedRows,
    required this.returnedDetails,
  });

  final String platformName;
  final String reportName;
  final String? shortReportName;
  final String confirmTitle;
  final String readyCaption;
  final List<Sale> additions;
  final Map<String, Product> productsByTitle;
  final Set<String> newProductIds;
  final int newlyAddedProducts;
  final int newlyAddedColors;
  final List<String> newProductDetails;
  final List<String> newColorDetails;
  final int missingBalanceOrders;
  final List<String> missingBalanceDetails;
  final int skippedInvalidOrders;
  final List<String> skippedDetails;
  final int duplicates;
  final List<String> duplicateDetails;
  final List<String> issues;
  final int ignoredStatuses;
  final List<String> ignoredStatusDetails;
  final List<List<Object?>> ignoredStatusRows;
  final int returnedRows;
  final List<String> returnedDetails;
}

class _HppImportAction extends StatefulWidget {
  const _HppImportAction({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;
  final bool primary;

  @override
  State<_HppImportAction> createState() => _HppImportActionState();
}

class _HppImportActionState extends State<_HppImportAction> {
  bool _pressed = false;

  Future<void> _handleTap() async {
    setState(() => _pressed = true);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    setState(() => _pressed = false);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _pressed ? .98 : 1,
    duration: const Duration(milliseconds: 120),
    curve: Curves.easeOutCubic,
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: _handleTap,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        borderRadius: BorderRadius.circular(16),
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: widget.primary
                ? _blue.withValues(alpha: _pressed ? .16 : .1)
                : Colors.white.withValues(alpha: _pressed ? .62 : .42),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: widget.primary
                  ? _blue.withValues(alpha: _pressed ? .3 : .2)
                  : Colors.white.withValues(alpha: _pressed ? .84 : .64),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: widget.primary
                      ? _blue.withValues(alpha: .14)
                      : Colors.white.withValues(alpha: .7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(widget.icon, color: _blue, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      widget.title,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    AppText(
                      widget.detail,
                      style: const TextStyle(color: _muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSlide(
                offset: _pressed ? const Offset(.18, 0) : Offset.zero,
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOutCubic,
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: _muted.withValues(alpha: .8),
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SalesPlatformCompactCard extends StatelessWidget {
  const _SalesPlatformCompactCard({
    required this.title,
    required this.icon,
    required this.available,
    required this.accent,
    this.description,
    this.action,
  });

  final String title;
  final IconData icon;
  final bool available;
  final Color accent;
  final String? description;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .38),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: .68)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: accent, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppText(
                title,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: (available ? _green : _muted).withValues(alpha: .1),
                borderRadius: BorderRadius.circular(99),
              ),
              child: AppText(
                available ? 'TERSEDIA' : 'SEGERA HADIR',
                style: TextStyle(
                  color: available ? _green : _muted,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .35,
                ),
              ),
            ),
          ],
        ),
        if (description != null) ...[
          const SizedBox(height: 8),
          AppText(
            description!,
            style: const TextStyle(color: _muted, fontSize: 11, height: 1.4),
          ),
        ],
        if (action != null) ...[
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerRight, child: action!),
        ],
      ],
    ),
  );
}

class _SalesPlatformCard extends StatelessWidget {
  const _SalesPlatformCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.available,
    required this.accent,
    required this.action,
  });

  final String title;
  final String description;
  final IconData icon;
  final bool available;
  final Color accent;
  final Widget action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .38),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Colors.white.withValues(alpha: .68)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0c21425b),
          blurRadius: 10,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: accent, size: 21),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: (available ? _green : _muted).withValues(alpha: .1),
                borderRadius: BorderRadius.circular(99),
              ),
              child: AppText(
                available ? 'TERSEDIA' : 'SEGERA HADIR',
                style: TextStyle(
                  color: available ? _green : _muted,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .35,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 11),
        AppText(
          title,
          style: const TextStyle(
            color: _ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        AppText(
          description,
          style: const TextStyle(color: _muted, fontSize: 11, height: 1.4),
        ),
        const Spacer(),
        const SizedBox(height: 12),
        action,
      ],
    ),
  );
}

class _ImportDialogPill extends StatefulWidget {
  const _ImportDialogPill({
    required this.label,
    required this.onPressed,
    this.icon,
    this.blue = false,
    this.danger = false,
    this.labelOffset = -4,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool blue;
  final bool danger;
  final double labelOffset;

  @override
  State<_ImportDialogPill> createState() => _ImportDialogPillState();
}

class _ImportDialogPillState extends State<_ImportDialogPill> {
  @override
  Widget build(BuildContext context) => _ButtonPop(
    enabled: widget.onPressed != null,
    child: _PillFocusIndicator(
      child: Opacity(
        opacity: widget.onPressed == null ? .5 : 1,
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
                      height: 36,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (widget.icon != null) ...[
                              Icon(
                                widget.icon,
                                size: 17,
                                color: widget.blue || widget.danger
                                    ? Colors.white
                                    : _blue,
                              ),
                              const SizedBox(width: 7),
                            ],
                            Transform.translate(
                              offset: Offset(0, widget.labelOffset),
                              child: AppText(
                                widget.label,
                                style: TextStyle(
                                  color: widget.blue || widget.danger
                                      ? Colors.white
                                      : _ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  decoration: TextDecoration.none,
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
  );
}
