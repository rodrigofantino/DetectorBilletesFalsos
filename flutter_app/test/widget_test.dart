import 'dart:async';
import 'dart:convert';

import 'package:banknote_guide/core/app_model.dart';
import 'package:banknote_guide/core/catalog.dart';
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
    SharedPreferences.setMockInitialValues({'guest_onboarding_seen': true});
    final prefs = await SharedPreferences.getInstance();
    catalog = Catalog();
    await catalog.load();
    model = AppModel(catalog, prefs, systemLocale: 'es-AR');
    services = PlatformServices(prefs);
  });

  BanknoteApp app() => BanknoteApp(model: model, services: services);

  testWidgets(
    'BCEAO 1000 opens and starts its specific review on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final note = catalog.byId('xof_1000')!;
      await tester.pumpWidget(
        AppScope(
          model: model,
          services: services,
          child: MaterialApp(
            theme: appTheme(),
            home: CountryScreen(country: note.country),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final denomination = find.text(
        '${note.denomination} ${model.currencyLabel(note.currency)}',
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -480));
      await tester.pumpAndSettle();
      final card = tester
          .widgetList<NoteCard>(find.byType(NoteCard))
          .singleWhere((item) => item.note.id == note.id);
      final cardFinder = find.byWidget(card);
      await tester.ensureVisible(cardFinder);
      await tester.ensureVisible(denomination);
      await tester.tap(denomination);
      await tester.pumpAndSettle();

      expect(find.byType(NoteImage), findsOneWidget);
      expect(find.text('BCEAO 2003 banknote series'), findsOneWidget);
      for (
        var attempt = 0;
        attempt < 5 && find.byType(SourceButton).evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -360));
        await tester.pumpAndSettle();
      }
      expect(find.byType(SourceButton), findsOneWidget);
      expect(
        tester.widget<SourceButton>(find.byType(SourceButton)).note.sourceUrl,
        'https://www.bceao.int/en/content/cfa-f-5000-and-1000-banknotes',
      );

      for (
        var attempt = 0;
        attempt < 5 && find.byType(FilledButton).evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).first, const Offset(0, 360));
        await tester.pumpAndSettle();
      }
      final noteStart = find.byType(FilledButton).first;
      await tester.tap(noteStart);
      await tester.pumpAndSettle();
      expect(find.byType(NoteConfirmationScreen), findsOneWidget);

      final confirmationStart = find.byType(FilledButton).last;
      await tester.ensureVisible(confirmationStart);
      await tester.tap(confirmationStart);
      await tester.pumpAndSettle();
      expect(find.byType(ReviewScreen), findsOneWidget);
      final firstStep = note.raw['review']['steps'][0];
      final title =
          firstStep['title_texts'][model.locale] ??
          firstStep['title_texts']['en'];
      expect(find.text(title.toString()), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('ECB 5 Europa specimen and source fit a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final note = catalog.byId('eur_5_europa')!;
    await tester.pumpWidget(
      AppScope(
        model: model,
        services: services,
        child: MaterialApp(
          theme: appTheme(),
          home: NoteScreen(note: note),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NoteImage), findsOneWidget);
    expect(note.image, 'assets/bills_runtime/eu_5_europa_front.jpg');
    for (
      var attempt = 0;
      attempt < 5 && find.byType(SourceButton).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    final sourceButton = tester.widget<SourceButton>(find.byType(SourceButton));
    expect(
      sourceButton.note.sourceUrl,
      'https://www.ecb.europa.eu/press/pr/date/2013/html/pr130502_1.en.html',
    );
    expect(note.reviewSteps(model.locale), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('ECB 100 Europa specimen and source fit a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final note = catalog.byId('eur_100_europa')!;
    await tester.pumpWidget(
      AppScope(
        model: model,
        services: services,
        child: MaterialApp(
          theme: appTheme(),
          home: NoteScreen(note: note),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NoteImage), findsOneWidget);
    expect(note.image, 'assets/bills_runtime/eu_100_europa_front.jpg');
    for (
      var attempt = 0;
      attempt < 5 && find.byType(SourceButton).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    expect(
      tester.widget<SourceButton>(find.byType(SourceButton)).note.sourceUrl,
      'https://www.ecb.europa.eu/press/pr/date/2019/html/ecb.pr190528~b1158f43b6.en.html',
    );
    expect(note.reviewSteps(model.locale), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bank Indonesia 50000 2005 variant fits a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final note = catalog.byId('idr_50000_national_heroes_2005')!;
    await tester.pumpWidget(
      AppScope(
        model: model,
        services: services,
        child: MaterialApp(
          theme: appTheme(),
          home: NoteScreen(note: note),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NoteImage), findsOneWidget);
    expect(
      note.image,
      'assets/bills_runtime/id_50000_national_heroes_2005_front.jpg',
    );
    for (
      var attempt = 0;
      attempt < 5 && find.byType(SourceButton).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    expect(
      tester.widget<SourceButton>(find.byType(SourceButton)).note.sourceUrl,
      'https://www.bi.go.id/en/rupiah/gambar-uang/Detail-Uang.aspx?Bahan=Kertas&ID=31',
    );
    expect(note.reviewSteps(model.locale), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bolivia Bs50 Series J fits a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final note = catalog.byId('bob_50_serie_j')!;
    await tester.pumpWidget(
      AppScope(
        model: model,
        services: services,
        child: MaterialApp(
          theme: appTheme(),
          home: NoteScreen(note: note),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NoteImage), findsOneWidget);
    expect(note.image, 'assets/bills_runtime/bo_50_serie_j_front.jpg');
    for (
      var attempt = 0;
      attempt < 5 && find.byType(SourceButton).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    expect(
      tester.widget<SourceButton>(find.byType(SourceButton)).note.sourceUrl,
      startsWith('https://www.bcb.gob.bo/'),
    );
    expect(note.reviewSteps(model.locale), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets(r'US $100 Series 2006 specimen fits a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final note = catalog.byId('usd_100_series_2006')!;
    await tester.pumpWidget(
      AppScope(
        model: model,
        services: services,
        child: MaterialApp(
          theme: appTheme(),
          home: NoteScreen(note: note),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NoteImage), findsOneWidget);
    expect(
      note.image,
      'assets/bills_runtime/us_100_series_2006_front.jpg',
    );
    for (
      var attempt = 0;
      attempt < 5 && find.byType(SourceButton).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    expect(
      tester.widget<SourceButton>(find.byType(SourceButton)).note.sourceUrl,
      'https://www.uscurrency.gov/denominations/100',
    );
    expect(note.reviewSteps(model.locale), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mexico 500 Family F specimen fits a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final note = catalog.byId('mxn_500_family_f')!;
    await tester.pumpWidget(
      AppScope(
        model: model,
        services: services,
        child: MaterialApp(
          theme: appTheme(),
          home: NoteScreen(note: note),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NoteImage), findsOneWidget);
    expect(
      note.image,
      'assets/bills_runtime/mx_500_family_f_front.webp',
    );
    for (
      var attempt = 0;
      attempt < 5 && find.byType(SourceButton).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    expect(
      tester.widget<SourceButton>(find.byType(SourceButton)).note.sourceUrl,
      startsWith('https://www.banxico.org.mx/'),
    );
    expect(note.reviewSteps(model.locale), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mexico 500 Family G specimen and review fit a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final note = catalog.byId('mxn_500')!;
    await tester.pumpWidget(
      AppScope(
        model: model,
        services: services,
        child: MaterialApp(
          theme: appTheme(),
          home: NoteScreen(note: note),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NoteImage), findsOneWidget);
    expect(note.image, 'assets/bills_runtime/mx_500_family_g_front.png');
    for (
      var attempt = 0;
      attempt < 5 && find.byType(SourceButton).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    expect(
      tester.widget<SourceButton>(find.byType(SourceButton)).note.sourceUrl,
      'https://www.banxico.org.mx/billetes-y-monedas/billete-500-pesos-familia-g-c.html',
    );
    expect(note.reviewSteps(model.locale), hasLength(9));

    for (
      var attempt = 0;
      attempt < 5 && find.byType(FilledButton).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, 360));
      await tester.pumpAndSettle();
    }
    final noteStart = find.byType(FilledButton).first;
    await tester.ensureVisible(noteStart);
    await tester.tap(noteStart);
    await tester.pumpAndSettle();
    expect(find.byType(NoteConfirmationScreen), findsOneWidget);

    final confirmationStart = find.descendant(
      of: find.byType(NoteConfirmationScreen),
      matching: find.byType(FilledButton),
    );
    await tester.drag(
      find.descendant(
        of: find.byType(NoteConfirmationScreen),
        matching: find.byType(ListView),
      ),
      const Offset(0, -320),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(confirmationStart);
    await tester.tap(confirmationStart);
    await tester.pumpAndSettle();
    expect(find.byType(ReviewScreen), findsOneWidget);
    final firstStep = note.raw['review']['steps'][0];
    final title =
        firstStep['title_texts'][model.locale] ??
        firstStep['title_texts']['en'];
    expect(find.text(title.toString()), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mexico 50 Family G specimen fits a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final note = catalog.byId('mxn_50_family_g')!;
    await tester.pumpWidget(
      AppScope(
        model: model,
        services: services,
        child: MaterialApp(
          theme: appTheme(),
          home: NoteScreen(note: note),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NoteImage), findsOneWidget);
    expect(
      note.image,
      'assets/bills_runtime/mx_50_family_g_front.webp',
    );
    for (
      var attempt = 0;
      attempt < 5 && find.byType(SourceButton).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    expect(
      tester.widget<SourceButton>(find.byType(SourceButton)).note.sourceUrl,
      'https://www.banxico.org.mx/billetes-y-monedas/billete-50-pesos-familia-g.html',
    );
    expect(note.reviewSteps(model.locale), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Brazil 200 note and review fit a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final note = catalog.byId('brl_200')!;
    await tester.pumpWidget(
      AppScope(
        model: model,
        services: services,
        child: MaterialApp(
          theme: appTheme(),
          home: NoteScreen(note: note),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NoteImage), findsOneWidget);
    expect(note.image, 'assets/bills_runtime/br_200_front.webp');
    for (
      var attempt = 0;
      attempt < 5 && find.byType(SourceButton).evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
    }
    expect(
      tester.widget<SourceButton>(find.byType(SourceButton)).note.sourceUrl,
      'https://www.bcb.gov.br/cedulasemoedas/notadeduzentos',
    );
    expect(note.reviewSteps(model.locale), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Guest onboarding continues without asking for an account', (
    tester,
  ) async {
    await model.prefs.remove('guest_onboarding_seen');
    await tester.pumpWidget(app());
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
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets(
    'Onboarding is accessible and stays skipped when reopening the app',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await model.prefs.remove('guest_onboarding_seen');
      await tester.pumpWidget(app());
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

      // Locale updates notify synchronously; keep pumping while saves complete.
      unawaited(model.setLocale('ar'));
      await tester.pumpAndSettle();
      final arabicTitle = find.text(
        'ما الذي ستفحصه إذا ساورك الشك بشأن ورقة نقدية؟',
      );
      expect(arabicTitle, findsOneWidget);
      expect(Directionality.of(tester.element(arabicTitle)), TextDirection.rtl);
      unawaited(model.setLocale('es'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(progress).value, '2 de 4');
      expect(find.text('Verificar medidas de seguridad'), findsOneWidget);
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
      expect(model.prefs.getBool('guest_onboarding_seen'), isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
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
    await tester.pumpWidget(app());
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
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text(model.t('menu_guided_review')));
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
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('Catalog stacks complete series details in date order', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final seed = catalog.notes.firstWhere((note) => note.id == 'ars_20000');
    final base = Map.of(seed.raw)..remove('issue_year');
    final olderArtwork = catalog.byId('ars_10000')!.image;
    final undatedArtwork = catalog.byId('ars_2000')!.image;
    final series = [
      (
        id: 'ars_20000_2024',
        title: 'Newest design',
        year: 2024,
        artwork: seed.image,
      ),
      (
        id: 'ars_20000_2016',
        title: 'Older design',
        year: 2016,
        artwork: olderArtwork,
      ),
      (
        id: 'ars_20000',
        title: 'Undated design',
        year: null,
        artwork: undatedArtwork,
      ),
    ];
    catalog.loadJson(
      jsonEncode({
        'CurrencyInfo': [
          for (final (:id, :title, :year, :artwork) in series.reversed)
            {
              ...base,
              'note_id': id,
              'series': title,
              'image_path': 'res://$artwork',
              'summary_texts': {'es': 'Summary of $title'},
              'watermark_texts': {'es': 'Watermark of $title'},
              'security_features_texts': {
                'es': ['Feature of $title'],
              },
              'source_url': 'https://example.com/$id',
              'recognition': {
                ...seed.raw['recognition'] as Map,
                'front_reference': 'res://$artwork',
              },
              'issue_year': ?year,
            },
        ],
      }),
      jsonEncode(catalog.localizations),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        services: services,
        child: MaterialApp(
          theme: appTheme(),
          home: CountryScreen(country: seed.country),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final denominationCard = find.byType(NoteCard);
    expect(denominationCard, findsOneWidget);
    expect(tester.widget<NoteCard>(denominationCard).note.id, 'ars_20000_2024');
    await tester.tap(denominationCard);
    await tester.pumpAndSettle();

    expect(find.text('Newest design').hitTestable(), findsOneWidget);
    expect(find.text('Older design').hitTestable(), findsNothing);
    expect(find.text('Undated design').hitTestable(), findsNothing);

    final scrollable = find.byType(Scrollable);
    Finder section(String id) => find.byKey(ValueKey('note-series-$id'));
    Finder inSection(String id, Finder matching) =>
        find.descendant(of: section(id), matching: matching);

    for (final variant in series) {
      final heading = inSection(variant.id, find.text(variant.title));
      await tester.scrollUntilVisible(heading, 140, scrollable: scrollable);
      await tester.pumpAndSettle();
      expect(heading.hitTestable(), findsOneWidget);

      final artwork = inSection(variant.id, find.byType(NoteImage));
      expect(tester.widget<NoteImage>(artwork).note.image, variant.artwork);
      final favorite = inSection(variant.id, find.byType(FavoriteButton));
      expect(tester.widget<FavoriteButton>(favorite).note.id, variant.id);

      for (final text in [
        'Summary of ${variant.title}',
        'Feature of ${variant.title}',
        'Watermark of ${variant.title}',
      ]) {
        final details = inSection(variant.id, find.textContaining(text));
        await tester.scrollUntilVisible(details, 140, scrollable: scrollable);
        await tester.pumpAndSettle();
        expect(details.hitTestable(), findsOneWidget);
      }

      final source = inSection(variant.id, find.byType(SourceButton));
      await tester.scrollUntilVisible(source, 140, scrollable: scrollable);
      await tester.pumpAndSettle();
      expect(
        tester.widget<SourceButton>(source).note.sourceUrl,
        'https://example.com/${variant.id}',
      );
    }

    const olderId = 'ars_20000_2016';
    final openArtwork = inSection(
      olderId,
      find.text(model.t('open_note_viewer')),
    );
    await tester.scrollUntilVisible(openArtwork, -140, scrollable: scrollable);
    await tester.pumpAndSettle();
    await tester.tap(openArtwork);
    await tester.pumpAndSettle();
    final artwork = tester.widget<NoteArtworkScreen>(
      find.byType(NoteArtworkScreen),
    );
    expect(artwork.note.id, olderId);
    expect(artwork.note.image, olderArtwork);

    await tester.pageBack();
    await tester.pumpAndSettle();
    final startReview = inSection(olderId, find.text(model.t('start_review')));
    await tester.ensureVisible(startReview);
    await tester.pumpAndSettle();
    await tester.tap(startReview);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<NoteConfirmationScreen>(find.byType(NoteConfirmationScreen))
          .note
          .id,
      olderId,
    );
    expect(tester.takeException(), isNull);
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

  testWidgets('Official BCRA JPEG note assets render', (tester) async {
    for (final id in ['ars_20_guanaco_2017', 'ars_1000_hornero_2017']) {
      final note = catalog.byId(id)!;
      await tester.pumpWidget(
        AppScope(
          model: model,
          services: services,
          child: MaterialApp(
            theme: appTheme(),
            home: Scaffold(
              body: Center(child: NoteImage(note: note)),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pumpAndSettle();
      expect(
        find.byIcon(Icons.broken_image_outlined),
        findsNothing,
        reason: '$id should decode its unchanged official asset',
      );
      expect(tester.takeException(), isNull, reason: id);
    }
  });

  testWidgets('Home visual reference at phone size', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      RepaintBoundary(key: const Key('capture'), child: app()),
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
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(model.t('menu_more')));
    await tester.pumpAndSettle();
    expect(find.text('Recuperar compras'), findsOneWidget);
    expect(find.text('Google Play · ↻'), findsNothing);
    expect(find.text('Chequeo con IA y sin anuncios'), findsOneWidget);
    await tester.tap(find.text('Ver planes de IA'));
    await tester.pumpAndSettle();
    expect(find.text('Elegí tu plan de IA'), findsOneWidget);
    expect(find.text(model.t('ai_copy_097')), findsOneWidget);
    expect(find.text('Iniciar análisis'), findsNothing);
    expect(find.text('Historial'), findsNothing);
    expect(find.text('Iniciar sesión'), findsNothing);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('Ver planes de IA'), findsOneWidget);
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
