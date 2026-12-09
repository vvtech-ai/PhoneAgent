import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/certified_recording_providers.dart';
import 'package:phone_agent/app/clone_flow_providers.dart';
import 'package:phone_agent/app/commerce_providers.dart';
import 'package:phone_agent/app/drama_voice_settings_providers.dart';
import 'package:phone_agent/features/call_models/domain/call_models.dart';
import 'package:phone_agent/features/call_models/presentation/pages/drama_voice_settings_route.dart';
import 'package:phone_agent/features/voice_clone/data/certified_recording_repository.dart';
import 'package:phone_agent/features/voice_clone/data/preview_clone_flow.dart';
import 'package:phone_agent/features/voice_clone/domain/certified_recording_store.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_candidate.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/clone_flow_controller.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/clone_flow_services.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/professional_clone_route.dart';

import '../../support/synthetic_account_api.dart';
import '../call_models/drama_voice_settings_test.dart'
    show Fixture, testModelId;
import '../commerce/fake_commerce_repository.dart';

class _NoLocalRecording
    implements CertifiedRecordingBlobStore, CertifiedRecordingDownload {
  @override
  Future<Uint8List?> read() async => null;

  @override
  Future<void> clear() async {}

  @override
  Future<void> replace(Uint8List payload) async {}

  @override
  Future<Uint8List> download(CloneRecordingGrant grant) =>
      throw UnimplementedError();
}

class _MemoryRecording extends _NoLocalRecording {
  final audio = Uint8List.fromList([1, 2, 3]);
  Uint8List? payload;

  @override
  Future<Uint8List?> read() async => payload;

  @override
  Future<void> replace(Uint8List payload) async => this.payload = payload;

