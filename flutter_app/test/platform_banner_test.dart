import 'dart:async';

import 'package:banknote_guide/services/app_banner.dart';
import 'package:banknote_guide/services/banner_cache.dart';
import 'package:banknote_guide/services/platform_services.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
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

Future<void> _event(MethodCall request, String name, {Object? error}) async {
  final channel = instanceManager.channel;
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          MethodCall('onAdEvent', {
            'adId': request.arguments['adId'],
            'eventName': name,
            'loadAdError': ?error,
          }),
        ),
        (_) {},
      );
}

List<MethodCall> _mockAds() {
  final calls = <MethodCall>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(instanceManager.channel, (call) async {
        calls.add(call);
        if (call.method == 'AdSize#getLargeAnchoredAdaptiveBannerAdSize') {
          return 50;
        }
        return null;
      });
  return calls;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(instanceManager.channel, null);
  });

  testWidgets(
    'covered route preserves in-flight banner and reuses it when visible',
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
      expect(calls.where((call) => call.method == 'disposeAd'), isEmpty);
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
        hasLength(1),
      );
      services.adsRemoved = true;
      services.refresh();
      await tester.pumpAndSettle();
      expect(calls.where((call) => call.method == 'disposeAd'), hasLength(1));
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

  testWidgets('AI banner pauses under a dialog and respects safe width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    SharedPreferences.setMockInitialValues({});
    final services = _ReadyAds(await SharedPreferences.getInstance());
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(instanceManager.channel, (call) async {
          calls.add(call.method);
          return null;
        });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: AppBanner.ai(services: services),
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (dialog) => AlertDialog(
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: const Text('Cerrar'),
                    ),
                  ],
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, ['loadBannerAd']);

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(calls, ['loadBannerAd']);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    expect(calls, ['loadBannerAd']);

    tester.view.padding = const FakeViewPadding(left: 1, bottom: 24);
    await tester.pumpAndSettle();
    expect(calls, ['loadBannerAd']);
    expect(tester.getSize(find.byType(AppBanner)).height, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
  });

  testWidgets(
    'real routes transfer one loaded ad through push, pop and replacement',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final services = _ReadyAds(await SharedPreferences.getInstance());
      final calls = _mockAds();
      final navigator = GlobalKey<NavigatorState>();
      Widget page(String placement) => Scaffold(
        bottomNavigationBar: AppBanner(
          services: services,
          placement: placement,
        ),
        body: const Text('Content'),
      );
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: page('guided_review')),
      );
      await tester.pumpAndSettle();
      final request = calls.singleWhere((c) => c.method == 'loadBannerAd');
      await _event(request, 'onAdLoaded');
      await tester.pumpAndSettle();
      final original = tester.widget<AdWidget>(find.byType(AdWidget)).ad;
      expect((original as BannerAd).isMounted, isTrue);
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => page('review_result')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdWidget), findsOneWidget);
      expect(tester.widget<AdWidget>(find.byType(AdWidget)).ad, same(original));
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(tester.widget<AdWidget>(find.byType(AdWidget)).ad, same(original));
      navigator.currentState!.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => page('review_result')),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<AdWidget>(find.byType(AdWidget)).ad, same(original));
      expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(1));
      expect(calls.where((c) => c.method == 'disposeAd'), isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      services.dispose();
      await tester.pump();
    },
  );

  testWidgets(
    'adaptive uses constrained safe width and never renders stale width',
    (tester) async {
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final services = _ReadyAds(await SharedPreferences.getInstance());
      final calls = _mockAds();
      Widget screen(double width, double padding) => MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              size: const Size(800, 900),
              padding: EdgeInsets.symmetric(horizontal: padding),
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: width,
                child: AppBanner(services: services, placement: 'main_menu'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(screen(720, 10));
      await tester.pumpAndSettle();
      var requests = calls.where((c) => c.method == 'loadBannerAd').toList();
      expect((requests.single.arguments['size'] as AdSize).width, 700);
      await _event(requests.single, 'onAdLoaded');
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(AdWidget)), const Size(700, 50));
      await tester.pumpWidget(screen(390, 0));
      expect(find.byType(AdWidget), findsNothing);
      await tester.pumpAndSettle();
      requests = calls.where((c) => c.method == 'loadBannerAd').toList();
      expect((requests.last.arguments['size'] as AdSize).width, 390);
      await _event(requests.last, 'onAdLoaded');
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(AdWidget)), const Size(390, 50));
      await tester.pumpWidget(const SizedBox.shrink());
      services.dispose();
      await tester.pump();
    },
  );

  testWidgets('AI enabled and keyboard hide the view without another request', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final services = _ReadyAds(await SharedPreferences.getInstance());
    final calls = _mockAds();
    Widget screen(bool enabled, double keyboard) => MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(
            size: const Size(800, 600),
            viewInsets: EdgeInsets.only(bottom: keyboard),
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: AppBanner.ai(services: services, enabled: enabled),
          ),
        ),
      ),
    );
    await tester.pumpWidget(screen(true, 0));
    await tester.pumpAndSettle();
    await _event(
      calls.singleWhere((c) => c.method == 'loadBannerAd'),
      'onAdLoaded',
    );
    await tester.pumpAndSettle();
    expect(find.byType(AdWidget), findsOneWidget);
    await tester.pumpWidget(screen(false, 0));
    await tester.pumpAndSettle();
    expect(find.byType(AdWidget), findsNothing);
    expect(tester.getSize(find.byType(AppBanner)).height, 82);
    await tester.pumpWidget(screen(true, 100));
    await tester.pumpAndSettle();
    expect(find.byType(AdWidget), findsNothing);
    await tester.pumpWidget(screen(true, 0));
    await tester.pumpAndSettle();
    expect(find.byType(AdWidget), findsOneWidget);
    expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
    await tester.pump();
  });

  testWidgets(
    'cache bounds inactive ads, expires them, and separates debug units',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final services = _ReadyAds(await SharedPreferences.getInstance());
      final calls = _mockAds();
      Widget screen(String placement) => MaterialApp(
        home: AppBanner(services: services, placement: placement),
      );
      for (final placement in [
        'main_menu',
        'guided_review',
        'tool',
        'currency_info',
        'ai_review',
      ]) {
        await tester.pumpWidget(screen(placement));
        await tester.pumpAndSettle();
      }
      expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(5));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'disposeAd'), hasLength(1));
      await tester.pump(BannerCache.retention);
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'disposeAd'), hasLength(5));
      services.dispose();
      await tester.pump();
    },
  );

  testWidgets(
    'initial failure backs off only while visible; successful refresh failures retain ad',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final services = _ReadyAds(await SharedPreferences.getInstance());
      final calls = _mockAds();
      Widget screen(bool visible) => MaterialApp(
        home: TickerMode(
          enabled: visible,
          child: AppBanner.ai(services: services),
        ),
      );
      await tester.pumpWidget(screen(true));
      await tester.pumpAndSettle();
      var request = calls.singleWhere((c) => c.method == 'loadBannerAd');
      await _event(
        request,
        'onAdFailedToLoad',
        error: LoadAdError(3, 'test', 'no fill', null),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 29));
      expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(1));
      await tester.pumpWidget(screen(false));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 1));
      expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(1));
      await tester.pumpWidget(screen(true));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      request = calls.lastWhere((c) => c.method == 'loadBannerAd');
      expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(2));
      await _event(request, 'onAdLoaded');
      await tester.pumpAndSettle();
      final ad = tester.widget<AdWidget>(find.byType(AdWidget)).ad;
      await _event(
        request,
        'onAdFailedToLoad',
        error: LoadAdError(3, 'test', 'refresh no fill', null),
      );
      await tester.pump(const Duration(minutes: 2));
      expect(tester.widget<AdWidget>(find.byType(AdWidget)).ad, same(ad));
      expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
      services.dispose();
      await tester.pump();
    },
  );

  testWidgets('remove ads invalidates cached callbacks', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final services = _ReadyAds(await SharedPreferences.getInstance());
    final calls = _mockAds();
    await tester.pumpWidget(
      MaterialApp(home: AppBanner.ai(services: services)),
    );
    await tester.pumpAndSettle();
    final request = calls.singleWhere((c) => c.method == 'loadBannerAd');
    services.adsRemoved = true;
    services.refresh();
    await tester.pumpAndSettle();
    await _event(request, 'onAdLoaded');
    await tester.pumpAndSettle();
    expect(find.byType(AdWidget), findsNothing);
    expect(calls.where((c) => c.method == 'disposeAd'), hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
    await tester.pump();
  });

  testWidgets('service disposal unmounts visible ad and completes cleanup', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final services = _ReadyAds(await SharedPreferences.getInstance());
    final calls = _mockAds();
    await tester.pumpWidget(
      MaterialApp(home: AppBanner.ai(services: services)),
    );
    await tester.pumpAndSettle();
    await _event(
      calls.singleWhere((c) => c.method == 'loadBannerAd'),
      'onAdLoaded',
    );
    await tester.pumpAndSettle();
    expect(find.byType(AdWidget), findsOneWidget);
    services.dispose();
    await tester.pumpAndSettle();
    expect(find.byType(AdWidget), findsNothing);
    expect(calls.where((c) => c.method == 'disposeAd'), hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('remove ads during sizing never starts an ad request', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final services = _ReadyAds(await SharedPreferences.getInstance());
    final size = Completer<int>();
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(instanceManager.channel, (call) async {
          calls.add(call);
          if (call.method == 'AdSize#getLargeAnchoredAdaptiveBannerAdSize') {
            return size.future;
          }
          return null;
        });
    await tester.pumpWidget(
      MaterialApp(
        home: AppBanner(services: services, placement: 'tool'),
      ),
    );
    await tester.pump();
    services.adsRemoved = true;
    services.refresh();
    await tester.pumpAndSettle();
    size.complete(50);
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'loadBannerAd'), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
    await tester.pump();
  });

  testWidgets(
    'initial failure retries pause in background and resume with capped backoff',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final services = _ReadyAds(await SharedPreferences.getInstance());
      final calls = _mockAds();
      await tester.pumpWidget(
        MaterialApp(home: AppBanner.ai(services: services)),
      );
      await tester.pumpAndSettle();
      await _event(
        calls.singleWhere((c) => c.method == 'loadBannerAd'),
        'onAdFailedToLoad',
        error: LoadAdError(3, 'test', 'no fill', null),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 2));
      expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(2));
      await _event(
        calls.lastWhere((c) => c.method == 'loadBannerAd'),
        'onAdFailedToLoad',
        error: LoadAdError(3, 'test', 'no fill', null),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(3));
      await _event(
        calls.lastWhere((c) => c.method == 'loadBannerAd'),
        'onAdFailedToLoad',
        error: LoadAdError(3, 'test', 'no fill', null),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 2));
      expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(4));
      await _event(
        calls.lastWhere((c) => c.method == 'loadBannerAd'),
        'onAdLoaded',
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdWidget), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      services.dispose();
      await tester.pump();
    },
  );
}
