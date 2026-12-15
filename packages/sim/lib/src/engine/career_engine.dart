import 'dart:math';

import '../match/match_engine.dart';
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../transfer/transfer_engine.dart';
import 'board_engine.dart';
import 'cup_engine.dart';
import 'league_table.dart';
import 'player_stats_engine.dart';
import 'progression_engine.dart';

class DaySummary {
  const DaySummary({
    required this.date,
    required this.fixturesPlayed,
    required this.userMatch,
    required this.news,
  });

  final DateTime date;
  final int fixturesPlayed;
  final MatchReport? userMatch;
  final List<NewsItem> news;
}

class AdvanceResult {
  const AdvanceResult({
    required this.daysAdvanced,
    required this.userMatch,
    required this.seasonFinished,
    required this.days,
  });

  final int daysAdvanced;
  final MatchReport? userMatch;
  final bool seasonFinished;
  final List<DaySummary> days;
}

/// Календарь, симуляция туров, восстановление и обновление состояния карьеры.
class CareerEngine {
  const CareerEngine._();

  static List<Fixture> fixturesOnDate(GameData data, DateTime date) {
    final target = isoDate(date);
    final result = <Fixture>[];
    for (final fixtures in data.fixturesByLeague.values) {
      for (final fixture in fixtures) {
        if (fixture.date == target) result.add(fixture);
      }
    }
    result.sort((a, b) {
      final byTime = (a.time ?? '').compareTo(b.time ?? '');
      if (byTime != 0) return byTime;
      return a.id.compareTo(b.id);
    });
    return result;
  }

  static bool isSeasonFinished(GameData data, CareerState state) {
    for (final fixtures in data.fixturesByLeague.values) {
      for (final fixture in fixtures) {
        if (!state.results.containsKey(fixture.id)) return false;
      }
    }
    return true;
  }

