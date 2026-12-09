import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/habit_recording.dart';
import '../controller/habit_playback_controller.dart';
import '../controller/habit_providers.dart';
import '../widgets/habit_speech_timeline.dart';
import '../widgets/habit_surface.dart';

class HabitTranscriptPage extends ConsumerStatefulWidget {
  const HabitTranscriptPage({
    super.key,
    required this.recordingId,
    required this.clipId,
    required this.phone,
    this.chooseSpeaker = false,
  });

  final String recordingId, clipId, phone;
  final bool chooseSpeaker;

  @override
  ConsumerState<HabitTranscriptPage> createState() =>
      _HabitTranscriptPageState();
}

class _HabitTranscriptPageState extends ConsumerState<HabitTranscriptPage> {
  late final String owner;
  late final HabitPlaybackController playback;
  late bool choosing;
  bool expanded = false;
  bool saving = false;
  HabitSpeechLine? selected;

  @override
  void initState() {
    super.initState();
    owner = ref.read(habitOwnerProvider);
    playback = HabitPlaybackController(owner);
    choosing = widget.chooseSpeaker;
  }

  @override
  void dispose() {
    playback.dispose();
    super.dispose();
  }

  void _listen(
    HabitRecording recording,
    HabitSpeechLine line, {
    bool restart = false,
  }) {
    setState(() => selected = line);
    playback.play(recording, line.range, select: restart);
  }

