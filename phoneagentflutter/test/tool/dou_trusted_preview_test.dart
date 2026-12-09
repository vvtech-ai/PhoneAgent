import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/trusted_caller/presentation/pages/trusted_identity_credentials_page.dart';
import '../../tool/dou_trusted_preview.dart';

void main() {
  testWidgets(
    'trusted preview uses formal pages and isolated callback counts',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        const channel = MethodChannel('phone_agent/dou_layout');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'unwatch') return null;
          return {'qualification': 'unsupported', 'revision': 1};
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        await tester.pumpWidget(const DouTrustedPreviewApp());
        await tester.pumpAndSettle();
        expect(find.text('开始回调 0 次 · 退出回调 0 次'), findsOneWidget);
        await tester.tap(find.text('可信来电介绍（合成）'));
        await tester.pumpAndSettle();
        final start = find.byKey(const Key('trusted-introduction-start'));
        await tester.ensureVisible(start);
        await tester.pumpAndSettle();
        await tester.tap(start);
        await tester.pumpAndSettle();
        expect(find.text('开始回调 1 次 · 退出回调 0 次'), findsOneWidget);
        await tester.tap(find.text('可信身份凭证（合成）'));
        await tester.pumpAndSettle();
        final page = tester.widget<TrustedIdentityCredentialsPage>(
          find.byType(TrustedIdentityCredentialsPage),
        );
        expect(page.identity.eventId, 'synthetic-identity-preview');
        expect(page.identity.name, contains('MOCK'));
        final back = find.bySemanticsLabel('返回首页');
        await tester.ensureVisible(back);
        await tester.pumpAndSettle();
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(find.text('开始回调 1 次 · 退出回调 1 次'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      } finally {
        semantics.dispose();
      }
    },
  );
}
