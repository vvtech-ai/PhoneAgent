import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/native_page_background.dart';
import 'package:phone_agent/core/design/native_page_header.dart';

void main() {
  testWidgets('narrow large header operations scroll fully into the header', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 626);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: DouLayoutScope(
            data: const DouLayoutData(enabled: true),
            child: child!,
          ),
        ),
        home: Scaffold(
          body: NativePageBackground(
            child: Column(
              children: [
                NativePageHeader(
                  title: '会员与积分',
                  onBack: () {},
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final label in ['用量', '订单与发票'])
                        TextButton(
                          onPressed: () => calls.add(label),
                          child: Text(label),
                        ),
                    ],
                  ),
                ),
                const Expanded(child: Center(child: Text('正文'))),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final header = tester.getRect(find.byType(NativePageHeader));
    for (final label in ['用量', '订单与发票']) {
      final action = find.widgetWithText(TextButton, label);
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      final bounds = tester.getRect(action);
      expect(bounds.top, greaterThanOrEqualTo(header.top));
      expect(bounds.bottom, lessThanOrEqualTo(header.bottom));
      expect(bounds.right, lessThanOrEqualTo(header.right));
      await tester.tap(action);
    }
    expect(calls, ['用量', '订单与发票']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'division uses pane width without changing view or editor owner',
    (tester) async {
      tester.view.physicalSize = const Size(951, 669);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = TextEditingController(text: '折叠草稿');
      addTearDown(controller.dispose);
      DouLayoutMetrics? metrics;
      Size? viewSize;
      Widget page(bool folded) => MaterialApp(
        builder: (context, child) => DouLayoutScope(
          data: DouLayoutData(
            enabled: true,
            regions: folded
                ? const [
                    DouReservedRegion(
                      id: 'fold',
                      kind: DouRegionKind.division,
                      rect: Rect.fromLTWH(455.5, 0, 40, 669),
                    ),
                  ]
                : const [],
          ),
          child: child!,
        ),
        home: Scaffold(
          body: NativePageBackground(
            child: Builder(
              builder: (context) {
                metrics = DouLayoutScope.metricsOf(context);
                viewSize = MediaQuery.sizeOf(context);
                return TextField(controller: controller);
              },
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(false));
      await tester.pumpAndSettle();
      final editor = tester.state(find.byType(EditableText));
      expect(metrics!.wide, isTrue);
      await tester.pumpWidget(page(true));
      await tester.pumpAndSettle();
      expect(metrics!.wide, isFalse);
      expect(metrics!.sideRail, isTrue);
      expect(viewSize, const Size(951, 669));
      expect(
        tester.getRect(find.byType(TextField)).right,
        lessThanOrEqualTo(455.5),
      );
      expect(
        identical(editor, tester.state(find.byType(EditableText))),
        isTrue,
      );
      expect(controller.text, '折叠草稿');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('DOU page actions move once and remain current across layouts', (
    tester,
  ) async {
    var saves = 0, backs = 0;
    final input = TextEditingController(text: '保留编辑内容');
    addTearDown(input.dispose);
    for (final size in [
      const Size(430, 626),
      const Size(960, 675),
      const Size(720, 960),
      const Size(680, 430),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => DouLayoutScope(
            data: const DouLayoutData(enabled: true),
            child: child!,
          ),
          home: Scaffold(
            body: NativePageBackground(
              child: Column(
                children: [
                  NativePageHeader(
                    title: '编辑设置',
                    backKey: const Key('back'),
                    onBack: () => backs++,
                    trailing: TextButton(
                      key: const Key('save'),
                      onPressed: () => saves++,
                      child: const Text('保存'),
                    ),
                  ),
                  Expanded(
                    child: ListView(children: [TextField(controller: input)]),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('back')), findsOneWidget);
      expect(find.byKey(const Key('save')), findsOneWidget);
      expect(find.text('编辑设置'), findsOneWidget);
      final save = tester.getRect(find.byKey(const Key('save')));
      if (size.width < 600 || size.width > size.height) {
        // v1.1.0 keeps original top-right actions in the content header.
        expect(save.right, lessThanOrEqualTo(size.width - 72));
        expect(
          tester.getRect(find.byKey(const Key('back'))).left,
          greaterThan(size.width - 120),
        );
      }
      await tester.tap(find.byKey(const Key('save')));
      await tester.tap(find.byKey(const Key('back')));
      expect(input.text, '保留编辑内容');
      expect(tester.takeException(), isNull);
    }
    expect(saves, 4);
    expect(backs, 4);
    await tester.pumpWidget(const SizedBox());
    tester.view.reset();
  });

  testWidgets('legacy page retains original header placement on wide view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 675);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NativePageBackground(
            child: Column(
              children: [
                NativePageHeader(
                  title: '设置',
                  onBack: () {},
                  backKey: const Key('back'),
                ),
                const Expanded(child: SizedBox()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const Key('back'))).left, lessThan(60));
    expect(find.byKey(const ValueKey('dou-page-action-scroll')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
