import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/apology_voice_providers.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/call_admission_providers.dart';
import 'package:phone_agent/app/confirmation_billing_providers.dart';
import 'package:phone_agent/app/points_providers.dart';
import 'package:phone_agent/features/apology/domain/apology_voice.dart';
import 'package:phone_agent/features/apology/presentation/controller/apology_conversation_binding.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_providers.dart';
import 'package:phone_agent/features/call_models/domain/call_models.dart';
import 'package:phone_agent/features/call_models/domain/call_model_price.dart';
import 'package:phone_agent/features/call_models/presentation/controller/call_model_controller.dart';
import 'package:phone_agent/features/calls/domain/call_admission.dart';
import 'package:phone_agent/features/calls/domain/call_admission_service.dart';
import 'package:phone_agent/features/calls/domain/confirmation_billing.dart';
import 'package:phone_agent/features/conversation/domain/history/conversation_history.dart';
import 'package:phone_agent/features/conversation/presentation/controller/conversation_controller.dart';
import 'package:phone_agent/features/conversation/presentation/controller/conversation_state.dart';
import 'package:phone_agent/features/points/domain/points_wallet.dart';
import 'package:phone_agent/features/points/presentation/controller/points_wallet_controller.dart';

import '../../tool/previews/shell_conversation_fakes.dart';
import 'call_admission_fixture.dart';

import 'synthetic_account_api.dart';

class PricingModels implements CallModelRepository {
  PricingModels(this.active);
  String active;
  final unavailable = <String>{};
  final prices = {'seed': 110, 'qwen': 100, 'drama': 150, 'audio': 120};
  final unpriced = <String>{};
  bool failRead = false;
  int reads = 0;
  Completer<CallModelCatalog>? pendingRead;
  @override
  Future<CallModelCatalog> load() async {
    reads++;
    if (failRead) throw StateError('synthetic directory failure');
    if (pendingRead != null) return pendingRead!.future;
    return CallModelCatalog(active, [
      for (final (id, title) in [
        ('seed', 'Seeduplex'),
        ('qwen', 'QwenOmniPlus'),
        ('drama', 'FishAudioDrama3'),
        ('audio', 'Qwen Audio 3.1'),
      ])
        CallModel(
          id: id,
          name: title,
          description: '',
          available: !unavailable.contains(id),
          active: active == id,
          price: unpriced.contains(id)
              ? null
              : CallModelPrice(
                  firstMinutePoints: prices[id]!,
                  firstPeriodDurationMs: 60000,
                  blockDurationSeconds: 6,
                  blockPoints: prices[id]! ~/ 10,
                ),
        ),
    ]);
  }

  @override
  Future<CallModelCatalog> select(String provider) async {
    active = provider;
    return load();
  }

  @override
  Future<CallVoiceCatalog> loadVoices(String provider) async =>
      const CallVoiceCatalog('', '', []);
  @override
  Future<CallVoiceCatalog> selectVoice(String provider, String voice) =>
      loadVoices(provider);
}

class PricingWallet implements PointsWalletRepository {
  int balance = 105, reads = 0;
  Completer<PointsAccount>? pendingBalance;
  @override
  Future<PointsAccount> account() async {
    reads++;
    if (pendingBalance != null) return pendingBalance!.future;
    return PointsAccount(
      totalBalance: balance,
      availableBalance: balance,
      heldBalance: 0,
      updatedAt: 'synthetic',
    );
  }

  @override
  Future<PointsLedgerPage> ledger(int page, {int size = 20}) async =>
      const PointsLedgerPage(
        items: [],
        page: 0,
        size: 20,
        totalElements: 0,
        totalPages: 0,
      );
}

class PricingVoices implements ApologyVoicePort {
  Completer<List<ApologyVoice>>? pending;
  @override
  Future<List<ApologyVoice>> voices() async =>
      pending?.future ??
      const [
        ApologyVoice('seed', 'Seeduplex', 'asset-seed', active: true),
        ApologyVoice('qwen', 'QwenOmniPlus', 'asset-qwen', active: true),
        ApologyVoice('drama', 'FishAudioDrama3', 'asset-drama', active: true),
        ApologyVoice('audio', 'Qwen Audio 3.1', 'asset-audio', active: true),
      ];
  @override
  Future<void> confirmCandidate(ApologyVoice voice) async {}
}

class _PinnedHistory extends OfflineHistory {
  @override
  Future<RestoredConversation> restore(String sessionId) async {
    final prior = await super.restore(sessionId);
    return RestoredConversation(
      ConversationDetail(
        sessionId: sessionId,
        title: 'Synthetic apology',
        status: 'ACTIVE',
        pinnedSkillId: 'apology_master',
        taskCallModelId: 'qwen',
      ),
      ledger: prior.ledger,
    );
  }
}

Future<void> flushPricingTasks() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class TaskPricingFixture {
  TaskPricingFixture(String global, {bool restore = false, bool apology = true})
    : models = PricingModels(global),
      entry = ConversationEntry(
        sessionId: 'task',
        skillId: apology ? 'apology_master' : 'restaurant',
        restore: restore,
      ) {
    modelController = CallModelController(models);
    walletController = PointsWalletController(wallet);
    container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(OfflineSessionStore()),
        accountApiProvider.overrideWithValue(wire.api),
        callModelControllerProvider.overrideWith((ref) => modelController),
        callModelRepositoryProvider.overrideWithValue(models),
        pointsWalletControllerProvider.overrideWith((ref) => walletController),
        apologyVoicePortProvider.overrideWithValue(voices),
      ],
    );
    binding = Provider<void>((ref) => bindApologyModelChanges(ref, controller));
    dependencies = Provider((ref) => apologyVoiceDependencies(ref));
  }
  final PricingModels models;
  final ConversationEntry entry;
  final wallet = PricingWallet(),
      voices = PricingVoices(),
      wire = SyntheticAccountApi();
  late final ProviderContainer container;
  late final CallModelController modelController;
  late final PointsWalletController walletController;
  late final Provider<void> binding;
  late final Provider<ApologyVoiceDependencies> dependencies;
  late final ConversationController controller;
  late final CallAdmissionService admission;
  late final ProviderSubscription<CallAdmissionService> keep;
  Future<void> open() async {
    await container.read(sessionControllerProvider.notifier).restore();
    await modelController.load();
    await walletController.refreshBalance();
    keep = container.listen(callAdmissionProvider(entry.sessionId), (_, __) {});
    admission = keep.read();
    controller = ConversationController(
      entry: entry,
      accountId: 'synthetic',
      gateway: OfflineAgent(),
      history: _PinnedHistory(),
      apologyVoice: container.read(dependencies),
    );
    container.read(binding);
    if (entry.restore) await controller.restore();
    await flushPricingTasks();
  }

  Future<void> choose(String model) async {
    final voice = controller.apology!.voice;
    voice.restore(models.active);
    voice.modelChanged(model);
    await flushPricingTasks();
    expect(voice.blocked, isFalse);
  }

  Future<ConfirmationBillingSnapshot> quote(String alias) => container.read(
    confirmationBillingProvider(
      ConfirmationBillingRequest(entry.sessionId, [alias]),
    ).future,
  );
  Future<CallAdmissionDecision?> evaluate() => admission.evaluate(
    callRequest(session: entry.sessionId),
    priorRequests: const [],
    isCurrent: () => controller.isOpen,
  );
  void close() {
    keep.close();
    controller.dispose();
    container.dispose();
    wire.api.close();
  }
}
