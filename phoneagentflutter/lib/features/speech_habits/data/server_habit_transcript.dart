part of 'server_habit_repository.dart';

extension ServerHabitTranscripts on ServerHabitRepository {
  Future<List<HabitOwnerLine>> ownerTranscript({
    required String recordingId,
    required int partId,
    required String phone,
    required int version,
    required int durationMs,
  }) async {
    final row = await api.recording(partId);
    _requireOpen();
    if (ServerHabitRepository._contact(row['name'], row['phone'])?.phone !=
        phone) {
      throw ApiFailure.invalidResponse;
    }
    final lines = HabitOwnerLine.read(row['lines'], durationMs);
    if (lines.isEmpty) return lines;
    await _serialize(() async {
      final state = await local.readScreeningState();
      final entry = state[recordingId] as Map<String, dynamic>?;
      final source = entry?['source'] as Map<String, dynamic>?;
      if (entry == null || source == null || entry['profileRemoved'] == true) {
        return;
      }
      final parts = (source['parts'] as List).cast<Map<String, dynamic>>();
      final index = parts.indexWhere(
        (part) =>
            part['id'] == partId &&
            part['version'] == version &&
            ServerHabitRepository._contact(
                  part['name'],
                  part['phone'],
                )?.phone ==
                phone,
      );
      if (index < 0) return;
      await _writeEntry(recordingId, {
        ...entry,
        'source': {
          ...source,
          'parts': [
            for (final (position, part) in parts.indexed)
              if (position == index)
                {...part, 'lines': lines.map((line) => line.toMap()).toList()}
              else
                part,
          ],
        },
      });
    });
    _requireOpen();
    return lines;
  }
}
