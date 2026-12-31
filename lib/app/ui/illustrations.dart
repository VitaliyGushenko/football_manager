import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Фирменный логотип-ассет: щит с мячом и звездой (векторная отрисовка).
class AppLogoMark extends StatelessWidget {
  const AppLogoMark({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _LogoPainter(accent: AppColors.accent, dark: AppColors.onAccent)),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter({required this.accent, required this.dark});

  final Color accent;
  final Color dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h / 2);
    // Внешний круг со свечением.
    canvas.drawCircle(
      center,
      w * 0.5,
      Paint()
        ..shader = RadialGradient(
          colors: [accent.withValues(alpha: 0.30), accent.withValues(alpha: 0.04)],
        ).createShader(Rect.fromCircle(center: center, radius: w * 0.5)),
    );
    canvas.drawCircle(
      center,
      w * 0.47,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, w * 0.035)
        ..color = accent,
    );
    // Щит.
    final shield = Path()
      ..moveTo(w * 0.50, h * 0.17)
      ..lineTo(w * 0.74, h * 0.26)
      ..lineTo(w * 0.72, h * 0.55)
      ..quadraticBezierTo(w * 0.67, h * 0.75, w * 0.50, h * 0.85)
      ..quadraticBezierTo(w * 0.33, h * 0.75, w * 0.28, h * 0.55)
      ..lineTo(w * 0.26, h * 0.26)
      ..close();
    canvas.drawPath(
      shield,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accent, Color.lerp(accent, dark, 0.45)!],
        ).createShader(Offset.zero & size),
    );
    // Футбольный мяч в центре щита.
    final ballCenter = Offset(w * 0.50, h * 0.49);
    final ballR = w * 0.135;
    canvas.drawCircle(ballCenter, ballR, Paint()..color = dark);
    canvas.drawCircle(
      ballCenter,
      ballR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w * 0.018)
        ..color = accent.withValues(alpha: 0.85),
    );
    final pent = Path();
    for (var i = 0; i < 5; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / 5;
      final p = Offset(ballCenter.dx + math.cos(a) * ballR * 0.42, ballCenter.dy + math.sin(a) * ballR * 0.42);
      if (i == 0) {
        pent.moveTo(p.dx, p.dy);
      } else {
        pent.lineTo(p.dx, p.dy);
      }
    }
    pent.close();
    canvas.drawPath(pent, Paint()..color = accent.withValues(alpha: 0.9));
    // Звезда сверху.
    final star = Path();
    final starCenter = Offset(w * 0.50, h * 0.275);
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      final r = i.isEven ? w * 0.075 : w * 0.032;
      final p = Offset(starCenter.dx + math.cos(a) * r, starCenter.dy + math.sin(a) * r);
      if (i == 0) {
        star.moveTo(p.dx, p.dy);
      } else {
        star.lineTo(p.dx, p.dy);
      }
    }
    star.close();
    canvas.drawPath(star, Paint()..color = dark.withValues(alpha: 0.88));
  }

  @override
  bool shouldRepaint(covariant _LogoPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.dark != dark;
}

/// Иллюстрация стадиона для главного меню и экрана загрузки.
class StadiumIllustration extends StatelessWidget {
  const StadiumIllustration({super.key, this.height = 150, this.accent, this.showTrophy = true});

  final double height;
  final Color? accent;
  final bool showTrophy;

