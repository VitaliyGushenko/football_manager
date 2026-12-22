import 'dart:math' as math;

import 'math3d.dart';

/// User-selectable camera framing preference for the 3D match view.
enum Pitch3DCameraMode {
  /// Wide framing on big panels, zoomed follow camera on phone panels.
  auto,

  /// Always follow the ball with a zoomed camera.
  follow,

  /// Always show the full pitch (camera pans along x only).
  wide,

  /// Low camera behind the goal, looking down the pitch.
  behindGoal,

  /// High, near-vertical tactical 2.5D view.
  tactical,
}

/// Broadcast-style match camera: elevated telephoto view from the near
/// touchline that follows the ball.
///
/// Coordinates match the simulation engine: x in [0..105] (user attacks +x),
/// y in [0..68], z up. The camera sits on the negative-y side so +x is screen
/// right and the far touchline is at the top of the screen.
///
/// Two framings share one projection model:
/// - wide panels (>= [followMaxWidth]): full-pitch broadcast framing, camera
///   pans along x only (targetY fixed at the halfway line);
/// - phone-sized panels (<= [followMinWidth]): zoomed follow camera (players
///   are ~1.6x bigger) that tracks the ball in both x and y.
/// Between the thresholds the framing blends smoothly.
class Pitch3DCamera {
  const Pitch3DCamera({
    required this.targetX,
    this.targetY = halfwayY,
    this.distanceScale = 1.0,
    this.viewMode = Pitch3DCameraMode.auto,
    this.shakeX = 0.0,
    this.shakeY = 0.0,
  });

  static const double fieldLength = 105.0;
  static const double fieldWidth = 68.0;
  static const double halfwayY = 34.0;
  static const double targetHeight = 0.8;

  /// Camera offset relative to the look-at target (meters) at scale 1.0.
  static const double backOffset = -78.0;
  static const double upOffset = 45.0;
  static const double fovYDegrees = 44.0;

  /// Camera target x is clamped so the view never drifts too far off-pitch.
  static const double minTargetX = 8.0;
  static const double maxTargetX = 97.0;

  /// Adaptive framing thresholds (logical panel width).
  static const double followMinWidth = 430.0;
  static const double followMaxWidth = 720.0;
  static const double zoomMinScale = 0.62;

  /// Vertical follow limits for the zoomed camera (keeps camera outside the
  /// near touchline and the ball on screen).
  static const double minTargetY = 18.0;
  static const double maxTargetY = 48.0;
  static const double yLeadSeconds = 0.25;

  static const double followDamping = 4.2;
  static const double leadSeconds = 0.35;

  final double targetX;
  final double targetY;

  /// 1.0 = full-pitch wide framing; [zoomMinScale] = zoomed follow framing.
  final double distanceScale;

  /// Preset geometry (behind-goal / tactical alter the camera offset).
  final Pitch3DCameraMode viewMode;

  /// Screen-space shake offset in logical pixels (soft goal shake).
  final double shakeX;
  final double shakeY;

  factory Pitch3DCamera.forViewport({
    required double viewportWidth,
    required double viewportHeight,
    required double targetX,
    required double targetY,
    Pitch3DCameraMode mode = Pitch3DCameraMode.auto,
    double distanceScaleOverride = 0.0,
    double shakeX = 0.0,
    double shakeY = 0.0,
  }) {
    final baseScale = distanceScaleForWidth(viewportWidth, mode: mode);
    return Pitch3DCamera(
      targetX: targetX,
      targetY: targetY,
      distanceScale: distanceScaleOverride > 0
          ? distanceScaleOverride
          : baseScale,
      viewMode: mode,
      shakeX: shakeX,
      shakeY: shakeY,
    );
  }

  Vec3 get target => Vec3(targetX, targetY, targetHeight);

