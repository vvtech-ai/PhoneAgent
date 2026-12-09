import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/auth/domain/auth_gateway.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_controller.dart';
import 'package:phone_agent/features/auth/presentation/pages/auth_page.dart';
import 'package:phone_agent/features/invite/domain/invite.dart';
import 'package:phone_agent/features/invite/domain/invite_store.dart';
import 'package:phone_agent/features/invite/presentation/controller/pending_invite_controller.dart';

void main() {
  test('link prefill is separate from the confirmed code', () async {
    final controller = PendingInviteController(
      MemoryInviteStore(),
      separateCandidate: true,
    );
    await controller.edit('VALID');
    await controller.receive('ABCD');
    controller.continueLogin(prompt: true);
    expect(controller.state.code, 'VALID');
    expect(controller.state.candidate, 'ABCD');
    expect(controller.state.prompt, isTrue);
    await controller.discardCandidate(controller.state.entryId);
    expect(controller.state.code, 'VALID');
    expect(controller.state.prompt, isFalse);
    controller.dispose();
  });

  test(
    'an ambiguous registration restores the same operation after restart',
    () async {
      final store = MemoryInviteStore();
      final first = PendingInviteController(store, separateCandidate: true);
      await first.edit('ABCD', referral: true);
      final id = await first.begin(
        '13800138000',
        'ABCD',
        requireResolution: true,
      );
      first.dispose();

      final restored = PendingInviteController(store, separateCandidate: true);
      await restored.initialize();
      expect(restored.state.retryRequired, isTrue);
      await expectLater(restored.edit(''), throwsA(isA<InviteFailure>()));
      expect(
        await restored.begin('13800138000', 'ABCD', requireResolution: true),
        id,
      );
      await restored.failed('INVITE_EXPIRED');
      await restored.edit('');
      expect(restored.state.code, isEmpty);
      restored.dispose();
    },
  );

  testWidgets('welcome continuation opens once and invalid code is retained', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AuthPage(
          state: const AuthState(),
          actions: AuthActions(
            phone: (_) {},
            code: (_) {},
            invite: (_) {},
            sendCode: () {},
            submit: () {},
            back: () {},
          ),
          inviteEntryId: 7,
          inviteCandidate: 'ABCD',
          promptInvite: true,
          confirmInvite: (code, referral, entry) async {
            expect(code, 'ABCD');
            expect(referral, isTrue);
            expect(entry, 7);
            if (++attempts == 1) throw AuthFailure.invalidInvite;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('填写邀请码'), findsOneWidget);
    expect(find.text('ABCD'), findsOneWidget);
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(find.text('ABCD'), findsOneWidget);
    expect(find.text('邀请码无效或已失效，请检查后重试'), findsOneWidget);
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(find.text('填写邀请码'), findsNothing);
    expect(attempts, 2);
  });
}
