import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

void main() {
  const launch = BallPhysicsState(
    x: 0,
    y: 0,
    z: 0.11,
    vx: 12,
    vy: 3,
    vz: 7,
    spin: 1.5,
  );

  test('trajectory solver is deterministic', () {
    final a = BallPhysicsSolver.simulate(launch, dt: 0.02, duration: 2.5);
    final b = BallPhysicsSolver.simulate(launch, dt: 0.02, duration: 2.5);
    expect(a.x, b.x);
    expect(a.y, b.y);
    expect(a.z, b.z);
    expect(a.vx, b.vx);
    expect(a.vy, b.vy);
    expect(a.vz, b.vz);
  });

  test('bounces and rolling friction dissipate energy', () {
    var state = launch;
    var maxZ = state.z;
    for (var i = 0; i < 300; i++) {
      state = BallPhysicsSolver.step(state, 0.02);
      if (state.z > maxZ) maxZ = state.z;
    }
    // Ball came down, bounced and slowed down noticeably.
    expect(maxZ, greaterThan(0.5));
    expect(state.speed, lessThan(launch.speed * 0.75));
    expect(state.z, greaterThanOrEqualTo(BallPhysicsSolver.ballRadius - 1e-6));
  });

  test('ball stays above the turf and eventually stops rolling', () {
    final state = BallPhysicsSolver.simulate(
      const BallPhysicsState(x: 50, y: 34, z: 0.11, vx: 6, vy: 0, vz: 0),
      dt: 0.05,
      duration: 30,
    );
    expect(state.vx.abs(), lessThan(0.2));
    expect(state.z, BallPhysicsSolver.ballRadius);
  });

  test('rolling ball visibly slows down on grass', () {
    const rolling = BallPhysicsState(
      x: 50,
      y: 34,
      z: 0.11,
      vx: 8,
      vy: 0,
      vz: 0,
    );
    final afterOneSecond = BallPhysicsSolver.simulate(
      rolling,
      dt: 0.02,
      duration: 1.0,
    );
    final afterTwoSeconds = BallPhysicsSolver.simulate(
      rolling,
      dt: 0.02,
      duration: 2.0,
    );
    expect(afterOneSecond.speed, lessThan(6.5));
    expect(afterTwoSeconds.speed, lessThan(4.2));
    expect(afterTwoSeconds.speed, lessThan(afterOneSecond.speed));
  });

  test('magnus curve is symmetric for mirrored initial states', () {
    const right = BallPhysicsState(
      x: 10,
      y: 20,
      z: 0.11,
      vx: 18,
      vy: 0,
      vz: 2,
      spin: 2.0,
    );
    const mirrored = BallPhysicsState(
      x: 95,
      y: 20,
      z: 0.11,
      vx: -18,
      vy: 0,
      vz: 2,
      spin: -2.0,
    );
    final a = BallPhysicsSolver.simulate(right, duration: 1.0);
    final b = BallPhysicsSolver.simulate(mirrored, duration: 1.0);
    expect(a.x - 10, closeTo(95 - b.x, 1e-9));
    expect(a.y - 20, closeTo(b.y - 20, 1e-9));
    expect(a.y, isNot(closeTo(20, 1e-3)));
    expect(a.z, closeTo(b.z, 1e-9));
  });

  test('woodwork rebound sends the ball back into play with less pace', () {
    const incoming = BallPhysicsState(
      x: 104.5,
      y: 34,
      z: 1.1,
      vx: 20,
      vy: 1,
      vz: 0.5,
    );
    final bounced = BallPhysicsSolver.bounceOffSurface(
      incoming,
      nx: -1,
      ny: 0,
    );
    expect(bounced.vx, lessThan(0));
    expect(bounced.vx.abs(), lessThan(incoming.vx.abs()));
    expect(bounced.speed, lessThan(incoming.speed));
  });

  test('flight height and vertical speed use a consistent parabola', () {
    expect(
      BallPhysicsSolver.heightAt(startZ: 0, endZ: 0, arc: 2, t: 0.5),
      closeTo(2.0, 1e-9),
    );
    expect(
      BallPhysicsSolver.heightAt(startZ: 0, endZ: 1, arc: 2, t: 1),
      closeTo(1.0, 1e-9),
    );
    final vz = BallPhysicsSolver.verticalSpeedAt(
      startZ: 0,
      endZ: 0,
      arc: 2,
      t: 0,
      duration: 1,
    );
    expect(vz, closeTo(8.0, 1e-9));
  });
}
