import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_agent/features/commerce/domain/commerce_catalog.dart';
import 'package:phone_agent/features/commerce/domain/payment_launcher.dart';
import 'package:phone_agent/features/commerce/presentation/controller/catalog_controller.dart';
import 'package:phone_agent/features/commerce/presentation/widgets/membership_period_card.dart';
import 'package:phone_agent/features/commerce/presentation/widgets/membership_price_options.dart';

import 'membership_reference_fixture.dart';

void main() {
  testWidgets('各付费等级的三个周期均保留总价并展示月均价', (tester) async {
    const expected = {
      'BASIC': [('40', 40), ('98', 33), ('368', 31)],
      'PLUS': [('68', 68), ('178', 59), ('648', 54)],
      'PREMIUM': [('128', 128), ('328', 109), ('1,198', 100)],
    };
    for (final entry in expected.entries) {
      final state = membershipReferenceFixture(entry.key);
      int? selection;
      await tester.pumpWidget(
        _host(
          MembershipPriceOptions(
            state: state,
            onMonths: (months) => selection = months,
          ),
        ),
      );
      final cards = find.byType(MembershipPeriodCard);
      expect(cards, findsNWidgets(3));
      for (var i = 0; i < entry.value.length; i++) {
        final card = cards.at(i);
        final (total, monthly) = entry.value[i];
        final monthlyLabel = find.descendant(
          of: card,
          matching: find.text('$monthly元/月'),
        );
        expect(tester.widget<Text>(monthlyLabel).style?.fontSize, 9);
        expect(
          find.descendant(of: card, matching: find.text('¥$total')),
          findsOneWidget,
        );
      }
      await tester.tap(cards.at(2));
      expect(selection, 12);
    }
  });

  testWidgets('目录金额精确按分计算并四舍五入', (tester) async {
    await _render(tester, _offer(cents: 5849));
    expect(find.text('¥58.49'), findsOneWidget);
    expect(find.text('19元/月'), findsOneWidget);

    await _render(tester, _offer(cents: 5850));
    expect(find.text('¥58.50'), findsOneWidget);
    expect(find.text('20元/月'), findsOneWidget);
  });

  testWidgets('StoreKit 用同一商品原始小数和币种计算', (tester) async {
    final offer = _offer(cents: 9900, channel: 'APPLE_IAP');
    for (final entry in {'58.499': 19, '58.500': 20}.entries) {
      await _render(
        tester,
        offer,
        apple: _appleState(
          PlatformProduct(
            'sku',
            '€58,50',
            price: entry.key,
            currencyCode: 'EUR',
            productType: 'nonRenewable',
          ),
        ),
      );
      expect(find.text('€58,50'), findsOneWidget);
      expect(find.text('EUR ${entry.value}/月'), findsOneWidget);
      expect(find.text('33元/月'), findsNothing);
    }
  });

  testWidgets('无实际金额时保留价格状态，免费、不可售与积分商品不展示月均价', (tester) async {
    final offer = _offer(cents: 9900, channel: 'APPLE_IAP');
    const valid = PlatformProduct(
      'sku',
      '¥99',
      price: '99',
      currencyCode: 'CNY',
      productType: 'nonRenewable',
    );
    for (final status in [
      PlatformProductsStatus.loading,
      PlatformProductsStatus.failed,
    ]) {
      await _render(tester, offer, apple: _appleState(valid, status: status));
      expect(_monthlyLabels(), findsNothing);
      expect(
        status == PlatformProductsStatus.loading
            ? find.byType(CircularProgressIndicator)
            : find.text('重新加载'),
        findsOneWidget,
      );
    }
    for (final platform in [
      null,
      const PlatformProduct('sku', '¥99', productType: 'nonRenewable'),
      const PlatformProduct(
        'sku',
        '¥99',
        price: '99',
        productType: 'nonRenewable',
      ),
      const PlatformProduct(
        'sku',
        '¥99',
        price: '99,00',
        currencyCode: 'CNY',
        productType: 'nonRenewable',
      ),
      const PlatformProduct(
        'sku',
        '¥99',
        price: '99',
        currencyCode: 'CNY',
        productType: 'autoRenewable',
      ),
    ]) {
      await _render(tester, offer, apple: _appleState(platform));
      expect(_monthlyLabels(), findsNothing);
    }
    for (final product in [
      _offer(cents: 9900, level: 'FREE'),
      _offer(cents: 9900, type: 'POINTS_PACK'),
      _offer(cents: 9900, available: false),
      _offer(cents: 9900, months: 6),
    ]) {
      await _render(tester, product);
      expect(_monthlyLabels(), findsNothing);
    }
  });
}

Finder _monthlyLabels() => find.byWidgetPredicate(
  (widget) => widget is Text && (widget.data?.endsWith('/月') ?? false),
);

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 300, child: child)),
  ),
);

Future<void> _render(
  WidgetTester tester,
  ProductOffer offer, {
  CatalogState? apple,
}) => tester.pumpWidget(
  _host(
    MembershipPeriodCard(
      state: apple ?? const CatalogState(),
      offer: offer,
      onSelect: () {},
    ),
  ),
);

CatalogState _appleState(
  PlatformProduct? product, {
  PlatformProductsStatus status = PlatformProductsStatus.ready,
}) => CatalogState(
  requiresPlatformProducts: true,
  platformStatus: status,
  platformProducts: {if (product != null) product.id: product},
);

ProductOffer _offer({
  required int cents,
  String level = 'BASIC',
  String type = 'MEMBERSHIP',
  String channel = 'ALIPAY',
  bool available = true,
  int months = 3,
}) => ProductOffer(
  productId: 'fixture',
  name: '套餐',
  productType: type,
  level: level,
  months: months,
  cashAmountFen: cents,
  basePoints: 0,
  bonusPoints: 0,
  currency: 'CNY',
  channel: channel,
  available: available,
  platformProductId: 'sku',
);
