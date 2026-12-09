import 'package:flutter/material.dart';

import '../../../../core/design/native_gradient_action.dart';
import '../../../../core/design/shell_tokens.dart';
import 'native_clone_controls.dart';

class QuickCloneReadyView extends StatelessWidget {
  const QuickCloneReadyView({
    super.key,
    required this.saveRecording,
    required this.saveFocusNode,
    required this.onSave,
    required this.onContinueTraining,
    required this.onFinish,
    required this.onRerecord,
    required this.error,
    this.showProfessional = true,
  });

  final bool? saveRecording;
  final FocusNode saveFocusNode;
  final ValueChanged<bool>? onSave;
  final VoidCallback? onContinueTraining, onFinish, onRerecord;
  final String error;
  final bool showProfessional;

  static const _blue = Color(0xFF1478DC);

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverToBoxAdapter(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: ExcludeSemantics(
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          CircleAvatar(
                            radius: 30,
                            backgroundColor: Color(0xFFE5F1FF),
                            child: Icon(Icons.mic_none_rounded, color: _blue),
                          ),
                          CircleAvatar(
                            radius: 10,
                            backgroundColor: _blue,
                            child: Icon(
                              Icons.check,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '你的快速克隆声音已完成',
                    textAlign: TextAlign.center,
                    style: ShellTokens.cardTitle,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '可用于接下来的 AI 通话',
                    textAlign: TextAlign.center,
                    style: ShellTokens.cardSubtitle,
                  ),
                  if (showProfessional) ...[
                    const SizedBox(height: 24),
                    const Text(
                      '进行专业声音训练',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _blue,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '让 AI 更好地还原你的音色和说话习惯，说话时更自然、更像你。',
                      textAlign: TextAlign.center,
                      style: ShellTokens.cardSubtitle,
                    ),
                    const SizedBox(height: 16),
                    DecoratedBox(
                      decoration: cloneCard(
                        color: const Color(0xFFF1F7FE),
                        border: const Color(0xFFDCEAFA),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Expanded(child: _TrainingFact('录音', '共 8 个问题')),
                            SizedBox(width: 10),
                            Expanded(child: _TrainingFact('训练', '约 5 分钟')),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if ((saveRecording, onSave) case (
                    final checked?,
                    final change?,
                  )) ...[
                    const SizedBox(height: 16),
                    CloneCheckRow(
                      key: const Key('clone-save-recording'),
                      result: true,
                      checked: checked,
                      onChanged: change,
                      focusNode: saveFocusNode,
                      label: '我同意保存本次认证录音，用于本人声音核验及后续声音训练。',
                    ),
                  ],
                  if (error.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      SliverFillRemaining(
        hasScrollBody: false,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showProfessional) ...[
                    NativeGradientAction(
                      label: '进行专业声音训练',
                      onPressed: onContinueTraining,
                    ),
                    const SizedBox(height: 10),
                  ],
                  NativeGradientAction(
                    label: '完成',
                    tone: showProfessional
                        ? NativeActionTone.secondary
                        : NativeActionTone.primary,
                    onPressed: onFinish,
                  ),
                  Center(
                    child: TextButton(
                      onPressed: onRerecord,
                      style: TextButton.styleFrom(
                        foregroundColor: _blue,
                        minimumSize: const Size(0, 48),
                      ),
                      child: const Text('重新录制'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _TrainingFact extends StatelessWidget {
  const _TrainingFact(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(label, textAlign: TextAlign.center, style: ShellTokens.cardSubtitle),
      const SizedBox(height: 6),
      Text(
        value,
        textAlign: TextAlign.center,
        style: ShellTokens.cardTitle.copyWith(color: QuickCloneReadyView._blue),
      ),
    ],
  );
}
