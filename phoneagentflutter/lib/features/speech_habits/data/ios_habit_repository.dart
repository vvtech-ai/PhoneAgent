import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/habit_library.dart';
import 'api_habit_recordings.dart';
import '../domain/habit_recording.dart';

class IosHabitRepository implements HabitRepository {
  const IosHabitRepository(this.owner);

  static const _channel = MethodChannel(
    'com.chaken.phoneagent/watch-recordings',
  );
  static const _events = EventChannel(
    'com.chaken.phoneagent/watch-recordings/arrivals',
  );
  static final _arrivals = _events.receiveBroadcastStream();
  final String owner;

  static Future<void> bindOwner(String owner) =>
      _channel.invokeMethod<void>('bindOwner', {'owner': owner});

  @override
  Stream<void> get watchArrivals =>
      _arrivals.where((event) => event == owner).map<void>((_) {});

  @override
  Future<HabitLibrary> load() async {
    final data = await _channel.invokeMapMethod<String, Object?>('load', {
      'owner': owner,
    });
    final json =
        jsonDecode(data?['state'] as String? ?? '{}') as Map<String, dynamic>;
    final links = json['associations'] as Map<String, dynamic>? ?? {};
    final edits = json['edits'] as Map<String, dynamic>? ?? {};
    final toneEdits = json['toneEdits'] as Map<String, dynamic>? ?? {};
    final recordings =
        (data?['recordings'] as List? ?? [])
            .cast<Map<Object?, Object?>>()
            .map(HabitRecording.fromMap)
            .toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return HabitLibrary(
      recordings: recordings,
      watchConnected: data?['watchConnected'] as bool?,
      watchConnection: HabitWatchConnection.values
          .where((state) => state.name == data?['watchConnection'])
          .firstOrNull,
      watchSync: HabitWatchSyncProgress.fromMap(data?['watchSync']),
      associations: links.map(
        (key, value) => MapEntry(
          key,
          HabitAssociation.fromMap(value as Map<String, dynamic>),
        ),
      ),
      edits: edits.map(
        (key, value) => MapEntry(key, (value as List).cast<String>()),
      ),
      toneEdits: toneEdits.map(
        (key, value) => MapEntry(
          key,
          (value as List)
              .cast<Map<String, dynamic>>()
              .map(HabitToneTag.fromMap)
              .toList(),
        ),
      ),
    );
  }

  Future<Map<String, dynamic>> readScreeningState() async => jsonDecode(
    await _channel.invokeMethod<String>('screeningState', {'owner': owner}) ??
        '{}',
  ) as Map<String, dynamic>;

  Future<void> writeScreeningState(Map<String, dynamic> value) =>
      _channel.invokeMethod<void>('saveScreeningState', {
        'owner': owner,
        'state': jsonEncode(value),
      });

  Future<int> retentionDays() async =>
      (await _channel.invokeMethod<int>('retentionDays', {'owner': owner}))!;

  Future<void> saveRetentionDays(int days) => _channel.invokeMethod<void>(
    'saveRetentionDays',
    {'owner': owner, 'days': days},
  );

  Future<int> clearOriginal(String id, String digest) async =>
      (await _channel.invokeMethod<int>('clearOriginal', {
        'owner': owner,
        'id': id,
        'digest': digest,
      }))!;

  Future<List<HabitCallWindow>> callWindows(HabitRecording recording) async {
    final rows = await _channel.invokeListMethod<Object?>('callWindows', {
      'owner': owner,
      'startedAtMs': recording.startedAt.millisecondsSinceEpoch,
      'durationMs': recording.durationMs,
    });
    return [
      for (final row in rows ?? const [])
        (startMs: (row as Map)['startMs'] as int, endMs: row['endMs'] as int),
    ];
  }

  @override
  Future<void> save(HabitLibrary library) =>
      _channel.invokeMethod<void>('saveState', {
        'owner': owner,
        'state': jsonEncode({
          'associations': library.associations.map(
            (id, association) => MapEntry(id, association.toMap()),
          ),
          'edits': library.edits,
          'toneEdits': library.toneEdits.map(
            (phone, tones) =>
                MapEntry(phone, tones.map((tone) => tone.toMap()).toList()),
          ),
        }),
      });

  @override
  Future<HabitWatchSyncReceipt> requestWatchSync() async {
    final result = await _channel.invokeMapMethod<String, String>('sync', {
      'owner': owner,
    });
    return (
      status: HabitWatchSync.values.byName(result!['status']!),
      batchId: result['batchId']!,
    );
  }
}
