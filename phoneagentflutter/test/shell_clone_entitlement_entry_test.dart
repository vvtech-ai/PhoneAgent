import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/chat_clone_providers.dart';
import 'package:phone_agent/features/call_models/domain/call_models.dart';
import 'package:phone_agent/features/call_models/presentation/pages/call_voices_page.dart';
import 'package:phone_agent/features/commerce/domain/commerce_catalog.dart';
import 'package:phone_agent/features/commerce/presentation/pages/membership_route.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/clone_flow_page.dart';
import 'package:phone_agent/features/voice_clone/presentation/pages/clone_method_page.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/clone_creation_sheet.dart';

import '../tool/previews/shell_catalog_fakes.dart';
import '../tool/previews/shell_preview.dart';
import 'features/commerce/fake_commerce_repository.dart';
import 'support/pump_ui_transitions.dart';
import 'support/synthetic_account_api.dart';

class _NoClone extends FakeCommerceRepository {
  @override
  Future<MembershipCurrent> membership() async => const MembershipCurrent(
    level: 'FREE',
    entitlementVersionId: 1,
    benefits: {
      'cloneEntitlements': {'enabled': false},
    },
    terms: [],
  );
}

const _ordinaryModel = 'QWEN_OMNI_PLUS';
const _professionalModel = 'DOUBAO_SEEDUPLEX_3_0';

class _TrainingModels extends FakeCallModelRepository {
  Completer<CallModelCatalog>? pendingCatalog;

  @override
  Future<CallModelCatalog> load() => pendingCatalog?.future ?? super.load();

  @override
  CallModelCatalog get catalog => CallModelCatalog(provider, [
    for (final model in super.catalog.models) model,
    CallModel(
      id: _professionalModel,
      name: 'Seeduplex V3',
      description: '',
      available: true,
      active: provider == _professionalModel,
      supportsVoiceClone: true,
      supportsProfessionalVoiceClone: true,
    ),
  ]);
}

