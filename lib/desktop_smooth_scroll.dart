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
class DesktopSmoothScroll extends StatefulWidget {
  const DesktopSmoothScroll({
    super.key,
    this.controller,
    this.smoothingRate = 16.0,
    required this.builder,
  });

  final ScrollController? controller;

  /// Higher values feel snappier; lower values feel softer.
  /// `16.0` gives ~62ms time constant (~96% settled in ~200ms).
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

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (event.kind != PointerDeviceKind.mouse) return;
    final delta = event.scrollDelta.dy;
    if (delta == 0) return;

    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isShiftPressed) return;

    final position = _activePosition;
    if (position == null ||
        position.maxScrollExtent <= position.minScrollExtent) {
      return;
    }

    final current = position.pixels;
    final externalJump =
        _ticker.isActive && (current - _lastAppliedOffset).abs() > 1.0;
    final baseTarget = (!_ticker.isActive || externalJump)
        ? current
        : _targetOffset;
    final nextTarget = (baseTarget + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );

    if (nextTarget == current && !_ticker.isActive) {
      return;
    }

    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final activePosition = _activePosition;
      if (activePosition == null) return;
      final nowCurrent = activePosition.pixels;
      final jumped =
          _ticker.isActive && (nowCurrent - _lastAppliedOffset).abs() > 1.0;
      final resolvedBase = (!_ticker.isActive || jumped)
          ? nowCurrent
          : _targetOffset;
      _targetOffset = (resolvedBase + delta).clamp(
        activePosition.minScrollExtent,
        activePosition.maxScrollExtent,
      );
      if ((_targetOffset - nowCurrent).abs() < 0.5) {
        _lastAppliedOffset = _targetOffset;
        activePosition.jumpTo(_targetOffset);
        _stopTicker();
        return;
      }
      _lastAppliedOffset = nowCurrent;
      if (!_ticker.isActive) {
        _lastElapsed = null;
        _ticker.start();
      }
    });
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
