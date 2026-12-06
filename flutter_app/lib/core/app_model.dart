import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog.dart';

class AppModel extends ChangeNotifier {
  AppModel(
    this.catalog,
    this.prefs, {
    DateTime Function()? clock,
    String? systemLocale,
  }) : _clock = clock ?? DateTime.now,
       _systemLocale =
           systemLocale ??
           WidgetsBinding.instance.platformDispatcher.locale.toLanguageTag() {
    try {
      final decoded = jsonDecode(prefs.getString(stateKey) ?? '{}');
      if (decoded is Map) _state = Map<String, dynamic>.from(decoded);
    } on FormatException {
      debugPrint('Saved Flutter preferences are invalid; using defaults.');
    }
    _localeOverride = _state['locale_override']?.toString() ?? '';
    _favorites = _ids(_state['favorites']).toSet();
    _recents = _ids(_state['recents']).toSet().take(10).toList();
    _history =
        (_state['history'] is List ? _state['history'] as List : const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((e) => catalog.byId(e['note_id']?.toString() ?? '') != null)
            .take(50)
            .toList();
  }

  static const stateKey = 'banknote_core_state_v1';
  final Catalog catalog;
  final SharedPreferences prefs;
  final DateTime Function() _clock;
  final String _systemLocale;
  Map<String, dynamic> _state = {};
  String _localeOverride = '';
  Set<String> _favorites = {};
  List<String> _recents = [];
  List<Map<String, dynamic>> _history = [];
  Future<void> _saving = Future.value();

  List<String> _ids(dynamic values) => values is List
      ? values
            .map((e) => e.toString())
            .where((e) => catalog.byId(e) != null)
            .toList()
      : [];

  String get locale {
    final selected = normalizeLocale(
      _localeOverride.isEmpty ? _systemLocale : _localeOverride,
    );
    return catalog.supportedLocales.contains(selected) ? selected : 'en';
  }

  String get localeOverride => _localeOverride;
  bool get usesPhoneLocale => _localeOverride.isEmpty;
  Set<String> get favorites => Set.unmodifiable(_favorites);
  List<String> get recents => List.unmodifiable(_recents);
  List<Map<String, dynamic>> get history => List.unmodifiable(
    _history.map((e) => Map<String, dynamic>.unmodifiable(e)),
  );
  int get completedReviews =>
      (_state['completed_reviews'] as num?)?.toInt() ?? 0;
  int get dailyCompletedReviews => _state['review_day'] == _today
      ? (_state['daily_completed_reviews'] as num?)?.toInt() ?? 0
      : 0;
  String get _today => _clock().toIso8601String().substring(0, 10);
  String t(String key) => catalog.text(key, locale);
  String countryLabel(String country) => catalog.label(
    'country_labels',
    country,
    locale,
    country.replaceAll('_', ' '),
  );
  String currencyLabel(String currency) => catalog.label(
    'currency_labels',
    currency,
    locale,
    currency.toUpperCase(),
  );
  List<String> get countries => catalog.countries
    ..sort((a, b) {
      final result = countryLabel(a)
          .toLowerCase()
          .compareTo(countryLabel(b).toLowerCase());
      return result == 0 ? a.compareTo(b) : result;
    });

  Future<void> setLocale(String value) async {
    final normalized = normalizeLocale(value);
    _localeOverride = value.isEmpty
        ? ''
        : catalog.supportedLocales.contains(normalized)
        ? normalized
        : 'en';
    _state['locale_override'] = _localeOverride;
    notifyListeners();
    await _save();
  }

  Future<bool> toggleFavorite(String id) async {
    if (catalog.byId(id) == null) return false;
    if (!_favorites.remove(id)) _favorites.add(id);
    notifyListeners();
    await _save();
    return _favorites.contains(id);
  }

  /// Called once per completed session by its owner. Returns the pre-v3 policy:
  /// one interstitial opportunity after every third completion per local day.
  Future<bool> recordReview(
    String noteId,
    DateTime startedAt,
    bool generic,
  ) async {
    if (catalog.byId(noteId) == null) return false;
    final now = _clock();
    _history.insert(0, {
      'note_id': noteId,
      'completed_at': now.millisecondsSinceEpoch ~/ 1000,
      'started_at': startedAt.millisecondsSinceEpoch ~/ 1000,
      'guide_kind': generic ? 'generic' : 'specific',
    });
    _history = _history.take(50).toList();
    _recents.remove(noteId);
    _recents.insert(0, noteId);
    _recents = _recents.take(10).toList();
    final daily = dailyCompletedReviews + 1;
    _state['review_day'] = _today;
    _state['daily_completed_reviews'] = daily;
    _state['completed_reviews'] = completedReviews + 1;
    _state['usage_count'] = ((_state['usage_count'] as num?)?.toInt() ?? 0) + 1;
    notifyListeners();
    await _save();
    return daily % 3 == 0;
  }

  bool get canShowCompletionFeedback =>
      prefs.getBool('manual_review_requested') != true &&
      ((_state['last_feedback_prompt_unix'] as num?)?.toInt() ?? 0) <= 0 &&
      (((_state['review_usage_days'] as List?)?.length ?? 0) >= 3 ||
          (prefs.getStringList('ai_completed_report_ids')?.length ?? 0) >= 3);

  Future<void> recordUsageDay() async {
    final days = (_state['review_usage_days'] as List? ?? [])
        .cast<String>()
        .toSet();
    if (days.length >= 3 || !days.add(_today)) return;
    _state['review_usage_days'] = days.toList();
    await _save();
  }

  Future<void> markCompletionFeedbackShown() async {
    _state['last_feedback_prompt_unix'] =
        _clock().millisecondsSinceEpoch ~/ 1000;
    await _save();
  }

  Future<void> recordSuccessfulUse() async {
    _state['usage_count'] = ((_state['usage_count'] as num?)?.toInt() ?? 0) + 1;
    await _save();
  }

  Future<void> clearHistory() async {
    _history.clear();
    _recents.clear();
    notifyListeners();
    await _save();
  }

  Future<void> _save() {
    _state['favorites'] = _favorites.toList();
    _state['recents'] = _recents;
    _state['history'] = _history;
    final snapshot = jsonEncode(_state);
    final previous = _saving;
    _saving = () async {
      // A failed write must not prevent later saves from being attempted.
      try {
        await previous;
      } catch (_) {
        /* The original caller received it. */
      }
      if (!await prefs.setString(stateKey, snapshot)) {
        throw StateError('Could not persist the banknote library.');
      }
    }();
    return _saving;
  }

  /// Imports retained Godot preferences when the Flutter APK upgrades the same
  /// Android package. Source files are never modified or removed. Native code
  /// supplies raw CFG texts; no platform filesystem API is needed by this layer.
  static Future<void> importLegacyState(
    SharedPreferences prefs,
    Map<String, dynamic> rawFiles,
  ) async {
    // Earlier Flutter migrations stored this flag only in the core JSON. The
    // review service owns its standalone key; repair that omission even when
    // the one-time import already completed or native files are unavailable.
    await _synchronizeManualReviewFlag(prefs);
    if (prefs.getBool('legacy_godot_import_v1') == true || rawFiles.isEmpty) {
      return;
    }
    Map<String, dynamic> cfg(String filename) =>
        parseLegacyConfig(rawFiles[filename]?.toString() ?? '');
    final settings = cfg('settings.cfg');
    final library = cfg('guided_review_history.cfg');
    final review = cfg('review_state.cfg');
    if (prefs.getString(stateKey) == null) {
      final state = <String, dynamic>{
        'locale_override': settings['locale.override'] ?? '',
        'history': library['library.history'] is List
            ? library['library.history']
            : [],
        'recents': library['library.recents'] is List
            ? library['library.recents']
            : [],
        'favorites': library['library.favorites'] is Map
            ? (library['library.favorites'] as Map).keys.toList()
            : [],
      };
      for (final key in [
        'usage_count',
        'first_launch_unix',
        'last_prompt_unix',
        'last_feedback_prompt_unix',
        'manual_review_requested',
        'review_day',
        'daily_completed_reviews',
        'completed_reviews',
      ]) {
        if (review.containsKey('review.$key')) {
          state[key] = review['review.$key'];
        }
      }
      if (!await prefs.setString(stateKey, jsonEncode(state))) {
        throw StateError('Legacy preference import could not be saved');
      }
    }
    await _synchronizeManualReviewFlag(prefs);
    final purchase = cfg('purchase_state.cfg');
    if (!prefs.containsKey('purchase_remove_ads') &&
        purchase['purchase.remove_ads'] is bool) {
      if (!await prefs.setBool(
        'purchase_remove_ads',
        purchase['purchase.remove_ads'] as bool,
      )) {
        throw StateError('Legacy purchase preference could not be saved');
      }
    }
    final analytics = cfg('analytics_consent.cfg');
    if (!prefs.containsKey('analytics_consent') &&
        analytics['analytics.decided'] == true) {
      if (!await prefs.setBool(
        'analytics_consent',
        analytics['analytics.enabled'] == true,
      )) {
        throw StateError('Legacy analytics preference could not be saved');
      }
    }
    if (!await prefs.setBool('legacy_godot_import_v1', true)) {
      throw StateError('Legacy preference import could not be marked complete');
    }
  }

  static Future<void> _synchronizeManualReviewFlag(
    SharedPreferences prefs,
  ) async {
    if (prefs.containsKey('manual_review_requested')) return;
    final serialized = prefs.getString(stateKey);
    if (serialized == null) return;
    dynamic state;
    try {
      state = jsonDecode(serialized);
    } on FormatException {
      // Do not replace or reinterpret malformed state during a repair.
      return;
    }
    if (state is! Map || state['manual_review_requested'] is! bool) return;
    if (!await prefs.setBool(
      'manual_review_requested',
      state['manual_review_requested'] as bool,
    )) {
      throw StateError('Legacy manual review preference could not be saved');
    }
  }

  /// Parses the JSON-compatible ConfigFile values used by the previous release,
  /// including Godot's Array[String](...) and PackedStringArray(...) wrappers.
  /// Unknown variant encodings are ignored rather than evaluated as code.
  @visibleForTesting
  static Map<String, dynamic> parseLegacyConfig(String source) {
    final result = <String, dynamic>{};
    var section = '';
    String? key;
    final buffer = StringBuffer();
    void flush() {
      if (key == null) return;
      var raw = buffer.toString().trim();
      final typed = RegExp(
        r'^Array\[[^\]]+\]\((.*)\)$',
        dotAll: true,
      ).firstMatch(raw);
      if (typed != null) raw = typed[1]!;
      final packed = RegExp(
        r'^PackedStringArray\((.*)\)$',
        dotAll: true,
      ).firstMatch(raw);
      if (packed != null) raw = '[${packed[1]}]';
      try {
        result['$section.$key'] = jsonDecode(raw);
      } on FormatException {
        debugPrint('Skipped unsupported legacy preference: $section.$key');
      }
      buffer.clear();
      key = null;
    }

    for (final line in const LineSplitter().convert(source)) {
      final trimmed = line.trim();
      if (trimmed.isEmpty ||
          trimmed.startsWith(';') ||
          trimmed.startsWith('#')) {
        continue;
      }
      final header = RegExp(r'^\[([^\]]+)\]$').firstMatch(trimmed);
      if (header != null) {
        flush();
        section = header[1]!;
        continue;
      }
      final assignment = RegExp(r'^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$')
          .firstMatch(trimmed);
      if (assignment != null) {
        flush();
        key = assignment[1];
        buffer.write(assignment[2]);
      } else if (key != null) {
        buffer.writeln();
        buffer.write(trimmed);
      }
    }
    flush();
    return result;
  }
}
