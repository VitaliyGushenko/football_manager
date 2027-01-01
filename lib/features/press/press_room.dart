import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Задник пресс-зала: стена спонсоров, подиум с микрофоном, прожекторы,
/// силуэты журналистов и камер. Статичная отрисовка без размытия — анимации
/// (вспышки камер, смена вопроса) живут на уровне диалога.
class PressRoomBackdrop extends StatelessWidget {
  const PressRoomBackdrop({
    super.key,
    required this.primary,
    required this.secondary,
    required this.monogram,
    this.compact = false,
  });

  final Color primary;
  final Color secondary;
  final String monogram;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _PressRoomPainter(
          primary: primary,
          secondary: secondary,
          monogram: monogram,
          isLight: AppColors.isLight,
          compact: compact,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Вспышки фотокамер при смене вопроса или ответе. Конечная анимация:
/// управляется переданным [animation] (0..1), не запускает бесконечных кадров.
class PressRoomFlash extends StatelessWidget {
  const PressRoomFlash({super.key, required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = animation.value;
          if (t <= 0 || t >= 1) return const SizedBox.shrink();
          final fade = (1 - t) * (1 - t);
          return Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: Colors.white.withValues(alpha: 0.26 * fade)),
              for (final align in const [
                Alignment(-0.78, -0.35),
                Alignment(0.82, -0.45),
                Alignment(-0.48, 0.55),
                Alignment(0.58, 0.62),
              ])
                Align(
                  alignment: align,
                  child: FractionallySizedBox(
                    widthFactor: 0.16,
                    heightFactor: 0.52,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            Colors.white.withValues(alpha: 0.85 * fade),
                            Colors.white.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PressRoomPainter extends CustomPainter {
  const _PressRoomPainter({
    required this.primary,
    required this.secondary,
    required this.monogram,
    required this.isLight,
    required this.compact,
  });

  final Color primary;
  final Color secondary;
  final String monogram;
  final bool isLight;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final full = Offset.zero & size;

    // Стена зала: мягкий градиент с оттенком клубного цвета.
    final wallTop = Color.lerp(AppColors.surface, primary, isLight ? 0.10 : 0.16)!;
    final wallBottom = Color.lerp(AppColors.bg, Colors.black, isLight ? 0.02 : 0.22)!;
    canvas.drawRect(
      full,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [wallTop, wallBottom],
        ).createShader(full),
    );

    // Потолочная балка и прожекторы с конусами света.
    final ceilingH = h * 0.09;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, ceilingH),
      Paint()..color = Color.lerp(Colors.black, primary, 0.10)!.withValues(alpha: isLight ? 0.25 : 0.55),
    );
    for (var i = 0; i < 4; i++) {
      final x = w * (0.14 + i * 0.24);
      final cone = Path()
        ..moveTo(x - w * 0.012, ceilingH)
        ..lineTo(x + w * 0.012, ceilingH)
        ..lineTo(x + w * 0.13, h)
        ..lineTo(x - w * 0.13, h)
        ..close();
      canvas.drawPath(
        cone,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.accent.withValues(alpha: isLight ? 0.12 : 0.17),
              AppColors.accent.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTWH(x - w * 0.14, 0, w * 0.28, h)),
      );
      canvas.drawCircle(
        Offset(x, ceilingH),
        math.max(1.4, h * 0.022),
        Paint()..color = Color.lerp(Colors.white, AppColors.accent, 0.3)!.withValues(alpha: 0.85),
      );
    }

    // Боковые баннеры в клубных цветах.
    final stripW = w * 0.055;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, stripW, h),
      Paint()..color = primary.withValues(alpha: isLight ? 0.20 : 0.28),
    );
    canvas.drawRect(
      Rect.fromLTWH(w - stripW, 0, stripW, h),
      Paint()..color = secondary.withValues(alpha: isLight ? 0.20 : 0.28),
    );

