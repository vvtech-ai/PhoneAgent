import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:phone_agent/app/commerce_providers.dart';
import 'package:phone_agent/app/clone_flow_providers.dart';
import 'package:phone_agent/core/design/native_confirmation_dialog.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_creation.dart';
import 'package:phone_agent/features/voice_clone/data/preview_clone_flow.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/clone_flow_controller.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/clone_flow_services.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/clone_creation_route.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/clone_flow_page.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/clone_creation_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/certified_recording_providers.dart';
import 'package:phone_agent/app/chat_clone_providers.dart';
import 'package:phone_agent/features/call_models/domain/call_models.dart';
import 'package:phone_agent/features/call_models/domain/clone_voice.dart';
import 'package:phone_agent/features/call_models/presentation/controller/call_model_controller.dart';
import 'package:phone_agent/features/voice_clone/data/certified_recording_repository.dart';
import 'package:phone_agent/features/voice_clone/data/local_chat_clone_recordings.dart';
import 'package:phone_agent/features/voice_clone/domain/certified_recording_store.dart';
import 'package:phone_agent/features/voice_clone/domain/chat_clone_session.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_candidate.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_enrollment.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/clone_method_page.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/professional_clone_route.dart';

import '../../support/synthetic_account_api.dart';
import '../commerce/fake_commerce_repository.dart';
import 'clone_flow_controller_test.dart' as flow_fixture;

final _testLoginEpoch = StateProvider<int>((_) => 1);

class _EmptyRecordings
    implements CertifiedRecordingBlobStore, CertifiedRecordingDownload {
  @override
  Future<Uint8List?> read() async => null;
  @override
  Future<void> replace(Uint8List payload) async {}
  @override
  Future<void> clear() async {}
  @override
  Future<Uint8List> download(CloneRecordingGrant grant) =>
      throw UnimplementedError();
}

class _UpgradeRecording extends CertifiedRecordingRepository {
  _UpgradeRecording(_EmptyRecordings empty)
    : super(
        binding: 'fixture',
        blobs: empty,
        downloads: empty,
        isCurrent: () => true,
      );
  @override
  Future<CertifiedRecordingRead> read({String? personFingerprint}) async =>
      CertifiedRecordingRead.ready(
        CertifiedCloneRecording(
          audio: Uint8List.fromList([1, 2, 3]),
          audioSha256: 'a' * 64,
          receipt: 'saved',
          personFingerprint: 'fixture',
          scriptVersion: 'v1',
        ),
      );
}

class _LocalTrainingDraft implements LocalChatCloneRecordings {
  const _LocalTrainingDraft(this.draft);

  final ChatCloneDraft? draft;

