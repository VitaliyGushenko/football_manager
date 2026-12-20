import 'dart:math';

import '../match/match_engine.dart';
import '../models/board_objective.dart';
import '../models/career_state.dart';
import '../models/cup_competition.dart';
import '../models/european_competition.dart';
import '../models/game_data.dart';
import '../transfer/transfer_engine.dart';
import 'cup_engine.dart';
import 'league_table.dart';

class BoardSeasonEvaluation {
  const BoardSeasonEvaluation({
    required this.objectiveMet,
    required this.confidenceDelta,
    required this.confidence,
    required this.dismissed,
    required this.verdict,
    required this.finalPosition,
    this.cupObjectiveMet,
    this.euroObjectiveMet,
  });

  final bool objectiveMet;
  final int confidenceDelta;
  final int confidence;
  final bool dismissed;
  final String verdict;
  final int finalPosition;
  final bool? cupObjectiveMet;
  final bool? euroObjectiveMet;
}

/// Совет директоров: цели на сезон, доверие, оценка итогов и увольнение.
class BoardEngine {
  const BoardEngine._();

  static void assignObjective(GameData data, CareerState state) {
    final club = data.clubById(state.clubId);
    if (club == null) return;
    final objective = BoardObjectiveRules.objectiveFor(data, club.leagueId, club.id);
    state.objectiveType = objective.type;
    state.objectiveText = objective.text;
    state.objectiveTarget = objective.target;

    // Цель по национальному кубку.
    state.cupObjectiveText = '';
    state.cupObjectiveTargetRound = 0;
    final cup = CupEngine.cupForClub(data, club.id);
    if (cup != null) {
      final clubCount = cup.leagueIds.fold<int>(
        0,
        (sum, leagueId) => sum + (data.leagueById(leagueId)?.clubIds.length ?? 0),
      );
      if (clubCount >= 4) {
        final totalRounds = CupBracket.totalRounds(clubCount);
        final rep = club.reputation;
        final target = rep >= 84
            ? totalRounds
            : rep >= 76
                ? max(1, totalRounds - 1)
                : rep >= 68
                    ? max(1, totalRounds - 2)
                    : max(1, totalRounds - 3);
        final label = target >= totalRounds ? 'финала' : CupBracket.roundLabel(target, clubCount).toLowerCase();
        state.cupObjectiveTargetRound = target;
        state.cupObjectiveText = '${cup.name}: дойти до $label';
      }
    }

    // Цель по еврокубку (если клуб участвует в текущем сезоне).
    state.euroObjectiveText = '';
    state.euroObjectiveTargetStage = '';
    EuropeanCompetition? euroComp;
    for (final comp in europeanCompetitions) {
      final fixtures = data.fixturesOfLeague(comp.id);
      final playsHere = fixtures.any(
        (fixture) =>
            fixture.season == state.season &&
            (fixture.homeClubId == club.id || fixture.awayClubId == club.id),
      );
      if (playsHere) {
        euroComp = comp;
        break;
      }
    }
    if (euroComp != null) {
      final rep = club.reputation;
      final String stage;
      final String text;
      if (euroComp.tier == 1 && rep >= 82) {
        stage = 'qf';
        text = '${euroComp.name}: дойти до 1/4 финала';
      } else if ((euroComp.tier == 1 && rep >= 72) || (euroComp.tier == 2 && rep >= 76)) {
        stage = 'r16';
        text = '${euroComp.name}: выйти в 1/8 финала';
      } else {
        stage = 'playoff';
        text = '${euroComp.name}: выйти из общего этапа';
      }
      state.euroObjectiveTargetStage = stage;
      state.euroObjectiveText = text;
    }
  }

  static int _cupReachedRound(GameData data, CareerState state, String clubId) {
    final cup = CupEngine.cupForClub(data, clubId);
    if (cup == null) return 0;
    var best = 0;
    for (final fixture in data.fixturesOfLeague(cup.id)) {
      if (fixture.season != state.season) continue;
      if (fixture.homeClubId != clubId && fixture.awayClubId != clubId) continue;
      if (!state.results.containsKey(fixture.id)) continue;
      if (fixture.round > best) best = fixture.round;
    }
    return best;
  }

  static const Map<String, int> _euroStageRank = {
    'league': 0,
    'playoff': 1,
    'r16': 2,
    'qf': 3,
    'sf': 4,
    'final': 5,
  };

  static int _euroReachedRank(GameData data, CareerState state, String clubId) {
    var best = -1;
    for (final comp in europeanCompetitions) {
      for (final fixture in data.fixturesOfLeague(comp.id)) {
        if (fixture.season != state.season) continue;
        if (fixture.homeClubId != clubId && fixture.awayClubId != clubId) continue;
        if (!state.results.containsKey(fixture.id)) continue;
        final stage = fixture.stage ?? 'league';
        final rank = _euroStageRank[stage] ?? 0;
        if (rank > best) best = rank;
      }
    }
    return best;
  }

