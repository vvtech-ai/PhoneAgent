import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_ports.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/chat_clone_controller.dart';

void main() {
  test(
    'recording remains disabled until actual question playback completes',
    () async {
      final f = Fixture()..playback = Completer<void>();
      final c = f.controller();
      final start = c.start();
      await pumpEventQueue();
      expect(c.state.phase, ChatClonePhase.speaking);
      await c.beginHold();
      expect(f.starts, 0);
      f.playback!.complete();
      await start;
      expect(c.state.phase, ChatClonePhase.ready);
      expect(f.events.take(3), ['stopPlayback', 'clear', 'load']);
      await c.close();
      c.dispose();
    },
  );

  for (final ms in [4999, 5000, 59999, 60000, 60001]) {
    test(
      'actual media duration $ms controls eligibility, not UI timer',
      () async {
        final f = Fixture()..duration = ms;
        final c = f.controller();
        await c.start();
        await c.beginHold();
        await c.endHold();
        expect(c.state.clips.length, ms >= 5000 && ms <= 60000 ? 1 : 0);
        expect(c.state.questionIndex, ms >= 5000 && ms <= 60000 ? 1 : 0);
        await c.close();
        c.dispose();
      },
    );
  }

  test(
    'short attempts do not accumulate and successful answers preserve order',
    () async {
      final f = Fixture()..duration = 1500;
      final c = f.controller();
      await c.start();
      for (var i = 0; i < 3; i++) {
        await c.beginHold();
        await c.endHold();
      }
      expect(c.state.clips, isEmpty);
      f.duration = 5001;
      await c.beginHold();
      await c.endHold();
      expect(c.state.question?.id, 'q2');
      await c.beginHold();
      await c.endHold();
      expect(c.state.phase, ChatClonePhase.review);
      expect(c.state.clips.map((x) => x.questionId), ['q1', 'q2']);
      expect(f.generates, 0);
      await c.submit();
      expect(f.generates, 1);
      expect(c.state.phase, ChatClonePhase.succeeded);
      await c.close();
      c.dispose();
    },
  );

  test(
    'release during permission does not start recording after late grant',
    () async {
      final f = Fixture()..permission = Completer<bool>();
      final c = f.controller();
      await c.start();
      final holding = c.beginHold();
      await c.endHold();
      f.permission!.complete(true);
      await holding;
      expect(f.starts, 0);
      expect(c.state.phase, ChatClonePhase.ready);
      await c.close();
      c.dispose();
    },
  );

  test('save failure cannot advance or submit incomplete clips', () async {
    final f = Fixture()..saveFailure = true;
    final c = f.controller();
    await c.start();
    await c.beginHold();
    await c.endHold();
    expect(c.state.phase, ChatClonePhase.ready);
    expect(c.state.questionIndex, 0);
    await c.submit();
    expect(f.generates, 0);
    await c.close();
    c.dispose();
  });

  test(
    'pause invalidates late playback and resume replays same question',
    () async {
      final f = Fixture()..playback = Completer<void>();
      final c = f.controller();
      final start = c.start();
      await pumpEventQueue();
      await c.pause();
      f.playback!.complete();
      await start;
      expect(c.state.phase, ChatClonePhase.paused);
      f.playback = null;
      await c.resume();
      expect(c.state.phase, ChatClonePhase.ready);
      expect(c.state.question?.id, 'q1');
      await c.close();
      c.dispose();
    },
  );

  test(
    'account invalidation prevents late question snapshot publication',
    () async {
      final f = Fixture()..loading = Completer<ChatCloneQuestionBank>();
      final c = f.controller();
      final start = c.start();
      await pumpEventQueue();
      f.current = false;
      f.loading!.complete(f.bank);
      await start;
      expect(c.state.bank, isNull);
      await c.close();
      c.dispose();
    },
  );

  test(
    'professional answers require one recording longer than five seconds',
    () async {
      final f = Fixture()
        ..duration = 4999
        ..effectiveVoiceMs = 1200;
      final c = f.controller(professional: true);
      await c.start();
      for (final duration in [4999, 5000]) {
        f.duration = duration;
        await c.beginHold();
        await c.endHold();
        expect(c.state.questionIndex, 0);
        expect(c.state.elapsedMs, 0);
        expect(c.state.clips, isEmpty);
      }
      f.duration = 5001;
      await c.beginHold();
      await c.endHold();
      expect(c.state.questionIndex, 1);
      expect(f.saves, 1);
      await c.close();
      expect(f.discards, 0);
      c.dispose();
    },
  );

  test('professional comparison waits for release and discards each rejected or failed clip', () async {
    final f = Fixture()..duration = 5001;
    final compared = <ChatCloneClip>[];
    final c = f.controller(
      professional: true,
      compare: (clip) async {
        compared.add(clip);
        if (compared.length == 1) throw StateError('temporary failure');
        return compared.length == 2 ? null : 'proof';
      },
    );
    await c.start();
    await c.beginHold();
    expect(compared, isEmpty);
    await c.endHold();
    expect(c.state.voiceprintUnavailable, isTrue);
    expect(c.state.questionIndex, 0);
    expect(f.saves, 0);
    await c.beginHold();
    await c.endHold();
    expect(identical(compared[0], compared[1]), isFalse);
    expect(c.state.voiceprintRejected, isTrue);
    expect(c.state.questionIndex, 0);
    expect(c.state.elapsedMs, 0);
    await c.beginHold();
    await c.endHold();
    expect(c.state.questionIndex, 1);
    expect(c.state.clips.single.comparisonProof, 'proof');
    await c.close();
    c.dispose();
  });

  test(
    'professional draft resumes the first gap without dropping later clips',
    () async {
      final f = Fixture();
      f.draft = ChatCloneDraft(f.bank, const [
        ChatCloneClip(
          questionId: 'q2',
          path: 'saved.wav',
          durationMs: 6010,
          effectiveVoiceMs: 5400,
        ),
      ]);
      f.duration = 6000;
      f.effectiveVoiceMs = 5600;
      final c = f.controller(professional: true);
      await c.restore();
      expect(c.state.phase, ChatClonePhase.paused);
      expect(c.state.question?.id, 'q1');
      await c.resume();
      await c.beginHold();
      await c.endHold();
      expect(c.state.phase, ChatClonePhase.review);
      expect(c.state.clips.map((clip) => clip.path), ['q1.wav', 'saved.wav']);
      await c.close();
      c.dispose();
    },
  );

  test('simultaneous release saves and advances only once', () async {
    final f = Fixture()..finishing = Completer<ChatCloneClip>();
    final c = f.controller();
    await c.start();
    await c.beginHold();
    final first = c.endHold();
    await c.endHold();
    f.finishing!.complete(
      const ChatCloneClip(questionId: 'q1', path: 'q1.wav', durationMs: 60000),
    );
    await first;
    expect(f.finishes, 1);
    expect(f.saves, 1);
    expect(c.state.questionIndex, 1);
    await c.close();
    c.dispose();
  });

  test(
    'failed recorder cleanup blocks recording until cleanup succeeds',
    () async {
      final f = Fixture()
        ..saveFailure = true
        ..cancelFailure = true;
      final c = f.controller();
      await c.start();
      await c.beginHold();
      await c.endHold();
      expect(c.state.phase, ChatClonePhase.paused);
      await c.beginHold();
      expect(f.starts, 1);
      await c.resume();
      expect(c.state.phase, ChatClonePhase.paused);
      f.cancelFailure = false;
      await c.resume();
      expect(c.state.phase, ChatClonePhase.ready);
      await c.close();
      c.dispose();
    },
  );

  test('close releases capture despite playback failure and supports cleanup retry', () async {
    final f = Fixture();
    final c = f.controller();
    await c.start();
    await c.beginHold();
    final phase = c.state.phase;
    f.stopFailures = 1;
    final closing = c.close();
    expect(identical(closing, c.close()), isTrue);
    await expectLater(closing, throwsStateError);
    expect(f.cancels, 1);
    expect(f.discards, 0);
    await c.beginHold();
    expect(f.starts, 1);
    expect(c.state.phase, phase);
    await c.close();
    expect(f.cancels, 2);
    expect(f.discards, 1);
    await c.close();
    expect(f.cancels, 2);
    c.dispose();
  });

  test(
    'resume waits until pending pause cleanup releases old playback',
    () async {
      final f = Fixture();
      final c = f.controller();
      await c.start();
      f.stopGate = Completer<void>();
      final pausing = c.pause();
      final resuming = c.resume();
      await pumpEventQueue();
      expect(c.state.phase, ChatClonePhase.paused);
      expect(f.plays, 1);
      f.stopGate!.complete();
      await pausing;
      await resuming;
      expect(f.plays, 2);
      expect(c.state.phase, ChatClonePhase.ready);
      await c.close();
      c.dispose();
    },
  );

  for (final result in [
    ChatCloneGenerationResult.processing,
    ChatCloneGenerationResult.unknown,
  ]) {
    test('$result does not report success or repeat generation', () async {
      final f = Fixture()..result = result;
      final c = f.controller();
      await f.complete(c);
      await c.submit();
      await c.submit();
      expect(c.state.phase, ChatClonePhase.review);
      expect(c.state.error, isNotEmpty);
      expect(f.generates, 1);
      await c.close();
      c.dispose();
    });
  }

  test(
    'supported explicit replay retains identical immutable submission',
    () async {
      final f = Fixture()..result = ChatCloneGenerationResult.processing;
      final c = f.controller(sameBatchReplaySupported: true);
      await f.complete(c);
      await c.submit();
      f.result = ChatCloneGenerationResult.succeeded;
      await c.submit();
      expect(f.generates, 2);
      expect(identical(f.submissions.first, f.submissions.last), isTrue);
      expect(c.state.phase, ChatClonePhase.succeeded);
      await c.close();
      c.dispose();
    },
  );

  test('transport failure cannot blindly repeat generation', () async {
    final f = Fixture()..generateFailure = StateError('transport');
    final c = f.controller();
    await f.complete(c);
    await c.submit();
    await c.submit();
    expect(f.generates, 1);
    expect(c.state.clips.length, 2);
    expect(c.state.error, isNot(contains('transport')));
    await c.close();
    c.dispose();
  });

  test('safe business rejection retains recordings and allows retry', () async {
    final f = Fixture()..generateFailure = const ChatCloneFailure('音色生成失败，请重试');
    final c = f.controller();
    await f.complete(c);
    await c.submit();
    expect(c.state.clips.length, 2);
    f.generateFailure = null;
    await c.submit();
    expect(c.state.phase, ChatClonePhase.succeeded);
    expect(f.generates, 2);
    await c.close();
    c.dispose();
  });
}

