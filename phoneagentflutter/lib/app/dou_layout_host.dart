import 'dart:async';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/design/dou/dou_layout_scope.dart';
import '../core/platform/dou_layout_port.dart';

/// The legacy orientation remains the startup default on every platform.
Future<DouPlatformSnapshot> initializeDouOrientation() async {
  final port = DeviceDouLayoutPort();
  final snapshot = await port.read();
  await port.dispose();
  await _setOrientation(snapshot.qualification == DouQualification.supported);
  return snapshot;
}

Future<void> _setOrientation(bool enabled) =>
    SystemChrome.setPreferredOrientations(
      enabled
          ? [
              DeviceOrientation.portraitUp,
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : [DeviceOrientation.portraitUp],
    );

/// Presentation facts change in place, retaining the navigator and its owners.
class DouLayoutHost extends StatefulWidget {
  const DouLayoutHost({
    required this.child,
    this.port,
    this.initialSnapshot,
    super.key,
  });
  final Widget child;
  final DouLayoutPort? port;
  final DouPlatformSnapshot? initialSnapshot;

  @override
  State<DouLayoutHost> createState() => _DouLayoutHostState();
}

class _DouLayoutHostState extends State<DouLayoutHost>
    with WidgetsBindingObserver {
  late final DouLayoutPort _port;
  StreamSubscription<DouPlatformSnapshot>? _subscription;
  DouPlatformSnapshot _snapshot = const DouPlatformSnapshot();
  DouLayoutData _layout = const DouLayoutData();
  DouLayoutData _withoutGeometry = const DouLayoutData();
  bool _orientationEnabled = false;
  bool _refreshScheduled = false;
  int _lastRevision = 0;
  bool _reduceTransparency = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialSnapshot;
    if (initial != null) {
      _snapshot = initial;
      _lastRevision = initial.revision;
      _orientationEnabled = initial.qualification == DouQualification.supported;
      _updateLayout(initial);
    }
    _port = widget.port ?? DeviceDouLayoutPort();
    WidgetsBinding.instance.addObserver(this);
    _subscription = _port.updates.listen(
      _receive,
      onError: (_) => _receive(const DouPlatformSnapshot()),
    );
    _refresh();
  }

  void _refresh() {
    if (_refreshScheduled) return;
    _refreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _refreshScheduled = false;
      if (!mounted) return;
      final previousRevision = _lastRevision;
      final snapshot = await _port.read();
      if (snapshot.revision == 0 && previousRevision != _lastRevision) return;
      _receive(snapshot);
    });
  }

  void _receive(DouPlatformSnapshot snapshot) {
    if (!mounted) return;
    // Native revisions are monotonic per engine, even when its view changes.
    if (snapshot.revision > 0 &&
        (snapshot.revision < _lastRevision ||
            (snapshot.revision == _lastRevision && _snapshot.revision > 0))) {
      return;
    }
    if (snapshot.revision > 0) _lastRevision = snapshot.revision;
    // Device identity cannot change with a temporary channel/geometry failure.
    // Retain verified eligibility; only an explicit native rejection revokes it.
    final rejected =
        snapshot.qualification == DouQualification.unsupported &&
        snapshot.revision > 0;
    final enabled =
        snapshot.qualification == DouQualification.supported ||
        (_orientationEnabled && !rejected);
    // UIKit restricts the outer display. A second portrait lock in Flutter
    // would still apply while UIKit negotiates the move to the inner display.
    if (_orientationEnabled != enabled) {
      _orientationEnabled = enabled;
      unawaited(_setOrientation(enabled));
    }
    setState(() {
      _snapshot = snapshot;
      _updateLayout(snapshot);
    });
  }

  void _updateLayout(DouPlatformSnapshot snapshot) {
    if (snapshot.revision > 0) {
      _reduceTransparency = snapshot.reduceTransparency;
    }
    _withoutGeometry = _orientationEnabled
        ? DouLayoutData(
            enabled: true,
            revision: snapshot.revision,
            viewId: snapshot.viewId,
            reduceTransparency: _reduceTransparency,
          )
        : const DouLayoutData();
    _layout = snapshot.qualification == DouQualification.supported
        ? snapshot.layout
        : _withoutGeometry;
  }

  @override
  void didChangeMetrics() {
    if (mounted) setState(() {});
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final view = View.of(context);
    final size = view.physicalSize / view.devicePixelRatio;
    final matches = _snapshot.matchesView(size, view.devicePixelRatio);
    final media = MediaQuery.maybeOf(context) ?? MediaQueryData.fromView(view);
    return DouLayoutScope(
      data: matches ? _layout : _withoutGeometry,
      // Keep this wrapper stable when a fold activates or disappears. Flutter's
      // existing modal routes then select a safe sub-screen without new shells.
      child: MediaQuery(
        data: _withDivisions(media, matches, view.devicePixelRatio),
        child: widget.child,
      ),
    );
  }

  MediaQueryData _withDivisions(
    MediaQueryData media,
    bool matches,
    double scale,
  ) {
    if (!matches ||
        !_orientationEnabled ||
        _snapshot.qualification != DouQualification.supported ||
        !_snapshot.matchesView(media.size, scale)) {
      return media;
    }
    List<DisplayFeature>? merged;
    final bounds = Offset.zero & media.size;
    for (final region in _snapshot.regions) {
      if (region.kind != DouRegionKind.division) continue;
      final rect = region.rect.intersect(bounds);
      if (!rect.isFinite || rect.isEmpty) continue;
      final feature = DisplayFeature(
        bounds: rect,
        type: DisplayFeatureType.hinge,
        state: DisplayFeatureState.postureHalfOpened,
      );
      final current = merged ?? media.displayFeatures;
      if (current.any(
        (existing) =>
            existing.bounds == feature.bounds &&
            existing.type == feature.type &&
            existing.state == feature.state,
      )) {
        continue;
      }
      (merged ??= [...media.displayFeatures]).add(feature);
    }
    return merged == null
        ? media
        : media.copyWith(displayFeatures: List.unmodifiable(merged));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    unawaited(_port.dispose());
    super.dispose();
  }
}