  static int currentLeaguePosition(GameData data, CareerState state) {
    final club = data.clubById(state.clubId);
    if (club == null) return 1;
    final table = LeagueTable.compute(data, state, club.leagueId);
    final index = table.indexWhere((row) => row.clubId == state.clubId);
    return index < 0 ? 1 : index + 1;
  }

  static void adjustConfidence(CareerState state, int delta, {String? reason, DateTime? date}) {
    final before = state.boardConfidence;
    final after = (before + delta).clamp(0, 100);
    state.boardConfidence = after;
    final actualDelta = after - before;
    if (actualDelta != 0) {
      state.recordBoardConfidenceEvent(
        delta: actualDelta,
        confidenceAfter: after,
        reason: reason ?? 'Изменение оценки совета директоров',
        date: date,
      );
    }
  }

  /// Реакция совета на результат матча пользователя.
  static void onUserMatch(CareerState state, MatchReport report) {
    if (state.careerOver) return;
    final isHome = report.homeClubId == state.clubId;
    final goalsFor = isHome ? report.homeScore : report.awayScore;
    final goalsAgainst = isHome ? report.awayScore : report.homeScore;
    var delta = goalsFor > goalsAgainst ? 2 : (goalsFor == goalsAgainst ? 0 : -2);
    if (goalsFor - goalsAgainst >= 3) delta += 1;
    if (goalsAgainst - goalsFor >= 3) delta -= 1;
    if (delta != 0) {
      final outcome = goalsFor > goalsAgainst ? 'победа' : (goalsFor == goalsAgainst ? 'ничья' : 'поражение');
      adjustConfidence(
        state,
        delta,
        reason: 'Результат матча: $outcome $goalsFor:$goalsAgainst',
      );
    }
  }

  /// Еженедельный обзор: позиция в таблице относительно цели и финансы клуба.
  static void weeklyReview(GameData data, CareerState state, DateTime date) {
    if (state.careerOver) return;
    final club = data.clubById(state.clubId);
    if (club == null) return;
    final league = data.leagueById(club.leagueId);
    if (league == null) return;
    final table = LeagueTable.compute(data, state, club.leagueId);
    final index = table.indexWhere((row) => row.clubId == state.clubId);
    if (index < 0) return;
    if (table[index].played < 3) return;
    final position = index + 1;
    final target = state.objectiveTarget;
    final n = table.length;
    var delta = 0;
    final reasons = <String>[];
    if (position <= target) {
      // Недельный плюс ограничен +1: серия хороших недель не должна
      // перекрывать систематическое невыполнение главной цели сезона.
      delta += 1;
      reasons.add('Позиция в таблице ($position-е место) соответствует цели');
    }
    final behindBy = position - target;
    if (behindBy > max(2, (n - target) ~/ 3)) {
      // Недельный штраф остаётся умеренным: систематический провал гасится
      // итоговой оценкой сезона и счётчиком пропущенных целей, а не серией
      // недельных обзоров, иначе даже топ-клуб рискует увольнением за
      // один неудачный отрезок.
      delta -= behindBy >= 12 ? 2 : 1;
      reasons.add('Отставание от цели в таблице ($position-е место)');
    }
    final clubState = state.clubState(state.clubId);
    if (clubState != null) {
      if (clubState.balanceEur < 0) {
        delta -= 1;
        reasons.add('Отрицательный баланс клуба');
      }
      final wages = TransferEngine.wageBill(state, state.clubId);
      if (clubState.wageBudgetEurPerWeek > 0 && wages > clubState.wageBudgetEurPerWeek) {
        delta -= 1;
        reasons.add('Превышение зарплатного бюджета');
      }
    }
    if (delta != 0) {
      adjustConfidence(
        state,
        delta,
        reason: reasons.isEmpty ? 'Еженедельный обзор совета' : 'Еженедельный обзор: ${reasons.join('; ')}',
        date: date,
      );
    }
  }

