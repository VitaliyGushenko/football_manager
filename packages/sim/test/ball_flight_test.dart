import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

void main() {
  BallKickResult solve(
    BallKickStyle style,
    double dist, {
    double targetZ = 0.11,
    double startZ = 0.11,
    double skill = 0.65,
  }) {
    return BallPhysicsSolver.solveKick(
      BallKickSpec(
        style: style,
        startX: 10,
        startY: 34,
        startZ: startZ,
        targetX: 10 + dist,
        targetY: 34,
        targetZ: targetZ,
        skill: skill,
      ),
    );
  }

  test('long driven pass speed and duration match the table', () {
    final fifty = solve(BallKickStyle.longDriven, 50);
    expect(fifty.initial.speed, greaterThanOrEqualTo(30.0));
    expect(fifty.initial.speed, lessThanOrEqualTo(34.0 + 1e-6));
    expect(fifty.duration, inInclusiveRange(1.9, 2.4));
    expect(50.0 / fifty.duration, greaterThanOrEqualTo(22.0));

    final sixtyFive = solve(BallKickStyle.longDriven, 65);
    expect(sixtyFive.initial.speed, greaterThanOrEqualTo(30.0));
    expect(sixtyFive.initial.speed, lessThanOrEqualTo(34.0 + 1e-6));
    expect(sixtyFive.duration, inInclusiveRange(2.5, 3.0));
    expect(sixtyFive.finalState.x, closeTo(75.0, 0.7));
  });

  test('lofted cross 34m duration and apex', () {
    final cross = solve(BallKickStyle.loftedCross, 34, targetZ: 1.95);
    expect(cross.initial.speed, inInclusiveRange(22.0, 27.0));
    expect(cross.duration, inInclusiveRange(1.4, 2.1));
    expect(cross.apex, inInclusiveRange(4.0, 7.0));
    expect(cross.finalState.z, closeTo(1.95, 0.2));
  });

  test('goal kick 65m duration and apex', () {
    final gk = solve(BallKickStyle.goalKickLong, 65, targetZ: 2.0);
    expect(gk.initial.speed, inInclusiveRange(27.0, 31.01));
    expect(gk.duration, inInclusiveRange(3.0, 3.8));
    expect(gk.apex, inInclusiveRange(10.0, 14.5));
    expect(gk.finalState.x, closeTo(75.0, 0.8));
  });

  test('short and medium ground passes have expected timings', () {
    final short = solve(BallKickStyle.shortGround, 10);
    expect(short.initial.speed, inInclusiveRange(12.0, 16.0));
    expect(short.duration, inInclusiveRange(0.7, 1.0));
    final medium = solve(BallKickStyle.mediumGround, 25);
    expect(medium.initial.speed, inInclusiveRange(18.0, 24.0));
    expect(medium.duration, inInclusiveRange(1.0, 1.5));
  });

  test('speed decays monotonically for a driven ground pass', () {
    final flight = solve(BallKickStyle.longDriven, 50);
    expect(flight.initial.speed, greaterThan(30.0));
    var state = flight.initial;
    var previous = state.speed;
    var steps = 0;
    while (steps < 200) {
      final next = BallPhysicsSolver.stepForStyle(
        state,
        BallPhysicsSolver.fixedStep,
        BallKickStyle.longDriven,
      );
      expect(next.speed, lessThanOrEqualTo(previous + 1e-6));
      previous = next.speed;
      state = next;
      steps++;
    }
    expect(state.speed, lessThan(flight.initial.speed * 0.75));
  });

  test('solver final state matches fixed-step integration', () {
    final flight = solve(BallKickStyle.loftedCross, 34, targetZ: 1.95);
    var state = flight.initial;
    final steps = (flight.duration / BallPhysicsSolver.fixedStep).round();
    for (var i = 0; i < steps; i++) {
      state = BallPhysicsSolver.stepForStyle(
        state,
        BallPhysicsSolver.fixedStep,
        BallKickStyle.loftedCross,
      );
    }
    expect(state.x, closeTo(flight.finalState.x, 0.25));
    expect(state.y, closeTo(flight.finalState.y, 0.25));
    expect(state.z, closeTo(flight.finalState.z, 0.25));
  });

  test('kick solver is deterministic and uses no RNG', () {
    final a = solve(BallKickStyle.longDriven, 55);
    final b = solve(BallKickStyle.longDriven, 55);
    expect(a.duration, b.duration);
    expect(a.initial.vx, b.initial.vx);
    expect(a.initial.vy, b.initial.vy);
    expect(a.initial.vz, b.initial.vz);
    expect(a.finalState.x, b.finalState.x);
    expect(a.finalState.z, b.finalState.z);
  });

  test('shot solver reaches requested height and speed range', () {
    final shot = BallPhysicsSolver.solveKick(
      const BallKickSpec(
        style: BallKickStyle.shot,
        startX: 84,
        startY: 34,
        targetX: 105,
        targetY: 34,
        targetZ: 1.1,
        speed: 28,
      ),
    );
    expect(shot.initial.speed, closeTo(28.0, 1e-6));
    expect(shot.duration, inInclusiveRange(0.4, 1.1));
    expect(shot.finalState.z, closeTo(1.1, 0.1));
  });
}
