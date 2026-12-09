import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/platform/dou_layout_port.dart';

Map<String, Object?> nativeSnapshot({String qualification = 'supported'}) => {
  'qualification': qualification,
  'evidence': 'fixture',
  'viewId': 'view-A',
  'sceneId': 'scene-A',
  'revision': 3,
  'viewWidth': 500.0,
  'viewHeight': 400.0,
  'scale': 2.0,
  'barEdge': 'trailing',
  'safeArea': {'left': 0, 'top': 0, 'right': 84, 'bottom': 34},
  'regions': [
    {
      'id': 'camera',
      'kind': 'occlusion',
      'x': -3,
      'y': 20,
      'width': 30,
      'height': 40,
    },
    {
      'id': 'fold',
      'kind': 'division',
      'x': 240,
      'y': 0,
      'width': 20,
      'height': 400,
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'reduce transparency is an explicit native boolean with legacy fallback',
    () {
      expect(const DouLayoutData().reduceTransparency, isFalse);
      expect(
        DouPlatformSnapshot.parse(nativeSnapshot()).layout.reduceTransparency,
        isFalse,
      );
      expect(
        DouPlatformSnapshot.parse({
          ...nativeSnapshot(),
          'reduceTransparency': true,
        }).layout.reduceTransparency,
        isTrue,
      );
      expect(
        DouPlatformSnapshot.parse({
          ...nativeSnapshot(),
          'reduceTransparency': 'true',
        }).layout.reduceTransparency,
        isFalse,
      );
    },
  );

  testWidgets(
    'unresponsive native reads cannot hold the first frame indefinitely',
    (tester) async {
      const channel = MethodChannel('test/dou_unresponsive');
      final pending = Completer<Object?>();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) => call.method == 'read' ? pending.future : Future.value(null),
      );
      final port = DeviceDouLayoutPort(channel: channel, available: true);
      final read = port.read();
      await tester.pump(const Duration(milliseconds: 350));
      expect((await read).qualification, DouQualification.unknown);
      pending.complete(null);
      await port.dispose();
    },
  );

  test('view coordinates include margins and never use the screen origin', () {
    final snapshot = DouPlatformSnapshot.parse(nativeSnapshot());
    expect(snapshot.qualification, DouQualification.supported);
    expect(snapshot.layout.enabled, isTrue);
    expect(snapshot.barEdge, DouBarEdge.trailing);
    expect(
      snapshot.layout.systemInsets,
      const EdgeInsets.only(right: 84, bottom: 34),
    );
    expect(snapshot.regions.first.rect, const Rect.fromLTWH(-3, 20, 30, 40));
    expect(snapshot.regions.last.kind, DouRegionKind.division);
    expect(snapshot.matchesView(const Size(500, 400), 2), isTrue);
    expect(snapshot.matchesView(const Size(400, 500), 2), isFalse);
    expect(snapshot.matchesView(const Size(500, 400), 3), isFalse);
  });

  test('unknown, incomplete and unsupported facts never enable DOU', () {
    for (final value in [
      null,
      {},
      nativeSnapshot(qualification: 'unknown'),
      nativeSnapshot(qualification: 'unsupported'),
      {...nativeSnapshot(), 'viewId': ''},
      {...nativeSnapshot(), 'scale': double.nan},
      {...nativeSnapshot(), 'revision': 0},
    ]) {
      final snapshot = DouPlatformSnapshot.parse(value);
      expect(snapshot.layout.enabled, isFalse);
      expect(snapshot.regions, isEmpty);
    }
  });

  test('non-iOS port performs no platform calls', () async {
    const channel = MethodChannel('test/dou_non_ios');
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return null;
        });
    final port = DeviceDouLayoutPort(channel: channel, available: false);
    final subscription = port.updates.listen((_) {});
    expect((await port.read()).qualification, DouQualification.unknown);
    await subscription.cancel();
    await port.dispose();
    expect(calls, isEmpty);
  });

  test(
    'native failures fall back and dispose removes the engine listener',
    () async {
      const channel = MethodChannel('test/dou_engine');
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            if (call.method == 'read') {
              throw PlatformException(code: 'unavailable');
            }
            return call.method == 'watch' ? nativeSnapshot() : null;
          });
      final port = DeviceDouLayoutPort(channel: channel, available: true);
      final values = <DouPlatformSnapshot>[];
      final subscription = port.updates.listen(values.add);
      await Future<void>.delayed(Duration.zero);
      expect(values.single.qualification, DouQualification.supported);
      expect((await port.read()).qualification, DouQualification.unknown);
      await subscription.cancel();
      await port.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(calls.where((value) => value == 'watch').length, 1);
      expect(calls, contains('unwatch'));
      expect(values.length, 1);
    },
  );
}
