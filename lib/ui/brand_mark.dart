import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Reelary's monoline play + map pin + open book mark, tinted with [color]
/// (or the ambient [IconTheme] / [ColorScheme.primary]).
class ReelaryMark extends StatelessWidget {
  final double size;
  final Color? color;

  const ReelaryMark({super.key, this.size = 24, this.color});

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _ReelaryMarkPainter(resolved)),
    );
  }
}

class _ReelaryMarkPainter extends CustomPainter {
  final Color color;
  _ReelaryMarkPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Rounded play triangle on the left, meeting the pin/book on the right.
    final play = Path()
      ..moveTo(w * 0.50, h * 0.36)
      ..lineTo(w * 0.23, h * 0.20)
      ..quadraticBezierTo(w * 0.16, h * 0.17, w * 0.16, h * 0.25)
      ..lineTo(w * 0.16, h * 0.72)
      ..quadraticBezierTo(w * 0.16, h * 0.81, w * 0.23, h * 0.77)
      ..lineTo(w * 0.50, h * 0.57);
    canvas.drawPath(play, paint);

    // Teardrop map pin on the top right.
    const px = 0.67;
    const py = 0.30;
    const pr = 0.17;
    final pin = Path()
      ..moveTo(w * px, h * 0.58)
      ..quadraticBezierTo(w * (px - pr * 1.1), h * 0.41, w * (px - pr), h * py)
      ..arcTo(
        Rect.fromCircle(center: Offset(w * px, h * py), radius: w * pr),
        math.pi,
        math.pi,
        false,
      )
      ..quadraticBezierTo(w * (px + pr * 1.1), h * 0.41, w * px, h * 0.58);
    canvas.drawPath(pin, paint);
    canvas.drawCircle(Offset(w * px, h * py), w * 0.068, paint);

    // Open book beneath the pin.
    final book = Path()
      ..moveTo(w * 0.67, h * 0.65)
      ..lineTo(w * 0.67, h * 0.85)
      ..moveTo(w * 0.49, h * 0.59)
      ..quadraticBezierTo(w * 0.58, h * 0.59, w * 0.67, h * 0.65)
      ..quadraticBezierTo(w * 0.76, h * 0.59, w * 0.85, h * 0.59)
      ..lineTo(w * 0.85, h * 0.80)
      ..quadraticBezierTo(w * 0.76, h * 0.80, w * 0.67, h * 0.85)
      ..quadraticBezierTo(w * 0.58, h * 0.80, w * 0.49, h * 0.80)
      ..close();
    canvas.drawPath(book, paint);
  }

  @override
  bool shouldRepaint(_ReelaryMarkPainter oldDelegate) => oldDelegate.color != color;
}
