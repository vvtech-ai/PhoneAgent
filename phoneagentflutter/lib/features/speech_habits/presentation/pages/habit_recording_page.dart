import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/contact_providers.dart';
import '../../../../core/design/dou/dou_action_surface.dart';
import '../../../../core/design/dou/dou_layout_scope.dart';
import '../../../../core/design/dou/dou_page_layout.dart';
import '../../../../core/network/account_session.dart';
import '../../../voice_clone/presentation/pages/clone_creation_route.dart';
import '../../domain/habit_library.dart';
import '../../domain/habit_recording.dart';
import '../controller/habit_playback_controller.dart';
import '../controller/habit_providers.dart';
import '../widgets/habit_audio_bar.dart';
import '../widgets/habit_contact_sheet.dart';
import '../widgets/habit_surface.dart';
import '../widgets/habit_timeline.dart';

part 'habit_learned_recording_detail.dart';

class HabitRecordingPage extends ConsumerStatefulWidget {
  const HabitRecordingPage({super.key, required this.recordingId});
  final String recordingId;

  @override
  ConsumerState<HabitRecordingPage> createState() => _HabitRecordingPageState();
}

class _HabitRecordingPageState extends ConsumerState<HabitRecordingPage> {
  late final String owner;
  late final HabitPlaybackController playback;
  String? selected;
  bool busy = false;
  bool showFullRecording = false;

  @override
  void initState() {
    super.initState();
    owner = ref.read(habitOwnerProvider);
    playback = HabitPlaybackController(owner);
  }

  @override
  void dispose() {
    playback.dispose();
    super.dispose();
  }

  Future<void> _associate(
    HabitClip clip,
    HabitLibrary library, {
    bool manual = false,
  }) async {
    if (busy) return;
    final association = library.association(clip);
    final current = association.contact;
    final contact = manual
        ? await enterHabitContact(context, initial: current)
        : await pickHabitContact(
            context,
            existing: library.learnedContacts,
            loadBook: () => ref
                .read(deviceContactSourceProvider)
                .load(requestPermission: true),
          );
    if (!mounted || contact == null || owner != ref.read(habitOwnerProvider)) {
      return;
    }
    final sameNumber = library.learnedContacts
        .where((entry) => entry.phone == contact.phone)
        .firstOrNull;
    await _save(clip, HabitAssociation(contact: sameNumber ?? contact));
  }

