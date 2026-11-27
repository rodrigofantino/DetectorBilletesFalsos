import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../core/catalog.dart';
import 'ai_capture.dart';
import 'app.dart';

class AiReviewScreen extends StatefulWidget {
  const AiReviewScreen({super.key});

  @override
  State<AiReviewScreen> createState() => _AiReviewScreenState();
}

class _AiReviewScreenState extends State<AiReviewScreen> {
  static const endpoint = String.fromEnvironment('AI_BACKEND_URL');
  final code = TextEditingController();
  final client = http.Client();
  StreamSubscription<List<PurchaseDetails>>? purchases;
  final redeeming = <String>{};
  Map<String, dynamic>? account;
  String? requestId;
  bool busy = false;
  bool connecting = true;
  String? error;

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
    code.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> api(
    String path, {
    Map<String, dynamic>? body,
    String? key,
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
    final headers = {
      'Authorization': 'Bearer ${code.text.trim()}',
      if (body != null) 'Content-Type': 'application/json',
      'Idempotency-Key': ?key,
    };
    final response =
        await (body == null
                ? client.get(uri, headers: headers)
                : client.post(uri, headers: headers, body: jsonEncode(body)))
            .timeout(const Duration(seconds: 100));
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
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> refresh() async {
    final result = await api('/account');
    if (mounted) {
      sessionCode = code.text.trim();
      setState(() => account = result);
    }
  }

  Future<void> connectAutomatically() async {
    try {
      var saved = sessionCode;
      if (saved == null &&
          kDebugMode &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) {
        saved = await const MethodChannel('banknote_guide/platform')
            .invokeMethod<String>('readTesterAccessCode');
      }
      if (mounted && endpoint.isNotEmpty && saved != null) {
        code.text = saved;
        await run(refresh);
      }
    } on PlatformException {
      // The regular access path remains available if provisioning fails.
    } on MissingPluginException {
      // Widget tests and platforms without the Android bridge use sign-in.
    } finally {
      if (mounted) setState(() => connecting = false);
    }
  }

  static const capturePreference = 'ai_automatic_capture';
  static String? sessionCode;
  Map<String, dynamic>? pendingAnalysis;

  Future<bool?> chooseCaptureMode() async {
    final prefs = AppScope.of(context).model.prefs;
    final current = prefs.getBool(capturePreference);
    final choice = await showDialog<bool>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(label('Modo de captura', 'Capture mode')),
        children: [
          ListTile(
            leading: const Icon(Icons.auto_awesome_outlined),
            title: Text(label('Automático', 'Automatic')),
            subtitle: Text(
              label(
                'La cámara dispara al estabilizarse.',
                'The camera shoots when steady.',
              ),
            ),
            selected: current == true,
            onTap: () => Navigator.pop(dialog, true),
          ),
          ListTile(
            leading: const Icon(Icons.camera_alt_outlined),
            title: Text(label('Manual', 'Manual')),
            subtitle: Text(
              label(
                'Tocá el disparador en cada toma.',
                'Tap the shutter for each photo.',
              ),
            ),
            selected: current == false,
            onTap: () => Navigator.pop(dialog, false),
          ),
        ],
      ),
    );
    if (choice != null) await prefs.setBool(capturePreference, choice);
    return choice;
  }

  String noteLabel(Banknote value) {
    final model = AppScope.of(context).model;
    return [
      model.countryLabel(value.country),
      '${value.denomination} ${value.currency.toUpperCase()}',
      if (value.series.isNotEmpty) value.series,
    ].join(' · ');
  }

