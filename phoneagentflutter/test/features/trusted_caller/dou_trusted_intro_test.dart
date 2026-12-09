import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../dou/dou_resize_cycle.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/trusted_caller/presentation/pages/trusted_caller_introduction_page.dart';

void main() {
  for (final size in const [
    Size(430, 626),
    Size(430, 650),
    Size(960, 675),
    Size(720, 960),
    Size(680, 430),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('DOU trusted introduction $size scale=$scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        var started = 0;
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => DouLayoutScope(
              data: const DouLayoutData(enabled: true),
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true,
                ),
                child: child!,
              ),
            ),
            home: TrustedCallerIntroductionPage(
              onStart: () => started++,
              onExit: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        final surface = find
            .descendant(
              of: find.byType(Scaffold),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is DecoratedBox &&
                    widget.decoration is BoxDecoration &&
                    (widget.decoration as BoxDecoration).gradient != null,
              ),
            )
            .first;
        expect(tester.getSize(surface), size);
        final start = find.byKey(const Key('trusted-introduction-start'));
        if (size.height >= 580 && scale == 1) {
          expect(
            tester.getRect(start).bottom,
            lessThanOrEqualTo(size.height),
            reason: 'normal DOU start must be visible without scrolling',
          );
        }
        await tester.ensureVisible(start);
        await douResizeCycle(tester, target: start, label: 'trusted-introduction');
        await tester.pumpAndSettle();
        await tester.tap(start);
        await tester.tap(start);
        expect(started, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
