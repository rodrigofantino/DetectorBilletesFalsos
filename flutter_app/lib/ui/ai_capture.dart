import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';

class AiCaptureScreen extends StatefulWidget {
  const AiCaptureScreen({
    super.key,
    required this.roles,
    this.roleInstructions = const {},
  }) : assert(roles.length > 0);

  const AiCaptureScreen.initial({super.key})
    : roles = initialRoles,
      roleInstructions = const {};

  static const initialRoles = ['front', 'back', 'backlight'];

  final List<String> roles;
  final Map<String, String> roleInstructions;

  @override
  State<AiCaptureScreen> createState() => _AiCaptureScreenState();
}

class _AiCaptureScreenState extends State<AiCaptureScreen>
    with WidgetsBindingObserver {
  CameraController? camera;
  final photos = <Uint8List>[];
  bool capturing = false;
  bool opening = false;
  bool failed = false;
  bool foreground = true;
  bool captureFailed = false;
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
        ready = true;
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

  Future<void> take() async {
    final current = camera;
    if (current == null || capturing || !foreground) return;
    setState(() => capturing = true);
    try {
      final shot = await current.takePicture();
      final Uint8List bytes;
      try {
        bytes = await shot.readAsBytes();
        if (bytes.length < 2 || bytes[0] != 0xff || bytes[1] != 0xd8) {
          throw const FormatException('Expected a JPEG capture.');
        }
      } finally {
        try {
          await File(shot.path).delete();
        } on FileSystemException {
          // Temporary camera data remains in the platform cache on failure.
        }
      }
      if (!mounted ||
          !identical(current, camera) ||
          ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      setState(() {
        photos.add(bytes);
        captureFailed = false;
      });
      if (photos.length == shotCount) {
        Navigator.pop(context, List<Uint8List>.unmodifiable(photos));
      }
    } catch (_) {
      if (mounted && identical(current, camera)) {
        setState(() => captureFailed = true);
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
            'Dá vuelta el billete y alumbrá el dorso de forma pareja. Encuadrá las cuatro esquinas y dejá a la vista el número de serie si está impreso de este lado.',
            'Turn the note over and light the back evenly. Frame all four corners and keep the serial number visible if it is printed on this side.',
          ),
          'detail' => say(
            'Ubicá la banda o el hilo de seguridad. Acercá el celular, centrá un tramo visible y esperá que enfoque. Si hay reflejos, cambiá apenas el ángulo.',
            'Find the security strip or thread. Move the phone closer, center a visible section and let it focus. Adjust the angle slightly if there is glare.',
          ),
          _ => say(
            'Sostené el billete entre el celular y una ventana o luz blanca difusa. Encuadrá las cuatro esquinas para que se vea la marca de agua. Evitá el sol directo.',
            'Hold the note between your phone and a window or diffuse white light. Frame all four corners so the watermark can be seen. Avoid direct sunlight.',
          ),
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
                              color: Colors.white,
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
                          if (captureFailed && !capturing)
                            Text(
                              say(
                                'No se pudo tomar la foto. Probá de nuevo.',
                                'Could not take the photo. Try again.',
                              ),
                              style: TextStyle(color: colors.primary),
                            ),
                          if (!capturing)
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
