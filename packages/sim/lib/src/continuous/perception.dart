import 'dart:math' as math;

import '../models/hash.dart';
import 'match_balance.dart';

/// Запомненное положение другого игрока: где его видели в последний раз и с
/// какой скоростью. Используется в решениях владельца мяча, чтобы ошибки
/// обзора и устаревшая память влияли на выбор паса.
class PerceivedPlayer {
  const PerceivedPlayer({
    required this.id,
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.observedAt,
    required this.accuracy,
  });

  final String id;
  final double x;
  final double y;
  final double vx;
  final double vy;
  final double observedAt;

  /// Уверенность наблюдения 0..1 (падает с дистанцией и вне конуса).
  final double accuracy;

  double age(double simTime) => (simTime - observedAt).clamp(0.0, 5.0);

  /// Экстраполяция запомненного положения на [simTime] с ограничением
  /// упреждения (память не экстраполируется бесконечно).
  ({double x, double y}) predicted(double simTime, {double maxLead = 1.0}) {
    final dt = age(simTime).clamp(0.0, maxLead).toDouble();
    return (x: x + vx * dt, y: y + vy * dt);
  }
}

/// Снимок восприятия одного игрока: где он в последний раз видел мяч и
/// когда обновлял картину. Память устаревает, но не обнуляется мгновенно.
class PerceptionSnapshot {
  const PerceptionSnapshot({
    required this.playerId,
    required this.ballX,
    required this.ballY,
    required this.ballVx,
    required this.ballVy,
    required this.updatedAt,
    required this.visible,
  });

  final String playerId;
  final double ballX;
  final double ballY;
  final double ballVx;
  final double ballVy;
  final double updatedAt;

  /// Видел ли игрок мяч в момент последнего обновления.
  final bool visible;

  PerceptionSnapshot copyWith({
    double? ballX,
    double? ballY,
    double? ballVx,
    double? ballVy,
    double? updatedAt,
    bool? visible,
  }) {
    return PerceptionSnapshot(
      playerId: playerId,
      ballX: ballX ?? this.ballX,
      ballY: ballY ?? this.ballY,
      ballVx: ballVx ?? this.ballVx,
      ballVy: ballVy ?? this.ballVy,
      updatedAt: updatedAt ?? this.updatedAt,
      visible: visible ?? this.visible,
    );
  }

  /// Экстраполяция последнего известного положения мяча на [atSim].
  ({double x, double y}) predictBall(double atSim, {double maxLead = 0.6}) {
    final dt = (atSim - updatedAt).clamp(0.0, maxLead).toDouble();
    return (x: ballX + ballVx * dt, y: ballY + ballVy * dt);
  }
}

/// Чистые функции восприятия: обзор, задержка реакции, интервал обновления.
class PerceptionSystem {
  const PerceptionSystem._();

