part of 'habit_recording_page.dart';

class _LearnedRecordingDetail extends StatelessWidget {
  const _LearnedRecordingDetail({
    required this.recording,
    required this.index,
    required this.learnedIds,
    required this.onSelected,
    required this.part,
    required this.fullRecording,
    required this.playbackFeedback,
  });

  final HabitRecording recording;
  final int index;
  final Set<String> learnedIds;
  final ValueChanged<int> onSelected;
  final Widget part;
  final Widget? fullRecording;
  final Widget playbackFeedback;

  @override
  Widget build(BuildContext context) => _RecordingDetailSurface(
    children: [
      const SizedBox(height: 7),
      Text(
        habitRecordingTitle(recording.startedAt),
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      Text(
        '${recording.name} · ${recording.source} · ${habitElapsed(recording.durationMs)}',
        style: const TextStyle(color: habitMuted, fontSize: 12),
      ),
      const Padding(
        padding: EdgeInsets.only(top: 25, bottom: 8),
        child: Text(
          '录音片段',
          style: TextStyle(
            color: habitMuted,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      _RecordingCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HabitTimeline(
              recording: recording,
              clips: recording.clips,
              selected: index,
              learnedIds: learnedIds,
              onSelected: onSelected,
            ),
            const SizedBox(height: 14),
            part,
          ],
        ),
      ),
      if (fullRecording case final card?) ...[const SizedBox(height: 12), card],
      playbackFeedback,
    ],
  );
}
