import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/translation/domain/translation_call_view.dart';
import 'package:phone_agent/features/translation/presentation/widgets/translation_call_identity.dart';

void main() {
  for (final dou in [false, true]) {
    testWidgets(
      'translation target preserves ordinary truncation and DOU full wrapping $dou',
      (tester) async {
        const target = '+12025550101（合成翻译通话联系人名称用于大字换行）';
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DouLayoutScope(
                data: DouLayoutData(enabled: dou),
                child: MediaQuery(
                  data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                  // Production DouCallLayout owns identity scrolling; the
                  // identity widget does not add a nested scroll owner.
                  child: const SingleChildScrollView(
                    child: SizedBox(
                      width: 240,
                      child: TranslationCallIdentity(
                        target: target,
                        state: TranslationCallView(
                          phase: TranslationPhase.translating,
                          elapsedSeconds: 65,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final text = tester.widget<Text>(find.text(target));
        expect(text.maxLines, dou ? isNull : 1);
        expect(
          text.overflow,
          dou ? TextOverflow.visible : TextOverflow.ellipsis,
        );
        expect(text.textAlign, dou ? TextAlign.center : null);
        expect(find.text('01:05'), findsOneWidget);
        await tester.ensureVisible(find.text('01:05'));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
