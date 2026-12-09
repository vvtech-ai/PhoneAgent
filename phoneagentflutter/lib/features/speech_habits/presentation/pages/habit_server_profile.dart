part of 'habit_profile_page.dart';

extension _HabitServerProfile on _HabitProfilePageState {
  Widget _serverProfile(HabitLibrary? library, ServerHabitRepository current) {
    final state = ref.watch(habitProfileProvider(contact.phone));
    final profile = state.value;
    final summary = profile?['summary'] as String? ?? contact.summary;
    final traits = {
      for (final row
          in (profile?['traits'] as List? ?? const []).whereType<Map>())
        if (row['key'] is String && row['text'] is String)
          row['key'] as String: row['text'] as String,
    };
    final values = [for (final key in habitFieldKeys) traits[key] ?? ''];
    final tone = profile?['tone'];
    final tags = (tone is Map ? tone['tags'] as List? ?? const [] : const [])
        .whereType<Map>()
        .where(
          (tag) => tag['text'] is String && (tag['text'] as String).isNotEmpty,
        )
        .toList();
    final parts = library?.clipsFor(contact.phone).toList() ?? [];
    final knownIds = parts.map((part) => part.clip.serverId).toSet();
    final remote = (profile?['recordings'] as List? ?? const [])
        .whereType<Map>()
        .where((row) => row['id'] is int && !knownIds.contains(row['id']))
        .toList();
    final remoteIds = remote.map((row) => row['id']).toSet();

    VoidCallback? listen(
      WidgetRef watcher,
      Map tag,
      HabitPlaybackController player,
    ) {
      final example = tag['example'];
      if (example is! Map ||
          example['recording_id'] is! int ||
          example['start_s'] is! num ||
          example['end_s'] is! num) {
        return null;
      }
      final id = example['recording_id'] as int;
      final start = (example['start_s'] as num).toDouble();
      final end = (example['end_s'] as num).toDouble();
      if (!start.isFinite ||
          !end.isFinite ||
          start < 0 ||
          end <= start ||
          end - start > 60 ||
          !(end * 1000).isFinite) {
        return null;
      }
      if (!identical(current, watcher.watch(habitRepositoryProvider))) {
        return null;
      }
      final currentLibrary = watcher.watch(habitControllerProvider).value;
      if (currentLibrary == null) return null;
      final local = _originalFor(currentLibrary, id);
      final exampleId = 'example:$id:$start:$end';
      final phone = contact.phone;
      if (local != null) {
        final clip = local.clip;
        final recording = local.recording;
        final begin = clip.startMs + (start * 1000).round();
        final finish = clip.startMs + (end * 1000).round();
        if (currentLibrary.association(clip).contact?.phone != contact.phone ||
            !recording.hasOriginal ||
            finish > clip.endMs ||
            finish <= begin) {
          return null;
        }
        HabitRecording? playableRecording(HabitLibrary? library) {
          final updated = _originalFor(library, id);
          if (updated == null ||
              !updated.recording.hasOriginal ||
              updated.recording.id != recording.id ||
              updated.clip.startMs != clip.startMs ||
              updated.clip.endMs != clip.endMs ||
              library?.association(updated.clip).contact?.phone != phone) {
            return null;
          }
          return updated.recording;
        }

        watcher.listen(habitControllerProvider, (_, next) {
          if (playableRecording(next.value) == null) {
            player.stopIfSource(exampleId);
          }
        });
        return () {
          if (!mounted ||
              !identical(current, ref.read(habitRepositoryProvider))) {
            return;
          }
          final updated = playableRecording(
            ref.read(habitControllerProvider).value,
          );
          if (updated != null) {
            player.play(
              updated,
              HabitClip(exampleId, begin, finish),
              select: true,
            );
          }
        };
      }
      if (!remoteIds.contains(id)) return null;
      final query = habitRemoteRecordingProvider(id);
      if (!canPlayServerHabitOriginal(watcher.watch(query).value, phone)) {
        return null;
      }
      watcher.listen(query, (_, next) {
        if (!canPlayServerHabitOriginal(next.value, phone)) {
          player.stopIfSource(exampleId);
        }
      });
      return () => player.playRemote(
        () async {
          final row = await current.api.recording(id);
          if (!canPlayServerHabitOriginal(row, phone)) {
            throw ApiFailure.unavailable;
          }
          return current.api.clip(id, start, end);
        },
        'audio/wav',
        sourceId: exampleId,
      );
    }

    final example = tags.where((tag) => tag['example'] is Map).firstOrNull;
    final exampleText = (example?['example'] as Map?)?['text'] as String?;

    Future<void> preview() async {
      final phone = contact.phone;
      await playback.stop();
      bool isCurrent() =>
          mounted &&
          contact.phone == phone &&
          identical(current, ref.read(habitRepositoryProvider));
      if (!mounted || !isCurrent()) return;

      String? profileKey() {
        if (!isCurrent()) return null;
        final profileState = ref.read(habitProfileProvider(phone));
        final detail = profileState.asData?.value;
        if (profileState.isLoading || detail == null) return null;
        final input = jsonEncode([
          detail['updated_at'],
          detail['name'],
          detail['traits'],
          detail['tone'],
        ]);
        return sha256.convert(utf8.encode(input)).toString();
      }

      final cache = ref.read(habitPreviewCacheProvider);
      await showHabitServerTonePreview(
        context,
        playback,
        (voice, refreshFrom, sheetIsCurrent) {
          final assetVersion = voice.version!;
          final profile = profileKey();
          bool profileCurrent() => sheetIsCurrent() && profileKey() == profile;
          Future<HabitPreview> generate() => HabitPreview.request(
            () => current.api.preview(phone, null, assetVersion: assetVersion),
            refreshFrom: refreshFrom,
            isCurrent: profileCurrent,
          );
          if (profile == null) return generate();
          return cache.load(
            (
              phone: phone,
              profile: profile,
              model: voice.model,
              voice: assetVersion,
              mode: voice.type!.name,
            ),
            refreshFrom: refreshFrom,
            isCurrent: profileCurrent,
            generate: generate,
          );
        },
        isCurrent: isCurrent,
        example: exampleText,
        playExample: example == null
            ? null
            : (ref) => listen(ref, example, playback),
      );
    }

    return HabitSurface(
      title: contact.name,
      trailing: IconButton(
        tooltip: '编辑',
        icon: const Icon(Icons.edit_outlined),
        onPressed: profile == null || deleting
            ? null
            : () => _edit(
                values,
                [
                  for (final tag in tags)
                    HabitToneTag(
                      tag['text'] as String,
                      tag['when'] as String? ?? '',
                    ),
                ],
                example: exampleText,
                playExample: example == null
                    ? null
                    : (ref, player) => listen(ref, example, player),
              ),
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
          subtitle: Text(_displayPhone(contact.phone)),
        ),
        if (summary != null && summary.isNotEmpty) Text(summary),
        if (state.isLoading && profile == null)
          const Center(child: CircularProgressIndicator())
        else if (state.hasError)
          HabitCard(
            child: ListTile(
              title: const Text('习惯档案暂不可用，点此重试'),
              onTap: () => ref.invalidate(habitProfileProvider(contact.phone)),
            ),
          ),
        if (tone is Map &&
            tone['lines'] is int &&
            (tone['lines'] as int) > 0) ...[
          const HabitSectionLabel('语气'),
          _distribution(tone),
        ],
        if (tags.isNotEmpty) ...[
          const HabitSectionLabel('常用语气'),
          HabitCard(
            child: Column(
              children: [
                for (final (i, tag) in tags.indexed) ...[
                  if (i > 0) const Divider(height: 16),
                  HabitToneTagTile(
                    title: tag['text'] as String,
                    index: i,
                    share: switch (tag['share']) {
                      final num share
                          when share.isFinite && share >= 0 && share <= 1 =>
                        share.toDouble(),
                      _ => null,
                    },
                    description: tag['when'] as String?,
                    example: (tag['example'] as Map?)?['text'] as String?,
                    onListen: listen(ref, tag, playback),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          HabitButton('试听', onPressed: preview),
        ],
        if (profile != null) ...[
          const HabitSectionLabel('学到的'),
          HabitCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, label) in habitFields.indexed) ...[
                  if (i > 0) const Divider(height: 20),
                  Text(
                    label,
                    style: const TextStyle(color: habitMuted, fontSize: 12),
                  ),
                  Text(values[i].isEmpty ? '—' : values[i]),
                ],
              ],
            ),
          ),
        ],
        if (parts.isNotEmpty || remote.isNotEmpty) ...[
          const HabitSectionLabel('关联录音'),
          HabitCard(
            padding: 0,
            child: Column(
              children: [
                for (final part in parts)
                  ListTile(
                    leading: const Icon(
                      Icons.headphones_outlined,
                      color: habitMuted,
                    ),
                    title: Text(part.recording.name),
                    subtitle: Text(
                      _recordingLabel(
                        (part.clip.endMs - part.clip.startMs) / 1000,
                        part.recording.startedAt.add(
                          Duration(milliseconds: part.clip.startMs),
                        ),
                      ),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: habitMuted,
                    ),
                    onTap: part.clip.serverId == null
                        ? null
                        : () async {
                            await playback.stop();
                            if (mounted &&
                                identical(
                                  current,
                                  ref.read(habitRepositoryProvider),
                                )) {
                              openHabitPage(
                                context,
                                HabitProfileRecordingPage(
                                  id: part.clip.serverId!,
                                  contact: contact,
                                  local: (
                                    recordingId: part.recording.id,
                                    clipId: part.clip.id,
                                  ),
                                ),
                              );
                            }
                          },
                  ),
                for (final row in remote) _remoteRecording(row, current),
              ],
            ),
          ),
        ],
        if (profile != null) ...[
          const SizedBox(height: 24),
          HabitCard(
            padding: 0,
            child: TextButton(
              onPressed: deleting ? null : _delete,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xffb52f3f),
                minimumSize: const Size.fromHeight(50),
              ),
              child: const Text('删掉这个人的说话习惯'),
            ),
          ),
        ],
        ListenableBuilder(
          listenable: playback,
          builder: (_, _) => playback.failed
              ? const Text('录音播放失败，请重试')
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  ({HabitRecording recording, HabitClip clip})? _originalFor(
    HabitLibrary? library,
    int partId,
  ) {
    for (final recording in library?.recordings ?? const <HabitRecording>[]) {
      final clip = recording.clips
          .where((clip) => clip.serverId == partId)
          .firstOrNull;
      if (clip != null) return (recording: recording, clip: clip);
    }
    return null;
  }

  Widget _remoteRecording(Map row, ServerHabitRepository current) {
    final id = row['id'] as int;
    final fixable =
        row['status'] == 'needs_speaker' &&
        canCorrectHabitSpeaker(
          ref.watch(habitRemoteRecordingProvider(id)).value,
          contact.phone,
        );
    Future<void> open({bool choose = false}) async {
      await playback.stop();
      if (mounted && identical(current, ref.read(habitRepositoryProvider))) {
        await openHabitPage(
          context,
          HabitProfileRecordingPage(
            id: id,
            contact: contact,
            fileName: row['file_name'] as String?,
            duration: row['duration_s'] as num?,
            startedAt: _recordingDate(row['created_at']),
            source: row['source'] as String?,
            chooseSpeaker: choose,
          ),
        );
      }
    }

    final time = row['created_at'];
    return ListTile(
      leading: const Icon(Icons.headphones_outlined, color: habitMuted),
      title: Text(row['file_name'] as String? ?? '关联录音'),
      subtitle: Text(
        _recordingLabel(
          row['duration_s'] as num?,
          time is int
              ? DateTime.fromMillisecondsSinceEpoch(time * 1000, isUtc: true)
              : null,
        ),
      ),
      trailing: fixable
          ? TextButton(
              onPressed: () => open(choose: true),
              child: const Text('更正说话人'),
            )
          : const Icon(Icons.chevron_right, color: habitMuted),
      onTap: open,
    );
  }

  static DateTime? _recordingDate(Object? seconds) =>
      seconds is num && seconds.isFinite
      ? DateTime.fromMillisecondsSinceEpoch(
          (seconds * 1000).round(),
          isUtc: true,
        )
      : null;

  static String _displayPhone(String phone) =>
      RegExp(r'^1[0-9]{10}$').hasMatch(phone)
      ? '${phone.substring(0, 3)} ${phone.substring(3, 7)} ${phone.substring(7)}'
      : phone;

  static String _recordingLabel(num? duration, DateTime? startedAt) => [
    if (duration != null && duration.isFinite && duration >= 0)
      '${duration.round()} 秒',
    if (startedAt != null)
      DateUtils.isSameDay(
            startedAt.toLocal(),
            DateTime.now().subtract(const Duration(days: 1)),
          )
          ? '昨天 ${habitClock(startedAt).substring(0, 5)}'
          : habitRecordingTitle(startedAt),
  ].join(' · ');

  static Widget _distribution(Map tone) {
    final level = tone['level'];
    final moods = (tone['moods'] as List? ?? const []).whereType<Map>();
    return HabitToneDistribution(
      lines: tone['lines'] as int,
      level: level is num && level >= 0 && level <= 1 ? level.toDouble() : null,
      moods: [
        for (final mood in moods)
          if (mood['label'] is String &&
              mood['share'] is num &&
              (mood['share'] as num) >= 0 &&
              (mood['share'] as num) <= 1)
            (
              label: mood['label'] as String,
              share: (mood['share'] as num).toDouble(),
            ),
      ],
    );
  }
}