class Fixture {
  final events = <String>[];
  final submissions = <ChatCloneSubmission>[];
  final bank = ChatCloneQuestionBank(
    id: 'b1',
    version: 'v1',
    questions: const [
      ChatCloneQuestion(id: 'q1', text: '第一题'),
      ChatCloneQuestion(id: 'q2', text: '第二题'),
    ],
  );
  bool current = true, saveFailure = false, cancelFailure = false;
  int starts = 0, finishes = 0, saves = 0, generates = 0, duration = 5000;
  int stopFailures = 0, cancels = 0, discards = 0, plays = 0;
  Completer<void>? stopGate;
  String question = '';
  Completer<void>? playback;
  Completer<bool>? permission;
  Completer<ChatCloneQuestionBank>? loading;
  Completer<ChatCloneClip>? finishing;
  Object? generateFailure;
  ChatCloneDraft? draft;
  int? effectiveVoiceMs;
  ChatCloneGenerationResult result = ChatCloneGenerationResult.succeeded;
  ChatCloneController controller({
    bool sameBatchReplaySupported = false,
    bool professional = false,
    Future<String?> Function(ChatCloneClip)? compare,
  }) => ChatCloneController(
    sameBatchReplaySupported: sameBatchReplaySupported,
    professional: professional,
    modelId: 'fish-id',
    isCurrent: () => current,
    ports: ChatClonePorts(
      restoreDraft: () async => draft,
      compareVoiceprint: compare,
      clearPrevious: () async {
        events.add('clear');
      },
      loadQuestions: (_) async {
        events.add('load');
        return loading == null ? bank : loading!.future;
      },
      playQuestion: (_) async {
        plays++;
        if (playback != null) await playback!.future;
      },
      stopPlayback: () async {
        events.add('stopPlayback');
        if (stopFailures > 0) {
          stopFailures--;
          throw StateError('stop playback');
        }
        if (stopGate != null) await stopGate!.future;
      },
      requestMicrophone: () async =>
          permission == null ? true : permission!.future,
      startRecording: (id) async {
        question = id;
        starts++;
      },
      finishRecording: () async {
        finishes++;
        return finishing == null
            ? ChatCloneClip(
                questionId: question,
                path: '$question.wav',
                durationMs: duration,
                effectiveVoiceMs: effectiveVoiceMs,
              )
            : finishing!.future;
      },
      cancelRecording: () async {
        cancels++;
        if (cancelFailure) throw StateError('stop');
      },
      saveClip: (_) async {
        if (saveFailure) throw StateError('disk');
        saves++;
      },
      discardSession: () async {
        discards++;
      },
      generate: (submission) async {
        submissions.add(submission);
        generates++;
        if (generateFailure != null) throw generateFailure!;
        return result;
      },
    ),
  );
  Future<void> complete(ChatCloneController c) async {
    await c.start();
    for (var i = 0; i < 2; i++) {
      await c.beginHold();
      await c.endHold();
    }
  }
}
