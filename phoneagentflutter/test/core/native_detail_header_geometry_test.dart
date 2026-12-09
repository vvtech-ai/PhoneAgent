import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/android_bundled_font.dart';
import 'package:phone_agent/core/design/android_font_weight.dart';
import 'package:phone_agent/core/design/native_detail_header.dart';

void main() {
  testWidgets('bundled Android title keeps a lighter system back glyph', (
    tester,
  ) async {
    const title = '账号管理';
    var backs = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          platform: TargetPlatform.android,
          fontFamily: AndroidBundledFont.familyName,
        ),
        home: Scaffold(
          body: NativeDetailHeader(title: title, onBack: () => backs++),
        ),
      ),
    );
    final arrow = tester.widget<Text>(find.text('‹'));
    expect(arrow.style!.fontFamily, 'sans-serif');
    expect(arrow.style!.fontWeight, FontWeight.w600);
    expect(arrow.textScaler, TextScaler.noScaling);
    final titleText = find.descendant(
      of: find.text(title),
      matching: find.byType(RichText),
    );
    expect(
      tester.widget<RichText>(titleText).text.style!.fontFamily,
      AndroidBundledFont.familyName,
    );
    final back = find.byTooltip('返回');
    expect(tester.getSize(back), const Size.square(48));
    await tester.tap(back);
    expect(backs, 1);
  });

  testWidgets('verified Android font profile updates an existing header', (
    tester,
  ) async {
    const title = '账号管理';
    final verified = ValueNotifier(false);
    addTearDown(verified.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder(
          valueListenable: verified,
          builder: (context, enabled, child) =>
              AndroidFontWeight(verifiedMiSans: enabled, child: child!),
          child: const Scaffold(
            body: NativeDetailHeader(title: title, onBack: null),
          ),
        ),
      ),
    );
    final header = tester.element(find.byType(NativeDetailHeader));
    TextStyle style() => tester.widget<Text>(find.text(title)).style!;
    expect(style().fontVariations, isNull);
    verified.value = true;
    await tester.pump();
    expect(tester.element(find.byType(NativeDetailHeader)), same(header));
    expect(style().fontWeight, FontWeight.w800);
    expect(style().fontVariations, const [FontVariation.weight(630)]);
    expect(style().fontSize, 28);
    expect(style().height, 40 / 28);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('$platform detail native line region scale=$scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(411, 820);
        addTearDown(tester.view.reset);
        var backs = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: Column(
                  children: [
                    NativeDetailHeader(title: '语音大模型', onBack: () => backs++),
                    const SizedBox(key: ValueKey('detail-body'), height: 20),
                  ],
                ),
              ),
            ),
          ),
        );
        final header = find.byType(NativeDetailHeader);
        expect(tester.getSize(find.text('语音大模型')).height, 40 * scale);
        expect(tester.getSize(header).height, 16 + 40 * scale);
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('detail-body'))).dy,
          tester.getRect(header).bottom,
        );
        final arrow = tester.widget<Text>(find.text('‹'));
        expect(arrow.style!.fontWeight, FontWeight.w700);
        final back = find.byTooltip('返回');
        expect(tester.getSize(back), const Size.square(48));
        expect(
          tester.getCenter(back).dy,
          closeTo(tester.getCenter(find.text('语音大模型')).dy, .1),
        );
        await tester.tap(back);
        expect(backs, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
