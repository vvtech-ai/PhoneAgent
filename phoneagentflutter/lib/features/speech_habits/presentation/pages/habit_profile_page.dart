import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/account_session.dart';

import '../../../../core/design/dou/dou_modal_region.dart';
import '../../../../core/design/native_confirmation_dialog.dart';
import '../../data/habit_preview_cache.dart';
import '../../data/server_habit_repository.dart';
import '../../domain/habit_library.dart';
import '../../domain/habit_recording.dart';
import '../controller/habit_playback_controller.dart';
import '../controller/habit_providers.dart';
import '../widgets/habit_surface.dart';
import '../widgets/habit_tone_section.dart';
import '../widgets/habit_tone_preview.dart';
import '../widgets/habit_server_tone_preview.dart';
import 'habit_profile_edit_page.dart';
import 'habit_profile_recording_page.dart';
import 'habit_transcript_page.dart';

part 'habit_server_profile.dart';

class HabitProfilePage extends ConsumerStatefulWidget {
  const HabitProfilePage({super.key, required this.contact});
  final HabitContact contact;

  @override
  ConsumerState<HabitProfilePage> createState() => _HabitProfilePageState();
}

class _HabitProfilePageState extends ConsumerState<HabitProfilePage> {
  late final String owner;
  late final HabitPlaybackController playback;
  late final repository = ref.read(habitRepositoryProvider);
  late HabitContact contact;
  bool deleting = false;

  @override
  void initState() {
    super.initState();
    owner = ref.read(habitOwnerProvider);
    playback = HabitPlaybackController(owner);
    contact = widget.contact;
  }

  @override
  void dispose() {
    playback.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (deleting) return;
    setState(() => deleting = true);
    final confirmed = await showDouGeneralDialog<bool>(
      context: context,
      pageBuilder: (_, _, _) => const NativeConfirmationDialog(
        title: '删掉这个人的说话习惯？',
        message: '学到的几项和导入的录音都会删掉，助理以后打给他就不按这些说了。',
        confirmLabel: '删掉',
        danger: true,
      ),
    );
    if (!mounted) return;
    try {
      if (confirmed != true ||
          !identical(repository, ref.read(habitRepositoryProvider))) {
        return;
      }
      await playback.stop();
      if (!mounted ||
          !identical(repository, ref.read(habitRepositoryProvider))) {
        return;
      }
      await ref.read(habitControllerProvider.notifier).deleteContact(contact);
      if (mounted && identical(repository, ref.read(habitRepositoryProvider))) {
        ref.invalidate(habitProfileProvider(contact.phone));
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) habitNotice(context, '删除失败，请重试');
    } finally {
      if (mounted) setState(() => deleting = false);
    }
  }

  Future<void> _edit(
    List<String> traits,
    List<HabitToneTag> tones, {
    String? example,
    VoidCallback? Function(WidgetRef, HabitPlaybackController)? playExample,
  }) async {
    await playback.stop();
    if (!mounted || !identical(repository, ref.read(habitRepositoryProvider))) {
      return;
    }
    final result = await openHabitPage<HabitContact>(
      context,
      HabitProfileEditPage(
        contact: contact,
        traits: traits,
        tones: tones,
        example: example,
        playExample: playExample,
      ),
    );
    if (mounted &&
        result != null &&
        identical(repository, ref.read(habitRepositoryProvider))) {
      ref.invalidate(habitProfileProvider(contact.phone));
      ref.invalidate(habitProfileProvider(result.phone));
      setState(() => contact = result);
    }
  }

