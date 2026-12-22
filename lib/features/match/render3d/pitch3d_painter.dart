import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import 'match_3d_frame.dart';
import 'match_camera.dart';
import 'math3d.dart';

/// Perspective 3D pitch painter. Pure Canvas: no external 3D engine needed.
///
/// Draws back-to-front (painter's algorithm): backdrop/stands, ad boards,
/// grass with mowing stripes, markings, goals, optional zone grid, player
/// figures and the ball with shadows, then a vignette.
class Pitch3DPainter extends CustomPainter {
  Pitch3DPainter({
    required this.frame,
    required this.camera,
    this.showZones = false,
    this.selectedId,
    this.cornerRadius = 10.0,
    this.lowEffects = false,
    this.tactical,
    this.flashType = Pitch3DFlashType.none,
    this.flashIntensity = 0.0,
    this.flashPhase = 0.0,
  });

  final Pitch3DFrame frame;
  final Pitch3DCamera camera;
  final bool showZones;
  final String? selectedId;
  final double cornerRadius;
  final bool lowEffects;
  final Pitch3DTacticalData? tactical;

  /// Event flash overlay (goal, save, block, card, foul).
  final Pitch3DFlashType flashType;
  final double flashIntensity;
  final double flashPhase;

  /// Visual height of a player figure in meters (~1.25x real height) so the
  /// pitch keeps realistic proportions while figures stay readable.
  static const double playerVisualHeight = 2.25;
  static const double ballVisualRadius = 0.29;

  /// Minimum on-screen figure height in logical pixels for tiny phone panels.
  static const double minFigurePixels = 14.0;

  /// Deterministic height variation from a player's appearance seed.
  static double heightScaleForSeed(int seed) => 0.95 + 0.10 * _hash(seed + 17);

  /// Effective on-screen figure height in logical pixels, clamped so figures
  /// stay readable on small panels without distorting wide-panel proportions.
  static double figureHeightPixels(
    double pixelsPerMeter,
    int seed, {
    double energy = 100.0,
  }) {
    final tired = 1.0 - (energy.clamp(0.0, 100.0) / 100.0);
    final raw =
        playerVisualHeight *
        heightScaleForSeed(seed) *
        pixelsPerMeter *
        (1.0 - 0.025 * tired);
    return math.max(raw, minFigurePixels);
  }

  static const Color _lineColor = Color(0xCCE9F3EC);

  static const List<Color> _skinPalette = <Color>[
    Color(0xFFF0C29E),
    Color(0xFFE7B88C),
    Color(0xFFD49B6A),
    Color(0xFFB97E52),
    Color(0xFF8C5A3A),
    Color(0xFF6B422A),
  ];
  static const List<Color> _hairPalette = <Color>[
    Color(0xFF1F1813),
    Color(0xFF2E2118),
    Color(0xFF4A3120),
    Color(0xFF7A5A32),
    Color(0xFFB08A4A),
    Color(0xFF3A3A3A),
  ];
  static const List<Color> _bootPalette = <Color>[
    Color(0xFF1D1D1D),
    Color(0xFFF2F2F2),
    Color(0xFFE0B11A),
    Color(0xFFD6453A),
    Color(0xFF2D6FE0),
    Color(0xFF2FA36B),
  ];
  // Gradient shaders only depend on the panel size, so cache them across
  // frames instead of rebuilding on every paint.
  static final Map<String, ui.Shader> _shaderCache = <String, ui.Shader>{};

  static ui.Shader _cachedShader(String key, ui.Shader Function() build) {
    final cached = _shaderCache[key];
    if (cached != null) return cached;
    if (_shaderCache.length > 48) _shaderCache.clear();
    final shader = build();
    _shaderCache[key] = shader;
    return shader;
  }

