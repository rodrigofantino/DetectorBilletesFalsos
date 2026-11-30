import 'dart:io';

import 'package:banknote_guide/core/app_model.dart';
import 'package:banknote_guide/core/catalog.dart';
import 'package:banknote_guide/services/platform_services.dart';
import 'package:banknote_guide/ui/ai_capture.dart';
import 'package:banknote_guide/ui/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Captures the three initial photos and an optional close-up', (
    tester,
  ) async {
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
    final catalog = Catalog()
      ..localizations = {
        'supported_locales': ['es'],
      };
    final model = AppModel(catalog, prefs, systemLocale: 'es');
    final services = PlatformServices(prefs);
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

    Future<void> takePhoto(File file) async {
      await tester.runAsync(() async {
        await tester.tap(find.text('Tomar foto ahora'));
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
    await takePhoto(files[4]);
    expect(find.byType(AiCaptureScreen), findsNothing);
    expect(result, [
      [0xff, 0xd8, 4],
    ]);
  });
}
