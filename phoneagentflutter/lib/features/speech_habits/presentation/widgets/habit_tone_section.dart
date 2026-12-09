import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/habit_library.dart';
import 'habit_surface.dart';

class HabitToneSection extends StatelessWidget {
  const HabitToneSection({
    super.key,
    required this.tags,
    required this.utterance,
    required this.onSample,
    required this.onPreview,
  });

  final List<HabitToneTag> tags;
  final String utterance;
  final ValueChanged<int> onSample;
  final VoidCallback onPreview;

  static const colors = [
    Color(0xff7cc8f8),
    Color(0xfff26944),
    Color(0xffde5699),
  ];
  static Color _color(int index) => colors[index % colors.length];
  String get _percentage => '${(100 / tags.length).round()}%';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const HabitSectionLabel('语气'),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xffe6effa), Colors.white],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          border: Border.all(color: const Color(0xffd7e6f9)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox.square(
                  dimension: 124,
                  child: CustomPaint(
                    painter: _ToneRing(
                      List.filled(tags.length, 1 / tags.length),
                    ),
                    child: const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '生动',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '生动程度 61%',
                            style: TextStyle(color: habitMuted, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    children: [
                      for (var i = 0; i < tags.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(Icons.circle, color: _color(i), size: 8),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(tags[i].name.split('、').first),
                              ),
                              Text(
                                _percentage,
                                style: const TextStyle(
                                  color: habitMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              '模拟语气分布',
              style: TextStyle(color: habitMuted, fontSize: 12),
            ),
          ],
        ),
      ),
      const HabitSectionLabel('常用语气'),
      HabitCard(
        child: Column(
          children: [
            for (var i = 0; i < tags.length; i++) ...[
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 9,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: _color(i).withValues(alpha: 0.17),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                child: Text(
                                  tags[i].name,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 72,
                              child: LinearProgressIndicator(
                                value: 1 / tags.length,
                                minHeight: 4,
                                borderRadius: BorderRadius.circular(4),
                                color: _color(i),
                                backgroundColor: const Color(0xffe9eaec),
                              ),
                            ),
                            Text(
                              _percentage,
                              style: const TextStyle(
                                color: habitMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          tags[i].description,
                          style: const TextStyle(
                            color: habitMuted,
                            fontSize: 12,
                          ),
                        ),
                        Text('“$utterance”'),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: '试听原声',
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xffe7f2ff),
                    ),
                    onPressed: () => onSample(i),
                    icon: const Icon(
                      Icons.volume_up_outlined,
                      color: habitBlue,
                    ),
                  ),
                ],
              ),
              if (i < tags.length - 1) const Divider(height: 20),
            ],
          ],
        ),
      ),
      const SizedBox(height: 8),
      HabitButton('试听', onPressed: onPreview),
    ],
  );
}

class HabitToneTagTile extends StatelessWidget {
  const HabitToneTagTile({
    super.key,
    required this.title,
    required this.index,
    this.share,
    this.description,
    this.example,
    this.onListen,
  });
  final String title;
  final int index;
  final double? share;
  final String? description, example;
  final VoidCallback? onListen;

  @override
  Widget build(BuildContext context) {
    final color = HabitToneSection._color(index);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.17),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(title),
                    ),
                  ),
                  if (share case final value?) ...[
                    SizedBox(
                      width: 72,
                      child: LinearProgressIndicator(
                        value: value,
                        minHeight: 4,
                        color: color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Text(
                      '${(value * 100).round()}%',
                      style: const TextStyle(color: habitMuted, fontSize: 12),
                    ),
                  ],
                ],
              ),
              if (description case final value? when value.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  value,
                  style: const TextStyle(color: habitMuted, fontSize: 12),
                ),
              ],
              if (example case final value? when value.isNotEmpty)
                Text('“$value”'),
            ],
          ),
        ),
        if (onListen != null)
          IconButton.filledTonal(
            tooltip: '听原话',
            onPressed: onListen,
            icon: const Icon(
              Icons.volume_up_outlined,
              size: 17,
              color: habitBlue,
            ),
          ),
      ],
    );
  }
}

class HabitToneDistribution extends StatelessWidget {
  const HabitToneDistribution({
    super.key,
    required this.moods,
    required this.level,
    required this.lines,
  });

  final List<({String label, double share})> moods;
  final double? level;
  final int lines;

  @override
  Widget build(BuildContext context) {
    final intensity = level;
    return HabitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (moods.isNotEmpty || intensity != null)
            Row(
              children: [
                if (moods.isNotEmpty)
                  SizedBox.square(
                    dimension: MediaQuery.sizeOf(context).width < 350
                        ? 84
                        : 112,
                    child: CustomPaint(
                      painter: _ToneRing(
                        moods.map((mood) => mood.share).toList(),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            children: [
                              if (intensity != null) ...[
                                Text(
                                  intensity < .42
                                      ? '平缓'
                                      : intensity < .58
                                      ? '适中'
                                      : '偏激动',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 17,
                                  ),
                                ),
                                Text(
                                  '激动程度 ${(intensity * 100).round()}%',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: habitMuted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (intensity != null && moods.isEmpty)
                        Text('激动程度 ${(intensity * 100).round()}%'),
                      for (final (index, mood) in moods.indexed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.circle,
                                color: HabitToneSection._color(index),
                                size: 8,
                              ),
                              const SizedBox(width: 7),
                              Expanded(child: Text(mood.label)),
                              Text('${(mood.share * 100).round()}%'),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(height: 6),
          Text(
            '从 $lines 句你说的话里听出来的',
            style: const TextStyle(color: habitMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _ToneRing extends CustomPainter {
  const _ToneRing(this.shares);

  final List<double> shares;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(6, 6, size.width - 12, size.height - 12);
    var start = -math.pi / 2;
    for (final (i, share) in shares.indexed) {
      final sweep = share * 2 * math.pi;
      if (sweep <= 0) continue;
      final gap = math.min(0.02, sweep / 8);
      canvas.drawArc(
        rect,
        start + gap,
        sweep - 2 * gap,
        false,
        Paint()
          ..color = HabitToneSection._color(i)
          ..strokeWidth = 11
          ..style = PaintingStyle.stroke,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _ToneRing oldDelegate) =>
      oldDelegate.shares.length != shares.length ||
      shares.indexed.any((entry) => oldDelegate.shares[entry.$1] != entry.$2);
}
