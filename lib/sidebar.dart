part of 'main.dart';

class _SidebarProfile extends StatelessWidget {
  const _SidebarProfile({
    required this.businessName,
    required this.image,
    required this.subtitle,
    required this.onTap,
    required this.onTapDown,
  });

  final String businessName;
  final ImageProvider<Object>? image;
  final String subtitle;
  final VoidCallback onTap;
  final ValueChanged<TapDownDetails> onTapDown;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(4),
    child: Row(
      children: [
        _ProfileAvatar(image: image, framed: false),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText.raw(
                businessName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                ),
              ),
              if (subtitle.trim().isNotEmpty)
                AppText.raw(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        _SidebarProfileEditButton(onPressed: onTap, onTapDown: onTapDown),
      ],
    ),
  );
}

class _SidebarProfileEditButton extends StatefulWidget {
  const _SidebarProfileEditButton({
    required this.onPressed,
    required this.onTapDown,
  });

  final VoidCallback onPressed;
  final ValueChanged<TapDownDetails> onTapDown;

  @override
  State<_SidebarProfileEditButton> createState() =>
      _SidebarProfileEditButtonState();
}

class _SidebarProfileEditButtonState extends State<_SidebarProfileEditButton> {
  bool _highlighted = false;

  @override
  Widget build(BuildContext context) => _ButtonPop(
    child: SizedBox(
      width: 28,
      height: 28,
      child: ClipOval(
        child: _windowAwareBlur(
          sigmaX: 10,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: _highlighted
                    ? [
                        Colors.white.withValues(alpha: .88),
                        Colors.white.withValues(alpha: .58),
                      ]
                    : [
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
                onTapDown: widget.onTapDown,
                onHighlightChanged: (highlighted) {
                  setState(() => _highlighted = highlighted);
                },
                onTap: widget.onPressed,
                child: const Center(
                  child: Icon(
                    Icons.edit_outlined,
                    size: 15,
                    color: _blue,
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

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({
    required this.image,
    this.size = 52,
    this.framed = true,
  });

  final ImageProvider<Object>? image;
  final double size;
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final imageSize = framed ? size - 10 : size;
    final radius = BorderRadius.circular(imageSize / 2);
    Widget fallbackImage() => const ColoredBox(
      color: Color(0xffe8f3f8),
      child: Center(
        child: AppText(
          'R',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(0xff354f60),
            fontSize: 23,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
      ),
    );
    Widget buildImage() {
      if (image == null) return fallbackImage();
      return Image(
        image: image!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => fallbackImage(),
      );
    }

    final avatar = Container(
      width: imageSize,
      height: imageSize,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x3321425b),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
          BoxShadow(
            color: Color(0x227ec9e8),
            blurRadius: 14,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            buildImage(),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: image == null ? .1 : .2),
                        Colors.white.withValues(alpha: .035),
                        const Color(0xffbfe9ff).withValues(alpha: .07),
                      ],
                      stops: const [0, .42, 1],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (!framed) return avatar;
    return _FrostedSurface(
      borderRadius: BorderRadius.circular(18),
      tintColor: const Color(0xfff2faff),
      tintOpacity: .58,
      padding: const EdgeInsets.all(5),
      blurSigma: 18,
      prominentShadow: true,
      child: avatar,
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 42,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              AnimatedScale(
                scale: selected ? 1.08 : 1,
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                child: Icon(icon, size: 21, color: selected ? _blue : _ink),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: AppText(
                  label,
                  style: const TextStyle(fontSize: 13).copyWith(
                    color: selected ? _blue : _muted,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _NavMenu extends StatelessWidget {
  const _NavMenu({
    required this.items,
    required this.utilityItems,
    required this.calculatorButtonKey,
    required this.selectedValue,
    required this.onSelected,
    required this.onUtilitySelected,
  });

  final List<(String, String, IconData)> items;
  final List<(String, String, IconData)> utilityItems;
  final GlobalKey calculatorButtonKey;
  final String selectedValue;
  final ValueChanged<String> onSelected;
  final ValueChanged<String> onUtilitySelected;

  @override
  Widget build(BuildContext context) {
    final selectedIndex = items.indexWhere((item) => item.$1 == selectedValue);
    return Column(
      children: [
        SizedBox(
          height: items.length * 42,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (selectedIndex >= 0)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 520),
                  curve: Curves.easeInOutCubicEmphasized,
                  top: selectedIndex * 42 - 1,
                  left: 0,
                  right: 0,
                  height: 44,
                  child: _FrostedSurface(
                    borderRadius: BorderRadius.circular(13),
                    tintColor: const Color(0xfff2faff),
                    tintOpacity: .62,
                    blurSigma: 18,
                    child: const SizedBox.expand(),
                  ),
                ),
              Column(
                children: [
                  for (final item in items)
                    _NavItem(
                      label: item.$2,
                      icon: item.$3,
                      selected: selectedValue == item.$1,
                      onTap: () => onSelected(item.$1),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Spacer(),
        if (utilityItems.isNotEmpty)
          _SidebarUtilityMenu(
            items: utilityItems,
            calculatorButtonKey: calculatorButtonKey,
            onSelected: onUtilitySelected,
          ),
      ],
    );
  }
}

class _SidebarUtilityMenu extends StatefulWidget {
  const _SidebarUtilityMenu({
    required this.items,
    required this.calculatorButtonKey,
    required this.onSelected,
  });

  final List<(String, String, IconData)> items;
  final GlobalKey calculatorButtonKey;
  final ValueChanged<String> onSelected;

  @override
  State<_SidebarUtilityMenu> createState() => _SidebarUtilityMenuState();
}

class _SidebarUtilityMenuState extends State<_SidebarUtilityMenu> {
  int? _hoveredIndex;
  int? _highlightIndex;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onExit: (_) {
      if (_hoveredIndex != null) setState(() => _hoveredIndex = null);
    },
    child: SizedBox(
      height: widget.items.length * 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedPositioned(
            key: const ValueKey('sidebar-utility-highlight-position'),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            top: (_highlightIndex ?? 0) * 40.0,
            left: 0,
            right: 0,
            height: 36,
            child: AnimatedOpacity(
              key: const ValueKey('sidebar-utility-highlight'),
              duration: const Duration(milliseconds: 120),
              opacity: _hoveredIndex == null ? 0 : 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .24),
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .1),
                      blurRadius: 10,
                      blurStyle: BlurStyle.outer,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Column(
            children: [
              for (var index = 0; index < widget.items.length; index++)
                _SidebarUtilityItem(
                  key: widget.items[index].$1 == 'calculator'
                      ? widget.calculatorButtonKey
                      : ValueKey('sidebar-utility-${widget.items[index].$2}'),
                  label: widget.items[index].$2,
                  icon: widget.items[index].$3,
                  hovered: _hoveredIndex == index,
                  onHover: () {
                    if (_hoveredIndex != index) {
                      setState(() {
                        _hoveredIndex = index;
                        _highlightIndex = index;
                      });
                    }
                  },
                  onTap: () => widget.onSelected(widget.items[index].$1),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _SidebarUtilityItem extends StatelessWidget {
  const _SidebarUtilityItem({
    super.key,
    required this.label,
    required this.icon,
    required this.hovered,
    required this.onHover,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool hovered;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: SizedBox(
      height: 36,
      child: _ButtonPop(
        intensity: .45,
        animateHoverScale: false,
        onHoverChanged: (isHovered) {
          if (isHovered) onHover();
        },
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            splashFactory: NoSplash.splashFactory,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Icon(icon, size: 17, color: hovered ? _blue : _muted),
                  const SizedBox(width: 9),
                  Expanded(
                    child: AppText(
                      label,
                      style: TextStyle(
                        color: hovered ? _blue : _muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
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
