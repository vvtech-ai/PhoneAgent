import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/network/account_session.dart';
import 'package:phone_agent/app/confirmation_billing_providers.dart';
import 'package:phone_agent/features/apology/domain/apology_voice.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_providers.dart';
import 'package:phone_agent/features/call_models/domain/call_models.dart';
import 'package:phone_agent/features/calls/domain/call_admission.dart';
import 'package:phone_agent/features/calls/domain/confirmation_billing.dart';

import '../../support/call_admission_fixture.dart';
import '../../support/local_storage_channel_fake.dart';
import '../../support/task_pricing_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    installLocalStorageChannelFake();
  });

  test('new model price and frozen balance notice follow publication through real providers', () async {
    final f = TaskPricingFixture('seed');
    await f.open();
    addTearDown(f.close);
    await f.choose('drama');
    f.wallet.balance = 200;
    await f.walletController.refreshBalance();
    final old = await f.quote('drama-card');
    expect(old.firstMinute, 150);
    expect(old.sixSeconds, 15);
    expect(old.availableBalance, 200);
    expect(old.notices(1), ['当前积分预计支持本次通话不足2分钟。']);
    f.models.prices['drama'] = 180;
    f.wallet.balance = 149;
    await f.walletController.refreshBalance();
    final saved = await f.quote('drama-card');
    expect(saved.firstMinute, 150);
    expect(saved.availableBalance, 200);
    expect(saved.notices(1), old.notices(1));
    final next = await f.quote('new-card');
    expect(next.firstMinute, 180);
    expect(next.availableBalance, 149);
    expect(next.notices(1), ['当前积分不足以发起本次通话。请补充积分后再试。']);
    expect((await f.evaluate())?.requiredPoints, 180);
    expect((await f.evaluate())?.kind, CallAdmissionKind.repeatedInsufficient);
    expect(f.modelController.state.catalog?.current?.id, 'seed');
    await f.choose('audio');
    expect((await f.quote('audio-card')).firstMinute, 120);
    expect((await f.quote('audio-card')).sixSeconds, 12);
  });

  test('saved cards survive directory failure; new quote and admission fail without retry', () async {
    final f = TaskPricingFixture('seed');
    await f.open();
    addTearDown(f.close);
    await f.choose('drama');
    final old = await f.quote('saved');
    final reads = f.models.reads;
    f.models.failRead = true;
    f.container.invalidate(
      confirmationBillingProvider(
        ConfirmationBillingRequest('task', ['saved']),
      ),
    );
    expect((await f.quote('saved')).firstMinute, old.firstMinute);
    expect(f.models.reads, reads);
    await expectLater(f.quote('new-failed'), throwsStateError);
    await expectLater(f.evaluate(), throwsStateError);
    expect(f.models.reads, reads + 2);
  });

  test('fresh directory missing price or revoked task cannot fall back to global model', () async {
    for (final missingPrice in [true, false]) {
      final f = TaskPricingFixture('seed');
      await f.open();
      try {
        await f.choose('drama');
        if (missingPrice) {
          f.models.unpriced.add('drama');
        } else {
          f.models.unavailable.add('drama');
        }
        await expectLater(
          f.quote('missing-price'),
          throwsA(ApiFailure.unavailable),
        );
        await expectLater(f.evaluate(), throwsA(ApiFailure.unavailable));
        expect(f.modelController.state.catalog?.current?.id, 'seed');
      } finally {
        f.close();
      }
    }
  });

  test('model change during price read rejects stale capture and allows fresh retry', () async {
    final f = TaskPricingFixture('seed');
    await f.open();
    addTearDown(f.close);
    await f.choose('qwen');
    final response = await f.models.load();
    final pending = Completer<CallModelCatalog>();
    f.models.pendingRead = pending;
    final keepQuote = f.container.listen(
      confirmationBillingProvider(
        ConfirmationBillingRequest('task', ['changed']),
      ),
      (_, __) {},
    );
    addTearDown(keepQuote.close);
    final rejected = expectLater(
      f.quote('changed'),
      throwsA(ApiFailure.unavailable),
    );
    await flushPricingTasks();
    await f.choose('drama');
    pending.complete(response);
    await rejected;
    f.models.pendingRead = null;
    f.container.invalidate(
      confirmationBillingProvider(
        ConfirmationBillingRequest('task', ['changed']),
      ),
    );
    expect((await f.quote('changed')).firstMinute, 150);
  });

  test(
    'account invalidation during price read cannot save a snapshot',
    () async {
      final f = TaskPricingFixture('seed');
      await f.open();
      addTearDown(f.close);
      await f.choose('qwen');
      final response = await f.models.load();
      final pending = Completer<CallModelCatalog>();
      f.models.pendingRead = pending;
      final keepQuote = f.container.listen(
        confirmationBillingProvider(
          ConfirmationBillingRequest('task', ['signed-out']),
        ),
        (_, __) {},
      );
      addTearDown(keepQuote.close);
      final rejected = expectLater(
        f.quote('signed-out'),
        throwsA(anyOf(ApiFailure.sessionChanged, isA<StateError>())),
      );
      await flushPricingTasks();
      await f.container.read(sessionControllerProvider.notifier).signOut();
      pending.complete(response);
      await rejected;
      final keys = await const FlutterSecureStorage().readAll();
      expect(
        keys.keys.where((k) => k.contains('confirmation-billing')),
        isEmpty,
      );
    },
  );

  test(
    'task Qwen quote and admission use 100 while global Seeduplex stays 110',
    () async {
      final f = TaskPricingFixture('seed');
      await f.open();
      addTearDown(f.close);
      await f.choose('qwen');
      final quote = await f.quote('confirmation');
      expect(quote.modelTitle, 'QwenOmniPlus');
      expect(quote.firstMinute, 100);
      final decision = await f.evaluate();
      expect(decision?.kind, CallAdmissionKind.allow);
      expect(decision?.requiredPoints, 100);
      final confirmed = f.controller.apology!.command(
        callRequest(session: 'task').command('synthetic', 'confirm', 'trace'),
      );
      expect(confirmed.callVoiceSelection?['modelId'], 'qwen');
      expect(
        confirmed.actionPayload?['callVoiceSelection'],
        confirmed.callVoiceSelection,
      );
      expect(f.modelController.state.catalog?.current?.id, 'seed');
    },
  );

  test(
    'task Seeduplex blocks at 105 even while global Qwen would allow',
    () async {
      final f = TaskPricingFixture('qwen');
      await f.open();
      addTearDown(f.close);
      await f.choose('seed');
      expect((await f.quote('confirmation')).firstMinute, 110);
      final decision = await f.evaluate();
      expect(decision?.kind, CallAdmissionKind.firstInsufficient);
      expect(decision?.requiredPoints, 110);
      expect(f.modelController.state.catalog?.current?.id, 'qwen');
    },
  );

  test(
    'restored pinned task model is read after binding and before quote',
    () async {
      final f = TaskPricingFixture('seed', restore: true);
      await f.open();
      addTearDown(f.close);
      expect(f.controller.apology!.voice.modelId, 'qwen');
      expect((await f.quote('restored')).firstMinute, 100);
      expect((await f.evaluate())?.kind, CallAdmissionKind.allow);
    },
  );

  test('saved quote stays fixed while new quote and refreshed admission follow task', () async {
    final f = TaskPricingFixture('seed');
    await f.open();
    addTearDown(f.close);
    await f.choose('qwen');
    expect((await f.quote('old')).firstMinute, 100);
    f.controller.apology!.voice.modelChanged('seed');
    await flushPricingTasks();
    f.container.invalidate(
      confirmationBillingProvider(ConfirmationBillingRequest('task', ['old'])),
    );
    expect((await f.quote('old')).firstMinute, 100);
    expect((await f.quote('new')).firstMinute, 110);
    f.wallet.balance = 115;
    final reads = f.wallet.reads;
    final decision = await f.evaluate();
    expect(decision?.kind, CallAdmissionKind.allow);
    expect(decision?.balance, 115);
    expect(f.wallet.reads, reads + 1);
  });

  test('pending switch and stale voice result cannot admit a call', () async {
    final f = TaskPricingFixture('qwen');
    await f.open();
    addTearDown(f.close);
    await f.choose('seed');
    final stale = Completer<List<ApologyVoice>>();
    f.voices.pending = stale;
    f.controller.apology!.voice.modelChanged('qwen');
    expect(f.admission.modelReady, isFalse);
    await expectLater(f.evaluate(), throwsStateError);
    final current = Completer<List<ApologyVoice>>();
    f.voices.pending = current;
    f.controller.apology!.voice.modelChanged('seed');
    stale.complete(const [
      ApologyVoice('qwen', 'QwenOmniPlus', 'stale', active: true),
    ]);
    await flushPricingTasks();
    expect(f.admission.modelReady, isFalse);
    current.complete(const [
      ApologyVoice('seed', 'Seeduplex', 'current', active: true),
    ]);
    await flushPricingTasks();
    expect(f.admission.modelReady, isTrue);
    expect((await f.evaluate())?.requiredPoints, 110);
  });

  test(
    'unavailable task model cannot be replaced by global admission',
    () async {
      final f = TaskPricingFixture('seed');
      await f.open();
      addTearDown(f.close);
      await f.choose('qwen');
      f.voices.pending = Completer<List<ApologyVoice>>();
      f.models.unavailable.add('qwen');
      await f.modelController.load();
      expect(f.admission.modelReady, isFalse);
      await expectLater(f.evaluate(), throwsStateError);
      f.voices.pending!.complete(const []);
      await flushPricingTasks();
    },
  );

  test('ordinary task still quotes and admits with global selection', () async {
    final f = TaskPricingFixture('seed', apology: false);
    await f.open();
    addTearDown(f.close);
    expect((await f.quote('ordinary')).firstMinute, 110);
    expect((await f.evaluate())?.kind, CallAdmissionKind.firstInsufficient);
  });
}
