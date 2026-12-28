import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import 'match_3d_frame.dart';
import 'match_camera.dart';
import 'math3d.dart';

/// Геометрия стрелки над управляемым игроком (чистая функция для тестов).
class ControlledMarkerGeometry {
  const ControlledMarkerGeometry({
    required this.tip,
    required this.left,
    required this.right,
    required this.size,
  });

  final Offset tip;
  final Offset left;
  final Offset right;
  final double size;
}

ControlledMarkerGeometry controlledMarkerGeometry({
  required double groundX,
  required double groundY,
  required double figureHeight,
  required double time,
  required int seed,
  bool reduceMotion = false,
}) {
  final h = math.max(Pitch3DPainter.minFigurePixels, figureHeight);
  final bob = reduceMotion
      ? 0.0
      : math.sin(time * 3.2 + seed * 0.07) * 1.5;
  final tipY = groundY - h * 1.10 - 10.0 + bob;
  final size = (h * 0.14).clamp(10.0, 16.0).toDouble();
  final halfW = size * 0.55;
  return ControlledMarkerGeometry(
    tip: Offset(groundX, tipY),
    left: Offset(groundX - halfW, tipY - size),
    right: Offset(groundX + halfW, tipY - size),
    size: size,
  );
}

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
    this.controlledId,
    this.reduceMotion = false,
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

  /// Управляемый игрок карьеры (стрелка над головой), отдельно от selectedId.
  final String? controlledId;
  final bool reduceMotion;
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

  // Deterministic per-row crowd attributes (jitter, colours, wave phases).
  // Computed once per row salt/count and reused every frame, so dense stands
  // do not re-hash thousands of fans on every paint.
  static final Map<int, List<_CrowdFanSeed>> _crowdPlanCache =
      <int, List<_CrowdFanSeed>>{};

  static List<_CrowdFanSeed> _crowdPlan(int salt, int count) {
    final key = salt * 1000 + count;
    final cached = _crowdPlanCache[key];
    if (cached != null && cached.length == count) return cached;
    if (_crowdPlanCache.length > 256) _crowdPlanCache.clear();
    final plan = List<_CrowdFanSeed>.generate(count, (i) {
      final h1 = _hash(i * 13 + salt + 1);
      final h2 = _hash(i * 13 + salt + 2);
      final h3 = _hash(i * 13 + salt + 3);
      final h4 = _hash(i * 13 + salt + 4);
      final u = ((i + 0.18 + 0.64 * h1) / count)
          .clamp(0.0, 1.0)
          .toDouble();
      final skin = _skinPalette[(_hash(i * 17 + salt + 5) * _skinPalette.length)
          .floor()
          .clamp(0, _skinPalette.length - 1)];
      final hair = _hairPalette[(_hash(i * 17 + salt + 6) * _hairPalette.length)
          .floor()
          .clamp(0, _hairPalette.length - 1)];
      final headColor = Color.lerp(
        Colors.black,
        h2 < 0.52 ? hair : skin,
        0.72 + 0.28 * h4,
      )!;
      final armColor = Color.lerp(Colors.black, skin, 0.86)!;
      return _CrowdFanSeed(
        u: u,
        h2: h2,
        h3: h3,
        h4: h4,
        waveFreq: 5.2 + 4.2 * h3,
        wavePhase: h2 * 9.0 + i * 0.17,
        headColor: headColor,
        armColor: armColor,
        armRaise: h4 > 0.48,
        lightRoll: _hash(i * 19 + salt + 7),
      );
    }, growable: false);
    _crowdPlanCache[key] = plan;
    return plan;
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
    _paintSidelineCrew(canvas, proj);
    _paintGoals(canvas, proj);
    _paintCornerFlags(canvas, proj);
    _paintSetPieceMarker(canvas, proj);
    if (showZones) _paintZones(canvas, proj);
    if (tactical != null) _paintTactical(canvas, proj);
    _paintActors(canvas, proj);
    _paintControlledMarker(canvas, size, proj);
    _paintShotAim(canvas, proj);
    _paintParticles(canvas, proj);
    _paintFlash(canvas, size, proj);
    _paintWeather(canvas, size, proj);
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
    final evening = frame.weather == Pitch3DWeather.evening;
    final rain = frame.weather == Pitch3DWeather.rain;
    final ambient = evening ? 0.72 : (rain ? 0.84 : 0.96);
    Color shade(Color base, [double factor = 1.0]) =>
        Color.lerp(Colors.black, base, (ambient * factor).clamp(0.0, 1.0))!;

    final concrete = shade(const Color(0xFF4A544E));
    final concreteAlt = shade(const Color(0xFF3D4741));
    final concreteDark = shade(const Color(0xFF1B231E));
    final roofColor = shade(const Color(0xFF101814));
    final steel = shade(const Color(0xFF5A6861), 0.90);
    final steelDark = shade(const Color(0xFF26312B));
    final rimLight = Colors.white.withValues(alpha: evening ? 0.20 : 0.12);
    final homeTint = frame.homeColor;
    final awayTint = frame.awayColor;
    final qp = Paint();

    void quad(List<Vec3> points, Color color) {
      final path = _quadPath(proj, points);
      if (path == null) return;
      qp
        ..color = color
        ..style = PaintingStyle.fill
        ..strokeCap = StrokeCap.butt;
      canvas.drawPath(path, qp);
    }

    void line(Vec3 a, Vec3 b, Color color, double width) {
      final pa = proj.project(a);
      final pb = proj.project(b);
      if (pa == null || pb == null) return;
      qp
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(pa.x, pa.y), Offset(pb.x, pb.y), qp);
      qp
        ..style = PaintingStyle.fill
        ..strokeCap = StrokeCap.butt;
    }

    final pulse = flashIntensity.clamp(0.0, 1.0).toDouble();
    final cheer = flashType == Pitch3DFlashType.goal ? pulse : 0.0;
    final chance =
        flashType == Pitch3DFlashType.save ||
            flashType == Pitch3DFlashType.block ||
            flashType == Pitch3DFlashType.foul
        ? pulse * 0.55
        : 0.0;
    final danger = frame.dangerLevel.clamp(0.0, 1.0).toDouble();
    final crowdMood = math.max(
      math.max(cheer, chance),
      danger * 0.18,
    );
    final fill = frame.crowdFill.clamp(0.25, 1.0).toDouble();
    final baseDensity = lowEffects ? 0.38 : (size.width < 480 ? 0.55 : 0.80);
    final lowDensity = baseDensity * (0.55 + 0.45 * fill);

    // World-space crowd rendered as batched round points: a darker torso
    // cluster and lighter head cluster per stand row. This gives many more
    // people than scattered dots while keeping draw calls low.
    void crowdRow({
      required Vec3 from,
      required Vec3 to,
      required int count,
      required int salt,
      required Color tint,
      required Color secondary,
    }) {
      if (count <= 0) return;
      final mid = Vec3(
        (from.x + to.x) * 0.5,
        (from.y + to.y) * 0.5,
        (from.z + to.z) * 0.5,
      );
      final midQ = proj.project(mid);
      if (midQ == null) return;
      final ppm = midQ.pixelsPerMeter;
      final bodyWidth = (ppm * 0.56).clamp(1.25, 5.8).toDouble();
      final headWidth = (bodyWidth * 0.72).clamp(0.9, 4.2).toDouble();
      final bodyBuckets = <int, List<double>>{};
      final headBuckets = <int, List<double>>{};
      final armBuckets = <int, List<double>>{};
      final lightPoints = <double>[];
      final dx = to.x - from.x;
      final dy = to.y - from.y;
      final dz = to.z - from.z;
      final alongY = dy.abs() > dx.abs();
      final showLights = evening || rain || crowdMood > 0.12;

      final plan = _crowdPlan(salt, count);
      final lightThreshold = crowdMood > 0.15 ? 0.86 : 0.955;
      for (final fan in plan) {
        final h2 = fan.h2;
        final h3 = fan.h3;
        final h4 = fan.h4;
        final u = fan.u;
        final wave = crowdMood > 0.02
            ? math.sin(frame.time * fan.waveFreq + fan.wavePhase) * crowdMood
            : 0.0;
        final jump = cheer > 0.02
            ? (wave.abs() * (0.10 + 0.10 * h4)) * (h3 > 0.35 ? 1.0 : 0.45)
            : crowdMood * wave * 0.05;
        final sway = (h2 - 0.5) * 0.18 * (0.4 + crowdMood);
        final baseZ = from.z + dz * u;
        final baseX = from.x + dx * u + (alongY ? sway : 0.0);
        final baseY = from.y + dy * u + (alongY ? 0.0 : sway);
        final body = proj.project(Vec3(baseX, baseY, baseZ + 0.48 + jump));
        final head = proj.project(Vec3(baseX, baseY, baseZ + 0.98 + jump));
        if (body == null || head == null) continue;

        final shirtRoll = h3;
        Color shirt;
        if (shirtRoll < 0.40) {
          shirt = tint;
        } else if (shirtRoll < 0.50) {
          shirt = Color.lerp(tint, Colors.white, 0.42)!;
        } else if (shirtRoll < 0.60) {
          shirt = secondary;
        } else if (shirtRoll < 0.72) {
          const darks = <Color>[
            Color(0xFF20242A),
            Color(0xFF2E3138),
            Color(0xFF3A3F47),
            Color(0xFF1B2530),
            Color(0xFF3B3026),
          ];
          shirt = darks[(h4 * darks.length).floor().clamp(0, darks.length - 1)];
        } else if (shirtRoll < 0.82) {
          const neutrals = <Color>[
            Color(0xFFD9D6CE),
            Color(0xFFECE8DF),
            Color(0xFFB9B6AE),
          ];
          shirt = neutrals[(h4 * neutrals.length).floor().clamp(
            0,
            neutrals.length - 1,
          )];
        } else if (shirtRoll < 0.92) {
          shirt = Color.lerp(tint, Colors.black, 0.38)!;
        } else {
          shirt = Color.lerp(secondary, Colors.black, 0.30)!;
        }
        shirt = Color.lerp(Colors.black, shirt, 0.66 + 0.34 * h4)!;
        if (cheer > 0.02) {
          shirt = Color.lerp(shirt, Colors.white, 0.10 * cheer)!;
        }
        bodyBuckets
            .putIfAbsent(shirt.toARGB32(), () => <double>[])
          ..add(body.x)
          ..add(body.y);

        headBuckets
            .putIfAbsent(fan.headColor.toARGB32(), () => <double>[])
          ..add(head.x)
          ..add(head.y);

        if (cheer > 0.12 && fan.armRaise) {
          final armDx = bodyWidth * 0.72;
          final armY = head.y - bodyWidth * 0.42;
          armBuckets
              .putIfAbsent(fan.armColor.toARGB32(), () => <double>[])
            ..add(head.x - armDx)
            ..add(armY)
            ..add(head.x + armDx)
            ..add(armY);
        }

        if (showLights && fan.lightRoll > lightThreshold) {
          lightPoints
            ..add(head.x + 1.0)
            ..add(head.y - 0.5);
        }
      }

      qp
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      for (final entry in bodyBuckets.entries) {
        qp
          ..color = Color(entry.key)
          ..strokeWidth = bodyWidth;
        canvas.drawRawPoints(
          ui.PointMode.points,
          Float32List.fromList(entry.value),
          qp,
        );
      }
      for (final entry in headBuckets.entries) {
        qp
          ..color = Color(entry.key)
          ..strokeWidth = headWidth;
        canvas.drawRawPoints(
          ui.PointMode.points,
          Float32List.fromList(entry.value),
          qp,
        );
      }
      if (armBuckets.isNotEmpty) {
        final armStroke = math.max(1.0, headWidth * 0.52);
        for (final entry in armBuckets.entries) {
          qp
            ..color = Color(entry.key)
            ..strokeWidth = armStroke;
          canvas.drawRawPoints(
            ui.PointMode.points,
            Float32List.fromList(entry.value),
            qp,
          );
        }
      }
      if (lightPoints.isNotEmpty) {
        qp
          ..color = Colors.white.withValues(
            alpha: (0.40 + 0.48 * cheer).clamp(0.0, 1.0),
          )
          ..strokeWidth = math.max(1.0, headWidth * 0.78);
        canvas.drawRawPoints(
          ui.PointMode.points,
          Float32List.fromList(lightPoints),
          qp,
        );
      }
      qp
        ..style = PaintingStyle.fill
        ..strokeCap = StrokeCap.butt;
    }

    void flag(
      Vec3 base,
      double dx,
      double dy,
      Color color,
      double phase,
      double height,
    ) {
      final top = Vec3(base.x, base.y, base.z + height);
      line(base, top, rimLight, 1.0);
      final wave = math.sin(frame.time * 5.4 + phase);
      final tip = Vec3(top.x + dx * 1.55, top.y + dy * 1.55, top.z + wave * 0.24);
      final lower = Vec3(
        top.x + dx * 1.30,
        top.y + dy * 1.30,
        top.z - 0.78 + wave * 0.16,
      );
      final root = Vec3(top.x, top.y, top.z - 0.88);
      final path = _quadPath(proj, [top, tip, lower, root]);
      if (path == null) return;
      qp
        ..color = shade(color, 0.98)
        ..style = PaintingStyle.fill;
      canvas.drawPath(path, qp);
      line(
        Vec3(top.x + dx * 0.55, top.y + dy * 0.55, top.z - 0.18),
        Vec3(lower.x + dx * 0.16, lower.y + dy * 0.16, lower.z + 0.16),
        Colors.white.withValues(alpha: 0.30),
        0.8,
      );
    }

    // ---------------------------------------------------------------------
    // Far stand: two decks, glass loge band, roof trusses and floodlights.
    // ---------------------------------------------------------------------
    const farLeft = -58.0;
    const farRight = 163.0;
    const crowdLeft = -34.0;
    const crowdRight = 139.0;
    const lowerFrontY = 75.5;
    const lowerBackY = 88.0;
    const lowerFrontZ = 0.8;
    const lowerBackZ = 11.0;
    const upperFrontY = 90.0;
    const upperBackY = 99.0;
    const upperFrontZ = 12.8;
    const upperBackZ = 23.5;
    const midX = 52.5;

    quad(
      const [
        Vec3(farLeft, 101, 0),
        Vec3(farRight, 101, 0),
        Vec3(farRight, 101, 34),
        Vec3(farLeft, 101, 34),
      ],
      shade(const Color(0xFF0B1410)),
    );

    void farDeck({
      required double frontY,
      required double backY,
      required double frontZ,
      required double backZ,
      required int rows,
      required bool upper,
    }) {
      quad(
        [
          Vec3(farLeft, frontY, frontZ),
          Vec3(farRight, frontY, frontZ),
          Vec3(farRight, backY, backZ),
          Vec3(farLeft, backY, backZ),
        ],
        concreteDark,
      );
      for (var r = 0; r < rows; r++) {
        final t0 = r / rows;
        final t1 = (r + 0.86) / rows;
        final y0 = frontY + (backY - frontY) * t0;
        final y1 = frontY + (backY - frontY) * t1;
        final z0 = frontZ + (backZ - frontZ) * t0;
        final z1 = frontZ + (backZ - frontZ) * t1;
        quad(
          [
            Vec3(farLeft, y0, z0),
            Vec3(farRight, y0, z0),
            Vec3(farRight, y1, z1),
            Vec3(farLeft, y1, z1),
          ],
          r.isEven ? concrete : concreteAlt,
        );
        line(
          Vec3(farLeft, y1, z1),
          Vec3(farRight, y1, z1),
          Colors.black.withValues(alpha: 0.16),
          0.8,
        );
      }
      // Club-coloured seating sectors over the concrete steps.
      quad(
        [
          Vec3(farLeft, frontY, frontZ + 0.03),
          Vec3(midX, frontY, frontZ + 0.03),
          Vec3(midX, backY, backZ + 0.03),
          Vec3(farLeft, backY, backZ + 0.03),
        ],
        homeTint.withValues(alpha: upper ? 0.16 : 0.19),
      );
      quad(
        [
          Vec3(midX, frontY, frontZ + 0.03),
          Vec3(farRight, frontY, frontZ + 0.03),
          Vec3(farRight, backY, backZ + 0.03),
          Vec3(midX, backY, backZ + 0.03),
        ],
        awayTint.withValues(alpha: upper ? 0.16 : 0.19),
      );
      // Stair aisles break the bowl into believable seating blocks.
      for (final ax in const [
        -56.0,
        -43.0,
        -26.0,
        -8.0,
        10.0,
        28.0,
        46.0,
        64.0,
        82.0,
        100.0,
        118.0,
        136.0,
        149.0,
        160.0,
      ]) {
        final ax1 = ax + 0.95;
        quad(
          [
            Vec3(ax, frontY, frontZ + 0.05),
            Vec3(ax1, frontY, frontZ + 0.05),
            Vec3(ax1, backY, backZ + 0.05),
            Vec3(ax, backY, backZ + 0.05),
          ],
          concreteDark.withValues(alpha: 0.56),
        );
        line(
          Vec3(ax, frontY, frontZ + 0.45),
          Vec3(ax, backY, backZ + 0.45),
          rimLight,
          0.8,
        );
      }
      line(
        Vec3(farLeft, frontY, frontZ + 0.55),
        Vec3(farRight, frontY, frontZ + 0.55),
        rimLight,
        1.1,
      );
    }

    farDeck(
      frontY: lowerFrontY,
      backY: lowerBackY,
      frontZ: lowerFrontZ,
      backZ: lowerBackZ,
      rows: lowEffects ? 6 : 10,
      upper: false,
    );

    // Front parapet / tunnel opening.
    quad(
      const [
        Vec3(farLeft, 75.5, 0),
        Vec3(farRight, 75.5, 0),
        Vec3(farRight, 75.5, 0.85),
        Vec3(farLeft, 75.5, 0.85),
      ],
      concreteDark,
    );
    quad(
      const [
        Vec3(50.4, 75.42, 0),
        Vec3(54.6, 75.42, 0),
        Vec3(54.2, 75.42, 2.5),
        Vec3(50.8, 75.42, 2.5),
      ],
      shade(const Color(0xFF050A08)),
    );
    line(
      const Vec3(50.6, 75.40, 0.05),
      const Vec3(51.0, 75.40, 2.4),
      steel,
      1.1,
    );
    line(
      const Vec3(54.4, 75.40, 0.05),
      const Vec3(54.0, 75.40, 2.4),
      steel,
      1.1,
    );

    // Riser and glass executive loge between the two decks.
    quad(
      const [
        Vec3(farLeft, 88.0, 10.8),
        Vec3(farRight, 88.0, 10.8),
        Vec3(farRight, 89.8, 12.6),
        Vec3(farLeft, 89.8, 12.6),
      ],
      concreteDark,
    );
    quad(
      const [
        Vec3(37.0, 88.05, 10.95),
        Vec3(68.0, 88.05, 10.95),
        Vec3(68.0, 88.05, 12.45),
        Vec3(37.0, 88.05, 12.45),
      ],
      const Color(0xFF7FA6B8).withValues(alpha: 0.25),
    );
    line(
      const Vec3(37.0, 88.02, 12.45),
      const Vec3(68.0, 88.02, 12.45),
      AppColors.gold.withValues(alpha: 0.55),
      1.0,
    );
    for (var x = 37.0; x <= 68.0; x += 3.1) {
      line(
        Vec3(x, 88.02, 10.95),
        Vec3(x, 88.02, 12.45),
        rimLight,
        0.7,
      );
    }

    farDeck(
      frontY: upperFrontY,
      backY: upperBackY,
      frontZ: upperFrontZ,
      backZ: upperBackZ,
      rows: lowEffects ? 4 : 8,
      upper: true,
    );

    // Club card-display (tifo) on the upper centre block, laid under the fans
    // so the crowd still reads as a textured mosaic.
    if (!lowEffects) {
      const tifoCols = 9;
      const tifoRows = 3;
      const tifoX0 = 41.0;
      const tifoX1 = 64.0;
      const tifoY0 = 91.2;
      const tifoY1 = 97.2;
      final tifoColors = <Color>[
        homeTint,
        Colors.white,
        awayTint,
        const Color(0xFF15211B),
      ];
      double tifoZ(double y) =>
          upperFrontZ +
          (y - upperFrontY) /
                  (upperBackY - upperFrontY) *
                  (upperBackZ - upperFrontZ) +
          0.07;
      for (var r = 0; r < tifoRows; r++) {
        final y0 = tifoY0 + (tifoY1 - tifoY0) * r / tifoRows;
        final y1 = tifoY0 + (tifoY1 - tifoY0) * (r + 1) / tifoRows;
        for (var c = 0; c < tifoCols; c++) {
          final x0 = tifoX0 + (tifoX1 - tifoX0) * c / tifoCols;
          final x1 = tifoX0 + (tifoX1 - tifoX0) * (c + 1) / tifoCols;
          final colorIndex = ((c + r * 2) ~/ 3) % tifoColors.length;
          quad(
            [
              Vec3(x0, y0, tifoZ(y0)),
              Vec3(x1, y0, tifoZ(y0)),
              Vec3(x1, y1, tifoZ(y1)),
              Vec3(x0, y1, tifoZ(y1)),
            ],
            tifoColors[colorIndex].withValues(alpha: 0.38),
          );
        }
      }
    }

    // Roof canopy with visible steel structure.
    quad(
      const [
        Vec3(farLeft - 4, 80.5, 27.4),
        Vec3(farRight + 4, 80.5, 27.4),
        Vec3(farRight + 4, 101, 32.4),
        Vec3(farLeft - 4, 101, 32.4),
      ],
      roofColor,
    );
    quad(
      const [
        Vec3(farLeft - 4, 80.5, 27.0),
        Vec3(farRight + 4, 80.5, 27.0),
        Vec3(farRight + 4, 80.5, 28.5),
        Vec3(farLeft - 4, 80.5, 28.5),
      ],
      steelDark,
    );
    line(
      const Vec3(farLeft - 4, 80.45, 27.05),
      const Vec3(farRight + 4, 80.45, 27.05),
      rimLight,
      1.1,
    );
    for (var x = -30.0; x <= 138.0; x += 14.0) {
      line(
        Vec3(x, 80.5, 28.0),
        Vec3(x, 101.0, 32.0),
        steelDark,
        1.2,
      );
      line(
        Vec3(x, 80.5, 28.0),
        Vec3(x + 7.0, 101.0, 32.4),
        steelDark.withValues(alpha: 0.45),
        0.7,
      );
    }
    for (final fx in const [-28.0, 4.0, 34.0, 64.0, 94.0, 124.0, 154.0]) {
      final glow = proj.project(Vec3(fx, 80.2, 27.9));
      if (glow != null && (evening || rain)) {
        canvas.drawCircle(
          Offset(glow.x, glow.y),
          (glow.pixelsPerMeter * 3.4).clamp(4.0, 22.0),
          Paint()
            ..color = const Color(0xFFFFF2CC).withValues(
              alpha: evening ? 0.055 : 0.035,
            ),
        );
      }
      quad(
        [
          Vec3(fx - 2.6, 80.15, 27.55),
          Vec3(fx + 2.6, 80.15, 27.55),
          Vec3(fx + 2.6, 80.15, 28.45),
          Vec3(fx - 2.6, 80.15, 28.45),
        ],
        const Color(0xFFFFF4D6).withValues(
          alpha: evening ? 0.88 : (rain ? 0.70 : 0.42),
        ),
      );
    }

    // Suspended stadium video board above the far stand.
    const boardLeft = 41.0;
    const boardRight = 64.0;
    const boardBottom = 24.3;
    const boardTop = 29.7;
    const boardY = 100.55;
    quad(
      const [
        Vec3(boardLeft - 0.5, boardY + 0.05, boardBottom - 0.4),
        Vec3(boardRight + 0.5, boardY + 0.05, boardBottom - 0.4),
        Vec3(boardRight + 0.5, boardY + 0.05, boardTop + 0.4),
        Vec3(boardLeft - 0.5, boardY + 0.05, boardTop + 0.4),
      ],
      steelDark,
    );
    quad(
      const [
        Vec3(boardLeft, boardY, boardBottom),
        Vec3(boardRight, boardY, boardBottom),
        Vec3(boardRight, boardY, boardTop),
        Vec3(boardLeft, boardY, boardTop),
      ],
      const Color(0xFF07100B),
    );
    const boardMid = 52.5;
    const boardPanelTop = boardTop - 0.55;
    const boardPanelBottom = boardBottom + 0.55;
    quad(
      const [
        Vec3(boardLeft + 0.35, boardY - 0.03, boardPanelBottom),
        Vec3(boardMid - 0.35, boardY - 0.03, boardPanelBottom),
        Vec3(boardMid - 0.35, boardY - 0.03, boardPanelTop),
        Vec3(boardLeft + 0.35, boardY - 0.03, boardPanelTop),
      ],
      homeTint.withValues(alpha: 0.42),
    );
    quad(
      const [
        Vec3(boardMid + 0.35, boardY - 0.03, boardPanelBottom),
        Vec3(boardRight - 0.35, boardY - 0.03, boardPanelBottom),
        Vec3(boardRight - 0.35, boardY - 0.03, boardPanelTop),
        Vec3(boardMid + 0.35, boardY - 0.03, boardPanelTop),
      ],
      awayTint.withValues(alpha: 0.42),
    );
    line(
      const Vec3(boardLeft, boardY - 0.04, boardTop),
      const Vec3(boardRight, boardY - 0.04, boardTop),
      Colors.white.withValues(alpha: 0.28),
      0.9,
    );
    final boardCenter = proj.project(
      Vec3(boardMid, boardY - 0.06, (boardBottom + boardTop) / 2),
    );
    final boardUpper = proj.project(
      Vec3(boardMid, boardY - 0.06, boardTop),
    );
    final boardLower = proj.project(
      Vec3(boardMid, boardY - 0.06, boardBottom),
    );
    if (boardCenter != null && boardUpper != null && boardLower != null) {
      final heightPx = (boardLower.y - boardUpper.y).abs();
      if (heightPx >= 9.0) {
        final fontSize = (heightPx * 0.56).clamp(7.0, 30.0).toDouble();
        final textPainter = _numberPainter(
          '${frame.homeScore} - ${frame.awayScore}',
          fontSize,
          Colors.white.withValues(alpha: 0.94),
        );
        textPainter.paint(
          canvas,
          Offset(
            boardCenter.x - textPainter.width / 2,
            boardCenter.y - textPainter.height / 2,
          ),
        );
      }
    }

    // Far-stand crowd: row-aligned across both decks.
    final lowerRows = math.max(4, (10 * lowDensity).round());
    final upperRows = frame.stadiumTier <= 0
        ? math.max(2, (5 * lowDensity).round())
        : math.max(3, (8 * lowDensity).round());
    // Split the row so each half uses its own club colours.
    void farCrowdSplit({
      required double frontY,
      required double backY,
      required double frontZ,
      required double backZ,
      required int rows,
      required int salt,
    }) {
      final cols = math.max(
        6,
        ((crowdRight - crowdLeft) / 2.85 * lowDensity).round(),
      );
      final homeCols = math.max(2, (cols * 0.50).round());
      final awayCols = math.max(2, cols - homeCols);
      for (var r = 0; r < rows; r++) {
        final t = (r + 0.58) / rows;
        final y = frontY + (backY - frontY) * t;
        final z = frontZ + (backZ - frontZ) * t + 0.03;
        crowdRow(
          from: Vec3(crowdLeft, y, z),
          to: Vec3(midX - 0.5, y, z),
          count: homeCols,
          salt: salt + r * 31,
          tint: homeTint,
          secondary: frame.homeTrim,
        );
        crowdRow(
          from: Vec3(midX + 0.5, y, z),
          to: Vec3(crowdRight, y, z),
          count: awayCols,
          salt: salt + r * 37 + 11,
          tint: awayTint,
          secondary: frame.awayTrim,
        );
      }
    }

    farCrowdSplit(
      frontY: lowerFrontY,
      backY: lowerBackY,
      frontZ: lowerFrontZ,
      backZ: lowerBackZ,
      rows: lowerRows,
      salt: 310,
    );
    farCrowdSplit(
      frontY: upperFrontY,
      backY: upperBackY,
      frontZ: upperFrontZ,
      backZ: upperBackZ,
      rows: upperRows,
      salt: 520,
    );

    // Hanging banners and flags on the far stand.
    final bannerCount = lowEffects ? 4 : (frame.stadiumTier >= 2 ? 10 : 8);
    final bannerLeft = -24.0;
    final available = 148.0;
    for (var i = 0; i < bannerCount; i++) {
      final span = available / bannerCount;
      final x0 = bannerLeft + i * span + 0.9;
      final x1 = x0 + span - 2.1;
      final color = i.isEven ? homeTint : awayTint;
      final topZ = 12.85;
      final bottomZ = topZ + (lowEffects ? 1.8 : 2.5);
      quad(
        [
          Vec3(x0, 89.75, topZ),
          Vec3(x1, 89.75, topZ),
          Vec3(x1, 89.75, bottomZ),
          Vec3(x0, 89.75, bottomZ),
        ],
        shade(color, 0.92),
      );
      quad(
        [
          Vec3(x0 + 0.15, 89.72, bottomZ - 0.50),
          Vec3(x1 - 0.15, 89.72, bottomZ - 0.50),
          Vec3(x1 - 0.15, 89.72, bottomZ - 0.20),
          Vec3(x0 + 0.15, 89.72, bottomZ - 0.20),
        ],
        Colors.white.withValues(alpha: 0.24),
      );
    }
    if (!lowEffects) {
      flag(const Vec3(-12, 82.5, 6.6), 1.0, 0.0, homeTint, 0.3, 2.4);
      flag(const Vec3(16, 86.0, 9.4), 1.0, 0.0, homeTint, 1.4, 2.3);
      flag(const Vec3(72, 86.0, 9.4), -1.0, 0.0, awayTint, 2.1, 2.3);
      flag(const Vec3(118, 82.5, 6.6), -1.0, 0.0, awayTint, 0.9, 2.4);
    }

    // ---------------------------------------------------------------------
    // End stands behind both goals with matching two-tier architecture.
    // ---------------------------------------------------------------------
    void endStand({
      required double frontX,
      required double backX,
      required Color tint,
      required Color secondary,
      required int salt,
    }) {
      final dir = backX > frontX ? 1.0 : -1.0;
      final standBackX = frontX + dir * 16.0;
      final roofFrontX = frontX - dir * 2.2;
      final roofBackX = frontX + dir * 16.4;
      const leftY = -6.0;
      const rightY = 72.0;

      // Outer wall.
      quad(
        [
          Vec3(standBackX, leftY, 0),
          Vec3(standBackX, rightY, 0),
          Vec3(standBackX, rightY, 33),
          Vec3(standBackX, leftY, 33),
        ],
        shade(const Color(0xFF0B1410)),
      );

      void deck({
        required double frontDeckX,
        required double backDeckX,
        required double frontDeckZ,
        required double backDeckZ,
        required int rows,
        required bool upper,
        required int rowSalt,
      }) {
        quad(
          [
            Vec3(frontDeckX, leftY, frontDeckZ),
            Vec3(backDeckX, leftY, backDeckZ),
            Vec3(backDeckX, rightY, backDeckZ),
            Vec3(frontDeckX, rightY, frontDeckZ),
          ],
          concreteDark,
        );
        for (var r = 0; r < rows; r++) {
          final t0 = r / rows;
          final t1 = (r + 0.86) / rows;
          final x0 = frontDeckX + (backDeckX - frontDeckX) * t0;
          final x1 = frontDeckX + (backDeckX - frontDeckX) * t1;
          final z0 = frontDeckZ + (backDeckZ - frontDeckZ) * t0;
          final z1 = frontDeckZ + (backDeckZ - frontDeckZ) * t1;
          quad(
            [
              Vec3(x0, leftY, z0),
              Vec3(x1, leftY, z1),
              Vec3(x1, rightY, z1),
              Vec3(x0, rightY, z0),
            ],
            r.isEven ? concrete : concreteAlt,
          );
          line(
            Vec3(x1, leftY, z1),
            Vec3(x1, rightY, z1),
            Colors.black.withValues(alpha: 0.15),
            0.8,
          );
        }
        quad(
          [
            Vec3(frontDeckX, leftY, frontDeckZ + 0.03),
            Vec3(backDeckX, leftY, backDeckZ + 0.03),
            Vec3(backDeckX, rightY, backDeckZ + 0.03),
            Vec3(frontDeckX, rightY, frontDeckZ + 0.03),
          ],
          tint.withValues(alpha: upper ? 0.15 : 0.19),
        );
        for (final ay in const [-2.0, 12.0, 26.0, 40.0, 54.0, 68.0]) {
          final ay1 = ay + 0.95;
          quad(
            [
              Vec3(frontDeckX, ay, frontDeckZ + 0.05),
              Vec3(backDeckX, ay, backDeckZ + 0.05),
              Vec3(backDeckX, ay1, backDeckZ + 0.05),
              Vec3(frontDeckX, ay1, frontDeckZ + 0.05),
            ],
            concreteDark.withValues(alpha: 0.56),
          );
          line(
            Vec3(frontDeckX, ay, frontDeckZ + 0.45),
            Vec3(backDeckX, ay, backDeckZ + 0.45),
            rimLight,
            0.8,
          );
        }
        line(
          Vec3(frontDeckX, leftY, frontDeckZ + 0.55),
          Vec3(frontDeckX, rightY, frontDeckZ + 0.55),
          rimLight,
          1.0,
        );
        // Crowd rows on this end deck.
        final cols = math.max(6, ((rightY - leftY) / 2.85 * lowDensity).round());
        for (var r = 0; r < rows; r++) {
          final t = (r + 0.58) / rows;
          final x = frontDeckX + (backDeckX - frontDeckX) * t;
          final z = frontDeckZ + (backDeckZ - frontDeckZ) * t + 0.03;
          crowdRow(
            from: Vec3(x, leftY + 1.0, z),
            to: Vec3(x, rightY - 1.0, z),
            count: cols,
            salt: rowSalt + r * 29,
            tint: tint,
            secondary: secondary,
          );
        }
      }

      const lowerDepth = 8.0;
      const upperStart = 10.5;
      const upperDepth = 5.5;
      deck(
        frontDeckX: frontX,
        backDeckX: frontX + dir * lowerDepth,
        frontDeckZ: 0.8,
        backDeckZ: 10.5,
        rows: math.max(4, (9 * lowDensity).round()),
        upper: false,
        rowSalt: salt + 100,
      );
      // Parapet at the front of the end stand.
      quad(
        [
          Vec3(frontX, leftY, 0),
          Vec3(frontX, rightY, 0),
          Vec3(frontX, rightY, 0.85),
          Vec3(frontX, leftY, 0.85),
        ],
        concreteDark,
      );
      // Riser between decks.
      quad(
        [
          Vec3(frontX + dir * lowerDepth, leftY, 10.6),
          Vec3(frontX + dir * upperStart, leftY, 12.6),
          Vec3(frontX + dir * upperStart, rightY, 12.6),
          Vec3(frontX + dir * lowerDepth, rightY, 10.6),
        ],
        concreteDark,
      );
      deck(
        frontDeckX: frontX + dir * upperStart,
        backDeckX: frontX + dir * (upperStart + upperDepth),
        frontDeckZ: 12.8,
        backDeckZ: 22.2,
        rows: math.max(3, (7 * lowDensity).round()),
        upper: true,
        rowSalt: salt + 240,
      );

      // Roof canopy, trusses and floodlights.
      quad(
        [
          Vec3(roofFrontX, leftY - 2, 27.5),
          Vec3(roofBackX, leftY - 2, 32.0),
          Vec3(roofBackX, rightY + 2, 32.0),
          Vec3(roofFrontX, rightY + 2, 27.5),
        ],
        roofColor,
      );
      quad(
        [
          Vec3(roofFrontX, leftY - 2, 27.1),
          Vec3(roofFrontX, rightY + 2, 27.1),
          Vec3(roofFrontX, rightY + 2, 28.5),
          Vec3(roofFrontX, leftY - 2, 28.5),
        ],
        steelDark,
      );
      line(
        Vec3(roofFrontX, leftY - 2, 27.15),
        Vec3(roofFrontX, rightY + 2, 27.15),
        rimLight,
        1.0,
      );
      for (var y = -2.0; y <= 68.0; y += 14.0) {
        line(
          Vec3(roofFrontX, y, 28.0),
          Vec3(roofBackX, y, 32.0),
          steelDark,
          1.1,
        );
      }
      for (final fy in const [12.0, 34.0, 56.0]) {
        final glow = proj.project(Vec3(roofFrontX, fy, 27.9));
        if (glow != null && (evening || rain)) {
          canvas.drawCircle(
            Offset(glow.x, glow.y),
            (glow.pixelsPerMeter * 2.8).clamp(4.0, 18.0),
            Paint()
              ..color = const Color(0xFFFFF2CC).withValues(
                alpha: evening ? 0.05 : 0.03,
              ),
          );
        }
        quad(
          [
            Vec3(roofFrontX + 0.05, fy - 2.4, 27.55),
            Vec3(roofFrontX + 0.05, fy + 2.4, 27.55),
            Vec3(roofFrontX + 0.05, fy + 2.4, 28.45),
            Vec3(roofFrontX + 0.05, fy - 2.4, 28.45),
          ],
          const Color(0xFFFFF4D6).withValues(
            alpha: evening ? 0.86 : (rain ? 0.68 : 0.40),
          ),
        );
      }
      if (!lowEffects) {
        flag(
          Vec3(frontX + dir * 2.0, 8.0, 3.3),
          dir * 0.2,
          1.0,
          tint,
          salt * 0.13,
          2.2,
        );
        flag(
          Vec3(frontX + dir * 2.0, 58.0, 3.3),
          dir * 0.2,
          -1.0,
          tint,
          salt * 0.17 + 1.2,
          2.2,
        );
      }
    }

    endStand(
      frontX: -18,
      backX: -33,
      tint: homeTint,
      secondary: frame.homeTrim,
      salt: 700,
    );
    endStand(
      frontX: 123,
      backX: 138,
      tint: awayTint,
      secondary: frame.awayTrim,
      salt: 900,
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
    final qp = Paint();
    final home = frame.homeColor;
    final away = frame.awayColor;
    final pulse = flashType == Pitch3DFlashType.goal
        ? flashIntensity.clamp(0.0, 1.0).toDouble()
        : 0.0;

    Color boardColor(int i) {
      switch (i % 4) {
        case 0:
          return const Color(0xFF133327);
        case 1:
          return Color.lerp(home, const Color(0xFF0B1711), 0.30)!;
        case 2:
          return const Color(0xFF1A3A2E);
        default:
          return Color.lerp(away, const Color(0xFF0B1711), 0.30)!;
      }
    }

    void drawBoard(List<Vec3> points, Color color, double index) {
      final path = _quadPath(proj, points);
      if (path == null) return;
      qp
        ..color = color
        ..style = PaintingStyle.fill;
      canvas.drawPath(path, qp);
      // Animated LED highlight sweeping along the board.
      final p2 = proj.project(points[3]);
      final p3 = proj.project(points[2]);
      if (p2 != null && p3 != null) {
        final shimmer = 0.10 + 0.06 * math.sin(frame.time * 3.2 + index);
        qp
          ..color = Colors.white.withValues(alpha: shimmer)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(p2.x, p2.y), Offset(p3.x, p3.y), qp);
      }
    }

    void sweepBand(Vec3 a, Vec3 b, Vec3 c, Vec3 d) {
      final path = _quadPath(proj, [a, b, c, d]);
      if (path == null) return;
      qp
        ..color = Colors.white.withValues(alpha: 0.055 + 0.07 * pulse)
        ..style = PaintingStyle.fill;
      canvas.drawPath(path, qp);
    }

    // Long far-side LED perimeter.
    const segments = 7;
    const segmentLength = Pitch3DCamera.fieldLength / segments;
    for (var i = 0; i < segments; i++) {
      final x0 = i * segmentLength;
      final x1 = x0 + segmentLength;
      final base = boardColor(i);
      drawBoard(
        [
          Vec3(x0, 74.5, 0.02),
          Vec3(x1, 74.5, 0.02),
          Vec3(x1, 74.5, 1.05),
          Vec3(x0, 74.5, 1.05),
        ],
        base,
        i.toDouble(),
      );
      final local = ((frame.time * 0.21 + i * 0.137) % 1.0);
      final bx0 = x0 + local * (segmentLength - 1.6);
      final bx1 = bx0 + 1.6;
      sweepBand(
        Vec3(bx0, 74.48, 0.10),
        Vec3(bx1, 74.48, 0.10),
        Vec3(bx1, 74.48, 0.95),
        Vec3(bx0, 74.48, 0.95),
      );
    }

    // LED boards behind both goal lines.
    for (final side in [0, 1]) {
      final x = side == 0 ? -0.65 : Pitch3DCamera.fieldLength + 0.65;
      const endSegments = 4;
      const span = 58.0;
      const startY = 5.0;
      for (var i = 0; i < endSegments; i++) {
        final y0 = startY + i * (span / endSegments);
        final y1 = y0 + span / endSegments - 0.6;
        final color = boardColor(side * 2 + i);
        drawBoard(
          [
            Vec3(x, y0, 0.02),
            Vec3(x, y1, 0.02),
            Vec3(x, y1, 1.0),
            Vec3(x, y0, 1.0),
          ],
          color,
          i + side * 4.0,
        );
        final local = ((frame.time * 0.18 + i * 0.19 + side * 0.3) % 1.0);
        final by0 = y0 + local * (y1 - y0 - 1.4);
        final by1 = by0 + 1.4;
        sweepBand(
          Vec3(x + (side == 0 ? 0.02 : -0.02), by0, 0.08),
          Vec3(x + (side == 0 ? 0.02 : -0.02), by1, 0.08),
          Vec3(x + (side == 0 ? 0.02 : -0.02), by1, 0.92),
          Vec3(x + (side == 0 ? 0.02 : -0.02), by0, 0.92),
        );
      }
    }
  }

  void _paintBenches(Canvas canvas, CameraProjection proj) {
    final pulse = flashIntensity.clamp(0.0, 1.0).toDouble();
    final celebration = flashType == Pitch3DFlashType.goal ? pulse : 0.0;
    final tension =
        flashType == Pitch3DFlashType.save || flashType == Pitch3DFlashType.block
        ? pulse * 0.5
        : 0.0;
    final benchMood = math.max(
      math.max(celebration, tension),
      frame.dangerLevel.clamp(0.0, 1.0) * 0.18,
    );
    final qp = Paint();
    void quad(List<Vec3> points, Color color) {
      final path = _quadPath(proj, points);
      if (path == null) return;
      qp
        ..color = color
        ..style = PaintingStyle.fill;
      canvas.drawPath(path, qp);
    }

    void line(Vec3 a, Vec3 b, Color color, double width) {
      final pa = proj.project(a);
      final pb = proj.project(b);
      if (pa == null || pb == null) return;
      qp
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(pa.x, pa.y), Offset(pb.x, pb.y), qp);
      qp
        ..style = PaintingStyle.fill
        ..strokeCap = StrokeCap.butt;
    }

    void dugout(
      double x0,
      double x1,
      Color primary,
      Color secondary,
      int salt,
    ) {
      const yBack = 71.8;
      const yFront = 70.7;
      final dark = Color.lerp(primary, const Color(0xFF0B1711), 0.52)!;

      // Interior back wall and tinted bench shell.
      quad(
        [
          Vec3(x0, yBack, 0),
          Vec3(x1, yBack, 0),
          Vec3(x1, yBack, 2.25),
          Vec3(x0, yBack, 2.25),
        ],
        dark,
      );
      // Back panel / sponsor strip.
      quad(
        [
          Vec3(x0 + 0.35, yBack - 0.03, 1.45),
          Vec3(x1 - 0.35, yBack - 0.03, 1.45),
          Vec3(x1 - 0.35, yBack - 0.03, 1.95),
          Vec3(x0 + 0.35, yBack - 0.03, 1.95),
        ],
        primary.withValues(alpha: 0.55),
      );
      quad(
        [
          Vec3(x0 + 1.2, yBack - 0.04, 1.60),
          Vec3(x1 - 1.2, yBack - 0.04, 1.60),
          Vec3(x1 - 1.2, yBack - 0.04, 1.78),
          Vec3(x0 + 1.2, yBack - 0.04, 1.78),
        ],
        Colors.white.withValues(alpha: 0.22),
      );

      // Seat backs and bench strip.
      quad(
        [
          Vec3(x0 + 0.35, yBack - 0.25, 0.42),
          Vec3(x1 - 0.35, yBack - 0.25, 0.42),
          Vec3(x1 - 0.35, yBack - 0.25, 1.12),
          Vec3(x0 + 0.35, yBack - 0.25, 1.12),
        ],
        secondary.withValues(alpha: 0.34),
      );
      quad(
        [
          Vec3(x0 + 0.25, yFront - 0.05, 0.38),
          Vec3(x1 - 0.25, yFront - 0.05, 0.38),
          Vec3(x1 - 0.25, yBack, 0.38),
          Vec3(x0 + 0.25, yBack, 0.38),
        ],
        const Color(0xFF2A332E),
      );

      // Roof canopy with a slight overhang toward the pitch.
      quad(
        [
          Vec3(x0 - 0.35, yFront - 0.75, 2.55),
          Vec3(x1 + 0.35, yFront - 0.75, 2.55),
          Vec3(x1 + 0.35, yBack + 0.55, 2.92),
          Vec3(x0 - 0.35, yBack + 0.55, 2.92),
        ],
        const Color(0xFF0C1511),
      );
      quad(
        [
          Vec3(x0 - 0.35, yFront - 0.75, 2.43),
          Vec3(x1 + 0.35, yFront - 0.75, 2.43),
          Vec3(x1 + 0.35, yFront - 0.75, 2.58),
          Vec3(x0 - 0.35, yFront - 0.75, 2.58),
        ],
        Color.lerp(primary, Colors.white, 0.18)!.withValues(alpha: 0.82),
      );
      // Front pillars and side glass panels.
      for (final px in [x0, x1]) {
        line(
          Vec3(px, yFront - 0.65, 0),
          Vec3(px, yFront - 0.65, 2.48),
          const Color(0xFF202A25),
          1.4,
        );
      }
      for (final px in [x0, x1]) {
        quad(
          [
            Vec3(px, yFront, 0.15),
            Vec3(px, yBack, 0.15),
            Vec3(px, yBack, 2.3),
            Vec3(px, yFront, 2.3),
          ],
          const Color(0xFF9BC2D2).withValues(alpha: 0.10),
        );
      }

      // Seated substitutes, some wearing bright training bibs.
      final count = lowEffects ? 5 : 7;
      final span = (x1 - x0) - 3.6;
      for (var i = 0; i < count; i++) {
        final h1 = _hash(i * 11 + salt + 1);
        final h2 = _hash(i * 11 + salt + 2);
        final h3 = _hash(i * 11 + salt + 3);
        final h4 = _hash(i * 11 + salt + 4);
        final x = x0 + 1.8 + (i + 0.25 + 0.5 * h1) / count * span;
        final y = yFront + 0.12 + 0.18 * h2;
        final breathe = math.sin(frame.time * 1.3 + h1 * 6.28) * 0.012;
        final benchJump = benchMood > 0.02 && h2 > 0.35
            ? math.sin(frame.time * 7.0 + h1 * 6.28) *
                  benchMood *
                  (0.04 + 0.05 * h4)
            : 0.0;
        final body = proj.project(Vec3(x, y, 0.82 + breathe + benchJump));
        final head = proj.project(Vec3(x, y, 1.25 + breathe + benchJump));
        final knee = proj.project(Vec3(x, y - 0.42, 0.47));
        if (body == null || head == null || knee == null) continue;
        final ppm = body.pixelsPerMeter.clamp(1.0, 14.0).toDouble();
        final shirt = switch (h3) {
          < 0.30 => const Color(0xFFF2D13A), // yellow training bib
          < 0.42 => const Color(0xFF7CD6FF), // blue training bib
          < 0.68 => primary,
          < 0.84 => secondary,
          _ => const Color(0xFF23262B),
        };
        final shorts = Color.lerp(
          const Color(0xFF14181B),
          Colors.white,
          h4 > 0.7 ? 0.55 : 0.0,
        )!;
        final skin = _skinPalette[(_hash(i * 17 + salt + 5) * _skinPalette.length)
            .floor()
            .clamp(0, _skinPalette.length - 1)];
        final hair = _hairPalette[(_hash(i * 17 + salt + 6) * _hairPalette.length)
            .floor()
            .clamp(0, _hairPalette.length - 1)];

        // Seated thighs and shins.
        qp
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(1.4, ppm * 0.16)
          ..color = shorts;
        final hip = Offset(body.x, body.y + ppm * 0.20);
        canvas.drawLine(hip, Offset(knee.x - ppm * 0.11, knee.y), qp);
        canvas.drawLine(hip, Offset(knee.x + ppm * 0.11, knee.y), qp);
        qp
          ..strokeWidth = math.max(1.0, ppm * 0.12)
          ..color = skin;
        canvas.drawLine(
          Offset(knee.x - ppm * 0.11, knee.y),
          Offset(knee.x - ppm * 0.12, knee.y + ppm * 0.28),
          qp,
        );
        canvas.drawLine(
          Offset(knee.x + ppm * 0.11, knee.y),
          Offset(knee.x + ppm * 0.12, knee.y + ppm * 0.28),
          qp,
        );

        // Torso and head.
        qp
          ..style = PaintingStyle.fill
          ..color = shirt;
        final bodyW = math.max(2.2, ppm * 0.46);
        final bodyH = math.max(2.8, ppm * 0.62);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(body.x, body.y), width: bodyW, height: bodyH),
          qp,
        );
        qp.color = skin;
        final headR = math.max(1.0, ppm * 0.145);
        canvas.drawCircle(Offset(head.x, head.y), headR, qp);
        qp.color = hair;
        canvas.drawArc(
          Rect.fromCircle(center: Offset(head.x, head.y), radius: headR),
          math.pi * 1.02,
          math.pi * 0.96,
          true,
          qp,
        );
      }
    }

    dugout(21.0, 40.0, frame.homeColor, frame.homeTrim, 17);
    dugout(65.0, 84.0, frame.awayColor, frame.awayTrim, 31);
  }

  void _paintSidelineCrew(Canvas canvas, CameraProjection proj) {
    final qp = Paint();
    void person({
      required Vec3 at,
      required Color shirt,
      required Color trousers,
      required double height,
      required bool crouch,
      required int seed,
    }) {
      final foot = proj.project(at);
      final body = proj.project(
        Vec3(at.x, at.y, at.z + height * (crouch ? 0.40 : 0.66)),
      );
      final head = proj.project(
        Vec3(at.x, at.y, at.z + height * (crouch ? 0.74 : 0.99)),
      );
      if (foot == null || body == null || head == null) return;
      final ppm = body.pixelsPerMeter.clamp(1.0, 14.0).toDouble();
      final skin = _skinPalette[(_hash(seed * 13 + 5) * _skinPalette.length)
          .floor()
          .clamp(0, _skinPalette.length - 1)];
      final hair = _hairPalette[(_hash(seed * 13 + 9) * _hairPalette.length)
          .floor()
          .clamp(0, _hairPalette.length - 1)];
      qp
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(1.1, ppm * 0.11)
        ..color = trousers;
      final hipY = body.y + ppm * (crouch ? 0.10 : 0.20);
      final legSpread = crouch ? ppm * 0.20 : ppm * 0.10;
      canvas.drawLine(
        Offset(body.x - ppm * 0.06, hipY),
        Offset(foot.x - legSpread, foot.y),
        qp,
      );
      canvas.drawLine(
        Offset(body.x + ppm * 0.06, hipY),
        Offset(foot.x + legSpread, foot.y),
        qp,
      );
      qp
        ..style = PaintingStyle.fill
        ..color = shirt;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(body.x, body.y),
          width: math.max(2.2, ppm * 0.44),
          height: math.max(2.8, ppm * (crouch ? 0.50 : 0.58)),
        ),
        qp,
      );
      qp.color = skin;
      final headRadius = math.max(1.0, ppm * 0.135);
      canvas.drawCircle(Offset(head.x, head.y), headRadius, qp);
      qp.color = hair;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(head.x, head.y), radius: headRadius),
        math.pi * 1.02,
        math.pi * 0.96,
        true,
        qp,
      );
    }

    // Stewards in hi-vis vests along the far touchline.
    final stewardCount = lowEffects ? 5 : 8;
    for (var i = 0; i < stewardCount; i++) {
      final x = 7.0 + i * (91.0 / math.max(1, stewardCount - 1));
      final h = _hash(i * 17 + 41);
      final vest = h < 0.62
          ? const Color(0xFFF4D23C)
          : const Color(0xFFF07A2A);
      person(
        at: Vec3(x, 69.35, 0.0),
        shirt: vest,
        trousers: const Color(0xFF1A1E22),
        height: 1.72 + 0.12 * h,
        crouch: false,
        seed: i + 100,
      );
    }

    // Photographers crouching behind both goal lines with camera flashes.
    final photoCount = lowEffects ? 3 : 5;
    for (final side in [0, 1]) {
      for (var i = 0; i < photoCount; i++) {
        final y = 25.5 + i * 4.1;
        final x = side == 0
            ? -(2.0 + (i % 2) * 0.75)
            : Pitch3DCamera.fieldLength + 2.0 + (i % 2) * 0.75;
        final seed = side * 20 + i + 7;
        final shirt = i.isEven
            ? const Color(0xFF1B2329)
            : const Color(0xFF2A3140);
        person(
          at: Vec3(x, y, 0.0),
          shirt: shirt,
          trousers: const Color(0xFF14181B),
          height: 1.58,
          crouch: true,
          seed: seed,
        );
        if (!lowEffects) {
          final flashPhase =
              (frame.time * 1.9 + i * 0.31 + side * 0.47) % 1.0;
          if (flashPhase > 0.93) {
            final q = proj.project(Vec3(x, y, 0.85));
            if (q != null) {
              final r = math.max(1.1, q.pixelsPerMeter * 0.12);
              qp.color = Colors.white.withValues(
                alpha:
                    ((flashPhase - 0.93) / 0.07)
                        .clamp(0.0, 1.0)
                        .toDouble() *
                    0.85,
              );
              canvas.drawCircle(Offset(q.x + r, q.y), r, qp);
              canvas.drawCircle(Offset(q.x + r, q.y), r * 0.45, qp);
            }
          }
        }
      }
    }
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

  void _paintWeather(Canvas canvas, Size size, CameraProjection proj) {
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
      // World-space splash rings on the wet pitch.
      final splashCount = lowEffects ? 6 : 22;
      final ripplePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      for (var i = 0; i < splashCount; i++) {
        final h1 = _hash(i * 23 + 11);
        final h2 = _hash(i * 23 + 17);
        final h3 = _hash(i * 23 + 19);
        final cycle = (t * (1.4 + 1.2 * h3) + h2) % 1.0;
        if (cycle > 0.72) continue;
        final life = cycle / 0.72;
        final q = proj.project(Vec3(h1 * 105.0, h2 * 68.0, 0.02));
        if (q == null) continue;
        final r = (0.16 + 0.55 * life) * q.pixelsPerMeter;
        if (r < 1.0) continue;
        ripplePaint.color = Colors.white.withValues(
          alpha: (1.0 - life) * 0.28,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(q.x, q.y),
            width: r * 2.4,
            height: r * 0.85,
          ),
          ripplePaint,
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
    // Wet pitch puddles reflecting the floodlights in the rain.
    if (frame.weather == Pitch3DWeather.rain) {
      final puddleCount = lowEffects ? 3 : 7;
      final puddlePaint = Paint();
      for (var i = 0; i < puddleCount; i++) {
        final h1 = _hash(i * 31 + 5);
        final h2 = _hash(i * 31 + 9);
        final h3 = _hash(i * 31 + 13);
        final h4 = _hash(i * 31 + 17);
        final cx = 8.0 + h1 * 89.0;
        final cy = 6.0 + h2 * 56.0;
        final rx = 1.8 + h3 * 3.6;
        final ry = 1.0 + h4 * 1.8;
        final path = Path();
        var started = false;
        for (var k = 0; k < 14; k++) {
          final a = k / 14 * math.pi * 2;
          final q = proj.project(
            Vec3(cx + math.cos(a) * rx, cy + math.sin(a) * ry, 0.02),
          );
          if (q == null) {
            started = false;
            continue;
          }
          if (!started) {
            path.moveTo(q.x, q.y);
            started = true;
          } else {
            path.lineTo(q.x, q.y);
          }
        }
        if (!started) continue;
        path.close();
        puddlePaint.color = const Color(0xFFBFE3F5).withValues(
          alpha: 0.045 + 0.065 * h3,
        );
        canvas.drawPath(path, puddlePaint);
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

  void _paintCornerFlags(Canvas canvas, CameraProjection proj) {
    const length = Pitch3DCamera.fieldLength;
    const width = Pitch3DCamera.fieldWidth;
    final corners = <(double, double, double)>[
      (0.35, 0.35, 0.0),
      (length - 0.35, 0.35, 1.3),
      (0.35, width - 0.35, 2.4),
      (length - 0.35, width - 0.35, 3.1),
    ];
    final polePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (final (cx, cy, phase) in corners) {
      final base = proj.project(Vec3(cx, cy, 0));
      final top = proj.project(Vec3(cx, cy, 1.55));
      if (base == null || top == null) continue;
      canvas.drawLine(Offset(base.x, base.y), Offset(top.x, top.y), polePaint);
      final towardX = cx < length / 2 ? 1.0 : -1.0;
      final towardY = cy < width / 2 ? 1.0 : -1.0;
      final wave = math.sin(frame.time * 6.2 + phase) * 0.14;
      final p1 = proj.project(Vec3(cx, cy, 1.52));
      final p2 = proj.project(
        Vec3(cx + towardX * 0.72, cy + towardY * 0.10, 1.44 + wave),
      );
      final p3 = proj.project(
        Vec3(cx + towardX * 0.64, cy + towardY * 0.08, 1.08 + wave * 0.7),
      );
      final p4 = proj.project(Vec3(cx, cy, 1.12));
      if (p1 == null || p2 == null || p3 == null || p4 == null) continue;
      final flagPath = Path()
        ..moveTo(p1.x, p1.y)
        ..lineTo(p2.x, p2.y)
        ..lineTo(p3.x, p3.y)
        ..lineTo(p4.x, p4.y)
        ..close();
      canvas.drawPath(
        flagPath,
        Paint()
          ..color = const Color(0xFFF2D13A).withValues(alpha: 0.88),
      );
      canvas.drawPath(
        flagPath,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
    }
  }

  void _paintSetPieceMarker(Canvas canvas, CameraProjection proj) {
    if (frame.setPiecePhase.isEmpty ||
        frame.setPieceType.isEmpty ||
        frame.setPieceType == 'penalty') {
      return;
    }
    final progress = frame.setPieceProgress.clamp(0.0, 1.0).toDouble();
    final ready = frame.setPiecePhase == 'ready';
    final kick = frame.setPiecePhase == 'kick';
    final color = kick || ready ? AppColors.accent : Colors.white;
    final alpha = kick
        ? 0.78
        : (ready ? 0.62 : 0.34 + 0.18 * progress);
    final radius = kick ? 1.7 : 1.15 + (ready ? 0.20 : 0.45 * progress);
    final ring = Paint()
      ..color = color.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = kick ? 2.2 : 1.6
      ..strokeCap = StrokeCap.round;
    final path = Path();
    var started = false;
    const segments = 28;
    for (var i = 0; i <= segments; i++) {
      final a = i / segments * math.pi * 2.0;
      final p = proj.project(
        Vec3(
          frame.setPieceSpotX + math.cos(a) * radius,
          frame.setPieceSpotY + math.sin(a) * radius,
          0.04,
        ),
      );
      if (p == null) continue;
      if (!started) {
        path.moveTo(p.x, p.y);
        started = true;
      } else {
        path.lineTo(p.x, p.y);
      }
    }
    if (started) canvas.drawPath(path, ring);
    // Short approach vector from the taker side toward the goal in ready/kick.
    if (ready || kick) {
      final goalX = frame.setPieceAttackDirection >= 0 ? 105.0 : 0.0;
      final dirX = goalX > frame.setPieceSpotX ? 1.0 : -1.0;
      final from = proj.project(
        Vec3(frame.setPieceSpotX, frame.setPieceSpotY, 0.05),
      );
      final to = proj.project(
        Vec3(
          frame.setPieceSpotX + dirX * (ready ? 2.2 : 4.5),
          frame.setPieceSpotY,
          0.05,
        ),
      );
      if (from != null && to != null) {
        canvas.drawLine(
          Offset(from.x, from.y),
          Offset(to.x, to.y),
          Paint()
            ..color = color.withValues(alpha: alpha * 0.65)
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round,
        );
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

  void _paintShotAim(Canvas canvas, CameraProjection proj) {
    final aim = frame.shotAim;
    if (aim == null) return;
    final ball = frame.ball;
    final from = proj.project(Vec3(ball.x, ball.y, 0.28));
    final to = proj.project(Vec3(105.0, aim.targetY, 0.9));
    if (from == null || to == null) return;
    final start = Offset(from.x, from.y);
    final end = Offset(to.x, to.y);
    final delta = end - start;
    final length = delta.distance;
    if (length < 1.0) return;
    final dir = delta / length;
    final charge = aim.power.clamp(0.0, 1.0).toDouble();
    final inside = aim.onTarget;
    final color = aim.charging
        ? Color.lerp(AppColors.accent, Colors.white, 0.15 + 0.55 * charge)!
        : (inside ? Colors.white : AppColors.danger);
    final linePaint = Paint()
      ..strokeCap = StrokeCap.round
      ..color = Colors.black.withValues(alpha: 0.38)
      ..strokeWidth = aim.charging ? 5.8 : 4.4;
    canvas.drawLine(start, end, linePaint);
    linePaint
      ..color = color.withValues(alpha: 0.96)
      ..strokeWidth = aim.charging ? 3.2 + 2.2 * charge : 2.6;
    canvas.drawLine(start, end, linePaint);
    final headLength = 10.0 + 6.0 * charge;
    final perp = Offset(-dir.dy, dir.dx);
    final base = end - dir * headLength;
    final path = Path()
      ..moveTo(end.dx, end.dy)
      ..lineTo(
        base.dx + perp.dx * headLength * 0.55,
        base.dy + perp.dy * headLength * 0.55,
      )
      ..lineTo(
        base.dx - perp.dx * headLength * 0.55,
        base.dy - perp.dy * headLength * 0.55,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    final ringColor = inside ? AppColors.accent : AppColors.danger;
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..color = ringColor.withValues(alpha: 0.92);
    canvas.drawCircle(end, inside ? 7.0 : 9.0, ringPaint);
    canvas.drawCircle(end, 2.0, Paint()..color = ringColor);
    if (aim.charging) {
      final arcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round
        ..color = AppColors.accent;
      canvas.drawArc(
        Rect.fromCircle(center: start, radius: 18.0),
        -math.pi / 2,
        math.pi * 2 * charge,
        false,
        arcPaint,
      );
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

  void _paintControlledMarker(
    Canvas canvas,
    Size size,
    CameraProjection proj,
  ) {
    Pitch3DPlayer? controlled;
    for (final p in frame.players) {
      if (p.id == controlledId || p.isControlled) {
        controlled = p;
        break;
      }
    }
    if (controlled == null) return;
    final p = controlled;
    final ground = proj.project(Vec3(p.x, p.y, 0));
    final inside = ground != null &&
        ground.x >= 8 &&
        ground.x <= size.width - 8 &&
        ground.y >= 8 &&
        ground.y <= size.height - 8;
    final fill = Paint()..color = AppColors.accent;
    final outline = Paint()
      ..color = Colors.black.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;
    final inner = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..strokeJoin = StrokeJoin.round;
    if (inside) {
      final h = figureHeightPixels(
        ground.pixelsPerMeter,
        p.appearanceSeed,
        energy: p.energy,
      );
      final g = controlledMarkerGeometry(
        groundX: ground.x,
        groundY: ground.y,
        figureHeight: h,
        time: frame.time,
        seed: p.appearanceSeed,
        reduceMotion: reduceMotion,
      );
      final path = Path()
        ..moveTo(g.tip.dx, g.tip.dy)
        ..lineTo(g.left.dx, g.left.dy)
        ..lineTo(g.right.dx, g.right.dy)
        ..close();
      canvas.drawPath(path, fill);
      canvas.drawPath(path, outline);
      canvas.drawPath(path, inner);
      return;
    }
    // Fallback: arrow on the nearest screen edge pointing toward the player.
    double dirX;
    double dirY;
    if (ground != null) {
      dirX = ground.x - size.width / 2;
      dirY = ground.y - size.height / 2;
    } else {
      dirX = p.x >= camera.targetX ? 1.0 : -1.0;
      dirY = p.y >= camera.targetY ? 0.35 : -0.35;
    }
    final angle = math.atan2(dirY, dirX).toDouble();
    final radiusScale = math.min(size.width, size.height) * 0.36;
    final cx = (size.width / 2 + math.cos(angle) * radiusScale)
        .clamp(16.0, math.max(16.0, size.width - 16.0))
        .toDouble();
    final cy = (size.height / 2 + math.sin(angle) * radiusScale)
        .clamp(16.0, math.max(16.0, size.height - 16.0))
        .toDouble();
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(angle + math.pi / 2);
    final s = ((math.min(size.width, size.height) * 0.04).clamp(10.0, 14.0))
        .toDouble();
    final path = Path()
      ..moveTo(0, s * 0.7)
      ..lineTo(-s * 0.55, -s * 0.55)
      ..lineTo(s * 0.55, -s * 0.55)
      ..close();
    canvas.drawPath(path, fill);
    canvas.drawPath(path, outline);
    canvas.restore();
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
    final isControlled = p.isControlled || p.id == controlledId;
    // Вторичное кольцо управляемого игрока: тоньше и прозрачнее, чтобы не
    // спорить со стрелкой-маркером над головой.
    if (isControlled) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(fx, fy),
          width: h * 0.98,
          height: h * 0.34,
        ),
        Paint()..color = AppColors.accent.withValues(alpha: 0.08),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(fx, fy),
          width: h * 0.98,
          height: h * 0.34,
        ),
        Paint()
          ..color = AppColors.accent.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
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
    final stumble =
        p.offBalance && !reduceMotion
            ? (math.sin(frame.time * 14.0 + seed) * 0.030 + 0.040) * h
            : (p.offBalance ? 0.045 * h : 0.0);
    final lean =
        moveDir * (0.010 + 0.030 * runIntensity + 0.020 * tired) * h +
        faceDir * pose.lean * h +
        sway +
        stumble * (faceDir >= 0 ? 1.0 : -1.0);
    final bodyRotation = faceDir *
        (pose.dive * 1.15 -
            pose.tackle * 0.5 -
            pose.slide * 1.05 +
            pose.fall * 1.30 +
            (p.offBalance
                ? (reduceMotion
                      ? 0.10
                      : 0.08 * math.sin(frame.time * 12.0 + seed))
                : 0.0));
    final bodyOffsetY = h *
        (-0.10 * pose.dive -
            0.18 * pose.header -
            0.26 * pose.jump +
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
    // Two-bone arm IK: elbow bends outward so arms do not look like sticks
    // during running, catching, throwing and celebrating.
    Offset elbowFor(Offset shoulder, Offset hand, double side) {
      final dx = hand.dx - shoulder.dx;
      final dy = hand.dy - shoulder.dy;
      final len = math.sqrt(dx * dx + dy * dy);
      const upper = 0.17;
      const lower = 0.17;
      final upperLen = upper * h;
      final lowerLen = lower * h;
      if (len < 1e-4) {
        return Offset(shoulder.dx + side * 0.05 * h, shoulder.dy + 0.12 * h);
      }
      final d = len.clamp(
        (upperLen - lowerLen).abs() + 0.001 * h,
        upperLen + lowerLen - 0.001 * h,
      );
      final ux = dx / len;
      final uy = dy / len;
      final along =
          (upperLen * upperLen - lowerLen * lowerLen + d * d) / (2 * d);
      final bend = math.sqrt(
        math.max(0.0, upperLen * upperLen - along * along),
      );
      var perp = Offset(-uy, ux);
      if (perp.dx * side < 0) perp = Offset(uy, -ux);
      return Offset(
        shoulder.dx + ux * along + perp.dx * bend,
        shoulder.dy + uy * along + perp.dy * bend,
      );
    }

    final leftElbow = elbowFor(leftShoulder, leftHand, -1.0);
    final rightElbow = elbowFor(rightShoulder, rightHand, 1.0);
    if (!lowEffects) {
      strokePaint
        ..color = Colors.black.withValues(alpha: 0.20)
        ..strokeWidth = 0.10 * h
        ..strokeCap = StrokeCap.round;
      for (final arm in [
        (leftShoulder, leftElbow, leftHand),
        (rightShoulder, rightElbow, rightHand),
      ]) {
        canvas.drawLine(arm.$1, arm.$2, strokePaint);
        canvas.drawLine(arm.$2, arm.$3, strokePaint);
      }
    }
    strokePaint
      ..color = p.shirtColor
      ..strokeWidth = 0.075 * h
      ..strokeCap = StrokeCap.round;
    for (final arm in [
      (leftShoulder, leftElbow, leftHand),
      (rightShoulder, rightElbow, rightHand),
    ]) {
      canvas.drawLine(arm.$1, arm.$2, strokePaint);
      canvas.drawLine(arm.$2, arm.$3, strokePaint);
    }
    // Sleeve cuffs in trim colour.
    strokePaint
      ..color = p.trimColor
      ..strokeWidth = 0.078 * h;
    for (final arm in [
      (leftShoulder, leftElbow),
      (rightShoulder, rightElbow),
    ]) {
      canvas.drawLine(
        arm.$1,
        Offset.lerp(arm.$1, arm.$2, 0.62)!,
        strokePaint,
      );
    }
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
    // Head look-at: turn the head slightly toward the ball (world XY mapped
    // to the 2.5D plane) so players watch the play, not just their facing.
    final lookDx = frame.ball.x - p.x;
    final lookDy = frame.ball.y - p.y;
    final lookDist = math.sqrt(lookDx * lookDx + lookDy * lookDy);
    var headLookX = 0.0;
    var headLookY = 0.0;
    if (lookDist > 0.4) {
      headLookX =
          (lookDx / lookDist).clamp(-1.0, 1.0) * 0.014 * h;
      headLookY =
          -(lookDy / lookDist).clamp(-1.0, 1.0) * 0.008 * h;
      // Keep the look subtle during actions so poses stay readable.
      final actionWeight = p.pose == Pitch3DPose.run ? 1.0 : 0.55;
      headLookX *= actionWeight;
      headLookY *= actionWeight;
    }
    final headCenter = Offset(
      fx + lean * 1.4 + faceDir * 0.16 * h * pose.header + headLookX,
      fy -
          0.985 * h +
          drop -
          idleBob +
          0.05 * h * pose.header +
          headLookY,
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
      case Pitch3DPose.ready:
        final k = math.sin(p * math.pi).abs();
        return _PoseFactors(
          crouch: 0.20 + 0.05 * k,
          armsForward: 0.22,
          lean: 0.05,
        );
      case Pitch3DPose.call:
        final k = math.sin(p * math.pi).abs();
        return _PoseFactors(
          armsUp: 0.55 + 0.35 * k,
          bounce: 0.08 * k,
          lean: -0.04,
        );
      case Pitch3DPose.handsOnKnees:
        return const _PoseFactors(
          crouch: 0.40,
          lean: 0.16,
          armsForward: 0.18,
        );
      case Pitch3DPose.applause:
        final k = math.sin(p * math.pi * 6.0).abs();
        return _PoseFactors(
          armsForward: 0.55 + 0.15 * k,
          bounce: 0.06 * k,
        );
      case Pitch3DPose.point:
        return const _PoseFactors(
          armsForward: 0.85,
          lean: 0.04,
        );
      case Pitch3DPose.cross:
        // Навес: корпус отклонён назад, высокий замах и проводка.
        if (p < 0.42) {
          final t = (p / 0.42).clamp(0.0, 1.0).toDouble();
          final windup = math.sin(t * math.pi / 2);
          return _PoseFactors(
            kickBack: 0.82 * windup,
            lean: -0.24 * windup,
            armsForward: 0.34 * windup,
          );
        }
        if (p < 0.72) {
          final t = ((p - 0.42) / 0.30).clamp(0.0, 1.0).toDouble();
          final forward = math.sin(t * math.pi / 2);
          return _PoseFactors(
            kickBack: 0.82 * (1.0 - forward),
            kickForward: 0.90 * forward,
            lean: -0.16 + 0.28 * forward,
            armsForward: 0.34 + 0.20 * forward,
            armsUp: 0.16 * forward,
          );
        }
        final follow = math.cos(((p - 0.72) / 0.28).clamp(0.0, 1.0) * math.pi / 2);
        return _PoseFactors(
          kickForward: 0.90 * follow,
          lean: 0.12 * follow,
          armsForward: 0.34 * follow,
          armsUp: 0.12 * follow,
        );
      case Pitch3DPose.longPass:
        if (p < 0.40) {
          final t = (p / 0.40).clamp(0.0, 1.0).toDouble();
          final windup = math.sin(t * math.pi / 2);
          return _PoseFactors(
            kickBack: 0.78 * windup,
            lean: -0.16 * windup,
            armsForward: 0.28 * windup,
          );
        }
        if (p < 0.68) {
          final t = ((p - 0.40) / 0.28).clamp(0.0, 1.0).toDouble();
          final forward = math.sin(t * math.pi / 2);
          return _PoseFactors(
            kickBack: 0.78 * (1.0 - forward),
            kickForward: 0.84 * forward,
            lean: 0.16 * forward,
            armsForward: 0.44 * forward,
          );
        }
        final follow = math.cos(((p - 0.68) / 0.32).clamp(0.0, 1.0) * math.pi / 2);
        return _PoseFactors(
          kickForward: 0.84 * follow,
          lean: 0.16 * follow,
          armsForward: 0.44 * follow,
        );
      case Pitch3DPose.firstTouch:
        final k = math.sin(p * math.pi);
        return _PoseFactors(
          crouch: 0.18 * k,
          lean: 0.06 * k,
          armsForward: 0.14 * k,
          bounce: 0.04 * k,
        );
      case Pitch3DPose.chestControl:
        final k = math.sin(p * math.pi);
        return _PoseFactors(
          crouch: 0.10 * k,
          lean: -0.12 * k,
          armsForward: 0.22 * k,
          armsUp: 0.12 * k,
          header: 0.20 * k,
        );
      case Pitch3DPose.jumpHeader:
        final jump = math.sin(p * math.pi).abs();
        final contact = math.sin((p.clamp(0.25, 0.85) - 0.25) / 0.60 * math.pi).abs();
        return _PoseFactors(
          jump: jump,
          header: contact * 0.85,
          lean: 0.10 * contact,
          armsUp: 0.24 * jump,
          armsForward: 0.15 * contact,
        );
      case Pitch3DPose.volley:
        if (p < 0.38) {
          final t = (p / 0.38).clamp(0.0, 1.0).toDouble();
          final windup = math.sin(t * math.pi / 2);
          return _PoseFactors(
            kickBack: 0.92 * windup,
            lean: -0.20 * windup,
            armsForward: 0.36 * windup,
            crouch: 0.08 * windup,
          );
        }
        final t = ((p - 0.38) / 0.62).clamp(0.0, 1.0).toDouble();
        final forward = math.sin(t * math.pi);
        return _PoseFactors(
          kickForward: 0.96 * forward,
          lean: -0.10 * forward,
          armsForward: 0.30 * forward,
          crouch: 0.06 * forward,
        );
      case Pitch3DPose.jockey:
        return const _PoseFactors(
          crouch: 0.30,
          armsForward: 0.32,
          lean: 0.06,
        );
      case Pitch3DPose.backpedal:
        return const _PoseFactors(
          crouch: 0.10,
          armsForward: 0.16,
          lean: -0.05,
        );
      case Pitch3DPose.sprint:
        return const _PoseFactors(
          lean: 0.08,
          armsForward: 0.12,
        );
      case Pitch3DPose.gkSet:
        return const _PoseFactors(
          crouch: 0.34,
          armsForward: 0.46,
          lean: 0.05,
        );
      case Pitch3DPose.gkDiveLow:
        final k = math.sin(p * math.pi);
        return _PoseFactors(
          dive: k * 0.95,
          crouch: 0.12 * k,
          armsForward: 0.92 * k,
          lean: 0.08 * k,
        );
      case Pitch3DPose.gkDiveHigh:
        final k = math.sin(p * math.pi);
        return _PoseFactors(
          dive: k * 0.75,
          jump: k * 0.72,
          armsForward: 0.88 * k,
          armsUp: 0.92 * k,
          lean: 0.05 * k,
        );
      case Pitch3DPose.gkPunch:
        final k = math.sin(p * math.pi);
        return _PoseFactors(
          armsForward: 1.0 * k,
          crouch: 0.10 * k,
          lean: 0.08 * k,
          jump: 0.18 * k,
        );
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
        oldDelegate.controlledId != controlledId ||
        oldDelegate.reduceMotion != reduceMotion ||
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

class _CrowdFanSeed {
  const _CrowdFanSeed({
    required this.u,
    required this.h2,
    required this.h3,
    required this.h4,
    required this.waveFreq,
    required this.wavePhase,
    required this.headColor,
    required this.armColor,
    required this.armRaise,
    required this.lightRoll,
  });

  final double u;
  final double h2;
  final double h3;
  final double h4;
  final double waveFreq;
  final double wavePhase;
  final Color headColor;
  final Color armColor;
  final bool armRaise;
  final double lightRoll;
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
    this.jump = 0.0,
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
  final double jump;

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
      jump: mix(a.jump, b.jump),
    );
  }
}
