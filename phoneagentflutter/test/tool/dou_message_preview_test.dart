import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/conversation/presentation/pages/conversation_page.dart';
import '../../tool/dou_message_preview.dart';

void main() {
  testWidgets(
    'isolated entry uses actual host fallback and synthetic component ports',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 1000);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const DouMessagePreviewApp());
      await tester.pumpAndSettle();
      expect(find.byType(ConversationPage), findsOneWidget);
      expect(
        DouLayoutScope.dataOf(
          tester.element(find.byType(ConversationPage)),
        ).enabled,
        isFalse,
      ); // Missing native proof cannot grant DOU, even in the preview.
      expect(find.textContaining('MOCK · 合成端口'), findsOneWidget);
      expect(find.text('合成回执.csv'), findsOneWidget);
      expect(find.text('通话录音'), findsOneWidget);
      final option = find.byKey(const ValueKey('option:synthetic-options:0'));
      await tester.ensureVisible(option);
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(tester.widget<InkWell>(option).onTap, isNull);
      expect(find.text('合成选项甲'), findsWidgets);
      expect(find.textContaining('下载0 查看0 播放0 录音保存0'), findsOneWidget);
      final download = find.text('下载回执');
      await tester.ensureVisible(download);
      await tester.pumpAndSettle();
      await tester.tap(download);
      await tester.pump();
      expect(find.text('下载中'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      final view = find.text('查看');
      expect(view, findsOneWidget);
      await tester.tap(view);
      await tester.pumpAndSettle();
      expect(find.textContaining('下载1 查看1 播放0 录音保存0'), findsOneWidget);
      final playback = find.byKey(const ValueKey('recording-primary'));
      await tester.ensureVisible(playback);
      await tester.pumpAndSettle();
      await tester.tap(playback);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('播放1 录音保存0'), findsOneWidget);
      await tester.tap(playback);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
