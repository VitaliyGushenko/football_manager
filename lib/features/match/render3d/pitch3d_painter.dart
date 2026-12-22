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
    this.flashType = Pitch3DFlashType.none,
    this.flashIntensity = 0.0,
    this.flashPhase = 0.0,
  });

  final Pitch3DFrame frame;
  final Pitch3DCamera camera;
  final bool showZones;
  final String? selectedId;

  /// Event flash overlay (goal, save, block, card, foul).
  final Pitch3DFlashType flashType;
  final double flashIntensity;
  final double flashPhase;

  /// Visual height of a player figure in meters. Exaggerated (1.8 m * 2) so
  /// that figures stay readable in small phone pitch panels.
  static const double playerVisualHeight = 3.6;
  static const double ballVisualRadius = 0.55;

  static const Color _skin = Color(0xFFE7B88C);
  static const Color _hair = Color(0xFF2A2119);
  static const Color _boot = Color(0xFF1D1D1D);
  static const Color _lineColor = Color(0xCCE9F3EC);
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
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(10)),
    );

    _paintBackdrop(canvas, size);
    _paintStands(canvas, size, proj);
    _paintSurround(canvas, proj);
    _paintAdBoards(canvas, proj);
    _paintPitch(canvas, proj);
    _paintMarkings(canvas, proj);
    _paintGoals(canvas, proj);
    if (showZones) _paintZones(canvas, proj);
    _paintActors(canvas, proj);
    _paintFlash(canvas, size, proj);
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
        final confettiPieces = size.width < 480 ? 44 : 72;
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
    canvas.drawRect(
      rect,
      Paint()
        ..shader = _cachedShader(
          'bg|$sizeKey',
          () => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF07110C), Color(0xFF0E1F16)],
          ).createShader(rect),
        ),
    );
    // Soft floodlight glows in the top corners.
    const glowColors = [Color(0x29BFE6CF), Color(0x00BFE6CF)];
    for (var i = 0; i < 2; i++) {
      final cx = i == 0 ? size.width * 0.1 : size.width * 0.9;
      final center = Offset(cx, size.height * 0.04);
      final radius = size.height * 0.55;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = _cachedShader(
            'glow|$sizeKey|$i',
            () => RadialGradient(colors: glowColors)
                .createShader(Rect.fromCircle(center: center, radius: radius)),
          ),
      );
    }
  }

  void _paintStands(Canvas canvas, Size size, CameraProjection proj) {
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
    // Lower tier behind the far touchline.
    final tier = _quadPath(proj, const [
      Vec3(-90, 75, 0),
      Vec3(195, 75, 0),
      Vec3(195, 93, 14),
      Vec3(-90, 93, 14),
    ]);
    if (tier != null) {
      canvas.drawPath(tier, Paint()..color = const Color(0xFF0D1D15));
    }
    final roof = _quadPath(proj, const [
      Vec3(-90, 93, 14),
      Vec3(195, 93, 14),
      Vec3(195, 99, 40),
      Vec3(-90, 99, 40),
    ]);
    if (roof != null) {
      canvas.drawPath(roof, Paint()..color = const Color(0xFF08120C));
    }

    // Deterministic crowd speckle in screen space between top edge and the
    // projected far touchline.
    final farEdge = proj.project(
      const Vec3(Pitch3DCamera.fieldLength / 2, 68, 0),
    );
    if (farEdge == null) return;
    final crowdBottom = farEdge.y - size.height * 0.02;
    if (crowdBottom <= 0) return;
    final dotPaint = Paint();
    final crowdDots = size.width < 480 ? 80 : 130;
    for (var i = 0; i < crowdDots; i++) {
      final h1 = _hash(i * 3 + 1);
      final h2 = _hash(i * 3 + 2);
      final h3 = _hash(i * 3 + 3);
      final x = h1 * size.width;
      final y = h2 * crowdBottom;
      dotPaint.color = Colors.white.withValues(alpha: 0.06 + 0.16 * h3);
      canvas.drawCircle(Offset(x, y), 0.8 + 1.1 * h3, dotPaint);
    }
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
      canvas.drawPath(
        outline,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: 0.055),
              Colors.transparent,
              Colors.black.withValues(alpha: 0.06),
            ],
          ).createShader(outline.getBounds()),
      );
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
      ..lineTo(top.x + 5.5, top.y - 2.5)
      ..lineTo(top.x + 4.5, top.y + 3.5)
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
    // Net grid on the back plane.
    for (var i = 1; i < 8; i++) {
      final y = y1 + (y2 - y1) * i / 8;
      _line(
        canvas,
        proj,
        netPaint,
        Vec3(backX, y, 0),
        Vec3(backX, y, height * 0.8),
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
    actors.sort((a, b) => b.depth.compareTo(a.depth));

    for (final actor in actors) {
      if (actor.isBall) {
        _paintBall(canvas, proj, ball);
      } else if (actor.player != null) {
        _paintPlayer(canvas, proj, actor.player!);
      }
    }
  }

  void _paintPlayer(Canvas canvas, CameraProjection proj, Pitch3DPlayer p) {
    final foot = proj.project(Vec3(p.x, p.y, 0));
    if (foot == null) return;
    final fx = foot.x;
    final fy = foot.y;
    final h = playerVisualHeight * foot.pixelsPerMeter;
    if (h < 5) return;

    // Ground shadow.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(fx, fy),
        width: h * 0.72,
        height: h * 0.24,
      ),
      Paint()..color = const Color(0x55000000),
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

    final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
    final faceDir = math.cos(p.facing) >= 0 ? 1.0 : -1.0;
    final lean =
        (speed > 0.5 ? (p.vx >= 0 ? 1.0 : -1.0) : faceDir) *
        (0.012 + 0.018 * (speed / 8.0).clamp(0.0, 1.0)) *
        h;

    final pose = p.pose;
    final posePhase = p.posePhase.clamp(0.0, 1.0).toDouble();
    var kickFactor = 0.0;
    var bodyRotation = 0.0;
    var bodyOffsetY = 0.0;
    if (pose == Pitch3DPose.kick) {
      kickFactor = math.sin(posePhase * math.pi);
    } else if (pose == Pitch3DPose.dive) {
      final k = math.sin(posePhase * math.pi);
      bodyRotation = faceDir * 1.15 * k;
      bodyOffsetY = -0.10 * h * k;
    } else if (pose == Pitch3DPose.tackle) {
      final k = math.sin(posePhase * math.pi);
      bodyRotation = -faceDir * 0.5 * k;
      bodyOffsetY = 0.10 * h * k;
    } else if (pose == Pitch3DPose.celebrate) {
      bodyOffsetY = -0.10 * h * math.sin(posePhase * math.pi * 2.0).abs();
    }

    final stride = math.sin(p.stride);
    final hipY = fy - 0.47 * h;
    final legSwing = stride * 0.13 * h;
    var leftFoot = Offset(fx - 0.07 * h - legSwing, fy - 0.02 * h);
    var rightFoot = Offset(fx + 0.07 * h + legSwing, fy - 0.02 * h);
    if (kickFactor > 0) {
      if (faceDir >= 0) {
        rightFoot = Offset(
          fx + 0.07 * h + faceDir * 0.45 * h * kickFactor,
          fy - 0.02 * h - 0.34 * h * kickFactor,
        );
      } else {
        leftFoot = Offset(
          fx - 0.07 * h + faceDir * 0.45 * h * kickFactor,
          fy - 0.02 * h - 0.34 * h * kickFactor,
        );
      }
    }

    // Body transform for dive/tackle/celebrate (shadow and rings stay on grass).
    canvas.save();
    if (bodyRotation != 0 || bodyOffsetY != 0) {
      canvas.translate(fx, fy + bodyOffsetY);
      if (bodyRotation != 0) canvas.rotate(bodyRotation);
      canvas.translate(-fx, -fy);
    }

    final legPaint = Paint()
      ..color = Color.lerp(p.shirtColor, Colors.black, 0.6)!
      ..strokeWidth = 0.085 * h
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(fx - 0.06 * h, hipY), leftFoot, legPaint);
    canvas.drawLine(Offset(fx + 0.06 * h, hipY), rightFoot, legPaint);
    // Boots.
    final bootPaint = Paint()..color = _boot;
    canvas.drawOval(
      Rect.fromCenter(
        center: leftFoot.translate(faceDir * 0.02 * h, 0.005 * h),
        width: 0.11 * h,
        height: 0.055 * h,
      ),
      bootPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: rightFoot.translate(faceDir * 0.02 * h, 0.005 * h),
        width: 0.11 * h,
        height: 0.055 * h,
      ),
      bootPaint,
    );

    // Shorts.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(fx, fy - 0.56 * h),
          width: 0.32 * h,
          height: 0.17 * h,
        ),
        Radius.circular(0.05 * h),
      ),
      Paint()..color = p.shortsColor,
    );

    // Arms: swing while running, raised when celebrating.
    final armSwing = -legSwing * 0.55;
    final armPaint = Paint()
      ..color = p.shirtColor
      ..strokeWidth = 0.075 * h
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final leftShoulder = Offset(fx - 0.16 * h + lean, fy - 0.84 * h);
    final rightShoulder = Offset(fx + 0.16 * h + lean, fy - 0.84 * h);
    Offset leftHand;
    Offset rightHand;
    if (pose == Pitch3DPose.celebrate) {
      final wave = math.sin(posePhase * math.pi * 2.0) * 0.04 * h;
      leftHand = Offset(fx - 0.22 * h, fy - 1.06 * h + wave);
      rightHand = Offset(fx + 0.22 * h, fy - 1.06 * h - wave);
    } else {
      leftHand = Offset(fx - 0.19 * h + armSwing, fy - 0.60 * h);
      rightHand = Offset(fx + 0.19 * h - armSwing, fy - 0.60 * h);
    }
    canvas.drawLine(leftShoulder, leftHand, armPaint);
    canvas.drawLine(rightShoulder, rightHand, armPaint);

    // Torso.
    final torsoCenter = Offset(fx + lean, fy - 0.75 * h);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: torsoCenter, width: 0.36 * h, height: 0.32 * h),
        Radius.circular(0.09 * h),
      ),
      Paint()..color = p.shirtColor,
    );
    // Shoulder trim in the secondary kit colour.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(torsoCenter.dx, fy - 0.885 * h),
          width: 0.37 * h,
          height: 0.065 * h,
        ),
        Radius.circular(0.03 * h),
      ),
      Paint()..color = p.trimColor,
    );
    // Shirt number (only when the figure is large enough to read it).
    if (p.number != null && h >= 22) {
      final fontSize = (h * 0.15).roundToDouble().clamp(7.0, 16.0);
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

    // Head and hair.
    final headCenter = Offset(fx + lean * 1.4, fy - 0.985 * h);
    canvas.drawCircle(headCenter, 0.09 * h, Paint()..color = _skin);
    canvas.drawArc(
      Rect.fromCircle(
        center: headCenter.translate(-faceDir * 0.012 * h, -0.008 * h),
        radius: 0.092 * h,
      ),
      math.pi,
      math.pi,
      true,
      Paint()..color = _hair,
    );
    if (p.yellowCards > 0) {
      final cardCenter = Offset(headCenter.dx + 0.16 * h, fy - 1.03 * h);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: cardCenter,
            width: 0.055 * h,
            height: 0.08 * h,
          ),
          Radius.circular(0.012 * h),
        ),
        Paint()..color = AppColors.gold,
      );
    }
    if (p.isGoalkeeper) {
      // Goalkeeper gloves marker.
      final glovePaint = Paint()..color = const Color(0xFFF2F2F2);
      canvas.drawCircle(leftHand, 0.04 * h, glovePaint);
      canvas.drawCircle(rightHand, 0.04 * h, glovePaint);
    }
    canvas.restore();
  }

  void _paintBall(Canvas canvas, CameraProjection proj, Pitch3DBall ball) {
    final ground = proj.project(Vec3(ball.x, ball.y, 0));
    if (ground == null) return;
    final shadowOpacity = (0.34 - ball.z * 0.045).clamp(0.10, 0.34).toDouble();
    final shadowRx =
        ballVisualRadius * ground.pixelsPerMeter * (1.0 + ball.z * 0.06);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(ground.x, ground.y),
        width: shadowRx * 2.0,
        height: shadowRx * 0.9,
      ),
      Paint()..color = Colors.black.withValues(alpha: shadowOpacity),
    );

    // Motion trail for fast passes and shots.
    if (ball.trail.length >= 2) {
      final trailPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      final path = Path();
      var started = false;
      for (final point in [...ball.trail, Vec3(ball.x, ball.y, ball.z)]) {
        final q = proj.project(point);
        if (q == null) continue;
        if (!started) {
          path.moveTo(q.x, q.y);
          started = true;
        } else {
          path.lineTo(q.x, q.y);
        }
      }
      if (started) canvas.drawPath(path, trailPaint);
    }

    final center = proj.project(Vec3(ball.x, ball.y, ball.z));
    if (center == null) return;
    final radius = (ballVisualRadius * center.pixelsPerMeter)
        .clamp(3.0, 10.0)
        .toDouble();
    canvas.drawCircle(
      Offset(center.x + 0.5, center.y + 0.8),
      radius,
      Paint()..color = Colors.black.withValues(alpha: 0.32),
    );
    canvas.drawCircle(
      Offset(center.x, center.y),
      radius,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(center.x - radius * 0.3, center.y - radius * 0.28),
      radius * 0.24,
      Paint()..color = const Color(0xFFB9C6BE).withValues(alpha: 0.75),
    );
    canvas.drawCircle(
      Offset(center.x + radius * 0.25, center.y + radius * 0.2),
      radius * 0.2,
      Paint()..color = const Color(0xFF2A332D).withValues(alpha: 0.75),
    );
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
    final path = Path();
    var started = false;
    for (var i = 0; i <= segments; i++) {
      final angle = from + (to - from) * i / segments;
      final q = proj.project(
        Vec3(
          centerX + math.cos(angle) * radius,
          centerY + math.sin(angle) * radius,
          0,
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
    if (started) canvas.drawPath(path, paint);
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
        oldDelegate.showZones != showZones ||
        oldDelegate.selectedId != selectedId ||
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
