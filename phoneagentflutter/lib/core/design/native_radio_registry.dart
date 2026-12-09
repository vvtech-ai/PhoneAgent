import 'package:flutter/widgets.dart';

/// Keeps the existing per-control radio focus and callbacks during SDK upgrades.
/// Unlike a new RadioGroup, this adds no focus group or semantics container.
class NativeRadioRegistry<T> extends RadioGroupRegistry<T> {
  NativeRadioRegistry({required this.groupValue, required this.onChanged});

  @override
  final T? groupValue;

  @override
  final ValueChanged<T?> onChanged;

  @override
  void registerClient(RadioClient<T> radio) {}

  @override
  void unregisterClient(RadioClient<T> radio) {}
}