  @override
  Future<ChatCloneDraft?> restoreDraft() async => draft;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> showMethods(
  WidgetTester tester,
  SyntheticAccountApi wire, {
  ValueChanged<CloneMethod?>? onResult,
  bool useActualEntry = false,
  bool skipSingleMethodChooser = false,
  bool useSpeechHabitsEntry = false,
  bool useFallbackModel = false,
  int actualQuickPrice = 300,
  Future<int> Function()? points,
  bool hasClone = false,
  bool hasSavedRecording = false,
  PreviewCloneFlow? quickFlow,
  String modelId = 'different-model-id',
  Map<String, ChatCloneDraft> professionalDrafts = const {},
  CloneMethodStart? onStart,
}) async {
  final emptyRecordings = _EmptyRecordings();
  final model = CallModel(
    id: modelId,
    name: '测试模型',
    description: '',
    available: true,
    active: true,
    supportsProfessionalVoiceClone: true,
    quickCloneProvidesCertifiedRecording: true,
    professionalCloneProvidesCertifiedRecording: true,
  );
  final ports = quickFlow ?? PreviewCloneFlow();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        loginEpochProvider.overrideWith((ref) => ref.watch(_testLoginEpoch)),
        accountApiProvider.overrideWithValue(wire.api),
        if (useSpeechHabitsEntry)
          callModelRepositoryProvider.overrideWithValue(
            _HabitModels(model, useFallbackModel: useFallbackModel),
          ),
        professionalCloneRecordingsProvider.overrideWith(
          (ref, trainingId) =>
              _LocalTrainingDraft(professionalDrafts[trainingId]),
        ),
        if (hasClone)
          callModelControllerProvider.overrideWith((ref) => _OwnedClone(model)),
        commerceRepositoryProvider.overrideWithValue(FakeCommerceRepository()),
        cloneCreationPortProvider.overrideWithValue(
          _DirectClonePort(
            actualQuickPrice,
            modelId,
            points: points,
            currentReady: hasClone,
          ),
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
              recordings: CloneFlowRecordings(
                read: ports.readRecording,
                save: ports.save,
                clear: ports.clear,
              ),
              points: () async => 900,
              verifiedName: () async => '',
              isCurrent: () => true,
            ),
          ),
        ),
        certifiedRecordingRepositoryProvider.overrideWithValue(
          hasSavedRecording
              ? _UpgradeRecording(emptyRecordings)
              : CertifiedRecordingRepository(
                  binding: 'fixture',
                  blobs: emptyRecordings,
                  downloads: emptyRecordings,
                  isCurrent: () => true,
                ),
        ),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                if (useSpeechHabitsEntry) {
                  await openCurrentModelClone(context);
                  return;
                }
                if (useActualEntry) {
                  await openCloneMethods(
                    context,
                    model: model,
                    isCurrent: () => context.mounted,
                    onModelStarted: (_) {},
                    skipSingleMethodChooser: skipSingleMethodChooser,
                  );
                  return;
                }
                final method = await Navigator.of(context).push<CloneMethod>(
                  MaterialPageRoute(
                    builder: (_) => CloneMethodPage(
                      model: model,
                      onStart: onStart,
                      skipSingleMethodChooser: skipSingleMethodChooser,
                    ),
                  ),
                );
                onResult?.call(method);
              },
              child: const Text('测试入口'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('测试入口'));
  await tester.pumpAndSettle();
}

class _OwnedClone extends CallModelController {
  _OwnedClone(CallModel model) : super(_UnusedModels()) {
    state = CallModelState(
      clone: CloneVoiceSnapshot(
        modelId: model.capabilityProvider,
        available: true,
        currentStatus: 'READY',
        currentHasAsset: true,
      ),
    );
  }
}

class _UnusedModels implements CallModelRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _HabitModels extends _UnusedModels {
  _HabitModels(this.model, {required this.useFallbackModel});

  final CallModel model;
  final bool useFallbackModel;

  @override
  Future<CallModelCatalog> load() async =>
      CallModelCatalog(useFallbackModel ? 'current' : model.id, [
        if (useFallbackModel)
          const CallModel(
            id: 'current',
            name: '现用模型',
            description: '',
            available: true,
            active: true,
          ),
        model,
      ]);
}

