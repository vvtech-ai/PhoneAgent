import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/voice_clone/data/question_audio_cache.dart';

void main() {
  late Directory root;
  late QuestionAudioCache cache;
  final endpoint = Uri.parse('wss://runtime.example/tts');
  String key(String text, {String model = 'model', String voice = 'voice'}) =>
      QuestionAudioCache.key(endpoint, text, model, voice);
  final audio = Uint8List.fromList(List.generate(64, (index) => index));

  setUp(() async {
    root = await Directory.systemTemp.createTemp('question-audio-cache-');
    addTearDown(() => root.delete(recursive: true));
    cache = QuestionAudioCache(() async => root, capacityBytes: 288);
  });

  Future<void> save(String key, {bool publish = true, Uint8List? bytes}) async {
    final write = (await cache.begin(key))!;
    write.append(bytes ?? audio);
    await write.finish(publish: publish);
  }

  File file(String key) => File('${root.path}/$key.pcm');

  test(
    'reopening uses the original PCM and the full configuration key',
    () async {
      final original = key('题目');
      await save(original);
      final reopened = QuestionAudioCache(() async => root);
      final hit = (await reopened.open(original))!;
      final bytes = await hit.read().expand((chunk) => chunk).toList();
      hit.close();
      expect(bytes, audio);
      expect(await reopened.open(key('另一题')), isNull);
      expect(await reopened.open(key('题目', voice: 'new')), isNull);
      expect(await reopened.open(key('题目', model: 'new')), isNull);
    },
  );

  test(
    'evicts the oldest unleased audio and includes staging in capacity',
    () async {
      final first = key('first'),
          playing = key('playing'),
          recent = key('recent');
      await save(first);
      await save(playing);
      await save(recent);
      final lease = (await cache.open(playing))!;
      addTearDown(lease.close);
      await file(playing).setLastModified(DateTime.utc(2024, 1, 1));
      await file(first).setLastModified(DateTime.utc(2024, 1, 2));
      await file(recent).setLastModified(DateTime.utc(2024, 1, 3));
      final added = key('added');
      final write = (await cache.begin(added))!;
      write.append(audio);
      await write.finish(publish: true);

      expect(await file(first).exists(), isFalse);
      expect(await file(playing).exists(), isTrue);
      expect(await file(recent).exists(), isTrue);
      expect(await file(added).exists(), isTrue);
      final sizes = await root
          .list()
          .where((item) => item is File)
          .cast<File>()
          .asyncMap((item) => item.length())
          .toList();
      expect(sizes.reduce((a, b) => a + b), cache.capacityBytes);
    },
  );

  test('discards cancelled, corrupted and over-capacity entries', () async {
    final interrupted = key('interrupted'), large = key('large');
    await save(interrupted, publish: false);
    await save(large, bytes: Uint8List(290));
    expect(await cache.open(interrupted), isNull);
    expect(await cache.open(large), isNull);

    final corrupted = key('corrupted');
    await save(corrupted);
    final bytes = await file(corrupted).readAsBytes();
    bytes[0] ^= 1;
    await file(corrupted).writeAsBytes(bytes);
    expect(await cache.open(corrupted), isNull);
    expect(await file(corrupted).exists(), isFalse);

    final partial = File('${root.path}/pending.pcm.tmp');
    await partial.writeAsBytes(audio);
    await save(key('after restart'));
    expect(await partial.exists(), isFalse);
  });

  test('storage failure is a cache miss', () async {
    final invalidDirectory = await File('${root.path}/file').create();
    final unavailable = QuestionAudioCache(
      () async => Directory(invalidDirectory.path),
    );
    expect(await unavailable.open(key('题目')), isNull);
    expect(await unavailable.begin(key('题目')), isNull);
  });
}
