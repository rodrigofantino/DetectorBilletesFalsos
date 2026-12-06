import 'dart:convert';

import 'package:flutter/services.dart';

String normalizeLocale(String raw) {
  final value = raw.trim().toLowerCase().replaceAll('-', '_');
  if (value.startsWith('zh_hant') ||
      value.startsWith('zh_tw') ||
      value.startsWith('zh_hk')) {
    return 'zh_hant';
  }
  return value.split('_').first;
}

String assetPath(String path) => path.replaceFirst('res://', '');

dynamic localizedValue(dynamic raw, String locale, [dynamic fallback = '']) {
  if (raw is! Map || raw.isEmpty) return fallback;
  return raw[locale] ?? raw['en'] ?? raw.values.first;
}

class Banknote {
  Banknote(this.raw, this.catalog);
  final Map<String, dynamic> raw;
  final Catalog catalog;

  String get id =>
      (raw['note_id'] ??
              raw['id'] ??
              '${currency}_${denomination.toLowerCase().replaceAll(' ', '_').replaceAll('.', '')}')
          .toString();
  String get country => raw['country']?.toString() ?? '';
  String get currency => raw['currency']?.toString() ?? '';
  String get denomination => raw['denomination']?.toString() ?? '';
  String get series => raw['series']?.toString() ?? '';
  int? get issueYear =>
      raw['issue_year'] is int ? raw['issue_year'] as int : null;
  String get image => assetPath(
    (raw['image_path'] ??
            catalog.localizations['country_image_paths']?[country] ??
            '')
        .toString(),
  );
  String get source => raw['source']?.toString() ?? '';
  String get sourceUrl => raw['source_url']?.toString() ?? '';
  bool get requiresSpecimenOverlay =>
      country == 'Maldives' || currency == 'mvr';
  bool get hasSpecificReview =>
      raw['review'] is Map &&
      raw['review']['status'] == 'ready' &&
      raw['review']['steps'] is List &&
      (raw['review']['steps'] as List).isNotEmpty;

  /// Matches Godot's localized field -> English -> first variant -> flat fallback.
  dynamic localized(String field, String locale) {
    final base = switch (field) {
      'summary' => 'summary_text',
      'watermark' => 'watermark_text',
      'features' => 'security_features',
      _ => field,
    };
    final localizedKey = base == 'security_features'
        ? 'security_features_texts'
        : '${base}s';
    final value = localizedValue(raw[localizedKey], locale, null);
    if (value is List && value.isNotEmpty) {
      return List<String>.from(
        value.map((e) => e.toString().trim()).where((e) => e.isNotEmpty),
      );
    }
    if (value is String && value.trim().isNotEmpty) return value.trim();
    if (base == 'security_features') {
      return List<String>.from(
        (raw[base] as List? ?? [])
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty),
      );
    }
    final flat = raw[base]?.toString().trim() ?? '';
    if (flat.isNotEmpty) return flat;
    return (raw[base == 'summary_text' ? 'description' : 'watermark'] ?? '')
        .toString()
        .replaceAll('_', ' ');
  }

  List<Map<String, dynamic>> reviewSteps(String locale) {
    if (hasSpecificReview) {
      return (raw['review']['steps'] as List)
          .whereType<Map>()
          .map(
            (step) => <String, dynamic>{
              ...Map<String, dynamic>.from(step),
              'step_id': step['step_id']?.toString() ?? 'step_0',
              'method': step['method']?.toString() ?? 'visual',
              'title': localizedValue(
                step['title_texts'],
                locale,
                catalog.text('step_compare_title', locale),
              ),
              'instruction': localizedValue(
                step['instruction_texts'],
                locale,
                catalog.text('step_compare_instruction', locale),
              ),
              'expected': localizedValue(step['expected_texts'], locale),
              'reference_path': assetPath(
                (step['reference_path'] ?? image).toString(),
              ),
            },
          )
          .toList();
    }
    final features = localized('features', locale) as List<String>;
    final references = features.isNotEmpty
        ? features
        : [localized('summary', locale).toString()];
    return [
      for (var i = 0; i < references.length; i++)
        {
          'step_id': features.isEmpty ? 'general_reference' : 'reference_$i',
          'method': 'visual',
          'title': catalog.text('step_compare_title', locale),
          'instruction': catalog.text('step_compare_instruction', locale),
          'expected': references[i],
          'reference_path': image,
        },
    ];
  }
}

class Catalog {
  List<Banknote> notes = [];
  Map<String, dynamic> localizations = {};
  Map<String, Banknote> _byId = {};
  Map<(String, String, String), List<Banknote>> _seriesByDenomination = {};

  (String, String, String) _denominationKey(Banknote note) =>
      (note.country, note.currency, note.denomination);

  Future<void> load({AssetBundle? bundle}) async {
    final assets = bundle ?? rootBundle;
    final values = await Future.wait([
      assets.loadString('assets/data/currencyinfo.json'),
      assets.loadString('assets/data/localizations.json'),
    ]);
    loadJson(values[0], values[1]);
  }

