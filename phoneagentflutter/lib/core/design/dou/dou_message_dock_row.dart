import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Fixed slots keep the complete card mounted; layout offsets drive paint,
/// semantics and hit tests together. Empty targets have exactly the card's row.
class DouMessageDockRow extends MultiChildRenderObjectWidget {
  DouMessageDockRow({
    super.key,
    required this.width,
    required this.fraction,
    required this.bottomGap,
    required Widget body,
    required Widget left,
    required Widget right,
  }) : super(children: [body, left, right]);
  final double? width;
  final double fraction, bottomGap;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _DockRow(width, fraction, bottomGap);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _DockRow).update(width, fraction, bottomGap);
}

class _DockData extends ContainerBoxParentData<RenderBox> {}

class _DockRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _DockData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _DockData> {
  _DockRow(this.width, this.fraction, this.bottomGap);
  double? width;
  double fraction, bottomGap;
  void update(double? nextWidth, double nextFraction, double nextGap) {
    if (width == nextWidth &&
        fraction == nextFraction &&
        bottomGap == nextGap) {
      return;
    }
    width = nextWidth;
    fraction = nextFraction;
    bottomGap = nextGap;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _DockData) child.parentData = _DockData();
  }

  @override
  void performLayout() {
    final body = firstChild!;
    final left = childAfter(body)!;
    final right = childAfter(left)!;
    final available = constraints.maxWidth;
    final bodyWidth = width?.clamp(0.0, available) ?? available;
    body.layout(
      BoxConstraints(
        minWidth: width == null ? bodyWidth : 0,
        maxWidth: bodyWidth,
        maxHeight: constraints.maxHeight,
      ),
      parentUsesSize: true,
    );
    size = constraints.constrain(Size(available, body.size.height));
    final actualWidth = body.size.width;
    final x = (size.width - actualWidth) * fraction;
    (body.parentData! as _DockData).offset = Offset(x, 0);
    final blankHeight = (size.height - bottomGap).clamp(0.0, size.height);
    left.layout(BoxConstraints.tight(Size(x, blankHeight)));
    right.layout(
      BoxConstraints.tight(
        Size(
          (size.width - x - actualWidth).clamp(0.0, size.width),
          blankHeight,
        ),
      ),
    );
    (left.parentData! as _DockData).offset = Offset.zero;
    (right.parentData! as _DockData).offset = Offset(x + actualWidth, 0);
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
