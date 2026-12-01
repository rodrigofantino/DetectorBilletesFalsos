import 'dart:async';
import 'dart:convert';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ai_account.dart';
import 'guest_session.dart';
import 'play_ai_subscription.dart';

enum PurchaseRestoreResult { restored, none, noAppStoreProducts, unavailable }

/// Android integrations retained from the 2.108 application. Preview platforms
/// deliberately keep working without Android advertising or camera.
class PlatformServices extends ChangeNotifier {
  PlatformServices(
    this.prefs, {
    Stream<String?> Function() subscriptionUserIds =
        AiAccount.subscriptionUserIds,
    Future<Map<String, dynamic>> Function(String) fetchAccount =
        AiAccount.fetchAccount,
  }) : _subscriptionUserIds = subscriptionUserIds,
       _fetchAccount = fetchAccount {
    _legacyAdsRemoved = prefs.getBool('purchase_remove_ads') ?? false;
    adsRemoved = _legacyAdsRemoved;
    analyticsConsent = prefs.getBool('analytics_consent');
  }

  static const packageId = 'com.appsimple.DetectorBilleteFalso2';
  static const productId = 'remove_ads';
  static const channel = MethodChannel('banknote_guide/platform');
  static const storeUrl =
      'https://play.google.com/store/apps/details?id=$packageId';
  static const bannerUnits = <String, String>{
    'main_menu': 'ca-app-pub-4703386652643425/9145624203',
    'review_result': 'ca-app-pub-4703386652643425/6959388457',
    'guided_review': 'ca-app-pub-4703386652643425/6959388457',
    'tool': 'ca-app-pub-4703386652643425/2253751481',
    'currency_info': 'ca-app-pub-4703386652643425/9226353946',
  };
  static const interstitialUnit = 'ca-app-pub-4703386652643425/5255319345';
  static const allowedEvents = <String, Set<String>>{
    'screen_view': {'screen_name'},
    'review_started': {'path'},
    'camera_result': {'result_kind'},
    'candidate_confirmed': {},
    'guide_step_answered': {'method'},
    'guide_completed': {'guide_kind'},
    'favorite_toggled': {'enabled'},
    'ai_report_count_snapshot': {'completed_count'},
    'ai_report_completed': {'completed_count'},
    'ai_purchase_screen_view': {},
    'ai_subscription_checkout_started': {},
    'ai_subscription_verified': {},
  };
  static const aiCompletedReportsBucketProperty = 'ai_report_count_bucket';
  static const _aiCompletedReportIdsKey = 'ai_completed_report_ids';
  static const _aiSubscriptionVerifiedKey = 'ai_subscription_verified';
  static const _aiSubscriptionCheckoutKey = 'ai_subscription_checkout_started';
  static const allowedScreens = {
    'main_menu',
    'about',
    'uv_detector',
    'watermark_viewer',
    'country_select',
    'currency_info',
    'bill_viewer',
    'review_setup',
    'guided_review',
    'review_result',
    'review_library',
  };

