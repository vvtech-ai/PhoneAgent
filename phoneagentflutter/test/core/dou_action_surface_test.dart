import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_action_surface.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';

void main() {
  testWidgets(
    'material settings keep the same editor and real control bounds',
    (tester) async {
      var taps = 0;
      final text = TextEditingController(text: '保留草稿');
      addTearDown(text.dispose);
      Widget page({bool solid = false, bool contrast = false}) => MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(highContrast: contrast),
          child: DouLayoutScope(
            data: DouLayoutData(enabled: true, reduceTransparency: solid),
            child: TooltipVisibility(visible: false, child: child!),
          ),
        ),
        home: Scaffold(
          body: Column(
            children: [
              DouActionSurface(child: TextField(controller: text)),
              SizedBox(
                width: 84,
                child: DouActionGroup(
                  children: [
                    IconButton(
                      key: const Key('original-action'),
                      tooltip: '原操作',
                      onPressed: () => taps++,
                      icon: const Icon(Icons.volume_up),
                    ),
                    const IconButton(
                      tooltip: '禁用操作',
                      onPressed: null,
                      icon: Icon(Icons.mic_off),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpWidget(page());
      final state = tester.state(find.byType(EditableText));
      expect(
        tester
            .widgetList<BackdropFilter>(find.byType(BackdropFilter))
            .every((filter) => filter.enabled),
        isTrue,
      );
      await tester.tap(find.byKey(const Key('original-action')));
      expect(taps, 1);
      final rect = tester.getRect(find.byKey(const Key('original-action')));
      expect(rect.height, greaterThanOrEqualTo(48));
      for (final settings in [(true, false), (false, true), (false, false)]) {
        await tester.pumpWidget(
          page(solid: settings.$1, contrast: settings.$2),
        );
        expect(tester.state(find.byType(EditableText)), same(state));
        expect(text.text, '保留草稿');
        expect(
          tester
              .widgetList<BackdropFilter>(find.byType(BackdropFilter))
              .every(
                (filter) => filter.enabled == !(settings.$1 || settings.$2),
              ),
          isTrue,
        );
        expect(tester.getRect(find.byKey(const Key('original-action'))), rect);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'round back preserves its callback, disabled state and touch size',
    (tester) async {
      var backs = 0;
      Widget page(bool busy) => MaterialApp(
        home: DouLayoutScope(
          data: const DouLayoutData(enabled: true),
          child: Scaffold(
            body: DouRailBackButton(
              buttonKey: const Key('back'),
              label: '返回设置',
              onPressed: busy ? null : () => backs++,
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(false));
      final rect = tester.getRect(find.byKey(const Key('back')));
      final arrow = find.byIcon(Icons.arrow_back_ios_new);
      expect(tester.widget<Icon>(arrow).size, 19);
      expect(tester.getCenter(arrow), rect.center);
      expect(rect.width, greaterThanOrEqualTo(48));
      expect(rect.height, greaterThanOrEqualTo(48));
      await tester.tap(find.byKey(const Key('back')));
      expect(backs, 1);
      await tester.pumpWidget(page(true));
      expect(
        tester.widget<IconButton>(find.byKey(const Key('back'))).onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('back')));
      expect(backs, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
