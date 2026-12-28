import 'dart:math' as math;

import 'match_balance.dart';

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
