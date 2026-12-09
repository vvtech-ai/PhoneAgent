import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/dou/dou_layout_scope.dart';
import 'package:phone_agent/features/translation/presentation/widgets/native_translation_dial_summary.dart';

void main() {
  for (final width in [240.0, 466.0, 951.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'DOU keeps model left and languages right without shrinking text $width/$scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 951);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final calls = [0, 0];
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: DouLayoutScope(
                  data: const DouLayoutData(enabled: true),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: NativeTranslationDialSummary(
                      model: '服务器翻译模型完整名称 GPT Live Translate',
                      multiplier: 1.25,
                      languages: '我方 中文  ⇄  英文 对方',
                      translationEnabled: true,
                      onModel: () => calls[0]++,
                      onLanguages: () => calls[1]++,
                    ),
                  ),
                ),
              ),
            ),
          );
          final model = find.byKey(const Key('translation-model-open'));
          final languages = find.byKey(const Key('translation-presets-open'));
          final a = tester.getRect(model), b = tester.getRect(languages);
          expect(a.right, lessThanOrEqualTo(b.left));
          expect(a.center.dy, closeTo(b.center.dy, .01));
          expect(a.height, greaterThanOrEqualTo(48));
          expect(b.height, greaterThanOrEqualTo(48));
          expect(b.right, closeTo(width - 24, .01));
          final name = find.text('服务器翻译模型完整名称 GPT Live Translate');
          final rate = find.text('×1.25');
          final languageLabel = find.text('我方 中文  ⇄  英文 对方');
          for (final label in [name, rate, languageLabel]) {
            expect(tester.widget<Text>(label).maxLines, 1);
            expect(tester.getCenter(label).dy, closeTo(a.center.dy, .01));
          }
          expect(
            tester.getRect(name).right,
            lessThan(tester.getRect(rate).left),
          );
          await tester.tap(model);
          await tester.tap(languages);
          expect(calls, [1, 1]);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final width in [320.0, 390.0]) {
    testWidgets('long server name preserves rate and language entry $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const name = '服务器翻译模型完整名称 GPT Live Translate';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: NativeTranslationDialSummary(
                model: name,
                multiplier: 1.25,
                languages: '我方 中文  ⇄  英文 对方',
                translationEnabled: true,
                onModel: () {},
                onLanguages: () {},
              ),
            ),
          ),
        ),
      );
      final model = find.byKey(const Key('translation-model-open'));
      final language = find.byKey(const Key('translation-presets-open'));
      expect(tester.getRect(model).overlaps(tester.getRect(language)), isFalse);
      expect(tester.getBottomRight(language).dx, closeTo(width - 24, .01));
      expect(find.text('×1.25'), findsOneWidget);
      final label = tester.widget<Text>(find.text(name));
      expect(label.maxLines, 1);
      expect(label.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('disabled translation uses shared off label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NativeTranslationDialSummary(
            model: '服务端名称',
            languages: '我方 中文 ⇄ 英文 对方',
            translationEnabled: false,
            onModel: () {},
            onLanguages: () {},
          ),
        ),
      ),
    );
    expect(find.text('实时翻译  关'), findsOneWidget);
    expect(find.textContaining('我方'), findsNothing);
  });
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final large in [false, true]) {
      testWidgets('dial summary alignment and entries $platform large=$large', (
        tester,
      ) async {
        final width = large ? 240.0 : 390.0;
        tester.view.physicalSize = Size(width, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        var models = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
              child: child!,
            ),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: NativeTranslationDialSummary(
                  model: 'Gemini',
                  languages: '中文 ⇄ 英文',
                  translationEnabled: true,
                  multiplier: .9,
                  onModel: () => models++,
                  onLanguages: null,
                ),
              ),
            ),
          ),
        );
        final model = find.byKey(const Key('translation-model-open'));
        final languages = find.byKey(const Key('translation-presets-open'));
        expect(tester.getTopLeft(model).dx, closeTo(24, .01));
        if (!large) {
          expect(
            tester.getTopLeft(languages).dy,
            closeTo(tester.getTopLeft(model).dy, .01),
          );
          expect(tester.getBottomRight(languages).dx, closeTo(width - 24, .01));
        } else {
          expect(
            tester.getTopLeft(languages).dy,
            greaterThan(tester.getTopLeft(model).dy),
          );
        }
        await tester.tap(model);
        await tester.tap(languages);
        expect(models, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
