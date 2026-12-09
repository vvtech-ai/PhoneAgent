import 'package:flutter/material.dart';

import '../../../../core/design/dou/dou_available_region.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';

/// A single stateful content tree is laid into one real unobstructed pane.
/// Controls can stay in the system rail across a division without copying facts.
class DouSpecialFrame extends StatefulWidget {
  const DouSpecialFrame({
    super.key,
    required this.content,
    required this.controls,
    this.bottomControls = false,
    this.controlsOwnScroll = false,
    this.railBackFallback,
    this.railBottomInset = 0,
  });
  final Widget content, controls;
  final Widget? railBackFallback;
  final bool bottomControls;
  final bool controlsOwnScroll;
  final double railBottomInset;
  @override
  State<DouSpecialFrame> createState() => _FrameState();
}

class _FrameState extends State<DouSpecialFrame> {
  Offset _origin = Offset.zero;
  final _controlsBox = GlobalKey();
  final _topActions = GlobalKey();
  double? _groupHeight;
  bool _scheduled = false;
  Animation<double>? _coverAnimation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animation = ModalRoute.of(context)?.secondaryAnimation;
    if (animation == _coverAnimation) return;
    _coverAnimation?.removeStatusListener(_onCoverStatus);
    _coverAnimation = animation;
    _coverAnimation?.addStatusListener(_onCoverStatus);
  }

  void _onCoverStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed) _measureOrigin();
  }

  @override
  void dispose() {
    _coverAnimation?.removeStatusListener(_onCoverStatus);
    super.dispose();
  }

  void _measureOrigin() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final box = context.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        final next = box.localToGlobal(Offset.zero);
        final controls = _controlsBox.currentContext?.findRenderObject();
        final group = _topActions.currentContext?.findRenderObject();
        final height =
            controls is RenderBox &&
                controls.hasSize &&
                group is RenderBox &&
                group.hasSize
            ? group
                  .localToGlobal(
                    Offset(0, group.size.height),
                    ancestor: controls,
                  )
                  .dy
            : null;
        if (next != _origin || height != _groupHeight) {
          setState(() {
            _origin = next;
            _groupHeight = height;
          });
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _measureOrigin();
    final metrics = DouLayoutScope.metricsOf(context);
    return CustomMultiChildLayout(
      delegate: _Panels(
        data: DouLayoutScope.dataOf(context),
        metrics: metrics,
        origin: _origin,
        viewSize:
            View.of(context).physicalSize / View.of(context).devicePixelRatio,
        groupHeight: _groupHeight,
        bottomControls: widget.bottomControls,
        railBottomInset: widget.railBottomInset,
        railWidth: metrics.railWidth(MediaQuery.textScalerOf(context)),
      ),
      children: [
        LayoutId(
          id: _Slot.content,
          child: LayoutBuilder(
            builder: (context, bounds) => DouAvailableSizeScope(
              size: bounds.biggest,
              child: widget.content,
            ),
          ),
        ),
        if (widget.railBackFallback case final fallback?)
          LayoutId(
            id: _Slot.railBackFallback,
            child: LayoutBuilder(
              builder: (_, bounds) => bounds.maxHeight == 0
                  ? const SizedBox.shrink()
                  : Center(child: fallback),
            ),
          ),
        LayoutId(
          id: _Slot.controls,
          child: Offstage(
            key: _controlsBox,
            offstage: !metrics.sideRail && !widget.bottomControls,
            child: widget.controlsOwnScroll
                ? widget.controls
                : SingleChildScrollView(primary: false, child: widget.controls),
          ),
        ),
      ],
    );
  }
}

