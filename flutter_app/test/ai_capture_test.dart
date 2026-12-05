import 'dart:io';

import 'package:banknote_guide/core/app_model.dart';
import 'package:banknote_guide/core/catalog.dart';
import 'package:banknote_guide/services/app_banner.dart';
import 'package:banknote_guide/services/platform_services.dart';
import 'package:banknote_guide/ui/ai_capture.dart';
import 'package:banknote_guide/ui/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
// The SDK channel is used to simulate native ad lifecycle events.
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ad_instance_manager.dart'
    show instanceManager;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Captures the three initial photos and an optional close-up', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    tester.view.viewPadding = tester.view.padding;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final directory = Directory.systemTemp.createTempSync('ai-capture-test');
    addTearDown(() => directory.deleteSync(recursive: true));
    final files = [
      for (var i = 0; i < 5; i++)
        File('${directory.path}/$i.jpg')
          ..writeAsBytesSync(i == 1 ? [0, 0] : [0xff, 0xd8, i]),
    ];
    final camera = const MethodChannel('plugins.flutter.io/camera');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final adRequests = <MethodCall>[];
    final ads = instanceManager.channel;
    messenger.setMockMethodCallHandler(ads, (call) async {
      if (call.method == 'loadBannerAd') adRequests.add(call);
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      return switch (call.method) {
        'create' => 1,
        'resize' => {'width': 320.0, 'height': 50.0},
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(ads, null));
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        null,
      ),
    );
    var captured = 0;
    messenger.setMockMethodCallHandler(camera, (call) async {
      switch (call.method) {
        case 'availableCameras':
          return [
            {'name': 'rear', 'lensFacing': 'back', 'sensorOrientation': 90},
          ];
        case 'create':
          return {'cameraId': 1};
        case 'initialize':
          await messenger.handlePlatformMessage(
            'flutter.io/cameraPlugin/camera1',
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall('initialized', {
                'previewWidth': 1280.0,
                'previewHeight': 720.0,
                'exposureMode': 'auto',
                'exposurePointSupported': false,
                'focusMode': 'auto',
                'focusPointSupported': false,
              }),
            ),
            null,
          );
          return null;
        case 'lockCaptureOrientation':
        case 'dispose':
          return null;
        case 'takePicture':
          return files[captured++].path;
      }
      throw MissingPluginException(call.method);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(camera, null));

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final catalog = Catalog();
    await tester.runAsync(catalog.load);
    final model = AppModel(catalog, prefs, systemLocale: 'es');
    final services = PlatformServices(prefs)..adsInitialized = true;
    List<Uint8List>? result;
    await tester.pumpWidget(
      AppScope(
        model: model,
        services: services,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  for (final (button, screen) in [
                    ('Abrir cámara', const AiCaptureScreen.initial()),
                    ('Abrir detalle', AiCaptureScreen(roles: const ['detail'])),
                  ])
                    TextButton(
                      onPressed: () async {
                        result = await Navigator.of(context)
                            .push<List<Uint8List>>(
                              MaterialPageRoute(builder: (_) => screen),
                            );
                      },
                      child: Text(button),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir cámara'));
    await tester.pumpAndSettle();

    final shutter = find.widgetWithText(FilledButton, 'Tomar foto ahora');

    Future<void> checkAdLayout() async {
      final banner = find.byType(AppBanner);
      expect(tester.getSize(banner), const Size(320, 106));
      await tester.ensureVisible(shutter);
      await tester.pumpAndSettle();
      final shutterPosition = tester.getRect(shutter);
      final request = adRequests.last;
      expect(
        request.arguments['adUnitId'],
        'ca-app-pub-3940256099942544/6300978111',
      );
      expect(request.arguments['size'], AdSize.banner);
      expect(
        (request.arguments['request'] as AdRequest).nonPersonalizedAds,
        true,
      );
      await messenger.handlePlatformMessage(
        ads.name,
        ads.codec.encodeMethodCall(
          MethodCall('onAdEvent', {
            'adId': request.arguments['adId'],
            'eventName': 'onAdLoaded',
          }),
        ),
        null,
      );
      await tester.pumpAndSettle();
      final ad = find.byType(AdWidget);
      expect(tester.getSize(ad), const Size(320, 50));
      expect(tester.getRect(shutter), shutterPosition);
      expect(
        tester.getTopLeft(ad).dy - shutterPosition.bottom,
        greaterThanOrEqualTo(32),
      );
      expect(shutter.hitTestable(), findsOneWidget);
    }

    Future<void> takePhoto(File file) async {
      await tester.ensureVisible(shutter);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(shutter);
        final limit = DateTime.now().add(const Duration(seconds: 2));
        while (await file.exists()) {
          if (DateTime.now().isAfter(limit)) {
            fail('Camera did not finish processing ${file.path}');
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
    }

    expect(find.text('1/3 · Frente'), findsOneWidget);
    expect(adRequests, hasLength(1));
    await checkAdLayout();
    final captureBanner = tester.widget<AdWidget>(find.byType(AdWidget)).ad;
    await takePhoto(files[0]);
    expect(find.text('2/3 · Dorso'), findsOneWidget);
    expect(result, isNull);

    await takePhoto(files[1]);
    expect(find.text('2/3 · Dorso'), findsOneWidget);
    expect(
      find.text('No se pudo tomar la foto. Probá de nuevo.'),
      findsOneWidget,
    );

    await takePhoto(files[2]);
    expect(find.text('3/3 · A contraluz'), findsOneWidget);
    expect(result, isNull);

    await takePhoto(files[3]);
    expect(find.byType(AiCaptureScreen), findsNothing);
    expect(result, [
      [0xff, 0xd8, 0],
      [0xff, 0xd8, 2],
      [0xff, 0xd8, 3],
    ]);

    await tester.tap(find.text('Abrir detalle'));
    await tester.pumpAndSettle();
    expect(find.text('1/1 · Detalle de seguridad'), findsOneWidget);
    expect(adRequests, hasLength(1));
    expect(
      tester.widget<AdWidget>(find.byType(AdWidget)).ad,
      same(captureBanner),
    );
    await checkAdLayout();
    await takePhoto(files[4]);
    expect(find.byType(AiCaptureScreen), findsNothing);
    expect(result, [
      [0xff, 0xd8, 4],
    ]);
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
  });
}
