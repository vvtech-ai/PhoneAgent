import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/audio/audio_playback_focus.dart';
import 'package:phone_agent/core/audio/pcm_capture.dart';
import 'package:phone_agent/core/audio/pcm_playback_queue.dart';
import 'package:phone_agent/features/conversation/data/voice/task_tts_playback.dart';
import 'package:phone_agent/features/conversation/data/voice/task_tts_session.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_preview_player.dart';
import 'package:phone_agent/features/voice_clone/data/chat_clone_media.dart';
import 'package:phone_agent/features/voice_clone/data/local_chat_clone_recordings.dart';

import '../../core/audio/pcm_output_fake.dart';

class _Capture implements PcmCapture {
  _Capture(
    this.remaining, {
    this.sample = 0,
    this.stationary = false,
    this.samplesPerSign = 40,
  });
  final bool stationary;
  final int sample, samplesPerSign;
  int remaining, stops = 0;
  final done = Completer<void>();
  @override
  Future<void> start() async {}
  @override
  Future<Uint8List?> read() async {
    if (remaining > 0) {
      final count = remaining > 640 ? 640 : remaining;
      remaining -= count;
      final audio = Uint8List(count);
      final pcm = ByteData.sublistView(audio);
      for (var i = 0; i < count; i += 2) {
        pcm.setInt16(
          i,
          stationary || (i ~/ (samplesPerSign * 2)).isEven ? sample : -sample,
          Endian.little,
        );
      }
      return audio;
    }
    await done.future;
    return null;
  }

  @override
  Future<void> stop() async {
    stops++;
    if (!done.isCompleted) done.complete();
  }
}

class _InterruptedCapture extends _Capture {
  _InterruptedCapture() : super(0);
  @override
  Future<Uint8List?> read() async => throw StateError('interrupted');
}

