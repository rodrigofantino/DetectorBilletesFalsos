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
import 'ai_capture.dart';
import 'app.dart';

class AiReviewScreen extends StatefulWidget {
  const AiReviewScreen({
    super.key,
    this.onboardingDone,
    this.accountOnly = false,
  });

  final VoidCallback? onboardingDone;
  final bool accountOnly;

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
  String? error;
  _AnalysisStage? analysisStage;

  bool get spanish => AppScope.of(context).model.locale == 'es';
  String label(String es, String en) => spanish ? es : en;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(connectAutomatically());
    });
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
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
    final auth = await AiAccount.auth;
    final token = await auth.currentUser?.getIdToken();
    if (token == null) throw const FormatException('sign_in_required');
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
          () => error =
              label(
                'No se pudo completar. Volvé a intentar.',
                'Could not complete. Try again.',
              ) +
              detail,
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
    final result = await api('/account');
    if (mounted) {
      setState(() => account = result);
      widget.onboardingDone?.call();
    }
  }

  Future<void> connectAutomatically() async {
    try {
      if (endpoint.isEmpty) return;
      final auth = await AiAccount.auth;
      final user = await auth.authStateChanges().first;
      if (mounted && user != null) {
        setState(() => sessionReady = true);
        await run(refresh);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = label(
            'El acceso a IA no está disponible en esta compilación.',
            'AI sign-in is unavailable in this build.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => connecting = false);
    }
  }

  Map<String, dynamic>? pendingAnalysis;

  Future<void> signIn(bool apple) async {
    await run(() async {
      await AiAccount.signIn(apple: apple);
      if (mounted) {
        setState(() => sessionReady = true);
        await refresh();
      }
    });
    if (mounted &&
        widget.onboardingDone == null &&
        !widget.accountOnly &&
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
        requestId = null;
        pendingAnalysis = null;
      });
    }
  }

  Future<void> deleteAccount() => run(() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(label('Eliminar cuenta', 'Delete account')),
        content: Text(
          label(
            'Se eliminarán tus informes y el saldo restante.',
            'Your reports and remaining credits will be deleted.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(label('Eliminar', 'Delete')),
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
    final denomination = [
      metadata['denomination'],
      metadata['currency'],
    ].whereType<String>().map((value) => value.toUpperCase()).join(' ');
    return [
      metadata['country'],
      denomination,
      metadata['series'],
    ].whereType<String>().where((value) => value.isNotEmpty).join(' · ');
  }

  Future<void> startAnalysis() => run(() async {
    final model = AppScope.of(context).model;
    const consentKey = 'ai_photo_consent_openai';
    if (model.prefs.getBool(consentKey) != true) {
      final consent = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(label('Análisis de fotos', 'Photo analysis')),
          content: Text(
            label(
              'Para generar el informe, la app enviará las fotos del billete a OpenAI. Incluí solo el billete en el encuadre.',
              'To generate the report, the app will send photos of the banknote to OpenAI. Keep only the banknote in the frame.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(label('Aceptar y continuar', 'Agree and continue')),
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
    setState(() => analysisStage = _AnalysisStage.identification);
    final identity = await api(
      '/identify',
      body: {
        'image': images[0],
        'backImage': images[1],
        'backlightImage': images[2],
        'language': model.locale,
        if (countryHint != null && RegExp(r'^[A-Z]{2}$').hasMatch(countryHint))
          'countryHint': countryHint,
        if (recentNoteIds.isNotEmpty) 'recentNoteIds': recentNoteIds,
        'outsideCatalogReview': true,
      },
    );
    if (!mounted) return;
    if (identity['status'] == 'not_banknote') {
      setState(
        () => error = label(
          'Una de las fotos no parece mostrar un billete. Repetí las tomas con el billete entero dentro del encuadre.',
          'One of the photos doesn’t appear to show a banknote. Retake the photos with the entire banknote in the frame.',
        ),
      );
      return;
    }
    final outside = identity['outsideCatalog'] as Map?;
    final candidates = identity['candidates'] as List;
    final String noteId;
    if (outside?['noteId'] case final String id) {
      noteId = id;
    } else if (identity['status'] == 'matched' && candidates.length == 1) {
      noteId = candidates.single['noteId'] as String;
    } else {
      setState(
        () => error = label(
          'No se pudo identificar la serie. Repetí las tomas con el billete entero y buena luz.',
          'The series could not be identified. Retake the photos with the entire banknote in good light.',
        ),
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
      'language': model.locale,
      'reportStage': 'initial',
      'imageRoles': initialRoles,
      'images': images,
    };
    await submitAnalysis();
  });

  Future<void> submitAnalysis() async {
    final payload = pendingAnalysis;
    if (payload == null) return;
    setState(() => analysisStage = _AnalysisStage.report);
    final result = await api('/analyze', key: requestId, body: payload);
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
        appBar: AppBar(title: Text(label('Historial', 'History'))),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (history.isEmpty)
              Text(label('Todavía no hay análisis.', 'No analyses yet.')),
            for (final entry in history)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(switch (model.catalog.byId('${entry['noteId']}')) {
                  final Banknote banknote => noteLabel(banknote),
                  _ =>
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

  Future<void> buy() => run(() async {
    final store = InAppPurchase.instance;
    final id = account?['creditProductId'] as String?;
    if (id == null || !await store.isAvailable()) {
      throw const FormatException('store_unavailable');
    }
    final products = await store.queryProductDetails({id});
    if (products.productDetails.isEmpty) {
      throw const FormatException('product_unavailable');
    }
    final product = products.productDetails.single;
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(product.title),
        content: Text(product.price),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(label('Comprar', 'Buy')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (!await store.buyConsumable(
      purchaseParam: PurchaseParam(
        productDetails: product,
        applicationUserName: account!['playAccountId'] as String,
      ),
      autoConsume: false,
    )) {
      throw const FormatException('purchase_not_started');
    }
  });

  Future<void> redeem(PurchaseDetails purchase) async {
    if (account?['creditProductId'] != purchase.productID) return;
    if (purchase.status != PurchaseStatus.purchased &&
        purchase.status != PurchaseStatus.restored) {
      return;
    }
    final token = purchase.verificationData.serverVerificationData;
    if (!redeeming.add(token)) return;
    try {
      final result = await api(
        '/credits/redeem',
        body: {'purchaseToken': token},
      );
      if (mounted) {
        setState(() {
          account = result;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = label(
            'No se pudo verificar la compra. Usá Recuperar compra.',
            'Could not verify the purchase. Use Recover purchase.',
          ),
        );
      }
    } finally {
      redeeming.remove(token);
    }
  }

  Future<void> recover() => run(() async {
    final android = InAppPurchase.instance
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final result = await android.queryPastPurchases(
      applicationUserName: account!['playAccountId'] as String,
    );
    if (result.error != null) throw const FormatException('store_unavailable');
    for (final item in result.pastPurchases) {
      await redeem(item);
    }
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
                      'detail': label(
                        'Acercá la cámara al texto diminuto y dejá que enfoque.',
                        'Move closer to the tiny print and let the camera focus.',
                      ),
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
                  ? label(
                      'La foto adicional no se pudo usar. Sacá otra.',
                      'The additional photo could not be used. Take another one.',
                    )
                  : label(
                      'No se pudo actualizar el informe. Reintentá el envío.',
                      'The report could not be updated. Retry the upload.',
                    );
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
    final note = AppScope.of(context).model.catalog.byId('${entry['noteId']}');
    final noteTitle = note == null
        ? outsideNoteLabel(outside)
        : noteLabel(note);
    final sources = [
      if (note != null)
        (url: note.sourceUrl, title: note.source)
      else
        for (final source
            in (outside?['sources'] as List? ?? const []).whereType<Map>())
          (url: '${source['url']}', title: '${source['title']}'),
    ];
    final features = (report['features'] as List).cast<Map>();
    final observed = features
        .where(
          (feature) => {
            'consistent',
            'partial',
            'inconsistent',
          }.contains(feature['status']),
        )
        .toList();
    final pending = features.where((feature) => !observed.contains(feature));
    final visualConfidence = report['confidenceScope'] == 'visual_observations';
    final statuses = {for (final feature in observed) feature['status']};
    final (assessment, level) = switch (statuses) {
      _ when statuses.contains('inconsistent') => (
        label('Diferencias visibles', 'Visible differences'),
        1,
      ),
      _ when statuses.contains('partial') => (
        label('Indicios parciales', 'Partial evidence'),
        2,
      ),
      _ when statuses.contains('consistent') => (
        label('Coincidencias visibles', 'Visible matches'),
        3,
      ),
      _ => (label('Sin calificación', 'Not rated'), 0),
    };
    final title = label('Informe orientativo', 'Advisory report');
    final meter = label(
      'Autenticidad según lo observado',
      'Authenticity based on observations',
    );
    final disclaimer = label(
      'El análisis no certifica la autenticidad. Si tenés dudas, consultá al emisor o a una entidad financiera.',
      'This analysis does not certify authenticity. If in doubt, consult the issuer or a financial institution.',
    );
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (noteTitle != null)
            Text(noteTitle, style: Theme.of(context).textTheme.titleLarge),
          Text(disclaimer),
          if (report.containsKey('serialNumber')) ...[
            const SizedBox(height: 10),
            Text(
              '${label('Número de serie leído', 'Serial number read')}: '
              '${report['serialNumber'] ?? label('No legible', 'Not readable')}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
          const SizedBox(height: 24),
          _ObservationPanel(title: meter, label: assessment, level: level),
          const SizedBox(height: 24),
          Text(
            label('Evaluación visual', 'Visual assessment'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (observed.isEmpty)
            Text(
              label(
                'Las fotos no aportaron evidencia suficiente para evaluar las medidas.',
                'The photos did not provide enough evidence to assess the features.',
              ),
            )
          else ...[
            if (visualConfidence) Text('${report['summary']}'),
          ],
          const SizedBox(height: 16),
          for (final feature in observed)
            Card(
              child: ListTile(
                title: Text('${feature['name']}'),
                leading: Icon(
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
                  '${switch (feature['status']) {
                    'consistent' => label('Coincidencia visible', 'Visible match'),
                    'partial' => label('Indicio visible', 'Visible clue'),
                    'inconsistent' => label('Diferencia visible', 'Visible difference'),
                    _ => label('Sin verificar', 'Not verified'),
                  }}\n${feature['observation']}${switch (feature['photo']) {
                    'front' => '\n${label('Toma: frente', 'Photo: front')}',
                    'back' => '\n${label('Toma: dorso', 'Photo: back')}',
                    'detail' => '\n${label('Toma: detalle', 'Photo: detail')}',
                    'backlight' => '\n${label('Toma: contraluz', 'Photo: backlight')}',
                    _ => '',
                  }}',
                ),
              ),
            ),
          if (pending.isNotEmpty) ...[
            const SizedBox(height: 16),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(
                  label(
                    'Medidas pendientes de revisar',
                    'Checks still to review',
                  ),
                ),
                subtitle: Text(
                  label(
                    'Fuera de la evaluación visual',
                    'Outside the visual assessment',
                  ),
                ),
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
          if (onRefine != null) ...[
            if (refining) const LinearProgressIndicator(),
            if (refinementError != null) Text(refinementError),
            if (report['detailAvailable'] == true &&
                report['detailFeature'] == 'microprint')
              OutlinedButton(
                onPressed: refining ? null : onRefine,
                child: Text(
                  hasDetailPhoto
                      ? label('Reintentar envío', 'Retry upload')
                      : label(
                          'Acercamiento de microimpresión',
                          'Microprint close-up',
                        ),
                ),
              ),
          ],
          for (final source in sources)
            if (Uri.tryParse(source.url) case final Uri uri
                when uri.scheme == 'https' && uri.host.isNotEmpty)
              TextButton(
                onPressed: () =>
                    launchUrl(uri, mode: LaunchMode.externalApplication),
                child: Text(
                  source.title.isEmpty
                      ? label('Fuente oficial', 'Official source')
                      : source.title,
                ),
              ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final credits = account?['credits'] as int? ?? 0;
    final premium = account?['premium'] == true;
    final canBuy =
        !premium &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        account?['creditProductId'] != null;
    final welcome = widget.onboardingDone != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          welcome || widget.accountOnly
              ? label('Cuenta', 'Account')
              : label('Analizar con IA', 'Analyze with AI'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (endpoint.isEmpty)
            Text(
              label(
                'El servidor de análisis no está configurado en esta compilación.',
                'The analysis server is not configured in this build.',
              ),
            )
          else if (connecting)
            const LinearProgressIndicator()
          else if (account == null && sessionReady)
            FilledButton(
              onPressed: busy ? null : () => run(refresh),
              child: Text(label('Reintentar conexión', 'Retry connection')),
            )
          else if (account == null) ...[
            Text(
              label(
                'Iniciá sesión para usar el análisis con IA y conservar tu saldo e historial.',
                'Sign in to use AI analysis and keep your credits and history.',
              ),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 24),
            if (AiAccount.offersApple)
              FilledButton.icon(
                onPressed: busy ? null : () => signIn(true),
                icon: const Icon(Icons.apple),
                label: Text(
                  label('Continuar con Apple', 'Continue with Apple'),
                ),
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: busy ? null : () => signIn(false),
              child: Text(
                label('Continuar con Google', 'Continue with Google'),
              ),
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
                label(
                  'Créditos disponibles: $credits',
                  'Available credits: $credits',
                ),
              ),
            const SizedBox(height: 12),
            if (!widget.accountOnly && (premium || credits > 0)) ...[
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
                  pendingAnalysis == null
                      ? label('Iniciar análisis', 'Start analysis')
                      : label('Reintentar envío', 'Retry submission'),
                ),
              ),
              const SizedBox(height: 12),
              if (analysisStage case final stage?)
                _AnalysisProgress(
                  message: switch (stage) {
                    _AnalysisStage.identification => label(
                      'Identificando el billete…',
                      'Identifying banknote…',
                    ),
                    _AnalysisStage.report => label(
                      'Revisando las medidas de seguridad…',
                      'Checking security features…',
                    ),
                  },
                  detail: stage == _AnalysisStage.identification
                      ? label(
                          'Puede tardar unos minutos.',
                          'This may take a few minutes.',
                        )
                      : null,
                )
              else
                Text(
                  label(
                    'Las imágenes se enviarán para su revisión. Incluí solo el billete en el encuadre.',
                    'Images will be sent for review. Keep only the banknote in frame.',
                  ),
                ),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              onPressed: busy ? null : openHistory,
              icon: const Icon(Icons.history),
              label: Text(label('Historial', 'History')),
            ),
            if (canBuy) ...[
              FilledButton.tonal(
                onPressed: busy ? null : buy,
                child: Text(label('Comprar créditos', 'Buy credits')),
              ),
              TextButton(
                onPressed: busy ? null : recover,
                child: Text(label('Recuperar compra', 'Recover purchase')),
              ),
            ],
            if (!premium && credits == 0 && !canBuy)
              Text(
                label(
                  'La compra de créditos todavía no está disponible.',
                  'Credit purchases are not available yet.',
                ),
              ),
            if (widget.accountOnly) ...[
              OutlinedButton(
                onPressed: busy ? null : () => run(signOut),
                child: Text(label('Cerrar sesión', 'Sign out')),
              ),
              TextButton(
                onPressed: busy ? null : deleteAccount,
                child: Text(label('Eliminar cuenta', 'Delete account')),
              ),
            ],
          ],
          if (welcome)
            TextButton(
              onPressed: busy ? null : widget.onboardingDone,
              child: Text(label('Saltar por ahora', 'Skip for now')),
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
                        child: const Icon(
                          Icons.document_scanner_outlined,
                          size: 28,
                        ),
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
