import 'package:banknote_guide/services/platform_services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
    'repeated identical purchase failures remain distinct UI events',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      SharedPreferences.setMockInitialValues({});
      final service = PlatformServices(await SharedPreferences.getInstance());
      await service.buyRemoveAds();
      final firstSequence = service.messageSequence;
      expect(service.messageKey, 'purchase_unavailable');
      await service.buyRemoveAds();
      expect(service.messageKey, 'purchase_unavailable');
      expect(service.messageSequence, firstSequence + 1);
      service.dispose();
    },
  );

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
      await service.restorePurchases();
      expect(service.adsRemoved, isTrue);
      expect(service.analyticsConsent, isFalse);
      expect(service.billingAvailable, isFalse);
      expect(await service.scan('es'), {'status': 'unavailable', 'text': ''});
      service.dispose();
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
