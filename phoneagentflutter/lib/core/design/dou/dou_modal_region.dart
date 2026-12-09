import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dou_available_region.dart';
import 'dou_layout_scope.dart';

/// Geometry outside the original modal surface. Consumed horizontal system
/// insets must not be applied again inside a centred sheet's Material.
class DouModalRegion extends StatefulWidget {
  const DouModalRegion({
    super.key,
    required this.builder,
    this.coverOuterDisplayRail = false,
  });
  final WidgetBuilder builder;

  /// Lets the sheet and its contents use the full outer display pane.
  final bool coverOuterDisplayRail;
  @override
  State<DouModalRegion> createState() => _ModalRegionState();
}

class _ModalRegionState extends State<DouModalRegion> {
  Offset _origin = Offset.zero;
  bool _scheduled = false;
  void _measure() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final box = context.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        final origin = box.localToGlobal(Offset.zero);
        if (origin != _origin) setState(() => _origin = origin);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = DouLayoutScope.dataOf(context);
    if (!data.enabled) return Builder(builder: widget.builder);
    _measure();
    final media = MediaQuery.of(context);
    final metrics = DouLayoutScope.metricsOf(context);
    final coversRail = widget.coverOuterDisplayRail && data.outerDisplay;
    final rail = metrics.sideRail ? metrics.railWidth(media.textScaler) : 0.0;
    final leading = data.barEdge == DouBarEdge.leading;
    return LayoutBuilder(
      builder: (context, bounds) {
        final left = coversRail
            ? 0.0
            : math.max(media.padding.left, leading ? rail : 0.0);
        final right = coversRail
            ? 0.0
            : math.max(media.padding.right, leading ? 0.0 : rail);
        final start = left.clamp(0.0, bounds.maxWidth);
        final end = (bounds.maxWidth - right).clamp(start, bounds.maxWidth);
        final topClearance = math.max(
          media.padding.top,
          douWindowTopClearance(data.systemInsets.top) - _origin.dy,
        );
        var rect = Rect.fromLTRB(
          start,
          topClearance.clamp(0.0, bounds.maxHeight),
          end,
          bounds.maxHeight,
        );
        rect = douAvailableRegion(
          rect,
          data.regions.map((r) => r.rect.shift(-_origin)),
        );
        final localMedia =
            douPaneMediaQuery(
                  media,
                  original: Offset.zero & bounds.biggest,
                  pane: rect,
                )
                .removePadding(
                  removeLeft: true,
                  removeRight: true,
                  removeTop: true,
                )
                .copyWith(size: rect.size, displayFeatures: const []);
        return Stack(
          children: [
            Positioned.fromRect(
              rect: rect,
              child: MediaQuery(
                data: localMedia,
                child: Builder(builder: widget.builder),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The standard Flutter route, with DOU's available region outside its surface.
/// Shape, barrier, drag, result, theme capture and controller ownership are kept.
Future<T?> showDouModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  String? barrierLabel,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  Color? barrierColor,
  bool isScrollControlled = false,
  double scrollControlDisabledMaxHeightRatio = 9 / 16,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  bool coverOuterDisplayRail = false,
  RouteSettings? routeSettings,
  AnimationController? transitionAnimationController,
  Offset? anchorPoint,
  AnimationStyle? sheetAnimationStyle,
  bool? requestFocus,
}) {
  if (!DouLayoutScope.dataOf(context).enabled) {
    return showModalBottomSheet<T>(
      context: context,
      builder: builder,
      backgroundColor: backgroundColor,
      barrierLabel: barrierLabel,
      elevation: elevation,
      shape: shape,
      clipBehavior: clipBehavior,
      constraints: constraints,
      barrierColor: barrierColor,
      isScrollControlled: isScrollControlled,
      scrollControlDisabledMaxHeightRatio: scrollControlDisabledMaxHeightRatio,
      useRootNavigator: useRootNavigator,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      showDragHandle: showDragHandle,
      useSafeArea: useSafeArea,
      routeSettings: routeSettings,
      transitionAnimationController: transitionAnimationController,
      anchorPoint: anchorPoint,
      sheetAnimationStyle: sheetAnimationStyle,
      requestFocus: requestFocus,
    );
  }
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final localizations = MaterialLocalizations.of(context);
  return navigator.push(
    _DouBottomSheetRoute<T>(
      builder: builder,
      coverOuterDisplayRail: coverOuterDisplayRail,
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      isScrollControlled: isScrollControlled,
      scrollControlDisabledMaxHeightRatio: scrollControlDisabledMaxHeightRatio,
      barrierLabel: barrierLabel ?? localizations.scrimLabel,
      barrierOnTapHint: localizations.scrimOnTapHint(
        localizations.bottomSheetLabel,
      ),
      backgroundColor: backgroundColor,
      elevation: elevation,
      shape: shape,
      clipBehavior: clipBehavior,
      constraints:
          constraints ??
          Theme.of(context).bottomSheetTheme.constraints ??
          const BoxConstraints(maxWidth: 640),
      isDismissible: isDismissible,
      modalBarrierColor:
          barrierColor ?? Theme.of(context).bottomSheetTheme.modalBarrierColor,
      enableDrag: enableDrag,
      showDragHandle: showDragHandle,
      settings: routeSettings,
      transitionAnimationController: transitionAnimationController,
      anchorPoint: anchorPoint,
      useSafeArea: useSafeArea,
      sheetAnimationStyle: sheetAnimationStyle,
      requestFocus: requestFocus,
    ),
  );
}

class _DouBottomSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _DouBottomSheetRoute({
    required super.builder,
    required super.isScrollControlled,
    required this.coverOuterDisplayRail,
    super.capturedThemes,
    super.scrollControlDisabledMaxHeightRatio,
    super.barrierLabel,
    super.barrierOnTapHint,
    super.backgroundColor,
    super.elevation,
    super.shape,
    super.clipBehavior,
    super.constraints,
    super.isDismissible,
    super.modalBarrierColor,
    super.enableDrag,
    super.showDragHandle,
    super.settings,
    super.transitionAnimationController,
    super.anchorPoint,
    super.useSafeArea,
    super.sheetAnimationStyle,
    super.requestFocus,
  });

  final bool coverOuterDisplayRail;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => DouModalRegion(
    coverOuterDisplayRail: coverOuterDisplayRail,
    builder: (context) =>
        super.buildPage(context, animation, secondaryAnimation),
  );
}

Future<T?> showDouGeneralDialog<T>({
  required BuildContext context,
  required RoutePageBuilder pageBuilder,
  bool barrierDismissible = false,
  String? barrierLabel,
  Color barrierColor = const Color(0x80000000),
  Duration transitionDuration = const Duration(milliseconds: 200),
  RouteTransitionsBuilder? transitionBuilder,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  bool? requestFocus,
}) => showGeneralDialog<T>(
  context: context,
  pageBuilder: (context, animation, secondary) => DouModalRegion(
    builder: (context) => pageBuilder(context, animation, secondary),
  ),
  barrierDismissible: barrierDismissible,
  barrierLabel: barrierLabel,
  barrierColor: barrierColor,
  transitionDuration: transitionDuration,
  transitionBuilder: transitionBuilder,
  useRootNavigator: useRootNavigator,
  routeSettings: routeSettings,
  anchorPoint: anchorPoint,
  requestFocus: requestFocus,
);
