import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/chat_clone_controller.dart';

import 'chat_clone_controller_test.dart' as fixtures;

void main() {
  test(
    'retake replaces only its question after a valid save, retaining order',
    () async {
      final f = fixtures.Fixture();
      final c = f.controller();
      await f.complete(c);
      final original = c.state.clips.toList();
      await c.retake('q1');
      expect(c.state.phase, ChatClonePhase.ready);
      expect(c.state.clips, original);
      f.duration = 2000;
      await c.beginHold();
      await c.endHold();
      expect(c.state.clips, original);
      f.duration = 6000;
      f.saveFailure = true;
      await c.beginHold();
      await c.endHold();
      expect(c.state.clips, original);
      f.saveFailure = false;
      await c.beginHold();
      await c.endHold();
      expect(c.state.phase, ChatClonePhase.review);
      expect(c.state.clips.map((c) => c.questionId), ['q1', 'q2']);
      expect(c.state.clips.first.durationMs, 6000);
      expect(identical(c.state.clips.last, original.last), true);
      await c.close();
      c.dispose();
    },
  );

  test(
    'cancel during prompt invalidates late completion and preserves all clips',
    () async {
      final f = fixtures.Fixture();
      final c = f.controller();
      await f.complete(c);
      final original = c.state.clips.toList();
      f.playback = Completer<void>();
      final retaking = c.retake('q2');
      await pumpEventQueue();
      await c.cancelRetake();
      f.playback!.complete();
      await retaking;
      expect(c.state.phase, ChatClonePhase.review);
      expect(c.state.clips, original);
      expect(c.isRetaking, false);
      await c.close();
      c.dispose();
    },
  );

  test('submitted outcome freezes retake and complete restart', () async {
    final f = fixtures.Fixture()..generateFailure = StateError('response lost');
    final c = f.controller();
    await f.complete(c);
    await c.submit();
    final before = c.state;
    await c.retake('q1');
    await c.restart();
    expect(c.canRestart, false);
    expect(c.state, same(before));
    await c.close();
    c.dispose();
  });
}
