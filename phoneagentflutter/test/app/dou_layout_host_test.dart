import 'dart:async';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/dou_layout_host.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/platform/dou_layout_port.dart';

class _Port implements DouLayoutPort {
  final controller = StreamController<DouPlatformSnapshot>.broadcast(
    sync: true,
  );
  DouPlatformSnapshot current = const DouPlatformSnapshot();
  int reads = 0;
  bool disposed = false;
  @override
  Future<DouPlatformSnapshot> read() async {
    reads++;
    return current;
  }

  @override
  Stream<DouPlatformSnapshot> get updates => controller.stream;
  void emit(DouPlatformSnapshot value) {
    current = value;
    controller.add(value);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await controller.close();
  }
}

DouPlatformSnapshot snapshot(
  int revision, {
  String viewId = 'view-A',
  Size size = const Size(500, 400),
}) => DouPlatformSnapshot(
  qualification: DouQualification.supported,
  viewId: viewId,
  revision: revision,
  size: size,
  scale: 2,
  displayRole: DouDisplayRole.inner,
  barEdge: DouBarEdge.leading,
  safeArea: const EdgeInsets.only(right: 84),
  regions: const [
    DouReservedRegion(
      id: 'camera',
      kind: DouRegionKind.occlusion,
      rect: Rect.fromLTWH(400, 20, 30, 30),
    ),
  ],
);

class _RetainedChild extends StatefulWidget {
  const _RetainedChild({required this.onBuild});
  final void Function(DouLayoutData) onBuild;
  @override
  State<_RetainedChild> createState() => _RetainedState();
}

class _RetainedState extends State<_RetainedChild> {
  final draft = TextEditingController(text: 'draft');
  @override
  Widget build(BuildContext context) {
    widget.onBuild(DouLayoutScope.dataOf(context));
    return const SizedBox();
  }

  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }
}

class _ModalBody extends StatefulWidget {
  const _ModalBody(this.label);
  final String label;
  @override
  State<_ModalBody> createState() => _ModalBodyState();
}

class _ModalBodyState extends State<_ModalBody> {
  final draft = TextEditingController(text: 'retained');
  @override
  Widget build(BuildContext context) => SizedBox(
    key: ValueKey(widget.label),
    width: 400,
    height: 160,
    child: Column(
      children: [
        TextField(controller: draft),
        TextButton(
          onPressed: () => Navigator.pop(context, 'chosen'),
          child: Text('complete ${widget.label}'),
        ),
      ],
    ),
  );
  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }
}

DouPlatformSnapshot foldSnapshot(
  int revision, {
  List<DouReservedRegion> regions = const [],
  Size size = const Size(500, 400),
}) => DouPlatformSnapshot(
  qualification: DouQualification.supported,
  viewId: 'view-A',
  revision: revision,
  size: size,
  scale: 2,
  regions: regions,
);

const _fold = DouReservedRegion(
  id: 'fold',
  kind: DouRegionKind.division,
  rect: Rect.fromLTWH(240, 0, 20, 400),
);

