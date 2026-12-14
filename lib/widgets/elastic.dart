import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

/// All tunable numbers for the elastic interactions, in logical pixels (dp).
class SwipeConstants {
  SwipeConstants._();

  // Swipe to delete
  static const double touchSlop = 8;
  static const double freeZone = 0;
  static const double stiffness = 0.7;
  static const double triggerOffset = 48;
  static const double maxExtent = 100;
  static const double rightMaxExtent = 24;
  static const double neutralZone = 16;
  static const double flingVelocity = 700;
  static const double flingMinFraction = 0.4;
  static const double unarmFraction = 0.9;
  static const double rawCap = 400;
  static const double axisLockRatio = 1.5;

  // Pull to refresh
  static const double refreshFreeZone = 0;
  static const double refreshStiffness = 0.9;
  static const double refreshTrigger = 60;
  static const double refreshMaxExtent = 100;
  static const double refreshHold = 56;

  static const SpringDescription spring =
      SpringDescription(mass: 1, stiffness: 380, damping: 28);
}

/// Maps finger travel [raw] to displayed travel: 1:1 inside [free], then
/// soft inverse-proportional resistance that never passes [max].
double rubberBand(
  double raw, {
  double free = 48,
  double max = 140,
  double k = 1.0,
}) {
  if (raw <= free) return raw;
  final excess = raw - free;
  final range = max - free;
  return free + range * (1 - 1 / (excess * k / range + 1));
}

Future<void> _settle(
  AnimationController controller,
  double target, {
  double velocity = 0,
  bool reduceMotion = false,
}) async {
  try {
    if (reduceMotion) {
      await controller
          .animateTo(target,
              duration: const Duration(milliseconds: 90), curve: Curves.easeOut)
          .orCancel;
    } else {
      await controller
          .animateWith(
            SpringSimulation(SwipeConstants.spring, controller.value, target,
                velocity.clamp(-3000.0, 3000.0)),
          )
          .orCancel;
      controller.value = target;
    }
  } on TickerCanceled {
    // A new gesture took over; nothing to finish.
  }
}

class _AxisLockedHorizontalDrag extends HorizontalDragGestureRecognizer {
  Offset _start = Offset.zero;
  Offset _latest = Offset.zero;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _start = _latest = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    _latest = event.position;
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    final moved = _latest - _start;
    return super.hasSufficientGlobalDistanceToAccept(
            pointerDeviceKind, deviceTouchSlop) &&
        moved.dx.abs() > moved.dy.abs() * SwipeConstants.axisLockRatio;
  }
}

/// Swipe left to reveal an elastic, progressively red delete action.
/// [confirm] shows the confirmation; [onDeleted] runs after the slide-out
/// and collapse animation finish.
class ElasticSwipeToDelete extends StatefulWidget {
  const ElasticSwipeToDelete({
    super.key,
    required this.child,
    required this.confirm,
    required this.onDeleted,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.gap = 0,
  });

  final Widget child;
  final Future<bool> Function() confirm;
  final VoidCallback onDeleted;
  final BorderRadius borderRadius;
  final double gap;

  @override
  State<ElasticSwipeToDelete> createState() => _ElasticSwipeToDeleteState();
}

