import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:crypto/crypto.dart';

import '../../../core/network/account_api.dart';
import '../../../core/network/account_session.dart';
import '../domain/clone_candidate.dart';
import 'certified_recording_codec.dart';

/// Called only by the explicit clone-completion save operation.
class ApiPersonalCertifiedRecording {
  ApiPersonalCertifiedRecording(this.api, {this.isCurrent});
  final AccountApi api;
  final bool Function()? isCurrent;
  static const path =
      'api/account/settings/voice-clone/personal-certified-recording';
  static const versionConflictCode = 'AC0005';

  Future<CertifiedCloneRecording> download(String id) async {
    if (isCurrent?.call() == false) throw ApiFailure.sessionChanged;
    final data = AccountApi.object(
      await api.request(
        '$path/${Uri.encodeComponent(id)}/download',
        exposedStatuses: const {403, 404, 409, 503},
        exposedCodes: const {versionConflictCode},
      ),
    );
    if (isCurrent?.call() == false) throw ApiFailure.sessionChanged;
    String text(String key) {
      final value = data[key];
      if (value is! String || value.isEmpty) throw ApiFailure.invalidResponse;
      return value;
    }

    final encoded = text('audio');
    if (encoded.length > (CertifiedRecordingCodec.maxAudioBytes + 2) ~/ 3 * 4) {
      throw ApiFailure.invalidResponse;
    }
    try {
      final audio = base64Decode(encoded);
      if (sha256.convert(audio).toString() !=
          text('audioSha256').toLowerCase()) {
        throw ApiFailure.invalidResponse;
      }
      return CertifiedCloneRecording(
        audio: audio,
        audioSha256: text('audioSha256'),
        personFingerprint: text('personFingerprint'),
        scriptVersion: text('scriptVersion'),
        receipt: text('receipt'),
      );
    } on FormatException {
      throw ApiFailure.invalidResponse;
    }
  }

  Future<void> Function(CertifiedCloneRecording) prepareSave() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final operation =
        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
    int? expectedVersion;
    return (recording) async {
      if (isCurrent?.call() == false) throw ApiFailure.sessionChanged;
      if (expectedVersion == null) {
        final status = AccountApi.object(await api.request(path));
        final version = status['version'];
        if (version is! int || version < 0) throw ApiFailure.invalidResponse;
        expectedVersion = version;
      }
      if (isCurrent?.call() == false) throw ApiFailure.sessionChanged;
      final result = AccountApi.object(
        await api.request(
          path,
          method: 'PUT',
          body: FormData.fromMap({
            'audio': MultipartFile.fromBytes(
              recording.audio,
              filename: 'certified.wav',
              contentType: DioMediaType('audio', 'wav'),
            ),
            'metadata': MultipartFile.fromBytes(
              utf8.encode(
                jsonEncode({
                  'consent': true,
                  'operationId': operation,
                  'expectedVersion': expectedVersion,
                  'receipt': recording.receipt,
                  'personFingerprint': recording.personFingerprint,
                  'scriptVersion': recording.scriptVersion,
                }),
              ),
              filename: 'metadata.json',
              contentType: DioMediaType('application', 'json'),
            ),
          }),
        ),
      );
      if (result['available'] != true || result['version'] is! int) {
        throw ApiFailure.invalidResponse;
      }
    };
  }
}