  Vec3 get position {
    switch (viewMode) {
      case Pitch3DCameraMode.behindGoal:
        return Vec3(-11.0, targetY, 4.4);
      case Pitch3DCameraMode.tactical:
        return Vec3(
          targetX,
          targetY + backOffset * 0.24 * distanceScale,
          targetHeight + 86.0 * distanceScale,
        );
      case Pitch3DCameraMode.auto:
      case Pitch3DCameraMode.follow:
      case Pitch3DCameraMode.wide:
        return Vec3(
          targetX,
          targetY + backOffset * distanceScale,
          targetHeight + upOffset * distanceScale,
        );
    }
  }

  CameraProjection projection(double viewportWidth, double viewportHeight) {
    return CameraProjection.lookAt(
      position: position,
      target: target,
      viewportWidth: viewportWidth,
      viewportHeight: viewportHeight,
      fovYDegrees: fovYDegrees,
    );
  }

  static double _widthT(double viewportWidth) =>
      ((viewportWidth - followMinWidth) / (followMaxWidth - followMinWidth))
          .clamp(0.0, 1.0)
          .toDouble();

  /// Camera distance scale for a panel of [viewportWidth] logical pixels.
  static double distanceScaleForWidth(
    double viewportWidth, {
    Pitch3DCameraMode mode = Pitch3DCameraMode.auto,
  }) {
    switch (mode) {
      case Pitch3DCameraMode.wide:
        return 1.0;
      case Pitch3DCameraMode.behindGoal:
        return 1.0;
      case Pitch3DCameraMode.tactical:
        return 0.92;
      case Pitch3DCameraMode.follow:
        return zoomMinScale;
      case Pitch3DCameraMode.auto:
        final t = _widthT(viewportWidth);
        return zoomMinScale + (1.0 - zoomMinScale) * t;
    }
  }

  /// How strongly the camera target follows the ball across the pitch (y).
  /// 0 = fixed halfway line (wide framing), 1 = follows the ball (zoom mode).
  static double followFactorForWidth(
    double viewportWidth, {
    Pitch3DCameraMode mode = Pitch3DCameraMode.auto,
  }) {
    switch (mode) {
      case Pitch3DCameraMode.wide:
        return 0.0;
      case Pitch3DCameraMode.behindGoal:
        return 1.0;
      case Pitch3DCameraMode.tactical:
        return 1.0;
      case Pitch3DCameraMode.follow:
        return 1.0;
      case Pitch3DCameraMode.auto:
        return 1.0 - _widthT(viewportWidth);
    }
  }

  /// Desired camera target for the current ball position/velocity along x.
  static double desiredTargetX({
    required double ballX,
    double ballVx = 0.0,
    double leadSeconds = Pitch3DCamera.leadSeconds,
  }) {
    final lead = ballVx.clamp(-25.0, 25.0) * leadSeconds;
    return (ballX + lead).clamp(minTargetX, maxTargetX).toDouble();
  }

  /// Desired camera target across the pitch (y) for the current viewport.
  static double desiredTargetY({
    required double viewportWidth,
    required double ballY,
    double ballVy = 0.0,
    Pitch3DCameraMode mode = Pitch3DCameraMode.auto,
  }) {
    final follow = followFactorForWidth(viewportWidth, mode: mode);
    if (follow <= 0.0001) return halfwayY;
    final lead = ballVy.clamp(-20.0, 20.0) * yLeadSeconds;
    final raw = halfwayY + ((ballY + lead) - halfwayY) * follow;
    return raw.clamp(minTargetY, maxTargetY).toDouble();
  }

  /// Frame-rate independent exponential smoothing of a camera target.
  static double smoothTarget(double current, double desired, double dt) {
    if (dt <= 0) return current;
    final clampedDt = dt.clamp(0.0, 0.1);
    final alpha = 1.0 - math.exp(-followDamping * clampedDt);
    return current + (desired - current) * alpha;
  }

  /// Backwards-compatible alias for x-axis smoothing.
  static double smoothTargetX(double current, double desired, double dt) =>
      smoothTarget(current, desired, dt);
}
