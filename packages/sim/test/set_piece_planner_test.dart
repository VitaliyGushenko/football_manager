import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

SetPiecePlayer _p(
  String id,
  String slot,
  int slotIndex,
  double x,
  double y, {
  double heading = 0.6,
  double strength = 0.6,
  double offBall = 0.6,
  double finishing = 0.6,
  double longShots = 0.6,
  double passing = 0.65,
}) {
  return SetPiecePlayer(
    id: id,
    slot: slot,
    slotIndex: slotIndex,
    x: x,
    y: y,
    attributes: {
      'heading': heading,
      'strength': strength,
      'offTheBall': offBall,
      'finishing': finishing,
      'longShots': longShots,
      'composure': 0.65,
      'passing': passing,
      'vision': 0.65,
      'tackling': 0.65,
      'positioning': 0.65,
      'anticipation': 0.65,
      'pace': 0.65,
      'agility': 0.65,
      'dribbling': 0.65,
      'technique': 0.65,
      'balance': 0.65,
      'stamina': 0.65,
    },
  );
}

SetPieceTeam _team({
  required String id,
  required bool attacksRight,
  int pressing = 1,
  String gkDistribution = 'normal',
}) {
  final sign = attacksRight ? 1.0 : -1.0;
  final baseX = attacksRight ? 0.0 : 105.0;
  final players = <SetPiecePlayer>[
    _p('$id:gk', 'GK', 0, baseX + sign * 5, 34),
    _p('$id:lb', 'LB', 1, baseX + sign * 22, 10, heading: 0.45, offBall: 0.5),
    _p('$id:cb1', 'CB', 2, baseX + sign * 18, 26, heading: 0.86, strength: 0.84),
    _p('$id:cb2', 'CB', 3, baseX + sign * 18, 42, heading: 0.82, strength: 0.80),
    _p('$id:rb', 'RB', 4, baseX + sign * 22, 58, heading: 0.45, offBall: 0.5),
    _p('$id:dm', 'DM', 5, baseX + sign * 36, 34, heading: 0.62, passing: 0.72),
    _p('$id:cm', 'CM', 6, baseX + sign * 46, 24, heading: 0.58, offBall: 0.7),
    _p('$id:am', 'AM', 7, baseX + sign * 60, 34, heading: 0.68, offBall: 0.82),
    _p('$id:lw', 'LW', 8, baseX + sign * 66, 12, heading: 0.55, offBall: 0.82),
    _p('$id:st', 'ST', 9, baseX + sign * 76, 34, heading: 0.84, strength: 0.78, offBall: 0.86),
    _p('$id:rw', 'RW', 10, baseX + sign * 66, 56, heading: 0.55, offBall: 0.82),
  ];
  final formation = <String, PitchPoint>{
    for (final p in players)
      p.id: PitchPoint(p.x, p.y),
  };
  return SetPieceTeam(
    id: id,
    attacksRight: attacksRight,
    pressing: pressing,
    gkDistribution: gkDistribution,
    players: players,
    formationTargets: formation,
  );
}

double _ownX(SetPieceTeam t, double x) => t.attacksRight ? x : 105 - x;
double _ownY(SetPieceTeam t, double y) => t.attacksRight ? y : 68 - y;
double _dist(double ax, double ay, double bx, double by) {
  final dx = ax - bx;
  final dy = ay - by;
  return math.sqrt(dx * dx + dy * dy);
}

