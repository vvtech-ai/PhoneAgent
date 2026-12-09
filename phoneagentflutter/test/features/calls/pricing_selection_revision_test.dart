import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/network/account_session.dart';
import 'package:phone_agent/app/confirmation_billing_providers.dart';
import 'package:phone_agent/features/points/domain/points_wallet.dart';

import 'package:phone_agent/features/call_models/domain/call_models.dart';

import 'package:phone_agent/features/calls/domain/confirmation_billing.dart';

import '../../support/local_storage_channel_fake.dart';
import '../../support/task_pricing_fixture.dart';

void main() {
  test(
    'independent review rejects ABA while refreshing execution balance',
    () async {
      final f = TaskPricingFixture('seed');
      await f.open();
      addTearDown(f.close);
      await f.choose('seed');
      final pending = Completer<PointsAccount>();
      f.wallet.pendingBalance = pending;
      final result = expectLater(f.evaluate(), throwsStateError);
      await flushPricingTasks();
      await f.choose('drama');
      f.controller.apology!.voice.modelChanged('seed');
      await flushPricingTasks();
      expect(f.controller.apology!.voice.modelId, 'seed');
      pending.complete(
        const PointsAccount(
          totalBalance: 1000,
          availableBalance: 1000,
          heldBalance: 0,
          updatedAt: 'independent',
        ),
      );
      await result;
    },
  );
  test(
    'independent review rejects ABA model selection old quote response',
    () async {
      final f = TaskPricingFixture('seed');
      await f.open();
      addTearDown(f.close);
      await f.choose('seed');
      final response = await f.models.load();
      final pending = Completer<CallModelCatalog>();
      f.models.pendingRead = pending;
      final keepQuote = f.container.listen(
        confirmationBillingProvider(
          ConfirmationBillingRequest('task', ['independent-aba-card']),
        ),
        (_, __) {},
      );
      addTearDown(keepQuote.close);
      final result = expectLater(
        f.quote('independent-aba-card'),
        throwsA(ApiFailure.unavailable),
      );
      await flushPricingTasks();
      await f.choose('drama');
      f.controller.apology!.voice.modelChanged('seed');
      await flushPricingTasks();
      expect(f.controller.apology!.voice.modelId, 'seed');
      pending.complete(response);
      await result;
    },
  );
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    installLocalStorageChannelFake();
  });
}
