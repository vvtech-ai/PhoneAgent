import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/contacts/presentation/widgets/contact_profile_action.dart';

void main() {
  for (final primary in [true, false]) {
    testWidgets(
      'DOU rail action keeps full label, color and one callback primary=$primary',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          var calls = 0;
          final label = primary ? '拨打电话' : '发起任务';
          final icon = primary ? Icons.call_outlined : Icons.add_task_outlined;
          await tester.pumpWidget(
            MaterialApp(
              home: DouLayoutScope(
                data: const DouLayoutData(enabled: true),
                child: Center(
                  child: SizedBox(
                    width: 84,
                    child: ContactProfileAction(
                      label: label,
                      primary: primary,
                      rail: true,
                      onTap: () => calls++,
                    ),
                  ),
                ),
              ),
            ),
          );
          final bounds = tester.getRect(find.byType(ContactProfileAction));
          expect(bounds.width, greaterThanOrEqualTo(48));
          expect(bounds.height, greaterThanOrEqualTo(48));
          expect(
            tester.getBottomLeft(find.byIcon(icon)).dy,
            lessThan(tester.getTopLeft(find.text(label)).dy),
          );
          expect(
            tester.widget<Icon>(find.byIcon(icon)).color,
            primary ? const Color(0xFF248843) : const Color(0xFF0071EB),
          );
          final action = find.bySemanticsLabel(label);
          expect(action, findsOneWidget);
          expect(tester.getSemantics(action).flagsCollection.isButton, isTrue);
          await tester.tap(find.text(label));
          expect(calls, 1);
          await tester.pumpWidget(
            MaterialApp(
              home: DouLayoutScope(
                data: const DouLayoutData(enabled: true),
                child: ContactProfileAction(
                  label: label,
                  primary: primary,
                  rail: true,
                  onTap: null,
                ),
              ),
            ),
          );
          expect(
            tester
                    .getSemantics(find.bySemanticsLabel(label))
                    .flagsCollection
                    .isEnabled ==
                Tristate.isTrue,
            isFalse,
          );
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      },
    );
  }
  testWidgets(
    'ordinary and DOU high-layout body retain original action presentation',
    (tester) async {
      for (final enabled in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            home: DouLayoutScope(
              data: DouLayoutData(enabled: enabled),
              child: ContactProfileAction(
                label: '拨打电话',
                primary: true,
                onTap: () {},
              ),
            ),
          ),
        );
        expect(find.byIcon(Icons.call_outlined), findsNothing);
        expect(find.text('拨打电话'), findsOneWidget);
        expect(
          tester.widget<Text>(find.text('拨打电话')).style!.color,
          Colors.white,
        );
      }
    },
  );
}
