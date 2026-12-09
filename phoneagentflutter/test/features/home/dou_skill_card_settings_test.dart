import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/native_page_header.dart';
import 'package:phone_agent/features/home/domain/home_card_preferences.dart';
import 'package:phone_agent/features/home/domain/home_config.dart';
import 'package:phone_agent/features/home/presentation/widgets/skill_card_settings_screen.dart';

const _sizes = [
  Size(430, 626),
  Size(430, 650),
  Size(960, 675),
  Size(720, 960),
  Size(680, 430),
];

void main() {
  for (final size in _sizes) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('DOU skill restore stays in header $size scale=$scale', (
        tester,
      ) async {
        addTearDown(tester.view.reset);
        var backs = 0, restores = 0;
        (String, bool)? visible;
        (int, int)? reordered;
        final cards = _cards();
        await _pump(
          tester,
          size,
          scale,
          SkillCardSettingsScreen(
            cards: cards,
            preferences: const HomeCardPreferences(),
            ready: true,
            readFailed: false,
            notice: '',
            onBack: () => backs++,
            onRetry: () {},
            onVisible: (id, value) => visible = (id, value),
            onReorder: (from, to) => reordered = (from, to),
            onRestore: () => restores++,
          ),
        );
        final restore = find.byKey(const Key('skill-restore'));
        expect(restore, findsOneWidget);
        final header = tester.getRect(find.byType(NativePageHeader));
        final action = tester.getRect(restore);
        expect(action.top, greaterThanOrEqualTo(header.top));
        expect(action.bottom, lessThanOrEqualTo(header.bottom));
        expect(action.right, lessThanOrEqualTo(header.right));
        expect(action.center.dx, greaterThan(header.center.dx));
        expect(action.width, lessThan(header.width / 2));
        final back = find.byTooltip('返回');
        if (size.width != 720) {
          expect(tester.getRect(back).left, greaterThanOrEqualTo(header.right));
        }
        await tester.tap(restore);
        expect(restores, 1);
        await tester.tap(back);
        expect(backs, 1);
        final list = find.byKey(const Key('skill-card-list'));
        final scroll = find
            .descendant(of: list, matching: find.byType(Scrollable))
            .first;
        final last = find.byKey(ValueKey(cards.last.id));
        await tester.scrollUntilVisible(last, 180, scrollable: scroll);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(last).bottom,
          lessThanOrEqualTo(tester.getRect(list).bottom),
        );
        await tester.tap(
          find.byKey(ValueKey('skill-visible-${cards.last.id}')),
        );
        expect(visible, (cards.last.id, false));
        // This page intentionally retains the old insertion-index contract.
        // ignore: deprecated_member_use
        final onReorder = tester.widget<ReorderableListView>(list).onReorder;
        expect(onReorder, isNotNull);
        onReorder!(1, 0);
        expect(reordered, (1, 0));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'DOU partial pane keeps restore in content and rows off division',
    (tester) async {
      addTearDown(tester.view.reset);
      const division = Rect.fromLTWH(430, 0, 20, 675);
      await _pump(
        tester,
        const Size(960, 675),
        2,
        _screen(ready: true),
        data: const DouLayoutData(
          enabled: true,
          regions: [
            DouReservedRegion(
              id: 'hinge',
              kind: DouRegionKind.division,
              rect: division,
            ),
          ],
        ),
      );
      final header = tester.getRect(find.byType(NativePageHeader));
      final restore = tester.getRect(find.byKey(const Key('skill-restore')));
      expect(header.right, lessThanOrEqualTo(division.left));
      expect(restore.right, lessThanOrEqualTo(header.right));
      expect(restore.bottom, lessThanOrEqualTo(header.bottom));
      expect(
        tester.getRect(find.byKey(const Key('skill-card-list'))).right,
        lessThanOrEqualTo(division.left),
      );
      expect(find.byKey(const Key('skill-restore')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('DOU restore, visibility and drag stay disabled until ready', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    var restored = 0;
    await _pump(
      tester,
      const Size(430, 626),
      2,
      _screen(ready: false, onRestore: () => restored++),
    );
    final restore = find.byKey(const Key('skill-restore'));
    expect(tester.widget<TextButton>(restore).onPressed, isNull);
    await tester.tap(restore);
    expect(restored, 0);
    expect(
      tester
          .widget<CupertinoSwitch>(
            find.byKey(const ValueKey('skill-visible-card-0')),
          )
          .onChanged,
      isNull,
    );
    expect(
      tester
          .widget<ReorderableDragStartListener>(
            find.byType(ReorderableDragStartListener).first,
          )
          .enabled,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('non-DOU $platform retains original footer and left back', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      await _pump(
        tester,
        const Size(430, 626),
        2,
        _screen(ready: true),
        data: const DouLayoutData(),
        platform: platform,
      );
      final restore = tester.getRect(find.byKey(const Key('skill-restore')));
      final header = tester.getRect(find.byType(NativePageHeader));
      expect(restore.top, greaterThan(header.bottom));
      expect(restore.bottom, closeTo(614, .01));
      expect(restore.width, 390);
      expect(tester.getRect(find.byTooltip('返回')).left, 8);
      expect(find.byKey(const Key('skill-restore')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

List<HomeCard> _cards() => List.generate(
  12,
  (index) => HomeCard(
    id: 'card-$index',
    title: '合成卡片$index',
    subtitle: '保持原技能内容',
    status: HomeCardStatus.enabled,
    action: HomeAction.skill,
  ),
);

Widget _screen({required bool ready, VoidCallback? onRestore}) =>
    SkillCardSettingsScreen(
      cards: _cards(),
      preferences: const HomeCardPreferences(),
      ready: ready,
      readFailed: false,
      notice: '',
      onBack: () {},
      onRetry: () {},
      onVisible: (_, _) {},
      onReorder: (_, _) {},
      onRestore: onRestore ?? () {},
    );

Future<void> _pump(
  WidgetTester tester,
  Size size,
  double scale,
  Widget page, {
  DouLayoutData data = const DouLayoutData(enabled: true),
  TargetPlatform platform = TargetPlatform.iOS,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: platform),
      builder: (context, child) => DouLayoutScope(
        data: data,
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}