  static Fixture? nextUserFixture(GameData data, CareerState state) {
    final fixtures = [...data.fixturesOfClub(state.clubId)]..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        final byTime = (a.time ?? '').compareTo(b.time ?? '');
        if (byTime != 0) return byTime;
        return a.id.compareTo(b.id);
      });
    for (final fixture in fixtures) {
      if (!state.results.containsKey(fixture.id)) return fixture;
    }
    return null;
  }

  static List<TableRow> tableFor(GameData data, CareerState state, String leagueId) {
    return LeagueTable.compute(data, state, leagueId);
  }

  static FixtureResult recordResult(GameData data, CareerState state, Fixture fixture, int homeScore, int awayScore) {
    if (CupEngine.competitionForFixture(fixture) != null) {
      return CupEngine.recordResult(data, state, fixture, homeScore, awayScore);
    }
    return FixtureResult(homeScore: homeScore, awayScore: awayScore);
  }

  static Map<String, PlayerState> _userPlayers(CareerState state) => <String, PlayerState>{
        for (final entry in state.players.entries)
          if (entry.value.clubId == state.clubId) entry.key: entry.value,
      };

  /// Продвигает карьеру на один день и симулирует все матчи этого дня.
  static DaySummary advanceOneDay(GameData data, CareerState state) {
    final nextDate = DateTime(state.date.year, state.date.month, state.date.day).add(const Duration(days: 1));
    final fixtures = fixturesOnDate(data, nextDate);
    final news = <NewsItem>[];
    MatchReport? userMatch;
    var played = 0;

    final userPlayers = _userPlayers(state);
    final injuredBefore = userPlayers.entries.where((e) => e.value.injuryWeeks > 0).map((e) => e.key).toSet();
    final suspendedBefore = userPlayers.entries.where((e) => e.value.suspensionMatches > 0).map((e) => e.key).toSet();
    final availableBefore = userPlayers.entries.where((e) => e.value.isAvailable).map((e) => e.key).toSet();

    for (final fixture in fixtures) {
      if (state.results.containsKey(fixture.id)) continue;
      final isUserMatch = fixture.homeClubId == state.clubId || fixture.awayClubId == state.clubId;
      final report = MatchEngine.simulate(
        data: data,
        state: state,
        fixture: fixture,
        detailed: isUserMatch,
      );
      state.results[fixture.id] = recordResult(data, state, fixture, report.homeScore, report.awayScore);
      PlayerStatsEngine.applyMatch(data, state, report);
      played++;
      if (isUserMatch) {
        userMatch = report;
        _applyUserMatchEffects(data, state, report, news, nextDate, availableBefore);
      }
    }

    state.date = nextDate;
    _finishDay(
      data,
      state,
      nextDate,
      userMatch: userMatch,
      userPlayers: userPlayers,
      injuredBefore: injuredBefore,
      suspendedBefore: suspendedBefore,
    );

    return DaySummary(
      date: nextDate,
      fixturesPlayed: played,
      userMatch: userMatch,
      news: List.unmodifiable(news),
    );
  }

  /// Завершение дня: финансы, восстановление, дисквалификации, трансферы,
  /// следующее раунды кубков, недельные тренировки и обзор совета директоров.
  static void _finishDay(
    GameData data,
    CareerState state,
    DateTime date, {
    required MatchReport? userMatch,
    required Map<String, PlayerState> userPlayers,
    required Set<String> injuredBefore,
    required Set<String> suspendedBefore,
  }) {
    // Ежемесячные доходы и зарплаты пользовательского клуба, а также
    // ежемесячная оценка развития игроков всех остальных лиг.
    if (date.day == 1) {
      _applyMonthlyFinances(data, state, date);
      ProgressionEngine.monthly(data, state, date);
    }

    if (userMatch != null) {
      final isHome = userMatch.homeClubId == state.clubId;
      final userPlayedIds = <String>{};
      userPlayedIds.addAll(isHome ? userMatch.homeLineup : userMatch.awayLineup);
      for (final event in userMatch.events) {
        if (event.type == MatchEventType.substitution && event.clubId == state.clubId && event.playerInId != null) {
          userPlayedIds.add(event.playerInId!);
        }
      }
      for (final entry in userPlayers.entries) {
        if (userPlayedIds.contains(entry.key)) continue;
        entry.value.addFitness(2);
      }
    } else {
      for (final entry in userPlayers.entries) {
        if (entry.value.fitness < 100) entry.value.addFitness(3);
      }
    }

    for (final id in injuredBefore) {
      final ps = state.players[id];
      if (ps != null && ps.injuryWeeks > 0) ps.injuryWeeks -= 1;
    }

    if (userMatch != null) {
      for (final id in suspendedBefore) {
        final ps = state.players[id];
        if (ps != null && ps.suspensionMatches > 0) ps.suspensionMatches -= 1;
      }
    }

    // Трансферное окно: предложения по игрокам пользователя и сделки клубов ИИ.
    TransferEngine.processDailyAI(data, state);

    // Кубки: после завершения раунда достраиваем следующий.
    CupEngine.ensureNextRounds(data, state);

    // По понедельникам: тренировки клуба пользователя, недельная оценка
    // остальных клубов его лиги и еженедельный обзор совета директоров.
    if (date.weekday == DateTime.monday) {
      ProgressionEngine.weekly(data, state, date);
      BoardEngine.weeklyReview(data, state, date);
    }
  }

  static void _applyMonthlyFinances(GameData data, CareerState state, DateTime date) {
    final clubState = state.clubState(state.clubId);
    if (clubState == null) return;
    final club = data.clubById(state.clubId);
    final league = club == null ? null : data.leagueById(club.leagueId);
    final wages = (TransferEngine.wageBill(state, state.clubId) * 52 / 12).round();
    final reputation = club?.reputation ?? 60;
    final tv = (league?.tvRevenueEurPerSeason ?? 0) / 12;
    final commercial = reputation * reputation * 300;
    final revenue = max((tv + commercial).round(), (wages * 1.15).round());
    clubState.balanceEur += revenue - wages;
    state.addLedgerEntry(
      category: 'revenue',
      description: 'ТВ, спонсоры и коммерция',
      amountEur: revenue,
      date: date,
    );
    state.addLedgerEntry(
      category: 'wages',
      description: 'Зарплаты игроков за месяц',
      amountEur: -wages,
      date: date,
    );
  }

  /// Продвигает дни до дня матча пользователя, но НЕ симулирует его матч:
  /// остальные матчи этого дня уже сыграны, дата установлена на день матча.
  /// Используется для живого текстового матча с перерывом.
  static AdvanceResult advanceToKickoff(GameData data, CareerState state) {
    final days = <DaySummary>[];
    for (var guard = 0; guard < 400; guard++) {
      final fixture = nextUserFixture(data, state);
      if (fixture == null) {
        return AdvanceResult(
          daysAdvanced: days.length,
          userMatch: null,
          seasonFinished: isSeasonFinished(data, state),
          days: List.unmodifiable(days),
        );
      }
      final today = isoDate(state.date);
      if (fixture.date.compareTo(today) <= 0) {
        // Матч уже сегодня (например, сохранение загружено в день матча).
        return AdvanceResult(
          daysAdvanced: days.length,
          userMatch: null,
          seasonFinished: false,
          days: List.unmodifiable(days),
        );
      }
      final nextDate = DateTime(state.date.year, state.date.month, state.date.day).add(const Duration(days: 1));
      if (isoDate(nextDate).compareTo(fixture.date) < 0) {
        days.add(advanceOneDay(data, state));
        continue;
      }

      // День матча пользователя: симулируем остальные матчи дня, а все матчи
      // его клуба (включая возможный второй матч в тот же день) оставляем на LiveMatch.
      final fixtures = fixturesOnDate(data, nextDate);
      var played = 0;
      for (final other in fixtures) {
        if (other.homeClubId == state.clubId || other.awayClubId == state.clubId) continue;
        if (state.results.containsKey(other.id)) continue;
        final report = MatchEngine.simulate(data: data, state: state, fixture: other, detailed: false);
        state.results[other.id] = recordResult(data, state, other, report.homeScore, report.awayScore);
        PlayerStatsEngine.applyMatch(data, state, report);
        played++;
      }
      state.date = nextDate;
      days.add(DaySummary(date: nextDate, fixturesPlayed: played, userMatch: null, news: const []));
      return AdvanceResult(
        daysAdvanced: days.length,
        userMatch: null,
        seasonFinished: false,
        days: List.unmodifiable(days),
      );
    }
    return AdvanceResult(
      daysAdvanced: days.length,
      userMatch: null,
      seasonFinished: isSeasonFinished(data, state),
      days: List.unmodifiable(days),
    );
  }

  /// Применяет результат живого матча пользователя и завершает игровой день.
  /// Возвращает null, если матч не является ожидаемым матчем пользователя.
  static MatchReport? completePendingUserMatch(GameData data, CareerState state, MatchReport report) {
    final fixture = nextUserFixture(data, state);
    if (fixture == null || fixture.id != report.fixtureId) return null;
    if (state.results.containsKey(fixture.id)) return null;

    final date = parseIsoDate(fixture.date);
    if (date.isAfter(state.date)) state.date = date;
    final news = <NewsItem>[];
    final userPlayers = _userPlayers(state);
    final injuredBefore = userPlayers.entries.where((e) => e.value.injuryWeeks > 0).map((e) => e.key).toSet();
    final suspendedBefore = userPlayers.entries.where((e) => e.value.suspensionMatches > 0).map((e) => e.key).toSet();
    final availableBefore = userPlayers.entries.where((e) => e.value.isAvailable).map((e) => e.key).toSet();

    state.results[fixture.id] = recordResult(data, state, fixture, report.homeScore, report.awayScore);
    PlayerStatsEngine.applyMatch(data, state, report);
    _applyUserMatchEffects(data, state, report, news, date, availableBefore);

    // Если у клуба в этот же день есть ещё один матч, завершение дня выполним после него.
    final anotherToday = nextUserFixture(data, state)?.date == isoDate(date);
    if (anotherToday) {
      CupEngine.ensureNextRounds(data, state);
    } else {
      _finishDay(
        data,
        state,
        date,
        userMatch: report,
        userPlayers: userPlayers,
        injuredBefore: injuredBefore,
        suspendedBefore: suspendedBefore,
      );
    }
    return report;
  }

  /// Продвигает дни до ближайшего матча пользователя. Если матчей больше нет,
  /// доигрывает остаток сезона и возвращает `seasonFinished = true`.
  static AdvanceResult advanceToNextUserMatch(GameData data, CareerState state) {
    final days = <DaySummary>[];
    for (var i = 0; i < 400; i++) {
      if (isSeasonFinished(data, state)) break;
      final summary = advanceOneDay(data, state);
      days.add(summary);
      if (summary.userMatch != null) {
        return AdvanceResult(
          daysAdvanced: days.length,
          userMatch: summary.userMatch,
          seasonFinished: false,
          days: List.unmodifiable(days),
        );
      }
    }
    return AdvanceResult(
      daysAdvanced: days.length,
      userMatch: null,
      seasonFinished: isSeasonFinished(data, state),
      days: List.unmodifiable(days),
    );
  }

  /// Продвигает дни до указанной даты включительно (для кнопки «Доиграть сезон»).
  static AdvanceResult advanceToEndOfSeason(GameData data, CareerState state) {
    final days = <DaySummary>[];
    for (var i = 0; i < 400; i++) {
      if (isSeasonFinished(data, state)) break;
      days.add(advanceOneDay(data, state));
    }
    return AdvanceResult(
      daysAdvanced: days.length,
      userMatch: null,
      seasonFinished: isSeasonFinished(data, state),
      days: List.unmodifiable(days),
    );
  }

  static void _applyUserMatchEffects(
    GameData data,
    CareerState state,
    MatchReport report,
    List<NewsItem> news,
    DateTime date,
    Set<String> availableBefore,
  ) {
    final userClubId = state.clubId;
    final isHome = report.homeClubId == userClubId;
    final userGoals = isHome ? report.homeScore : report.awayScore;
    final opponentGoals = isHome ? report.awayScore : report.homeScore;
    final opponentName = isHome ? report.awayClubName : report.homeClubName;
    final userLineup = (isHome ? report.homeLineup : report.awayLineup).toSet();
    final resultBonus = userGoals > opponentGoals ? 3.0 : (userGoals == opponentGoals ? 0.0 : -3.0);
    final rng = Random(stableHash('effects|${report.fixtureId}|${state.season}'));

    BoardEngine.onUserMatch(state, report);

    for (final id in userLineup) {
      final ps = state.players[id];
      if (ps == null) continue;
      // Статистика (матчи, старты, минуты, голы, ассисты, рейтинг) уже учтена
      // в PlayerStatsEngine.applyMatch; здесь — физика, мораль и форма.
      ps.addFitness(-(8 + rng.nextInt(8)).toDouble());
      final rating = report.ratings[id] ?? 6.3;
      ps.addMorale(resultBonus + (rating - 6.5) * 1.5);
      ps.addForm((rating - 6.5) / 10 + (userGoals > opponentGoals ? 0.05 : (userGoals < opponentGoals ? -0.05 : 0)));
    }

    for (final event in report.events) {
      if (event.clubId != userClubId) continue;
      final pid = event.playerId;
      if (pid != null) {
        final ps = state.players[pid];
        switch (event.type) {
          case MatchEventType.goal:
            if (ps != null) {
              ps.addMorale(2);
              ps.addForm(0.08);
            }
            break;
          case MatchEventType.yellowCard:
            if (ps != null) {
              if (ps.yellowCards >= 5) {
                ps.yellowCards = 0;
                ps.suspensionMatches += 1;
                news.add(state.addNews(
                  category: 'squad',
                  title: 'Дисквалификация: ${event.playerName ?? 'игрок'}',
                  body: 'Пять жёлтых карточек — пропуск следующего матча.',
                  date: date,
                ));
              }
            }
            break;
          case MatchEventType.redCard:
            if (ps != null) {
              ps.suspensionMatches += 2;
              ps.addMorale(-5);
              news.add(state.addNews(
                category: 'squad',
                title: 'Красная карточка: ${event.playerName ?? 'игрок'}',
                body: 'Игрок дисквалифицирован на 2 матча.',
                date: date,
              ));
            }
            break;
          case MatchEventType.injury:
            if (ps != null) {
              final weeks = event.weeks ?? 1;
              ps.injuryWeeks = max(ps.injuryWeeks, weeks);
              ps.addMorale(-4);
              news.add(state.addNews(
                category: 'injury',
                title: 'Травма: ${event.playerName ?? 'игрок'}',
                body: 'Игрок выбыл на $weeks нед.',
                date: date,
              ));
            }
            break;
          case MatchEventType.substitution:
            final inId = event.playerInId;
            if (inId != null) {
              final inPs = state.players[inId];
              if (inPs != null) {
                inPs.addFitness(-(3 + rng.nextInt(4)).toDouble());
                inPs.addMorale(0.5);
                inPs.addForm(0.02);
              }
            }
            break;
          default:
            break;
        }
      }
      final assistId = event.assistPlayerId;
      if (assistId != null) {
        final assistPs = state.players[assistId];
        if (assistPs != null) {
          assistPs.addMorale(1);
          assistPs.addForm(0.04);
        }
      }
    }

    // Обещания по игровому времени: три матча вне старта при доступности — мораль падает.
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != userClubId) continue;
      if (ps.promisedRole == 'starter') {
        if (userLineup.contains(entry.key)) {
          ps.unfulfilledPromiseMatches = 0;
        } else if (availableBefore.contains(entry.key)) {
          ps.unfulfilledPromiseMatches += 1;
          if (ps.unfulfilledPromiseMatches >= 3) {
            ps.addMorale(-10);
            ps.promisedRole = null;
            ps.unfulfilledPromiseMatches = 0;
            final name = data.playerById(entry.key)?.shortName ?? 'Игрок';
            news.add(state.addNews(
              category: 'squad',
              title: 'Обещание не выполнено: $name',
              body: 'Игрок не выходил в стартовом составе три матча подряд и потерял доверие к тренеру.',
              date: date,
            ));
          }
        }
      } else if (ps.unfulfilledPromiseMatches != 0) {
        ps.unfulfilledPromiseMatches = 0;
      }
    }

    final title = userGoals > opponentGoals
        ? 'Победа над $opponentName ($userGoals:$opponentGoals)'
        : (userGoals == opponentGoals
            ? 'Ничья с $opponentName ($userGoals:$opponentGoals)'
            : 'Поражение от $opponentName ($userGoals:$opponentGoals)');
    final scorers = report.events
        .where((event) => event.type == MatchEventType.goal)
        .map((event) => "${event.minute}' ${event.playerName ?? '?'} (${event.clubId == report.homeClubId ? report.homeClubName : report.awayClubName})")
        .join(', ');
    final body = scorers.isEmpty ? 'Матч завершился без голов.' : 'Голы: $scorers.';
    news.add(state.addNews(
      category: 'match',
      title: title,
      body: body,
      date: date,
    ));
  }
}
