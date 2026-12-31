import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../motion.dart';
import '../../theme.dart';

/// Живой задник стадиона для главного меню.
///
/// Слои (небо/свет, трибуны, прожекторы, поле, частицы) сдвигаются с разной
/// амплитудой от положения пальца/курсора. Никаких бесконечных анимаций:
/// движение полностью управляется жестом и отключается при `reduceMotion`.
class StadiumParallax extends StatelessWidget {
  const StadiumParallax({
    super.key,
    required this.parallax,
    this.accent,
    this.intensity = 1.0,
  });

  /// Нормализованное смещение от центра экрана: x/y в диапазоне -1..1.
  final Offset parallax;
  final Color? accent;
  final double intensity;

  @override
  Widget build(BuildContext context) {
    final reduce = MotionScope.reduceMotionOf(context);
    final offset = reduce ? Offset.zero : Offset(parallax.dx.clamp(-1.0, 1.0), parallax.dy.clamp(-1.0, 1.0));
    final tint = accent ?? AppColors.accent;
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _StadiumScenePainter(
            parallax: offset,
            accent: tint,
            isLight: AppColors.isLight,
            intensity: intensity,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _StadiumScenePainter extends CustomPainter {
  const _StadiumScenePainter({
    required this.parallax,
    required this.accent,
    required this.isLight,
    required this.intensity,
  });

  final Offset parallax;
  final Color accent;
  final bool isLight;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final px = parallax.dx;
    final py = parallax.dy;

    // Слой 1 (глубина 0.2): ночное небо и общий градиент.
    canvas.save();
    canvas.translate(px * 8, py * 4);
    final sky = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(AppColors.bg, accent, isLight ? 0.10 : 0.14)!,
          AppColors.bg.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(-20, -10, w + 40, h * 0.7));
    canvas.drawRect(Rect.fromLTWH(-20, -10, w + 40, h * 0.7), sky);
    canvas.restore();

    // Слой 2 (глубина 0.5): силуэт трибун.
    canvas.save();
    canvas.translate(px * 22, py * 8);
    final horizon = h * 0.66;
    final standPaint = Paint()
      ..color = (isLight ? Colors.black : Colors.white).withValues(alpha: (isLight ? 0.05 : 0.035) * intensity);
    final stands = Path()
      ..moveTo(-30, horizon)
      ..lineTo(w * 0.1 - 30, horizon - h * 0.12)
      ..quadraticBezierTo(w * 0.5 - 30, horizon - h * 0.19, w * 0.9 - 30, horizon - h * 0.12)
      ..lineTo(w + 30, horizon)
      ..close();
    canvas.drawPath(stands, standPaint);
    // Ряды кресел.
    final rowPaint = Paint()
      ..color = accent.withValues(alpha: (isLight ? 0.04 : 0.06) * intensity)
      ..strokeWidth = 1;
    for (var i = 1; i <= 4; i++) {
      final y = horizon - h * 0.02 - i * h * 0.022;
      canvas.drawLine(Offset(w * 0.08, y), Offset(w * 0.92, y), rowPaint);
    }
    canvas.restore();

    // Слой 3 (глубина 1.0): прожекторы и световые лучи.
    canvas.save();
    canvas.translate(px * 44, py * 16);
    final beam = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accent.withValues(alpha: (isLight ? 0.09 : 0.13) * intensity),
          accent.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, horizon + h * 0.1));
    for (var i = 0; i < 3; i++) {
      final originX = w * (0.18 + i * 0.32);
      final lean = (i - 1) * w * 0.10 + px * 10;
      final path = Path()
        ..moveTo(originX - 2, 0)
        ..lineTo(originX + 2, 0)
        ..lineTo(originX + lean + w * 0.18, horizon + h * 0.12)
        ..lineTo(originX + lean - w * 0.18, horizon + h * 0.12)
        ..close();
      canvas.drawPath(path, beam);
    }
    canvas.restore();

    // Слой 4 (глубина 0.8): линии поля.
    canvas.save();
    canvas.translate(px * 34, py * 6);
    final line = Paint()
      ..color = accent.withValues(alpha: (isLight ? 0.045 : 0.07) * intensity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    final centerY = horizon + (h - horizon) * 0.42;
    final fieldW = math.min(w * 1.25, 1100.0);
    final fieldH = math.max(h - horizon, 120.0) * 0.95;
    final rect = Rect.fromCenter(center: Offset(w / 2, centerY), width: fieldW, height: fieldH);
    canvas.drawRect(rect, line);
    canvas.drawLine(Offset(rect.left, centerY), Offset(rect.right, centerY), line);
    canvas.drawCircle(Offset(w / 2, centerY), fieldW * 0.11, line);
    canvas.drawRect(
      Rect.fromCenter(center: Offset(rect.left + fieldW * 0.10, centerY), width: fieldW * 0.2, height: fieldH * 0.55),
      line,
    );
    canvas.drawRect(
      Rect.fromCenter(center: Offset(rect.right - fieldW * 0.10, centerY), width: fieldW * 0.2, height: fieldH * 0.55),
      line,
    );
    canvas.restore();

    // Слой 5 (глубина 1.2): детерминированные частицы (искры/пыль).
    canvas.save();
    canvas.translate(px * 54, py * 22);
    for (var i = 0; i < 14; i++) {
      final fx = ((i * 47 + 13) % 100) / 100 * w;
      final fy = ((i * 29 + 7) % 55) / 100 * h;
      final radius = 0.8 + (i % 3) * 0.5;
      final alpha = (isLight ? 0.05 : 0.10) * (0.5 + (i % 4) * 0.15) * intensity;
      canvas.drawCircle(Offset(fx, fy), radius, Paint()..color = accent.withValues(alpha: alpha));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StadiumScenePainter old) =>
      old.parallax != parallax ||
      old.accent != accent ||
      old.isLight != isLight ||
      old.intensity != intensity;
}