  final SharedPreferences prefs;
  final Stream<String?> Function() _subscriptionUserIds;
  final Future<Map<String, dynamic>> Function(String) _fetchAccount;
  bool _legacyAdsRemoved = false;
  DateTime? _subscriptionAdsUntil;
  String? _subscriptionUserId;
  StreamSubscription<String?>? _subscriptionSessions;
  AppLifecycleListener? _subscriptionLifecycle;
  Timer? _subscriptionRefreshTimer;
  Timer? _subscriptionAdsExpiry;
  int _subscriptionAdsRevision = 0;
  Future<void>? _subscriptionRefresh;
  Future<void> _aiReportCountUpdate = Future<void>.value();
  bool adsRemoved = false;
  bool adsInitialized = false;
  bool analyticsAvailable = false;
  bool? analyticsConsent;
  String? messageKey;
  int messageSequence = 0;
  Future<PurchaseRestoreResult>? _purchaseRestore;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSubscription;
  InterstitialAd? _interstitial;
  FirebaseAnalytics? _analytics;
  bool _disposed = false;
  bool _initializing = false;
  bool _showingInterstitial = false;
  bool _loadingInterstitial = false;

  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get hasPurchaseStore =>
      isAndroid || (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  bool get restoringPurchases => _purchaseRestore != null;

  /// Applies the current Play benefit from an authenticated account response.
  void updateSubscriptionAds(
    Map<String, dynamic> account, {
    required String userId,
  }) {
    if (_disposed || userId != _subscriptionUserId) return;
    _subscriptionAdsRevision++;
    final validUntil = account['subscriptionValidUntil'];
    final expiry = account['subscriptionActive'] == true && validUntil is String
        ? DateTime.tryParse(validUntil)
        : null;
    final now = DateTime.now();
    _subscriptionAdsExpiry?.cancel();
    _subscriptionAdsUntil = expiry != null && expiry.isAfter(now)
        ? expiry
        : null;
    if (_subscriptionAdsUntil case final until?) {
      _subscriptionAdsExpiry = Timer(until.difference(now), () {
        _subscriptionAdsUntil = null;
        _applyAdsEntitlement();
      });
    }
    _applyAdsEntitlement();
  }

  @visibleForTesting
  Future<void> startSubscriptionAdsMonitoring() {
    final initial = Completer<void>();
    void completeInitial() {
      if (!initial.isCompleted) initial.complete();
    }

    void changeUser(String? userId) {
      if (_disposed) return;
      _subscriptionUserId = userId;
      _subscriptionAdsRevision++;
      _subscriptionRefresh = null;
      _subscriptionAdsExpiry?.cancel();
      _subscriptionAdsUntil = null;
      _applyAdsEntitlement();
      _scheduleSubscriptionRefresh();
      unawaited(_refreshSubscriptionAds().whenComplete(completeInitial));
    }

    _subscriptionSessions = _subscriptionUserIds().listen(
      changeUser,
      onError: (Object _) => changeUser(null),
      onDone: completeInitial,
    );
    _subscriptionLifecycle = AppLifecycleListener(
      onResume: () {
        _applyAdsEntitlement();
        _scheduleSubscriptionRefresh();
        unawaited(_refreshSubscriptionAds());
      },
      onPause: () => _subscriptionRefreshTimer?.cancel(),
    );
    return initial.future;
  }

  void _scheduleSubscriptionRefresh() {
    _subscriptionRefreshTimer?.cancel();
    if (_subscriptionUserId == null) return;
    _subscriptionRefreshTimer = Timer.periodic(
      const Duration(minutes: 2),
      (_) => unawaited(_refreshSubscriptionAds()),
    );
  }

  Future<void> _refreshSubscriptionAds() async {
    final userId = _subscriptionUserId;
    if (_disposed || userId == null) return;
    final pending = _subscriptionRefresh;
    if (pending != null) return pending;
    final request = _loadSubscriptionAds(userId);
    _subscriptionRefresh = request;
    await request;
    if (identical(_subscriptionRefresh, request)) _subscriptionRefresh = null;
  }

  Future<void> _loadSubscriptionAds(String userId) async {
    final revision = _subscriptionAdsRevision;
    try {
      final account = await _fetchAccount(userId)
          .timeout(const Duration(seconds: 8));
      if (revision == _subscriptionAdsRevision) {
        updateSubscriptionAds(account, userId: userId);
      }
    } catch (_) {
      // Keep the existing verification until its deadline.
    }
  }

  static Future<Map<String, String>> readLegacyState() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return {};
    try {
      final result = await channel.invokeMapMethod<String, String>(
        'readLegacyState',
      );
      return result ?? {};
    } on PlatformException {
      return {};
    } on MissingPluginException {
      return {};
    }
  }

