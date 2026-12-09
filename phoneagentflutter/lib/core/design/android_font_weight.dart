import 'package:flutter/widgets.dart';

/// Exposes the verified Android system-font profile to scoped UI styles.
class AndroidFontWeight extends InheritedWidget {
  const AndroidFontWeight({
    required this.verifiedMiSans,
    required super.child,
    super.key,
  });

  final bool verifiedMiSans;

  static TextStyle apply(BuildContext context, TextStyle style) {
    if (context
            .dependOnInheritedWidgetOfExactType<AndroidFontWeight>()
            ?.verifiedMiSans !=
        true) {
      return style;
    }
    final effective = DefaultTextStyle.of(context).style.merge(style);
    if (effective.fontVariations != null || MediaQuery.boldTextOf(context)) {
      return style;
    }
    final axis = switch (effective.fontWeight) {
      FontWeight.w400 => 330.0,
      FontWeight.w500 => 380.0,
      FontWeight.w600 => 450.0,
      FontWeight.w700 => 520.0,
      FontWeight.w800 => 630.0,
      _ => null,
    };
    return axis == null
        ? style
        : style.copyWith(fontVariations: [FontVariation.weight(axis)]);
  }

  @override
  bool updateShouldNotify(AndroidFontWeight oldWidget) =>
      verifiedMiSans != oldWidget.verifiedMiSans;
}
