import 'package:flutter/widgets.dart';

/// One page gradient and its coordinate reference for frosted foregrounds.
class FrostedPageBackground extends StatelessWidget {
  const FrostedPageBackground({
    super.key,
    required this.gradient,
    required this.child,
  });
  final Gradient gradient;
  final Widget child;

  static bool hasBackground(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_BackgroundScope>() != null;

  static Widget? layerOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_BackgroundScope>();
    if (scope == null) return null;
    return _AlignedGradient(
      gradient: scope.gradient,
      reference: scope.anchor.findRenderObject()! as RenderBox,
      direction: Directionality.of(context),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (anchor, bounds) => _BackgroundScope(
      gradient: gradient,
      anchor: anchor,
      bounds: bounds.biggest,
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: gradient),
        child: child,
      ),
    ),
  );
}

class _BackgroundScope extends InheritedWidget {
  const _BackgroundScope({
    required this.gradient,
    required this.anchor,
    required this.bounds,
    required super.child,
  });
  final Gradient gradient;
  final BuildContext anchor;
  final Size bounds;
  @override
  bool updateShouldNotify(_BackgroundScope old) =>
      gradient != old.gradient || anchor != old.anchor || bounds != old.bounds;
}

class _AlignedGradient extends LeafRenderObjectWidget {
  const _AlignedGradient({
    required this.gradient,
    required this.reference,
    required this.direction,
  });
  final Gradient gradient;
  final RenderBox reference;
  final TextDirection direction;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderAlignedGradient(gradient, reference, direction);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderAlignedGradient object,
  ) {
    object
      ..gradient = gradient
      ..reference = reference
      ..direction = direction
      ..markNeedsPaint();
  }
}

class _RenderAlignedGradient extends RenderBox {
  _RenderAlignedGradient(this.gradient, this.reference, this.direction);
  Gradient gradient;
  RenderBox reference;
  TextDirection direction;
  @override
  bool get sizedByParent => true;
  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;
  @override
  void paint(PaintingContext context, Offset offset) {
    // Paint the page's original shader in page coordinates, clipped to this
    // panel. Sampling each panel as its own gradient would reintroduce seams.
    final canvas = context.canvas;
    final page = Offset.zero & reference.size;
    canvas
      ..save()
      ..translate(offset.dx, offset.dy)
      ..clipRect(Offset.zero & size, doAntiAlias: false)
      ..transform(reference.getTransformTo(this).storage)
      ..drawRect(
        page,
        Paint()..shader = gradient.createShader(page, textDirection: direction),
      )
      ..restore();
  }
}
