import 'dart:math';

import '../engine/club_strategy_engine.dart';
import '../models/attribute_defs.dart';
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/player.dart';
import '../tactics/opponent_plan.dart';
import '../tactics/pitch_zones.dart';
import '../tactics/player_instructions.dart';
import '../tactics/player_ratings.dart';
import '../tactics/tactical_model.dart';
import '../tactics/tactical_plan.dart';
import '../tactics/tactical_resolver.dart';
import 'metric_format.dart';

/// Ожидания экрана подготовки к матчу, которые сохраняются в отчёте и
/// сравниваются с фактом в послематчевом разборе.
class PreMatchExpectation {
  const PreMatchExpectation({
    required this.fixtureId,
    required this.userExpectedXg,
    required this.opponentExpectedXg,
    required this.userWinProbability,
    required this.userPossession,
    required this.userShots,
    required this.userFinalThirdEntries,
    required this.userFormation,
    required this.opponentFormation,
    this.planModified = false,
  });

  factory PreMatchExpectation.fromAnalysis(
    PreMatchAnalysis analysis, {
    bool planModified = false,
  }) {
    final user = analysis.userExpected;
    return PreMatchExpectation(
      fixtureId: analysis.fixtureId,
      userExpectedXg: user.xg,
      opponentExpectedXg: analysis.opponentExpected.xg,
      userWinProbability: analysis.userWinProbability,
      userPossession: user.possession,
      userShots: user.shots,
      userFinalThirdEntries: user.finalThirdEntries,
      userFormation: analysis.userResolved.formation,
      opponentFormation: analysis.opponentResolved.formation,
      planModified: planModified,
    );
  }

  final String fixtureId;
  final double userExpectedXg;
  final double opponentExpectedXg;
  final double userWinProbability;
  final double userPossession;
  final double userShots;
  final double userFinalThirdEntries;
  final String userFormation;
  final String opponentFormation;
  final bool planModified;

  Map<String, dynamic> toJson() => {
        'fixtureId': fixtureId,
        'userExpectedXg': userExpectedXg,
        'opponentExpectedXg': opponentExpectedXg,
        'userWinProbability': userWinProbability,
        'userPossession': userPossession,
        'userShots': userShots,
        'userFinalThirdEntries': userFinalThirdEntries,
        'userFormation': userFormation,
        'opponentFormation': opponentFormation,
        'planModified': planModified,
      };

  factory PreMatchExpectation.fromJson(Map<String, dynamic> json) {
    double readDouble(String key) => (json[key] as num?)?.toDouble() ?? 0;
    return PreMatchExpectation(
      fixtureId: json['fixtureId'] as String? ?? '',
      userExpectedXg: readDouble('userExpectedXg'),
      opponentExpectedXg: readDouble('opponentExpectedXg'),
      userWinProbability: readDouble('userWinProbability'),
      userPossession: readDouble('userPossession'),
      userShots: readDouble('userShots'),
      userFinalThirdEntries: readDouble('userFinalThirdEntries'),
      userFormation: json['userFormation'] as String? ?? '',
      opponentFormation: json['opponentFormation'] as String? ?? '',
      planModified: json['planModified'] == true,
    );
  }
}

/// Характер вывода предматчевого анализа.
enum FindingKind { strength, weakness, neutral }

/// Область, к которой относится вывод.
enum FindingArea { overall, attack, midfield, defense, buildUp, aerial, duel }

/// Один вывод предматчевого анализа с доказательством.
class AnalysisFinding {
  const AnalysisFinding({
    required this.id,
    required this.kind,
    required this.area,
    required this.title,
    required this.detail,
    required this.evidence,
    required this.impact,
    this.confidence = 0.78,
  });

  final String id;
  final FindingKind kind;
  final FindingArea area;
  final String title;
  final String detail;
  final String evidence;

  /// 0..1 — насколько вывод важен для матча.
  final double impact;
  final double confidence;
}

/// Дуэль «наш игрок против их игрока».
class PlayerDuel {
  const PlayerDuel({
    required this.id,
    required this.userPlayerId,
    required this.userPlayerName,
    required this.userSlot,
    required this.opponentPlayerId,
    required this.opponentPlayerName,
    required this.opponentSlot,
    required this.corridor,
    required this.userRating,
    required this.opponentRating,
    required this.edge,
    required this.verdict,
    required this.confidence,
  });

  final String id;
  final String userPlayerId;
  final String userPlayerName;
  final String userSlot;
  final String opponentPlayerId;
  final String opponentPlayerName;
  final String opponentSlot;
  final int corridor;

  /// Сила нашей атаки и их обороны в этой дуэли (0..100).
  final double userRating;
  final double opponentRating;

  /// Разница userRating − opponentRating в пунктах рейтинга.
  final double edge;
  final String verdict;
  final double confidence;

  String get corridorLabel => switch (corridor) {
        0 => 'левый коридор',
        2 => 'правый коридор',
        _ => 'центр',
      };
}

/// Рекомендация предматчевого плана с проверенным моделью эффектом.
class PlanRecommendation {
  const PlanRecommendation({
    required this.id,
    required this.group,
    required this.title,
    required this.rationale,
    required this.changes,
    required this.plan,
    required this.deltaXgDiff,
    required this.deltaUserXg,
    required this.deltaOpponentXg,
    required this.deltaPossession,
    required this.risk,
    required this.confidence,
    required this.userXg,
    required this.opponentXg,
    required this.userPossession,
    this.deltaWinProbability = 0,
  });

  final String id;

  /// Группа рычага: mentality, pressing, formation, individual и т. п.
  final String group;
  final String title;
  final String rationale;

  /// Человекочитаемые отличия от текущего плана.
  final List<String> changes;

  /// Итоговый план, готовый к применению.
  final TacticalPlan plan;

  /// Изменение разницы ожидаемых голов (наш xG − их xG).
  final double deltaXgDiff;
  final double deltaUserXg;
  final double deltaOpponentXg;
  final double deltaPossession;
  final double risk;
  final double confidence;
  final double userXg;
  final double opponentXg;
  final double userPossession;

  /// Изменение вероятности победы пользователя (доля 0..1).
  final double deltaWinProbability;

  String get confidenceLabel => confidence >= 0.78
      ? 'высокая'
      : confidence >= 0.68
          ? 'средняя'
          : 'небольшая';