  @override
  Widget build(BuildContext context) {
    final tint = accent ?? AppColors.accent;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.lerp(AppColors.bg, tint, AppColors.isLight ? 0.14 : 0.16)!,
                    Color.lerp(AppColors.surface, AppColors.bg, 0.4)!,
                  ],
                ),
              ),
              child: CustomPaint(
                painter: _StadiumPainter(accent: tint, showTrophy: showTrophy, isLight: AppColors.isLight),
              ),
            ),
            // Мягкая нижняя вуаль для читаемости текста поверх.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, AppColors.bg.withValues(alpha: 0.42)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StadiumPainter extends CustomPainter {
  const _StadiumPainter({required this.accent, required this.showTrophy, required this.isLight});

  final Color accent;
  final bool showTrophy;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final horizon = h * 0.52;
    // Ночное небо со звёздами.
    final starPaint = Paint()..color = accent.withValues(alpha: 0.55);
    final rng = math.Random(7);
    for (var i = 0; i < 26; i++) {
      final x = rng.nextDouble() * w;
      final y = rng.nextDouble() * horizon * 0.72;
      canvas.drawCircle(Offset(x, y), rng.nextDouble() * 1.1 + 0.3, starPaint);
    }
    // Прожекторы.
    for (final fx in [0.14, 0.86]) {
      final origin = Offset(w * fx, historyTop(h));
      final beam = Path()
        ..moveTo(origin.dx, origin.dy)
        ..lineTo(origin.dx - w * 0.16, horizon + h * 0.08)
        ..lineTo(origin.dx + w * 0.16, horizon + h * 0.08)
        ..close();
      canvas.drawPath(
        beam,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [accent.withValues(alpha: 0.20), accent.withValues(alpha: 0)],
          ).createShader(Rect.fromLTWH(0, 0, w, h)),
      );
      canvas.drawCircle(origin, math.max(2.5, w * 0.010), Paint()..color = Colors.white.withValues(alpha: 0.9));
      canvas.drawCircle(origin, math.max(6, w * 0.026), Paint()..color = accent.withValues(alpha: 0.22));
    }
    // Трибуны: три яруса дуг.
    for (var i = 0; i < 3; i++) {
      final rect = Rect.fromCenter(
        center: Offset(w * 0.5, horizon + h * (0.12 - i * 0.03)),
        width: w * (1.15 - i * 0.14),
        height: h * (0.48 - i * 0.06),
      );
      canvas.drawArc(
        rect,
        math.pi,
        math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2, h * 0.032)
          ..color = Color.lerp(AppColors.surfaceHigh, accent, 0.12 + i * 0.05)!
              .withValues(alpha: 0.72),
      );
    }
    // Поле в перспективе.
    final pitch = Path()
      ..moveTo(w * 0.16, h * 0.98)
      ..lineTo(w * 0.34, horizon + h * 0.06)
      ..lineTo(w * 0.66, horizon + h * 0.06)
      ..lineTo(w * 0.84, h * 0.98)
      ..close();
    canvas.drawPath(
      pitch,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF1C5B3A),
            const Color(0xFF12422A),
          ],
        ).createShader(Rect.fromLTWH(0, horizon, w, h - horizon)),
    );
    // Полосы газона.
    canvas.save();
    canvas.clipPath(pitch);
    final stripe = Paint()..color = Colors.white.withValues(alpha: 0.05);
    for (var i = 0; i < 8; i++) {
      final t = i / 8;
      final y1 = horizon + (h - horizon) * t;
      final y2 = horizon + (h - horizon) * (t + 0.06);
      final inset1 = w * 0.16 * t;
      canvas.drawRect(
        Rect.fromLTRB(inset1, y1, w - inset1, y2),
        stripe,
      );
    }
    canvas.restore();
    // Разметка поля.
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, w * 0.003);
    canvas.drawLine(Offset(w * 0.5, horizon + h * 0.06), Offset(w * 0.5, h), line);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, horizon + h * 0.26), width: w * 0.22, height: h * 0.18),
      line,
    );
    // Мяч на поле.
    final ball = Offset(w * 0.5, horizon + h * 0.34);
    final ballR = math.max(4.0, h * 0.055);
    canvas.drawCircle(ball, ballR, Paint()..color = Colors.white);
    canvas.drawCircle(ball, ballR, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.black.withValues(alpha: 0.35));
    canvas.drawCircle(ball, ballR * 0.3, Paint()..color = const Color(0xFF1B1B1B));
    // Кубок слева/справа для акцента.
    if (showTrophy) {
      final c = Offset(w * 0.78, historyTop(h) + h * 0.05);
      final gold = AppColors.gold;
      final cup = Path()
        ..moveTo(c.dx - w * 0.03, c.dy - h * 0.10)
        ..lineTo(c.dx + w * 0.03, c.dy - h * 0.10)
        ..quadraticBezierTo(c.dx + w * 0.025, c.dy + h * 0.05, c.dx, c.dy + h * 0.07)
        ..quadraticBezierTo(c.dx - w * 0.025, c.dy + h * 0.05, c.dx - w * 0.03, c.dy - h * 0.10)
        ..close();
      canvas.drawPath(cup, Paint()..color = gold);
      canvas.drawRect(
        Rect.fromCenter(center: Offset(c.dx, c.dy + h * 0.10), width: w * 0.045, height: h * 0.06),
        Paint()..color = Color.lerp(gold, Colors.black, 0.3)!,
      );
    }
  }

  double historyTop(double h) => h * 0.10;

  @override
  bool shouldRepaint(covariant _StadiumPainter oldDelegate) =>
      oldDelegate.accent != accent ||
      oldDelegate.showTrophy != showTrophy ||
      oldDelegate.isLight != isLight;
}

