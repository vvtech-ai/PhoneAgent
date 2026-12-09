import 'package:flutter/semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/dou/dou_message_dock.dart';
import 'package:phone_agent/core/design/dou/dou_message_dock_scope.dart';

void main() {
  Future<void> mount(
    WidgetTester tester,
    Widget child,
    DouMessageDockController positions, {
    bool enabled = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 675);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DouLayoutScope(
            data: DouLayoutData(enabled: enabled),
            child: DouMessageDockScope(controller: positions, child: child),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'button-start horizontal drag moves group without tap; next tap is once',
    (tester) async {
      final positions = DouMessageDockController();
      addTearDown(positions.dispose);
      var calls = 0;
      await mount(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: DouMessageDock(
            identity: 'a',
            preferredWidth: 280,
            child: FilledButton(
              key: const Key('business'),
              onPressed: () => calls++,
              child: const Text('真实操作'),
            ),
          ),
        ),
        positions,
      );
      final business = find.byKey(const Key('business'));
      final original = tester.getRect(business);
      await tester.drag(business, const Offset(180, 5));
      await tester.pumpAndSettle();
      expect(tester.getRect(business).left, greaterThan(original.left + 300));
      expect(calls, 0);
      await tester.tap(business);
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'only same-row target blank double tap docks; margin and card do not',
    (tester) async {
      final positions = DouMessageDockController();
      addTearDown(positions.dispose);
      var calls = 0;
      await mount(
        tester,
        Column(
          children: [
            DouMessageDock(
              identity: 'a',
              preferredWidth: 260,
              child: SizedBox(
                height: 100,
                child: TextButton(
                  key: const Key('card'),
                  onPressed: () => calls++,
                  child: const Text('第一组'),
                ),
              ),
            ),
            const SizedBox(height: 30),
            const DouMessageDock(
              identity: 'b',
              preferredWidth: 260,
              child: SizedBox(height: 100, child: Text('第二组')),
            ),
          ],
        ),
        positions,
      );
      Future<void> twice(Offset point) async {
        await tester.tapAt(point);
        await tester.pump(const Duration(milliseconds: 70));
        await tester.tapAt(point);
        await tester.pumpAndSettle();
      }

      await twice(const Offset(800, 110));
      expect(positions.sideOf('a', DouMessageSide.left), DouMessageSide.left);
      await twice(const Offset(800, 45));
      expect(positions.sideOf('a', DouMessageSide.left), DouMessageSide.right);
      expect(positions.sideOf('b', DouMessageSide.left), DouMessageSide.left);
      expect(calls, 0);
      await twice(tester.getCenter(find.byKey(const Key('card'))));
      expect(positions.sideOf('a', DouMessageSide.left), DouMessageSide.right);
      expect(calls, 2);
    },
  );

  testWidgets('vertical reading and subthreshold motion do not change side', (
    tester,
  ) async {
    final positions = DouMessageDockController();
    addTearDown(positions.dispose);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await mount(
      tester,
      SingleChildScrollView(
        controller: scroll,
        child: Column(
          children: [
            const DouMessageDock(
              identity: 'a',
              preferredWidth: 280,
              child: SizedBox(height: 120, child: Text('组')),
            ),
            const SizedBox(height: 1500),
          ],
        ),
      ),
      positions,
    );
    await tester.drag(find.text('组'), const Offset(28, 0));
    await tester.pumpAndSettle();
    expect(positions.sideOf('a', DouMessageSide.left), DouMessageSide.left);
    await tester.drag(find.text('组'), const Offset(8, -100));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    expect(positions.sideOf('a', DouMessageSide.left), DouMessageSide.left);
  });

  testWidgets(
    'same child state and width survive side, modes, and owner reset',
    (tester) async {
      final positions = DouMessageDockController();
      addTearDown(positions.dispose);
      final input = TextEditingController(text: '草稿');
      addTearDown(input.dispose);
      await mount(
        tester,
        DouMessageDock(
          identity: ('session', 'a'),
          preferredWidth: 260,
          child: TextField(controller: input),
        ),
        positions,
      );
      final editor = tester.state(find.byType(EditableText));
      positions.move(('session', 'a'), DouMessageSide.right);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(TextField)).width, 260);
      for (final size in [
        const Size(720, 960),
        const Size(430, 626),
        const Size(960, 675),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(tester.state(find.byType(EditableText)), same(editor));
      }
      expect(
        positions.sideOf(('session', 'a'), DouMessageSide.left),
        DouMessageSide.right,
      );
      positions.resetOwner(('other-account', 'session'));
      await tester.pumpAndSettle();
      expect(
        positions.sideOf(('session', 'a'), DouMessageSide.left),
        DouMessageSide.left,
      );
      expect(tester.state(find.byType(EditableText)), same(editor));
    },
  );

  testWidgets('keyboard and semantic equivalents move presentation only', (
    tester,
  ) async {
    final positions = DouMessageDockController();
    addTearDown(positions.dispose);
    await mount(
      tester,
      const DouMessageDock(
        identity: 'a',
        preferredWidth: 280,
        child: SizedBox(height: 80, child: Text('消息')),
      ),
      positions,
    );
    final focus = tester
        .widget<Focus>(
          find
              .descendant(
                of: find.byType(DouMessageDock),
                matching: find.byType(Focus),
              )
              .first,
        )
        .focusNode!;
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(positions.sideOf('a', DouMessageSide.left), DouMessageSide.right);
    expect(find.bySemanticsLabel('消息布局'), findsOneWidget);
    final node = tester.getSemantics(find.bySemanticsLabel('消息布局'));
    node.owner!.performAction(
      node.id,
      SemanticsAction.customAction,
      CustomSemanticsAction.getIdentifier(
        const CustomSemanticsAction(label: '移到左侧'),
      ),
    );
    await tester.pumpAndSettle();
    expect(positions.sideOf('a', DouMessageSide.left), DouMessageSide.left);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'stale account and resize pointers cannot publish a dock decision',
    (tester) async {
      final positions = DouMessageDockController();
      addTearDown(positions.dispose);
      var calls = 0;
      await mount(
        tester,
        DouMessageDock(
          identity: 'same-id',
          preferredWidth: 260,
          child: TextButton(
            key: const Key('target'),
            onPressed: () => calls++,
            child: const Text('按钮'),
          ),
        ),
        positions,
      );
      final target = find.byKey(const Key('target'));
      final old = await tester.startGesture(tester.getCenter(target));
      await old.moveBy(const Offset(80, 0));
      await tester.pump();
      positions.resetOwner('new-account');
      await tester.pump();
      await old.up();
      await tester.pumpAndSettle();
      expect(
        positions.sideOf('same-id', DouMessageSide.left),
        DouMessageSide.left,
      );
      expect(calls, 0);
      final changing = await tester.startGesture(tester.getCenter(target));
      await changing.moveBy(const Offset(80, 0));
      await tester.pump();
      tester.view.physicalSize = const Size(720, 960);
      await tester.pump();
      await changing.up();
      tester.view.physicalSize = const Size(960, 675);
      await tester.pumpAndSettle();
      expect(
        positions.sideOf('same-id', DouMessageSide.left),
        DouMessageSide.left,
      );
      await tester.tap(target);
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('frozen drag threshold and ratio boundaries are explicit', (
    tester,
  ) async {
    final positions = DouMessageDockController();
    addTearDown(positions.dispose);
    await mount(
      tester,
      const DouMessageDock(
        identity: 'a',
        preferredWidth: 260,
        child: SizedBox(height: 80, child: Text('阈值')),
      ),
      positions,
    );
    Future<void> trace(Offset delta) async {
      final pointer = await tester.startGesture(
        tester.getCenter(find.text('阈值')),
      );
      await pointer.moveBy(delta);
      await pointer.up();
      await tester.pumpAndSettle();
    }

    await trace(const Offset(35, 0));
    expect(positions.sideOf('a', DouMessageSide.left), DouMessageSide.left);
    await trace(const Offset(40, 28));
    expect(positions.sideOf('a', DouMessageSide.left), DouMessageSide.left);
    await trace(const Offset(36, 24));
    expect(positions.sideOf('a', DouMessageSide.left), DouMessageSide.right);
  });
  testWidgets(
    'editing gestures and keyboard caret actions are not layout gestures',
    (tester) async {
      final positions = DouMessageDockController();
      addTearDown(positions.dispose);
      final input = TextEditingController(text: '正在编辑的长文本 ' * 15);
      addTearDown(input.dispose);
      await mount(
        tester,
        DouMessageDock(
          identity: 'editor',
          preferredWidth: 260,
          child: TextField(controller: input),
        ),
        positions,
      );
      await tester.tap(find.byType(TextField));
      final owner = tester.state(find.byType(EditableText));
      await tester.drag(find.byType(TextField), const Offset(100, 0));
      await tester.pumpAndSettle();
      expect(
        positions.sideOf('editor', DouMessageSide.left),
        DouMessageSide.left,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pump();
      expect(
        positions.sideOf('editor', DouMessageSide.left),
        DouMessageSide.left,
      );
      expect(tester.state(find.byType(EditableText)), same(owner));
      expect(input.text, '正在编辑的长文本 ' * 15);
      expect(tester.takeException(), isNull);
    },
  );
}
