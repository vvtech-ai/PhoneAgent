import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter_test/flutter_test.dart';

/// Locate an existing action by its retained tooltip metadata, including when
/// visual tooltips are disabled. Flutter 3.47's byTooltip instead finds RawTooltip.
/// Prefer an explicit semantics label or stable action key whenever available.
Finder findRetainedTooltip(Pattern message, {bool skipOffstage = true}) =>
    find.byWidgetPredicate((widget) {
      if (widget is! Tooltip) return false;
      final label = widget.message ?? widget.richMessage?.toPlainText() ?? '';
      return message is RegExp ? message.hasMatch(label) : label == message;
    }, skipOffstage: skipOffstage);
