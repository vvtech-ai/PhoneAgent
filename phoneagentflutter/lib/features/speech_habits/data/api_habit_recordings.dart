import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/account_api.dart';
import '../../../core/network/account_session.dart';
import '../../voice_clone/domain/clone_candidate.dart';
import '../domain/habit_library.dart';
import '../domain/habit_recording.dart';

typedef HabitCallWindow = ({int startMs, int endMs});

enum HabitSourceStatus { processing, ready, failed, needsReference }

class HabitServerPart {
  HabitServerPart.fromJson(Map<String, dynamic> json, int durationMs)
    : id = _integer(json['id'], min: 1),
      startMs = _integer(json['startMs']),
      endMs = _integer(json['endMs'], min: 1),
      kind = _string(json['kind']),
      voice = _string(json['voice']),
      linkable = json['linkable'] == true,
      version = _integer(json['version']),
      status = _string(json['status']),
      phone = json['phone'] as String?,
      name = json['name'] as String?,
      ownerTranscript = _ownerTranscript(json['lines']) {
    if (startMs >= endMs || endMs > durationMs) {
      throw ApiFailure.invalidResponse;
    }
  }

  final int id, startMs, endMs, version;
  final String kind, voice, status;
  final bool linkable;
  final String? phone, name;
  final List<String> ownerTranscript;

  bool get canSelect => linkable && voice == 'OWNER';

  static List<String> _ownerTranscript(Object? lines) {
    if (lines is! List) return const [];
    return List.unmodifiable([
      for (final line in lines.whereType<Map>())
        if ((line['who'] ?? line['speaker']) == 'me')
          if (line['text'] case final String text when text.trim().isNotEmpty)
            text,
    ]);
  }
}

class HabitRecordingSource {
  HabitRecordingSource.fromJson(this.json, int localDuration)
    : id = _integer(json['id'], min: 1),
      recordedAtMs = _integer(json['recordedAtMs'], min: 1),
      sha256 = _string(json['sha256']),
      durationMs = _integer(json['durationMs'] ?? localDuration, min: 1),
      status = switch ((json['status'], json['recommendationsReady'])) {
        ('processing', false) => HabitSourceStatus.processing,
        ('ready', true) => HabitSourceStatus.ready,
        ('failed', false) => HabitSourceStatus.failed,
        ('needs_reference', false) => HabitSourceStatus.needsReference,
        _ => throw ApiFailure.invalidResponse,
      } {
    final rows = json['parts'];
    if (rows is! List) throw ApiFailure.invalidResponse;
    parts = List.unmodifiable([
      for (final part in rows)
        HabitServerPart.fromJson(AccountApi.object(part), durationMs),
    ]);
    if (parts.map((part) => part.id).toSet().length != parts.length) {
      throw ApiFailure.invalidResponse;
    }
  }

  final Map<String, dynamic> json;
  final int id, durationMs, recordedAtMs;
  final String sha256;
  final HabitSourceStatus status;
  late final List<HabitServerPart> parts;
}

class HabitCertificationReference {
  const HabitCertificationReference(this.id, this.expiresAtMs) : local = null;

  final String id;
  final int expiresAtMs;
  final CertifiedCloneRecording? local;
  const HabitCertificationReference.local(CertifiedCloneRecording recording)
    : id = '',
      expiresAtMs = 0,
      local = recording;

  bool get isValid =>
      local != null || expiresAtMs > DateTime.now().millisecondsSinceEpoch;
}

enum HabitCloneType { quick, professional }

typedef HabitPreviewEligibility = ({
  String model,
  String? version,
  HabitCloneType? type,
});

const habitPreviewCloneRequired = 'HABIT_PREVIEW_CLONE_REQUIRED';
const habitPreviewAssetChanged = 'HABIT_PREVIEW_ASSET_CHANGED';

class ApiHabitRecordings {
  const ApiHabitRecordings(this.api);

  final AccountApi api;
  static const _habits = 'api/app/habits';
  static const _sources = '$_habits/recording-sources';
  static const _statuses = {400, 403, 404, 409, 413, 422, 429, 503};

