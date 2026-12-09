import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/calls/data/secure_confirmation_billing_store.dart';
import 'package:phone_agent/features/calls/domain/confirmation_billing.dart';

Map<String, Object?> quote(String title, int first, int block, int balance) => {
  'modelId': 'published-model',
  'modelTitle': title,
  'availableBalance': balance,
  'price': {
    'firstMinutePoints': first,
    'firstPeriodDurationMs': 60000,
    'blockDurationSeconds': 6,
    'blockPoints': block,
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'published prices override all five model names without multiplying again',
    () {
      for (final (title, first, block) in [
        ('FishAudioDrama3', 150, 15),
        ('Qwen Audio 3.1', 120, 12),
        ('QwenOmniPlus', 180, 18),
        ('Seeduplex', 170, 17),
        ('Seeduplex V3', 190, 19),
      ]) {
        final snapshot = ConfirmationBillingSnapshot.fromJson(
          quote(title, first, block, 1000),
        );
        expect(snapshot.firstMinute, first, reason: title);
        expect(snapshot.sixSeconds, block, reason: title);
        final restored = ConfirmationBillingSnapshot.fromJson(
          jsonDecode(jsonEncode(snapshot.toJson())),
        );
        expect(restored.firstMinute, first);
        expect(restored.sixSeconds, block);
      }
    },
  );

  test(
    'insufficient and under-two-minute notices retain exact copy and priority',
    () {
      for (final (first, block) in [(150, 15), (120, 12)]) {
        ConfirmationBillingSnapshot card(int balance) =>
            ConfirmationBillingSnapshot.fromJson(
              quote('FishAudioDrama3', first, block, balance),
            );
        expect(card(first - 1).notices(1), ['当前积分不足以发起本次通话。请补充积分后再试。']);
        expect(card(first).notices(1), ['当前积分预计支持本次通话不足2分钟。']);
        expect(card(first + block * 10 - 1).notices(1), ['当前积分预计支持本次通话不足2分钟。']);
        expect(card(first + block * 10).notices(1), isEmpty);
        expect(card(first * 2 - 1).notices(2), [
          '多路积分不足',
          '当前积分不足以呼叫全部联系人。请减少联系人或补充积分后再试。',
        ]);
        expect(card(first * 2).notices(2), ['当前积分预计支持每通通话不足2分钟。']);
      }
    },
  );

  test('saved balance price and notice survive a price change and store recreation', () async {
    final request = ConfirmationBillingRequest('task', ['tool', 'stable']);
    final original = ConfirmationBillingSnapshot.fromJson(
      quote('FishAudioDrama3', 150, 15, 200),
    );
    final changed = ConfirmationBillingSnapshot.fromJson(
      quote('FishAudioDrama3', 180, 18, 10),
    );
    await SecureConfirmationBillingStore(scope: 'test|account')
        .resolve(request, original);
    final restored = await SecureConfirmationBillingStore(scope: 'test|account')
        .resolve(ConfirmationBillingRequest('task', ['stable']), changed);
    expect(restored.firstMinute, 150);
    expect(restored.availableBalance, 200);
    expect(restored.notices(1), ['当前积分预计支持本次通话不足2分钟。']);
    final next = await SecureConfirmationBillingStore(scope: 'test|account')
        .resolve(ConfirmationBillingRequest('task', ['new']), changed);
    expect(next.firstMinute, 180);
    expect(next.notices(1), ['当前积分不足以发起本次通话。请补充积分后再试。']);
  });

  test('old cards retain old model balance prices and notices', () {
    for (final (title, first) in [
      ('FishAudioDrama3', 100),
      ('Qwen Audio 3.1', 100),
      ('Seeduplex', 110),
      ('Seeduplex V3', 150),
    ]) {
      final old = ConfirmationBillingSnapshot.fromJson({
        'modelTitle': title,
        'availableBalance': first,
      });
      expect(old.firstMinute, first);
      expect(old.sixSeconds, first ~/ 10);
      expect(old.notices(1), ['当前积分预计支持本次通话不足2分钟。']);
    }
  });

  test('explicit broken numeric prices cannot masquerade as an old card', () {
    final broken = quote('FishAudioDrama3', 150, 15, 200)..['price'] = null;
    expect(
      () => ConfirmationBillingSnapshot.fromJson(broken),
      throwsFormatException,
    );
  });
  test(
    'nonstandard first period and blocks determine two-minute threshold',
    () {
      final raw = quote('renamed', 150, 17, 251);
      (raw['price'] as Map)['blockDurationSeconds'] = 9;
      final card = ConfirmationBillingSnapshot.fromJson(raw);
      expect(card.sixSeconds, 17);
      expect(card.blockLabel, '之后每 9 秒');
      expect(card.notices(1), ['当前积分预计支持本次通话不足2分钟。']);
      raw['availableBalance'] = 269; // 150 + ceil(60 / 9) * 17
      expect(ConfirmationBillingSnapshot.fromJson(raw).notices(1), isEmpty);
      (raw['price'] as Map)['firstPeriodDurationMs'] = 90000;
      raw['availableBalance'] = 218; // 150 + ceil(30 / 9) * 17
      expect(ConfirmationBillingSnapshot.fromJson(raw).notices(1), isEmpty);
    },
  );
}
