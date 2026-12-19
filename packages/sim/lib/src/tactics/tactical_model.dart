import 'dart:math';

import 'player_instructions.dart';
import 'player_ratings.dart';
import 'pitch_zones.dart';
import 'tactical_resolver.dart';

/// Контекст расчёта ожидаемого матча.
class MatchContext {
  const MatchContext({this.includeHomeAdvantage = true, this.minute = 0, this.homeScore = 0, this.awayScore = 0});

  final bool includeHomeAdvantage;
  final int minute;
  final int homeScore;
  final int awayScore;
}

/// Итоговый тактический профиль команды для конкретного соперника.
class TacticalProfile {
  const TacticalProfile({
    required this.resolved,
    required this.attack,
    required this.midfield,
    required this.defense,
    required this.goalkeeper,
    required this.overall,
    required this.buildUp,
    required this.pressQuality,
    required this.possessionQuality,
    required this.finishing,
    required this.aerial,
    required this.aerialDefense,
    required this.discipline,
    required this.stamina,
    required this.dribble,
    required this.tackle,
    required this.attackByChannel,
    required this.defenseByChannel,
    required this.corridorShares,
    required this.attackImpact,
    required this.playerAttackRating,
    required this.playerDefenseRating,
    required this.attackLog,
    required this.vulnerabilityLog,
    required this.possessionLogit,
    required this.shotsLog,
    required this.shotQualityLog,
    required this.entriesLog,
    required this.cardRiskLog,
    required this.staminaDrain,
    required this.corridorEdgeLog,
    required this.mentalityIndex,
    required this.pressLevel,
    required this.tempoIndex,
    required this.widthIndex,
    required this.passingIndex,
    required this.lineIndex,
    required this.runsBehindThreat,
    required this.runsBehindCount,
    required this.throughBallsCount,
    required this.manMarkCount,
    required this.pressAggressiveCount,
  });

  final ResolvedTacticalPlan resolved;

  // Базовые силы состава (с учётом пригодности, формы, морали и свежести).
  final double attack;
  final double midfield;
  final double defense;
  final double goalkeeper;
  final double overall;

  final double buildUp;
  final double pressQuality;
  final double possessionQuality;
  final double finishing;
  final double aerial;
  final double aerialDefense;
  final double discipline;
  final double stamina;
  final double dribble;
  final double tackle;

  /// Сила атаки по коридорам [левый, центр, правый].
  final List<double> attackByChannel;
  final List<double> defenseByChannel;

  /// Итоговое распределение атак по коридорам с учётом тактики.
  final List<double> corridorShares;

  /// Доля атакующих действий игрока в общей атаке команды (0..1).
  final Map<String, double> attackImpact;
  final Map<String, double> playerAttackRating;
  final Map<String, double> playerDefenseRating;

  /// Логистические поправки тактики.
  final double attackLog;
  final double vulnerabilityLog;
  final double possessionLogit;
  final double shotsLog;
  final double shotQualityLog;
  final double entriesLog;
  final double cardRiskLog;
  final double staminaDrain;
  final double corridorEdgeLog;

  final double mentalityIndex;
  final double pressLevel;
  final double tempoIndex;
  final double widthIndex;
  final double passingIndex;
  final double lineIndex;
  final double runsBehindThreat;
  final int runsBehindCount;
  final int throughBallsCount;
  final int manMarkCount;
  final int pressAggressiveCount;

  /// Полный множитель ожидаемых голов от тактики атаки и выбора коридоров.
  double get attackMultiplier => exp(attackLog + corridorEdgeLog);

  /// Множитель уязвимости обороны (больше 1 — соперник получает больше шансов).
  double get vulnerabilityMultiplier => exp(vulnerabilityLog);
}

/// Ожидаемые показатели одной команды.
class ExpectedTeamMetrics {
  const ExpectedTeamMetrics({
    required this.xg,
    required this.shots,
    required this.shotsOnTarget,
    required this.possession,
    required this.expectedPossessions,
    required this.finalThirdEntries,
    required this.boxEntries,
    required this.corners,
    required this.fouls,
    required this.yellowCards,
    required this.zoneEntries,
    required this.zoneShots,
    required this.zoneXg,
    required this.corridorShares,
  });

  final double xg;
  final double shots;
  final double shotsOnTarget;

  /// Доля владения 0..1.
  final double possession;
  final double expectedPossessions;
  final double finalThirdEntries;
  final double boxEntries;
  final double corners;
  final double fouls;
  final double yellowCards;

  /// Ожидаемые входы/касания по 15 зонам (id зоны → число).
  final Map<String, double> zoneEntries;

  /// Ожидаемые удары по зонам финальной трети.
  final Map<String, double> zoneShots;

  /// Ожидаемый xG по зонам финальной трети.
  final Map<String, double> zoneXg;

  final List<double> corridorShares;

  double get xgPerShot => shots <= 0 ? 0 : xg / shots;
}