/// Иллюстрации для 5 слайдов онбординга.
class OnboardingIllustration extends StatelessWidget {
  const OnboardingIllustration({super.key, required this.index, this.height = 180});

  final int index;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _OnboardingPainter(index: index, accent: AppColors.accent, teal: AppColors.teal),
      ),
    );
  }
}

class _OnboardingPainter extends CustomPainter {
  const _OnboardingPainter({required this.index, required this.accent, required this.teal});

  final int index;
  final Color accent;
  final Color teal;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w * 0.5, h * 0.5);
    final radius = math.min(w, h) * 0.34;
    // Свечение и декоративное кольцо.
    canvas.drawCircle(
      center,
      radius * 1.45,
      Paint()
        ..shader = RadialGradient(
          colors: [accent.withValues(alpha: 0.22), accent.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 1.45)),
    );
    canvas.drawCircle(
      center,
      radius * 1.2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, radius * 0.02)
        ..color = accent.withValues(alpha: 0.30),
    );
    final dark = AppColors.onAccent;
    final card = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: radius * 1.55, height: radius * 1.75),
      Radius.circular(radius * 0.25),
    );
    canvas.drawRRect(
      card,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(AppColors.surfaceHigh, accent, 0.22)!, AppColors.surface],
        ).createShader(card.outerRect),
    );
    canvas.drawRRect(
      card,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, radius * 0.03)
        ..color = accent.withValues(alpha: 0.55),
    );
    final iconPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2, radius * 0.07)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final solid = Paint()..color = accent;
    final tealPaint = Paint()..color = teal;
    switch (index % 5) {
      case 0: // Выбор клуба: щит.
        final shield = Path()
          ..moveTo(center.dx, center.dy - radius * 0.62)
          ..lineTo(center.dx + radius * 0.46, center.dy - radius * 0.34)
          ..lineTo(center.dx + radius * 0.40, center.dy + radius * 0.22)
          ..quadraticBezierTo(center.dx + radius * 0.28, center.dy + radius * 0.54, center.dx, center.dy + radius * 0.70)
          ..quadraticBezierTo(center.dx - radius * 0.28, center.dy + radius * 0.54, center.dx - radius * 0.40, center.dy + radius * 0.22)
          ..lineTo(center.dx - radius * 0.46, center.dy - radius * 0.34)
          ..close();
        canvas.drawPath(shield, Paint()..color = accent.withValues(alpha: 0.22));
        canvas.drawPath(shield, iconPaint);
        canvas.drawCircle(Offset(center.dx, center.dy + radius * 0.02), radius * 0.20, solid);
        canvas.drawCircle(Offset(center.dx, center.dy + radius * 0.02), radius * 0.20, Paint()..color = dark.withValues(alpha: 0.8));
      case 1: // Тактика: поле и расстановка.
        final pitch = Rect.fromCenter(center: center, width: radius * 1.0, height: radius * 1.35);
        canvas.drawRRect(RRect.fromRectAndRadius(pitch, Radius.circular(radius * 0.10)), iconPaint..color = teal.withValues(alpha: 0.7));
        canvas.drawLine(Offset(pitch.left, center.dy), Offset(pitch.right, center.dy), iconPaint..color = teal.withValues(alpha: 0.5));
        canvas.drawCircle(center, radius * 0.16, iconPaint..color = teal.withValues(alpha: 0.5));
        final dots = [
          Offset(center.dx - radius * 0.28, center.dy - radius * 0.45),
          Offset(center.dx + radius * 0.28, center.dy - radius * 0.45),
          Offset(center.dx, center.dy - radius * 0.20),
          Offset(center.dx - radius * 0.30, center.dy + radius * 0.15),
          Offset(center.dx + radius * 0.30, center.dy + radius * 0.15),
          Offset(center.dx, center.dy + radius * 0.48),
        ];
        for (final d in dots) {
          canvas.drawCircle(d, radius * 0.085, solid);
        }
        final arrow = Paint()
          ..color = teal
          ..strokeWidth = math.max(1.5, radius * 0.04)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        final from = Offset(center.dx - radius * 0.30, center.dy + radius * 0.15);
        final to = Offset(center.dx - radius * 0.10, center.dy - radius * 0.10);
        canvas.drawLine(from, to, arrow);
        canvas.drawLine(to, Offset(to.dx - radius * 0.10, to.dy), arrow);
        canvas.drawLine(to, Offset(to.dx, to.dy + radius * 0.10), arrow);
      case 2: // Трансферы: две карточки и стрелки.
        final left = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(center.dx - radius * 0.34, center.dy - radius * 0.18), width: radius * 0.62, height: radius * 0.80),
          Radius.circular(radius * 0.12),
        );
        final right = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(center.dx + radius * 0.34, center.dy + radius * 0.18), width: radius * 0.62, height: radius * 0.80),
          Radius.circular(radius * 0.12),
        );
        canvas.drawRRect(left, Paint()..color = teal.withValues(alpha: 0.30));
        canvas.drawRRect(right, Paint()..color = accent.withValues(alpha: 0.30));
        canvas.drawRRect(left, iconPaint..color = teal);
        canvas.drawRRect(right, iconPaint..color = accent);
        // Стрелки обмена.
        final arrow = Paint()
          ..color = AppColors.gold
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2, radius * 0.06)
          ..strokeCap = StrokeCap.round;
        final a1 = Path()
          ..moveTo(center.dx - radius * 0.14, center.dy - radius * 0.10)
          ..lineTo(center.dx + radius * 0.16, center.dy - radius * 0.10)
          ..lineTo(center.dx + radius * 0.04, center.dy - radius * 0.22);
        final a2 = Path()
          ..moveTo(center.dx + radius * 0.14, center.dy + radius * 0.10)
          ..lineTo(center.dx - radius * 0.16, center.dy + radius * 0.10)
          ..lineTo(center.dx - radius * 0.04, center.dy + radius * 0.22);
        canvas.drawPath(a1, arrow);
        canvas.drawPath(a2, arrow);
      case 3: // Матч: мяч и табло.
        final ball = Offset(center.dx, center.dy + radius * 0.08);
        final r = radius * 0.46;
        canvas.drawCircle(ball, r, Paint()..color = Colors.white);
        final pent = Path();
        for (var i = 0; i < 5; i++) {
          final a = -math.pi / 2 + i * 2 * math.pi / 5;
          final p = Offset(ball.dx + math.cos(a) * r * 0.48, ball.dy + math.sin(a) * r * 0.48);
          if (i == 0) {
            pent.moveTo(p.dx, p.dy);
          } else {
            pent.lineTo(p.dx, p.dy);
          }
        }
        pent.close();
        canvas.drawPath(pent, Paint()..color = const Color(0xFF171717));
        for (var i = 0; i < 5; i++) {
          final a = -math.pi / 2 + i * 2 * math.pi / 5;
          final p1 = Offset(ball.dx + math.cos(a) * r * 0.48, ball.dy + math.sin(a) * r * 0.48);
          final p2 = Offset(ball.dx + math.cos(a) * r * 0.86, ball.dy + math.sin(a) * r * 0.86);
          canvas.drawLine(p1, p2, Paint()
            ..color = const Color(0xFF171717)
            ..strokeWidth = math.max(1.5, r * 0.06));
        }
        // Табло со счётом.
        final board = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(center.dx, center.dy - radius * 0.72), width: radius * 1.1, height: radius * 0.38),
          Radius.circular(radius * 0.10),
        );
        canvas.drawRRect(board, Paint()..color = AppColors.surfaceHigher);
        canvas.drawRRect(board, iconPaint..color = accent);
        canvas.drawCircle(Offset(board.center.dx - radius * 0.22, board.center.dy), radius * 0.06, solid);
        canvas.drawCircle(Offset(board.center.dx + radius * 0.22, board.center.dy), radius * 0.06, solid);
        canvas.drawRect(
          Rect.fromCenter(center: board.center, width: radius * 0.10, height: radius * 0.09),
          tealPaint,
        );
      default: // Карьера и трофеи: кубок и график.
        final gold = AppColors.gold;
        final c = Offset(center.dx, center.dy - radius * 0.06);
        final cup = Path()
          ..moveTo(c.dx - radius * 0.42, c.dy - radius * 0.50)
          ..lineTo(c.dx + radius * 0.42, c.dy - radius * 0.50)
          ..quadraticBezierTo(c.dx + radius * 0.38, c.dy + radius * 0.22, c.dx, c.dy + radius * 0.36)
          ..quadraticBezierTo(c.dx - radius * 0.38, c.dy + radius * 0.22, c.dx - radius * 0.42, c.dy - radius * 0.50)
          ..close();
        canvas.drawPath(cup, Paint()..color = gold);
        canvas.drawPath(cup, iconPaint..color = Color.lerp(gold, Colors.white, 0.25)!);
        // Ручки.
        for (final s in [-1.0, 1.0]) {
          canvas.drawArc(
            Rect.fromCenter(center: Offset(c.dx + s * radius * 0.48, c.dy - radius * 0.24), width: radius * 0.36, height: radius * 0.5),
            s > 0 ? -math.pi / 2 : math.pi / 2,
            math.pi,
            false,
            iconPaint..color = gold,
          );
        }
        canvas.drawRect(
          Rect.fromCenter(center: Offset(c.dx, c.dy + radius * 0.44), width: radius * 0.16, height: radius * 0.22),
          Paint()..color = Color.lerp(gold, Colors.black, 0.25)!,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(c.dx, c.dy + radius * 0.60), width: radius * 0.62, height: radius * 0.16),
            Radius.circular(radius * 0.05),
          ),
          Paint()..color = AppColors.surfaceHigher,
        );
        // Маленькие звёзды.
        for (final p in [
          Offset(c.dx - radius * 0.62, c.dy - radius * 0.55),
          Offset(c.dx + radius * 0.66, c.dy - radius * 0.30),
        ]) {
          canvas.drawCircle(p, radius * 0.05, tealPaint);
        }
    }
  }

  @override
  bool shouldRepaint(covariant _OnboardingPainter oldDelegate) =>
      oldDelegate.index != index || oldDelegate.accent != accent || oldDelegate.teal != teal;
}

