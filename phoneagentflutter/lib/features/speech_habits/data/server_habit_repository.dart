import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../../core/network/account_session.dart';
import '../../voice_clone/data/certified_recording_repository.dart';
import '../../voice_clone/data/api_personal_certified_recording.dart';
import '../../voice_clone/domain/clone_candidate.dart';
import '../domain/habit_library.dart';
import '../domain/habit_recording.dart';
import '../domain/habit_storage.dart';
import 'api_habit_recordings.dart';
import 'ios_habit_repository.dart';

part 'server_habit_storage.dart';
part 'server_habit_profile.dart';
part 'server_habit_transcript.dart';

class ServerHabitRepository implements HabitRepository {
  ServerHabitRepository(
    this.local,
    this.api,
    this.certification, {
    this.onPreviewInvalidated,
  });

  final IosHabitRepository local;
  final ApiHabitRecordings api;
  final CertifiedRecordingRepository certification;
  final void Function(String phone)? onPreviewInvalidated;
  final _currentStates = <String, HabitRecordingStatus>{};
  final _failures = <String, String>{};
  final _referenceCheckFailures = <String>{};
  List<HabitContact> _contacts = const [];
  bool _closed = false;
  Future<void> _operations = Future.value();

  void close() => _closed = true;

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _operations.then((_) {
      _requireOpen();
      return operation();
    });
    _operations = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  void _requireOpen() {
    if (_closed) throw ApiFailure.sessionChanged;
  }

  @override
  Stream<void> get watchArrivals => local.watchArrivals;

  @override
  Future<HabitWatchSyncReceipt> requestWatchSync() => local.requestWatchSync();

  @override
  Future<void> save(HabitLibrary library) async => throw ApiFailure.rejected;

  @override
  Future<HabitLibrary> load() async {
    final inbox = await local.load();
    final state = await local.readScreeningState();
    final originals = {for (final row in inbox.recordings) row.id: row};
    final associations = <String, HabitAssociation>{};
    final recordings = <HabitRecording>[];
    for (final id in {...originals.keys, ...state.keys}) {
      final entry = state[id] as Map<String, dynamic>? ?? {};
      if (entry['profileRemoved'] == true) {
        continue;
      }
      final original = originals[id];
      final recording =
          original ?? HabitRecording.fromMap(entry['recording'] as Map);
      final hasOriginal =
          original != null &&
          original.path.isNotEmpty &&
          await File(original.path).exists();
      final source = _source(entry, recording);
      final clips = <HabitClip>[];
      if (source?.status == HabitSourceStatus.ready) {
        for (final part in source!.parts) {
          final clip = HabitClip(
            'sdk:${part.id}',
            part.startMs,
            part.endMs,
            kind: part.kind,
            canAssociate: part.canSelect,
            learningStatus: part.status,
            serverId: part.id,
            version: part.version,
            ownerTranscript: part.ownerTranscript,
          );
          clips.add(clip);
          associations[clip.id] = HabitAssociation(
            skipped: part.status == 'skipped',
            contact: _contact(part.name, part.phone),
          );
        }
        if (hasOriginal) {
          for (final window in _windows(entry)) {
            final overlaps = clips.any(
              (clip) =>
                  clip.serverId != null &&
                  clip.startMs < window.endMs &&
                  clip.endMs > window.startMs,
            );
            if (!overlaps) {
              clips.add(
                HabitClip(
                  '$id:window:${window.startMs}',
                  window.startMs,
                  window.endMs,
                  kind: 'WINDOW',
                  canAssociate: false,
                ),
              );
            }
          }
        }
      }
      clips.sort((a, b) => a.startMs.compareTo(b.startMs));
      final status =
          _currentStates[id] ??
          switch (source?.status) {
            HabitSourceStatus.ready => HabitRecordingStatus.ready,
            HabitSourceStatus.processing => HabitRecordingStatus.processing,
            HabitSourceStatus.failed => HabitRecordingStatus.failed,
            HabitSourceStatus.needsReference => HabitRecordingStatus.failed,
            null => HabitRecordingStatus.pending,
          };
      recordings.add(
        recording.withScreening(
          status,
          clips,
          originalPath: hasOriginal ? original.path : '',
          message:
              _failures[id] ??
              (source?.status == HabitSourceStatus.needsReference
                  ? _referenceFailureMessage(source!)
                  : source?.status == HabitSourceStatus.failed
                  ? _safeError(source?.json['error'])
                  : null),
        ),
      );
    }
    recordings.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return HabitLibrary(
      recordings: recordings,
      associations: associations,
      serverContacts: _contacts,
      watchConnected: inbox.watchConnected,
      watchConnection: inbox.watchConnection,
      watchSync: inbox.watchSync,
    );
  }

