import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/chat_clone_state.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/chat_clone_recording_stage.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/chat_clone_clip_player.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('recording control is page centered at $width/$scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ChatCloneRecordingStage(
                    state: ChatCloneState(
                      phase: ChatClonePhase.ready,
                      bank: ChatCloneQuestionBank(
                        id: 'b',
                        version: 'v',
                        questions: const [
                          ChatCloneQuestion(id: 'q', text: '问题'),
                        ],
                      ),
                    ),
                    holdControl: const SizedBox(
                      key: ValueKey('hold-center-probe'),
                      width: 88,
                      height: 88,
                    ),
                    onEnd: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        expect(
          tester.getCenter(find.byKey(const ValueKey('hold-center-probe'))).dx,
          closeTo(width / 2, 0.1),
        );
        expect(tester.takeException(), isNull);
      });
      testWidgets('play and progress share one row at $width/$scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 300);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var plays = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(32),
                  child: ChatCloneClipPlayer(
                    duration: const Duration(seconds: 15),
                    position: const Duration(seconds: 3),
                    playing: false,
                    onPlay: () => plays++,
                  ),
                ),
              ),
            ),
          ),
        );
        final play = find.byIcon(Icons.play_circle_outline);
        expect(
          tester.getCenter(play).dy,
          closeTo(tester.getCenter(find.byType(Slider)).dy, 0.1),
        );
        await tester.tap(play);
        expect(plays, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
