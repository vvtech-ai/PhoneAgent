import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dou_layout_scope.dart';
import 'dou_available_region.dart';
import 'dou_action_surface.dart';
import '../native_navigation_backdrop.dart';

/// One presentation host per route; nested ordinary backgrounds reuse it.
class DouPageLayout extends StatefulWidget {
  const DouPageLayout({
    super.key,
    required this.child,
    this.navigation,
    this.railColor,
  });
  final Widget child;
  final Widget? navigation;
  final Color? railColor;

  static bool hasHost(BuildContext context) {
    final sink = context.dependOnInheritedWidgetOfExactType<_ActionSink>();
    return sink != null && sink.route == ModalRoute.of(context);
  }

  @override
  State<DouPageLayout> createState() => _DouPageLayoutState();
}

class _DouPageLayoutState extends State<DouPageLayout> {
  final Map<Object, List<Widget>> _sources = {};
  final Set<Object> _bottomSources = {};
  Offset _origin = Offset.zero;
  final _topGroup = GlobalKey();
  double? _topGroupHeight;

  Animation<double>? _routeAnimation;
  Animation<double>? _coverAnimation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    _routeAnimation?.removeStatusListener(_routeChanged);
    _coverAnimation?.removeStatusListener(_routeChanged);
    _routeAnimation = route?.animation;
    _coverAnimation = route?.secondaryAnimation;
    _routeAnimation?.addStatusListener(_routeChanged);
    _coverAnimation?.addStatusListener(_routeChanged);
  }

  void _routeChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _updateOrigin();
    }
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_routeChanged);
    _coverAnimation?.removeStatusListener(_routeChanged);
    super.dispose();
  }

  void _updateOrigin() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final next = box.localToGlobal(Offset.zero);
      final group = _topGroup.currentContext?.findRenderObject();
      final height = group is RenderBox && group.hasSize
          ? group.size.height
          : null;
      if (next != _origin || height != _topGroupHeight) {
        setState(() {
          _origin = next;
          _topGroupHeight = height;
        });
      }
    });
  }

  void publish(Object source, List<Widget>? actions, {bool atBottom = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (actions == null || actions.isEmpty) {
        if (!_sources.containsKey(source)) return;
        setState(() {
          _sources.remove(source);
          _bottomSources.remove(source);
        });
      } else {
        setState(() {
          _sources[source] = actions;
          if (atBottom) {
            _bottomSources.add(source);
          } else {
            _bottomSources.remove(source);
          }
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final metrics = DouLayoutScope.metricsOf(context);
    if (!metrics.enabled) return widget.child;
    _updateOrigin();
    final side = metrics.sideRail;
    final leading =
        DouLayoutScope.dataOf(context).barEdge == DouBarEdge.leading;
    final scaler = MediaQuery.textScalerOf(context);
    final actions = _sources.values.expand((a) => a).toList();
    final groups = <Widget>[];
    final bottomGroups = <Widget>[];
    for (final entry in _sources.entries) {
      final source = entry.value;
      final destination = _bottomSources.contains(entry.key)
          ? bottomGroups
          : groups;
      final pending = <Widget>[];
      void flush() {
        if (pending.isEmpty) return;
        destination.add(DouActionGroup(children: List.of(pending)));
        pending.clear();
      }

      for (final action in source) {
        if (action is DouRailBackButton || action is DouActionGroup) {
          flush();
          destination.add(action);
        } else {
          pending.add(action);
        }
      }
      flush();
    }
    final hasRail = side && (widget.navigation != null || actions.isNotEmpty);
    final railWidth = hasRail ? metrics.railWidth(scaler) : 0.0;
    final font = scaler.scale(10);
    final icon = font * 1.6 > 20 ? font * 1.6 : 20.0;
    final naturalNav = icon + font * 1.2 + 41;
    final bottom = !side && widget.navigation != null
        ? (naturalNav > 74 ? naturalNav : 74.0) + 36
        : 0.0;
    return LayoutBuilder(
      builder: (context, bounds) {
        final data = DouLayoutScope.dataOf(context);
        final divisions = data.regions
            .where((r) => r.kind == DouRegionKind.division)
            .map((r) => r.rect.shift(-_origin));
        final media = MediaQuery.of(context);
        final contentArea = Rect.fromLTRB(
          leading ? railWidth : 0,
          0,
          bounds.maxWidth - (leading ? 0 : railWidth),
          bounds.maxHeight,
        );
        final contentTopClearance = math.max(
          media.padding.top,
          douWindowTopClearance(data.systemInsets.top) - _origin.dy,
        );
        final pane = douAvailableRegion(contentArea, divisions);
        final content = Rect.fromLTRB(
          pane.left,
          contentTopClearance.clamp(pane.top, pane.bottom),
          pane.right,
          pane.bottom,
        );
        final railArea = Rect.fromLTWH(
          leading ? 0 : bounds.maxWidth - railWidth,
          0,
          railWidth,
          bounds.maxHeight,
        );
        final controls = hasRail
            ? douRailControlRegion(
                rail: railArea,
                origin: _origin,
                statusBarBottom: douRailStatusBarBottom(
                  data,
                  View.of(context).physicalSize /
                      View.of(context).devicePixelRatio,
                  railArea.shift(_origin),
                  naturalTop: _origin.dy + media.padding.top,
                  groupHeight: groups.isEmpty ? null : _topGroupHeight,
                ),
                topGroupHeight: groups.isEmpty ? null : _topGroupHeight,
                divisions: divisions,
                occlusions: data.regions
                    .where((r) => r.kind == DouRegionKind.occlusion)
                    .map((r) => r.rect.shift(-_origin)),
              )
            : railArea;
        final usable = douPaneMediaQuery(
          media,
          original: railArea,
          pane: controls,
        );
        final canHost =
            controls.width >= 48 &&
            controls.height - usable.padding.vertical >= 72;
        return _ActionSink(
          owner: this,
          route: ModalRoute.of(context),
          canHost: canHost,
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: content,
                child: DouAvailableSizeScope(
                  size: content.size,
                  child: MediaQuery(
                    data:
                        douPaneMediaQuery(
                          media,
                          original: contentArea,
                          pane: content,
                        ).removePadding(
                          removeLeft: hasRail && leading,
                          removeRight: hasRail && !leading,
                        ),
                    child: widget.navigation == null
                        ? widget.child
                        : Builder(
                            builder: (context) =>
                                NativeNavigationBackdrop.withScrollEndInset(
                                  inset:
                                      bottom +
                                      MediaQuery.paddingOf(context).bottom,
                                  child: widget.child,
                                ),
                          ),
                  ),
                ),
              ),
              if (hasRail) ...[
                Positioned.fromRect(
                  rect: railArea,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.railColor ?? const Color(0xE6F8F8FA),
                      border: Border(
                        left: leading
                            ? BorderSide.none
                            : const BorderSide(color: Color(0x143C3C43)),
                        right: leading
                            ? const BorderSide(color: Color(0x143C3C43))
                            : BorderSide.none,
                      ),
                    ),
                  ),
                ),
                if (canHost)
                  Positioned.fromRect(
                    rect: controls,
                    child: MediaQuery(
                      data: usable,
                      child: SafeArea(
                        left: false,
                        right: false,
                        child: LayoutBuilder(
                          builder: (context, railBounds) =>
                              SingleChildScrollView(
                                key: const ValueKey('dou-page-action-scroll'),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: railBounds.maxHeight,
                                  ),
                                  child: Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Padding(
                                        key: _topGroup,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 8,
                                        ),
                                        child: Column(
                                          children: [
                                            for (final group in groups)
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                      vertical: 4,
                                                    ),
                                                child: group,
                                              ),
                                          ],
                                        ),
                                      ),
                                      Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (final group in bottomGroups)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 4,
                                                    vertical: 8,
                                                  ),
                                              child: group,
                                            ),
                                          if (widget.navigation != null)
                                            widget.navigation!,
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                        ),
                      ),
                    ),
                  ),
              ],
              if (!side && widget.navigation != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: media.padding.bottom,
                  height: bottom,
                  child: widget.navigation!,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ActionSink extends InheritedWidget {
  const _ActionSink({
    required this.canHost,
    required this.owner,
    required this.route,
    required super.child,
  });
  final bool canHost;
  final _DouPageLayoutState owner;
  final ModalRoute<dynamic>? route;

  @override
  bool updateShouldNotify(_ActionSink oldWidget) =>
      owner != oldWidget.owner ||
      route != oldWidget.route ||
      canHost != oldWidget.canHost;
}

/// Moves actual action widgets to the page rail, retaining their original guards.
class DouPageActions extends StatefulWidget {
  const DouPageActions({
    super.key,
    required this.actions,
    required this.builder,
    this.atBottom = false,
  });
  final List<Widget> actions;
  final bool atBottom;
  final Widget Function(bool moved) builder;

  @override
  State<DouPageActions> createState() => _DouPageActionsState();
}

class _DouPageActionsState extends State<DouPageActions> {
  _ActionSink? _sink;
  final Object _source = Object();

  bool get _sideHost =>
      _sink != null &&
      _sink!.route == ModalRoute.of(context) &&
      DouLayoutScope.metricsOf(context).sideRail;

  void _publish() => _sink?.owner.publish(
    _source,
    _sideHost ? widget.actions : null,
    atBottom: widget.atBottom,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.dependOnInheritedWidgetOfExactType<_ActionSink>();
    if (next?.owner != _sink?.owner) _sink?.owner.publish(_source, null);
    _sink = next;
    _publish();
  }

  @override
  void didUpdateWidget(DouPageActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    _publish();
  }

  @override
  void dispose() {
    _sink?.owner.publish(_source, null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(_sideHost && _sink!.canHost);
}

List<Widget> douTrailingActions(Widget? trailing) {
  if (trailing == null) return const [];
  final children = trailing is Row ? trailing.children : [trailing];
  return children
      .where((child) => !(child is SizedBox && child.child == null))
      .map(
        (child) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: child is Flexible ? child.child : child,
        ),
      )
      .toList();
}
