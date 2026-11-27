import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Fine guilloche lines carry the selected design's currency-engraving motif.
class SecurityLinesPainter extends CustomPainter {
  const SecurityLinesPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final paint = Paint()
      ..color = const Color(0xff83d15c).withValues(alpha: .075)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .6;
    for (var line = 0; line < 34; line++) {
      final path = Path();
      for (var x = 0.0; x < size.width + 1; x += 4) {
        final y =
            100 +
            line * 4 +
            math.sin(x / size.width * 4 + line * .1) * (24 + line * 1.2);
        x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SecurityLinesPainter oldDelegate) => false;
}