class _SoftPlayback implements TaskTtsPlayback {
  @override
  bool get softTimeout => true;
  @override
  int get audioBytes => 640;
  @override
  Future<PcmPlaybackPhase> get finished async => PcmPlaybackPhase.drained;
  @override
  Future<void> start(
    Uri endpoint, {
    required String text,
    required String speaker,
  }) async {}
  @override
  Future<void> cancel() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Preview implements ClonePreviewPlayer {
  @override
  Future<void> play(Uint8List wav) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> close() async {}
}

void main() {
  late Directory root;
  late LocalChatCloneRecordings store;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('chat-clone-test-');
    store = LocalChatCloneRecordings(root: root, accountId: 'user/A');
    await store.clearPrevious();
  });
  tearDown(() async => root.delete(recursive: true));

  test(
    'cached playback bounds read-ahead and cancels a blocked reader',
    () async {
      final output = PcmOutputFake();
      final playback = TaskTtsPlayback(
        tts: TaskTtsSession(),
        output: output,
        focus: AudioPlaybackFocus(),
        isCurrent: () => true,
      );
      var reads = 0;
      var closed = false;
      Stream<Uint8List> chunks() async* {
        try {
          for (var index = 0; index < 50; index++) {
            reads++;
            yield Uint8List(32 * 1024);
          }
        } finally {
          closed = true;
        }
      }

      final playing = playback.playCached(chunks());
      await pumpEventQueue();
      expect(reads, inInclusiveRange(3, 5));
      expect(playback.playback.queuedBytes, lessThan(160 * 1024));
      expect(closed, isFalse);
      expect(output.pending, isNotEmpty);
      await playback.cancel();
      await playing;
      expect(closed, isTrue);
      expect(await playback.finished, PcmPlaybackPhase.cancelled);
    },
  );

  test(
    'waveform and voiced duration use captured PCM, not held time',
    () async {
      for (final sample in [0, 320]) {
        final capture = _Capture(160002, sample: sample);
        final levels = <double>[];
        final recorder = ChatCloneRecorder(
          createCapture: () => capture,
          recordings: store,
          onLevel: levels.add,
        );
        await recorder.startRecording('q1');
        await pumpEventQueue();
        final clip = await recorder.finishRecording();
        expect(clip.durationMs, 5000);
        expect(clip.effectiveVoiceMs, sample == 0 ? 0 : 5001);
        expect(levels.any((level) => level > 0), sample != 0);
        await recorder.cancelRecording();
      }
    },
  );

  test(
    'recording energy with rapid sign changes still counts toward five seconds',
    () async {
      final capture = _Capture(192000, sample: 320, samplesPerSign: 3);
      final recorder = ChatCloneRecorder(
        createCapture: () => capture,
        recordings: store,
      );
      await recorder.startRecording('q1');
      await pumpEventQueue();
      final clip = await recorder.finishRecording();
      expect(clip.durationMs, 6000);
      expect(clip.effectiveVoiceMs, 6000);
      expect(clip.validProfessional, isTrue);
      await recorder.cancelRecording();
    },
  );

  test('constant PCM offset does not count as voiced time', () async {
    final capture = _Capture(170000, sample: 320, stationary: true);
    final recorder = ChatCloneRecorder(
      createCapture: () => capture,
      recordings: store,
    );
    await recorder.startRecording('q1');
    await pumpEventQueue();
    final clip = await recorder.finishRecording();
    expect(clip.durationMs, greaterThan(5000));
    expect(clip.effectiveVoiceMs, 0);
    await recorder.cancelRecording();
  });

  test('disk draft restores frozen bank and surviving clips', () async {
    final bank = ChatCloneQuestionBank(
      id: 'bank-old',
      version: 'v1',
      questions: List.generate(
        8,
        (i) => ChatCloneQuestion(id: 'q$i', text: '问题 $i'),
      ),
    );
    await store.saveBank(bank);
    final first = await store.stage(
      'q0',
      Uint8List(192000),
      effectiveVoiceMs: 5800,
    );
    final missing = await store.stage(
      'q1',
      Uint8List(192000),
      effectiveVoiceMs: 5700,
    );
    for (final clip in [first, missing]) {
      await store.saveClip(clip);
    }
    await File(missing.path).delete();
    final reopened = LocalChatCloneRecordings(root: root, accountId: 'user/A');
    final draft = (await reopened.restoreDraft())!;
    expect(draft.bank.id, 'bank-old');
    expect(draft.bank.version, 'v1');
    expect(draft.clips.map((clip) => clip.questionId), ['q0']);
    final other = LocalChatCloneRecordings(root: root, accountId: 'user/B');
    expect(await other.restoreDraft(), isNull);
  });

  test('native read interruption immediately releases microphone and reports pause', () async {
    final capture = _InterruptedCapture();
    final interrupted = Completer<void>();
    final recorder = ChatCloneRecorder(
      createCapture: () => capture,
      recordings: store,
      onInterrupted: () {
        if (!interrupted.isCompleted) interrupted.complete();
      },
    );
    await recorder.startRecording('q');
    await interrupted.future;
    expect(capture.stops, greaterThan(0));
    await recorder.cancelRecording();
  });

  test(
    'partial PCM drained by soft timeout never opens recording gate',
    () async {
      final media = ChatCloneMedia(
        createPlayback: () async => _SoftPlayback(),
        promptConfiguration: () async => (
          endpoint: Uri.parse('wss://example.test/tts'),
          modelId: 'test',
          speaker: 'fixture',
        ),
        preview: _Preview(),
        recordings: store,
      );
      await expectLater(
        media.playQuestion(const ChatCloneQuestion(id: 'q', text: '问题')),
        throwsA(isA<ChatCloneFailure>()),
      );
      await media.stopPlayback();
    },
  );

  test(
    'WAV records actual samples and atomically saves relative manifest',
    () async {
      final clip = await store.stage('q1', Uint8List(160000));
      expect(clip.durationMs, 5000);
      await store.saveClip(clip);
      final wav = await store.readClip(clip);
      expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
      expect(ByteData.sublistView(wav).getUint32(24, Endian.little), 16000);
      expect(ByteData.sublistView(wav).getUint16(22, Endian.little), 1);
      final manifest = await File(
        '${File(clip.path).parent.path}/manifest.json',
      ).readAsString();
      expect(manifest, contains('pcm_s16le'));
      expect(manifest, isNot(contains(root.path)));
      await store.discardClip(clip);
      expect(await File(clip.path).exists(), isTrue);
    },
  );

  test(
    'discarding an unsuccessful retake deletes only the new staged file',
    () async {
      final original = await store.stage('q1', Uint8List(160000));
      await store.saveClip(original);
      final retake = await store.stage('q1', Uint8List(32000));
      await store.discardClip(retake);
      expect(await File(retake.path).exists(), false);
      expect(await File(original.path).exists(), true);
      final replacement = await store.stage('q1', Uint8List(192000));
      await store.saveClip(replacement);
      await store.discardClip(replacement);
      expect(await File(replacement.path).exists(), true);
      final manifest = await File(
        '${File(original.path).parent.path}/manifest.json',
      ).readAsString();
      expect(manifest, contains(File(replacement.path).uri.pathSegments.last));
      expect(
        manifest,
        isNot(contains(File(original.path).uri.pathSegments.last)),
      );
    },
  );

  test(
    'new start clears only feature recordings of the same account',
    () async {
      final first = await store.stage('q1', Uint8List(160000));
      final other = LocalChatCloneRecordings(root: root, accountId: 'user/B');
      await other.clearPrevious();
      final second = await other.stage('q1', Uint8List(160000));
      final unrelated = File('${root.path}/call-recording.wav');
      await unrelated.writeAsString('preserve');
      await store.clearPrevious();
      expect(await File(first.path).exists(), isFalse);
      expect(await File(second.path).exists(), isTrue);
      expect(await unrelated.readAsString(), 'preserve');
    },
  );

  test('recorder caps PCM to exactly sixty seconds before storing', () async {
    final capture = _Capture(1920640);
    final recorder = ChatCloneRecorder(
      createCapture: () => capture,
      recordings: store,
    );
    await recorder.startRecording('q1');
    while (capture.stops == 0) {
      await Future<void>.delayed(Duration.zero);
    }
    final clip = await recorder.finishRecording();
    expect(clip.durationMs, 60000);
    expect((await store.readClip(clip)).length, 1920044);
    expect(capture.remaining, 640);
  });

  test('short recording does not accumulate into next recording', () async {
    var capture = _Capture(32000);
    final recorder = ChatCloneRecorder(
      createCapture: () => capture,
      recordings: store,
    );
    await recorder.startRecording('q1');
    while (capture.remaining != 0) {
      await Future<void>.delayed(Duration.zero);
    }
    final short = await recorder.finishRecording();
    expect(short.durationMs, 1000);
    await recorder.cancelRecording();
    expect(await File(short.path).exists(), isFalse);
    capture = _Capture(160000);
    await recorder.startRecording('q1');
    while (capture.remaining != 0) {
      await Future<void>.delayed(Duration.zero);
    }
    final valid = await recorder.finishRecording();
    expect(valid.durationMs, 5000);
  });
}