    // Спресс-стена (sponsor wall) за подиумом.
    final wallRect = Rect.fromLTWH(w * 0.17, h * 0.10, w * 0.66, h * 0.72);
    final wallRRect = RRect.fromRectAndRadius(wallRect, Radius.circular(math.min(8, h * 0.08)));
    canvas.drawRRect(
      wallRRect,
      Paint()
        ..color = Color.lerp(AppColors.surfaceHigh, primary, isLight ? 0.10 : 0.16)!
            .withValues(alpha: 0.92),
    );
    canvas.drawRRect(
      wallRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = AppColors.accent.withValues(alpha: 0.28),
    );
    const cols = 6;
    const rows = 2;
    final pad = wallRect.width * 0.02;
    final cellW = (wallRect.width - pad * (cols + 1)) / cols;
    final cellH = (wallRect.height - pad * (rows + 1)) / rows;
    final label = monogram.isNotEmpty ? monogram : 'PRESS';
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final rect = Rect.fromLTWH(
          wallRect.left + pad + c * (cellW + pad),
          wallRect.top + pad + r * (cellH + pad),
          cellW,
          cellH,
        );
        final tint = (r + c).isEven ? primary : secondary;
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(math.min(4, cellH * 0.2))),
          Paint()..color = tint.withValues(alpha: isLight ? 0.18 : 0.24),
        );
        _paintText(
          canvas,
          label,
          rect.center,
          math.max(6.0, math.min(cellH * 0.36, 11.0)),
          AppColors.text.withValues(alpha: 0.55),
        );
      }
    }

    // Пол.
    final floorTop = h * 0.82;
    canvas.drawRect(
      Rect.fromLTWH(0, floorTop, w, h - floorTop),
      Paint()..color = Color.lerp(AppColors.bg, Colors.black, isLight ? 0.08 : 0.35)!,
    );

    // Подиум.
    final podTop = h * 0.66;
    final podium = Path()
      ..moveTo(w * 0.435, podTop)
      ..lineTo(w * 0.565, podTop)
      ..lineTo(w * 0.60, h)
      ..lineTo(w * 0.40, h)
      ..close();
    canvas.drawPath(
      podium,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(AppColors.surfaceHigh, primary, isLight ? 0.24 : 0.30)!,
            Color.lerp(AppColors.surface, Colors.black, 0.28)!,
          ],
        ).createShader(Rect.fromLTWH(w * 0.40, podTop, w * 0.20, h - podTop)),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.42, podTop - h * 0.018, w * 0.16, h * 0.036),
        const Radius.circular(3),
      ),
      Paint()..color = Color.lerp(AppColors.surface, Colors.white, isLight ? 0.55 : 0.22)!,
    );

    // Эмблема клуба на подиуме.
    final emblemCenter = Offset(w * 0.5, h * 0.86);
    final emblemR = math.max(5.0, h * 0.11);
    canvas.drawCircle(emblemCenter, emblemR, Paint()..color = primary.withValues(alpha: 0.95));
    canvas.drawCircle(
      emblemCenter,
      emblemR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AppColors.accent.withValues(alpha: 0.6),
    );
    _paintText(
      canvas,
      _initial(monogram),
      emblemCenter,
      math.max(7.0, emblemR * 0.9),
      AppColors.onAccent,
    );

    // Микрофон на стойке.
    final micX = w * 0.5;
    final micTop = podTop - h * 0.17;
    canvas.drawLine(
      Offset(micX, micTop),
      Offset(micX, podTop - h * 0.02),
      Paint()
        ..color = AppColors.text.withValues(alpha: 0.75)
        ..strokeWidth = math.max(1, h * 0.012),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(micX - h * 0.018, micTop - h * 0.06, h * 0.036, h * 0.075),
        Radius.circular(h * 0.02),
      ),
      Paint()..color = Color.lerp(AppColors.text, AppColors.accent, 0.25)!.withValues(alpha: 0.9),
    );

    // Силуэты журналистов и камер на переднем плане.
    final silhouette = Paint()..color = Colors.black.withValues(alpha: isLight ? 0.14 : 0.28);
    final camera = Paint()..color = AppColors.accent.withValues(alpha: isLight ? 0.20 : 0.18);
    final count = compact ? 2 : 3;
    for (final side in const [-1, 1]) {
      for (var i = 0; i < count; i++) {
        final fx = side < 0 ? 0.055 + i * 0.052 : 0.945 - i * 0.052;
        final cx = w * fx;
        final headR = h * (0.075 + (i.isEven ? 0.01 : 0.0));
        final cy = h * (0.80 - i * 0.03);
        canvas.drawCircle(Offset(cx, cy), headR, silhouette);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - headR * 1.7, cy + headR * 0.8, headR * 3.4, h * 0.30),
            Radius.circular(headR),
          ),
          silhouette,
        );
        if (i == 0) {
          final camLeft = side < 0 ? cx + headR * 0.7 : cx - headR * 2.0;
          final camRect = RRect.fromRectAndRadius(
            Rect.fromLTWH(camLeft, cy - headR * 0.3, headR * 1.8, headR * 1.2),
            const Radius.circular(2),
          );
          canvas.drawRRect(camRect, camera);
          canvas.drawCircle(
            camRect.center,
            headR * 0.32,
            Paint()..color = (isLight ? Colors.black : Colors.white).withValues(alpha: 0.25),
          );
        }
      }
    }
  }

  String _initial(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 'P';
    return trimmed.substring(0, 1).toUpperCase();
  }

  void _paintText(Canvas canvas, String text, Offset center, double fontSize, Color color) {
    if (text.isEmpty) return;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: AppTypography.bodyFamily,
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.3,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(canvas, Offset(center.dx - painter.width / 2, center.dy - painter.height / 2));
  }

  @override
  bool shouldRepaint(covariant _PressRoomPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.monogram != monogram ||
      oldDelegate.isLight != isLight ||
      oldDelegate.compact != compact;
}
