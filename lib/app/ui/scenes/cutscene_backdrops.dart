import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Фоны для кат-сцен: рисуются кодом (без ассетов), 2–4 слоя параллакса.
enum CutsceneBackdrop {
  stadiumNight,
  pitchDay,
  tunnel,
  boardroom,
  medical,
  podium,
  desk,
  terrace,
  lockerRoom,
  cityNight,
  trainingMorning,
}

class CutsceneBackdropView extends StatelessWidget {
  const CutsceneBackdropView({
    super.key,
    required this.backdrop,
    required this.primary,
    required this.secondary,
    this.accent,
    this.progress = 0,
  });

  final CutsceneBackdrop backdrop;
  final Color primary;
  final Color secondary;
  final Color? accent;

  /// Прогресс шота 0..1 — двигает слои параллакса.
  final double progress;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _CutsceneBackdropPainter(
          backdrop: backdrop,
          primary: primary,
          secondary: secondary,
          accent: accent ?? const Color(0xFFFFC857),
          progress: progress.clamp(0.0, 1.0),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _CutsceneBackdropPainter extends CustomPainter {
  _CutsceneBackdropPainter({
    required this.backdrop,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.progress,
  });

  final CutsceneBackdrop backdrop;
  final Color primary;
  final Color secondary;
  final Color accent;
  final double progress;

  static const Color _nightTop = Color(0xFF070B16);
  static const Color _nightBottom = Color(0xFF131A2B);
  static const Color _grassDark = Color(0xFF14431F);
  static const Color _grassLight = Color(0xFF1E5E2B);

  @override
  void paint(Canvas canvas, Size size) {
    final shift = progress * 10;
    switch (backdrop) {
      case CutsceneBackdrop.stadiumNight:
        _paintStadiumNight(canvas, size, shift);
      case CutsceneBackdrop.pitchDay:
        _paintPitchDay(canvas, size, shift);
      case CutsceneBackdrop.tunnel:
        _paintTunnel(canvas, size, shift);
      case CutsceneBackdrop.boardroom:
        _paintBoardroom(canvas, size, shift);
      case CutsceneBackdrop.medical:
        _paintMedical(canvas, size, shift);
      case CutsceneBackdrop.podium:
        _paintPodium(canvas, size, shift);
      case CutsceneBackdrop.desk:
        _paintDesk(canvas, size, shift);
      case CutsceneBackdrop.terrace:
        _paintTerrace(canvas, size, shift);
      case CutsceneBackdrop.lockerRoom:
        _paintLockerRoom(canvas, size, shift);
      case CutsceneBackdrop.cityNight:
        _paintCityNight(canvas, size, shift);
      case CutsceneBackdrop.trainingMorning:
        _paintTrainingMorning(canvas, size, shift);
    }
    _paintVignette(canvas, size);
  }

  void _fillGradient(Canvas canvas, Rect rect, List<Color> colors, {Alignment begin = Alignment.topCenter, Alignment end = Alignment.bottomCenter}) {
    final paint = Paint()
      ..shader = LinearGradient(begin: begin, end: end, colors: colors).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  void _paintVignette(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = RadialGradient(
        radius: 0.9,
        colors: [Colors.transparent, Colors.black.withValues(alpha: 0.55)],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  void _floodlight(Canvas canvas, Offset origin, double height, double spread, Color color, double alpha) {
    final path = Path()
      ..moveTo(origin.dx - 6, origin.dy)
      ..lineTo(origin.dx + 6, origin.dy)
      ..lineTo(origin.dx + spread, origin.dy + height)
      ..lineTo(origin.dx - spread, origin.dy + height)
      ..close();
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
      ).createShader(Rect.fromLTWH(origin.dx - spread, origin.dy, spread * 2, height));
    canvas.drawPath(path, paint);
    canvas.drawCircle(origin, 5, Paint()..color = color.withValues(alpha: 0.9));
  }

  void _paintStadiumNight(Canvas canvas, Size size, double shift) {
    final rect = Offset.zero & size;
    _fillGradient(canvas, rect, const [_nightTop, _nightBottom]);
    // Прожекторы.
    final beamColor = Color.lerp(primary, Colors.white, 0.55)!;
    for (var i = 0; i < 4; i++) {
      final x = size.width * (0.12 + i * 0.25);
      _floodlight(canvas, Offset(x + shift * (i.isEven ? 1 : -1) * 0.4, size.height * 0.06), size.height * 0.75, size.width * 0.085, beamColor, 0.16);
    }
    // Трибуны.
    final standTop = size.height * 0.40;
    final stands = Path()
      ..moveTo(0, standTop + 18)
      ..lineTo(size.width * 0.5, standTop - 10)
      ..lineTo(size.width, standTop + 18)
      ..lineTo(size.width, size.height * 0.72)
      ..lineTo(0, size.height * 0.72)
      ..close();
    canvas.drawPath(stands, Paint()..color = const Color(0xFF0D1322));
    final dotPaint = Paint()..color = primary.withValues(alpha: 0.55);
    final rnd = math.Random(7);
    for (var i = 0; i < 90; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = standTop + 22 + rnd.nextDouble() * (size.height * 0.24);
      canvas.drawCircle(Offset(x, y), 1.2 + rnd.nextDouble() * 0.8, dotPaint);
    }
    // Поле.
    final field = Path()
      ..moveTo(-size.width * 0.08, size.height * 0.72)
      ..lineTo(size.width * 1.08, size.height * 0.72)
      ..lineTo(size.width * 1.12, size.height)
      ..lineTo(-size.width * 0.12, size.height)
      ..close();
    canvas.save();
    canvas.clipPath(field);
    _fillGradient(canvas, Rect.fromLTWH(0, size.height * 0.72, size.width, size.height * 0.28), const [_grassDark, _grassLight]);
    final stripe = Paint()..color = Colors.white.withValues(alpha: 0.035);
    for (var i = 0; i < 8; i++) {
      final left = size.width * (i / 8) + shift * 0.6;
      canvas.drawRect(Rect.fromLTWH(left, size.height * 0.72, size.width / 16, size.height * 0.3), stripe);
    }
    canvas.restore();
  }

  void _paintPitchDay(Canvas canvas, Size size, double shift) {
    final rect = Offset.zero & size;
    _fillGradient(canvas, rect, const [Color(0xFF8FC7F5), Color(0xFFDCEFFB), Color(0xFFEAF6E4)]);
    // Солнце.
    canvas.drawCircle(Offset(size.width * 0.82 + shift * 0.3, size.height * 0.16), size.shortestSide * 0.09, Paint()..color = const Color(0xFFFFF3B0).withValues(alpha: 0.85));
    // Трибуны вдали.
    final standTop = size.height * 0.40;
    final stands = Path()
      ..moveTo(0, standTop + 10)
      ..lineTo(size.width * 0.5, standTop - 16)
      ..lineTo(size.width, standTop + 10)
      ..lineTo(size.width, size.height * 0.62)
      ..lineTo(0, size.height * 0.62)
      ..close();
    canvas.drawPath(stands, Paint()..color = Color.lerp(primary, const Color(0xFF1B2433), 0.45)!);
    final stripe = Paint()..color = Color.lerp(secondary, Colors.white, 0.4)!.withValues(alpha: 0.22);
    for (var i = 0; i < 8; i++) {
      final y = standTop + 4 + i * 7.0;
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1.4), stripe);
    }
    // Поле.
    final fieldTop = size.height * 0.62;
    _fillGradient(canvas, Rect.fromLTWH(0, fieldTop, size.width, size.height - fieldTop), const [_grassLight, _grassDark]);
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final center = Offset(size.width * 0.5, size.height * 0.84);
    canvas.drawOval(Rect.fromCenter(center: center, width: size.width * 0.32, height: size.height * 0.2), linePaint);
    canvas.drawLine(Offset(0, size.height * 0.73), Offset(size.width, size.height * 0.73), linePaint);
    for (var i = 0; i < 6; i++) {
      final left = (size.width * (i / 6)) + (shift * 0.5);
      canvas.drawRect(Rect.fromLTWH(left, fieldTop, size.width / 12, size.height - fieldTop), Paint()..color = Colors.white.withValues(alpha: 0.045));
    }
  }

  void _paintTunnel(Canvas canvas, Size size, double shift) {
    _fillGradient(canvas, Offset.zero & size, const [Color(0xFF05070D), Color(0xFF10141F)]);
    final center = Offset(size.width * 0.5, size.height * 0.52);
    // Свет в конце тоннеля.
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [Color.lerp(primary, Colors.white, 0.65)!.withValues(alpha: 0.85), primary.withValues(alpha: 0.25), Colors.transparent],
      ).createShader(Rect.fromCircle(center: center, radius: size.shortestSide * 0.34));
    canvas.drawCircle(center, size.shortestSide * 0.34, glow);
    // Перспективные линии коридора.
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 6; i++) {
      final t = i / 5;
      final w = size.width * (0.16 + t * 0.75);
      final h = size.height * (0.2 + t * 0.85);
      canvas.drawRect(Rect.fromCenter(center: center, width: w, height: h), line);
    }
    // Силуэты игроков, уходящих в свет.
    final walkShift = (1 - progress) * 14;
    final silhouette = Paint()..color = Colors.black.withValues(alpha: 0.82);
    for (var i = 0; i < 4; i++) {
      final x = size.width * (0.43 + i * 0.045) + walkShift + shift * 0.2;
      final baseY = size.height * 0.78;
      final h = size.height * (0.2 + (i.isEven ? 0.03 : 0));
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, baseY - h, size.width * 0.022, h), const Radius.circular(6)), silhouette);
      canvas.drawCircle(Offset(x + size.width * 0.011, baseY - h - size.width * 0.012), size.width * 0.014, silhouette);
    }
    // Пол.
    final floor = Path()
      ..moveTo(0, size.height)
      ..lineTo(center.dx - size.width * 0.12, center.dy + size.height * 0.12)
      ..lineTo(center.dx + size.width * 0.12, center.dy + size.height * 0.12)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(floor, Paint()..color = Colors.white.withValues(alpha: 0.04));
  }

  void _paintBoardroom(Canvas canvas, Size size, double shift) {
    _fillGradient(canvas, Offset.zero & size, const [Color(0xFF17110C), Color(0xFF241A12), Color(0xFF120D09)]);
    // Окно с ночным городом.
    final window = Rect.fromLTWH(size.width * 0.56, size.height * 0.12, size.width * 0.36, size.height * 0.42);
    _fillGradient(canvas, window, const [Color(0xFF0A1630), Color(0xFF17284A)]);
    final rnd = math.Random(3);
    final winLight = Paint()..color = accent.withValues(alpha: 0.55);
    for (var i = 0; i < 26; i++) {
      final x = window.left + rnd.nextDouble() * window.width;
      final y = window.top + window.height * 0.45 + rnd.nextDouble() * window.height * 0.5;
      canvas.drawRect(Rect.fromLTWH(x, y, 2.4, 3.4), winLight);
    }
    canvas.drawRect(window, Paint()
      ..color = const Color(0xFF3B2A1C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4);
    canvas.drawLine(Offset(window.center.dx, window.top), Offset(window.center.dx, window.bottom), Paint()
      ..color = const Color(0xFF3B2A1C)
      ..strokeWidth = 3);
    // Панели на стене.
    final panel = Paint()..color = Colors.white.withValues(alpha: 0.035);
    for (var i = 0; i < 6; i++) {
      canvas.drawRect(Rect.fromLTWH(size.width * (0.03 + i * 0.085) + shift * 0.2, size.height * 0.1, size.width * 0.06, size.height * 0.5), panel);
    }
    // Лампа над столом.
    final lamp = Offset(size.width * 0.3, size.height * 0.2);
    canvas.drawCircle(lamp, size.shortestSide * 0.2, Paint()
      ..shader = RadialGradient(colors: [accent.withValues(alpha: 0.32), Colors.transparent]).createShader(Rect.fromCircle(center: lamp, radius: size.shortestSide * 0.2)));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(lamp.dx - 26, lamp.dy - 6, 52, 10), const Radius.circular(5)), Paint()..color = const Color(0xFF3A2E22));
    // Стол.
    final table = Rect.fromLTWH(-size.width * 0.04, size.height * 0.68, size.width * 1.08, size.height * 0.34);
    _fillGradient(canvas, table, const [Color(0xFF3A2618), Color(0xFF1E130C)]);
    canvas.drawRect(Rect.fromLTWH(0, size.height * 0.68, size.width, 3), Paint()..color = accent.withValues(alpha: 0.25));
  }

  void _paintMedical(Canvas canvas, Size size, double shift) {
    _fillGradient(canvas, Offset.zero & size, const [Color(0xFF0F2530), Color(0xFF173A47), Color(0xFF0C1C24)]);
    // Окно.
    final window = Rect.fromLTWH(size.width * 0.6, size.height * 0.12, size.width * 0.3, size.height * 0.34);
    _fillGradient(canvas, window, const [Color(0xFF7FC8D8), Color(0xFFCDEFF4)]);
    final frame = Paint()
      ..color = Colors.white.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRect(window, frame);
    // Крест на стене.
    final c = Offset(size.width * 0.18, size.height * 0.24);
    final cross = Paint()..color = const Color(0xFFE85D5D).withValues(alpha: 0.8);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: 52, height: 14), const Radius.circular(3)), cross);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: 14, height: 52), const Radius.circular(3)), cross);
    // Кушетка.
    final bed = Rect.fromLTWH(size.width * 0.16 + shift * 0.4, size.height * 0.62, size.width * 0.64, size.height * 0.08);
    canvas.drawRRect(RRect.fromRectAndRadius(bed, const Radius.circular(10)), Paint()..color = const Color(0xFFD7E8EC));
    canvas.drawRect(Rect.fromLTWH(bed.left + 12, bed.bottom, 8, size.height * 0.2), Paint()..color = const Color(0xFF51656B));
    canvas.drawRect(Rect.fromLTWH(bed.right - 20, bed.bottom, 8, size.height * 0.2), Paint()..color = const Color(0xFF51656B));
    // Световая полоса.
    canvas.drawRect(Rect.fromLTWH(0, size.height * 0.08, size.width, 5), Paint()..color = Colors.white.withValues(alpha: 0.22));
  }

  void _paintPodium(Canvas canvas, Size size, double shift) {
    _fillGradient(canvas, Offset.zero & size, const [Color(0xFF050914), Color(0xFF101A33), Color(0xFF070B16)]);
    final spot = Color.lerp(accent, Colors.white, 0.5)!;
    for (var i = 0; i < 3; i++) {
      final x = size.width * (0.5 + (i - 1) * 0.22);
      _floodlight(canvas, Offset(x + shift * (i - 1) * 0.3, size.height * 0.04), size.height * 0.85, size.width * 0.11, spot, 0.2);
    }
    // Пьедестал.
    final baseY = size.height * 0.86;
    final blocks = [
      (x: 0.36, w: 0.14, h: 0.14, color: primary),
      (x: 0.50, w: 0.16, h: 0.22, color: accent),
      (x: 0.66, w: 0.14, h: 0.11, color: secondary),
    ];
    for (final b in blocks) {
      final rect = Rect.fromLTWH(size.width * b.x - size.width * b.w / 2, baseY - size.height * b.h, size.width * b.w, size.height * b.h);
      _fillGradient(canvas, rect, [Color.lerp(b.color, Colors.white, 0.18)!, Color.lerp(b.color, Colors.black, 0.45)!]);
      canvas.drawRect(rect, Paint()
        ..color = Colors.white.withValues(alpha: 0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2);
    }
    // Кубок.
    final cupCenter = Offset(size.width * 0.5, baseY - size.height * 0.22 - size.height * 0.1);
    final cupPaint = Paint()
      ..shader = LinearGradient(colors: [const Color(0xFFFFE79A), const Color(0xFFC9971E), const Color(0xFFFFF1BE)]).createShader(Rect.fromCircle(center: cupCenter, radius: 60));
    final cup = Path()
      ..moveTo(cupCenter.dx - 26, cupCenter.dy - 42)
      ..lineTo(cupCenter.dx + 26, cupCenter.dy - 42)
      ..quadraticBezierTo(cupCenter.dx + 24, cupCenter.dy + 10, cupCenter.dx, cupCenter.dy + 22)
      ..quadraticBezierTo(cupCenter.dx - 24, cupCenter.dy + 10, cupCenter.dx - 26, cupCenter.dy - 42)
      ..close();
    canvas.drawPath(cup, cupPaint);
    canvas.drawRect(Rect.fromCenter(center: Offset(cupCenter.dx, cupCenter.dy + 26), width: 10, height: 14), cupPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cupCenter.dx, cupCenter.dy + 38), width: 46, height: 12), const Radius.circular(4)), cupPaint);
    // Кубок — силуэт ручек.
    final handle = Paint()
      ..color = const Color(0xFFE3B64A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    canvas.drawArc(Rect.fromCircle(center: Offset(cupCenter.dx - 30, cupCenter.dy - 18), radius: 13), -1.2, 2.2, false, handle);
    canvas.drawArc(Rect.fromCircle(center: Offset(cupCenter.dx + 30, cupCenter.dy - 18), radius: 13), math.pi - 1.0, 2.2, false, handle);
  }

  void _paintDesk(Canvas canvas, Size size, double shift) {
    _fillGradient(canvas, Offset.zero & size, const [Color(0xFF101824), Color(0xFF182334), Color(0xFF0C121B)]);
    // Окно с клубными цветами (витраж).
    final glowRect = Rect.fromLTWH(size.width * 0.62, size.height * 0.1, size.width * 0.32, size.height * 0.4);
    _fillGradient(canvas, glowRect, [primary.withValues(alpha: 0.75), secondary.withValues(alpha: 0.5)]);
    canvas.drawRect(glowRect, Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3);
    // Полка с папками.
    final shelfY = size.height * 0.34;
    for (var i = 0; i < 7; i++) {
      final rect = Rect.fromLTWH(size.width * (0.08 + i * 0.05) + shift * 0.2, shelfY - 34, size.width * 0.032, 34);
      canvas.drawRect(rect, Paint()..color = Color.lerp(primary, Colors.black, 0.35)!.withValues(alpha: 0.8));
      canvas.drawRect(Rect.fromLTWH(rect.left, rect.top + 8, rect.width, 3), Paint()..color = Colors.white.withValues(alpha: 0.25));
    }
    canvas.drawRect(Rect.fromLTWH(size.width * 0.06, shelfY, size.width * 0.4, 5), Paint()..color = const Color(0xFF2A3B52));
    // Стол.
    _fillGradient(canvas, Rect.fromLTWH(-size.width * 0.04, size.height * 0.68, size.width * 1.08, size.height * 0.34), const [Color(0xFF2A3749), Color(0xFF141C28)]);
    // Документы и ручка.
    final paper = RRect.fromRectAndRadius(Rect.fromLTWH(size.width * 0.3 + shift * 0.5, size.height * 0.72, size.width * 0.16, size.height * 0.1), const Radius.circular(3));
    canvas.drawRRect(paper, Paint()..color = const Color(0xFFE8ECF2));
    for (var i = 0; i < 3; i++) {
      canvas.drawRect(Rect.fromLTWH(paper.left + 8, paper.top + 10 + i * 7.0, paper.width - (i == 2 ? 46 : 16), 2), Paint()..color = const Color(0xFF9AA7B8));
    }
    canvas.drawLine(Offset(size.width * 0.53, size.height * 0.8), Offset(size.width * 0.6, size.height * 0.74), Paint()
      ..color = accent
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round);
  }

  void _paintTerrace(Canvas canvas, Size size, double shift) {
    _fillGradient(canvas, Offset.zero & size, const [Color(0xFF0D1526), Color(0xFF1B2640)]);
    // Ярусы трибун.
    for (var row = 0; row < 4; row++) {
      final y = size.height * (0.28 + row * 0.11);
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 3), Paint()..color = Colors.white.withValues(alpha: 0.08));
      final rnd = math.Random(11 + row);
      for (var i = 0; i < 60; i++) {
        final x = rnd.nextDouble() * size.width;
        final color = i.isEven ? primary : secondary;
        canvas.drawCircle(Offset(x, y - 6 - rnd.nextDouble() * 8), 2.4, Paint()..color = color.withValues(alpha: 0.55));
      }
    }
    // Тифо-баннер.
    final banner = Path()
      ..moveTo(size.width * 0.18 + shift * 0.6, size.height * 0.2)
      ..quadraticBezierTo(size.width * 0.5, size.height * 0.1, size.width * 0.82 + shift * 0.6, size.height * 0.2)
      ..lineTo(size.width * 0.8 + shift * 0.6, size.height * 0.46)
      ..quadraticBezierTo(size.width * 0.5, size.height * 0.38, size.width * 0.2 + shift * 0.6, size.height * 0.46)
      ..close();
    _fillGradient(canvas, banner.getBounds(), [primary, Color.lerp(primary, Colors.black, 0.35)!]);
    canvas.drawPath(banner, Paint()..color = primary.withValues(alpha: 0.85));
    canvas.drawPath(banner, Paint()
      ..color = secondary.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3);
    // Стюарды/силуэты у кромки поля.
    final bottom = Paint()..color = Colors.black.withValues(alpha: 0.75);
    for (var i = 0; i < 8; i++) {
      final x = size.width * (0.05 + i * 0.12) + shift * 0.3;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, size.height * 0.8, size.width * 0.03, size.height * 0.22), const Radius.circular(6)), bottom);
      canvas.drawCircle(Offset(x + size.width * 0.015, size.height * 0.78), size.width * 0.017, bottom);
    }
  }

  void _paintLockerRoom(Canvas canvas, Size size, double shift) {
    _fillGradient(canvas, Offset.zero & size, const [Color(0xFF14110E), Color(0xFF221B15), Color(0xFF100D0A)]);
    for (var i = 0; i < 7; i++) {
      final left = size.width * (0.03 + i * 0.135) + shift * 0.2;
      final rect = Rect.fromLTWH(left, size.height * 0.1, size.width * 0.1, size.height * 0.58);
      _fillGradient(canvas, rect, [Color.lerp(primary, Colors.black, 0.55)!, Color.lerp(primary, Colors.black, 0.75)!]);
      canvas.drawRect(rect, Paint()
        ..color = Colors.white.withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2);
      // Футболка на крючке.
      final shirt = Rect.fromLTWH(left + rect.width * 0.22, rect.top + 16, rect.width * 0.56, rect.height * 0.32);
      canvas.drawRRect(RRect.fromRectAndRadius(shirt, const Radius.circular(4)), Paint()..color = Color.lerp(secondary, Colors.white, 0.15)!);
      canvas.drawRect(Rect.fromLTWH(shirt.left, shirt.top, shirt.width, 4), Paint()..color = primary);
    }
    // Лавка.
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(size.width * 0.06, size.height * 0.74, size.width * 0.88, size.height * 0.07), const Radius.circular(6)), Paint()..color = const Color(0xFF3A2A1D));
    canvas.drawRect(Rect.fromLTWH(0, size.height * 0.81, size.width, size.height * 0.19), Paint()..color = const Color(0xFF0A0806));
  }

  void _paintCityNight(Canvas canvas, Size size, double shift) {
    _fillGradient(canvas, Offset.zero & size, const [Color(0xFF060A17), Color(0xFF101A33), Color(0xFF1A2542)]);
    // Луна.
    canvas.drawCircle(Offset(size.width * 0.8, size.height * 0.16), size.shortestSide * 0.055, Paint()..color = const Color(0xFFF3F0DC));
    // Здания.
    final rnd = math.Random(19);
    var x = -20.0;
    while (x < size.width + 20) {
      final w = size.width * (0.05 + rnd.nextDouble() * 0.06);
      final h = size.height * (0.18 + rnd.nextDouble() * 0.36);
      final rect = Rect.fromLTWH(x + shift * 0.3, size.height - h, w, h);
      canvas.drawRect(rect, Paint()..color = const Color(0xFF0A1020));
      final lights = Paint()..color = accent.withValues(alpha: 0.5);
      for (var wy = rect.top + 8; wy < rect.bottom - 8; wy += 12) {
        for (var wx = rect.left + 5; wx < rect.right - 6; wx += 10) {
          if (rnd.nextDouble() < 0.45) canvas.drawRect(Rect.fromLTWH(wx, wy, 3, 4), lights);
        }
      }
      x += w + 4;
    }
    // Зарево стадиона.
    final glowCenter = Offset(size.width * 0.5, size.height * 0.98);
    canvas.drawCircle(glowCenter, size.shortestSide * 0.5, Paint()
      ..shader = RadialGradient(colors: [Color.lerp(primary, Colors.white, 0.25)!.withValues(alpha: 0.55), Colors.transparent]).createShader(Rect.fromCircle(center: glowCenter, radius: size.shortestSide * 0.5)));
  }

  void _paintTrainingMorning(Canvas canvas, Size size, double shift) {
    _fillGradient(canvas, Offset.zero & size, const [Color(0xFF2E4A6B), Color(0xFF7A6A8A), Color(0xFFF0A868), Color(0xFFF6D7A8)]);
    // Солнце у горизонта.
    final sun = Offset(size.width * 0.24 + shift * 0.3, size.height * 0.56);
    canvas.drawCircle(sun, size.shortestSide * 0.16, Paint()
      ..shader = RadialGradient(colors: [const Color(0xFFFFE7B0).withValues(alpha: 0.95), const Color(0xFFFFC978).withValues(alpha: 0.0)]).createShader(Rect.fromCircle(center: sun, radius: size.shortestSide * 0.16)));
    // Силуэты деревьев и базы.
    final ridge = Path()..moveTo(0, size.height * 0.64);
    for (var i = 0; i <= 12; i++) {
      final x = size.width * i / 12;
      final y = size.height * (0.62 - (i.isEven ? 0.03 : 0.0));
      ridge.lineTo(x, y);
    }
    ridge
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(ridge, Paint()..color = const Color(0xFF1C2B22));
    // Поле.
    _fillGradient(canvas, Rect.fromLTWH(0, size.height * 0.68, size.width, size.height * 0.32), [Color.lerp(primary, _grassDark, 0.7)!, _grassDark]);
    final lines = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(0, size.height * 0.78), Offset(size.width, size.height * 0.78), lines);
    canvas.drawOval(Rect.fromCenter(center: Offset(size.width * 0.5, size.height * 0.9), width: size.width * 0.3, height: size.height * 0.16), lines);
  }

  @override
  bool shouldRepaint(covariant _CutsceneBackdropPainter oldDelegate) =>
      oldDelegate.backdrop != backdrop ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.accent != accent ||
      oldDelegate.progress != progress;
}