/// Полная ожидаемая картина матча.
class ExpectedMatch {
  const ExpectedMatch({
    required this.home,
    required this.away,
    required this.homeProfile,
    required this.awayProfile,
    required this.homeWinProbability,
    required this.drawProbability,
    required this.awayWinProbability,
    required this.context,
  });

  final ExpectedTeamMetrics home;
  final ExpectedTeamMetrics away;
  final TacticalProfile homeProfile;
  final TacticalProfile awayProfile;
  final double homeWinProbability;
  final double drawProbability;
  final double awayWinProbability;
  final MatchContext context;

  double get totalXg => home.xg + away.xg;

  double get xgDifference => home.xg - away.xg;
}

/// Единая тактическая модель: силы состава, стиль, ожидаемые показатели.
class TacticalModel {
  const TacticalModel._();

  /// Строит профиль команды с учётом тактики и соперника.
  ///
  /// Профиль зависит от соперника (персональная опека, рывки против высокой
  /// линии, навесы против его игры в воздухе), поэтому он всегда считается в паре.
  static TacticalProfile profile(ResolvedTacticalPlan plan, {required ResolvedTacticalPlan opponent}) {
    final ownBase = _buildBase(plan);
    final oppBase = _buildBase(opponent);
    return _finalize(ownBase, oppBase);
  }

  /// Ожидаемая картина матча между двумя разрешёнными составами.
  static ExpectedMatch expected({
    required ResolvedTacticalPlan home,
    required ResolvedTacticalPlan away,
    MatchContext context = const MatchContext(),
    double homeCohesion = 0.5,
    double awayCohesion = 0.5,
  }) {
    final baseHome = _buildBase(home);
    final baseAway = _buildBase(away);
    final homeProfile = _finalize(baseHome, baseAway);
    final awayProfile = _finalize(baseAway, baseHome);

    final homeAdv = context.includeHomeAdvantage ? 1.0 : 0.0;
    // Поздняя стадия матча и счёт меняют риск и давление: отстающая команда
    // раскрывается и создаёт больше моментов, а также чаще владеет мячом.
    final minute = context.minute.clamp(0, 90);
    final urgency = ((minute - 55) / 35.0).clamp(0.0, 1.0).toDouble();
    final scoreDiff = (context.homeScore - context.awayScore).clamp(-3, 3);
    var latePossessionShift = 0.0;
    var lateHomeFactor = 1.0;
    var lateAwayFactor = 1.0;
    if (urgency > 0) {
      if (scoreDiff < 0) {
        final deficit = (-scoreDiff).toDouble().clamp(1.0, 2.0);
        lateHomeFactor += urgency * (0.04 + 0.05 * deficit);
        lateAwayFactor += urgency * 0.02;
        latePossessionShift += urgency * 0.06 * deficit;
      } else if (scoreDiff > 0) {
        final deficit = scoreDiff.toDouble().clamp(1.0, 2.0);
        lateAwayFactor += urgency * (0.04 + 0.05 * deficit);
        lateHomeFactor += urgency * 0.02;
        latePossessionShift -= urgency * 0.06 * deficit;
      } else {
        lateHomeFactor += urgency * 0.02;
        lateAwayFactor += urgency * 0.02;
      }
    }

    final controlDiff =
        (homeProfile.midfield - awayProfile.midfield) +
        0.35 * (homeProfile.buildUp - awayProfile.buildUp) +
        0.25 * (homeProfile.pressQuality - awayProfile.pressQuality) +
        0.15 * (homeProfile.attack - awayProfile.attack) -
        0.15 * (homeProfile.defense - awayProfile.defense);
    final possessionLogit = 0.052 * controlDiff +
        0.14 * homeAdv +
        homeProfile.possessionLogit -
        awayProfile.possessionLogit +
        latePossessionShift;
    final homePossession = _clamp(_logistic(possessionLogit), 0.28, 0.72);
    final awayPossession = 1.0 - homePossession;

    final adj = (homeProfile.overall - awayProfile.overall + 1.6 * homeAdv) * 0.045;
    // Базовые 1.40 / 1.15 воспроизводят домашнее преимущество и суммарную
    // результативность прежнего движка; без него обе команды стартуют с 1.27.
    final homeBase = context.includeHomeAdvantage ? 1.40 : 1.27;
    final awayBase = context.includeHomeAdvantage ? 1.15 : 1.27;
    // Сыгранность состава: ограниченный эффект ±2% к ожидаемым голам
    // (при нейтральном значении 0.5 множитель равен 1.0).
    final homeCohesionFactor = 0.98 + 0.04 * homeCohesion.clamp(0.0, 1.0);
    final awayCohesionFactor = 0.98 + 0.04 * awayCohesion.clamp(0.0, 1.0);
    final homeXg = _clamp(
      homeBase * exp(adj + homeProfile.attackLog + homeProfile.corridorEdgeLog + awayProfile.vulnerabilityLog) * homeCohesionFactor * lateHomeFactor,
      0.12,
      4.20,
    );
    final awayXg = _clamp(
      awayBase * exp(-adj + awayProfile.attackLog + awayProfile.corridorEdgeLog + homeProfile.vulnerabilityLog) * awayCohesionFactor * lateAwayFactor,
      0.12,
      4.20,
    );

    final avgTempo = (homeProfile.tempoIndex + awayProfile.tempoIndex) / 2.0;
    final totalPossessions = 190.0 * (1.0 + 0.05 * avgTempo);

    final homeMetrics = _teamMetrics(
      profile: homeProfile,
      xg: homeXg,
      possession: homePossession,
      totalPossessions: totalPossessions,
    );
    final awayMetrics = _teamMetrics(
      profile: awayProfile,
      xg: awayXg,
      possession: awayPossession,
      totalPossessions: totalPossessions,
    );

    final probabilities = _resultProbabilities(homeXg, awayXg);

    return ExpectedMatch(
      home: homeMetrics,
      away: awayMetrics,
      homeProfile: homeProfile,
      awayProfile: awayProfile,
      homeWinProbability: probabilities.$1,
      drawProbability: probabilities.$2,
      awayWinProbability: probabilities.$3,
      context: context,
    );
  }
}

