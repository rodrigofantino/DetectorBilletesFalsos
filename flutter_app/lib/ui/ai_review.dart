import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/catalog.dart';
import '../core/app_model.dart';
import '../services/app_banner.dart';
import '../services/apple_ai_subscription.dart';
import '../services/guest_session.dart';
import '../services/platform_services.dart';
import '../services/play_ai_subscription.dart';
import 'ai_capture.dart';
import 'app.dart';
import 'subscription_copy.dart';

/// The existing report does not identify independent security measures, so
/// multiple differences cannot safely be counted as independent for red.
int visualAssessmentLevel(Iterable<Map> features) {
  final statuses = features
      .map((feature) => feature['status'])
      .where(
        (status) =>
            const {'consistent', 'partial', 'inconsistent'}.contains(status),
      )
      .toList();
  if (statuses.isEmpty) return 0;
  if (statuses.contains('inconsistent')) return 2;
  final matches = statuses.where((status) => status == 'consistent').length;
  if (statuses.length == 1 && matches == 1) return 0;
  if (matches >= 2 && matches * 2 > statuses.length) return 3;
  return 2;
}

String? genericReviewTitle(
  Map? metadata, {
  required String Function(String) countryLabel,
  required String Function(String) currencyLabel,
}) {
  if (metadata == null) return null;
  String? value(String key) {
    final raw = metadata[key];
    if (raw is! String || raw.trim().isEmpty) return null;
    return raw.trim();
  }

  final currency = value('currency');
  final localizedCurrency = currency == null
      ? null
      : RegExp(r'^[A-Za-z]{3}$').hasMatch(currency)
      ? currencyLabel(currency)
      : currency;
  final denomination = [
    value('denomination'),
    localizedCurrency,
  ].whereType<String>().join(' ');
  final country = value('country');
  final title = [
    value('issuer'),
    country == null ? null : countryLabel(country),
    denomination.isEmpty ? null : denomination,
    value('series'),
    value('issueYear'),
  ].whereType<String>().where((part) => part.isNotEmpty).join(' · ');
  return title.isEmpty ? null : title;
}

class AiReviewScreen extends StatefulWidget {
  const AiReviewScreen({super.key}) : subscriptionsOnly = false;

  const AiReviewScreen.subscriptions({super.key}) : subscriptionsOnly = true;

  final bool subscriptionsOnly;

  @override
  State<AiReviewScreen> createState() => _AiReviewScreenState();
}

enum _AnalysisStage { identification, report }

class _AiReviewScreenState extends State<AiReviewScreen> {
  static const endpoint = GuestSession.endpoint;
  static const initialRoles = AiCaptureScreen.initialRoles;
  final client = http.Client();
  StreamSubscription<List<PurchaseDetails>>? purchases;
  final redeeming = <String>{};
  Map<String, dynamic>? account;
  String? requestId;
  bool busy = false;
  bool connecting = true;
  bool subscriptionPaymentPending = false;
  bool showPurchasePlans = false;
  String? error;
  _AnalysisStage? analysisStage;

  bool get available => endpoint.isNotEmpty && GuestSession.isSupported;

  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get canUsePlaySubscription =>
      isAndroid && account?['playSubscriptionAvailable'] == true;
  bool get canUseAppleSubscription =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.iOS &&
      account?['appleSubscriptionAvailable'] == true;
  bool get canUseSubscription =>
      canUsePlaySubscription || canUseAppleSubscription;
  bool get canCheckout =>
      canUseSubscription &&
      account?['premium'] != true &&
      account?['subscriptionActive'] != true &&
      !subscriptionPaymentPending;

  PlatformServices? _observedServices;
  Future<void>? _accountRefresh;
  int _accountRevision = 0;