class _DirectClonePort implements CloneCreationPort {
  const _DirectClonePort(
    this.price,
    this.modelId, {
    this.points,
    this.currentReady = false,
  });
  final int price;
  final String modelId;
  final Future<int> Function()? points;
  final bool currentReady;
  @override
  Future<List<CloneCreationModel>> models() async => [
    CloneCreationModel(
      id: modelId,
      name: '测试模型',
      pricePoints: price,
      cloneEntitled: true,
      currentReady: currentReady,
    ),
  ];
  @override
  Future<int> availablePoints() async => points == null ? 900 : await points!();
  @override
  Future<bool> hasValidRecording() async => false;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final fallback in [false, true]) {
    testWidgets(
      'speech habits dispatches eligible methods (fallback=$fallback)',
      (tester) async {
        await showMethods(
          tester,
          SyntheticAccountApi(),
          useSpeechHabitsEntry: true,
          useFallbackModel: fallback,
        );
        if (fallback) {
          expect(find.text('选择克隆模型'), findsOneWidget);
          expect(find.text('现用模型'), findsNothing);
          await tester.tap(find.text('测试模型'));
          await tester.pumpAndSettle();
        }
        expect(find.byType(CloneMethodPage), findsOneWidget);
        expect(find.text('快速克隆'), findsOneWidget);
        expect(find.text('专业训练'), findsOneWidget);
        expect(find.byType(CloneFlowPage), findsNothing);
      },
    );
  }

  testWidgets('shows configured price for selected mode on narrow screen', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 780);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final wire = SyntheticAccountApi();
    wire.beforeResponse = (request) async {
      wire.data = request.uri.path.endsWith('/availability')
          ? {
              'quickEnabled': true,
              'professionalEnabled': true,
              'quickPoints': 300,
              'professionalPoints': 700,
            }
          : null;
    };
    await showMethods(tester, wire);
    expect(find.text('开始声音克隆 · 300 积分'), findsOneWidget);
    final quickFooter = find.byKey(const ValueKey('clone-method-footer-quick'));
    final professionalFooter = find.byKey(
      const ValueKey('clone-method-footer-professional'),
    );
    expect(
      tester.getTopLeft(quickFooter).dy,
      tester.getTopLeft(professionalFooter).dy,
    );
    expect(tester.getSize(quickFooter).height, 62);
    expect(tester.getSize(professionalFooter).height, 62);
    await tester.tap(find.text('专业训练'));
    await tester.pumpAndSettle();
    expect(find.text('开始声音克隆 · 1000 积分'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final scenario in [
    (
      name: 'reopens without a draft',
      reopen: true,
      draftOwner: null,
      saved: false,
    ),
    (
      name: 'reopens with an empty draft',
      reopen: true,
      draftOwner: 'training-1',
      saved: false,
    ),
    (
      name: 'reopens with another training draft',
      reopen: true,
      draftOwner: 'other-training',
      saved: true,
    ),
    (
      name: 'reopens with a saved answer',
      reopen: true,
      draftOwner: 'training-1',
      saved: true,
    ),
    (
      name: 'returns without a saved answer',
      reopen: false,
      draftOwner: null,
      saved: false,
    ),
    (
      name: 'returns after saving the first answer',
      reopen: false,
      draftOwner: 'training-1',
      saved: true,
    ),
  ]) {
    testWidgets('professional recording status ${scenario.name}', (
      tester,
    ) async {
      final wire = SyntheticAccountApi();
      var trainingCreated = false;
      wire.beforeResponse = (request) async {
        wire.data = switch (request.uri.path.split('/').last) {
          'availability' => {
            'quickEnabled': true,
            'professionalEnabled': true,
            'quickPoints': 300,
            'professionalPoints': 700,
          },
          'current' when trainingCreated => {
            'trainingId': 'training-1',
            'modelId': 'different-model-id',
            'status': 'RECORDING',
            'questionBankId': 'bank-1',
            'version': 'v1',
            'certificationBindingId': 'binding-1',
          },
          _ => null,
        };
      };
      final bank = ChatCloneQuestionBank(
        id: 'bank-1',
        version: 'v1',
        questions: [
          for (var i = 1; i <= 8; i++)
            ChatCloneQuestion(id: 'q$i', text: '问题 $i'),
        ],
      );
      final draft = ChatCloneDraft(bank, [
        if (scenario.saved)
          const ChatCloneClip(
            questionId: 'q1',
            path: 'first-answer.wav',
            durationMs: 6000,
            comparisonAttemptId: 'binding-1',
            comparisonProof: 'proof-1',
          ),
      ]);
      final owner = scenario.draftOwner;
      await showMethods(
        tester,
        wire,
        professionalDrafts: {if (owner != null) owner: draft},
        onStart:
            (
              context,
              method,
              _, {
              required quickReauthenticationConfirmed,
            }) async {
              expect(method, CloneMethod.professional);
              trainingCreated = true;
              await Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => const Scaffold(body: Text('训练子流程')),
                ),
              );
            },
      );
      expect(find.text('录音 8 题'), findsOneWidget);
      await tester.tap(find.text('专业训练'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('开始声音克隆 · 1000 积分'));
      await tester.pumpAndSettle();
      expect(find.text('训练子流程'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      if (scenario.reopen) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.text('测试入口'));
        await tester.pumpAndSettle();
      }

      final hasSavedAnswer = scenario.saved && owner == 'training-1';
      expect(find.text('录制中'), hasSavedAnswer ? findsOneWidget : findsNothing);
      expect(
        find.text('录音 8 题'),
        hasSavedAnswer ? findsNothing : findsOneWidget,
      );
      expect(
        find.text('训练约 5 分钟'),
        hasSavedAnswer ? findsNothing : findsOneWidget,
      );
    });
  }

  testWidgets(
    'quick confirmation keeps method page and shows shared notice on low balance',
    (tester) async {
      final wire = SyntheticAccountApi();
      final balance = Completer<int>();
      var checks = 0;
      wire.beforeResponse = (request) async {
        wire.data = request.uri.path.endsWith('/availability')
            ? {
                'quickEnabled': true,
                'professionalEnabled': true,
                'quickPoints': 300,
                'professionalPoints': 700,
              }
            : null;
      };
      await showMethods(
        tester,
        wire,
        useActualEntry: true,
        points: () {
          checks++;
          return balance.future;
        },
      );
      final start = find.text('开始声音克隆 · 300 积分');
      await tester.tap(start);
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(checks, 0);

      await tester.tap(start);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认支付'));
      await tester.pumpAndSettle();
      expect(
        find.byType(CloneCreationRoute, skipOffstage: false),
        findsNothing,
      );
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(checks, 1);
      expect(find.text('确认支付'), findsNothing);

      balance.complete(299);
      await tester.pumpAndSettle();

      expect(find.byType(CloneMethodPage), findsOneWidget);
      expect(
        find.byType(CloneCreationRoute, skipOffstage: false),
        findsNothing,
      );
      expect(find.byType(CloneFlowPage), findsNothing);
      expect(find.byKey(const ValueKey('nativeNoticeSurface')), findsOneWidget);
      expect(find.text('积分不足，声音克隆需要 ✦300', findRichText: true), findsOneWidget);
      expect(start, findsOneWidget);
    },
  );

  for (final (existingType, quotedPoints) in [
    ('quick', 480),
    ('professional', 620),
  ]) {
    testWidgets('existing $existingType clone redo confirms only once', (
      tester,
    ) async {
      final wire = SyntheticAccountApi();
      var balanceChecks = 0;
      wire.beforeResponse = (request) async {
        wire.data = switch (request.uri.path.split('/').last) {
          'availability' => {
            'quickEnabled': true,
            'professionalEnabled': true,
            'quickPoints': quotedPoints,
            'professionalPoints': 700,
          },
          'current' when existingType == 'professional' => {
            'trainingId': 'existing-training',
            'modelId': 'different-model-id',
            'status': 'READY',
            'voiceId': 'existing-voice',
            'questionBankId': 'old-bank',
            'version': 'v1',
          },
          _ => null,
        };
      };
      await showMethods(
        tester,
        wire,
        useActualEntry: true,
        actualQuickPrice: quotedPoints,
        hasClone: true,
        hasSavedRecording: true,
        points: () async {
          balanceChecks++;
          return quotedPoints;
        },
      );
      final start = find.text('重新克隆声音 · $quotedPoints 积分');
      final dialog = find.byType(NativeConfirmationDialog);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(find.text('重新进行快速克隆？'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.byType(CloneMethodPage), findsOneWidget);
      expect(start, findsOneWidget);
      expect(balanceChecks, 0);

      await tester.tap(start);
      await tester.pumpAndSettle();
      final confirmation = tester.widget<NativeConfirmationDialog>(dialog);
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('clone-reauth-confirm')), findsNothing);
      final flow = tester.widget<CloneFlowPage>(find.byType(CloneFlowPage));
      expect(flow.controller.launch.start, CloneCreationStart.authentication);
      expect(flow.controller.launch.model.currentReady, isTrue);
      expect(balanceChecks, 2);
      expect(confirmation.confirmLabel, '确认');
      expect(
        confirmation.message,
        '你已有克隆声音。重新克隆需要支付 $quotedPoints 积分，并重新完成身份认证和声音采集。新声音完成前，当前声音仍可使用。',
      );
    });
  }

  for (final failure in ['wallet unavailable', 'redo low balance']) {
    testWidgets('quick confirmation stays on the method page for $failure', (
      tester,
    ) async {
      final redo = failure == 'redo low balance';
      final wire = SyntheticAccountApi();
      wire.beforeResponse = (request) async {
        wire.data = request.uri.path.endsWith('/availability')
            ? {
                'quickEnabled': true,
                'professionalEnabled': true,
                'quickPoints': 300,
                'professionalPoints': 700,
              }
            : null;
      };
      await showMethods(
        tester,
        wire,
        useActualEntry: true,
        hasClone: redo,
        points: () async {
          if (redo) return 299;
          throw StateError('wallet unavailable');
        },
      );
      final action = redo ? '重新克隆声音' : '开始声音克隆';
      await tester.tap(find.text('$action · 300 积分'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(redo ? '确认' : '确认支付'));
      await tester.pumpAndSettle();

      expect(find.byType(CloneMethodPage), findsOneWidget);
      expect(
        find.byType(CloneCreationRoute, skipOffstage: false),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('clone-reauth-confirm')), findsNothing);
      expect(find.byKey(const ValueKey('nativeNoticeSurface')), findsOneWidget);
      expect(
        find.text(
          redo ? '积分不足，声音克隆需要 ✦300' : '暂时无法检查克隆条件，请稍后重试',
          findRichText: true,
        ),
        findsOneWidget,
      );
    });
  }

  for (final switchAccount in [false, true]) {
    testWidgets(
      switchAccount
          ? 'quick confirmation ignores a balance result after account change'
          : 'quick confirmation ignores a balance result after leaving',
      (tester) async {
        final wire = SyntheticAccountApi();
        final balance = Completer<int>();
        var checks = 0;
        wire.beforeResponse = (request) async {
          wire.data = request.uri.path.endsWith('/availability')
              ? {
                  'quickEnabled': true,
                  'professionalEnabled': true,
                  'quickPoints': 300,
                  'professionalPoints': 700,
                }
              : null;
        };
        await showMethods(
          tester,
          wire,
          useActualEntry: true,
          points: () {
            checks++;
            return balance.future;
          },
        );
        await tester.tap(find.text('开始声音克隆 · 300 积分'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('确认支付'));
        await tester.pumpAndSettle();
        expect(checks, 1);
        if (switchAccount) {
          final scope = ProviderScope.containerOf(
            tester.element(find.byType(CloneMethodPage)),
            listen: false,
          );
          scope.read(_testLoginEpoch.notifier).state++;
        } else {
          await tester.binding.handlePopRoute();
        }
        await tester.pumpAndSettle();
        balance.complete(299);
        await tester.pumpAndSettle();

        expect(
          find.byType(CloneCreationRoute, skipOffstage: false),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('nativeNoticeSurface')), findsNothing);
        expect(
          find.byType(CloneMethodPage),
          switchAccount ? findsOneWidget : findsNothing,
        );
      },
    );
  }

  testWidgets(
    'quick confirmation opens authentication above method page without model sheet',
    (tester) async {
      final wire = SyntheticAccountApi();
      wire.beforeResponse = (request) async {
        wire.data = request.uri.path.endsWith('/availability')
            ? {
                'quickEnabled': true,
                'professionalEnabled': true,
                'quickPoints': 300,
                'professionalPoints': 700,
              }
            : null;
      };
      await showMethods(
        tester,
        wire,
        useActualEntry: true,
        points: () async => 300,
      );
      await tester.tap(find.text('开始声音克隆 · 300 积分'));
      await tester.pumpAndSettle();
      expect(find.text('购买快速克隆'), findsOneWidget);
      expect(find.byType(CloneMethodPage), findsOneWidget);
      await tester.tap(find.text('确认支付'));
      await tester.pumpAndSettle();
      expect(find.byType(CloneFlowPage), findsOneWidget);
      expect(
        find.byType(CloneCreationSheet, skipOffstage: false),
        findsNothing,
      );
      expect(find.byType(CloneMethodPage, skipOffstage: false), findsOneWidget);
    },
  );

  testWidgets(
    'quick result opens upgrade directly and keeps it after cancel or rejection',
    (tester) async {
      final wire = SyntheticAccountApi();
      final quickFlow = PreviewCloneFlow();
      wire.beforeResponse = (request) async {
        final endpoint = request.uri.path.split('/').last;
        wire.code = endpoint == 'purchase' ? 'AC0005' : 0;
        wire.data = switch (endpoint) {
          'availability' => {
            'quickEnabled': true,
            'professionalEnabled': true,
            'quickPoints': 300,
            'professionalPoints': 700,
          },
          'current' || 'purchase' => null,
          'quote' => {
            'quoteId': 'upgrade-quote',
            'quickPoints': 0,
            'professionalPoints': 0,
            'totalPoints': 0,
            'requiresCertification': false,
            'quoteRevision': 0,
          },
          _ => throw StateError('Unexpected request: ${request.uri.path}'),
        };
      };
      await showMethods(
        tester,
        wire,
        useActualEntry: true,
        quickFlow: quickFlow,
        hasSavedRecording: true,
        modelId: PreviewCloneFlow.model,
      );
      await tester.tap(find.text('开始声音克隆 · 300 积分'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认支付'));
      await tester.pumpAndSettle();
      final result = tester.widget<CloneFlowPage>(find.byType(CloneFlowPage));
      await flow_fixture.submit(result.controller);
      await tester.pumpAndSettle();
      expect(
        result.controller.state.ui.step,
        CloneStep.candidate,
        reason: result.controller.state.ui.error,
      );
      expect(result.onContinueProfessional, isNotNull);
      expect(find.text('你的快速克隆声音已完成'), findsOneWidget);

      final startTraining = find.text('进行专业声音训练').last;
      await tester.ensureVisible(startTraining);
      await tester.tap(startTraining);
      await tester.pumpAndSettle();
      expect(find.text('开始录音'), findsOneWidget);
      expect(
        wire.requests.where((r) => r.uri.path.endsWith('/quote')),
        isEmpty,
      );
      await tester.tap(find.text('开始录音'));
      await tester.pumpAndSettle();
      expect(find.text('确认专业声音训练'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('开始录音'), findsOneWidget);
      expect(quickFlow.saves, 1);
      expect(
        wire.requests.where((r) => r.uri.path.endsWith('/purchase')),
        isEmpty,
      );

      await tester.tap(find.text('开始录音'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认继续'));
      await tester.pumpAndSettle();
      expect(find.text('开始录音'), findsOneWidget);
      expect(find.text('支付未完成，请重试'), findsOneWidget);
      expect(quickFlow.saves, 1);
      expect(
        wire.requests.where((r) => r.uri.path.endsWith('/purchase')),
        hasLength(1),
      );
    },
  );

  for (final redo in [false, true]) {
    testWidgets(
      'quick price change blocks entry and refreshes selector (redo=$redo)',
      (tester) async {
        final wire = SyntheticAccountApi();
        var publishedPrice = 300;
        wire.beforeResponse = (request) async {
          wire.data = request.uri.path.endsWith('/availability')
              ? {
                  'quickEnabled': true,
                  'professionalEnabled': true,
                  'quickPoints': publishedPrice,
                  'professionalPoints': 700,
                }
              : null;
        };
        await showMethods(
          tester,
          wire,
          useActualEntry: true,
          actualQuickPrice: 400,
          hasClone: redo,
        );
        final action = redo ? '重新克隆声音' : '开始声音克隆';
        await tester.tap(find.text('$action · 300 积分'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(redo ? '确认' : '确认支付'));
        await tester.pumpAndSettle();
        expect(find.text('克隆价格已更新，请返回选择方式后重新确认'), findsOneWidget);
        expect(find.byType(CloneFlowPage), findsNothing);
        expect(
          find.byKey(const ValueKey('clone-reauth-confirm')),
          findsNothing,
        );
        publishedPrice = 400;
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('$action · 400 积分'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'repeat options show current prices and confirm their selected mode',
    (tester) async {
      final wire = SyntheticAccountApi();
      wire.beforeResponse = (request) async {
        wire.data = switch (request.uri.path.split('/').last) {
          'availability' => {
            'quickEnabled': true,
            'professionalEnabled': true,
            'quickPoints': 0,
            'professionalPoints': 0,
          },
          'current' => {
            'trainingId': 'existing-training',
            'modelId': 'different-model-id',
            'status': 'READY',
            'voiceId': 'existing-voice',
            'questionBankId': 'old-bank',
            'version': 'v1',
          },
          'quote' => {
            'quoteId': 'professional-redo',
            'quickPoints': 0,
            'professionalPoints': 0,
            'totalPoints': 0,
            'requiresCertification': false,
            'quoteRevision': 0,
          },
          _ => throw StateError('Unexpected purchase'),
        };
      };
      await showMethods(
        tester,
        wire,
        useActualEntry: true,
        hasClone: true,
        hasSavedRecording: true,
        actualQuickPrice: 0,
      );
      await tester.tap(find.text('重新克隆声音 · 0 积分'));
      await tester.pumpAndSettle();
      expect(find.text('重新进行快速克隆？'), findsOneWidget);
      expect(find.text('确认'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('重新克隆声音 · 0 积分'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('clone-reauth-confirm')), findsNothing);
      expect(find.text('暂时无法获取声音克隆价格，请稍后重试'), findsOneWidget);
      expect(find.byType(CloneFlowPage), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.tap(find.text('专业训练'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重新进行专业训练 · 0 积分'));
      await tester.pumpAndSettle();
      expect(find.text('开始录音'), findsOneWidget);
      expect(
        wire.requests.where((r) => r.uri.path.endsWith('/quote')),
        isEmpty,
      );
      await tester.tap(find.text('开始录音'));
      await tester.pumpAndSettle();
      expect(find.text('确认专业声音训练'), findsOneWidget);
      expect(find.text('确认继续'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('开始录音'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CloneMethodPage), findsOneWidget);
      expect(
        wire.requests.where((item) => item.uri.path.endsWith('/purchase')),
        isEmpty,
      );
    },
  );

  testWidgets('published close falls back to original quick completion', (
    tester,
  ) async {
    final wire = SyntheticAccountApi();
    wire.beforeResponse = (request) async {
      wire.data = request.uri.path.endsWith('/availability')
          ? {
              'quickEnabled': true,
              'professionalEnabled': false,
              'quickPoints': 300,
              'professionalPoints': 700,
            }
          : null;
    };
    CloneMethod? selected;
    await showMethods(tester, wire, onResult: (method) => selected = method);
    expect(selected, CloneMethod.legacyQuick);
    expect(find.text('测试入口'), findsOneWidget);
  });

  for (final professionalEnabled in [true, false]) {
    testWidgets(
      'habits single method routes directly, professional: $professionalEnabled',
      (tester) async {
        final wire = SyntheticAccountApi()
          ..data = {
            'quickEnabled': false,
            'professionalEnabled': professionalEnabled,
            'quickPoints': 300,
            'professionalPoints': 700,
          };
        CloneMethod? selected;
        await showMethods(
          tester,
          wire,
          skipSingleMethodChooser: true,
          onResult: (method) => selected = method,
        );
        expect(
          selected,
          professionalEnabled
              ? CloneMethod.professional
              : CloneMethod.unavailable,
        );
        expect(find.byType(CloneMethodPage), findsNothing);
      },
    );
  }

  testWidgets('habits professional-only flow returns to its originating page', (
    tester,
  ) async {
    final wire = SyntheticAccountApi();
    wire.beforeResponse = (request) async {
      wire.data = request.uri.path.endsWith('/availability')
          ? {
              'quickEnabled': false,
              'professionalEnabled': true,
              'quickPoints': 300,
              'professionalPoints': 700,
            }
          : null;
    };
    await showMethods(
      tester,
      wire,
      useActualEntry: true,
      skipSingleMethodChooser: true,
    );
    expect(find.byType(ProfessionalCloneRoute), findsOneWidget);
    expect(find.byType(CloneMethodPage, skipOffstage: false), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('测试入口'), findsOneWidget);
  });

  testWidgets('failed publication read disables professional choice', (
    tester,
  ) async {
    final wire = SyntheticAccountApi()..status = 503;
    await showMethods(tester, wire);
    expect(find.text('专业训练配置暂时无法读取'), findsOneWidget);
    final option = tester.widget<InkWell>(
      find.byKey(const ValueKey('clone-method-professional')),
    );
    expect(option.onTap, isNull);
    final professionalRequests = wire.requests.where(
      (item) => item.uri.path.contains('/voice-clone/professional/'),
    );
    expect(professionalRequests, isNotEmpty);
    expect(
      professionalRequests.every(
        (item) => item.uri.path.endsWith('/availability'),
      ),
      isTrue,
    );
  });
}
