import 'dart:async';

import 'package:banknote_guide/services/platform_services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'native rating is requested on iOS and Android without timing fallback',
    () async {
      const reviewChannel = MethodChannel('dev.britannio.in_app_review');
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(reviewChannel, (call) async {
            calls.add(call.method);
            return call.method == 'isAvailable' ? true : null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(reviewChannel, null),
      );
      SharedPreferences.setMockInitialValues({});
      final services = PlatformServices(await SharedPreferences.getInstance());
      addTearDown(services.dispose);
      for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(await services.tryNativeReview(), isTrue);
      }
      expect(calls, [
        'isAvailable',
        'requestReview',
        'isAvailable',
        'requestReview',
      ]);
    },
  );

  test('opens the appropriate store for each mobile platform', () async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final urls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'launch') {
            urls.add((call.arguments as Map)['url'] as String);
            return true;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    SharedPreferences.setMockInitialValues({});
    final services = PlatformServices(await SharedPreferences.getInstance());
    addTearDown(services.dispose);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await services.openStore();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await services.openStore();
    expect(urls, [
      'https://apps.apple.com/app/id6840624221?action=write-review',
      'market://details?id=com.appsimple.DetectorBilleteFalso2',
    ]);
  });

  test('native rating reports unavailable without opening a store', () async {
    const channel = MethodChannel('dev.britannio.in_app_review');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => false);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final services = PlatformServices(await SharedPreferences.getInstance());
    addTearDown(services.dispose);
    expect(await services.tryNativeReview(), isFalse);
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformServices.channel, null);
  });

  test('billing and advertising keep the existing Play identity and units', () {
    expect(PlatformServices.packageId, 'com.appsimple.DetectorBilleteFalso2');
    expect(PlatformServices.productId, 'remove_ads');
    expect(
      PlatformServices.bannerUnitFor('tool', production: true),
      'ca-app-pub-4703386652643425/2253751481',
    );
    expect(
      PlatformServices.bannerUnitFor('currency_info', production: true),
      'ca-app-pub-4703386652643425/9226353946',
    );
    expect(
      PlatformServices.bannerUnitFor('main_menu', production: false),
      'ca-app-pub-3940256099942544/6300978111',
    );
    expect(
      PlatformServices.bannerUnitFor('ai_review', production: true),
      'ca-app-pub-4703386652643425/1828795717',
    );
    expect(
      PlatformServices.bannerUnitFor('ai_review', production: false),
      'ca-app-pub-3940256099942544/6300978111',
    );
  });

  test('iOS uses its own ad units and only configured placements', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    final services = PlatformServices(await SharedPreferences.getInstance());
    addTearDown(services.dispose);
    for (final entry in {
      'main_menu': '7094608414',
      'tool': '3965707185',
      'ai_review': '9012205648',
      'guided_review': '8344110900',
      'review_result': '8344110900',
      'currency_info': '1339543841',
      'manual_selection': '1339543841',
    }.entries) {
      expect(services.supportsBannerPlacement(entry.key), isTrue);
      expect(
        PlatformServices.bannerUnitFor(entry.key, production: true),
        'ca-app-pub-4703386652643425/${entry.value}',
      );
    }
    expect(
      PlatformServices.bannerUnitFor('main_menu', production: false),
      'ca-app-pub-3940256099942544/2934735716',
    );
  });

  test('optional analytics drops unapproved fields and events', () {
    expect(
      PlatformServices.filterEventParameters('camera_result', {
        'result_kind': 'candidate',
        'recognized_text': 'PRIVATE',
        'note_id': 'x',
      }),
      {'result_kind': 'candidate'},
    );
    expect(
      PlatformServices.filterEventParameters('unapproved', {'text': 'private'}),
      isEmpty,
    );
    expect(
      PlatformServices.filterEventParameters('favorite_toggled', {
        'enabled': true,
      }),
      {'enabled': 1},
    );
  });

  test(
    'cached entitlement and consent survive unavailable preview platforms',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      SharedPreferences.setMockInitialValues({
        'purchase_remove_ads': true,
        'analytics_consent': false,
      });
      final prefs = await SharedPreferences.getInstance();
      final service = PlatformServices(prefs);
      await service.initialize();
      expect(
        await service.restorePurchases(),
        PurchaseRestoreResult.unavailable,
      );
      expect(service.adsRemoved, isTrue);
      expect(service.analyticsConsent, isFalse);
      expect(service.hasPurchaseStore, isFalse);
      expect(await service.scan('es'), {'status': 'unavailable', 'text': ''});
      service.dispose();
    },
  );

  test(
    'Subscription ad removal expires and follows the Firebase account',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      SharedPreferences.setMockInitialValues({
        'play_subscription_ads_removed_subscriber': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final sessions = StreamController<String?>();
      final otherAccount = Completer<Map<String, dynamic>>();
      Map<String, dynamic> activeUntil(DateTime expiry) => {
        'subscriptionActive': true,
        'subscriptionValidUntil': expiry.toUtc().toIso8601String(),
      };
      final service = PlatformServices(
        prefs,
        subscriptionUserIds: () => sessions.stream,
        fetchAccount: (userId) async => userId == 'subscriber'
            ? activeUntil(DateTime.now().add(const Duration(minutes: 5)))
            : otherAccount.future,
      );
      addTearDown(sessions.close);
      addTearDown(service.dispose);

      final initialized = service.startSubscriptionAdsMonitoring();
      sessions.add('subscriber');
      await initialized;
      expect(service.adsRemoved, isTrue);
      expect(prefs.getBool('purchase_remove_ads'), isNot(true));

      service.updateSubscriptionAds({
        'playAdsRemoved': true,
        'subscriptionActive': false,
      }, userId: 'subscriber');
      expect(service.adsRemoved, isFalse);
      service.updateSubscriptionAds(
        activeUntil(DateTime.now().add(const Duration(milliseconds: 200))),
        userId: 'subscriber',
      );
      expect(service.adsRemoved, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(service.adsRemoved, isFalse);

      sessions.add('other');
      await Future<void>.delayed(Duration.zero);
      expect(service.adsRemoved, isFalse);
      service.updateSubscriptionAds(
        activeUntil(DateTime.now().add(const Duration(minutes: 5))),
        userId: 'subscriber',
      );
      expect(service.adsRemoved, isFalse);

      sessions.add(null);
      await Future<void>.delayed(Duration.zero);
      otherAccount.complete(
        activeUntil(DateTime.now().add(const Duration(minutes: 5))),
      );
      await Future<void>.delayed(Duration.zero);
      expect(service.adsRemoved, isFalse);

      sessions.add('subscriber');
      await Future<void>.delayed(Duration.zero);
      expect(service.adsRemoved, isTrue);
    },
  );

  test(
    'An expired subscription does not remove a legacy ad purchase',
    () async {
      SharedPreferences.setMockInitialValues({'purchase_remove_ads': true});
      final prefs = await SharedPreferences.getInstance();
      final service = PlatformServices(
        prefs,
        subscriptionUserIds: () => Stream.value('subscriber'),
        fetchAccount: (_) async => {'subscriptionActive': false},
      );
      addTearDown(service.dispose);

      await service.startSubscriptionAdsMonitoring();
      expect(service.adsRemoved, isTrue);
      service.updateSubscriptionAds({
        'subscriptionActive': true,
        'subscriptionValidUntil': DateTime.now()
            .add(const Duration(minutes: 5))
            .toUtc()
            .toIso8601String(),
      }, userId: 'subscriber');
      service.updateSubscriptionAds({
        'subscriptionActive': false,
      }, userId: 'subscriber');
      expect(service.adsRemoved, isTrue);
      expect(prefs.getBool('purchase_remove_ads'), isTrue);
    },
  );

  testWidgets(
    'iOS restore syncs the store once and preserves legacy entitlement',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      SharedPreferences.setMockInitialValues({'purchase_remove_ads': true});
      final prefs = await SharedPreferences.getInstance();
      final service = PlatformServices(prefs);
      addTearDown(service.dispose);

      const prefix =
          'dev.flutter.pigeon.in_app_purchase_storekit.InAppPurchase2API';
      const availability = BasicMessageChannel<Object?>(
        '$prefix.canMakePayments',
        StandardMessageCodec(),
      );
      const restore = BasicMessageChannel<Object?>(
        '$prefix.restorePurchases',
        StandardMessageCodec(),
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final response = Completer<Object?>();
      var calls = 0;
      messenger.setMockDecodedMessageHandler(availability, (_) async => [true]);
      messenger.setMockDecodedMessageHandler(restore, (_) {
        calls++;
        return response.future;
      });
      addTearDown(() {
        messenger.setMockDecodedMessageHandler(availability, null);
        messenger.setMockDecodedMessageHandler(restore, null);
      });

      final first = service.restorePurchases();
      final next = service.restorePurchases();
      expect(service.restoringPurchases, isTrue);
      response.complete([null]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 30));
      expect(await first, PurchaseRestoreResult.none);
      expect(await next, PurchaseRestoreResult.none);
      expect(calls, 1);
      expect(service.restoringPurchases, isFalse);
      expect(service.adsRemoved, isTrue);
      expect(prefs.getBool('purchase_remove_ads'), isTrue);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  test(
    'native camera, light mode and read-only legacy import use the bridge',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      SharedPreferences.setMockInitialValues({});
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformServices.channel, (call) async {
            calls.add(call);
            if (call.method == 'scan') {
              return {'status': 'ok', 'text': 'BANK 100'};
            }
            if (call.method == 'readLegacyState') {
              return {'settings.cfg': '[app]\nlocale="es"'};
            }
            return null;
          });
      final service = PlatformServices(await SharedPreferences.getInstance());
      expect(await service.scan('es'), {'status': 'ok', 'text': 'BANK 100'});
      await service.setLightMode(true);
      await service.setLightMode(false);
      expect(
        (await PlatformServices.readLegacyState())['settings.cfg'],
        contains('locale="es"'),
      );
      expect(calls[0].arguments, {'locale': 'es'});
      expect(calls[1].arguments, {'enabled': true});
      expect(calls[2].arguments, {'enabled': false});
      service.dispose();
    },
  );

  test(
    'native camera errors fail safely without reporting a candidate',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformServices.channel, (call) async {
            if (call.method == 'scan') {
              throw PlatformException(code: 'camera_error');
            }
            return null;
          });
      final service = PlatformServices(await SharedPreferences.getInstance());
      expect(await service.scan('en'), {'status': 'camera_error', 'text': ''});
      service.dispose();
    },
  );
}