  bool get hasSubscriptionAccess =>
      account?['premium'] == true || account?['subscriptionActive'] == true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context).services;
    if (_observedServices == services) return;
    _observedServices?.removeListener(_onPlatformServicesChanged);
    _observedServices = services..addListener(_onPlatformServicesChanged);
  }

  void _onPlatformServicesChanged() {
    if (!mounted || !canUseSubscription) return;
    final services = _observedServices;
    final plan = services?.activeSubscriptionPlan;
    final validUntil = services?.activeSubscriptionValidUntil;
    final accountExpiry = DateTime.tryParse(
      '${account?['subscriptionValidUntil'] ?? ''}',
    );
    if (plan != null &&
        validUntil != null &&
        (account?['subscriptionActive'] != true ||
            account?['subscriptionPlan'] != plan ||
            accountExpiry == null ||
            !accountExpiry.isAtSameMomentAs(validUntil))) {
      // Account updates also notify services. Share the in-flight request and
      // leave network failures recoverable through the next explicit action.
      unawaited(refresh().catchError((Object _) {}));
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(connectAutomatically());
    });
    if (isAndroid) {
      purchases = InAppPurchase.instance.purchaseStream.listen((items) {
        for (final item in items) {
          unawaited(redeem(item));
        }
      });
    }
  }

  @override
  void dispose() {
    purchases?.cancel();
    _observedServices?.removeListener(_onPlatformServicesChanged);
    client.close();
    super.dispose();
  }

  Future<Map<String, dynamic>> api(
    String path, {
    Map<String, dynamic>? body,
    String? key,
    String? expectedUserId,
  }) async {
    final base = Uri.parse(endpoint);
    final localDebug =
        kDebugMode &&
        {'10.0.2.2', '127.0.0.1', 'localhost'}.contains(base.host);
    if (base.host.isEmpty ||
        (base.scheme != 'https' && !(localDebug && base.scheme == 'http'))) {
      throw const FormatException('backend_url');
    }
    final uri = base.replace(
      path: base.path.replaceFirst(RegExp(r'/$'), '') + path,
    );
    final token = await _bearer(expectedUserId);
    final headers = {
      'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json',
      'Idempotency-Key': ?key,
    };
    final response =
        await (body == null
                ? client.get(uri, headers: headers)
                : client.post(uri, headers: headers, body: jsonEncode(body)))
            .timeout(switch (path) {
              '/identify' => const Duration(minutes: 7),
              '/analyze' => const Duration(seconds: 135),
              _ => const Duration(seconds: 100),
            });
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 300) throw FormatException('${data['error']}');
    return data;
  }

  Future<String> _bearer(String? expectedUserId) async {
    final session = await GuestSession.connect();
    if (expectedUserId != null && session.userId != expectedUserId) {
      throw const FormatException('device_access_required');
    }
    return session.bearer;
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (failure) {
      if (mounted &&
          failure is FormatException &&
          failure.message == 'no_credits') {
        try {
          if (!await ensureAnalysisAccess()) return;
        } catch (_) {
          // Preserve the original failure if the account cannot be refreshed.
        }
      }
      if (mounted) {
        final detail =
            failure is FormatException &&
                RegExp(r'^[a-z0-9_]+$').hasMatch(failure.message)
            ? ' (${failure.message})'
            : '';
        setState(
          () => error = AppScope.of(context).model.t('ai_copy_064') + detail,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          analysisStage = null;
          busy = false;
        });
      }
    }
  }

  Future<void> refresh() =>
      _accountRefresh ??= _refreshAccount().whenComplete(() {
        _accountRefresh = null;
      });

  Future<void> _refreshAccount() async {
    final revision = _accountRevision;
    final userId = (await GuestSession.connect()).userId;
    final result = await api('/account', expectedUserId: userId);
    if (!mounted ||
        GuestSession.userId != userId ||
        revision != _accountRevision) {
      return;
    }
    _applyAccount(result, userId);
  }

  Future<bool> ensureAnalysisAccess() async {
    await refresh();
    if (!mounted) return false;
    if (hasSubscriptionAccess || (account?['credits'] as int? ?? 0) > 0) {
      return true;
    }
    if (!canUseSubscription) throw const FormatException('no_credits');
    setState(() {
      showPurchasePlans = true;
    });
    return false;
  }

  void _applyAccount(Map<String, dynamic> result, String userId) {
    _accountRevision++;
    setState(() => account = result);
    AppScope.of(context).services.updateSubscriptionAds(result, userId: userId);
  }

  Future<void> connectAutomatically() async {
    try {
      if (available) await run(refresh);
    } finally {
      if (mounted) setState(() => connecting = false);
    }
  }

  Map<String, dynamic>? pendingAnalysis;
  Map<String, dynamic>? pendingIdentification;

  String noteLabel(Banknote value) {
    final model = AppScope.of(context).model;
    return [
      model.countryLabel(value.country),
      '${value.denomination} ${value.currency.toUpperCase()}',
      if (value.series.isNotEmpty) value.series,
    ].join(' · ');
  }

  String? outsideNoteLabel(Map? review) {
    final metadata = review?['metadata'];
    if (metadata is! Map) return null;
    final country = metadata['country']?.toString().trim();
    final denomination = [
      metadata['denomination']?.toString().trim(),
      metadata['currency']?.toString().trim().toUpperCase(),
    ].whereType<String>().where((value) => value.isNotEmpty).join(' ');
    final series = metadata['series']?.toString().trim();
    return [
      country,
      denomination,
      series,
    ].whereType<String>().where((value) => value.isNotEmpty).join(' · ');
  }

  String? genericReviewLabel(Map? metadata) {
    final model = AppScope.of(context).model;
    return genericReviewTitle(
      metadata,
      countryLabel: model.countryLabel,
      currencyLabel: model.currencyLabel,
    );
  }

  String featurePhotoLabel(Map feature) => switch (feature['photo']) {
    'front' => '\n${AppScope.of(context).model.t('ai_copy_036')}',
    'back' => '\n${AppScope.of(context).model.t('ai_copy_037')}',
    'detail' => '\n${AppScope.of(context).model.t('ai_copy_038')}',
    'backlight' => '\n${AppScope.of(context).model.t('ai_copy_039')}',
    _ => '',
  };

  Iterable<({String url, String title})> outsideSources(Map? review) sync* {
    for (final source
        in (review?['sources'] as List? ?? const []).whereType<Map>()) {
      if (source['url'] case final String url) {
        yield (url: url, title: source['title']?.toString() ?? '');
      }
    }
  }

  Iterable<Widget> sourceLinks(
    Iterable<({String url, String title})> sources,
  ) sync* {
    for (final source in sources) {
      if (Uri.tryParse(source.url) case final Uri uri
          when uri.scheme == 'https' && uri.host.isNotEmpty) {
        yield TextButton(
          onPressed: () => launchUrl(uri, mode: LaunchMode.externalApplication),
          child: Text(
            source.title.isEmpty
                ? AppScope.of(context).model.t('ai_copy_010')
                : source.title,
          ),
        );
      }
    }
  }

  void showOutsideCatalogReference(Map review) {
    final identity = outsideNoteLabel(review);
    openScreen<void>(
      context,
      Scaffold(
        appBar: AppBar(
          title: Text(AppScope.of(context).model.t('ai_copy_011')),
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (identity != null)
              Text(identity, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Text(AppScope.of(context).model.t('ai_copy_068')),
            const SizedBox(height: 12),
            Text(AppScope.of(context).model.t('ai_copy_069')),
            ...sourceLinks(outsideSources(review)),
          ],
        ),
      ),
    );
  }

  Future<void> startAnalysis() => run(() async {
    if (!await ensureAnalysisAccess()) return;
    if (!mounted) return;
    if (pendingIdentification case final retry?) {
      await _identifyCaptured(retry);
      return;
    }
    final model = AppScope.of(context).model;
    const consentKey = 'ai_photo_consent_openai';
    if (model.prefs.getBool(consentKey) != true) {
      final consent = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(AppScope.of(context).model.t('ai_copy_012')),
          content: Text(AppScope.of(context).model.t('ai_copy_095')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(AppScope.of(context).model.t('ai_copy_013')),
            ),
          ],
        ),
      );
      if (consent != true || !mounted) return;
      await model.prefs.setBool(consentKey, true);
      if (!mounted) return;
    }
    final photos = await openScreen<List<Uint8List>>(
      context,
      const AiCaptureScreen.initial(),
    );
    if (photos == null || photos.length != initialRoles.length || !mounted) {
      return;
    }
    final images = photos.map(base64Encode).toList();
    final countryHint =
        WidgetsBinding.instance.platformDispatcher.locale.countryCode;
    final recentNoteIds = recentIdentificationNotes(model);
    await _identifyCaptured({
      'image': images[0],
      'backImage': images[1],
      'backlightImage': images[2],
      'language': model.locale,
      if (countryHint != null && RegExp(r'^[A-Z]{2}$').hasMatch(countryHint))
        'countryHint': countryHint,
      if (recentNoteIds.isNotEmpty) 'recentNoteIds': recentNoteIds,
      'outsideCatalogReview': true,
      'genericReview': true,
      'serialInReport': true,
    });
  });

  Future<void> _identifyCaptured(Map<String, dynamic> payload) async {
    setState(() => analysisStage = _AnalysisStage.identification);
    final identity = await api('/identify', body: payload);
    if (!mounted) return;
    pendingIdentification = null;
    if (identity['status'] == 'not_banknote') {
      setState(() => error = AppScope.of(context).model.t('ai_copy_071'));
      return;
    }
    final outside = identity['outsideCatalog'] as Map?;
    final genericReview = identity['genericReview'] as Map?;
    final candidates = identity['candidates'] as List;
    final String noteId;
    if (genericReview?['noteId'] case final String id) {
      noteId = id;
    } else if (outside?['noteId'] case final String id) {
      noteId = id;
    } else if (identity['status'] == 'outside_catalog' && outside != null) {
      showOutsideCatalogReference(outside);
      return;
    } else if (identity['status'] == 'matched' && candidates.length == 1) {
      noteId = candidates.single['noteId'] as String;
    } else {
      if (identity['outsideSearchUnavailable'] == true) {
        setState(() {
          pendingIdentification = payload;
          error = AppScope.of(context).model.t('ai_copy_072');
        });
        return;
      }
      setState(
        () => error = identity['outsideSearched'] == true
            ? AppScope.of(context).model.t('ai_copy_073')
            : AppScope.of(context).model.t('ai_copy_074'),
      );
      return;
    }

    final random = Random.secure();
    requestId = List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    pendingAnalysis = {
      'noteId': noteId,
      'language': payload['language'],
      'reportStage': 'initial',
      'serialInReport': true,
      'imageRoles': initialRoles,
      'images': [
        payload['image'],
        payload['backImage'],
        payload['backlightImage'],
      ],
    };
    await submitAnalysis();
  }

  Future<void> submitAnalysis() async {
    final payload = pendingAnalysis;
    if (payload == null) return;
    final services = AppScope.of(context).services;
    setState(() => analysisStage = _AnalysisStage.report);
    final result = await api('/analyze', key: requestId, body: payload);
    if (!mounted) return;
    setState(() {
      pendingAnalysis = null;
      requestId = null;
    });
    saveReport(result);
    showReport(result, initialPayload: payload);
    if (payload['reportStage'] == 'initial' && result['id'] is String) {
      unawaited(() async {
        await services.recordAiReportCompleted(result['id'] as String);
        if (mounted) await maybeRequestRating(context);
      }());
    }
  }

  void saveReport(Map<String, dynamic> result, {bool updateCredits = true}) {
    setState(() {
      account = {
        ...?account,
        if (updateCredits) 'credits': result['credits'],
        'history': [
          result,
          for (final entry in account?['history'] as List? ?? const [])
            if (entry['id'] != result['id']) entry,
        ],
      };
    });
  }

  void openHistory() {
    final model = AppScope.of(context).model;
    final history = account?['history'] as List? ?? const [];
    openScreen(
      context,
      Scaffold(
        appBar: AppBar(
          title: Text(AppScope.of(context).model.t('ai_copy_014')),
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (history.isEmpty)
              Text(AppScope.of(context).model.t('ai_copy_015')),
            for (final entry in history)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(switch (model.catalog.byId('${entry['noteId']}')) {
                  final Banknote banknote => noteLabel(banknote),
                  _ =>
                    genericReviewLabel(
                          (entry['report']?['genericReview']
                                  as Map?)?['metadata']
                              as Map?,
                        ) ??
                        outsideNoteLabel(
                          entry['report']?['outsideCatalog'] as Map?,
                        ) ??
                        '${entry['noteId']}',
                }),
                subtitle: Text('${entry['createdAt']}'),
                onTap: () =>
                    showReport(Map<String, dynamic>.from(entry as Map)),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> buySubscription(ProductDetails product) => run(() async {
    await refresh();
    if (!mounted || !canCheckout) return;
    final userId = GuestSession.userId;
    final PurchaseParam purchase;
    if (canUsePlaySubscription && product is GooglePlayProductDetails) {
      final accountId = account?['playAccountId'];
      if (accountId is! String) {
        throw const FormatException('store_unavailable');
      }
      purchase = GooglePlayPurchaseParam(
        productDetails: product,
        offerToken: product.offerToken,
        applicationUserName: accountId,
      );
    } else if (canUseAppleSubscription &&
        appleAiSubscriptionProducts.contains(product.id)) {
      final token = account?['appleAppAccountToken'];
      if (token is! String ||
          !RegExp(
            r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
          ).hasMatch(token)) {
        throw const FormatException('app_account_token_missing');
      }
      purchase = PurchaseParam(
        productDetails: product,
        applicationUserName: token,
      );
    } else {
      throw const FormatException('store_unavailable');
    }
    final services = AppScope.of(context).services;
    await services.prepareAiSubscriptionCheckout();
    try {
      if (!mounted ||
          !canCheckout ||
          GuestSession.userId != userId ||
          !(ModalRoute.isCurrentOf(context) ?? true)) {
        await services.cancelAiSubscriptionCheckout();
        return;
      }
      if (!await InAppPurchase.instance.buyNonConsumable(
        purchaseParam: purchase,
      )) {
        throw const FormatException('purchase_not_started');
      }
    } catch (_) {
      await services.cancelAiSubscriptionCheckout();
      rethrow;
    }
    unawaited(services.trackAiSubscriptionCheckoutStarted());
  });

  Future<void> managePlaySubscription() => run(() async {
    final uri = Uri.https('play.google.com', '/store/account/subscriptions', {
      'sku': playAiSubscriptionProduct,
      'package': PlatformServices.packageId,
    });
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw const FormatException('store_unavailable');
    }
  });

  Future<void> manageAppleSubscription() => run(() async {
    final uri = Uri.https('apps.apple.com', '/account/subscriptions');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw const FormatException('store_unavailable');
    }
  });

  Future<void> redeem(
    PurchaseDetails purchase, {
    bool restoring = false,
  }) async {
    final accountId = account?['playAccountId'];
    if (accountId is! String ||
        !canUsePlaySubscription ||
        purchase.productID != playAiSubscriptionProduct) {
      return;
    }
    if (!restoring && purchase is GooglePlayPurchaseDetails) {
      final owner = purchase.billingClientPurchase.obfuscatedAccountId;
      if (owner != null && owner != accountId) return;
    }
    if (purchase.status == PurchaseStatus.pending) {
      if (mounted) setState(() => subscriptionPaymentPending = true);
      return;
    }
    if (purchase.status == PurchaseStatus.error) {
      if (mounted) {
        setState(() => error = AppScope.of(context).model.t('ai_copy_076'));
      }
      return;
    }
    if (purchase.status != PurchaseStatus.purchased &&
        purchase.status != PurchaseStatus.restored) {
      return;
    }
    final token = purchase.verificationData.serverVerificationData;
    if (token.isEmpty || !redeeming.add(token)) return;
    try {
      final userId = GuestSession.userId;
      if (userId == null || account?['playAccountId'] != accountId) return;
      final result = await api(
        '/subscriptions/play/redeem',
        body: {'purchaseToken': token},
        expectedUserId: userId,
      );
      if (!mounted || GuestSession.userId != userId) return;
      if (!restoring &&
          purchase.status == PurchaseStatus.purchased &&
          result['subscriptionActive'] == true &&
          result['subscriptionValidUntil'] is String &&
          DateTime.tryParse(result['subscriptionValidUntil'] as String)
                  ?.isAfter(DateTime.now()) ==
              true) {
        unawaited(AppScope.of(context).services.trackAiSubscriptionVerified());
      }
      _applyAccount(result, userId);
      setState(() {
        subscriptionPaymentPending = false;
        error = null;
      });
      // The backend acknowledges verified subscriptions.
    } catch (failure) {
      if (!mounted || account?['playAccountId'] != accountId) return;
      if (failure is FormatException && failure.message == 'purchase_pending') {
        setState(() => subscriptionPaymentPending = true);
      } else {
        setState(() {
          subscriptionPaymentPending = false;
          error = AppScope.of(context).model.t('ai_copy_077');
        });
      }
    } finally {
      redeeming.remove(token);
    }
  }

  Future<List<GooglePlayPurchaseDetails>> _playPurchases() async {
    final android = InAppPurchase.instance
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final result = await android.queryPastPurchases(
      applicationUserName: account!['playAccountId'] as String,
    );
    if (result.error != null) throw const FormatException('store_unavailable');
    return result.pastPurchases;
  }

  Future<bool> _restorePlaySubscription() async {
    final accountId = account?['playAccountId'];
    if (!canUsePlaySubscription || accountId is! String) return false;
    final purchases = await _playPurchases();
    final matches = purchases.where(
      (purchase) => purchase.productID == playAiSubscriptionProduct,
    );
    if (!mounted || account?['playAccountId'] != accountId) return false;
    for (final purchase in matches) {
      await redeem(purchase, restoring: true);
    }
    if (mounted && matches.isEmpty) {
      setState(() => subscriptionPaymentPending = false);
    }
    return matches.isNotEmpty;
  }

  Future<void> recoverPlaySubscription() => run(() async {
    if (await _restorePlaySubscription() || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppScope.of(context).model.t('ai_copy_079'))),
    );
  });

  Future<void> recoverAppleSubscription() => run(() async {
    final result = await AppScope.of(context).services.restorePurchases();
    if (!mounted) return;
    if (result == PurchaseRestoreResult.unavailable) {
      throw const FormatException('store_unavailable');
    }
    await refresh();
    if (result != PurchaseRestoreResult.restored && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppScope.of(context).model.t('ai_copy_109'))),
      );
    }
  });

  Widget subscriptionRestoreButton(AppModel model) => TextButton(
    onPressed: busy
        ? null
        : canUseAppleSubscription
        ? recoverAppleSubscription
        : recoverPlaySubscription,
    child: Text(model.t('ai_copy_050')),
  );

  List<String> recentIdentificationNotes(AppModel model) {
    final reviews = <({String noteId, int milliseconds})>[
      for (final entry in model.history)
        if (entry['note_id'] case final String noteId)
          if (entry['completed_at'] case final int seconds)
            (noteId: noteId, milliseconds: seconds * 1000),
      for (final entry
          in (account?['history'] as List? ?? const []).whereType<Map>())
        if (entry['noteId'] case final String noteId)
          if (DateTime.tryParse('${entry['createdAt']}')
              case final DateTime date)
            (noteId: noteId, milliseconds: date.millisecondsSinceEpoch),
    ]..sort((a, b) => b.milliseconds.compareTo(a.milliseconds));
    return {
      for (final review in reviews) review.noteId,
      ...model.recents,
    }.where((id) => model.catalog.byId(id) != null).take(5).toList();
  }

  void showReport(
    Map<String, dynamic> entry, {
    Map<String, dynamic>? initialPayload,
  }) {
    var current = entry;
    String? detailImage;
    var refining = false;
    String? refinementError;

    openScreen(
      context,
      StatefulBuilder(
        builder: (reportContext, update) {
          Future<void> refine() async {
            if (refining || initialPayload == null) return;
            update(() {
              refining = true;
              refinementError = null;
            });
            try {
              if (detailImage == null) {
                final capture = await openScreen<List<Uint8List>>(
                  reportContext,
                  AiCaptureScreen(
                    roles: const ['detail'],
                    roleInstructions: {
                      'detail': AppScope.of(context).model.t('ai_copy_080'),
                    },
                  ),
                );
                if (capture == null ||
                    capture.length != 1 ||
                    !reportContext.mounted ||
                    !mounted) {
                  return;
                }
                detailImage = base64Encode(capture.single);
              }
              final result = await api(
                '/analyze',
                key: current['id'] as String,
                body: {
                  ...initialPayload,
                  'reportStage': 'refinement',
                  'imageRoles': [...initialRoles, 'detail'],
                  'images': [...initialPayload['images'] as List, detailImage],
                },
              );
              current = result;
              detailImage = null;
              if (mounted) saveReport(result, updateCredits: false);
            } catch (failure) {
              if (!mounted || !reportContext.mounted) return;
              final invalidPhoto =
                  failure is FormatException &&
                  {
                    'invalid_jpeg',
                    'duplicate_photos',
                  }.contains(failure.message);
              if (invalidPhoto) detailImage = null;
              refinementError = invalidPhoto
                  ? AppScope.of(context).model.t('ai_copy_081')
                  : AppScope.of(context).model.t('ai_copy_082');
            } finally {
              if (reportContext.mounted) update(() => refining = false);
            }
          }

          return reportScreen(
            current,
            onRefine: initialPayload == null ? null : refine,
            refining: refining,
            refinementError: refinementError,
            hasDetailPhoto: detailImage != null,
          );
        },
      ),
    );
  }

  Widget reportScreen(
    Map<String, dynamic> entry, {
    required Future<void> Function()? onRefine,
    required bool refining,
    required String? refinementError,
    required bool hasDetailPhoto,
  }) {
    final report = entry['report'] as Map;
    final outside = report['outsideCatalog'] as Map?;
    final genericReview = report['genericReview'] as Map?;
    final genericMetadata = genericReview?['metadata'] as Map?;
    final genericObservation = genericReview?['observation'];
    final note = AppScope.of(context).model.catalog.byId('${entry['noteId']}');
    final noteTitle = note == null
        ? genericReviewLabel(genericMetadata) ?? outsideNoteLabel(outside)
        : noteLabel(note);
    final sources = [
      if (note != null)
        (url: note.sourceUrl, title: note.source)
      else if (genericReview != null)
        ...outsideSources(genericReview)
      else
        ...outsideSources(outside),
    ];
    final genericMode = genericReview != null;
    final features = genericMode
        ? (genericReview['features'] as List? ?? const [])
              .whereType<Map>()
              .toList()
        : (report['features'] as List? ?? const []).whereType<Map>().toList();
    final observed = genericMode
        ? features
        : features
              .where(
                (feature) => {
                  'consistent',
                  'partial',
                  'inconsistent',
                }.contains(feature['status']),
              )
              .toList();
    final pending = genericMode
        ? const <Map>[]
        : features.where((feature) => !observed.contains(feature));
    final visualConfidence =
        !genericMode && report['confidenceScope'] == 'visual_observations';
    final level = genericMode ? 0 : visualAssessmentLevel(observed);
    final statuses = {for (final feature in observed) feature['status']};
    final assessment = switch (level) {
      2 when statuses.contains('inconsistent') => AppScope.of(
        context,
      ).model.t('ai_copy_024'),
      2 => AppScope.of(context).model.t('ai_copy_025'),
      3 => AppScope.of(context).model.t('ai_copy_026'),
      _ => AppScope.of(context).model.t('ai_copy_027'),
    };
    final title = AppScope.of(context).model.t('ai_copy_028');
    final meter = AppScope.of(context).model.t('ai_copy_031');
    final disclaimer = AppScope.of(context).model.t('ai_copy_084');
    final condition = genericReview == null
        ? report['condition']
        : genericReview['condition'];
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      bottomNavigationBar: hasSubscriptionAccess
          ? null
          : AppBanner.ai(services: AppScope.of(context).services),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (noteTitle != null)
            Text(
              noteTitle,
              softWrap: true,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          Text(disclaimer),
          if (!genericMode && report.containsKey('serialNumber')) ...[
            const SizedBox(height: 10),
            Text(
              '${AppScope.of(context).model.t('ai_copy_029')}: '
              '${report['serialNumber'] ?? AppScope.of(context).model.t('ai_copy_030')}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
          if (genericMode) ...[
            if (genericObservation is String &&
                genericObservation.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                genericObservation,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ],
          ],
          const SizedBox(height: 24),
          _ObservationPanel(title: meter, label: assessment, level: level),
          const SizedBox(height: 12),
          _ConditionPanel(condition: condition),
          if (!genericMode && hasWearLimitedChecks(features)) ...[
            const SizedBox(height: 8),
            Text(AppScope.of(context).model.t('condition_limits_checks')),
          ],
          const SizedBox(height: 24),
          Text(
            AppScope.of(context).model.t('security_features'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (!genericMode && observed.isEmpty)
            Text(AppScope.of(context).model.t('ai_copy_085'))
          else ...[
            if (visualConfidence) Text('${report['summary']}'),
          ],
          const SizedBox(height: 16),
          for (final feature in observed)
            Card(
              child: ListTile(
                title: Text(
                  '${feature['name'] ?? AppScope.of(context).model.t('ai_copy_031')}',
                ),
                leading: genericMode
                    ? const Icon(Icons.visibility_outlined)
                    : Icon(
                        Icons.visibility_outlined,
                        color: switch (feature['status']) {
                          'consistent' => _reportGreen,
                          'partial' => _reportYellow,
                          _ => _reportRed,
                        },
                      ),
                subtitle: Text(
                  genericMode
                      ? '${feature['observation'] ?? ''}${featurePhotoLabel(feature)}'
                      : '${switch (feature['status']) {
                          'consistent' => AppScope.of(context).model.t('ai_copy_032'),
                          'partial' => AppScope.of(context).model.t('ai_copy_033'),
                          'inconsistent' => AppScope.of(context).model.t('ai_copy_034'),
                          _ => AppScope.of(context).model.t('ai_copy_035'),
                        }}\n${feature['observation']}${featurePhotoLabel(feature)}',
                ),
              ),
            ),
          if (!genericMode && pending.isNotEmpty) ...[
            const SizedBox(height: 16),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(AppScope.of(context).model.t('ai_copy_086')),
                subtitle: Text(AppScope.of(context).model.t('ai_copy_087')),
                children: [
                  for (final feature in pending)
                    ListTile(
                      title: Text('${feature['name']}'),
                      subtitle: Text(
                        feature['observation'] is String &&
                                (feature['observation'] as String)
                                    .trim()
                                    .isNotEmpty
                            ? feature['observation'] as String
                            : AppScope.of(context).model.t('ai_copy_035'),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (!genericMode && onRefine != null) ...[
            if (refining) const LinearProgressIndicator(),
            if (refinementError != null) Text(refinementError),
            if (report['detailAvailable'] == true &&
                report['detailFeature'] == 'microprint')
              OutlinedButton(
                onPressed: refining ? null : onRefine,
                child: Text(
                  hasDetailPhoto
                      ? AppScope.of(context).model.t('ai_copy_040')
                      : AppScope.of(context).model.t('ai_copy_088'),
                ),
              ),
          ],
          ...sourceLinks(sources),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context).model;
    final credits = account?['credits'] as int? ?? 0;
    final premium = hasSubscriptionAccess;
    final subscriptionsOnly = widget.subscriptionsOnly;
    final showPlans =
        canUseSubscription &&
        !premium &&
        account?['subscriptionActive'] != true &&
        (subscriptionsOnly || showPurchasePlans);
    final planScreen = subscriptionsOnly || showPlans;
    return Scaffold(
      appBar: AppBar(
        title: Text(model.t(planScreen ? 'ai_copy_016' : 'ai_copy_042')),
        automaticallyImplyLeading: !planScreen,
        actions: [
          if (planScreen)
            CloseButton(
              onPressed: subscriptionsOnly
                  ? () => Navigator.maybePop(context)
                  : () => setState(() {
                      showPurchasePlans = false;
                    }),
            ),
        ],
      ),
      bottomNavigationBar: !planScreen && !premium
          ? AppBanner.ai(services: AppScope.of(context).services)
          : null,
      body: showPlans
          ? SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _SubscriptionPlanList(
                        useAppStore: canUseAppleSubscription,
                        onPurchase: busy || !canCheckout
                            ? null
                            : buySubscription,
                      ),
                    ),
                    if (busy) const LinearProgressIndicator(),
                    if (subscriptionPaymentPending)
                      Text(model.t('ai_copy_048')),
                    if (error case final message?) Text(message),
                    subscriptionRestoreButton(model),
                    if (canUseAppleSubscription)
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          TextButton(
                            onPressed: () => launchUrl(
                              Uri.parse('https://app-simple.com.ar/privacy/'),
                              mode: LaunchMode.externalApplication,
                            ),
                            child: Text(
                              model.locale == 'es'
                                  ? 'Política de privacidad'
                                  : 'Privacy Policy',
                            ),
                          ),
                          TextButton(
                            onPressed: () => launchUrl(
                              Uri.parse(
                                'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/',
                              ),
                              mode: LaunchMode.externalApplication,
                            ),
                            child: Text(
                              model.locale == 'es'
                                  ? 'Términos de uso'
                                  : 'Terms of Use',
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (!available)
                  Text(
                    model.t(subscriptionsOnly ? 'ai_copy_097' : 'ai_copy_089'),
                  )
                else if (connecting)
                  const LinearProgressIndicator()
                else if (account == null)
                  FilledButton(
                    onPressed: busy ? null : () => run(refresh),
                    child: Text(AppScope.of(context).model.t('ai_copy_043')),
                  )
                else ...[
                  if (premium)
                    const Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Chip(
                        avatar: Icon(Icons.workspace_premium_outlined),
                        label: Text('Premium'),
                      ),
                    )
                  else if (!subscriptionsOnly)
                    Text(
                      AppScope.of(context).model
                          .t('ai_copy_091')
                          .replaceAll('{credits}', '$credits'),
                    ),
                  const SizedBox(height: 12),
                  if (!subscriptionsOnly) ...[
                    FilledButton.icon(
                      onPressed: busy
                          ? null
                          : () {
                              if (pendingAnalysis != null) {
                                unawaited(run(submitAnalysis));
                              } else {
                                unawaited(startAnalysis());
                              }
                            },
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: Text(
                        pendingAnalysis != null
                            ? AppScope.of(context).model.t('ai_copy_044')
                            : pendingIdentification != null
                            ? AppScope.of(context).model.t('ai_copy_045')
                            : AppScope.of(context).model.t('ai_copy_046'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (analysisStage case final stage?)
                      _AnalysisProgress(
                        message: switch (stage) {
                          _AnalysisStage.identification => AppScope.of(
                            context,
                          ).model.t('ai_copy_092'),
                          _AnalysisStage.report => AppScope.of(
                            context,
                          ).model.t('ai_copy_093'),
                        },
                        detail: stage == _AnalysisStage.identification
                            ? AppScope.of(context).model.t('ai_copy_094')
                            : null,
                      )
                    else
                      Text(AppScope.of(context).model.t('ai_copy_095')),
                    const SizedBox(height: 12),
                  ],
                  if (canUseSubscription) ...[
                    if (account?['subscriptionActive'] == true)
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : canUseAppleSubscription
                            ? manageAppleSubscription
                            : managePlaySubscription,
                        child: Text(
                          AppScope.of(context).model.t('ai_copy_047'),
                        ),
                      )
                    else if (!premium && !subscriptionPaymentPending)
                      FilledButton.tonalIcon(
                        onPressed: busy
                            ? null
                            : () => setState(() => showPurchasePlans = true),
                        icon: const Icon(FeatureIcons.aiAnalysis),
                        label: Text(model.t('ai_copy_049')),
                      ),
                    if (subscriptionPaymentPending)
                      Text(model.t('ai_copy_048')),
                    subscriptionRestoreButton(model),
                  ],
                  if (!subscriptionsOnly)
                    OutlinedButton.icon(
                      onPressed: busy ? null : openHistory,
                      icon: const Icon(Icons.history),
                      label: Text(model.t('ai_copy_014')),
                    ),
                ],
                if (account != null && !premium && !canUseSubscription)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(AppScope.of(context).model.t('ai_copy_097')),
                  ),
                if (busy && analysisStage == null)
                  const LinearProgressIndicator(),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(error!),
                  ),
              ],
            ),
    );
  }
}

class _AnalysisProgress extends StatelessWidget {
  const _AnalysisProgress({required this.message, this.detail});

  final String message;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          spacing: 16,
          children: [
            ExcludeSemantics(
              child: SizedBox.square(
                dimension: 80,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: CircleAvatar(
                        radius: 30,
                        backgroundColor: colors.primary.withValues(alpha: .12),
                        foregroundColor: colors.primary,
                        child: const Icon(FeatureIcons.aiAnalysis, size: 28),
                      ),
                    ),
                    CircularProgressIndicator(
                      color: colors.primary,
                      backgroundColor: colors.primary.withValues(alpha: .18),
                      strokeWidth: 4,
                      strokeCap: StrokeCap.round,
                    ),
                  ],
                ),
              ),
            ),
            Semantics(
              liveRegion: true,
              child: Column(
                spacing: 4,
                children: [
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                  if (detail case final detail?)
                    Text(detail, textAlign: TextAlign.center),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _StorePlans = ({
  Map<PlayAiSubscriptionPlan, ProductDetails> products,
  int? yearlySavings,
});

String _formatSavings(String template, int savings) {
  final prefixPercent = RegExp(r'%(\s*\$[\p{L}_]*)', unicode: true);
  final prefixMatch = prefixPercent.firstMatch(template);
  if (prefixMatch != null) {
    return template.replaceRange(
      prefixMatch.start,
      prefixMatch.end,
      '$savings%',
    );
  }
  final translatedPercent = RegExp(
    r'%([^$]{0,30})(\$[\p{L}_]*)',
    unicode: true,
  );
  final translatedMatch = translatedPercent.firstMatch(template);
  if (translatedMatch != null) {
    return template.replaceRange(
      translatedMatch.start,
      translatedMatch.end,
      '$savings%${translatedMatch.group(1)}',
    );
  }
  final placeholder = RegExp(r'\$[\p{L}_]*', unicode: true);
  if (placeholder.hasMatch(template)) {
    return template.replaceAll(placeholder, '$savings');
  }
  final percentIndex = template.indexOf('%');
  if (percentIndex == 0) return '$savings%${template.substring(1)}';
  if (percentIndex > 0) {
    return template.replaceRange(percentIndex, percentIndex + 1, '$savings%');
  }
  return '$savings%';
}

class _SubscriptionPlanList extends StatefulWidget {
  const _SubscriptionPlanList({
    required this.useAppStore,
    required this.onPurchase,
  });

  final bool useAppStore;
  final ValueChanged<ProductDetails>? onPurchase;

  @override
  State<_SubscriptionPlanList> createState() => _SubscriptionPlanListState();
}

class _SubscriptionPlanListState extends State<_SubscriptionPlanList> {
  final _pageController = PageController();
  late Future<_StorePlans?> _plans = _loadPlans();
  int _page = 0;
  bool _tracked = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _showPage(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(page);
    } else {
      unawaited(
        _pageController.animateToPage(
          page,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  Future<_StorePlans?> _loadPlans() async {
    final store = InAppPurchase.instance;
    try {
      if (!await store.isAvailable()) return null;
      if (widget.useAppStore) {
        final response = await store.queryProductDetails(
          appleAiSubscriptionProducts,
        );
        final products = appleAiProducts(response.productDetails);
        if (products.isEmpty && response.error != null) return null;
        return (
          products: {
            PlayAiSubscriptionPlan.month: ?products[appleAiMonthlyProduct],
            PlayAiSubscriptionPlan.year: ?products[appleAiYearlyProduct],
          },
          yearlySavings: aiSubscriptionYearlySavings({
            PlayAiSubscriptionPlan.month: ?products[appleAiMonthlyProduct],
            PlayAiSubscriptionPlan.year: ?products[appleAiYearlyProduct],
          }),
        );
      }
      final response = await store.queryProductDetails({
        playAiSubscriptionProduct,
      });
      final products = playAiSubscriptionPlans(response.productDetails);
      if (products.isEmpty && response.error != null) return null;
      return (
        products: products,
        yearlySavings: aiSubscriptionYearlySavings(products),
      );
    } catch (_) {
      return null;
    }
  }

  void _trackVisiblePlans() {
    if (_tracked || !(ModalRoute.isCurrentOf(context) ?? true)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _tracked || !(ModalRoute.isCurrentOf(context) ?? true)) {
        return;
      }
      _tracked = true;
      unawaited(AppScope.of(context).services.trackAiPurchaseScreenView());
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context).model;
    final copy = subscriptionCopy[model.locale] ?? subscriptionCopy['en']!;
    final labels = MaterialLocalizations.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final colors = Theme.of(context).colorScheme;
    return FutureBuilder<_StorePlans?>(
      future: _plans,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        final plans = snapshot.data;
        if (plans == null || plans.products.isEmpty) {
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(model.t(plans == null ? 'ai_copy_111' : 'ai_copy_097')),
                TextButton(
                  onPressed: () => setState(() => _plans = _loadPlans()),
                  child: Text(model.t('ai_copy_006')),
                ),
              ],
            ),
          );
        }
        _trackVisiblePlans();
        final savings = plans.yearlySavings;
        final savingsTemplate = model.t('ai_copy_023');
        final badge = savings == null
            ? null
            : _formatSavings(savingsTemplate, savings);
        final monthlyProduct = plans.products[PlayAiSubscriptionPlan.month];
        final savingsBasis = savings == null || monthlyProduct == null
            ? null
            : '12 × ${monthlyProduct.price} ${model.t('ai_copy_021')}';
        final onPurchase = widget.onPurchase;
        final pages = [
          for (final plan in [
            PlayAiSubscriptionPlan.year,
            PlayAiSubscriptionPlan.month,
          ])
            if (plans.products[plan] case final product?)
              (plan: plan, product: product),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: pages.length,
                onPageChanged: (page) => setState(() => _page = page),
                itemBuilder: (context, index) {
                  final (plan: plan, product: product) = pages[index];
                  final yearly = plan == PlayAiSubscriptionPlan.year;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: _SubscriptionPlanCard(
                      title: model.t(yearly ? 'ai_copy_020' : 'ai_copy_019'),
                      price: product.price,
                      period: model.t(yearly ? 'ai_copy_022' : 'ai_copy_021'),
                      badge: yearly ? badge : null,
                      savingsBasis: yearly ? savingsBasis : null,
                      yearly: yearly,
                      aiChecks: model.locale == 'en'
                          ? 'AI-powered banknote security check'
                          : model.t('ai_copy_017'),
                      noAds: model.t('ai_copy_018'),
                      appFeaturesHeading: model.t('menu_explore'),
                      appFeatures: [
                        (
                          Icons.checklist_rounded,
                          model.t('guided_review_subtitle'),
                        ),
                        (Icons.menu_book_rounded, model.t('menu_currency')),
                        (Icons.light_mode_rounded, model.t('uv_title')),
                        (Icons.water_drop_outlined, model.t('watermark_title')),
                      ],
                      terms: copy.terms,
                      subscribe: copy.subscribe,
                      onPressed: onPurchase == null
                          ? null
                          : () => onPurchase(product),
                    ),
                  );
                },
              ),
            ),
            if (pages.length > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: labels.previousPageTooltip,
                    icon: Icon(rtl ? Icons.chevron_right : Icons.chevron_left),
                    onPressed: _page == 0 ? null : () => _showPage(_page - 1),
                  ),
                  ExcludeSemantics(
                    child: Row(
                      spacing: 6,
                      children: [
                        for (var i = 0; i < pages.length; i++)
                          Container(
                            width: _page == i ? 18 : 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: _page == i
                                  ? colors.primary
                                  : colors.outline,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: labels.nextPageTooltip,
                    icon: Icon(rtl ? Icons.chevron_left : Icons.chevron_right),
                    onPressed: _page == pages.length - 1
                        ? null
                        : () => _showPage(_page + 1),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _SubscriptionPlanCard extends StatelessWidget {
  const _SubscriptionPlanCard({
    required this.title,
    required this.price,
    required this.period,
    required this.yearly,
    required this.aiChecks,
    required this.noAds,
    required this.appFeaturesHeading,
    required this.appFeatures,
    this.savingsBasis,
    required this.terms,
    required this.subscribe,
    required this.onPressed,
    this.badge,
  });

  final String title;
  final String price;
  final String period;
  final bool yearly;
  final String aiChecks;
  final String noAds;
  final String appFeaturesHeading;
  final List<(IconData, String)> appFeatures;
  final String? savingsBasis;
  final String terms;
  final String subscribe;
  final String? badge;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = yearly ? const Color(0xffe5ceff) : const Color(0xff92f6d6);
    final foreground = yearly
        ? const Color(0xfffaf3ff)
        : const Color(0xffecfff8);
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: accent.withValues(alpha: .55)),
      ),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional.topEnd,
            end: AlignmentDirectional.bottomStart,
            colors: yearly
                ? const [Color(0xff58377d), Color(0xff201434)]
                : const [Color(0xff175e50), Color(0xff0c2529)],
          ),
        ),
        child: CustomPaint(
          painter: _SubscriptionTexture(accent),
          child: SingleChildScrollView(
            key: PageStorageKey(yearly),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      yearly
                          ? Icons.auto_awesome_rounded
                          : Icons.calendar_today_rounded,
                      color: accent,
                    ),
                    Text(
                      title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      price,
                      style: theme.textTheme.headlineLarge?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      period,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (badge case final savings?)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          savings,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: const Color(0xff201434),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                if (savingsBasis case final basis?)
                  Text(
                    basis,
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: foreground.withValues(alpha: .82),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .23),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: accent.withValues(alpha: .25)),
                  ),
                  child: Column(
                    spacing: 10,
                    children: [
                      for (final (icon, label) in [
                        (Icons.document_scanner_outlined, aiChecks),
                        (Icons.block_rounded, noAds),
                      ])
                        Row(
                          spacing: 10,
                          children: [
                            Icon(icon, color: accent, size: 20),
                            Expanded(
                              child: Text(
                                label,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: foreground,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                Text(
                  appFeaturesHeading,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: foreground.withValues(alpha: .9),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (icon, label) in appFeatures)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .20),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: foreground.withValues(alpha: .14),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, color: accent, size: 18),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                label,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: foreground,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onPressed,
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: const Color(0xff141926),
                      disabledBackgroundColor: foreground.withValues(
                        alpha: .14,
                      ),
                      disabledForegroundColor: foreground.withValues(
                        alpha: .75,
                      ),
                    ),
                    child: Text(subscribe),
                  ),
                ),
                Text(
                  terms,
                  style: theme.textTheme.bodySmall?.copyWith(color: foreground),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SubscriptionTexture extends CustomPainter {
  const _SubscriptionTexture(this.accent);

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = accent.withValues(alpha: .13)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var y = -48.0; y < size.height + 48; y += 9) {
      final line = Path()
        ..moveTo(0, y + 38)
        ..cubicTo(
          size.width * .45,
          y + 38,
          size.width * .55,
          y - 65,
          size.width,
          y - 26,
        );
      canvas.drawPath(line, ink);
    }
  }

  @override
  bool shouldRepaint(_SubscriptionTexture oldDelegate) =>
      oldDelegate.accent != accent;
}

const _reportGreen = Color(0xffa8eb92);
const _reportYellow = Color(0xffffda71);
const _reportRed = Color(0xffffa19a);

bool hasWearLimitedChecks(Iterable<Map> features) =>
    features.any((feature) => feature['wearLimitsCheck'] == true);

class _ConditionPanel extends StatelessWidget {
  const _ConditionPanel({required this.condition});

  final dynamic condition;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context).model;
    final levels = ['very_poor', 'poor', 'fair', 'good', 'excellent'];
    final raw = condition is Map ? condition as Map : null;
    final key = raw?['level'];
    final index = levels.indexOf(key);
    final label = index >= 0
        ? key
        : key == 'undetermined'
        ? 'undetermined'
        : 'not_evaluated';
    final observation = raw?['observation'];
    final theme = Theme.of(context);
    const colors = [
      _reportRed,
      Color(0xffffbd86),
      _reportYellow,
      Color(0xffc9e981),
      _reportGreen,
    ];
    final color = index >= 0
        ? colors[index]
        : theme.colorScheme.onSurfaceVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        color: theme.colorScheme.surfaceContainerLow,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(model.t('condition_title'), style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Text(
              model.t('condition_$label'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: Row(
                spacing: 4,
                children: [
                  for (var i = 0; i < levels.length; i++)
                    Expanded(
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: index >= 0 && i <= index
                              ? color
                              : color.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (observation is String && observation.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(observation, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 4),
            Text(
              model.t('condition_caption'),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ObservationPanel extends StatelessWidget {
  const _ObservationPanel({
    required this.title,
    required this.label,
    required this.level,
  });

  final String title;
  final String label;
  final int level;

  @override
  Widget build(BuildContext context) {
    const colors = [_reportRed, _reportYellow, _reportGreen];
    final theme = Theme.of(context);
    final accent = level == 0
        ? theme.colorScheme.onSurfaceVariant
        : colors[level - 1];
    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: accent.withValues(alpha: .55)),
          color: Color.alphaBlend(
            accent.withValues(alpha: .12),
            theme.colorScheme.surface,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                label,
                style: theme.textTheme.displaySmall?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 18),
              ExcludeSemantics(
                child: Row(
                  spacing: 6,
                  children: [
                    for (var step = 1; step <= colors.length; step++)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          height: 10,
                          decoration: BoxDecoration(
                            color: step <= level
                                ? accent
                                : accent.withValues(alpha: .16),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