  /// Оценка итогов сезона. Может завершить карьеру увольнением.
  static BoardSeasonEvaluation evaluateSeason(
    GameData data,
    CareerState state, {
    required String leagueId,
    required int finalPosition,
  }) {
    final league = data.leagueById(leagueId);
    final n = league?.clubIds.length ?? 20;
    final target = state.objectiveTarget;
    final objectiveMet = finalPosition <= target;
    final previousMisses = state.boardObjectiveMisses;
    // Повторное невыполнение цели усиливает давление, но не увольняет
    // автоматически: решение всегда объясняется доверием, вылетом или
    // провалом ниже порога, а не противоречит высокому доверию.
    final repeatMissPenalty = !objectiveMet && previousMisses >= 1 ? 3 : 0;
    final int delta;
    if (objectiveMet) {
      delta = finalPosition == 1 && target > 1 ? 10 : 8;
    } else {
      delta = -min(25, max(4, (finalPosition - target) * 2)) - repeatMissPenalty;
    }

    // Дополнительные цели совета: кубок и еврокубок.
    bool? cupMet;
    bool? euroMet;
    final secondaryNotes = <String>[];
    var secondaryDelta = 0;
    if (state.cupObjectiveText.isNotEmpty && state.cupObjectiveTargetRound > 0) {
      final reached = _cupReachedRound(data, state, state.clubId);
      cupMet = reached >= state.cupObjectiveTargetRound;
      secondaryDelta += cupMet ? 2 : -1;
      secondaryNotes.add('${state.cupObjectiveText}: ${cupMet ? 'выполнено' : 'не выполнено'}');
    }
    if (state.euroObjectiveText.isNotEmpty && state.euroObjectiveTargetStage.isNotEmpty) {
      final targetRank = _euroStageRank[state.euroObjectiveTargetStage] ?? 0;
      final reachedRank = _euroReachedRank(data, state, state.clubId);
      euroMet = reachedRank >= targetRank;
      secondaryDelta += euroMet ? 3 : -2;
      secondaryNotes.add('${state.euroObjectiveText}: ${euroMet ? 'выполнено' : 'не выполнено'}');
    }
    final totalDelta = delta + secondaryDelta;
    final confidence = (state.boardConfidence + totalDelta).clamp(0, 100);
    // Автоматическое увольнение за вылет применяется только в лигах,
    // где вылет реально существует в правилах турнира.
    final actualRelegationSpots = league?.relegationSpots ?? 0;
    final actuallyRelegated =
        league != null && actualRelegationSpots > 0 && finalPosition > n - actualRelegationSpots;
    final missedBadly = finalPosition - target >= 8;
    final dismissed = confidence <= 20 ||
        missedBadly ||
        actuallyRelegated;
    state.boardObjectiveMisses = objectiveMet ? 0 : previousMisses + 1;
    final before = state.boardConfidence;
    state.boardConfidence = confidence;
    final actualDelta = confidence - before;
    if (actualDelta != 0) {
      state.recordBoardConfidenceEvent(
        delta: actualDelta,
        confidenceAfter: confidence,
        reason: '${objectiveMet ? 'Итоги сезона: цель выполнена' : 'Итоги сезона: цель не выполнена'}'
            ' ($finalPosition-е место)'
            '${secondaryNotes.isEmpty ? '' : '; ${secondaryNotes.join('; ')}'}',
      );
    }

    final String verdict;
    final secondaryText = secondaryNotes.isEmpty ? '' : '\n${secondaryNotes.join('. ')}.';
    final streakText = !objectiveMet && previousMisses >= 1
        ? ' Главная цель не выполнена второй сезон подряд.'
        : '';
    if (objectiveMet) {
      verdict = 'Цель сезона «${state.objectiveText}» выполнена: итоговое $finalPosition-е место '
          'при цели не ниже $target-го. Доверие совета директоров: $confidence%.$secondaryText';
    } else if (dismissed) {
      final String reason;
      if (actuallyRelegated) {
        reason = 'Клуб покинул лигу, и совет директоров принял решение расторгнуть контракт.';
      } else if (confidence <= 20) {
        reason = 'Доверие совета директоров исчерпано ($confidence%) — контракт расторгнут.';
      } else {
        reason = 'Совет директоров счёл отставание от цели недопустимым и принял решение расторгнуть контракт.';
      }
      verdict = 'Цель сезона «${state.objectiveText}» не выполнена: итоговое $finalPosition-е место '
          'при цели не ниже $target-го. $reason$streakText$secondaryText';
    } else {
      verdict = 'Цель сезона «${state.objectiveText}» не выполнена: итоговое $finalPosition-е место '
          'при цели не ниже $target-го. Доверие совета директоров снизилось до $confidence%, '
          'но кредит доверия сохранён.$streakText$secondaryText';
    }

    // Само увольнение обрабатывает SeasonEngine: тренер покидает клуб,
    // но карьера может продолжиться в другом клубе по предложениям.
    return BoardSeasonEvaluation(
      objectiveMet: objectiveMet,
      confidenceDelta: totalDelta,
      confidence: confidence,
      dismissed: dismissed,
      verdict: verdict,
      finalPosition: finalPosition,
      cupObjectiveMet: cupMet,
      euroObjectiveMet: euroMet,
    );
  }
}
