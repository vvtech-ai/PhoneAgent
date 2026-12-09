import 'package:flutter/material.dart';

import '../../../../core/design/native_card_style.dart';
import '../../../../core/design/native_gradient_action.dart';
import '../controller/chat_clone_state.dart';
import 'chat_clone_waveform.dart';

/// Demo recording hierarchy; all media and gesture ownership stays in the page.
class ChatCloneRecordingStage extends StatelessWidget {
  const ChatCloneRecordingStage({
    super.key,
    required this.state,
    this.professional = false,
    this.pinnedControls = false,
    this.notices = const [],
    required this.holdControl,
    required this.onEnd,
    this.onReplay,
    this.onContinue,
    this.endLabel = '结束录音',
  });
  final ChatCloneState state;
  final bool professional, pinnedControls;
  final List<Widget> notices;
  final Widget holdControl;
  final VoidCallback onEnd;
  final String endLabel;
  final VoidCallback? onReplay, onContinue;

  @override
  Widget build(BuildContext context) {
    if (professional) {
      return _ProfessionalQuestions(
        pinnedControls: pinnedControls,
        notices: notices,
        state: state,
        holdControl: holdControl,
        retryPrompt:
            state.phase == ChatClonePhase.speaking && state.error.isNotEmpty
            ? onReplay
            : null,
      );
    }
    final recording = state.phase == ChatClonePhase.recording;
    final count = state.bank?.questions.length ?? 0;
    final seconds = state.elapsedMs ~/ 1000;
    final timer =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    final label = switch (state.phase) {
      ChatClonePhase.loading => '正在加载问题…',
      ChatClonePhase.speaking => '听我说',
      ChatClonePhase.permission => '正在检查麦克风权限…',
      ChatClonePhase.recording => '正在录音',
      ChatClonePhase.saving => '正在保存录音…',
      ChatClonePhase.paused => '录音已暂停',
      _ => '按住录音回答',
    };
    final hint = recording ? '说完后松开，保存后进入下一题。' : '听完问题后，按住下方按钮回答。';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                '逐题录音',
                style: TextStyle(fontSize: 12, color: Color(0xFF8193B4)),
              ),
            ),
            Text(
              count == 0 ? '准备中' : '${state.questionIndex + 1} / $count',
              style: const TextStyle(fontSize: 12, color: Color(0xFF8193B4)),
            ),
          ],
        ),
        const SizedBox(height: 28),
        const Text(
          'PhoneAgent',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        Semantics(
          label: '本题已录音 $seconds 秒',
          child: Text(
            timer,
            key: const ValueKey('chat-clone-recording-timer'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              letterSpacing: 2,
              color: Color(0xFF8B97AA),
            ),
          ),
        ),
        const SizedBox(height: 20),
        ChatCloneWaveform(
          key: const ValueKey('chat-clone-recording-wave'),
          level: recording ? state.inputLevel : 0,
          color: recording ? const Color(0xFFE14D46) : null,
        ),
        const SizedBox(height: 20),
        Semantics(
          liveRegion: true,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          hint,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13,
            height: 1.7,
            color: Color(0xFF8A96AA),
          ),
        ),
        const SizedBox(height: 20),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            key: const ValueKey('chat-clone-question-progress'),
            value: count == 0 ? null : (state.questionIndex + 1) / count,
            minHeight: 4,
            backgroundColor: const Color(0xFFE7ECF6),
          ),
        ),
        const SizedBox(height: 24),
        if (state.question != null)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: NativeCardStyle.decoration,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.question!.title.isNotEmpty) ...[
                  Text(
                    state.question!.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  state.question!.text,
                  style: const TextStyle(fontSize: 16, height: 1.7),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onReplay,
                    child: const Text('重听问题'),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 28),
        if (state.phase == ChatClonePhase.paused)
          NativeGradientAction(label: '继续录音', onPressed: onContinue)
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Center(
                  child: TextButton(
                    onPressed: onEnd,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 49,
                          height: 49,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFFF0F3F9),
                          ),
                          child: const Icon(
                            Icons.call_end,
                            color: Color(0xFF6C7E9B),
                            size: 25,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          endLabel,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF7585A0),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    holdControl,
                    const SizedBox(height: 8),
                    Text(
                      recording ? '松开完成' : '按住录音',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: recording
                            ? const Color(0xFFDF4C5B)
                            : const Color(0xFF5D77A4),
                      ),
                    ),
                  ],
                ),
              ),
              const Expanded(child: SizedBox()),
            ],
          ),
      ],
    );
  }
}

/// Integrated Demo capture. Recording and recovery are still owned by the page.
class _ProfessionalQuestions extends StatelessWidget {
  const _ProfessionalQuestions({
    required this.state,
    required this.holdControl,
    this.retryPrompt,
    required this.pinnedControls,
    required this.notices,
  });