// ---------------------------------------------------------------------------
// Внутренние расчёты профиля
// ---------------------------------------------------------------------------

class _BaseProfile {
  _BaseProfile({
    required this.resolved,
    required this.attack,
    required this.midfield,
    required this.defense,
    required this.goalkeeper,
    required this.overall,
    required this.buildUp,
    required this.pressQuality,
    required this.possessionQuality,
    required this.finishing,
    required this.aerial,
    required this.aerialDefense,
    required this.discipline,
    required this.stamina,
    required this.dribble,
    required this.tackle,
    required this.attackByChannel,
    required this.defenseByChannel,
    required this.baseShare,
    required this.attackImpact,
    required this.playerAttackRating,
    required this.playerDefenseRating,
    required this.runsBehindThreat,
    required this.pressLevel,
    required this.lineIndex,
  });

  final ResolvedTacticalPlan resolved;
  final double attack;
  final double midfield;
  final double defense;
  final double goalkeeper;
  final double overall;
  final double buildUp;
  final double pressQuality;
  final double possessionQuality;
  final double finishing;
  final double aerial;
  final double aerialDefense;
  final double discipline;
  final double stamina;
  final double dribble;
  final double tackle;
  final List<double> attackByChannel;
  final List<double> defenseByChannel;
  final List<double> baseShare;
  final Map<String, double> attackImpact;
  final Map<String, double> playerAttackRating;
  final Map<String, double> playerDefenseRating;
  final double runsBehindThreat;
  final double pressLevel;
  final double lineIndex;
}