  Future<HabitStorageOverview> storageOverview() =>
      _serialize(_readStorageOverview);

  Future<HabitStorageCleanup> setRetentionDays(int days) =>
      _serialize(() async {
        if (days < 0 || days > 3650) throw ApiFailure.rejected;
        final previous = await local.retentionDays();
        _requireOpen();
        await local.saveRetentionDays(days);
        final shortened = days > 0 && (previous == 0 || days < previous);
        return _cleanStorage(days: shortened ? days : 0);
      });

  Future<HabitStorageCleanup> checkExpired() =>
      _serialize(() async => _cleanStorage(days: await local.retentionDays()));

  Future<HabitStorageCleanup> clearLearned(HabitStorageOverview confirmed) =>
      _serialize(() => _cleanStorage(confirmed: confirmed.clearable));

  Future<void> advance({
    required bool poll,
    String? retryRecordingId,
    bool reconcile = false,
    required Future<void> Function() publish,
  }) => _serialize(
    () => _advance(
      poll: poll,
      retryRecordingId: retryRecordingId,
      reconcile: reconcile,
      publish: publish,
    ),
  );

  Future<CertifiedCloneRecording?> _resolveReference() =>
      certification.restoreIfMissing(() async {
        _requireOpen();
        for (var attempt = 0; attempt < 2; attempt++) {
          final existing = await api.checkReference();
          _requireOpen();
          if (existing?.isValid != true) return null;
          try {
            return await ApiPersonalCertifiedRecording(
              api.api,
              isCurrent: () => !_closed,
            ).download(existing!.id);
          } on Exception catch (failure) {
            final versionChanged = switch (failure) {
              ApiCodeFailure(
                code: ApiPersonalCertifiedRecording.versionConflictCode,
              ) =>
                true,
              ApiHttpFailure(statusCode: 409) => true,
              _ => false,
            };
            if (attempt != 0 || !versionChanged) rethrow;
          }
        }
        throw ApiFailure.invalidResponse;
      });

