import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_avoid_region.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/native_conversation_model_selector.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/native_task_submit_button.dart';

Widget _app(Widget child, List<DouReservedRegion> regions) => MaterialApp(
  home: Scaffold(
    body: DouLayoutScope(
      data: DouLayoutData(enabled: true, regions: regions),
      child: child,
    ),
  ),
);

void main() {
  testWidgets(
    'full-width adjacent cards reserve height and restore without replacing state',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 600);
      addTearDown(tester.view.reset);
      final controller = TextEditingController(text: '保留编辑');
      addTearDown(controller.dispose);
      var taps = 0;
      final content = SingleChildScrollView(
        child: Column(
          children: [
            DouAvoidRegion(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: Semantics(
                  label: '第一张',
                  button: true,
                  child: SizedBox(
                    key: const Key('first'),
                    width: double.infinity,
                    height: 80,
                    child: IgnorePointer(
                      child: TextField(controller: controller),
                    ),
                  ),
                ),
              ),
            ),
            const DouAvoidRegion(
              child: SizedBox(
                key: Key('second'),
                width: double.infinity,
                height: 80,
                child: Text('第二张'),
              ),
            ),
          ],
        ),
      );
      const region = DouReservedRegion(
        id: 'camera',
        kind: DouRegionKind.occlusion,
        rect: Rect.fromLTWH(0, 0, 320, 40),
      );
      await tester.pumpWidget(_app(content, const []));
      final editor = tester.state(find.byType(EditableText));
      for (final active in [true, false, true]) {
        await tester.pumpWidget(_app(content, active ? [region] : []));
        await tester.pumpAndSettle();
        final first = tester.getRect(find.byKey(const Key('first')));
        final second = tester.getRect(find.byKey(const Key('second')));
        expect(first.top, active ? 40 : 0);
        expect(first.bottom, lessThanOrEqualTo(second.top));
        expect(second.bottom, lessThanOrEqualTo(600));
        expect(tester.state(find.byType(EditableText)), same(editor));
        final semantics = tester.getSemantics(find.bySemanticsLabel('第一张'));
        expect(semantics.rect.height, 80);
        await tester.tapAt(Offset(300, first.top + 70));
        expect(tester.takeException(), isNull);
      }
      expect(taps, 3);
    },
  );

  testWidgets(
    'aligned card does not oscillate and moves its outer gesture/semantics unit',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 626);
      addTearDown(tester.view.reset);
      var selected = 0;
      await tester.pumpWidget(
        _app(
          Align(
            alignment: Alignment.bottomLeft,
            child: NativeConversationModelSelector(
              name: '当前模型',
              onPressed: () => selected++,
            ),
          ),
          const [
            DouReservedRegion(
              id: 'camera',
              kind: DouRegionKind.occlusion,
              rect: Rect.fromLTWH(0, 590, 430, 20),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final selector = find.bySemanticsLabel('通话模型：当前模型');
      final original = tester.getRect(selector);
      expect(original.bottom, lessThanOrEqualTo(590));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getRect(selector), original);
      }
      await tester.tap(selector);
      expect(selected, 1);
      // Bottom alignment has insufficient space below an obstruction; the host
      // must scroll the reserved flow space instead of painting outside bounds.
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('fixed submit control is protected at its growable flow group', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 600);
    addTearDown(tester.view.reset);
    var submits = 0;
    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: Column(
            children: [
              DouAvoidRegion(
                child: SizedBox(
                  height: 72,
                  child: Center(
                    child: NativeTaskSubmitButton(
                      canSend: true,
                      onSend: () => submits++,
                    ),
                  ),
                ),
              ),
              const Text('后续内容'),
            ],
          ),
        ),
        const [
          DouReservedRegion(
            id: 'camera',
            kind: DouRegionKind.occlusion,
            rect: Rect.fromLTWH(0, 0, 320, 40),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final send = find.byKey(const ValueKey('send-text'));
    expect(tester.getSize(send), const Size(40, 40));
    expect(tester.getRect(send).top, greaterThanOrEqualTo(40));
    await tester.tap(send);
    expect(submits, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'oversized card uses scroll extent and its moved action is reachable',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 600);
      addTearDown(tester.view.reset);
      var actions = 0;
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        _app(
          SingleChildScrollView(
            controller: scroll,
            child: Column(
              children: [
                DouAvoidRegion(
                  child: SizedBox(
                    width: double.infinity,
                    height: 620,
                    child: Column(
                      children: [
                        const Text('长卡片'),
                        const Spacer(),
                        TextButton(
                          key: const Key('long-card-action'),
                          onPressed: () => actions++,
                          child: const Text('原操作'),
                        ),
                      ],
                    ),
                  ),
                ),
                const Text('后续卡片'),
              ],
            ),
          ),
          const [
            DouReservedRegion(
              id: 'camera',
              kind: DouRegionKind.occlusion,
              rect: Rect.fromLTWH(0, 0, 320, 120),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final extent = scroll.position.maxScrollExtent;
      for (final fraction in [.33, .66, 1.0]) {
        scroll.jumpTo(extent * fraction);
        await tester.pumpAndSettle();
        expect(scroll.position.maxScrollExtent, extent);
      }
      final action = find.byKey(const Key('long-card-action'));
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      expect(tester.getRect(action).bottom, lessThanOrEqualTo(600));
      await tester.tap(action);
      expect(actions, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
