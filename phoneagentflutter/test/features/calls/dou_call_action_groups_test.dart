import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_action_surface.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/calls/domain/call_session.dart';
import 'package:phone_agent/features/calls/presentation/controller/call_presentation.dart';
import 'package:phone_agent/features/calls/presentation/controller/call_session_state.dart';
import 'package:phone_agent/features/calls/presentation/widgets/call_controls.dart';
import 'package:phone_agent/features/translation/domain/translation_call_view.dart';
import 'package:phone_agent/features/translation/presentation/widgets/translation_call_controls.dart';

void main() {
  for (final vertical in [false, true]) {
    for (final enabled in [false, true]) {
      testWidgets(
        'call controls keep original actions and separate hangup DOU=$enabled vertical=$vertical',
        (tester) async {
          var monitors = 0, sources = 0, hangups = 0;
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: DouLayoutScope(
                  data: DouLayoutData(enabled: enabled),
                  child: Center(
                    child: SizedBox(
                      width: vertical ? 100 : 400,
                      child: CallControls(
                        call: CallSessionState(
                          target: CallSessionTarget(
                            taskId: 'task',
                            callId: 'call',
                          ),
                          phase: CallSessionPhase.observing,
                        ),
                        monitor: const CallMonitorView(),
                        vertical: vertical,
                        includeAiNotice: false,
                        onMonitor: () => monitors++,
                        onSource: () => sources++,
                        onHangup: () => hangups++,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final grouped = enabled && vertical;
          expect(
            find.byType(DouActionGroup),
            grouped ? findsOneWidget : findsNothing,
          );
          expect(
            find.ancestor(
              of: find.byKey(const ValueKey('call-挂断')),
              matching: find.byType(DouActionGroup),
            ),
            findsNothing,
          );
          if (grouped) {
            expect(
              find.descendant(
                of: find.byType(DouActionGroup),
                matching: find.text('监听'),
              ),
              findsOneWidget,
            );
            expect(
              find.descendant(
                of: find.byType(DouActionGroup),
                matching: find.text('听筒'),
              ),
              findsOneWidget,
            );
          }
          final monitor = find.byKey(const ValueKey('call-开始监听'));
          final source = find.byKey(const ValueKey('call-音源，听筒'));
          final hangup = find.byKey(const ValueKey('call-挂断'));
          if (enabled && !vertical) {
            final left = tester.getCenter(monitor);
            final middle = tester.getCenter(hangup);
            final right = tester.getCenter(source);
            final view = tester.view;
            expect(
              middle.dx,
              view.physicalSize.width / view.devicePixelRatio / 2,
            );
            expect(left.dy, middle.dy);
            expect(right.dy, middle.dy);
            expect(middle.dx - left.dx, 96);
            expect(right.dx - middle.dx, 96);
          }
          await tester.tap(monitor);
          await tester.tap(source);
          await tester.tap(hangup);
          expect([monitors, sources, hangups], [1, 1, 1]);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final busy in [false, true]) {
    testWidgets(
      'translation capsule retains disabled controls and independent hangup busy=$busy',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          final counts = [0, 0, 0, 0];
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: DouLayoutScope(
                  data: const DouLayoutData(enabled: true),
                  child: Center(
                    child: SizedBox(
                      width: 100,
                      child: TranslationCallControls(
                        state: TranslationCallView(
                          phase: TranslationPhase.translating,
                          muted: true,
                          speaker: true,
                          controlsBusy: busy,
                        ),
                        vertical: true,
                        includeAiNotice: false,
                        onMute: () => counts[0]++,
                        onPad: () => counts[1]++,
                        onSpeaker: () => counts[2]++,
                        onDigit: (_) {},
                        onHangup: () => counts[3]++,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(DouActionGroup), findsOneWidget);
          expect(
            find.ancestor(
              of: find.byKey(const ValueKey('translation-control-挂断')),
              matching: find.byType(DouActionGroup),
            ),
            findsNothing,
          );
          for (final label in ['静音', '拨号盘', '扬声器']) {
            await tester.tap(find.bySemanticsLabel(label));
          }
          await tester.tap(find.bySemanticsLabel('挂断'));
          expect(counts, busy ? [0, 0, 0, 1] : [1, 1, 1, 1]);
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      },
    );
  }
}