/// Обложка новости: свой цвет и векторная композиция по типу новости.
class NewsCoverIllustration extends StatelessWidget {
  const NewsCoverIllustration({
    super.key,
    required this.category,
    this.accent,
    this.width = 88,
    this.height = 64,
    this.compact = false,
  });

  final String category;
  final Color? accent;
  final double width;
  final double height;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tint = accent ?? _colorFor(category);
    final icon = _iconFor(category);
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(AppColors.surfaceHigher, tint, AppColors.isLight ? 0.35 : 0.48)!,
                    Color.lerp(AppColors.surface, AppColors.bg, 0.3)!,
                  ],
                ),
              ),
            ),
            CustomPaint(painter: _CoverPatternPainter(tint: tint)),
            Center(
              child: Icon(icon, size: compact ? 20 : 26, color: Colors.white.withValues(alpha: 0.92)),
            ),
          ],
        ),
      ),
    );
  }

  static Color _colorFor(String category) {
    switch (category) {
      case 'transfer':
        return const Color(0xFF4FA3FF);
      case 'tactics':
        return const Color(0xFF2FC7A8);
      case 'finance':
        return const Color(0xFFE0A84B);
      case 'match':
        return const Color(0xFFE8604C);
      case 'trophy':
      case 'cup':
        return const Color(0xFFE6B93F);
      case 'club':
        return AppColors.accent;
      default:
        return AppColors.teal;
    }
  }

  static IconData _iconFor(String category) {
    switch (category) {
      case 'transfer':
        return Icons.swap_horiz_rounded;
      case 'tactics':
        return Icons.grid_on_rounded;
      case 'finance':
        return Icons.account_balance_rounded;
      case 'match':
        return Icons.sports_soccer_rounded;
      case 'trophy':
      case 'cup':
        return Icons.emoji_events_rounded;
      case 'club':
        return Icons.shield_rounded;
      default:
        return Icons.newspaper_rounded;
    }
  }
}