  Future<void> _save(HabitClip clip, HabitAssociation value) async {
    if (busy || owner != ref.read(habitOwnerProvider)) return;
    setState(() => busy = true);
    try {
      await ref
          .read(habitControllerProvider.notifier)
          .setAssociation(clip, value);
      if (mounted && owner == ref.read(habitOwnerProvider)) {
        setState(() => showFullRecording = false);
        await playback.stop();
      }
    } on ApiHttpFailure catch (error) {
      if (mounted) {
        habitNotice(
          context,
          error.statusCode == 409 ? '片段状态已更新，请确认后重试' : '保存失败，请重试',
        );
      }
    } catch (_) {
      if (mounted) habitNotice(context, '保存失败，请重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(habitOwnerProvider, (_, next) {
      if (next != owner) playback.stop();
    });
    ref.listen(habitControllerProvider, (previous, next) {
      bool hasOriginal(AsyncValue<HabitLibrary>? state) =>
          state?.value?.recordings
              .where((row) => row.id == widget.recordingId)
              .firstOrNull
              ?.hasOriginal ==
          true;
      if (hasOriginal(previous) && !hasOriginal(next)) playback.stop();
    });
    ref.watch(habitScreeningObservationProvider);
    final state = ref.watch(habitControllerProvider);
    final library = state.value;
    final recording = library?.recordings
        .where((row) => row.id == widget.recordingId)
        .firstOrNull;
    if (owner != ref.watch(habitOwnerProvider) ||
        recording == null ||
        library == null) {
      return _RecordingDetailSurface(
        children: [Text(state.isLoading ? '正在读取录音…' : '录音暂不可用')],
      );
    }
    final clips = recording.clips;
    final chosen = clips.indexWhere((clip) => clip.id == selected);
    final index = chosen < 0 ? 0 : chosen;
    final clip = clips.isEmpty ? null : clips[index];
    final association = clip == null ? null : library.association(clip);
    HabitContact? contactIfLearned(HabitClip part) {
      final association = library.association(part);
      return part.learningStatus == 'ready' && !association.skipped
          ? association.contact
          : null;
    }

    final learnedIds = {
      for (final part in clips)
        if (contactIfLearned(part) != null) part.id,
    };
    final learnedContact = clip == null ? null : contactIfLearned(clip);
    if (library.isLearned(recording) && clip != null) {
      return _LearnedRecordingDetail(
        recording: recording,
        index: index,
        learnedIds: learnedIds,
        onSelected: (value) => _selectPart(recording, value),
        part: learnedContact != null
            ? _LearnedRecordingPart(
                recording: recording,
                clip: clip,
                index: index,
                contact: learnedContact,
                playback: playback,
                onChangeContact: clip.canAssociate && !busy
                    ? () => _associate(clip, library)
                    : null,
              )
            : _section(recording, index, clip, library),
        fullRecording: recording.hasOriginal
            ? _fullRecordingCard(recording)
            : null,
        playbackFeedback: _playbackFeedback(),
      );
    }
    return _RecordingDetailSurface(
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
        const SizedBox(height: 6),
        const Padding(
          padding: EdgeInsets.only(top: 19, bottom: 8),
          child: Text(
            '录音片段',
            style: TextStyle(
              color: habitMuted,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (recording.status?.label case final status?)
          _RecordingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(status),
                if (recording.screeningMessage case final message?)
                  Text(message, style: const TextStyle(color: habitMuted)),
                if (recording.screeningMessage != null &&
                    recording.status == HabitRecordingStatus.processing)
                  TextButton(
                    onPressed: () => ref
                        .read(habitControllerProvider.notifier)
                        .refresh(retryRecordingId: recording.id),
                    child: const Text('重新检查'),
                  ),
                if (recording.status == HabitRecordingStatus.needsCertification)
                  _RecordingAction(
                    '去认证',
                    onPressed: () async {
                      await openCloneCreation(context, direct: true);
                      if (mounted && owner == ref.read(habitOwnerProvider)) {
                        await ref
                            .read(habitControllerProvider.notifier)
                            .refresh(retryRecordingId: recording.id);
                      }
                    },
                  ),
                if (recording.status == HabitRecordingStatus.failed ||
                    recording.status == HabitRecordingStatus.needsCertification)
                  _RecordingAction(
                    '重新检查',
                    onPressed: () => ref
                        .read(habitControllerProvider.notifier)
                        .refresh(retryRecordingId: recording.id),
                  ),
              ],
            ),
          )
        else ...[
          if (recording.hasNoRecommendations)
            Padding(
              padding: EdgeInsets.only(bottom: clip == null ? 0 : 10),
              child: _RecordingNote(
                recording.hasOriginal
                    ? '没有适合学习的片段。原录音已保留。'
                    : '没有适合学习的片段。本机原声已清理。',
              ),
            ),
          if (clip != null)
            _RecordingCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HabitTimeline(
                    recording: recording,
                    clips: clips,
                    selected: index,
                    learnedIds: learnedIds,
                    onSelected: (value) => _selectPart(recording, value),
                  ),
                  const SizedBox(height: 14),
                  if (learnedContact != null)
                    _LearnedRecordingPart(
                      recording: recording,
                      clip: clip,
                      index: index,
                      contact: learnedContact,
                      playback: playback,
                      onChangeContact: clip.canAssociate && !busy
                          ? () => _associate(clip, library)
                          : null,
                    )
                  else
                    _section(recording, index, clip, library),
                ],
              ),
            ),
        ],
        const SizedBox(height: 12),
        if (recording.hasOriginal) _fullRecordingCard(recording),
        if (learnedContact != null) ...[
          if (recording.hasOriginal) const SizedBox(height: 12),
          const _LearnedRecordingResult(),
        ] else if (clip != null && association?.contact != null)
          _learningDetails(recording, clip, association!),
        _playbackFeedback(),
      ],
    );
  }

  void _selectPart(HabitRecording recording, int index) {
    final clip = recording.clips[index];
    setState(() {
      selected = clip.id;
      showFullRecording = false;
    });
    if (recording.hasOriginal) playback.play(recording, clip, select: true);
  }

  Widget _fullRecordingCard(HabitRecording recording) {
    final full = HabitClip('${recording.id}:full', 0, recording.durationMs);
    return _RecordingCard(
      padding: 0,
      child: Column(
        children: [
          Semantics(
            button: true,
            expanded: showFullRecording,
            child: InkWell(
              onTap: () {
                setState(() => showFullRecording = !showFullRecording);
                if (!showFullRecording && playback.active == full.id) {
                  playback.stop();
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    AnimatedRotation(
                      turns: showFullRecording ? 0.25 : 0,
                      duration: const Duration(milliseconds: 120),
                      child: const Icon(Icons.chevron_right, size: 16),
                    ),
                    const SizedBox(width: 6),
                    const Expanded(child: Text('查看完整录音')),
                  ],
                ),
              ),
            ),
          ),
          if (showFullRecording)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: HabitAudioBar(
                recording: recording,
                range: full,
                playback: playback,
                label: '播放完整录音',
              ),
            ),
        ],
      ),
    );
  }

  Widget _playbackFeedback() => ListenableBuilder(
    listenable: playback,
    builder: (_, _) => playback.failed
        ? const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('录音播放失败，请重试', style: TextStyle(color: Colors.red)),
          )
        : const SizedBox.shrink(),
  );

  Widget _section(
    HabitRecording recording,
    int index,
    HabitClip clip,
    HabitLibrary library,
  ) {
    final association = library.association(clip);
    final pending =
        clip.canAssociate && association.status == HabitClipStatus.pending;
    final status = switch (association.status) {
      HabitClipStatus.linked => association.contact!.name,
      HabitClipStatus.skipped => '已跳过',
      HabitClipStatus.pending when pending => '待关联',
      HabitClipStatus.pending when clip.kind == 'WINDOW' => '仅供试听',
      HabitClipStatus.pending => '当前不可关联',
    };
    final start = recording.startedAt.add(Duration(milliseconds: clip.startMs));
    final end = recording.startedAt.add(Duration(milliseconds: clip.endMs));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '片段 ${index + 1}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                status,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: habitMuted),
              ),
            ),
            if (pending)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: habitBlue),
                onPressed: busy
                    ? null
                    : () => _save(clip, const HabitAssociation(skipped: true)),
                child: const Text('跳过'),
              )
            else if (clip.canAssociate && association.contact != null)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: habitBlue),
                onPressed: busy ? null : () => _associate(clip, library),
                child: const Text('更改联系人'),
              ),
          ],
        ),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${_recordingClock(start, recording.startedAt)} – ${_recordingClock(end, start)}',
              style: const TextStyle(color: Color(0xff384456), fontSize: 13),
            ),
            Text(
              clip.kindLabel,
              style: const TextStyle(color: habitMuted, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (recording.hasOriginal)
          HabitAudioBar(
            key: ValueKey(clip.id),
            recording: recording,
            range: clip,
            playback: playback,
            label: '试听所选片段',
          )
        else
          const Text(
            '本机原声已清理',
            style: TextStyle(color: habitMuted, fontSize: 12),
          ),
        if (pending) ...[
          const SizedBox(height: 12),
          _RecordingAction(
            '关联已有联系人',
            onPressed: busy ? null : () => _associate(clip, library),
          ),
          const SizedBox(height: 4),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: habitBlue,
              minimumSize: const Size(0, 50),
            ),
            onPressed: busy
                ? null
                : () => _associate(clip, library, manual: true),
            child: const Text('手动填写联系人信息'),
          ),
        ] else if (clip.canAssociate &&
            association.status == HabitClipStatus.skipped)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              style: TextButton.styleFrom(foregroundColor: habitBlue),
              onPressed: busy
                  ? null
                  : () => _save(clip, const HabitAssociation()),
              child: const Text('恢复片段'),
            ),
          ),
      ],
    );
  }

  Widget _learningDetails(
    HabitRecording recording,
    HabitClip clip,
    HabitAssociation association,
  ) {
    final learningMessage = _learningMessage(clip.learningStatus);
    if (clip.serverId != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (learningMessage != null) ...[
            if (recording.hasOriginal) const SizedBox(height: 12),
            _RecordingNote(
              learningMessage,
              learningStatus: clip.learningStatus,
            ),
          ],
        ],
      );
    }
    if (recording.status == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          const Text('已学习 · 模拟转写', style: TextStyle(color: habitMuted)),
          Text(
            ref
                .watch(habitLearningProvider)
                .transcript(clip, association.speaker),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }

  static String? _learningMessage(String? status) => switch (status) {
    'processing' => '学习中，可以离开此页。',
    'failed' => '学习失败，之前学到的说话习惯仍可使用。',
    _ => null,
  };
}

