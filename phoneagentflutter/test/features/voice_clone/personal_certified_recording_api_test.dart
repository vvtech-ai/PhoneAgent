import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/voice_clone/data/api_personal_certified_recording.dart';
import 'package:phone_agent/features/voice_clone/data/certified_recording_repository.dart';
import 'package:phone_agent/features/voice_clone/data/preview_clone_flow.dart';
import 'package:phone_agent/features/voice_clone/domain/certified_recording_store.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_candidate.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/clone_flow_services.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/clone_flow_page.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/native_clone_controls.dart';
import '../../support/synthetic_account_api.dart';
import 'certified_recording_repository_test.dart' show MemoryRecordingBlobs;
import 'clone_candidate_api_test.dart' show recordingFixture;
import 'clone_flow_controller_test.dart' as flow_fixture;
import 'clone_flow_page_test.dart' show tap, toggleSave, saveOption;

class _RecordingDownload implements CertifiedRecordingDownload {
  @override
  Future<Uint8List> download(CloneRecordingGrant grant) async =>
      recordingFixture().audio;
}

class _CandidateWithRecording extends PreviewFlowCandidates {
  _CandidateWithRecording(super.flow, {required this.published});

  final bool published;

  @override
  Future<CloneGeneratedCandidate> fromVerification(
    String modelId,
    String attemptId,
    String requestId,
  ) async {
    final recording = recordingFixture();
    return CloneGeneratedCandidate(
      PreviewCloneFlow.candidate(
        modelId: modelId,
        status: published
            ? CloneCandidateStatus.confirmed
            : CloneCandidateStatus.ready,
      ),
      recording: CloneRecordingGrant(
        attemptId: attemptId,
        grant: 'synthetic-grant',
        receipt: recording.receipt,
        audioSha256: recording.audioSha256,
        personFingerprint: recording.personFingerprint,
        scriptVersion: recording.scriptVersion,
        expiresAt: DateTime.utc(2099),
      ),
    );
  }
}

class _PersonalApi extends SyntheticAccountApi {
  final bodies = <String>[];
  bool failSave = false;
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
        'code': 0,
        'data': {
          'available': request.method == 'PUT',
          'id': 'saved',
          'version': request.method == 'PUT' ? 1 : 0,
        },
      }),
      request.method == 'PUT' && failSave ? 503 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  for (final published in [false, true]) {
    final action = published ? '完成' : '设为默认声音';
    for (final checked in [true, false]) {
      testWidgets('$action submits recording only when checked: $checked', (
        tester,
      ) async {
        final http = _PersonalApi();
        addTearDown(http.api.close);
        final blobs = MemoryRecordingBlobs();
        final ports = PreviewCloneFlow();
        final repository = CertifiedRecordingRepository(
          binding: 'test/synthetic-account',
          blobs: blobs,
          downloads: _RecordingDownload(),
          isCurrent: () => ports.current,
          prepareServerSave: ApiPersonalCertifiedRecording(http.api).prepareSave,
        );
        addTearDown(repository.close);
        final controller = flow_fixture.flow(
          ports,
          candidates: _CandidateWithRecording(ports, published: published),
          recordings: CloneFlowRecordings(
            read: () async => (await repository.read()).recording,
            clear: repository.clear,
            save: repository.save,
            prepareSave: repository.prepareSave,
          ),
        );
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => CloneFlowPage(controller: controller),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tap(tester, 'Open');
        await flow_fixture.submit(controller);
        await tester.pumpAndSettle();
        expect(tester.widget<CloneCheckRow>(saveOption).checked, isTrue);
        if (!checked) await toggleSave(tester);
        expect(tester.widget<CloneCheckRow>(saveOption).checked, checked);
        expect(http.requests, isEmpty);

        await tap(tester, action);
        if (!checked && published) await tap(tester, '确定');

        expect(ports.confirms, published ? 0 : 1);
        expect(blobs.writes, checked ? 1 : 0);
        expect(
          http.requests.map((request) => request.method),
          checked ? ['GET', 'PUT'] : isEmpty,
        );
        if (checked) {
          expect(
            http.requests.last.uri.path,
            endsWith('/personal-certified-recording'),
          );
          expect(http.bodies.single, contains('filename="certified.wav"'));
          expect(http.bodies.single, contains('"consent":true'));
        }
      });
    }
  }

  test('personal download carries validated original and makes no save request', () async {
    final http = SyntheticAccountApi();
    addTearDown(http.api.close);
    final audio = Uint8List.fromList([82,73,70,70]);
    http.data = {
      'audio': base64Encode(audio),
      'audioSha256': sha256.convert(audio).toString(),
      'personFingerprint': 'synthetic',
      'scriptVersion': 'v1',
      'receipt': 'restored-receipt',
    };
    final result = await ApiPersonalCertifiedRecording(http.api).download('saved-id');
    expect(result.audio, audio);
    expect(result.receipt, 'restored-receipt');
    expect(http.requests.single.method, 'GET');
    expect(http.requests.single.uri.path, endsWith('/personal-certified-recording/saved-id/download'));
    (http.data as Map)['audioSha256'] = '0' * 64;
    await expectLater(ApiPersonalCertifiedRecording(http.api).download('saved-id'), throwsA(anything));
  });

  CertifiedCloneRecording recording() => CertifiedCloneRecording(
    audio: Uint8List.fromList([82, 73, 70, 70]),
    audioSha256: 'a' * 64,
    personFingerprint: 'synthetic',
    scriptVersion: 'v1',
    receipt: 'synthetic-receipt',
  );

  test(
    'preparation sends nothing; explicit commit uses consent and account version',
    () async {
      final http = _PersonalApi();
      addTearDown(http.api.close);
      final save = ApiPersonalCertifiedRecording(http.api).prepareSave();
      expect(http.requests, isEmpty);
      await save(recording());
      expect(http.requests.map((r) => r.method), ['GET', 'PUT']);
      expect(http.bodies.single, contains('"consent":true'));
      expect(http.bodies.single, contains('"expectedVersion":0'));
      expect(http.bodies.single, contains('synthetic-receipt'));
    },
  );

  test('response failure retry keeps operation and expected version', () async {
    final http = _PersonalApi()..failSave = true;
    addTearDown(http.api.close);
    final save = ApiPersonalCertifiedRecording(http.api).prepareSave();
    await expectLater(save(recording()), throwsA(anything));
    http.failSave = false;
    await save(recording());
    expect(http.requests.where((r) => r.method == 'GET'), hasLength(1));
    final identity = RegExp(r'"operationId":"([^"]+)"');
    expect(
      identity.firstMatch(http.bodies[0])!.group(1),
      identity.firstMatch(http.bodies[1])!.group(1),
    );
    expect(
      http.bodies.every((body) => body.contains('"expectedVersion":0')),
      isTrue,
    );
  });
}