_BaseProfile _buildBase(ResolvedTacticalPlan plan) {
  final slots = plan.slots;

  double blendedAttack(ResolvedSlot s) => (0.65 * attackRating(s.player) + 0.35 * creationRating(s.player)) * s.effectiveness;
  double defenceBlend(ResolvedSlot s) => (0.75 * defenseRating(s.player) + 0.25 * pressRating(s.player)) * s.effectiveness;

  final attackWeightsByChannel = _channelWeights(plan, _attackInv);
  final defenseWeightsByChannel = _channelWeights(plan, _defenseInv);
  final attackSum = attackWeightsByChannel.fold<double>(0, (a, b) => a + b);
  final defenseSum = defenseWeightsByChannel.fold<double>(0, (a, b) => a + b);

  final baseShare = attackSum <= 0
      ? const <double>[1 / 3, 1 / 3, 1 / 3]
      : [for (final w in attackWeightsByChannel) w / attackSum];
  final defShare = defenseSum <= 0
      ? const <double>[1 / 3, 1 / 3, 1 / 3]
      : [for (final w in defenseWeightsByChannel) w / defenseSum];

  final rawAttackByChannel = <double>[];
  final rawDefenseByChannel = <double>[];
  for (var corridor = 0; corridor < 3; corridor++) {
    rawAttackByChannel.add(_channelAverage(plan, corridor, _attackInv, blendedAttack, fallback: 50));
    rawDefenseByChannel.add(_channelAverage(plan, corridor, _defenseInv, defenceBlend, fallback: 50));
  }

  final attack = _dot(baseShare, rawAttackByChannel);
  final defense = _dot(defShare, rawDefenseByChannel);

  // Если в коридоре не было атакующих весов, подставляем общую силу атаки.
  final attackByChannel = [for (final v in rawAttackByChannel) v <= 0 ? attack : v];
  final defenseByChannel = [for (final v in rawDefenseByChannel) v <= 0 ? defense : v];

  final buildUp = _weightedAvg(slots, _buildUpInv, (s) => buildUpRating(s.player) * s.effectiveness);
  final possessionQuality = _weightedAvg(slots, _possessionInv, (s) => possessionRating(s.player) * s.effectiveness);
  final pressQuality = _weightedAvg(slots, _pressInv, (s) => pressRating(s.player) * s.effectiveness);
  final finishing = _weightedAvg(slots, _attackInv, (s) => finishingRating(s.player) * s.effectiveness);
  final aerial = _weightedAvg(slots, _aerialInv, (s) => aerialRating(s.player) * s.effectiveness);
  final aerialDefense = _weightedAvg(slots, _aerialInv, (s) => aerialRating(s.player) * s.effectiveness);
  final discipline = _weightedAvg(
    slots,
    (slot) => _defenseInv(slot) + 0.4 * _pressInv(slot) + (slot == 'GK' ? 0.0 : 0.2),
    (s) => disciplineRating(s.player) * s.effectiveness,
  );
  final stamina = _weightedAvg(
    slots,
    (slot) => slot == 'GK' ? 0.0 : 1.0,
    (s) => staminaRating(s.player) * s.effectiveness,
  );
  final dribble = _weightedAvg(slots, _attackInv, (s) => dribbleRating(s.player) * s.effectiveness);
  final tackle = _weightedAvg(slots, _defenseInv, (s) => tackleRating(s.player) * s.effectiveness);

  final midfield = 0.48 * possessionQuality + 0.32 * buildUp + 0.20 * pressQuality;
  final gkSlot = slots.where((s) => s.slot == 'GK').toList();
  final goalkeeper = gkSlot.isEmpty ? 55.0 : goalkeeperRating(gkSlot.first.player) * gkSlot.first.effectiveness;
  final overall = 0.30 * attack + 0.30 * midfield + 0.25 * defense + 0.15 * goalkeeper;

  // Вклад каждого игрока в атаку — для персональной опеки и разбора.
  final impactRaw = <String, double>{};
  final playerAttackRating = <String, double>{};
  final playerDefenseRating = <String, double>{};
  var impactTotal = 0.0;
  for (final slot in slots) {
    final atk = blendedAttack(slot);
    playerAttackRating[slot.player.id] = atk;
    playerDefenseRating[slot.player.id] = defenceBlend(slot);
    final weight = _attackInv(slot.slot) * max(1.0, atk);
    impactRaw[slot.player.id] = weight;
    impactTotal += weight;
  }
  final attackImpact = <String, double>{
    for (final entry in impactRaw.entries) entry.key: impactTotal <= 0 ? 0.0 : entry.value / impactTotal,
  };

  var pressAggCount = 0;
  var runsCount = 0;
  var throughCount = 0;
  double fastestForward = 0;
  for (final slot in slots) {
    for (final instruction in slot.instructions) {
      if (instruction.type.key == 'pressAggressive') pressAggCount++;
      if (instruction.type.key == 'runsBehind') runsCount++;
      if (instruction.type.key == 'throughBalls') throughCount++;
    }
    if (slot.slot == 'ST' || slot.slot == 'LW' || slot.slot == 'RW' || slot.slot == 'AM') {
      final pace = (attr(slot.player, 'pace') + attr(slot.player, 'acceleration')) / 2.0;
      if (pace > fastestForward) fastestForward = pace;
    }
  }
  final paceThreat = _clamp((fastestForward - 65.0) / 25.0, 0.0, 1.0) * 0.35;
  final runsThreat = _clamp(runsCount * 0.18 + throughCount * 0.08 + paceThreat, 0.0, 1.0);
  final pressLevel = _clamp((plan.plan.pressing - 1) + 0.22 * pressAggCount, -1.0, 1.6);
  final lineIndex = (plan.plan.defensiveLine - 1).toDouble();

  return _BaseProfile(
    resolved: plan,
    attack: attack,
    midfield: midfield,
    defense: defense,
    goalkeeper: goalkeeper,
    overall: overall,
    buildUp: buildUp,
    pressQuality: pressQuality,
    possessionQuality: possessionQuality,
    finishing: finishing,
    aerial: aerial,
    aerialDefense: aerialDefense,
    discipline: discipline,
    stamina: stamina,
    dribble: dribble,
    tackle: tackle,
    attackByChannel: attackByChannel,
    defenseByChannel: defenseByChannel,
    baseShare: baseShare,
    attackImpact: attackImpact,
    playerAttackRating: playerAttackRating,
    playerDefenseRating: playerDefenseRating,
    runsBehindThreat: runsThreat,
    pressLevel: pressLevel,
    lineIndex: lineIndex,
  );
}


