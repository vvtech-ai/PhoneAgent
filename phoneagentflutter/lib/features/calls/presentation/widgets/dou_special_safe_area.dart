import 'package:flutter/material.dart';

import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../../core/design/dou/dou_available_region.dart';

/// Special call/input pages own their rail, so the system side inset belongs to
/// that rail. Top, bottom and the opposite edge remain normal SafeArea space.
class DouSpecialSafeArea extends StatelessWidget {
  const DouSpecialSafeArea({
    super.key,
    required this.child,
    this.extendBodyToBottom = false,
  });
  final bool extendBodyToBottom;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final metrics = DouLayoutScope.metricsOf(context);
    final data = DouLayoutScope.dataOf(context);
    final leading = data.barEdge == DouBarEdge.leading;
    final releaseLeft = metrics.sideRail && leading;
    final releaseRight = metrics.sideRail && !leading;
    return SafeArea(
      minimum: data.enabled
          ? EdgeInsets.only(top: douWindowTopClearance(data.systemInsets.top))
          : EdgeInsets.zero,
      bottom: !extendBodyToBottom,
      left: !releaseLeft,
      right: !releaseRight,
      child: Builder(
        builder: (innerContext) => MediaQuery.removePadding(
          context: innerContext,
          removeLeft: releaseLeft,
          removeRight: releaseRight,
          child: child,
        ),
      ),
    );
  }
}
