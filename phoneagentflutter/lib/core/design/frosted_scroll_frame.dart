import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'frosted_page_background.dart';

/// One scrolling body behind two measured, fixed foreground surfaces.
/// The builder receives the space needed to scroll first/last rows into view.
class FrostedScrollFrame extends StatefulWidget {
  const FrostedScrollFrame({
    super.key,
    required this.header,
    required this.footer,
    required this.bodyBuilder,
    this.sigma = 14,
    this.headerTint = const Color(0x66101114),
    this.footerTint = const Color(0x660B0D12),
    this.fadeExtent = 80,
    this.connectSurfaces = false,
  }) : assert(sigma >= 0 && sigma < double.infinity),
       assert(fadeExtent >= 0 && fadeExtent < double.infinity);

  final Widget header, footer;
  final Widget Function(BuildContext, EdgeInsets) bodyBuilder;
  final double sigma;

  /// Distance from the list-facing edge to an opaque, solid foreground.
  final double fadeExtent;

  /// Under a FrostedPageBackground, RGB comes from the page; alpha stays here.
  /// Standalone frames continue to use these colors as their surface tints.
  final Color headerTint, footerTint;
  final bool connectSurfaces;

  @override
  State<FrostedScrollFrame> createState() => _FrostedScrollFrameState();
}

class _FrostedScrollFrameState extends State<FrostedScrollFrame> {
  Size? _header, _footer;

  void _measure(Size size, bool header) {
    if (!mounted || size == (header ? _header : _footer)) return;
    // Keep the collapsed padding while controls cover the reading window.
    if (!header && widget.connectSurfaces && _footer != null) return;
    setState(() {
      if (header) {
        _header = size;
      } else {
        _footer = size;
      }
    });
  }

  Widget _surface(Widget child, Color tint, {required bool top}) =>
      widget.connectSurfaces
      ? child
      : Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: FrostedScrollSurface(
                tint: tint,
                fadeExtent: widget.fadeExtent,
                sigma: widget.sigma,
                top: top,
              ),
            ),
            child,
          ],
        );

  // Connected surfaces share one blur sample and one continuous gradient.
  // Two adjacent backdrop clips can produce a pixel seam at fractional edges,
  // and the later blur can sample the already tinted earlier surface.
  Widget _connectedBackground() => IgnorePointer(
    child: ClipRect(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final height = bounds.maxHeight;
          if (height <= 0) return const SizedBox.shrink();
          final join = ((_header?.height ?? 0) / height).clamp(0.0, 1.0);
          final upperFade = (widget.fadeExtent / height).clamp(0.0, join);
          final lowerFade = (widget.fadeExtent / height).clamp(0.0, 1 - join);
          final upper = widget.headerTint.withValues(alpha: 1);
          final edge = widget.headerTint;
          final lower = widget.footerTint.withValues(alpha: 1);
          return BackdropFilter(
            filter: ui.ImageFilter.blur(
              sigmaX: widget.sigma,
              sigmaY: widget.sigma,
            ),
            child: _frostedTint(
              context,
              LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  upper,
                  upper,
                  Color.lerp(upper, edge, .15625)!,
                  Color.lerp(upper, edge, .5)!,
                  Color.lerp(upper, edge, .84375)!,
                  edge,
                  Color.lerp(edge, lower, .15625)!,
                  Color.lerp(edge, lower, .5)!,
                  Color.lerp(edge, lower, .84375)!,
                  lower,
                  lower,
                ],
                stops: [
                  0,
                  join - upperFade,
                  join - upperFade * .75,
                  join - upperFade * .5,
                  join - upperFade * .25,
                  join,
                  join + lowerFade * .25,
                  join + lowerFade * .5,
                  join + lowerFade * .75,
                  join + lowerFade,
                  1,
                ],
              ),
            ),
          );
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // Mount the body once both foreground heights are known, so its initial
      // follow-to-end observes the final padding rather than a zero-height stub.
      if (_header != null && _footer != null)
        Positioned.fill(
          key: const ValueKey('frosted-body'),
          child: ExcludeSemantics(
            excluding: widget.connectSurfaces,
            child: AbsorbPointer(
              absorbing: widget.connectSurfaces,
              child: widget.bodyBuilder(
                context,
                EdgeInsets.only(top: _header!.height, bottom: _footer!.height),
              ),
            ),
          ),
        ),
      if (widget.connectSurfaces)
        Positioned.fill(
          key: const ValueKey('frosted-connected-background'),
          child: _connectedBackground(),
        ),
      Positioned(
        key: const ValueKey('frosted-header'),
        top: 0,
        left: 0,
        right: 0,
        child: _MeasureSurface(
          onSize: (size) => _measure(size, true),
          child: _surface(widget.header, widget.headerTint, top: true),
        ),
      ),
      Positioned(
        key: const ValueKey('frosted-footer'),
        top: widget.connectSurfaces ? (_header?.height ?? 0) : null,
        bottom: 0,
        left: 0,
        right: 0,
        child: _MeasureSurface(
          onSize: (size) => _measure(size, false),
          child: _surface(widget.footer, widget.footerTint, top: false),
        ),
      ),
    ],
  );
}

/// The same fading surface used by the fixed edges of a scrolling frame.
class FrostedScrollSurface extends StatelessWidget {
  const FrostedScrollSurface({
    super.key,
    required this.tint,
    required this.fadeExtent,
    this.sigma = 14,
    this.top = false,
  });

  final Color tint;
  final double fadeExtent, sigma;
  final bool top;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ClipRect(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final extent = bounds.maxHeight > 0
              ? (fadeExtent / bounds.maxHeight).clamp(0.0, 1.0)
              : 1.0;
          final opaque = tint.withValues(alpha: 1);
          final start = tint;
          return BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: _frostedTint(
              context,
              LinearGradient(
                begin: top ? Alignment.bottomCenter : Alignment.topCenter,
                end: top ? Alignment.topCenter : Alignment.bottomCenter,
                colors: [
                  start,
                  Color.lerp(start, opaque, .15625)!,
                  Color.lerp(start, opaque, .5)!,
                  Color.lerp(start, opaque, .84375)!,
                  opaque,
                  opaque,
                ],
                stops: [0, extent * .25, extent * .5, extent * .75, extent, 1],
              ),
            ),
          );
        },
      ),
    ),
  );
}

Widget _frostedTint(BuildContext context, Gradient opacity) {
  final background = FrostedPageBackground.layerOf(context);
  if (background == null) {
    return DecoratedBox(decoration: BoxDecoration(gradient: opacity));
  }
  return ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (bounds) => opacity.createShader(bounds),
    child: background,
  );
}

class _MeasureSurface extends SingleChildRenderObjectWidget {
  const _MeasureSurface({required this.onSize, required super.child});
  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureSurface(onSize);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject object) {
    (object as _RenderMeasureSurface).onSize = onSize;
  }
}

class _RenderMeasureSurface extends RenderProxyBox {
  _RenderMeasureSurface(this.onSize);
  ValueChanged<Size> onSize;
  Size? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final measured = size;
    if (_reported == measured) return;
    _reported = measured;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached && size == measured) onSize(measured);
    });
  }
}
