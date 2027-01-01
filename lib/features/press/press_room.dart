import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Задник пресс-зала: тёмная студия с клубной спонсорской стеной, подиумом,
/// микрофоном, прожекторами, рядами журналистов и фотокамерами со вспышками.
/// Сцена всегда тёмная и контрастная — не зависит от светлой/тёмной темы,
/// чтобы силуэты и вспышки читались одинаково хорошо.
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
              ColoredBox(color: Colors.white.withValues(alpha: 0.24 * fade)),
              for (final align in const [
                Alignment(-0.82, -0.45),
                Alignment(0.86, -0.30),
                Alignment(-0.55, 0.60),
                Alignment(0.62, 0.68),
                Alignment(0.05, -0.72),
              ])
                Align(
                  alignment: align,
                  child: FractionallySizedBox(
                    widthFactor: 0.22,
                    heightFactor: 0.72,
                    child: CustomPaint(painter: _FlashBurstPainter(fade: fade)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _FlashBurstPainter extends CustomPainter {
  const _FlashBurstPainter({required this.fade});

  final double fade;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) * 0.5;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.95 * fade),
            const Color(0xFFFFF3C4).withValues(alpha: 0.65 * fade),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0, 0.28, 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    final ray = Paint()
      ..color = Colors.white.withValues(alpha: 0.85 * fade)
      ..strokeWidth = math.max(1.5, radius * 0.05)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4;
      final inner = radius * 0.18;
      final outer = radius * (i.isEven ? 0.92 : 0.62);
      canvas.drawLine(
        center + Offset(math.cos(angle), math.sin(angle)) * inner,
        center + Offset(math.cos(angle), math.sin(angle)) * outer,
        ray,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FlashBurstPainter oldDelegate) => oldDelegate.fade != fade;
}

class _PressRoomPainter extends CustomPainter {
  const _PressRoomPainter({
    required this.primary,
    required this.secondary,
    required this.monogram,
    required this.compact,
  });

  final Color primary;
  final Color secondary;
  final String monogram;
  final bool compact;

  static const Color _deepTop = Color(0xFF1B2433);
  static const Color _deepBottom = Color(0xFF070A0F);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final tall = h > w * 0.9;
    final full = Offset.zero & size;

    // Фон студии: всегда тёмный, с оттенком клубного цвета.
    final wallTop = Color.lerp(_deepTop, primary, 0.22)!;
    final wallBottom = Color.lerp(_deepBottom, primary, 0.08)!;
    canvas.drawRect(
      full,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [wallTop, wallBottom],
        ).createShader(full),
    );

    // Потолочная балка и прожекторы с яркими конусами света.
    final ceilingH = h * 0.09;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, ceilingH),
      Paint()..color = const Color(0xFF06090D).withValues(alpha: 0.85),
    );
    final spotCount = tall ? 3 : 4;
    for (var i = 0; i < spotCount; i++) {
      final x = spotCount == 1 ? w * 0.5 : w * (0.18 + i * (0.64 / (spotCount - 1)));
      final cone = Path()
        ..moveTo(x - w * 0.016, ceilingH)
        ..lineTo(x + w * 0.016, ceilingH)
        ..lineTo(x + w * 0.17, h)
        ..lineTo(x - w * 0.17, h)
        ..close();
      canvas.drawPath(
        cone,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFFFFE9B0).withValues(alpha: 0.22),
              primary.withValues(alpha: 0.10),
              Colors.transparent,
            ],
            stops: const [0, 0.42, 1],
          ).createShader(Rect.fromLTWH(x - w * 0.18, 0, w * 0.36, h)),
      );
      canvas.drawCircle(
        Offset(x, ceilingH),
        math.max(1.6, h * 0.020),
        Paint()..color = const Color(0xFFFFF6D6).withValues(alpha: 0.95),
      );
      canvas.drawCircle(
        Offset(x, ceilingH),
        math.max(3.2, h * 0.050),
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFE9B0).withValues(alpha: 0.45),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: Offset(x, ceilingH), radius: math.max(3.2, h * 0.050))),
      );
    }

    // Боковые клубные баннеры.
    final stripW = w * (tall ? 0.055 : 0.045);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, stripW, h),
      Paint()..color = primary.withValues(alpha: 0.62),
    );
    canvas.drawRect(
      Rect.fromLTWH(w - stripW, 0, stripW, h),
      Paint()..color = secondary.withValues(alpha: 0.62),
    );
    canvas.drawRect(
      Rect.fromLTWH(stripW, 0, 1.5, h),
      Paint()..color = Colors.white.withValues(alpha: 0.20),
    );
    canvas.drawRect(
      Rect.fromLTWH(w - stripW - 1.5, 0, 1.5, h),
      Paint()..color = Colors.white.withValues(alpha: 0.20),
    );

    // Спонсорская стена за подиумом.
    final wallRect = tall
        ? Rect.fromLTWH(w * 0.09, h * 0.13, w * 0.82, h * 0.40)
        : Rect.fromLTWH(w * 0.22, h * 0.10, w * 0.56, h * 0.63);
    final wallRadius = math.min(10.0, math.min(wallRect.width, wallRect.height) * 0.10);
    final wallRRect = RRect.fromRectAndRadius(wallRect, Radius.circular(wallRadius));
    canvas.drawRRect(
      wallRRect,
      Paint()
        ..color = Color.lerp(const Color(0xFF2A3647), primary, 0.24)!.withValues(alpha: 0.94),
    );
    canvas.drawRRect(
      wallRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: 0.24),
    );
    final cols = tall ? 4 : 6;
    final rows = tall ? 3 : 2;
    final pad = wallRect.width * (tall ? 0.028 : 0.018);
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
          RRect.fromRectAndRadius(rect, Radius.circular(math.min(5, cellH * 0.22))),
          Paint()..color = tint.withValues(alpha: (r + c).isEven ? 0.42 : 0.34),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(math.min(5, cellH * 0.22))),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = Colors.white.withValues(alpha: 0.16),
        );
        _paintText(
          canvas,
          label,
          rect.center,
          math.max(6.5, math.min(cellH * 0.40, 12.0)),
          Colors.white.withValues(alpha: 0.88),
        );
      }
    }

    // Пол.
    final floorTop = tall ? h * 0.78 : h * 0.82;
    canvas.drawRect(
      Rect.fromLTWH(0, floorTop, w, h - floorTop),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF141C27),
            const Color(0xFF05070A),
          ],
        ).createShader(Rect.fromLTWH(0, floorTop, w, h - floorTop)),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, floorTop, w, 1.2),
      Paint()..color = Colors.white.withValues(alpha: 0.16),
    );

    // Подиум с эмблемой клуба.
    final podTop = tall ? h * 0.60 : h * 0.64;
    final topHalf = tall ? 0.105 : 0.082;
    final bottomHalf = tall ? 0.16 : 0.115;
    final podium = Path()
      ..moveTo(w * (0.5 - topHalf), podTop)
      ..lineTo(w * (0.5 + topHalf), podTop)
      ..lineTo(w * (0.5 + bottomHalf), h)
      ..lineTo(w * (0.5 - bottomHalf), h)
      ..close();
    canvas.drawPath(
      podium,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(const Color(0xFF31405A), primary, 0.45)!,
            const Color(0xFF0C1119),
          ],
        ).createShader(Rect.fromLTWH(w * 0.34, podTop, w * 0.32, h - podTop)),
    );
    canvas.drawPath(
      podium,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.24),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * (0.5 - topHalf - 0.02), podTop - h * 0.022, w * (topHalf * 2 + 0.04), h * 0.040),
        const Radius.circular(3),
      ),
      Paint()..color = Color.lerp(const Color(0xFFD9E4F5), primary, 0.22)!,
    );

    final emblemCenter = Offset(w * 0.5, podTop + (h - podTop) * 0.46);
    final emblemR = math.max(7.0, math.min(w, h) * (tall ? 0.095 : 0.10));
    canvas.drawCircle(
      emblemCenter,
      emblemR,
      Paint()..color = primary.withValues(alpha: 0.98),
    );
    canvas.drawCircle(
      emblemCenter,
      emblemR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.white.withValues(alpha: 0.72),
    );
    _paintText(
      canvas,
      _initial(monogram),
      emblemCenter,
      math.max(8.0, emblemR * 0.92),
      AppColors.onAccent,
    );

    // Микрофон на стойке.
    final micX = w * 0.5;
    final micTop = podTop - h * (tall ? 0.15 : 0.17);
    canvas.drawLine(
      Offset(micX, micTop),
      Offset(micX, podTop - h * 0.022),
      Paint()
        ..color = const Color(0xFFDCE6F5).withValues(alpha: 0.90)
        ..strokeWidth = math.max(1.4, h * 0.010),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(micX - h * 0.019, micTop - h * 0.07, h * 0.038, h * 0.085),
        Radius.circular(h * 0.022),
      ),
      Paint()..color = const Color(0xFFF2F7FF).withValues(alpha: 0.95),
    );

    // Силуэты журналистов и фотокамеры на переднем плане.
    if (tall) {
      _paintTallAudience(canvas, w, h, floorTop, primary);
    } else {
      _paintWideAudience(canvas, w, h, floorTop, primary);
    }
  }

  void _paintWideAudience(Canvas canvas, double w, double h, double floorTop, Color accent) {
    final count = compact ? 2 : 3;
    for (final side in const [-1, 1]) {
      for (var i = 0; i < count; i++) {
        final fx = side < 0 ? 0.075 + i * 0.055 : 0.925 - i * 0.055;
        final cx = w * fx;
        final headR = h * (0.085 + (i.isEven ? 0.018 : 0.0));
        final cy = floorTop - headR * 0.15 - i * h * 0.015;
        _paintFigure(canvas, Offset(cx, cy), headR, accent, camera: i == 0, cameraSide: side, h: h);
        if (i == 0) {
          _paintFlash(canvas, Offset(cx + side * headR * 1.9, cy - headR * 0.55), headR * 1.25);
        }
      }
    }
  }

  void _paintTallAudience(Canvas canvas, double w, double h, double floorTop, Color accent) {
    // Задний ряд слушателей.
    for (var i = 0; i < 5; i++) {
      final cx = w * (0.18 + i * 0.16);
      final headR = w * 0.036;
      final cy = floorTop - h * 0.11;
      _paintFigure(canvas, Offset(cx, cy), headR, accent, camera: false, cameraSide: 0, h: h);
    }
    // Передний ряд с камерами и вспышками по краям, чтобы не закрывать подиум.
    final foreground = [
      (x: 0.11, r: 0.050, cam: true, side: -1),
      (x: 0.29, r: 0.044, cam: false, side: -1),
      (x: 0.71, r: 0.044, cam: false, side: 1),
      (x: 0.89, r: 0.050, cam: true, side: 1),
    ];
    for (final item in foreground) {
      final cx = w * item.x;
      final headR = w * item.r;
      final cy = floorTop + h * 0.035;
      _paintFigure(
        canvas,
        Offset(cx, cy),
        headR,
        accent,
        camera: item.cam,
        cameraSide: item.side,
        h: h,
      );
      if (item.cam) {
        _paintFlash(
          canvas,
          Offset(cx + item.side * headR * 1.75, cy - headR * 0.45),
          headR * 1.35,
        );
      }
    }
  }

  void _paintFigure(
    Canvas canvas,
    Offset headCenter,
    double headR,
    Color accent, {
    required bool camera,
    required int cameraSide,
    required double h,
  }) {
    final silhouette = Paint()..color = const Color(0xFF04070C).withValues(alpha: 0.95);
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, headR * 0.12)
      ..color = Color.lerp(accent, Colors.white, 0.45)!.withValues(alpha: 0.45);
    // Плечи и корпус.
    final shoulderRect = Rect.fromCenter(
      center: Offset(headCenter.dx, headCenter.dy + headR * 2.15),
      width: headR * 4.0,
      height: headR * 3.3,
    );
    final shoulders = RRect.fromRectAndRadius(shoulderRect, Radius.circular(headR * 1.35));
    canvas.drawRRect(shoulders, silhouette);
    canvas.drawRRect(shoulders, rim);
    // Голова.
    canvas.drawCircle(headCenter, headR, silhouette);
    canvas.drawCircle(headCenter, headR, rim);
    // Камера с объективом.
    if (camera) {
      final camCenter = Offset(
        headCenter.dx + cameraSide * headR * 1.25,
        headCenter.dy - headR * 0.10,
      );
      final camRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: camCenter, width: headR * 2.0, height: headR * 1.28),
        Radius.circular(headR * 0.22),
      );
      canvas.drawRRect(camRect, Paint()..color = const Color(0xFF1F2A3A));
      canvas.drawRRect(
        camRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = Colors.white.withValues(alpha: 0.38),
      );
      final lens = Offset(
        camCenter.dx + cameraSide * headR * 0.48,
        camCenter.dy,
      );
      canvas.drawCircle(lens, headR * 0.38, Paint()..color = const Color(0xFF080C12));
      canvas.drawCircle(
        lens,
        headR * 0.38,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = Colors.white.withValues(alpha: 0.55),
      );
    }
  }

  void _paintFlash(Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(
      center,
      radius * 1.6,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFF6D6).withValues(alpha: 0.85),
            const Color(0xFFFFE8A8).withValues(alpha: 0.30),
            Colors.transparent,
          ],
          stops: const [0, 0.35, 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 1.6)),
    );
    final ray = Paint()
      ..color = const Color(0xFFFFFBEA).withValues(alpha: 0.92)
      ..strokeWidth = math.max(1.2, radius * 0.10)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4;
      final inner = radius * 0.14;
      final outer = radius * (i.isEven ? 1.0 : 0.66);
      canvas.drawLine(
        center + Offset(math.cos(angle), math.sin(angle)) * inner,
        center + Offset(math.cos(angle), math.sin(angle)) * outer,
        ray,
      );
    }
    canvas.drawCircle(center, radius * 0.17, Paint()..color = Colors.white);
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
      oldDelegate.compact != compact;
}
