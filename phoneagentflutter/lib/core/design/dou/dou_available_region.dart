import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'dou_layout_scope.dart';

/// Keeps one continuous content owner in the largest usable partition. Ordinary
/// camera occlusions are handled locally; only a division partitions the page.
Rect douAvailableRegion(Rect available, Iterable<Rect> divisions) {
  var result = available;
  for (final region in divisions) {
    if (!result.overlaps(region)) continue;
    final overlap = result.intersect(region);
    final candidates = [
      Rect.fromLTRB(result.left, result.top, overlap.left, result.bottom),
      Rect.fromLTRB(overlap.right, result.top, result.right, result.bottom),
      Rect.fromLTRB(result.left, result.top, result.right, overlap.top),
      Rect.fromLTRB(result.left, overlap.bottom, result.right, result.bottom),
    ].where((r) => r.width > 0 && r.height > 0).toList();
    if (candidates.isEmpty) return Rect.fromLTWH(result.left, result.top, 0, 0);
    candidates.sort(
      (a, b) => (b.width * b.height).compareTo(a.width * a.height),
    );
    result = candidates.first;
  }
  return result;
}

/// Expresses window edge insets in a pane that starts inside the window.
/// The media size stays that of its owner unless the caller sets a local size.
MediaQueryData douPaneMediaQuery(
  MediaQueryData media, {
  required Rect original,
  required Rect pane,
}) {
  if (pane == original) return media;

  EdgeInsets project(EdgeInsets insets) => EdgeInsets.fromLTRB(
    (insets.left - (pane.left - original.left)).clamp(0.0, insets.left),
    (insets.top - (pane.top - original.top)).clamp(0.0, insets.top),
    (insets.right - (original.right - pane.right)).clamp(0.0, insets.right),
    (insets.bottom - (original.bottom - pane.bottom)).clamp(0.0, insets.bottom),
  );
  return media.copyWith(
    padding: project(media.padding),
    viewPadding: project(media.viewPadding),
    viewInsets: project(media.viewInsets),
  );
}

/// Visual minimum for a DOU window's top corners. A larger native safe area
/// wins, and a pane already below this line does not reserve the space again.
double douWindowTopClearance(double nativeTop) => math.max(24.0, nativeTop);

/// The system can draw the status cluster in the side inset just outside
/// our touchable rail. Project its live bottom into the adjoining controls.
double douRailStatusBarBottom(
  DouLayoutData data,
  Size size,
  Rect railInWindow, {
  double naturalTop = 0,
  double? groupHeight,
}) {
  if (!data.enabled) return 0;
  final leading = data.barEdge == DouBarEdge.leading;
  final span = leading ? railInWindow.right : size.width - railInWindow.left;
  final width = span.clamp(0.0, size.width / 2);
  final strip = Rect.fromLTWH(
    leading ? 0 : size.width - width,
    0,
    width,
    size.height / 2,
  );
  final blocked = <Rect>[];
  for (final region in data.regions) {
    final rect = region.rect;
    if (region.kind == DouRegionKind.occlusion &&
        rect.center.dy < strip.bottom &&
        rect.overlaps(strip)) {
      blocked.add(rect);
    }
  }
  blocked.sort((a, b) => a.top.compareTo(b.top));
  var top = naturalTop;
  for (final rect in blocked) {
    if (groupHeight == null || top + groupHeight > rect.top) {
      top = math.max(top, rect.bottom);
    }
  }
  return top > naturalTop ? top : 0;
}

/// Buttons scroll within this unobstructed part of the rail. The floor is
/// measured from the window top, so nested safe areas are counted only once.
Rect douRailControlRegion({
  required Rect rail,
  required Offset origin,
  required double statusBarBottom,
  required Iterable<Rect> divisions,
  required Iterable<Rect> occlusions,
  double? topGroupHeight,
}) {
  var top = math.max(rail.top, statusBarBottom - origin.dy);
  final blocked = <Rect>[];
  for (final rect in occlusions.where(rail.overlaps)) {
    if (rect.center.dy < rail.center.dy || rect.top <= rail.top) {
      if (topGroupHeight == null || top + topGroupHeight > rect.top) {
        top = math.max(top, rect.bottom);
      }
    } else {
      blocked.add(Rect.fromLTRB(rail.left, rect.top, rail.right, rect.bottom));
    }
  }
  return douAvailableRegion(
    Rect.fromLTRB(
      rail.left,
      top.clamp(rail.top, rail.bottom),
      rail.right,
      rail.bottom,
    ),
    [...divisions, ...blocked],
  );
}
