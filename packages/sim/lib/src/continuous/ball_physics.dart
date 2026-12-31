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
  static const double fixedStep = 1.0 / 120.0;

  static BallPhysicsState stepForStyle(
    BallPhysicsState s,
    double dt,
    BallKickStyle style, {
    bool bounceOnGround = true,
  }) {
    return step(
      s,
      dt,
      bounceOnGround: bounceOnGround,
      airDragScale: _airDragScale(style),
      rollingDecelerationScale: _rollingScale(style),
    );
  }

  static double _airDragScale(BallKickStyle style) => switch (style) {
    BallKickStyle.longDriven => 0.72,
    BallKickStyle.goalKickLong => 0.65,
    BallKickStyle.clear => 0.85,
    _ => 1.0,
  };

  static double _rollingScale(BallKickStyle style) => switch (style) {
    BallKickStyle.longDriven => 0.55,
    BallKickStyle.throughBall => 0.92,
    BallKickStyle.goalKickLong => 0.80,
    _ => 1.0,
  };

  static BallPhysicsState step(
    BallPhysicsState s,
    double dt, {
    bool bounceOnGround = true,
    double airDragScale = 1.0,
    double rollingDecelerationScale = 1.0,
  }) {
    if (dt <= 0) return s;
    final speed = s.speed;
    final onGround = bounceOnGround && s.z <= ballRadius + 0.005;
    // Quadratic air drag: a = -k * |v| * v.
    final drag = airDrag * airDragScale * speed;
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
        final next = math.max(
          0.0,
          hs - rollingDeceleration * rollingDecelerationScale * dt,
        );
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

  /// Solves a deterministic physical kick from [spec].
  ///
  /// The returned [BallKickResult.initial] is the launch state; stepping it
  /// with [stepForStyle] for [BallKickResult.duration] reproduces
  /// [BallKickResult.finalState]. No RNG is used.
  static BallKickResult solveKick(BallKickSpec spec) {
    final dx = spec.targetX - spec.startX;
    final dy = spec.targetY - spec.startY;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < 0.05) {
      final state = BallPhysicsState(
        x: spec.targetX,
        y: spec.targetY,
        z: spec.startZ,
        vx: 0,
        vy: 0,
        vz: 0,
        spin: spec.spin,
      );
      return BallKickResult(
        initial: state,
        finalState: state,
        duration: 0.05,
        apex: state.z,
      );
    }
    final ux = dx / dist;
    final uy = dy / dist;
    switch (spec.style) {
      case BallKickStyle.shortGround:
      case BallKickStyle.mediumGround:
      case BallKickStyle.longDriven:
      case BallKickStyle.throughBall:
        return _solveGround(spec, ux, uy, dist);
      case BallKickStyle.loftedCross:
        return _solveLofted(
          spec,
          ux,
          uy,
          dist,
          speedLow: 22.0,
          speedHigh: 27.0,
          speed: (22.0 + ((dist - 25.0) / 14.0).clamp(0.0, 1.0) * 5.0)
              .clamp(22.0, 27.0)
              .toDouble(),
          angleLow: 12.0,
          angleHigh: 34.0,
        );
      case BallKickStyle.goalKickLong:
        final direct = _solveLofted(
          spec,
          ux,
          uy,
          dist,
          speedLow: 27.0,
          speedHigh: 31.0,
          speed: (27.0 + ((dist - 35.0) / 30.0).clamp(0.0, 1.0) * 3.5)
              .clamp(27.0, 31.0)
              .toDouble(),
          angleLow: 34.0,
          angleHigh: 38.0,
        );
        final remainX = direct.finalState.x - spec.targetX;
        final remainY = direct.finalState.y - spec.targetY;
        if (remainX * remainX + remainY * remainY <= 0.75 * 0.75) {
          return direct;
        }
        return _solveLoftedToDistance(
          spec,
          ux,
          uy,
          dist,
          speedLow: 27.0,
          speedHigh: 31.0,
          angleDeg: 36.0,
          targetTime: (2.60 + ((dist - 45.0) / 20.0) * 0.85)
              .clamp(2.60, 3.55)
              .toDouble(),
        );
      case BallKickStyle.clear:
        return _solveLoftedToDistance(
          spec,
          ux,
          uy,
          dist,
          speedLow: 28.0,
          speedHigh: 31.0,
          angleDeg: 31.0,
          targetTime: (1.75 + ((dist - 30.0) / 20.0) * 0.55)
              .clamp(1.75, 2.30)
              .toDouble(),
        );
      case BallKickStyle.throwIn:
        return _solveLofted(
          spec,
          ux,
          uy,
          dist,
          speedLow: 9.0,
          speedHigh: 15.0,
          speed: (8.0 + dist * 0.47).clamp(9.0, 15.0).toDouble(),
          angleLow: 8.0,
          angleHigh: 25.0,
        );
      case BallKickStyle.shot:
        return _solveShot(spec, ux, uy, dist);
    }
  }

  static BallKickResult _solveGround(
    BallKickSpec spec,
    double ux,
    double uy,
    double dist,
  ) {
    final style = spec.style;
    final (vLow, vHigh, targetTime) = switch (style) {
      BallKickStyle.shortGround => (
        12.0,
        16.0,
        (0.74 + ((dist - 5.0) / 10.0).clamp(0.0, 1.0) * 0.22)
            .clamp(0.74, 0.96)
            .toDouble(),
      ),
      BallKickStyle.mediumGround => (
        18.0,
        24.0,
        (1.02 + ((dist - 15.0) / 15.0).clamp(0.0, 1.0) * 0.40)
            .clamp(1.02, 1.42)
            .toDouble(),
      ),
      BallKickStyle.longDriven => (
        30.0,
        34.0,
        (1.88 + ((dist - 50.0) / 15.0) * 0.58)
            .clamp(1.88, 2.48)
            .toDouble(),
      ),
      BallKickStyle.throughBall => (
        20.0,
        26.0,
        (0.82 + ((dist - 15.0) / 20.0).clamp(0.0, 1.0) * 0.72)
            .clamp(0.82, 1.54)
            .toDouble(),
      ),
      _ => (12.0, 16.0, 0.85),
    };
    BallKickResult build(double speed) {
      final factor = (0.94 + 0.12 * spec.skill).clamp(0.94, 1.06).toDouble();
      final launch = (speed * factor).clamp(vLow, vHigh).toDouble();
      final initial = BallPhysicsState(
        x: spec.startX,
        y: spec.startY,
        z: spec.startZ <= 0 ? ballRadius : spec.startZ,
        vx: ux * launch,
        vy: uy * launch,
        vz: 0.0,
        spin: spec.spin,
      );
      final sample = _simulateToDistance(
        initial: initial,
        style: style,
        targetDist: dist,
        maxTime: 7.0,
      );
      return BallKickResult(
        initial: initial,
        finalState: sample.state,
        duration: sample.time,
        apex: sample.apex,
      );
    }

    var lo = vLow;
    var hi = vHigh;
    for (var i = 0; i < 16; i++) {
      final mid = (lo + hi) / 2;
      final result = build(mid);
      if (result.duration > targetTime) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return build((lo + hi) / 2);
  }

  static BallKickResult _solveLofted(
    BallKickSpec spec,
    double ux,
    double uy,
    double dist, {
    required double speedLow,
    required double speedHigh,
    required double speed,
    required double angleLow,
    required double angleHigh,
  }) {
    final style = spec.style;
    final factor = (0.94 + 0.12 * spec.skill).clamp(0.94, 1.06).toDouble();
    final launchSpeed = (speed * factor).clamp(speedLow, speedHigh).toDouble();
    final targetZ = spec.targetZ <= ballRadius
        ? ballRadius
        : spec.targetZ;

    BallKickResult buildAtAngle(double angleDeg) {
      final a = angleDeg * math.pi / 180.0;
      final horizontal = launchSpeed * math.cos(a);
      final initial = BallPhysicsState(
        x: spec.startX,
        y: spec.startY,
        z: spec.startZ <= 0 ? ballRadius : spec.startZ,
        vx: ux * horizontal,
        vy: uy * horizontal,
        vz: launchSpeed * math.sin(a),
        spin: spec.spin,
      );
      final sample = _simulateToCrossHeight(
        initial: initial,
        style: style,
        targetZ: targetZ,
        maxTime: 6.0,
      );
      return BallKickResult(
        initial: initial,
        finalState: sample.state,
        duration: sample.time,
        apex: sample.apex,
      );
    }

    var lo = angleLow;
    var hi = angleHigh;
    final atHigh = buildAtAngle(hi);
    final highDx = atHigh.finalState.x - spec.startX;
    final highDy = atHigh.finalState.y - spec.startY;
    final highHoriz = highDx * ux + highDy * uy;
    if (highHoriz < dist) {
      // Even the highest legal arc cannot reach the target height at this
      // distance: use the highest arc and let the ball drop/roll naturally.
      return atHigh;
    }
    for (var i = 0; i < 18; i++) {
      final mid = (lo + hi) / 2;
      final result = buildAtAngle(mid);
      final hx = result.finalState.x - spec.startX;
      final hy = result.finalState.y - spec.startY;
      final horiz = hx * ux + hy * uy;
      if (horiz < dist) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return buildAtAngle((lo + hi) / 2);
  }

  static BallKickResult _solveLoftedToDistance(
    BallKickSpec spec,
    double ux,
    double uy,
    double dist, {
    required double speedLow,
    required double speedHigh,
    required double angleDeg,
    required double targetTime,
  }) {
    final style = spec.style;
    final factor = (0.94 + 0.12 * spec.skill).clamp(0.94, 1.06).toDouble();
    BallKickResult build(double speed) {
      final launch = (speed * factor).clamp(speedLow, speedHigh).toDouble();
      final a = angleDeg * math.pi / 180.0;
      final horizontal = launch * math.cos(a);
      final initial = BallPhysicsState(
        x: spec.startX,
        y: spec.startY,
        z: spec.startZ <= 0 ? ballRadius : spec.startZ,
        vx: ux * horizontal,
        vy: uy * horizontal,
        vz: launch * math.sin(a),
        spin: spec.spin,
      );
      final sample = _simulateToDistance(
        initial: initial,
        style: style,
        targetDist: dist,
        maxTime: 7.0,
      );
      return BallKickResult(
        initial: initial,
        finalState: sample.state,
        duration: sample.time,
        apex: sample.apex,
      );
    }

    var lo = speedLow;
    var hi = speedHigh;
    for (var i = 0; i < 16; i++) {
      final mid = (lo + hi) / 2;
      final result = build(mid);
      if (result.duration > targetTime) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return build((lo + hi) / 2);
  }

  static BallKickResult _solveShot(
    BallKickSpec spec,
    double ux,
    double uy,
    double dist,
  ) {
    final style = spec.style;
    final speed = (spec.speed ??
            (24.0 + dist * 0.25).clamp(24.0, 32.0).toDouble())
        .clamp(18.0, 36.0)
        .toDouble();
    final targetZ = spec.targetZ <= 0 ? 0.2 : spec.targetZ;
    BallKickResult buildAtAngle(double angleDeg) {
      final a = angleDeg * math.pi / 180.0;
      final horizontal = speed * math.cos(a);
      final initial = BallPhysicsState(
        x: spec.startX,
        y: spec.startY,
        z: spec.startZ <= 0 ? ballRadius : spec.startZ,
        vx: ux * horizontal,
        vy: uy * horizontal,
        vz: speed * math.sin(a),
        spin: spec.spin,
      );
      final sample = _simulateToDistance(
        initial: initial,
        style: style,
        targetDist: dist,
        maxTime: 4.0,
      );
      return BallKickResult(
        initial: initial,
        finalState: sample.state,
        duration: sample.time,
        apex: sample.apex,
      );
    }

    var lo = -4.0;
    var hi = 34.0;
    for (var i = 0; i < 18; i++) {
      final mid = (lo + hi) / 2;
      final result = buildAtAngle(mid);
      if (result.finalState.z < targetZ) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return buildAtAngle((lo + hi) / 2);
  }

  static double _horizontalFromStart(BallPhysicsState start, BallPhysicsState s) {
    final dx = s.x - start.x;
    final dy = s.y - start.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  static BallPhysicsState _lerpState(
    BallPhysicsState a,
    BallPhysicsState b,
    double t,
  ) {
    return BallPhysicsState(
      x: a.x + (b.x - a.x) * t,
      y: a.y + (b.y - a.y) * t,
      z: a.z + (b.z - a.z) * t,
      vx: a.vx + (b.vx - a.vx) * t,
      vy: a.vy + (b.vy - a.vy) * t,
      vz: a.vz + (b.vz - a.vz) * t,
      spin: a.spin + (b.spin - a.spin) * t,
    );
  }

  static _SimSample _simulateToDistance({
    required BallPhysicsState initial,
    required BallKickStyle style,
    required double targetDist,
    required double maxTime,
  }) {
    var state = initial;
    var t = 0.0;
    var apex = state.z;
    while (t < maxTime) {
      final next = stepForStyle(state, fixedStep, style);
      final nextT = t + fixedStep;
      if (next.z > apex) apex = next.z;
      final d0 = _horizontalFromStart(initial, state);
      final d1 = _horizontalFromStart(initial, next);
      if (d1 >= targetDist) {
        final f = (d1 - d0).abs() < 1e-9
            ? 1.0
            : ((targetDist - d0) / (d1 - d0)).clamp(0.0, 1.0);
        return _SimSample(
          state: _lerpState(state, next, f),
          time: t + fixedStep * f,
          apex: apex,
          reached: true,
        );
      }
      if (next.speed < stopSpeed && next.z <= ballRadius + 0.01) {
        return _SimSample(
          state: next,
          time: nextT,
          apex: apex,
          reached: false,
        );
      }
      state = next;
      t = nextT;
    }
    return _SimSample(state: state, time: t, apex: apex, reached: false);
  }

  static _SimSample _simulateToCrossHeight({
    required BallPhysicsState initial,
    required BallKickStyle style,
    required double targetZ,
    required double maxTime,
  }) {
    var state = initial;
    var t = 0.0;
    var apex = state.z;
    while (t < maxTime) {
      final next = stepForStyle(state, fixedStep, style);
      final nextT = t + fixedStep;
      if (next.z > apex) apex = next.z;
      if (state.z >= targetZ && next.z <= targetZ && next.vz <= 0) {
        final denom = state.z - next.z;
        final f = denom.abs() < 1e-9
            ? 1.0
            : ((state.z - targetZ) / denom).clamp(0.0, 1.0);
        return _SimSample(
          state: _lerpState(state, next, f),
          time: t + fixedStep * f,
          apex: apex,
          reached: true,
        );
      }
      // The arc never reaches targetZ (too flat/short): stop at the apex
      // instead of letting the ball roll for the whole maxTime and reporting
      // a wildly overshot landing point.
      if (state.z < targetZ &&
          next.z <= state.z &&
          next.vz <= 0 &&
          state.vz <= 0) {
        return _SimSample(
          state: state,
          time: t,
          apex: apex,
          reached: false,
        );
      }
      if (next.speed < stopSpeed && next.z <= ballRadius + 0.01) {
        return _SimSample(
          state: next,
          time: nextT,
          apex: apex,
          reached: false,
        );
      }
      state = next;
      t = nextT;
    }
    return _SimSample(state: state, time: t, apex: apex, reached: false);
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

/// Тип удара/передачи для физического решателя.
enum BallKickStyle {
  shortGround,
  mediumGround,
  longDriven,
  loftedCross,
  throughBall,
  goalKickLong,
  throwIn,
  clear,
  shot,
}

/// Параметры запуска мяча. [speed] используется только для удара (shot).
class BallKickSpec {
  const BallKickSpec({
    required this.style,
    required this.startX,
    required this.startY,
    required this.targetX,
    required this.targetY,
    this.startZ = 0.11,
    this.targetZ = 0.11,
    this.spin = 0.0,
    this.skill = 0.65,
    this.speed,
  });

  final BallKickStyle style;
  final double startX;
  final double startY;
  final double startZ;
  final double targetX;
  final double targetY;
  final double targetZ;
  final double spin;
  final double skill;
  final double? speed;
}

/// Результат решения физического удара.
class BallKickResult {
  const BallKickResult({
    required this.initial,
    required this.finalState,
    required this.duration,
    required this.apex,
  });

  final BallPhysicsState initial;
  final BallPhysicsState finalState;
  final double duration;
  final double apex;
}

class _SimSample {
  const _SimSample({
    required this.state,
    required this.time,
    required this.apex,
    required this.reached,
  });

  final BallPhysicsState state;
  final double time;
  final double apex;
  final bool reached;
}
