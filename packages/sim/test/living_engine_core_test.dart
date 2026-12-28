import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

void main() {
  group('player motion', () {
    const params = PlayerMotionParams(
      maxSpeed: 8.0,
      agility: 0.7,
      energyFactor: 1.0,
    );

    test('accelerates and brakes within limits', () {
      var x = 0.0;
      var y = 0.0;
      var vx = 0.0;
      var vy = 0.0;
      for (var i = 0; i < 20; i++) {
        final s = stepPlayerMotion(
          currentX: x,
          currentY: y,
          vx: vx,
          vy: vy,
          facing: 0,
          targetX: x + 20,
          targetY: y,
          dt: 0.05,
          params: params,
        );
        // Ускорение не превышает accelLimit * dt за шаг.
        expect((s.vx - vx).abs(), lessThanOrEqualTo(params.accelLimit * 0.05 + 1e-9));
        vx = s.vx;
        vy = s.vy;
        x += vx * 0.05;
        y += vy * 0.05;
      }
      expect(vx, greaterThan(5.0));
      // Торможение: цель на текущей позиции.
      var brake = vx;
      for (var i = 0; i < 12; i++) {
        final s = stepPlayerMotion(
          currentX: x,
          currentY: y,
          vx: brake,
          vy: 0,
          facing: 0,
          targetX: x,
          targetY: y,
          dt: 0.05,
          params: params,
        );
        expect((brake - s.vx).abs(), lessThanOrEqualTo(params.brakeLimit * 0.05 + 1e-9));
        brake = s.vx;
      }
      expect(brake, lessThan(vx));
    });

    test('backpedal and strafe are slower than forward run', () {
      double topSpeed({bool backward = false, bool strafe = false}) {
        var x = 0.0;
        var vx = 0.0;
        var vy = 0.0;
        for (var i = 0; i < 100; i++) {
          final s = stepPlayerMotion(
            currentX: x,
            currentY: 0,
            vx: vx,
            vy: vy,
            facing: 0,
            targetX: x + 40,
            targetY: 0,
            dt: 0.05,
            params: PlayerMotionParams(
              maxSpeed: 8,
              agility: 0.7,
              energyFactor: 1.0,
              movingBackward: backward,
              strafing: strafe,
            ),
          );
          vx = s.vx;
          vy = s.vy;
          x += vx * 0.05;
        }
        return math.sqrt(vx * vx + vy * vy);
      }

      final forward = topSpeed();
      expect(topSpeed(backward: true), closeTo(forward * MatchBalance.backpedalSpeedFactor, 0.05));
      expect(topSpeed(strafe: true), closeTo(forward * MatchBalance.strafeSpeedFactor, 0.05));
    });

    test('sharp turn on sprint costs speed and flags off-balance', () {
      final s = stepPlayerMotion(
        currentX: 0,
        currentY: 0,
        vx: 8.0,
        vy: 0,
        facing: 0,
        targetX: -10,
        targetY: 0,
        dt: 0.05,
        params: params,
      );
      expect(s.sharpTurn, isTrue);
      expect(s.offBalance, isTrue);
      expect(math.sqrt(s.vx * s.vx + s.vy * s.vy), lessThan(7.5));
    });

    test('contact impulse respects mass and separates players', () {
      final contact = resolvePlayerContact(
        ax: 0,
        ay: 0,
        bx: 0.3,
        by: 0,
        strengthA: 0.9,
        strengthB: 0.3,
      );
      // Более сильный игрок сдвигается меньше.
      expect(contact.ax.abs(), lessThan(contact.bx.abs()));
      // Импульс сохраняет центр масс: massA*dA + massB*dB = 0.
      final massA = 0.55 + 0.9 * 0.9;
      final massB = 0.55 + 0.3 * 0.9;
      expect(massA * contact.ax + massB * contact.bx, closeTo(0, 1e-9));
      expect(contact.ax, lessThan(0)); // A слева от B.
      expect(contact.bx, greaterThan(0));
    });
  });

  group('duel engine', () {
    TackleInput input({
      double successRoll = 0.1,
      double cleanRoll = 0.1,
      bool slide = false,
    }) {
      return TackleInput(
        distance: 1.0,
        tackling: 0.75,
        tacklerStrength: 0.7,
        tacklerAggression: 0.6,
        dribbling: 0.6,
        carrierBalance: 0.6,
        carrierSpeed: 5.0,
        qualityEdge: 0.0,
        pressAggressive: false,
        easeOffTackle: false,
        slide: slide,
        successRoll: successRoll,
        foulRoll: successRoll,
        cleanRoll: cleanRoll,
      );
    }

    test('splits successful tackles into clean win and loose ball', () {
      final clean = resolveTackle(input(successRoll: 0.05, cleanRoll: 0.05));
      expect(clean.outcome, TackleOutcome.cleanWin);
      final loose = resolveTackle(input(successRoll: 0.05, cleanRoll: 0.99));
      expect(loose.outcome, TackleOutcome.looseBall);
      expect(math.sqrt(loose.looseVx * loose.looseVx + loose.looseVy * loose.looseVy),
          greaterThan(2.5));
      final foul = resolveTackle(input(successRoll: 0.99));
      expect(foul.outcome, TackleOutcome.foul);
      final miss = resolveTackle(input(successRoll: 0.70));
      expect(miss.outcome, TackleOutcome.miss);
    });

    test('loose ball control fails for high balls and can ricochet', () {
      final high = resolveLooseBallControl(
        const LooseBallInput(
          distance: 1,
          ballZ: 3.0,
          ballSpeed: 4,
          control: 0.8,
          composure: 0.8,
          pressure: 0,
          goalkeeper: false,
          roll: 0,
          ricochetRoll: 0.2,
        ),
      );
      expect(high.controlled, isFalse);
      final failed = resolveLooseBallControl(
        const LooseBallInput(
          distance: 1,
          ballZ: 0.11,
          ballSpeed: 20,
          control: 0.1,
          composure: 0.1,
          pressure: 1,
          goalkeeper: false,
          roll: 0.5,
          ricochetRoll: 0.25,
        ),
      );
      expect(failed.controlled, isFalse);
      expect(failed.ricochetVx.abs() + failed.ricochetVy.abs(), greaterThan(0.5));
      final ok = resolveLooseBallControl(
        const LooseBallInput(
          distance: 1,
          ballZ: 0.11,
          ballSpeed: 5,
          control: 0.8,
          composure: 0.8,
          pressure: 0,
          goalkeeper: false,
          roll: 0.9,
          ricochetRoll: 0.25,
        ),
      );
      expect(ok.controlled, isTrue);
    });

    test('aerial duel rewards heading/strength/jumping', () {
      final win = resolveAerialDuel(
        headingA: 0.9,
        strengthA: 0.9,
        jumpingA: 0.9,
        timingA: 1.0,
        headingB: 0.4,
        strengthB: 0.4,
        jumpingB: 0.4,
        timingB: 0.5,
        ballVx: 5,
        ballVy: 0,
        roll: 0.2,
      );
      expect(win.winner, 1);
      expect(win.flickVz, greaterThan(0));
      final lose = resolveAerialDuel(
        headingA: 0.3,
        strengthA: 0.3,
        jumpingA: 0.3,
        timingA: 0.2,
        headingB: 0.9,
        strengthB: 0.9,
        jumpingB: 0.9,
        timingB: 1.0,
        ballVx: 5,
        ballVy: 0,
        roll: 0.5,
      );
      expect(lose.winner, -1);
    });
  });

  group('rules automaton', () {
    test('advantage is played if fouled team keeps ball', () {
      final rules = MatchRulesEngine();
      expect(
        rules.onFoul(simTime: 10, chanceRoll: 0.1, fouledTeamHasBall: true),
        RuleEvent.advantageStarted,
      );
      expect(
        rules.tick(simTime: 11, fouledTeamHasBall: true),
        RuleEvent.none,
      );
      expect(
        rules.tick(simTime: 12, fouledTeamHasBall: true),
        RuleEvent.advantagePlayed,
      );
      expect(rules.advantagePending, isFalse);
    });

    test('lost advantage awards free kick at foul spot', () {
      final rules = MatchRulesEngine();
      rules.onFoul(simTime: 20, chanceRoll: 0.0, fouledTeamHasBall: true);
      expect(
        rules.tick(simTime: 20.5, fouledTeamHasBall: false),
        RuleEvent.advantageLostAwardFreeKick,
      );
      expect(rules.phase, RulePhase.openPlay);
    });

    test('no advantage without ball or with high roll', () {
      final rules = MatchRulesEngine();
      expect(
        rules.onFoul(simTime: 5, chanceRoll: 0.0, fouledTeamHasBall: false),
        RuleEvent.none,
      );
      expect(
        rules.onFoul(simTime: 5, chanceRoll: 0.99, fouledTeamHasBall: true),
        RuleEvent.none,
      );
      expect(rules.advantagePending, isFalse);
    });
  });

  group('perception', () {
    test('vision cone and near radius', () {
      expect(
        PerceptionSystem.canSee(
          observerX: 0,
          observerY: 0,
          facing: 0,
          targetX: 3,
          targetY: 5,
        ),
        isTrue,
        reason: 'рядом видно даже за спиной',
      );
      expect(
        PerceptionSystem.canSee(
          observerX: 0,
          observerY: 0,
          facing: 0,
          targetX: -20,
          targetY: 0,
        ),
        isFalse,
        reason: 'далеко за спиной не видно',
      );
      expect(
        PerceptionSystem.canSee(
          observerX: 0,
          observerY: 0,
          facing: 0,
          targetX: 20,
          targetY: 0,
        ),
        isTrue,
      );
    });

    test('reaction delay decreases with anticipation and increases with fatigue', () {
      final sharp = PerceptionSystem.reactionDelay(anticipation: 0.9);
      final slow = PerceptionSystem.reactionDelay(anticipation: 0.4);
      expect(sharp, lessThan(slow));
      expect(
        PerceptionSystem.reactionDelay(anticipation: 0.7, energy: 30),
        greaterThan(PerceptionSystem.reactionDelay(anticipation: 0.7, energy: 100)),
      );
      expect(PerceptionSystem.reactionDelay(anticipation: 0.5), inInclusiveRange(0.06, MatchBalance.reactionMax + 0.1));
    });

    test('snapshot keeps memory when ball leaves view and predicts position', () {
      const initial = PerceptionSnapshot(
        playerId: 'p1',
        ballX: 10,
        ballY: 10,
        ballVx: 5,
        ballVy: 0,
        updatedAt: 1.0,
        visible: true,
      );
      final unseen = PerceptionSystem.updateBallSnapshot(
        previous: initial,
        observerX: 0,
        observerY: 0,
        facing: 0,
        ballX: -30,
        ballY: 0,
        ballVx: 0,
        ballVy: 0,
        simTime: 1.5,
        forceVisible: false,
      );
      expect(unseen.visible, isFalse);
      expect(unseen.ballX, 10);
      expect(unseen.updatedAt, 1.0);
      final predicted = unseen.predictBall(1.4);
      expect(predicted.x, closeTo(12.0, 0.01));
      final seen = PerceptionSystem.updateBallSnapshot(
        previous: unseen,
        observerX: 0,
        observerY: 0,
        facing: 0,
        ballX: 20,
        ballY: 5,
        ballVx: 1,
        ballVy: 0,
        simTime: 2.0,
        forceVisible: false,
      );
      expect(seen.visible, isTrue);
      expect(seen.ballX, 20);
      expect(seen.updatedAt, 2.0);
    });

    test('noisy observation is deterministic, bounded and worse outside cone', () {
      final a = PerceptionSystem.noisyPosition(
        observerId: 'a',
        targetId: 'b',
        trueX: 40,
        trueY: 30,
        distance: 12,
        vision: 0.8,
        anticipation: 0.7,
        inCone: true,
        simTime: 12.3,
      );
      final b = PerceptionSystem.noisyPosition(
        observerId: 'a',
        targetId: 'b',
        trueX: 40,
        trueY: 30,
        distance: 12,
        vision: 0.8,
        anticipation: 0.7,
        inCone: true,
        simTime: 12.3,
      );
      expect(a.x, b.x);
      expect(a.y, b.y);
      expect((a.x - 40).abs(), lessThan(2.0));
      expect((a.y - 30).abs(), lessThan(2.0));
      expect(a.accuracy, inInclusiveRange(0.15, 1.0));
      // Ошибка вне конуса в среднем больше: проверяем на серии моментов.
      var inConeErr = 0.0;
      var outConeErr = 0.0;
      for (var i = 0; i < 20; i++) {
        final inside = PerceptionSystem.noisyPosition(
          observerId: 'a',
          targetId: 'b',
          trueX: 40,
          trueY: 30,
          distance: 20,
          vision: 0.6,
          anticipation: 0.6,
          inCone: true,
          simTime: 10.0 + i.toDouble(),
        );
        final outside = PerceptionSystem.noisyPosition(
          observerId: 'a',
          targetId: 'b',
          trueX: 40,
          trueY: 30,
          distance: 20,
          vision: 0.6,
          anticipation: 0.6,
          inCone: false,
          simTime: 10.0 + i.toDouble(),
        );
        inConeErr += math.sqrt(
          math.pow(inside.x - 40, 2) + math.pow(inside.y - 30, 2),
        );
        outConeErr += math.sqrt(
          math.pow(outside.x - 40, 2) + math.pow(outside.y - 30, 2),
        );
      }
      expect(outConeErr, greaterThan(inConeErr));
    });

    test('perceived player predicts position with capped memory lead', () {
      const p = PerceivedPlayer(
        id: 'x',
        x: 10,
        y: 20,
        vx: 6,
        vy: 0,
        observedAt: 5.0,
        accuracy: 0.8,
      );
      expect(p.age(5.2), closeTo(0.2, 1e-9));
      final near = p.predicted(5.2);
      expect(near.x, closeTo(11.2, 0.01));
      final far = p.predicted(20.0);
      expect(far.x, closeTo(16.0, 0.01));
      expect(far.y, closeTo(20.0, 0.01));
    });

    test('refresh interval respects anticipation bounds', () {
      final high = PerceptionSystem.refreshInterval(anticipation: 0.95);
      final low = PerceptionSystem.refreshInterval(anticipation: 0.3);
      expect(high, lessThanOrEqualTo(low));
      expect(high, greaterThanOrEqualTo(MatchBalance.perceptionMinInterval));
      expect(low, lessThanOrEqualTo(MatchBalance.perceptionMaxInterval + 0.08));
      expect(
        PerceptionSystem.shouldRefresh(lastUpdatedAt: 0, simTime: 0.5, anticipation: 0.8),
        isTrue,
      );
      expect(
        PerceptionSystem.shouldRefresh(lastUpdatedAt: 0, simTime: 0.02, anticipation: 0.8),
        isFalse,
      );
    });
  });

  group('decision engine', () {
    PassScoreInput input({
      double forward = 10,
      double fromOwnX = 50,
      double toOwnX = 60,
      bool safe = true,
      double open = 5,
      double lane = 4,
      double toY = 44,
    }) {
      return PassScoreInput(
        distance: 12,
        forward: forward,
        open: open,
        lane: lane,
        safe: safe,
        fromOwnX: fromOwnX,
        toOwnX: toOwnX,
        fromGoalDist: 45,
        toGoalDist: 35,
        fromY: 34,
        toY: toY,
        vision: 0.7,
        passingStyle: 1,
        mentality: 'balanced',
        attackFocus: 'balanced',
        inAttackChannel: true,
        tempo: 1,
        crossMore: false,
        throughBalls: false,
        runsBehind: false,
        fromAttackDuty: false,
        fromDefendDuty: false,
        cohesion: 0.5,
        receiverIsCaller: false,
        callerOpen: true,
        callerInOffside: false,
      );
    }

    test('forward safe pass outscores backward risky pass in own third', () {
      final forward = scorePassCandidate(input());
      final backward = scorePassCandidate(
        input(
          forward: -8,
          fromOwnX: 25,
          toOwnX: 17,
          safe: false,
          open: 1.0,
          lane: 0.5,
          toY: 20,
        ),
      );
      expect(forward, greaterThan(backward + 3));
    });

    test('caller bonus applies only when open and onside', () {
      PassScoreInput withCaller({bool open = true, bool offside = false}) {
        final base = input(forward: 5);
        return PassScoreInput(
          distance: base.distance,
          forward: base.forward,
          open: base.open,
          lane: base.lane,
          safe: base.safe,
          fromOwnX: base.fromOwnX,
          toOwnX: base.toOwnX,
          fromGoalDist: base.fromGoalDist,
          toGoalDist: base.toGoalDist,
          fromY: base.fromY,
          toY: base.toY,
          vision: base.vision,
          passingStyle: base.passingStyle,
          mentality: base.mentality,
          attackFocus: base.attackFocus,
          inAttackChannel: base.inAttackChannel,
          tempo: base.tempo,
          crossMore: base.crossMore,
          throughBalls: base.throughBalls,
          runsBehind: base.runsBehind,
          fromAttackDuty: base.fromAttackDuty,
          fromDefendDuty: base.fromDefendDuty,
          cohesion: base.cohesion,
          receiverIsCaller: true,
          callerOpen: open,
          callerInOffside: offside,
        );
      }

      final noCall = scorePassCandidate(input(forward: 5));
      final called = scorePassCandidate(withCaller());
      expect(called - noCall, closeTo(3.0, 0.01));
      expect(scorePassCandidate(withCaller(offside: true)), closeTo(noCall, 0.01));
    });

    test('shot decision respects range, block and context', () {
      expect(
        shouldAttemptShot(
          ownProg: 85,
          goalDist: 12,
          centralAngleAbs: 5,
          laneClear: 3,
          nearestOpp: 1,
          roll: 0.99,
          shotChance: 0.7,
          shootMore: false,
          attackDuty: false,
        ),
        isTrue,
        reason: 'в штрафной бьём даже при высоком броске',
      );
      expect(
        shouldAttemptShot(
          ownProg: 60,
          goalDist: 30,
          centralAngleAbs: 5,
          laneClear: 3,
          nearestOpp: 1,
          roll: 0.99,
          shotChance: 0.2,
          shootMore: false,
          attackDuty: false,
        ),
        isFalse,
      );
      expect(
        shouldAttemptShot(
          ownProg: 60,
          goalDist: 30,
          centralAngleAbs: 40,
          laneClear: 3,
          nearestOpp: 1,
          roll: 0.01,
          shotChance: 0.2,
          shootMore: false,
          attackDuty: false,
        ),
        isFalse,
        reason: 'слишком острый угол',
      );
    });

    test('match context reacts to late score', () {
      final trailing = MatchContextModifiers.fromState(minute: 85, scoreDiff: -1);
      expect(trailing.trailingLate, isTrue);
      expect(trailing.crossBias, greaterThan(0));
      final leading = MatchContextModifiers.fromState(minute: 85, scoreDiff: 1);
      expect(leading.leadingLate, isTrue);
      expect(leading.tempoBias, lessThan(0));
      final normal = MatchContextModifiers.fromState(minute: 40, scoreDiff: -1);
      expect(normal.trailingLate, isFalse);
    });
  });

  group('team tactics', () {
    test('phase changes respect dwell except transitions', () {
      expect(
        TeamTactics.nextPhase(current: 'midBlock', timeInPhase: 0.2, desired: 'highPress'),
        'midBlock',
      );
      expect(
        TeamTactics.nextPhase(current: 'midBlock', timeInPhase: 1.0, desired: 'highPress'),
        'highPress',
      );
      expect(
        TeamTactics.nextPhase(current: 'transition', timeInPhase: 0.1, desired: 'buildUp'),
        'transition',
      );
      expect(
        TeamTactics.nextPhase(current: 'transition', timeInPhase: 0.3, desired: 'buildUp'),
        'buildUp',
      );
    });

    test('presser utility prefers closer goal-side player', () {
      const defenders = [
        TacticalPlayer(
          id: 'behind',
          x: 60,
          y: 34,
          vx: 0,
          vy: 0,
          slot: 'CB',
          pace: 0.6,
          tackling: 0.6,
          positioning: 0.6,
          anticipation: 0.6,
          strength: 0.6,
          aggression: 0.5,
        ),
        TacticalPlayer(
          id: 'goalSide',
          x: 55,
          y: 34,
          vx: 1,
          vy: 0,
          slot: 'CB',
          pace: 0.8,
          tackling: 0.8,
          positioning: 0.8,
          anticipation: 0.8,
          strength: 0.8,
          aggression: 0.6,
        ),
      ];
      final choice = TeamTactics.selectPresser(
        defenders: defenders,
        ballX: 58,
        ballY: 34,
        ownGoalX: 0,
        pressing: 2,
      );
      expect(choice.id, 'goalSide');
      expect(choice.coverId, 'behind');
    });

    test('assigns goal-side marks uniquely to the most dangerous opponents', () {
      const defenders = [
        TacticalPlayer(
          id: 'd1',
          x: 30,
          y: 30,
          vx: 0,
          vy: 0,
          slot: 'CB',
          pace: 0.6,
          tackling: 0.7,
          positioning: 0.7,
          anticipation: 0.7,
          strength: 0.7,
          aggression: 0.5,
        ),
        TacticalPlayer(
          id: 'd2',
          x: 36,
          y: 40,
          vx: 0,
          vy: 0,
          slot: 'CB',
          pace: 0.6,
          tackling: 0.7,
          positioning: 0.7,
          anticipation: 0.7,
          strength: 0.7,
          aggression: 0.5,
        ),
      ];
      const opponents = [
        TacticalPlayer(
          id: 'st',
          x: 20,
          y: 33,
          vx: 0,
          vy: 0,
          slot: 'ST',
          pace: 0.8,
          tackling: 0.3,
          positioning: 0.5,
          anticipation: 0.7,
          strength: 0.7,
          aggression: 0.5,
        ),
        TacticalPlayer(
          id: 'am',
          x: 24,
          y: 39,
          vx: 0,
          vy: 0,
          slot: 'AM',
          pace: 0.7,
          tackling: 0.3,
          positioning: 0.5,
          anticipation: 0.7,
          strength: 0.6,
          aggression: 0.5,
        ),
        TacticalPlayer(
          id: 'far',
          x: 80,
          y: 34,
          vx: 0,
          vy: 0,
          slot: 'ST',
          pace: 0.8,
          tackling: 0.3,
          positioning: 0.5,
          anticipation: 0.7,
          strength: 0.7,
          aggression: 0.5,
        ),
      ];
      final marks = TeamTactics.assignGoalSideMarks(
        defenders: defenders,
        opponents: opponents,
        ownGoalX: 0,
        maxMarks: 4,
      );
      expect(marks, hasLength(2));
      expect(marks.map((m) => m.defenderId).toSet(), {'d1', 'd2'});
      expect(marks.map((m) => m.opponentId), isNot(contains('far')));
      // Свои ворота слева (x=0) => точка опеки левее подопечного.
      for (final m in marks) {
        final opp = opponents.firstWhere((o) => o.id == m.opponentId);
        expect(m.x, lessThan(opp.x));
      }
    });

    test('goalkeeper position and goal-side mark point geometry', () {
      final near = TeamTactics.goalkeeperPosition(ballOwnX: 15, ballOwnY: 34);
      final far = TeamTactics.goalkeeperPosition(ballOwnX: 95, ballOwnY: 34);
      expect(far.depth, greaterThan(near.depth));
      expect(near.ownY, closeTo(34, 0.01));
      final mark = TeamTactics.markPoint(targetX: 20, targetY: 44, ownGoalX: 105);
      // Свои ворота справа (x=105) => точка опеки правее подопечного (goal-side).
      expect(mark.x, greaterThan(20));
    });
  });
}
