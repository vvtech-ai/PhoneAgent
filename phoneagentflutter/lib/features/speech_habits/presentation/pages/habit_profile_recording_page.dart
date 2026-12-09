import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/server_habit_repository.dart';
import '../../domain/habit_library.dart';
import '../../domain/habit_recording.dart';
import '../controller/habit_playback_controller.dart';
import '../controller/habit_providers.dart';

part 'habit_recording_transcript_content.dart';
part 'habit_recording_transcript_axis.dart';

bool canCorrectHabitSpeaker(Map<String, dynamic>? row, String phone) {
  if (row == null ||
      row['phone'] != phone ||
      isWatchHabitRecording(row) ||
      row['status'] != 'needs_speaker' ||
      row['singleSpeaker'] == true) {
    return false;
  }
  final speakers = _TranscriptLine.read(row['lines']).map((line) => line.who);
  return speakers.contains('A') && speakers.contains('B');
}

class HabitProfileRecordingPage extends ConsumerStatefulWidget {
  const HabitProfileRecordingPage({
    super.key,
    required this.id,
    required this.contact,
    this.local,
    this.chooseSpeaker = false,
    this.fileName,
    this.source,
    this.duration,
    this.startedAt,
  });

  final int id;
  final HabitContact contact;
  final ({String recordingId, String clipId})? local;
  final bool chooseSpeaker;
  final String? fileName, source;
  final num? duration;
  final DateTime? startedAt;

  @override
  ConsumerState<HabitProfileRecordingPage> createState() =>
      _HabitProfileRecordingPageState();
}

