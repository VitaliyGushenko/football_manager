import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../theme.dart';

/// Настроение сцены: подбирается экраном и контекстом карьеры.
enum AtmosphereKind {
  eveningStadium,
  dayStadium,
  transferDeadline,
  cupNight,
  boardRoom,
  trainingMorning,
  trophyHall,
}

class _AtmospherePalette {
  const _AtmospherePalette({
    required this.top,
    required this.bottom,
    required this.glow,
    required this.line,
    required this.density,
  });

  final Color top;
  final Color bottom;
  final Color glow;
  final Color line;
  final double density;
}

_AtmospherePalette _paletteFor(AtmosphereKind kind, bool isLight) {
  final bg = AppColors.bg;
  final accent = AppColors.accent;
  final surface = AppColors.surfaceHigh;
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  switch (kind) {
    case AtmosphereKind.eveningStadium:
      return _AtmospherePalette(
        top: mix(bg, accent, isLight ? 0.10 : 0.16),
        bottom: bg,
        glow: accent,
        line: accent,
        density: 1.0,
      );
    case AtmosphereKind.dayStadium:
      return _AtmospherePalette(
        top: mix(bg, AppColors.info, isLight ? 0.10 : 0.12),
        bottom: mix(bg, surface, 0.5),
        glow: AppColors.teal,
        line: AppColors.info,
        density: 0.85,
      );
    case AtmosphereKind.transferDeadline:
      return _AtmospherePalette(
        top: mix(bg, AppColors.warning, isLight ? 0.10 : 0.14),
        bottom: bg,
        glow: AppColors.warning,
        line: AppColors.warning,
        density: 1.1,
      );
    case AtmosphereKind.cupNight:
      return _AtmospherePalette(
        top: mix(bg, const Color(0xFF7C4DFF), isLight ? 0.10 : 0.18),
        bottom: bg,
        glow: AppColors.gold,
        line: const Color(0xFF9C7CFF),
        density: 1.15,
      );
    case AtmosphereKind.boardRoom:
      return _AtmospherePalette(
        top: mix(bg, surface, 0.7),
        bottom: bg,
        glow: AppColors.gold,
        line: AppColors.gold,
        density: 0.65,
      );
    case AtmosphereKind.trainingMorning:
      return _AtmospherePalette(
        top: mix(bg, AppColors.teal, isLight ? 0.10 : 0.12),
        bottom: bg,
        glow: AppColors.teal,
        line: AppColors.accent,
        density: 0.8,
      );
    case AtmosphereKind.trophyHall:
      return _AtmospherePalette(
        top: mix(bg, AppColors.gold, isLight ? 0.10 : 0.14),
        bottom: bg,
        glow: AppColors.gold,
        line: AppColors.gold,
        density: 1.05,
      );
  }
}

/// Динамическая атмосфера фона: градиент неба, прожекторы, силуэт трибун,
/// сетка поля и детерминированные искры. При смене [kind] плавно
/// интерполирует палитру за 650ms; при `reduceMotion` переключается сразу.
class AtmosphereScene extends StatefulWidget {
  const AtmosphereScene({
    super.key,
    required this.kind,
    required this.child,
    this.intensity = 1.0,
  });

  final AtmosphereKind kind;
  final Widget child;
  final double intensity;

  @override
  State<AtmosphereScene> createState() => _AtmosphereSceneState();
}

