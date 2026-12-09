import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/certified_recording_providers.dart';
import 'package:phone_agent/app/chat_clone_providers.dart';
import 'package:phone_agent/app/commerce_providers.dart';
import 'package:phone_agent/app/clone_flow_providers.dart';
import 'package:phone_agent/features/voice_clone/data/preview_clone_flow.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/clone_flow_controller.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/clone_flow_services.dart';
import 'package:phone_agent/core/network/account_session.dart';
import 'package:phone_agent/features/call_models/domain/call_models.dart';
import 'package:phone_agent/features/voice_clone/data/api_professional_clone.dart';
import 'package:phone_agent/features/voice_clone/data/certified_recording_repository.dart';
import 'package:phone_agent/features/voice_clone/data/chat_clone_media.dart';
import 'package:phone_agent/features/voice_clone/data/local_chat_clone_recordings.dart';
import 'package:phone_agent/features/voice_clone/domain/certified_recording_store.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_ports.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_candidate.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/chat_clone_controller.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/professional_clone_route.dart';

import '../../support/synthetic_account_api.dart';
import '../commerce/fake_commerce_repository.dart';

const _model = CallModel(
  id: 'call',
  name: '测试模型',
  description: '',
  available: true,
  active: true,
  supportsProfessionalVoiceClone: true,
);
const _training = ProfessionalCloneTraining(
  'training',
  ProfessionalCloneStatus.failed,
  'bank',
  'version',
  certifiedAttemptId: 'certificate',
  referenceDigest:
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
);
final _bank = ChatCloneQuestionBank(
  id: _training.bankId,
  version: _training.version,
  questions: List.generate(
    8,
    (i) => ChatCloneQuestion(id: 'q-$i', text: '问题 $i'),
  ),
);

Map<String, Object> _status(
  String status, {
  String? error,
  String? batch,
  String attempt = 'certificate',
  String? binding,
}) => {
  'trainingId': _training.id,
  'modelId': _model.id,
  'status': status,
  'questionBankId': _bank.id,
  'version': _bank.version,
  'certifiedAttemptId': attempt,
  'referenceDigest': (attempt == 'certificate' ? 'a' : 'b') * 64,
  if (binding != null) 'certificationBindingId': binding,
  if (error != null) 'errorCode': error,
  if (batch != null) 'activeBatchNo': batch,
};

ChatCloneDraft _draft(int count) => ChatCloneDraft(_bank, [
  for (final q in _bank.questions.take(count))
    ChatCloneClip(
      questionId: q.id,
      path: q.id,
      durationMs: 5100,
      comparisonProof: 'proof',
      comparisonAttemptId: 'certificate',
    ),
]);

class _DraftStore extends LocalChatCloneRecordings {
  _DraftStore(this.draft)
    : super(root: Directory('/unused'), accountId: 'account');
  ChatCloneDraft? draft;
  @override
  Future<ChatCloneDraft?> restoreDraft() async => draft;
  @override
  Future<void> discardSession() async => draft = null;
}

class _Media extends Fake implements ChatCloneMedia {
  @override
  Stream<Duration> get positions => const Stream.empty();
  @override
  Future<void> stopPlayback() async {}
}

class _Certification extends CertifiedRecordingRepository {
  _Certification(this.available, this.attempt)
    : super(
        binding: 'fixture',
        blobs: _UnusedStore(),
        downloads: _UnusedStore(),
        isCurrent: () => true,
      );
  final bool available;
  final String attempt;

  @override
  Future<CertifiedRecordingRead> read({String? personFingerprint}) async {
    if (!available) return const CertifiedRecordingRead.absent();
    return CertifiedRecordingRead.ready(
      CertifiedCloneRecording(
        audio: Uint8List.fromList([0, 1]),
        audioSha256: (attempt == 'certificate' ? 'a' : 'b') * 64,
        personFingerprint: 'person',
        scriptVersion: 'script',
        receipt: base64Url.encode(utf8.encode('v1|a|$attempt|b|c|d|e')),
      ),
    );
  }
}

class _UnusedStore extends Fake
    implements CertifiedRecordingBlobStore, CertifiedRecordingDownload {}

