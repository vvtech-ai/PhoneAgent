import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/native_tooltip_semantics.dart';

void main() {
  testWidgets('hidden icon tooltip keeps reader metadata and original action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: TooltipVisibility(
            visible: false,
            child: Scaffold(
              body: NativeTooltipSemantics(
                child: IconButton(
                  tooltip: '关闭当前页面',
                  icon: const Icon(Icons.close),
                  onPressed: () => calls++,
                ),
              ),
            ),
          ),
        ),
      );
      final button = find.byType(IconButton);
      expect(tester.getSemantics(button).getSemanticsData().tooltip, '关闭当前页面');
      final gesture = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('关闭当前页面'), findsNothing);
      await gesture.cancel();
      await tester.pump();
      await tester.tap(button);
      expect(calls, 1);
      expect(tester.widget<IconButton>(button).tooltip, '关闭当前页面');
    } finally {
      semantics.dispose();
    }
  });

  for (final exclude in [false, true]) {
    testWidgets('rich tooltip preserves original exclusion=$exclude', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: TooltipVisibility(
              visible: false,
              child: Scaffold(
                body: NativeTooltipSemantics(
                  child: Tooltip(
                    richMessage: const TextSpan(text: '任务说明'),
                    excludeFromSemantics: exclude,
                    child: TextButton(
                      onPressed: () {},
                      child: const Text('操作'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final data = tester
            .getSemantics(find.byType(NativeTooltipSemantics))
            .getSemanticsData();
        expect(data.tooltip, exclude ? '' : '任务说明');
        expect(find.text('任务说明'), findsNothing);
      } finally {
        semantics.dispose();
      }
    });
  }
}