void main() {
  for (final (active, target, professionalEnabled, delayCatalog) in [
    (_professionalModel, _ordinaryModel, true, false),
    (_ordinaryModel, _professionalModel, true, false),
    (_ordinaryModel, _professionalModel, false, false),
    (_ordinaryModel, _professionalModel, true, true),
  ]) {
    testWidgets(
      'clone picker with active $active, target $target, published training $professionalEnabled, delayed catalog $delayCatalog',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final models = _TrainingModels()..provider = active;
        final wire = SyntheticAccountApi();
        wire.beforeResponse = (request) async {
          wire.data = request.uri.path.endsWith('/availability')
              ? {
                  'quickEnabled': true,
                  'professionalEnabled': professionalEnabled,
                  'quickPoints': 900,
                  'professionalPoints': 700,
                }
              : null;
        };

        await tester.pumpWidget(
          MaterialApp(
            home: ShellPreviewPage(
              commerce: FakeCommerceRepository(),
              modelRepository: models,
              accountApi: wire.api,
            ),
          ),
        );
        Future<void> settle() async {
          if (models.pendingCatalog == null) {
            await tester.pumpUntilUiSettled();
            return;
          }
          for (var frame = 0; frame < 5; frame++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }

        Future<void> tap(Finder finder) async {
          await settle();
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await settle();
        }

        final entry = find.byKey(const ValueKey('model-create-clone'));
        final picker = find.text('选择声音克隆模型');
        final availabilityRequests = wire.requests.where(
          (request) => request.uri.path.endsWith('/availability'),
        );
        await tap(find.byKey(const ValueKey('tab-3')));
        if (delayCatalog) models.pendingCatalog = Completer<CallModelCatalog>();
        await tap(find.byKey(const ValueKey('settings-models')));
        await tap(entry);
        expect(picker, findsOneWidget);
        expect(find.byType(CloneMethodPage), findsNothing);
        expect(availabilityRequests, isEmpty);

        await tester.binding.handlePopRoute();
        await settle();
        expect(picker, findsNothing);
        expect(entry, findsOneWidget);

        final entryPosition = tester.getCenter(entry);
        await tester.tapAt(entryPosition);
        await tester.tapAt(entryPosition);
        await settle();
        expect(picker, findsOneWidget);
        final row = find.byKey(ValueKey('clone-create-$target'));
        final rowPosition = tester.getCenter(row);
        await tester.tapAt(rowPosition);
        await tester.tapAt(rowPosition);
        await tester.pump();
        expect(find.byType(CloneMethodPage), findsNothing);
        expect(availabilityRequests, isEmpty);
        if (delayCatalog) {
          expect(picker, findsOneWidget);
          models.pendingCatalog!.complete(models.catalog);
          models.pendingCatalog = null;
        }
        await settle();
        expect(
          find.byType(CloneCreationSheet, skipOffstage: false),
          findsNothing,
        );
        if (target == _professionalModel && professionalEnabled) {
          final methodPage = tester.widget<CloneMethodPage>(
            find.byType(CloneMethodPage),
          );
          expect(methodPage.model.id, target);
        } else {
          final flow = tester.widget<CloneFlowPage>(find.byType(CloneFlowPage));
          expect(flow.controller.launch.model.id, target);
          expect(find.byType(CloneMethodPage), findsNothing);
        }
        expect(
          availabilityRequests,
          hasLength(target == _professionalModel ? 1 : 0),
        );

        await tester.binding.handlePopRoute();
        await settle();
        expect(entry, findsOneWidget);
        expect(picker, findsNothing);
        expect(models.provider, active);
        expect(models.saves, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('voice sheet switches from method chooser to standalone training', (
    tester,
  ) async {
    final models = _TrainingModels()..provider = _professionalModel;
    final wire = SyntheticAccountApi();
    Completer<Object?>? pendingTraining;
    wire.beforeResponse = (request) async {
      final path = request.uri.path;
      if (path.endsWith('/availability')) {
        wire.data = {
          'quickEnabled': true,
          'professionalEnabled': true,
          'quickPoints': 900,
          'professionalPoints': 700,
        };
      } else {
        wire.data = path.endsWith('/trainings/current')
            ? await pendingTraining?.future
            : null;
      }
    };
    await tester.pumpWidget(
      MaterialApp(
        home: ShellPreviewPage(
          commerce: FakeCommerceRepository(),
          modelRepository: models,
          accountApi: wire.api,
        ),
      ),
    );

    Future<void> tap(Finder finder) async {
      await tester.pumpUntilUiSettled();
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpUntilUiSettled();
    }

    final voices = find.byKey(const ValueKey('voices-$_professionalModel'));
    final clone = find.byKey(const ValueKey('voice-create-clone'));
    final training = find.widgetWithText(TextButton, '专业声音训练');
    await tap(find.byKey(const ValueKey('tab-3')));
    await tap(find.byKey(const ValueKey('settings-models')));
    await tap(voices);
    expect(training, findsNothing);
    await tap(clone);
    final methodPage = tester.widget<CloneMethodPage>(
      find.byType(CloneMethodPage),
    );
    expect(methodPage.model.id, _professionalModel);

    await tester.binding.handlePopRoute();
    models.cloneAssets.add(_professionalModel);
    pendingTraining = Completer<Object?>();
    await tap(voices);
    expect(clone, findsNothing);
    expect(training, findsOneWidget);

    final ready = {
      'trainingId': 'training-1',
      'modelId': _professionalModel,
      'status': 'READY',
      'voiceId': 'voice-1',
      'questionBankId': 'bank-1',
      'version': 'rev-1',
    };
    pendingTraining.complete(ready);
    await tester.pumpUntilUiSettled();
    expect(training, findsNothing);

    final scope = ProviderScope.containerOf(
      tester.element(find.byType(CallVoicesPage)),
    );
    pendingTraining = Completer<Object?>();
    scope.invalidate(currentProfessionalTrainingProvider(_professionalModel));
    await tester.pumpUntilUiSettled();
    expect(training, findsNothing);
    pendingTraining.complete(ready);
    await tester.pumpUntilUiSettled();
    expect(tester.takeException(), isNull);
  });

  for (final sheet in [false, true]) {
    testWidgets(
      'actual shell clone button denies current rights: sheet=$sheet',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: ShellPreviewPage(
              commerce: _NoClone(),
              modelRepository: sheet
                  ? null
                  : (_TrainingModels()..provider = _professionalModel),
            ),
          ),
        );
        Future<void> tap(Finder finder) async {
          await tester.pumpUntilUiSettled();
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await tester.pumpUntilUiSettled();
        }

        await tap(find.byKey(const ValueKey('tab-3')));
        await tap(find.byKey(const ValueKey('settings-models')));
        if (sheet) {
          await tap(find.byKey(const ValueKey('voices-QWEN_OMNI_PLUS')));
        }
        await tap(
          find.byKey(
            ValueKey(sheet ? 'voice-create-clone' : 'model-create-clone'),
          ),
        );
        expect(find.text('暂无声音克隆权益'), findsOneWidget);
        expect(find.text('选择声音克隆模型'), findsNothing);
        expect(find.byType(CloneFlowPage), findsNothing);
        if (sheet) {
          await tap(find.text('查看会员权益'));
          expect(find.byType(MembershipRoute), findsOneWidget);
        } else {
          await tap(find.text('取消'));
          expect(
            find.byKey(const ValueKey('model-create-clone')),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
