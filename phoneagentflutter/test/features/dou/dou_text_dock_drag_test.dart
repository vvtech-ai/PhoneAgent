import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/conversation_composer.dart';

Future<void> _pump(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(960, 675);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: TargetPlatform.iOS),
      builder: (context, child) => DouLayoutScope(
        data: const DouLayoutData(enabled: true),
        child: child!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ConversationComposer(
            voiceMode: false,
            canSend: true,
            modelName: '原模型',
            onToggle: () {},
            onSend: (_) => false,
            onNotice: (_) {},
            onModels: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('release snaps from the dragged position without jumping back', (
    tester,
  ) async {
    await _pump(tester);
    final field = find.byKey(const ValueKey('conversation-input'));
    final start = tester.getTopLeft(field).dx;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('dou-composer-dock'))),
    );
    await gesture.moveBy(const Offset(-140, 0));
    await gesture.moveBy(const Offset(-30, 0));
    await tester.pump();
    final dragged = tester.getTopLeft(field).dx;
    await gesture.up();
    await tester.pump();
    expect(tester.getTopLeft(field).dx, closeTo(dragged, 1));
    await tester.pump(const Duration(milliseconds: 90));
    expect(tester.getTopLeft(field).dx, greaterThan(dragged));
    expect(tester.getTopLeft(field).dx, lessThan(start));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(field).dx, closeTo(start, 1));
  });
  testWidgets(
    'input follows the finger before release without losing composing',
    (tester) async {
      await _pump(tester);
      final field = find.byKey(const ValueKey('conversation-input'));
      await tester.tap(field);
      final editor = tester.widget<TextField>(field);
      const value = TextEditingValue(
        text: '正在输入的中文',
        selection: TextSelection.collapsed(offset: 4),
        composing: TextRange(start: 2, end: 4),
      );
      editor.controller!.value = value;
      await tester.pump();
      final start = tester.getTopLeft(field).dx;
      final handle = find.byKey(const ValueKey('dou-composer-dock'));
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await gesture.moveBy(const Offset(-140, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
      expect(tester.getTopLeft(field).dx, lessThan(start - 90));
      expect(
        tester.widget<TextField>(field).controller,
        same(editor.controller),
      );
      expect(editor.controller!.value, value);
      expect(editor.focusNode!.hasFocus, isTrue);
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(field).dx, closeTo(start, 1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('release uses pointer landing side rather than drag direction', (
    tester,
  ) async {
    await _pump(tester);
    final handle = find.byKey(const ValueKey('dou-composer-dock'));
    await tester.tap(handle);
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('conversation-input'));
    final left = tester.getTopLeft(field).dx;
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await gesture.moveBy(const Offset(50, 0));
    await gesture.moveBy(const Offset(30, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(field).dx, closeTo(left, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('rotation cancels transient drag while keeping editor identity', (
    tester,
  ) async {
    await _pump(tester);
    final field = find.byKey(const ValueKey('conversation-input'));
    await tester.enterText(field, '保留草稿');
    final editor = tester.widget<TextField>(field);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('dou-composer-dock'))),
    );
    await gesture.moveBy(const Offset(-180, 0));
    await tester.pump();
    tester.view.physicalSize = const Size(720, 960);
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(960, 675);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller, same(editor.controller));
    expect(editor.controller!.text, '保留草稿');
    expect(tester.getTopLeft(field).dx, greaterThan(480));
    expect(tester.takeException(), isNull);
  });
}
