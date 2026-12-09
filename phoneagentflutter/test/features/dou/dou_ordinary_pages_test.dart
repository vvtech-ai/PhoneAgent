import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/memory_providers.dart';
import 'package:phone_agent/app/task_voice_settings_providers.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/app_logs/presentation/pages/log_report_page.dart';
import 'package:phone_agent/features/app_update/presentation/controller/app_update_controller.dart';
import 'package:phone_agent/features/app_update/presentation/pages/app_update_page.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_controller.dart';
import 'package:phone_agent/features/auth/presentation/pages/auth_page.dart';
import 'package:phone_agent/features/call_models/presentation/controller/call_model_controller.dart';
import 'package:phone_agent/features/call_models/presentation/pages/call_models_page.dart';
import 'package:phone_agent/features/call_models/presentation/pages/call_voices_page.dart';
import 'package:phone_agent/features/commerce/presentation/controller/orders_controller.dart';
import 'package:phone_agent/features/commerce/presentation/pages/commerce_orders_page.dart';
import 'package:phone_agent/features/identity/domain/identity_profile.dart';
import 'package:phone_agent/features/initialization/presentation/controller/initialization_controller.dart';
import 'package:phone_agent/features/initialization/presentation/pages/initialization_page.dart';
import 'package:phone_agent/features/invite/domain/invite.dart';
import 'package:phone_agent/features/invite/presentation/controller/invite_records_controller.dart';
import 'package:phone_agent/features/invite/presentation/controller/invite_welcome_controller.dart';
import 'package:phone_agent/features/invite/presentation/pages/invite_records_page.dart';
import 'package:phone_agent/features/invite/presentation/widgets/invite_welcome_content.dart';
import 'package:phone_agent/features/memory/domain/account_memory.dart';
import 'package:phone_agent/features/memory/presentation/pages/memory_editor_page.dart';
import 'package:phone_agent/features/memory/presentation/widgets/memory_frame.dart';
import 'package:phone_agent/features/memory/presentation/widgets/memory_overview.dart';
import 'package:phone_agent/features/settings/presentation/pages/about_page.dart';
import 'package:phone_agent/features/settings/presentation/pages/account_page.dart';
import 'package:phone_agent/features/settings/presentation/pages/settings_page.dart';
import 'package:phone_agent/features/tasks/presentation/controller/task_detail_controller.dart';
import 'package:phone_agent/features/tasks/presentation/pages/task_detail_page.dart';
import 'package:phone_agent/features/voice_clone/presentation/controller/clone_enrollment_controller.dart';
import 'package:phone_agent/features/voice_clone/presentation/widgets/clone_enrollment_steps.dart';
import '../commerce/fake_commerce_repository.dart';
import 'dou_ordinary_fixtures.dart';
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
    testWidgets('DOU ordinary page actions remain reachable $size 2x', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      var actions = 0;
      void action() => actions++;
      final pages = <(String, Widget, Finder)>[
        (
          'settings',
          douOrdinarySurface(
            SettingsPage(
              developer: false,
              modelSummary: '当前已选模型',
              originalSummary: '已开启',
              onOpen: (_) => action(),
            ),
          ),
          find.byKey(const Key('settings-logout')),
        ),
        (
          'about',
          AboutPage(
            version: '1.0.54 (54)',
            onDocument: (_) {},
            onAccount: action,
          ),
          find.byKey(const Key('about-account')),
        ),
        (
          'account',
          AccountPage(onBack: () {}, onDelete: action),
          find.byKey(const Key('account-delete')),
        ),
        (
          'models',
          douOrdinarySurface(
            CallModelsPage(
              state: const CallModelState(catalog: douModels),
              onBack: () {},
              onRetry: () {},
              onSelect: (_) {},
              onVoices: (_) {},
              onCreateClone: action,
            ),
          ),
          find.byKey(const ValueKey('model-create-clone')),
        ),
        (
          'voices-error',
          douOrdinarySurface(
            CallVoicesPage(
              state: const CallModelState(
                catalog: douModels,
                voiceProvider: 'QWEN_OMNI_PLUS',
                voiceError: '声音目录读取失败，请重试。',
              ),
              onBack: () {},
              onRetry: action,
              onSelect: (_) {},
            ),
          ),
          find.widgetWithText(TextButton, '重试'),
        ),
        (
          'orders',
          CommerceOrdersPage(
            state: OrdersState(items: [sampleOrder()]),
            onBack: () {},
            onRefresh: () async {},
            onNext: () {},
            onOrder: (_) => action(),
            onInvoice: (_) => action(),
          ),
          find.widgetWithText(TextButton, '查看订单'),
        ),
        (
          'update-error',
          AppUpdatePage(
            state: const AppUpdateState(error: '版本检查失败，请稍后重试'),
            onCheck: action,
          ),
          find.widgetWithText(FilledButton, '重试检查'),
        ),
        (
          'detail-error',
          TaskDetailPage(
            state: const TaskDetailState(
              douRecord,
              failed: true,
              notice: '详情读取失败，原任务已保留，请重试。',
            ),
            onClose: () {},
            onRetry: action,
            onRestore: () {},
          ),
          find.widgetWithText(TextButton, '重新加载详情'),
        ),
        (
          'logs',
          LogReportPage(repository: DouLogs(action)),
          find.widgetWithText(FilledButton, '上传诊断日志'),
        ),
        (
          'welcome-error',
          InviteWelcomeContent(
            code: 'SYNTHETIC',
            state: const InviteWelcomeState(error: '邀请信息暂时不可用'),
            onBack: () {},
            onContinue: () {},
            onRetry: action,
          ),
          find.byKey(const ValueKey('inviteWelcomeContinue')),
        ),
        (
          'clone-consent',
          douOrdinarySurface(
            ListView(
              children: [
                CloneConsentStep(
                  state: const CloneEnrollmentState(agreed: true),
                  onAgree: (_) {},
                  onNext: action,
                ),
              ],
            ),
          ),
          find.text('开始认证'),
        ),
      ];
      for (final entry in pages) {
        await _render(tester, size, entry.$2);
        await douResizeCycle(tester, target: entry.$3, label: entry.$1);
        expect(tester.takeException(), isNull, reason: entry.$1);
        expect(find.byType(Scrollable), findsWidgets, reason: entry.$1);
        await _tapVisible(tester, entry.$3, size);
        expect(actions, greaterThan(0), reason: entry.$1);
        actions = 0;
        expect(tester.takeException(), isNull, reason: entry.$1);
      }
    });

    testWidgets('DOU login and invitation forms with keyboard $size 2x', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      var code = '', invite = '';
      final actions = AuthActions(
        phone: (_) {},
        code: (value) => code = value,
        invite: (value) => invite = value,
        sendCode: () {},
        submit: () {},
        back: () {},
        openFeedback: () async {},
      );
      final login = AuthPage(
        state: const AuthState(phone: '13800000000'),
        actions: actions,
      );
      final feedback = find.byKey(const ValueKey('loginFeedbackEntry'));
      await _render(tester, size, login);
      final feedbackBounds = tester.getRect(feedback);
      expect(feedback.hitTestable(), findsOneWidget);
      await _render(tester, size, login, keyboard: true);
      expect(tester.getRect(feedback), feedbackBounds);
      expect(feedback.hitTestable(), findsNothing);
      final codeField = find.byKey(const ValueKey('loginCode'));
      await tester.ensureVisible(codeField);
      await tester.enterText(codeField, '123456');
      expect(code, '123456');
      await tester.ensureVisible(find.byKey(const ValueKey('loginBtn')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _render(
        tester,
        size,
        AuthPage(state: const AuthState(invitation: true), actions: actions),
        keyboard: true,
      );
      final field = find.byKey(const ValueKey('activationCodeInput'));
      await tester.ensureVisible(field);
      await tester.enterText(field, 'SYNTHETIC');
      expect(invite, 'SYNTHETIC');
      await tester.ensureVisible(find.byKey(const ValueKey('backLogin')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('DOU initialization error and keyboard $size 2x', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      var phone = '', next = 0;
      await _render(
        tester,
        size,
        Scaffold(
          body: InitializationPage(
            state: const InitializationState(
              ready: true,
              draft: IdentityDraft(name: '合成用户'),
              error: '资料保存失败，请检查网络后重试。',
            ),
            onBack: () {},
            onSkip: () {},
            onNext: () => next++,
            onRetry: () {},
            onName: (_) {},
            onGender: (_) {},
            onPhone: (value) => phone = value,
            onModel: (_) {},
          ),
        ),
        keyboard: true,
      );
      expect(tester.takeException(), isNull);
      final field = find.byKey(const ValueKey('init-phone'));
      await tester.ensureVisible(field);
      await tester.enterText(field, '13800000000');
      expect(phone, '13800000000');
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text('下一步'), size, keyboard: true);
      expect(next, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DOU memory error and editor keyboard $size 2x', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      final repository = memory_fixture.Repository();
      var adds = 0, retries = 0;
      await _render(
        tester,
        size,
        MemoryFrame(
          title: '记忆内容',
          busy: false,
          error: List.filled(8, '网络暂时不可用，请稍后重试。').join(),
          onBack: () {},
          onRetry: () => retries++,
          body: MemoryOverview(
            snapshot: repository.snapshot,
            list: true,
            busy: false,
            onEnabled: (_) {},
            onList: () {},
            onAdd: () => adds++,
            onEdit: (_) {},
          ),
        ),
        keyboard: true,
      );
      expect(tester.takeException(), isNull);
      // Continuous resizing can leave the independently scrolling error above
      // the body. Reveal it by scrolling upwards; the pinned title/more action
      // must not consume this gesture or require reopening the route.
      await tester.drag(find.byType(NestedScrollView), const Offset(0, 2000));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text('重试'), size, keyboard: true);
      await tester.drag(find.byType(NestedScrollView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text('＋ 添加记忆'), size, keyboard: true);
      expect([retries, adds], [1, 1]);
      await _render(
        tester,
        size,
        MemoryEditorPage(
          entry: MemoryEntry(
            id: 'synthetic',
            content: '已保存的合成内容',
            scope: MemoryScope.all,
            skillIds: [],
          ),
        ),
        keyboard: true,
      );
      final field = find.byType(TextField);
      await tester.scrollUntilVisible(
        field,
        180,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.enterText(field, '编辑后的合成内容');
      final editable = tester.widget<EditableText>(find.byType(EditableText));
      final editedValue = editable.controller.value;
      // EditableText schedules caret reveal after enterText; finish that reveal
      // before deliberately scrolling the still-focused form back to Save.
      await tester.pumpAndSettle();
      expect(find.text('编辑后的合成内容'), findsOneWidget);
      final save = find.text('保存', skipOffstage: false);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(find.text('保存'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(of: save, matching: find.byType(FilledButton)),
            )
            .onPressed,
        isNotNull,
      );
      expect(editable.focusNode.hasFocus, isTrue);
      expect(editable.controller.value, editedValue);
      final savedRepository =
          ProviderScope.containerOf(
                tester.element(find.byType(MemoryEditorPage)),
              ).read(memoryRepositoryProvider)
              as memory_fixture.Repository;
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(savedRepository.actions.single.action, 'UPDATE');
      expect(savedRepository.actions.single.id, 'synthetic');
      expect(savedRepository.actions.single.content, editedValue.text);
      expect(savedRepository.entries.single.content, editedValue.text);
      expect(find.text('open-memory-editor'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('DOU invite records long list and error $size 2x', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      var next = 0, retries = 0;
      final records = List.generate(
        12,
        (i) => InviteRecord(
          'record-$i',
          '13800000000',
          '2026-11-03T10:00:00Z',
          100,
        ),
      );
      await _render(
        tester,
        size,
        douOrdinarySurface(
          InviteRecordsPage(
            state: InviteRecordsState(
              items: records,
              total: 12,
              cursor: 'next',
            ),
            quota: 100,
            onBack: () {},
            onRefresh: () async {},
            onLoadNext: () => next++,
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      await _tapVisible(tester, find.text('加载更多'), size);
      expect(next, 1);
      expect(
        find.byKey(const ValueKey('invite-record-record-11')),
        findsOneWidget,
      );
      await _render(
        tester,
        size,
        douOrdinarySurface(
          InviteRecordsPage(
            state: const InviteRecordsState(error: '邀请记录暂时不可用，请稍后重试。'),
            quota: 100,
            onBack: () {},
            onRefresh: () async => retries++,
            onLoadNext: () {},
          ),
        ),
      );
      await _tapVisible(tester, find.text('重试'), size);
      expect(retries, 1);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _render(
  WidgetTester tester,
  Size size,
  Widget page, {
  bool keyboard = false,
}) async {
  await tester.pumpAndSettle();
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard ? 250 : 0);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        loginEpochProvider.overrideWithValue(7),
        memoryRepositoryProvider.overrideWithValue(
          memory_fixture.Repository()
            ..entries.addAll(
              page is MemoryEditorPage && page.entry != null
                  ? [page.entry!]
                  : [],
            ),
        ),
        taskVoiceStoreProvider.overrideWithValue(DouVoiceStore()),
      ],
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        builder: (context, child) => DouLayoutScope(
          data: const DouLayoutData(enabled: true),
          child: MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
        ),
        home: douOrdinaryPageEntry(page),
      ),
    ),
  );
  await openDouOrdinaryPage(tester, page);
  await douResizeCycle(tester, label: page.runtimeType.toString());
}

Future<void> _tapVisible(
  WidgetTester tester,
  Finder target,
  Size size, {
  bool keyboard = false,
}) async {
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
  expect(
    tester.getRect(target).bottom,
    lessThanOrEqualTo(size.height - (keyboard ? 250 : 0)),
  );
  await tester.tap(target);
  await tester.pumpAndSettle();
}
