import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/home/domain/home_config.dart';
import 'package:phone_agent/features/home/presentation/controller/home_controller.dart';
import 'package:phone_agent/features/home/presentation/pages/home_page.dart';

void main() {
  testWidgets(
    'DOU wide cards scroll independently of brand welcome and model',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 675);
      addTearDown(tester.view.reset);
      final cards = List.generate(
        18,
        (i) => HomeCard(
          id: 'snapshot-$i',
          title: '合成任务$i',
          subtitle: '原卡片说明',
          status: HomeCardStatus.enabled,
          action: HomeAction.skill,
          skillId: 'skill-$i',
          opening: '冻结开场$i',
        ),
      );
      var refreshed = 0, models = 0, points = 0;
      HomeCard? entered;
      await tester.pumpWidget(
        MaterialApp(
          home: DouLayoutScope(
            data: const DouLayoutData(enabled: true),
            child: Scaffold(
              body: HomePage(
                state: HomeState(
                  config: HomeConfig('snapshot', const [
                    HomeSlogan('s', '合成欢迎', '保持已有欢迎说明'),
                  ], cards),
                ),
                visibleCards: cards.reversed.toList(),
                modelName: '当前模型',
                pointsBalance: 123,
                onPoints: () => points++,
                onModels: () => models++,
                onRefresh: () async => refreshed++,
                onEntry: (card) => entered = card,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final brand = find.text('PhoneAgent');
      final badge = find.byKey(const ValueKey('open-points-wallet'));
      final badgeBefore = tester.getRect(badge);
      expect(badgeBefore.right, greaterThan(900));
      final welcome = find.text('合成欢迎');
      final model = find.byKey(const ValueKey('homeVoiceModelChip'));
      final before = [
        tester.getRect(brand),
        tester.getRect(welcome),
        tester.getRect(model),
      ];
      final grid = tester.getRect(
        find.byKey(const ValueKey('dou-home-skill-grid')),
      );
      await tester.dragFrom(Offset(grid.center.dx, 330), const Offset(0, -450));
      await tester.pumpAndSettle();
      final after = [
        tester.getRect(brand),
        tester.getRect(welcome),
        tester.getRect(model),
      ];
      for (var i = 0; i < before.length; i++) {
        expect(
          after[i],
          before[i],
          reason: 'brand/welcome/model must remain fixed',
        );
      }
      final last = find.byKey(const ValueKey('skill-snapshot-0'));
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      await tester.tap(last);
      expect(entered, same(cards.first));
      expect(entered!.opening, '冻结开场0');
      await tester.tap(model);
      expect(models, 1);
      expect(tester.getRect(badge), badgeBefore);
      await tester.tap(badge);
      expect(points, 1);
      expect(refreshed, 0);
      await tester.dragFrom(const Offset(100, 100), const Offset(0, 420));
      await tester.pumpAndSettle();
      expect(refreshed, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