void main() {
  final team = _team(id: 'home', attacksRight: true);
  final opp = _team(id: 'away', attacksRight: false);

  SetPiecePlayer player(SetPieceTeam t, String id) =>
      t.players.firstWhere((p) => p.id == id);

  test('corner cross target inside box and 5 attackers attack the box', () {
    var crossCount = 0;
    for (var seed = 0; seed < 500; seed++) {
      final taker = player(team, 'home:lw');
      final plan = SetPiecePlanner.planCorner(
        team: team,
        opp: opp,
        takerId: taker.id,
        spotX: 103.6,
        spotY: 1.6,
        seed: seed,
        simTime: seed * 0.37,
      );
      final receiver = player(team, plan.receiverId!);
      expect(receiver.id, isNot(taker.id));
      expect(receiver.slot, isNot('GK'));
      final boxes = plan.targets.values
          .where((t) => const {
            'nearPost',
            'penaltySpot',
            'farPost',
            'keeperBlock',
          }.contains(t.role))
          .toList();
      expect(boxes, hasLength(4));
      for (final b in boxes) {
        expect(b.ownX, greaterThanOrEqualTo(88.5));
        expect((b.ownY - 34.0).abs(), lessThanOrEqualTo(20.2));
      }
      if (plan.mode == SetPieceMode.cornerCross) {
        crossCount++;
        final tx = plan.targetX!;
        final ty = plan.targetY!;
        final ownTX = _ownX(team, tx);
        final ownTY = _ownY(team, ty);
        expect(ownTX, greaterThanOrEqualTo(88.5));
        expect((ownTY - 34.0).abs(), lessThanOrEqualTo(20.2));
      }
    }
    expect(crossCount, greaterThan(300));
  });

  test('corner short receiver meets near flag inside 8m', () {
    var shortCount = 0;
    for (var seed = 0; seed < 500; seed++) {
      final taker = player(team, 'home:lw');
      final plan = SetPiecePlanner.planCorner(
        team: team,
        opp: opp,
        takerId: taker.id,
        spotX: 103.6,
        spotY: 1.6,
        seed: seed,
        simTime: seed * 0.37,
      );
      if (plan.mode != SetPieceMode.cornerShort) continue;
      shortCount++;
      expect(plan.shortReceiverId, isNotNull);
      expect(plan.receiverId, plan.shortReceiverId);
      final target = plan.runTargets[plan.shortReceiverId!]!;
      final dFlag = _dist(target.x, target.y, 103.6, 1.6);
      expect(dFlag, lessThanOrEqualTo(8.0));
      final passDist = _dist(103.6, 1.6, target.x, target.y);
      expect(passDist, inInclusiveRange(6.0, 14.0));
      final start = plan.targets[plan.shortReceiverId!]!;
      final startDist = _dist(start.x, start.y, 103.6, 1.6);
      expect(startDist, inInclusiveRange(5.0, 12.0));
    }
    expect(shortCount, greaterThan(50));
  });

  test('far free kick has only forward targets and no goalkeeper', () {
    for (var seed = 0; seed < 500; seed++) {
      final plan = SetPiecePlanner.planFreeKick(
        team: team,
        opp: opp,
        takerId: 'home:cm',
        spotX: 40.0,
        spotY: 34.0,
        seed: seed,
        simTime: seed * 0.41,
      );
      expect(plan.mode, anyOf(SetPieceMode.freeKickForward, SetPieceMode.freeKickCarry));
      if (plan.mode == SetPieceMode.freeKickCarry) continue;
      final receiver = player(team, plan.receiverId!);
      expect(receiver.slot, isNot('GK'));
      final target = plan.targets[receiver.id]!;
      expect(target.ownX - 40.0, greaterThanOrEqualTo(3.0 - 1e-9));
      for (final role in const ['nearSupport', 'wideOption', 'forwardOption']) {
        final t = plan.targets.values.where((t) => t.role == role);
        for (final target in t) {
          expect(target.ownX - 40.0, greaterThanOrEqualTo(3.0 - 1e-9));
        }
      }
    }
  });

  test('near free kick wall is 9.15m and box roles exist', () {
    var sawShotOrCross = 0;
    for (var seed = 0; seed < 500; seed++) {
      final plan = SetPiecePlanner.planFreeKick(
        team: team,
        opp: opp,
        takerId: 'home:am',
        spotX: 80.0,
        spotY: 34.0,
        seed: seed,
        simTime: seed * 0.43,
      );
      if (plan.mode != SetPieceMode.freeKickShot &&
          plan.mode != SetPieceMode.freeKickCross) {
        continue;
      }
      sawShotOrCross++;
      expect(plan.wallIds, isNotEmpty);
      expect(plan.wallIds.length, inInclusiveRange(2, 5));
      for (final id in plan.wallIds) {
        final wall = opp.players.firstWhere((p) => p.id == id);
        expect(wall.slot, isNot('GK'));
        final target = plan.targets[id]!;
        expect(_dist(target.x, target.y, 80.0, 34.0), closeTo(9.15, 0.05));
      }
      if (plan.mode == SetPieceMode.freeKickCross) {
        final inBox = plan.targets.values.where((t) {
          return _ownX(team, t.x) >= 88.5 &&
              (_ownY(team, t.y) - 34.0).abs() <= 20.2;
        }).length;
        expect(inBox, greaterThanOrEqualTo(4));
      }
    }
    expect(sawShotOrCross, greaterThan(100));
  });

  test('deterministic plan for same seed and inputs', () {
    SetPiecePlan build() => SetPiecePlanner.planCorner(
      team: team,
      opp: opp,
      takerId: 'home:rw',
      spotX: 103.6,
      spotY: 66.4,
      seed: 42,
      simTime: 12.34,
    );
    final a = build();
    final b = build();
    expect(a.mode, b.mode);
    expect(a.receiverId, b.receiverId);
    expect(a.targetX, b.targetX);
    expect(a.targetY, b.targetY);
    expect(a.wallIds, b.wallIds);
    expect(a.targets.length, b.targets.length);
    for (final entry in a.targets.entries) {
      expect(entry.value.x, b.targets[entry.key]!.x);
      expect(entry.value.y, b.targets[entry.key]!.y);
      expect(entry.value.role, b.targets[entry.key]!.role);
    }
  });

  test('throw-in picks an open forward option inside 20m', () {
    for (var seed = 0; seed < 100; seed++) {
      final plan = SetPiecePlanner.planThrowIn(
        team: team,
        opp: opp,
        takerId: 'home:lb',
        spotX: 60.0,
        spotY: 2.4,
        seed: seed,
        simTime: seed * 0.29,
      );
      expect(plan.targets, hasLength(22));
      expect(plan.receiverId, isNotNull);
      final receiver = player(team, plan.receiverId!);
      expect(receiver.id, isNot('home:lb'));
      expect(receiver.slot, isNot('GK'));
      final d = _dist(60.0, 2.4, plan.targetX!, plan.targetY!);
      expect(d, lessThanOrEqualTo(20.5));
      final progress = _ownX(team, plan.targetX!) - _ownX(team, 60.0);
      expect(progress, greaterThanOrEqualTo(0.0));
    }
  });

  test('goal kick modes follow pressing and instruction', () {
    final lowPressOpp = _team(id: 'low', attacksRight: false, pressing: 0);
    final shortPlan = SetPiecePlanner.planGoalKick(
      team: team,
      opp: lowPressOpp,
      takerId: 'home:gk',
      seed: 3,
    );
    expect(shortPlan.mode, SetPieceMode.goalKickShort);
    final forcedShort = _team(
      id: 'short',
      attacksRight: true,
      gkDistribution: 'short',
      pressing: 2,
    );
    final longOpp = _team(id: 'high', attacksRight: false, pressing: 2);
    expect(
      SetPiecePlanner.planGoalKick(
        team: forcedShort,
        opp: longOpp,
        takerId: 'short:gk',
        seed: 3,
      ).mode,
      SetPieceMode.goalKickShort,
    );
    final forcedLong = _team(
      id: 'long',
      attacksRight: true,
      gkDistribution: 'long',
      pressing: 0,
    );
    final longPlan = SetPiecePlanner.planGoalKick(
      team: forcedLong,
      opp: lowPressOpp,
      takerId: 'long:gk',
      seed: 3,
    );
    expect(longPlan.mode, SetPieceMode.goalKickLong);
    expect(longPlan.receiverId, isNotNull);
    final target = longPlan.targets[longPlan.receiverId!]!;
    expect(target.ownX, inInclusiveRange(45.0, 70.0));
  });
}