  static const Color _grassLight = Color(0xFF1F5237);
  static const Color _grassDark = Color(0xFF18422C);
  static const Color _grassSurround = Color(0xFF112B1E);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final proj = camera.projection(size.width, size.height);

    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(cornerRadius),
      ),
    );

    _paintBackdrop(canvas, size);
    final shakeX = camera.shakeX;
    final shakeY = camera.shakeY;
    if (shakeX != 0 || shakeY != 0) {
      canvas.save();
      canvas.translate(shakeX, shakeY);
    }
    _paintStands(canvas, size, proj);
    _paintSurround(canvas, proj);
    _paintAdBoards(canvas, proj);
    _paintBenches(canvas, proj);
    _paintPitch(canvas, proj);
    _paintPitchShadows(canvas, proj);
    _paintMarkings(canvas, proj);
    _paintGoals(canvas, proj);
    if (showZones) _paintZones(canvas, proj);
    if (tactical != null) _paintTactical(canvas, proj);
    _paintActors(canvas, proj);
    _paintParticles(canvas, proj);
    _paintFlash(canvas, size, proj);
    _paintWeather(canvas, size);
    if (shakeX != 0 || shakeY != 0) {
      canvas.restore();
    }
    _paintVignette(canvas, size);

    canvas.restore();
  }

  // ---------------------------------------------------------------------------
  // Event flash overlays
  // ---------------------------------------------------------------------------

  void _paintFlash(Canvas canvas, Size size, CameraProjection proj) {
    final intensity = flashIntensity.clamp(0.0, 1.0).toDouble();
    if (flashType == Pitch3DFlashType.none || intensity <= 0.001) return;
    final phase = flashPhase.clamp(0.0, 1.0).toDouble();
    switch (flashType) {
      case Pitch3DFlashType.goal:
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = AppColors.accent.withValues(alpha: 0.10 * intensity),
        );
        // Deterministic confetti for the goal celebration.
        const palette = <Color>[
          Color(0xFFF5C542),
          Color(0xFFE8B923),
          Colors.white,
          Color(0xFF3FBF8F),
          Color(0xFFE4574C),
        ];
        final confettiPieces = lowEffects ? 0 : (size.width < 480 ? 44 : 72);
        for (var i = 0; i < confettiPieces; i++) {
          final hx = _hash(i * 5 + 11);
          final hy = _hash(i * 5 + 12);
          final hs = _hash(i * 5 + 13);
          final hc = _hash(i * 5 + 14);
          final x =
              (hx * 1.12 - 0.06) * size.width +
              math.sin(phase * 6.0 + hs * 6.283) * 14.0;
          final y = ((hy + phase * (0.55 + hs * 0.8)) % 1.0) * size.height;
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(phase * 9.0 + hs * 6.283);
          canvas.drawRect(
            Rect.fromCenter(center: Offset.zero, width: 5.0, height: 3.0),
            Paint()
              ..color = palette[(hc * palette.length).floor() % palette.length]
                  .withValues(alpha: 0.85 * intensity),
          );
          canvas.restore();
        }
        final flashRect = Offset.zero & size;
        canvas.drawRect(
          flashRect,
          Paint()
            ..shader = RadialGradient(
              colors: [
                Colors.white.withValues(alpha: 0.16 * intensity),
                Colors.transparent,
              ],
            ).createShader(flashRect),
        );
        break;
      case Pitch3DFlashType.save:
      case Pitch3DFlashType.block:
        final q = proj.project(Vec3(frame.ball.x, frame.ball.y, frame.ball.z));
        final center = q == null
            ? Offset(size.width / 2, size.height / 2)
            : Offset(q.x, q.y);
        final color = flashType == Pitch3DFlashType.save
            ? AppColors.teal
            : AppColors.warning;
        final radius = size.height * (0.10 + 0.34 * phase);
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..color = color.withValues(alpha: 0.85 * intensity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6,
        );
        canvas.drawCircle(
          center,
          radius * 0.55,
          Paint()
            ..color = color.withValues(alpha: 0.35 * intensity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
        break;
      case Pitch3DFlashType.foul:
        canvas.drawRect(
          Offset.zero & size,
          Paint()
            ..color = AppColors.warning.withValues(alpha: 0.09 * intensity),
        );
        break;
      case Pitch3DFlashType.yellowCard:
      case Pitch3DFlashType.redCard:
        final isRed = flashType == Pitch3DFlashType.redCard;
        final cardWidth = size.height * 0.16;
        final cardHeight = size.height * 0.22;
        final center = Offset(size.width / 2, size.height * 0.30);
        final alpha = (intensity * 1.6).clamp(0.0, 1.0).toDouble();
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: center, width: cardWidth, height: cardHeight),
          Radius.circular(size.height * 0.02),
        );
        canvas.drawRRect(
          rect,
          Paint()..color = Colors.black.withValues(alpha: 0.22 * alpha),
        );
        canvas.drawRRect(
          rect.shift(const Offset(0, -1.5)),
          Paint()
            ..color = (isRed ? AppColors.danger : AppColors.gold).withValues(
              alpha: alpha,
            ),
        );
        break;
      case Pitch3DFlashType.none:
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // Scene layers
  // ---------------------------------------------------------------------------

  void _paintBackdrop(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final sizeKey = '${size.width.round()}x${size.height.round()}';
    final weather = frame.weather;
    final bgColors = switch (weather) {
      Pitch3DWeather.day => const [Color(0xFF173A4A), Color(0xFF1B4B38)],
      Pitch3DWeather.evening => const [Color(0xFF07110C), Color(0xFF0E1F16)],
      Pitch3DWeather.rain => const [Color(0xFF10181E), Color(0xFF182427)],
    };
    canvas.drawRect(
      rect,
      Paint()
        ..shader = _cachedShader(
          'bg|$sizeKey|${weather.name}',
          () => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: bgColors,
          ).createShader(rect),
        ),
    );
    // Soft floodlight glows in the top corners (stronger in the evening).
    final glowAlpha = weather == Pitch3DWeather.evening
        ? 0.28
        : (weather == Pitch3DWeather.rain ? 0.16 : 0.10);
    final glowColors = [
      Colors.white.withValues(alpha: glowAlpha),
      Colors.transparent,
    ];
    for (var i = 0; i < 2; i++) {
      final cx = i == 0 ? size.width * 0.1 : size.width * 0.9;
      final center = Offset(cx, size.height * 0.04);
      final radius = size.height * 0.55;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = _cachedShader(
            'glow|$sizeKey|$i|${weather.name}',
            () => RadialGradient(colors: glowColors)
                .createShader(Rect.fromCircle(center: center, radius: radius)),
          ),
      );
    }
    if (weather == Pitch3DWeather.evening) {
      // Subtle floodlight beams falling onto the pitch.
      final beamPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.045),
            Colors.transparent,
          ],
        ).createShader(rect);
      canvas.drawPath(
        Path()
          ..moveTo(size.width * 0.05, 0)
          ..lineTo(size.width * 0.22, 0)
          ..lineTo(size.width * 0.55, size.height)
          ..lineTo(size.width * 0.38, size.height)
          ..close(),
        beamPaint,
      );
      canvas.drawPath(
        Path()
          ..moveTo(size.width * 0.78, 0)
          ..lineTo(size.width * 0.95, 0)
          ..lineTo(size.width * 0.62, size.height)
          ..lineTo(size.width * 0.45, size.height)
          ..close(),
        beamPaint,
      );
    }
  }

  void _paintStands(Canvas canvas, Size size, CameraProjection proj) {
    final weatherDark = frame.weather == Pitch3DWeather.evening
        ? 1.0
        : (frame.weather == Pitch3DWeather.rain ? 0.88 : 0.72);
    Color shade(Color base) => Color.lerp(Colors.black, base, weatherDark)!;

    // Back wall of the far stand (wide enough to fill any viewport).
    final wall = _quadPath(proj, const [
      Vec3(-90, 99, 0),
      Vec3(195, 99, 0),
      Vec3(195, 99, 40),
      Vec3(-90, 99, 40),
    ]);
    if (wall != null) {
      canvas.drawPath(wall, Paint()..color = const Color(0xFF09140E));
    }
    // Lower tier behind the far touchline, split into club-coloured sectors.
    final tier = _quadPath(proj, const [
      Vec3(-90, 75, 0),
      Vec3(195, 75, 0),
      Vec3(195, 93, 14),
      Vec3(-90, 93, 14),
    ]);
    if (tier != null) {
      canvas.drawPath(tier, Paint()..color = shade(const Color(0xFF14261C)));
    }
    final homeSector = _quadPath(proj, const [
      Vec3(-40, 75.2, 0.5),
      Vec3(50, 75.2, 0.5),
      Vec3(50, 92.8, 13.5),
      Vec3(-40, 92.8, 13.5),
    ]);
    if (homeSector != null) {
      canvas.drawPath(
        homeSector,
        Paint()
          ..color = Color.lerp(frame.homeColor, const Color(0xFF0B1711), 0.42)!
              .withValues(alpha: 0.34),
      );
    }
    final awaySector = _quadPath(proj, const [
      Vec3(55, 75.2, 0.5),
      Vec3(145, 75.2, 0.5),
      Vec3(145, 92.8, 13.5),
      Vec3(55, 92.8, 13.5),
    ]);
    if (awaySector != null) {
      canvas.drawPath(
        awaySector,
        Paint()
          ..color = Color.lerp(frame.awayColor, const Color(0xFF0B1711), 0.42)!
              .withValues(alpha: 0.34),
      );
    }

    // End stands behind both goals (visible in behind-goal and tactical views).
    void endStand({
      required double frontX,
      required double backX,
      required Color tint,
    }) {
      final wallQuad = _quadPath(proj, [
        Vec3(backX, -4, 0),
        Vec3(backX, 72, 0),
        Vec3(backX, 72, 24),
        Vec3(backX, -4, 24),
      ]);
      if (wallQuad != null) {
        canvas.drawPath(
          wallQuad,
          Paint()..color = shade(const Color(0xFF09140E)),
        );
      }
      final tierQuad = _quadPath(proj, [
        Vec3(frontX, -2, 0),
        Vec3(frontX, 70, 0),
        Vec3(backX, 70, 15),
        Vec3(backX, -2, 15),
      ]);
      if (tierQuad != null) {
        canvas.drawPath(
          tierQuad,
          Paint()..color = shade(const Color(0xFF14261C)),
        );
      }
      final sectorQuad = _quadPath(proj, [
        Vec3(frontX + (backX - frontX) * 0.08, 2, 1.0),
        Vec3(frontX + (backX - frontX) * 0.08, 66, 1.0),
        Vec3(backX - (backX - frontX) * 0.08, 66, 13.6),
        Vec3(backX - (backX - frontX) * 0.08, 2, 13.6),
      ]);
      if (sectorQuad != null) {
        canvas.drawPath(
          sectorQuad,
          Paint()
            ..color = Color.lerp(tint, const Color(0xFF0B1711), 0.42)!
                .withValues(alpha: 0.30),
        );
      }
      final roofQuad = _quadPath(proj, [
        Vec3(frontX - (backX - frontX).sign * 0.5, -4, 17),
        Vec3(frontX - (backX - frontX).sign * 0.5, 72, 17),
        Vec3(backX, 72, 25),
        Vec3(backX, -4, 25),
      ]);
      if (roofQuad != null) {
        canvas.drawPath(
          roofQuad,
          Paint()..color = const Color(0xFF08120C).withValues(alpha: 0.9),
        );
      }
    }

    endStand(frontX: -18, backX: -30, tint: frame.homeColor);
    endStand(frontX: 123, backX: 135, tint: frame.awayColor);

    final roof = _quadPath(proj, const [
      Vec3(-90, 93, 14),
      Vec3(195, 93, 14),
      Vec3(195, 99, 40),
      Vec3(-90, 99, 40),
    ]);
    if (roof != null) {
      canvas.drawPath(roof, Paint()..color = const Color(0xFF08120C));
    }

    // Club banners hanging on the far stand.
    for (var i = 0; i < 8; i++) {
      final x0 = 14.0 + i * 10.0;
      final x1 = x0 + 7.6;
      final color = i.isEven
          ? Color.lerp(frame.homeColor, Colors.white, 0.12)!
          : Color.lerp(frame.awayColor, Colors.white, 0.12)!;
      final banner = _quadPath(proj, [
        Vec3(x0, 77.0, 3.2),
        Vec3(x1, 77.0, 3.2),
        Vec3(x1, 77.0, 6.4),
        Vec3(x0, 77.0, 6.4),
      ]);
      if (banner != null) {
        canvas.drawPath(
          banner,
          Paint()..color = shade(color).withValues(alpha: 0.92),
        );
        final stripe = _quadPath(proj, [
          Vec3(x0, 76.9, 4.4),
          Vec3(x1, 76.9, 4.4),
          Vec3(x1, 76.9, 5.0),
          Vec3(x0, 76.9, 5.0),
        ]);
        if (stripe != null) {
          canvas.drawPath(
            stripe,
            Paint()..color = Colors.white.withValues(alpha: 0.22),
          );
        }
      }
    }
    // VIP box in the centre of the far stand.
    final vip = _quadPath(proj, const [
      Vec3(45, 80.0, 8.0),
      Vec3(60, 80.0, 8.0),
      Vec3(60, 80.0, 12.0),
      Vec3(45, 80.0, 12.0),
    ]);
    if (vip != null) {
      canvas.drawPath(
        vip,
        Paint()..color = const Color(0xFF7FA6B8).withValues(alpha: 0.32),
      );
      canvas.drawPath(
        vip,
        Paint()
          ..color = AppColors.gold.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }

    // World-space crowd on the far tier and both end stands. Deterministic
    // hashing, batched by a small palette and reacting to goals.
    final cheer =
        flashType == Pitch3DFlashType.goal ? flashIntensity.clamp(0.0, 1.0) : 0.0;
    final phone = size.width < 480;
    final farCount = lowEffects ? (phone ? 34 : 52) : (phone ? 90 : 170);
    final endCount = lowEffects ? (phone ? 18 : 26) : (phone ? 44 : 84);
    final dotPaint = Paint();
    void scatter({
      required int count,
      required int salt,
      required Vec3 Function(double u, double v, double h3) place,
    }) {
      for (var i = 0; i < count; i++) {
        final h1 = _hash(i * 7 + salt + 1);
        final h2 = _hash(i * 7 + salt + 3);
        final h3 = _hash(i * 7 + salt + 5);
        final q = proj.project(place(h1, h2, h3));
        if (q == null) continue;
        final baseTint = h1 < 0.5 ? frame.homeColor : frame.awayColor;
        final base = h3 > 0.58 ? baseTint : Colors.white;
        final twinkle = 0.85 + 0.15 * math.sin(frame.time * 2.0 + h3 * 18.0);
        final alpha =
            ((0.12 + 0.30 * h3) * twinkle * (1.0 + cheer * 0.9)).clamp(0.0, 0.95);
        final scale = (q.pixelsPerMeter / 9.0).clamp(0.55, 1.35);
        final radius = (0.55 + 1.15 * h3) * scale * (1.0 + cheer * 0.35);
        dotPaint.color = base.withValues(alpha: alpha);
        canvas.drawCircle(Offset(q.x, q.y), radius, dotPaint);
        if (cheer > 0.20 && h2 > 0.70) {
          dotPaint.color = Colors.white.withValues(alpha: 0.55 * cheer);
          canvas.drawCircle(Offset(q.x, q.y), radius * 1.6, dotPaint);
        }
      }
    }

    scatter(
      count: farCount,
      salt: 11,
      place: (u, v, h3) {
        final y = 76.0 + v * 16.0;
        final z = 1.0 + (y - 75.0) * 14.0 / 18.0;
        return Vec3(-72.0 + u * 240.0, y, z);
      },
    );
    scatter(
      count: endCount,
      salt: 37,
      place: (u, v, h3) {
        final x = 123.3 + u * 10.5;
        final z = 1.0 + (x - 123.0) * 14.5 / 12.0;
        return Vec3(x, 2.0 + v * 64.0, z);
      },
    );
    scatter(
      count: endCount,
      salt: 73,
      place: (u, v, h3) {
        final x = -18.3 - u * 10.5;
        final z = 1.0 + (-18.0 - x) * 14.5 / 12.0;
        return Vec3(x, 2.0 + v * 64.0, z);
      },
    );
  }

  void _paintSurround(Canvas canvas, CameraProjection proj) {
    final surround = _quadPath(proj, const [
      Vec3(-7, -6, -0.01),
      Vec3(Pitch3DCamera.fieldLength + 7, -6, -0.01),
      Vec3(Pitch3DCamera.fieldLength + 7, 73, -0.01),
      Vec3(-7, 73, -0.01),
    ]);
    if (surround != null) {
      canvas.drawPath(surround, Paint()..color = _grassSurround);
    }
  }

  void _paintAdBoards(Canvas canvas, CameraProjection proj) {
    const segments = 7;
    const segmentLength = Pitch3DCamera.fieldLength / segments;
    final boardColors = <Color>[
      const Color(0xFF163227),
      Color.lerp(frame.homeColor, const Color(0xFF0B1711), 0.35)!,
      const Color(0xFF163227),
      Color.lerp(frame.awayColor, const Color(0xFF0B1711), 0.35)!,
    ];
    for (var i = 0; i < segments; i++) {
      final x0 = i * segmentLength;
      final x1 = x0 + segmentLength;
      final board = _quadPath(proj, [
        Vec3(x0, 74.5, 0),
        Vec3(x1, 74.5, 0),
        Vec3(x1, 74.5, 1.1),
        Vec3(x0, 74.5, 1.1),
      ]);
      if (board == null) continue;
      canvas.drawPath(
        board,
        Paint()..color = boardColors[i % boardColors.length],
      );
      final topLeft = proj.project(Vec3(x0, 74.5, 1.1));
      final topRight = proj.project(Vec3(x1, 74.5, 1.1));
      if (topLeft != null && topRight != null) {
        canvas.drawLine(
          Offset(topLeft.x, topLeft.y),
          Offset(topRight.x, topRight.y),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.12)
            ..strokeWidth = 1.2,
        );
      }
    }
  }

  void _paintBenches(Canvas canvas, CameraProjection proj) {
    void dugout(double x0, double x1, Color color) {
      const y = 71.2;
      final back = _quadPath(proj, [
        Vec3(x0, y, 0),
        Vec3(x1, y, 0),
        Vec3(x1, y, 2.2),
        Vec3(x0, y, 2.2),
      ]);
      if (back != null) {
        canvas.drawPath(
          back,
          Paint()..color = Color.lerp(color, const Color(0xFF0B1711), 0.35)!,
        );
      }
      final roof = _quadPath(proj, [
        Vec3(x0, y - 0.9, 2.3),
        Vec3(x1, y - 0.9, 2.3),
        Vec3(x1, y + 0.9, 2.7),
        Vec3(x0, y + 0.9, 2.7),
      ]);
      if (roof != null) {
        canvas.drawPath(
          roof,
          Paint()..color = const Color(0xFF0A1410).withValues(alpha: 0.92),
        );
      }
      // Seat backs as a bright strip under the roof.
      final seats = _quadPath(proj, [
        Vec3(x0 + 0.5, y - 0.05, 0.5),
        Vec3(x1 - 0.5, y - 0.05, 0.5),
        Vec3(x1 - 0.5, y - 0.05, 1.2),
        Vec3(x0 + 0.5, y - 0.05, 1.2),
      ]);
      if (seats != null) {
        canvas.drawPath(
          seats,
          Paint()..color = color.withValues(alpha: 0.35),
        );
      }
    }

    dugout(21.0, 40.0, frame.homeColor);
    dugout(65.0, 84.0, frame.awayColor);
  }

  void _paintPitchShadows(Canvas canvas, CameraProjection proj) {
    final strength = frame.weather == Pitch3DWeather.evening
        ? 0.16
        : (frame.weather == Pitch3DWeather.rain ? 0.07 : 0.10);
    final shadow = Paint()..color = Colors.black.withValues(alpha: strength);
    // Stand shadow along the far side of the pitch.
    final standShadow = _quadPath(proj, const [
      Vec3(-4, 59, 0.005),
      Vec3(Pitch3DCamera.fieldLength + 4, 59, 0.005),
      Vec3(Pitch3DCamera.fieldLength + 4, 69, 0.005),
      Vec3(-4, 69, 0.005),
    ]);
    if (standShadow != null) canvas.drawPath(standShadow, shadow);
    // Goal frame cast shadows angled into the pitch.
    for (final goal in [
      (0.0, 1.0),
      (Pitch3DCamera.fieldLength, -1.0),
    ]) {
      final gx = goal.$1;
      final dir = goal.$2;
      final goalShadow = _quadPath(proj, [
        Vec3(gx, 28, 0.005),
        Vec3(gx + dir * 5.0, 25, 0.005),
        Vec3(gx + dir * 5.0, 43, 0.005),
        Vec3(gx, 40, 0.005),
      ]);
      if (goalShadow != null) canvas.drawPath(goalShadow, shadow);
    }
  }

  void _paintWeather(Canvas canvas, Size size) {
    if (frame.weather == Pitch3DWeather.rain) {
      final t = frame.time;
      final streakPaint = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.0;
      final streakCount = lowEffects ? 16 : 48;
      for (var i = 0; i < streakCount; i++) {
        final h1 = _hash(i * 7 + 3);
        final h2 = _hash(i * 7 + 5);
        final h3 = _hash(i * 7 + 9);
        final x = ((h1 + t * 0.04 * (0.6 + h3)) % 1.0) * (size.width + 40) - 20;
        final y = ((h2 + t * (0.55 + 0.45 * h3)) % 1.0) * (size.height + 20) - 10;
        final length = 6.0 + 10.0 * h3;
        streakPaint.color = Colors.white.withValues(alpha: 0.10 + 0.14 * h2);
        canvas.drawLine(
          Offset(x, y),
          Offset(x - length * 0.35, y + length),
          streakPaint,
        );
      }
    }
    if (frame.weather != Pitch3DWeather.day) {
      final rect = Offset.zero & size;
      final sizeKey = '${size.width.round()}x${size.height.round()}';
      canvas.drawRect(
        rect,
        Paint()
          ..shader = _cachedShader(
            'fog|$sizeKey|${frame.weather.name}',
            () => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(
                  alpha: frame.weather == Pitch3DWeather.rain ? 0.09 : 0.04,
                ),
                Colors.transparent,
              ],
              stops: const [0.0, 0.42],
            ).createShader(rect),
          ),
      );
    }
  }

  void _paintPitch(Canvas canvas, CameraProjection proj) {
    const stripes = 10;
    const stripeWidth = Pitch3DCamera.fieldLength / stripes;
    final light = Paint()..color = _grassLight;
    final dark = Paint()..color = _grassDark;
    for (var i = 0; i < stripes; i++) {
      final x0 = i * stripeWidth;
      final x1 = x0 + stripeWidth;
      final quad = _quadPath(proj, [
        Vec3(x0, 0, 0),
        Vec3(x1, 0, 0),
        Vec3(x1, Pitch3DCamera.fieldWidth, 0),
        Vec3(x0, Pitch3DCamera.fieldWidth, 0),
      ]);
      if (quad == null) continue;
      canvas.drawPath(quad, i.isEven ? light : dark);
    }
    // Soft stadium light gradient over the grass (far side slightly brighter).
    final outline = _quadPath(proj, const [
      Vec3(0, 0, 0),
      Vec3(Pitch3DCamera.fieldLength, 0, 0),
      Vec3(Pitch3DCamera.fieldLength, Pitch3DCamera.fieldWidth, 0),
      Vec3(0, Pitch3DCamera.fieldWidth, 0),
    ]);
    if (outline != null) {
      final bounds = outline.getBounds();
      canvas.drawPath(
        outline,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: frame.weather == Pitch3DWeather.rain
                ? [
                    Colors.white.withValues(alpha: 0.08),
                    const Color(0xFF9FC4D8).withValues(alpha: 0.04),
                    Colors.black.withValues(alpha: 0.08),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.055),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.06),
                  ],
          ).createShader(bounds),
      );
      // Moving cloud shadow across the turf on a clear day.
      if (frame.weather == Pitch3DWeather.day && !lowEffects) {
        final sweep = ((frame.time * 1.6) % 180.0) - 40.0;
        final cloud = _quadPath(proj, [
          Vec3(sweep, 4, 0.03),
          Vec3(sweep + 34, 4, 0.03),
          Vec3(sweep + 46, 64, 0.03),
          Vec3(sweep + 12, 64, 0.03),
        ]);
        if (cloud != null) {
          canvas.drawPath(
            cloud,
            Paint()..color = Colors.black.withValues(alpha: 0.06),
          );
        }
      }
    }
  }

  void _paintMarkings(Canvas canvas, CameraProjection proj) {
    final paint = Paint()
      ..color = _lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    const length = Pitch3DCamera.fieldLength;
    const width = Pitch3DCamera.fieldWidth;

    // Outer boundary + halfway line.
    _line(canvas, proj, paint, const Vec3(0, 0, 0), Vec3(length, 0, 0));
    _line(
      canvas,
      proj,
      paint,
      Vec3(length, 0, 0),
      const Vec3(length, width, 0),
    );
    _line(
      canvas,
      proj,
      paint,
      const Vec3(length, width, 0),
      const Vec3(0, width, 0),
    );
    _line(canvas, proj, paint, const Vec3(0, width, 0), const Vec3(0, 0, 0));
    _line(
      canvas,
      proj,
      paint,
      const Vec3(52.5, 0, 0),
      const Vec3(52.5, width, 0),
    );

    // Center circle.
    _arc(
      canvas,
      proj,
      paint,
      centerX: 52.5,
      centerY: 34,
      radius: 9.15,
      from: 0,
      to: math.pi * 2,
    );
    // Penalty areas and six-yard boxes.
    _rect(canvas, proj, paint, 0, 13.84, 16.5, 54.16);
    _rect(canvas, proj, paint, 0, 24.84, 5.5, 43.16);
    _rect(canvas, proj, paint, length - 16.5, 13.84, length, 54.16);
    _rect(canvas, proj, paint, length - 5.5, 24.84, length, 43.16);
    // Penalty arcs (parts outside the penalty area).
    _arc(
      canvas,
      proj,
      paint,
      centerX: 11,
      centerY: 34,
      radius: 9.15,
      from: -0.925,
      to: 0.925,
    );
    _arc(
      canvas,
      proj,
      paint,
      centerX: length - 11,
      centerY: 34,
      radius: 9.15,
      from: math.pi - 0.925,
      to: math.pi + 0.925,
    );
    // Corner arcs.
    _arc(
      canvas,
      proj,
      paint,
      centerX: 0,
      centerY: 0,
      radius: 1.0,
      from: 0,
      to: math.pi / 2,
    );
    _arc(
      canvas,
      proj,
      paint,
      centerX: length,
      centerY: 0,
      radius: 1.0,
      from: math.pi / 2,
      to: math.pi,
    );
    _arc(
      canvas,
      proj,
      paint,
      centerX: 0,
      centerY: width,
      radius: 1.0,
      from: -math.pi / 2,
      to: 0,
    );
    _arc(
      canvas,
      proj,
      paint,
      centerX: length,
      centerY: width,
      radius: 1.0,
      from: math.pi,
      to: math.pi * 1.5,
    );

    // Spots.
    _spot(canvas, proj, 52.5, 34);
    _spot(canvas, proj, 11, 34);
    _spot(canvas, proj, length - 11, 34);
    // Corner flags.
    _cornerFlag(canvas, proj, 0, 0);
    _cornerFlag(canvas, proj, length, 0);
    _cornerFlag(canvas, proj, 0, width);
    _cornerFlag(canvas, proj, length, width);
  }

  void _cornerFlag(Canvas canvas, CameraProjection proj, double x, double y) {
    final base = proj.project(Vec3(x, y, 0));
    final top = proj.project(Vec3(x, y, 0.55));
    if (base == null || top == null) return;
    final wave = math.sin(frame.time * 3.2 + x * 0.3 + y * 0.2) * 1.3;
    canvas.drawLine(
      Offset(base.x, base.y),
      Offset(top.x, top.y),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.8)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
    final flag = Path()
      ..moveTo(top.x, top.y)
      ..lineTo(top.x + 5.5, top.y - 2.5 + wave)
      ..lineTo(top.x + 4.5, top.y + 3.5 + wave * 0.6)
      ..close();
    canvas.drawPath(flag, Paint()..color = AppColors.gold);
  }

  void _paintGoals(Canvas canvas, CameraProjection proj) {
    _goal(canvas, proj, goalX: 0, backX: -1.8);
    _goal(
      canvas,
      proj,
      goalX: Pitch3DCamera.fieldLength,
      backX: Pitch3DCamera.fieldLength + 1.8,
    );
  }

  void _goal(
    Canvas canvas,
    CameraProjection proj, {
    required double goalX,
    required double backX,
  }) {
    const halfWidth = 3.66;
    const height = 2.44;
    final y1 = 34 - halfWidth;
    final y2 = 34 + halfWidth;

    final framePaint = Paint()
      ..color = const Color(0xFFF4FAF6).withValues(alpha: 0.92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final netPaint = Paint()
      ..color = const Color(0xFFDCEBE1).withValues(alpha: 0.32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    // Front frame: posts and crossbar.
    _line(
      canvas,
      proj,
      framePaint,
      Vec3(goalX, y1, 0),
      Vec3(goalX, y1, height),
    );
    _line(
      canvas,
      proj,
      framePaint,
      Vec3(goalX, y2, 0),
      Vec3(goalX, y2, height),
    );
    _line(
      canvas,
      proj,
      framePaint,
      Vec3(goalX, y1, height),
      Vec3(goalX, y2, height),
    );
    // Back frame.
    _line(
      canvas,
      proj,
      framePaint,
      Vec3(backX, y1, 0),
      Vec3(backX, y1, height * 0.8),
    );
    _line(
      canvas,
      proj,
      framePaint,
      Vec3(backX, y2, 0),
      Vec3(backX, y2, height * 0.8),
    );
    _line(
      canvas,
      proj,
      framePaint,
      Vec3(backX, y1, height * 0.8),
      Vec3(backX, y2, height * 0.8),
    );
    // Top side edges.
    _line(
      canvas,
      proj,
      framePaint,
      Vec3(goalX, y1, height),
      Vec3(backX, y1, height * 0.8),
    );
    _line(
      canvas,
      proj,
      framePaint,
      Vec3(goalX, y2, height),
      Vec3(backX, y2, height * 0.8),
    );
    // Net grid on the back plane (bulges briefly after a goal).
    final ripple = flashType == Pitch3DFlashType.goal
        ? math.sin(flashPhase.clamp(0.0, 1.0) * math.pi) *
            flashIntensity.clamp(0.0, 1.0)
        : 0.0;
    final backDir = backX < goalX ? -1.0 : 1.0;
    for (var i = 1; i < 8; i++) {
      final t = i / 8;
      final y = y1 + (y2 - y1) * t;
      final bulgeX = backX + backDir * ripple * 0.8 * math.sin(t * math.pi);
      _line(
        canvas,
        proj,
        netPaint,
        Vec3(bulgeX, y, 0),
        Vec3(bulgeX, y, height * 0.8),
      );
    }
    for (var i = 1; i < 4; i++) {
      final z = height * 0.8 * i / 4;
      _line(canvas, proj, netPaint, Vec3(backX, y1, z), Vec3(backX, y2, z));
    }
    // Net side panels (two slanted lines per side).
    for (final y in [y1, y2]) {
      for (var i = 1; i < 4; i++) {
        final t = i / 4;
        final x = goalX + (backX - goalX) * t;
        final z = height + (height * 0.8 - height) * t;
        _line(canvas, proj, netPaint, Vec3(x, y, 0), Vec3(x, y, z));
      }
    }
  }

  void _paintZones(Canvas canvas, CameraProjection proj) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    const length = Pitch3DCamera.fieldLength;
    const width = Pitch3DCamera.fieldWidth;
    for (final x in [
      length / 5,
      length * 2 / 5,
      length * 3 / 5,
      length * 4 / 5,
    ]) {
      _line(canvas, proj, paint, Vec3(x, 0, 0.01), Vec3(x, width, 0.01));
    }
    for (final y in [width / 3, width * 2 / 3]) {
      _line(canvas, proj, paint, Vec3(0, y, 0.01), Vec3(length, y, 0.01));
    }
  }

  void _paintActors(Canvas canvas, CameraProjection proj) {
    final actors = <_Actor>[];
    for (final p in frame.players) {
      actors.add(_Actor(depth: proj.depthOf(Vec3(p.x, p.y, 0)), player: p));
    }
    final ball = frame.ball;
    actors.add(
      _Actor(depth: proj.depthOf(Vec3(ball.x, ball.y, 0)), isBall: true),
    );
    // Referee follows the play diagonally; assistant referee runs the far line.
    // The view supplies fully animated officials; fall back to ball-derived
    // motion when the painter is used directly (tests/previews).
    final referee = frame.referee ?? _fallbackReferee(ball);
    actors.add(
      _Actor(
        depth: proj.depthOf(Vec3(referee.x, referee.y, 0)),
        player: referee,
      ),
    );
    final linesman = frame.linesman ?? _fallbackLinesman(ball);
    actors.add(
      _Actor(
        depth: proj.depthOf(Vec3(linesman.x, linesman.y, 0)),
        player: linesman,
      ),
    );
    // Coaching staff standing by the dugouts.
    for (final x in const [36.0, 74.0]) {
      actors.add(
        _Actor(
          depth: proj.depthOf(Vec3(x, 71.5, 0)),
          player: Pitch3DPlayer(
            id: '__staff-$x',
            name: '',
            slot: '',
            isHome: x < 50,
            x: x,
            y: 71.5,
            vx: 0,
            vy: 0,
            facing: 0,
            stride: 0,
            shirtColor: const Color(0xFF1E2226),
            shortsColor: const Color(0xFF17191C),
            trimColor: Color.lerp(
              x < 50 ? frame.homeColor : frame.awayColor,
              Colors.white,
              0.25,
            )!,
            appearanceSeed: 0,
          ),
        ),
      );
    }
    actors.sort((a, b) => b.depth.compareTo(a.depth));

    for (final actor in actors) {
      if (actor.isBall) {
        _paintBall(canvas, proj, ball);
      } else if (actor.player != null) {
        _paintPlayer(canvas, proj, actor.player!);
        if (actor.player!.id == '__linesman') {
          _paintLinesmanFlag(canvas, proj, actor.player!);
        }
      }
    }
  }

  Pitch3DPlayer _fallbackReferee(Pitch3DBall ball) {
    final (refX, refY) = refereePositionForBall(ball.x, ball.y);
    final speed = math.sqrt(ball.vx * ball.vx + ball.vy * ball.vy);
    final refSpeed = speed * 0.7;
    return Pitch3DPlayer(
      id: '__referee',
      name: '',
      slot: '',
      isHome: true,
      x: refX,
      y: refY,
      vx: refSpeed > 0.3 ? ball.vx * 0.7 : 0,
      vy: refSpeed > 0.3 ? ball.vy * 0.7 : 0,
      facing: speed > 0.5
          ? math.atan2(ball.vy, ball.vx).toDouble()
          : math.atan2(ball.y - refY, ball.x - refX).toDouble(),
      stride: refSpeed > 0.3 ? frame.time * (3.2 + refSpeed * 0.45) : 0,
      shirtColor: const Color(0xFF23262B),
      shortsColor: const Color(0xFF15171A),
      trimColor: const Color(0xFFE6C84A),
      appearanceSeed: 0,
    );
  }

  Pitch3DPlayer _fallbackLinesman(Pitch3DBall ball) {
    final (linesX, linesY) = linesmanPositionForBall(ball.x, ball.y);
    final speed = math.sqrt(ball.vx * ball.vx + ball.vy * ball.vy);
    final runSpeed = speed * 0.45;
    return Pitch3DPlayer(
      id: '__linesman',
      name: '',
      slot: '',
      isHome: true,
      x: linesX,
      y: linesY,
      vx: runSpeed > 0.3 ? ball.vx * 0.45 : 0,
      vy: 0,
      facing: speed > 0.5
          ? (ball.vx >= 0 ? 0.0 : math.pi)
          : (ball.x >= linesX ? 0.0 : math.pi),
      stride: runSpeed > 0.3 ? frame.time * (3.0 + runSpeed * 0.45) : 0,
      shirtColor: const Color(0xFFF2D13A),
      shortsColor: const Color(0xFF17191C),
      trimColor: const Color(0xFF1B1D20),
      appearanceSeed: 0,
    );
  }

  void _paintLinesmanFlag(
    Canvas canvas,
    CameraProjection proj,
    Pitch3DPlayer p,
  ) {
    final ground = proj.project(Vec3(p.x, p.y, 0));
    if (ground == null) return;
    final h = figureHeightPixels(
      ground.pixelsPerMeter,
      p.appearanceSeed,
      energy: p.energy,
    );
    final raised = frame.offsideFlag ? 1.24 : 1.02;
    final top = Offset(ground.x, ground.y - h * raised);
    final bottom = Offset(ground.x, ground.y - h * 0.68);
    canvas.drawLine(
      bottom,
      top,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
    final flap = math.sin(frame.time * 7.0) * 1.2;
    final flag = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(top.dx + 8.0, top.dy + 1.8 + flap)
      ..lineTo(top.dx + 6.5, top.dy + 6.5 - flap * 0.5)
      ..close();
    canvas.drawPath(flag, Paint()..color = const Color(0xFFF2D13A));
  }

  void _paintTactical(Canvas canvas, CameraProjection proj) {
    final data = tactical;
    if (data == null) return;
    // Team heatmap (8 columns x 6 rows).
    if (data.heat.length == 48) {
      const cellW = Pitch3DCamera.fieldLength / 8.0;
      const cellH = Pitch3DCamera.fieldWidth / 6.0;
      for (var row = 0; row < 6; row++) {
        for (var col = 0; col < 8; col++) {
          final intensity = data.heat[row * 8 + col].clamp(0.0, 1.0);
          if (intensity <= 0.05) continue;
          final x0 = col * cellW;
          final y0 = row * cellH;
          final quad = _quadPath(proj, [
            Vec3(x0, y0, 0.02),
            Vec3(x0 + cellW, y0, 0.02),
            Vec3(x0 + cellW, y0 + cellH, 0.02),
            Vec3(x0, y0 + cellH, 0.02),
          ]);
          if (quad == null) continue;
          final color = Color.lerp(AppColors.teal, AppColors.danger, intensity)!;
          canvas.drawPath(
            quad,
            Paint()
              ..color = color.withValues(
                alpha: (0.05 + 0.20 * intensity).clamp(0.0, 1.0),
              ),
          );
        }
      }
    }
    // Offside line.
    if (data.offsideX != null) {
      final x = data.offsideX!;
      final offsidePaint = Paint()
        ..color = AppColors.warning.withValues(alpha: 0.75)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      for (double y = 0; y < Pitch3DCamera.fieldWidth; y += 3.2) {
        _line(
          canvas,
          proj,
          offsidePaint,
          Vec3(x, y, 0.05),
          Vec3(x, math.min(Pitch3DCamera.fieldWidth, y + 1.9), 0.05),
        );
      }
    }
    // Pressing / marking radius around the ball.
    if (data.pressX != null && data.pressY != null) {
      final path = Path();
      var started = false;
      const segments = 32;
      for (var i = 0; i <= segments; i++) {
        final angle = i / segments * math.pi * 2.0;
        final q = proj.project(
          Vec3(
            data.pressX! + math.cos(angle) * data.pressRadius,
            data.pressY! + math.sin(angle) * data.pressRadius,
            0.04,
          ),
        );
        if (q == null) continue;
        if (!started) {
          path.moveTo(q.x, q.y);
          started = true;
        } else {
          path.lineTo(q.x, q.y);
        }
      }
      if (started) {
        canvas.drawPath(
          path,
          Paint()
            ..color = AppColors.accent.withValues(alpha: 0.62)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    }
    // Suggested pass lines with interception risk colour.
    Pitch3DPlayer? find(String id) {
      for (final p in frame.players) {
        if (p.id == id) return p;
      }
      return null;
    }

    for (final line in data.passLines) {
      final from = find(line.fromId);
      final to = find(line.toId);
      if (from == null || to == null) continue;
      final a = proj.project(Vec3(from.x, from.y, 0.06));
      final b = proj.project(Vec3(to.x, to.y, 0.06));
      if (a == null || b == null) continue;
      final color = line.risk < 0.35
          ? AppColors.teal
          : (line.risk < 0.70 ? AppColors.warning : AppColors.danger);
      _dashedScreenLine(
        canvas,
        Offset(a.x, a.y),
        Offset(b.x, b.y),
        color.withValues(alpha: 0.85),
        width: 1.7,
        dash: 7.0,
        gap: 4.5,
      );
      canvas.drawCircle(
        Offset(b.x, b.y),
        3.2,
        Paint()
          ..color = color.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    // Selected player intent / facing arrow.
    if (data.intentFromId != null &&
        data.intentX != null &&
        data.intentY != null) {
      final from = find(data.intentFromId!);
      if (from != null) {
        final a = proj.project(Vec3(from.x, from.y, 0.07));
        final b = proj.project(Vec3(data.intentX!, data.intentY!, 0.07));
        if (a != null && b != null) {
          final color = AppColors.accent.withValues(alpha: 0.9);
          _dashedScreenLine(
            canvas,
            Offset(a.x, a.y),
            Offset(b.x, b.y),
            color,
            width: 2.0,
            dash: 6.0,
            gap: 3.5,
          );
          final dir = Offset(b.x - a.x, b.y - a.y);
          final len = dir.distance;
          if (len > 4) {
            final unit = dir / len;
            final normal = Offset(-unit.dy, unit.dx);
            final tip = Offset(b.x, b.y);
            final base = tip - unit * 7.0;
            final arrow = Path()
              ..moveTo(tip.dx, tip.dy)
              ..lineTo(base.dx + normal.dx * 3.5, base.dy + normal.dy * 3.5)
              ..lineTo(base.dx - normal.dx * 3.5, base.dy - normal.dy * 3.5)
              ..close();
            canvas.drawPath(arrow, Paint()..color = color);
          }
        }
      }
    }
  }

  void _dashedScreenLine(
    Canvas canvas,
    Offset a,
    Offset b,
    Color color, {
    double width = 1.6,
    double dash = 7.0,
    double gap = 4.5,
  }) {
    final total = (b - a).distance;
    if (total <= 0.01) return;
    final dir = (b - a) / total;
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    var distance = 0.0;
    while (distance < total) {
      final start = a + dir * distance;
      final end = a + dir * math.min(total, distance + dash);
      canvas.drawLine(start, end, paint);
      distance += dash + gap;
    }
  }

  void _paintPlayer(Canvas canvas, CameraProjection proj, Pitch3DPlayer p) {
    final foot = proj.project(Vec3(p.x, p.y, 0));
    if (foot == null) return;
    final fx = foot.x;
    final fy = foot.y;
    final seed = p.appearanceSeed;
    final build = 0.92 + 0.16 * _hash(seed + 31);
    final skin = _skinPalette[(_hash(seed + 53) * _skinPalette.length)
        .floor()
        .clamp(0, _skinPalette.length - 1)];
    final hairColor = _hairPalette[(_hash(seed + 71) * _hairPalette.length)
        .floor()
        .clamp(0, _hairPalette.length - 1)];
    final hairStyle = seed == 0 ? 0 : (seed ~/ 13).abs() % 5;
    final boot = _bootPalette[(_hash(seed + 97) * _bootPalette.length)
        .floor()
        .clamp(0, _bootPalette.length - 1)];
    final pattern = seed == 0 ? 0 : (seed ~/ 29).abs() % 4;
    final energy = (p.energy.clamp(0.0, 100.0) / 100.0).toDouble();
    final tired = 1.0 - energy;
    final h = figureHeightPixels(
      foot.pixelsPerMeter,
      seed,
      energy: p.energy,
    );
    if (h < 5) return;

    final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
    final faceDir = math.cos(p.facing) >= 0 ? 1.0 : -1.0;
    final depthDir = math.sin(p.facing);
    final frontView = depthDir < -0.42;
    final backView = depthDir > 0.38;
    final widthMod = 0.86 + 0.14 * depthDir.abs();
    final light = _shadowDirection();
    final shadowShift = Offset(light.dx * h * 0.20, light.dy * h * 0.08);
    final shadowAlpha = frame.weather == Pitch3DWeather.evening
        ? 0.34
        : (frame.weather == Pitch3DWeather.rain ? 0.18 : 0.25);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(fx + shadowShift.dx, fy + shadowShift.dy),
        width: h * (0.72 + 0.16 * light.distance) * build,
        height: h * 0.24,
      ),
      Paint()..color = Colors.black.withValues(alpha: shadowAlpha),
    );

    final isSelected = p.selected || p.id == selectedId;
    if (isSelected) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(fx, fy),
          width: h * 1.05,
          height: h * 0.38,
        ),
        Paint()..color = AppColors.accent.withValues(alpha: 0.16),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(fx, fy),
          width: h * 1.05,
          height: h * 0.38,
        ),
        Paint()
          ..color = AppColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    } else if (p.isOwner) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(fx, fy),
          width: h * 0.86,
          height: h * 0.30,
        ),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }

    final runIntensity = (speed / 8.0).clamp(0.0, 1.0).toDouble();
    final posePhase = p.posePhase.clamp(0.0, 1.0).toDouble();
    final current = _poseFactors(p.pose, posePhase);
    final previousPosePhase = p.previousPosePhase.clamp(0.0, 1.0).toDouble();
    final previous = _poseFactors(p.previousPose, previousPosePhase);
    final blendRaw = p.poseBlend.clamp(0.0, 1.0).toDouble();
    final blend = blendRaw * blendRaw * (3.0 - 2.0 * blendRaw);
    var pose = _PoseFactors.lerp(previous, current, blend);
    if (flashIntensity > 0.05 &&
        p.id == '__referee' &&
        (flashType == Pitch3DFlashType.yellowCard ||
            flashType == Pitch3DFlashType.redCard)) {
      pose = _poseFactors(Pitch3DPose.card, 0.5);
    }
    final gkReady =
        p.isGoalkeeper && p.pose == Pitch3DPose.run && speed < 1.2 ? 1.0 : 0.0;
    final idleAmt =
        (1.0 - (speed / 1.4).clamp(0.0, 1.0)).toDouble() *
        (p.pose == Pitch3DPose.run || p.pose == Pitch3DPose.celebrate
            ? 1.0
            : 0.35);
    final idleBob =
        math.sin(frame.time * 2.1 + seed * 0.7) * 0.006 * h * idleAmt;
    final sway =
        math.sin(frame.time * 1.25 + seed * 0.31) * 0.006 * h * idleAmt;
    final crouch = (pose.crouch + gkReady * 0.30).clamp(0.0, 1.0).toDouble();
    final drop = 0.26 * h * crouch;
    final moveDir = speed > 0.5 ? (p.vx >= 0 ? 1.0 : -1.0) : faceDir;
    final lean =
        moveDir * (0.010 + 0.030 * runIntensity + 0.020 * tired) * h +
        faceDir * pose.lean * h +
        sway;
    final bodyRotation = faceDir *
        (pose.dive * 1.15 -
            pose.tackle * 0.5 -
            pose.slide * 1.05 +
            pose.fall * 1.30);
    final bodyOffsetY = h *
        (-0.10 * pose.dive -
            0.18 * pose.header +
            0.10 * pose.tackle +
            0.18 * pose.slide +
            0.22 * pose.fall -
            0.10 * pose.bounce);

    final gait = ((speed - 0.1) / 1.1).clamp(0.0, 1.0).toDouble();
    final strideAmp =
        (0.035 + 0.085 * runIntensity) * gait * (1.0 - 0.30 * tired) * h;
    final legSwing = math.sin(p.stride) * strideAmp;
    final hipY = fy - 0.47 * h + drop;
    final leftHip = Offset(fx - 0.06 * h * build * widthMod, hipY);
    final rightHip = Offset(fx + 0.06 * h * build * widthMod, hipY);
    final liftAmp = runIntensity * (1.0 - 0.30 * tired) * h;
    double footLift(double phase) {
      final swingForward = math.max(0.0, math.cos(phase));
      final trailing = math.max(0.0, -math.sin(phase));
      return (swingForward * 0.085 + trailing * 0.045) * liftAmp;
    }

    var leftFoot = Offset(
      fx - 0.07 * h * build * widthMod - legSwing,
      fy - 0.02 * h - footLift(p.stride + math.pi) - 0.05 * h * pose.header,
    );
    var rightFoot = Offset(
      fx + 0.07 * h * build * widthMod + legSwing,
      fy - 0.02 * h - footLift(p.stride) - 0.05 * h * pose.header,
    );
    if (pose.kickForward > 0.001 || pose.kickBack > 0.001) {
      final targetX =
          faceDir * (pose.kickForward * 0.48 - pose.kickBack * 0.30) * h;
      final targetY = -(pose.kickForward * 0.36 + pose.kickBack * 0.22) * h;
      if (faceDir >= 0) {
        rightFoot = Offset(
          fx + 0.07 * h * build + targetX,
          fy - 0.02 * h + targetY,
        );
      } else {
        leftFoot = Offset(
          fx - 0.07 * h * build + targetX,
          fy - 0.02 * h + targetY,
        );
      }
    }
    if (pose.slide > 0.001) {
      final shift = faceDir * 0.30 * h * pose.slide;
      leftFoot = Offset(
        leftFoot.dx + shift,
        leftFoot.dy - 0.06 * h * pose.slide,
      );
      rightFoot = Offset(
        rightFoot.dx + shift,
        rightFoot.dy - 0.02 * h * pose.slide,
      );
    }
    // Two-bone leg IK: place the knee between hip and foot, bending forward
    // in the facing direction so knees visibly flex during the run cycle.
    Offset kneeFor(Offset hip, Offset foot) {
      final dx = foot.dx - hip.dx;
      final dy = foot.dy - hip.dy;
      final distance = math.sqrt(dx * dx + dy * dy);
      final thigh = 0.23 * h;
      final shin = 0.23 * h;
      if (distance < 1e-4) return Offset(hip.dx, hip.dy + thigh);
      final d = distance.clamp((thigh - shin).abs() + 1e-3, thigh + shin - 1e-3);
      final ux = dx / distance;
      final uy = dy / distance;
      final along = (thigh * thigh - shin * shin + d * d) / (2 * d);
      final bend = math.sqrt(math.max(0.0, thigh * thigh - along * along));
      final perpA = Offset(-uy, ux);
      final perpB = Offset(uy, -ux);
      final perp = (perpA.dx * faceDir >= perpB.dx * faceDir) ? perpA : perpB;
      return Offset(
        hip.dx + ux * along + perp.dx * bend,
        hip.dy + uy * along + perp.dy * bend,
      );
    }

    final leftKnee = kneeFor(leftHip, leftFoot);
    final rightKnee = kneeFor(rightHip, rightFoot);

    // Body transform for dive/tackle/slide/header (shadow and rings stay on grass).
    canvas.save();
    if (bodyRotation != 0 || bodyOffsetY != 0) {
      canvas.translate(fx, fy + bodyOffsetY);
      if (bodyRotation != 0) canvas.rotate(bodyRotation);
      canvas.translate(-fx, -fy);
    }

    final paint = Paint();
    final strokePaint = Paint()..style = PaintingStyle.stroke;

    // Soft dark contour behind the legs for readability on sunlit/rainy grass.
    if (!lowEffects) {
      strokePaint
        ..color = Colors.black.withValues(alpha: 0.22)
        ..strokeWidth = 0.105 * h
        ..strokeCap = StrokeCap.round;
      for (final leg in [
        (leftHip, leftKnee, leftFoot),
        (rightHip, rightKnee, rightFoot),
      ]) {
        canvas.drawLine(leg.$1, leg.$2, strokePaint);
        canvas.drawLine(leg.$2, leg.$3, strokePaint);
      }
    }

    // Legs: skin thighs, club socks, personal boots.
    strokePaint
      ..color = skin
      ..strokeWidth = 0.082 * h
      ..strokeCap = StrokeCap.round;
    final legPaint = strokePaint;
    for (final leg in [
      (leftHip, leftKnee, leftFoot),
      (rightHip, rightKnee, rightFoot),
    ]) {
      canvas.drawLine(leg.$1, leg.$2, legPaint);
      canvas.drawLine(leg.$2, leg.$3, legPaint);
    }
    strokePaint
      ..color = p.trimColor
      ..strokeWidth = 0.086 * h;
    for (final leg in [
      (leftHip, leftKnee, leftFoot),
      (rightHip, rightKnee, rightFoot),
    ]) {
      final sockStart = Offset.lerp(leg.$3, leg.$2, 0.52)!;
      canvas.drawLine(sockStart, leg.$3, legPaint);
    }
    paint.color = boot;
    canvas.drawOval(
      Rect.fromCenter(
        center: leftFoot.translate(faceDir * 0.02 * h, 0.005 * h),
        width: 0.11 * h,
        height: 0.055 * h,
      ),
      paint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: rightFoot.translate(faceDir * 0.02 * h, 0.005 * h),
        width: 0.11 * h,
        height: 0.055 * h,
      ),
      paint,
    );

    // Shorts with a club-colour side stripe.
    final shortsRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(fx, fy - 0.56 * h + drop),
        width: 0.32 * h * build * widthMod,
        height: 0.17 * h,
      ),
      Radius.circular(0.05 * h),
    );
    if (!lowEffects) {
      paint
        ..color = Colors.black.withValues(alpha: 0.20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.022 * h;
      canvas.drawRRect(shortsRect.inflate(0.006 * h), paint);
      paint.style = PaintingStyle.fill;
    }
    paint.color = p.shortsColor;
    canvas.drawRRect(shortsRect, paint);
    paint.color = p.trimColor.withValues(alpha: 0.85);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(fx - 0.145 * h * build * widthMod, fy - 0.56 * h + drop),
          width: 0.035 * h,
          height: 0.15 * h,
        ),
        Radius.circular(0.015 * h),
      ),
      paint,
    );

    // Arms: swing while running, raised when celebrating / throwing in,
    // forward when catching or pressing, hands are skinned.
    final armSwing = -legSwing * 0.55;
    final leftShoulder = Offset(
      fx - 0.16 * h * build * widthMod + lean,
      fy - 0.84 * h + drop,
    );
    final rightShoulder = Offset(
      fx + 0.16 * h * build * widthMod + lean,
      fy - 0.84 * h + drop,
    );
    final wave = math.sin(posePhase * math.pi * 2.0) * 0.04 * h;
    final runningLeft = Offset(
      fx - 0.19 * h * widthMod + armSwing,
      fy - 0.60 * h + drop + 0.03 * h * tired,
    );
    final runningRight = Offset(
      fx + 0.19 * h * widthMod - armSwing,
      fy - 0.60 * h + drop + 0.03 * h * tired,
    );
    final raisedLeft = Offset(fx - 0.22 * h, fy - 1.06 * h + drop + wave);
    final raisedRight = Offset(fx + 0.22 * h, fy - 1.06 * h + drop - wave);
    final celebrate = pose.celebrate.clamp(0.0, 1.0).toDouble();
    var leftHand = Offset.lerp(runningLeft, raisedLeft, celebrate)!;
    var rightHand = Offset.lerp(runningRight, raisedRight, celebrate)!;
    final upAmt = (pose.armsUp + pose.throwIn).clamp(0.0, 1.0).toDouble();
    if (upAmt > 0.001) {
      final throwPhase = pose.throwIn.clamp(0.0, 1.0).toDouble();
      final release = throwPhase > 0.45 ? (throwPhase - 0.45) / 0.55 : 0.0;
      final upLeft = Offset(
        fx - 0.19 * h + faceDir * 0.22 * h * release,
        fy - 1.18 * h + drop + 0.10 * h * release,
      );
      final upRight = Offset(
        fx + 0.19 * h + faceDir * 0.22 * h * release,
        fy - 1.18 * h + drop + 0.10 * h * release,
      );
      leftHand = Offset.lerp(leftHand, upLeft, upAmt)!;
      rightHand = Offset.lerp(rightHand, upRight, upAmt)!;
    }
    final fwd = (pose.armsForward + gkReady * 0.45).clamp(0.0, 1.0).toDouble();
    if (fwd > 0.001) {
      final fwdLeft = Offset(
        fx - 0.06 * h * widthMod + faceDir * (0.14 + 0.12 * fwd) * h,
        fy - 0.66 * h + drop,
      );
      final fwdRight = Offset(
        fx + 0.06 * h * widthMod + faceDir * (0.14 + 0.12 * fwd) * h,
        fy - 0.66 * h + drop,
      );
      leftHand = Offset.lerp(leftHand, fwdLeft, fwd)!;
      rightHand = Offset.lerp(rightHand, fwdRight, fwd)!;
    }
    if (pose.dive > 0.001) {
      final diveHand = Offset(
        fx + faceDir * 0.34 * h,
        fy - 0.86 * h + drop,
      );
      leftHand = Offset.lerp(leftHand, diveHand, pose.dive * 0.8)!;
      rightHand = Offset.lerp(rightHand, diveHand, pose.dive * 0.8)!;
    }
    final holdCard = pose.holdCard.clamp(0.0, 1.0).toDouble();
    if (holdCard > 0.001) {
      final cardHand = Offset(fx + 0.18 * h, fy - 1.22 * h + drop);
      rightHand = Offset.lerp(rightHand, cardHand, holdCard)!;
    }
    if (!lowEffects) {
      strokePaint
        ..color = Colors.black.withValues(alpha: 0.20)
        ..strokeWidth = 0.10 * h
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(leftShoulder, leftHand, strokePaint);
      canvas.drawLine(rightShoulder, rightHand, strokePaint);
    }
    strokePaint
      ..color = p.shirtColor
      ..strokeWidth = 0.075 * h
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(leftShoulder, leftHand, strokePaint);
    canvas.drawLine(rightShoulder, rightHand, strokePaint);
    // Sleeve cuffs in trim colour.
    strokePaint
      ..color = p.trimColor
      ..strokeWidth = 0.078 * h;
    canvas.drawLine(
      leftShoulder,
      Offset.lerp(leftShoulder, leftHand, 0.34)!,
      strokePaint,
    );
    canvas.drawLine(
      rightShoulder,
      Offset.lerp(rightShoulder, rightHand, 0.34)!,
      strokePaint,
    );
    paint.color = skin;
    canvas.drawCircle(leftHand, 0.036 * h, paint);
    canvas.drawCircle(rightHand, 0.036 * h, paint);
    if (holdCard > 0.5 &&
        (flashType == Pitch3DFlashType.yellowCard ||
            flashType == Pitch3DFlashType.redCard)) {
      final cardColor = flashType == Pitch3DFlashType.redCard
          ? AppColors.danger
          : AppColors.gold;
      paint.color = cardColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: rightHand.translate(0, -0.06 * h),
            width: 0.075 * h,
            height: 0.11 * h,
          ),
          Radius.circular(0.012 * h),
        ),
        paint,
      );
    }

    // Torso with deterministic kit pattern.
    final torsoCenter = Offset(fx + lean, fy - 0.75 * h + drop - idleBob);
    final torsoRRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: torsoCenter,
        width: 0.36 * h * build * widthMod,
        height: 0.32 * h,
      ),
      Radius.circular(0.09 * h),
    );
    if (!lowEffects) {
      paint
        ..color = Colors.black.withValues(alpha: 0.20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.022 * h;
      canvas.drawRRect(torsoRRect.inflate(0.006 * h), paint);
      paint.style = PaintingStyle.fill;
    }
    paint.color = p.shirtColor;
    canvas.drawRRect(torsoRRect, paint);
    if (pattern != 0) {
      canvas.save();
      canvas.clipRRect(torsoRRect);
      paint.color = p.trimColor.withValues(alpha: 0.85);
      final torsoRect = torsoRRect.outerRect;
      if (pattern == 1) {
        for (var i = 1; i <= 3; i++) {
          final x = torsoRect.left + torsoRect.width * i / 4.0;
          canvas.drawRect(
            Rect.fromLTWH(
              x - 0.018 * h,
              torsoRect.top,
              0.036 * h,
              torsoRect.height,
            ),
            paint,
          );
        }
      } else if (pattern == 2) {
        canvas.drawRect(
          Rect.fromLTWH(
            torsoRect.left,
            torsoCenter.dy - 0.045 * h,
            torsoRect.width,
            0.09 * h,
          ),
          paint,
        );
      } else {
        final sash = Path()
          ..moveTo(torsoRect.left, torsoRect.bottom)
          ..lineTo(torsoRect.left + torsoRect.width * 0.45, torsoRect.top)
          ..lineTo(torsoRect.left + torsoRect.width * 0.7, torsoRect.top)
          ..lineTo(torsoRect.left, torsoRect.bottom - torsoRect.height * 0.25)
          ..close();
        canvas.drawPath(sash, paint);
      }
      canvas.restore();
    }
    // Shoulder trim in the secondary kit colour + collar V.
    paint.color = p.trimColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(torsoCenter.dx, fy - 0.885 * h + drop - idleBob),
          width: 0.37 * h * build * widthMod,
          height: 0.065 * h,
        ),
        Radius.circular(0.03 * h),
      ),
      paint,
    );
    strokePaint
      ..color = p.trimColor
      ..strokeWidth = 0.022 * h
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(torsoCenter.dx - 0.055 * h, fy - 0.88 * h + drop - idleBob),
      Offset(torsoCenter.dx, fy - 0.82 * h + drop - idleBob),
      strokePaint,
    );
    canvas.drawLine(
      Offset(torsoCenter.dx + 0.055 * h, fy - 0.88 * h + drop - idleBob),
      Offset(torsoCenter.dx, fy - 0.82 * h + drop - idleBob),
      strokePaint,
    );
    // Shirt number (bigger on the back view, hidden on the chest view).
    if (!lowEffects && p.number != null && h >= 22 && !frontView) {
      final fontSize = (h * (backView ? 0.17 : 0.15))
          .roundToDouble()
          .clamp(7.0, 16.0);
      final lightShirt = p.shirtColor.computeLuminance() > 0.55;
      final numberColor = lightShirt
          ? const Color(0xCC0A100D)
          : Colors.white.withValues(alpha: 0.92);
      final numberPainter = _numberPainter(
        '${p.number}',
        fontSize,
        numberColor,
      );
      numberPainter.paint(
        canvas,
        Offset(
          torsoCenter.dx - numberPainter.width / 2,
          torsoCenter.dy - numberPainter.height / 2,
        ),
      );
    }

    // Head, personal hair style and face/back-of-head depending on facing.
    final headCenter = Offset(
      fx + lean * 1.4 + faceDir * 0.16 * h * pose.header,
      fy - 0.985 * h + drop - idleBob + 0.05 * h * pose.header,
    );
    final headRadius = 0.09 * h;
    paint.color = hairColor;
    final hairPaint = Paint()..color = hairColor;
    if (!lowEffects) {
      paint.color = Colors.black.withValues(alpha: 0.20);
      canvas.drawCircle(headCenter, headRadius * 1.14, paint);
    }
    paint.color = skin;
    canvas.drawCircle(headCenter, headRadius, paint);
    if (backView) {
      canvas.drawCircle(
        headCenter.translate(0, -0.012 * h),
        headRadius * 0.98,
        hairPaint,
      );
      if (hairStyle == 2) {
        canvas.drawCircle(
          headCenter.translate(0, 0.03 * h),
          headRadius * 0.62,
          hairPaint,
        );
      }
    } else {
      if (hairStyle == 2) {
        canvas.drawCircle(
          headCenter.translate(0, -0.022 * h),
          headRadius * 1.14,
          hairPaint,
        );
      }
      switch (hairStyle) {
        case 1:
          canvas.drawArc(
            Rect.fromCircle(center: headCenter, radius: headRadius * 1.0),
            math.pi * 1.05,
            math.pi * 0.9,
            true,
            hairPaint,
          );
          break;
        case 2:
          canvas.drawArc(
            Rect.fromCircle(
              center: headCenter.translate(0, -0.026 * h),
              radius: headRadius * 1.02,
            ),
            math.pi,
            math.pi,
            true,
            hairPaint,
          );
          break;
        case 3:
          canvas.drawArc(
            Rect.fromCircle(
              center: headCenter.translate(-faceDir * 0.01 * h, -0.01 * h),
              radius: headRadius * 1.03,
            ),
            math.pi,
            math.pi,
            true,
            hairPaint,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: headCenter.translate(
                  -faceDir * (headRadius * 0.78),
                  0.01 * h,
                ),
                width: headRadius * 0.42,
                height: headRadius * 1.35,
              ),
              Radius.circular(headRadius * 0.2),
            ),
            hairPaint,
          );
          break;
        case 4:
          canvas.drawArc(
            Rect.fromCircle(center: headCenter, radius: headRadius * 0.72),
            math.pi * 1.15,
            math.pi * 0.7,
            false,
            Paint()
              ..color = Colors.white.withValues(alpha: 0.28)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2,
          );
          break;
        default:
          canvas.drawArc(
            Rect.fromCircle(
              center: headCenter.translate(-faceDir * 0.01 * h, -0.008 * h),
              radius: headRadius * 1.02,
            ),
            math.pi,
            math.pi,
            true,
            hairPaint,
          );
          break;
      }
      paint.color = const Color(0xFF241A14).withValues(alpha: 0.85);
      if (frontView) {
        final eyeY = headCenter.dy + 0.012 * h;
        canvas.drawCircle(
          Offset(headCenter.dx - 0.032 * h, eyeY),
          headRadius * 0.13,
          paint,
        );
        canvas.drawCircle(
          Offset(headCenter.dx + 0.032 * h, eyeY),
          headRadius * 0.13,
          paint,
        );
        canvas.drawArc(
          Rect.fromCircle(center: headCenter, radius: headRadius * 0.55),
          math.pi * 0.15,
          math.pi * 0.7,
          false,
          Paint()
            ..color = const Color(0xFF6B3E2E).withValues(alpha: 0.6)
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(0.8, 0.014 * h),
        );
      } else {
        canvas.drawCircle(
          headCenter.translate(faceDir * 0.028 * h, 0.004 * h),
          headRadius * 0.16,
          paint,
        );
      }
    }
    if (p.yellowCards > 0) {
      final cardCenter = Offset(headCenter.dx + 0.16 * h, fy - 1.03 * h + drop);
      paint.color = AppColors.gold;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: cardCenter,
            width: 0.055 * h,
            height: 0.08 * h,
          ),
          Radius.circular(0.012 * h),
        ),
        paint,
      );
    }
    if (p.isGoalkeeper) {
      // Goalkeeper gloves marker.
      paint.color = const Color(0xFFF2F2F2);
      canvas.drawCircle(leftHand, 0.044 * h, paint);
      canvas.drawCircle(rightHand, 0.044 * h, paint);
    }
    canvas.restore();
  }

  _PoseFactors _poseFactors(Pitch3DPose pose, double phase) {
    final p = phase.clamp(0.0, 1.0).toDouble();
    switch (pose) {
      case Pitch3DPose.run:
        return const _PoseFactors();
      case Pitch3DPose.kick:
        if (p < 0.28) {
          final t = p / 0.28;
          final windup = math.sin(t * math.pi / 2);
          return _PoseFactors(kickBack: windup, lean: -0.18 * windup);
        }
        if (p < 0.55) {
          final t = (p - 0.28) / 0.27;
          final forward = math.sin(t * math.pi / 2);
          final back = math.cos(t * math.pi / 2) * 0.55;
          return _PoseFactors(
            kickBack: back,
            kickForward: forward,
            lean: 0.22 * forward,
          );
        }
        final follow = math.cos((p - 0.55) / 0.45 * math.pi / 2);
        return _PoseFactors(kickForward: follow, lean: 0.22 * follow);
      case Pitch3DPose.pass:
        if (p < 0.30) {
          final t = p / 0.30;
          final windup = math.sin(t * math.pi / 2);
          return _PoseFactors(kickBack: 0.55 * windup, lean: -0.10 * windup);
        }
        if (p < 0.60) {
          final t = (p - 0.30) / 0.30;
          final forward = math.sin(t * math.pi / 2);
          final back = math.cos(t * math.pi / 2) * 0.30;
          return _PoseFactors(
            kickBack: back,
            kickForward: 0.65 * forward,
            lean: 0.12 * forward,
            armsForward: 0.25 * forward,
          );
        }
        final follow = math.cos((p - 0.60) / 0.40 * math.pi / 2);
        return _PoseFactors(
          kickForward: 0.65 * follow,
          lean: 0.12 * follow,
          armsForward: 0.25 * follow,
        );
      case Pitch3DPose.tackle:
        final k = math.sin(p * math.pi);
        return _PoseFactors(tackle: k, lean: 0.15 * k);
      case Pitch3DPose.slide:
        final k = math.sin(p * math.pi);
        return _PoseFactors(slide: k, tackle: 0.3 * k, lean: 0.10 * k);
      case Pitch3DPose.dive:
        final k = math.sin(p * math.pi);
        return _PoseFactors(dive: k);
      case Pitch3DPose.catchBall:
        final k = math.sin(p * math.pi);
        return _PoseFactors(
          crouch: 0.35 + 0.35 * k,
          armsForward: 1.0,
          dive: 0.10 * k,
          lean: -0.05 * k,
        );
      case Pitch3DPose.celebrate:
        final bob = math.sin(p * math.pi * 2).abs();
        return _PoseFactors(celebrate: 1.0, bounce: bob, lean: -0.05);
      case Pitch3DPose.dejected:
        return const _PoseFactors(lean: 0.10, crouch: 0.16);
      case Pitch3DPose.header:
        final k = math.sin(p * math.pi);
        return _PoseFactors(header: k, lean: 0.12 * k, armsUp: 0.22 * k);
      case Pitch3DPose.throwIn:
        final k = math.sin(p * math.pi);
        final release = p > 0.45 ? (p - 0.45) / 0.55 : 0.0;
        return _PoseFactors(
          throwIn: k,
          lean: -0.08 * math.cos(p * math.pi),
          armsForward: release * 0.0,
        );
      case Pitch3DPose.foul:
        final k = math.sin(p * math.pi);
        return _PoseFactors(
          lean: -0.24 * k,
          crouch: 0.12 * k,
          armsUp: 0.30 * k,
        );
      case Pitch3DPose.fall:
        final k = (p * 6.0).clamp(0.0, 1.0).toDouble();
        return _PoseFactors(
          fall: k,
          crouch: 0.18 * k,
          armsUp: 0.28 * k,
        );
      case Pitch3DPose.injured:
        return const _PoseFactors(crouch: 0.65, lean: 0.18);
      case Pitch3DPose.card:
        return const _PoseFactors(holdCard: 1.0);
    }
  }

  ({double dx, double dy, double distance}) _shadowDirection() {
    switch (frame.weather) {
      case Pitch3DWeather.day:
        return (dx: 0.45, dy: 0.12, distance: 0.55);
      case Pitch3DWeather.evening:
        return (dx: 1.15, dy: 0.30, distance: 1.25);
      case Pitch3DWeather.rain:
        return (dx: 0.30, dy: 0.05, distance: 0.35);
    }
  }

  void _paintBall(Canvas canvas, CameraProjection proj, Pitch3DBall ball) {
    final ground = proj.project(Vec3(ball.x, ball.y, 0));
    if (ground == null) return;
    final light = _shadowDirection();
    final shadowOffset = Offset(
      light.dx * ball.z * ground.pixelsPerMeter * 0.16,
      light.dy * ball.z * ground.pixelsPerMeter * 0.10,
    );
    final shadowCenter = Offset(
      ground.x + shadowOffset.dx,
      ground.y + shadowOffset.dy,
    );
    final shadowOpacity =
        (0.34 - ball.z * 0.04).clamp(0.10, 0.34).toDouble();
    final shadowRx =
        ballVisualRadius * ground.pixelsPerMeter * (1.0 + ball.z * 0.06);
    final paint = Paint()
      ..color = Colors.black.withValues(alpha: shadowOpacity);
    canvas.drawOval(
      Rect.fromCenter(
        center: shadowCenter,
        width: shadowRx * 2.0,
        height: shadowRx * 0.9,
      ),
      paint,
    );

    // Fading motion trail for fast passes and shots (no list allocation).
    final trail = ball.trail;
    final trailCount = trail.length;
    if (trailCount >= 1) {
      final trailPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      var prevPoint = trail[0];
      final segments = trailCount;
      for (var i = 1; i <= segments; i++) {
        final nextPoint = i < trailCount
            ? trail[i]
            : Vec3(ball.x, ball.y, ball.z);
        final a = proj.project(prevPoint);
        final b = proj.project(nextPoint);
        prevPoint = nextPoint;
        if (a == null || b == null) continue;
        final t = i / segments;
        trailPaint
          ..color = Colors.white.withValues(alpha: 0.06 + 0.34 * t)
          ..strokeWidth = 0.9 + 1.9 * t;
        canvas.drawLine(Offset(a.x, a.y), Offset(b.x, b.y), trailPaint);
      }
      if (!lowEffects) {
        for (var i = 0; i < trailCount; i += 2) {
          final q = proj.project(trail[i]);
          if (q == null) continue;
          final t = i / trailCount;
          paint.color = Colors.white.withValues(alpha: 0.10 + 0.28 * t);
          canvas.drawCircle(Offset(q.x, q.y), 0.6 + 1.2 * t, paint);
        }
      }
    }

    final center = proj.project(Vec3(ball.x, ball.y, ball.z));
    if (center == null) return;
    final radius = (ballVisualRadius * center.pixelsPerMeter)
        .clamp(3.0, 10.0)
        .toDouble();
    paint.color = Colors.black.withValues(alpha: 0.32);
    canvas.drawCircle(Offset(center.x + 0.5, center.y + 0.8), radius, paint);
    paint.color = Colors.white;
    canvas.drawCircle(Offset(center.x, center.y), radius, paint);
    // Rolling panels and seam rotate with accumulated spin.
    canvas.save();
    canvas.translate(center.x, center.y);
    canvas.rotate(ball.spin);
    paint.color = const Color(0xFF2A332D).withValues(alpha: 0.78);
    canvas.drawCircle(
      Offset(-radius * 0.30, -radius * 0.22),
      radius * 0.22,
      paint,
    );
    canvas.drawCircle(
      Offset(radius * 0.26, radius * 0.20),
      radius * 0.20,
      paint,
    );
    canvas.drawCircle(
      Offset(radius * 0.04, -radius * 0.36),
      radius * 0.15,
      paint,
    );
    final stroke = Paint()
      ..color = const Color(0xFF8A948C).withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, radius * 0.12)
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: radius * 0.78),
      0.35,
      2.2,
      false,
      stroke,
    );
    canvas.restore();
    paint.color = const Color(0xFFB9C6BE).withValues(alpha: 0.6);
    canvas.drawCircle(
      Offset(center.x - radius * 0.3, center.y - radius * 0.28),
      radius * 0.24,
      paint,
    );
  }

  void _paintParticles(Canvas canvas, CameraProjection proj) {
    if (lowEffects) return;
    for (final p in frame.particles) {
      final q = proj.project(Vec3(p.x, p.y, p.z));
      if (q == null) continue;
      final lifeT = p.life <= 0 ? 1.0 : (p.age / p.life).clamp(0.0, 1.0);
      final alpha = ((1.0 - lifeT) * 0.72).clamp(0.0, 1.0).toDouble();
      if (alpha <= 0.01) continue;
      final radius = (p.size * q.pixelsPerMeter).clamp(1.0, 5.0).toDouble();
      canvas.drawCircle(
        Offset(q.x, q.y),
        radius,
        Paint()..color = p.color.withValues(alpha: alpha),
      );
    }
  }

  void _paintVignette(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final sizeKey = '${size.width.round()}x${size.height.round()}';
    canvas.drawRect(
      rect,
      Paint()
        ..shader = _cachedShader(
          'vig|$sizeKey',
          () => RadialGradient(
            radius: 0.9,
            colors: [Colors.transparent, Colors.black.withValues(alpha: 0.36)],
          ).createShader(rect),
        ),
    );
  }

  // ---------------------------------------------------------------------------
  // Geometry helpers
  // ---------------------------------------------------------------------------

  Path? _quadPath(CameraProjection proj, List<Vec3> points) {
    final path = Path();
    var started = false;
    for (final point in points) {
      final q = proj.project(point);
      if (q == null) continue;
      if (!started) {
        path.moveTo(q.x, q.y);
        started = true;
      } else {
        path.lineTo(q.x, q.y);
      }
    }
    if (!started) return null;
    path.close();
    return path;
  }

  void _line(
    Canvas canvas,
    CameraProjection proj,
    Paint paint,
    Vec3 a,
    Vec3 b,
  ) {
    final qa = proj.project(a);
    final qb = proj.project(b);
    if (qa == null || qb == null) return;
    canvas.drawLine(Offset(qa.x, qa.y), Offset(qb.x, qb.y), paint);
  }

  void _rect(
    Canvas canvas,
    CameraProjection proj,
    Paint paint,
    double x0,
    double y0,
    double x1,
    double y1,
  ) {
    final path = _quadPath(proj, [
      Vec3(x0, y0, 0),
      Vec3(x1, y0, 0),
      Vec3(x1, y1, 0),
      Vec3(x0, y1, 0),
    ]);
    if (path != null) canvas.drawPath(path, paint);
  }

  void _arc(
    Canvas canvas,
    CameraProjection proj,
    Paint paint, {
    required double centerX,
    required double centerY,
    required double radius,
    required double from,
    required double to,
  }) {
    const segments = 36;
    ProjectedPoint? previous;
    for (var i = 0; i <= segments; i++) {
      final angle = from + (to - from) * i / segments;
      final q = proj.project(
        Vec3(
          centerX + math.cos(angle) * radius,
          centerY + math.sin(angle) * radius,
          0,
        ),
      );
      if (q != null && previous != null) {
        canvas.drawLine(
          Offset(previous.x, previous.y),
          Offset(q.x, q.y),
          paint,
        );
      }
      previous = q;
    }
  }

  void _spot(Canvas canvas, CameraProjection proj, double x, double y) {
    final q = proj.project(Vec3(x, y, 0));
    if (q == null) return;
    canvas.drawCircle(
      Offset(q.x, q.y),
      (0.22 * q.pixelsPerMeter).clamp(1.0, 3.0).toDouble(),
      Paint()..color = _lineColor,
    );
  }

  /// Deterministic hash in [0, 1) used for stable crowd speckles (no RNG).
  static double _hash(int seed) {
    var x = (seed * 374761393 + 668265263) & 0x7fffffff;
    x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff;
    x = (x ^ (x >> 16)) & 0x7fffffff;
    return x / 0x7fffffff;
  }

  // Shirt numbers are cached by text/size/colour to avoid re-layout each frame.
  static final Map<String, TextPainter> _numberCache = <String, TextPainter>{};

  static TextPainter _numberPainter(String text, double fontSize, Color color) {
    final key = '$text|${fontSize.round()}|${color.toARGB32()}';
    final cached = _numberCache[key];
    if (cached != null) return cached;
    if (_numberCache.length > 400) _numberCache.clear();
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          height: 1.0,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    _numberCache[key] = painter;
    return painter;
  }

  @override
  bool shouldRepaint(covariant Pitch3DPainter oldDelegate) {
    return !identical(oldDelegate.frame, frame) ||
        oldDelegate.camera.targetX != camera.targetX ||
        oldDelegate.camera.targetY != camera.targetY ||
        oldDelegate.camera.distanceScale != camera.distanceScale ||
        oldDelegate.camera.viewMode != camera.viewMode ||
        oldDelegate.camera.shakeX != camera.shakeX ||
        oldDelegate.camera.shakeY != camera.shakeY ||
        oldDelegate.showZones != showZones ||
        oldDelegate.selectedId != selectedId ||
        oldDelegate.cornerRadius != cornerRadius ||
        oldDelegate.lowEffects != lowEffects ||
        oldDelegate.tactical != tactical ||
        oldDelegate.flashType != flashType ||
        oldDelegate.flashIntensity != flashIntensity ||
        oldDelegate.flashPhase != flashPhase;
  }
}

