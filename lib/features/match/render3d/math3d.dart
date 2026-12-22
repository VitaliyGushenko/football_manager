import 'dart:math' as math;

/// Minimal 3D vector for the match renderer (no external dependencies).
class Vec3 {
  const Vec3(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;

  Vec3 operator +(Vec3 other) => Vec3(x + other.x, y + other.y, z + other.z);
  Vec3 operator -(Vec3 other) => Vec3(x - other.x, y - other.y, z - other.z);
  Vec3 operator *(double k) => Vec3(x * k, y * k, z * k);

  double dot(Vec3 other) => x * other.x + y * other.y + z * other.z;

  Vec3 cross(Vec3 other) => Vec3(
    y * other.z - z * other.y,
    z * other.x - x * other.z,
    x * other.y - y * other.x,
  );

  double get length => math.sqrt(x * x + y * y + z * z);

  Vec3 normalized() {
    final len = length;
    if (len < 1e-9) return const Vec3(0, 0, 0);
    return Vec3(x / len, y / len, z / len);
  }
}

/// Projected screen-space point with depth and perspective scale.
class ProjectedPoint {
  const ProjectedPoint({
    required this.x,
    required this.y,
    required this.depth,
    required this.pixelsPerMeter,
  });

  /// Screen coordinates in logical pixels.
  final double x;
  final double y;

  /// Distance along the camera forward axis, meters.
  final double depth;

  /// Screen pixels per world meter at this depth.
  final double pixelsPerMeter;
}

/// Perspective camera built from position/target (look-at) + vertical FOV.
class CameraProjection {
  CameraProjection._({
    required this.position,
    required this.right,
    required this.up,
    required this.forward,
    required this.centerX,
    required this.centerY,
    required this.focalPixels,
    required this.near,
  });

  factory CameraProjection.lookAt({
    required Vec3 position,
    required Vec3 target,
    required double viewportWidth,
    required double viewportHeight,
    required double fovYDegrees,
    Vec3 worldUp = const Vec3(0, 0, 1),
    double near = 0.1,
  }) {
    final forward = (target - position).normalized();
    var right = forward.cross(worldUp).normalized();
    if (right.length < 1e-6) right = const Vec3(1, 0, 0);
    final up = right.cross(forward).normalized();
    final halfFovRad = (fovYDegrees * math.pi / 180.0) / 2.0;
    final focal = (viewportHeight / 2.0) / math.tan(halfFovRad);
    return CameraProjection._(
      position: position,
      right: right,
      up: up,
      forward: forward,
      centerX: viewportWidth / 2.0,
      centerY: viewportHeight / 2.0,
      focalPixels: focal,
      near: near,
    );
  }

  final Vec3 position;
  final Vec3 right;
  final Vec3 up;
  final Vec3 forward;
  final double centerX;
  final double centerY;
  final double focalPixels;
  final double near;

  double depthOf(Vec3 world) => (world - position).dot(forward);

  /// Returns null when the point is behind the camera (or too close).
  ProjectedPoint? project(Vec3 world) {
    final delta = world - position;
    final depth = delta.dot(forward);
    if (depth <= near) return null;
    final scale = focalPixels / depth;
    return ProjectedPoint(
      x: centerX + delta.dot(right) * scale,
      y: centerY - delta.dot(up) * scale,
      depth: depth,
      pixelsPerMeter: scale,
    );
  }
}
