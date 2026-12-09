import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/native_confirmation_dialog.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_ports.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/chat_clone_controller.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/chat_clone_page.dart';

class CapacityFixture {
  int generated = 0, cleared = 0, duration = 60000;
  String question = '';
  ChatCloneGenerationResult result = ChatCloneGenerationResult.processing;
  late final controller = ChatCloneController(
    modelId: 'm',
    isCurrent: () => true,
    sameBatchReplaySupported: true,
    ports: ChatClonePorts(
      clearPrevious: () async {
        cleared++;
      },
      loadQuestions: (_) async => ChatCloneQuestionBank(
        id: 'b',
        version: 'v',
        questions: List.generate(
          3,
          (i) => ChatCloneQuestion(id: 'q$i', text: '问题$i'),
        ),
      ),
      playQuestion: (_) async {},
      stopPlayback: () async {},
      requestMicrophone: () async => true,
      startRecording: (id) async {
        question = id;
      },
      finishRecording: () async => ChatCloneClip(
        questionId: question,
        path: question,
        durationMs: duration,
      ),
      cancelRecording: () async {},
      saveClip: (_) async {},
      discardSession: () async {},
      generate: (_) async {
        generated++;
        return result;
      },
    ),
  );
  Future<void> complete() async {
    await controller.start();
    for (var i = 0; i < 3; i++) {
      await controller.beginHold();
      await controller.endHold();
    }
  }
}

void main() {
  test('capacity includes full WAV bytes; exactly5MiB allowed and one byte over blocked', () {
    ChatCloneState state(int bytes) => ChatCloneState(
      clips: [
        ChatCloneClip(
          questionId: 'q',
          path: 'q',
          durationMs: 5000,
          byteSize: bytes,
        ),
      ],
    );
    expect(state(5242880).overCapacity, false);
    expect(state(5242881).overCapacity, true);
    expect(state(5242881).totalAudioBytes, 5242881);
  });
  test('three maximum-length answers remain valid individually but total blocks HTTP and safely restarts', () async {
    final f = CapacityFixture();
    final c = f.controller;
    await f.complete();
    expect(c.state.phase, ChatClonePhase.review);
    expect(c.state.overCapacity, true);
    expect(c.state.totalAudioBytes, 3 * (60000 * 32 + 44));
    await c.submit();
    expect(f.generated, 0);
    expect(c.canRestart, true);
    await c.restart();
    expect(f.cleared, 2);
    expect(c.state.clips, isEmpty);
    expect(c.state.phase, ChatClonePhase.ready);
    await c.close();
    c.dispose();
  });
  test(
    'submitted processing batch cannot restart or change its content',
    () async {
      final f = CapacityFixture()..duration = 5000;
      final c = f.controller;
      await f.complete();
      await c.submit();
      expect(f.generated, 1);
      expect(c.canRestart, false);
      await c.restart();
      expect(f.cleared, 1);
      expect(c.state.clips.length, 3);
      await c.close();
      c.dispose();
    },
  );
  testWidgets(
    'oversized completion preserves review, disables submit and confirms restart',
    (tester) async {
      final f = CapacityFixture();
      final c = f.controller;
      await f.complete();
      await tester.pumpWidget(MaterialApp(home: ChatClonePage(controller: c)));
      final submit = tester.widget<TextButton>(
        find.byKey(const ValueKey('chat-clone-submit')),
      );
      expect(submit.onPressed, isNull);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('chat-clone-restart')),
        300,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('chat-clone-restart')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-clone-restart')));
      await tester.pumpAndSettle();
      expect(find.byType(NativeConfirmationDialog), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(f.cleared, 1);
      await tester.ensureVisible(
        find.byKey(const ValueKey('chat-clone-restart')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-clone-restart')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NativeConfirmationDialog),
          matching: find.text('重新开始'),
        ),
      );
      await tester.pumpAndSettle();
      expect(f.cleared, 2);
      expect(c.state.phase, ChatClonePhase.ready);
      await tester.pumpWidget(const SizedBox());
      await c.close();
      c.dispose();
    },
  );
}
