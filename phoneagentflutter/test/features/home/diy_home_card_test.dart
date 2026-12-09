import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/conversation_providers.dart';
import 'package:phone_agent/app/diy_skill_providers.dart';
import 'package:phone_agent/app/task_error_status_providers.dart';
import 'package:phone_agent/core/design/page_route_visibility.dart';
import 'package:phone_agent/features/call_models/presentation/controller/call_model_controller.dart';
import 'package:phone_agent/features/conversation/data/recovery/preview_task_error_status_ports.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_library_page.dart';
import 'package:phone_agent/features/home/domain/home_card_preferences.dart';
import 'package:phone_agent/features/home/domain/home_config.dart';
import 'package:phone_agent/features/home/presentation/controller/home_controller.dart';
import 'package:phone_agent/features/home/presentation/pages/home_page.dart';
import 'package:phone_agent/features/shell/presentation/pages/shell_route.dart';

import '../../support/shell_fakes.dart';
import '../../../tool/previews/shell_task_parity_ports.dart';

void main() {
  for (final enabled in [true, false]) {
    testWidgets('CMS library status does not hide personal Skill ($enabled)', (
      tester,
    ) async {
      const privateSkill = DiySkill(
        id: 'private-skill',
        version: 1,
        name: '个人自定义技能',
        rules: '',
        opening: '',
        automaticOpening: true,
        showOnHome: true,
      );
      final observer = PageRouteVisibilityObserver();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...shellTaskParityOverrides(),
            currentAccountIdProvider.overrideWithValue('diy-home-test'),
            taskErrorStatusSyncProvider.overrideWith((ref) {
              final sync = PreviewTaskErrorStatusPorts().createSync();
              ref.onDispose(sync.close);
              return sync;
            }),
            homeControllerProvider.overrideWith(
              (_) => HomeController(_CmsHome(enabled))..refresh(),
            ),
            callModelControllerProvider.overrideWith(
              (_) => CallModelController(FakeCallModelRepository()),
            ),
            diySkillsProvider.overrideWith((_) async => [privateSkill]),
          ],
          child: PageRouteVisibilityScope(
            observer: observer,
            child: MaterialApp(
              navigatorObservers: [observer],
              home: const ShellRoute(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final personalCard = find.byKey(
        const ValueKey('skill-diy-skill-private-skill'),
      );
      final publicCard = find.byKey(const ValueKey('skill-cms-library'));
      expect(personalCard, findsOneWidget);
      expect(publicCard, enabled ? findsOneWidget : findsNothing);
      expect(
        find.byKey(const ValueKey('skill-diy-skill-library')),
        findsNothing,
      );
      if (enabled) {
        await tester.tap(publicCard);
        await tester.pumpAndSettle();
        expect(find.byType(DiySkillLibraryPage), findsOneWidget);
      }
    });
  }

  for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
    testWidgets('DIY Home card keeps identity and fits at $width × $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      const opening = '请告诉我这次要联系谁、处理什么事。';
      HomeCard custom(String name, {bool visible = true}) => DiySkill(
        id: 'synthetic-diy',
        version: 3,
        name: name,
        rules: '',
        opening: opening,
        automaticOpening: false,
        showOnHome: visible,
      ).card;
      const library = HomeCard(
        id: 'diy-skill-library',
        title: 'DIY Skill',
        subtitle: '创建你的专属任务',
        status: HomeCardStatus.enabled,
        action: HomeAction.diySkillLibrary,
      );
      final entries = <HomeCard>[];
      const initialName = '长名称自定义销售回访和安排线上看房';
      const customKey = ValueKey('skill-diy-skill-synthetic-diy');
      const libraryKey = ValueKey('skill-diy-skill-library');

      Future<void> show(HomeCard card, {List<String> order = const []}) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 844),
                  textScaler: TextScaler.linear(scale),
                ),
                child: Scaffold(
                  body: HomePage(
                    state: const HomeState(),
                    visibleCards: HomeCardPreferencePolicy.project([
                      library,
                      card,
                    ], HomeCardPreferences(order: order)),
                    modelName: '测试模型',
                    onModels: () {},
                    onEntry: entries.add,
                    onRefresh: () async {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(custom(initialName, visible: false));
      expect(find.byKey(customKey), findsNothing);

      await show(custom(initialName));
      final card = find.byKey(customKey);
      final libraryCard = find.byKey(libraryKey);
      expect(
        find.descendant(of: card, matching: find.text('DIY')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: libraryCard, matching: find.text('DIY')),
        findsNothing,
      );
      expect(find.text('创建你的专属任务'), findsOneWidget);
      expect(find.text(opening), findsNothing);
      final illustration = tester.widget<Image>(
        find.descendant(of: card, matching: find.byType(Image)),
      );
      expect(
        (illustration.image as AssetImage).assetName,
        'assets/images/shell/home_card_diy_skill.png',
      );
      final title = find.text(initialName);
      expect(
        tester.getRect(title).bottom,
        lessThan(tester.getRect(card).bottom),
      );

      await tester.tap(card);
      expect(entries.single.skillId, 'synthetic-diy');
      expect(entries.single.diyVersion, 3);
      expect(entries.single.opening, opening);
      await tester.tap(libraryCard);
      expect(entries.last.id, library.id);

      await show(
        custom('已改名的 Skill'),
        order: [custom(initialName).id, library.id],
      );
      expect(find.text(initialName), findsNothing);
      expect(find.text('已改名的 Skill'), findsOneWidget);
      expect(
        tester.getTopLeft(card).dx,
        lessThan(tester.getTopLeft(libraryCard).dx),
      );
      await show(custom('已改名的 Skill', visible: false));
      expect(card, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}

class _CmsHome implements HomeRepository {
  const _CmsHome(this.enabled);
  final bool enabled;

  @override
  Future<HomeConfig> load() async => HomeConfig(
    'cms',
    [const HomeSlogan('s', '首页', '测试发布配置')],
    [
      HomeCard(
        id: 'cms-library',
        title: 'DIY Skill',
        subtitle: '创建你的专属任务',
        status: enabled ? HomeCardStatus.enabled : HomeCardStatus.disabled,
        action: HomeAction.diySkillLibrary,
        skillId: 'diy_skill_library',
      ),
    ],
  );

  @override
  Future<HomeSlogan> nextSlogan(HomeConfig config) async =>
      config.slogans.first;
}
