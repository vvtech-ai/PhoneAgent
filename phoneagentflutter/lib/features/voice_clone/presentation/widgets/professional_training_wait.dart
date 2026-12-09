import '../../../../core/design/android_bundled_font.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Shared by the initial submission and the server-confirmed training route.
class ProfessionalTrainingWait extends StatelessWidget {
  const ProfessionalTrainingWait({
    super.key,
    this.resultUnknown = false,
    this.error = '',
    this.onRefresh,
    this.onRestart,
  });
  final bool resultUnknown;
  final String error;
  final VoidCallback? onRefresh, onRestart;

  static Widget footer(VoidCallback? onExit) => SafeArea(
    top: false,
    minimum: const EdgeInsets.fromLTRB(22, 12, 22, 24),
    child: SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onExit,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          backgroundColor: const Color(0xFFF6FAFF),
          foregroundColor: const Color(0xFF187AC5),
          side: const BorderSide(color: Color(0xFFC6DEF4)),
          textStyle: AndroidBundledFont.apply(const TextStyle(fontSize: 15)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: const Text('返回音色页'),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(22, 58, 22, 20),
      children: [
        const Center(
          child: CircleAvatar(
            radius: 38,
            backgroundColor: Color(0xFFEAF4FF),
            child: Icon(
              Icons.mic_none_rounded,
              size: 32,
              color: Color(0xFF1686ED),
            ),
          ),
        ),
        const SizedBox(height: 26),
        const Text(
          '正在训练你的声音',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 22,
            height: 1.4,
            fontWeight: FontWeight.w700,
            color: Color(0xFF202937),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          resultUnknown ? '声音服务暂未返回训练结果，请稍后再查看。' : '预计需要 5 分钟',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            height: 1.6,
            color: Color(0xFF526176),
          ),
        ),
        const SizedBox(height: 18),
        const Center(child: _TrainingMotion()),
        const SizedBox(height: 24),
        const Text(
          '可以先离开，稍后回来查看。',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, height: 1.7, color: Color(0xFF64748B)),
        ),
        if (onRestart != null)
          Center(
            child: TextButton(onPressed: onRestart, child: const Text('另开一轮')),
          ),
        if (error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            error,
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        if (onRefresh != null)
          TextButton(onPressed: onRefresh, child: const Text('刷新训练进度')),
      ],
    ),
  );
}

class _TrainingMotion extends StatefulWidget {
  const _TrainingMotion();
  @override
  State<_TrainingMotion> createState() => _TrainingMotionState();
}

class _TrainingMotionState extends State<_TrainingMotion>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.stop();
      _animation.value = 0;
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(180, 68),
      painter: _TrainingWavePainter(_animation),
    ),
  );
}

class _TrainingWavePainter extends CustomPainter {
  _TrainingWavePainter(this.animation) : super(repaint: animation);
  final Animation<double> animation;
  static const blue = Color(0xFF218AEE);

  double _ease(double start, double end, double t) {
    final p = ((t - start) / (end - start)).clamp(0.0, 1.0);
    return p * p * (3 - 2 * p);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final time = animation.value * 4.2;
    final center = size.height / 2;
    final text = TextPainter(
      text: TextSpan(
        text: 'Training...',
        style: AndroidBundledFont.apply(
          const TextStyle(fontSize: 22, color: blue),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final left = (size.width - text.width) / 2;
    final top = center - text.height / 2;
    final textOffset = Offset(left, top);
    if (time <= .4 || time >= 3.75) {
      text.paint(canvas, textOffset);
      text.dispose();
      return;
    }
    final crest = -.4 + 1.8 * _ease(.65, 3.4, time);
    final paint = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    for (var x = 0.0; x < text.width; x += 2) {
      final n = x / text.width;
      final offset = n * .65;
      final mix =
          _ease(.4 + offset, 1.05 + offset, time) *
          (1 - _ease(2.45 + offset, 3.1 + offset, time));
      if (mix < 1) {
        final strip = Rect.fromLTWH(
          left + x,
          top,
          math.min(2, text.width - x),
          text.height,
        );
        if (mix == 0) {
          canvas.save();
        } else {
          canvas.saveLayer(
            strip,
            Paint()..color = Colors.white.withValues(alpha: 1 - mix),
          );
        }
        canvas.clipRect(strip, doAntiAlias: false);
        text.paint(canvas, textOffset);
        canvas.restore();
      }
      if (mix == 0) continue;
      final swell = math.exp(-math.pow((n - crest) / .25, 2));
      final length =
          (5 + 21 * (.35 + .65 * math.sin(math.pi * n)) * swell) * mix;
      paint.color = blue.withValues(alpha: mix);
      final position = left + x + (left + x - size.width / 2) * .12 * mix;
      canvas.drawLine(
        Offset(position, center - length),
        Offset(position, center + length),
        paint,
      );
    }
    text.dispose();
  }

  @override
  bool shouldRepaint(_TrainingWavePainter oldDelegate) =>
      oldDelegate.animation != animation;
}
