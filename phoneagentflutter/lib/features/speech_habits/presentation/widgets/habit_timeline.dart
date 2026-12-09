import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/habit_recording.dart';
import 'habit_surface.dart';

class HabitTimeline extends StatelessWidget {
  const HabitTimeline({
    super.key,
    required this.recording,
    required this.clips,
    required this.selected,
    required this.learnedIds,
    required this.onSelected,
  });

  final HabitRecording recording;
  final List<HabitClip> clips;
  final int selected;
  final Set<String> learnedIds;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(constraints.maxWidth, clips.length * 24.0);
        final tail = clips.last;
        final serverTimeline = recording.status != null;
        final action = recording.hasOriginal ? '试听片段' : '选择片段';
        final proportionalTail =
            width * (tail.endMs - tail.startMs) / recording.durationMs;
        final tailWidth = math.max(24.0, proportionalTail);
        final beforeTail = tail.startMs == 0 ? 0.0 : width - tailWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: Column(
              children: [
                SizedBox(
                  height: 44,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        top: 13,
                        bottom: 13,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xffeceef1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      for (var i = 0; i < clips.length; i++)
                        Positioned(
                          left: serverTimeline
                              ? width * clips[i].startMs / recording.durationMs
                              : i == clips.length - 1
                              ? beforeTail
                              : beforeTail * clips[i].startMs / tail.startMs,
                          width: serverTimeline
                              ? math.min(
                                  width *
                                      (recording.durationMs -
                                          clips[i].startMs) /
                                      recording.durationMs,
                                  math.max(
                                    8,
                                    width *
                                        (clips[i].endMs - clips[i].startMs) /
                                        recording.durationMs,
                                  ),
                                )
                              : i == clips.length - 1
                              ? tailWidth
                              : beforeTail *
                                    (clips[i].endMs - clips[i].startMs) /
                                    tail.startMs,
                          top: 0,
                          bottom: 0,
                          child: Semantics(
                            button: true,
                            selected: selected == i,
                            value: learnedIds.contains(clips[i].id)
                                ? '已学习'
                                : null,
                            label: serverTimeline
                                ? '${clips[i].kindLabel}，$action ${i + 1}，${habitElapsed(clips[i].startMs)} 至 ${habitElapsed(clips[i].endMs)}'
                                : '试听片段 ${i + 1}',
                            child: InkWell(
                              onTap: () => onSelected(i),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                  horizontal: 1,
                                ),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: learnedIds.contains(clips[i].id)
                                        ? const Color(0xff25a575)
                                        : selected == i
                                        ? const Color(0xff3478c8)
                                        : clips[i].kind == 'CALL'
                                        ? const Color(0xffbdc4cf)
                                        : const Color(0xffd4e2f2),
                                    border:
                                        learnedIds.contains(clips[i].id) &&
                                            selected == i
                                        ? Border.all(
                                            color: const Color(0xff167b58),
                                            width: 2,
                                          )
                                        : null,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final ms in [
                      0,
                      recording.durationMs ~/ 2,
                      recording.durationMs,
                    ])
                      Text(
                        habitElapsed(ms),
                        style: const TextStyle(color: habitMuted, fontSize: 11),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
