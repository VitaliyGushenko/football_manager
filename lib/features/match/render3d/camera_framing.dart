import 'dart:math' as math;
import 'dart:ui' show Rect, Size;

import 'match_camera.dart';
import 'math3d.dart';

/// Immutable input for one camera framing step.
class CameraFramingInput {
  const CameraFramingInput({
    required this.viewport,
    required this.safeRect,
    required this.ball,
    required this.ballVelocity,
    required this.baseScale,
    required this.currentMultiplier,
    this.focusFeet,
    this.focusHead,
    this.focusVelocity = const Vec3(0, 0, 0),
    this.mode = Pitch3DCameraMode.auto,
    this.followFactor = 1.0,
    this.allowZoomIn = true,
    this.reduceMotion = false,
    this.userZoom = 1.0,
    this.setPieceActive = false,
    this.penaltyActive = false,
    this.dangerous = false,
    this.longFlight = false,
    this.dt = 1.0 / 60.0,
    this.snapCenter = false,
  });

  final Size viewport;
  final Rect safeRect;
  final Vec3 ball;
  final Vec3 ballVelocity;
  final Vec3? focusFeet;
  final Vec3? focusHead;
  final Vec3 focusVelocity;
  final Pitch3DCameraMode mode;
  final double followFactor;
  final double baseScale;
  final double currentMultiplier;
  final bool allowZoomIn;
  final bool reduceMotion;
  final double userZoom;
  final bool setPieceActive;
  final bool penaltyActive;
  final bool dangerous;
  final bool longFlight;
  final double dt;
  final bool snapCenter;
}

/// Result of [CameraFramingSolver.step].
class CameraFramingResult {
  const CameraFramingResult({
    required this.targetX,
    required this.targetY,
    required this.multiplier,
    required this.zoomInHold,
    required this.fitMultiplier,
  });

  final double targetX;
  final double targetY;
  final double multiplier;
  final double zoomInHold;
  final double fitMultiplier;
}

/// Stateful smoothing state kept by the view across frames.
class CameraFramingState {
  const CameraFramingState({
    this.targetX = 52.5,
    this.targetY = 34.0,
    this.multiplier = 1.0,
    this.zoomInHold = 0.0,
  });

  final double targetX;
  final double targetY;
  final double multiplier;
  final double zoomInHold;

  CameraFramingState copyWith({
    double? targetX,
    double? targetY,
    double? multiplier,
    double? zoomInHold,
  }) {
    return CameraFramingState(
      targetX: targetX ?? this.targetX,
      targetY: targetY ?? this.targetY,
      multiplier: multiplier ?? this.multiplier,
      zoomInHold: zoomInHold ?? this.zoomInHold,
    );
  }
}

/// Pure visibility director for the broadcast/follow camera.
///
/// Guarantees the controlled player and the ball stay inside the safe screen
/// rect by zooming out first, then shifting the target; cosmetic zoom-in is
/// limited to ~12% and protected by hysteresis, manual zoom and reduceMotion.
class CameraFramingSolver {
  const CameraFramingSolver._();

  static const double zoomInMultiplier = 0.88;
  static const double zoomInHoldSeconds = 0.35;
  static const double maxMultiplierStepPer60fps = 0.029;
  static const double minDynamicScale = 0.50;
  static const double maxDynamicScale = 1.0;

  static Rect safeRectFor(Size viewport, {required bool manualControls}) {
    final w = viewport.width;
    final h = viewport.height;
    return Rect.fromLTRB(
      w * 0.10,
      h * 0.16,
      w * 0.90,
      h * (manualControls ? 0.76 : 0.88),
    );
  }

