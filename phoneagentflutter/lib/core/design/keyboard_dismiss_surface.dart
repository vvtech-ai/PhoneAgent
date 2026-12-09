import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A last-choice gesture on the page background. Descendant gesture
/// recognizers (buttons, editable text, scrolling and modal barriers) win first.
class KeyboardDismissSurface extends StatefulWidget {
  const KeyboardDismissSurface({super.key, required this.child});

  final Widget child;

  @override
  State<KeyboardDismissSurface> createState() => _KeyboardDismissSurfaceState();
}

class _KeyboardDismissSurfaceState extends State<KeyboardDismissSurface> {
  FocusNode? _blankFocus;
  Offset? _down;
  int? _pointer;

  void _start(PointerDownEvent event) {
    final focus = FocusManager.instance.primaryFocus;
    if (_pointer != null) {
      _blankFocus = null;
      return;
    }
    if (focus?.context?.findAncestorStateOfType<EditableTextState>() == null) {
      return;
    }
    _pointer = event.pointer;
    _down = event.position;
    final hits = HitTestResult();
    GestureBinding.instance.hitTestInView(hits, event.position, event.viewId);
    for (final entry in hits.path) {
      final target = entry.target;
      if (target is RenderEditable ||
          target is RenderTapRegion && target.groupId == EditableText ||
          target is RenderSemanticsGestureHandler &&
              (target.onTap != null || target.onLongPress != null) ||
          target is RenderSemanticsAnnotations &&
              (target.properties.button == true ||
                  target.properties.slider == true ||
                  target.properties.onTap != null)) {
        return;
      }
    }
    _blankFocus = focus;
  }

  void _dismiss() {
    if (_blankFocus?.hasPrimaryFocus == true) _blankFocus!.unfocus();
    _blankFocus = null;
  }

  void _finish(PointerEvent event) {
    if (_pointer != event.pointer) return;
    _pointer = null;
    // Gesture callbacks for this pointer-up run after hit-test dispatch.
    if (event is PointerCancelEvent) _blankFocus = null;
  }

  bool _shortListDrag(ScrollNotification notification) {
    // iOS can bounce even a list with zero scroll range. Its recognizer
    // wins the gesture arena, but there is no list content to move.
    if (_blankFocus == null ||
        _down == null ||
        notification.metrics.axis != Axis.vertical ||
        notification.metrics.maxScrollExtent >
            notification.metrics.minScrollExtent) {
      return false;
    }
    final drag = switch (notification) {
      ScrollUpdateNotification(:final dragDetails) => dragDetails,
      OverscrollNotification(:final dragDetails) => dragDetails,
      _ => null,
    };
    if (drag != null &&
        notification.context
                ?.findAncestorWidgetOfExactType<RefreshIndicator>() ==
            null) {
      final delta = drag.globalPosition - _down!;
      if (delta.dy.abs() > kTouchSlop && delta.dy.abs() > delta.dx.abs()) {
        _dismiss();
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) {
      if (_pointer == null) _blankFocus = null;
      _start(event);
    },
    onPointerUp: _finish,
    onPointerCancel: _finish,
    child: NotificationListener<ScrollNotification>(
      onNotification: _shortListDrag,
      child: ListenableBuilder(
        listenable: FocusManager.instance,
        child: widget.child,
        builder: (context, child) {
          final editing =
              FocusManager.instance.primaryFocus?.context
                  ?.findAncestorStateOfType<EditableTextState>() !=
              null;
          return GestureDetector(
            excludeFromSemantics: true,
            behavior: HitTestBehavior.translucent,
            onTap: editing ? _dismiss : null,
            onVerticalDragStart: editing ? (_) => _dismiss() : null,
            child: child,
          );
        },
      ),
    ),
  );
}