  String get riskLabel => risk <= 0.2
      ? 'низкий'
      : risk <= 0.55
          ? 'средний'
          : 'высокий';
}

/// Полный предматчевый отчёт.
class PreMatchAnalysis {
  const PreMatchAnalysis({
    required this.fixtureId,
    required this.userClubId,
    required this.opponentClubId,
    required this.userIsHome,
    required this.userResolved,
    required this.opponentResolved,
    required this.expected,
    required this.findings,
    required this.duels,
    required this.recommendations,
    required this.opponentSetupLabel,
    this.opponentManagerLine = '',
    this.fatigueWarnings = const [],
  });

  final String fixtureId;
  final String userClubId;
  final String opponentClubId;
  final bool userIsHome;
  final ResolvedTacticalPlan userResolved;
  final ResolvedTacticalPlan opponentResolved;
  final ExpectedMatch expected;
  final List<AnalysisFinding> findings;
  final List<PlayerDuel> duels;
  final List<PlanRecommendation> recommendations;
  final String opponentSetupLabel;

  /// Строка о тренере, стиле, схеме и стаже соперника.
  final String opponentManagerLine;

  /// Предупреждения об уставших игроках стартового состава (до матча).
  final List<String> fatigueWarnings;

  ExpectedTeamMetrics get userExpected => userIsHome ? expected.home : expected.away;
  ExpectedTeamMetrics get opponentExpected => userIsHome ? expected.away : expected.home;
  TacticalProfile get userProfile => userIsHome ? expected.homeProfile : expected.awayProfile;
  TacticalProfile get opponentProfile => userIsHome ? expected.awayProfile : expected.homeProfile;

  double get userWinProbability => userIsHome ? expected.homeWinProbability : expected.awayWinProbability;
  double get drawProbability => expected.drawProbability;
  double get opponentWinProbability => userIsHome ? expected.awayWinProbability : expected.homeWinProbability;

  /// Состав соперника вероятный: возможна ротация, поэтому фиктивной
  /// «уверенности в процентах» здесь нет.
  String get lineupNote => 'Вероятный состав, возможна ротация';

  List<AnalysisFinding> get strengths => findings.where((f) => f.kind == FindingKind.strength).toList(growable: false);
  List<AnalysisFinding> get weaknesses => findings.where((f) => f.kind == FindingKind.weakness).toList(growable: false);
}

/// Строит предматчевый анализ на основе той же тактической модели, что и матч.
class PreMatchAnalyzer {
  const PreMatchAnalyzer._();

