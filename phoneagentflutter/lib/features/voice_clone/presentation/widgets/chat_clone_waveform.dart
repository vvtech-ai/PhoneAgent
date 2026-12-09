import 'dart:math' as math;

import 'package:flutter/material.dart';

class ChatCloneWaveform extends StatelessWidget {
  const ChatCloneWaveform({
    super.key,
    this.color,
    this.level = 0,
    this.height = 105,
    this.phase,
  });
  final Color? color;
  final double level, height;
  final double? phase;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      child: CustomPaint(
        painter: _VoiceWavePainter(
          color ?? Theme.of(context).colorScheme.primary,
          level,
          phase,
        ),
      ),
    ),
  );
}

/// Runs only while the recording UI is showing its active waveform.
class ChatCloneAnimatedWaveform extends StatefulWidget {
  const ChatCloneAnimatedWaveform({super.key, required this.height});
  final double height;

  @override
  State<ChatCloneAnimatedWaveform> createState() => _AnimatedWaveformState();
}

class _AnimatedWaveformState extends State<ChatCloneAnimatedWaveform>
    with SingleTickerProviderStateMixin {
  late final _cycle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _cycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _cycle,
    builder: (context, _) => ChatCloneWaveform(
      key: const ValueKey('chat-clone-recording-wave'),
      height: widget.height,
      level: .75,
      phase: _cycle.value,
    ),
  );
}

class _VoiceWavePainter extends CustomPainter {
  const _VoiceWavePainter(this.color, this.level, this.phase);
  final Color color;
  final double level;
  final double? phase;
  static const heights = <double>[
    4,
    8,
    12,
    14,
    13,
    18,
    28,
    39,
    48,
    31,
    21,
    47,
    66,
    88,
    66,
    53,
    41,
    29,
    36,
    27,
    18,
    22,
    31,
    42,
    29,
    20,
    13,
    9,
    5,
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width * .86;
    final step = width / heights.length;
    final barWidth = (step * .5).clamp(2.0, 6.0);
    final left = (size.width - width) / 2;
    for (var i = 0; i < heights.length; i++) {
      final distance = ((i - 13).abs() / 16).clamp(0.0, 1.0);
      final cycle = phase;
      final modulation = cycle == null
          ? 1.0
          : .76 + .24 * math.sin(2 * math.pi * cycle - i * .43);
      final height =
          heights[i] * (size.height / 105) * (.12 + level * .88) * modulation;
      final paint = Paint()
        ..color = color.withValues(alpha: 1 - distance * .75);
      final rect = Rect.fromCenter(
        center: Offset(left + (i + .5) * step, size.height / 2),
        width: barWidth,
        height: height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(barWidth / 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_VoiceWavePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.level != level ||
      oldDelegate.phase != phase;
}
