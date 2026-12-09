import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_available_region.dart';
import 'package:phone_agent/core/design/dou/dou_avoid_region.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';

void main() {
  testWidgets(
    'rail top follows live system bounds and releases space when clear',
    (tester) async {
      tester.view.physicalSize = const Size(1398, 2034);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      Future<double> floor(DouLayoutData data, {double? height}) async {
        late double result;
        await tester.pumpWidget(
          DouLayoutScope(
            data: data,
            child: Builder(
              builder: (context) {
                final size =
                    tester.view.physicalSize / tester.view.devicePixelRatio;
                final left = data.barEdge == DouBarEdge.leading
                    ? 0.0
                    : size.width - 84;
                result = douRailStatusBarBottom(
                  data,
                  size,
                  Rect.fromLTWH(left, 0, 84, size.height),
                  groupHeight: height,
                );
                return const SizedBox();
              },
            ),
          ),
        );
        return result;
      }

      expect(await floor(const DouLayoutData()), 0);
      final outerBottom = await floor(const DouLayoutData(enabled: true));
      expect(outerBottom, 0);
      for (final left in [0.0, 382.0]) {
        final rail = Rect.fromLTWH(left, 0, 84, 620);
        const origin = Offset(0, 24);
        Rect controls(List<Rect> occlusions) => douRailControlRegion(
          rail: rail,
          origin: origin,
          statusBarBottom: outerBottom,
          divisions: const [],
          occlusions: occlusions,
        ).shift(origin);
        expect(controls([]).top, 24);
        expect(controls([Rect.fromLTWH(left, 0, 84, 50)]).top, 74);
        expect(controls([Rect.fromLTWH(left, 0, 84, 200)]).top, 224);
        expect(controls([Rect.fromLTWH(left, 550, 84, 70)]).bottom, 574);
      }

      tester.view.physicalSize = const Size(2853, 2007);
      const duo = DouLayoutData(enabled: true, innerDisplay: true);
      expect(await floor(const DouLayoutData()), 0);
      final landscapeBottom = await floor(duo);
      expect(landscapeBottom, 0);
      for (final edge in [DouBarEdge.leading, DouBarEdge.trailing]) {
        final x = edge == DouBarEdge.leading ? 0.0 : 900.0;
        for (final y in [22.0, 100.0, 65.0]) {
          expect(
            await floor(
              DouLayoutData(
                enabled: true,
                innerDisplay: true,
                barEdge: edge,
                regions: [
                  DouReservedRegion(
                    id: 'island',
                    kind: DouRegionKind.occlusion,
                    rect: Rect.fromLTWH(x, y, 40, 50),
                  ),
                ],
              ),
            ),
            y + 50,
          );
        }
      }
      for (final edge in [DouBarEdge.leading, DouBarEdge.trailing]) {
        final x = edge == DouBarEdge.leading ? 0.0 : 879.0;
        Future<double> pageTop(double islandBottom, double statusBottom) =>
            floor(
              DouLayoutData(
                enabled: true,
                innerDisplay: true,
                barEdge: edge,
                regions: [
                  DouReservedRegion(
                    id: 'region-0',
                    kind: DouRegionKind.occlusion,
                    rect: Rect.fromLTWH(x, 10, 72, islandBottom - 10),
                  ),
                  DouReservedRegion(
                    id: 'scene-status-bar',
                    kind: DouRegionKind.occlusion,
                    rect: Rect.fromLTWH(x, 0, 72, statusBottom),
                  ),
                ],
              ),
            );
        expect(await pageTop(26, 20), 26);
        expect(await pageTop(116, 34), 116);
        expect(await pageTop(116, 238), 238);
        expect(await pageTop(64, 34), 64);
      }

      for (final edge in [DouBarEdge.leading, DouBarEdge.trailing]) {
        Future<double> moved(double x, double y) => floor(
          DouLayoutData(
            enabled: true,
            innerDisplay: true,
            barEdge: edge,
            regions: [
              DouReservedRegion(
                id: 'live',
                kind: DouRegionKind.occlusion,
                rect: Rect.fromLTWH(x, y, 46, 30),
              ),
            ],
          ),
          height: 64,
        );
        final same = edge == DouBarEdge.leading ? 0.0 : 905.0;
        expect(await moved(same, 80), 0); // Fits above the island.
        expect(await moved(same, 50), 80);
        expect(await moved(same, 15), 45);
        expect(await moved(905 - same, 15), 0);
        expect(await moved(same, 80), 0);
      }

      for (final left in [0.0, 867.0]) {
        final rail = Rect.fromLTWH(left, 0, 84, 645);
        const origin = Offset(0, 24);
        Rect landscapeControls(List<Rect> occlusions) => douRailControlRegion(
          rail: rail,
          origin: origin,
          statusBarBottom: landscapeBottom,
          divisions: const [],
          occlusions: occlusions,
        ).shift(origin);
        expect(landscapeControls([]).top, 24);
        expect(landscapeControls([Rect.fromLTWH(left, 0, 84, 70)]).top, 94);
        expect(landscapeControls([Rect.fromLTWH(left, 0, 84, 140)]).top, 164);
      }

      tester.view.physicalSize = const Size(2007, 2853);
      expect(await floor(duo), 0);
      tester.view.physicalSize = const Size(1398, 2007);
      expect(await floor(duo), 0);
    },
  );

  test(
    'division partitions usable content without treating low height as fold',
    () {
      const area = Rect.fromLTWH(0, 0, 867, 669);
      const fold = Rect.fromLTWH(455.5, 0, 40, 669);
      final result = douAvailableRegion(area, [fold]);
      expect(result.overlaps(fold), isFalse);
      expect(result.width, 455.5);
      expect(
        douAvailableRegion(const Rect.fromLTWH(0, 0, 680, 430), []),
        const Rect.fromLTWH(0, 0, 680, 430),
      );
    },
  );

  testWidgets(
    'camera avoidance moves only intersecting control with hit test',
    (tester) async {
      tester.view.physicalSize = const Size(430, 626);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var pressed = 0;
      final editor = TextEditingController(text: '草稿');
      addTearDown(editor.dispose);
      Widget app(bool camera) => MaterialApp(
        builder: (context, child) => DouLayoutScope(
          data: DouLayoutData(
            enabled: true,
            regions: camera
                ? const [
                    DouReservedRegion(
                      id: 'camera',
                      kind: DouRegionKind.occlusion,
                      rect: Rect.fromLTWH(382, 0, 48, 48),
                    ),
                  ]
                : [],
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Stack(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: DouAvoidRegion(
                  child: SizedBox.square(
                    dimension: 48,
                    child: IconButton(
                      key: const Key('camera-action'),
                      onPressed: () => pressed++,
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.bottomLeft,
                child: DouAvoidRegion(
                  child: SizedBox(
                    width: 200,
                    child: TextField(controller: editor),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpWidget(app(false));
      await tester.pumpAndSettle();
      final original = tester.getRect(find.byKey(const Key('camera-action')));
      final state = tester.state(find.byType(EditableText));
      final editorRect = tester.getRect(find.byType(EditableText));
      await tester.pumpWidget(app(true));
      await tester.pumpAndSettle();
      final shifted = tester.getRect(find.byKey(const Key('camera-action')));
      expect(shifted.overlaps(const Rect.fromLTWH(382, 0, 48, 48)), isFalse);
      expect(tester.state(find.byType(EditableText)), same(state));
      expect(tester.getRect(find.byType(EditableText)), editorRect);
      await tester.tap(find.byKey(const Key('camera-action')));
      expect(pressed, 1);
      await tester.pumpWidget(app(false));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(const Key('camera-action'))), original);
      expect(tester.state(find.byType(EditableText)), same(state));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