  Future<HabitRecordingSource?> find({
    int? sourceId,
    required String digest,
    required int durationMs,
  }) async {
    try {
      final response = await api.request(
        sourceId == null ? _sources : '$_sources/$sourceId',
        query: sourceId == null
            ? {'recordingSha256': digest, 'allowMissing': true}
            : null,
        unwrapEnvelope: false,
        exposedStatuses: sourceId == null ? {..._statuses, 204} : _statuses,
      );
      return _source(response, digest, durationMs, expectedId: sourceId);
    } on ApiHttpFailure catch (error) {
      if (error.statusCode != 404 &&
          !(sourceId == null && error.statusCode == 204)) {
        rethrow;
      }
      return null;
    }
  }

  Future<HabitCertificationReference?> checkReference() async => _reference(
    await api.request(
      '$_sources/reference',
      unwrapEnvelope: false,
      exposedStatuses: _statuses,
    ),
  );

  static HabitCertificationReference? _reference(Object? response) {
    final data = AccountApi.object(response);
    if (data['available'] == false &&
        data['referenceId'] == null &&
        data['expiresAtMs'] == null) {
      return null;
    }
    if (data['available'] != true) throw ApiFailure.invalidResponse;
    return HabitCertificationReference(
      _string(data['referenceId']),
      _integer(data['expiresAtMs'], min: 1),
    );
  }