TacticalProfile _finalize(_BaseProfile base, _BaseProfile opp) {
  final plan = base.resolved.plan;
  final formation = base.resolved.formation;

  final mIdx = switch (plan.mentality) {
    'defensive' => -2.0,
    'cautious' => -1.0,
    'positive' => 1.0,
    'attacking' => 2.0,
    _ => 0.0,
  };
  final p = (plan.pressing - 1).toDouble();
  final t = (plan.tempo - 1).toDouble();
  final w = (plan.width - 1).toDouble();
  final s = (plan.passingStyle - 1).toDouble();
  final l = (plan.defensiveLine - 1).toDouble();

  var attackLog = 0.055 * mIdx;
  var vulnerabilityLog = 0.035 * mIdx;
  var possessionLogit = 0.0;
  var shotsLog = 0.0;
  var shotQualityLog = 0.0;
  var entriesLog = 0.0;
  var cardRiskLog = 0.0;
  var leftLog = 0.0;
  var centerLog = 0.0;
  var rightLog = 0.0;

  var pressAggCount = 0;
  var runsCount = 0;
  var throughCount = 0;
  var crossCount = 0;
  var dribbleCount = 0;
  var manMarkCount = 0;
  var gkLong = 0;
  var gkShort = 0;

  // Прессинг: заметный эффект 4–8% на xG за шаг, но с ценой в уязвимости.
  final pEff = _clamp(p + 0.22 * _countInstructions(base.resolved, 'pressAggressive'), -1.0, 1.6);
  final pressQFactor = _clamp((base.pressQuality - 60.0) / 25.0, -0.8, 1.0);
  attackLog += 0.052 * pEff + 0.016 * pEff * pressQFactor;
  vulnerabilityLog += 0.036 * pEff;
  possessionLogit += 0.11 * pEff;
  entriesLog += 0.06 * pEff;
  cardRiskLog += 0.09 * pEff;

  // Темп.
  attackLog += 0.055 * t;
  vulnerabilityLog += 0.032 * t;
  possessionLogit -= 0.08 * t;
  shotsLog += 0.10 * t;
  entriesLog += 0.06 * t;

  // Ширина.
  leftLog += 0.28 * w;
  rightLog += 0.28 * w;
  centerLog -= 0.20 * w;
  attackLog += 0.022 * w;
  vulnerabilityLog += 0.006 * w;
  possessionLogit -= 0.025 * w;

  // Стиль паса.
  attackLog += 0.046 * s;
  vulnerabilityLog += 0.024 * s;
  possessionLogit -= 0.10 * s;
  shotsLog += 0.05 * s;
  entriesLog += 0.03 * s;
  final oppPress = opp.pressLevel;
  if (s > 0) attackLog += 0.025 * s * max(0.0, oppPress);
  if (s < 0) attackLog -= 0.022 * (-s) * max(0.0, oppPress);

  // Линия обороны.
  attackLog += 0.045 * l;
  vulnerabilityLog += 0.026 * l + 0.055 * l * opp.runsBehindThreat;
  possessionLogit += 0.05 * l;
  entriesLog += 0.05 * l;

  // Акцент атаки: фланги/центр дают 3–5% к xG, «сбалансированный» —
  // компактнее и надёжнее в possession, поэтому нет строго доминируемого рычага.
  switch (plan.attackFocus) {
    case 'left':
      leftLog += 0.45;
      centerLog -= 0.05;
      rightLog -= 0.25;
      attackLog += 0.052;
      vulnerabilityLog += 0.010;
      possessionLogit -= 0.02;
      break;
    case 'right':
      rightLog += 0.45;
      centerLog -= 0.05;
      leftLog -= 0.25;
      attackLog += 0.052;
      vulnerabilityLog += 0.010;
      possessionLogit -= 0.02;
      break;
    case 'center':
      centerLog += 0.45;
      leftLog -= 0.12;
      rightLog -= 0.12;
      attackLog += 0.046;
      vulnerabilityLog += 0.006;
      break;
    default:
      attackLog += 0.018;
      vulnerabilityLog -= 0.010;
      possessionLogit += 0.02;
      break;
  }

  // Индивидуальные указания.
  for (final slot in base.resolved.slots) {
    final side = sideForSlot(formation, slot.index);
    for (final instruction in slot.instructions) {
      switch (instruction.type) {
        case IndividualInstruction.stayWide:
          if (side < 0) {
            leftLog += 0.16;
          } else if (side > 0) {
            rightLog += 0.16;
          } else {
            leftLog += 0.06;
            rightLog += 0.06;
          }
          centerLog -= 0.05;
          entriesLog += 0.01;
          break;
        case IndividualInstruction.cutInside:
          centerLog += 0.16;
          if (side < 0) {
            leftLog -= 0.10;
          } else if (side > 0) {
            rightLog -= 0.10;
          }
          attackLog += 0.006;
          vulnerabilityLog += 0.006;
          break;
        case IndividualInstruction.runsBehind:
          runsCount++;
          attackLog += 0.010;
          possessionLogit -= 0.035;
          entriesLog += 0.02;
          break;
        case IndividualInstruction.dropDeep:
          attackLog -= 0.018;
          vulnerabilityLog -= 0.025;
          possessionLogit += 0.035;
          entriesLog -= 0.01;
          break;
        case IndividualInstruction.holdPosition:
          attackLog -= 0.012;
          vulnerabilityLog -= 0.022;
          break;
        case IndividualInstruction.manMark:
          final targetId = instruction.targetPlayerId;
          if (targetId == null) break;
          final impact = opp.attackImpact[targetId] ?? 0.0;
          if (impact <= 0) break;
          final markerDef = base.playerDefenseRating[slot.player.id] ?? 60.0;
          final targetAtk = opp.playerAttackRating[targetId] ?? 65.0;
          final suppression = _clamp(0.25 + (markerDef - targetAtk) / 100.0 * 0.6, 0.15, 0.80);
          vulnerabilityLog -= 0.32 * impact * suppression;
          attackLog -= 0.006;
          cardRiskLog += 0.05;
          manMarkCount++;
          break;
        case IndividualInstruction.pressAggressive:
          pressAggCount++;
          cardRiskLog += 0.10;
          break;
        case IndividualInstruction.shootMore:
          attackLog += 0.055;
          shotsLog += 0.18;
          shotQualityLog -= 0.12;
          possessionLogit -= 0.025;
          break;
        case IndividualInstruction.crossMore:
          crossCount++;
          leftLog += 0.05;
          rightLog += 0.05;
          centerLog -= 0.025;
          shotsLog += 0.05;
          entriesLog += 0.03;
          possessionLogit -= 0.025;
          break;
        case IndividualInstruction.throughBalls:
          throughCount++;
          attackLog += 0.014;
          possessionLogit -= 0.035;
          entriesLog += 0.03;
          break;
        case IndividualInstruction.dribbleMore:
          dribbleCount++;
          attackLog += 0.008;
          possessionLogit -= 0.030;
          break;
        case IndividualInstruction.easeOffTackle:
          vulnerabilityLog += 0.022;
          cardRiskLog -= 0.22;
          break;
        case IndividualInstruction.gkDistribution:
          if (instruction.value == 'long') {
            gkLong++;
          } else {
            gkShort++;
          }
          break;
      }
    }
  }

  // Рывки в глубину и разрезающие передачи против высокой линии.
  final oppLine = max(0.0, opp.lineIndex);
  attackLog += 0.022 * runsCount * oppLine;
  attackLog += 0.012 * throughCount * oppLine;

  // Навесы: зависят от перевеса в воздухе.
  final aerialEdge = _clamp((base.aerial - opp.aerialDefense) / 30.0, -1.0, 1.0);
  attackLog += 0.025 * crossCount * aerialEdge + 0.005 * crossCount;

  // Обыгрыш: зависит от качества дриблёров против отбора соперника.
  final dribbleEdge = _clamp((base.dribble - opp.tackle) / 30.0, -1.0, 1.0);
  attackLog += 0.018 * dribbleCount * dribbleEdge;

  // Ввод вратаря.
  if (gkLong > 0) {
    for (var i = 0; i < gkLong; i++) {
      possessionLogit -= 0.06;
      attackLog += 0.020 * _clamp(oppPress, 0.0, 1.5) - 0.008 * max(0.0, -oppPress);
    }
  }
  if (gkShort > 0) {
    for (var i = 0; i < gkShort; i++) {
      possessionLogit += 0.04;
      attackLog -= 0.015 * max(0.0, oppPress);
    }
  }

  // Итоговое распределение атак по коридорам.
  final logWeights = <double>[
    log(max(1e-6, base.baseShare[0])) + leftLog,
    log(max(1e-6, base.baseShare[1])) + centerLog,
    log(max(1e-6, base.baseShare[2])) + rightLog,
  ];
  final maxLog = max(logWeights[0], max(logWeights[1], logWeights[2]));
  final exps = [for (final v in logWeights) exp(v - maxLog)];
  final expSum = exps[0] + exps[1] + exps[2];
  final shares = [for (final v in exps) v / expSum];

  // Выигрыш от переноса атак в коридор, где у соперника слабее оборона.
  var shiftedEdge = 0.0;
  var baselineEdge = 0.0;
  for (var c = 0; c < 3; c++) {
    final edge = base.attackByChannel[c] - opp.defenseByChannel[c];
    shiftedEdge += shares[c] * edge;
    baselineEdge += base.baseShare[c] * edge;
  }
  final corridorEdgeLog = _clamp(0.010 * (shiftedEdge - baselineEdge), -0.10, 0.10);

  final staminaDrain = 1.0 +
      0.14 * max(0.0, pEff) +
      0.06 * min(0.0, pEff) +
      0.07 * max(0.0, t);

  return TacticalProfile(
    resolved: base.resolved,
    attack: base.attack,
    midfield: base.midfield,
    defense: base.defense,
    goalkeeper: base.goalkeeper,
    overall: base.overall,
    buildUp: base.buildUp,
    pressQuality: base.pressQuality,
    possessionQuality: base.possessionQuality,
    finishing: base.finishing,
    aerial: base.aerial,
    aerialDefense: base.aerialDefense,
    discipline: base.discipline,
    stamina: base.stamina,
    dribble: base.dribble,
    tackle: base.tackle,
    attackByChannel: base.attackByChannel,
    defenseByChannel: base.defenseByChannel,
    corridorShares: shares,
    attackImpact: base.attackImpact,
    playerAttackRating: base.playerAttackRating,
    playerDefenseRating: base.playerDefenseRating,
    attackLog: attackLog,
    vulnerabilityLog: vulnerabilityLog,
    possessionLogit: possessionLogit,
    shotsLog: shotsLog,
    shotQualityLog: shotQualityLog,
    entriesLog: entriesLog,
    cardRiskLog: cardRiskLog,
    staminaDrain: staminaDrain,
    corridorEdgeLog: corridorEdgeLog,
    mentalityIndex: mIdx,
    pressLevel: pEff,
    tempoIndex: t,
    widthIndex: w,
    passingIndex: s,
    lineIndex: l,
    runsBehindThreat: base.runsBehindThreat,
    runsBehindCount: runsCount,
    throughBallsCount: throughCount,
    manMarkCount: manMarkCount,
    pressAggressiveCount: pressAggCount,
  );
}

