import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/calls/domain/call_session.dart';
import 'package:phone_agent/features/calls/presentation/controller/call_presentation.dart';
import 'package:phone_agent/features/calls/presentation/controller/call_session_state.dart';
import 'package:phone_agent/features/calls/presentation/pages/call_session_page.dart';
import 'package:phone_agent/features/calls/presentation/widgets/call_transcript_viewport.dart';
import 'package:phone_agent/features/conversation/presentation/controller/conversation_state.dart';
import 'package:phone_agent/features/conversation/presentation/pages/conversation_page.dart';
import 'package:phone_agent/features/conversation/presentation/widgets/native_conversation_timeline.dart';
import 'package:phone_agent/features/translation/domain/translation_call_view.dart';
import 'package:phone_agent/features/translation/presentation/pages/translation_call_page.dart';
import 'package:phone_agent/features/translation/presentation/widgets/translation_call_controls.dart';
import 'package:phone_agent/features/translation/presentation/widgets/translation_transcript_thread.dart';

void main() {
  const translation = TranslationCallView(
    transcripts: [
      TranslationTranscript(
        id: 'same',
        leg: 'merchant',
        source: 'source',
        translated: '原通话转写',
      ),
    ],
  );
  final cases = <Type, Widget>{
    CallTranscriptViewport: CallSessionPage(
      state: CallSessionState(target: CallSessionTarget(taskId: 'task')),
      monitor: const CallMonitorView(),
      modelName: '原模型',
      seconds: 0,
      onMonitor: () {},
      onHangup: () {},
      onSource: () {},
    ),
    TranslationTranscriptThread: TranslationCallPage(
      state: translation,
      target: '10086',
      controls: TranslationCallControls(
        state: translation,
        onMute: () {},
        onSpeaker: () {},
        onPad: () {},
        onDigit: (_) {},
        onHangup: () {},
      ),
    ),
    NativeConversationTimeline: Scaffold(
      body: ConversationPage(
        state: const ConversationState(
          entry: ConversationEntry(sessionId: 'task'),
          voiceMode: false,
        ),
        modelName: '原模型',
        onClose: () {},
        onToggle: () {},
        onSend: (_) => false,
        onChoose: (_, _) => false,
        onRetry: () {},
        onNotice: (_) {},
        onModels: () {},
      ),
    ),
  };
  for (final entry in cases.entries) {
    testWidgets('${entry.key} keeps the same scroll owner across all modes', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 675);
      var regions = <DouReservedRegion>[];
      late StateSetter updateRegions;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.iOS),
          builder: (context, child) => StatefulBuilder(
            builder: (context, update) {
              updateRegions = update;
              return DouLayoutScope(
                data: DouLayoutData(
                  enabled: true,
                  regions: regions,
                  systemInsets: regions.isEmpty
                      ? EdgeInsets.zero
                      : const EdgeInsets.only(right: 84),
                ),
                child: child!,
              );
            },
          ),
          home: entry.value,
        ),
      );
      final owner = tester.state(find.byType(entry.key));
      for (final size in [
        const Size(430, 626),
        const Size(430, 650),
        const Size(720, 960),
        const Size(680, 430),
        const Size(960, 675),
      ]) {
        tester.view.physicalSize = size;
        await tester.pump();
        expect(tester.state(find.byType(entry.key)), same(owner));
        expect(tester.takeException(), isNull);
      }
      tester.view.physicalSize = const Size(951, 669);
      updateRegions(
        () => regions = [
          const DouReservedRegion(
            id: 'hinge',
            kind: DouRegionKind.division,
            rect: Rect.fromLTWH(455.5, 0, 40, 669),
          ),
        ],
      );
      await tester.pumpAndSettle();
      final content = find.byType(entry.key);
      expect(tester.getRect(content).right, lessThanOrEqualTo(455.5));
      expect(tester.getRect(content).left, greaterThanOrEqualTo(0));
      expect(DouLayoutScope.metricsOf(tester.element(content)).wide, isFalse);
      expect(MediaQuery.sizeOf(tester.element(content)), const Size(951, 669));
      expect(tester.state(content), same(owner));
      updateRegions(() => regions = []);
      await tester.pumpAndSettle();
      expect(tester.state(content), same(owner));
      expect(tester.takeException(), isNull);
    });
  }
}