  static CameraFramingResult step(
    CameraFramingInput input,
    CameraFramingState state,
  ) {
    final dt = input.dt.clamp(0.0, 0.1).toDouble();
    if (input.viewport.isEmpty) {
      return CameraFramingResult(
        targetX: state.targetX,
        targetY: state.targetY,
        multiplier: state.multiplier,
        zoomInHold: state.zoomInHold,
        fitMultiplier: state.multiplier,
      );
    }
    if (input.mode == Pitch3DCameraMode.wide) {
      final wideX = Pitch3DCamera.desiredTargetX(
        ballX: input.ball.x,
        ballVx: input.ballVelocity.x,
        leadSeconds: 0.15,
      );
      return CameraFramingResult(
        targetX: wideX,
        targetY: Pitch3DCamera.halfwayY,
        multiplier: 1.0,
        zoomInHold: 0.0,
        fitMultiplier: 1.0,
      );
    }
    if (input.mode == Pitch3DCameraMode.behindGoal ||
        input.mode == Pitch3DCameraMode.tactical) {
      // Cinematic modes keep their dedicated camera; only keep the existing
      // target/state without dynamic fit.
      return CameraFramingResult(
        targetX: state.targetX,
        targetY: state.targetY,
        multiplier: state.multiplier,
        zoomInHold: 0.0,
        fitMultiplier: state.multiplier,
      );
    }

    final hasFocus = input.focusFeet != null || input.focusHead != null;
    final focusFeet = input.focusFeet ?? input.focusHead;
    final focusHead = input.focusHead ?? input.focusFeet;
    final points = <Vec3>[];
    final ball = input.ball;
    final ballLead = Vec3(
      (ball.x + input.ballVelocity.x * 0.25).clamp(0.0, 105.0).toDouble(),
      (ball.y + input.ballVelocity.y * 0.25).clamp(0.0, 68.0).toDouble(),
      ball.z,
    );
    points.add(ball);
    points.add(ballLead);
    if (hasFocus && focusFeet != null && focusHead != null) {
      final focusLeadX =
          (focusFeet.x + input.focusVelocity.x * 0.25).clamp(0.0, 105.0);
      final focusLeadY =
          (focusFeet.y + input.focusVelocity.y * 0.25).clamp(0.0, 68.0);
      points.add(focusFeet);
      points.add(focusHead);
      points.add(Vec3(focusLeadX, focusLeadY, 0.0));
      points.add(Vec3(focusLeadX, focusLeadY, focusHead.z));
    }

    // Target center.
    double desiredX;
    double desiredY;
    final mode = input.mode;
    if (!hasFocus || focusFeet == null || focusHead == null) {
      final follow = mode == Pitch3DCameraMode.wide
          ? 0.0
          : input.followFactor;
      desiredX = Pitch3DCamera.desiredTargetX(
        ballX: ball.x,
        ballVx: input.ballVelocity.x,
        leadSeconds: 0.35,
      );
      final rawY = 34.0 + (ball.y - 34.0) * follow;
      desiredY = rawY.clamp(14.0, 54.0).toDouble();
    } else {
      var minX = points.first.x;
      var maxX = points.first.x;
      var minY = points.first.y;
      var maxY = points.first.y;
      for (final p in points) {
        if (p.x < minX) minX = p.x;
        if (p.x > maxX) maxX = p.x;
        if (p.y < minY) minY = p.y;
        if (p.y > maxY) maxY = p.y;
      }
      final boxX = (minX + maxX) / 2;
      final boxY = (minY + maxY) / 2;
      desiredX = boxX.clamp(8.0, 97.0).toDouble();
      final follow = input.followFactor.clamp(0.0, 1.0).toDouble();
      desiredY = (34.0 + (boxY - 34.0) * follow).clamp(14.0, 54.0).toDouble();
    }

    double targetX;
    double targetY;
    if (input.snapCenter) {
      targetX = desiredX;
      targetY = desiredY;
    } else {
      targetX = Pitch3DCamera.smoothTargetFast(
        state.targetX,
        desiredX,
        dt,
      );
      targetY = Pitch3DCamera.smoothTargetFast(
        state.targetY,
        desiredY,
        dt,
        baseDamping: input.reduceMotion ? 3.0 : 4.2,
      );
    }

    final baseScale = input.baseScale.clamp(minDynamicScale, maxDynamicScale)
        .toDouble();
    final maxMult = math.max(1.0, maxDynamicScale / baseScale);
    var fitMult = 1.0;
    var over = 0.0;
    ProjectedBounds? bounds;
    for (var i = 0; i < 4; i++) {
      final scale = (baseScale * fitMult).clamp(
        minDynamicScale,
        maxDynamicScale,
      );
      final camera = Pitch3DCamera.forViewport(
        viewportWidth: input.viewport.width,
        viewportHeight: input.viewport.height,
        targetX: targetX,
        targetY: targetY,
        mode: mode,
        distanceScaleOverride: scale.toDouble(),
      );
      final proj = camera.projection(
        input.viewport.width,
        input.viewport.height,
      );
      bounds = _projectBounds(points, proj);
      over = _overflow(bounds, input.safeRect);
      if (over <= 0.0001) break;
      if (fitMult >= maxMult) break;
      fitMult = math.min(
        maxMult,
        fitMult * (1.0 + over * 1.5),
      );
    }
    // Ensure exact fit at the chosen multiplier even after the loop cap.
    if (bounds == null) {
      final scale = (baseScale * fitMult).clamp(
        minDynamicScale,
        maxDynamicScale,
      );
      final camera = Pitch3DCamera.forViewport(
        viewportWidth: input.viewport.width,
        viewportHeight: input.viewport.height,
        targetX: targetX,
        targetY: targetY,
        mode: mode,
        distanceScaleOverride: scale.toDouble(),
      );
      bounds = _projectBounds(
        points,
        camera.projection(input.viewport.width, input.viewport.height),
      );
      over = _overflow(bounds, input.safeRect);
    }

    // If the player and ball are too far apart to fit even at the widest
    // dynamic scale, prioritise keeping the controlled player on screen.
    if (over > 0.0001 && hasFocus && focusFeet != null && focusHead != null) {
      final focusLeadX =
          (focusFeet.x + input.focusVelocity.x * 0.25).clamp(0.0, 105.0);
      final focusLeadY =
          (focusFeet.y + input.focusVelocity.y * 0.25).clamp(0.0, 68.0);
      final focusCx = ((focusFeet.x + focusLeadX) / 2).clamp(8.0, 97.0);
      final focusCy =
          (34.0 +
                  ((((focusFeet.y + focusLeadY) / 2) - 34.0) *
                      input.followFactor.clamp(0.0, 1.0)))
              .clamp(14.0, 54.0)
              .toDouble();
      // When both cannot fit at the widest allowed frame, lock the camera
      // target to the controlled player: visibility beats bbox centering.
      targetX = focusCx;
      targetY = focusCy;
      for (var i = 0; i < 3; i++) {
        final scale = (baseScale * fitMult).clamp(
          minDynamicScale,
          maxDynamicScale,
        );
        final camera = Pitch3DCamera.forViewport(
          viewportWidth: input.viewport.width,
          viewportHeight: input.viewport.height,
          targetX: targetX,
          targetY: targetY,
          mode: mode,
          distanceScaleOverride: scale.toDouble(),
        );
        bounds = _projectBounds(
          points,
          camera.projection(input.viewport.width, input.viewport.height),
        );
        over = _overflow(bounds, input.safeRect);
        if (over <= 0.0001 || fitMult >= maxMult) break;
        fitMult = math.min(maxMult, fitMult * (1.0 + over * 1.5));
      }
    }
    if (fitMult <= 1.0001) fitMult = 1.0;
    final safe = input.safeRect;
    final centralRect = Rect.fromCenter(
      center: safe.center,
      width: safe.width * 0.65,
      height: safe.height * 0.65,
    );
    final focusBallDistance = focusFeet == null
        ? double.infinity
        : math.sqrt(
                math.pow(focusFeet.x - ball.x, 2) +
                    math.pow(focusFeet.y - ball.y, 2),
              )
              .toDouble();
    final insideCentral = bounds != null &&
        bounds.minX >= centralRect.left &&
        bounds.maxX <= centralRect.right &&
        bounds.minY >= centralRect.top &&
        bounds.maxY <= centralRect.bottom;
    final canZoomIn =
        hasFocus &&
        input.allowZoomIn &&
        !input.reduceMotion &&
        input.userZoom <= 1.05 &&
        !input.setPieceActive &&
        !input.penaltyActive &&
        !input.dangerous &&
        !input.longFlight &&
        fitMult <= 1.0001 &&
        over <= 0.0001 &&
        insideCentral &&
        focusBallDistance <= 12.0;
    final zoomHold = canZoomIn
        ? state.zoomInHold + dt
        : 0.0;
    var desiredMult = fitMult;
    if (canZoomIn && zoomHold >= zoomInHoldSeconds) {
      desiredMult = math.min(fitMult, zoomInMultiplier);
      // Dead zone: do not chase tiny cosmetic changes.
      if ((state.multiplier - desiredMult).abs() < 0.035) {
        desiredMult = state.multiplier;
      }
    }
    final current = input.currentMultiplier;
    double nextMult;
    if ((desiredMult - current).abs() < 1e-6 || dt <= 0) {
      nextMult = desiredMult;
    } else if (desiredMult > current) {
      final rate = input.reduceMotion ? 1.25 : 4.5;
      final alpha = 1.0 - math.exp(-rate * dt);
      nextMult = current + (desiredMult - current) * alpha;
    } else {
      final rate = input.reduceMotion ? 1.25 : 1.0;
      final alpha = 1.0 - math.exp(-rate * dt);
      nextMult = current + (desiredMult - current) * alpha;
    }
    final stepCap = maxMultiplierStepPer60fps *
        (dt * 60.0).clamp(0.5, 2.0).toDouble();
    final clampedDelta = (nextMult - current).clamp(-stepCap, stepCap);
    nextMult = (current + clampedDelta).clamp(
      math.min(zoomInMultiplier, maxMult),
      maxMult,
    );
    return CameraFramingResult(
      targetX: targetX,
      targetY: targetY,
      multiplier: nextMult,
      zoomInHold: zoomHold,
      fitMultiplier: fitMult,
    );
  }

