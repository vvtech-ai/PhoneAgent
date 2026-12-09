import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/native_setting_controls.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/settings/presentation/pages/about_page.dart';
import 'package:phone_agent/features/settings/presentation/pages/settings_page.dart';

void main() {
  for (final dou in [true, false]) {
    testWidgets(
      'settings and about navigation cards use transient feedback (DOU=$dou)',
      (tester) async {
        const settingsKey = Key('settings-memory');
        const aboutKey = ValueKey('about-userAgreement');
        var settingsCalls = 0;
        var aboutCalls = 0;
        await tester.pumpWidget(
          MaterialApp(
            builder: (_, child) => DouLayoutScope(
              data: DouLayoutData(enabled: dou),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: SettingsPage(
                  onOpen: (_) {
                    settingsCalls++;
                    Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => AboutPage(
                          version: '',
                          onDocument: (_) => aboutCalls++,
                        ),
                      ),
                    );
                  },
                  developer: false,
                  modelSummary: '',
                  originalSummary: '',
                ),
              ),
            ),
          ),
        );
        void check(Key key) {
          final card = find.byKey(key);
          final ink = tester.widget<InkWell>(
            find.descendant(of: card, matching: find.byType(InkWell)),
          );
          if (dou) {
            expect(
              ink.overlayColor?.resolve({WidgetState.hovered}),
              Colors.transparent,
            );
            expect(
              ink.overlayColor?.resolve({WidgetState.focused}),
              Colors.transparent,
            );
            expect(
              ink.overlayColor?.resolve({
                WidgetState.pressed,
                WidgetState.focused,
              }),
              isNull,
            );
          } else {
            expect(ink.overlayColor, isNull);
          }
        }

        check(settingsKey);
        await tester.tap(find.byKey(settingsKey));
        await tester.pumpAndSettle();
        check(aboutKey);
        await tester.tap(find.byKey(aboutKey));
        expect(aboutCalls, 1);
        Navigator.of(tester.element(find.byKey(aboutKey))).pop();
        await tester.pumpAndSettle();
        check(settingsKey);
        expect(settingsCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('action busy and read-only card roles are distinct', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final kind in ['active', 'busy', 'read-only']) {
        var calls = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NativeSettingCard(
                title: '标题',
                subtitle: '说明',
                value: '当前值 ›',
                isAction: kind == 'busy',
                onTap: kind == 'active' ? () => calls++ : null,
              ),
            ),
          ),
        );
        final finder = find.bySemanticsLabel('标题，说明，当前值');
        final node = tester.getSemantics(finder);
        expect(node.flagsCollection.isButton, kind != 'read-only');
        expect(
          node.getSemanticsData().hasAction(SemanticsAction.tap),
          kind == 'active',
        );
        if (kind == 'busy') {
          expect(node.flagsCollection.isEnabled == Tristate.isTrue, isFalse);
        }
        await tester.tap(finder);
        expect(calls, kind == 'active' ? 1 : 0);
      }
    } finally {
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    }
  });
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final large in [false, true]) {
      testWidgets(
        '$platform setting entries remain named while busy large=$large',
        (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final semantics = tester.ensureSemantics();
          final calls = <SettingsDestination>[];
          try {
            await tester.pumpWidget(
              MaterialApp(
                home: MediaQuery(
                  data: MediaQueryData(
                    size: const Size(320, 568),
                    textScaler: TextScaler.linear(large ? 2 : 1),
                  ),
                  child: Scaffold(
                    body: SettingsPage(
                      onOpen: calls.add,
                      developer: true,
                      modelSummary: '合成模型',
                      originalSummary: '关闭',
                      identitySummary: '已填写',
                    ),
                  ),
                ),
              ),
            );
            for (final destination in const [
              SettingsDestination.models,
              SettingsDestination.homeCards,
              SettingsDestination.memory,
              SettingsDestination.originalAudio,
              SettingsDestination.about,
              SettingsDestination.developer,
              SettingsDestination.logout,
            ]) {
              final key = find.byKey(Key('settings-${destination.name}'));
              if (key.evaluate().isEmpty) {
                await tester.scrollUntilVisible(
                  key,
                  160,
                  scrollable: find.byType(Scrollable).last,
                );
              }
              await Scrollable.ensureVisible(
                tester.element(key),
                alignment: .35,
              );
              await tester.pumpAndSettle();
              final card = destination == SettingsDestination.logout
                  ? null
                  : tester.widget<NativeSettingCard>(key);
              final label = card == null
                  ? '退出登录'
                  : [
                      card.title,
                      card.subtitle,
                      card.value.replaceAll('›', '').trim(),
                    ].where((value) => value.isNotEmpty).join('，');
              final node = tester.getSemantics(find.bySemanticsLabel(label));
              expect(node.flagsCollection.isButton, isTrue);
              expect(node.flagsCollection.isEnabled == Tristate.isTrue, true);
              expect(
                node.getSemanticsData().hasAction(SemanticsAction.tap),
                true,
              );
              expect(tester.getSize(key).height, greaterThanOrEqualTo(48));
              final before = calls.length;
              await tester.tap(key);
              await tester.pumpAndSettle();
              expect(calls.length, before + 1);
              expect(tester.takeException(), isNull);
            }
          } finally {
            await tester.pumpWidget(const SizedBox());
            semantics.dispose();
          }
        },
        variant: TargetPlatformVariant({platform}),
      );
    }
  }
}
