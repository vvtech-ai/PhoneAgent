import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phone_agent/app/confirmation_billing_providers.dart';
import 'package:phone_agent/features/calls/presentation/pages/confirmation_billing_route.dart';
import 'package:phone_agent/features/conversation/domain/conversation_live_messages.dart';
import 'package:phone_agent/features/conversation/domain/call_confirmation.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/calls/data/secure_confirmation_billing_store.dart';
import 'package:phone_agent/features/calls/domain/confirmation_billing.dart';
import 'package:phone_agent/features/call_models/domain/call_model_price.dart';

const price = CallModelPrice(
  firstMinutePoints: 150,
  firstPeriodDurationMs: 60000,
  blockDurationSeconds: 9,
  blockPoints: 17,
);
const quote = ConfirmationBillingSnapshot(
  modelId: 'drama',
  modelTitle: 'Drama3',
  availableBalance: 251,
  price: price,
);

void main() {
  test(
    'independent historical single request explicitly forbids current capture',
    () {
      final message = ConversationLiveMessages.confirmation('command', 'tool', {
        'targetName': '测试联系人',
        'phoneNumber': '100',
        'primaryGoal': '测试目标',
      })!;
      final request = ConfirmationBillingRequest.forMessage(
        'task',
        message,
        1,
        captureCurrent: false,
      );
      expect(request.captureCurrent, isFalse);
      expect(
        request.aliases,
        ConfirmationBillingRequest.forMessage('task', message, 1).aliases,
      );
    },
  );
  for (final missing in [true, false]) {
    testWidgets(
      'independent single card missing=$missing preserves history without fallback',
      (tester) async {
        final request = ConfirmationBillingRequest('task', [
          'history',
        ], captureCurrent: false);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              confirmationBillingProvider(request).overrideWith(
                (_) async => missing
                    ? const ConfirmationBillingSnapshot.missing()
                    : const ConfirmationBillingSnapshot(),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: ConfirmationBillingRoute(
                  request: request,
                  confirmation: CallConfirmation(
                    targetName: '测试联系人',
                    phoneNumber: '100',
                    primaryGoal: '测试目标',
                    summaryLines: [],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('100积分'), missing ? findsNothing : findsOneWidget);
        expect(find.text('10积分'), missing ? findsNothing : findsOneWidget);
        expect(find.text('接通后首分钟'), missing ? findsNothing : findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('independent snapshot persists schema2 full values and reads without capture', () async {
    const storage = FlutterSecureStorage();
    final request = ConfirmationBillingRequest('independent', [
      'tool',
      'stable',
    ]);
    final store = SecureConfirmationBillingStore(scope: 'isolated-review');
    await store.resolve(
      request,
      const ConfirmationBillingSnapshot(),
      capture: () async => quote,
    );
    final saved = await storage.readAll();
    expect(saved.length, 2);
    for (final json in saved.values) {
      final value = jsonDecode(json) as Map;
      expect(value['schema'], 2);
      expect(value['modelId'], 'drama');
      expect(value['availableBalance'], 251);
      expect(value['price'], price.toJson());
    }
    final restored =
        await SecureConfirmationBillingStore(scope: 'isolated-review').resolve(
          ConfirmationBillingRequest('independent', ['stable']),
          const ConfirmationBillingSnapshot(),
          capture: () => throw StateError('must not refresh historical quote'),
        );
    expect(restored.price!.blockPoints, 17);
    expect(restored.notices(1), ['当前积分预计支持本次通话不足2分钟。']);
    expect(await storage.readAll(), saved);
  });

  test(
    'independent snapshot schema1 is retained and never fetches current price',
    () async {
      const storage = FlutterSecureStorage();
      final request = ConfirmationBillingRequest('old', ['same']);
      final store = SecureConfirmationBillingStore(scope: 'isolated-review');
      await store.resolve(
        request,
        const ConfirmationBillingSnapshot(
          modelTitle: 'FishAudioDrama3',
          availableBalance: 150,
        ),
      );
      final before = await storage.readAll();
      final restored = await store.resolve(
        request,
        quote,
        capture: () => throw StateError('must not fetch'),
      );
      expect(restored.firstMinute, 100);
      expect(restored.sixSeconds, 10);
      expect(restored.price, isNull);
      expect(restored.notices(1), ['当前积分预计支持本次通话不足2分钟。']);
      expect(await storage.readAll(), before);
    },
  );

  test('independent snapshot missing nonpending history and corrupt schema2 never capture current price', () async {
    const storage = FlutterSecureStorage();
    final store = SecureConfirmationBillingStore(scope: 'isolated-review');
    final empty = await store.resolve(
      ConfirmationBillingRequest('closed', ['old'], captureCurrent: false),
      quote,
      capture: () => throw StateError('must not fetch'),
    );
    expect(empty.modelTitle, isNull);
    expect(empty.hasSnapshot, isFalse);
    expect(await storage.readAll(), isEmpty);
    final request = ConfirmationBillingRequest('corrupt', ['tool']);
    await store.resolve(request, quote);
    final values = await storage.readAll();
    final raw = jsonDecode(values.values.single) as Map;
    raw.remove('price');
    await storage.write(key: values.keys.single, value: jsonEncode(raw));
    await expectLater(
      store.resolve(
        request,
        quote,
        capture: () => throw StateError('must not fetch'),
      ),
      throwsFormatException,
    );
  });
}