ExpectedTeamMetrics _teamMetrics({
  required TacticalProfile profile,
  required double xg,
  required double possession,
  required double totalPossessions,
}) {
  final expectedPossessions = totalPossessions * possession;
  final shots = _clamp((xg * 7.2 + 2.4) * exp(profile.shotsLog), 3.0, 30.0);
  final shotsOnTarget = shots * _clamp(0.34 + 0.002 * (profile.finishing - 65.0) + 0.05 * profile.shotQualityLog, 0.22, 0.58);
  final finalThirdEntries = _clamp(
    expectedPossessions * 0.33 * exp(profile.entriesLog + 0.004 * (profile.attack - 70.0)),
    4.0,
    85.0,
  );
  final boxEntries = finalThirdEntries * 0.39;
  final corners = shots * 0.33;
  final fouls = _clamp(
    10.5 *
        exp(
          0.10 * max(0.0, profile.pressLevel) -
              0.08 * max(0.0, -profile.pressLevel) -
              0.14 * (profile.discipline - 65.0) / 25.0 +
              0.04 * max(0.0, profile.tempoIndex),
        ),
    4.0,
    22.0,
  );
  final yellowCards = _clamp(
    1.55 *
        exp(
          profile.cardRiskLog +
              0.10 * profile.pressLevel +
              0.04 * max(0.0, profile.tempoIndex) +
              0.12 * (65.0 - profile.discipline) / 25.0,
        ),
    0.30,
    4.50,
  );

  final shares = profile.corridorShares;
  final channelFractions = <double>[
    shares[0] * leftFlankSplit[0],
    shares[0] * leftFlankSplit[1],
    shares[1],
    shares[2] * rightFlankSplit[0],
    shares[2] * rightFlankSplit[1],
  ];

  final zoneEntries = <String, double>{};
  final zoneShots = <String, double>{};
  final zoneXg = <String, double>{};
  final thirdTotals = <PitchThird, double>{
    PitchThird.defensive: expectedPossessions * 0.34,
    PitchThird.middle: expectedPossessions * 0.38,
    PitchThird.finalThird: finalThirdEntries,
  };
  for (final third in pitchThirds) {
    for (var i = 0; i < pitchChannels.length; i++) {
      final zone = PitchZone(third, pitchChannels[i]);
      zoneEntries[zone.id] = thirdTotals[third]! * channelFractions[i];
    }
  }

  // Удары и xG — только из зон финальной трети.
  const shotPropensity = <double>[0.55, 1.00, 1.60, 1.00, 0.55];
  const xgQuality = <double>[0.78, 1.05, 1.35, 1.05, 0.78];
  final shotWeights = [for (var i = 0; i < 5; i++) channelFractions[i] * shotPropensity[i]];
  final xgWeights = [for (var i = 0; i < 5; i++) channelFractions[i] * xgQuality[i]];
  final shotSum = shotWeights.fold<double>(0, (a, b) => a + b);
  final xgSum = xgWeights.fold<double>(0, (a, b) => a + b);
  for (var i = 0; i < 5; i++) {
    final zone = PitchZone(PitchThird.finalThird, pitchChannels[i]);
    zoneShots[zone.id] = shotSum <= 0 ? 0 : shots * shotWeights[i] / shotSum;
    zoneXg[zone.id] = xgSum <= 0 ? 0 : xg * xgWeights[i] / xgSum;
  }

  return ExpectedTeamMetrics(
    xg: xg,
    shots: shots,
    shotsOnTarget: shotsOnTarget,
    possession: possession,
    expectedPossessions: expectedPossessions,
    finalThirdEntries: finalThirdEntries,
    boxEntries: boxEntries,
    corners: corners,
    fouls: fouls,
    yellowCards: yellowCards,
    zoneEntries: Map<String, double>.unmodifiable(zoneEntries),
    zoneShots: Map<String, double>.unmodifiable(zoneShots),
    zoneXg: Map<String, double>.unmodifiable(zoneXg),
    corridorShares: List<double>.unmodifiable(profile.corridorShares),
  );
}

