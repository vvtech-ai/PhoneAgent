import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/habit_library.dart';
import '../../domain/habit_recording.dart';
import '../controller/habit_providers.dart';
import '../widgets/habit_surface.dart';
import 'habit_recording_page.dart';

class HabitPendingPage extends ConsumerWidget {
  const HabitPendingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(habitScreeningObservationProvider);
    final state = ref.watch(habitControllerProvider);
    final library = state.value;
    final rows = library?.recordings ?? const <HabitRecording>[];
    final pending = rows
        .where((row) => library!.isPending(row) || row.status?.label != null)
        .toList();
    final done = rows
        .where((row) => !row.hasNoRecommendations && !pending.contains(row))
        .toList();
    final originals = rows
        .where((row) => row.hasNoRecommendations && row.hasOriginal)
        .toList();
    return HabitSurface(
      title: '待关联录音',
      children: [
        const Text(
          '先保留录音，不会在关联前更新任何人的说话习惯。',
          style: TextStyle(color: habitMuted, fontSize: 13),
        ),
        const SizedBox(height: 24),
        if (state.isLoading)
          const Center(child: CircularProgressIndicator())
        else if (state.hasError)
          HabitCard(
            child: ListTile(
              title: const Text('录音暂不可用，点此重试'),
              onTap: () => ref
                  .read(habitControllerProvider.notifier)
                  .refresh(reconcile: true),
            ),
          )
        else if (pending.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 70, horizontal: 20),
            child: Column(
              children: [
                Icon(Icons.check, color: Color(0xffbed5f8), size: 38),
                SizedBox(height: 10),
                Text(
                  '暂无待关联录音',
                  style: TextStyle(color: habitMuted, fontSize: 13),
                ),
              ],
            ),
          )
        else
          _rows(context, pending, library!),
        if (done.isNotEmpty) ...[
          const HabitSectionLabel('已整理'),
          _rows(context, done, library!),
        ],
        if (originals.isNotEmpty) ...[
          const HabitSectionLabel('保留的原声'),
          _rows(context, originals, library!),
        ],
      ],
    );
  }

  Widget _rows(
    BuildContext context,
    List<HabitRecording> rows,
    HabitLibrary library,
  ) => HabitCard(
    padding: 0,
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0)
            const Divider(height: 1, thickness: 1, color: Color(0xffeff1f5)),
          _RecordingRow(
            recording: rows[i],
            status: _associationLabel(rows[i], library),
            onTap: () => openHabitPage(
              context,
              HabitRecordingPage(recordingId: rows[i].id),
            ),
          ),
        ],
      ],
    ),
  );

  String _associationLabel(HabitRecording row, HabitLibrary library) {
    if (row.status?.label case final label?) return label;
    if (row.hasNoRecommendations) return '';
    final count = row.clips
        .where(
          (clip) =>
              clip.canAssociate &&
              library.association(clip).status == HabitClipStatus.pending,
        )
        .length;
    if (count > 0) return count == 1 ? '待关联' : '$count 段待关联';

    final linkedClips = row.clips.where((clip) {
      final association = library.association(clip);
      return association.status == HabitClipStatus.linked &&
          !association.skipped;
    });
    if (linkedClips.any((clip) => clip.learningStatus == 'processing')) {
      return '学习中';
    }
    if (library.isLearned(row)) return '已学习';
    return '已整理';
  }
}

class _RecordingRow extends StatelessWidget {
  const _RecordingRow({
    required this.recording,
    required this.status,
    required this.onTap,
  });

  final HabitRecording recording;
  final String status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  habitRecordingTitle(recording.startedAt),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${habitElapsed(recording.durationMs).padLeft(5, '0')} · ${recording.source}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: habitMuted,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  recording.name,
                  style: const TextStyle(
                    fontSize: 11,
                    color: habitMuted,
                    height: 1.7,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (status.isNotEmpty)
            DecoratedBox(
              decoration: BoxDecoration(
                color: switch (status) {
                  '已学习' => const Color(0xffeaf7f0),
                  '处理失败' => const Color(0xfffbecec),
                  _ => const Color(0xffe9f3ff),
                },
                borderRadius: BorderRadius.circular(6),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 10,
                    color: switch (status) {
                      '已学习' => const Color(0xff398461),
                      '处理失败' => const Color(0xffa13a38),
                      _ => const Color(0xff255f9b),
                    },
                  ),
                ),
              ),
            ),
          const SizedBox(width: 12),
          const Icon(Icons.chevron_right, color: Color(0xff8192aa), size: 16),
        ],
      ),
    ),
  );
}