void main() {
  testWidgets(
    'qualified Duo leaves display orientation policy to its scene across folds',
    (tester) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(1000, 800);
      addTearDown(tester.view.reset);
      final orientations = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            orientations.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final port = _Port();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: DouLayoutHost(
            port: port,
            child: _RetainedChild(onBuild: (_) {}),
          ),
        ),
      );
      await tester.pump();
      final owner = tester.state<_RetainedState>(find.byType(_RetainedChild));
      owner.draft.text = '跨屏保留';
      DouPlatformSnapshot display(int revision, DouDisplayRole role) =>
          DouPlatformSnapshot(
            qualification: DouQualification.supported,
            displayRole: role,
            revision: revision,
            viewId: 'same-host',
            size: const Size(500, 400),
            scale: 2,
          );
      port.emit(display(1, DouDisplayRole.inner));
      await tester.pump();
      expect(orientations.last, [
        'DeviceOrientation.portraitUp',
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]);
      port.emit(display(2, DouDisplayRole.outer));
      await tester.pump();
      expect(orientations, hasLength(1));
      port.emit(display(3, DouDisplayRole.inner));
      await tester.pump();
      expect((orientations.last as List), hasLength(3));
      port.emit(const DouPlatformSnapshot());
      await tester.pump();
      expect(orientations, hasLength(1));
      expect(tester.state(find.byType(_RetainedChild)), same(owner));
      expect(owner.draft.text, '跨屏保留');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('system transparency changes survive temporary geometry loss', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(1000, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final port = _Port();
    var data = const DouLayoutData();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DouLayoutHost(
          port: port,
          child: _RetainedChild(onBuild: (value) => data = value),
        ),
      ),
    );
    await tester.pump();
    port.emit(
      const DouPlatformSnapshot(
        qualification: DouQualification.supported,
        viewId: 'view-A',
        revision: 1,
        size: Size(500, 400),
        scale: 2,
        reduceTransparency: true,
      ),
    );
    await tester.pump();
    expect(data.reduceTransparency, isTrue);
    port.emit(const DouPlatformSnapshot());
    await tester.pump();
    expect(data.enabled, isTrue);
    expect(data.reduceTransparency, isTrue);
    port.emit(
      const DouPlatformSnapshot(
        qualification: DouQualification.supported,
        viewId: 'view-A',
        revision: 2,
        size: Size(400, 500),
        scale: 2,
        reduceTransparency: false,
      ),
    );
    await tester.pump();
    expect(data.enabled, isTrue);
    expect(data.reduceTransparency, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'only verified current divisions merge with system display features',
    (tester) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(1000, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const systemFeature = DisplayFeature(
        bounds: Rect.fromLTWH(0, 0, 10, 10),
        type: DisplayFeatureType.cutout,
        state: DisplayFeatureState.unknown,
      );
      const original = MediaQueryData(
        size: Size(500, 400),
        padding: EdgeInsets.only(top: 12),
        viewInsets: EdgeInsets.only(bottom: 80),
        displayFeatures: [systemFeature],
      );
      final port = _Port();
      MediaQueryData? actual;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: original,
            child: DouLayoutHost(
              port: port,
              child: Builder(
                builder: (context) {
                  actual = MediaQuery.of(context);
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(identical(actual, original), isTrue);
      port.emit(
        foldSnapshot(
          1,
          regions: [
            _fold,
            _fold,
            const DouReservedRegion(
              id: 'camera',
              kind: DouRegionKind.occlusion,
              rect: Rect.fromLTWH(460, 0, 40, 80),
            ),
          ],
        ),
      );
      await tester.pump();
      expect(actual!.displayFeatures, [
        systemFeature,
        const DisplayFeature(
          bounds: Rect.fromLTWH(240, 0, 20, 400),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureHalfOpened,
        ),
      ]);
      expect(actual!.padding, original.padding);
      expect(actual!.viewInsets, original.viewInsets);
      port.emit(foldSnapshot(2, regions: [_fold], size: const Size(400, 500)));
      await tester.pump();
      expect(identical(actual, original), isTrue);
      port.emit(foldSnapshot(3, regions: []));
      await tester.pump();
      expect(identical(actual, original), isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'standard bottom sheets and dialogs avoid folds without replacing open state',
    (tester) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(1000, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final port = _Port()..current = foldSnapshot(1, regions: [_fold]);
      final results = <String?>[];
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => DouLayoutHost(
            port: port,
            initialSnapshot: port.current,
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () async {
                      results.add(
                        await showModalBottomSheet<String>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => const _ModalBody('sheet'),
                        ),
                      );
                    },
                    child: const Text('open sheet'),
                  ),
                  TextButton(
                    onPressed: () async {
                      results.add(
                        await showDialog<String>(
                          context: context,
                          builder: (_) =>
                              const Dialog(child: _ModalBody('dialog')),
                        ),
                      );
                    },
                    child: const Text('open dialog'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open sheet'));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(const ValueKey('sheet'))).right,
        lessThanOrEqualTo(240),
      );
      final state = tester.state<_ModalBodyState>(find.byType(_ModalBody));
      state.draft.text = 'sheet draft';
      port.emit(foldSnapshot(2));
      await tester.pumpAndSettle();
      expect(identical(state, tester.state(find.byType(_ModalBody))), isTrue);
      expect(state.draft.text, 'sheet draft');
      expect(
        tester.getRect(find.byKey(const ValueKey('sheet'))).right,
        greaterThan(260),
      );
      await tester.tap(find.text('complete sheet'));
      await tester.pumpAndSettle();
      port.emit(foldSnapshot(3, regions: [_fold]));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open dialog'));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(const ValueKey('dialog'))).right,
        lessThanOrEqualTo(240),
      );
      final dialogState = tester.state<_ModalBodyState>(
        find.byType(_ModalBody),
      );
      port.emit(
        foldSnapshot(
          4,
          regions: [
            const DouReservedRegion(
              id: 'horizontal',
              kind: DouRegionKind.division,
              rect: Rect.fromLTWH(0, 190, 500, 20),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(
        identical(dialogState, tester.state(find.byType(_ModalBody))),
        isTrue,
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('dialog'))).bottom,
        lessThanOrEqualTo(190),
      );
      await tester.tap(find.text('complete dialog'));
      await tester.pumpAndSettle();
      expect(results, ['chosen', 'chosen']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pose revisions retain child state and reject stale view geometry',
    (tester) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(1000, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final orientations = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            orientations.add(call.arguments);
          }
          return null;
        },
      );
      final port = _Port();
      var data = const DouLayoutData();
      final child = _RetainedChild(onBuild: (value) => data = value);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: DouLayoutHost(port: port, child: child),
        ),
      );
      await tester.pump();
      final state = tester.state<_RetainedState>(find.byType(_RetainedChild));
      state.draft.value = const TextEditingValue(
        text: '草稿继续',
        selection: TextSelection.collapsed(offset: 4),
        composing: TextRange(start: 0, end: 2),
      );
      expect(data.enabled, isFalse);
      port.emit(snapshot(2));
      await tester.pump();
      expect(data.enabled, isTrue);
      expect(data.regions, hasLength(1));
      expect(data.systemInsets.right, 84);
      final stableData = data;
      port.emit(snapshot(1, viewId: 'stale'));
      await tester.pump();
      expect(identical(data, stableData), isTrue);
      port.emit(snapshot(3, viewId: 'view-B', size: const Size(400, 500)));
      await tester.pump();
      expect(data.enabled, isTrue);
      expect(data.regions, isEmpty);
      expect(data.barEdge, DouBarEdge.unspecified);
      expect(data.systemInsets, EdgeInsets.zero);
      tester.view.physicalSize = const Size(800, 1000);
      await tester.pump();
      await tester.pump();
      expect(data.enabled, isTrue);
      expect(data.viewId, 'view-B');
      tester.view.physicalSize = const Size(1000, 800);
      await tester.pump();
      expect(data.enabled, isTrue);
      expect(data.regions, isEmpty);
      port.emit(snapshot(4, viewId: 'view-B'));
      await tester.pump();
      expect(data.regions, hasLength(1));
      expect(
        identical(state, tester.state(find.byType(_RetainedChild))),
        isTrue,
      );
      expect(state.draft.text, '草稿继续');
      expect(state.draft.value.composing, const TextRange(start: 0, end: 2));
      port.emit(const DouPlatformSnapshot());
      await tester.pump();
      expect(data.enabled, isTrue);
      expect(data.regions, isEmpty);
      expect(data.barEdge, DouBarEdge.unspecified);
      expect(data.systemInsets, EdgeInsets.zero);
      expect(orientations, hasLength(1));
      expect(
        identical(state, tester.state(find.byType(_RetainedChild))),
        isTrue,
      );
      expect(state.draft.text, '草稿继续');
      expect(state.draft.value.composing, const TextRange(start: 0, end: 2));
      port.emit(snapshot(4, viewId: 'view-B'));
      await tester.pump();
      expect(data.enabled, isTrue);
      expect(data.regions, hasLength(1));
      expect(orientations, hasLength(1));
      port.emit(
        const DouPlatformSnapshot(
          qualification: DouQualification.unsupported,
          viewId: 'view-B',
          revision: 5,
          size: Size(500, 400),
          scale: 2,
        ),
      );
      await tester.pump();
      expect(data.enabled, isFalse);
      expect(orientations.first, [
        'DeviceOrientation.portraitUp',
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]);
      expect(orientations.last, ['DeviceOrientation.portraitUp']);
      await tester.pumpWidget(const SizedBox());
      expect(port.disposed, isTrue);
    },
  );
}
