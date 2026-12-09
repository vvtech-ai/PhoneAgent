import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/app_providers.dart';
import 'package:phone_agent/app/diagnostics_providers.dart';
import 'package:phone_agent/app/invite_registration_providers.dart';
import 'package:phone_agent/app/support_feedback_providers.dart';
import 'package:phone_agent/core/config/app_config.dart';
import 'package:phone_agent/core/design/auth_tokens.dart';
import 'package:phone_agent/core/diagnostics/device_environment.dart';
import 'package:phone_agent/core/diagnostics/diagnostic_event.dart';
import 'package:phone_agent/core/diagnostics/diagnostic_journal.dart';
import 'package:phone_agent/features/app_logs/data/device_environment_channel.dart';
import 'package:phone_agent/features/auth/domain/auth_gateway.dart';
import 'package:phone_agent/features/auth/domain/auth_session.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_providers.dart';
import 'package:phone_agent/features/auth/presentation/controller/session_controller.dart';
import 'package:phone_agent/features/auth/presentation/pages/auth_route.dart';
import 'package:phone_agent/features/invite/domain/invite_store.dart';
import 'package:phone_agent/features/support_feedback/presentation/feedback_route.dart';

import '../auth/auth_controller_test.dart' show TestGateway;

void main() {
  testWidgets(
    'feedback opens while signed out and returns to the same login form',
    (tester) async {
      final gateway = _OptionalInviteGateway();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      tester.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(gateway),
            sessionStoreProvider.overrideWithValue(_EmptyStore()),
            inviteStoreProvider.overrideWithValue(MemoryInviteStore()),
          ],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.45)),
              child: child!,
            ),
            home: const AuthRoute(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final phone = find.byKey(const ValueKey('loginPhone'));
      final feedback = find.byKey(const ValueKey('loginFeedbackEntry'));
      expect(feedback.hitTestable(), findsOneWidget);
      expect(
        DefaultTextStyle.of(tester.element(find.text('反馈'))).style.color,
        AuthTokens.secondary,
      );
      final feedbackBounds = tester.getRect(feedback);
      final android =
          Theme.of(tester.element(feedback)).platform == TargetPlatform.android;
      expect(feedbackBounds.bottom, android ? 590 : 606);
      await tester.tap(feedback);
      await tester.pumpAndSettle();
      expect(find.byType(FeedbackRoute), findsOneWidget);
      expect(find.text('问题反馈'), findsOneWidget);
      expect(find.text('0/2000'), findsOneWidget);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(feedback));
      await container.read(pendingInviteProvider.notifier).edit('GOOD');
      await tester.pumpAndSettle();
      expect(find.text('邀请码'), findsOneWidget);
      await tester.ensureVisible(phone);
      await tester.enterText(phone, '13800000000');
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      tester.view.padding = const FakeViewPadding();
      await tester.pumpAndSettle();
      expect(tester.getRect(feedback), feedbackBounds);
      expect(feedback.hitTestable(), findsNothing);
      final code = find.byKey(const ValueKey('loginCode'));
      await tester.ensureVisible(code);
      await tester.pumpAndSettle();
      expect(code.hitTestable(), findsOneWidget);
      tester.view.resetViewInsets();
      tester.view.padding = const FakeViewPadding(bottom: 34);
      await tester.pumpAndSettle();
      expect(tester.getRect(feedback), feedbackBounds);
      expect(feedback.hitTestable(), findsOneWidget);
      await tester.tap(feedback);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(phone).controller!.text, '13800000000');
      expect(find.text('邀请码'), findsOneWidget);
      expect(gateway.sends, 0);
      final inviteEntry = find.byKey(const ValueKey('optionalInviteEntry'));
      final inviteInput = find.byKey(const ValueKey('optionalInviteInput'));
      await tester.tap(inviteEntry);
      await tester.pumpAndSettle();
      expect(find.text('移除邀请码'), findsNothing);
      await tester.enterText(inviteInput, '');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(container.read(pendingInviteProvider).code, 'GOOD');
      await tester.tap(inviteEntry);
      await tester.pumpAndSettle();
      await tester.enterText(inviteInput, ' ');
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(container.read(pendingInviteProvider).code, isEmpty);
      expect(find.text('邀请码'), findsOneWidget);
      expect(gateway.submissions, isEmpty);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('login closes the guest form and only opens the guest journal', (
    tester,
  ) async {
    final session = SessionController(_EmptyStore());
    await session.restore();
    final scopes = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionControllerProvider.overrideWith((_) => session),
          appConfigProvider.overrideWithValue(
            AppConfig.parse(
              environment: 'dev',
              apiBaseUrl: 'https://example.test',
            ),
          ),
          diagnosticJournalFactoryProvider.overrideWithValue((scope) {
            scopes.add(scope);
            return DiagnosticJournal(_MemoryDiagnosticStore());
          }),
          deviceEnvironmentSourceProvider.overrideWithValue(
            const _DeviceEnvironmentFixture(),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => const FeedbackRoute.guest(),
                  ),
                ),
                child: const Text('反馈'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('反馈'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('feedback-description')),
      '游客反馈草稿',
    );
    expect(scopes, ['dev|https://example.test|signed-out']);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(FeedbackRoute)),
    );
    final journal = container.read(diagnosticJournalProvider);
    final controller = container.read(guestSupportFeedbackProvider.notifier);
    final operations = [
      DiagnosticOperation.authLogin,
      DiagnosticOperation.androidMainUnhandled,
      DiagnosticOperation.androidBackgroundUnhandled,
      DiagnosticOperation.iosNativeCrash,
      DiagnosticOperation.iosIdentityTrace,
      DiagnosticOperation.authSendCode,
    ];
    for (final operation in operations) {
      journal.record(
        DiagnosticEvent(operation: operation, result: DiagnosticResult.failed),
      );
    }
    await journal.flush();
    final bundle = await controller.logs.prepare();
    expect(bundle.count, 2);
    expect(bundle.watermark, 1);
    await controller.logs.acknowledge(bundle);
    expect(
      (await journal.snapshot()).events.map((event) => event.operation),
      operations.skip(1),
    );
    await session.accept(
      const LoginOutcome(
        accountId: 'account-fixture',
        phone: '13800000000',
        accessToken: 'public-fixture-token',
        inviteRequired: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FeedbackRoute), findsNothing);
    expect(scopes, ['dev|https://example.test|signed-out']);
    expect(tester.takeException(), isNull);
  });
}

class _OptionalInviteGateway extends TestGateway
    implements OptionalInviteAuthGateway {
  @override
  Future<bool> validateInvite(
    String code, {
    required bool fromReferral,
  }) async => false;
}

class _DeviceEnvironmentFixture extends DeviceEnvironmentChannel {
  const _DeviceEnvironmentFixture();

  @override
  Future<DeviceEnvironment> read() async => const DeviceEnvironment(
    appVersion: '1.0.0',
    appBuild: 1,
    osName: 'Android',
    osVersion: '16',
    brand: 'fixture',
    manufacturer: 'fixture',
    model: 'fixture',
    hardwareModel: 'fixture',
    apiLevel: 36,
  );
}

class _MemoryDiagnosticStore implements DiagnosticStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
}

class _EmptyStore implements SessionStore {
  @override
  Future<AuthSession?> read() async => null;
  @override
  Future<void> write(AuthSession session) async {}
  @override
  Future<void> clear() async {}
}
