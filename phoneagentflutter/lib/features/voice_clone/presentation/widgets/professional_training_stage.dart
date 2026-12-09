import 'package:flutter/material.dart';

import '../../../../core/design/native_card_style.dart';
import '../../../../core/design/native_gradient_action.dart';
import '../../data/api_professional_clone.dart';

class ProfessionalTrainingStage extends StatelessWidget {
  const ProfessionalTrainingStage({
    super.key,
    required this.status,
    required this.error,
    required this.actionLabel,
    required this.onAction,
    this.onPoints,
  });
  final ProfessionalCloneStatus? status;
  final String error, actionLabel;
  final VoidCallback onAction;
  final VoidCallback? onPoints;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (title, copy) = switch (status) {
      ProfessionalCloneStatus.failed => ('这次训练未完成', '录音已保留，请重新尝试。'),
      ProfessionalCloneStatus.certificationRequired => (
        '完成本人认证',
        '请完成本人认证后继续专业训练。',
      ),
      _ => ('进行专业声音训练', '让 AI 更好地还原你的音色和说话习惯，说话时更自然、更像你。'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.colorScheme.primaryContainer,
            ),
            child: Icon(
              Icons.mic_none_rounded,
              color: theme.colorScheme.primary,
              size: 32,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          copy,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 24),
        if (status == null || status == ProfessionalCloneStatus.recording)
          Container(
            decoration: NativeCardStyle.decoration,
            padding: const EdgeInsets.all(16),
            child: const Row(
              children: [
                Expanded(
                  child: _TrainingTime(label: '录音', time: '共 8 个问题'),
                ),
                Expanded(
                  child: _TrainingTime(label: '训练', time: '约 5 分钟'),
                ),
              ],
            ),
          ),
        const SizedBox(height: 24),
        NativeGradientAction(label: actionLabel, onPressed: onAction),
        if (error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(error, style: TextStyle(color: theme.colorScheme.error)),
        ],
        if (onPoints != null)
          TextButton(onPressed: onPoints, child: const Text('查看积分')),
      ],
    );
  }
}

class _TrainingTime extends StatelessWidget {
  const _TrainingTime({required this.label, required this.time});
  final String label, time;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(label, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 4),
      Text(
        time,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleSmall,
      ),
    ],
  );
}
