import 'package:flutter/widgets.dart';

/// Lets rows scroll to the bottom edge while the final row clears system UI.
class SafeBottomListView extends StatelessWidget {
  const SafeBottomListView({
    super.key,
    this.padding = EdgeInsets.zero,
    this.keyboardDismissBehavior,
    required this.children,
  });

  final EdgeInsets padding;
  final ScrollViewKeyboardDismissBehavior? keyboardDismissBehavior;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    keyboardDismissBehavior: keyboardDismissBehavior,
    padding: padding.copyWith(
      bottom: padding.bottom + MediaQuery.paddingOf(context).bottom,
    ),
    children: children,
  );
}
