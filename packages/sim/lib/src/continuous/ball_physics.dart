import 'dart:math' as math;

/// Ball state for the fixed-step presentation physics solver.
///
/// The solver is pure and deterministic: it uses no RNG and never changes
/// simulation outcomes. The engine may feed it to derive plausible flight,
/// bounce and woodwork trajectories for the 3D renderer.
class BallPhysicsState {
  const BallPhysicsState({
    required this.x,
    required this.y,
    required this.z,
    required this.vx,
    required this.vy,
    required this.vz,
    this.spin = 0.0,
  });

  final double x;
  final double y;
  final double z;
  final double vx;
  final double vy;
  final double vz;

  /// Signed Magnus spin (rad/s, positive curves the ball to its left).
  final double spin;

  double get speed => math.sqrt(vx * vx + vy * vy + vz * vz);

  BallPhysicsState copyWith({
    double? x,
    double? y,
    double? z,
    double? vx,
    double? vy,
    double? vz,
    double? spin,
  }) {
    return BallPhysicsState(
      x: x ?? this.x,
      y: y ?? this.y,
      z: z ?? this.z,
      vx: vx ?? this.vx,
      vy: vy ?? this.vy,
      vz: vz ?? this.vz,
      spin: spin ?? this.spin,
    );
  }
}

/// Deterministic fixed-step football physics: gravity, air drag, Magnus
/// curve, ground bounce, rolling friction and goal-frame rebounds.
class BallPhysicsSolver {
  const BallPhysicsSolver._();

  static const double gravity = 9.81;
  static const double airDrag = 0.012;
  static const double magnus = 0.006;
  static const double ballRadius = 0.11;
  static const double groundRestitution = 0.56;
  static const double groundFriction = 0.72;
  // Grass drag is deliberately noticeable: a rolling ball should visibly slow
  // down within a couple of seconds instead of gliding at constant speed.
  static const double rollingDeceleration = 2.35;
  static const double woodworkRestitution = 0.72;
  static const double stopSpeed = 0.06;

  /// Advances one fixed step. With [bounceOnGround] the ball bounces and rolls
  /// on z = [ballRadius]; otherwise only air forces apply.
  static BallPhysicsState step(
    BallPhysicsState s,
    double dt, {
    bool bounceOnGround = true,
  }) {
    if (dt <= 0) return s;
    final speed = s.speed;
    final onGround = bounceOnGround && s.z <= ballRadius + 0.005;
    // Quadratic air drag: a = -k * |v| * v.
    final drag = airDrag * speed;
    var ax = -s.vx * drag;
    var ay = -s.vy * drag;
    var az = -s.vz * drag - gravity;
    // Magnus force perpendicular to horizontal velocity.
    if (s.spin != 0.0) {
      ax += -s.vy * s.spin * magnus;
      ay += s.vx * s.spin * magnus;
    }
    var vx = s.vx + ax * dt;
    var vy = s.vy + ay * dt;
    var vz = s.vz + az * dt;
    var x = s.x + vx * dt;
    var y = s.y + vy * dt;
    var z = s.z + vz * dt;
    if (!bounceOnGround || (onGround && vz <= 0)) {
      // Rolling friction on the turf.
      final hs = math.sqrt(vx * vx + vy * vy);
      if (hs > 0) {
        final next = math.max(0.0, hs - rollingDeceleration * dt);
        vx = vx / hs * next;
        vy = vy / hs * next;
      }
      if (z < ballRadius) z = ballRadius;
      if (vz < 0) vz = 0;
      if (math.sqrt(vx * vx + vy * vy) < stopSpeed) {
        vx = 0;
        vy = 0;
      }
    } else if (z <= ballRadius && vz < 0) {
      // Bounce: reverse and damp vertical speed, lose energy horizontally.
      z = ballRadius;
      vz = -vz * groundRestitution * groundFriction;
      vx *= groundFriction;
      vy *= groundFriction;
      if (vz.abs() < 0.25) {
        vz = 0;
        z = ballRadius;
      }
    }
    return BallPhysicsState(
      x: x,
      y: y,
      z: z,
      vx: vx,
      vy: vy,
      vz: vz,
      spin: s.spin,
    );
  }

  /// Simulates [duration] seconds and returns the final state.
  static BallPhysicsState simulate(
    BallPhysicsState initial, {
    double dt = 0.02,
    double duration = 2.0,
    bool bounceOnGround = true,
  }) {
    var state = initial;
    final steps = (duration / dt).floor();
    for (var i = 0; i < steps; i++) {
      state = step(state, dt, bounceOnGround: bounceOnGround);
    }
    return state;
  }

  /// Height of a flight at normalized time [t] (0..1) between [startZ] and
  /// [endZ] with a parabolic arc of [arc] metres.
  static double heightAt({
    required double startZ,
    required double endZ,
    required double arc,
    required double t,
  }) {
    final k = t.clamp(0.0, 1.0).toDouble();
    return startZ * (1.0 - k) + endZ * k + 4.0 * arc * k * (1.0 - k);
  }

  /// Vertical speed (m/s) of the same flight at normalized time [t].
  static double verticalSpeedAt({
    required double startZ,
    required double endZ,
    required double arc,
    required double t,
    required double duration,
  }) {
    if (duration <= 1e-6) return 0.0;
    final k = t.clamp(0.0, 1.0).toDouble();
    return ((endZ - startZ) + 4.0 * arc * (1.0 - 2.0 * k)) / duration;
  }

  /// Reflects velocity off a static surface with unit normal [nx], [ny], [nz]
  /// (only when the ball is moving into the surface). Used for posts and the
  /// crossbar: the ball loses energy and rebounds back into play.
  static BallPhysicsState bounceOffSurface(
    BallPhysicsState s, {
    required double nx,
    required double ny,
    double nz = 0.0,
    double restitution = woodworkRestitution,
  }) {
    final len = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (len <= 1e-9) return s;
    final ux = nx / len;
    final uy = ny / len;
    final uz = nz / len;
    final dot = s.vx * ux + s.vy * uy + s.vz * uz;
    if (dot >= 0) return s;
    final k = (1.0 + restitution) * dot;
    return BallPhysicsState(
      x: s.x,
      y: s.y,
      z: s.z,
      vx: (s.vx - k * ux) * groundFriction,
      vy: (s.vy - k * uy) * groundFriction,
      vz: (s.vz - k * uz) * groundFriction,
      spin: s.spin,
    );
  }
}
