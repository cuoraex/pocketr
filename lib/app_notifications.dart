part of 'main.dart';

class _AppNotification {
  const _AppNotification({
    required this.message,
    required this.isError,
    required this.width,
    this.aboveBottomNavigation = false,
  });

  final String message;
  final bool isError;
  final double? width;
  final bool aboveBottomNavigation;
}

class _AppNotificationLayer extends StatelessWidget {
  const _AppNotificationLayer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      child,
      const _MobileNotificationHost(),
      const _DesktopNotificationHost(),
      ValueListenableBuilder<_AppNotification?>(
        valueListenable: _appNotification,
        builder: (context, notification, _) {
          if (notification == null) return const SizedBox.shrink();
          return const SizedBox.shrink();
        },
      ),
    ],
  );
}

// Popup notifikasi versi HP: muncul naik + fade, hilang turun + fade
class _MobileNotificationHost extends StatefulWidget {
  const _MobileNotificationHost();

  @override
  State<_MobileNotificationHost> createState() =>
      _MobileNotificationHostState();
}

class _MobileNotificationHostState extends State<_MobileNotificationHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    reverseDuration: const Duration(milliseconds: 240),
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutBack,
    reverseCurve: Curves.easeInCubic,
  );
  _AppNotification? _shown;

  @override
  void initState() {
    super.initState();
    _appNotification.addListener(_onNotificationChanged);
  }

  @override
  void dispose() {
    _appNotification.removeListener(_onNotificationChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onNotificationChanged() {
    final next = _appNotification.value;
    if (next != null && next.aboveBottomNavigation) {
      setState(() => _shown = next);
      _controller.forward(from: 0);
    } else if (_shown != null) {
      _controller.reverse().whenComplete(() {
        if (mounted && _appNotification.value == null) {
          setState(() => _shown = null);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final notification = _shown;
    if (notification == null) return const SizedBox.shrink();
    final mediaQuery = MediaQuery.of(context);
    final aboveNavigationBottom = mediaQuery.padding.bottom + 82 + 12;
    final aboveKeyboardBottom = mediaQuery.viewInsets.bottom + 16;
    final notificationBottom = aboveKeyboardBottom > aboveNavigationBottom
        ? aboveKeyboardBottom
        : aboveNavigationBottom;
    return ValueListenableBuilder<int>(
      valueListenable: _paginationDockCount,
      builder: (context, dockCount, _) => Positioned(
        left: 0,
        right: 0,
        bottom: notificationBottom + (dockCount > 0 ? 54.0 : 0.0),
        child: IgnorePointer(
          child: AnimatedBuilder(
            animation: _curve,
            builder: (context, child) {
              final t = _curve.value;
              return Transform.translate(
                offset: Offset(0, (1 - t) * 28),
                child: Transform.scale(scale: .92 + .08 * t, child: child),
              );
            },
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: _NotificationGlass(
                    animation: _curve,
                    notification: notification,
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

// Popup notifikasi versi desktop: di tengah atas (sejajar bar drag), fade in/out
class _DesktopNotificationHost extends StatefulWidget {
  const _DesktopNotificationHost();

  @override
  State<_DesktopNotificationHost> createState() =>
      _DesktopNotificationHostState();
}

class _DesktopNotificationHostState extends State<_DesktopNotificationHost>
    with SingleTickerProviderStateMixin {
  // Jarak dari tepi atas window. Makin kecil = makin ke atas.
  static const _bottom = 16.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    reverseDuration: const Duration(milliseconds: 200),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeIn,
  );
  _AppNotification? _shown;

  @override
  void initState() {
    super.initState();
    _appNotification.addListener(_onNotificationChanged);
  }

  @override
  void dispose() {
    _appNotification.removeListener(_onNotificationChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onNotificationChanged() {
    final next = _appNotification.value;
    if (next != null && !next.aboveBottomNavigation) {
      setState(() => _shown = next);
      _controller.forward(from: 0);
    } else if (_shown != null) {
      _controller.reverse().whenComplete(() {
        if (mounted && _appNotification.value == null) {
          setState(() => _shown = null);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final notification = _shown;
    if (notification == null) return const SizedBox.shrink();
    return Positioned(
      left: 0,
      right: 0,
      bottom: _bottom,
      child: IgnorePointer(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: notification.width ?? 560,
              ),
              child: SizedBox(
                width: notification.width,
                child: _NotificationGlass(
                  animation: _fade,
                  notification: notification,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Isi notifikasi berbahan kaca. Yang dianimasikan adalah kekuatan blur, warna,
/// dan teksnya, supaya blur tidak telat muncul (bukan fade seluruh panel).
class _NotificationGlass extends StatelessWidget {
  const _NotificationGlass({
    required this.animation,
    required this.notification,
  });

  final Animation<double> animation;
  final _AppNotification notification;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) {
      final t = animation.value.clamp(0.0, 1.0).toDouble();
      return _FrostedSurface(
        borderRadius: BorderRadius.circular(
          notification.message.length > 60 ? 22 : 99,
        ),
        tintColor: notification.isError ? _red : _popupTintColor,
        tintOpacity: (notification.isError ? .28 : .62) * t,
        blurSigma: 18 * t + .01,
        directBackdropBlur: true,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shadow: false,
        child: Opacity(
          opacity: t,
          child: AppText(
            notification.message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _ink,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              height: 1.35,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      );
    },
  );
}
