import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';

class AiCaptureScreen extends StatefulWidget {
  const AiCaptureScreen({
    super.key,
    required this.automatic,
    required this.roles,
    this.roleInstructions = const {},
  }) : assert(roles.length > 0);

  final bool automatic;
  final List<String> roles;
  final Map<String, String> roleInstructions;

  @override
  State<AiCaptureScreen> createState() => _AiCaptureScreenState();
}

class _AiCaptureScreenState extends State<AiCaptureScreen>
    with WidgetsBindingObserver {
  CameraController? camera;
  final photos = <Uint8List>[];
  List<int>? previous;
  double? previousMean;
  DateTime nextSample = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime nextShot = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime? stableSince;
  List<int>? lastShotSample;
  double? lastShotMean;
  Timer? fallbackTimer;
  bool canBypassAutomatic = false;
  bool aligned = false;
  bool capturing = false;
  bool opening = false;
  bool failed = false;
  bool foreground = true;
  String status = '';
  int generation = 0;

  bool get spanish => AppScope.of(context).model.locale.startsWith('es');
  String say(String es, String en) => spanish ? es : en;
  int get shotCount => widget.roles.length;
  String get role => widget.roles[photos.length.clamp(0, shotCount - 1)];
  bool get detail => role == 'detail';
  bool get backlight => role == 'backlight';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(open());
  }

  Future<void> open() async {
    if (opening || !foreground) return;
    opening = true;
    final version = ++generation;
    CameraController? candidate;
    var ready = false;
    try {
      final available = await availableCameras();
      final rear = available.firstWhere(
        (lens) => lens.lensDirection == CameraLensDirection.back,
      );
      candidate = CameraController(
        rear,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await candidate.initialize();
      await candidate.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (mounted && generation == version && foreground) {
        camera = candidate;
        beginStage();
        if (widget.automatic) await candidate.startImageStream(sample);
        ready = generation == version;
      }
    } catch (_) {
      if (mounted && generation == version) failed = true;
    } finally {
      if (!ready) {
        if (identical(camera, candidate)) camera = null;
        await candidate?.dispose();
      }
      opening = false;
      if (mounted) {
        setState(() {});
        if (generation != version && foreground) unawaited(open());
      }
    }
  }

  void pause() {
    generation++;
    previous = null;
    previousMean = null;
    stableSince = null;
    fallbackTimer?.cancel();
    final old = camera;
    camera = null;
    // The opening operation owns disposal until initialization finishes.
    if (!opening && old != null) unawaited(old.dispose());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      foreground = true;
      if (camera == null) unawaited(open());
    } else if (foreground) {
      foreground = false;
      setState(pause);
    }
  }

  void beginStage() {
    fallbackTimer?.cancel();
    if (!widget.automatic) return;
    nextShot = DateTime.now().add(const Duration(seconds: 3));
    previous = null;
    previousMean = null;
    stableSince = null;
    canBypassAutomatic = false;
    aligned = false;
    status = 'reposition';
    fallbackTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && foreground) setState(() => canBypassAutomatic = true);
    });
  }

  double sceneChange(
    List<int> points,
    double mean,
    List<int>? older,
    double? olderMean,
  ) {
    if (older == null) return 0;
    final exposureShift = mean - (olderMean ?? mean);
    var changed = 0.0;
    for (var i = 0; i < points.length; i++) {
      changed += (points[i] - older[i] - exposureShift).abs();
    }
    return changed / points.length;
  }

  void sample(CameraImage image) {
    if (!mounted || !foreground || capturing || image.planes.isEmpty) return;
    final now = DateTime.now();
    if (now.isBefore(nextSample)) return;
    nextSample = now.add(const Duration(milliseconds: 170));
    final plane = image.planes.first;
    // Use the Y plane. Its rotation is irrelevant to these symmetric samples.
    final points = <int>[];
    var innerEdges = 0;
    var exposure = 0;
    const cells = 30;
    const centerRegion = .56;
    final stride = plane.bytesPerPixel ?? 1;
    for (var y = 0; y < cells; y++) {
      for (var x = 0; x < cells; x++) {
        final px =
            (image.width *
                    (.5 - centerRegion / 2 + (x + .5) / cells * centerRegion))
                .floor();
        final py =
            (image.height *
                    (.5 - centerRegion / 2 + (y + .5) / cells * centerRegion))
                .floor();
        final offset = py * plane.bytesPerRow + px * stride;
        if (offset >= plane.bytes.length) return;
        final light = plane.bytes[offset];
        if (x > 0) innerEdges += (light - points.last).abs();
        if (y > 0) innerEdges += (light - points[points.length - cells]).abs();
        points.add(light);
        exposure += light;
      }
    }
    final mean = exposure / points.length;
    final contrast = innerEdges / (2 * cells * (cells - 1));
    final old = previous;
    final motion = sceneChange(points, mean, old, previousMean);
    final changedFromLastShot =
        lastShotSample == null ||
        sceneChange(points, mean, lastShotSample, lastShotMean) > 8;
    previous = points;
    previousMean = mean;
    final enoughLight = mean > (backlight ? 22 : 35) && mean < 239;
    final sharp = contrast > (backlight ? 3 : 5);
    final still = old != null && motion < 11;
    final positioned = changedFromLastShot && !now.isBefore(nextShot);
    final ready = positioned && enoughLight && sharp && still;
    stableSince = ready ? (stableSince ?? now) : null;
    final message = !positioned
        ? 'reposition'
        : !enoughLight
        ? 'light'
        : !sharp
        ? 'focus'
        : ready
        ? 'ready'
        : 'hold';
    if (message != status || ready != aligned) {
      setState(() {
        status = message;
        aligned = ready;
      });
    }
    if (stableSince case final since?
        when now.difference(since) >= const Duration(milliseconds: 340)) {
      unawaited(take());
    }
  }

  Future<void> take() async {
    final current = camera;
    if (current == null || capturing || !foreground) return;
    setState(() => capturing = true);
    try {
      if (current.value.isStreamingImages) await current.stopImageStream();
      if (!mounted || !identical(current, camera)) return;
      final shot = await current.takePicture();
      try {
        final bytes = await shot.readAsBytes();
        if (!mounted || !identical(current, camera)) return;
        if (bytes.length < 2 || bytes[0] != 0xff || bytes[1] != 0xd8) {
          throw const FormatException('Expected a JPEG capture.');
        }
        setState(() {
          lastShotSample = previous;
          lastShotMean = previousMean;
          photos.add(bytes);
          previous = null;
          previousMean = null;
          stableSince = null;
          aligned = false;
          status = '';
        });
      } finally {
        try {
          await File(shot.path).delete();
        } on FileSystemException {
          // Temporary camera data remains in the platform cache on failure.
        }
      }
      if (!mounted || !identical(current, camera)) return;
      if (photos.length == shotCount) {
        fallbackTimer?.cancel();
        Navigator.pop(context, List<Uint8List>.unmodifiable(photos));
      } else if (widget.automatic) {
        setState(beginStage);
        await current.startImageStream(sample);
      }
    } catch (_) {
      if (mounted && identical(current, camera)) {
        setState(() {
          status = 'error';
          canBypassAutomatic = true;
          aligned = false;
          stableSince = null;
          previous = null;
          previousMean = null;
        });
        if (widget.automatic && !current.value.isStreamingImages) {
          try {
            await current.startImageStream(sample);
          } catch (_) {
            if (mounted && identical(current, camera)) {
              setState(() {
                pause();
                failed = true;
              });
            }
          }
        }
      }
    } finally {
      if (mounted) setState(() => capturing = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    pause();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = camera;
    final colors = Theme.of(context).colorScheme;
    final stage = switch (role) {
      'front' => say('Frente', 'Front'),
      'back' => say('Dorso', 'Back'),
      'detail' => say('Detalle de seguridad', 'Security detail'),
      _ => say('A contraluz', 'Backlight'),
    };
    final instruction =
        widget.roleInstructions[role] ??
        switch (role) {
          'front' => say(
            'Apoyá el billete sobre una superficie mate. Mantené el celular paralelo y encuadrá las cuatro esquinas. Dejá el número de serie completo a la vista, sin taparlo con los dedos.',
            'Place the note on a matte surface. Hold the phone parallel and frame all four corners. Keep the full serial number visible and avoid covering it with your fingers.',
          ),
          'back' => say(
            'Dá vuelta el billete. Conservá el celular paralelo y encuadrá el dorso completo.',
            'Turn over the note. Keep your phone parallel and frame the entire back.',
          ),
          'detail' => say(
            'Ubicá la banda o el hilo de seguridad. Acercá el celular, centrá un tramo visible y esperá que enfoque. Si hay reflejos, cambiá apenas el ángulo.',
            'Find the security strip or thread. Move the phone closer, center a visible section and let it focus. Adjust the angle slightly if there is glare.',
          ),
          _ => say(
            'Sostené el billete entre el celular y una ventana o luz blanca difusa. Encuadrá el billete con la marca de agua visible. Evitá el sol directo.',
            'Hold the note between your phone and a window or diffuse white light. Frame the note with the watermark visible. Avoid direct sunlight.',
          ),
        };
    final hint = switch (status) {
      'reposition' => say(
        'Colocá el billete como indica la guía.',
        'Position the note as shown.',
      ),
      'light' when backlight => say(
        'Acercá el billete a la luz que está detrás.',
        'Move the note closer to the light behind it.',
      ),
      'light' => say('Ajustá la iluminación.', 'Adjust the lighting.'),
      'focus' => say(
        'Centrá el billete y esperá que enfoque.',
        'Center the note and wait for focus.',
      ),
      'ready' => say(
        'Mantené la posición. Captura automática…',
        'Hold this position. Capturing automatically…',
      ),
      'error' => say(
        'No se pudo tomar la foto. Probá de nuevo.',
        'Could not take the photo. Try again.',
      ),
      _ => say('Mantené el celular quieto.', 'Hold your phone steady.'),
    };
    return Scaffold(
      appBar: AppBar(title: Text(say('Captura guiada', 'Guided capture'))),
      body: SafeArea(
        child: failed
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        say(
                          'Cámara trasera no disponible. Revisá los permisos de cámara en Ajustes.',
                          'Rear camera unavailable. Check camera permissions in Settings.',
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () {
                          setState(() => failed = false);
                          unawaited(open());
                        },
                        child: Text(say('Reintentar', 'Retry')),
                      ),
                    ],
                  ),
                ),
              )
            : current == null || !current.value.isInitialized
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Expanded(
                    child: ClipRect(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: current.value.previewSize!.height,
                              height: current.value.previewSize!.width,
                              child: CameraPreview(current),
                            ),
                          ),
                          CustomPaint(
                            painter: _GuidePainter(
                              detail: detail,
                              color: aligned ? colors.primary : Colors.white,
                            ),
                          ),
                          if (!capturing)
                            Center(
                              child: ExcludeSemantics(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: .60),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CustomPaint(
                                          painter: _PositionPainter(
                                            detail: detail,
                                            backlight: backlight,
                                            color: Colors.white,
                                          ),
                                          size: const Size(64, 51),
                                        ),
                                        Text(
                                          stage,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (capturing)
                            const Center(child: CircularProgressIndicator()),
                        ],
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .46,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${(photos.length + 1).clamp(1, shotCount)}/$shotCount · $stage',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(instruction),
                          const SizedBox(height: 12),
                          if ((widget.automatic || status == 'error') &&
                              !capturing)
                            Text(hint, style: TextStyle(color: colors.primary)),
                          if (!capturing &&
                              (!widget.automatic || canBypassAutomatic))
                            FilledButton.icon(
                              onPressed: take,
                              icon: const Icon(Icons.camera_alt_outlined),
                              label: Text(
                                say('Tomar foto ahora', 'Take photo now'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _GuidePainter extends CustomPainter {
  const _GuidePainter({required this.detail, required this.color});
  final bool detail;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero);
    final width = size.width * (detail ? .56 : .86);
    final rect = Rect.fromCenter(
      center: middle,
      width: width,
      height: detail ? width * .8 : width * .46,
    );
    final rounded = RRect.fromRectAndRadius(rect, const Radius.circular(10));
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRRect(rounded),
      Paint()..color = Colors.black38,
    );
    canvas.drawRRect(
      rounded,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (detail) {
      final line = Paint()..color = color;
      canvas.drawLine(
        middle - const Offset(8, 0),
        middle + const Offset(8, 0),
        line,
      );
      canvas.drawLine(
        middle - const Offset(0, 8),
        middle + const Offset(0, 8),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_GuidePainter oldDelegate) =>
      oldDelegate.detail != detail || oldDelegate.color != color;
}

class _PositionPainter extends CustomPainter {
  const _PositionPainter({
    required this.detail,
    required this.backlight,
    required this.color,
  });
  final bool detail;
  final bool backlight;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final phoneY = detail ? 14.0 : 5.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(15, phoneY, 34, 9),
        const Radius.circular(2),
      ),
      pen,
    );
    canvas.drawCircle(Offset(44, phoneY + 4.5), 1.7, pen);
    final arrowY = detail ? 34.0 : 30.0;
    canvas.drawLine(Offset(32, phoneY + 13), Offset(32, arrowY), pen);
    canvas.drawPath(
      Path()
        ..moveTo(28, arrowY - 4)
        ..lineTo(32, arrowY)
        ..lineTo(36, arrowY - 4),
      pen,
    );
    canvas.drawPath(
      Path()
        ..moveTo(15, 37)
        ..lineTo(50, 37)
        ..lineTo(59, 46)
        ..lineTo(6, 46)
        ..close(),
      pen,
    );
    canvas.drawLine(const Offset(37, 39), const Offset(40, 44), pen);
    if (backlight) {
      for (final x in [22.0, 32.0, 42.0]) {
        canvas.drawLine(Offset(x, 50), Offset(x, 47), pen);
      }
      canvas.drawLine(const Offset(17, 50), const Offset(47, 50), pen);
    }
  }

  @override
  bool shouldRepaint(_PositionPainter oldDelegate) =>
      oldDelegate.detail != detail ||
      oldDelegate.backlight != backlight ||
      oldDelegate.color != color;
}