  Future<void> initialize() async {
    if (!isAndroid || _initializing) return;
    _initializing = true;
    // Listen before querying the store so pending transactions are never lost.
    _purchaseSubscription = InAppPurchase.instance.purchaseStream.listen(
      (items) => unawaited(_handlePurchases(items)),
      onError: (Object error) => _message('purchase_unavailable'),
    );
    await Future.wait([
      _initializeBilling(),
      _initializeAds(),
      _initializeAnalytics(),
    ]);
    _notify();
  }

  Future<void> _initializeBilling() async {
    try {
      if (!await InAppPurchase.instance.isAvailable()) return;
      if (await restorePurchases(userInitiated: false) ==
          PurchaseRestoreResult.unavailable) {
        _message('purchase_unavailable');
      }
    } catch (_) {
      // A store/network failure must preserve the locally cached entitlement.
    }
  }

  Future<PurchaseRestoreResult> restorePurchases({
    bool userInitiated = true,
  }) async {
    final pending = _purchaseRestore;
    if (pending != null) return pending;
    final restore = _restorePurchases(userInitiated: userInitiated);
    _purchaseRestore = restore;
    _notify();
    try {
      return await restore;
    } finally {
      _purchaseRestore = null;
      _notify();
    }
  }

  Future<PurchaseRestoreResult> _restorePurchases({
    required bool userInitiated,
  }) async {
    if (!hasPurchaseStore) return PurchaseRestoreResult.unavailable;
    try {
      final store = InAppPurchase.instance;
      if (!isAndroid) {
        if (!await store.isAvailable()) {
          return PurchaseRestoreResult.unavailable;
        }
        await store.restorePurchases();
        // There is no App Store SKU in this build to verify or grant.
        return PurchaseRestoreResult.noAppStoreProducts;
      }
      final addition = store
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
      final response = await addition.queryPastPurchases();
      if (response.error != null) return PurchaseRestoreResult.unavailable;
      // An authoritative successful query, unlike an empty restore event, can
      // clear an entitlement revoked/refunded in Play. Pending is never owned.
      final owned = response.pastPurchases.any(
        (purchase) =>
            purchase.productID == productId &&
            (purchase.status == PurchaseStatus.purchased ||
                purchase.status == PurchaseStatus.restored),
      );
      await _setAdsRemoved(owned);
      await _handlePurchases(response.pastPurchases, announceRestore: false);
      try {
        final subscriptionRestored =
            (!GuestSession.enabled || userInitiated) &&
            await _restorePlaySubscription(response.pastPurchases);
        return owned || subscriptionRestored
            ? PurchaseRestoreResult.restored
            : PurchaseRestoreResult.none;
      } catch (_) {
        return owned
            ? PurchaseRestoreResult.restored
            : PurchaseRestoreResult.unavailable;
      }
    } catch (_) {
      return PurchaseRestoreResult.unavailable;
    }
  }

  Future<bool> _restorePlaySubscription(
    List<GooglePlayPurchaseDetails> purchases,
  ) async {
    final subscriptions = purchases.where(
      (purchase) =>
          purchase.productID == playAiSubscriptionProduct &&
          (purchase.status == PurchaseStatus.purchased ||
              purchase.status == PurchaseStatus.restored),
    );
    if (subscriptions.isEmpty || AiAccount.endpoint.isEmpty) return false;
    final userId = GuestSession.enabled
        ? (await GuestSession.connect()).userId
        : (await AiAccount.auth).currentUser?.uid;
    if (userId == null) return false;
    final account = await AiAccount.fetchAccount(userId);
    if (account['playSubscriptionAvailable'] != true) return false;
    final matching = subscriptions.where(
      (purchase) =>
          GuestSession.enabled ||
          purchase.billingClientPurchase.obfuscatedAccountId ==
              account['playAccountId'],
    );
    var restored = false;
    for (final purchase in matching) {
      final result = await AiAccount.redeemPlaySubscription(
        userId,
        purchase.verificationData.serverVerificationData,
      );
      updateSubscriptionAds(result, userId: userId);
      restored |= result['subscriptionActive'] == true;
    }
    return restored;
  }

