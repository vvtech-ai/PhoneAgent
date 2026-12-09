import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/native_navigation_backdrop.dart';
import 'package:phone_agent/features/shell/presentation/widgets/dou_shell_navigation.dart';
import 'package:phone_agent/features/shell/presentation/widgets/floating_navigation.dart';
import 'package:phone_agent/features/shell/presentation/widgets/shell_page_layout.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('DOU layout transitions preserve page state scale=$scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      try {
        var starts = 0, disposals = 0, selected = 0;
        final selections = <int>[];
        Future<void> render(Size size) async {
          tester.view.physicalSize = size;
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
                body: StatefulBuilder(
                  builder: (context, rebuild) => ShellPageLayout(
                    page: _PageProbe(
                      onStart: () => starts++,
                      onDispose: () => disposals++,
                    ),
                    navigation: DouShellNavigation(
                      selected: selected,
                      taskBadgeCount: 120,
                      onSelected: (value) {
                        selections.add(value);
                        rebuild(() => selected = value);
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        const sizes = [
          Size(430, 626),
          Size(430, 650),
          Size(960, 675),
          Size(720, 960),
          Size(680, 430),
        ];
        for (final size in sizes) {
          await render(size);
          final side = size.width != 720;
          expect(
            find.byKey(
              ValueKey(side ? 'dou-side-navigation' : 'dou-bottom-navigation'),
            ),
            findsOneWidget,
          );
          expect(find.byKey(const ValueKey('assistantFab')), findsNothing);
          expect(find.bySemanticsLabel('打开拨号盘'), findsNothing);
          expect(starts, 1);
          expect(disposals, 0);
          expect(find.text('页面状态保留'), findsOneWidget);
          for (var index = 0; index < 4; index++) {
            final target = find.byKey(ValueKey('tab-$index'));
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            final rect = tester.getRect(target);
            expect(rect.width, greaterThanOrEqualTo(48));
            expect(rect.height, greaterThanOrEqualTo(48));
            expect(rect.right, lessThanOrEqualTo(size.width));
            expect(rect.bottom, lessThanOrEqualTo(size.height));
            await tester.tap(target);
            await tester.pumpAndSettle();
            final label = const ['首页', '联系人', '任务，120 条未读通知', '设置'][index];
            expect(
              tester
                      .getSemantics(find.bySemanticsLabel(label))
                      .flagsCollection
                      .isSelected ==
                  Tristate.isTrue,
              isTrue,
            );
          }
          if (!side) {
            final widths = [
              for (var i = 0; i < 4; i++)
                tester.getSize(find.byKey(ValueKey('tab-$i'))).width,
            ];
            expect(
              widths.every((width) => (width - widths.first).abs() < .01),
              isTrue,
            );
          }
          expect(tester.takeException(), isNull);
        }
        expect(selections, [
          for (var i = 0; i < sizes.length; i++) ...[0, 1, 2, 3],
        ]);
      } finally {
        semantics.dispose();
      }
    });
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'non-DOU $platform content reaches bottom while tabs clear the system inset',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        tester.view.padding = const FakeViewPadding(bottom: 34);
        addTearDown(tester.view.reset);
        var dials = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            home: Scaffold(
              body: ShellPageSafeArea(
                child: ShellPageLayout(
                  page: const SizedBox.expand(key: ValueKey('original-page')),
                  navigation: FloatingNavigation(
                    selected: 0,
                    onSelected: (_) {},
                    onDial: () => dials++,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('dou-side-navigation')), findsNothing);
        expect(
          find.byKey(const ValueKey('dou-bottom-navigation')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('navigation-background-wash')),
          findsOneWidget,
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('original-page'))),
          const Size(390, 844),
        );
        final nav = tester.getRect(find.byType(FloatingNavigation));
        expect(nav.bottom, 810);
        final page = tester.element(
          find.byKey(const ValueKey('original-page')),
        );
        expect(
          NativeNavigationBackdrop.contentInsetOf(page),
          FloatingNavigation.contentInset(page) + 34 + 2,
        );
        await tester.tap(find.byKey(const ValueKey('assistantFab')));
        expect(dials, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final edge in [DouBarEdge.leading, DouBarEdge.trailing]) {
    testWidgets(
      'side layout paints to the bottom and clears controls on $edge',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(466, 678);
        final leading = edge == DouBarEdge.leading;
        tester.view.padding = FakeViewPadding(
          top: 47,
          bottom: 34,
          left: leading ? 84 : 0,
          right: leading ? 0 : 84,
        );
        addTearDown(tester.view.reset);
        final insets = EdgeInsets.fromLTRB(
          leading ? 84 : 0,
          47,
          leading ? 0 : 84,
          34,
        );
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => DouLayoutScope(
              data: DouLayoutData(
                enabled: true,
                barEdge: edge,
                systemInsets: insets,
                regions: [
                  DouReservedRegion(
                    id: 'native-top',
                    kind: DouRegionKind.occlusion,
                    rect: Rect.fromLTWH(leading ? 0 : 382, 0, 84, 170),
                  ),
                ],
              ),
              child: child!,
            ),
            home: Scaffold(
              body: ShellPageSafeArea(
                child: ShellPageLayout(
                  page: Builder(
                    builder: (context) => ListView(
                      key: const ValueKey('native-inset-page'),
                      padding: EdgeInsets.only(
                        bottom: NativeNavigationBackdrop.contentInsetOf(
                          context,
                        ),
                      ),
                      children: const [
                        SizedBox(height: 900),
                        SizedBox(height: 48, key: ValueKey('last-row')),
                      ],
                    ),
                  ),
                  navigation: DouShellNavigation(
                    selected: 0,
                    onSelected: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final list = find.byKey(const ValueKey('native-inset-page'));
        final page = tester.getRect(list);
        expect(page.width, 382);
        expect(page.top, 47);
        expect(page.bottom, 678);
        expect(page.left, leading ? 84 : 0);
        final scroll = tester.state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)),
        );
        scroll.position.jumpTo(scroll.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byKey(const ValueKey('last-row'))).bottom,
          644,
        );
        final navigation = tester.getRect(
          find.byKey(const ValueKey('dou-side-navigation')),
        );
        expect(navigation.top, greaterThanOrEqualTo(170));
        expect(navigation.bottom, 644);
        expect(navigation.width, lessThanOrEqualTo(84));
        if (leading) {
          expect(navigation.right, lessThanOrEqualTo(page.left));
        } else {
          expect(navigation.left, greaterThanOrEqualTo(page.right));
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}

class _PageProbe extends StatefulWidget {
  const _PageProbe({required this.onStart, required this.onDispose});
  final VoidCallback onStart, onDispose;
  @override
  State<_PageProbe> createState() => _PageProbeState();
}

class _PageProbeState extends State<_PageProbe> {
  @override
  void initState() {
    super.initState();
    widget.onStart();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Center(child: Text('页面状态保留'));
}
