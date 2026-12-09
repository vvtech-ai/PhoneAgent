part of 'habit_profile_recording_page.dart';

class _TranscriptAxis extends StatelessWidget {
  const _TranscriptAxis({
    required this.lines,
    required this.groups,
    required this.duration,
    required this.selected,
    required this.onSelect,
    required this.canListen,
  });

  final List<_TranscriptLine> lines;
  final List<String> groups;
  final int duration;
  final _TranscriptLine? selected;
  final ValueChanged<_TranscriptLine> onSelect;
  final bool canListen;

  static const _tracks = [_transcriptMine, Color(0xff8e8e93)];

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xffdfe8f5)),
      gradient: const LinearGradient(
        colors: [Color(0xffe7edf7), Colors.white],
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
                '情绪时间轴',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            for (final (index, group) in groups.indexed) ...[
              Icon(Icons.horizontal_rule, color: _tracks[index], size: 14),
              Text(group, style: _transcriptMeta),
              const SizedBox(width: 5),
            ],
          ],
        ),
        if (lines.any((line) => line.level != null)) ...[
          const SizedBox(height: 8),
          _row(
            '强',
            height: 96,
            child: LayoutBuilder(
              builder: (_, constraints) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                key: const ValueKey('transcript-curve'),
                onTapUp: (event) {
                  final time =
                      event.localPosition.dx / constraints.maxWidth * duration;
                  double distance(_TranscriptLine line) =>
                      (time - time.clamp(line.startMs!, line.endMs!)).abs();
                  onSelect(
                    lines.reduce((a, b) => distance(a) <= distance(b) ? a : b),
                  );
                },
                child: CustomPaint(
                  painter: _TranscriptCurve(
                    lines,
                    groups,
                    duration,
                    _tracks,
                    selected?.index,
                  ),
                ),
              ),
            ),
            bottomLabel: '弱',
          ),
        ],
        const SizedBox(height: 6),
        for (final group in groups) ...[
          _row(group, height: 13, child: _track(group)),
          const SizedBox(height: 6),
        ],
        Padding(
          padding: const EdgeInsets.only(left: 28),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final time in [0, duration ~/ 2, duration])
                Text(_transcriptTime(time), style: _transcriptMeta),
            ],
          ),
        ),
        if (selected != null || canListen)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0xfff1f2f5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: selected == null
                ? const Text('点时间轴上任一处，听那一句', style: _transcriptMeta)
                : Row(
                    key: const ValueKey('transcript-selection'),
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        flex: 4,
                        child: Wrap(
                          spacing: 7,
                          runSpacing: 3,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (selected!.startMs case final start?)
                              Text(
                                _transcriptTime(start),
                                style: _transcriptMeta,
                              ),
                            if (selected!.speaker.isNotEmpty)
                              Text(selected!.speaker, style: _transcriptMeta),
                            if (selected!.hasTone) ...[
                              Text(
                                selected!.tone!,
                                style: TextStyle(
                                  color: selected!.color,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              _TranscriptIntensity(
                                selected!.level!,
                                selected!.color,
                              ),
                              Text(
                                selected!.percentage,
                                style: _transcriptMeta,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 5,
                        child: Text(
                          selected!.text,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
          ),
      ],
    ),
  );

  Widget _row(
    String label, {
    required double height,
    required Widget child,
    String? bottomLabel,
  }) {
    const labelStyle = TextStyle(fontSize: 10, color: _transcriptMuted);
    return Row(
      children: [
        SizedBox(
          width: 28,
          child: bottomLabel == null
              ? Text(label, style: labelStyle)
              : SizedBox(
                  height: height,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(label, style: labelStyle),
                      Text(bottomLabel, style: labelStyle),
                    ],
                  ),
                ),
        ),
        Expanded(
          child: SizedBox(height: height, child: child),
        ),
      ],
    );
  }

  Widget _track(String group) => LayoutBuilder(
    builder: (_, constraints) {
      final width = constraints.maxWidth;
      return Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xffeceef2),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          for (final line in lines.where((line) => line.speaker == group))
            Positioned(
              left: line.startMs! / duration * width,
              width: (line.endMs! - line.startMs!) / duration * width,
              top: 0,
              bottom: 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: .5),
                child: Material(
                  color: selected?.index == line.index
                      ? _tracks.first
                      : line.hasTone && line.tone != '平稳'
                      ? line.swatch.withValues(alpha: .45 + .55 * line.level!)
                      : _tracks.last.withValues(alpha: line.hasTone ? .3 : .18),
                  borderRadius: BorderRadius.circular(4),
                  child: InkWell(
                    key: ValueKey(('transcript-range', line.index)),
                    onTap: () => onSelect(line),
                    child: Semantics(
                      button: true,
                      selected: selected?.index == line.index,
                      label: line.text,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _TranscriptCurve extends CustomPainter {
  const _TranscriptCurve(
    this.lines,
    this.groups,
    this.duration,
    this.colors,
    this.selectedIndex,
  );

  final List<_TranscriptLine> lines;
  final List<String> groups;
  final int duration;
  final List<Color> colors;
  final int? selectedIndex;

  static Offset point(_TranscriptLine line, int duration, Size size) => Offset(
    (line.startMs! + line.endMs!) / 2 / duration * size.width,
    6 + (size.height - 12) * (1 - line.level!),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = const Color(0xffe8edf4);
    for (final fraction in [.25, .5, .75]) {
      final y = size.height * fraction;
      for (var x = 0.0; x + 5 <= size.width; x += 11) {
        canvas.drawLine(Offset(x, y), Offset(x + 5, y), grid);
      }
    }
    for (final (index, group) in groups.indexed) {
      final groupLines =
          lines
              .where((line) => line.speaker == group && line.level != null)
              .toList()
            ..sort(
              (a, b) =>
                  (a.startMs! + a.endMs!).compareTo(b.startMs! + b.endMs!),
            );
      final points = groupLines
          .map((line) => point(line, duration, size))
          .toList();
      final paint = Paint()
        ..color = colors[index]
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      if (points.length > 1) {
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        for (var i = 1; i < points.length; i++) {
          final previous = points[i - 1];
          final next = points[i];
          final middle = (previous.dx + next.dx) / 2;
          path.cubicTo(middle, previous.dy, middle, next.dy, next.dx, next.dy);
        }
        if (index == 0) {
          final area = Path.from(path)
            ..lineTo(points.last.dx, size.height)
            ..lineTo(points.first.dx, size.height)
            ..close();
          canvas.drawPath(
            area,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colors[index].withValues(alpha: .22),
                  colors[index].withValues(alpha: 0),
                ],
              ).createShader(Offset.zero & size),
          );
        }
        canvas.drawPath(path, paint);
      }
      for (final (i, location) in points.indexed) {
        final line = groupLines[i];
        final steady = line.tone == '平稳';
        final radius = line.index == selectedIndex
            ? 6.0
            : steady
            ? 2.5
            : 4.0;
        canvas.drawCircle(
          location,
          radius + 1.5,
          Paint()..color = Colors.white,
        );
        canvas.drawCircle(
          location,
          radius,
          Paint()..color = steady ? colors[index] : line.swatch,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_TranscriptCurve oldDelegate) =>
      oldDelegate.lines != lines ||
      oldDelegate.groups != groups ||
      oldDelegate.duration != duration ||
      oldDelegate.selectedIndex != selectedIndex;
}
