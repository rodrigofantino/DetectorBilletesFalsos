import 'dart:convert';

import 'package:banknote_guide/core/app_model.dart';
import 'package:banknote_guide/core/catalog.dart';
import 'package:banknote_guide/services/guest_session.dart';
import 'package:banknote_guide/services/play_ai_subscription.dart';
import 'package:banknote_guide/services/platform_services.dart';
import 'package:banknote_guide/ui/ai_review.dart';
import 'package:banknote_guide/ui/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
// The plugin's platform interface allows replacing the store without billing.
// ignore: depend_on_referenced_packages
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class _Store extends InAppPurchasePlatform {
  final requests = <Set<String>>[];
  final checkouts = <PurchaseParam>[];

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => const Stream.empty();

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<ProductDetailsResponse> queryProductDetails(
    Set<String> identifiers,
  ) async {
    requests.add(identifiers);
    return ProductDetailsResponse(
      productDetails: products([
        offer('month', 'P1M', 4990000),
        offer('year', 'P1Y', 39990000),
      ]),
      notFoundIDs: [],
    );
  }

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    checkouts.add(purchaseParam);
    return true;
  }
}

void main() {
  for (final scenario in [
    'zero-credit premium subscriber',
    'zero-credit active subscriber',
    'background entitlement while plans are open',
    'subscriber discovered before checkout',
    'backend unavailable on new check',
    'backend unavailable before checkout',
  ]) {
    testWidgets(scenario, (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({
        'ai_guest_session_v1': ['test-guest', 'test-bearer'],
      });
      final prefs = await SharedPreferences.getInstance();
      final catalog = Catalog();
      await tester.runAsync(catalog.load);
      final model = AppModel(catalog, prefs, systemLocale: 'es');
      var premium = scenario == 'zero-credit premium subscriber';
      var active = scenario == 'zero-credit active subscriber';
      var unavailable = false;
      var requests = 0;
      final expiry = DateTime.now().add(const Duration(days: 30)).toUtc();
      Map<String, dynamic> snapshot() => {
        'credits': 0,
        'premium': premium,
        'subscriptionActive': active,
        'subscriptionPlan': active ? 'month' : null,
        'subscriptionValidUntil': active ? expiry.toIso8601String() : null,
        'playSubscriptionAvailable': true,
        'playAccountId': 'test-account',
      };
      final services = PlatformServices(
        prefs,
        subscriptionUserIds: () => Stream.value('test-guest'),
        fetchAccount: (_) async => snapshot(),
      );
      addTearDown(services.dispose);
      final originalStore = InAppPurchase.instance;
      expect(originalStore, isNotNull);
      final originalPlatform = InAppPurchasePlatform.instance;
      final store = _Store();
      InAppPurchasePlatform.instance = store;
      addTearDown(() => InAppPurchasePlatform.instance = originalPlatform);
      await http.runWithClient(
        () async {
          await services.startSubscriptionAdsMonitoring();
          await tester.pumpWidget(
            AppScope(
              model: model,
              services: services,
              child: const MaterialApp(home: AiReviewScreen()),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(PageView), findsNothing);
          expect(find.text('Iniciar análisis'), findsOneWidget);

          if (scenario.startsWith('zero-credit')) {
            await tester.tap(find.text('Iniciar análisis'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(find.byType(AlertDialog), findsOneWidget);
            expect(find.byType(PageView), findsNothing);
            expect(store.requests, isEmpty);
            await tester.tap(find.text('Cancel'));
            await tester.pumpAndSettle();
          } else if (scenario == 'backend unavailable on new check') {
            unavailable = true;
            await tester.tap(find.text('Iniciar análisis'));
            await tester.pumpAndSettle();
            expect(
              find.textContaining('(backend_unavailable)'),
              findsOneWidget,
            );
            expect(find.byType(AlertDialog), findsNothing);
            expect(find.byType(PageView), findsNothing);
          } else {
            await tester.tap(find.text('Iniciar análisis'));
            await tester.pumpAndSettle();
            expect(find.text('Mensual').hitTestable(), findsOneWidget);
            if (scenario == 'background entitlement while plans are open') {
              premium = true;
              active = true;
              final before = requests;
              await tester.runAsync(() async {
                services.updateSubscriptionAds(
                  snapshot(),
                  userId: 'test-guest',
                );
                services.updateSubscriptionAds(
                  snapshot(),
                  userId: 'test-guest',
                );
                await Future<void>.delayed(Duration.zero);
              });
              expect(services.activeSubscriptionPlan, 'month');
              await tester.pump();
              await tester.pumpAndSettle();
              expect(requests, before + 1);
              expect(find.byType(PageView), findsNothing);
              expect(find.text('Premium'), findsOneWidget);
              await tester.pump(const Duration(seconds: 1));
              expect(requests, before + 1);
            } else {
              if (scenario == 'subscriber discovered before checkout') {
                premium = true;
                active = true;
              } else {
                unavailable = true;
              }
              await tester.tap(find.text('Suscribirme').hitTestable());
              await tester.pumpAndSettle();
              if (unavailable) {
                expect(
                  find.textContaining('(backend_unavailable)'),
                  findsOneWidget,
                );
                expect(find.byType(PageView), findsOneWidget);
              } else {
                expect(find.byType(PageView), findsNothing);
                expect(find.text('Premium'), findsOneWidget);
              }
            }
          }
          expect(store.checkouts, isEmpty);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
        () => MockClient((request) async {
          expect(request.url.path, '/account');
          requests++;
          return http.Response(
            jsonEncode(
              unavailable ? {'error': 'backend_unavailable'} : snapshot(),
            ),
            unavailable ? 503 : 200,
          );
        }),
      );
    }, skip: GuestSession.endpoint != 'http://127.0.0.1:8080');
  }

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

  testWidgets(
    'Settings and zero-credit analysis show live plans without buying',
    (tester) async {
      tester.view.physicalSize = const Size(390, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      SharedPreferences.setMockInitialValues({
        'ai_guest_session_v1': ['test-guest', 'test-bearer'],
      });
      final prefs = await SharedPreferences.getInstance();
      final catalog = Catalog();
      await tester.runAsync(catalog.load);
      final model = AppModel(catalog, prefs, systemLocale: 'es');
      final services = PlatformServices(prefs);
      addTearDown(services.dispose);
      final originalStore = InAppPurchase.instance;
      expect(originalStore, isNotNull);
      final originalPlatform = InAppPurchasePlatform.instance;
      final store = _Store();
      InAppPurchasePlatform.instance = store;
      addTearDown(() => InAppPurchasePlatform.instance = originalPlatform);

      var credits = 2;
      await http.runWithClient(
        () async {
          Future<void> show(Widget screen) async {
            await tester.pumpWidget(
              AppScope(
                model: model,
                services: services,
                child: MaterialApp(home: screen),
              ),
            );
            await tester.pumpAndSettle();
          }

          await show(const AiReviewScreen.subscriptions());
          expect(find.text('Mensual').hitTestable(), findsOneWidget);
          expect(find.text('Anual').hitTestable(), findsNothing);
          expect(find.text('USD 4.99'), findsOneWidget);
          expect(
            find.textContaining('solo durante el período pago').hitTestable(),
            findsOneWidget,
          );
          expect(find.text('Suscribirme').hitTestable(), findsOneWidget);
          expect(find.byType(CloseButton).hitTestable(), findsOneWidget);
          expect(find.text('Iniciar análisis'), findsNothing);
          expect(find.text('Ver planes de IA'), findsNothing);
          await tester.tap(find.byTooltip('Next page'));
          await tester.pumpAndSettle();
          expect(find.text('Anual').hitTestable(), findsOneWidget);
          expect(find.text('USD 39.99'), findsOneWidget);
          expect(store.checkouts, isEmpty);
          await tester.pumpWidget(const SizedBox.shrink());

          tester.view.physicalSize = const Size(320, 480);
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          credits = 0;
          await show(const AiReviewScreen());
          expect(find.byType(PageView), findsNothing);
          await tester.tap(find.text('Iniciar análisis'));
          await tester.pumpAndSettle();
          expect(find.text('Mensual').hitTestable(), findsOneWidget);
          expect(find.text('Anual').hitTestable(), findsNothing);
          expect(find.text('Ver planes de IA'), findsNothing);
          expect(store.requests, [
            {playAiSubscriptionProduct},
            {playAiSubscriptionProduct},
          ]);
          expect(store.checkouts, isEmpty);

          await tester.drag(find.byType(PageView), const Offset(-250, 0));
          await tester.pumpAndSettle();
          expect(find.text('Anual').hitTestable(), findsOneWidget);
          expect(store.checkouts, isEmpty);
          final subscribe = find.widgetWithText(FilledButton, 'Suscribirme');
          await tester.ensureVisible(subscribe);
          await tester.pumpAndSettle();
          await tester.tap(subscribe.hitTestable());
          await tester.pumpAndSettle();
          final checkout = store.checkouts.single as GooglePlayPurchaseParam;
          expect(checkout.productDetails.id, playAiSubscriptionProduct);
          expect(checkout.offerToken, 'year-token');
          expect(checkout.applicationUserName, 'test-account');
          await tester.tap(find.byType(CloseButton));
          await tester.pumpAndSettle();
          expect(find.text('Créditos disponibles: 0'), findsOneWidget);
          await tester.scrollUntilVisible(find.text('Historial'), 150);
          expect(find.text('Historial'), findsOneWidget);
          expect(find.text('Ver planes de IA'), findsOneWidget);
          expect(find.byType(PageView), findsNothing);
          await tester.scrollUntilVisible(find.text('Iniciar análisis'), -150);
          await tester.tap(find.text('Iniciar análisis'));
          await tester.pumpAndSettle();
          expect(find.text('Mensual').hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
        () => MockClient((request) async {
          expect(request.url.path, '/account');
          expect(request.headers['Authorization'], 'Bearer test-bearer');
          return http.Response(
            jsonEncode({
              'credits': credits,
              'premium': false,
              'playSubscriptionAvailable': true,
              'playAccountId': 'test-account',
            }),
            200,
          );
        }),
      );
    },
    skip: GuestSession.endpoint != 'http://127.0.0.1:8080',
  );
}
