import 'package:flutter/material.dart';

import '../../../../core/design/dou/dou_layout_scope.dart';

import '../../domain/habit_recording.dart';
import '../controller/habit_playback_controller.dart';
import 'habit_surface.dart';

class HabitAudioBar extends StatefulWidget {
  const HabitAudioBar({
    super.key,
    required this.recording,
    required this.range,
    required this.playback,
    required this.label,
  });

  final HabitRecording recording;
  final HabitClip range;
  final HabitPlaybackController playback;
  final String label;

  @override
  State<HabitAudioBar> createState() => _HabitAudioBarState();
}

class _HabitAudioBarState extends State<HabitAudioBar> {
  int? scrubPosition;
  int lastPosition = 0;

  @override
  void didUpdateWidget(covariant HabitAudioBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.range.id != oldWidget.range.id) {
      scrubPosition = null;
      lastPosition = 0;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.playback,
    builder: (context, _) {
      final playback = widget.playback;
      final range = widget.range;
      final active = playback.active == range.id;
      final playing = active && playback.playing;
      final isDuo = DouLayoutScope.dataOf(context).enabled;
      final duration = range.endMs - range.startMs;
      if (active) lastPosition = playback.position;
      final position = (scrubPosition ?? lastPosition).clamp(0, duration);
      return Column(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 7,
                      ),
                      activeTrackColor: habitBlue,
                      inactiveTrackColor: const Color(0xffd8dde4),
                      disabledInactiveTrackColor: const Color(0xffd8dde4),
                      thumbColor: habitBlue,
                      disabledThumbColor: const Color(0xffaeb9c7),
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                    ),
                    child: Slider(
                      value: position.toDouble(),
                      max: duration.toDouble(),
                      onChanged: duration == 0
                          ? null
                          : (value) {
                              setState(() => scrubPosition = value.round());
                            },
                      onChangeEnd: (value) {
                        final offset = value.round();
                        setState(() {
                          scrubPosition = null;
                          lastPosition = offset;
                        });
                        if (playback.active == range.id || !playback.playing) {
                          playback.seek(widget.recording, range, offset);
                        }
                      },
                      semanticFormatterCallback: (value) =>
                          habitElapsed(value.round()),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${habitElapsed(position)} / ${habitElapsed(duration)}',
                  style: const TextStyle(fontSize: 12, color: habitMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          IconButton(
            tooltip: playing ? '暂停' : widget.label,
            onPressed: () => playback.play(
              widget.recording,
              range,
              resumeAtMs: lastPosition,
            ),
            color: habitBlue,
            style: isDuo
                ? IconButton.styleFrom(
                    backgroundColor: const Color(0xffe7f2ff),
                    shape: const CircleBorder(),
                    fixedSize: const Size.square(44),
                  )
                : null,
            icon: isDuo && !playing
                ? const HabitPlayGlyph()
                : Icon(playing ? Icons.pause : Icons.play_arrow),
          ),
        ],
      );
    },
  );
}
