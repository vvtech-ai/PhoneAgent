import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/core/design/android_font_weight.dart';
import 'package:phone_agent/features/commerce/domain/commerce_catalog.dart';
import 'package:phone_agent/features/commerce/presentation/controller/catalog_controller.dart';
import 'package:phone_agent/features/commerce/presentation/pages/membership_page.dart';

import 'membership_reference_fixture.dart';

Text _benefitTitle(WidgetTester tester, String title) => tester.widget<Text>(
  find.byWidgetPredicate(
    (widget) => widget is Text && widget.textSpan?.toPlainText() == title,
  ),
);

void main() {
  for (final invertedConfiguration in [false, true]) {
    testWidgets(
      'four tiers preserve each published row style while switching; inverted=$invertedConfiguration',
      (tester) async {
        final reference = membershipReferenceFixture('FREE');
        final source = reference.catalog!;
        final benefitsByLevel = <String, Map<String, Object?>>{
          for (final level in membershipLevels)
            level: {
              ...source.benefitsByLevel[level]!,
              'displayOptions': {
                'monthlyPoints': {
                  'fontSize': (level == 'FREE') == invertedConfiguration
                      ? 'LARGE'
                      : 'REGULAR',
                },
              },
              'displayItems': [
                {
                  'id': 'lead',
                  'title': '$level 重点权益',
                  'description': '$level 的权益说明',
                  'fontSize': (level == 'FREE') == invertedConfiguration
                      ? 'LARGE'
                      : 'REGULAR',
                },
                {
                  'id': 'ordinary',
                  'title': '$level 常规权益',
                  'description': '常规说明',
                  'fontSize': 'REGULAR',
                },
              ],
            },
        };
        final catalog = CommerceCatalog(
          configVersionId: source.configVersionId,
          revisionNo: source.revisionNo,
          agreementVersion: source.agreementVersion,
          agreementUrl: source.agreementUrl,
          supportEmail: source.supportEmail,
          products: source.products,
          benefitsByLevel: benefitsByLevel,
        );
        var selectedLevel = 'FREE';
        final selectedByTap = <String>[];
        await tester.pumpWidget(
          AndroidFontWeight(
            verifiedMiSans: invertedConfiguration,
            child: MaterialApp(
              home: StatefulBuilder(
                builder: (context, setState) => MembershipPage(
                  state: CatalogState(
                    catalog: catalog,
                    membership: reference.membership,
                    selectedLevel: selectedLevel,
                    channelAvailable: true,
                  ),
                  availablePoints: 2850,
                  heldPoints: 0,
                  onBack: () {},
                  onRefresh: () async {},
                  onPoints: () {},
                  onOrders: () {},
                  onLedger: () {},
                  onBuy: () {},
                  onLevel: (level) {
                    selectedByTap.add(level);
                    setState(() => selectedLevel = level);
                  },
                  onMonths: (_) {},
                  onSupport: () {},
                  onRestore: () {},
                ),
              ),
            ),
          ),
        );

        for (final level in [
          'FREE',
          'BASIC',
          'PLUS',
          'PREMIUM',
          'PLUS',
          'BASIC',
          'FREE',
        ]) {
          await tester.tap(find.text(membershipName(level)));
          await tester.pumpAndSettle();
          expect(selectedLevel, level);
          final large = (level == 'FREE') == invertedConfiguration;
          expect(
            _benefitTitle(tester, '$level 重点权益').style!.fontSize,
            large ? 18 : 13,
          );
          final ordinary = _benefitTitle(tester, '$level 常规权益').style!;
          expect(ordinary.fontSize, 13);
          expect(ordinary.fontWeight, FontWeight.w600);
          expect(
            ordinary.fontVariations,
            invertedConfiguration ? const [FontVariation.weight(450)] : null,
          );
          expect(
            tester.widget<Text>(find.text('$level 的权益说明')).style!.fontSize,
            large ? 13 : 11,
          );
          if (level != 'FREE') {
            expect(
              _benefitTitle(
                tester,
                '每月到账 ${level == 'BASIC'
                    ? '4,500'
                    : level == 'PLUS'
                    ? '8,000'
                    : '16,000'} 积分',
              ).style!.fontSize,
              large ? 18 : 13,
            );
          }
          expect(tester.takeException(), isNull);
        }
        await tester.tap(find.text('高级'));
        await tester.tap(find.text('免费'));
        await tester.tap(find.text('中级'));
        await tester.pumpAndSettle();
        expect(selectedLevel, 'PLUS');
        expect(
          _benefitTitle(tester, 'PLUS 重点权益').style!.fontSize,
          invertedConfiguration ? 13 : 18,
        );
        expect(selectedByTap, [
          'FREE',
          'BASIC',
          'PLUS',
          'PREMIUM',
          'PLUS',
          'BASIC',
          'FREE',
          'PREMIUM',
          'FREE',
          'PLUS',
        ]);
      },
    );
  }
}
