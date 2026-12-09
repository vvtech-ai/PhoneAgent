import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/startup_privacy_gate.dart';
import 'package:phone_agent/features/auth/domain/legal_document_port.dart';

class _Documents implements LegalDocumentPort {
  final opened = <LegalDocument>[];

  @override
  Future<void> open(LegalDocument document) async => opened.add(document);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(
    () => messenger.setMockMethodCallHandler(startupPrivacyChannel, null),
  );

  test('only a valid native installation record skips the gate', () async {
    messenger.setMockMethodCallHandler(startupPrivacyChannel, (call) async {
      expect(call.method, 'accepted');
      return true;
    });
    expect(await hasStartupPrivacyConsent(), isTrue);
    messenger.setMockMethodCallHandler(
      startupPrivacyChannel,
      (call) async => false,
    );
    expect(await hasStartupPrivacyConsent(), isFalse);
    messenger.setMockMethodCallHandler(startupPrivacyChannel, (call) async {
      throw PlatformException(code: 'unavailable');
    });
    expect(await hasStartupPrivacyConsent(), isFalse);
  });

  testWidgets(
    'agreement links leave the business unmounted until consent is saved',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(340, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final documents = _Documents();
      final write = Completer<void>();
      var writes = 0;
      var starts = 0;
      messenger.setMockMethodCallHandler(startupPrivacyChannel, (call) {
        expect(call.method, 'accept');
        writes++;
        return write.future;
      });
      await tester.pumpWidget(
        StartupPrivacyGate(
          documents: documents,
          startBusiness: () async {
            starts++;
            return const MaterialApp(home: Text('Business root'));
          },
        ),
      );

      expect(find.text('您的数据与隐私'), findsOneWidget);
      final decline = find.text('不同意并退出');
      final accept = find.widgetWithText(TextButton, '同意并继续');
      final note = find.text('点击同意并继续，表示您同意按照上述说明向相关服务商提供信息。');
      expect(decline.hitTestable(), findsOneWidget);
      final footer = [
        for (final item in [note, accept, decline]) tester.getRect(item),
      ];
      for (final label in ['《隐私政策》', '《用户协议》']) {
        final link = find.text(label);
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        await tester.tap(link);
        await tester.pump();
      }
      expect(documents.opened, [
        LegalDocument.privacyPolicy,
        LegalDocument.userAgreement,
      ]);
      expect(find.text('您的数据与隐私').hitTestable(), findsNothing);
      expect([
        for (final item in [note, accept, decline]) tester.getRect(item),
      ], footer);
      expect(writes, 0);
      expect(starts, 0);
      expect(find.text('Business root'), findsNothing);

      await tester.ensureVisible(accept);
      await tester.pumpAndSettle();
      await tester.tap(accept);
      await tester.pump();
      expect(tester.widget<TextButton>(accept).onPressed, isNull);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '不同意并退出'))
            .onPressed,
        isNull,
      );
      expect(writes, 1);
      expect(starts, 0);

      write.complete();
      await tester.pumpAndSettle();
      expect(starts, 1);
      expect(find.text('Business root'), findsOneWidget);
    },
  );

  testWidgets('declining requests exit without consent or business startup', (
    tester,
  ) async {
    var exits = 0;
    var starts = 0;
    messenger.setMockMethodCallHandler(startupPrivacyChannel, (call) async {
      expect(call.method, 'decline');
      exits++;
      return null;
    });
    await tester.pumpWidget(
      StartupPrivacyGate(
        startBusiness: () async {
          starts++;
          return const MaterialApp(home: Text('Business root'));
        },
      ),
    );
    final decline = find.widgetWithText(TextButton, '不同意并退出');
    await tester.tap(decline);
    await tester.pumpAndSettle();
    expect(exits, 1);
    expect(starts, 0);
    expect(tester.widget<TextButton>(decline).onPressed, isNull);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, '同意并继续'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a stored consent can be recovered when the app resumes', (
    tester,
  ) async {
    var accepted = false;
    var starts = 0;
    messenger.setMockMethodCallHandler(startupPrivacyChannel, (call) async {
      expect(call.method, 'accepted');
      return accepted;
    });
    await tester.pumpWidget(
      StartupPrivacyGate(
        startBusiness: () async {
          starts++;
          return const MaterialApp(home: Text('Business root'));
        },
      ),
    );

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('您的数据与隐私'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(starts, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    accepted = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(starts, 1);
    expect(find.text('Business root'), findsOneWidget);
  });

  testWidgets('consent write failure leaves the gate available for retry', (
    tester,
  ) async {
    var writes = 0;
    messenger.setMockMethodCallHandler(startupPrivacyChannel, (call) async {
      if (++writes == 1) throw PlatformException(code: 'unavailable');
      return null;
    });
    await tester.pumpWidget(
      StartupPrivacyGate(
        startBusiness: () async =>
            const MaterialApp(home: Text('Business root')),
      ),
    );
    final accept = find.widgetWithText(TextButton, '同意并继续');
    await tester.ensureVisible(accept);
    await tester.pumpAndSettle();
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(find.text('暂时无法继续，请稍后重试'), findsOneWidget);
    expect(find.text('Business root'), findsNothing);
    expect(tester.widget<TextButton>(accept).onPressed, isNotNull);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(find.text('Business root'), findsOneWidget);
  });
}
