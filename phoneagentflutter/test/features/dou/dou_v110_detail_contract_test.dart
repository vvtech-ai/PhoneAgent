import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/memory_providers.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/native_page_background.dart';
import 'package:phone_agent/core/design/native_page_header.dart';
import 'package:phone_agent/core/design/native_business_dialog.dart';
import 'package:phone_agent/features/account_cancellation/presentation/cancellation_controller.dart';
import 'package:phone_agent/features/account_cancellation/presentation/cancellation_verification_page.dart';
import 'package:phone_agent/features/auth/presentation/widgets/auth_widgets.dart';
import 'package:phone_agent/features/commerce/domain/commerce_catalog.dart';
import 'package:phone_agent/features/commerce/domain/payment_launcher.dart';
import 'package:phone_agent/features/commerce/presentation/controller/catalog_controller.dart';
import 'package:phone_agent/features/commerce/presentation/pages/membership_page.dart';
import 'package:phone_agent/features/commerce/presentation/pages/points_purchase_page.dart';
import 'package:phone_agent/features/commerce/presentation/widgets/commerce_support_contact.dart';
import 'package:phone_agent/features/commerce/presentation/widgets/membership_balance_card.dart';
import 'package:phone_agent/features/memory/domain/account_memory.dart';
import 'package:phone_agent/features/memory/domain/memory_skill_selection.dart';
import 'package:phone_agent/features/memory/presentation/pages/memory_editor_page.dart';
import 'package:phone_agent/features/memory/presentation/pages/memory_settings_page.dart';
import 'package:phone_agent/features/memory/presentation/widgets/memory_frame.dart';
import 'package:phone_agent/features/memory/presentation/widgets/memory_skill_sheet.dart';
import 'package:phone_agent/features/support_feedback/presentation/feedback_images.dart';
import 'package:phone_agent/features/support_feedback/presentation/feedback_page.dart';
import 'package:phone_agent/features/support_feedback/presentation/feedback_state.dart';
import 'package:phone_agent/features/voice_clone/domain/clone_enrollment.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/clone_enrollment_steps.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/clone_flow_header.dart';

import '../commerce/ios_purchase_fixture.dart';
import 'dou_resize_cycle.dart';
import '../memory/memory_pages_test.dart' as memory_fixture;

const _sizes = [
  Size(430, 626),
  Size(430, 650),
  Size(960, 675),
  Size(720, 960),
  Size(680, 430),
];