class _Actor {
  _Actor({required this.depth, this.player, this.isBall = false});

  final double depth;
  final Pitch3DPlayer? player;
  final bool isBall;
}

class _PoseFactors {
  const _PoseFactors({
    this.kickBack = 0.0,
    this.kickForward = 0.0,
    this.dive = 0.0,
    this.tackle = 0.0,
    this.slide = 0.0,
    this.fall = 0.0,
    this.celebrate = 0.0,
    this.bounce = 0.0,
    this.lean = 0.0,
    this.crouch = 0.0,
    this.armsForward = 0.0,
    this.armsUp = 0.0,
    this.header = 0.0,
    this.throwIn = 0.0,
    this.holdCard = 0.0,
  });

  final double kickBack;
  final double kickForward;
  final double dive;
  final double tackle;
  final double slide;
  final double fall;
  final double celebrate;
  final double bounce;
  final double lean;
  final double crouch;
  final double armsForward;
  final double armsUp;
  final double header;
  final double throwIn;
  final double holdCard;

  static _PoseFactors lerp(_PoseFactors a, _PoseFactors b, double t) {
    double mix(double x, double y) => x + (y - x) * t;
    return _PoseFactors(
      kickBack: mix(a.kickBack, b.kickBack),
      kickForward: mix(a.kickForward, b.kickForward),
      dive: mix(a.dive, b.dive),
      tackle: mix(a.tackle, b.tackle),
      slide: mix(a.slide, b.slide),
      fall: mix(a.fall, b.fall),
      celebrate: mix(a.celebrate, b.celebrate),
      bounce: mix(a.bounce, b.bounce),
      lean: mix(a.lean, b.lean),
      crouch: mix(a.crouch, b.crouch),
      armsForward: mix(a.armsForward, b.armsForward),
      armsUp: mix(a.armsUp, b.armsUp),
      header: mix(a.header, b.header),
      throwIn: mix(a.throwIn, b.throwIn),
      holdCard: mix(a.holdCard, b.holdCard),
    );
  }
}
