import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/native_confirmation_dialog.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_ports.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/chat_clone_controller.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/chat_clone_page.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/chat_clone_recording_stage.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/chat_clone_waveform.dart';

void main() {
  late ChatCloneController controller;
  late Completer<void> prompt;
  late Completer<ChatCloneGenerationResult> generation;
  int starts = 0, submissions = 0, played = 0;
  ChatCloneController makeController({
    bool professional = false,
    String? firstQuestion,
    Future<void> Function(ChatCloneQuestion)? playQuestion,
    bool sameBatchReplaySupported = false,
    ChatCloneDraft? draft,
    Future<String?> Function(ChatCloneClip)? compareVoiceprint,
    VoidCallback? discardRecording,
  }) => ChatCloneController(
    modelId: 'fish',
    professional: professional,
    sameBatchReplaySupported: sameBatchReplaySupported,
    isCurrent: () => true,
    ports: ChatClonePorts(
      clearPrevious: () async {},
      restoreDraft: () async => draft,
      loadQuestions: (_) async => ChatCloneQuestionBank(
        id: 'bank',
        version: 'v1',
        questions: [
          if (professional)
            for (var number = 1; number <= 8; number++)
              ChatCloneQuestion(
                id: 'q$number',
                text: number == 1 && firstQuestion != null
                    ? firstQuestion
                    : '正式题目 $number',
              )
          else
            const ChatCloneQuestion(id: 'q1', text: '说说你喜欢的一道菜。'),
        ],
      ),
      playQuestion: playQuestion ?? (_) => prompt.future,
      stopPlayback: () async {},
      requestMicrophone: () async => true,
      startRecording: (_) async {
        starts++;
      },
      finishRecording: () async => ChatCloneClip(
        questionId: controller.state.question!.id,
        path: 'clip.wav',
        durationMs: professional ? 6000 : 5000,
        effectiveVoiceMs: professional ? 5400 : null,
      ),
      cancelRecording: () async => discardRecording?.call(),
      compareVoiceprint: compareVoiceprint,
      saveClip: (_) async {},
      generate: (_) {
        submissions++;
        return generation.future;
      },
      discardSession: () async {},
    ),
  );
  setUp(() {
    prompt = Completer<void>();
    generation = Completer<ChatCloneGenerationResult>();
    starts = submissions = played = 0;
    controller = makeController();
  });

  tearDown(() => controller.dispose());

  Future<void> open(WidgetTester tester, {VoidCallback? onGenerated}) async {
    prompt = Completer<void>();
    generation = Completer<ChatCloneGenerationResult>();
    await tester.pumpWidget(
      MaterialApp(
        home: ChatClonePage(
          controller: controller,
          onGenerated: onGenerated,
          onPlayClip: (_) async {
            played++;
          },
          onStopClip: () async {},
        ),
      ),
    );
  }

  Future<void> ready(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const ValueKey('chat-clone-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chat-clone-start')));
    await tester.pump();
    prompt.complete();
    await tester.pumpAndSettle();
  }

  Future<void> completeRecording(WidgetTester tester) async {
    await ready(tester);
    final hold = find.byKey(const ValueKey('chat-clone-hold'));
    await tester.ensureVisible(hold);
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(tester.getCenter(hold));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets(
    'professional screens use the integrated demo copy and bottom actions',
    (tester) async {
      controller.dispose();
      controller = makeController(professional: true);
      await open(tester);
      expect(find.text('声音训练'), findsOneWidget);
      expect(find.text('我们会通过问答采集你的声音。\n请找个安静的地方，放轻松自然回答。'), findsOneWidget);
      expect(find.text('上传文件'), findsNothing);
      final start = find.byKey(const ValueKey('chat-clone-start'));
      expect(tester.getCenter(start).dy, greaterThan(500));
      await ready(tester);
      for (var i = 0; i < 8; i++) {
        await controller.beginHold();
        await controller.endHold();
        await tester.pump();
      }
      expect(find.text('听听，\n平时的自己。'), findsNothing);
      expect(find.text('重新录制'), findsWidgets);
      expect(find.text('八题录音已完成，训练预计需要 5 分钟'), findsNothing);
      final submit = find.byKey(const ValueKey('chat-clone-submit'));
      expect(tester.getCenter(submit).dy, greaterThan(500));
      await tester.tap(submit);
      await tester.pump();
      expect(submissions, 1);
      expect(find.text('正在训练你的声音'), findsOneWidget);
      expect(find.text('重新录制'), findsNothing);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, '返回音色页'),
            )
            .onPressed,
        isNull,
      );
      generation.complete(ChatCloneGenerationResult.processing);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'unconfirmed professional submission shows one shared Toast and keeps review',
    (tester) async {
      controller.dispose();
      controller = makeController(
        professional: true,
        sameBatchReplaySupported: true,
      );
      await open(tester);
      await ready(tester);
      for (var i = 0; i < 8; i++) {
        await controller.beginHold();
        await controller.endHold();
        await tester.pump();
      }
      final clips = controller.state.clips;
      final review = find.byKey(const ValueKey('professional-clone-review'));
      final submitAction = find.byKey(const ValueKey('chat-clone-submit'));
      const message = '生成结果暂未确认，可稍后重试原批次';
      final notice = find.byKey(const ValueKey('nativeNoticeSurface'));

      await tester.tap(submitAction);
      await tester.pump();
      expect(find.text('正在训练你的声音'), findsOneWidget);
      expect(notice, findsNothing);

      generation.completeError(TimeoutException('Training status unavailable'));
      await tester.pumpAndSettle();

      expect(review, findsOneWidget);
      expect(find.text('开始训练'), findsOneWidget);
      expect(controller.state.clips, same(clips));
      expect(controller.state.error, isEmpty);
      expect(
        find.descendant(of: notice, matching: find.text(message)),
        findsOneWidget,
      );
      expect(find.text(message), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
      expect(find.text(message), findsNothing);

      generation = Completer<ChatCloneGenerationResult>();
      await tester.tap(submitAction);
      await tester.pump();
      expect(submissions, 2);
      generation.completeError(const ChatCloneFailure('训练提交被拒绝'));
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
      final rejection = find.text('训练提交被拒绝');
      await tester.scrollUntilVisible(
        rejection,
        300,
        scrollable: find.descendant(
          of: review,
          matching: find.byType(Scrollable),
        ),
      );
      expect(rejection, findsOneWidget);
    },
  );

  testWidgets(
    'restored professional question plays automatically without starting recording',
    (tester) async {
      controller.dispose();
      controller = makeController(
        professional: true,
        draft: ChatCloneDraft(
          ChatCloneQuestionBank(
            id: 'b',
            version: 'v',
            questions: const [ChatCloneQuestion(id: 'q1', text: '续录问题')],
          ),
          const [],
        ),
      );
      await controller.restore();
      await open(tester);
      await tester.pump();
      expect(controller.state.phase, ChatClonePhase.speaking);
      expect(find.text('续录问题'), findsOneWidget);
      expect(starts, 0);
      prompt.complete();
      await tester.pumpAndSettle();
      expect(controller.state.phase, ChatClonePhase.ready);
      expect(starts, 0);
    },
  );

  for (final (size, scale, outer) in const [
    (Size(430, 626), 1.0, true),
    (Size(430, 626), 2.0, true),
    (Size(951, 669), 1.0, false),
    (Size(951, 420), 2.0, false),
  ]) {
    testWidgets('Duo recording pins timer and mic at $size and scale $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 34);
      addTearDown(tester.view.reset);
      controller.dispose();
      const sample = '同事准备下楼买喝的，问你要不要带一杯。你想喝什么，冰和糖有什么要求？';
      var failed = false;
      controller = makeController(
        professional: true,
        firstQuestion: sample,
        playQuestion: (_) async {
          if (!failed) {
            failed = true;
            throw const ChatCloneFailure('问题播放失败，请重试');
          }
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: DouLayoutScope(
              data: DouLayoutData(
                enabled: true,
                outerDisplay: outer,
                innerDisplay: !outer,
                barEdge: DouBarEdge.trailing,
              ),
              child: child!,
            ),
          ),
          home: ChatClonePage(controller: controller, autoStart: true),
        ),
      );

      await tester.pumpAndSettle();
      final timer = find.byKey(const ValueKey('chat-clone-recording-timer'));
      final mic = find.byKey(const ValueKey('chat-clone-hold'));
      final retry = find.byKey(const ValueKey('chat-clone-prompt-retry'));
      final question = find.text(sample);
      final wave = find.byKey(const ValueKey('chat-clone-recording-wave'));
      List<Rect> fixedControls() => [
        tester.getRect(timer),
        tester.getRect(wave),
        tester.getRect(mic),
      ];
      final before = fixedControls();
      expect(before.first.top, greaterThan(24));
      expect(before.last.bottom, lessThanOrEqualTo(size.height - 34));
      expect(
        tester.getBottomLeft(find.byType(ChatCloneRecordingStage)).dy,
        size.height,
      );
      final viewport = find
          .ancestor(of: retry, matching: find.byType(SingleChildScrollView))
          .first;
      if (scale == 1) {
        expect(
          tester
              .getRect(viewport)
              .contains(tester.getBottomRight(question) - const Offset(1, 1)),
          isTrue,
        );
        expect(retry.hitTestable(), findsOneWidget);
      } else {
        final initialTop = tester.getTopLeft(question).dy;
        await tester.drag(viewport, const Offset(0, -400));
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(tester.element(question), alignment: 1);
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(question).dy, lessThan(initialTop));
        expect(
          tester.getRect(question).bottom,
          lessThanOrEqualTo(tester.getRect(viewport).bottom),
        );
      }
      expect(fixedControls(), before);
      await Scrollable.ensureVisible(tester.element(retry), alignment: .5);
      await tester.pumpAndSettle();
      expect(retry.hitTestable(), findsOneWidget);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(fixedControls(), before);
      final press = await tester.startGesture(tester.getCenter(mic));
      await tester.pump();
      expect(controller.state.phase, ChatClonePhase.recording);
      expect(timer.hitTestable(), findsOneWidget);
      await press.cancel();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'professional recording offers only the mic and an error-only retry',
    (tester) async {
      controller.dispose();
      controller = makeController(professional: true);
      await open(tester);
      final wave = find.byKey(const ValueKey('chat-clone-intro-wave'));
      expect(tester.getSize(wave).width, greaterThan(150));
      await tester.tap(find.byKey(const ValueKey('chat-clone-start')));
      await tester.pump();
      final firstPrompt = prompt;
      prompt = Completer<void>();
      firstPrompt.completeError(const ChatCloneFailure('问题播放失败，请重听问题'));
      await tester.pump();
      expect(find.text('重听问题'), findsNothing);
      expect(find.text('结束录音'), findsNothing);
      expect(find.text('PhoneAgent'), findsNothing);
      expect(find.text('问题播放失败，请重试'), findsOneWidget);
      final retry = find.byKey(const ValueKey('chat-clone-prompt-retry'));
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pump();
      prompt.complete();
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
      final mic = find.byKey(const ValueKey('chat-clone-hold'));
      await tester.ensureVisible(mic);
      final press = await tester.startGesture(tester.getCenter(mic));
      await tester.pump();
      final waveFinder = find.byKey(
        const ValueKey('chat-clone-recording-wave'),
      );
      final first = tester.widget<ChatCloneWaveform>(waveFinder);
      controller.updateInputLevel(.52);
      await tester.pump(const Duration(milliseconds: 200));
      final next = tester.widget<ChatCloneWaveform>(waveFinder);
      expect(first.phase, isNotNull);
      expect(next.phase, isNot(first.phase));
      expect(next.level, first.level);
      await press.cancel();
      await tester.pump();
      expect(tester.widget<ChatCloneWaveform>(waveFinder).phase, isNull);
    },
  );

  testWidgets('voiceprint rejection replaces the current question hint', (
    tester,
  ) async {
    controller.dispose();
    var comparisons = 0;
    var discarded = 0;
    controller = makeController(
      professional: true,
      compareVoiceprint: (_) async => ++comparisons == 2 ? null : 'proof',
      discardRecording: () => discarded++,
    );
    await open(tester);
    await ready(tester);
    await controller.beginHold();
    await controller.endHold();
    await tester.pumpAndSettle();
    final saved = controller.state.clips.single;
    final mic = find.byKey(const ValueKey('chat-clone-hold'));
    await tester.ensureVisible(mic);
    final firstTry = await tester.startGesture(tester.getCenter(mic));
    await tester.pump();
    await firstTry.up();
    await tester.pumpAndSettle();

    final hint = find.byKey(const ValueKey('chat-clone-recording-hint'));
    expect(
      find.descendant(of: hint, matching: find.text('未能确认是本人声音，请重新录制这一题。')),
      findsOneWidget,
    );
    expect(find.text('放轻松，像平时聊天一样回答，每题录音至少 5 秒。'), findsNothing);
    expect(find.text('重试声纹比对'), findsNothing);
    expect(find.text('2 / 8'), findsOneWidget);
    expect(find.text('正式题目 2'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    expect(
      tester
          .widget<ChatCloneWaveform>(
            find.byKey(const ValueKey('chat-clone-recording-wave')),
          )
          .phase,
      isNull,
    );
    expect(discarded, 1);
    expect(controller.state.clips.single, same(saved));

    await tester.ensureVisible(mic);
    final secondTry = await tester.startGesture(tester.getCenter(mic));
    await tester.pump();
    expect(controller.state.phase, ChatClonePhase.recording);
    expect(find.text('未能确认是本人声音，请重新录制这一题。'), findsNothing);
    await secondTry.up();
    await tester.pumpAndSettle();
    expect(find.text('3 / 8'), findsOneWidget);
  });

  testWidgets('hold stays disabled until actual prompt completes', (
    tester,
  ) async {
    await open(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('chat-clone-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chat-clone-start')));
    await tester.pump();
    final hold = find.byKey(const ValueKey('chat-clone-hold'));
    await tester.ensureVisible(hold);
    await tester.pumpAndSettle();
    await tester.tap(hold);
    await tester.pump();
    expect(starts, 0);
    prompt.complete();
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(tester.getCenter(hold));
    await tester.pump();
    expect(starts, 1);
    await gesture.cancel();
    await tester.pump();
  });

  testWidgets(
    'review has right submit; only tap submits and busy prevents repeats',
    (tester) async {
      int returned = 0;
      await open(tester, onGenerated: () => returned++);
      await completeRecording(tester);
      expect(find.text('听听，\n平时的自己。'), findsOneWidget);
      expect(submissions, 0);
      final submit = find.byKey(const ValueKey('chat-clone-submit'));
      final titleRect = tester.getRect(find.text('听听，\n平时的自己。'));
      expect(
        tester.getRect(submit).left,
        greaterThanOrEqualTo(titleRect.right),
      );
      await tester.tap(find.byKey(const ValueKey('chat-clone-clip-play')));
      await tester.pump();
      expect(played, 1);
      await tester.tap(submit);
      await tester.pump();
      expect(submissions, 1);
      expect(find.text('提交中…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<AbsorbPointer>(
              find.byKey(const ValueKey('chat-clone-busy-content')),
            )
            .absorbing,
        true,
      );
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(ChatClonePage), findsOneWidget);
      await tester.tap(submit);
      await tester.pump();
      expect(submissions, 1);
      generation.complete(ChatCloneGenerationResult.succeeded);
      await tester.pump();
      await tester.pump();
      expect(returned, 1);
    },
  );

  testWidgets(
    'submit failure releases the loading barrier and keeps recordings',
    (tester) async {
      await open(tester);
      await completeRecording(tester);
      expect(find.textContaining('累计录音'), findsNothing);
      expect(find.textContaining('请简短回答'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('chat-clone-submit')));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      generation.completeError(const ChatCloneFailure('提交失败，请重试'));
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        tester
            .widget<AbsorbPointer>(
              find.byKey(const ValueKey('chat-clone-busy-content')),
            )
            .absorbing,
        false,
      );
      expect(controller.state.clips.length, 1);
      expect(find.text('提交失败，请重试'), findsOneWidget);
    },
  );

  testWidgets(
    'review retake returns through cancel without losing the original clip',
    (tester) async {
      await open(tester);
      await completeRecording(tester);
      final original = controller.state.clips.single;
      final retake = find.byKey(const ValueKey('chat-clone-retake-q1'));
      await tester.ensureVisible(retake);
      await tester.pumpAndSettle();
      await tester.tap(retake);
      await tester.pumpAndSettle();
      expect(controller.isRetaking, true);
      expect(controller.state.phase, ChatClonePhase.ready);
      await tester.ensureVisible(find.text('取消补录'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消补录'));
      await tester.pumpAndSettle();
      expect(controller.state.phase, ChatClonePhase.review);
      expect(controller.state.clips.single, same(original));
      expect(find.text('重新完整聊一次'), findsOneWidget);
    },
  );

  Future<void> startProfessionalRetake(
    WidgetTester tester, {
    Future<String?> Function(ChatCloneClip)? compareVoiceprint,
  }) async {
    controller.dispose();
    controller = makeController(
      professional: true,
      compareVoiceprint: compareVoiceprint,
    );
    await open(tester);
    await ready(tester);
    for (var i = 0; i < 8; i++) {
      await controller.beginHold();
      await controller.endHold();
    }
    await tester.pumpAndSettle();
    final retake = find.byKey(const ValueKey('chat-clone-retake-q8'));
    await tester.ensureVisible(retake);
    await tester.pumpAndSettle();
    await tester.tap(retake);
    await tester.pumpAndSettle();
    expect(controller.isRetaking, true);
    expect(controller.state.question?.id, 'q8');
  }

  for (final systemBack in [false, true]) {
    testWidgets(
      'professional retake back returns to review (system: $systemBack)',
      (tester) async {
        await startProfessionalRetake(tester);
        final original = controller.state.clips;
        Future<void> back() async {
          if (systemBack) {
            await tester.binding.handlePopRoute();
          } else {
            await tester.tap(find.widgetWithText(IconButton, '‹'));
          }
          await tester.pumpAndSettle();
        }

        await back();
        expect(find.text('取消本次重录？'), findsOneWidget);
        expect(find.byType(NativeConfirmationDialog), findsOneWidget);
        await tester.tap(find.text('继续重录'));
        await tester.pumpAndSettle();
        expect(controller.isRetaking, true);
        expect(controller.state.question?.id, 'q8');
        expect(controller.state.phase, ChatClonePhase.ready);

        await back();
        await tester.tap(find.text('确认返回'));
        await tester.pumpAndSettle();
        expect(controller.state.phase, ChatClonePhase.review);
        expect(controller.isRetaking, false);
        expect(controller.state.clips, original);
        final originalPlayback = find
            .byKey(const ValueKey('chat-clone-clip-play'))
            .last;
        await tester.ensureVisible(originalPlayback);
        await tester.pumpAndSettle();
        await tester.tap(originalPlayback);
        await tester.pumpAndSettle();
        expect(played, 1);

        await back();
        expect(find.text('保存并退出'), findsOneWidget);
      },
    );
  }

  testWidgets('professional retake protects back while comparing and saving', (
    tester,
  ) async {
    final comparison = Completer<String?>();
    var delayComparison = false;
    await startProfessionalRetake(
      tester,
      compareVoiceprint: (_) async =>
          delayComparison ? comparison.future : 'original-proof',
    );
    final original = controller.state.clips;
    delayComparison = true;
    await controller.beginHold();
    final saving = controller.endHold();
    await tester.pump();
    expect(controller.state.phase, ChatClonePhase.saving);
    expect(
      tester.widget<IconButton>(find.widgetWithText(IconButton, '‹')).onPressed,
      isNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(NativeConfirmationDialog), findsNothing);
    expect(controller.state.clips, original);

    comparison.complete('replacement-proof');
    await saving;
    await tester.pumpAndSettle();
    expect(controller.state.phase, ChatClonePhase.review);
    expect(controller.isRetaking, false);
    for (var i = 0; i < 7; i++) {
      expect(controller.state.clips[i], same(original[i]));
    }
    expect(controller.state.clips.last.comparisonProof, 'replacement-proof');
  });

  testWidgets(
    'collection exit uses shared confirmation and preserves paused page',
    (tester) async {
      await open(tester);
      await ready(tester);
      final end = find.text('结束录音');
      await tester.ensureVisible(end);
      await tester.pumpAndSettle();
      await tester.tap(end);
      await tester.pumpAndSettle();
      expect(find.byType(NativeConfirmationDialog), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(NativeConfirmationDialog),
          matching: find.text('继续录音'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('录音已暂停'), findsOneWidget);
      expect(find.byType(ChatClonePage), findsOneWidget);
    },
  );

  testWidgets('completed review fits narrow width and doubled text', (
    tester,
  ) async {
    prompt = Completer<void>();
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: ChatClonePage(controller: controller),
      ),
    );
    unawaited(controller.start());
    await tester.pump();
    prompt.complete();
    await tester.pumpAndSettle();
    await controller.beginHold();
    await controller.endHold();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('chat-clone-submit')), findsOneWidget);
  });
  testWidgets(
    'successful generation returns actual route result through PopScope',
    (tester) async {
      prompt = Completer<void>();
      generation = Completer<ChatCloneGenerationResult>();
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (routeContext) => ChatClonePage(
                        controller: controller,
                        onGenerated: () => Navigator.of(routeContext).pop(true),
                      ),
                    ),
                  );
                },
                child: const Text('打开克隆'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开克隆'));
      await tester.pumpAndSettle();
      await completeRecording(tester);
      await tester.tap(find.byKey(const ValueKey('chat-clone-submit')));
      await tester.pump();
      generation.complete(ChatCloneGenerationResult.succeeded);
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(find.byType(ChatClonePage), findsNothing);
    },
  );
}
