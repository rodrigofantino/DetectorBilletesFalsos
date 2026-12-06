import 'dart:convert';
import 'dart:io';

import 'package:banknote_guide/core/app_model.dart';
import 'package:banknote_guide/core/catalog.dart';
import 'package:banknote_guide/core/review_session.dart';
import 'package:banknote_guide/ui/onboarding_intro.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Catalog catalog;
  setUpAll(() {
    catalog = Catalog()
      ..loadJson(
        File('assets/data/currencyinfo.json').readAsStringSync(),
        File('assets/data/localizations.json').readAsStringSync(),
      );
  });

  test('denomination series sort by year and retain stable IDs', () {
    final rows = <Map<String, Object>>[
      {'note_id': 'ars_20', 'series': 'Unknown year'},
      {'note_id': 'ars_20_2000', 'series': '2000', 'issue_year': 2000},
      {'note_id': 'ars_20_2017', 'series': '2017', 'issue_year': 2017},
      {'note_id': 'ars_20_undated', 'series': 'Also unknown'},
      {'note_id': 'ars_20_2017_b', 'series': '2017 B', 'issue_year': 2017},
      {'note_id': 'ars_50', 'denomination': '50'},
    ];
    final catalog = Catalog()
      ..loadJson(
        jsonEncode({
          'CurrencyInfo': [
            for (final row in rows)
              {
                'country': 'Argentina',
                'currency': 'ars',
                'denomination': '20',
                ...row,
              },
          ],
        }),
        '{}',
      );
    final original = catalog.byId('ars_20')!;
    final variants = catalog.seriesFor(original);
    expect(variants.map((note) => note.id), [
      'ars_20_2017',
      'ars_20_2017_b',
      'ars_20_2000',
      'ars_20',
      'ars_20_undated',
    ]);
    expect(variants[3], same(original));
    expect(catalog.seriesFor(catalog.byId('ars_50')!).single.id, 'ars_50');
  });

  test(
    'pre-v3 notes and artwork remain pinned alongside catalog additions',
    () {
      expect(catalog.notes.length, 355);
      expect(catalog.countries.length, 102);
      expect(catalog.supportedLocales.length, 62);
      final manifest = jsonDecode(
        File('assets/data/baseline_manifest.json').readAsStringSync(),
      ) as Map;
      expect(manifest['baseline_commit'], 'a2c7a05');
      final python = Platform.isWindows ? 'python' : 'python3';
      final result = Process.runSync(python, [
        'tool/check_catalog_baseline.py',
      ]);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    },
  );

  test(
    'Flutter subscription labels preserve the imported localization assets',
    () {
      expect(
        catalog.text('ai_copy_016', 'en'),
        'Choose your subscription plan',
      );
      expect(catalog.text('ai_copy_049', 'en'), 'View subscriptions');
      expect(catalog.text('ai_copy_049', 'es'), 'Ver planes de IA');
    },
  );

  test('every active locale retains nonempty banknote and review text', () {
    for (final locale in catalog.supportedLocales) {
      expect(catalog.text('app_title', locale), isNotEmpty, reason: locale);
      for (final note in catalog.notes) {
        for (final field in ['summary', 'watermark']) {
          expect(
            note.localized(field, locale),
            isNotEmpty,
            reason: '${note.id}/$locale/$field',
          );
        }
        expect(
          note.localized('features', locale),
          isNotEmpty,
          reason: '${note.id}/$locale/features',
        );
        final steps = note.reviewSteps(locale);
        expect(steps, isNotEmpty);
        for (final step in steps) {
          for (final field in ['title', 'instruction', 'expected']) {
            expect(
              step[field],
              isNotEmpty,
              reason: '${note.id}/$locale/${step['step_id']}/$field',
            );
          }
        }
      }
    }
  });

  test('onboarding introduction covers every active locale', () {
    expect(onboardingIntros.keys, unorderedEquals(catalog.supportedLocales));
    expect(catalog.countries.length, greaterThan(100));
    for (final MapEntry(:key, :value) in onboardingIntros.entries) {
      expect(value.title.trim(), isNotEmpty, reason: key);
      expect(value.description.trim(), isNotEmpty, reason: key);
    }
  });

  test(
    'OCR requires both denomination and supporting country/reference tokens',
    () {
      expect(catalog.matchCandidates('unrelated text'), isEmpty);
      // Some baseline references explicitly include a numeric text token;
      // Bolivia requires issuer text in addition to its denomination.
      expect(
        catalog.matchCandidates('200').where((n) => n.id == 'bob_200'),
        isEmpty,
      );
      expect(catalog.matchCandidates('BANCO CENTRAL DE BOLIVIA'), isEmpty);
      final result = catalog.matchCandidates(
        '200 BANCO CENTRAL DE BOLIVIA DOSCIENTOS BOLIVIANOS',
      );
      expect(result.first.id, 'bob_200');
      expect(result.length, lessThanOrEqualTo(3));
      expect(
        catalog
            .matchCandidates('1200 BANCO CENTRAL DE BOLIVIA')
            .where((n) => n.id == 'bob_200'),
        isEmpty,
      );
    },
  );

  test(
    'review only completes after each step and changing an answer replaces it',
    () {
      final session = ReviewSession(catalog.notes.first, 'es');
      expect(session.answer('authentic'), false);
      expect(session.answers, isEmpty);
      for (var i = 0; i < session.steps.length; i++) {
        expect(session.complete, false);
        session.answer('observed');
      }
      expect(session.complete, true);
      session.previous();
      session.answer('mismatch');
      expect(session.counts['mismatch'], 1);
      expect(session.counts['observed'], session.steps.length - 1);
      expect(session.answers.length, session.steps.length);
    },
  );

  test(
    'completion frequency, day rollover, feedback and library persistence',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime(2026, 11, 27, 22);
      final model = AppModel(
        catalog,
        prefs,
        clock: () => now,
        systemLocale: 'es-AR',
      );
      expect(model.locale, 'es');
      final note = catalog.notes.first;
      expect(await model.recordReview(note.id, now, false), false);
      expect(await model.recordReview(note.id, now, false), false);
      expect(model.canShowCompletionFeedback, false);
      expect(await model.recordReview(note.id, now, false), true);
      expect(model.recents, [note.id]);
      now = DateTime(2026, 11, 28, 1);
      expect(model.dailyCompletedReviews, 0);
      expect(await model.recordReview(note.id, now, false), false);
      expect(model.dailyCompletedReviews, 1);
      await model.toggleFavorite(note.id);
      await model.setLocale('zh-Hant-TW');
      final restored = AppModel(catalog, prefs, clock: () => now);
      expect(restored.locale, 'zh_hant');
      expect(restored.favorites, {note.id});
      expect(restored.history.length, 4);
      expect(restored.completedReviews, 4);
      expect(restored.dailyCompletedReviews, 1);
      await restored.clearHistory();
      expect(restored.history, isEmpty);
      expect(restored.recents, isEmpty);
      expect(restored.favorites, {note.id});
    },
  );

  test(
    'rating eligibility uses three distinct days or three AI reports',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime(2026, 1, 1);
      var model = AppModel(catalog, prefs, clock: () => now);
      await model.recordUsageDay();
      await model.recordUsageDay();
      now = DateTime(2026, 1, 2);
      await model.recordUsageDay();
      expect(model.canShowCompletionFeedback, false);
      now = DateTime(2026, 1, 3);
      model = AppModel(catalog, prefs, clock: () => now);
      await model.recordUsageDay();
      expect(model.canShowCompletionFeedback, true);
      await model.markCompletionFeedbackShown();
      expect(model.canShowCompletionFeedback, false);
      SharedPreferences.setMockInitialValues({
        'ai_completed_report_ids': ['1', '2', '3'],
      });
      final aiPrefs = await SharedPreferences.getInstance();
      final aiModel = AppModel(catalog, aiPrefs, clock: () => now);
      expect(aiModel.canShowCompletionFeedback, true);
      await aiPrefs.setBool('manual_review_requested', true);
      expect(aiModel.canShowCompletionFeedback, false);
    },
  );

  test('Godot import preserves settings, library, counters, purchase and consent once', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final id = catalog.notes.first.id;
    final files = {
      'settings.cfg': '[locale]\noverride="es"',
      'guided_review_history.cfg':
          '[meta]\nversion=1\n[library]\nhistory=[{\n"note_id": "$id",\n"completed_at": 123,\n"started_at": 100,\n"guide_kind": "specific"\n}]\nrecents=Array[String](["$id"])\nfavorites={"$id": true}',
      'review_state.cfg': '[review]\nreview_day="2026-11-27"\ndaily_completed_reviews=2\ncompleted_reviews=8\nmanual_review_requested=true',
      'purchase_state.cfg': '[purchase]\nremove_ads=true',
      'analytics_consent.cfg': '[analytics]\ndecided=true\nenabled=false',
    };
    await AppModel.importLegacyState(prefs, files);
    final model = AppModel(catalog, prefs, clock: () => DateTime(2026, 11, 27));
    expect(model.locale, 'es');
    expect(model.favorites, {id});
    expect(model.history.single['note_id'], id);
    expect(model.recents, [id]);
    expect(model.completedReviews, 8);
    expect(await model.recordReview(id, DateTime(2026, 11, 27), false), true);
    expect(prefs.getBool('purchase_remove_ads'), true);
    expect(prefs.getBool('analytics_consent'), false);
    expect(prefs.getBool('manual_review_requested'), true);
    await AppModel.importLegacyState(prefs, {
      'settings.cfg': '[locale]\noverride="fr"',
    });
    expect(AppModel(catalog, prefs).locale, 'es');
  });

  test('completed legacy import repairs service manual review key without native files', () async {
    SharedPreferences.setMockInitialValues({
      'legacy_godot_import_v1': true,
      AppModel.stateKey: jsonEncode({
        'manual_review_requested': true,
        'completed_reviews': 12,
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final originalState = prefs.getString(AppModel.stateKey);
    await AppModel.importLegacyState(prefs, {});
    expect(prefs.getBool('manual_review_requested'), true);
    expect(prefs.getString(AppModel.stateKey), originalState);
    // A preference subsequently written by the Flutter service takes priority
    // over the old copy retained in the core import snapshot.
    await prefs.setBool('manual_review_requested', false);
    await AppModel.importLegacyState(prefs, {});
    expect(prefs.getBool('manual_review_requested'), false);
  });

  test('manual review repair tolerates malformed core state', () async {
    SharedPreferences.setMockInitialValues({
      'legacy_godot_import_v1': true,
      AppModel.stateKey: '{invalid json',
    });
    final prefs = await SharedPreferences.getInstance();
    await AppModel.importLegacyState(prefs, {});
    expect(prefs.containsKey('manual_review_requested'), false);
    expect(prefs.getString(AppModel.stateKey), '{invalid json');
  });
}