  Future<void> _openTranscript(
    HabitRecording recording,
    HabitClip clip, {
    bool chooseSpeaker = false,
  }) async {
    await playback.stop();
    if (!mounted || owner != ref.read(habitOwnerProvider)) return;
    await openHabitPage<void>(
      context,
      HabitTranscriptPage(
        recordingId: recording.id,
        clipId: clip.id,
        phone: contact.phone,
        chooseSpeaker: chooseSpeaker,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(habitRepositoryProvider, (_, next) {
      if (!identical(repository, next)) playback.stop();
    });
    if (owner != ref.watch(habitOwnerProvider) ||
        !identical(repository, ref.watch(habitRepositoryProvider))) {
      return const HabitSurface(title: '说话习惯', children: [Text('账号已切换')]);
    }
    ref.watch(habitScreeningObservationProvider);
    final library = ref.watch(habitControllerProvider).value;
    final current = repository;
    if (current is ServerHabitRepository) {
      return _serverProfile(library, current);
    }
    final parts = library?.clipsFor(contact.phone).toList() ?? [];
    final learning = ref.watch(habitLearningProvider);
    final traits =
        library?.edits[contact.phone] ??
        (parts.isEmpty
            ? List.filled(habitFields.length, '')
            : learning.traits(library!.speakersFor(contact.phone)));
    final tones = library?.toneEdits[contact.phone] ?? habitDefaultTones;
    return HabitSurface(
      title: contact.name,
      trailing: IconButton(
        tooltip: '编辑',
        onPressed: parts.isEmpty ? null : () => _edit(traits, tones),
        icon: const Icon(Icons.edit_outlined),
      ),
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: CircleAvatar(
            radius: 24,
            backgroundColor: const Color(0xffecedef),
            foregroundColor: habitMuted,
            child: Text(contact.name.characters.first),
          ),
          title: Text(contact.name),
          subtitle: Text(
            contact.phone,
            style: const TextStyle(color: habitMuted, fontSize: 13),
          ),
        ),
        if (traits.length > 3 && traits[3].isNotEmpty)
          Text(traits[3], style: const TextStyle(fontSize: 14)),
        if (parts.isNotEmpty && tones.isNotEmpty)
          HabitToneSection(
            tags: tones,
            utterance: learning.transcript(
              parts.first.clip,
              library!.association(parts.first.clip).speaker,
            ),
            onSample: (index) {
              final part = parts[index % parts.length];
              playback.play(part.recording, part.clip, select: true);
            },
            onPreview: () async {
              await showHabitTonePreview(context, playback, tones);
              if (mounted) await playback.stop();
            },
          ),
        const HabitSectionLabel('学到的 · 模拟结果'),
        HabitCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < habitFields.length; i++) ...[
                Text(
                  habitFields[i],
                  style: const TextStyle(color: habitMuted, fontSize: 12),
                ),
                Text(
                  i < traits.length && traits[i].isNotEmpty ? traits[i] : '—',
                ),
                if (i < habitFields.length - 1) const Divider(height: 20),
              ],
            ],
          ),
        ),
        const HabitSectionLabel('导入的录音'),
        HabitCard(
          padding: 0,
          child: Column(
            children: [
              for (final part in parts)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  minLeadingWidth: 18,
                  horizontalTitleGap: 10,
                  leading: const Icon(
                    Icons.headphones_outlined,
                    color: habitMuted,
                    size: 19,
                  ),
                  title: Text(
                    part.recording.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${habitElapsed(part.clip.startMs)} – ${habitElapsed(part.clip.endMs)} · ${part.recording.source}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (learning
                              .dialogue(part.clip)
                              .map((line) => line.speaker)
                              .toSet()
                              .length >
                          1)
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: habitBlue,
                          ),
                          onPressed: () => _openTranscript(
                            part.recording,
                            part.clip,
                            chooseSpeaker: true,
                          ),
                          child: const Text('更正说话人'),
                        ),
                      const Icon(Icons.chevron_right, color: habitMuted),
                    ],
                  ),
                  onTap: () => _openTranscript(part.recording, part.clip),
                ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        TextButton(
          onPressed: _delete,
          style: TextButton.styleFrom(
            foregroundColor: const Color(0xffb7323d),
            backgroundColor: const Color(0xfff8e8ea),
            minimumSize: const Size(double.infinity, 46),
          ),
          child: const Text('删除这个人的说话习惯'),
        ),
      ],
    );
  }
}