String _recordingClock(DateTime time, DateTime reference) {
  final local = time.toLocal();
  final clock = habitClock(time);
  return DateUtils.isSameDay(local, reference.toLocal())
      ? clock
      : '${local.month}/${local.day} $clock';
}

class _LearnedRecordingPart extends StatelessWidget {
  const _LearnedRecordingPart({
    required this.recording,
    required this.clip,
    required this.index,
    required this.contact,
    required this.playback,
    required this.onChangeContact,
  });

  final HabitRecording recording;
  final HabitClip clip;
  final int index;
  final HabitContact contact;
  final HabitPlaybackController playback;
  final VoidCallback? onChangeContact;

  @override
  Widget build(BuildContext context) {
    final start = recording.startedAt.add(Duration(milliseconds: clip.startMs));
    final end = recording.startedAt.add(Duration(milliseconds: clip.endMs));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '片段 ${index + 1}',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                contact.name,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xff667383), fontSize: 14),
              ),
            ),
            if (clip.canAssociate)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: habitBlue),
                onPressed: onChangeContact,
                child: const Text('更改联系人', style: TextStyle(fontSize: 13)),
              ),
          ],
        ),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          children: [
            Text(
              '${_recordingClock(start, recording.startedAt)} – ${_recordingClock(end, start)}',
              style: const TextStyle(color: Color(0xff384456), fontSize: 13),
            ),
            Text(
              clip.kindLabel,
              style: const TextStyle(color: Color(0xff667383), fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (recording.hasOriginal)
          HabitAudioBar(
            key: ValueKey(clip.id),
            recording: recording,
            range: clip,
            playback: playback,
            label: '试听所选片段',
          )
        else
          const Text(
            '本机原声已清理',
            style: TextStyle(color: habitMuted, fontSize: 12),
          ),
      ],
    );
  }
}

