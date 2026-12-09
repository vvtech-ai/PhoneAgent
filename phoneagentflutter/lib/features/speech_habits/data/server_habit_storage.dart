part of 'server_habit_repository.dart';

// Storage shares the repository queue with uploads and selection updates.
extension _ServerHabitStorage on ServerHabitRepository {
  Future<HabitStorageOverview> _readStorageOverview() async {
    final days = await local.retentionDays();
    final recordings = (await local.load()).recordings;
    final state = await local.readScreeningState();
    final clearable = <String, int>{};
    var total = 0;
    for (final row in recordings) {
      if (row.originalBytes <= 0) continue;
      total += row.originalBytes;
      try {
        if (await _confirmedLearned(row, state) != null) {
          clearable[row.id] = row.originalBytes;
        }
      } on Object {
        _requireOpen();
        // An unverified source contributes only to total occupancy.
      }
    }
    return HabitStorageOverview(
      days: days,
      totalBytes: total,
      clearable: Map.unmodifiable(clearable),
    );
  }

  Future<HabitStorageCleanup> _cleanStorage({
    int days = 0,
    Map<String, int>? confirmed,
  }) async {
    if (days == 0 && confirmed == null) {
      return (releasedBytes: 0, incomplete: false);
    }
    final cutoff = DateTime.now().toUtc().subtract(Duration(days: days));
    final recordings = (await local.load()).recordings;
    final state = await local.readScreeningState();
    var released = 0;
    var incomplete = false;
    for (final row in recordings) {
      _requireOpen();
      if (row.originalBytes <= 0 ||
          (confirmed != null
              ? confirmed[row.id] != row.originalBytes
              : row.startedAt.isAfter(cutoff))) {
        continue;
      }
      try {
        final source = await _confirmedLearned(row, state);
        if (source == null) {
          incomplete |= confirmed != null;
          continue;
        }
        final entry = state[row.id] as Map<String, dynamic>;
        // Commit the latest server result before the only irreversible step.
        await _writeEntry(row.id, {...entry, 'source': source.json});
        _requireOpen();
        released += await local.clearOriginal(row.id, source.sha256);
      } on Object {
        _requireOpen();
        incomplete = true;
      }
    }
    return (releasedBytes: released, incomplete: incomplete);
  }

  Future<HabitRecordingSource?> _confirmedLearned(
    HabitRecording row,
    Map<String, dynamic> state,
  ) async {
    _requireOpen();
    final entry = state[row.id] as Map<String, dynamic>?;
    if (entry == null || _currentStates.containsKey(row.id)) return null;
    final cached = ServerHabitRepository._source(entry, row);
    if (cached == null ||
        cached.status != HabitSourceStatus.ready ||
        cached.parts.isEmpty) {
      return null;
    }
    final latest = await api.find(
      sourceId: cached.id,
      digest: cached.sha256,
      durationMs: row.durationMs,
    );
    _requireOpen();
    if (latest == null) throw const ApiHttpFailure(404);
    // The server allows up to one second between submitted and measured audio.
    if (latest.recordedAtMs != row.startedAt.millisecondsSinceEpoch ||
        (latest.durationMs - row.durationMs).abs() > 1000) {
      throw ApiFailure.invalidResponse;
    }
    final savedVersions = {
      for (final part in cached.parts) part.id: part.version,
    };
    return latest.status == HabitSourceStatus.ready &&
            latest.parts.length == savedVersions.length &&
            latest.parts.every(
              (part) =>
                  part.version >=
                      (savedVersions[part.id] ?? part.version + 1) &&
                  part.voice == 'OWNER' &&
                  part.status == 'ready' &&
                  ServerHabitRepository._contact(part.name, part.phone) != null,
            )
        ? latest
        : null;
  }
}