(double, double, double) _resultProbabilities(double homeXg, double awayXg) {
  const maxGoals = 12;
  final homePmf = [for (var k = 0; k <= maxGoals; k++) _poissonPmf(k, homeXg)];
  final awayPmf = [for (var k = 0; k <= maxGoals; k++) _poissonPmf(k, awayXg)];
  var homeWin = 0.0;
  var draw = 0.0;
  var awayWin = 0.0;
  for (var h = 0; h <= maxGoals; h++) {
    for (var a = 0; a <= maxGoals; a++) {
      final p = homePmf[h] * awayPmf[a];
      if (h > a) {
        homeWin += p;
      } else if (h == a) {
        draw += p;
      } else {
        awayWin += p;
      }
    }
  }
  final total = homeWin + draw + awayWin;
  if (total <= 0) return (0, 1, 0);
  return (homeWin / total, draw / total, awayWin / total);
}

double _poissonPmf(int k, double lambda) => exp(-lambda) * pow(lambda, k) / _factorial(k);

double _factorial(int n) {
  var result = 1.0;
  for (var i = 2; i <= n; i++) {
    result *= i;
  }
  return result;
}

// ---------------------------------------------------------------------------
// Вспомогательные функции весов и коридоров
// ---------------------------------------------------------------------------

double _attackInv(String slot) => switch (slot) {
      'GK' => 0.0,
      'CB' => 0.12,
      'LB' || 'RB' => 0.42,
      'DM' => 0.28,
      'CM' => 0.55,
      'AM' => 0.80,
      'LM' || 'RM' => 0.70,
      'LW' || 'RW' => 0.92,
      'ST' => 1.00,
      _ => 0.40,
    };

