import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/frosted_scroll_frame.dart';
import 'package:phone_agent/core/design/native_navigation_backdrop.dart';
import 'package:phone_agent/core/design/native_page_background.dart';
import 'package:phone_agent/features/home/presentation/controller/home_controller.dart';
import 'package:phone_agent/features/home/presentation/pages/home_page.dart';
import 'package:phone_agent/features/home/presentation/widgets/home_hero.dart';
import 'package:phone_agent/features/points/presentation/widgets/points_balance_badge.dart';
import 'package:phone_agent/features/shell/presentation/widgets/floating_navigation.dart';

Widget home({
  Future<void> Function()? refresh,
  VoidCallback? models,
  VoidCallback? points,
  ValueChanged<int>? selected,
  VoidCallback? dial,
}) => MaterialApp(
  home: Scaffold(
    body: NativePageBackground(
      child: Stack(
        children: [
          Positioned.fill(
            child: NativeNavigationBackdrop(
              contentInset: 110,
              child: HomePage(
                state: const HomeState(),
                modelName: '预览模型',
                onModels: models ?? () {},
                onEntry: (_) {},
                onRefresh: refresh ?? () async {},
                pointsBalance: 1250,
                onPoints: points ?? () {},
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: FloatingNavigation(
              selected: 0,
              onSelected: selected ?? (_) {},
              onDial: dial ?? () {},
            ),
          ),
        ],
      ),
    ),
  ),
);

void main() {
  testWidgets('home frosted edges align with the brand and raised navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var points = 0, selections = 0, dials = 0;
    await tester.pumpWidget(
      home(
        points: () => points++,
        selected: (_) => selections++,
        dial: () => dials++,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FrostedScrollFrame), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNWidgets(2));
    expect(find.byType(CustomScrollView), findsOneWidget);
    final frame = tester.widget<FrostedScrollFrame>(
      find.byType(FrostedScrollFrame),
    );
    final header = tester.getRect(find.byWidget(frame.header));
    final footer = tester.getRect(find.byWidget(frame.footer));
    final scroll = tester.getRect(find.byType(CustomScrollView));
    expect(scroll, tester.getRect(find.byType(HomePage)));
    expect(
      header.bottom - tester.getBottomRight(find.text('电话智能体 - 你的语音分身')).dy,
      closeTo(10, .1),
    );
    expect(
      tester.getTopLeft(find.byType(HomeHero)).dy,
      closeTo(header.bottom, .1),
    );
    expect(
      footer.top - tester.getTopLeft(find.byType(FloatingNavigation)).dy,
      closeTo(8, .1),
    );
    for (final finder in [
      find.text('PhoneAgent'),
      find.byType(PointsBalanceBadge),
      find.byType(FloatingNavigation),
    ]) {
      expect(
        find.ancestor(of: finder, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
    }
    expect(
      find.byKey(const ValueKey('navigation-background-wash')),
      findsOneWidget,
    );
    await tester.tap(find.byType(PointsBalanceBadge));
    await tester.tap(find.byKey(const ValueKey('tab-3')));
    await tester.tap(find.byKey(const ValueKey('assistantFab')));
    expect([points, selections, dials], [1, 1, 1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pull to refresh remains active and its spinner is not faded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final gate = Completer<void>();
    var refreshes = 0;
    var modelActions = 0;
    await tester.pumpWidget(
      home(
        refresh: () {
          refreshes++;
          return gate.future;
        },
        models: () => modelActions++,
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 350));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(refreshes, 1);
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    final frame = tester.widget<FrostedScrollFrame>(
      find.byType(FrostedScrollFrame),
    );
    expect(
      tester.getTopLeft(find.byType(RefreshProgressIndicator)).dy,
      greaterThanOrEqualTo(
        tester.getBottomRight(find.byWidget(frame.header)).dy,
      ),
    );
    expect(
      find.ancestor(
        of: find.byType(RefreshProgressIndicator),
        matching: find.byType(ShaderMask),
      ),
      findsNothing,
    );
    gate.complete();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('homeVoiceModelChip')));
    expect(modelActions, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact large text keeps its scrolling header unfaded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(home());
    await tester.pumpAndSettle();
    expect(find.text('PhoneAgent'), findsOneWidget);
    expect(find.byType(FrostedScrollFrame), findsNothing);
    expect(
      find.ancestor(
        of: find.text('PhoneAgent'),
        matching: find.byType(ShaderMask),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}