  Future<void> _handlePurchases(
    List<PurchaseDetails> purchases, {
    bool announceRestore = true,
  }) async {
    for (final purchase in purchases) {
      if (purchase.productID != productId) continue;
      switch (purchase.status) {
        case PurchaseStatus.pending:
          _message('purchase_pending');
          break;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await _setAdsRemoved(true);
          if (purchase.pendingCompletePurchase) {
            try {
              await InAppPurchase.instance.completePurchase(purchase);
            } catch (_) {
              // Store re-delivers unacknowledged transactions on reconnection.
              _message('purchase_failed');
              continue;
            }
          }
          if (announceRestore) _message('ads_removed');
          break;
        case PurchaseStatus.error:
          _message('purchase_failed');
          break;
        case PurchaseStatus.canceled:
          break;
      }
    }
  }

  Future<void> _setAdsRemoved(bool value) async {
    _legacyAdsRemoved = value;
    _applyAdsEntitlement();
    await prefs.setBool('purchase_remove_ads', value);
  }

  void _applyAdsEntitlement() {
    final removed =
        _legacyAdsRemoved ||
        (_subscriptionAdsUntil?.isAfter(DateTime.now()) ?? false);
    if (adsRemoved == removed) return;
    adsRemoved = removed;
    if (removed) {
      _interstitial?.dispose();
      _interstitial = null;
    } else if (adsInitialized) {
      _loadInterstitial();
    }
    _notify();
  }

  Future<void> _initializeAds() async {
    try {
      // Let an existing account suppress ads before the SDK requests one.
      await startSubscriptionAdsMonitoring().timeout(
        const Duration(seconds: 8),
        onTimeout: () {},
      );
      if (_disposed) return;
      await MobileAds.instance.initialize();
      if (_disposed) return;
      adsInitialized = true;
      if (!adsRemoved) _loadInterstitial();
      _notify();
    } catch (_) {
      // Reference and inspection screens remain available without ads.
    }
  }

  static String bannerUnitFor(
    String placement, {
    bool production = kReleaseMode,
  }) => production
      ? bannerUnits[placement] ?? bannerUnits['main_menu']!
      : 'ca-app-pub-3940256099942544/6300978111';