double _defenseInv(String slot) => switch (slot) {
      'GK' => 0.0,
      'CB' => 1.00,
      'LB' || 'RB' => 0.85,
      'DM' => 0.85,
      'CM' => 0.55,
      'AM' => 0.25,
      'LM' || 'RM' => 0.50,
      'LW' || 'RW' => 0.25,
      'ST' => 0.12,
      _ => 0.40,
    };

double _pressInv(String slot) => switch (slot) {
      'GK' => 0.05,
      'CB' => 0.28,
      'LB' || 'RB' => 0.45,
      'DM' => 0.55,
      'CM' => 0.65,
      'AM' => 0.75,
      'LM' || 'RM' => 0.70,
      'LW' || 'RW' => 0.65,
      'ST' => 0.82,
      _ => 0.50,
    };

double _buildUpInv(String slot) => switch (slot) {
      'GK' => 0.55,
      'CB' => 0.80,
      'LB' || 'RB' => 0.70,
      'DM' => 0.85,
      'CM' => 0.72,
      'AM' => 0.45,
      'LM' || 'RM' => 0.40,
      'LW' || 'RW' => 0.30,
      'ST' => 0.20,
      _ => 0.40,
    };

double _possessionInv(String slot) => switch (slot) {
      'GK' => 0.35,
      'CB' => 0.75,
      'LB' || 'RB' => 0.65,
      'DM' => 0.85,
      'CM' => 0.80,
      'AM' => 0.55,
      'LM' || 'RM' => 0.50,
      'LW' || 'RW' => 0.35,
      'ST' => 0.20,
      _ => 0.40,
    };

double _aerialInv(String slot) => switch (slot) {
      'GK' => 0.05,
      'CB' => 1.00,
      'LB' || 'RB' => 0.60,
      'DM' => 0.60,
      'CM' => 0.30,
      'AM' => 0.15,
      'LM' || 'RM' => 0.25,
      'LW' || 'RW' => 0.25,
      'ST' => 0.85,
      _ => 0.30,
    };

List<double> _channelWeights(ResolvedTacticalPlan plan, double Function(String) weightOf) {
  final result = <double>[0.0, 0.0, 0.0];
  for (final slot in plan.slots) {
    final corridor = corridorForSlot(plan.formation, slot.index) ?? 1;
    result[corridor] += weightOf(slot.slot);
  }
  return result;
}

double _channelAverage(
  ResolvedTacticalPlan plan,
  int corridor,
  double Function(String) weightOf,
  double Function(ResolvedSlot) ratingOf, {
  required double fallback,
}) {
  var total = 0.0;
  var weightSum = 0.0;
  for (final slot in plan.slots) {
    if ((corridorForSlot(plan.formation, slot.index) ?? 1) != corridor) continue;
    final weight = weightOf(slot.slot);
    if (weight <= 0) continue;
    total += weight * ratingOf(slot);
    weightSum += weight;
  }
  return weightSum <= 0 ? fallback : total / weightSum;
}

double _weightedAvg(
  List<ResolvedSlot> slots,
  double Function(String slot) weightOf,
  double Function(ResolvedSlot slot) ratingOf,
) {
  var total = 0.0;
  var weightSum = 0.0;
  for (final slot in slots) {
    final weight = weightOf(slot.slot);
    if (weight <= 0) continue;
    total += weight * ratingOf(slot);
    weightSum += weight;
  }
  return weightSum <= 0 ? 50.0 : total / weightSum;
}

double _dot(List<double> a, List<double> b) {
  var sum = 0.0;
  for (var i = 0; i < a.length && i < b.length; i++) {
    sum += a[i] * b[i];
  }
  return sum;
}

int _countInstructions(ResolvedTacticalPlan plan, String key) {
  var count = 0;
  for (final slot in plan.slots) {
    for (final instruction in slot.instructions) {
      if (instruction.type.key == key) count++;
    }
  }
  return count;
}

double _logistic(double x) => 1.0 / (1.0 + exp(-x));

double _clamp(double value, double low, double high) => value < low ? low : (value > high ? high : value);
