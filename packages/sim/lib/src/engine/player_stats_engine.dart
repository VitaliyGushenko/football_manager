import 'dart:math';

import '../match/match_engine.dart';
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';

/// Учёт статистики всех игроков (обеих команд) по итогам каждого матча:
/// выходы, старты, минуты, голы, ассисты, карточки и оценочный рейтинг.
class PlayerStatsEngine {
  const PlayerStatsEngine._();

  static void applyMatch(GameData data, CareerState state, MatchReport report) {
    final homeState = state.clubState(report.homeClubId);
    if (homeState != null) homeState.matchesPlayed += 1;
    final awayState = state.clubState(report.awayClubId);
    if (awayState != null) awayState.matchesPlayed += 1;

    _applyTeam(
      data: data,
      state: state,
      report: report,
      clubId: report.homeClubId,
      lineup: report.homeLineup,
      goalsFor: report.homeScore,
      goalsAgainst: report.awayScore,
    );
    _applyTeam(
      data: data,
      state: state,
      report: report,
      clubId: report.awayClubId,
      lineup: report.awayLineup,
      goalsFor: report.awayScore,
      goalsAgainst: report.homeScore,
    );
  }

  static void _applyTeam({
    required GameData data,
    required CareerState state,
    required MatchReport report,
    required String clubId,
    required List<String> lineup,
    required int goalsFor,
    required int goalsAgainst,
  }) {
    final goals = <String, int>{};
    final assists = <String, int>{};
    final yellow = <String, int>{};
    final red = <String, int>{};

    for (final event in report.events) {
      if (event.clubId != clubId) continue;
      if (event.type == MatchEventType.goal) {
        final pid = event.playerId;
        if (pid != null) goals[pid] = (goals[pid] ?? 0) + 1;
        final aid = event.assistPlayerId;
        if (aid != null) assists[aid] = (assists[aid] ?? 0) + 1;
      } else if (event.type == MatchEventType.yellowCard) {
        final pid = event.playerId;
        if (pid != null) yellow[pid] = (yellow[pid] ?? 0) + 1;
      } else if (event.type == MatchEventType.redCard) {
        final pid = event.playerId;
        if (pid != null) red[pid] = (red[pid] ?? 0) + 1;
      }
    }

    final minutes = <String, int>{for (final id in lineup) id: 90};
    final appeared = <String>{...lineup};
    final started = <String>{...lineup};
    for (final event in report.events) {
      if (event.clubId != clubId) continue;
      if (event.type == MatchEventType.substitution) {
        final minute = event.minute.clamp(1, 90);
        final remaining = 90 - minute;
        final outId = event.playerId;
        final inId = event.playerInId;
        if (outId != null && minutes.containsKey(outId)) {
          minutes[outId] = max(0, (minutes[outId] ?? 90) - remaining);
        }
        if (inId != null) {
          minutes[inId] = (minutes[inId] ?? 0) + remaining;
          appeared.add(inId);
        }
      } else if (event.type == MatchEventType.redCard) {
        final pid = event.playerId;
        if (pid != null && minutes.containsKey(pid)) {
          final minute = event.minute.clamp(1, 90);
          minutes[pid] = max(0, (minutes[pid] ?? 90) - (90 - minute));
        }
      }
    }

    final participants = <String>{
      ...minutes.keys,
      ...goals.keys,
      ...assists.keys,
      ...yellow.keys,
      ...red.keys,
    };
    for (final playerId in participants) {
      final ps = state.players[playerId];
      if (ps == null) continue;
      final played = appeared.contains(playerId);
      final mins = (minutes[playerId] ?? 0).clamp(0, 90);
      if (played) {
        ps.appearances += 1;
        ps.starts += started.contains(playerId) ? 1 : 0;
        ps.minutesPlayed += mins;
      }
      final g = goals[playerId] ?? 0;
      final a = assists[playerId] ?? 0;
      final y = yellow[playerId] ?? 0;
      final r = red[playerId] ?? 0;
      ps.goals += g;
      ps.assists += a;
      ps.yellowCards += y;
      ps.redCards += r;

      final rating = report.ratings[playerId] ??
          _estimateRating(
            data: data,
            state: state,
            report: report,
            playerId: playerId,
            started: started.contains(playerId),
            minutes: mins,
            goals: g,
            assists: a,
            yellow: y,
            red: r,
            goalsFor: goalsFor,
            goalsAgainst: goalsAgainst,
          );
      ps.ratingSum += rating;
      ps.ratingCount += 1;
    }
  }

  /// Оценка за матч для быстрых матчей ИИ (когда движок не считает рейтинги).
  static double _estimateRating({
    required GameData data,
    required CareerState state,
    required MatchReport report,
    required String playerId,
    required bool started,
    required int minutes,
    required int goals,
    required int assists,
    required int yellow,
    required int red,
    required int goalsFor,
    required int goalsAgainst,
  }) {
    final player = data.playerById(playerId);
    final role = player?.positionGroup ?? 'MID';
    final resultBonus = goalsFor > goalsAgainst ? 0.4 : (goalsFor == goalsAgainst ? 0.0 : -0.35);
    var value = 6.2 + resultBonus;
    value += goals * 1.1;
    value += assists * 0.55;
    value -= yellow * 0.2;
    value -= red * 1.2;
    if (goalsAgainst == 0 && role == 'GK') value += 0.5;
    if (goalsAgainst == 0 && role == 'DEF') value += 0.3;
    if (role == 'GK') value -= goalsAgainst * 0.15;
    if (role == 'DEF') value -= goalsAgainst * 0.08;
    if (!started && minutes == 0) value -= 0.2;
    value += ((minutes / 90) - 0.6) * 0.25;
    final rng = Random(stableHash('stat_rating|${report.fixtureId}|$playerId|${state.season}'));
    value += rng.nextDouble() * 0.8 - 0.35;
    return (value.clamp(4.5, 9.9) * 10).round() / 10.0;
  }
}