  Future<void> _advance({
    required bool poll,
    required String? retryRecordingId,
    required bool reconcile,
    required Future<void> Function() publish,
  }) async {
    final inbox = await local.load();
    final state = await local.readScreeningState();
    final originals = {for (final row in inbox.recordings) row.id: row};
    for (final id in {...originals.keys, ...state.keys}) {
      if (_closed) return;
      final retry = id == retryRecordingId;
      if (retryRecordingId != null && !retry) continue;
      final original = originals[id];
      var entry = (state[id] as Map<String, dynamic>?) ?? {};
      if (entry['profileRemoved'] == true) continue;
      final hadPendingRemoval = entry['pendingProfileRemoval'] == true;
      if (hadPendingRemoval) {
        entry = {...entry}..remove('pendingProfileRemoval');
        state[id] = entry;
        await _writeEntry(id, entry);
      }
      final recording =
          original ?? HabitRecording.fromMap(entry['recording'] as Map);
      final previous = _source(entry, recording);
      final hasLearning =
          previous?.parts.any((part) => part.status == 'processing') ?? false;
      if (previous?.status == HabitSourceStatus.ready &&
          !reconcile &&
          !hadPendingRemoval &&
          !(poll && hasLearning)) {
        continue;
      }
      if (previous?.status == HabitSourceStatus.processing && !poll && !retry) {
        continue;
      }
      if ((previous?.status == HabitSourceStatus.failed ||
              previous?.status == HabitSourceStatus.needsReference) &&
          !retry &&
          !(previous != null &&
              _canRestoreReference(previous) &&
              entry['referenceRecoveryFailed'] != true)) {
        continue;
      }
      if (_currentStates[id] == HabitRecordingStatus.failed &&
          !retry &&
          !(reconcile && _referenceCheckFailures.contains(id))) {
        continue;
      }
      var checkingReference = false;
      var resupplyingReference = false;
      try {
        final file = original == null || original.path.isEmpty
            ? null
            : File(original.path);
        final hasFile = file != null && await file.exists();
        final digest =
            entry['digest'] as String? ??
            (hasFile
                ? (await sha256.bind(file.openRead()).first).toString()
                : null);
        if (digest == null || _closed) continue;
        var found = await api.find(
          sourceId: previous?.id,
          digest: digest,
          durationMs: recording.durationMs,
        );
        if (found == null && previous != null) {
          found = await api.find(
            digest: digest,
            durationMs: recording.durationMs,
          );
          final confirmedUploadFailure =
              retry &&
              previous.status == HabitSourceStatus.failed &&
              const {'上传保存失败', '录音保存失败'}.contains(previous.json['error']);
          if (found == null && !confirmedUploadFailure) {
            throw const ApiHttpFailure(404);
          }
        }
        if (_closed) return;
        final windows = entry.containsKey('windows')
            ? _windows(entry)
            : await local.callWindows(recording);
        if (found?.status == HabitSourceStatus.needsReference &&
            !retry &&
            (!_canRestoreReference(found!) ||
                entry['referenceRecoveryFailed'] == true)) {
          state[id] = _entry(recording, digest, windows, found);
          await _writeEntry(id, state[id] as Map<String, dynamic>);
          _currentStates.remove(id);
          _failures[id] = _referenceFailureMessage(found);
          await publish();
          continue;
        }
        if (found == null ||
            found.status == HabitSourceStatus.needsReference ||
            (retry && found.status == HabitSourceStatus.failed)) {
          if (!hasFile) continue;
          checkingReference = true;
          final reference = await _resolveReference();
          _referenceCheckFailures.remove(id);
          checkingReference = false;
          if (_closed) return;
          if (reference == null) {
            _currentStates[id] = HabitRecordingStatus.needsCertification;
            _failures.remove(id);
            await publish();
            continue;
          }
          if ((await sha256.bind(file.openRead()).first).toString() != digest) {
            throw ApiFailure.invalidResponse;
          }
          if (_closed) return;
          resupplyingReference = found != null;
          state[id] = _entry(recording, digest, windows, found);
          await _writeEntry(id, state[id] as Map<String, dynamic>);
          _currentStates[id] = HabitRecordingStatus.uploading;
          _failures.remove(id);
          await publish();
          if (_closed) return;
          found = await api.upload(
            path: file.path,
            digest: digest,
            recordedAtMs: recording.startedAt.millisecondsSinceEpoch,
            durationMs: recording.durationMs,
            windows: windows,
            reference: HabitCertificationReference.local(reference),
            sourceId: found?.id,
          );
        }
        if (found.recordedAtMs != recording.startedAt.millisecondsSinceEpoch) {
          throw ApiFailure.invalidResponse;
        }
        final frozenWindows = found.json['callWindows'] is List
            ? _windows({'windows': found.json['callWindows']})
            : windows;
        state[id] = _entry(recording, digest, frozenWindows, found);
        await _writeEntry(id, state[id] as Map<String, dynamic>);
        _currentStates.remove(id);
        _failures.remove(id);
        _referenceCheckFailures.remove(id);
        await publish();
      } on Object catch (error) {
        if (_closed) return;
        if (resupplyingReference) {
          final failedEntry = state[id] as Map<String, dynamic>;
          failedEntry['referenceRecoveryFailed'] = true;
          await _writeEntry(id, failedEntry);
          _currentStates[id] = HabitRecordingStatus.failed;
        }
        if (checkingReference) _referenceCheckFailures.add(id);
        if (previous == null) _currentStates[id] = HabitRecordingStatus.failed;
        _failures[id] = switch (error) {
          ApiHttpFailure(statusCode: 403) => '当前账号的认证材料不可用',
          ApiHttpFailure(statusCode: 404) => '后台暂未找到已受理的录音',
          ApiHttpFailure(statusCode: 409) => '后台已有不同的录音提交记录',
          ApiHttpFailure(statusCode: 413) => '录音超过上传大小限制',
          ApiHttpFailure(statusCode: 422) => '录音格式或时长无法提交',
          ApiHttpFailure(statusCode: 429) => '后台待处理录音较多，请稍后重试',
          ApiFailure.signedOut || ApiFailure.sessionChanged => '登录状态已变化',
          _ => previous == null ? '提交状态暂不可用，请重新检查' : '暂时无法更新筛选进度',
        };
        await publish();
      }
    }
    if (!_closed && poll) {
      try {
        await _refreshContactDirectory();
        await publish();
      } on Object {
        // Keep the last displayed directory when a refresh fails.
      }
    }
  }

  Future<void> select(HabitClip clip, HabitAssociation association) =>
      _serialize(() => _select(clip, association));

  Future<void> _select(HabitClip clip, HabitAssociation association) async {
    if (_closed || !clip.canAssociate || clip.serverId == null) {
      throw ApiFailure.rejected;
    }
    final state = await local.readScreeningState();
    for (final MapEntry(key: id, value: value) in state.entries) {
      final entry = value as Map<String, dynamic>;
      if (entry['profileRemoved'] == true) {
        continue;
      }
      final recording = HabitRecording.fromMap(entry['recording'] as Map);
      final source = _source(entry, recording);
      final part = source?.parts
          .where((row) => row.id == clip.serverId)
          .firstOrNull;
      if (part == null) continue;
      if (part.version != clip.version) throw const ApiHttpFailure(409);
      try {
        final response = await api.select(
          part,
          action: association.contact != null
              ? 'LINK'
              : association.skipped
              ? 'SKIP'
              : 'RESTORE',
          phone: association.contact?.phone,
          name: association.contact?.name,
        );
        if (_closed) return;
        final json = source!.json;
        entry['source'] = {
          ...json,
          'parts': [
            for (final row
                in (json['parts'] as List).cast<Map<String, dynamic>>())
              if (row['id'] == part.id)
                {
                  ...row,
                  ...response,
                  'startMs': part.startMs,
                  'endMs': part.endMs,
                }
              else
                row,
          ],
        };
        await _writeEntry(id, entry);
      } on ApiHttpFailure catch (error) {
        if (error.statusCode == 409 && !_closed) {
          final latest = await api.find(
            sourceId: source!.id,
            digest: source.sha256,
            durationMs: recording.durationMs,
          );
          if (latest != null && !_closed) {
            entry['source'] = latest.json;
            await _writeEntry(id, entry);
          }
        }
        rethrow;
      }
      return;
    }
    throw ApiFailure.rejected;
  }