  static ProjectedBounds _projectBounds(
    List<Vec3> points,
    CameraProjection proj,
  ) {
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    var offscreen = false;
    for (final p in points) {
      final q = proj.project(p);
      if (q == null) {
        offscreen = true;
        continue;
      }
      if (q.x < minX) minX = q.x;
      if (q.x > maxX) maxX = q.x;
      if (q.y < minY) minY = q.y;
      if (q.y > maxY) maxY = q.y;
    }
    if (offscreen || !minX.isFinite) {
      return const ProjectedBounds(
        minX: -1e9,
        minY: -1e9,
        maxX: 1e9,
        maxY: 1e9,
        offscreen: true,
      );
    }
    return ProjectedBounds(
      minX: minX,
      minY: minY,
      maxX: maxX,
      maxY: maxY,
    );
  }

  static double _overflow(ProjectedBounds bounds, Rect safe) {
    if (bounds.offscreen) return 1.0;
    final left = (safe.left - bounds.minX) / safe.width;
    final right = (bounds.maxX - safe.right) / safe.width;
    final top = (safe.top - bounds.minY) / safe.height;
    final bottom = (bounds.maxY - safe.bottom) / safe.height;
    return math.max(0.0, math.max(math.max(left, right), math.max(top, bottom)));
  }
}

class ProjectedBounds {
  const ProjectedBounds({
    required this.minX,
    required this.minY,
    required this.maxX,
    required this.maxY,
    this.offscreen = false,
  });

  final double minX;
  final double minY;
  final double maxX;
  final double maxY;
  final bool offscreen;
}
