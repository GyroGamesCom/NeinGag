import 'package:flutter/material.dart';

/// The NeinGag "Nope cat" logo, drawn as a vector so it stays sharp at any
/// size. The eyes, nose and mouth are cut out, so whatever is behind the logo
/// shows through them and it works on light and dark backgrounds.
///
/// Geometry matches design/app-icon/gen_icon_sources.py (1024 grid).
class CatLogo extends StatelessWidget {
  const CatLogo({super.key, this.size = 28, this.color = brandRed});

  /// Brand red used for the logo.
  static const brandRed = Color(0xFFE5312B);

  /// Height of the logo; the width follows the cat's proportions.
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'NeinGag',
      image: true,
      child: CustomPaint(
        size: Size(size * _CatPainter.box.width / _CatPainter.box.height, size),
        painter: _CatPainter(color),
      ),
    );
  }
}

class _CatPainter extends CustomPainter {
  _CatPainter(this.color);

  final Color color;

  /// The cat's bounds on the 1024 grid (ears included).
  static const box = Rect.fromLTRB(252, 222, 772, 780);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / box.height;
    canvas
      ..save()
      ..scale(scale)
      ..translate(-box.left, -box.top);

    canvas.saveLayer(box.inflate(2), Paint());
    final fill = Paint()..color = color;
    final earStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 56
      ..strokeJoin = StrokeJoin.round;
    for (final ear in [
      [const Offset(300, 470), const Offset(318, 250), const Offset(470, 360)],
      [const Offset(724, 470), const Offset(706, 250), const Offset(554, 360)],
    ]) {
      final path = Path()..addPolygon(ear, true);
      canvas
        ..drawPath(path, fill)
        ..drawPath(path, earStroke);
    }
    final head = Path()
      ..moveTo(512, 320)
      ..cubicTo(700, 320, 772, 420, 772, 560)
      ..cubicTo(772, 700, 668, 780, 512, 780)
      ..cubicTo(356, 780, 252, 700, 252, 560)
      ..cubicTo(252, 420, 324, 320, 512, 320)
      ..close();
    canvas.drawPath(head, fill);

    // Cut the face out of the head.
    final cut = Paint()..blendMode = BlendMode.clear;
    for (final cx in [414.0, 610.0]) {
      final eye = Path()
        ..moveTo(cx - 52, 548)
        ..lineTo(cx + 52, 548)
        ..arcToPoint(
          Offset(cx - 52, 548),
          radius: const Radius.circular(52),
          clockwise: true,
        )
        ..close();
      canvas.drawPath(eye, cut);
    }
    final nose = Path()
      ..moveTo(494, 622)
      ..lineTo(530, 622)
      ..quadraticBezierTo(536, 622, 532, 628)
      ..lineTo(516, 644)
      ..quadraticBezierTo(512, 648, 508, 644)
      ..lineTo(492, 628)
      ..quadraticBezierTo(488, 622, 494, 622)
      ..close();
    canvas.drawPath(nose, cut);
    final mouth = Path()
      ..moveTo(512, 646)
      ..lineTo(512, 664)
      ..moveTo(512, 664)
      ..quadraticBezierTo(496, 684, 476, 672)
      ..moveTo(512, 664)
      ..quadraticBezierTo(528, 684, 548, 672);
    canvas.drawPath(
      mouth,
      Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.stroke
        // A touch heavier than the icon so the mouth survives at app-bar size.
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(_CatPainter oldDelegate) => oldDelegate.color != color;
}