  void _loadInterstitial() {
    if (!isAndroid ||
        !adsInitialized ||
        adsRemoved ||
        _interstitial != null ||
        _loadingInterstitial ||
        _disposed) {
      return;
    }
    _loadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: kReleaseMode
          ? interstitialUnit
          : 'ca-app-pub-3940256099942544/1033173712',
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingInterstitial = false;
          if (_disposed || adsRemoved) {
            ad.dispose();
          } else {
            _interstitial = ad;
          }
        },
        onAdFailedToLoad: (_) {
          _loadingInterstitial = false;
        },
      ),
    );
  }

  /// The caller applies the preserved third-completed-review-per-day policy.
  /// No ad is shown late if one was unavailable at that completion.
  Future<void> showReviewInterstitial() async {
    final ad = _interstitial;
    if (!isAndroid || adsRemoved || ad == null || _showingInterstitial) return;
    _interstitial = null;
    _showingInterstitial = true;
    final completion = Completer<void>();
    void finish() {
      ad.dispose();
      _showingInterstitial = false;
      if (!completion.isCompleted) completion.complete();
      _loadInterstitial();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdDismissedFullScreenContent: (_) => finish(),
      onAdFailedToShowFullScreenContent: (_, _) => finish(),
    );
    try {
      await ad.show();
      await completion.future;
    } catch (_) {
      finish();
    }
  }

  Future<void> requestReview() async {
    if (!isAndroid) {
      await openStore();
      return;
    }
    try {
      if (prefs.getBool('manual_review_requested') == true ||
          !await InAppReview.instance.isAvailable()) {
        await openStore();
        return;
      }
      final started = DateTime.now();
      await InAppReview.instance.requestReview().timeout(
        const Duration(seconds: 12),
      );
      await prefs.setBool('manual_review_requested', true);
      // Play does not disclose whether the user submitted a rating. The old
      // implementation falls back when the native flow returns immediately.
      if (DateTime.now().difference(started).inMilliseconds < 1200) {
        await openStore();
      }
    } catch (_) {
      await openStore();
    }
  }

  Future<void> openStore() async {
    if (isAndroid) {
      try {
        if (await launchUrl(
          Uri.parse('market://details?id=$packageId'),
          mode: LaunchMode.externalApplication,
        )) {
          return;
        }
      } catch (_) {
        // Devices without Play still get the HTTPS listing below.
      }
    }
    try {
      final opened = await launchUrl(
        Uri.parse(storeUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) _message('review_store_unavailable');
    } catch (_) {
      _message('review_store_unavailable');
    }
  }

  Future<Map<String, dynamic>> scan(String locale) async {
    if (!isAndroid) {
      return {'status': 'unavailable', 'text': ''};
    }
    try {
      final result = await channel.invokeMapMethod<String, dynamic>('scan', {
        'locale': locale,
      });
      return result ?? {'status': 'cancelled', 'text': ''};
    } on PlatformException {
      return {'status': 'camera_error', 'text': ''};
    } on MissingPluginException {
      return {'status': 'unavailable', 'text': ''};
    }
  }

  Future<void> setLightMode(bool enabled) async {
    if (!isAndroid) return;
    try {
      await channel.invokeMethod<void>('setLightMode', {'enabled': enabled});
    } on PlatformException {
      // Keep the visual tool usable even if a device rejects window attributes.
    } on MissingPluginException {
      // Allows browser/widget previews without native hardware.
    }
  }

  Future<void> _initializeAnalytics() async {
    // Pass the existing Firebase Android app's values with --dart-define or
    // --dart-define-from-file. Nothing is invented or committed for this account.
    const encoded = String.fromEnvironment('FIREBASE_OPTIONS');
    if (encoded.isEmpty) return;
    try {
      final options = jsonDecode(encoded) as Map<String, dynamic>;
      final required = ['api_key', 'application_id', 'project_id'];
      if (required.any(
        (key) =>
            (options[key] ?? '').toString().isEmpty ||
            options[key].toString().startsWith('replace-with-'),
      )) {
        return;
      }
      final app = await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: options['api_key'] as String,
          appId: options['application_id'] as String,
          projectId: options['project_id'] as String,
          messagingSenderId: (options['gcm_sender_id'] ?? '').toString(),
        ),
      );
      _analytics = FirebaseAnalytics.instanceFor(app: app);
      analyticsAvailable = true;
      await _analytics!.setAnalyticsCollectionEnabled(analyticsConsent == true);
      if (analyticsConsent == true) {
        await _syncAiCompletedReportsAnalytics(snapshot: true);
      }
    } catch (_) {
      analyticsAvailable = false;
      _analytics = null;
    }
  }

  Future<void> setAnalyticsConsent(bool enabled) async {
    final wasEnabled = analyticsConsent == true;
    analyticsConsent = enabled;
    await prefs.setBool('analytics_consent', enabled);
    if (_analytics != null) {
      await _analytics!.setAnalyticsCollectionEnabled(enabled);
    }
    if (enabled && !wasEnabled) {
      await _syncAiCompletedReportsAnalytics(snapshot: true);
    }
    _notify();
  }

  Future<void> recordAiReportCompleted(String reportId) async {
    if (reportId.isEmpty) return;
    final previousUpdate = _aiReportCountUpdate;
    final updateLock = Completer<void>();
    _aiReportCountUpdate = updateLock.future;
    try {
      await previousUpdate;
      final ids = prefs.getStringList(_aiCompletedReportIdsKey) ?? <String>[];
      if (ids.contains(reportId)) return;
      final count = ids.length + 1;
      ids.add(reportId);
      await prefs.setStringList(_aiCompletedReportIdsKey, ids);
      await _syncAiCompletedReportsAnalytics(completedCount: count);
    } catch (_) {
      // Local analytics failures must never interrupt an AI report.
    } finally {
      updateLock.complete();
    }
  }

  Future<void> trackAiPurchaseScreenView() => track('ai_purchase_screen_view');

  Future<void> prepareAiSubscriptionCheckout() async {
    try {
      await prefs.setBool(_aiSubscriptionCheckoutKey, true);
    } catch (_) {
      // A local analytics failure must not interfere with Play Billing.
    }
  }

  Future<void> cancelAiSubscriptionCheckout() async {
    try {
      await prefs.setBool(_aiSubscriptionCheckoutKey, false);
    } catch (_) {
      // A local analytics failure must not interfere with Play Billing.
    }
  }

  Future<void> trackAiSubscriptionCheckoutStarted() =>
      track('ai_subscription_checkout_started');

  Future<void> trackAiSubscriptionVerified() async {
    try {
      if (prefs.getBool(_aiSubscriptionCheckoutKey) != true) return;
      await prefs.setBool(_aiSubscriptionCheckoutKey, false);
      if (analyticsConsent != true ||
          !analyticsAvailable ||
          prefs.getBool(_aiSubscriptionVerifiedKey) == true)
        return;
      await track('ai_subscription_verified');
      await prefs.setBool(_aiSubscriptionVerifiedKey, true);
    } catch (_) {
      // A local analytics failure must not interfere with the verified benefit.
    }
  }

  Future<void> _syncAiCompletedReportsAnalytics({
    int? completedCount,
    bool snapshot = false,
  }) async {
    if (!analyticsAvailable || analyticsConsent != true || _analytics == null) {
      return;
    }
    final ids = prefs.getStringList(_aiCompletedReportIdsKey);
    if (ids == null) {
      await prefs.setStringList(_aiCompletedReportIdsKey, []);
    }
    final count = completedCount ?? ids?.length ?? 0;
    final bucket = switch (count) {
      <= 0 => '0',
      1 => '1',
      2 => '2',
      _ => '3_plus',
    };
    try {
      await _analytics!.setUserProperty(
        name: aiCompletedReportsBucketProperty,
        value: bucket,
      );
    } catch (_) {
      // Analytics never blocks inspection or navigation.
    }
    if (snapshot) {
      await track('ai_report_count_snapshot', {'completed_count': count});
    } else if (completedCount != null) {
      await track('ai_report_completed', {'completed_count': count});
    }
  }

  static Map<String, Object> filterEventParameters(
    String event,
    Map<String, Object> values,
  ) => {
    for (final key in allowedEvents[event] ?? <String>{})
      if (values[key] is String || values[key] is num || values[key] is bool)
        key: values[key] is bool ? (values[key] == true ? 1 : 0) : values[key]!,
  };

  Future<void> track(
    String event, [
    Map<String, Object> parameters = const {},
  ]) async {
    if (!analyticsAvailable ||
        analyticsConsent != true ||
        !allowedEvents.containsKey(event)) {
      return;
    }
    if (event == 'screen_view' &&
        !allowedScreens.contains(parameters['screen_name'])) {
      return;
    }
    try {
      await _analytics!.logEvent(
        name: event,
        parameters: filterEventParameters(event, parameters),
      );
    } catch (_) {
      // Analytics never blocks inspection or navigation.
    }
  }

  void _message(String key) {
    messageKey = key;
    messageSequence++;
    _notify();
  }

  void clearMessage() {
    messageKey = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _purchaseSubscription?.cancel();
    _subscriptionSessions?.cancel();
    _subscriptionLifecycle?.dispose();
    _subscriptionRefreshTimer?.cancel();
    _subscriptionAdsExpiry?.cancel();
    _interstitial?.dispose();
    unawaited(setLightMode(false));
    super.dispose();
  }
}
