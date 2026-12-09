import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/core/network/account_session.dart';
import 'package:phone_agent/features/speech_habits/data/habit_preview_cache.dart';
import 'package:phone_agent/features/speech_habits/presentation/controller/habit_providers.dart';

const _key = (
  phone: '13800000000',
  profile: 'v1',
  model: 'model',
  voice: 'voice',
  mode: 'AI',
);

HabitPreview _preview(String text) =>
    HabitPreview(text, Uint8List.fromList([1]), Uint8List.fromList([2]));

void main() {
  test('disposes the previous cache on a new login epoch', () async {
    final epoch = StateProvider<int>((_) => 1);
    final container = ProviderContainer(
      overrides: [
        habitOwnerProvider.overrideWithValue('same-account'),
        loginEpochProvider.overrideWith((ref) => ref.watch(epoch)),
      ],
    );
    addTearDown(container.dispose);
    final previous = container.read(habitPreviewCacheProvider);
    final first = _preview('上次登录');
    await previous.load(
      _key,
      isCurrent: () => true,
      generate: () async => first,
    );

    container.read(epoch.notifier).state++;
    final current = container.read(habitPreviewCacheProvider);
    expect(current, isNot(same(previous)));
    final next = _preview('本次登录');
    expect(
      await current.load(
        _key,
        isCurrent: () => true,
        generate: () async => next,
      ),
      same(next),
    );
  });

  test(
    'expires from successful generation and separates the voice selection',
    () async {
      var elapsed = Duration.zero;
      final cache = HabitPreviewCache(elapsed: () => elapsed);
      final previous = _preview('原句');
      final newVoice = _preview('新音色');
      Future<HabitPreview> load(HabitPreviewKey key, HabitPreview result) =>
          cache.load(key, isCurrent: () => true, generate: () async => result);

      expect(await load(_key, previous), same(previous));
      elapsed = const Duration(minutes: 29);
      expect(await load(_key, newVoice), same(previous));
      const differentVoice = (
        phone: '13800000000',
        profile: 'v1',
        model: 'model',
        voice: 'new',
        mode: 'AI',
      );
      expect(await load(differentVoice, newVoice), same(newVoice));
      elapsed = const Duration(minutes: 30);
      expect(await load(_key, newVoice), same(newVoice));
    },
  );

  test('coalesces requests and does not restore a deleted entry from a late response', () async {
    final cache = HabitPreviewCache();
    final started = Completer<void>();
    final response = Completer<HabitPreview>();
    final old = cache.load(
      _key,
      isCurrent: () => true,
      generate: () {
        started.complete();
        return response.future;
      },
    );
    await started.future;
    expect(
      cache.load(
        _key,
        isCurrent: () => true,
        generate: () async => throw StateError('should share the request'),
      ),
      same(old),
    );
    cache.invalidate(_key.phone);
    final late = expectLater(old, throwsA(ApiFailure.sessionChanged));
    response.complete(_preview('旧试听'));
    await late;
    final fresh = _preview('新试听');
    expect(
      await cache.load(
        _key,
        isCurrent: () => true,
        generate: () async => fresh,
      ),
      same(fresh),
    );
  });

  test('skips punctuation-only changes and retries at most once', () async {
    const previous = '你好，[平稳]明天可以吗？';
    var calls = 0;
    Future<Map<String, dynamic>> fetch() async {
      calls++;
      return {
        'text': '你好，[随和]明天可以吗！',
        'clips': [
          {'kind': 'tuned', 'mime': 'audio/mpeg', 'audio': 'AA=='},
          {'kind': 'plain', 'mime': 'audio/mpeg', 'audio': 'AA=='},
        ],
      };
    }

    await expectLater(
      HabitPreview.request(fetch, refreshFrom: previous, isCurrent: () => true),
      throwsA(ApiFailure.invalidResponse),
    );
    expect(calls, 2);
  });
}