/// Marks the actual upper controls so the frame can keep them at their natural
/// position whenever the entire group fits above the reported obstruction.
class DouRailTopActions extends StatelessWidget {
  const DouRailTopActions({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final frame = context.findAncestorStateOfType<_FrameState>();
    return KeyedSubtree(key: frame?._topActions, child: child);
  }
}

enum _Slot { content, controls, railBackFallback }

class _Panels extends MultiChildLayoutDelegate {
  _Panels({
    required this.data,
    required this.metrics,
    required this.origin,
    required this.viewSize,
    required this.groupHeight,
    required this.railBottomInset,
    required this.bottomControls,
    required this.railWidth,
  });
  final DouLayoutData data;
  final DouLayoutMetrics metrics;
  final Offset origin;
  final double? groupHeight;
  final bool bottomControls;
  final Size viewSize;
  final double railWidth, railBottomInset;
  @override
  void performLayout(Size size) {
    final side = metrics.sideRail;
    final leading = data.barEdge == DouBarEdge.leading;
    final rail = side ? railWidth.clamp(0.0, size.width) : 0.0;
    final divisions = data.enabled
        ? data.regions
              .where((r) => r.kind == DouRegionKind.division)
              .map((r) => r.rect.shift(-origin))
              .toList()
        : <Rect>[];
    var body = Rect.fromLTRB(
      leading ? rail : 0,
      0,
      size.width - (leading ? 0 : rail),
      size.height,
    );
    body = douAvailableRegion(body, divisions);
    final occlusions = data.regions
        .where((region) => region.kind == DouRegionKind.occlusion)
        .map((region) => region.rect.shift(-origin));
    var needsFallback = false;
    if (side) {
      final railArea = Rect.fromLTWH(
        leading ? 0 : size.width - rail,
        0,
        rail,
        size.height - railBottomInset.clamp(0.0, size.height),
      );
      final controls = douRailControlRegion(
        rail: railArea,
        origin: origin,
        statusBarBottom: douRailStatusBarBottom(
          data,
          viewSize,
          railArea.shift(origin),
          naturalTop: origin.dy,
          groupHeight: groupHeight,
        ),
        topGroupHeight: groupHeight,
        divisions: divisions,
        occlusions: occlusions,
      );
      needsFallback = controls.height < 48 || controls.width < 48;
      layoutChild(_Slot.controls, BoxConstraints.tight(controls.size));
      positionChild(_Slot.controls, controls.topLeft);
    } else if (bottomControls) {
      final actions = layoutChild(
        _Slot.controls,
        BoxConstraints(
          minWidth: body.width,
          maxWidth: body.width,
          maxHeight: body.height * .45,
        ),
      );
      positionChild(
        _Slot.controls,
        Offset(body.left, body.bottom - actions.height),
      );
      body = Rect.fromLTRB(
        body.left,
        body.top,
        body.right,
        (body.bottom - actions.height - 8).clamp(body.top, body.bottom),
      );
    } else {
      layoutChild(_Slot.controls, BoxConstraints.loose(size));
      positionChild(_Slot.controls, Offset.zero);
    }
    if (hasChild(_Slot.railBackFallback)) {
      final available = needsFallback
          ? douAvailableRegion(body, occlusions)
          : body;
      final height =
          needsFallback && available.width >= 48 && available.height >= 48
          ? 48.0
          : 0.0;
      layoutChild(
        _Slot.railBackFallback,
        BoxConstraints.tight(Size(height, height)),
      );
      positionChild(
        _Slot.railBackFallback,
        Offset(
          leading ? available.left : available.right - height,
          available.top,
        ),
      );
      if (height > 0) {
        body = Rect.fromLTRB(
          available.left,
          available.top + height,
          available.right,
          available.bottom,
        );
      }
    }
    layoutChild(_Slot.content, BoxConstraints.tight(body.size));
    positionChild(_Slot.content, body.topLeft);
  }

  @override
  bool shouldRelayout(_Panels old) =>
      data != old.data ||
      metrics != old.metrics ||
      origin != old.origin ||
      viewSize != old.viewSize ||
      groupHeight != old.groupHeight ||
      railBottomInset != old.railBottomInset ||
      bottomControls != old.bottomControls ||
      railWidth != old.railWidth;
}
