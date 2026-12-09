import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/settings/presentation/pages/settings_page.dart';

void main() {
  for (final developer in [false, true]) {
    testWidgets('settings has no temporary UI entry, developer=$developer', (
      tester,
    ) async {
      final actions = <SettingsDestination>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsPage(
              developer: developer,
              modelSummary: '模型',
              originalSummary: '关闭',
              onOpen: actions.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.text('UI预览'), findsNothing);
      expect(find.textContaining('查看通话与实时翻译页面效果'), findsNothing);
      final logout = find.byKey(const Key('settings-logout'));
      await tester.ensureVisible(logout);
      await tester.pumpAndSettle();
      await tester.tap(logout);
      expect(actions, [SettingsDestination.logout]);
      expect(tester.takeException(), isNull);
    });
  }
}
