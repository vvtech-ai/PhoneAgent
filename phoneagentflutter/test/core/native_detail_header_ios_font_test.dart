import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/settings/presentation/pages/account_page.dart';

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('account title keeps its visual weight on $platform', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        var backed = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: AccountPage(onDelete: () {}, onBack: () => backed++),
          ),
        );
        final title = tester.widget<Text>(find.text('账号管理'));
        expect(title.style!.fontSize, 28);
        expect(title.style!.height, 40 / 28);
        expect(title.style!.letterSpacing, 0);
        expect(title.style!.color, const Color(0xFF111111));
        if (platform == TargetPlatform.iOS) {
          expect(title.style!.fontWeight, FontWeight.w700);
          expect(title.style!.fontVariations, const [
            FontVariation('wght', 800),
          ]);
        } else {
          expect(title.style!.fontWeight, FontWeight.w800);
          expect(title.style!.fontVariations, isNull);
        }
        await tester.tap(find.byTooltip('返回'));
        expect(backed, 1);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
