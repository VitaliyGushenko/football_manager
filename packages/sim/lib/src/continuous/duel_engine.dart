import 'dart:math' as math;

import 'match_balance.dart';

/// Исход попытки отбора.
enum TackleOutcome {
  /// Мяч чисто отобран и остаётся у защитника.
  cleanWin,

  /// Мяч выбит/срикошетил в свободную борьбу.
  looseBall,

  /// Нарушение правил.
  foul,

  /// Промах/прошли мимо — атакующий сохраняет мяч.
  miss,
}

class TackleInput {
  const TackleInput({
    required this.distance,
    required this.tackling,
    required this.tacklerStrength,
    required this.tacklerAggression,
    required this.dribbling,
    required this.carrierBalance,
    required this.carrierSpeed,
    required this.qualityEdge,
    required this.pressAggressive,
    required this.easeOffTackle,
    required this.slide,
    required this.successRoll,
    required this.foulRoll,
    required this.cleanRoll,
    this.inOwnBox = false,
  });

  final double distance;
  final double tackling;
  final double tacklerStrength;
  final double tacklerAggression;
  final double dribbling;
  final double carrierBalance;
  final double carrierSpeed;
  final double qualityEdge;
  final bool pressAggressive;
  final bool easeOffTackle;
  final bool slide;

  /// Защитник отбирает мяч в своей штрафной — там гораздо строже следят
  /// за чистотой подката, чтобы не дарить пенальти почти каждый матч.
  final bool inOwnBox;

  /// Детерминированные броски [0,1) из стабильного шума/сидед-RNG.
  final double successRoll;
  final double foulRoll;
  final double cleanRoll;
}

class TackleResolution {
  const TackleResolution({
    required this.outcome,
    required this.chance,
    required this.foulThreshold,
    required this.looseVx,
    required this.looseVy,
    required this.looseVz,
  });

  final TackleOutcome outcome;

  /// Вероятность успешного отбора (для отладки/калибровки).
  final double chance;
  final double foulThreshold;
  final double looseVx;
  final double looseVy;
  final double looseVz;
}

/// Детерминированное разрешение отбора.
///
/// В отличие от старой логики «roll < chance -> мгновенно забрал мяч», здесь
/// успешный отбор делится на чистый выигрыш и выбивание в свободную борьбу.
/// Рикошет получает скорость по направлению от ворот атакующего/в сторону от
/// защитника, чтобы мяч оставался живым.
TackleResolution resolveTackle(TackleInput input) {
  final distFactor = (1.0 - (input.distance / MatchBalance.tackleRange).clamp(0.0, 1.0)) * 0.10;
  final chance = (0.20 +
          (input.tackling * 0.75 +
                  input.tacklerStrength * 0.25 -
                  input.dribbling * 0.75 -
                  input.carrierBalance * 0.25) *
              0.85 +
          input.qualityEdge +
          (input.pressAggressive ? 0.06 : 0.0) -
          (input.easeOffTackle ? 0.09 : 0.0) +
          distFactor -
          (input.carrierSpeed > 6.0 ? 0.04 : 0.0))
      .clamp(0.05, 0.85)
      .toDouble();
  final foulThreshold = input.easeOffTackle
      ? 0.94
      : (input.inOwnBox ? 0.965 : 0.73);
  if (input.successRoll < chance) {
    final cleanChance = (MatchBalance.tackleCleanWinShare +
            (input.tackling - input.dribbling) * 0.25 -
            (input.slide ? 0.18 : 0.0) +
            (input.carrierSpeed > 6.0 ? -0.12 : 0.0))
        .clamp(0.25, 0.92)
        .toDouble();
    if (input.cleanRoll < cleanChance) {
      return const TackleResolution(
        outcome: TackleOutcome.cleanWin,
        chance: 0,
        foulThreshold: 0.78,
        looseVx: 0,
        looseVy: 0,
        looseVz: 0,
      ).copyChance(chance);
    }
    // Выбивание в борьбу: мяч отскакивает в сторону от защитника.
    final angle = input.foulRoll * math.pi * 2;
    final speed = (3.2 + input.tacklerStrength * 3.0 + input.carrierSpeed * 0.25)
        .clamp(3.0, 8.0)
        .toDouble();
    return TackleResolution(
      outcome: TackleOutcome.looseBall,
      chance: chance,
      foulThreshold: foulThreshold,
      looseVx: math.cos(angle) * speed,
      looseVy: math.sin(angle) * speed,
      looseVz: 0.2 + (1.0 - cleanChance) * 0.8,
    );
  }
  if (input.foulRoll > foulThreshold) {
    return TackleResolution(
      outcome: TackleOutcome.foul,
      chance: chance,
      foulThreshold: foulThreshold,
      looseVx: 0,
      looseVy: 0,
      looseVz: 0,
    );
  }
  return TackleResolution(
    outcome: TackleOutcome.miss,
    chance: chance,
    foulThreshold: foulThreshold,
    looseVx: 0,
    looseVy: 0,
    looseVz: 0,
  );
}