  final bool pinnedControls;
  final List<Widget> notices;
  final ChatCloneState state;
  final Widget holdControl;
  final VoidCallback? retryPrompt;

  @override
  Widget build(BuildContext context) {
    final count = state.bank?.questions.length ?? 0;
    final index = state.questionIndex + 1;
    final seconds = state.elapsedMs ~/ 1000;
    final timer =
        '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    final recording = state.phase == ChatClonePhase.recording;
    final compact = MediaQuery.sizeOf(context).height <= 640;
    final (status, hint, controlLabel) = switch (state.phase) {
      ChatClonePhase.loading => ('正在加载问题…', '听完问题后，按住下方按钮回答。', '按住录音'),
      ChatClonePhase.speaking when retryPrompt != null => (
        '提问暂不可用',
        '请先重试，再回答本题。',
        '按住录音',
      ),
      ChatClonePhase.speaking => ('听我说', '听完问题后，按住下方按钮回答。', '听完再录'),
      ChatClonePhase.permission => ('正在检查麦克风权限…', '听完问题后，按住下方按钮回答。', '按住录音'),
      ChatClonePhase.recording => ('正在录音', '正在录音，说完后松开。', '松开结束'),
      ChatClonePhase.saving => ('正在处理录音…', '通过声纹比对并保存后进入下一题。', '处理中…'),
      ChatClonePhase.paused => ('录音已暂停', '按住按钮继续回答。', '继续录音'),
      _ => ('按住录音', '放轻松，像平时聊天一样回答，每题录音至少 5 秒。', '按住录音'),
    };
    final contentStyle = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: const Color(0xFF667085), height: 1.8);
    final number = Text(
      count == 0 ? '准备中' : '$index / $count',
      textAlign: TextAlign.end,
      style: const TextStyle(fontSize: 12, color: Color(0xFF8193B4)),
    );
    final clock = Semantics(
      label: '本题已录音 $seconds 秒',
      child: Text(
        timer,
        key: const ValueKey('chat-clone-recording-timer'),
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 16,
          letterSpacing: 2,
          color: Color(0xFF98A2B3),
        ),
      ),
    );
    final label = Text(
      controlLabel,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 13,
        color: recording ? const Color(0xFFDF4C5B) : const Color(0xFF5D77A4),
      ),
    );
    final waveHeight = pinnedControls ? 48.0 : (compact ? 75.0 : 105.0);
    final wave = FractionallySizedBox(
      widthFactor: .86,
      child: recording && !MediaQuery.disableAnimationsOf(context)
          ? ChatCloneAnimatedWaveform(height: waveHeight)
          : ChatCloneWaveform(
              key: const ValueKey('chat-clone-recording-wave'),
              height: waveHeight,
              level: .75,
            ),
    );
    final question = <Widget>[
      Semantics(
        liveRegion: true,
        child: Text(
          status,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 22,
            height: 1.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      SizedBox(height: pinnedControls ? 4 : 10),
      Semantics(
        key: const ValueKey('chat-clone-recording-hint'),
        liveRegion: state.voiceprintRejected || state.voiceprintUnavailable,
        child: Text(
          state.voiceprintUnavailable
              ? '声音比对异常，请重新录制本题'
              : state.voiceprintRejected
              ? '未能确认是本人声音，请重新录制这一题。'
              : hint,
          textAlign: TextAlign.center,
          style: contentStyle?.copyWith(fontSize: 13),
        ),
      ),
      if (retryPrompt != null) ...[
        SizedBox(height: pinnedControls ? 4 : 12),
        Text('问题播放失败，请重试', textAlign: TextAlign.center, style: contentStyle),
        TextButton(
          key: const ValueKey('chat-clone-prompt-retry'),
          onPressed: retryPrompt,
          child: const Text('重试'),
        ),
      ],
      SizedBox(height: pinnedControls ? 8 : 20),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          key: const ValueKey('chat-clone-question-progress'),
          value: count == 0 ? null : index / count,
          minHeight: 4,
          backgroundColor: const Color(0xFFE7ECF6),
        ),
      ),
      SizedBox(height: pinnedControls ? 8 : 16),
      ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: pinnedControls ? 0 : (compact ? 90 : 96),
        ),
        child: Align(
          alignment: Alignment.topLeft,
          child: Text(
            state.question?.text ?? '',
            style: contentStyle?.copyWith(fontSize: 15),
          ),
        ),
      ),
    ];
    if (pinnedControls) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            number,
            clock,
            wave,
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...question, ...notices],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [holdControl, const SizedBox(height: 4), label],
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        number,
        const SizedBox(height: 22),
        clock,
        const SizedBox(height: 16),
        wave,
        const SizedBox(height: 20),
        ...question,
        const SizedBox(height: 20),
        holdControl,
        const SizedBox(height: 8),
        label,
      ],
    );
  }
}
