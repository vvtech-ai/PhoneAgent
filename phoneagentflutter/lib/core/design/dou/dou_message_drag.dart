import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

/// Wins the same pointer arena as the original button only after a horizontal
/// layout drag is proven. Losing/releasing never synthesizes a business tap.
class DouMessageDragRecognizer extends OneSequenceGestureRecognizer {
  DouMessageDragRecognizer({super.debugOwner});
  ValueChanged<Offset>? onUpdate;
  ValueChanged<bool>? onDockRight;
  VoidCallback? onCancel, onStart;
  bool Function(PointerDownEvent)? canStart;
  bool _multiple = false;
  int? _pointer;
  Offset _start = Offset.zero, _delta = Offset.zero;
  bool _accepted = false, _qualified = false, _wonArena = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (canStart?.call(event) == false) return;
    if (_pointer != null) {
      _multiple = true;
      onCancel?.call();
      resolve(GestureDisposition.rejected);
      return;
    }
    _pointer = event.pointer;
    _start = event.position;
    _delta = Offset.zero;
    _accepted = false;
    _qualified = false;
    _wonArena = false;
    _multiple = false;
    onStart?.call();
    startTrackingPointer(event.pointer, event.transform);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    if (_multiple && event is PointerMoveEvent) return;
    if (event is PointerMoveEvent) {
      _delta = event.position - _start;
      if (!_accepted) {
        if (_delta.dx.abs() >= 36 && _delta.dx.abs() >= 1.5 * _delta.dy.abs()) {
          _qualified = true;
          resolve(GestureDisposition.accepted);
          if (_wonArena) _accepted = true;
        } else if (_delta.dy.abs() >= kTouchSlop &&
            _delta.dy.abs() >= _delta.dx.abs() / 1.5) {
          resolve(GestureDisposition.rejected);
        }
      }
      if (_accepted) onUpdate?.call(_delta);
    } else if (event is PointerUpEvent) {
      if (_accepted && !_multiple) {
        onDockRight?.call(_delta.dx > 0);
      } else {
        resolve(GestureDisposition.rejected);
      }
      stopTrackingPointer(event.pointer);
      _pointer = null;
      _accepted = false;
    } else if (event is PointerCancelEvent) {
      onCancel?.call();
      resolve(GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
      _pointer = null;
      _accepted = false;
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (pointer == _pointer) {
      _wonArena = true;
      _accepted = _qualified;
    }
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer == _pointer) {
      stopTrackingPointer(pointer);
      _pointer = null;
      _accepted = false;
      onCancel?.call();
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}
  @override
  String get debugDescription => 'DOU message layout drag';
}