class _LearnedRecordingResult extends StatelessWidget {
  const _LearnedRecordingResult();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xffeaf7f0),
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Padding(
      padding: EdgeInsets.all(13),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(Icons.check, color: Color(0xff38845f), size: 14),
          ),
          SizedBox(width: 6),
          Expanded(
            child: Text(
              '已学习，已归入该联系人的说话习惯。',
              style: TextStyle(
                color: Color(0xff38845f),
                fontSize: 12,
                height: 1.8,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _RecordingNote extends StatelessWidget {
  const _RecordingNote(this.message, {this.learningStatus});

  final String message;
  final String? learningStatus;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (learningStatus) {
      'failed' => (const Color(0xfffff2e3), const Color(0xff865716)),
      _ => (const Color(0xffeef3fc), habitMuted),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Text(
          message,
          style: TextStyle(color: foreground, fontSize: 12, height: 1.8),
        ),
      ),
    );
  }
}

class _RecordingCard extends StatelessWidget {
  const _RecordingCard({required this.child, this.padding = 16});
  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: EdgeInsets.all(padding), child: child),
  );
}

class _RecordingAction extends StatelessWidget {
  const _RecordingAction(this.label, {required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xff2465ed),
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    child: Text(label),
  );
}

class _RecordingDetailSurface extends StatelessWidget {
  const _RecordingDetailSurface({required this.children});

  final List<Widget> children;
  static const _background = Color(0xfff3f4f7);

  @override
  Widget build(BuildContext context) {
    if (!DouLayoutScope.metricsOf(context).sideRail) {
      return _scaffold(context, backInRail: false);
    }
    final actions = DouPageActions(
      actions: [
        DouRailBackButton(
          onPressed: () {
            if (context.mounted && ModalRoute.of(context)?.isCurrent != false) {
              Navigator.of(context).maybePop();
            }
          },
        ),
      ],
      builder: (moved) => _scaffold(context, backInRail: moved),
    );
    return DouPageLayout.hasHost(context)
        ? actions
        : ColoredBox(
            color: _background,
            child: DouPageLayout(child: actions),
          );
  }

  Widget _scaffold(BuildContext context, {required bool backInRail}) =>
      Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          backgroundColor: _background,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          leading: backInRail
              ? null
              : IconButton(
                  tooltip: '返回',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.chevron_left),
                ),
          title: const Text(
            '录音详情',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 17, 16, 24),
            children: children,
          ),
        ),
      );
}