  Future<void> _correct(HabitClip clip, HabitSpeaker speaker) async {
    if (saving || owner != ref.read(habitOwnerProvider)) return;
    setState(() => saving = true);
    try {
      final applied = await ref
          .read(habitControllerProvider.notifier)
          .correctSpeaker(clip, widget.phone, speaker);
      if (!mounted || owner != ref.read(habitOwnerProvider)) return;
      if (!applied) {
        habitNotice(context, '片段关联已更新，请返回后重试');
        return;
      }
      await playback.stop();
      if (!mounted) return;
      setState(() {
        choosing = false;
        expanded = false;
        selected = null;
      });
    } catch (_) {
      if (mounted) habitNotice(context, '保存失败，请重试');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(habitControllerProvider);
    final library = state.value;
    final recording = library?.recordings
        .where((item) => item.id == widget.recordingId)
        .firstOrNull;
    final clips = recording?.clips ?? [];
    final clip = clips.where((item) => item.id == widget.clipId).firstOrNull;
    final association = clip == null ? null : library?.association(clip);
    final contact = association?.contact;
    if (owner != ref.watch(habitOwnerProvider) ||
        recording == null ||
        clip == null ||
        association == null ||
        contact == null ||
        contact.phone != widget.phone) {
      return HabitSurface(
        title: '录音转写',
        children: [Text(state.isLoading ? '正在读取录音…' : '录音暂不可用')],
      );
    }

    final lines = ref.watch(habitLearningProvider).dialogue(clip);
    final examples = {for (final line in lines.reversed) line.speaker: line};
    final showPicker = choosing && examples.length > 1;
    return HabitSurface(
      title: '录音转写',
      children: [
        Text(
          recording.name,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 8),
        Text(
          '${recording.source} · ${habitElapsed(clip.endMs - clip.startMs)} · ${habitRecordingTitle(recording.startedAt)}',
          style: _meta,
        ),
        if (clips.length > 1)
          Text(
            '片段 ${clips.indexOf(clip) + 1} · ${habitElapsed(clip.startMs)}–${habitElapsed(clip.endMs)}',
            style: _meta,
          ),
        const SizedBox(height: 5),
        Text('${contact.name}  ${contact.phone}', style: _meta),
        const SizedBox(height: 8),
        if (showPicker) ...[
          const Text(
            '哪位是你？',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          for (final speaker in HabitSpeaker.values)
            _speakerRow(
              recording,
              clip,
              examples[speaker]!,
              current: speaker == association.speaker,
            ),
          _action(
            expanded ? '收起完整对话' : '查看完整对话',
            () => setState(() => expanded = !expanded),
          ),
        ] else if (examples.length > 1)
          _action(
            '更正说话人',
            () => setState(() {
              choosing = true;
              expanded = false;
              selected = null;
            }),
          ),
        const SizedBox(height: 8),
        if (lines.isNotEmpty)
          ListenableBuilder(
            listenable: playback,
            builder: (_, _) => HabitSpeechTimeline(
              clip: clip,
              lines: lines,
              selected: selected,
              playing: playback.playing,
              self: showPicker ? null : association.speaker,
              onSelect: (line) => _listen(recording, line, restart: true),
            ),
          ),
        if (!showPicker &&
            lines.any((line) => line.speaker == association.speaker)) ...[
          const HabitSectionLabel('提取出的你的语气 · 模拟'),
          _highlights(recording, clip, lines, association.speaker),
        ],
        if (!showPicker || expanded) ...[
          const HabitSectionLabel('逐句转写 · 模拟结果'),
          for (final line in lines)
            _speechBubble(
              recording,
              clip,
              line,
              self: showPicker ? null : association.speaker,
              contact: contact.name,
            ),
        ],
        ListenableBuilder(
          listenable: playback,
          builder: (_, _) => playback.failed
              ? const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    '录音播放失败，请重试',
                    style: TextStyle(color: Colors.red),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _highlights(
    HabitRecording recording,
    HabitClip clip,
    List<HabitSpeechLine> lines,
    HabitSpeaker self,
  ) {
    final ownLines = lines.where((line) => line.speaker == self).toList()
      ..sort((a, b) => b.energy.compareTo(a.energy));
    return HabitCard(
      padding: 0,
      child: Column(
        children: [
          for (final line in ownLines.take(2)) ...[
            if (line != ownLines.first)
              const Divider(height: 1, indent: 14, endIndent: 14),
            ListTile(
              dense: true,
              title: Text(line.text),
              subtitle: Text(
                '${_tone(line)} · ${(line.energy * 100).round()}% · ${habitElapsed(line.range.startMs - clip.startMs)}',
                style: _meta,
              ),
              trailing: const Icon(
                Icons.volume_up_outlined,
                color: habitBlue,
                size: 18,
              ),
              onTap: () => _listen(recording, line),
            ),
          ],
        ],
      ),
    );
  }

  Widget _speechBubble(
    HabitRecording recording,
    HabitClip clip,
    HabitSpeechLine line, {
    required HabitSpeaker? self,
    required String contact,
  }) {
    final ownLine = line.speaker == self;
    final foreground = ownLine ? Colors.white : const Color(0xff20252c);
    return Align(
      alignment: ownLine ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: 0.83,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: ownLine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Text(
                self == null
                    ? line.speaker.label
                    : ownLine
                    ? '我'
                    : contact,
                style: _meta,
              ),
              const SizedBox(height: 4),
              Material(
                color: ownLine ? habitBlue : Colors.white,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _listen(recording, line),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(line.text, style: TextStyle(color: foreground)),
                        const SizedBox(height: 4),
                        Text(
                          '${habitElapsed(line.range.startMs - clip.startMs)} · ${_tone(line)}',
                          style: TextStyle(
                            color: foreground.withValues(alpha: 0.75),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _tone(HabitSpeechLine line) => switch (line.energy) {
    >= 0.7 => '开心',
    >= 0.6 => '认真',
    _ => '平稳',
  };

  Widget _speakerRow(
    HabitRecording recording,
    HabitClip clip,
    HabitSpeechLine line, {
    required bool current,
  }) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: HabitCard(
      padding: 8,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              line.speaker.label,
              style: const TextStyle(
                color: habitBlue,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(child: Text(line.text)),
          IconButton.filledTonal(
            tooltip: '试听说话人 ${line.speaker.label}',
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xffe7f2ff),
              foregroundColor: habitBlue,
            ),
            icon: const Icon(Icons.volume_up_outlined, size: 17),
            onPressed: () => _listen(recording, line),
          ),
          TextButton(
            onPressed: current || saving
                ? null
                : () => _correct(clip, line.speaker),
            style: TextButton.styleFrom(
              foregroundColor: habitBlue,
              disabledForegroundColor: current ? habitBlue : habitMuted,
            ),
            child: Text(current ? '当前是我' : '是我'),
          ),
        ],
      ),
    ),
  );

  static Widget _action(String text, VoidCallback action) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: action,
      style: TextButton.styleFrom(foregroundColor: habitBlue),
      child: Text(text),
    ),
  );

  static const _meta = TextStyle(color: habitMuted, fontSize: 12, height: 1.45);
}