  Future<void> _writeEntry(String id, Map<String, dynamic> entry) async {
    if (_closed) return;
    final latest = await local.readScreeningState();
    final saved = latest[id] as Map<String, dynamic>?;
    final incomingSource = entry['source'] as Map<String, dynamic>?;
    final savedSource = saved?['source'] as Map<String, dynamic>?;
    if (incomingSource != null &&
        savedSource != null &&
        incomingSource['id'] == savedSource['id'] &&
        incomingSource['sha256'] == savedSource['sha256']) {
      final savedParts = {
        for (final row
            in (savedSource['parts'] as List).cast<Map<String, dynamic>>())
          row['id']: row,
      };
      entry = {
        ...entry,
        'source': {
          ...incomingSource,
          'parts': [
            for (final row
                in (incomingSource['parts'] as List)
                    .cast<Map<String, dynamic>>())
              _newestPart(row, savedParts[row['id']]),
          ],
        },
      };
    }
    latest[id] = entry;
    if (!_closed) await local.writeScreeningState(latest);
  }

  static Map<String, dynamic> _newestPart(
    Map<String, dynamic> incoming,
    Map<String, dynamic>? saved,
  ) {
    if (saved == null) return incoming;
    final savedVersion = saved['version'] as int;
    final incomingVersion = incoming['version'] as int;
    if (savedVersion > incomingVersion ||
        (savedVersion == incomingVersion &&
            incoming['status'] == 'processing' &&
            const {'ready', 'failed'}.contains(saved['status']))) {
      return saved;
    }
    final incomingLines = incoming['lines'];
    final savedLines = saved['lines'];
    if (saved['voice'] == 'OWNER' &&
        incoming['voice'] == 'OWNER' &&
        saved['startMs'] == incoming['startMs'] &&
        saved['endMs'] == incoming['endMs'] &&
        (incomingLines == null ||
            (incomingLines is List && incomingLines.isEmpty)) &&
        savedLines is List) {
      return {
        ...incoming,
        'lines': savedLines
            .whereType<Map>()
            .where((line) => (line['who'] ?? line['speaker']) == 'me')
            .toList(),
      };
    }
    return incoming;
  }

  static HabitRecordingSource? _source(
    Map<String, dynamic> entry,
    HabitRecording row,
  ) => entry['source'] is Map<String, dynamic>
      ? HabitRecordingSource.fromJson(entry['source'], row.durationMs)
      : null;

  static List<HabitCallWindow> _windows(Map<String, dynamic> entry) => [
    for (final row in (entry['windows'] as List? ?? const []))
      (startMs: (row as Map)['startMs'] as int, endMs: row['endMs'] as int),
  ];

  static Map<String, dynamic> _entry(
    HabitRecording row,
    String digest,
    List<HabitCallWindow> windows,
    HabitRecordingSource? source,
  ) => {
    'recording': {...row.toMap(), 'path': ''},
    'digest': digest,
    'windows': [
      for (final window in windows)
        {'startMs': window.startMs, 'endMs': window.endMs},
    ],
    if (source != null) 'source': source.json,
  };

  static String _referenceFailureMessage(HabitRecordingSource source) =>
      _safeError(source.json['error']) ?? '本次分析需要重新提交认证原声，请点击重新检查';

  static bool _canRestoreReference(HabitRecordingSource source) =>
      source.status == HabitSourceStatus.needsReference &&
      (source.json['error'] == null ||
          source.json['error'] == 'NEEDS_REFERENCE');

  static String? _safeError(Object? error) =>
      error is String &&
          error.length <= 80 &&
          RegExp(r'^[\u4e00-\u9fa5，。！、：；（）0-9 ]+$').hasMatch(error)
      ? error
      : null;

  static HabitContact? _contact(Object? name, Object? phone) => phone is String
      ? HabitContact.parse(
          name is String && name.isNotEmpty ? name : phone,
          phone,
        )
      : null;
}
