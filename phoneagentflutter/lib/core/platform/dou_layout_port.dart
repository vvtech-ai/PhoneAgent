import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/dou/dou_layout_scope.dart';

enum DouQualification { supported, unsupported, unknown }

enum DouDisplayRole { unknown, outer, inner }

/// Native values use UIKit points in the current Flutter view's coordinates.
class DouPlatformSnapshot {
  const DouPlatformSnapshot({
    this.qualification = DouQualification.unknown,
    this.evidence = '',
    this.viewId = '',
    this.sceneId = '',
    this.revision = 0,
    this.size = Size.zero,
    this.scale = 1,
    this.safeArea = EdgeInsets.zero,
    this.barEdge = DouBarEdge.unspecified,
    this.regions = const [],
    this.reduceTransparency = false,
    this.displayRole = DouDisplayRole.unknown,
  });

  final DouQualification qualification;
  final String evidence, viewId, sceneId;
  final int revision;
  final Size size;
  final double scale;
  final EdgeInsets safeArea;
  final DouBarEdge barEdge;
  final List<DouReservedRegion> regions;
  final bool reduceTransparency;
  final DouDisplayRole displayRole;

  static DouPlatformSnapshot parse(Object? value) {
    if (value is! Map) return const DouPlatformSnapshot();
    double number(Object? v) => v is num && v.isFinite ? v.toDouble() : 0;
    String string(Object? v) => v is String ? v : '';
    final width = number(value['viewWidth']);
    final height = number(value['viewHeight']);
    final scale = number(value['scale']);
    final revision = value['revision'];
    final viewId = string(value['viewId']);
    final valid =
        width > 0 &&
        height > 0 &&
        scale > 0 &&
        revision is int &&
        revision > 0 &&
        viewId.isNotEmpty;
    final qualification = valid
        ? switch (value['qualification']) {
            'supported' => DouQualification.supported,
            'unsupported' => DouQualification.unsupported,
            _ => DouQualification.unknown,
          }
        : DouQualification.unknown;
    final safe = value['safeArea'];
    final regions = <DouReservedRegion>[];
    final rawRegions = value['regions'];
    if (qualification == DouQualification.supported && rawRegions is List) {
      for (final raw in rawRegions) {
        if (raw is! Map ||
            raw['id'] is! String ||
            (raw['id'] as String).isEmpty ||
            !['occlusion', 'division'].contains(raw['kind'])) {
          continue;
        }
        if ([
          'x',
          'y',
          'width',
          'height',
        ].any((key) => raw[key] is! num || !(raw[key] as num).isFinite)) {
          continue;
        }
        final rect = Rect.fromLTWH(
          number(raw['x']),
          number(raw['y']),
          number(raw['width']),
          number(raw['height']),
        );
        if (rect.width <= 0 || rect.height <= 0) continue;
        regions.add(
          DouReservedRegion(
            id: raw['id'] as String,
            kind: raw['kind'] == 'division'
                ? DouRegionKind.division
                : DouRegionKind.occlusion,
            rect: rect,
          ),
        );
      }
    }
    return DouPlatformSnapshot(
      qualification: qualification,
      evidence: string(value['evidence']),
      viewId: viewId,
      sceneId: string(value['sceneId']),
      revision: revision is int ? revision : 0,
      size: Size(width, height),
      scale: scale,
      safeArea: safe is Map
          ? EdgeInsets.fromLTRB(
              number(safe['left']),
              number(safe['top']),
              number(safe['right']),
              number(safe['bottom']),
            )
          : EdgeInsets.zero,
      barEdge: switch (value['barEdge']) {
        'leading' => DouBarEdge.leading,
        'trailing' => DouBarEdge.trailing,
        _ => DouBarEdge.unspecified,
      },
      regions: List.unmodifiable(regions),
      reduceTransparency: value['reduceTransparency'] == true,
      displayRole: switch (value['displayRole']) {
        'outer' => DouDisplayRole.outer,
        'inner' => DouDisplayRole.inner,
        _ => DouDisplayRole.unknown,
      },
    );
  }

  /// Do not apply an old window's geometry during a display/pose transition.
  bool matchesView(Size logicalSize, double pixelRatio) =>
      (logicalSize.width - size.width).abs() < 1 &&
      (logicalSize.height - size.height).abs() < 1 &&
      (pixelRatio - scale).abs() < .01;

  DouLayoutData get layout => DouLayoutData(
    enabled: qualification == DouQualification.supported,
    outerDisplay: displayRole == DouDisplayRole.outer,
    innerDisplay: displayRole == DouDisplayRole.inner,
    barEdge: barEdge,
    regions: regions,
    systemInsets: safeArea,
    reduceTransparency: reduceTransparency,
    revision: revision,
    viewId: viewId,
  );
}

abstract interface class DouLayoutPort {
  Future<DouPlatformSnapshot> read();
  Stream<DouPlatformSnapshot> get updates;
  Future<void> dispose();
}

/// One instance per Flutter engine. Non-iOS engines never call the channel.
class DeviceDouLayoutPort implements DouLayoutPort {
  DeviceDouLayoutPort({MethodChannel? channel, bool? available})
    : _channel = channel ?? const MethodChannel('phone_agent/dou_layout'),
      _available =
          available ??
          (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    _updates = StreamController<DouPlatformSnapshot>.broadcast(
      onListen: _watch,
      onCancel: _unwatch,
    );
  }

  final MethodChannel _channel;
  final bool _available;
  late final StreamController<DouPlatformSnapshot> _updates;
  bool _disposed = false;
  int _watchEpoch = 0;

  @override
  Stream<DouPlatformSnapshot> get updates => _updates.stream;

  Future<DouPlatformSnapshot> _invoke(String method) async {
    if (!_available || _disposed) return const DouPlatformSnapshot();
    try {
      return DouPlatformSnapshot.parse(
        await _channel
            .invokeMethod<Object?>(method)
            .timeout(const Duration(milliseconds: 350)),
      );
    } on MissingPluginException {
      return const DouPlatformSnapshot();
    } on PlatformException {
      return const DouPlatformSnapshot();
    } on TimeoutException {
      return const DouPlatformSnapshot();
    }
  }

  @override
  Future<DouPlatformSnapshot> read() => _invoke('read');

  void _watch() {
    if (!_available || _disposed) return;
    final epoch = ++_watchEpoch;
    var receivedEvent = false;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed' && !_disposed && epoch == _watchEpoch) {
        receivedEvent = true;
        _updates.add(DouPlatformSnapshot.parse(call.arguments));
      }
    });
    unawaited(
      _invoke('watch').then((snapshot) {
        if (receivedEvent && snapshot.revision == 0) return;
        if (!_disposed && epoch == _watchEpoch) _updates.add(snapshot);
      }),
    );
  }

  void _unwatch() {
    ++_watchEpoch;
    if (!_available) return;
    _channel.setMethodCallHandler(null);
    unawaited(_invoke('unwatch'));
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _unwatch();
    _disposed = true;
    await _updates.close();
  }
}
