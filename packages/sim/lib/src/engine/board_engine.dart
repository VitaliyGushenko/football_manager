import 'dart:math';

import '../match/match_engine.dart';
import '../models/board_objective.dart';
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../transfer/transfer_engine.dart';
import 'league_table.dart';

class BoardSeasonEvaluation {
  const BoardSeasonEvaluation({
    required this.objectiveMet,
    required this.confidenceDelta,
    required this.confidence,
    required this.dismissed,
    required this.verdict,
    required this.finalPosition,
  });

  final bool objectiveMet;
  final int confidenceDelta;
  final int confidence;
  final bool dismissed;
  final String verdict;
  final int finalPosition;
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
      delta += 1;
      reasons.add('Позиция в таблице ($position-е место) соответствует цели');
      if (position <= max(1, target - 2) && target > 1) {
        delta += 1;
        reasons.add('Идём с запасом выше цели');
      }
    }
    if (position > target + max(2, (n - target) ~/ 3)) {
      delta -= 1;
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
    final int delta;
    if (objectiveMet) {
      delta = finalPosition == 1 && target > 1 ? 10 : 8;
    } else {
      delta = -min(15, max(2, finalPosition - target));
    }
    final confidence = (state.boardConfidence + delta).clamp(0, 100);
    final rel = league == null ? 3 : BoardObjectiveRules.effectiveRelegationSpots(league);
    final relegated = finalPosition > n - rel;
    final missedBadly = finalPosition - target >= 8;
    final dismissed = confidence <= 20 || missedBadly || (state.objectiveType == 'avoidRelegation' && relegated);
    final before = state.boardConfidence;
    state.boardConfidence = confidence;
    final actualDelta = confidence - before;
    if (actualDelta != 0) {
      state.recordBoardConfidenceEvent(
        delta: actualDelta,
        confidenceAfter: confidence,
        reason: objectiveMet
            ? 'Итоги сезона: цель выполнена ($finalPosition-е место)'
            : 'Итоги сезона: цель не выполнена ($finalPosition-е место)',
      );
    }

    final String verdict;
    if (objectiveMet) {
      verdict = 'Цель сезона «${state.objectiveText}» выполнена: итоговое $finalPosition-е место '
          'при цели не ниже $target-го. Доверие совета директоров: $confidence%.';
    } else if (dismissed) {
      final reason = state.objectiveType == 'avoidRelegation' && relegated
          ? 'Клуб покинул лигу, и совет директоров принял решение расторгнуть контракт.'
          : (missedBadly
              ? 'Совет директоров счёл провал сезона недопустимым и принял решение расторгнуть контракт.'
              : 'Доверие совета директоров исчерпано — контракт расторгнут.');
      verdict = 'Цель сезона «${state.objectiveText}» не выполнена: итоговое $finalPosition-е место '
          'при цели не ниже $target-го. $reason';
    } else {
      verdict = 'Цель сезона «${state.objectiveText}» не выполнена: итоговое $finalPosition-е место '
          'при цели не ниже $target-го. Доверие совета директоров снизилось до $confidence%, '
          'но кредит доверия сохранён.';
    }

    // Само увольнение обрабатывает SeasonEngine: тренер покидает клуб,
    // но карьера может продолжиться в другом клубе по предложениям.
    return BoardSeasonEvaluation(
      objectiveMet: objectiveMet,
      confidenceDelta: delta,
      confidence: confidence,
      dismissed: dismissed,
      verdict: verdict,
      finalPosition: finalPosition,
    );
  }
}
