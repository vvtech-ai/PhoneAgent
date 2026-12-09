import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/config/app_config.dart';
import 'package:phone_agent/core/network/account_api.dart';
import 'package:phone_agent/core/network/account_session.dart';
import 'package:phone_agent/core/network/service_routes.dart';
import 'package:phone_agent/core/network/signing/c1_credentials.dart';
import 'package:phone_agent/core/network/signing/c1_transport.dart';
import 'package:phone_agent/features/speech_habits/data/api_habit_recordings.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_candidate.dart';

class _Signing implements C1CredentialSource {
  @override
  Future<C1Credentials> read(ApiService service) async => const C1Credentials(
    apiKey: 'fixture',
    secret: 'fixture',
    deviceId: '33333333-3333-4333-8333-333333333333',
    clientContext: 'e30',
  );
}

class _UploadApi implements AccountSession, HttpClientAdapter {
  _UploadApi() {
    api = AccountApi(
      AppConfig.parse(environment: 'dev', apiBaseUrl: 'https://example.test/'),
      this,
      client: Dio()..httpClientAdapter = this,
      signing: C1Transport(_Signing()),
    );
  }
  late final AccountApi api;
  final requests = <RequestOptions>[];
  @override
  AccountCredentials get credentials =>
      const AccountCredentials('a', 'synthetic', 1);
  @override
  Future<bool> replaceToken(AccountCredentials expected, String token) async =>
      false;
  @override
  Future<void> rejectSession(AccountCredentials expected) async {}
  @override
  void close({bool force = false}) {}
  final bodies = <String>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions request,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    requests.add(request);
    if (stream != null) {
      final bytes = await stream.fold<List<int>>(
        [],
        (all, part) => all..addAll(part),
      );
      bodies.add(utf8.decode(bytes, allowMalformed: true));
    }
    return ResponseBody.fromString(
      jsonEncode({
        'id': 1,
        'sha256': 'a' * 64,
        'recordedAtMs': 1000,
        'durationMs': 10000,
        'status': 'processing',
        'recommendationsReady': false,
        'parts': [],
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  test('each new local-reference upload includes both recordings without account registration', () async {
    final folder = await Directory.systemTemp.createTemp(
      'task-reference-test-',
    );
    addTearDown(() => folder.delete(recursive: true));
    final file = await File('${folder.path}/watch.m4a').writeAsBytes([1, 2, 3]);
    final http = _UploadApi();
    addTearDown(http.api.close);
    final reference = HabitCertificationReference.local(
      CertifiedCloneRecording(
        audio: Uint8List.fromList([82, 73, 70, 70]),
        audioSha256: 'b' * 64,
        personFingerprint: 'fixture',
        scriptVersion: 'v1',
        receipt: 'fixture-receipt',
      ),
    );
    for (var i = 0; i < 2; i++) {
      await ApiHabitRecordings(http.api).upload(
        path: file.path,
        digest: 'a' * 64,
        recordedAtMs: 1000,
        durationMs: 10000,
        windows: [],
        reference: reference,
      );
    }
    expect(http.requests, hasLength(2));
    for (final body in http.bodies) {
      expect(body, contains('name="file"'));
      expect(body, contains('name="reference"'));
      expect(body, contains('fixture-receipt'));
      expect(body, isNot(contains('"referenceId"')));
    }
    expect(
      http.requests.every((r) => r.path.endsWith('/recording-sources')),
      isTrue,
    );
  });
  test('saved reference uploads no local original and resupply preserves source identity', () async {
    final folder = await Directory.systemTemp.createTemp(
      'saved-reference-test-',
    );
    addTearDown(() => folder.delete(recursive: true));
    final file = await File('${folder.path}/watch.m4a').writeAsBytes([1]);
    final http = _UploadApi();
    addTearDown(http.api.close);
    await ApiHabitRecordings(http.api).upload(
      path: file.path,
      digest: 'a' * 64,
      recordedAtMs: 1000,
      durationMs: 10000,
      windows: [],
      reference: HabitCertificationReference(
        'version-id',
        DateTime.utc(2030).millisecondsSinceEpoch,
      ),
      sourceId: 1,
    );
    expect(
      http.requests.single.path,
      endsWith('/recording-sources/1/reference'),
    );
    expect(http.bodies.single, contains('"referenceId":"version-id"'));
    expect(http.bodies.single, isNot(contains('name="reference"')));
  });
}
