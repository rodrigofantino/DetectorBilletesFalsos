import 'dart:async';

import 'package:banknote_guide/core/app_model.dart';
import 'package:banknote_guide/core/catalog.dart';
import 'package:banknote_guide/services/guest_session.dart';
import 'package:banknote_guide/services/platform_services.dart';
import 'package:banknote_guide/ui/app.dart';
import 'package:banknote_guide/ui/screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    for (final font in {
      'Manrope': 'assets/fonts/Manrope.ttf',
      'Newsreader': 'assets/fonts/Newsreader-Italic.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      final loader = FontLoader(font.key)..addFont(rootBundle.load(font.value));
      await loader.load();
    }
  });
  late Catalog catalog;
  late AppModel model;
  late PlatformServices services;
  setUp(() async {
    SharedPreferences.setMockInitialValues({'account_onboarding_seen': true});
    final prefs = await SharedPreferences.getInstance();
    catalog = Catalog();
    await catalog.load();
    model = AppModel(catalog, prefs, systemLocale: 'es-AR');
    services = PlatformServices(prefs);
  });

  BanknoteApp signedInApp() => BanknoteApp(
    model: model,
    services: services,
    restoreAccountSession: () async => true,
  );

  testWidgets('Guest onboarding continues without asking for an account', (
    tester,
  ) async {
    final app = BanknoteApp(
      model: model,
      services: services,
      restoreAccountSession: () =>
          throw StateError('Guest mode called Firebase'),
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    for (var step = 0; step < 3; step++) {
      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Iniciar sesión'), findsNothing);
    await tester.tap(find.text('Empezar'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  }, skip: !GuestSession.enabled);

  testWidgets('Restored session opens home without showing onboarding', (
    tester,
  ) async {
    final restoration = Completer<bool>();
    await tester.pumpWidget(
      BanknoteApp(
        model: model,
        services: services,
        restoreAccountSession: () => restoration.future,
      ),
    );
    expect(find.byType(HomeScreen), findsNothing);
    expect(
      find.text('¿Qué mirarías si un billete te genera dudas?'),
      findsNothing,
    );
    restoration.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(
      find.text('¿Qué mirarías si un billete te genera dudas?'),
      findsNothing,
    );
  });

  testWidgets('Failed session restoration permits guest access', (
    tester,
  ) async {
    await tester.pumpWidget(
      BanknoteApp(
        model: model,
        services: services,
        restoreAccountSession: () async => throw StateError('offline'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saltar'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets(
    'Onboarding opens when signed out and skips only for this launch',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = BanknoteApp(
        model: model,
        services: services,
        restoreAccountSession: () async => false,
      );
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      final progress = find.bySemanticsLabel('Progreso de la introducción');
      expect(tester.getSemantics(progress).value, '1 de 4');
      expect(
        find.text('¿Qué mirarías si un billete te genera dudas?'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.search_rounded), findsOneWidget);
      expect(find.text('Atrás'), findsNothing);
      final hookDescription = find.textContaining('Te ayudamos a entender');
      await tester.ensureVisible(hookDescription);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(PageView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(
        tester.getBottomRight(hookDescription).dy,
        lessThan(tester.getBottomRight(find.byType(PageView)).dy),
      );

      await tester.runAsync(() => model.setLocale('ar'));
      await tester.pumpAndSettle();
      final arabicTitle = find.text(
        'ما الذي ستفحصه إذا ساورك الشك بشأن ورقة نقدية؟',
      );
      expect(arabicTitle, findsOneWidget);
      expect(Directionality.of(tester.element(arabicTitle)), TextDirection.rtl);
      await tester.runAsync(() => model.setLocale('es'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(progress).value, '2 de 4');
      expect(find.text('Revisión asistida'), findsOneWidget);
      expect(find.byType(SvgPicture), findsOneWidget);

      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(progress).value, '3 de 4');
      expect(find.text('Análisis automático con IA'), findsOneWidget);
      expect(find.byIcon(Icons.auto_awesome_rounded), findsOneWidget);

      await tester.drag(find.byType(PageView), const Offset(-250, 0));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(progress).value, '4 de 4');
      expect(find.text('Catálogo y herramientas'), findsOneWidget);
      expect(find.byIcon(Icons.library_books_rounded), findsOneWidget);
      expect(find.text(model.t('menu_uv')), findsOneWidget);
      expect(find.text(model.t('menu_watermark')), findsOneWidget);

      await tester.tap(find.text('Atrás'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(progress).value, '3 de 4');

      await tester.tap(find.text('Saltar'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(model.prefs.getBool('account_onboarding_seen'), isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(tester.getSemantics(progress).value, '1 de 4');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Quick tools have equal tap targets with wrapped labels', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(signedInApp());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(model.t('menu_watermark')), 200);
    await tester.pumpAndSettle();

    Rect tapTarget(String label) => tester.getRect(
      find.descendant(
        of: find.widgetWithText(ToolCard, label),
        matching: find.byType(InkWell),
      ),
    );

    final uv = tapTarget(model.t('menu_uv'));
    final watermark = tapTarget(model.t('menu_watermark'));
    expect(uv.size, watermark.size);
    expect(uv.top, watermark.top);
    expect(
      tester.getBottomLeft(find.text(model.t('menu_watermark'))).dy,
      lessThan(watermark.bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Manual selection and observations reach result exactly once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(signedInApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisión manual'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(model.t('review_manual_option')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Argentina');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Argentina'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NoteCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(model.t('start_review')));
    await tester.pumpAndSettle();
    final note = tester.widget<ReviewScreen>(find.byType(ReviewScreen)).note;
    for (var i = 0; i < note.reviewSteps(model.locale).length; i++) {
      final action = find.text(
        model.t(
          i % 3 == 0
              ? 'observed'
              : i % 3 == 1
              ? 'mismatch'
              : 'unable',
        ),
      );
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ResultScreen), findsOneWidget);
    expect(model.completedReviews, 1);
    expect(model.history.length, 1);
    expect(find.text(model.t('review_disclaimer')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Compact and tablet home layouts stay usable', (tester) async {
    for (final size in [
      const Size(320, 640),
      const Size(390, 844),
      const Size(768, 1024),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(signedInApp());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('Official SVG artwork renders through the SVG decoder', (
    tester,
  ) async {
    final note = catalog.notes.firstWhere((n) => n.image.endsWith('.svg'));
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('svg-capture'),
        child: AppScope(
          model: model,
          services: services,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: appTheme(),
            home: Scaffold(
              body: Center(child: NoteImage(note: note, height: 260)),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SvgNoteArtwork), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byKey(const Key('svg-capture')),
      matchesGoldenFile('goldens/svg-banknote.png'),
    );
  });

  testWidgets('Home visual reference at phone size', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      RepaintBoundary(key: const Key('capture'), child: signedInApp()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Suscribite y quitá los anuncios'), findsNothing);
    expect(find.text('Pago único'), findsNothing);
    await expectLater(
      find.byKey(const Key('capture')),
      matchesGoldenFile('goldens/home.png'),
    );
    await tester.tap(find.text('Análisis con IA'));
    await tester.pumpAndSettle();
    expect(find.text('Analizar con IA'), findsOneWidget);
  });

  testWidgets('Settings shows one recovery row and links to AI subscription', (
    tester,
  ) async {
    await tester.pumpWidget(signedInApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(model.t('menu_more')));
    await tester.pumpAndSettle();
    expect(find.text('Recuperar compras'), findsOneWidget);
    expect(find.text('Google Play · ↻'), findsNothing);
    expect(find.text('Planes mensuales y anuales'), findsOneWidget);
    await tester.tap(find.text('Chequeo con IA y sin anuncios'));
    await tester.pumpAndSettle();
    expect(find.text('Analizar con IA'), findsOneWidget);
    expect(
      find.text(
        'Los planes de chequeo con IA y sin anuncios todavía no están disponibles en esta versión.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'Light tool restores native state on pause, resume and pop with large text',
    (tester) async {
      final lightEvents = <bool>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformServices.channel, (call) async {
            if (call.method == 'setLightMode') {
              lightEvents.add((call.arguments as Map)['enabled'] as bool);
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(PlatformServices.channel, null),
      );
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        AppScope(
          model: model,
          services: services,
          child: MaterialApp(
            theme: appTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const Scaffold(body: SizedBox()),
          ),
        ),
      );
      final context = tester.element(find.byType(Scaffold));
      openScreen(context, const LightScreen(watermark: false));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      expect(lightEvents.last, true);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(lightEvents.last, false);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(lightEvents.last, true);
      Navigator.of(tester.element(find.byType(LightScreen))).pop();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(lightEvents.last, false);
    },
  );
}
