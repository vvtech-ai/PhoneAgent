import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/app/translation_history_providers.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/core/design/dou/dou_page_layout.dart';
import 'package:phone_agent/features/translation_history/domain/translation_history.dart';
import 'package:phone_agent/features/translation_history/presentation/controller/translation_history_controller.dart';
import 'package:phone_agent/features/translation_history/presentation/pages/translation_history_route.dart';
import 'dou_resize_cycle.dart';

class _Repository implements TranslationHistoryRepository {
  @override
  Future<TranslationHistory> load(String callId) =>
      throw StateError('no network');
}

class _History extends TranslationHistoryController {
  _History() : super(_Repository(), 'synthetic') {
    state = const TranslationHistoryState(
      content: TranslationHistoryContent(
        '合成翻译对象',
        '12025550100',
        '合成时间',
        '00:12',
        [TranslationRow(false, '原翻译正文', 'Original transcript')],
        false,
      ),
    );
  }
}

void main() {
  for (final dou in [true, false]) {
    for (final leading in [false, true]) {
      testWidgets(
        'history consumes system side inset once DOU=$dou leading=$leading',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(466, 678);
          final inset = FakeViewPadding(
            left: leading ? 84 : 0,
            right: leading ? 0 : 84,
            bottom: 34,
          );
          tester.view.padding = inset;
          tester.view.viewPadding = inset;
          addTearDown(tester.view.reset);
          final history = _History();
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                translationHistoryControllerProvider.overrideWith(
                  (ref, id) => history,
                ),
              ],
              child: MaterialApp(
                theme: ThemeData(platform: TargetPlatform.iOS),
                builder: (context, child) => DouLayoutScope(
                  data: DouLayoutData(
                    enabled: dou,
                    barEdge: leading ? DouBarEdge.leading : DouBarEdge.trailing,
                    systemInsets: EdgeInsets.only(
                      left: leading ? 84 : 0,
                      right: leading ? 0 : 84,
                      bottom: 34,
                    ),
                  ),
                  child: child!,
                ),
                home: const TranslationHistoryRoute(callId: 'synthetic'),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final host = tester.getRect(find.byType(DouPageLayout));
          expect(host.width, dou ? 466 : 382);
          final close = tester.getRect(
            find.byKey(const ValueKey('close-translation')),
          );
          if (dou) {
            expect(
              leading ? close.right : close.left,
              leading ? lessThanOrEqualTo(84) : greaterThanOrEqualTo(382),
            );
            await douResizeCycle(tester, label: 'translation-history');
            expect(find.text('原翻译正文'), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
