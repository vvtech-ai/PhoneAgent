import 'package:flutter/material.dart';

/// Preserves reader metadata while the app suppresses visual tooltips.
class NativeTooltipSemantics extends StatelessWidget {
  const NativeTooltipSemantics({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (TooltipVisibility.of(context)) return child;
    final theme = TooltipTheme.of(context);
    String? message;
    var excluded = theme.excludeFromSemantics ?? false;
    if (child case IconButton(:final tooltip)) {
      message = tooltip;
    } else if (child case PopupMenuButton(:final tooltip)) {
      message = tooltip ?? MaterialLocalizations.of(context).showMenuTooltip;
    } else if (child case Tooltip(
      :final message,
      :final richMessage,
      :final excludeFromSemantics,
    )) {
      excluded = excludeFromSemantics ?? excluded;
      final text = message ?? richMessage?.toPlainText();
      return excluded || text == null || text.isEmpty
          ? child
          : Semantics(tooltip: text, child: child);
    }
    // Icon/menu buttons create their own semantics boundary. Keep the metadata
    // on that one actionable node, as the old internal Tooltip did.
    return excluded || message == null || message.isEmpty
        ? child
        : MergeSemantics(
            child: Semantics(tooltip: message, child: child),
          );
  }
}
