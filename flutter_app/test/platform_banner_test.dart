import 'dart:async';

import 'package:banknote_guide/services/app_banner.dart';
import 'package:banknote_guide/services/platform_services.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// SDK codec is needed only to mock its native ad channel, never by app code.
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ad_instance_manager.dart'
    show instanceManager;
import 'package:shared_preferences/shared_preferences.dart';

class _ReadyAds extends PlatformServices {
  _ReadyAds(super.prefs) {
    adsInitialized = true;
  }
  @override
  bool get isAndroid => true;
  void refresh() => notifyListeners();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(instanceManager.channel, null);
  });

  testWidgets(
    'covered route disposes banner and requests none until visible again',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final services = _ReadyAds(await SharedPreferences.getInstance());
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(instanceManager.channel, (call) async {
            calls.add(call);
            if (call.method == 'AdSize#getLargeAnchoredAdaptiveBannerAdSize') {
              return 50;
            }
            return null;
          });

      Widget screen(bool visible) => MaterialApp(
        home: TickerMode(
          enabled: visible,
          child: AppBanner(services: services, placement: 'main_menu'),
        ),
      );
      await tester.pumpWidget(screen(false));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);

      await tester.pumpWidget(screen(true));
      await tester.pumpAndSettle();
      expect(
        calls.where((call) => call.method == 'loadBannerAd'),
        hasLength(1),
      );

      await tester.pumpWidget(screen(false));
      await tester.pumpAndSettle();
      expect(calls.where((call) => call.method == 'disposeAd'), hasLength(1));
      services.refresh();
      await tester.pumpAndSettle();
      expect(
        calls.where((call) => call.method == 'loadBannerAd'),
        hasLength(1),
      );

      await tester.pumpWidget(screen(true));
      await tester.pumpAndSettle();
      expect(
        calls.where((call) => call.method == 'loadBannerAd'),
        hasLength(2),
      );
      services.adsRemoved = true;
      services.refresh();
      await tester.pumpAndSettle();
      expect(calls.where((call) => call.method == 'disposeAd'), hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
      services.dispose();
    },
  );

  testWidgets(
    'adaptive sizing completing after route is hidden never loads an ad',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final services = _ReadyAds(await SharedPreferences.getInstance());
      final calls = <MethodCall>[];
      final sizeResult = Completer<int>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(instanceManager.channel, (call) async {
            calls.add(call);
            if (call.method == 'AdSize#getLargeAnchoredAdaptiveBannerAdSize') {
              return sizeResult.future;
            }
            return null;
          });
      Widget screen(bool visible) => MaterialApp(
        home: TickerMode(
          enabled: visible,
          child: AppBanner(services: services, placement: 'tool'),
        ),
      );
      await tester.pumpWidget(screen(true));
      await tester.pump();
      expect(calls, hasLength(1));
      await tester.pumpWidget(screen(false));
      sizeResult.complete(50);
      await tester.pumpAndSettle();
      expect(calls.where((call) => call.method == 'loadBannerAd'), isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      services.dispose();
    },
  );
}
