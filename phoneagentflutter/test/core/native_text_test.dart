import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/android_font_weight.dart';
import 'package:phone_agent/core/design/native_text.dart';

void main() {
  testWidgets(
    'resolves inherited weights and keeps explicit axes and system bold',
    (tester) async {
      const sample = '会员 1,500';
      Future<TextStyle> render({
        required bool verified,
        bool bold = false,
        TextStyle local = const TextStyle(fontSize: 16),
        TextStyle inherited = const TextStyle(fontWeight: FontWeight.w700),
      }) async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(boldText: bold),
              child: AndroidFontWeight(
                verifiedMiSans: verified,
                child: DefaultTextStyle(
                  style: inherited,
                  child: NativeText(
                    sample,
                    style: local,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
        );
        final text = tester.widget<Text>(find.text(sample));
        expect(text.maxLines, 1);
        expect(text.overflow, TextOverflow.ellipsis);
        return tester.widget<RichText>(find.byType(RichText)).text.style!;
      }

      final calibrated = await render(verified: true);
      expect(calibrated.fontWeight, FontWeight.w700);
      expect(calibrated.fontSize, 16);
      expect(calibrated.fontVariations, const [FontVariation.weight(520)]);
      expect((await render(verified: false)).fontVariations, isNull);

      final explicit = await render(
        verified: true,
        inherited: const TextStyle(
          fontWeight: FontWeight.w700,
          fontVariations: [FontVariation.weight(610)],
        ),
      );
      expect(explicit.fontVariations, const [FontVariation.weight(610)]);

      final explicitLocal = await render(
        verified: true,
        local: const TextStyle(fontVariations: [FontVariation.weight(590)]),
      );
      expect(explicitLocal.fontVariations, const [FontVariation.weight(590)]);

      final systemBold = await render(verified: true, bold: true);
      expect(systemBold.fontWeight, FontWeight.bold);
      expect(systemBold.fontVariations, isNull);
    },
  );
}
