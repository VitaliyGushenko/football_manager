import 'dart:math' as math;

import 'match_balance.dart';

/// Входные признаки варианта паса для utility-оценки.
class PassScoreInput {
  const PassScoreInput({
    required this.distance,
    required this.forward,
    required this.open,
    required this.lane,
    required this.safe,
    required this.fromOwnX,
    required this.toOwnX,
    required this.fromGoalDist,
    required this.toGoalDist,
    required this.fromY,
    required this.toY,
    required this.vision,
    required this.passingStyle,
    required this.mentality,
    required this.attackFocus,
    required this.inAttackChannel,
    required this.tempo,
    required this.crossMore,
    required this.throughBalls,
    required this.runsBehind,
    required this.fromAttackDuty,
    required this.fromDefendDuty,
    required this.cohesion,
    required this.receiverIsCaller,
    required this.callerOpen,
    required this.callerInOffside,
  });

  final double distance;
  final double forward;
  final double open;
  final double lane;
  final bool safe;
  final double fromOwnX;
  final double toOwnX;
  final double fromGoalDist;
  final double toGoalDist;
  final double fromY;
  final double toY;
  final double vision;
  final int passingStyle;
  final String mentality;
  final String attackFocus;
  final bool inAttackChannel;
  final int tempo;
  final bool crossMore;
  final bool throughBalls;
  final bool runsBehind;
  final bool fromAttackDuty;
  final bool fromDefendDuty;
  final double cohesion;
  final bool receiverIsCaller;
  final bool callerOpen;
  final bool callerInOffside;
}

/// Оценка риска/выгоды паса. Чистая функция, вынесенная из `_bestPass`,
/// чтобы её можно было тестировать и калибровать отдельно.
double scorePassCandidate(PassScoreInput i, {bool receiverIsForward = false}) {
  final longPass = i.distance > 25.0;
  var score = i.forward * 0.18 +
      math.min(i.open, 10.0) * 0.18 +
      math.min(i.lane, 9.0) * 0.14 -
      i.distance * 0.025;
  if (i.forward > 0) score += (i.vision - 0.60) * 1.6;
  if (!i.safe) {
    final riskScale = (1.25 - 0.55 * i.vision).clamp(0.55, 1.15);
    score -=
        ((1.1 - math.min(i.lane, 1.1)) * 2.2 +
            (1.4 - math.min(i.open, 1.4)) * 2.2) *
        riskScale;
  }
  score += (i.fromGoalDist - i.toGoalDist).clamp(-12.0, 12.0) * 0.07;
  if (i.toOwnX > 70 && i.fromOwnX <= 70) score += 0.6;
  if (i.toOwnX > 78 && i.fromOwnX <= 78) score += 2.2;
  if (i.toOwnX > 88) score += 1.2;
  if (longPass) {
    if (i.passingStyle == 0) score -= 2.0;
    if (i.passingStyle == 2) score += 1.5;
  } else if (i.passingStyle == 0) {
    score += 0.5;
  }
  if (i.crossMore && longPass && receiverIsForward) score += 1.1;
  if (i.throughBalls && i.forward > 4.0 && receiverIsForward) score += 0.9;
  if (i.runsBehind && i.forward > 0) score += 0.8;
  switch (i.mentality) {
    case 'defensive':
    case 'cautious':
      if (!i.safe) score -= i.mentality == 'defensive' ? 1.1 : 0.6;
      if (i.forward > 0) score -= 0.25;
      break;
    case 'positive':
    case 'attacking':
      if (i.forward > 0) score += i.mentality == 'attacking' ? 0.55 : 0.3;
      break;
  }
  if (i.inAttackChannel && i.attackFocus != 'balanced') score += 0.35;
  if (i.tempo >= 2 && i.forward > 0) score += 0.4;
  if (longPass && i.open < 4.0) score -= 2.0;
  // Безопасность паса назад: в своей трети штраф сильнее.
  if (i.forward < -3.0) {
    score -= i.fromOwnX < 35.0 ? 2.6 : 0.9;
    if (i.fromOwnX < 35.0 && !i.safe) score -= 2.0;
    if (i.forward < -10.0) score -= 1.5;
  }
  if (i.fromOwnX < 35.0 &&
      i.toOwnX < 20.0 &&
      (i.toY - i.fromY).abs() > 8.0) {
    score -= 2.2;
  }
  // Опасный поперечный пас через вратарскую под давлением.
  if (i.fromOwnX < 35.0 &&
      i.toOwnX < 18.5 &&
      (i.toY - 34.0).abs() < 10.0 &&
      i.open < 2.2) {
    score -= 4.0;
  }
  if (i.fromAttackDuty && i.forward > 0) score += 0.35;
  if (i.fromDefendDuty && !i.safe) score -= 0.35;
  score += i.cohesion * 0.35;
  if (i.receiverIsCaller &&
      i.callerOpen &&
      i.forward > 0.0 &&
      i.distance <= 36.0 &&
      !i.callerInOffside) {
    score += 3.0;
  }
  return score;
}

