part of 'server_habit_repository.dart';

extension ServerHabitProfiles on ServerHabitRepository {
  Future<void> _refreshContactDirectory() async {
    final contacts = await api.contacts();
    _requireOpen();
    _contacts = [
      for (final row in contacts)
        if (ServerHabitRepository._contact(row['name'], row['phone'])
            case final contact?)
          HabitContact(
            contact.name,
            contact.phone,
            summary: row['summary'] is String ? row['summary'] as String : null,
            recordingCount: row['recordings'] is int
                ? row['recordings'] as int
                : null,
          ),
    ];
  }

  Future<void> updateContact(
    HabitContact previous,
    HabitContact contact,
    Map<String, String> traits,
    List<HabitToneTag>? tones,
  ) => _serialize(() async {
    final edited = await api.updateProfile(
      previous.phone,
      contact,
      traits,
      tones,
    );
    _requireOpen();
    onPreviewInvalidated?.call(previous.phone);
    if (contact.phone != previous.phone) {
      onPreviewInvalidated?.call(contact.phone);
    }
    final updated = ServerHabitRepository._contact(
      edited['name'],
      edited['phone'],
    );
    if (updated == null || updated.phone != contact.phone) {
      throw ApiFailure.invalidResponse;
    }
    final row = HabitContact(
      updated.name,
      updated.phone,
      summary: edited['summary'] as String?,
      recordingCount: (edited['recordings'] as List?)?.length,
    );
    _contacts = [
      row,
      ..._contacts.where(
        (item) => item.phone != previous.phone && item.phone != row.phone,
      ),
    ];
    final ids = {
      for (final recording
          in (edited['recordings'] as List? ?? const []).whereType<Map>())
        recording['id'],
    };
    final state = await local.readScreeningState();
    for (final entry in state.entries) {
      final saved = entry.value as Map<String, dynamic>;
      if (saved['profileRemoved'] == true) continue;
      final source = saved['source'] as Map<String, dynamic>?;
      if (source == null) continue;
      final parts = (source['parts'] as List).cast<Map<String, dynamic>>();
      bool linked(Map<String, dynamic> part) =>
          ids.contains(part['id']) && part['phone'] == previous.phone;
      if (!parts.any(linked)) continue;
      await _writeEntry(entry.key, {
        ...saved,
        'source': {
          ...source,
          'parts': [
            for (final part in parts)
              if (linked(part))
                {...part, 'phone': updated.phone, 'name': updated.name}
              else
                part,
          ],
        },
      });
    }
  });

  Future<void> deleteProfile(HabitContact contact) => _serialize(() async {
    final state = await local.readScreeningState();
    _requireOpen();
    try {
      await api.deleteProfile(contact.phone);
    } on Object catch (error) {
      if (error != ApiFailure.network &&
          !(error is ApiHttpFailure && error.statusCode == 404)) {
        rethrow;
      }
      if (!await _profileAbsent(contact.phone)) rethrow;
    }
    _requireOpen();
    onPreviewInvalidated?.call(contact.phone);
    _contacts = _contacts.where((item) => item.phone != contact.phone).toList();
    for (final entry in state.entries) {
      final saved = entry.value as Map<String, dynamic>;
      if (saved['profileRemoved'] == true) continue;
      final row = HabitRecording.fromMap(saved['recording'] as Map);
      final source = ServerHabitRepository._source(saved, row);
      if (source == null ||
          !source.parts.any((part) => part.phone == contact.phone)) {
        continue;
      }
      try {
        final fresh = await api.find(
          sourceId: source.id,
          digest: source.sha256,
          durationMs: source.durationMs,
        );
        _requireOpen();
        if (fresh == null ||
            fresh.id != source.id ||
            fresh.recordedAtMs != row.startedAt.millisecondsSinceEpoch) {
          continue;
        }
        await _writeEntry(
          entry.key,
          {...saved, 'source': fresh.json}..remove('pendingProfileRemoval'),
        );
      } on Object {
        _requireOpen();
        // Keep the recording visible with its last known state until refresh.
      }
    }
  });

  Future<bool> _profileAbsent(String phone) async {
    try {
      await api.profile(phone);
      return false;
    } on ApiHttpFailure catch (error) {
      if (error.statusCode == 404) return true;
      rethrow;
    }
  }
}
