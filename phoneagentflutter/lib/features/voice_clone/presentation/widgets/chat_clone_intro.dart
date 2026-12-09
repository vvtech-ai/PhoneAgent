import 'package:flutter/material.dart';

import '../../../../core/design/native_gradient_action.dart';
import 'chat_clone_waveform.dart';

/// Demo content hierarchy with native page chrome and the app's shared action.
class ChatCloneIntro extends StatelessWidget {
  const ChatCloneIntro({
    super.key,
    required this.onStart,
    this.retry = false,
    this.questionCount,
    this.professional = false,
  });
  final VoidCallback onStart;
  final bool retry, professional;
  final int? questionCount;

  @override
  Widget build(BuildContext context) {
    if (professional) return const _ProfessionalIntroduction();
    final blue = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: blue,
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.graphic_eq,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 9),
            const Expanded(
              child: Text(
                'PhoneAgent',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 32),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: '聊一会儿，\n留下'),
              TextSpan(
                text: '你的声音。',
                style: TextStyle(color: blue),
              ),
            ],
          ),
          style: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          '我来提问，你按住回答。\n像平时说话一样，自然说就好。',
          style: TextStyle(fontSize: 15, height: 1.9, color: Color(0xFF7B879B)),
        ),
        const SizedBox(height: 12),
        const ChatCloneWaveform(key: ValueKey('chat-clone-intro-wave')),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 4,
          children: [
            if (questionCount != null)
              Text('$questionCount 个问题', style: _metaStyle),
            Text('每题 5～60 秒', style: _metaStyle),
            const Text('·', style: _metaStyle),
            const Text('可随时结束', style: _metaStyle),
          ],
        ),
        const SizedBox(height: 24),
        const _Step(number: '①', text: '找个安静的地方，建议戴耳机'),
        const _Step(number: '②', text: '听完按住录音，松开进入下一题'),
        const _Step(number: '③', text: '结束后，听听自己的录音', divider: false),
        const SizedBox(height: 24),
        NativeGradientAction(
          actionKey: const ValueKey('chat-clone-start'),
          label: retry ? '重新开始' : '开始录音',
          onPressed: onStart,
        ),
      ],
    );
  }

  static const _metaStyle = TextStyle(
    fontSize: 11,
    color: Color(0xFF8B97AA),
    height: 1.5,
  );
}

class _ProfessionalIntroduction extends StatelessWidget {
  const _ProfessionalIntroduction();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: (MediaQuery.sizeOf(context).height * .11).clamp(24.0, 90.0),
      ),
      const FractionallySizedBox(
        widthFactor: .86,
        child: ChatCloneWaveform(
          key: ValueKey('chat-clone-intro-wave'),
          level: .8,
        ),
      ),
      const SizedBox(height: 20),
      Text(
        '我们会通过问答采集你的声音。\n请找个安静的地方，放轻松自然回答。',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge
            ?.copyWith(height: 1.8, color: const Color(0xFF667085)),
      ),
    ],
  );
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text, this.divider = true});
  final String number, text;
  final bool divider;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: divider
        ? const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0xFFE6EBF3))),
          )
        : null,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          number,
          style: const TextStyle(
            fontSize: 16,
            height: 1.5,
            color: Color(0xFF8AA8E0),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              height: 1.8,
              color: Color(0xFF72809A),
            ),
          ),
        ),
      ],
    ),
  );
}