void main() {
  for (final size in _sizes) {
    testWidgets('v1.1 memory same width original actions/modal $size', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      final entry = MemoryEntry(
        id: 'synthetic',
        content: '合成记忆',
        scope: MemoryScope.all,
        skillIds: [],
      );
      final repository = memory_fixture.Repository()..entries.add(entry);
      await _pump(
        tester,
        size,
        const MemorySettingsPage(list: true),
        repository: repository,
      );
      final width = tester.getSize(find.byType(MemoryCard).first).width;
      final more = find.byType(PopupMenuButton<String>);
      final header = tester.getRect(find.byType(NativePageHeader));
      expect(tester.getRect(more).right, lessThanOrEqualTo(header.right));
      expect(tester.getRect(more).center.dx, greaterThan(header.center.dx));
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('删除全部记忆'), findsOneWidget);
      await tester.tap(find.text('删除全部记忆'));
      await tester.pumpAndSettle();
      expect(find.byType(NativeBusinessDialog), findsOneWidget);
      await _reveal(tester, find.text('取消'));
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repository.actions, isEmpty);
      expect(repository.entries.single, same(entry));
      await _pump(
        tester,
        size,
        MemoryEditorPage(entry: entry),
        repository: repository,
      );
      expect(tester.getSize(find.byType(MemoryCard).first).width, width);
      final save = find.text('保存', skipOffstage: false);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(save).right,
        lessThanOrEqualTo(tester.getRect(find.byType(NativePageHeader)).right),
      );

      final sheetWidths = <double>[];
      for (final enabled in [false, true]) {
        await _pump(
          tester,
          size,
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => MemorySkillSheet(
                    initial: MemorySkillSelection(true, {}),
                    skills: repository.snapshot.skills,
                  ),
                ),
                child: const Text('open-existing-sheet'),
              ),
            ),
          ),
          enabled: enabled,
        );
        await tester.tap(find.text('open-existing-sheet'));
        await tester.pumpAndSettle();
        sheetWidths.add(tester.getSize(find.byType(MemorySkillSheet)).width);
        expect(tester.takeException(), isNull);
      }
      expect(sheetWidths[1], sheetWidths[0]);
    });

    testWidgets('v1.1 clone and feedback original field order $size', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      var submits = 0, description = '', contact = '', logs = false;
      await _pump(
        tester,
        size,
        _surface(
          Column(
            children: [
              CloneFlowHeader(step: CloneStep.identity, onBack: () {}),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    CloneIdentityStep(
                      busy: false,
                      onSubmit: (_, _) => submits++,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      final first = tester.getRect(fields.first),
          second = tester.getRect(fields.last);
      expect(first.left, second.left);
      expect(first.width, second.width);
      expect(first.top, lessThan(second.top));
      expect(find.textContaining(RegExp(r'\d/4')), findsNothing);
      final note = find.text('提交后将进入阿里云人脸与跟读认证。同一次跟读会同时用于声音克隆，不会再次要求录音。');
      final action = find.text('开始人脸跟读认证');
      await _reveal(tester, action);
      expect(
        tester.getRect(action).top - tester.getRect(note).bottom,
        greaterThanOrEqualTo(16),
      );
      await tester.tap(action);
      expect(submits, 1);
      expect(tester.takeException(), isNull);

      await _pump(
        tester,
        size,
        FeedbackPage(
          state: const FeedbackState(),
          onDescription: (value) => description = value,
          onContact: (value) => contact = value,
          onLogs: (value) => logs = value,
          onAdd: () {},
          onRemove: (_) {},
          onSubmit: () => submits++,
        ),
        keyboard: true,
      );
      final descriptionField = find.byKey(const Key('feedback-description'));
      final contactField = find.byKey(const Key('feedback-contact'));
      final images = find.byType(FeedbackImages);
      final logsRow = find.byKey(const Key('feedback-logs'));
      expect(
        tester.getRect(descriptionField).top,
        lessThan(tester.getRect(images).top),
      );
      expect(
        tester.getRect(images).top,
        lessThan(tester.getRect(contactField).top),
      );
      expect(
        tester.getRect(contactField).top,
        lessThan(tester.getRect(logsRow).top),
      );
      await _reveal(tester, descriptionField);
      await tester.enterText(descriptionField, '合成反馈');
      await _reveal(tester, contactField);
      await tester.enterText(contactField, 'catalog-contract@example.invalid');
      await _reveal(tester, logsRow);
      await tester.tap(logsRow);
      final submit = find.byKey(const Key('feedback-submit'));
      await _reveal(tester, submit);
      await tester.tap(submit);
      expect(description, '合成反馈');
      expect(contact, 'catalog-contract@example.invalid');
      expect(logs, isTrue);
      expect(submits, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'v1.1 cancellation keeps six input cells and route back $size',
      (tester) async {
        addTearDown(tester.view.reset);
        final code = TextEditingController(), focus = FocusNode();
        addTearDown(code.dispose);
        addTearDown(focus.dispose);
        var backs = 0, resends = 0;
        await _pump(
          tester,
          size,
          CancellationVerificationPage(
            state: const CancellationState(),
            code: code,
            focusNode: focus,
            maskedPhone: '138****0000',
            onSend: () => resends++,
            onRecover: null,
            onBack: () => backs++,
          ),
          keyboard: true,
        );
        expect(find.text('输入6位验证码'), findsOneWidget);
        expect(find.byType(AuthInputGroup), findsNWidgets(6));
        final back = find.byTooltip('返回');
        if (size.width != 720) {
          expect(tester.getRect(back).left, greaterThan(size.width / 2));
        }
        await tester.tap(back);
        expect(backs, 1);
        final resend = find.text('重新发送');
        await _reveal(tester, resend);
        await tester.tap(resend);
        expect(resends, 1);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('v1.1 iOS commerce header catalog email and agreement $size', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      var orders = 0, agrees = 0, legal = 0;
      const email = 'published-catalog@example.invalid';
      final state = CatalogState(
        catalog: const CommerceCatalog(
          configVersionId: 1,
          revisionNo: 1,
          agreementVersion: 'v1',
          agreementUrl: 'https://synthetic.invalid/legal',
          supportEmail: email,
          products: [appleOffer, pack],
        ),
        membership: const MembershipCurrent(
          level: 'FREE',
          entitlementVersionId: 1,
          benefits: null,
          terms: [],
        ),
        channelAvailable: true,
        requiresPlatformProducts: true,
        platformStatus: PlatformProductsStatus.ready,
        platformProducts: const {
          'synthetic-product': appleProduct,
          'pack-sku': PlatformProduct(
            'pack-sku',
            '¥6.00',
            price: '6',
            currencyCode: 'CNY',
            productType: 'consumable',
          ),
        },
      );
      await _pump(
        tester,
        size,
        MembershipPage(
          state: state,
          availablePoints: 100,
          heldPoints: 0,
          onBack: () {},
          onRefresh: () async {},
          onPoints: () {},
          onOrders: () => orders++,
          onLedger: () {},
          onBuy: () {},
          onLevel: (_) {},
          onMonths: (_) {},
          onSupport: () {},
          onRestore: () {},
          onAgreement: (_) => agrees++,
          onLegal: () => legal++,
        ),
      );
      final balance = tester.getRect(find.byType(MembershipBalanceCard));
      if (size == const Size(960, 675)) {
        expect(balance.width, closeTo(768, .1));
      }
      final ordersAction = find.widgetWithText(TextButton, '订单与发票');
      final header = tester.getRect(find.byType(NativePageHeader));
      expect(
        tester.getRect(ordersAction).right,
        lessThanOrEqualTo(header.right),
      );
      await tester.tap(ordersAction);
      expect(orders, 1);
      final support = find.byType(CommerceSupportContact);
      await _reveal(tester, support);
      expect(tester.widget<CommerceSupportContact>(support).email, email);
      expect(find.textContaining('membership@vvtech.cc'), findsNothing);
      await _reveal(tester, find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      expect(agrees, 1);
      await _pump(
        tester,
        size,
        PointsPurchasePage(
          state: state,
          onBack: () {},
          onBuy: (_) {},
          onAgreement: (_) => agrees++,
          onLegal: () => legal++,
        ),
      );
      await _reveal(tester, find.byType(CommerceSupportContact));
      expect(
        tester
            .widget<CommerceSupportContact>(find.byType(CommerceSupportContact))
            .email,
        email,
      );
      final agreement = find.widgetWithText(TextButton, '付费服务协议');
      await _reveal(tester, agreement);
      await tester.tap(agreement);
      expect(legal, 1);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _pump(
  WidgetTester tester,
  Size size,
  Widget page, {
  memory_fixture.Repository? repository,
  bool enabled = true,
  bool keyboard = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard ? 250 : 0);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        loginEpochProvider.overrideWithValue(7),
        memoryRepositoryProvider.overrideWithValue(
          repository ?? memory_fixture.Repository(),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        builder: (context, child) => DouLayoutScope(
          data: DouLayoutData(enabled: enabled),
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
        ),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  await douResizeCycle(tester, target: target, label: 'detail/modal');
  await tester.pumpAndSettle();
  if (target.evaluate().isEmpty) {
    final lists = find.byType(ListView);
    await tester.scrollUntilVisible(
      target,
      180,
      scrollable: lists.evaluate().isEmpty
          ? find.byType(Scrollable).first
          : find
                .descendant(of: lists.first, matching: find.byType(Scrollable))
                .first,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

Widget _surface(Widget child) => Scaffold(
  body: NativePageBackground(child: SafeArea(child: child)),
);
