import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/app_providers.dart';
import 'package:phone_agent/app/diy_skill_providers.dart';
import 'package:phone_agent/core/config/app_config.dart';
import 'package:phone_agent/features/auth/domain/auth_session.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_providers.dart';
import 'package:phone_agent/features/auth/presentation/controller/session_controller.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_library_page.dart';

import '../../support/synthetic_account_api.dart';

void main() {
  testWidgets(
    'library keeps its create footer and resumes the existing draft',
    (tester) async {
      final fixture = SyntheticAccountApi();
      addTearDown(fixture.api.close);
      final session = SessionController(_TestStore());
      await session.restore();
      final config = AppConfig.parse(
        environment: 'dev',
        apiBaseUrl: 'https://example.test/',
      );
      final scope = sha256.convert(utf8.encode('${config.environment}:a'));
      FlutterSecureStorage.setMockInitialValues({
        'diy_skill_draft.$scope.new': jsonEncode({
          'description': '未保存的需求',
          'rules': '',
        }),
      });
      const skill = DiySkill(
        id: 'synthetic-skill',
        version: 2,
        name: '日常通知',
        rules: '',
        opening: '本次要通知谁？',
        automaticOpening: true,
        showOnHome: true,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(config),
            sessionControllerProvider.overrideWith((_) => session),
            diySkillsProvider.overrideWith((_) async => [skill]),
            diySkillRepositoryProvider.overrideWithValue(
              DiySkillRepository(fixture.api),
            ),
          ],
          child: MaterialApp(
            home: DiySkillLibraryPage(ownerEpoch: session.identityEpoch),
          ),
        ),
      );
      await tester.pumpAndSettle();

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 480);
      tester.view.padding = const FakeViewPadding(bottom: 34);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      final list = find.byType(ListView);
      expect(tester.getRect(list).bottom, 480);
      final scroll = tester.state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)),
      );
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final create = tester.getRect(find.text('＋ 创建 Skill'));
      expect(create.bottom, lessThanOrEqualTo(446));
      expect(find.text('编辑').hitTestable(), findsOneWidget);
      expect(tester.getRect(find.text('编辑')).bottom, lessThan(create.top));
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await tester.pumpAndSettle();
      expect(find.text('＋ 创建 Skill').hitTestable(), findsOneWidget);
      expect(find.text(skill.opening), findsOneWidget);
      expect(find.text('移出首页'), findsOneWidget);
      expect(find.text('删除'), findsNothing);

      await tester.tap(find.byTooltip('日常通知的更多操作'));
      await tester.pumpAndSettle();
      final manageTitle = find.text('管理 Skill');
      final deleteOption = find.widgetWithText(OutlinedButton, '删除 Skill');
      expect(
        tester.getTopLeft(manageTitle).dx,
        tester.getTopLeft(deleteOption).dx,
      );
      expect(
        find.descendant(of: deleteOption, matching: find.text('已创建的任务和历史记录保留')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      expect(fixture.requests, isEmpty);
      await tester.tap(find.byTooltip('日常通知的更多操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除 Skill'));
      await tester.pumpAndSettle();
      expect(find.text('删除 Skill？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(fixture.requests, isEmpty);

      await tester.tap(find.text('继续编辑未保存的草稿'));
      await tester.pumpAndSettle();
      expect(find.text('未保存的需求'), findsOneWidget);
      expect(find.text('生成规则').hitTestable(), findsOneWidget);
      expect(find.text('使用现成模板').hitTestable(), findsOneWidget);

      await tester.tap(find.text('使用现成模板'));
      await tester.pumpAndSettle();
      final templateTitle = find.text('选择一个模板');
      final templateOption = find.widgetWithText(OutlinedButton, '销售沟通');
      expect(
        tester.getTopLeft(templateTitle).dx,
        tester.getTopLeft(templateOption).dx,
      );
      expect(
        tester.getTopLeft(find.byTooltip('关闭')).dx,
        greaterThan(tester.getTopLeft(templateTitle).dx),
      );
      expect(find.text('取消'), findsNothing);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      expect(find.text('未保存的需求'), findsOneWidget);

      await tester.tap(find.text('使用现成模板'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('预约服务'));
      await tester.pumpAndSettle();
      expect(find.text('预约服务'), findsOneWidget);
      expect(find.text('模板已准备好，可以直接修改或补充要求。'), findsOneWidget);
      expect(fixture.requests, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}

class _TestStore implements SessionStore {
  @override
  Future<AuthSession?> read() async => const AuthSession(
    accountId: 'a',
    phone: '13800000000',
    accessToken: 'synthetic-token',
  );

  @override
  Future<void> clear() async {}

  @override
  Future<void> write(AuthSession session) async {}
}