class _HabitProfileRecordingPageState
    extends ConsumerState<HabitProfileRecordingPage> {
  late final repository = ref.read(habitRepositoryProvider);
  late final playback = HabitPlaybackController(ref.read(habitOwnerProvider));
  late bool choosing = widget.chooseSpeaker;
  bool expanded = false;
  bool saving = false;
  _TranscriptLine? selected;

  String get phone => widget.contact.phone;
  bool get isCurrent =>
      mounted && identical(repository, ref.read(habitRepositoryProvider));

  @override
  void dispose() {
    playback.dispose();
    super.dispose();
  }

  Future<void> _correct(String speaker) async {
    final current = repository;
    if (current is! ServerHabitRepository || saving || !isCurrent) return;
    setState(() => saving = true);
    try {
      final sample = await current.api.recording(widget.id);
      if (!isCurrent) return;
      if (!canCorrectHabitSpeaker(sample, phone)) {
        ref.invalidate(habitRemoteRecordingProvider(widget.id));
        return;
      }
      await current.api.setSpeaker(widget.id, speaker);
      if (!isCurrent) return;
      await playback.stop();
      if (!isCurrent) return;
      ref.invalidate(habitRemoteRecordingProvider(widget.id));
      ref.invalidate(habitProfileProvider(phone));
      setState(() {
        choosing = false;
        expanded = false;
        selected = null;
      });
    } on Object {
      if (mounted && isCurrent) {
        ref.invalidate(habitRemoteRecordingProvider(widget.id));
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('保存失败，请重试')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  ({HabitRecording recording, HabitClip clip})? _matchingClip(
    HabitLibrary? library,
  ) {
    final local = widget.local;
    if (local == null || library == null) return null;
    final recording = library.recordings
        .where((item) => item.id == local.recordingId)
        .firstOrNull;
    final clip = recording?.clips
        .where((item) => item.id == local.clipId && item.serverId == widget.id)
        .firstOrNull;
    if (recording == null ||
        clip == null ||
        library.association(clip).contact?.phone != phone) {
      return null;
    }
    return (recording: recording, clip: clip);
  }

  void _selectLine(_TranscriptLine line, {bool listen = true}) {
    final start = line.startMs;
    final end = line.endMs;
    if (!isCurrent || start == null || end == null) return;
    setState(() => selected = line);
    if (!listen) return;
    if (widget.local != null) {
      final local = _matchingClip(ref.read(habitControllerProvider).value);
      if (local == null ||
          !local.recording.hasOriginal ||
          local.clip.startMs + end > local.clip.endMs) {
        return;
      }
      playback.play(
        local.recording,
        HabitClip(
          '${local.clip.id}:sentence:${line.index}',
          local.clip.startMs + start,
          local.clip.startMs + end,
        ),
        select: true,
      );
    } else {
      final current = repository;
      final row = ref.read(habitRemoteRecordingProvider(widget.id)).value;
      if (current is! ServerHabitRepository ||
          !canPlayServerHabitOriginal(row, phone) ||
          end - start > 60000) {
        return;
      }
      final id = widget.id;
      playback.playRemote(
        () => current.api.clip(id, start / 1000, end / 1000),
        'audio/wav',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(habitRepositoryProvider, (_, next) {
      if (!identical(repository, next)) playback.stop();
    });
    if (!identical(repository, ref.watch(habitRepositoryProvider))) {
      return _scaffold(const []);
    }
    return widget.local == null ? _remoteDetail() : _localDetail();
  }

  Widget _localDetail() {
    ref.listen(habitControllerProvider, (previous, next) {
      if (_matchingClip(previous?.value)?.recording.hasOriginal == true &&
          _matchingClip(next.value)?.recording.hasOriginal != true) {
        playback.stop();
      }
    });
    final state = ref.watch(habitControllerProvider);
    final match = _matchingClip(state.value);
    if (match == null) return _unavailable(state.isLoading);
    final (recording: recording, clip: clip) = match;
    final durationMs = clip.endMs - clip.startMs;
    final query = habitOwnerTranscriptProvider((
      recordingId: recording.id,
      phone: phone,
      partId: widget.id,
      version: clip.version ?? 0,
      durationMs: durationMs,
      status: clip.learningStatus,
    ));
    final result = ref.watch(query);
    final lines = [
      for (final (index, line)
          in (result.value ?? const <HabitOwnerLine>[]).indexed)
        _TranscriptLine(
          index,
          'me',
          line.text,
          line.startMs,
          line.endMs,
          line.tone,
          line.toneLabel,
        ),
    ];
    return _detail(
      fileName: recording.name,
      source: recording.source,
      start: recording.startedAt.add(Duration(milliseconds: clip.startMs)),
      durationMs: durationMs,
      lines: lines.isNotEmpty
          ? lines
          : [
              for (final (index, text) in clip.ownerTranscript.indexed)
                _TranscriptLine(index, 'me', text, null, null, null, null),
            ],
      canListen: recording.hasOriginal,
      originalRemoved: !recording.hasOriginal,
      loading: result.isLoading,
      retry: result.hasError ? () => ref.invalidate(query) : null,
    );
  }

  Widget _remoteDetail() {
    final query = habitRemoteRecordingProvider(widget.id);
    ref.listen(query, (previous, next) {
      final current = next.value;
      if (previous?.value?['phone'] == phone &&
          (current?['phone'] != phone ||
              current?['original_removed'] == true)) {
        playback.stop();
      }
    });
    final state = ref.watch(query);
    final row = state.value;
    if (row == null || row['phone'] != phone) {
      return _unavailable(state.isLoading, retry: () => ref.invalidate(query));
    }
    final watch = isWatchHabitRecording(row);
    final lines = _TranscriptLine.read(row['lines'])
        .where((line) => !watch || line.who == 'me')
        .toList();
    final seconds = row['duration_s'] ?? widget.duration;
    final created = row['created_at'];
    final originalRemoved = row['original_removed'] == true;
    return _detail(
      fileName: row['file_name'] as String? ?? widget.fileName,
      source: watch ? 'Apple Watch' : row['source'] as String? ?? widget.source,
      start: created is num && created.isFinite
          ? DateTime.fromMillisecondsSinceEpoch(
              (created * 1000).round(),
              isUtc: true,
            )
          : widget.startedAt,
      durationMs: seconds is num && seconds.isFinite && seconds > 0
          ? (seconds * 1000).round()
          : null,
      lines: lines,
      canListen: canPlayServerHabitOriginal(row, phone),
      singleSpeaker: !watch && row['singleSpeaker'] == true,
      originalRemoved: originalRemoved,
      canCorrect: canCorrectHabitSpeaker(row, phone),
      currentSpeaker: row['me'] as String?,
      retry: state.hasError ? () => ref.invalidate(query) : null,
    );
  }

  void _expandConversation() => setState(() => expanded = !expanded);

  void _chooseSpeaker() {
    playback.stop();
    setState(() {
      choosing = true;
      expanded = false;
      selected = null;
    });
  }

  Widget _unavailable(bool loading, {VoidCallback? retry}) => _scaffold([
    if (loading)
      const Center(child: CircularProgressIndicator())
    else if (retry == null)
      const Text('录音暂不可用')
    else
      TextButton(onPressed: retry, child: const Text('录音暂不可用，点此重试')),
  ]);

  Widget _scaffold(List<Widget> children) => Scaffold(
    backgroundColor: const Color(0xfff3f3f5),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      centerTitle: true,
      backgroundColor: const Color(0xfff3f3f5),
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      leading: IconButton(
        tooltip: '返回',
        icon: const Icon(Icons.chevron_left),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: const Text(
        '录音转写',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
    ),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 9, 14, 24),
        children: children,
      ),
    ),
  );
}