  static PreMatchAnalysis analyze({
    required GameData data,
    required CareerState state,
    required Fixture fixture,
    TacticalPlan? userPlan,
    TacticalPlan? opponentPlan,
  }) {
    final userClubId = state.clubId;
    final userIsHome = fixture.homeClubId == userClubId;
    final String opponentClubId;
    if (userIsHome) {
      opponentClubId = fixture.awayClubId;
    } else if (fixture.awayClubId == userClubId) {
      opponentClubId = fixture.homeClubId;
    } else {
      throw ArgumentError('В матче ${fixture.id} нет клуба пользователя $userClubId');
    }
    final opponentClub = data.clubById(opponentClubId);
    if (opponentClub == null) {
      throw ArgumentError('Клуб соперника $opponentClubId не найден');
    }

    final baseUserPlan = (userPlan ?? state.tacticalPlan).copyWith(
      formation: formationSlotsSafe(userPlan?.formation ?? state.formation),
    );
    final userResolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: userClubId,
      plan: baseUserPlan,
      useUserSelection: true,
    );
    final opponentResolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: opponentClubId,
      plan: opponentPlan ?? OpponentPlanBuilder.forClub(opponentClub),
      useUserSelection: false,
    );

    final expected = TacticalModel.expected(
      home: userIsHome ? userResolved : opponentResolved,
      away: userIsHome ? opponentResolved : userResolved,
    );
    final userProfile = userIsHome ? expected.homeProfile : expected.awayProfile;
    final opponentProfile = userIsHome ? expected.awayProfile : expected.homeProfile;
    final userExpected = userIsHome ? expected.home : expected.away;
    final opponentExpected = userIsHome ? expected.away : expected.home;

    final duels = _buildDuels(userResolved, opponentResolved, userProfile, opponentProfile, data);
    final findings = _buildFindings(
      data: data,
      userResolved: userResolved,
      opponentResolved: opponentResolved,
      userProfile: userProfile,
      opponentProfile: opponentProfile,
      userExpected: userExpected,
      opponentExpected: opponentExpected,
      userWin: userIsHome ? expected.homeWinProbability : expected.awayWinProbability,
      draw: expected.drawProbability,
      duels: duels,
    );
    final recommendations = _buildRecommendations(
      data: data,
      state: state,
      userClubId: userClubId,
      userIsHome: userIsHome,
      userResolved: userResolved,
      opponentResolved: opponentResolved,
      baseExpected: expected,
      opponentProfile: opponentProfile,
    );

    final tired = <({ResolvedSlot slot, double fitness})>[
      for (final slot in userResolved.slots)
        if ((state.playerState(slot.player.id)?.fitness ?? 100) < 78)
          (slot: slot, fitness: state.playerState(slot.player.id)!.fitness),
    ]..sort((a, b) => a.fitness.compareTo(b.fitness));
    final fatigueWarnings = [
      for (final entry in tired.take(5))
        '${entry.slot.player.shortName} (${entry.slot.slot}, ${entry.fitness.round()}%)',
    ];

    return PreMatchAnalysis(
      fixtureId: fixture.id,
      userClubId: userClubId,
      opponentClubId: opponentClubId,
      userIsHome: userIsHome,
      userResolved: userResolved,
      opponentResolved: opponentResolved,
      expected: expected,
      findings: findings,
      duels: duels,
      recommendations: recommendations,
      opponentSetupLabel: _setupLabel(opponentResolved.plan),
      opponentManagerLine: ClubStrategyEngine.managerLine(data, state, opponentClubId),
      fatigueWarnings: List.unmodifiable(fatigueWarnings),
    );
  }

  static String formationSlotsSafe(String formation) => formationSlots.containsKey(formation) ? formation : '4-3-3';

  // ---------------------------------------------------------------------------
  // Дуэли
  // ---------------------------------------------------------------------------

  static List<PlayerDuel> _buildDuels(
    ResolvedTacticalPlan user,
    ResolvedTacticalPlan opponent,
    TacticalProfile userProfile,
    TacticalProfile opponentProfile,
    GameData data,
  ) {
    final candidates = userProfile.attackImpact.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final duels = <PlayerDuel>[];
    final usedPairs = <String>{};
    for (final entry in candidates) {
      if (duels.length >= 5) break;
      final userSlot = user.slotByPlayerId(entry.key);
      if (userSlot == null || userSlot.slot == 'GK') continue;
      final corridor = corridorForSlot(user.formation, userSlot.index) ?? 1;
      final defenders = opponent.slots.where((slot) {
        if (slot.slot == 'GK') return false;
        if (_defenseInvolvement(slot.slot) < 0.3) return false;
        return (corridorForSlot(opponent.formation, slot.index) ?? 1) == corridor;
      }).toList();
      final pool = defenders.isNotEmpty
          ? defenders
          : opponent.slots.where((slot) => slot.slot != 'GK' && _defenseInvolvement(slot.slot) >= 0.3).toList();
      if (pool.isEmpty) continue;
      pool.sort((a, b) => _defenseBlend(b).compareTo(_defenseBlend(a)));
      final oppSlot = pool.first;
      final pairKey = '${userSlot.player.id}|${oppSlot.player.id}';
      if (!usedPairs.add(pairKey)) continue;
      final userRating = _attackBlend(userSlot);
      final oppRating = _defenseBlend(oppSlot);
      final edge = userRating - oppRating;
      duels.add(PlayerDuel(
        id: 'duel:${duels.length + 1}',
        userPlayerId: userSlot.player.id,
        userPlayerName: userSlot.player.shortName,
        userSlot: userSlot.slot,
        opponentPlayerId: oppSlot.player.id,
        opponentPlayerName: oppSlot.player.shortName,
        opponentSlot: oppSlot.slot,
        corridor: corridor,
        userRating: userRating,
        opponentRating: oppRating,
        edge: edge,
        verdict: _duelVerdict(edge),
        confidence: (0.58 + (edge.abs() / 40).clamp(0.0, 0.27)).clamp(0.58, 0.85).toDouble(),
      ));
    }
    return duels;
  }

  static String _duelVerdict(double edge) {
    if (edge >= 7) return 'заметное преимущество';
    if (edge >= 2.5) return 'небольшой перевес';
    if (edge > -2.5) return 'равный матч';
    if (edge > -7) return 'небольшой перевес соперника';
    return 'заметное преимущество соперника';
  }

  // ---------------------------------------------------------------------------
  // Выводы
  // ---------------------------------------------------------------------------

  static List<AnalysisFinding> _buildFindings({
    required GameData data,
    required ResolvedTacticalPlan userResolved,
    required ResolvedTacticalPlan opponentResolved,
    required TacticalProfile userProfile,
    required TacticalProfile opponentProfile,
    required ExpectedTeamMetrics userExpected,
    required ExpectedTeamMetrics opponentExpected,
    required double userWin,
    required double draw,
    required List<PlayerDuel> duels,
  }) {
    final findings = <AnalysisFinding>[];
    final xgDiff = userExpected.xg - opponentExpected.xg;
    final overallImpact = (xgDiff.abs() / 1.2).clamp(0.25, 1.0).toDouble();

    // 1. Общая картина.
    if (xgDiff >= 0.12) {
      findings.add(AnalysisFinding(
        id: 'overall',
        kind: FindingKind.strength,
        area: FindingArea.overall,
        title: 'Модель на нашей стороне',
        detail: 'Мы заметно острее по ожидаемым голам. Это не гарантия результата, но план можно строить от своей игры и не бояться раскрываться.',
        evidence: 'xG ${_n(userExpected.xg)} против ${_n(opponentExpected.xg)} · победа ${_pct(userWin)}, ничья ${_pct(draw)}',
        impact: overallImpact,
      ));
    } else if (xgDiff <= -0.12) {
      findings.add(AnalysisFinding(
        id: 'overall',
        kind: FindingKind.weakness,
        area: FindingArea.overall,
        title: 'Соперник острее по ожиданиям',
        detail: 'По модели соперник создаёт больше. Нужно снизить его пространство и внимательнее сыграть в зонах, где у него перевес.',
        evidence: 'xG ${_n(userExpected.xg)} против ${_n(opponentExpected.xg)} · победа ${_pct(userWin)}, ничья ${_pct(draw)}',
        impact: overallImpact,
      ));
    } else {
      findings.add(AnalysisFinding(
        id: 'overall',
        kind: FindingKind.neutral,
        area: FindingArea.overall,
        title: 'Равный матч по ожиданиям',
        detail: 'Модель не видит большого перевеса ни у одной из сторон. Исход могут решить детали: фланги, стандарты и индивидуальные дуэли.',
        evidence: 'xG ${_n(userExpected.xg)} против ${_n(opponentExpected.xg)} · победа ${_pct(userWin)}, ничья ${_pct(draw)}',
        impact: overallImpact,
      ));
    }

    // 2. Борьба за середину поля.
    final midDiff = userProfile.midfield - opponentProfile.midfield;
    if (midDiff >= 2.5) {
      findings.add(AnalysisFinding(
        id: 'midfield',
        kind: FindingKind.strength,
        area: FindingArea.midfield,
        title: 'Контролируем середину поля',
        detail: 'Наша полузащита сильнее в борьбе за контроль мяча. Можно диктовать темп и чаще проходить центр.',
        evidence: 'Полузащита ${_n(userProfile.midfield, 0)} против ${_n(opponentProfile.midfield, 0)} · ожидаемое владение ${_pct(userExpected.possession)}',
        impact: (midDiff / 12.0).clamp(0.25, 0.9).toDouble(),
      ));
    } else if (midDiff <= -2.5) {
      findings.add(AnalysisFinding(
        id: 'midfield',
        kind: FindingKind.weakness,
        area: FindingArea.midfield,
        title: 'Соперник сильнее в центре',
        detail: 'Их полузащита может забрать контроль мяча. Помогут плотность в опорной зоне и более быстрый выход из-под давления.',
        evidence: 'Полузащита ${_n(userProfile.midfield, 0)} против ${_n(opponentProfile.midfield, 0)} · ожидаемое владение ${_pct(userExpected.possession)}',
        impact: (-midDiff / 12.0).clamp(0.25, 0.9).toDouble(),
      ));
    } else {
      findings.add(AnalysisFinding(
        id: 'midfield',
        kind: FindingKind.neutral,
        area: FindingArea.midfield,
        title: 'Середина поля без явного перевеса',
        detail: 'Силы в центре близки. Игру могут решить фланги, индивидуальные действия и дисциплина.',
        evidence: 'Полузащита ${_n(userProfile.midfield, 0)} против ${_n(opponentProfile.midfield, 0)} · ожидаемое владение ${_pct(userExpected.possession)}',
        impact: 0.3,
      ));
    }

    // 3. Коридоры: наш лучший и худший матчап.
    final edges = <double>[
      userProfile.attackByChannel[0] - opponentProfile.defenseByChannel[0],
      userProfile.attackByChannel[1] - opponentProfile.defenseByChannel[1],
      userProfile.attackByChannel[2] - opponentProfile.defenseByChannel[2],
    ];
    const corridorNames = ['левый коридор', 'центр', 'правый коридор'];
    var bestCorridor = 0;
    var worstCorridor = 0;
    for (var i = 1; i < 3; i++) {
      if (edges[i] > edges[bestCorridor]) bestCorridor = i;
      if (edges[i] < edges[worstCorridor]) worstCorridor = i;
    }
    final bestEdge = edges[bestCorridor];
    final worstEdge = edges[worstCorridor];

    ResolvedSlot? bestUserSlot;
    ResolvedSlot? bestOppSlot;
    for (final slot in userResolved.slots) {
      if (slot.slot == 'GK') continue;
      if ((corridorForSlot(userResolved.formation, slot.index) ?? 1) != bestCorridor) continue;
      if (bestUserSlot == null || _attackBlend(slot) > _attackBlend(bestUserSlot)) bestUserSlot = slot;
    }
    for (final slot in opponentResolved.slots) {
      if (slot.slot == 'GK') continue;
      if ((corridorForSlot(opponentResolved.formation, slot.index) ?? 1) != bestCorridor) continue;
      if (bestOppSlot == null || _defenseBlend(slot) > _defenseBlend(bestOppSlot)) bestOppSlot = slot;
    }
    final bestUserPlayer = bestUserSlot?.player.shortName ?? '';
    final bestOppDefender = bestOppSlot?.player.shortName ?? '';

    if (bestEdge > 1.0) {
      findings.add(AnalysisFinding(
        id: 'corridor_best',
        kind: bestEdge >= 3.0 ? FindingKind.strength : FindingKind.neutral,
        area: FindingArea.attack,
        title: 'Наш коридор для атаки — ${corridorNames[bestCorridor]}',
        detail: bestUserPlayer.isEmpty
            ? 'Здесь наша атака продуктивнее всего сочетается с их обороной.'
            : 'Здесь наша атака сильнее их обороны. Можно чаще доводить мяч до $bestUserPlayer и создавать перегруз на этом направлении.',
        evidence: 'Наша атака ${_n(userProfile.attackByChannel[bestCorridor], 0)} против их обороны ${_n(opponentProfile.defenseByChannel[bestCorridor], 0)}'
            '${bestOppDefender.isEmpty ? '' : ' · опекает $bestOppDefender'}',
        impact: (bestEdge / 12.0).clamp(0.3, 0.95).toDouble(),
      ));
    }

    if (worstEdge < -1.0) {
      findings.add(AnalysisFinding(
        id: 'corridor_worst',
        kind: worstEdge <= -3.0 ? FindingKind.weakness : FindingKind.neutral,
        area: FindingArea.defense,
        title: 'Где нам уступать: ${corridorNames[worstCorridor]}',
        detail: 'В этом коридоре их атака сильнее нашей обороны. Стоит застраховать зону, опустить линию или добавить плотность.',
        evidence: 'Их атака ${_n(opponentProfile.attackByChannel[worstCorridor], 0)} против нашей обороны ${_n(userProfile.defenseByChannel[worstCorridor], 0)}',
        impact: (-worstEdge / 12.0).clamp(0.3, 0.95).toDouble(),
      ));
    }

    // 3. Уязвимость к прессингу.
    if (opponentProfile.pressLevel >= 0.55 && userProfile.buildUp - opponentProfile.pressQuality < 3.0) {
      findings.add(AnalysisFinding(
        id: 'press',
        kind: userProfile.buildUp - opponentProfile.pressQuality < -2.0 ? FindingKind.weakness : FindingKind.neutral,
        area: FindingArea.buildUp,
        title: 'Соперник может включить высокий прессинг',
        detail: 'Их давление способно затруднить наш выход из обороны. Помогут длинный пас, опустившийся опорник или более прямой футбол.',
        evidence: 'Наш выход из обороны ${_n(userProfile.buildUp, 0)} · прессинг соперника ${_n(opponentProfile.pressQuality, 0)}',
        impact: 0.65,
      ));
    } else if (userProfile.pressQuality - opponentProfile.buildUp > 2.0) {
      findings.add(AnalysisFinding(
        id: 'press_ours',
        kind: FindingKind.strength,
        area: FindingArea.midfield,
        title: 'Их вывод мяча можно прессинговать',
        detail: 'Наш прессинг сильнее их выхода из обороны: стоит душить соперника у его штрафной и забирать мяч высоко.',
        evidence: 'Наш прессинг ${_n(userProfile.pressQuality, 0)} против их выхода ${_n(opponentProfile.buildUp, 0)}',
        impact: ((userProfile.pressQuality - opponentProfile.buildUp) / 15.0).clamp(0.3, 0.85).toDouble(),
      ));
    }

    // 4. Игра в воздухе.
    final aerialDiff = userProfile.aerial - opponentProfile.aerialDefense;
    if (aerialDiff >= 3.5) {
      findings.add(AnalysisFinding(
        id: 'aerial',
        kind: FindingKind.strength,
        area: FindingArea.aerial,
        title: 'Перевес в игре в воздухе',
        detail: 'У нас есть адресаты для навесов. Фланговые передачи и стандарты могут стать дополнительным оружием.',
        evidence: 'Наша игра в воздухе ${_n(userProfile.aerial, 0)} против ${_n(opponentProfile.aerialDefense, 0)}',
        impact: (aerialDiff / 12.0).clamp(0.3, 0.8).toDouble(),
      ));
    } else if (aerialDiff <= -3.5) {
      findings.add(AnalysisFinding(
        id: 'aerial_against',
        kind: FindingKind.weakness,
        area: FindingArea.aerial,
        title: 'Соперник сильнее в воздухе',
        detail: 'Навесы без подготовки будут дарить им мяч. Лучше искать низом и чаще использовать разрезающие передачи.',
        evidence: 'Наша игра в воздухе ${_n(userProfile.aerial, 0)} против ${_n(opponentProfile.aerialDefense, 0)}',
        impact: (-aerialDiff / 12.0).clamp(0.3, 0.8).toDouble(),
      ));
    }

    // 5. Ключевые индивидуальные дуэли.
    if (duels.isNotEmpty) {
      final sorted = [...duels]..sort((a, b) => b.edge.compareTo(a.edge));
      final best = sorted.first;
      final worst = sorted.last;
      if (best.edge >= 5.0) {
        findings.add(AnalysisFinding(
          id: 'duel_best',
          kind: FindingKind.strength,
          area: FindingArea.duel,
          title: '${best.userPlayerName} переигрывает своего опекуна',
          detail: '${_slotLabel(best.userSlot)} против ${_slotLabel(best.opponentSlot)}: ${best.verdict}. Это направление можно использовать чаще.',
          evidence: 'Атака ${_n(best.userRating, 0)} против обороны ${_n(best.opponentRating, 0)} (${_signed(best.edge)})',
          impact: (best.edge / 14.0).clamp(0.35, 0.95).toDouble(),
        ));
      }
      if (worst.edge <= -5.0) {
        final opponentPlayer = _findPlayer(data, opponentResolved, worst.opponentPlayerId);
        findings.add(AnalysisFinding(
          id: 'duel_worst',
          kind: FindingKind.weakness,
          area: FindingArea.duel,
          title: '${worst.userPlayerName} уступает ${worst.opponentPlayerName}${opponentPlayer == null ? '' : ' (${_slotLabel(worst.opponentSlot)})'}',
          detail: '${worst.userPlayerName} против ${worst.opponentPlayerName}: ${worst.verdict}. '
              'В этом направлении нашей атаке будет тяжело — ищите другой коридор или добавьте поддержку.',
          evidence: 'Наша атака ${_n(worst.userRating, 0)} против их обороны ${_n(worst.opponentRating, 0)} (${_signed(worst.edge)})',
          impact: (-worst.edge / 14.0).clamp(0.35, 0.95).toDouble(),
        ));
      }
    }

    findings.sort((a, b) => b.impact.compareTo(a.impact));
    return List<AnalysisFinding>.unmodifiable(findings);
  }

  static Player? _findPlayer(GameData data, ResolvedTacticalPlan plan, String id) {
    final slot = plan.slotByPlayerId(id);
    if (slot != null) return slot.player;
    return data.playerById(id);
  }

  // ---------------------------------------------------------------------------
  // Рекомендации
  // ---------------------------------------------------------------------------

  static List<PlanRecommendation> _buildRecommendations({
    required GameData data,
    required CareerState state,
    required String userClubId,
    required bool userIsHome,
    required ResolvedTacticalPlan userResolved,
    required ResolvedTacticalPlan opponentResolved,
    required ExpectedMatch baseExpected,
    required TacticalProfile opponentProfile,
  }) {
    final basePlan = userResolved.plan;
    final baseUser = userIsHome ? baseExpected.home : baseExpected.away;
    final baseOpp = userIsHome ? baseExpected.away : baseExpected.home;
    final baseWin = userIsHome ? baseExpected.homeWinProbability : baseExpected.awayWinProbability;
    final baselineXgDiff = baseUser.xg - baseOpp.xg;

    final raw = <_Candidate>[];

    void consider({
      required String group,
      required String id,
      required String title,
      required String rationale,
      required TacticalPlan plan,
    }) {
      final resolved = ResolvedTacticalPlan.resolve(
        data: data,
        state: state,
        clubId: userClubId,
        plan: plan,
        useUserSelection: true,
      );
      final expected = TacticalModel.expected(
        home: userIsHome ? resolved : opponentResolved,
        away: userIsHome ? opponentResolved : resolved,
      );
      final user = userIsHome ? expected.home : expected.away;
      final opp = userIsHome ? expected.away : expected.home;
      final dUser = user.xg - baseUser.xg;
      final dOpp = opp.xg - baseOpp.xg;
      final dXgDiff = (user.xg - opp.xg) - baselineXgDiff;
      if (dXgDiff < 0.035) return;
      final dPoss = user.possession - baseUser.possession;
      final newWin = userIsHome ? expected.homeWinProbability : expected.awayWinProbability;
      final dWin = newWin - baseWin;
      final risk = ((max(0.0, -dUser) + max(0.0, dOpp)) / 0.25).clamp(0.0, 1.0).toDouble();
      if (risk >= 0.85) return;
      final confidence = dXgDiff >= 0.12 ? 0.82 : (dXgDiff >= 0.07 ? 0.72 : 0.62);
      final changes = _describePlanChanges(data, basePlan, plan, userResolved, resolved);
      if (changes.isEmpty) return;
      raw.add(_Candidate(
        recommendation: PlanRecommendation(
          id: id,
          group: group,
          title: title,
          rationale: rationale,
          changes: List<String>.unmodifiable(changes),
          plan: plan,
          deltaXgDiff: dXgDiff,
          deltaUserXg: dUser,
          deltaOpponentXg: dOpp,
          deltaPossession: dPoss,
          risk: risk,
          confidence: confidence,
          userXg: user.xg,
          opponentXg: opp.xg,
          userPossession: user.possession,
          deltaWinProbability: dWin,
        ),
        score: dXgDiff - 0.025 * risk,
      ));
    }

    // Командные установки.
    for (final value in mentalityKeys) {
      if (value == basePlan.mentality) continue;
      final positive = value == 'positive' || value == 'attacking';
      consider(
        group: 'mentality',
        id: 'mentality:$value',
        title: 'Ментальность: ${mentalityLabelsRu[value]!.toLowerCase()}',
        rationale: positive
            ? 'Больше игроков и агрессии впереди в ущерб плотности сзади.'
            : 'Компактнее сзади и меньше риска, но и меньше давления у чужой штрафной.',
        plan: basePlan.copyWith(mentality: value),
      );
    }
    for (var value = 0; value < pressingLabelsRu.length; value++) {
      if (value == basePlan.pressing) continue;
      consider(
        group: 'pressing',
        id: 'pressing:$value',
        title: 'Прессинг: ${pressingLabelsRu[value].toLowerCase()}',
        rationale: value == 2
            ? 'Выше давление на владеющего, больше отборов в чужой половине — ценой усталости и риска за спиной.'
            : (value == 0 ? 'Экономим силы и страхуем глубину, но отдаём сопернику пространство.' : 'Более ровный баланс между давлением и страховкой.'),
        plan: basePlan.copyWith(pressing: value),
      );
    }
    for (var value = 0; value < tempoLabelsRu.length; value++) {
      if (value == basePlan.tempo) continue;
      consider(
        group: 'tempo',
        id: 'tempo:$value',
        title: 'Темп: ${tempoLabelsRu[value].toLowerCase()}',
        rationale: value == 2
            ? 'Быстрее доставляем мяч вперёд, больше моментов — и больше потерь.'
            : (value == 0 ? 'Спокойнее владеем, меньше риска, но меньше острых атак.' : 'Средний темп без крайностей.'),
        plan: basePlan.copyWith(tempo: value),
      );
    }
    for (var value = 0; value < widthLabelsRu.length; value++) {
      if (value == basePlan.width) continue;
      consider(
        group: 'width',
        id: 'width:$value',
        title: 'Ширина: ${widthLabelsRu[value].toLowerCase()}',
        rationale: value == 2
            ? 'Шире растягиваем оборону соперника, освобождая фланги.'
            : (value == 0 ? 'Уже и компактнее в центре, но меньше простора для вингеров.' : 'Обычная ширина.'),
        plan: basePlan.copyWith(width: value),
      );
    }
    for (var value = 0; value < passingStyleLabelsRu.length; value++) {
      if (value == basePlan.passingStyle) continue;
      consider(
        group: 'passing',
        id: 'passing:$value',
        title: 'Стиль паса: ${passingStyleLabelsRu[value].toLowerCase()}',
        rationale: value == 2
            ? 'Длиннее и быстрее проходим прессинг, но чаще теряем мяч.'
            : (value == 0 ? 'Короче и надёжнее владеем, но сложнее вскрыть высокий прессинг.' : 'Смешанный пас без крайностей.'),
        plan: basePlan.copyWith(passingStyle: value),
      );
    }
    for (var value = 0; value < defensiveLineLabelsRu.length; value++) {
      if (value == basePlan.defensiveLine) continue;
      consider(
        group: 'line',
        id: 'line:$value',
        title: 'Линия обороны: ${defensiveLineLabelsRu[value].toLowerCase()}',
        rationale: value == 2
            ? 'Выше линия — больше давления и компактности, но риск рывков за спину.'
            : (value == 0 ? 'Ниже линия — страхуем глубину, но отдаём территорию.' : 'Средняя линия обороны.'),
        plan: basePlan.copyWith(defensiveLine: value),
      );
    }
    for (final value in attackFocusKeys) {
      if (value == basePlan.attackFocus) continue;
      consider(
        group: 'focus',
        id: 'focus:$value',
        title: 'Акцент атаки: ${attackFocusLabelsRu[value]!.toLowerCase()}',
        rationale: value == 'balanced'
            ? 'Распределяет атаки ровнее и не позволяет сопернику перекрыть одно направление.'
            : 'Переносит больше атак в выбранное направление, где у соперника может быть слабее оборона.',
        plan: basePlan.copyWith(attackFocus: value),
      );
    }

    // Смена схемы с перестановкой текущих игроков.
    if (userResolved.slots.length == 11) {
      for (final formation in formationNames) {
        if (formation == basePlan.formation) continue;
        final remapped = _remapLineup(userResolved, formation);
        if (remapped.length != 11) continue;
        consider(
          group: 'formation',
          id: 'formation:$formation',
          title: 'Схема: $formation',
          rationale: 'Перестроение с ${basePlan.formation} на $formation меняет распределение игроков по зонам и может лучше использовать их слабые места.',
          plan: basePlan.copyWith(formation: formation, lineup: remapped),
        );
      }
    }

    // Индивидуальные указания.
    final oppProfile = TacticalModel.profile(opponentResolved, opponent: userResolved);
    final targetEntry = oppProfile.attackImpact.entries.isEmpty
        ? null
        : oppProfile.attackImpact.entries.reduce((a, b) => a.value >= b.value ? a : b);
    final targetId = targetEntry?.key;
    final targetSlot = targetId == null ? null : opponentResolved.slotByPlayerId(targetId);
    final targetPlayer = targetSlot?.player;

    final attackers = userProfileAttackOrder(userResolved);
    final added = <String>{};

    void considerInstruction(ResolvedSlot slot, PlayerInstruction instruction, {String? extraTitle, String? extraRationale}) {
      final existing = basePlan.effectiveInstructions(slot.player.id, slot.slot);
      if (instruction.type == IndividualInstruction.manMark) {
        if (existing.any((i) => i.type == IndividualInstruction.manMark)) return;
      } else if (existing.any((i) => i.type == instruction.type)) {
        return;
      }
      if (existing.length >= instructionLimitForSlot(slot.slot)) return;
      final key = '${slot.player.id}|${slot.slot}|${instruction.type.key}|${instruction.targetPlayerId ?? ''}|${instruction.value ?? ''}';
      if (!added.add(key)) return;
      final plan = basePlan.withInstruction(slot.player.id, slot.slot, instruction);
      consider(
        group: 'individual',
        id: 'individual:${instruction.type.key}:${slot.player.id}:${instruction.targetPlayerId ?? instruction.value ?? ''}',
        title: extraTitle ??
            (instruction.type == IndividualInstruction.gkDistribution
                ? '${slot.player.shortName}: ввод мяча ${instruction.value == 'long' ? 'длинный' : 'короткий'}'
                : '${slot.player.shortName}: ${instruction.type.label.toLowerCase()}'),
        rationale: extraRationale ?? '${instruction.type.effectSummary} Цена: ${instruction.type.riskSummary.toLowerCase()}',
        plan: plan,
      );
    }

    // Атакующие игроки: рывки, обыгрыш, удары, ширина/смещение.
    for (final slot in attackers.take(3)) {
      for (final type in const [
        IndividualInstruction.runsBehind,
        IndividualInstruction.dribbleMore,
        IndividualInstruction.shootMore,
        IndividualInstruction.stayWide,
        IndividualInstruction.cutInside,
      ]) {
        if (!type.isAllowedForSlot(slot.slot)) continue;
        considerInstruction(slot, PlayerInstruction(type));
      }
    }

    // Центральные и оборонительные игроки: глубина, позиция, опека.
    final central = userResolved.slots.where((slot) => const {'DM', 'CM', 'AM', 'CB', 'LB', 'RB'}.contains(slot.slot)).toList();
    central.sort((a, b) => _defenseBlend(b).compareTo(_defenseBlend(a)));
    for (final slot in central.take(3)) {
      for (final type in const [IndividualInstruction.dropDeep, IndividualInstruction.holdPosition]) {
        if (type.isAllowedForSlot(slot.slot)) considerInstruction(slot, PlayerInstruction(type));
      }
      if (targetId != null && targetSlot != null && targetPlayer != null && IndividualInstruction.manMark.isAllowedForSlot(slot.slot)) {
        considerInstruction(
          slot,
          PlayerInstruction.manMark(targetId),
          extraTitle: '${slot.player.shortName}: опека ${targetPlayer.shortName}',
          extraRationale: 'Персональная опека на их ${_slotLabel(targetSlot.slot)} ${targetPlayer.shortName}: '
              'снижает его влияние на атаку соперника, но требует внимания к фолам и разрывам зоны.',
        );
      }
    }

    // Фланговые подачи и агрессивный прессинг.
    final wide = userResolved.slots.where((slot) => const {'LB', 'RB', 'LM', 'RM', 'LW', 'RW'}.contains(slot.slot)).toList()
      ..sort((a, b) => _attackBlend(b).compareTo(_attackBlend(a)));
    if (wide.isNotEmpty) {
      considerInstruction(wide.first, const PlayerInstruction(IndividualInstruction.crossMore));
    }
    final presser = userResolved.slots.where((slot) => slot.slot != 'GK').toList()
      ..sort((a, b) => _pressRating(b).compareTo(_pressRating(a)));
    if (presser.isNotEmpty) {
      considerInstruction(presser.first, const PlayerInstruction(IndividualInstruction.pressAggressive));
    }

    // Ввод вратаря.
    final gkSlots = userResolved.slots.where((slot) => slot.slot == 'GK').toList();
    if (gkSlots.isNotEmpty) {
      considerInstruction(gkSlots.first, const PlayerInstruction.gkDistribution('long'));
      considerInstruction(gkSlots.first, const PlayerInstruction.gkDistribution('short'));
    }

    // Отбор: сначала лучшие по одной рекомендации из каждой группы, затем добираем до четырёх.
    raw.sort((a, b) => b.score.compareTo(a.score));
    final picked = <_Candidate>[];
    final usedGroups = <String>{};
    final usedPlans = <String>{};
    String planSignature(TacticalPlan p) => p.playerInstructions.entries
        .map((e) => '${e.key}:${e.value.map((i) => '${i.type.key}:${i.targetPlayerId ?? ''}:${i.value ?? ''}').join(',')}')
        .join('|');

    for (final candidate in raw) {
      final rec = candidate.recommendation;
      final signature = '${rec.group}|${planSignature(rec.plan)}|${rec.plan.formation}|${rec.plan.mentality}|${rec.plan.pressing}|${rec.plan.tempo}|${rec.plan.width}|${rec.plan.passingStyle}|${rec.plan.defensiveLine}|${rec.plan.attackFocus}';
      if (usedPlans.contains(signature) || usedGroups.contains(rec.group)) continue;
      usedGroups.add(rec.group);
      usedPlans.add(signature);
      picked.add(candidate);
      if (picked.length >= 3) break;
    }
    if (picked.length < 4) {
      for (final candidate in raw) {
        if (picked.length >= 4) break;
        final rec = candidate.recommendation;
        final signature = '${rec.group}|${planSignature(rec.plan)}|${rec.plan.formation}|${rec.plan.mentality}|${rec.plan.pressing}|${rec.plan.tempo}|${rec.plan.width}|${rec.plan.passingStyle}|${rec.plan.defensiveLine}|${rec.plan.attackFocus}';
        if (usedPlans.contains(signature)) continue;
        usedPlans.add(signature);
        picked.add(candidate);
      }
    }
    picked.sort((a, b) => b.score.compareTo(a.score));
    return List<PlanRecommendation>.unmodifiable(picked.map((e) => e.recommendation));
  }

  static List<ResolvedSlot> userProfileAttackOrder(ResolvedTacticalPlan user) {
    final result = <ResolvedSlot>[];
    final used = <String>{};
    // Порядок не должен зависеть от соперника: используем собственные силы атаки.
    final slots = [...user.slots.where((slot) => slot.slot != 'GK')];
    slots.sort((a, b) {
      final scoreA = _attackBlend(a) * _attackInvolvement(a.slot);
      final scoreB = _attackBlend(b) * _attackInvolvement(b.slot);
      final byScore = scoreB.compareTo(scoreA);
      if (byScore != 0) return byScore;
      return b.player.overall.compareTo(a.player.overall);
    });
    for (final slot in slots) {
      if (used.add(slot.player.id)) result.add(slot);
    }
    return result;
  }

  static String _setupLabel(TacticalPlan plan) {
    final pressing = pressingLabelsRu[plan.pressing.clamp(0, 2)].toLowerCase();
    return '${plan.formation} · ${mentalityLabelsRu[plan.mentality]?.toLowerCase() ?? plan.mentality} · прессинг: $pressing';
  }

  static List<String> _describePlanChanges(
    GameData data,
    TacticalPlan before,
    TacticalPlan after,
    ResolvedTacticalPlan beforeResolved,
    ResolvedTacticalPlan afterResolved,
  ) {
    final changes = <String>[];
    if (before.formation != after.formation) changes.add('схема: ${before.formation} → ${after.formation}');
    if (before.mentality != after.mentality) {
      changes.add('ментальность: ${mentalityLabelsRu[before.mentality] ?? before.mentality} → ${mentalityLabelsRu[after.mentality] ?? after.mentality}');
    }
    if (before.pressing != after.pressing) changes.add('прессинг: ${pressingLabelsRu[before.pressing]} → ${pressingLabelsRu[after.pressing]}');
    if (before.tempo != after.tempo) changes.add('темп: ${tempoLabelsRu[before.tempo]} → ${tempoLabelsRu[after.tempo]}');
    if (before.width != after.width) changes.add('ширина: ${widthLabelsRu[before.width]} → ${widthLabelsRu[after.width]}');
    if (before.passingStyle != after.passingStyle) {
      changes.add('стиль паса: ${passingStyleLabelsRu[before.passingStyle]} → ${passingStyleLabelsRu[after.passingStyle]}');
    }
    if (before.defensiveLine != after.defensiveLine) {
      changes.add('линия обороны: ${defensiveLineLabelsRu[before.defensiveLine]} → ${defensiveLineLabelsRu[after.defensiveLine]}');
    }
    if (before.attackFocus != after.attackFocus) {
      changes.add('акцент атаки: ${attackFocusLabelsRu[before.attackFocus]} → ${attackFocusLabelsRu[after.attackFocus]}');
    }

    // Индивидуальные указания: сравниваем эффективные наборы для каждого игрока.
    final playerIds = <String>{
      ...beforeResolved.slots.map((s) => s.player.id),
      ...afterResolved.slots.map((s) => s.player.id),
    };
    for (final id in playerIds) {
      final beforeSlot = beforeResolved.slotByPlayerId(id);
      final afterSlot = afterResolved.slotByPlayerId(id);
      final beforeInstructions = beforeSlot == null ? const <PlayerInstruction>[] : before.effectiveInstructions(id, beforeSlot.slot);
      final afterInstructions = afterSlot == null ? const <PlayerInstruction>[] : after.effectiveInstructions(id, afterSlot.slot);
      final beforeLabels = beforeInstructions.map(_instructionSignature).toSet();
      final afterLabels = afterInstructions.map(_instructionSignature).toSet();
      for (final added in afterInstructions) {
        final sig = _instructionSignature(added);
        if (!beforeLabels.contains(sig)) {
          final name = afterSlot?.player.shortName ?? id;
          changes.add('$name: +${_instructionDisplay(added, data)}');
        }
      }
      for (final removed in beforeInstructions) {
        final sig = _instructionSignature(removed);
        if (!afterLabels.contains(sig)) {
          final name = afterSlot?.player.shortName ?? beforeSlot?.player.shortName ?? id;
          changes.add('$name: −${_instructionDisplay(removed, data)}');
        }
      }
    }
    return changes;
  }

  static String _instructionSignature(PlayerInstruction instruction) =>
      '${instruction.type.key}|${instruction.targetPlayerId ?? ''}|${instruction.value ?? ''}';

  static String _instructionDisplay(PlayerInstruction instruction, GameData data) {
    if (instruction.type == IndividualInstruction.manMark) {
      final name = data.playerById(instruction.targetPlayerId ?? '')?.shortName ?? instruction.targetPlayerId ?? '?';
      return 'опека $name';
    }
    if (instruction.type == IndividualInstruction.gkDistribution) {
      return 'ввод мяча ${instruction.value == 'long' ? 'длинный' : 'короткий'}';
    }
    return instruction.type.label.toLowerCase();
  }

  static List<String> _remapLineup(ResolvedTacticalPlan current, String newFormation) {
    final slots = formationSlots[newFormation];
    if (slots == null) return const [];
    final players = current.slots.map((s) => s.player).toList(growable: false);
    if (players.length != 11) return const [];
    final used = <String>{};
    final result = <String>[];
    for (final slot in slots) {
      Player? best;
      var bestScore = double.negativeInfinity;
      for (final p in players) {
        if (used.contains(p.id)) continue;
        final familiarity = slotFamiliarity(positions: p.positions, primaryPosition: p.primaryPosition, slot: slot);
        final score = familiarity * 100.0 + ratingForSlot(p, slot) * 0.35 + (p.positions.contains(slot) ? 6.0 : 0.0);
        if (score > bestScore) {
          bestScore = score;
          best = p;
        }
      }
      if (best == null) return const [];
      used.add(best.id);
      result.add(best.id);
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // Рейтинги и форматирование
  // ---------------------------------------------------------------------------

  static double _attackBlend(ResolvedSlot slot) =>
      (0.65 * attackRating(slot.player) + 0.35 * creationRating(slot.player)) * slot.effectiveness;

  static double _defenseBlend(ResolvedSlot slot) =>
      (0.75 * defenseRating(slot.player) + 0.25 * pressRating(slot.player)) * slot.effectiveness;

  static double _pressRating(ResolvedSlot slot) => pressRating(slot.player) * slot.effectiveness;

  static double _attackInvolvement(String slot) => switch (slot) {
        'GK' => 0.0,
        'CB' => 0.12,
        'LB' || 'RB' => 0.42,
        'DM' => 0.28,
        'CM' => 0.55,
        'AM' => 0.80,
        'LM' || 'RM' => 0.70,
        'LW' || 'RW' => 0.92,
        'ST' => 1.0,
        _ => 0.4,
      };

  static double _defenseInvolvement(String slot) => switch (slot) {
        'GK' => 0.0,
        'CB' => 1.0,
        'LB' || 'RB' => 0.85,
        'DM' => 0.85,
        'CM' => 0.55,
        'AM' => 0.25,
        'LM' || 'RM' => 0.5,
        'LW' || 'RW' => 0.25,
        'ST' => 0.12,
        _ => 0.4,
      };

  static String _slotLabel(String slot) => positionShortRu[slot] ?? slot;

  static String _n(double value, [int digits = 2]) => formatMetricNumber(value, digits: digits);

  static String _pct(double probability) => formatMetricPercent(probability);

  static String _signed(double value) => formatMetricSigned(value);
}

class _Candidate {
  const _Candidate({required this.recommendation, required this.score});

  final PlanRecommendation recommendation;
  final double score;
}
