import 'package:flutter/material.dart';

import 'native_action_style.dart' show NativeActionStyle;
import 'native_dialog_body.dart';
import 'native_gradient_action.dart';

/// Shared non-sheet surface. Business owners retain route and request state.
enum NativeDialogKind { explanation, confirmation }

class NativeBusinessDialog extends StatelessWidget {
  const NativeBusinessDialog({
    super.key,
    required this.title,
    this.titleStyle,
    required this.confirmLabel,
    required this.onConfirm,
    this.message = '',
    this.content,
    this.error = '',
    this.dismissLabel = '取消',
    this.onDismiss,
    this.onClose,
    this.showDismiss = true,
    this.kind = NativeDialogKind.explanation,
    this.danger = false,
    this.allowBack = true,
    this.confirmKey,
    this.dismissKey,
    this.surfaceKey,
    this.actions,
    this.stackActionsOnWrap = false,
    this.optionList = false,
    this.dismissBackgroundColor,
    this.dismissForegroundColor,
    this.confirmBackgroundColor,
    this.confirmForegroundColor,
  });

  final String title, message, error, confirmLabel, dismissLabel;
  final TextStyle? titleStyle;
  final Widget? content;
  final VoidCallback? onConfirm, onDismiss, onClose;
  final NativeDialogKind kind;
  final bool danger, allowBack, showDismiss;
  final bool optionList, stackActionsOnWrap;
  final Key? confirmKey, dismissKey, surfaceKey;
  final Widget? actions;
  final Color? dismissBackgroundColor, dismissForegroundColor;
  final Color? confirmBackgroundColor, confirmForegroundColor;

  VoidCallback? _current(BuildContext context, VoidCallback? action) =>
      action == null
      ? null
      : () {
          if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
            action();
          }
        };

  Widget _buildHeader(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: Text(
        title,
        textAlign: optionList ? TextAlign.start : TextAlign.center,
        style: TextStyle(
          fontSize: optionList ? 19 : 21,
          fontWeight: FontWeight.w800,
          height: optionList ? 1.5 : null,
          color: optionList ? const Color(0xFF202936) : const Color(0xFF111111),
        ).merge(titleStyle),
      ),
    );
    if (onClose == null) return heading;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!optionList) const SizedBox(width: 44),
        Expanded(
          child: optionList
              ? Padding(padding: const EdgeInsets.only(top: 7), child: heading)
              : ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Center(child: heading),
                ),
        ),
        if (optionList) const SizedBox(width: 8),
        SizedBox.square(
          dimension: 44,
          child: IconButton(
            tooltip: '关闭',
            icon: const Icon(Icons.close, size: 22),
            onPressed: _current(context, onClose),
          ),
        ),
      ],
    );
  }

  Widget _buildActions(BuildContext context) {
    const gap = 10.0;
    final confirm = NativeGradientAction(
      actionKey: confirmKey,
      label: confirmLabel,
      backgroundColor: confirmBackgroundColor,
      foregroundColor: confirmForegroundColor,
      tone: kind == NativeDialogKind.confirmation && danger
          ? NativeActionTone.danger
          : NativeActionTone.primary,
      onPressed: _current(context, onConfirm),
    );
    final dismiss = NativeGradientAction(
      actionKey: dismissKey,
      label: dismissLabel,
      tone: NativeActionTone.secondary,
      backgroundColor: dismissBackgroundColor,
      foregroundColor: dismissForegroundColor,
      onPressed: _current(context, onDismiss),
    );
    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showDismiss) ...[
            Expanded(child: dismiss),
            const SizedBox(width: gap),
          ],
          Expanded(child: confirm),
        ],
      ),
    );
    if (!showDismiss || !stackActionsOnWrap) return row;

    return LayoutBuilder(
      builder: (context, constraints) {
        final buttonWidth = (constraints.maxWidth - gap) / 2;
        if (_actionLabelsFit(context, buttonWidth)) return row;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            dismiss,
            const SizedBox(height: gap),
            confirm,
          ],
        );
      },
    );
  }

  bool _actionLabelsFit(BuildContext context, double buttonWidth) {
    final style = NativeActionStyle.buttonStyle(context);
    final direction = Directionality.of(context);
    final padding = style.padding!.resolve({})!.resolve(direction).horizontal;
    final density =
        TextButtonTheme.of(context).style?.visualDensity ??
        Theme.of(context).visualDensity;
    final extraPadding = density.baseSizeAdjustment.dx.clamp(
      0.0,
      double.infinity,
    );
    final labelWidth = buttonWidth - padding - 2 * extraPadding;
    if (labelWidth <= 0) return false;

    var textStyle = style.textStyle!.resolve({})!;
    if (MediaQuery.boldTextOf(context)) {
      textStyle = textStyle.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final painter = TextPainter(
      textDirection: direction,
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    );
    try {
      for (final label in [dismissLabel, confirmLabel]) {
        painter.text = TextSpan(text: label, style: textStyle);
        painter.layout(maxWidth: labelWidth);
        if (painter.didExceedMaxLines) return false;
      }
      return true;
    } finally {
      painter.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: allowBack,
    child: Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: optionList
          ? EdgeInsets.symmetric(
              horizontal: MediaQuery.sizeOf(context).width <= 340 ? 16 : 20,
              vertical: 56,
            )
          : const EdgeInsets.symmetric(horizontal: 34, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: optionList
            ? const BorderSide(color: Color(0xFFDCE6F3))
            : BorderSide.none,
      ),
      child: ConstrainedBox(
        key: surfaceKey,
        constraints: BoxConstraints(
          maxWidth: optionList ? 340 : 420,
          maxHeight: optionList ? double.infinity : 560,
        ),
        child: SingleChildScrollView(
          padding: optionList
              ? EdgeInsets.all(
                  MediaQuery.sizeOf(context).width <= 340 ? 16 : 20,
                )
              : const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context),
              if (message.isNotEmpty) ...[
                const SizedBox(height: 8),
                NativeDialogBody(
                  message,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 18 / 13,
                    color: Color(0xFF6E6E73),
                  ),
                ),
              ],
              if (content != null) ...[
                const SizedBox(height: 8),
                DefaultTextStyle.merge(
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 18 / 13,
                    color: Color(0xFF6E6E73),
                  ),
                  child: content!,
                ),
              ],
              if (error.isNotEmpty) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    key: const Key('business-dialog-error'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      color: Color(0xFFE14D46),
                    ),
                  ),
                ),
              ],
              SizedBox(height: optionList ? 22 : 18),
              actions ?? _buildActions(context),
            ],
          ),
        ),
      ),
    ),
  );
}
