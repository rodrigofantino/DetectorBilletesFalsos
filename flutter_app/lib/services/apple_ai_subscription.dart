import 'package:in_app_purchase/in_app_purchase.dart';

const appleAiMonthlyProduct = 'fakebanknotedetector_ai_month';
const appleAiYearlyProduct = 'fakebanknotedetector_ai_year';

const appleAiSubscriptionProducts = <String>{
  appleAiMonthlyProduct,
  appleAiYearlyProduct,
};

Map<String, ProductDetails> appleAiProducts(Iterable<ProductDetails> products) => {
  for (final product in products)
    if (appleAiSubscriptionProducts.contains(product.id)) product.id: product,
};

String? appleAiPlanFor(String productId) => switch (productId) {
  appleAiMonthlyProduct => 'month',
  appleAiYearlyProduct => 'year',
  _ => null,
};
