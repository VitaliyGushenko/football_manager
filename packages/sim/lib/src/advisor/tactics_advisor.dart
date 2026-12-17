import 'dart:math';

import '../analysis/metric_format.dart';
import '../analysis/pre_match_analysis.dart';
import '../engine/career_engine.dart';
import '../models/career_state.dart';
import '../models/club.dart';
import '../models/fixture.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/statistics.dart';
import '../tactics/tactical_plan.dart';

/// Предложение штаба по тактике: что изменить и какой эффект даёт модель.
class TacticSuggestion {
  const TacticSuggestion({
    required this.title,
    required this.rationale,
    required this.changes,
    required this.plan,
    required this.expectedEffect,
    required this.risk,
  });

  final String title;
  final String rationale;
  final List<String> changes;
  final TacticalPlan plan;
  final String expectedEffect;
  final String risk;
}

/// Совет по фокусу тренировок.
class TrainingAdvice {
  const TrainingAdvice({required this.focusKey, required this.reason});

  final String focusKey;
  final String reason;
}

/// Разбор текущей тактики: прогноз модели, сильные/слабые стороны, предупреждения
/// о несоответствии состава, рекомендации «было → станет», тренды последних матчей.
class TacticsReport {
  const TacticsReport({
    required this.clubId,
    required this.planLabel,
    required this.opponentName,
    required this.againstNextOpponent,
    required this.userXg,
    required this.opponentXg,
    required this.possession,
    required this.winProbability,
    required this.strengths,
    required this.weaknesses,
    required this.fitWarnings,
    required this.suggestions,
    required this.recentTrends,
    required this.trainingAdvice,
  });

  final String clubId;
  final String planLabel;
  final String opponentName;
  final bool againstNextOpponent;
  final double userXg;
  final double opponentXg;
  final double possession;
  final double winProbability;
  final List<String> strengths;
  final List<String> weaknesses;
  final List<String> fitWarnings;
  final List<TacticSuggestion> suggestions;
  final List<String> recentTrends;
  final TrainingAdvice trainingAdvice;
}

class TacticsAdvisor {
  const TacticsAdvisor._();

