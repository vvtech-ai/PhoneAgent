import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'dou_layout_scope.dart';

/// Reserves real space before an intersecting flow item. The wrapper belongs
/// outside its gesture/semantics unit and outside any fixed-size control slot.
/// Division selection is owned by the page frame, never by individual cards.
class DouAvoidRegion extends StatefulWidget {
  const DouAvoidRegion({super.key, required this.child});
  final Widget child;
  @override
  State<DouAvoidRegion> createState() => _AvoidState();
}

class _AvoidState extends State<DouAvoidRegion> {
  final _host = GlobalKey();
  EdgeInsets _padding = EdgeInsets.zero;
  BoxConstraints? _constraints;
  List<Rect> _regions = const [];
  Object? _geometry;
  Rect? _original;
  double _anchor = 0;
  bool _scheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final data = DouLayoutScope.dataOf(context);
    final regions = data.enabled
        ? data.regions
              .where((r) => r.kind == DouRegionKind.occlusion)
              .map((r) => r.rect)
              .toList()
        : <Rect>[];
    final geometry = (
      MediaQuery.sizeOf(context),
      MediaQuery.paddingOf(context),
      MediaQuery.viewInsetsOf(context),
      data.systemInsets,
    );
    if (geometry != _geometry || !_sameRegions(regions, _regions)) {
      _geometry = geometry;
      _regions = regions;
      _reset();
    }
  }

  bool _sameRegions(List<Rect> a, List<Rect> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _reset() {
    // External geometry changes start from the unpadded host. Subsequent
    // measures remove our own anchor adjustment before recomputing the gap.
    _original = null;
    _padding = EdgeInsets.zero;
    _schedule();
  }

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || _regions.isEmpty) return;
      final box = _host.currentContext?.findRenderObject();
      if (box is! RenderPadding || !box.hasSize || box.child == null) return;
      _anchor = _verticalAnchor(box);
      _original =
          (box.localToGlobal(Offset.zero) +
              Offset(0, _padding.vertical * _anchor)) &
          box.child!.size;
      var gap = 0.0;
      final upward = _anchor > .5;
      final ordered = [..._regions]
        ..sort(
          (a, b) =>
              upward ? b.bottom.compareTo(a.bottom) : a.top.compareTo(b.top),
        );
      for (final region in ordered) {
        if (region.overlaps(_original!.shift(Offset(0, upward ? -gap : gap)))) {
          gap = upward
              ? _original!.bottom - region.top
              : region.bottom - _original!.top;
        }
      }
      final next = upward
          ? EdgeInsets.only(bottom: gap / _anchor)
          : EdgeInsets.only(top: gap / (1 - _anchor));
      if (next != _padding) setState(() => _padding = next);
    });
  }

  double _verticalAnchor(RenderBox box) {
    RenderObject branch = box;
    for (
      var parent = branch.parent;
      parent != null;
      branch = parent, parent = parent.parent
    ) {
      if (parent is RenderAbstractViewport) return 0;
      if (parent is RenderPositionedBox &&
          branch is RenderBox &&
          parent.hasSize &&
          parent.size.height > branch.size.height + .5) {
        return (parent.alignment.resolve(Directionality.of(context)).y + 1) / 2;
      }
      if (parent is RenderFlex &&
          parent.direction == Axis.vertical &&
          parent.mainAxisSize == MainAxisSize.max) {
        var precedingFlex = false;
        for (
          var child = parent.firstChild;
          child != null && child != branch;
          child = parent.childAfter(child)
        ) {
          if (((child.parentData! as FlexParentData).flex ?? 0) > 0) {
            precedingFlex = true;
          }
        }
        if (precedingFlex ||
            parent.mainAxisAlignment == MainAxisAlignment.end) {
          return 1;
        }
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      if (bounds != _constraints) {
        _constraints = bounds;
        _reset();
      }
      return Padding(
        key: _host,
        padding: _padding,
        child: NotificationListener<SizeChangedLayoutNotification>(
          onNotification: (_) {
            _schedule();
            return false;
          },
          child: SizeChangedLayoutNotifier(child: widget.child),
        ),
      );
    },
  );
}
