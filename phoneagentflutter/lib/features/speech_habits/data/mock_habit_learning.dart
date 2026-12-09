import '../domain/habit_library.dart';
import '../domain/habit_recording.dart';

class MockHabitLearning implements HabitLearning {
  const MockHabitLearning();

  static const _lines = [
    (speaker: HabitSpeaker.a, text: '您好，您现在方便吗？', end: 45, energy: 0.50),
    (speaker: HabitSpeaker.b, text: '好，知道了。', end: 68, energy: 0.66),
    (speaker: HabitSpeaker.a, text: '我先说一下进度。', end: 100, energy: 0.77),
  ];

  @override
  List<String> traits(Iterable<HabitSpeaker> speakers) {
    final samples = speakers.toList();
    final replies = samples
        .where((speaker) => speaker == HabitSpeaker.b)
        .length;
    if (replies * 2 > samples.length) {
      return ['', '', '', '回应简短，先确认收到。', '好，知道了。', '工作进度', ''];
    }
    return ['', '', '', '客气，先说结论，再确认对方是否方便。', '我先说一下进度。', '工作进度', ''];
  }

  @override
  String transcript(HabitClip clip, HabitSpeaker speaker) {
    final lines = dialogue(clip);
    return lines
        .where((line) => line.speaker == speaker)
        .map((line) => line.text)
        .join();
  }

  @override
  List<HabitSpeechLine> dialogue(HabitClip clip) {
    final duration = clip.endMs - clip.startMs;
    final lines = <HabitSpeechLine>[];
    var start = clip.startMs;
    for (final (index, line) in _lines.take(duration).indexed) {
      final end =
          clip.startMs +
          (duration < _lines.length
              ? index + 1
              : (duration * line.end / 100).round());
      lines.add(
        HabitSpeechLine(
          line.speaker,
          line.text,
          HabitClip('${clip.id}:line:$index', start, end),
          line.energy,
        ),
      );
      start = end;
    }
    return lines;
  }
}
