import 'dart:math' as math;

import 'match_balance.dart';

/// Игрок для тактических расчётов (чистые данные без привязки к движку).
class TacticalPlayer {
  const TacticalPlayer({
    required this.id,
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.slot,
    required this.pace,
    required this.tackling,
    required this.positioning,
    required this.anticipation,
    required this.strength,
    required this.aggression,
  });

  final String id;
  final double x;
  final double y;
  final double vx;
  final double vy;
  final String slot;
  final double pace;
  final double tackling;
  final double positioning;
  final double anticipation;
  final double strength;
  final double aggression;
}

/// Назначение персональной опеки goal-side.
class MarkAssignment {
  const MarkAssignment({
    required this.defenderId,
    required this.opponentId,
    required this.x,
    required this.y,
  });

  final String defenderId;
  final String opponentId;
  final double x;
  final double y;
}

/// Чистые тактические расчёты команды: фазы, выбор прессингующего,
/// позиция вратаря, открывания под пас.
class TeamTactics {
  const TeamTactics._();

  /// Желаемая фаза команды по положению мяча и владению.
  static String desiredPhase({
    required bool hasBall,
    required bool ballInPlay,
    required double ownBallX,
    required int pressing,
  }) {
    if (!ballInPlay) return 'transition';
    if (hasBall) {
      if (ownBallX < 35) return 'buildUp';
      if (ownBallX < 70) return 'progression';
      return 'finalThird';
    }
    if (ownBallX > 70 && pressing >= 2) return 'highPress';
    if (ownBallX < 35) return 'defensiveBlock';
    return 'midBlock';
  }

  /// Переключает фазу с гистерезисом: смена не чаще, чем раз в
  /// [minDwell] секунд, кроме выхода из `transition` (быстрый переход).
  static String nextPhase({
    required String current,
    required double timeInPhase,
    required String desired,
    double minDwell = MatchBalance.phaseMinDwell,
  }) {
    if (current == desired) return current;
    if (current == 'transition' && timeInPhase >= 0.25) return desired;
    if (desired == 'transition' && timeInPhase >= 0.35) return desired;
    if (timeInPhase >= minDwell) return desired;
    return current;
  }

  /// Позиция вратаря в атакующих координатах команды: глубина от линии ворот
  /// и смещение по Y. Учитывает угол на мяч и выход навстречу при 1v1.
  static ({double depth, double ownY}) goalkeeperPosition({
    required double ballOwnX,
    required double ballOwnY,
    bool oneOnOne = false,
  }) {
    var depth = 4.0 + (ballOwnX / 105.0).clamp(0.0, 1.0) * 8.0;
    if (oneOnOne) {
      // Сокращаем угол: выходим из ворот, но не дальше разумного.
      depth = depth.clamp(5.0, 8.5);
    }
    final yShift = ((ballOwnY - 34.0) * 0.22).clamp(-7.0, 7.0);
    return (depth: depth, ownY: 34.0 + yShift);
  }

  /// Utility-выбор прессингующего: расстояние, позиция goal-side, скорость и
  /// навыки отбора. Возвращает id лучшего игрока (или null, если некого).
  static ({String id, double utility, String? coverId}) selectPresser({
    required List<TacticalPlayer> defenders,
    required double ballX,
    required double ballY,
    required double ownGoalX,
    required int pressing,
  }) {
    if (defenders.isEmpty) return (id: '', utility: 0, coverId: null);
    String bestId = defenders.first.id;
    double bestUtility = double.negativeInfinity;
    final scored = <({String id, double utility})>[];
    for (final p in defenders) {
      final d = math.sqrt(
        (p.x - ballX) * (p.x - ballX) + (p.y - ballY) * (p.y - ballY),
      );
      // Насколько игрок уже находится между мячом и своими воротами.
      final gx = ownGoalX - ballX;
      final gy = 34.0 - ballY;
      final glen = math.max(0.001, math.sqrt(gx * gx + gy * gy));
      final px = p.x - ballX;
      final py = p.y - ballY;
      final goalSide = (px * gx + py * gy) / glen;
      final closing = ((ballX - p.x) * p.vx + (ballY - p.y) * p.vy) /
          math.max(0.5, d);
      final utility = -d * 1.35 +
          goalSide.clamp(-8.0, 5.0) * 0.22 +
          closing * 0.18 +
          p.pace * 0.9 +
          p.tackling * 0.7 +
          p.anticipation * 0.35 +
          (pressing >= 2 ? p.aggression * 0.25 : 0.0);
      scored.add((id: p.id, utility: utility));
      if (utility > bestUtility) {
        bestUtility = utility;
        bestId = p.id;
      }
    }
    scored.sort((a, b) => b.utility.compareTo(a.utility));
    final cover = scored.length > 1 ? scored[1].id : null;
    return (id: bestId, utility: bestUtility, coverId: cover);
  }