  static TacticsReport report(GameData data, CareerState state, {TacticalPlan? plan}) {
    final userClub = data.clubById(state.clubId);
    final effectivePlan = plan ?? state.tacticalPlan;
    final nextFixture = CareerEngine.nextUserFixture(data, state);
    Fixture? fixture;
    String opponentId = '';
    var againstNext = false;
    if (userClub != null && nextFixture != null) {
      fixture = nextFixture;
      opponentId = nextFixture.homeClubId == state.clubId ? nextFixture.awayClubId : nextFixture.homeClubId;
      againstNext = true;
    } else if (userClub != null) {
      opponentId = _referenceOpponentId(data, userClub);
      final opponent = data.clubById(opponentId);
      fixture = Fixture(
        id: 'advisor:${state.season}:$opponentId',
        leagueId: userClub.leagueId,
        season: state.season,
        round: 0,
        roundLabel: 'Штаб',
        date: isoDate(state.date),
        time: null,
        homeClubId: userClub.id,
        awayClubId: opponent?.id ?? opponentId,
        status: 'scheduled',
        homeScore: null,
        awayScore: null,
      );
    }
    if (fixture == null || userClub == null) {
      final advice = trainingAdvice(data, state);
      return TacticsReport(
        clubId: state.clubId,
        planLabel: _planLabel(effectivePlan),
        opponentName: '—',
        againstNextOpponent: false,
        userXg: 0,
        opponentXg: 0,
        possession: 0.5,
        winProbability: 0.33,
        strengths: const [],
        weaknesses: const ['Недостаточно данных для разбора тактики.'],
        fitWarnings: const [],
        suggestions: const [],
        recentTrends: _recentTrends(state),
        trainingAdvice: advice,
      );
    }

    final analysis = PreMatchAnalyzer.analyze(
      data: data,
      state: state,
      fixture: fixture,
      userPlan: effectivePlan,
    );
    final userExpected = analysis.userExpected;
    final opponentExpected = analysis.opponentExpected;
    final winProbability = analysis.userIsHome
        ? analysis.expected.homeWinProbability
        : analysis.expected.awayWinProbability;

    final strengths = <String>[
      for (final finding in analysis.strengths.take(3)) '${finding.title}: ${finding.detail} (${finding.evidence})',
    ];
    final weaknesses = <String>[
      for (final finding in analysis.weaknesses.take(3)) '${finding.title}: ${finding.detail} (${finding.evidence})',
    ];

    final fitWarnings = <String>[];
    final resolved = analysis.userResolved;
    if (resolved.averageFamiliarity < 0.93) {
      fitWarnings.add(
        'Средняя пригодность позиций в составе ${(resolved.averageFamiliarity * 100).round()}% — часть игроков действует не на своей позиции.',
      );
    }
    for (final slot in resolved.slots) {
      if (!slot.isNatural && fitWarnings.length < 5) {
        fitWarnings.add(
          '${slot.player.shortName} играет на позиции ${slot.slot} вне своей позиции '
          '(пригодность ${(slot.familiarity * 100).round()}%).',
        );
      }
    }
    final tired = <String>[];
    for (final slot in resolved.slots) {
      final ps = state.playerState(slot.player.id);
      if (ps != null && ps.fitness < 78) tired.add('${slot.player.shortName} (${ps.fitness.round()}%)');
    }
    if (tired.isNotEmpty) {
      fitWarnings.add('Устали: ${tired.take(3).join(', ')} — возможна ротация или ранние замены.');
    }
    if (effectivePlan.defensiveLine == 2) {
      final slow = <String>[];
      for (final slot in resolved.slots.where((slot) => const {'CB', 'LB', 'RB'}.contains(slot.slot))) {
        final pace = max(slot.player.attributes['pace'] ?? 0, slot.player.attributes['acceleration'] ?? 0);
        if (pace < 12) slow.add('${slot.player.shortName} ($pace)');
      }
      if (slow.isNotEmpty) {
        fitWarnings.add('Высокая линия обороны: низкая скорость у ${slow.take(3).join(', ')} — риск рывков за спину.');
      }
    }
    if (effectivePlan.pressing == 2) {
      final weakStamina = <String>[];
      for (final slot in resolved.outfield) {
        final stamina = slot.player.attributes['stamina'] ?? 0;
        if (stamina < 11) weakStamina.add('${slot.player.shortName} ($stamina)');
      }
      if (weakStamina.isNotEmpty) {
        fitWarnings.add('Высокий прессинг: выносливость ниже комфортной у ${weakStamina.take(3).join(', ')} — рискуют выдохнуться.');
      }
    }
    if (effectivePlan.passingStyle == 0) {
      final weakPassing = <String>[];
      for (final slot in resolved.slots.where((slot) => slot.slot != 'GK')) {
        final passing = slot.player.attributes['passing'] ?? 0;
        if (passing < 12) weakPassing.add('${slot.player.shortName} ($passing)');
      }
      if (weakPassing.isNotEmpty) {
        fitWarnings.add('Короткий пас под давлением: низкий пас у ${weakPassing.take(3).join(', ')} — возможны потери.');
      }
    }

    final baseXg = userExpected.xg;
    final baseOppXg = opponentExpected.xg;
    final basePossession = userExpected.possession;
    final suggestions = <TacticSuggestion>[
      for (final rec in analysis.recommendations.take(4))
        TacticSuggestion(
          title: rec.title,
          rationale: rec.rationale,
          changes: rec.changes,
          plan: rec.plan,
          expectedEffect:
              'xG ${formatMetricNumber(baseXg)} → ${formatMetricNumber(rec.userXg)} (${formatMetricSigned(rec.deltaUserXg)}), '
              'у соперника ${formatMetricNumber(baseOppXg)} → ${formatMetricNumber(rec.opponentXg)} '
              '(${formatMetricSigned(-rec.deltaOpponentXg)}); владение ${(basePossession * 100).round()}% → '
              '${(rec.userPossession * 100).round()}%. ${rec.confidenceLabel}.',
          risk: rec.riskLabel,
        ),
    ];

    return TacticsReport(
      clubId: state.clubId,
      planLabel: _planLabel(effectivePlan),
      opponentName: data.clubById(opponentId)?.name ?? opponentId,
      againstNextOpponent: againstNext,
      userXg: userExpected.xg,
      opponentXg: opponentExpected.xg,
      possession: userExpected.possession,
      winProbability: winProbability,
      strengths: List.unmodifiable(strengths),
      weaknesses: List.unmodifiable(weaknesses),
      fitWarnings: List.unmodifiable(fitWarnings),
      suggestions: List.unmodifiable(suggestions),
      recentTrends: List.unmodifiable(_recentTrends(state)),
      trainingAdvice: trainingAdvice(data, state),
    );
  }