/// Вероятность прямого удара с учётом геометрии (без броска).
double shotXgEstimate({
  required double angleFactor,
  required double distanceFactor,
  required double finishing,
  required double laneClear,
  required double qualityEdge,
  required double powerFactor,
}) {
  return (((0.04 +
                  0.24 *
                      angleFactor *
                      distanceFactor *
                      (0.30 + finishing * 1.10) *
                      (laneClear >= 2.5 ? 1.0 : 0.72)) *
              (1 + qualityEdge)) *
          powerFactor)
      .clamp(0.015, 0.55)
      .toDouble();
}

/// Utility-решение о дальнем ударе: геометрия + навык + контекст + бросок.
/// Возвращает true, если бить выгоднее, чем продолжать владение.
bool shouldAttemptShot({
  required double ownProg,
  required double goalDist,
  required double centralAngleAbs,
  required double laneClear,
  required double nearestOpp,
  required double roll,
  required double shotChance,
  required bool shootMore,
  required bool attackDuty,
  bool trailingLate = false,
}) {
  final canShoot = ownProg >= 70 &&
      goalDist <= 31 &&
      centralAngleAbs <= 30 &&
      laneClear >= 0.32 &&
      nearestOpp >= 0.32;
  if (!canShoot) return false;
  // Реальная штрафная: 16.5 м от линии ворот и 20 м от оси поля. Раньше
  // «штрафной» ошибочно считалась позиция в 23 м, поэтому почти все удары
  // наносились из-за пределов штрафной.
  final inBox = ownProg >= 86.5 && centralAngleAbs <= 24.0;
  if (inBox) return true;
  // Удары из-за пределов штрафной — осознанный выбор: с ростом дистанции
  // вероятность падает, острый угол/соперник перед мячом и перекрытый
  // коридор дополнительно её снижают. После уменьшения пенальти открытая
  // игра должна создавать достаточно моментов, поэтому порог мягче, чем
  // раньше, а доля дальних ударов остаётся умеренной.
  final distFromBox = (goalDist - 16.5).clamp(0.0, 15.0);
  final base = (0.125 - distFromBox * 0.0075).clamp(0.015, 0.125);
  final angleFactor =
      (1.0 - (centralAngleAbs - 12.0).clamp(0.0, 18.0) / 28.0).clamp(0.45, 1.0);
  final contestFactor = nearestOpp < 1.4 ? 0.55 : 1.0;
  final laneFactor = laneClear < 1.2 ? 0.55 : 1.0;
  final threshold =
      base *
          (0.75 + shotChance * 0.5) *
          angleFactor *
          contestFactor *
          laneFactor *
          (shootMore ? 1.35 : 1.0) *
          (attackDuty ? 1.15 : 1.0) +
      (trailingLate ? 0.02 : 0.0);
  return roll < threshold.clamp(0.0, 0.35);
}

/// Контекст матча для решений (счёт/время): чистая функция.
class MatchContextModifiers {
  const MatchContextModifiers({
    required this.trailingLate,
    required this.leadingLate,
    required this.crossBias,
    required this.riskBias,
    required this.tempoBias,
  });

  final bool trailingLate;
  final bool leadingLate;
  final double crossBias;
  final double riskBias;
  final double tempoBias;

  static MatchContextModifiers fromState({
    required double minute,
    required int scoreDiff,
  }) {
    final late = minute >= MatchBalance.lateGameMinute;
    final trailingLate = late && scoreDiff < 0;
    final leadingLate = late && scoreDiff > 0;
    return MatchContextModifiers(
      trailingLate: trailingLate,
      leadingLate: leadingLate,
      crossBias: trailingLate ? MatchBalance.lateGameCrossBonus : 0.0,
      riskBias: trailingLate ? MatchBalance.trailingRiskBonus : 0.0,
      tempoBias: leadingLate ? -0.35 : (trailingLate ? 0.35 : 0.0),
    );
  }
}
