import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/apple_cancellation_outbox_provider.dart';
import 'package:phone_agent/app/apple_transaction_providers.dart';
import 'package:phone_agent/app/app_providers.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/commerce_providers.dart';
import 'package:phone_agent/core/config/app_config.dart';
import 'package:phone_agent/features/commerce/domain/payment_launcher.dart';
import '../../../tool/previews/commerce_preview_ports.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'synthetic commerce isolates real recovery on $platform',
      (tester) async {
        final container = ProviderContainer(
          overrides: [
            // Even a configured environment must not escape the preview ports.
            appConfigProvider.overrideWithValue(
              AppConfig.parse(
                environment: 'test',
                apiBaseUrl: 'https://synthetic.invalid/',
              ),
            ),
            loginEpochProvider.overrideWithValue(1),
            commerceDiagnosticsProvider.overrideWithValue(null),
            ...commercePreviewOverrides(),
          ],
        );
        final subscription = container.listen(
          purchaseControllerProvider,
          (_, __) {},
        );
        try {
          expect(container.read(appleCancellationOutboxProvider), isNull);
          expect(container.read(applePaymentAttemptStoreProvider), isNull);
          expect(container.read(iosPaymentRuntimeProvider), isNull);
          expect(container.read(appleTransactionCoordinatorProvider), isNull);
          final launcher = container.read(paymentLauncherProvider);
          expect(await launcher.available(), isFalse);
          expect(await launcher.restore(), isEmpty);
          await expectLater(
            launcher.launch(
              PaymentMaterial(
                channel: platform == TargetPlatform.iOS
                    ? 'APPLE_IAP'
                    : 'ALIPAY',
                orderNo: 'synthetic',
                expiresAt: DateTime(2099),
                parameters: const {},
              ),
            ),
            throwsA(isA<PaymentUnavailable>()),
          );
          await tester.pumpAndSettle();
          final controller = container.read(
            purchaseControllerProvider.notifier,
          );
          expect(controller.launcher, same(launcher));
          expect(
            controller.paymentChannel,
            platform == TargetPlatform.iOS ? 'APPLE_IAP' : 'ALIPAY',
          );
          expect(controller.snapshot.busy, isFalse);
          expect(controller.snapshot.order, isNull);
        } finally {
          subscription.close();
          container.dispose();
          await tester.pumpAndSettle();
        }
      },
      variant: TargetPlatformVariant({platform}),
    );
  }
}