  void loadJson(String catalogJson, String localizationJson) {
    final data = jsonDecode(catalogJson) as Map<String, dynamic>;
    localizations = jsonDecode(localizationJson) as Map<String, dynamic>;
    notes = (data['CurrencyInfo'] as List)
        .map((value) => Banknote(Map<String, dynamic>.from(value as Map), this))
        .toList(growable: false);
    _byId = {for (final note in notes) note.id: note};
    if (_byId.length != notes.length) {
      throw const FormatException('Duplicate banknote identifiers');
    }
    final groups = <(String, String, String), List<Banknote>>{};
    for (final note in notes) {
      (groups[_denominationKey(note)] ??= []).add(note);
    }
    _seriesByDenomination = groups.map((key, group) {
      final ordered = group.indexed.toList();
      ordered.sort((a, b) {
        final byYear = (b.$2.issueYear ?? 0).compareTo(a.$2.issueYear ?? 0);
        return byYear == 0 ? a.$1.compareTo(b.$1) : byYear;
      });
      return MapEntry(key, List.unmodifiable(ordered.map((entry) => entry.$2)));
    });
  }

  Banknote? byId(String id) => _byId[id];
  List<Banknote> seriesFor(Banknote note) =>
      _seriesByDenomination[_denominationKey(note)] ?? [note];
  List<String> get countries =>
      notes.map((e) => e.country).toSet().toList()..sort();
  List<String> get supportedLocales =>
      List<String>.from(localizations['supported_locales'] ?? ['en']);
  String localeDisplayName(String locale) =>
      localizations['locale_display_names']?[locale]?.toString() ?? locale;

  String label(String section, String key, String locale, [String? fallback]) {
    final builtIn = localizations[section] as Map? ?? {};
    final external = localizations['external']?[section]?[locale];
    final validExternal =
        external is Map &&
        external.isNotEmpty &&
        external.values.every((value) => value is String);
    final selected = validExternal
        ? external
        : (builtIn[locale] ?? builtIn['en'] ?? {});
    // Country/currency maps use English directly for missing keys; UI has the
    // extra built-in locale fallback retained from AppState.t.
    final builtInLocale = builtIn[locale] as Map? ?? {};
    final builtInEnglish = builtIn['en'] as Map? ?? {};
    return (selected[key] ??
            (section == 'ui_texts' ? builtInLocale[key] : null) ??
            builtInEnglish[key] ??
            fallback ??
            key)
        .toString();
  }

  // Keep Flutter copy changes separate from the pinned migration assets.
  String text(String key, String locale) => switch ((locale, key)) {
    ('en', 'ai_copy_016') => 'Choose your subscription plan',
    ('en', 'ai_copy_049') => 'View subscriptions',
    ('es', 'ai_copy_017') => 'Análisis de seguridad del billete con IA',
    ('es', 'condition_title') => 'Estado de conservación',
    ('es', 'condition_very_poor') => 'Muy deteriorado',
    ('es', 'condition_poor') => 'Deteriorado',
    ('es', 'condition_fair') => 'Estado aceptable',
    ('es', 'condition_good') => 'Buen estado',
    ('es', 'condition_excellent') => 'Excelente estado',
    ('es', 'condition_undetermined') => 'No se puede determinar',
    ('es', 'condition_not_evaluated') => 'No evaluado',
    ('es', 'condition_caption') => 'Estimación visual basada en las fotos.',
    ('es', 'condition_limits_checks') =>
      'El deterioro dificulta la revisión de algunas medidas.',
    (_, 'condition_title') => 'Physical condition',
    (_, 'condition_very_poor') => 'Very worn',
    (_, 'condition_poor') => 'Worn',
    (_, 'condition_fair') => 'Fair condition',
    (_, 'condition_good') => 'Good condition',
    (_, 'condition_excellent') => 'Excellent condition',
    (_, 'condition_undetermined') => 'Cannot be determined',
    (_, 'condition_not_evaluated') => 'Not evaluated',
    (_, 'condition_caption') => 'Visual estimate based on the photos.',
    (_, 'condition_limits_checks') =>
      'Wear makes some security features harder to review.',
    _ => label('ui_texts', key, locale),
  };

  List<Banknote> matchCandidates(String text) {
    String normalize(String value) => value
        .toUpperCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
        .trim();
    final normalized = ' ${normalize(text)} ';
    bool contains(dynamic value) {
      final token = normalize(value.toString());
      return token.isNotEmpty && normalized.contains(' $token ');
    }

    final scored = <({Banknote note, int score, int index})>[];
    for (var index = 0; index < notes.length; index++) {
      final note = notes[index];
      final recognition = note.raw['recognition'];
      if (recognition is! Map) continue;
      var score = 0;
      var denomination = false;
      var support = false;
      for (final token in recognition['denomination_tokens'] as List? ?? []) {
        if (contains(token)) {
          score += 4;
          denomination = true;
        }
      }
      for (final token in recognition['text_tokens'] as List? ?? []) {
        if (contains(token)) {
          score += 5;
          support = true;
        }
      }
      for (final token
          in localizations['country_tokens']?[note.country] as List? ?? []) {
        if (contains(token)) {
          score += 3;
          support = true;
        }
      }
      if (denomination && support && score >= 7) {
        scored.add((note: note, score: score, index: index));
      }
    }
    scored.sort(
      (a, b) => a.score == b.score
          ? a.index.compareTo(b.index)
          : b.score.compareTo(a.score),
    );
    return scored.take(3).map((item) => item.note).toList();
  }
}
