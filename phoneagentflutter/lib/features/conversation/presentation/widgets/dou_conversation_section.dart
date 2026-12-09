import 'package:flutter/material.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';

/// Very short keyboard windows keep the existing header/input accessible by
/// scrolling their own presentation region, without replacing input owners.
class DouConversationSection extends StatelessWidget {
  const DouConversationSection({
    super.key,
    required this.maxHeight,
    required this.child,
    this.reverse = false,
  });
  final double maxHeight;
  final Widget child;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    if (!DouLayoutScope.dataOf(context).enabled) return child;
    final pane = context
        .dependOnInheritedWidgetOfExactType<DouAvailableSizeScope>()
        ?.size;
    final limit = pane == null
        ? maxHeight
        : maxHeight.clamp(0.0, pane.height * (reverse ? .65 : .3));
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: limit),
      child: SingleChildScrollView(
        primary: false,
        reverse: reverse,
        child: child,
      ),
    );
  }
}
