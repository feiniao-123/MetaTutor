import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class Track extends CustomPainter {
  const Track();
  @override
  void paint(Canvas c, Size size) {
    final s = math.min(size.width / 420, size.height / 240);
    c.translate(size.width - 420 * s, (size.height - 240 * s) / 2);
    c.scale(s);
    final p = Paint()..strokeCap = StrokeCap.round;
    void line(Offset a, Offset b, int color, [double width = 1]) {
      c.drawLine(
        a,
        b,
        p
          ..color = Color(color)
          ..strokeWidth = width
          ..style = PaintingStyle.stroke,
      );
    }

    void circle(Offset a, double r, int color, [double w = 0]) {
      c.drawCircle(
        a,
        r,
        p
          ..color = Color(color)
          ..style = w == 0 ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = w,
      );
    }

    for (int i = 0; i < 30; i++) {
      final x = i * 28.0 - 200;
      line(Offset(x, 0), Offset(x + 160, 240), 0x146cdac9);
      line(Offset(x, 0), Offset(x - 360, 240), 0x146cdac9);
    }
    const center = Offset(244, 115);
    for (final r in [62.0, 85.0, 108.0]) {
      circle(center, r, 0x4164dfce, 1);
    }
    for (int i = 0; i < 60; i++) {
      final v = Offset.fromDirection(math.pi * i / 30);
      line(center + v * 104, center + v * (i % 5 == 0 ? 113 : 107), 0x6969dfd5);
    }
    final path = Path()
      ..moveTo(14, 256)
      ..cubicTo(60, 134, 158, 209, 244, 115)
      ..cubicTo(314, 38, 332, 96, 435, -5);
    for (final m in path.computeMetrics()) {
      for (double i = 0; i < m.length; i += 10) {
        c.drawPath(
          m.extractPath(i, i + 4),
          p
            ..style = PaintingStyle.stroke
            ..color = const Color(0xff82f7dc)
            ..strokeWidth = 2,
        );
      }
      for (final t in [.21, .34, .78, .9]) {
        final v = m.getTangentForOffset(m.length * t)!.position;
        circle(v, 10, 0x3363fce7);
        circle(v, 4, 0xffb9fff0);
      }
    }
    c.translate(center.dx, center.dy);
    c.rotate(.75);
    c.drawPath(
      Path()
        ..moveTo(0, -36)
        ..lineTo(-90, -160)
        ..lineTo(90, -160)
        ..close(),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0x996bffe5), Color(0x006bffe5)],
        ).createShader(const Rect.fromLTWH(-90, -160, 180, 124)),
    );
    void box(
      double x,
      double y,
      double w,
      double h,
      int color, [
      double radius = 5,
    ]) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          Radius.circular(radius),
        ),
        Paint()..color = Color(color),
      );
    }

    box(-31, -41, 69, 99, 0x55031821, 16);
    for (final x in [-38.0, 24.0]) {
      for (final y in [-39.0, 14.0]) {
        box(x, y, 14, 28, 0xff061e2b, 4);
        for (int j = 0; j < 5; j++) {
          line(
            Offset(x + 3, y + 5 + j * 4),
            Offset(x + 11, y + 5 + j * 4),
            0xff456275,
            2,
          );
        }
      }
    }
    box(-27, -48, 54, 96, 0xff86cdc9, 12);
    box(-27, -48, 54, 91, 0xffeafffb, 12);
    box(-23, -39, 46, 26, 0xff0c4152, 8);
    box(-18, -34, 36, 14, 0xff216779, 4);
    for (final x in [-18.0, 8.0]) {
      box(x, -47, 10, 4, 0xff57ffd4);
      box(x, 37, 10, 4, 0xffffa568);
    }
    box(-23, -9, 46, 40, 0xffb1ebe0, 7);
    circle(const Offset(0, 10), 17, 0xff236079);
    circle(const Offset(0, 8), 14, 0xff0a3443);
    circle(const Offset(0, 8), 9, 0xff54edce, 2);
    circle(const Offset(0, 8), 3, 0xffa9fff5);
  }

  @override
  bool shouldRepaint(Track oldDelegate) => false;
}
