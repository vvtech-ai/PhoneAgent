import 'package:flutter/material.dart';

import '../../../../core/design/native_card_style.dart';
import '../../../../core/design/native_gradient_action.dart';
import 'chat_clone_clip_player.dart';
import '../controller/chat_clone_state.dart';
import '../../domain/chat_clone_session.dart';

class ChatCloneReview extends StatelessWidget {
  const ChatCloneReview({
    super.key,
    required this.state,
    this.professional = false,
    required this.onSubmit,
    required this.onPlayClip,
    this.playingQuestionId,
    this.position = Duration.zero,
    this.onSeek,
    this.onRetake,
    this.onRestart,
  });
  final ChatCloneState state;
  final bool professional;
  final VoidCallback? onSubmit;
  final ValueChanged<ChatCloneClip>? onPlayClip;
  final String? playingQuestionId;
  final Duration position;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<String>? onRetake;
  final VoidCallback? onRestart;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!professional) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(
              child: Text(
                '听听，\n平时的自己。',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  height: 1.4,
                ),
              ),
            ),
            NativeGradientAction(
              actionKey: const ValueKey('chat-clone-submit'),
              onPressed: onSubmit,
              label: state.phase == ChatClonePhase.submitting ? '提交中…' : '提交',
            ),
          ],
        ),
        const SizedBox(height: 24),
      ],
      for (final (index, clip) in state.clips.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: NativeCardStyle.decoration,
            child: _ClipContent(
              professional: professional,
              index: index,
              clip: clip,
              question: state.bank!.questions.firstWhere(
                (q) => q.id == clip.questionId,
              ),
              playing: playingQuestionId == clip.questionId,
              onPlay: onPlayClip == null ? null : () => onPlayClip!(clip),
              position: playingQuestionId == clip.questionId
                  ? position
                  : Duration.zero,
              onSeek: playingQuestionId == clip.questionId ? onSeek : null,
              onRetake: onRetake == null
                  ? null
                  : () => onRetake!(clip.questionId),
            ),
          ),
        ),
      if (!professional) ...[
        const SizedBox(height: 12),
        TextButton(
          key: const ValueKey('chat-clone-restart'),
          onPressed: onRestart,
          child: const Text('重新完整聊一次'),
        ),
      ],
    ],
  );
}

class _ClipContent extends StatelessWidget {
  const _ClipContent({
    required this.index,
    required this.professional,
    required this.clip,
    required this.question,
    required this.playing,
    required this.onPlay,
    required this.position,
    required this.onSeek,
    required this.onRetake,
  });
  final int index;
  final bool professional;
  final ChatCloneClip clip;
  final ChatCloneQuestion question;
  final bool playing;
  final VoidCallback? onPlay, onRetake;
  final Duration position;
  final ValueChanged<Duration>? onSeek;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${index + 1}'.padLeft(2, '0'),
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              color: Color(0xFF88A5DC),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  question.title.isEmpty ? '第 ${index + 1} 题' : question.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${(clip.durationMs / 1000).toStringAsFixed(1)} 秒',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF8B97AA),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Text(
        question.text,
        style: const TextStyle(
          fontSize: 14,
          height: 1.7,
          color: Color(0xFF70809A),
        ),
      ),
      const SizedBox(height: 12),
      ChatCloneClipPlayer(
        duration: Duration(milliseconds: clip.durationMs),
        position: position,
        playing: playing,
        onPlay: onPlay,
        onSeek: onSeek,
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: ValueKey('chat-clone-retake-${clip.questionId}'),
          onPressed: onRetake,
          child: Text(professional ? '重新录制' : '补录这题'),
        ),
      ),
    ],
  );
}