  Future<void> startAnalysis() => run(() async {
    final model = AppScope.of(context).model;
    final automatic =
        model.prefs.getBool(capturePreference) ?? await chooseCaptureMode();
    if (automatic == null || !mounted) return;

    final front = await openScreen<List<Uint8List>>(
      context,
      AiCaptureScreen(automatic: automatic, roles: const ['front']),
    );
    if (front == null || front.length != 1 || !mounted) return;
    final frontData = base64Encode(front.single);
    final identity = await api(
      '/identify',
      body: {'image': frontData, 'language': model.locale},
    );
    if (!mounted) return;
    final candidates = identity['candidates'] as List;
    if (identity['status'] != 'matched' || candidates.length != 1) {
      setState(
        () => error = label(
          'No se pudo identificar la serie. Repetí la foto del frente con el billete entero y buena luz.',
          'The series could not be identified. Retake the front with the entire banknote in good light.',
        ),
      );
      return;
    }

    final roles = (identity['captureRoles'] as List?)?.cast<String>();
    if (roles == null || roles.isEmpty || roles.first != 'front') {
      throw const FormatException('capture_plan_unavailable');
    }
    final detailHint = switch (identity['detailFeature']) {
      'thread' => label(
        'Acercá la cámara a la banda de seguridad.',
        'Move closer to the security thread.',
      ),
      'hologram' => label(
        'Encuadrá el holograma. Evitá el reflejo directo.',
        'Frame the hologram. Avoid direct glare.',
      ),
      'window' => label(
        'Encuadrá la ventana transparente.',
        'Frame the transparent window.',
      ),
      'microprint' => label(
        'Acercá la cámara al texto diminuto y dejá que enfoque.',
        'Move closer to the tiny print and let the camera focus.',
      ),
      _ => null,
    };
    final remaining = roles.skip(1).toList(growable: false);
    final extra = remaining.isEmpty
        ? <Uint8List>[]
        : await openScreen<List<Uint8List>>(
            context,
            AiCaptureScreen(
              automatic: automatic,
              roles: remaining,
              roleInstructions: {'detail': ?detailHint},
            ),
          );
    if (extra == null || extra.length != remaining.length || !mounted) return;
    final random = Random.secure();
    requestId = List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    pendingAnalysis = {
      'noteId': candidates.single['noteId'],
      'language': model.locale,
      'imageRoles': roles,
      'images': [frontData, ...extra.map(base64Encode)],
    };
    await submitAnalysis();
  });

  Future<void> submitAnalysis() async {
    final payload = pendingAnalysis;
    if (payload == null) return;
    final result = await api('/analyze', key: requestId, body: payload);
    if (!mounted) return;
    setState(() {
      pendingAnalysis = null;
      requestId = null;
      account = {
        ...?account,
        'credits': result['credits'],
        'history': [result, ...?account?['history'] as List?],
      };
    });
    showReport(result);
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
                  _ => '${entry['noteId']}',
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

  void showReport(Map<String, dynamic> entry) {
    final report = entry['report'] as Map;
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
    final evidence = switch (report['confidence']) {
      'high' => label('Alta', 'High'),
      'medium' => label('Media', 'Medium'),
      _ => label('Baja', 'Low'),
    };
    final confidenceLevel = switch (report['confidence']) {
      'high' => 3,
      'medium' => 2,
      _ => 1,
    };
    final title = label('Informe orientativo', 'Advisory report');
    final meter = label(
      'Confianza en lo observado',
      'Confidence in the observations',
    );
    final disclaimer = label(
      'El análisis no certifica la autenticidad. Si tenés dudas, consultá al emisor o a una entidad financiera.',
      'This analysis does not certify authenticity. If in doubt, consult the issuer or a financial institution.',
    );
    openScreen(
      context,
      Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (AppScope.of(context).model.catalog.byId('${entry['noteId']}')
                case final Banknote reviewed)
              Text(
                noteLabel(reviewed),
                style: Theme.of(context).textTheme.titleLarge,
              ),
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
            _ConfidencePanel(
              title: meter,
              label: visualConfidence && observed.isNotEmpty
                  ? evidence
                  : label('Sin calificación', 'Not rated'),
              level: visualConfidence && observed.isNotEmpty
                  ? confidenceLevel
                  : 0,
            ),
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
          ],
        ),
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
    return Scaffold(
      appBar: AppBar(
        title: Text(label('Analizar con IA', 'Analyze with AI')),
        actions: [
          IconButton(
            tooltip: label('Modo de captura', 'Capture mode'),
            onPressed: busy || account == null ? null : chooseCaptureMode,
            icon: const Icon(Icons.tune),
          ),
        ],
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
          else if (account == null) ...[
            TextField(
              controller: code,
              obscureText: true,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: label('Código de acceso', 'Access code'),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy ? null : () => run(refresh),
              child: Text(label('Conectar', 'Connect')),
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
                  pendingAnalysis == null
                      ? label('Iniciar análisis', 'Start analysis')
                      : label('Reintentar envío', 'Retry submission'),
                ),
              ),
              const SizedBox(height: 12),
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
          ],
          if (busy) const LinearProgressIndicator(),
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

const _reportGreen = Color(0xffa8eb92);
const _reportYellow = Color(0xffffda71);
const _reportRed = Color(0xffffa19a);

class _ConfidencePanel extends StatelessWidget {
  const _ConfidencePanel({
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