class _ElasticSwipeToDeleteState extends State<ElasticSwipeToDelete>
    with TickerProviderStateMixin {
  static const _deleteRed = Color(0xFFD32F2F);

  late final AnimationController _offset =
      AnimationController.unbounded(vsync: this);
  late final AnimationController _collapse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
  );
  late final Animation<double> _popScale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.2), weight: 1),
    TweenSequenceItem(tween: Tween(begin: 1.2, end: 1.0), weight: 1),
  ]).animate(_pop);

  double _raw = 0;
  double _width = 0;
  bool _armed = false;
  bool _halfFired = false;
  bool _busy = false;
  bool _reduceMotion = false;

  @override
  void dispose() {
    _offset.dispose();
    _collapse.dispose();
    _pop.dispose();
    super.dispose();
  }

  double _progress(double shown) {
    const start = SwipeConstants.neutralZone;
    return ((shown - start) / (SwipeConstants.triggerOffset - start))
        .clamp(0.0, 1.0);
  }

  void _onUpdate(DragUpdateDetails details) {
    if (_busy) return;
    _raw = (_raw - details.delta.dx)
        .clamp(-SwipeConstants.rawCap, SwipeConstants.rawCap);
    final shown = _raw >= 0
        ? rubberBand(
            _raw,
            free: SwipeConstants.freeZone,
            max: SwipeConstants.maxExtent,
            k: SwipeConstants.stiffness,
          )
        : -rubberBand(-_raw, free: 0, max: SwipeConstants.rightMaxExtent);
    _offset.value = shown;
    _updateArmed(shown);
  }

  void _updateArmed(double shown) {
    final armedNow = _armed
        ? shown >= SwipeConstants.triggerOffset * SwipeConstants.unarmFraction
        : shown >= SwipeConstants.triggerOffset;
    if (armedNow && !_armed) {
      HapticFeedback.heavyImpact();
      _pop.forward(from: 0);
    }
    _armed = armedNow;

    final progress = _progress(shown);
    if (!_halfFired && progress >= 0.5) {
      HapticFeedback.selectionClick();
      _halfFired = true;
    } else if (_halfFired && progress < 0.35) {
      _halfFired = false;
    }
  }

  Future<void> _onEnd(DragEndDetails details) async {
    if (_busy) return;
    final velocity = details.velocity.pixelsPerSecond.dx;
    final shown = _offset.value;
    final fling = velocity <= -SwipeConstants.flingVelocity &&
        shown >= SwipeConstants.triggerOffset * SwipeConstants.flingMinFraction;
    if (_armed || fling) {
      await _requestDelete(velocity: -velocity);
    } else {
      _reset();
      await _settle(_offset, 0,
          velocity: -velocity, reduceMotion: _reduceMotion);
    }
  }

  void _reset() {
    _raw = 0;
    _armed = false;
    _halfFired = false;
  }

  Future<void> _requestDelete({double velocity = 0}) async {
    if (_busy) return;
    _busy = true;
    _settle(_offset, SwipeConstants.triggerOffset,
        velocity: velocity, reduceMotion: _reduceMotion);

    final confirmed = await widget.confirm();
    if (!mounted) return;

    if (confirmed) {
      await _offset
          .animateTo(
            _width,
            duration: Duration(milliseconds: _reduceMotion ? 60 : 180),
            curve: Curves.easeIn,
          )
          .orCancel;
      if (!mounted) return;
      await _collapse
          .animateBack(0,
              duration: Duration(milliseconds: _reduceMotion ? 60 : 220),
              curve: Curves.easeInOut)
          .orCancel;
      if (mounted) widget.onDeleted();
    } else {
      _reset();
      _busy = false;
      await _settle(_offset, 0, reduceMotion: _reduceMotion);
    }
  }

  Widget _buildBackground(BuildContext context) {
    final shown = _offset.value;
    if (shown <= 0.5) return const SizedBox.shrink();

    final progress = _progress(shown);
    final t = Curves.easeOutCubic.transform(progress);
    final neutral = Theme.of(context).colorScheme.surfaceContainerHigh;
    final iconFade = ((progress - 0.2) / 0.8).clamp(0.0, 1.0);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.lerp(neutral, _deleteRed, t),
        borderRadius: widget.borderRadius,
      ),
      child: Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: shown,
          child: Opacity(
            opacity: iconFade,
            child: ScaleTransition(
              scale: _popScale,
              child: Transform.scale(
                scale: 0.6 + 0.4 * iconFade,
                child: const Center(
                  child: Icon(Icons.delete_outline, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _reduceMotion = MediaQuery.disableAnimationsOf(context);

    final gestures = <Type, GestureRecognizerFactory>{
      _AxisLockedHorizontalDrag:
          GestureRecognizerFactoryWithHandlers<_AxisLockedHorizontalDrag>(
        _AxisLockedHorizontalDrag.new,
        (recognizer) {
          recognizer
            ..onUpdate = _onUpdate
            ..onEnd = _onEnd
            ..onCancel = () => _onEnd(DragEndDetails());
        },
      ),
    };

    return Semantics(
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Delete'): _requestDelete,
      },
      child: SizeTransition(
        sizeFactor: _collapse,
        axisAlignment: -1,
        child: Padding(
          padding: EdgeInsets.only(bottom: widget.gap),
          child: LayoutBuilder(
            builder: (context, constraints) {
              _width = constraints.maxWidth;
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  gestureSettings: const DeviceGestureSettings(
                      touchSlop: SwipeConstants.touchSlop),
                ),
                child: RawGestureDetector(
                  gestures: gestures,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: Listenable.merge([_offset, _pop]),
                          builder: (context, _) => _buildBackground(context),
                        ),
                      ),
                      AnimatedBuilder(
                        animation: _offset,
                        child: widget.child,
                        builder: (context, child) => Transform.translate(
                          offset: Offset(-_offset.value, 0),
                          child: child,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Elastic pull-to-refresh for a vertically scrolling [child] driven by
/// [controller]. The pull only starts when the list is at the top.
class ElasticRefresh extends StatefulWidget {
  const ElasticRefresh({
    super.key,
    required this.controller,
    required this.onRefresh,
    required this.child,
    this.stretchColor,
  });

  final Color? stretchColor;
  final ScrollController controller;
  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<ElasticRefresh> createState() => _ElasticRefreshState();
}

class _ElasticRefreshState extends State<ElasticRefresh>
    with SingleTickerProviderStateMixin {
  late final AnimationController _offset =
      AnimationController.unbounded(vsync: this);

  bool _tracking = false;
  bool _decided = false;
  bool _pulling = false;
  bool _armed = false;
  bool _refreshing = false;
  double _raw = 0;
  Offset _acc = Offset.zero;

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  bool get _atTop =>
      widget.controller.hasClients && widget.controller.position.pixels <= 0.5;

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  void _onDown(PointerDownEvent event) {
    if (_refreshing) return;
    _tracking = _atTop;
    _decided = false;
    _pulling = false;
    _armed = false;
    _acc = Offset.zero;
    if (_offset.isAnimating) _offset.stop();
    _raw = _offset.value;
  }

  void _onMove(PointerMoveEvent event) {
    if (!_tracking || _refreshing) return;

    var dy = event.delta.dy;
    if (!_decided) {
      _acc += event.delta;
      if (_acc.distance < SwipeConstants.touchSlop) return;
      _decided = true;
      _pulling = _acc.dy > 0 &&
          _acc.dy > _acc.dx.abs() * SwipeConstants.axisLockRatio &&
          _atTop;
      if (!_pulling) {
        _tracking = false;
        return;
      }
      dy = _acc.dy;
    }
    if (!_pulling) return;

    if (widget.controller.hasClients && widget.controller.position.pixels > 0) {
      widget.controller.jumpTo(0);
    }

    _raw += dy;
    if (_raw <= 0) {
      _raw = 0;
      _offset.value = 0;
      _armed = false;
      if (dy < 0) {
        _pulling = false;
        _tracking = false;
      }
      return;
    }

    final shown = rubberBand(
      _raw,
      free: SwipeConstants.refreshFreeZone,
      max: SwipeConstants.refreshMaxExtent,
      k: SwipeConstants.refreshStiffness,
    );
    _offset.value = shown;

    final armedNow = _armed
        ? shown >= SwipeConstants.refreshTrigger * SwipeConstants.unarmFraction
        : shown >= SwipeConstants.refreshTrigger;
    if (armedNow && !_armed) HapticFeedback.lightImpact();
    _armed = armedNow;
  }

  Future<void> _onEnd(PointerEvent event) async {
    if (!_pulling) {
      _tracking = false;
      return;
    }
    _pulling = false;
    _tracking = false;

    if (!_armed) {
      _raw = 0;
      await _settle(_offset, 0, reduceMotion: _reduceMotion);
      return;
    }

    _armed = false;
    _refreshing = true;
    await _settle(_offset, SwipeConstants.refreshHold,
        reduceMotion: _reduceMotion);
    try {
      await widget.onRefresh();
    } catch (e) {
      debugPrint('Refresh failed: $e');
    }
    _raw = 0;
    _refreshing = false;
    if (mounted) await _settle(_offset, 0, reduceMotion: _reduceMotion);
  }

  static const double _contentShift = 0.45;

  Widget _buildIndicator(BuildContext context, double shown) {
    final progress =
        (shown / SwipeConstants.refreshTrigger).clamp(0.0, 1.0).toDouble();
    final scheme = Theme.of(context).colorScheme;
    final safeTop = MediaQuery.paddingOf(context).top;
    final top = safeTop + shown * 0.9 - 36;
    final visible = _refreshing ? 1.0 : Curves.easeOut.transform(progress);
    final armed = _armed || _refreshing;

    return Positioned(
      top: top,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Opacity(
          opacity: visible,
          child: Center(
            child: Transform.scale(
              scale: 0.6 + 0.4 * visible,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        strokeCap: StrokeCap.round,
                        color: scheme.onPrimaryContainer,
                        backgroundColor: scheme.onPrimaryContainer.withValues(alpha: 0.2),
                        value: _refreshing ? null : progress,
                      ),
                    ),
                    AnimatedOpacity(
                      opacity: _refreshing ? 0 : 1,
                      duration: const Duration(milliseconds: 150),
                      child: AnimatedRotation(
                        turns: armed ? 0.5 : 0,
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutBack,
                        child: Icon(
                          Icons.arrow_downward_rounded,
                          size: 18,
                          color: scheme.onPrimaryContainer,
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

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onEnd,
      onPointerCancel: _onEnd,
      child: Stack(
        children: [
          if (widget.stretchColor != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnimatedBuilder(
                animation: _offset,
                builder: (context, _) => ColoredBox(
                  color: widget.stretchColor!,
                  child: SizedBox(
                    height: _offset.value * _contentShift + 1,
                    width: double.infinity,
                  ),
                ),
              ),
            ),
          AnimatedBuilder(
            animation: _offset,
            child: widget.child,
            builder: (context, child) => Transform.translate(
              offset: Offset(
                0,
                _offset.value < 0 ? 0 : _offset.value * _contentShift,
              ),
              child: child,
            ),
          ),
          AnimatedBuilder(
            animation: _offset,
            builder: (context, _) => _buildIndicator(context, _offset.value),
          ),
        ],
      ),
    );
  }
}