  @override
  Future<Uint8List> download(CloneRecordingGrant grant) async => audio;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final (failFirstSave, replacesPaid, reentryHasClone) in [
    (false, false, false),
    (true, false, false),
    (false, true, false),
    (false, true, true),
  ]) {
    testWidgets(
      'free certification saves before checkout (retry=$failFirstSave, replaces=$replacesPaid, clone=$reentryHasClone)',
      (tester) async {
        final epoch = StateProvider<int?>((_) => 1);
        final ports = PreviewCloneFlow()..verifiedName = '合成身份';
        final local = _MemoryRecording();
        final wire = SyntheticAccountApi();
        var personalSavePreparations = 0;
        final recordings = CertifiedRecordingRepository(
          binding: 'professional-certification',
          blobs: local,
          downloads: local,
          isCurrent: () => true,
          prepareServerSave: () {
            personalSavePreparations++;
            return (_) async => throw StateError('No completed clone');
          },
        );
        const training = {
          'trainingId': 'training-1',
          'modelId': testModelId,
          'questionBankId': 'bank-1',
          'version': 'v1',
        };
        var grantRequests = 0;
        var reentered = false;
        final digest = sha256.convert(local.audio).toString();
        wire.beforeResponse = (request) async {
          final action = request.uri.path.split('/').last;
          wire.data = switch (action) {
            'current' =>
              replacesPaid
                  ? {
                      ...training,
                      'trainingId': 'old',
                      'status': 'RECORDING',
                      'referenceDigest': 'a' * 64,
                      if ((request.data as Map?)?['referenceDigest'] == digest)
                        'replacementRequired': true,
                    }
                  : null,
            'enrollment' => {...training, 'status': 'CERTIFICATION_REQUIRED'},
            'certify' => {
              ...training,
              'status': 'QUOTED',
              'certifiedAttemptId': 'mock-attempt',
            },
            'certified-recording-grant' =>
              ++grantRequests == 1 && failFirstSave
                  ? null
                  : {
                      'attemptId': 'mock-attempt',
                      'grant': 'grant-1',
                      'receipt': 'receipt-1',
                      'audioSha256': sha256.convert(local.audio).toString(),
                      'personFingerprint': 'synthetic-person',
                      'scriptVersion': 'v1',
                      'expiresAt': '2099-01-01T00:00:00Z',
                    },
            'quote' => {
              'quoteId': 'training-1',
              'quickPoints': reentered && reentryHasClone ? 0 : 300,
              'professionalPoints': 700,
              'totalPoints': reentered && reentryHasClone ? 700 : 1000,
              'requiresCertification': false,
              'quoteRevision': 3,
            },
            'account' => {
              'totalBalance': 1500,
              'availableBalance': 1500,
              'heldBalance': 0,
              'updatedAt': '2026-11-20T00:00:00Z',
            },
            'ledger' => {
              'items': [],
              'page': 0,
              'size': 20,
              'totalElements': 0,
              'totalPages': 0,
            },
            _ => throw StateError('Unexpected request: ${request.uri.path}'),
          };
          if (action == 'enrollment' || action == 'quote') {
            expect(
              (request.data as Map)['replacesTrainingId'],
              replacesPaid ? 'old' : null,
            );
          }
          if (action == 'quote') {
            expect(
              (request.data as Map)['enrollmentId'],
              reentered ? null : 'training-1',
            );
          }
        };
        Future<void> enterTraining() => tester.pumpWidget(
          ProviderScope(
            overrides: [
              loginEpochProvider.overrideWith((ref) => ref.watch(epoch)),
              accountApiProvider.overrideWithValue(wire.api),
              commerceRepositoryProvider.overrideWithValue(
                FakeCommerceRepository(),
              ),
              certifiedRecordingRepositoryProvider.overrideWithValue(
                recordings,
              ),
              cloneFlowProvider.overrideWith(
                (ref, launch) => CloneFlowController(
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
                ),
              ),
            ],
            child: const MaterialApp(
              home: ProfessionalCloneRoute(
                fromMethod: true,
                model: CallModel(
                  id: testModelId,
                  name: '测试模型',
                  description: '',
                  available: true,
                  active: true,
                  supportsProfessionalVoiceClone: true,
                ),
              ),
            ),
          ),
        );
        await enterTraining();
        Future<void> press(Finder target) async {
          await tester.ensureVisible(target);
          await tester.pump();
          await tester.tap(target);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
        }

        await tester.pumpAndSettle();
        expect(find.byKey(const Key('clone-consent')), findsOneWidget);
        expect(
          wire.requests.where((r) => r.uri.path.endsWith('/purchase')),
          isEmpty,
        );
        await press(find.byKey(const Key('clone-consent')));
        await press(find.text('开始认证'));
        await tester.enterText(
          find.byType(TextField).last,
          '000000200001010005',
        );
        await press(find.text('开始人脸跟读认证'));
        expect(personalSavePreparations, 0);
        expect(find.text('保存认证录音？'), findsNothing);
        expect(grantRequests, 1);
        if (failFirstSave) {
          expect(find.text('认证录音保存失败'), findsOneWidget);
          expect(local.payload, isNull);
          await press(find.text('重试保存'));
          expect(grantRequests, 2);
          expect(personalSavePreparations, 0);
        }
        await tester.pumpAndSettle();
        expect(find.text('开始录音'), findsOneWidget);
        expect((await recordings.read()).recording?.audio, local.audio);
        expect(
          wire.requests.where((r) => r.uri.path.endsWith('/certify')),
          hasLength(1),
        );
        expect(
          wire.requests.where((r) => r.uri.path.endsWith('/quote')),
          isEmpty,
        );
        await press(find.text('开始录音'));
        expect(find.textContaining('1000 积分'), findsOneWidget);
        expect(find.text('确认支付'), findsOneWidget);
        expect(
          wire.requests.where((r) => r.uri.path.endsWith('/purchase')),
          isEmpty,
        );
        await press(find.text('取消'));
        expect(find.text('开始录音'), findsOneWidget);
        if (!replacesPaid) return;

        reentered = true;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await enterTraining();
        await tester.pumpAndSettle();
        expect(
          wire.requests.where((r) => r.uri.path.endsWith('/reference')),
          isEmpty,
        );
        expect(find.text('开始录音'), findsOneWidget);
        await press(find.text('开始录音'));
        final reentryPrice = reentryHasClone ? 700 : 1000;
        expect(find.textContaining('$reentryPrice 积分'), findsOneWidget);
        await press(find.text('取消'));
        expect(
          wire.requests.where((r) => r.uri.path.endsWith('/purchase')),
          isEmpty,
        );
      },
    );
  }

  for (final scenario in [
    'leave',
    'ready',
    'stale',
    'account',
    'detail',
    'fallback',
  ]) {
    final leaveEarly = scenario == 'leave';
    final stale = scenario == 'stale';
    final switchAccount = scenario == 'account';
    final hasProviderMessage = scenario == 'detail';
    final fails = hasProviderMessage || scenario == 'fallback';
    const providerMessage = '请提供 5–60 秒的录音，建议 5–20 秒连续清晰朗读';
    testWidgets(
      leaveEarly
          ? 'training wait can return to the voice panel before readiness'
          : stale
          ? 'training READY with an older current voice waits for a matching voice'
          : switchAccount
          ? 'training READY cannot open settings after the account changes'
          : fails
          ? 'training failure from polling uses the shared Toast ($scenario)'
          : 'training wait opens settings directly on the server READY response',
      (tester) async {
        final wire = SyntheticAccountApi();
        final loginEpoch = StateProvider<int>((_) => 1);
        final pendingCatalog = Completer<void>();
        var catalogReads = 0;
        wire.beforeResponse = (request) async {
          if (request.uri.path.endsWith('/voice-clone/models')) {
            catalogReads++;
            if (switchAccount) await pendingCatalog.future;
            wire.data = {
              'models': [
                {
                  'modelId': testModelId,
                  'available': true,
                  'current': {
                    'modelId': testModelId,
                    'status': 'READY',
                    'professionalSettingsAvailable': true,
                    'providerAssetId': stale && catalogReads == 1
                        ? 'voice-older'
                        : 'voice-1',
                  },
                },
              ],
            };
            return;
          }
          final ready = !request.uri.path.endsWith('/current');
          wire.data = {
            'trainingId': 'training-1',
            'modelId': testModelId,
            'status': ready ? (fails ? 'FAILED' : 'READY') : 'TRAINING',
            'questionBankId': 'bank-1',
            'version': 'v1',
            if (ready && !fails) 'voiceId': 'voice-1',
            if (ready && hasProviderMessage) 'userMessage': providerMessage,
          };
        };
        final local = _NoLocalRecording();
        ProfessionalCloneExit? exit;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              loginEpochProvider.overrideWith((ref) => ref.watch(loginEpoch)),
              accountApiProvider.overrideWithValue(wire.api),
              dramaVoiceSettingsProvider.overrideWith(
                (ref, target) => Fixture().c,
              ),
              certifiedRecordingRepositoryProvider.overrideWithValue(
                CertifiedRecordingRepository(
                  binding: 'progress-test',
                  blobs: local,
                  downloads: local,
                  isCurrent: () => true,
                ),
              ),
            ],
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              ),
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () async {
                      exit = await Navigator.of(context)
                          .push<ProfessionalCloneExit>(
                            MaterialPageRoute(
                              builder: (_) => const ProfessionalCloneRoute(
                                model: CallModel(
                                  id: testModelId,
                                  name: '测试模型',
                                  description: '',
                                  available: true,
                                  active: true,
                                  supportsProfessionalVoiceClone: true,
                                ),
                              ),
                            ),
                          );
                    },
                    child: const Text('音色面板'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('音色面板'));
        await tester.pumpAndSettle();
        expect(find.text('正在训练你的声音'), findsOneWidget);
        expect(find.byType(DramaVoiceSettingsRoute), findsNothing);
        if (leaveEarly) {
          await tester.tap(find.text('返回音色页'));
        } else if (fails) {
          await tester.pump(const Duration(seconds: 5));
          await tester.pump();
          expect(
            find.byKey(const ValueKey('nativeNoticeSurface')),
            findsOneWidget,
          );
          expect(
            find.text(hasProviderMessage ? providerMessage : '生成音色失败，请重试'),
            findsOneWidget,
          );
          await tester.pumpWidget(const SizedBox.shrink());
          return;
        } else if (switchAccount) {
          await tester.pump(const Duration(seconds: 5));
          for (var attempt = 0; attempt < 10 && catalogReads == 0; attempt++) {
            await tester.pump(const Duration(milliseconds: 20));
          }
          expect(catalogReads, 1);
          final element = tester.element(find.byType(ProfessionalCloneRoute));
          ProviderScope.containerOf(element).read(loginEpoch.notifier).state =
              2;
          await tester.pump();
          pendingCatalog.complete();
          await tester.pumpAndSettle();
          expect(find.text('账号已变化，请返回后重新进入'), findsOneWidget);
          expect(find.byType(DramaVoiceSettingsRoute), findsNothing);
          return;
        } else {
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
          if (stale) {
            expect(find.byType(DramaVoiceSettingsRoute), findsNothing);
            expect(find.text('暂时无法确认专业音色，请重试。'), findsOneWidget);
            await tester.tap(find.text('重新检查音色'));
            await tester.pumpAndSettle();
          }
          final settings = tester.widget<DramaVoiceSettingsRoute>(
            find.byType(DramaVoiceSettingsRoute),
          );
          expect(settings.trainingVoiceId, 'voice-1');
          expect(settings.modelId, testModelId);
          expect(find.text('你的声音已就绪'), findsNothing);
          await tester.binding.handlePopRoute();
        }
        await tester.pumpAndSettle();
        expect(exit, ProfessionalCloneExit.voices);
        expect(find.text('音色面板'), findsOneWidget);
        expect(
          wire.requests,
          hasLength(
            leaveEarly
                ? 1
                : stale
                ? 4
                : 3,
          ),
        );
      },
    );
  }

  for (final outcome in [
    'cancel',
    'rejected',
    'recovered',
    'insufficient',
    'server-insufficient',
    'recharge',
    'quick-clone',
    'unknown-clone',
    'professional-cancel',
    'professional-confirm',
    'professional-pending',
  ]) {
    testWidgets('training home handles checkout $outcome', (tester) async {
      final wire = SyntheticAccountApi();
      final checkout = ProfessionalCheckout();
      var balance = outcome == 'insufficient' || outcome == 'recharge'
          ? 200
          : 900;
      var purchaseCalls = 0;
      final professionalVoice = outcome.startsWith('professional-');
      final quickVoiceAfterTraining = outcome == 'quick-clone';
      final points = outcome == 'professional-confirm' ? 820 : 700;
      if (outcome == 'professional-confirm') {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 800);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
      }
      Map? pending;
      const training = {
        'trainingId': 'quote-preview',
        'modelId': testModelId,
        'questionBankId': 'bank-1',
        'version': 'v1',
        'status': 'TRAINING',
      };
      wire.beforeResponse = (request) async {
        final action = request.uri.path.split('/').last;
        wire.code = 0;
        wire.data = switch (action) {
          'current' =>
            quickVoiceAfterTraining
                ? {
                    ...training,
                    'status': 'READY',
                    'voiceId': 'older-trained-voice',
                  }
                : null,
          'models' =>
            outcome == 'unknown-clone'
                ? null
                : {
                    'models': [
                      {
                        'modelId': testModelId,
                        'available': true,
                        'current': {
                          'modelId': testModelId,
                          'status': professionalVoice || quickVoiceAfterTraining
                              ? 'READY'
                              : 'NONE',
                          if (professionalVoice || quickVoiceAfterTraining)
                            'providerAssetId': 'saved-voice',
                          'professionalSettingsAvailable': professionalVoice,
                        },
                      },
                    ],
                  },
          'quote' => {
            'quoteId': 'quote-preview',
            'quickPoints': 0,
            'professionalPoints': points,
            'totalPoints': points,
            'requiresCertification': false,
            'quoteRevision': 1,
          },
          'account' => {
            'totalBalance': balance,
            'availableBalance': balance,
            'heldBalance': 0,
            'updatedAt': '2026-11-20T00:00:00Z',
          },
          'ledger' => {
            'items': [],
            'page': 0,
            'size': 20,
            'totalElements': 0,
            'totalPages': 0,
          },
          'purchase' => outcome == 'professional-confirm' ? training : null,
          'result' when outcome == 'professional-pending' => null,
          'result' => {
            ...training,
            'purchaseReceipt': {
              'quoteId': 'quote-preview',
              'operationId': pending!['operationId'],
              'transactionId': '102',
              'chargedPoints': 700,
              'remainingPoints': 200,
            },
          },
          'quote-preview' => training,
          _ => throw StateError('Unexpected request: $action'),
        };
        if (action == 'purchase') {
          purchaseCalls++;
          pending = request.data as Map;
          wire.code = switch (outcome) {
            'professional-confirm' => 0,
            'rejected' => 'AC0005',
            'server-insufficient' => 'PV0001',
            _ => 'AC9999',
          };
          if (outcome == 'server-insufficient') balance = 200;
        }
      };
      final local = _MemoryRecording();
      final recordings = CertifiedRecordingRepository(
        binding: 'checkout-test',
        blobs: local,
        downloads: local,
        isCurrent: () => true,
      );
      await recordings.save(
        CloneRecordingGrant(
          attemptId: 'saved',
          grant: 'grant',
          receipt: 'local-only',
          audioSha256: sha256.convert(local.audio).toString(),
          personFingerprint: 'fixture',
          scriptVersion: 'v1',
          expiresAt: DateTime.utc(2099),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            loginEpochProvider.overrideWithValue(1),
            accountApiProvider.overrideWithValue(wire.api),
            commerceRepositoryProvider.overrideWithValue(
              FakeCommerceRepository(),
            ),
            certifiedRecordingRepositoryProvider.overrideWithValue(recordings),
          ],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: outcome == 'professional-confirm'
                    ? const TextScaler.linear(1.6)
                    : null,
              ),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => ProfessionalCloneRoute(
                        fromMethod: true,
                        checkout: checkout,
                        restartReady: quickVoiceAfterTraining,
                        model: const CallModel(
                          id: testModelId,
                          name: '测试模型',
                          description: '',
                          available: true,
                          active: true,
                          supportsProfessionalVoiceClone: true,
                        ),
                      ),
                    ),
                  ),
                  child: const Text('选择声音克隆方式'),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await tap('选择声音克隆方式');
      expect(find.text('声音训练'), findsOneWidget);
      expect(
        wire.requests.where((r) => r.uri.path.endsWith('/quote')),
        isEmpty,
      );
      await tap('开始录音');
      if (outcome == 'insufficient' || outcome == 'recharge') {
        expect(find.text('积分不足'), findsOneWidget);
        if (outcome == 'insufficient') {
          await tap('暂不');
        } else {
          await tap('去充值');
          expect(find.text('购买积分'), findsOneWidget);
          balance = 900;
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.text('声音训练'), findsOneWidget);
          expect(find.text('确认支付'), findsNothing);
          expect(purchaseCalls, 0);
          await tap('开始录音');
          expect(find.text('确认支付'), findsOneWidget);
          await tap('取消');
        }
        expect(find.text('开始录音'), findsOneWidget);
        expect(purchaseCalls, 0);
        return;
      }
      final cancel = const {
        'cancel',
        'quick-clone',
        'unknown-clone',
        'professional-cancel',
      }.contains(outcome);
      if (professionalVoice) {
        expect(find.text('重新进行专业声音训练？'), findsOneWidget);
        final message = find.text(
          '本次训练需支付 $points 积分，并从第一题重新开始。新声音完成前，当前声音仍可使用。',
        );
        expect(message, findsOneWidget);
        if (outcome == 'professional-confirm') {
          expect(tester.getSize(message).height, greaterThan(32));
          expect(
            tester.getBottomLeft(message).dy,
            lessThan(tester.getTopLeft(find.text('确认')).dy),
          );
        }
      } else {
        expect(find.text('确认专业声音训练'), findsOneWidget);
        expect(
          find.text(
            quickVoiceAfterTraining
                ? '开始新的专业训练需支付 $points 积分。上次的答题进度不会带入，本次将从第一题开始。'
                : '本次专业训练需支付 $points 积分。支付成功后开始答题。',
          ),
          findsOneWidget,
        );
      }
      expect(purchaseCalls, 0);
      final action = find.text(
        cancel ? '取消' : (professionalVoice ? '确认' : '确认支付'),
      );
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      if (!cancel) {
        expect(pending?['quoteId'], 'quote-preview');
        expect(pending?['quoteRevision'], 1);
      }
      if (outcome == 'professional-confirm') {
        expect(find.text('正在训练你的声音'), findsOneWidget);
        expect(purchaseCalls, 1);
        return;
      }
      if (outcome == 'professional-pending') {
        expect(find.text('查询购买结果'), findsOneWidget);
        expect(purchaseCalls, 1);
        await tap('查询购买结果');
        expect(find.text('继续确认专业训练支付'), findsOneWidget);
        expect(find.text('确认支付'), findsOneWidget);
        expect(find.text('重新进行专业声音训练？'), findsNothing);
        await tap('取消');
        expect(purchaseCalls, 1);
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        return;
      }
      if (outcome == 'server-insufficient') {
        expect(find.text('积分不足'), findsOneWidget);
        await tap('暂不');
      }
      if (outcome == 'recovered') {
        expect(find.text('查询购买结果'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tap('选择声音克隆方式');
        expect(find.text('正在训练你的声音'), findsOneWidget);
        expect(purchaseCalls, 1);
        expect(
          wire.requests.where((r) => r.uri.path.endsWith('/purchase/result')),
          hasLength(1),
        );
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        return;
      }
      expect(find.text('开始录音'), findsOneWidget);
      expect(purchaseCalls, cancel ? 0 : 1);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });
  }
}
