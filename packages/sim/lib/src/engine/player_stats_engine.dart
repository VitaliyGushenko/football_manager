import 'dart:math';

import '../match/match_engine.dart';
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/news_models.dart';
import '../models/player_career.dart';
import '../models/statistics.dart';
import 'cohesion_engine.dart';
import 'player_career_engine.dart';

/// Послематчевые последствия для игроков обеих команд (пользователя и ИИ):
/// статистика (выходы, старты, минуты, голы, ассисты, карточки, рейтинг),
/// усталость, травмы, дисквалификации, мораль и форма.
class PlayerStatsEngine {
  const PlayerStatsEngine._();

  static void applyMatch(
    GameData data,
    CareerState state,
    MatchReport report, {
    List<InboxMessage>? inbox,
    DateTime? date,
    Fixture? fixture,
  }) {
    final competitionId = fixture?.leagueId;
    if (fixture != null) _recordSummary(state, report, fixture);
    final homeState = state.clubState(report.homeClubId);
    if (homeState != null) homeState.matchesPlayed += 1;
    final awayState = state.clubState(report.awayClubId);
    if (awayState != null) awayState.matchesPlayed += 1;

    // Дисквалифицированные до этого матча игроки пропускают его и сокращают
    // срок на один матч. Удаления и горчичники этого матча — уже после снимка.
    final suspendedBefore = <String, List<String>>{};
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != null && ps.suspensionMatches > 0) {
        suspendedBefore.putIfAbsent(ps.clubId!, () => <String>[]).add(entry.key);
      }
    }

    final rng = Random(stableHash('match_effects|${report.fixtureId}|${state.season}|${state.careerSeed}'));
    _applyTeam(
      data: data,
      state: state,
      report: report,
      rng: rng,
      inbox: inbox,
      date: date,
      clubId: report.homeClubId,
      lineup: report.homeLineup,
      goalsFor: report.homeScore,
      goalsAgainst: report.awayScore,
      suspendedBefore: suspendedBefore[report.homeClubId] ?? const <String>[],
      competitionId: competitionId,
      recordCohesion: fixture != null,
    );
    _applyTeam(
      data: data,
      state: state,
      report: report,
      rng: rng,
      inbox: inbox,
      date: date,
      clubId: report.awayClubId,
      lineup: report.awayLineup,
      goalsFor: report.awayScore,
      goalsAgainst: report.homeScore,
      suspendedBefore: suspendedBefore[report.awayClubId] ?? const <String>[],
      competitionId: competitionId,
      recordCohesion: fixture != null,
    );
    if (fixture != null && (state.clubId == report.homeClubId || state.clubId == report.awayClubId)) {
      CohesionEngine.recordTacticUse(state);
      if (state.mode == CareerMode.player) {
        PlayerCareerEngine.recordMatch(data, state, report, fixture);
      }
    }
  }

  /// Сохраняет компактную сводку матча (счёт, авторы голов, карточки, составы
  /// матчей пользователя) для истории, журнала игрока и матч-центра.
  static void _recordSummary(CareerState state, MatchReport report, Fixture fixture) {
    final result = state.results[report.fixtureId];
    final goals = <MatchGoal>[];
    final cards = <MatchCard>[];
    for (final event in report.events) {
      final clubId = event.clubId;
      if (clubId == null) continue;
      if (event.type == MatchEventType.goal) {
        goals.add(MatchGoal(
          minute: event.minute,
          clubId: clubId,
          playerId: event.playerId,
          assistPlayerId: event.assistPlayerId,
        ));
      } else if (event.type == MatchEventType.yellowCard || event.type == MatchEventType.redCard) {
        cards.add(MatchCard(
          minute: event.minute,
          clubId: clubId,
          playerId: event.playerId,
          red: event.type == MatchEventType.redCard,
        ));
      }
    }
    state.matchSummaries[report.fixtureId] = MatchSummary(
      fixtureId: report.fixtureId,
      competitionId: fixture.leagueId,
      date: fixture.date,
      homeClubId: report.homeClubId,
      awayClubId: report.awayClubId,
      homeScore: report.homeScore,
      awayScore: report.awayScore,
      shootoutHome: result?.shootoutHome,
      shootoutAway: result?.shootoutAway,
      attendance: report.attendance,
      goals: List.unmodifiable(goals),
      cards: List.unmodifiable(cards),
      homeLineup: report.detailed ? List.unmodifiable(report.homeLineup) : const [],
      awayLineup: report.detailed ? List.unmodifiable(report.awayLineup) : const [],
    );
  }

  static void _applyTeam({
    required GameData data,
    required CareerState state,
    required MatchReport report,
    required Random rng,
    required List<InboxMessage>? inbox,
    required DateTime? date,
    required String clubId,
    required List<String> lineup,
    required int goalsFor,
    required int goalsAgainst,
    required List<String> suspendedBefore,
    String? competitionId,
    bool recordCohesion = false,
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

    final ratings = <String, double>{};
    for (final playerId in participants) {
      ratings[playerId] = report.ratings[playerId] ??
          _estimateRating(
            data: data,
            state: state,
            report: report,
            playerId: playerId,
            started: started.contains(playerId),
            minutes: (minutes[playerId] ?? 0).clamp(0, 90),
            goals: goals[playerId] ?? 0,
            assists: assists[playerId] ?? 0,
            yellow: yellow[playerId] ?? 0,
            red: red[playerId] ?? 0,
            goalsFor: goalsFor,
            goalsAgainst: goalsAgainst,
          );
    }

    final isUserClub = clubId == state.clubId;
    final resultBonus = goalsFor > goalsAgainst ? 3.0 : (goalsFor == goalsAgainst ? 0.0 : -3.0);
    for (final playerId in participants) {
      final ps = state.players[playerId];
      if (ps == null) continue;
      final rating = ratings[playerId]!;
      final played = appeared.contains(playerId);
      final compLine = competitionId == null
          ? null
          : ps.competitionStats.putIfAbsent(competitionId, CompStatLine.new);
      if (played) {
        final mins = (minutes[playerId] ?? 0).clamp(0, 90);
        ps.appearances += 1;
        ps.starts += started.contains(playerId) ? 1 : 0;
        ps.minutesPlayed += mins;
        if (compLine != null) {
          compLine.appearances += 1;
          if (started.contains(playerId)) compLine.starts += 1;
          compLine.minutes += mins;
        }
        if (ps.appearances == 1 && isUserClub) {
          final effectiveDate = date ?? state.date;
          final storyId = 'story:debut:$playerId:${report.fixtureId}';
          final transferredIn = state.transferHistory.any(
            (record) =>
                record.playerId == playerId &&
                record.toClubId == clubId &&
                record.date.compareTo(isoDate(effectiveDate)) <= 0,
          );
          if (transferredIn &&
              !state.newsFeed.any((article) => article.storyId == storyId) &&
              !state.mediaMemory.hasRecentStory(storyId)) {
            final player = data.playerById(playerId);
            final clubName = data.clubById(clubId)?.name ?? 'клуб';
            final name = player?.shortName ?? 'Игрок';
            state.mediaMemory.rememberStory(storyId);
            state.addArticle(
              category: 'club',
              headline: 'Дебют: $name впервые сыграл за $clubName',
              lead: '$name провёл первый матч за $clubName после перехода.',
              body: '$name впервые вышел на поле в составе $clubName. '
                  'Болельщики и тренерский штаб получили возможность оценить новичка в официальной игре.',
              outletId: 'club',
              storyId: storyId,
              threadId: 'thread:transfer:$playerId',
              relatedClubIds: [clubId],
              relatedPlayerIds: [playerId],
              fixtureId: report.fixtureId,
              date: effectiveDate,
            );
          }
        }
        // Усталость: тем больше, чем больше минут сыграно.
        final drain = 2.0 + mins * (0.14 + rng.nextDouble() * 0.06);
        ps.addFitness(-drain);
        ps.addMorale(resultBonus + (rating - 6.5) * 1.5);
        ps.addForm((rating - 6.5) / 10 + (goalsFor > goalsAgainst ? 0.05 : (goalsFor < goalsAgainst ? -0.05 : 0.0)));
      }
      ps.ratingSum += rating;
      ps.ratingCount += 1;
      if (compLine != null) {
        compLine.ratingSum += rating;
        compLine.ratingCount += 1;
      }
    }

    for (final event in report.events) {
      if (event.clubId != clubId) continue;
      final pid = event.playerId;
      if (pid != null) {
        final ps = state.players[pid];
        if (ps != null) {
          final compLine = competitionId == null
              ? null
              : ps.competitionStats.putIfAbsent(competitionId, CompStatLine.new);
          switch (event.type) {
            case MatchEventType.goal:
              ps.goals += 1;
              if (compLine != null) compLine.goals += 1;
              ps.addMorale(2);
              ps.addForm(0.08);
              break;
            case MatchEventType.yellowCard:
              ps.yellowCards += 1;
              if (compLine != null) compLine.yellowCards += 1;
              while (ps.yellowCards >= 5) {
                ps.yellowCards -= 5;
                ps.suspensionMatches += 1;
                if (isUserClub && inbox != null) {
                  inbox.add(state.addInboxMessage(
                    category: 'squad',
                    title: 'Дисквалификация: ${event.playerName ?? 'игрок'}',
                    body: 'Пять жёлтых карточек — пропуск следующего матча.',
                    requiresAction: true,
                    actionType: 'squad',
                    targetId: pid,
                    date: date,
                  ));
                }
              }
              break;
            case MatchEventType.redCard:
              ps.redCards += 1;
              if (compLine != null) compLine.redCards += 1;
              ps.suspensionMatches += 2;
              ps.addMorale(-5);
              if (isUserClub && inbox != null) {
                inbox.add(state.addInboxMessage(
                  category: 'squad',
                  title: 'Красная карточка: ${event.playerName ?? 'игрок'}',
                  body: 'Игрок дисквалифицирован на 2 матча.',
                  requiresAction: true,
                  actionType: 'squad',
                  targetId: pid,
                  date: date,
                ));
              }
              break;
            case MatchEventType.injury:
              final baseWeeks = event.weeks ?? 1;
              final clubId = ps.clubId;
              final medicalLevel = clubId == null ? 1 : (state.clubState(clubId)?.medicalLevel ?? 1);
              final weeks = baseWeeks <= 1
                  ? 1
                  : max(1, (baseWeeks * (1.0 - 0.07 * (medicalLevel - 1))).round());
              final wasInjured = ps.injuryWeeks > 0;
              ps.injuryWeeks = max(ps.injuryWeeks, weeks);
              ps.injuryTotalWeeks = wasInjured ? max(ps.injuryTotalWeeks, weeks) : weeks;
              ps.injuryReturnDate = null;
              ps.addMorale(-4);
              if (isUserClub && inbox != null) {
                inbox.add(state.addInboxMessage(
                  category: 'injury',
                  title: 'Травма: ${event.playerName ?? 'игрок'}',
                  body: 'Игрок выбыл на $weeks нед.',
                  requiresAction: true,
                  actionType: 'squad',
                  targetId: pid,
                  date: date,
                ));
              }
              break;
            default:
              break;
          }
        }
      }
      if (event.type == MatchEventType.goal) {
        final assistId = event.assistPlayerId;
        if (assistId != null) {
          final assistPs = state.players[assistId];
          if (assistPs != null) {
            assistPs.assists += 1;
            if (competitionId != null) {
              assistPs.competitionStats.putIfAbsent(competitionId, CompStatLine.new).assists += 1;
            }
            assistPs.addMorale(1);
            assistPs.addForm(0.04);
          }
        }
      }
    }

    for (final playerId in suspendedBefore) {
      final ps = state.players[playerId];
      if (ps != null && ps.suspensionMatches > 0) ps.suspensionMatches -= 1;
    }

    if (recordCohesion) {
      final teamMinutes = <String, int>{};
      for (final playerId in appeared) {
        final mins = (minutes[playerId] ?? 0).clamp(0, 90);
        if (mins > 0) teamMinutes[playerId] = mins;
      }
      if (teamMinutes.length >= 2) {
        CohesionEngine.recordTeamMatch(state, clubId, teamMinutes);
      }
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
    final rng = Random(stableHash('stat_rating|${report.fixtureId}|$playerId|${state.season}|${state.careerSeed}'));
    value += rng.nextDouble() * 0.8 - 0.35;
    return (value.clamp(4.5, 9.9) * 10).round() / 10.0;
  }
}
