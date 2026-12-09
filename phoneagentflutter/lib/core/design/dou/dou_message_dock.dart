import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'dou_layout_scope.dart';
import 'dou_message_dock_row.dart';
import 'dou_message_dock_scope.dart';
import 'dou_message_drag.dart';

/// One complete interactive message unit. Its business subtree always occupies
/// the same slot; only real layout offsets and page-local presentation change.
class DouMessageDock extends StatefulWidget {
  const DouMessageDock({
    super.key,
    required this.identity,
    required this.child,
    required this.preferredWidth,
    this.defaultSide = DouMessageSide.left,
    this.interactive = true,
    this.gesturesEnabled = true,
    this.bottomGap = 10,
  });
  final Object identity;
  final Widget child;
  final double preferredWidth, bottomGap;
  final DouMessageSide defaultSide;
  final bool interactive, gesturesEnabled;
  static bool contentActiveOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MessageContent>()?.active ??
      false;
  @override
  State<DouMessageDock> createState() => _DockState();
}

class _DockState extends State<DouMessageDock>
    with SingleTickerProviderStateMixin {
  final _focus = FocusNode(debugLabel: 'DOU message layout');
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..addListener(_tick);
  DouMessageDockController? _positions;
  DouMessageSide? _localSide;
  double? _dragDelta;
  double _dragStart = 0, _dragTravel = 1;
  Object? _geometry, _gestureOwner;
  int? _ownerGeneration;
  bool _available = false, _initialized = false;
  DouMessageSide get _side =>
      _positions?.sideOf(widget.identity, widget.defaultSide) ??
      _localSide ??
      widget.defaultSide;
  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _positions = DouMessageDockScope.maybeOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(DouMessageDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.identity != widget.identity) {
      _localSide = null;
      _dragDelta = null;
      _gestureOwner = null;
    }
    _sync();
  }

  void _sync() {
    final geometry = (
      MediaQuery.sizeOf(context),
      context.dependOnInheritedWidgetOfExactType<DouAvailableSizeScope>()?.size,
      DouLayoutScope.dataOf(context).revision,
    );
    if (_geometry != geometry || _ownerGeneration != _positions?.generation) {
      _geometry = geometry;
      _dragDelta = null;
      _gestureOwner = null;
      if (_ownerGeneration != _positions?.generation) _initialized = false;
      _ownerGeneration = _positions?.generation;
    }
    final available =
        widget.interactive && DouLayoutScope.metricsOf(context).wide;
    if (_available != available || !widget.gesturesEnabled) {
      _dragDelta = null;
      _gestureOwner = null;
    }
    _available = available;
    final target = _side == DouMessageSide.right ? 1.0 : 0.0;
    if (!_initialized || MediaQuery.disableAnimationsOf(context)) {
      _motion.value = target;
      _initialized = true;
    } else if (_dragDelta == null && _motion.value != target) {
      _motion.animateTo(target, curve: Curves.easeOut);
    }
  }

  void _move(DouMessageSide side) {
    if (!_available || side == _side) {
      _dragDelta = null;
      _sync();
      return;
    }
    if (_dragDelta != null) {
      final released = (_dragStart + _dragDelta! / _dragTravel).clamp(0.0, 1.0);
      _dragDelta = null;
      _motion.value = released;
    }
    _localSide = side;
    _positions?.move(widget.identity, side);
    _sync();
    if (mounted) setState(() {});
  }

  bool get _editing {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused?.widget is EditableText ||
        focused?.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (!_available ||
        _editing ||
        event is! KeyDownEvent ||
        !HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _move(DouMessageSide.left);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _move(DouMessageSide.right);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _blank(DouMessageSide target) => ExcludeSemantics(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: _available && widget.gesturesEnabled
          ? () {
              if (Scrollable.maybeOf(
                    context,
                  )?.position.isScrollingNotifier.value ==
                  true) {
                return;
              }
              _move(target);
            }
          : null,
      child: const SizedBox.expand(),
    ),
  );
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final travel = (bounds.maxWidth - widget.preferredWidth).clamp(
        1.0,
        double.infinity,
      );
      _dragTravel = travel;
      final fraction = _available && _dragDelta != null
          ? (_dragStart + _dragDelta! / travel).clamp(0.0, 1.0)
          : _motion.value;
      return DouMessageDockRow(
        width: _available ? widget.preferredWidth : null,
        fraction: _available ? fraction : 0,
        bottomGap: widget.bottomGap,
        left: _blank(DouMessageSide.left),
        right: _blank(DouMessageSide.right),
        body: _MessageContent(
          active: _available,
          child: Focus(
            focusNode: _focus,
            canRequestFocus: _available,
            onKeyEvent: _key,
            child: Semantics(
              container: _available,
              explicitChildNodes: _available,
              label: _available ? '消息布局' : null,
              customSemanticsActions: _available
                  ? {
                      const CustomSemanticsAction(label: '移到左侧'): () =>
                          _move(DouMessageSide.left),
                      const CustomSemanticsAction(label: '移到右侧'): () =>
                          _move(DouMessageSide.right),
                    }
                  : const {},
              child: RawGestureDetector(
                gestures: _available && widget.gesturesEnabled
                    ? {
                        DouMessageDragRecognizer:
                            GestureRecognizerFactoryWithHandlers<
                              DouMessageDragRecognizer
                            >(
                              () => DouMessageDragRecognizer(debugOwner: this),
                              (recognizer) {
                                recognizer.canStart = (event) {
                                  final hit = HitTestResult();
                                  WidgetsBinding.instance.hitTestInView(
                                    hit,
                                    event.position,
                                    event.viewId,
                                  );
                                  return !hit.path.any(
                                    (entry) => entry.target is RenderEditable,
                                  );
                                };
                                recognizer.onStart = () => _gestureOwner = (
                                  _positions?.generation,
                                  widget.identity,
                                );
                                recognizer.onUpdate = (delta) {
                                  if (!_available ||
                                      _gestureOwner !=
                                          (
                                            _positions?.generation,
                                            widget.identity,
                                          )) {
                                    return;
                                  }
                                  if (_dragDelta == null) {
                                    _dragStart = _motion.value;
                                    _motion.stop();
                                  }
                                  setState(() => _dragDelta = delta.dx);
                                };
                                recognizer.onDockRight = (right) {
                                  if (_gestureOwner !=
                                      (
                                        _positions?.generation,
                                        widget.identity,
                                      )) {
                                    return;
                                  }
                                  _move(
                                    right
                                        ? DouMessageSide.right
                                        : DouMessageSide.left,
                                  );
                                };
                                recognizer.onCancel = () {
                                  if (mounted && _dragDelta != null) {
                                    setState(() => _dragDelta = null);
                                    _sync();
                                  }
                                };
                              },
                            ),
                      }
                    : const {},
                child: widget.child,
              ),
            ),
          ),
        ),
      );
    },
  );
  @override
  void dispose() {
    _motion.dispose();
    _focus.dispose();
    super.dispose();
  }
}

class _MessageContent extends InheritedWidget {
  const _MessageContent({required this.active, required super.child});
  final bool active;
  @override
  bool updateShouldNotify(_MessageContent oldWidget) =>
      active != oldWidget.active;
}
