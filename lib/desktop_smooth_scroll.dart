import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Builds a scrollable desktop view whose mouse-wheel input is smoothly
/// interpolated on every display vsync tick (60/120/144/165Hz+).
///
/// The returned `wrapChild` must be placed as a direct descendant inside the
/// scrollable (wrapping the full viewport area, including padding) so its
/// [Listener] receives [PointerScrollEvent] before the scrollable's own
/// discrete jump handler while preserving nested scrollables, scrollbar
/// dragging, keyboard scrolling, and native trackpad inertia.
///
/// Like a web browser, a wheel gesture stays "latched" to the scrollable that
/// started it: while the user keeps scrolling, nested lists that slide under
/// the cursor do not steal the wheel until the gesture pauses briefly.
class DesktopSmoothScroll extends StatefulWidget {
  const DesktopSmoothScroll({
    super.key,
    this.controller,
    this.smoothingRate = 48.0,
    required this.builder,
  });

  final ScrollController? controller;

  /// Higher values feel snappier; lower values feel softer.
  final double smoothingRate;

  final Widget Function(
    BuildContext context,
    ScrollController controller,
    Widget Function(Widget child) wrapChild,
  )
  builder;

  @override
  State<DesktopSmoothScroll> createState() => _DesktopSmoothScrollState();
}

class _DesktopSmoothScrollState extends State<DesktopSmoothScroll>
    with SingleTickerProviderStateMixin {
  /// Scrollable that owns the current wheel gesture.
  static _DesktopSmoothScrollState? _latched;
  static DateTime? _latchedAt;
  static const _latchWindow = Duration(milliseconds: 320);

  ScrollController? _ownedController;
  late final Ticker _ticker;
  double _targetOffset = 0;
  double _lastAppliedOffset = 0;
  Duration? _lastElapsed;

  ScrollController get _controller =>
      widget.controller ?? (_ownedController ??= ScrollController());

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void didUpdateWidget(covariant DesktopSmoothScroll oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _stopTicker();
      if (widget.controller != null) {
        _ownedController?.dispose();
        _ownedController = null;
      }
    }
  }

  @override
  void dispose() {
    if (identical(_latched, this)) {
      _latched = null;
      _latchedAt = null;
    }
    _stopTicker();
    _ticker.dispose();
    _ownedController?.dispose();
    super.dispose();
  }

  void _stopTicker() {
    if (_ticker.isActive) {
      _ticker.stop();
    }
    _lastElapsed = null;
  }

  ScrollPosition? get _activePosition {
    final controller = _controller;
    if (!controller.hasClients || controller.positions.length != 1) {
      return null;
    }
    final position = controller.position;
    if (!position.hasContentDimensions) return null;
    return position;
  }

  double _baseOffset(ScrollPosition position) {
    final current = position.pixels;
    final externalJump =
        _ticker.isActive && (current - _lastAppliedOffset).abs() > 1.0;
    return (!_ticker.isActive || externalJump) ? current : _targetOffset;
  }

  /// Whether this scrollable can still move in the direction of [delta].
  bool _canScroll(double delta) {
    final position = _activePosition;
    if (position == null ||
        position.maxScrollExtent <= position.minScrollExtent) {
      return false;
    }
    final base = _baseOffset(position);
    final next = (base + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    return (next - base).abs() > 0.01;
  }

  void _markLatched() {
    _latched = this;
    _latchedAt = DateTime.now();
  }

  void _applyDelta(double delta) {
    final position = _activePosition;
    if (position == null) return;
    _markLatched();
    final current = position.pixels;
    _targetOffset = (_baseOffset(position) + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((_targetOffset - current).abs() < 0.5) {
      _lastAppliedOffset = _targetOffset;
      position.jumpTo(_targetOffset);
      _stopTicker();
      return;
    }
    _lastAppliedOffset = current;
    if (!_ticker.isActive) {
      _lastElapsed = null;
      _ticker.start();
    }
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (event.kind != PointerDeviceKind.mouse) return;
    final delta = event.scrollDelta.dy;
    if (delta == 0) return;

    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isShiftPressed) return;

    // Keep the wheel gesture on the scrollable that started it.
    final latched = _latched;
    final latchedAt = _latchedAt;
    if (latched != null &&
        !identical(latched, this) &&
        latched.mounted &&
        latchedAt != null &&
        DateTime.now().difference(latchedAt) < _latchWindow &&
        latched._canScroll(delta)) {
      _latchedAt = DateTime.now();
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (_) => latched._applyDelta(delta),
      );
      return;
    }

    if (!_canScroll(delta)) {
      // At the edge: finish any leftover easing instantly and let the
      // ancestor scrollable take the wheel without delay.
      final position = _activePosition;
      if (position != null && _ticker.isActive) {
        _lastAppliedOffset = _targetOffset;
        position.jumpTo(_targetOffset);
        _stopTicker();
      }
      return;
    }

    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => _applyDelta(delta),
    );
  }

  void _onPointerDown(PointerDownEvent _) {
    _stopTicker();
  }

  void _onTick(Duration elapsed) {
    final position = _activePosition;
    if (position == null) {
      _stopTicker();
      return;
    }

    final current = position.pixels;
    if ((current - _lastAppliedOffset).abs() > 1.0) {
      _targetOffset = current;
      _stopTicker();
      return;
    }

    _targetOffset = _targetOffset.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );

    final dtSeconds = _lastElapsed == null
        ? 0.008
        : (elapsed - _lastElapsed!).inMicroseconds / 1000000.0;
    _lastElapsed = elapsed;
    final clampedDt = dtSeconds.clamp(0.001, 0.05);

    final remaining = _targetOffset - current;
    if (remaining.abs() < 0.5) {
      _lastAppliedOffset = _targetOffset;
      position.jumpTo(_targetOffset);
      _stopTicker();
      return;
    }

    final factor = 1.0 - math.exp(-clampedDt * widget.smoothingRate);
    final next = (current + remaining * factor).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    _lastAppliedOffset = next;
    position.jumpTo(next);
  }

  Widget _wrapChild(Widget child) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerSignal: _onPointerSignal,
    onPointerDown: _onPointerDown,
    child: child,
  );

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _controller, _wrapChild);
}