class _CoverPatternPainter extends CustomPainter {
  const _CoverPatternPainter({required this.tint});

  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.16);
    canvas.drawCircle(Offset(w * 0.82, h * 0.22), math.min(w, h) * 0.42, ring);
    canvas.drawCircle(Offset(w * 0.12, h * 0.9), math.min(w, h) * 0.55, ring);
    final stripe = Paint()..color = Colors.white.withValues(alpha: 0.08);
    final path = Path()
      ..moveTo(w * 0.55, 0)
      ..lineTo(w * 0.78, 0)
      ..lineTo(w * 0.36, h)
      ..lineTo(w * 0.13, h)
      ..close();
    canvas.drawPath(path, stripe);
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [tint.withValues(alpha: 0.35), tint.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: Offset(w * 0.5, h * 0.5), radius: math.max(w, h) * 0.6));
    canvas.drawRect(Offset.zero & size, glow);
  }

  @override
  bool shouldRepaint(covariant _CoverPatternPainter oldDelegate) => oldDelegate.tint != tint;
}

/// Иллюстрация для пустых состояний.
class EmptyStateIllustration extends StatelessWidget {
  const EmptyStateIllustration({super.key, this.icon});

  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _EmptyPainter(accent: AppColors.accent, teal: AppColors.teal),
      child: Center(
        child: Icon(icon ?? Icons.inbox_rounded, size: 30, color: AppColors.accent),
      ),
    );
  }
}

class _EmptyPainter extends CustomPainter {
  const _EmptyPainter({required this.accent, required this.teal});

  final Color accent;
  final Color teal;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final c = Offset(w / 2, h / 2);
    canvas.drawCircle(
      c,
      w * 0.48,
      Paint()
        ..shader = RadialGradient(
          colors: [accent.withValues(alpha: 0.20), accent.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: w * 0.48)),
    );
    canvas.drawCircle(
      c,
      w * 0.36,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = accent.withValues(alpha: 0.35),
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: w * 0.44),
      -math.pi * 0.9,
      math.pi * 0.55,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = teal.withValues(alpha: 0.45),
    );
    canvas.drawCircle(Offset(w * 0.80, h * 0.22), 3, Paint()..color = accent.withValues(alpha: 0.7));
    canvas.drawCircle(Offset(w * 0.18, h * 0.76), 2.2, Paint()..color = teal.withValues(alpha: 0.7));
  }

  @override
  bool shouldRepaint(covariant _EmptyPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.teal != teal;
}
