import '../../domain/commerce_catalog.dart';
import '../controller/catalog_controller.dart';

String displayPoints(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (match) => ',',
);

String displayOfferPrice(CatalogState state, ProductOffer offer) {
  if (state.requiresPlatformProducts || offer.cashAmountFen % 100 != 0) {
    return state.price(offer);
  }
  final prefix = offer.currency == 'CNY' ? '¥' : '${offer.currency} ';
  return '$prefix${displayPoints(offer.cashAmountFen ~/ 100)}';
}

String? membershipMonthlyPrice(CatalogState state, ProductOffer offer) {
  final months = offer.months;
  if (state.loading ||
      !offer.available ||
      offer.productType != 'MEMBERSHIP' ||
      offer.level == 'FREE' ||
      !membershipLevels.contains(offer.level) ||
      months == null ||
      !const {1, 3, 12}.contains(months)) {
    return null;
  }

  String currency;
  BigInt units;
  BigInt scale;
  if (state.requiresPlatformProducts) {
    final product = state.platformProducts[offer.platformProductId];
    if (state.platformStatus != PlatformProductsStatus.ready ||
        offer.channel != 'APPLE_IAP' ||
        product == null ||
        product.id != offer.platformProductId ||
        !product.supports(offer.productType) ||
        product.displayPrice.trim().isEmpty) {
      return null;
    }
    final decimal = RegExp(r'^([0-9]+)(?:\.([0-9]+))?$')
        .firstMatch(product.price ?? '');
    if (decimal == null) return null;
    final fraction = decimal.group(2) ?? '';
    currency = product.currencyCode ?? '';
    units = BigInt.parse('${decimal.group(1)}$fraction');
    scale = BigInt.from(10).pow(fraction.length);
  } else {
    currency = offer.currency;
    units = BigInt.from(offer.cashAmountFen);
    scale = BigInt.from(100);
  }
  if (units <= BigInt.zero || !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
    return null;
  }

  final denominator = scale * BigInt.from(months);
  // The amount is positive. Adding half a divisor rounds exact ties up.
  final rounded = (units + denominator ~/ BigInt.two) ~/ denominator;
  return currency == 'CNY' ? '$rounded元/月' : '$currency $rounded/月';
}

int? membershipOriginalPrice(CatalogState state, ProductOffer offer) {
  final original = offer.originalCashAmountFen;
  if (state.requiresPlatformProducts ||
      offer.productType != 'MEMBERSHIP' ||
      !const {1, 3, 12}.contains(offer.months) ||
      offer.currency != 'CNY' ||
      offer.cashAmountFen <= 0 ||
      original == null ||
      original <= offer.cashAmountFen) {
    return null;
  }
  return original;
}