  static TrainingAdvice trainingAdvice(GameData data, CareerState state) {
    final clubId = state.clubId;
    final tiredCount = <String>{};
    var rosterCount = 0;
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != clubId) continue;
      rosterCount++;
      if (ps.fitness < 74) tiredCount.add(entry.key);
    }
    if (tiredCount.length >= max(2, rosterCount ~/ 5)) {
      return TrainingAdvice(
        focusKey: 'recovery',
        reason: '${tiredCount.length} игроков основы с физикой ниже 74% — фокус «Восстановление» вернёт свежесть и снизит риск травм.',
      );
    }
    final recent = _userSummaries(state, clubId).take(3).toList();
    if (recent.isNotEmpty) {
      var goalsFor = 0;
      var goalsAgainst = 0;
      for (final summary in recent) {
        final isHome = summary.homeClubId == clubId;
        goalsFor += isHome ? summary.homeScore : summary.awayScore;
        goalsAgainst += isHome ? summary.awayScore : summary.homeScore;
      }
      if (recent.length >= 2 && goalsAgainst > goalsFor + 1) {
        return TrainingAdvice(
          focusKey: 'defense',
          reason: 'В последних ${recent.length} матчах пропущено $goalsAgainst, забито $goalsFor — фокус «Оборона» укрепит игру без мяча.',
        );
      }
      if (recent.length >= 2 && goalsFor < recent.length) {
        return TrainingAdvice(
          focusKey: 'attack',
          reason: 'Менее одного гола за матч в последних играх ($goalsFor за ${recent.length}) — фокус «Атака» улучшит завершение и движение без мяча.',
        );
      }
    }
    if (state.pressing == 2 || state.tempo == 2) {
      return TrainingAdvice(
        focusKey: 'physical',
        reason: 'Высокий прессинг или темп расходует больше сил — «Физподготовка» повысит выносливость и скорость.',
      );
    }
    return TrainingAdvice(
      focusKey: 'balanced',
      reason: 'Явных перекосов нет — сбалансированная работа поддерживает развитие всех качеств.',
    );
  }

  static String _referenceOpponentId(GameData data, Club userClub) {
    final candidates = data.clubsOfLeague(userClub.leagueId).where((club) => club.id != userClub.id).toList()
      ..sort((a, b) {
        final gapA = (a.reputation - userClub.reputation).abs();
        final gapB = (b.reputation - userClub.reputation).abs();
        final byGap = gapA.compareTo(gapB);
        if (byGap != 0) return byGap;
        return a.id.compareTo(b.id);
      });
    return candidates.isEmpty ? userClub.id : candidates.first.id;
  }

  static String _planLabel(TacticalPlan plan) {
    final mentality = mentalityLabelsRu[plan.mentality] ?? plan.mentality;
    return '${plan.formation} · $mentality · прессинг: ${pressingLabelsRu[plan.pressing.clamp(0, 2)]}';
  }

  static List<MatchSummary> _userSummaries(CareerState state, String clubId) {
    final result = state.matchSummaries.values
        .where((summary) => summary.homeClubId == clubId || summary.awayClubId == clubId)
        .toList()
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        if (byDate != 0) return byDate;
        return b.fixtureId.compareTo(a.fixtureId);
      });
    return result;
  }

  static List<String> _recentTrends(CareerState state) {
    final clubId = state.clubId;
    final summaries = _userSummaries(state, clubId);
    final trends = <String>[];
    if (summaries.isEmpty) {
      trends.add('Матчей в этой карьере ещё не было — оценка построена на модели состава и тактики.');
    } else {
      final recent = summaries.take(5).toList();
      var wins = 0;
      var draws = 0;
      var losses = 0;
      var goalsFor = 0;
      var goalsAgainst = 0;
      var lateConceded = 0;
      for (final summary in recent) {
        final isHome = summary.homeClubId == clubId;
        final gf = isHome ? summary.homeScore : summary.awayScore;
        final ga = isHome ? summary.awayScore : summary.homeScore;
        goalsFor += gf;
        goalsAgainst += ga;
        if (gf > ga) {
          wins++;
        } else if (gf == ga) {
          draws++;
        } else {
          losses++;
        }
        final opponentId = isHome ? summary.awayClubId : summary.homeClubId;
        for (final goal in summary.goals) {
          if (goal.clubId == opponentId && goal.minute >= 60) lateConceded++;
        }
      }
      trends.add(
        'Последние ${recent.length} ${_matchesWord(recent.length)}: $wins ${_winsWord(wins)}, '
        '$draws ${_drawsWord(draws)}, $losses ${_lossesWord(losses)}; мячи $goalsFor:$goalsAgainst.',
      );
      if (lateConceded >= 2) {
        trends.add('Пропущено $lateConceded ${_goalsWord(lateConceded)} после 60-й минуты — следите за свежестью и делайте замены раньше.');
      }
      if (goalsAgainst > goalsFor + 1) {
        trends.add('Пропускаем больше, чем забиваем — уплотните блок или опустите линию обороны.');
      } else if (recent.length >= 3 && goalsFor < recent.length) {
        trends.add('Менее одного гола за матч — работайте над завершением и последним пасом.');
      }
    }
    for (final lesson in state.matchLessons.take(2)) {
      trends.add('Урок: $lesson');
    }
    return trends;
  }

  static String _matchesWord(int value) {
    final mod10 = value % 10;
    final mod100 = value % 100;
    if (mod10 == 1 && mod100 != 11) return 'матч';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'матча';
    return 'матчей';
  }

  static String _winsWord(int value) {
    final mod10 = value % 10;
    final mod100 = value % 100;
    if (mod10 == 1 && mod100 != 11) return 'победа';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'победы';
    return 'побед';
  }

  static String _drawsWord(int value) {
    final mod10 = value % 10;
    final mod100 = value % 100;
    if (mod10 == 1 && mod100 != 11) return 'ничья';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'ничьи';
    return 'ничьих';
  }

  static String _lossesWord(int value) {
    final mod10 = value % 10;
    final mod100 = value % 100;
    if (mod10 == 1 && mod100 != 11) return 'поражение';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'поражения';
    return 'поражений';
  }

  static String _goalsWord(int value) {
    final mod10 = value % 10;
    final mod100 = value % 100;
    if (mod10 == 1 && mod100 != 11) return 'гол';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'гола';
    return 'голов';
  }
}
