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
import '../services/ai_account.dart';
import '../services/guest_session.dart';
import '../services/platform_services.dart';
import '../services/play_ai_subscription.dart';
import 'account_sign_in_buttons.dart';
import 'ai_capture.dart';
import 'app.dart';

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
  const AiReviewScreen({
    super.key,
    this.onboardingDone,
    this.autoStartAfterSignIn = true,
  });

  final VoidCallback? onboardingDone;
  final bool autoStartAfterSignIn;

  @override
  State<AiReviewScreen> createState() => _AiReviewScreenState();
}

enum _AnalysisStage { identification, report }

class _AiReviewScreenState extends State<AiReviewScreen> {
  static const endpoint = AiAccount.endpoint;
  static const initialRoles = AiCaptureScreen.initialRoles;
  final client = http.Client();
  StreamSubscription<List<PurchaseDetails>>? purchases;
  final redeeming = <String>{};
  Map<String, dynamic>? account;
  String? requestId;
  bool busy = false;
  bool connecting = true;
  bool sessionReady = false;
  bool subscriptionPaymentPending = false;
  String? error;
  _AnalysisStage? analysisStage;

  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get canUsePlaySubscription =>
      isAndroid && account?['playSubscriptionAvailable'] == true;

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
    client.close();
    super.dispose();
  }

  Future<Map<String, dynamic>> api(
    String path, {
    Map<String, dynamic>? body,
    String? key,
    String? expectedUserId,
    bool delete = false,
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
        await (delete
                ? client.delete(uri, headers: headers)
                : body == null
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
    if (GuestSession.enabled) {
      final session = await GuestSession.connect();
      if (expectedUserId != null && session.userId != expectedUserId) {
        throw const FormatException('device_access_required');
      }
      return session.bearer;
    }
    final user = (await AiAccount.auth).currentUser;
    if (expectedUserId != null && user?.uid != expectedUserId) {
      throw const FormatException('sign_in_required');
    }
    final token = await user?.getIdToken();
    if (token == null) throw const FormatException('sign_in_required');
    return token;
  }

  Future<String?> _userId() async => GuestSession.enabled
      ? GuestSession.userId
      : (await AiAccount.auth).currentUser?.uid;

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (failure) {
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

  Future<void> refresh() async {
    final userId = GuestSession.enabled
        ? (await GuestSession.connect()).userId
        : await _userId();
    final result = await api('/account', expectedUserId: userId);
    final currentUserId = await _userId();
    if (!mounted || currentUserId == null || currentUserId != userId) return;
    _applyAccount(result, currentUserId);
    final onboarded = GuestSession.enabled ? null : widget.onboardingDone;
    if (onboarded != null) {
      onboarded();
    } else if (!GuestSession.enabled &&
        canUsePlaySubscription &&
        result['subscriptionActive'] != true) {
      unawaited(_restorePlaySubscriptionSilently());
    }
  }

  void _applyAccount(Map<String, dynamic> result, String userId) {
    setState(() => account = result);
    AppScope.of(context).services.updateSubscriptionAds(result, userId: userId);
  }

  Future<void> connectAutomatically() async {
    try {
      if (endpoint.isEmpty) return;
      final signedIn = GuestSession.enabled || await AiAccount.hasSession();
      if (mounted && signedIn) {
        setState(() => sessionReady = true);
        await run(refresh);
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = AppScope.of(context).model.t('ai_copy_065'));
      }
    } finally {
      if (mounted) setState(() => connecting = false);
    }
  }

  Map<String, dynamic>? pendingAnalysis;
  Map<String, dynamic>? pendingIdentification;

  Future<void> signIn(bool apple) async {
    await run(() async {
      await AiAccount.signIn(apple: apple);
      if (mounted) {
        setState(() => sessionReady = true);
        await refresh();
      }
    });
    if (mounted &&
        widget.autoStartAfterSignIn &&
        widget.onboardingDone == null &&
        (account?['premium'] == true ||
            (account?['credits'] as int? ?? 0) > 0)) {
      await startAnalysis();
    }
  }

  Future<void> signOut({bool disconnectGoogle = false}) async {
    await AiAccount.signOut(disconnectGoogle: disconnectGoogle);
    if (mounted) {
      setState(() {
        account = null;
        sessionReady = false;
        subscriptionPaymentPending = false;
        requestId = null;
        pendingAnalysis = null;
        pendingIdentification = null;
      });
    }
  }

  Future<void> deleteAccount() => run(() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(AppScope.of(context).model.t('ai_copy_008')),
        content: Text(
          account?['subscriptionActive'] == true
              ? AppScope.of(context).model.t('ai_copy_066')
              : AppScope.of(context).model.t('ai_copy_067'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(AppScope.of(context).model.t('ai_copy_009')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final usedApple = await AiAccount.reauthenticateForDeletion();
    await api('/account', delete: true);
    await signOut(disconnectGoogle: !usedApple);
  });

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
          content: Text(AppScope.of(context).model.t('ai_copy_070')),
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
    if (payload['reportStage'] == 'initial' && result['id'] is String) {
      unawaited(services.recordAiReportCompleted(result['id'] as String));
    }
    if (!mounted) return;
    setState(() {
      pendingAnalysis = null;
      requestId = null;
    });
    saveReport(result);
    showReport(result, initialPayload: payload);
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

  Future<void> buyPlaySubscription() => run(() async {
    final accountId = account?['playAccountId'];
    if (!canUsePlaySubscription || accountId is! String) {
      throw const FormatException('store_unavailable');
    }
    final store = InAppPurchase.instance;
    if (!await store.isAvailable()) {
      throw const FormatException('store_unavailable');
    }
    final response = await store.queryProductDetails({
      playAiSubscriptionProduct,
    });
    final plans = playAiSubscriptionPlans(response.productDetails);
    if (plans.isEmpty) throw const FormatException('product_unavailable');
    if (!mounted) return;
    unawaited(AppScope.of(context).services.trackAiPurchaseScreenView());
    final savings = playAiYearlySavings(plans);
    final selected = await showDialog<GooglePlayProductDetails>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(AppScope.of(context).model.t('ai_copy_016')),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                Chip(
                  avatar: const Icon(FeatureIcons.aiAnalysis, size: 18),
                  label: Text(AppScope.of(context).model.t('ai_copy_017')),
                ),
                Chip(
                  avatar: const Icon(Icons.visibility_off_outlined, size: 18),
                  label: Text(AppScope.of(context).model.t('ai_copy_018')),
                ),
              ],
            ),
            Text(
              AppScope.of(context).model.t('ai_copy_075'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            for (final plan in PlayAiSubscriptionPlan.values)
              if (plans[plan] case final GooglePlayProductDetails product)
                _PlayPlanCard(
                  title: plan == PlayAiSubscriptionPlan.month
                      ? AppScope.of(context).model.t('ai_copy_019')
                      : AppScope.of(context).model.t('ai_copy_020'),
                  price: product.price,
                  period: plan == PlayAiSubscriptionPlan.month
                      ? AppScope.of(context).model.t('ai_copy_021')
                      : AppScope.of(context).model.t('ai_copy_022'),
                  badge: plan == PlayAiSubscriptionPlan.year && savings != null
                      ? AppScope.of(context).model.t('ai_copy_023')
                      : null,
                  onPressed: () => Navigator.pop(dialog, product),
                ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
        ],
      ),
    );
    if (selected == null ||
        !mounted ||
        account?['playAccountId'] != accountId ||
        account?['subscriptionActive'] == true ||
        subscriptionPaymentPending) {
      return;
    }
    final services = AppScope.of(context).services;
    await services.prepareAiSubscriptionCheckout();
    if (!await store.buyNonConsumable(
      purchaseParam: GooglePlayPurchaseParam(
        productDetails: selected,
        offerToken: selected.offerToken,
        applicationUserName: accountId,
      ),
    )) {
      await services.cancelAiSubscriptionCheckout();
      throw const FormatException('purchase_not_started');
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

  Future<void> redeem(
    PurchaseDetails purchase, {
    bool restoring = false,
  }) async {
    final subscription = purchase.productID == playAiSubscriptionProduct;
    final accountId = account?['playAccountId'];
    if (accountId is! String ||
        (subscription
            ? !canUsePlaySubscription
            : GuestSession.enabled ||
                  account?['creditProductId'] != purchase.productID)) {
      return;
    }
    if (subscription && purchase is GooglePlayPurchaseDetails) {
      final owner = purchase.billingClientPurchase.obfuscatedAccountId;
      if ((!GuestSession.enabled || !restoring) &&
          owner != null &&
          owner != accountId)
        return;
    }
    if (subscription && purchase.status == PurchaseStatus.pending) {
      if (mounted) setState(() => subscriptionPaymentPending = true);
      return;
    }
    if (subscription && purchase.status == PurchaseStatus.error) {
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
      final userId = await _userId();
      if (userId == null || account?['playAccountId'] != accountId) return;
      final result = await api(
        subscription ? '/subscriptions/play/redeem' : '/credits/redeem',
        body: {'purchaseToken': token},
        expectedUserId: userId,
      );
      final currentUserId = await _userId();
      if (!mounted || currentUserId != userId) return;
      if (subscription &&
          !restoring &&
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
        if (subscription) subscriptionPaymentPending = false;
        error = null;
      });
      // The backend acknowledges verified subscriptions and consumes legacy credits.
    } catch (failure) {
      if (!mounted || account?['playAccountId'] != accountId) return;
      if (subscription &&
          failure is FormatException &&
          failure.message == 'purchase_pending') {
        setState(() => subscriptionPaymentPending = true);
      } else {
        setState(() {
          if (subscription) subscriptionPaymentPending = false;
          error = subscription
              ? AppScope.of(context).model.t('ai_copy_077')
              : AppScope.of(context).model.t('ai_copy_078');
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

  Future<void> recoverCredits() => run(() async {
    final creditProduct = account?['creditProductId'];
    for (final item in await _playPurchases()) {
      if (item.productID != creditProduct) continue;
      await redeem(item);
    }
  });

  Future<bool> _restorePlaySubscription() async {
    final accountId = account?['playAccountId'];
    if (!canUsePlaySubscription || accountId is! String) return false;
    final matches = GuestSession.enabled
        ? (await _playPurchases())
              .where(
                (purchase) => purchase.productID == playAiSubscriptionProduct,
              )
              .toList()
        : await playAiOwnedSubscriptions(accountId);
    if (!mounted || account?['playAccountId'] != accountId) return false;
    for (final purchase in matches) {
      await redeem(purchase, restoring: true);
    }
    if (mounted && matches.isEmpty) {
      setState(() => subscriptionPaymentPending = false);
    }
    return matches.isNotEmpty;
  }

  Future<void> _restorePlaySubscriptionSilently() async {
    try {
      await _restorePlaySubscription();
    } catch (_) {
      // Store availability can be retried from the subscription controls.
    }
  }

  Future<void> recoverPlaySubscription() => run(() async {
    if (await _restorePlaySubscription() || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppScope.of(context).model.t('ai_copy_079'))),
    );
  });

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
    final statuses = {for (final feature in observed) feature['status']};
    final (assessment, level) = switch (statuses) {
      _ when statuses.contains('inconsistent') => (
        AppScope.of(context).model.t('ai_copy_024'),
        1,
      ),
      _ when statuses.contains('partial') => (
        AppScope.of(context).model.t('ai_copy_025'),
        2,
      ),
      _ when statuses.contains('consistent') => (
        AppScope.of(context).model.t('ai_copy_026'),
        3,
      ),
      _ => (AppScope.of(context).model.t('ai_copy_027'), 0),
    };
    final title = AppScope.of(context).model.t('ai_copy_028');
    final meter = AppScope.of(context).model.t('ai_copy_083');
    final disclaimer = AppScope.of(context).model.t('ai_copy_084');
    return Scaffold(
      appBar: AppBar(title: Text(title)),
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
          ] else ...[
            const SizedBox(height: 24),
            _ObservationPanel(title: meter, label: assessment, level: level),
            const SizedBox(height: 24),
          ],
          Text(
            AppScope.of(context).model.t('ai_copy_031'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (observed.isEmpty)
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
                        switch (feature['status']) {
                          'consistent' => Icons.check_circle_outline,
                          'partial' => Icons.visibility_outlined,
                          _ => Icons.error_outline,
                        },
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
                      subtitle: Text('${feature['observation']}'),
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
    final credits = account?['credits'] as int? ?? 0;
    final premium = account?['premium'] == true;
    final canRecoverCredits =
        !GuestSession.enabled &&
        isAndroid &&
        account?['creditProductId'] != null;
    final welcome = !GuestSession.enabled && widget.onboardingDone != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          welcome
              ? AppScope.of(context).model.t('ai_copy_041')
              : AppScope.of(context).model.t('ai_copy_042'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (endpoint.isEmpty)
            Text(AppScope.of(context).model.t('ai_copy_089'))
          else if (connecting)
            const LinearProgressIndicator()
          else if (account == null && (GuestSession.enabled || sessionReady))
            FilledButton(
              onPressed: busy ? null : () => run(refresh),
              child: Text(AppScope.of(context).model.t('ai_copy_043')),
            )
          else if (account == null) ...[
            Text(
              AppScope.of(context).model.t('ai_copy_090'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 24),
            AccountSignInButtons(
              spanish: AppScope.of(context).model.locale.startsWith('es'),
              appleLabel: AppScope.of(context).model.t('ai_copy_113'),
              googleLabel: AppScope.of(context).model.t('ai_copy_112'),
              showApple: AiAccount.offersApple,
              onApple: busy ? null : () => signIn(true),
              onGoogle: busy ? null : () => signIn(false),
            ),
          ] else ...[
            if (premium)
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: Chip(
                  avatar: Icon(Icons.workspace_premium_outlined),
                  label: Text('Premium'),
                ),
              )
            else
              Text(
                AppScope.of(context).model
                    .t('ai_copy_091')
                    .replaceAll('{credits}', '$credits'),
              ),
            const SizedBox(height: 12),
            if (premium || credits > 0) ...[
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
            OutlinedButton.icon(
              onPressed: busy ? null : openHistory,
              icon: const Icon(Icons.history),
              label: Text(AppScope.of(context).model.t('ai_copy_014')),
            ),
            if (canUsePlaySubscription) ...[
              const SizedBox(height: 12),
              if (account?['subscriptionActive'] == true)
                OutlinedButton(
                  onPressed: busy ? null : managePlaySubscription,
                  child: Text(AppScope.of(context).model.t('ai_copy_047')),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: busy || subscriptionPaymentPending
                      ? null
                      : buyPlaySubscription,
                  icon: const Icon(FeatureIcons.aiAnalysis),
                  label: Text(
                    subscriptionPaymentPending
                        ? AppScope.of(context).model.t('ai_copy_048')
                        : AppScope.of(context).model.t('ai_copy_049'),
                  ),
                ),
              TextButton(
                onPressed: busy ? null : recoverPlaySubscription,
                child: Text(AppScope.of(context).model.t('ai_copy_050')),
              ),
            ],
            if (canRecoverCredits)
              TextButton(
                onPressed: busy ? null : recoverCredits,
                child: Text(AppScope.of(context).model.t('ai_copy_096')),
              ),
            if (account != null && !GuestSession.enabled) ...[
              OutlinedButton(
                onPressed: busy ? null : () => run(signOut),
                child: Text(AppScope.of(context).model.t('ai_copy_051')),
              ),
              TextButton(
                onPressed: busy ? null : deleteAccount,
                child: Text(AppScope.of(context).model.t('ai_copy_008')),
              ),
            ],
          ],
          if (welcome)
            TextButton(
              onPressed: busy ? null : widget.onboardingDone,
              child: Text(AppScope.of(context).model.t('ai_copy_052')),
            ),
          if (!welcome && !premium && !canUsePlaySubscription)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(AppScope.of(context).model.t('ai_copy_097')),
            ),
          if (busy && analysisStage == null) const LinearProgressIndicator(),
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

class _PlayPlanCard extends StatelessWidget {
  const _PlayPlanCard({
    required this.title,
    required this.price,
    required this.period,
    required this.onPressed,
    this.badge,
  });

  final String title;
  final String price;
  final String period;
  final String? badge;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final highlighted = badge != null;
    return Card(
      margin: EdgeInsets.zero,
      color: Color.alphaBlend(
        accent.withValues(alpha: highlighted ? .14 : .04),
        theme.colorScheme.surface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: highlighted ? accent : theme.colorScheme.outline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  if (badge case final savings?)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        savings,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onPrimary,
                        ),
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
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(period, style: theme.textTheme.bodyMedium),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _reportGreen = Color(0xffa8eb92);
const _reportYellow = Color(0xffffda71);
const _reportRed = Color(0xffffa19a);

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
