import 'package:flutter/material.dart';
import 'package:phone_agent/features/calls/domain/call_session.dart';
import 'package:phone_agent/features/calls/domain/call_transcript.dart';
import 'package:phone_agent/features/calls/presentation/controller/call_presentation.dart';
import 'package:phone_agent/features/calls/presentation/controller/call_session_state.dart';
import 'package:phone_agent/features/calls/presentation/pages/call_session_page.dart';
import 'package:phone_agent/features/translation/domain/translation_call_environment.dart';
import 'package:phone_agent/features/translation/domain/translation_call_view.dart';
import 'package:phone_agent/features/translation/presentation/pages/translation_call_page.dart';
import 'package:phone_agent/features/translation/presentation/widgets/translation_call_controls.dart';

/// Temporary static fixtures; no account, call controller or media services.
class CallSessionFixture extends StatelessWidget {
  const CallSessionFixture({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: CallSessionPage(
      state: CallSessionState(
        target: CallSessionTarget(taskId: 'fixture', callId: 'fixture'),
        phase: CallSessionPhase.observing,
        snapshot: const CallSessionSnapshot(
          callId: 'fixture',
          taskId: 'fixture',
          callState: 'CONNECTED',
          launchReady: true,
        ),
        transcript: CallTranscript(
          lines: List.generate(
            20,
            (i) => CallTranscriptLine(
              i.isEven ? CallSpeaker.assistant : CallSpeaker.remote,
              i.isEven
                  ? '第${i + 1}条示例：您好，这是界面预览的模拟对话。可以上下滑动，查看卡片、文字和边框在列表边缘的平滑渐隐。'
                  : '第${i + 1}条示例：好的，已看到。这里只是本地示例内容，没有拨打真实电话。',
            ),
          ),
        ),
      ),
      monitor: const CallMonitorView(),
      modelName: 'Seeduplex V3 · 视觉回归',
      seconds: 52,
      targetName: '测试通话',
      onMonitor: () {},
      onSource: () {},
      onHangup: () => Navigator.pop(context),
    ),
  );
}

/// All state is local fixture data; controls never reach a translation session.
class TranslationCallFixture extends StatefulWidget {
  const TranslationCallFixture({super.key});

  @override
  State<TranslationCallFixture> createState() => _TranslationCallFixtureState();
}

class _TranslationCallFixtureState extends State<TranslationCallFixture> {
  late var _state = TranslationCallView(
    phase: TranslationPhase.translating,
    elapsedSeconds: 52,
    dtmfFeedbackAvailable: true,
    environment: const TranslationCallEnvironment(
      network: TranslationEnvironmentState.available,
      sip: TranslationEnvironmentState.available,
      model: TranslationEnvironmentState.available,
    ),
    transcripts: List.generate(
      20,
      (i) => TranslationTranscript(
        id: 'fixture-$i',
        leg: i.isEven ? 'local' : 'peer',
        source: i.isEven
            ? '第${i + 1}条示例：您好，我想确认明天下午的预约时间。可以上下滑动，查看双语内容的渐隐效果。'
            : 'Sample ${i + 1}: Yes, your appointment is confirmed for tomorrow afternoon. This is a local UI preview.',
        translated: i.isEven
            ? 'Sample ${i + 1}: Hello, I would like to confirm my appointment for tomorrow afternoon.'
            : '第${i + 1}条示例：好的，您明天下午的预约已确认。这只是本地界面预览。',
        sourceLanguage: i.isEven ? 'zh' : 'en',
        translatedLanguage: i.isEven ? 'en' : 'zh',
        isFinal: true,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => TranslationCallPage(
    state: _state,
    target: '测试翻译通话',
    controls: TranslationCallControls(
      state: _state,
      onMute: () => setState(() => _state = _state.copy(muted: !_state.muted)),
      onSpeaker: () =>
          setState(() => _state = _state.copy(speaker: !_state.speaker)),
      onPad: () =>
          setState(() => _state = _state.copy(dialPad: !_state.dialPad)),
      onDigit: (digit) =>
          setState(() => _state = _state.copy(dtmf: '${_state.dtmf}$digit')),
      onHangup: () => Navigator.pop(context),
    ),
  );
}
