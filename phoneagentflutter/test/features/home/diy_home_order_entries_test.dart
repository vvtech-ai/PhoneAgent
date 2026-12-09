import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/business_providers.dart';
import 'package:phone_agent/app/diy_skill_providers.dart';
import 'package:phone_agent/app/home_card_preference_providers.dart';
import 'package:phone_agent/features/auth/domain/auth_session.dart';
import 'package:phone_agent/features/auth/presentation/controller/auth_providers.dart';
import 'package:phone_agent/features/auth/presentation/controller/session_controller.dart';
import 'package:phone_agent/features/diy_skill/data/diy_skill_repository.dart';
import 'package:phone_agent/features/diy_skill/presentation/diy_skill_library_page.dart';
import 'package:phone_agent/features/home/domain/home_card_preferences.dart';
import 'package:phone_agent/features/home/domain/home_config.dart';
import 'package:phone_agent/features/home/presentation/controller/home_card_preference_controller.dart';
import 'package:phone_agent/features/home/presentation/controller/home_controller.dart';
import 'package:phone_agent/features/home/presentation/pages/home_card_preferences_route.dart';

import '../../support/synthetic_account_api.dart';

const ordinary = HomeCard(
  id: 'ordinary',
  title: '普通技能',
  subtitle: '',
  status: HomeCardStatus.enabled,
  action: HomeAction.skill,
);

class _Preferences implements HomeCardPreferenceRepository {
  HomeCardPreferences value = const HomeCardPreferences();
  @override
  Future<HomeCardPreferences> read() async => value;
  @override
  Future<void> save(HomeCardPreferences next) async => value = next;
}

class _SessionStore implements SessionStore {
  @override
  Future<AuthSession?> read() async => const AuthSession(
    accountId: 'a',
    phone: '13800000000',
    accessToken: 'synthetic',
  );
  @override
  Future<void> clear() async {}
  @override
  Future<void> write(AuthSession session) async {}
}

class _Home implements HomeRepository {
  @override
  Future<HomeConfig> load() async =>
      const HomeConfig('test', [HomeSlogan('s', '测试', '')], [ordinary]);
  @override
  Future<HomeSlogan> nextSlogan(HomeConfig config) async =>
      config.slogans.first;
}

void main() {
  for (final firstInSettings in [false, true]) {
    testWidgets(
      'shared placement and visibility, first in settings=$firstInSettings',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        final api = SyntheticAccountApi();
        addTearDown(api.api.close);
        final store = _Preferences();
        final preferences = HomeCardPreferenceController(store);
        final session = SessionController(_SessionStore());
        await session.restore();
        final epoch = session.identityEpoch!;
        final home = HomeController(_Home());
        await home.refresh();
        var exists = false, visible = false;
        api.beforeResponse = (request) async {
          if (request.method == 'PUT') {
            visible = (request.data as Map)['visible'] as bool;
          }
          api.data = request.method == 'PUT'
              ? null
              : [
                  if (exists)
                    {
                      'id': 'entry-test',
                      'version': 1,
                      'name': '新增技能',
                      'rules': '',
                      'opening': '请选择本次对象',
                      'automaticOpening': true,
                      'showOnHome': visible,
                    },
                ];
        };
        late ProviderContainer container;

        Future<void> settleUpdate() async {
          await tester.pumpAndSettle();
          for (var i = 0; i < 30; i++) {
            if (!preferences.diyBusy &&
                !container.read(diySkillsProvider).isLoading) {
              break;
            }
            await tester.pump(const Duration(milliseconds: 50));
          }
          await tester.pumpAndSettle();
          expect(preferences.diyBusy, isFalse);
          expect(container.read(diySkillsProvider).isLoading, isFalse);
        }

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionControllerProvider.overrideWith((_) => session),
              homeControllerProvider.overrideWith((_) => home),
              homeCardPreferenceProvider.overrideWith((_) => preferences),
              diySkillRepositoryProvider.overrideWithValue(
                DiySkillRepository(api.api),
              ),
            ],
            child: MaterialApp(
              home: Consumer(
                builder: (context, ref, _) {
                  container = ProviderScope.containerOf(context);
                  ref.watch(diySkillsProvider);
                  return Scaffold(
                    body: Column(
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) =>
                                  DiySkillLibraryPage(ownerEpoch: epoch),
                            ),
                          ),
                          child: const Text('技能库入口'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) =>
                                  HomeCardPreferencesRoute(ownerEpoch: epoch),
                            ),
                          ),
                          child: const Text('设置入口'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(store.value.order, ['ordinary']);
        exists = true;
        container.invalidate(diySkillsProvider);
        await tester.pumpAndSettle();

        await tester.tap(find.text(firstInSettings ? '设置入口' : '技能库入口'));
        await tester.pumpAndSettle();
        if (firstInSettings) {
          await tester.tap(
            find.byKey(const ValueKey('skill-visible-diy-skill-entry-test')),
          );
        } else {
          await tester.tap(find.text('添加到首页'));
        }
        await settleUpdate();
        expect(visible, isTrue);
        expect(store.value.order, ['diy-skill-entry-test', 'ordinary']);
        if (!firstInSettings) expect(find.text('移出首页'), findsOneWidget);

        await tester.tap(find.byTooltip('返回'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('设置入口'));
        await tester.pumpAndSettle();
        final toggle = find.byKey(
          const ValueKey('skill-visible-diy-skill-entry-test'),
        );
        expect(tester.widget<CupertinoSwitch>(toggle).value, isTrue);
        await tester.tap(toggle);
        await settleUpdate();
        expect(visible, isFalse);
        expect(store.value.order, ['diy-skill-entry-test', 'ordinary']);

        final skills = container.read(diySkillsProvider).requireValue!;
        await preferences.reorder(
          [ordinary, ...skills.map((skill) => skill.card)],
          ['ordinary', 'diy-skill-entry-test'],
        );
        await tester.pumpAndSettle();
        await tester.tap(toggle);
        await settleUpdate();
        expect(visible, isTrue);
        expect(store.value.order, ['ordinary', 'diy-skill-entry-test']);
        final projected = HomeCardPreferencePolicy.project([
          ordinary,
          ...container.read(diySkillsProvider).requireValue!.map((s) => s.card),
        ], preferences.preferences);
        expect(projected.map((c) => c.id), [
          'ordinary',
          'diy-skill-entry-test',
        ]);
        await tester.tap(find.byTooltip('返回'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('技能库入口'));
        await tester.pumpAndSettle();
        expect(find.text('移出首页'), findsOneWidget);
        expect(api.requests.where((r) => r.method == 'PUT'), hasLength(3));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
