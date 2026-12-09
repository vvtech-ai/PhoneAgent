import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'dou_layout_scope.dart';

/// DOU-only material for navigation and related controls. Business actions and
/// individual semantics remain on the original children, not this decoration.
class DouActionSurface extends StatelessWidget {
  const DouActionSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(36)),
    this.padding = EdgeInsets.zero,
    this.dark = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final data = DouLayoutScope.dataOf(context);
    final contrast = MediaQuery.highContrastOf(context);
    final solid = data.reduceTransparency || contrast;
    final radius = data.enabled ? borderRadius : BorderRadius.zero;
    final color = dark
        ? (solid ? const Color(0xFF3B3D43) : const Color(0xB843454B))
        : (solid ? const Color(0xFFEEF1F6) : const Color(0xC2F1F4F9));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: data.enabled && !solid
            ? [
                BoxShadow(
                  color: dark
                      ? const Color(0x33000000)
                      : const Color(0x1219243B),
                  blurRadius: 18,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        clipBehavior: data.enabled ? Clip.antiAlias : Clip.none,
        child: BackdropFilter(
          enabled: data.enabled && !solid,
          filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: data.enabled ? color : null,
              borderRadius: radius,
              border: data.enabled
                  ? Border.all(
                      color: dark
                          ? const Color(0x2EFFFFFF)
                          : const Color(0xD9FFFFFF),
                    )
                  : null,
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// One visual capsule, with independent original controls and reading order.
class DouActionGroup extends StatelessWidget {
  const DouActionGroup({
    super.key,
    required this.children,
    this.axis = Axis.vertical,
    this.dark = false,
    this.gap = 4,
  });

  final List<Widget> children;
  final Axis axis;
  final bool dark;
  final double gap;

  @override
  Widget build(BuildContext context) => DouActionSurface(
    dark: dark,
    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
    child: Flex(
      direction: axis,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: axis == Axis.vertical
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.center,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0)
            SizedBox(
              height: axis == Axis.vertical ? gap : null,
              width: axis == Axis.horizontal ? gap : null,
            ),
          children[i],
        ],
      ],
    ),
  );
}

class DouRailBackButton extends StatelessWidget {
  const DouRailBackButton({
    super.key,
    required this.onPressed,
    this.label = '返回',
    this.icon = Icons.arrow_back_ios_new,
    this.foregroundColor,
    this.buttonKey,
  });

  final VoidCallback? onPressed;
  final String label;
  final IconData icon;
  final Color? foregroundColor;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) => Center(
    child: DouActionSurface(
      borderRadius: BorderRadius.circular(100),
      child: IconButton(
        key: buttonKey,
        tooltip: label,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: Icon(
          icon,
          size: 19,
          color: foregroundColor ?? const Color(0xFF111111),
        ),
      ),
    ),
  );
}
