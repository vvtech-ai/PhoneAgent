import 'package:flutter/material.dart';

import '../../domain/habit_recording.dart';
import 'habit_surface.dart';

class HabitSpeechTimeline extends StatelessWidget {
  const HabitSpeechTimeline({
    super.key,
    required this.clip,
    required this.lines,
    required this.onSelect,
    this.self,
    this.selected,
    this.playing = false,
  });

  final HabitClip clip;
  final List<HabitSpeechLine> lines;
  final ValueChanged<HabitSpeechLine> onSelect;
  final HabitSpeaker? self;
  final HabitSpeechLine? selected;
  final bool playing;

  static const _palette = [habitBlue, Color(0xfff07551), Color(0xffdc659a)];

  @override
  Widget build(BuildContext context) {
    final duration = clip.endMs - clip.startMs;
    final speakers = self == HabitSpeaker.b
        ? HabitSpeaker.values.reversed
        : HabitSpeaker.values;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xffdce9fb)),
        gradient: const LinearGradient(
          colors: [Color(0xffe6effa), Colors.white],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '模拟情绪时间线',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              for (final (index, speaker) in speakers.indexed) ...[
                if (index > 0) const SizedBox(width: 9),
                Icon(
                  Icons.horizontal_rule,
                  color: index == 0 ? habitBlue : habitMuted,
                  size: 15,
                ),
                Text(_speakerLabel(speaker), style: _muted),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const SizedBox(
                width: 28,
                height: 112,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('高', style: _muted),
                    Text('低', style: _muted),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (point) {
                      final fraction =
                          point.localPosition.dx / constraints.maxWidth;
                      final offset =
                          clip.startMs +
                          (fraction.clamp(0.0, 1.0) * duration).floor();
                      onSelect(
                        lines.firstWhere(
                          (line) => offset < line.range.endMs,
                          orElse: () => lines.last,
                        ),
                      );
                    },
                    child: SizedBox(
                      height: 112,
                      child: CustomPaint(
                        painter: _SpeechCurve(clip, lines, speakers.first),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          for (final speaker in speakers) ...[
            const SizedBox(height: 7),
            Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(_speakerLabel(speaker), style: _muted),
                ),
                for (final (index, line) in lines.indexed)
                  Expanded(
                    flex: line.range.endMs - line.range.startMs,
                    child: line.speaker == speaker
                        ? Semantics(
                            button: true,
                            selected: selected?.range.id == line.range.id,
                            label: '试听时间线第 ${index + 1} 句',
                            child: InkWell(
                              onTap: () => onSelect(line),
                              borderRadius: BorderRadius.circular(4),
                              child: _bar(
                                speaker == speakers.first
                                    ? _palette[index % _palette.length]
                                    : const Color(0xffcbd2da),
                              ),
                            ),
                          )
                        : _bar(const Color(0xffedf0f3)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 9),
          Padding(
            padding: const EdgeInsets.only(left: 28),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final time in [0, duration ~/ 2, duration])
                  Text(habitElapsed(time), style: _muted),
              ],
            ),
          ),
          const SizedBox(height: 9),
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xfff2f4f6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    playing ? Icons.graphic_eq : Icons.volume_up_outlined,
                    color: habitMuted,
                    size: 16,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      selected?.text ?? '点时间线上任一处，听那一句',
                      style: _muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _speakerLabel(HabitSpeaker speaker) => self == null
      ? speaker.label
      : speaker == self
      ? '我'
      : '对方';

  static Widget _bar(Color color) => Container(
    height: 14,
    margin: const EdgeInsets.symmetric(horizontal: 0.5),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(4),
    ),
  );

  static const _muted = TextStyle(color: habitMuted, fontSize: 11);
}

class _SpeechCurve extends CustomPainter {
  const _SpeechCurve(this.clip, this.lines, this.activeSpeaker);

  final HabitClip clip;
  final List<HabitSpeechLine> lines;
  final HabitSpeaker activeSpeaker;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = const Color(0xffe6ecf4);
    for (final fraction in [0.25, 0.50, 0.75]) {
      final y = size.height * fraction;
      for (var x = 0.0; x < size.width; x += 12) {
        canvas.drawLine(
          Offset(x, y),
          Offset((x + 5).clamp(0.0, size.width), y),
          grid,
        );
      }
    }
    final duration = clip.endMs - clip.startMs;
    final points = [
      for (final line in lines)
        Offset(
          (line.range.startMs + line.range.endMs - 2 * clip.startMs) *
              size.width /
              (2 * duration),
          size.height * (1 - line.energy),
        ),
    ];
    final activePoints = [
      for (final (index, point) in points.indexed)
        if (lines[index].speaker == activeSpeaker) point,
    ];
    if (activePoints.length > 1) _drawCurve(canvas, size, activePoints);
    for (final (index, point) in points.indexed) {
      final active = lines[index].speaker == activeSpeaker;
      canvas.drawCircle(point, 4.5, Paint()..color = Colors.white);
      canvas.drawCircle(
        point,
        3.5,
        Paint()
          ..color = active
              ? HabitSpeechTimeline._palette[index %
                    HabitSpeechTimeline._palette.length]
              : habitMuted,
      );
    }
  }

  void _drawCurve(Canvas canvas, Size size, List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final start = points[i - 1];
      final end = points[i];
      final middle = (start.dx + end.dx) / 2;
      path.cubicTo(middle, start.dy, middle, end.dy, end.dx, end.dy);
    }
    final fill = Path.from(path)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x337cb8ff), Color(0x007cb8ff)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = habitBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
  }

  @override
  bool shouldRepaint(covariant _SpeechCurve oldDelegate) =>
      oldDelegate.clip.id != clip.id ||
      oldDelegate.lines != lines ||
      oldDelegate.activeSpeaker != activeSpeaker;
}
