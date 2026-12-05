import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

const playAiSubscriptionProduct = 'fakebilldetector_ai';

enum PlayAiSubscriptionPlan {
  month('P1M'),
  year('P1Y');

  const PlayAiSubscriptionPlan(this.billingPeriod);

  final String billingPeriod;
}

Map<PlayAiSubscriptionPlan, GooglePlayProductDetails> playAiSubscriptionPlans(
  Iterable<ProductDetails> products,
) {
  final plans = <PlayAiSubscriptionPlan, GooglePlayProductDetails>{};
  for (final product in products.whereType<GooglePlayProductDetails>()) {
    if (product.id != playAiSubscriptionProduct) continue;
    final offers = product.productDetails.subscriptionOfferDetails;
    final index = product.subscriptionIndex;
    if (offers == null || index == null) continue;
    final offer = offers[index];
    if (offer.offerId != null ||
        offer.offerIdToken.isEmpty ||
        offer.installmentPlanDetails != null ||
        offer.pricingPhases.length != 1) {
      continue;
    }
    final price = offer.pricingPhases.single;
    if (price.recurrenceMode != RecurrenceMode.infiniteRecurring ||
        price.priceAmountMicros <= 0) {
      continue;
    }
    for (final plan in PlayAiSubscriptionPlan.values) {
      if (offer.basePlanId == plan.name &&
          price.billingPeriod == plan.billingPeriod) {
        plans[plan] = product;
      }
    }
  }
  return plans;
}

int? playAiYearlySavings(
  Map<PlayAiSubscriptionPlan, GooglePlayProductDetails> plans,
) {
  final month = plans[PlayAiSubscriptionPlan.month];
  final year = plans[PlayAiSubscriptionPlan.year];
  if (month == null ||
      year == null ||
      month.currencyCode != year.currencyCode) {
    return null;
  }
  int micros(GooglePlayProductDetails product) => product
      .productDetails
      .subscriptionOfferDetails![product.subscriptionIndex!]
      .pricingPhases
      .single
      .priceAmountMicros;

  final monthlyTotal = micros(month) * 12;
  final yearlyTotal = micros(year);
  if (monthlyTotal <= 0 || yearlyTotal <= 0 || yearlyTotal >= monthlyTotal) {
    return null;
  }
  final percent = (100 * (monthlyTotal - yearlyTotal) / monthlyTotal).floor();
  return percent > 0 ? percent : null;
}

int? aiSubscriptionYearlySavings(
  Map<PlayAiSubscriptionPlan, ProductDetails> plans,
) {
  final month = plans[PlayAiSubscriptionPlan.month];
  final year = plans[PlayAiSubscriptionPlan.year];
  if (month == null || year == null || month.currencyCode != year.currencyCode) {
    return null;
  }
  if (month is GooglePlayProductDetails && year is GooglePlayProductDetails) {
    return playAiYearlySavings({
      PlayAiSubscriptionPlan.month: month,
      PlayAiSubscriptionPlan.year: year,
    });
  }
  final monthlyTotal = month.rawPrice * 12;
  final yearlyTotal = year.rawPrice;
  if (monthlyTotal <= 0 || yearlyTotal <= 0 || yearlyTotal >= monthlyTotal) {
    return null;
  }
  final percent = (100 * (monthlyTotal - yearlyTotal) / monthlyTotal).floor();
  return percent > 0 ? percent : null;
}

Future<List<GooglePlayPurchaseDetails>> playAiOwnedSubscriptions(
  String accountId,
) async {
  final android = InAppPurchase.instance
      .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
  final result = await android.queryPastPurchases(
    applicationUserName: accountId,
  );
  if (result.error != null) throw const FormatException('store_unavailable');
  return result.pastPurchases.where((purchase) {
    final owner = purchase.billingClientPurchase.obfuscatedAccountId;
    return purchase.productID == playAiSubscriptionProduct &&
        (owner == null || owner == accountId);
  }).toList();
}
