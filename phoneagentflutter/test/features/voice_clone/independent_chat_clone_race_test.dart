import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/chat_clone_page.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/chat_clone_controller.dart';

import 'chat_clone_controller_test.dart' as fixtures;

void main() {
  testWidgets(
    'late preview-stop completion cannot start preview after submission',
    (tester) async {
      final f = fixtures.Fixture();
      final c = f.controller();
      await f.complete(c);
      final delayedStop = Completer<void>();
      var stops = 0, plays = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ChatClonePage(
            controller: c,
            onStopClip: () {
              stops++;
              return stops == 1 ? delayedStop.future : Future<void>.value();
            },
            onPlayClip: (_) async {
              plays++;
            },
            onGenerated: () {},
          ),
        ),
      );
      await tester.tap(
        find.byKey(const ValueKey('chat-clone-clip-play')).first,
      );
      await tester.pump();
      expect(plays, 0);
      await tester.tap(find.byKey(const ValueKey('chat-clone-submit')));
      await tester.pump();
      expect(c.state.phase, ChatClonePhase.succeeded);
      delayedStop.complete();
      await tester.pump();
      expect(
        plays,
        0,
        reason: 'A stale review action must not start audio after submission',
      );
      await tester.pumpWidget(const SizedBox());
      await c.close();
      c.dispose();
    },
  );
}
