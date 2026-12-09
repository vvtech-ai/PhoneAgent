import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/keyboard_dismiss_surface.dart';

void main() {
  testWidgets('background yields to editing, buttons and a real list', (
    tester,
  ) async {
    var presses = 0;
    const blank = Key('blank');
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        builder: (_, child) => KeyboardDismissSurface(child: child!),
        home: Scaffold(
          body: Column(
            children: [
              const TextField(),
              const TextField(),
              FilledButton(
                onPressed: () {
                  presses++;
                },
                child: const Text('动作'),
              ),
              const SizedBox(key: blank, width: double.infinity, height: 100),
              Expanded(
                child: ListView(
                  controller: scroll,
                  children: const [SizedBox(height: 1600)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final field = find.byType(TextField).first;
    final blankPoint = tester.getCenter(find.byKey(blank));
    for (final dy in [0.0, -40.0, 40.0]) {
      await tester.enterText(field, '草稿');
      await tester.pump();
      if (dy == 0) {
        await tester.tapAt(blankPoint);
      } else {
        await tester.dragFrom(blankPoint, Offset(0, dy));
      }
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.text('草稿'), findsOneWidget);
    }
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.text('动作'));
    await tester.pumpAndSettle();
    expect(presses, 1);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.drag(find.text('动作'), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.drag(find.byType(ListView), const Offset(0, -130));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(find.byType(TextField).last, '第二项');
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.text('草稿'), findsOneWidget);
  });
}
