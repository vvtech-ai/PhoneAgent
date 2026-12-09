import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/chat_clone_state.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/chat_clone_recording_stage.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/chat_clone_review.dart';

final bank = ChatCloneQuestionBank(
  id: 'bank',
  version: 'v1',
  questions: const [
    ChatCloneQuestion(id: 'q1', title: '饮料', text: '你想喝什么？'),
    ChatCloneQuestion(id: 'q2', title: '指路', text: '从楼下怎么走？'),
  ],
);

Future<void> showStage(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('recording shows current question, timer and existing actions', (
    tester,
  ) async {
    var ended = 0;
    var replayed = 0;
    await showStage(
      tester,
      ChatCloneRecordingStage(
        state: ChatCloneState(
          phase: ChatClonePhase.recording,
          bank: bank,
          questionIndex: 1,
          elapsedMs: 12000,
        ),
        holdControl: const SizedBox(width: 88, height: 88),
        onEnd: () => ended++,
        onReplay: () => replayed++,
      ),
    );
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.text('00:12'), findsOneWidget);
    expect(find.text('正在录音'), findsOneWidget);
    expect(find.text('松开完成'), findsOneWidget);
    expect(find.text('指路'), findsOneWidget);
    expect(find.text('跳过'), findsNothing);
    await tester.ensureVisible(find.text('重听问题'));
    await tester.tap(find.text('重听问题'));
    await tester.ensureVisible(find.text('结束录音'));
    await tester.tap(find.text('结束录音'));
    expect(replayed, 1);
    expect(ended, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('review preserves submit and numbered recordings at large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var submitted = 0;
    String? played;
    final state = ChatCloneState(
      phase: ChatClonePhase.review,
      bank: bank,
      clips: const [
        ChatCloneClip(questionId: 'q1', path: 'one', durationMs: 5000),
      ],
    );
    Widget review(ChatCloneState value, VoidCallback? submit) => MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2)),
      child: ChatCloneReview(
        state: value,
        onSubmit: submit,
        onPlayClip: (clip) => played = clip.questionId,
      ),
    );
    await showStage(tester, review(state, () => submitted++));
    expect(find.text('听听，\n平时的自己。'), findsOneWidget);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('饮料'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('chat-clone-submit')));
    expect(submitted, 1);
    await tester.ensureVisible(
      find.byKey(const ValueKey('chat-clone-clip-play')),
    );
    await tester.tap(find.byKey(const ValueKey('chat-clone-clip-play')));
    expect(played, 'q1');
    await showStage(
      tester,
      review(state.copy(phase: ChatClonePhase.submitting), null),
    );
    final submit = tester.widget<TextButton>(
      find.byKey(const ValueKey('chat-clone-submit')),
    );
    expect(submit.onPressed, isNull);
    expect(find.text('提交中…'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
