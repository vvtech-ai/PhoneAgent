import 'package:flutter/widgets.dart';

enum DouMessageSide { left, right }

/// Page-lifetime presentation only. No persistence, task facts, or text keys.
class DouMessageDockController extends ChangeNotifier {
  final Map<Object, DouMessageSide> _sides = {};
  Object? _owner;
  int _generation = 0;
  int get generation => _generation;
  DouMessageSide sideOf(Object identity, DouMessageSide fallback) =>
      _sides[identity] ?? fallback;
  void move(Object identity, DouMessageSide side) {
    if (_sides[identity] == side) return;
    _sides[identity] = side;
    notifyListeners();
  }

  void resetOwner(Object? owner) {
    if (_owner == owner) return;
    _owner = owner;
    _generation++;
    _sides.clear();
    notifyListeners();
  }
}

class DouMessageDockScope extends InheritedNotifier<DouMessageDockController> {
  const DouMessageDockScope({
    super.key,
    required DouMessageDockController controller,
    required super.child,
  }) : super(notifier: controller);
  static DouMessageDockController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DouMessageDockScope>()
      ?.notifier;
}
