import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/home/domain/home_config.dart';
import 'package:phone_agent/features/home/presentation/controller/home_controller.dart';
import 'package:phone_agent/features/home/presentation/pages/home_page.dart';
import 'package:phone_agent/features/shell/presentation/widgets/dou_shell_navigation.dart';
import 'package:phone_agent/features/shell/presentation/widgets/shell_page_layout.dart';

void main() {
  const sizes = [
    Size(430, 626),
    Size(430, 650),
    Size(960, 675),
    Size(720, 960),
    Size(680, 430),
  ];
  for (final size in sizes) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('DOU home $size scale=$scale keeps entries reachable', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        var models = 0;
        HomeCard? entered;
        final cards = List.generate(
          12,
          (i) => HomeCard(
            id: 'test-$i',
            title: '合成技能$i',
            subtitle: '保留原本的技能说明与进入行为',
            status: HomeCardStatus.enabled,
            action: HomeAction.skill,
            skillId: 'snapshot-$i',
            opening: '第$i个冻结开场',
          ),
        );
        final config = HomeConfig(
          'snapshot-v1',
          const [HomeSlogan('test', '欢迎使用', '合成欢迎说明')],
          [
            ...cards,
            const HomeCard(
              id: 'hidden',
              title: '隐藏技能',
              subtitle: '不展示',
              status: HomeCardStatus.disabled,
              action: HomeAction.skill,
            ),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: DouLayoutScope(
                data: const DouLayoutData(enabled: true),
                child: child!,
              ),
            ),
            home: Scaffold(
              body: ShellPageLayout(
                navigation: DouShellNavigation(selected: 0, onSelected: (_) {}),
                page: HomePage(
                  state: HomeState(config: config),
                  modelName: '已选模型',
                  modelMultiplier: 2.5,
                  installedVersion: '1.0.54',
                  onModels: () => models++,
                  onRefresh: () async {},
                  onEntry: (card) => entered = card,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('隐藏技能'), findsNothing);
        expect(
          find.byKey(const ValueKey('dou-home-wide')),
          size.width == 960 ? findsOneWidget : findsNothing,
        );
        if (size.width == 960) {
          final brand = tester.getRect(find.text('PhoneAgent'));
          final card = tester.getRect(
            find.byKey(const ValueKey('skill-test-0')),
          );
          expect(brand.left, lessThan(card.left));
          expect(brand.bottom, lessThan(card.top));
          final grid = tester.getRect(
            find.byKey(const ValueKey('dou-home-skill-grid')),
          );
          Rect surface(int index) => tester.getRect(
            find.ancestor(
              of: find.byKey(ValueKey('skill-test-$index')),
              matching: find.byType(Container),
            ).first,
          );
          final left = surface(0), right = surface(1);
          expect(left.left - grid.left, closeTo(16, .01));
          expect(grid.right - right.right, closeTo(16, .01));
          expect(right.left - left.right, closeTo(12, .01));
        }
        final model = find.byKey(const ValueKey('homeVoiceModelChip'));
        await tester.ensureVisible(model);
        await tester.pumpAndSettle();
        await tester.tap(model);
        expect(models, 1);
        expect(find.text('×2.5'), findsOneWidget);
        final last = find.byKey(const ValueKey('skill-test-11'));
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        expect(tester.getRect(last).bottom, lessThanOrEqualTo(size.height));
        await tester.tap(last);
        expect(entered, same(cards.last));
        expect(entered!.opening, '第11个冻结开场');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('DOU uses preference projection order and version eligibility', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 675);
    addTearDown(tester.view.reset);
    const ready = HomeCard(
      id: 'ready',
      title: '可用技能',
      subtitle: '当前支持',
      status: HomeCardStatus.enabled,
      action: HomeAction.skill,
      defaultVisible: false,
    );
    const future = HomeCard(
      id: 'future',
      title: '需要升级',
      subtitle: '未来支持',
      status: HomeCardStatus.enabled,
      action: HomeAction.skill,
      minimumVersion: '99.0.0',
    );
    final entries = <HomeCard>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DouLayoutScope(
          data: const DouLayoutData(enabled: true),
          child: Scaffold(
            body: HomePage(
              state: const HomeState(),
              visibleCards: const [future, ready],
              installedVersion: '1.0.54',
              modelName: '模型',
              onModels: () {},
              onRefresh: () async {},
              onEntry: entries.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final first = find.byKey(const ValueKey('skill-future'));
    final second = find.byKey(const ValueKey('skill-ready'));
    expect(tester.getRect(first).left, lessThan(tester.getRect(second).left));
    await tester.tap(first);
    expect(entries, isEmpty);
    await tester.tap(second);
    expect(entries.single, same(ready));
    expect(find.text('请升级客户端'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