  /// Жадное назначение опеки goal-side: сначала самые опасные соперники
  /// (ближе к своим воротам), каждому — ближайший свободный защитник в
  /// пределах [maxDistance], без дублирования. Возвращает точки опеки.
  static List<MarkAssignment> assignGoalSideMarks({
    required List<TacticalPlayer> defenders,
    required List<TacticalPlayer> opponents,
    required double ownGoalX,
    String? excludeOpponentId,
    double maxDistance = 14.0,
    int maxMarks = 4,
  }) {
    if (defenders.isEmpty || opponents.isEmpty) return const <MarkAssignment>[];
    double ownXOf(TacticalPlayer p) => ownGoalX <= 52.5 ? p.x : 105.0 - p.x;
    final threats = opponents
        .where((o) => o.id != excludeOpponentId)
        .where((o) => ownXOf(o) < 62.0)
        .toList()
      ..sort((a, b) {
        final d = ownXOf(a).compareTo(ownXOf(b));
        return d != 0 ? d : a.id.compareTo(b.id);
      });
    final available = <TacticalPlayer>[...defenders];
    final result = <MarkAssignment>[];
    for (final opp in threats) {
      if (result.length >= maxMarks || available.isEmpty) break;
      TacticalPlayer? best;
      var bestCost = double.infinity;
      for (final def in available) {
        final d = math.sqrt(
          (def.x - opp.x) * (def.x - opp.x) +
              (def.y - opp.y) * (def.y - opp.y),
        );
        if (d > maxDistance) continue;
        // Небольшой бонус защитнику, который уже находится goal-side.
        final goalSide = ownXOf(def) <= ownXOf(opp) + 1.0;
        final cost = d + (goalSide ? 0.0 : 2.5);
        if (cost < bestCost) {
          bestCost = cost;
          best = def;
        }
      }
      if (best == null) continue;
      available.remove(best);
      final goalDist = ownXOf(opp);
      final pt = markPoint(
        targetX: opp.x,
        targetY: opp.y,
        ownGoalX: ownGoalX,
        distance: goalDist < 28.0 ? 1.4 : 2.2,
      );
      result.add(
        MarkAssignment(
          defenderId: best.id,
          opponentId: opp.id,
          x: pt.x.clamp(3.0, 102.0).toDouble(),
          y: pt.y.clamp(3.0, 65.0).toDouble(),
        ),
      );
    }
    return result;
  }

  /// Точка опеки goal-side: между подопечным и своими воротами.
  static ({double x, double y}) markPoint({
    required double targetX,
    required double targetY,
    required double ownGoalX,
    double distance = 1.8,
  }) {
    final gx = targetX - ownGoalX;
    final gy = targetY - 34.0;
    final len = math.max(0.001, math.sqrt(gx * gx + gy * gy));
    return (
      x: targetX - gx / len * distance,
      y: targetY - gy / len * distance,
    );
  }

  /// Вариант открывания под пас: «стенка» рядом с владельцем или рывок в
  /// свободный коридор с учётом офсайда.
  static ({double x, double y, String kind}) supportRun({
    required double playerX,
    required double playerY,
    required double carrierX,
    required double carrierY,
    required double attackSign,
    required double carrierPressure,
    required double distanceToCarrier,
    required double lineOwnX,
    required double ownXOfTarget,
    required double widthY,
    required int pressing,
  }) {
    var tx = playerX;
    var ty = playerY;
    var kind = 'support';
    if (carrierPressure < 3.2 && distanceToCarrier >= 4.5 && distanceToCarrier <= 16.0) {
      // Короткая «стенка»/поддержка под углом 45° от владельца.
      final side = playerY <= carrierY ? -1.0 : 1.0;
      tx = carrierX + attackSign * 6.0;
      ty = carrierY + side * 8.0;
      kind = 'wall';
    } else if (carrierPressure < 5.5 &&
        widthY > 14.0 &&
        distanceToCarrier > 12.0) {
      // Широкое открывание для перевода.
      ty = ty + (ty >= 34.0 ? 1.0 : -1.0) * 3.0;
      kind = 'wide';
    }
    if (ownXOfTarget > lineOwnX) {
      tx -= attackSign * (ownXOfTarget - lineOwnX + 0.4);
    }
    if (pressing >= 2 && carrierPressure < 4.0) {
      ty = 34.0 + (ty - 34.0) * 0.92;
    }
    return (x: tx.clamp(4.0, 101.0), y: ty.clamp(4.0, 64.0), kind: kind);
  }
}