  /// Видит ли наблюдатель точку [targetX],[targetY] с учётом радиуса и конуса.
  static bool canSee({
    required double observerX,
    required double observerY,
    required double facing,
    required double targetX,
    required double targetY,
    double nearRadius = MatchBalance.visionNearRadius,
    double farRadius = MatchBalance.visionFarRadius,
    double coneCos = MatchBalance.visionConeCos,
  }) {
    final dx = targetX - observerX;
    final dy = targetY - observerY;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist <= nearRadius) return true;
    if (dist > farRadius) return false;
    if (dist < 1e-6) return true;
    final cos = (dx / dist) * math.cos(facing) + (dy / dist) * math.sin(facing);
    return cos >= coneCos;
  }

  /// Задержка реакции на событие (с): зависит от предчувствия и усталости.
  static double reactionDelay({
    required double anticipation,
    double energy = 100.0,
    double distance = 10.0,
  }) {
    final a = anticipation.clamp(0.3, 1.0);
    final fatigue = 1.0 + (1.0 - (energy / 100.0).clamp(0.0, 1.0)) * 0.25;
    final distPenalty = (distance / 40.0).clamp(0.0, 0.35);
    return (MatchBalance.reactionBase +
            (1.0 - a) * MatchBalance.reactionAnticipationScale +
            distPenalty * 0.12)
        .clamp(0.06, MatchBalance.reactionMax)
        .toDouble() *
        fatigue;
  }

  /// Интервал между обновлениями снимка восприятия.
  static double refreshInterval({
    required double anticipation,
    double energy = 100.0,
  }) {
    final a = anticipation.clamp(0.3, 1.0);
    final fatigue = 1.0 - (energy / 100.0).clamp(0.0, 1.0);
    return (MatchBalance.perceptionMaxInterval -
            (MatchBalance.perceptionMaxInterval - MatchBalance.perceptionMinInterval) * a +
            fatigue * 0.06)
        .clamp(
          MatchBalance.perceptionMinInterval,
          MatchBalance.perceptionMaxInterval + 0.08,
        )
        .toDouble();
  }

  /// Обновляет снимок восприятия мяча. Если мяч вне обзора/дальности, игрок
  /// помнит последнюю известную позицию; при устаревании память плавно
  /// «забывается» к текущей точке мяча не скачком, а через visible=false.
  static PerceptionSnapshot updateBallSnapshot({
    required PerceptionSnapshot previous,
    required double observerX,
    required double observerY,
    required double facing,
    required double ballX,
    required double ballY,
    required double ballVx,
    required double ballVy,
    required double simTime,
    required bool forceVisible,
  }) {
    final sees = forceVisible ||
        canSee(
          observerX: observerX,
          observerY: observerY,
          facing: facing,
          targetX: ballX,
          targetY: ballY,
        );
    if (sees) {
      return previous.copyWith(
        ballX: ballX,
        ballY: ballY,
        ballVx: ballVx,
        ballVy: ballVy,
        updatedAt: simTime,
        visible: true,
      );
    }
    return previous.copyWith(visible: false);
  }

  /// Детерминированное шумное наблюдение точки: ошибка растёт с дистанцией,
  /// слабыми `vision/anticipation`, вне конуса обзора и зависит от seed/времени
  /// (одинаковый вход — одинаковый результат, RNG матча не используется).
  static ({double x, double y, double accuracy}) noisyPosition({
    required String observerId,
    required String targetId,
    required double trueX,
    required double trueY,
    required double distance,
    required double vision,
    required double anticipation,
    required bool inCone,
    required double simTime,
    double errorScale = 1.0,
  }) {
    final bucket = (simTime * 10).round();
    final h1 = stableHash('percept|$observerId|$targetId|$bucket|0');
    final h2 = stableHash('percept|$observerId|$targetId|$bucket|1');
    var rx = ((h1 & 0xffff) / 0xffff) * 2.0 - 1.0;
    var ry = ((h2 & 0xffff) / 0xffff) * 2.0 - 1.0;
    final mag = math.sqrt(rx * rx + ry * ry);
    if (mag > 1.0) {
      rx /= mag;
      ry /= mag;
    }
    final v = vision.clamp(0.25, 1.0);
    final a = anticipation.clamp(0.25, 1.0);
    final skill = v * 0.6 + a * 0.4;
    final distanceFactor = (distance / 22.0).clamp(0.0, 1.6);
    final coneFactor = inCone ? 1.0 : 1.9;
    final error =
        (0.16 + distanceFactor * (1.15 - skill) * 1.25) *
        coneFactor *
        errorScale;
    final accuracy =
        (1.0 -
                (distanceFactor * 0.55 + (inCone ? 0.0 : 0.25)) *
                    (1.15 - skill))
            .clamp(0.15, 1.0)
            .toDouble();
    return (x: trueX + rx * error, y: trueY + ry * error, accuracy: accuracy);
  }

  /// Советует, пора ли обновить снимок (обновление раз в 0.1–0.3 с).
  static bool shouldRefresh({
    required double lastUpdatedAt,
    required double simTime,
    required double anticipation,
    double energy = 100.0,
  }) {
    return simTime - lastUpdatedAt >=
        refreshInterval(anticipation: anticipation, energy: energy);
  }
}
