import 'package:flutter/material.dart';

enum DouBarEdge { unspecified, leading, trailing }

enum DouRegionKind { occlusion, division }

@immutable
class DouReservedRegion {
  const DouReservedRegion({
    required this.id,
    required this.kind,
    required this.rect,
  });

  final String id;
  final DouRegionKind kind;

  /// Logical coordinates relative to the Flutter view, including system margins.
  final Rect rect;
}

/// Presentation facts only. Native device qualification is owned by the port.
@immutable
class DouLayoutData {
  const DouLayoutData({
    this.enabled = false,
    this.outerDisplay = false,
    this.innerDisplay = false,
    this.barEdge = DouBarEdge.unspecified,
    this.regions = const [],
    this.revision = 0,
    this.viewId = '',
    this.systemInsets = EdgeInsets.zero,
    this.reduceTransparency = false,
  });

  final bool enabled, outerDisplay, innerDisplay;
  final DouBarEdge barEdge;
  final List<DouReservedRegion> regions;
  final int revision;
  final String viewId;
  final EdgeInsets systemInsets;
  final bool reduceTransparency;
}

@immutable
class DouLayoutMetrics {
  const DouLayoutMetrics({
    required this.enabled,
    required this.sideRail,
    required this.wide,
    required this.short,
    this.sideInset = 0,
  });

  factory DouLayoutMetrics.from(DouLayoutData data, Size size) {
    final side =
        data.enabled &&
        (data.barEdge != DouBarEdge.unspecified ||
            size.width < 600 ||
            size.width > size.height);
    return DouLayoutMetrics(
      enabled: data.enabled,
      sideRail: side,
      wide: data.enabled && size.width >= 760 && size.width > size.height,
      short: data.enabled && size.height < 580,
      sideInset: data.barEdge == DouBarEdge.leading
          ? data.systemInsets.left
          : data.systemInsets.right,
    );
  }

  final bool enabled, sideRail, wide, short;
  final double sideInset;

  double railWidth(TextScaler scaler) {
    final base = (scaler.scale(11) * 4 + 28).clamp(72.0, 120.0);
    return base > sideInset ? base : sideInset;
  }
}

class DouLayoutScope extends InheritedWidget {
  const DouLayoutScope({super.key, required this.data, required super.child});

  final DouLayoutData data;

  static DouLayoutData dataOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DouLayoutScope>()?.data ??
      const DouLayoutData();

  static DouLayoutMetrics metricsOf(BuildContext context) {
    final data = dataOf(context);
    final base = DouLayoutMetrics.from(data, MediaQuery.sizeOf(context));
    final available = context
        .dependOnInheritedWidgetOfExactType<DouAvailableSizeScope>()
        ?.size;
    if (available == null) return base;
    return DouLayoutMetrics(
      enabled: base.enabled,
      sideRail: base.sideRail,
      wide:
          data.enabled &&
          available.width >= 760 &&
          available.width > available.height,
      short: data.enabled && available.height < 580,
      sideInset: base.sideInset,
    );
  }

  @override
  bool updateShouldNotify(DouLayoutScope oldWidget) => data != oldWidget.data;
}

/// Only content organization uses the pane size. Native region coordinates and
/// system/window classification continue to use the owning Flutter view.
class DouAvailableSizeScope extends InheritedWidget {
  const DouAvailableSizeScope({
    super.key,
    required this.size,
    required super.child,
  });
  final Size size;
  @override
  bool updateShouldNotify(DouAvailableSizeScope oldWidget) =>
      size != oldWidget.size;
}