class _AtmosphereSceneState extends State<AtmosphereScene> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late AtmosphereKind _from;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _from = widget.kind;
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 650), value: 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    if (MotionScope.reduceMotionOf(context)) _controller.value = 1;
  }

  @override
  void didUpdateWidget(covariant AtmosphereScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind == widget.kind) return;
    if (MotionScope.reduceMotionOf(context)) {
      _from = widget.kind;
      _controller.value = 1;
      return;
    }
    // Фиксируем текущее состояние как «из» и плавно идём к новому.
    _from = _fromAtCurrentT(oldWidget.kind);
    _controller.forward(from: 0);
  }

  AtmosphereKind _fromAtCurrentT(AtmosphereKind previous) =>
      _controller.value >= 0.5 ? widget.kind : previous;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MotionScope.reduceMotionOf(context);
    final isLight = AppColors.isLight;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: AppColors.bg),
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = reduce ? 1.0 : Curves.easeInOutCubic.transform(_controller.value);
              return CustomPaint(
                painter: _AtmospherePainter(
                  from: _paletteFor(_from, isLight),
                  to: _paletteFor(widget.kind, isLight),
                  t: t,
                  isLight: isLight,
                  density: widget.kind == _from || t >= 1
                      ? _paletteFor(widget.kind, isLight).density * widget.intensity
                      : _paletteFor(_from, isLight).density * widget.intensity,
                ),
              );
            },
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _AtmospherePainter extends CustomPainter {
  const _AtmospherePainter({
    required this.from,
    required this.to,
    required this.t,
    required this.isLight,
    required this.density,
  });

  final _AtmospherePalette from;
  final _AtmospherePalette to;
  final double t;
  final bool isLight;
  final double density;

  Color _c(Color a, Color b) => Color.lerp(a, b, t)!;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final top = _c(from.top, to.top);
    final bottom = _c(from.bottom, to.bottom);
    final glow = _c(from.glow, to.glow);
    final lineColor = _c(from.line, to.line);

    // Небо.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom, bottom],
          stops: const [0, 0.62, 1],
        ).createShader(Offset.zero & size),
    );

    // Прожекторы сверху.
    final horizon = h * 0.64;
    for (var i = 0; i < 3; i++) {
      final originX = w * (0.16 + i * 0.34);
      final lean = (i - 1) * w * 0.10;
      final beam = Path()
        ..moveTo(originX - 1.5, 0)
        ..lineTo(originX + 1.5, 0)
        ..lineTo(originX + lean + w * 0.2, horizon + h * 0.14)
        ..lineTo(originX + lean - w * 0.2, horizon + h * 0.14)
        ..close();
      canvas.drawPath(
        beam,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              glow.withValues(alpha: (isLight ? 0.07 : 0.12) * density),
              glow.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTWH(0, 0, w, horizon + h * 0.14)),
      );
    }

    // Силуэт трибун / стен.
    final stands = Path()
      ..moveTo(0, horizon)
      ..lineTo(w * 0.12, horizon - h * 0.10)
      ..quadraticBezierTo(w * 0.5, horizon - h * 0.16, w * 0.88, horizon - h * 0.10)
      ..lineTo(w, horizon)
      ..close();
    canvas.drawPath(
      stands,
      Paint()..color = (isLight ? Colors.black : Colors.white).withValues(alpha: (isLight ? 0.045 : 0.035) * density),
    );

    // Сетка поля / линии.
    final line = Paint()
      ..color = lineColor.withValues(alpha: (isLight ? 0.05 : 0.075) * density)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final centerY = horizon + (h - horizon) * 0.42;
    final fieldW = math.min(w * 1.25, 1200.0);
    final fieldH = math.max(h - horizon, 120.0);
    final rect = Rect.fromCenter(center: Offset(w / 2, centerY), width: fieldW, height: fieldH * 0.92);
    canvas.drawRect(rect, line);
    canvas.drawLine(Offset(rect.left, centerY), Offset(rect.right, centerY), line);
    canvas.drawCircle(Offset(w / 2, centerY), fieldW * 0.10, line);

    // Детерминированные искры/пылинки.
    for (var i = 0; i < 16; i++) {
      final fx = ((i * 43 + 11) % 100) / 100 * w;
      final fy = ((i * 31 + 5) % 60) / 100 * h;
      final radius = 0.8 + (i % 3) * 0.5;
      canvas.drawCircle(
        Offset(fx, fy),
        radius,
        Paint()..color = glow.withValues(alpha: (isLight ? 0.04 : 0.09) * density),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AtmospherePainter old) =>
      old.from.top != from.top ||
      old.to.top != to.top ||
      old.t != t ||
      old.isLight != isLight ||
      old.density != density;
}
