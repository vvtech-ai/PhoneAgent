import 'package:flutter/material.dart';

import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../../core/design/dou/dou_page_layout.dart';
import '../../../../core/design/native_navigation_backdrop.dart';
import 'floating_navigation.dart';

/// The DOU host owns the native side reservation and its rail together.
class ShellPageSafeArea extends StatelessWidget {
  const ShellPageSafeArea({
    super.key,
    required this.child,
    this.extendToBottom = true,
  });
  final Widget child;
  final bool extendToBottom;

  @override
  Widget build(BuildContext context) {
    final side = DouLayoutScope.metricsOf(context).sideRail;
    final leading =
        DouLayoutScope.dataOf(context).barEdge == DouBarEdge.leading;
    return SafeArea(
      left: !side || !leading,
      right: !side || leading,
      bottom: !extendToBottom,
      child: child,
    );
  }
}

/// Owns only page/navigation geometry; ShellRoute retains every action owner.
class ShellPageLayout extends StatelessWidget {
  const ShellPageLayout({super.key, required this.page, this.navigation});

  final Widget page;
  final Widget? navigation;

  @override
  Widget build(BuildContext context) {
    final metrics = DouLayoutScope.metricsOf(context);
    if (metrics.enabled) {
      return DouPageLayout(navigation: navigation, child: page);
    }
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: [
        Positioned.fill(
          child: NativeNavigationBackdrop(
            visible: navigation != null,
            contentInset:
                FloatingNavigation.contentInset(context) + bottomInset,
            child: page,
          ),
        ),
        if (navigation != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomInset,
            child: navigation!,
          ),
      ],
    );
  }
}
