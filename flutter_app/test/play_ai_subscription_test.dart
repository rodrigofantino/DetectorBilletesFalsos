import 'package:banknote_guide/services/play_ai_subscription.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

SubscriptionOfferDetailsWrapper offer(
  String plan,
  String period,
  int micros, {
  String currency = 'USD',
  String? offerId,
}) => SubscriptionOfferDetailsWrapper(
  basePlanId: plan,
  offerId: offerId,
  offerTags: const [],
  offerIdToken: '$plan-token',
  pricingPhases: [
    PricingPhaseWrapper(
      billingCycleCount: 0,
      billingPeriod: period,
      formattedPrice: '$currency ${micros / 1000000}',
      priceAmountMicros: micros,
      priceCurrencyCode: currency,
      recurrenceMode: RecurrenceMode.infiniteRecurring,
    ),
  ],
);

List<GooglePlayProductDetails> products(
  List<SubscriptionOfferDetailsWrapper> offers, {
  String id = playAiSubscriptionProduct,
}) => GooglePlayProductDetails.fromProductDetails(
  ProductDetailsWrapper(
    description: '',
    name: 'AI checks',
    productId: id,
    productType: ProductType.subs,
    subscriptionOfferDetails: offers,
    title: 'AI checks',
  ),
);

void main() {
  test('advertises the correct regular plans and savings from Play prices', () {
    final month = offer('month', 'P1M', 4990000);
    final year = offer('year', 'P1Y', 39990000);
    final plans = playAiSubscriptionPlans([
      ...products([month, year, offer('year', 'P1Y', 1, offerId: 'promo')]),
      ...products([offer('week', 'P1W', 4990000)]),
      ...products([year], id: 'unrelated'),
    ]);
    expect(plans.keys, unorderedEquals(PlayAiSubscriptionPlan.values));
    expect(plans[PlayAiSubscriptionPlan.month]?.offerToken, 'month-token');
    expect(plans[PlayAiSubscriptionPlan.year]?.rawPrice, 39.99);
    expect(playAiYearlySavings(plans), 33);
    final differingCurrency = playAiSubscriptionPlans(
      products([month, offer('year', 'P1Y', 39990000, currency: 'EUR')]),
    );
    expect(playAiYearlySavings(differingCurrency), isNull);
    expect(
      playAiYearlySavings({
        PlayAiSubscriptionPlan.year: plans[PlayAiSubscriptionPlan.year]!,
      }),
      isNull,
    );
  });
}