Future<void> _enter(
  WidgetTester tester,
  SyntheticAccountApi wire,
  _DraftStore store, {
  required bool fromMethod,
  bool hasCertification = false,
  String recordingAttempt = 'certificate',
  bool fromQuickResult = false,
  StateProvider<int?>? accountEpoch,
  bool settle = true,
  Future<ProfessionalCloneTraining> Function(ChatCloneSubmission)? generate,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (accountEpoch == null)
          loginEpochProvider.overrideWithValue(1)
        else
          loginEpochProvider.overrideWith((ref) => ref.watch(accountEpoch)),
        accountApiProvider.overrideWithValue(wire.api),
        commerceRepositoryProvider.overrideWithValue(FakeCommerceRepository()),
        certifiedRecordingRepositoryProvider.overrideWithValue(
          _Certification(hasCertification, recordingAttempt),
        ),
        cloneFlowProvider.overrideWith((ref, launch) {
          final ports = PreviewCloneFlow();
          return CloneFlowController(
            launch,
            CloneFlowServices(
              verification: ports.verification,
              candidates: ports.candidates,
              completion: ports,
              capture: () => ports.capture,
              player: ports,
              points: () async => ports.points,
              verifiedName: () async => ports.verifiedName,
              isCurrent: () => ports.current,
              recordings: CloneFlowRecordings(
                read: ports.readRecording,
                save: ports.save,
                clear: ports.clear,
              ),
            ),
          );
        }),
        professionalCloneRecordingsProvider.overrideWith((_, id) {
          expect(id, _training.id);
          return store;
        }),
        chatCloneRuntimeProvider.overrideWith((ref, target) async {
          ProfessionalCloneTraining? result;
          final controller = ChatCloneController(
            modelId: target.modelId,
            isCurrent: () => true,
            professional: true,
            comparisonBindingId: target.training.comparisonBindingId,
            ports: ChatClonePorts(
              clearPrevious: () async => store.draft = null,
              loadQuestions: (_) async => _bank,
              playQuestion: (_) async {},
              stopPlayback: () async {},
              requestMicrophone: () async => true,
              startRecording: (_) async {},
              finishRecording: () async => throw UnimplementedError(),
              cancelRecording: () async {},
              saveClip: (_) async {},
              generate: (submission) async {
                result = await generate!(submission);
                return ChatCloneGenerationResult.succeeded;
              },
              discardSession: () async {},
              restoreDraft: () =>
                  restoreProfessionalCloneDraft(store, target.training),
            ),
          );
          ref.onDispose(controller.dispose);
          await controller.restore();
          return ChatCloneRuntime(controller, _Media(), () => result);
        }),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => ProfessionalCloneRoute(
                    model: _model,
                    fromMethod: fromMethod,
                    fromQuickResult: fromQuickResult,
                  ),
                ),
              ),
              child: const Text('打开训练'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开训练'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'returning to an earlier recording does not restore its old draft',
    () async {
      const rebound = ProfessionalCloneTraining(
        'training',
        ProfessionalCloneStatus.recording,
        'bank',
        'version',
        certifiedAttemptId: 'certificate',
        certificationBindingId: 'new-binding',
      );
      expect(
        await restoreProfessionalCloneDraft(_DraftStore(_draft(8)), rebound),
        isNull,
      );
      expect(
        rebound.submissionOperationId('prior-operation'),
        isNot('prior-operation'),
      );
    },
  );

  testWidgets(
    'saved local recording reuses a paid task without asking for its certificate',
    (tester) async {
      final wire = SyntheticAccountApi();
      wire.beforeResponse = (request) async {
        expect(request.uri.path.split('/').last, 'current');
        wire.data = _status('RECORDING');
      };
      await _enter(
        tester,
        wire,
        _DraftStore(null),
        fromMethod: false,
        fromQuickResult: true,
        hasCertification: true,
      );
      expect(find.text('问题 0'), findsOneWidget);
      expect(wire.requests, hasLength(1));
    },
  );

  for (final outcome in ['ok', 'lost reply', 'unknown', 'account switch']) {
    testWidgets('changed saved recording resets paid draft safely: $outcome', (
      tester,
    ) async {
      final wire = SyntheticAccountApi();
      final accountEpoch = StateProvider<int?>((_) => 1);
      final reply = Completer<void>();
      final store = _DraftStore(_draft(8));
      var binds = 0;
      final rebound = _status(
        'RECORDING',
        attempt: 'new-certificate',
        binding: 'new-binding',
      );
      wire.beforeResponse = (request) async {
        switch (request.uri.path.split('/').last) {
          case 'current':
            wire.data = _status('RECORDING');
          case 'reference':
            binds++;
            expect(request.data, {
              'referenceDigest': 'b' * 64,
              'expectedBindingId': 'certificate',
            });
            if (outcome == 'account switch') await reply.future;
            if (binds == 1 &&
                (outcome == 'unknown' || outcome == 'lost reply')) {
              throw DioException(
                requestOptions: request,
                type: DioExceptionType.receiveTimeout,
              );
            }
            wire.data = rebound;
          case 'training':
            wire.data = outcome == 'lost reply'
                ? rebound
                : _status('RECORDING');
          default:
            fail('Unexpected request: ${request.uri.path}');
        }
      };
      await _enter(
        tester,
        wire,
        store,
        fromMethod: true,
        hasCertification: true,
        recordingAttempt: 'new-certificate',
        accountEpoch: accountEpoch,
        settle: outcome != 'account switch',
      );
      if (outcome == 'account switch') {
        await tester.pump(const Duration(milliseconds: 500));
        expect(binds, 1);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(ProfessionalCloneRoute)),
        );
        wire.credentials = const AccountCredentials('other', 'synthetic', 2);
        container.read(accountEpoch.notifier).state = 2;
        reply.complete();
        await tester.pumpAndSettle();
        expect(store.draft?.clips, hasLength(8));
        expect(find.text('账号已变化，请返回后重新进入'), findsOneWidget);
        return;
      }
      if (outcome == 'unknown') {
        expect(store.draft?.clips, hasLength(8));
        expect(find.text('开始训练'), findsNothing);
        await tester.tap(find.text('开始录音'));
        await tester.pumpAndSettle();
        expect(binds, 2);
      }
      expect(find.text('问题 0'), findsOneWidget);
      expect(find.text('开始训练'), findsNothing);
      expect(store.draft, isNull);
      expect(
        wire.requests.where((r) => r.uri.path.endsWith('/purchase')),
        isEmpty,
      );
    });
  }

  for (final legacy in [true, false]) {
    testWidgets('restores review on provider failure $legacy', (tester) async {
      final wire = SyntheticAccountApi();
      wire.beforeResponse = (request) async {
        wire.data = request.uri.path.endsWith('/current') && !legacy
            ? _status('TRAINING')
            : legacy
            ? _status('TRAINING', error: 'PROVIDER_RESULT_UNKNOWN')
            : _status('FAILED');
      };
      await _enter(
        tester,
        wire,
        _DraftStore(_draft(8)),
        fromMethod: legacy,
        hasCertification: true,
      );
      if (!legacy) {
        expect(find.text('正在训练你的声音'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      }
      expect(
        find.byKey(const ValueKey('professional-clone-review')),
        findsOneWidget,
      );
      expect(find.text('开始训练'), findsOneWidget);
      expect(find.text('正在训练你的声音'), findsNothing);
      expect(
        wire.requests
            .where((request) => request.method == 'POST')
            .map((request) => request.uri.path),
        ['/api/account/settings/voice-clone/professional/v2/trainings/current'],
      );
    });
  }

  for (final count in [8, 7]) {
    testWidgets('submit failure restores only complete review ($count files)', (
      tester,
    ) async {
      final wire = SyntheticAccountApi();
      var submitted = 0;
      final store = _DraftStore(_draft(8));
      wire.beforeResponse = (request) async {
        final training = _status(submitted == 0 ? 'RECORDING' : 'FAILED');
        wire.data = training;
      };
      await _enter(
        tester,
        wire,
        store,
        fromMethod: true,
        hasCertification: true,
        generate: (_) async {
          submitted++;
          store.draft = _draft(count);
          return _training;
        },
      );
      await tester.tap(find.text('开始训练'));
      await tester.pumpAndSettle();

      expect(submitted, 1);
      expect(wire.requests.map((request) => request.uri.path.split('/').last), [
        'current',
      ]);
      expect(find.text('正在训练你的声音'), findsNothing);
      expect(find.text('开始训练'), count == 8 ? findsOneWidget : findsNothing);
      if (count == 7) expect(find.text('问题 0'), findsOneWidget);
    });
  }

  testWidgets(
    'missing local audio on an already paid task starts free enrollment for a new order',
    (tester) async {
      final wire = SyntheticAccountApi();
      wire.beforeResponse = (request) async {
        final endpoint = request.uri.path.split('/').last;
        if (endpoint == 'current') {
          wire.data = _status('FAILED');
        } else {
          expect(endpoint, 'enrollment');
          expect(request.data, {
            'modelId': _model.id,
            'replacesTrainingId': _training.id,
          });
          wire.data = _status('CERTIFICATION_REQUIRED');
        }
      };
      await _enter(tester, wire, _DraftStore(null), fromMethod: true);
      expect(find.byKey(const Key('clone-consent')), findsOneWidget);
      expect(wire.requests.map((r) => r.uri.path.split('/').last), [
        'current',
        'enrollment',
      ]);
    },
  );

  test('network replay keeps the ID across reload and a confirmed retry rotates it', () async {
    final directory = await Directory.systemTemp.createTemp('training-retry-');
    addTearDown(() => directory.delete(recursive: true));
    LocalChatCloneRecordings store() =>
        LocalChatCloneRecordings(root: directory, accountId: 'account');
    final original = store();
    await original.clearPrevious();
    await original.saveBank(_bank);
    for (final q in _bank.questions) {
      final clip = await original.stage(q.id, Uint8List(5100 * 32));
      await original.saveClip(clip.withComparisonProof('proof', 'certificate'));
    }
    final draft = (await restoreProfessionalCloneDraft(original, _training))!;
    final submission = ChatCloneSubmission(
      modelId: _model.id,
      bank: _bank,
      clips: draft.clips,
    );
    final wire = SyntheticAccountApi();
    final attempts = <String>[];
    const detail = '录音几乎没有声音，请检查麦克风或提高录音音量';
    var activeBatch = 'old';
    wire.beforeResponse = (request) async {
      if (request.method == 'POST') {
        final id = (request.data as Map)['operationId'] as String;
        attempts.add(id);
        if (attempts.length == 1) {
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.connectionError,
          );
        }
        activeBatch = sha256.convert(utf8.encode('training/$id')).toString();
        if (attempts.length == 3) {
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.receiveTimeout,
          );
        }
      }
      wire.data = {
        ..._status(
          attempts.length == 3 ? 'TRAINING' : 'FAILED',
          batch: activeBatch,
        ),
        if (attempts.length <= 2) 'userMessage': detail,
      };
    };
    Future<ProfessionalCloneTraining> submit(LocalChatCloneRecordings local) =>
        submitProfessionalCloneDraft(
          flow: ApiProfessionalClone(wire.api),
          training: _training,
          submission: submission,
          recordings: local,
          isCurrent: () => true,
        );

    await expectLater(submit(original), throwsA(ApiFailure.network));
    final reopened = store();
    expect(await restoreProfessionalCloneDraft(reopened, _training), isNotNull);
    expect((await submit(reopened)).userMessage, detail);
    final recovered = await submit(reopened);
    expect(recovered.status, ProfessionalCloneStatus.training);
    expect(recovered.userMessage, isNull);

    expect(attempts, hasLength(3));
    expect(attempts[1], attempts[0]);
    expect(attempts[2], isNot(attempts[1]));

    final firstFile = File(draft.clips.first.path);
    final corrupt = await firstFile.readAsBytes();
    corrupt[44] ^= 1;
    await firstFile.writeAsBytes(corrupt);
    expect(await restoreProfessionalCloneDraft(store(), _training), isNull);
  });
}