  Future<HabitRecordingSource> upload({
    required String path,
    required String digest,
    required int recordedAtMs,
    required int durationMs,
    required List<HabitCallWindow> windows,
    required HabitCertificationReference reference,
    int? sourceId,
  }) async {
    if (api.signing == null) throw ApiFailure.unavailable;
    final file = await MultipartFile.fromFile(
      path,
      filename: 'watch.m4a',
      contentType: DioMediaType('audio', 'mp4'),
    );
    if (durationMs < 1 ||
        durationMs > 3600000 ||
        file.length <= 0 ||
        file.length > 128 * 1024 * 1024) {
      throw const ApiHttpFailure(413);
    }
    final metadata = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'processingMode': 'FULL_AUDIO',
          'recordingSha256': digest,
          'recordedAtMs': recordedAtMs,
          'durationMs': durationMs,
          if (reference.local == null) 'referenceId': reference.id,
          if (reference.local != null) ...{
            'receipt': reference.local!.receipt,
            'personFingerprint': reference.local!.personFingerprint,
            'scriptVersion': reference.local!.scriptVersion,
          },
          'callWindows': [
            for (final window in windows)
              {'startMs': window.startMs, 'endMs': window.endMs},
          ],
        }),
      ),
    );
    final form = FormData.fromMap({
      'file': file,
      if (reference.local != null)
        'reference': MultipartFile.fromBytes(
          reference.local!.audio,
          filename: 'reference.wav',
          contentType: DioMediaType('audio', 'wav'),
        ),
      'metadata': MultipartFile.fromBytes(
        metadata,
        filename: 'metadata.json',
        contentType: DioMediaType('application', 'json'),
      ),
    });
    final result = _source(
      await api.request(
        sourceId == null ? _sources : '$_sources/$sourceId/reference',
        method: 'POST',
        body: form,
        unwrapEnvelope: false,
        exposedStatuses: _statuses,
      ),
      digest,
      durationMs,
    );
    if (result.recordedAtMs != recordedAtMs) throw ApiFailure.invalidResponse;
    return result;
  }

  Future<Map<String, dynamic>> select(
    HabitServerPart part, {
    required String action,
    String? phone,
    String? name,
  }) async {
    if (!part.canSelect) throw ApiFailure.rejected;
    final result = AccountApi.object(
      await api.request(
        '$_habits/watch-segments/${part.id}/selection',
        method: 'PUT',
        body: {
          'action': action,
          'version': part.version,
          if (action == 'LINK') 'phone': phone,
          if (action == 'LINK') 'name': name,
        },
        unwrapEnvelope: false,
        exposedStatuses: _statuses,
      ),
    );
    if (result['id'] != part.id || _integer(result['version']) < part.version) {
      throw ApiFailure.invalidResponse;
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> contacts() async {
    final result = await api.request(_habits, unwrapEnvelope: false);
    final rows = result is Map ? result['contacts'] : result;
    if (rows is! List) throw ApiFailure.invalidResponse;
    return rows.map(AccountApi.object).toList(growable: false);
  }

  Future<Map<String, dynamic>> profile(String phone) async {
    return AccountApi.object(
      await api.request(
        _profilePath(phone),
        unwrapEnvelope: false,
        exposedStatuses: _statuses,
      ),
    );
  }

  static String _profilePath(String phone) {
    if (!RegExp(r'^\d{7,12}$').hasMatch(phone)) {
      throw ApiFailure.invalidResponse;
    }
    return '$_habits/$phone';
  }

  static List<Map<String, String>> _tags(List<HabitToneTag> tones) => [
    for (final tag in tones) {'text': tag.name, 'when': tag.description},
  ];

  Future<Map<String, dynamic>> updateProfile(
    String previous,
    HabitContact contact,
    Map<String, String> traits,
    List<HabitToneTag>? tones,
  ) async => AccountApi.object(
    await api.request(
      previous == contact.phone ? _habits : _profilePath(previous),
      method: 'PUT',
      unwrapEnvelope: false,
      exposedStatuses: _statuses,
      body: {
        'phone': contact.phone,
        'name': contact.name,
        if (traits.isNotEmpty)
          'traits': [
            for (final entry in traits.entries)
              {'key': entry.key, 'text': entry.value},
          ],
        if (tones != null) 'tags': _tags(tones),
      },
    ),
  );

  Future<void> deleteProfile(String phone) async {
    await api.request(
      _profilePath(phone),
      method: 'DELETE',
      unwrapEnvelope: false,
      exposedStatuses: _statuses,
    );
  }

  Future<HabitPreviewEligibility> previewEligibility() async {
    final data = AccountApi.object(
      await api.request(
        '$_habits/preview-eligibility',
        unwrapEnvelope: false,
        exposedStatuses: _statuses,
      ),
    );
    final model = data['modelId'];
    if (model is! String || model.isEmpty) throw ApiFailure.invalidResponse;
    if (data['status'] == 'CLONE_REQUIRED') {
      return (model: model, version: null, type: null);
    }
    final version = data['assetVersion'];
    final type = switch (data['cloneType']) {
      'QUICK' => HabitCloneType.quick,
      'PROFESSIONAL' => HabitCloneType.professional,
      _ => null,
    };
    if (data['status'] != 'READY' ||
        version is! String ||
        version.isEmpty ||
        type == null) {
      throw ApiFailure.invalidResponse;
    }
    return (model: model, version: version, type: type);
  }

  Future<Map<String, dynamic>> preview(
    String phone,
    List<HabitToneTag>? draft, {
    required String assetVersion,
  }) async {
    final data = AccountApi.object(
      await api.request(
        '${_profilePath(phone)}/preview',
        method: 'POST',
        unwrapEnvelope: false,
        body: {
          'assetVersion': assetVersion,
          if (draft != null) 'tags': _tags(draft),
        },
        exposedStatuses: _statuses,
        exposedCodes: const {
          habitPreviewCloneRequired,
          habitPreviewAssetChanged,
        },
      ),
    );
    if (data['assetVersion'] != assetVersion) {
      throw const ApiCodeFailure(habitPreviewAssetChanged);
    }
    return data;
  }

  Future<Map<String, dynamic>> recording(int id) async => _recording(
    await api.request(
      '$_habits/recordings/$id',
      unwrapEnvelope: false,
      exposedStatuses: _statuses,
    ),
    id,
  );

  Future<Map<String, dynamic>> setSpeaker(int id, String speaker) async =>
      _recording(
        await api.request(
          '$_habits/recordings/$id/speaker',
          method: 'PUT',
          body: {'me': speaker},
          unwrapEnvelope: false,
          exposedStatuses: _statuses,
        ),
        id,
      );

  static Map<String, dynamic> _recording(Object? response, int id) {
    final row = AccountApi.object(response);
    if (row['id'] != id) throw ApiFailure.invalidResponse;
    return row;
  }

  Future<Uint8List> clip(int id, double start, double end) => api.download(
    '$_habits/recordings/$id/clip',
    maxBytes: 8 * 1024 * 1024,
    mediaTypes: const {'audio/wav', 'audio/x-wav'},
    query: {'start_s': '$start', 'end_s': '$end'},
  );

  HabitRecordingSource _source(
    Object? response,
    String digest,
    int durationMs, {
    int? expectedId,
  }) {
    final result = HabitRecordingSource.fromJson(
      AccountApi.object(response),
      durationMs,
    );
    if (result.sha256 != digest ||
        (expectedId != null && result.id != expectedId)) {
      throw ApiFailure.invalidResponse;
    }
    return result;
  }
}

int _integer(Object? value, {int min = 0}) {
  if (value is! int || value < min) throw ApiFailure.invalidResponse;
  return value;
}

String _string(Object? value) {
  if (value is! String || value.isEmpty) throw ApiFailure.invalidResponse;
  return value;
}