/// Высота, на которой игрок может обработать свободный мяч.
bool canControlHeight({
  required double ballZ,
  required bool goalkeeper,
}) {
  if (goalkeeper) return ballZ <= MatchBalance.gkClaimHeight;
  return ballZ <= 2.35;
}

class LooseBallInput {
  const LooseBallInput({
    required this.distance,
    required this.ballZ,
    required this.ballSpeed,
    required this.control,
    required this.composure,
    required this.pressure,
    required this.goalkeeper,
    required this.roll,
    required this.ricochetRoll,
  });

  final double distance;
  final double ballZ;
  final double ballSpeed;
  final double control;
  final double composure;
  final double pressure;
  final bool goalkeeper;
  final double roll;
  final double ricochetRoll;
}

class LooseBallResult {
  const LooseBallResult({
    required this.controlled,
    required this.ricochetVx,
    required this.ricochetVy,
    required this.ricochetVz,
  });

  final bool controlled;
  final double ricochetVx;
  final double ricochetVy;
  final double ricochetVz;
}

/// Проверяет, сможет ли игрок принять свободный мяч с учётом высоты,
/// скорости мяча, давления и первого касания. При неудаче мяч отскакивает
/// (рикошет), а не исчезает.
LooseBallResult resolveLooseBallControl(LooseBallInput input) {
  if (!canControlHeight(ballZ: input.ballZ, goalkeeper: input.goalkeeper)) {
    return const LooseBallResult(
      controlled: false,
      ricochetVx: 0,
      ricochetVy: 0,
      ricochetVz: 0,
    );
  }
  final heightPenalty = input.ballZ > 0.35
      ? (input.ballZ - 0.35).clamp(0.0, 1.0) * 0.12
      : 0.0;
  final speedPenalty = (input.ballSpeed / 28.0).clamp(0.0, 1.0) * 0.18;
  final skill = input.control * 0.55 + input.composure * 0.45;
  final errorChance = (MatchBalance.looseControlBaseError +
          (1.0 - skill) * 0.24 +
          input.pressure * 0.12 +
          heightPenalty +
          speedPenalty)
      .clamp(0.02, 0.62)
      .toDouble();
  if (input.roll >= errorChance) {
    return const LooseBallResult(
      controlled: true,
      ricochetVx: 0,
      ricochetVy: 0,
      ricochetVz: 0,
    );
  }
  final angle = input.ricochetRoll * math.pi * 2;
  final speed = (1.8 + input.ballSpeed * 0.35).clamp(2.0, 7.5).toDouble();
  return LooseBallResult(
    controlled: false,
    ricochetVx: math.cos(angle) * speed,
    ricochetVy: math.sin(angle) * speed,
    ricochetVz: 0.4 + speed * 0.12,
  );
}

/// Исход верховой дуэли: кто выиграл мяч и как он отскочил.
class AerialDuelResult {
  const AerialDuelResult({
    required this.winner,
    required this.margin,
    required this.flickVx,
    required this.flickVy,
    required this.flickVz,
  });

  /// 1 — выиграл первый игрок, -1 — второй, 0 — никто чисто не выиграл.
  final int winner;
  final double margin;
  final double flickVx;
  final double flickVy;
  final double flickVz;
}

/// Верховой дуэль: прыжок + тайминг + heading/strength/jumping.
AerialDuelResult resolveAerialDuel({
  required double headingA,
  required double strengthA,
  required double jumpingA,
  required double timingA,
  required double headingB,
  required double strengthB,
  required double jumpingB,
  required double timingB,
  required double ballVx,
  required double ballVy,
  required double roll,
}) {
  final scoreA = headingA * 0.45 + strengthA * 0.25 + jumpingA * 0.20 + timingA * 0.10;
  final scoreB = headingB * 0.45 + strengthB * 0.25 + jumpingB * 0.20 + timingB * 0.10;
  final margin = scoreA - scoreB;
  final threshold = 0.04 + roll * 0.12;
  if (margin > threshold) {
    return AerialDuelResult(
      winner: 1,
      margin: margin,
      flickVx: ballVx * 0.20 + 1.2,
      flickVy: ballVy * 0.20 + (roll - 0.5) * 3.0,
      flickVz: 1.4,
    );
  }
  if (margin < -threshold) {
    return AerialDuelResult(
      winner: -1,
      margin: -margin,
      flickVx: ballVx * 0.20 - 1.2,
      flickVy: ballVy * 0.20 + (roll - 0.5) * 3.0,
      flickVz: 1.4,
    );
  }
  // Обоюдный контакт — мяч отскакивает в свободную зону.
  return AerialDuelResult(
    winner: 0,
    margin: margin.abs(),
    flickVx: -ballVx * 0.15 + (roll - 0.5) * 4.0,
    flickVy: -ballVy * 0.15 + (0.5 - roll) * 4.0,
    flickVz: 2.2,
  );
}

extension on TackleResolution {
  TackleResolution copyChance(double newChance) => TackleResolution(
    outcome: outcome,
    chance: newChance,
    foulThreshold: foulThreshold,
    looseVx: looseVx,
    looseVy: looseVy,
    looseVz: looseVz,
  );
}
