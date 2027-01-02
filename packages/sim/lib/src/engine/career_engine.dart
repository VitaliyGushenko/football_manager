import 'dart:math';

import '../advisor/board_advisor.dart';
import '../match/match_engine.dart';
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/news_models.dart';
import '../models/player_career.dart';
import '../news/news_engine.dart';
import '../story/story_engine.dart';
import '../transfer/transfer_engine.dart';
import 'board_engine.dart';
import 'club_event_engine.dart';
import 'club_strategy_engine.dart';
import 'contract_engine.dart';
import 'cup_engine.dart';
import 'european_cup_engine.dart';
import 'job_offer_engine.dart';
import 'league_table.dart';
import 'media_engine.dart';
import 'player_career_engine.dart';
import 'player_stats_engine.dart';
import 'press_promise_engine.dart';
import 'progression_engine.dart';
import 'pyramid_engine.dart';
import 'retrain_engine.dart';
import 'scouting_engine.dart';
import 'sponsor_engine.dart';

class DaySummary {
  const DaySummary({
    required this.date,
    required this.fixturesPlayed,
    required this.userMatch,
    required this.news,
    required this.inbox,
  });

  final DateTime date;
  final int fixturesPlayed;
  final MatchReport? userMatch;
  final List<NewsArticle> news;
  final List<InboxMessage> inbox;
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

  static FixtureResult recordResult(
    GameData data,
    CareerState state,
    Fixture fixture,
    int homeScore,
    int awayScore, {
    int? shootoutHome,
    int? shootoutAway,
  }) {
    FixtureResult result;
    if (EuropeanCupEngine.competitionForFixture(fixture) != null) {
      result = EuropeanCupEngine.recordResult(
        data,
        state,
        fixture,
        homeScore,
        awayScore,
        shootoutHome: shootoutHome,
        shootoutAway: shootoutAway,
      );
    } else if (CupEngine.competitionForFixture(fixture) != null) {
      result = CupEngine.recordResult(
        data,
        state,
        fixture,
        homeScore,
        awayScore,
        shootoutHome: shootoutHome,
        shootoutAway: shootoutAway,
      );
    } else {
      result = FixtureResult(homeScore: homeScore, awayScore: awayScore);
    }
    fixture.status = 'played';
    fixture.homeScore = result.homeScore;
    fixture.awayScore = result.awayScore;
    return result;
  }

  /// Если кубковый матч решился в дополнительное время, добавляет голы ET
  /// в протокол (события и итоговый счёт), чтобы статистика игроков
  /// сходилась с результатами матчей.
  static MatchReport _withExtraTimeReport(
    GameData data,
    CareerState state,
    Fixture fixture,
    MatchReport report,
    FixtureResult result,
  ) {
    final extraHome = result.homeScore - report.homeScore;
    final extraAway = result.awayScore - report.awayScore;
    final shootoutHome = result.shootoutHome ?? report.shootoutHome;
    final shootoutAway = result.shootoutAway ?? report.shootoutAway;
    final changedShootout = shootoutHome != report.shootoutHome ||
        shootoutAway != report.shootoutAway;
    if (extraHome <= 0 && extraAway <= 0 && !changedShootout) return report;
    final rng = Random(stableHash('et_goals|${fixture.id}|${state.season}|${state.careerSeed}'));
    final events = List<MatchEvent>.of(report.events);
    void addGoal(int count, String clubId, String clubName, List<String> lineup) {
      if (count <= 0) return;
      final pool = lineup.isNotEmpty
          ? lineup
          : data.playersOfClub(clubId).take(11).map((p) => p.id).toList(growable: false);
      for (var i = 0; i < count; i++) {
        final playerId = pool.isEmpty ? null : pool[rng.nextInt(pool.length)];
        final name = playerId == null ? 'Игрок' : (data.playerById(playerId)?.shortName ?? 'Игрок');
        final minute = 91 + rng.nextInt(30);
        events.add(MatchEvent(
          minute: minute,
          type: MatchEventType.goal,
          clubId: clubId,
          playerId: playerId,
          playerName: name,
          text: "$minute' ГОЛ! $name ($clubName, дополнительное время)",
        ));
      }
    }

    addGoal(extraHome, report.homeClubId, report.homeClubName, report.homeLineup);
    addGoal(extraAway, report.awayClubId, report.awayClubName, report.awayLineup);
    events.sort((a, b) {
      final byMinute = a.minute.compareTo(b.minute);
      if (byMinute != 0) return byMinute;
      return a.type.index.compareTo(b.type.index);
    });
    return MatchReport(
      fixtureId: report.fixtureId,
      homeClubId: report.homeClubId,
      awayClubId: report.awayClubId,
      homeClubName: report.homeClubName,
      awayClubName: report.awayClubName,
      homeScore: result.homeScore,
      awayScore: result.awayScore,
      events: List.unmodifiable(events),
      stats: report.stats,
      ratings: report.ratings,
      homeLineup: report.homeLineup,
      awayLineup: report.awayLineup,
      motmPlayerId: report.motmPlayerId,
      motmPlayerName: report.motmPlayerName,
      detailed: report.detailed,
      review: report.review,
      expectation: report.expectation,
      shootoutHome: shootoutHome,
      shootoutAway: shootoutAway,
      attendance: report.attendance,
    );
  }

  static Map<String, PlayerState> _userPlayers(CareerState state) => <String, PlayerState>{
        for (final entry in state.players.entries)
          if (entry.value.clubId == state.clubId) entry.key: entry.value,
      };

  /// Начало игрового дня: восстановление физики всех игроков и заживление травм.
  /// Сроки травм измеряются в неделях и уменьшаются по понедельникам.
  static void _startOfDay(CareerState state, DateTime date) {
    final weekPassed = date.weekday == DateTime.monday;
    for (final ps in state.players.values) {
      if (ps.clubId == null) continue;
      ps.addFitness(3.0);
      if (weekPassed && ps.injuryWeeks > 0) {
        ps.injuryWeeks -= 1;
        if (ps.injuryWeeks <= 0) {
          if (ps.injuryTotalWeeks >= 2) {
            ps.injuryReturnDate = isoDate(date);
          }
        }
      }
    }
  }

  /// Продвигает карьеру на один день и симулирует все матчи этого дня.
  static DaySummary advanceOneDay(GameData data, CareerState state) {
    final nextDate = DateTime(state.date.year, state.date.month, state.date.day).add(const Duration(days: 1));
    _startOfDay(state, nextDate);
    final fixtures = fixturesOnDate(data, nextDate);
    final dayMatches = <MatchDayResult>[];
    final inboxMessages = <InboxMessage>[];
    MatchReport? userMatch;
    var played = 0;

    final availableBefore = _userPlayers(state)
        .entries
        .where((e) => e.value.isAvailable)
        .map((e) => e.key)
        .toSet();

    for (final fixture in fixtures) {
      if (state.results.containsKey(fixture.id)) continue;
      final isUserMatch = fixture.homeClubId == state.clubId || fixture.awayClubId == state.clubId;
      final report = MatchEngine.simulate(
        data: data,
        state: state,
        fixture: fixture,
        detailed: isUserMatch,
      );
      final result = recordResult(data, state, fixture, report.homeScore, report.awayScore);
      state.results[fixture.id] = result;
      final effectiveReport = _withExtraTimeReport(data, state, fixture, report, result);
      PlayerStatsEngine.applyMatch(data, state, effectiveReport, inbox: inboxMessages, date: nextDate, fixture: fixture);
      dayMatches.add(MatchDayResult(fixture: fixture, report: effectiveReport));
      played++;
      if (isUserMatch) {
        userMatch = effectiveReport;
        state.plannedSubstitutions.clear();
        _applyUserMatchEffects(data, state, effectiveReport, inboxMessages, nextDate, availableBefore);
      }
    }

    state.date = nextDate;
    state.syncTransferWindowRecap();
    _finishDay(data, state, nextDate);
    final news = NewsEngine.processDay(
      data,
      state,
      date: nextDate,
      matches: dayMatches,
    );

    return DaySummary(
      date: nextDate,
      fixturesPlayed: played,
      userMatch: userMatch,
      news: List.unmodifiable(news),
      inbox: List.unmodifiable(inboxMessages),
    );
  }

  /// Завершение дня: финансы, трансферы, следующее раунды кубков,
  /// недельные тренировки и обзор совета директоров.
  static void _finishDay(GameData data, CareerState state, DateTime date) {
    // Ежемесячные доходы и зарплаты пользовательского клуба, а также
    // ежемесячная оценка развития игроков всех остальных лиг.
    if (date.day == 1) {
      _applyMonthlyFinances(data, state, date);
      ProgressionEngine.monthly(data, state, date);
      ContractEngine.monthlyReminder(data, state, date);
      ContractEngine.monthlyPlayerRenewalRequests(data, state, date);
      if (state.mode != CareerMode.player) {
        final midSeasonOffers = JobOfferEngine.maybeMidSeasonOffers(data, state, date);
        if (midSeasonOffers.isNotEmpty) state.jobOffers.addAll(midSeasonOffers);
      }
      ClubStrategyEngine.processMonthlyAI(data, state, date);
    }

    // Спонсорские контракты ИИ, возврат аренд и трансферное окно.
    SponsorEngine.ensureAIContracts(data, state);
    TransferEngine.processLoanReturns(data, state, date);
    TransferEngine.processDailyAI(data, state);
    TransferEngine.settleInstallments(data, state);
    ScoutingEngine.processDaily(data, state, date);
    RetrainEngine.processDaily(data, state, date);

    // Кубки: после завершения раунда достраиваем следующий.
    CupEngine.ensureNextRounds(data, state);
    EuropeanCupEngine.ensureNextRounds(data, state);

    // По понедельникам: тренировки клуба пользователя, недельная оценка
    // остальных клубов его лиги и еженедельный обзор совета директоров.
    if (date.weekday == DateTime.monday) {
      ProgressionEngine.weekly(data, state, date);
      if (state.mode != CareerMode.player) {
        BoardEngine.weeklyReview(data, state, date);
      }
      MediaEngine.weekly(data, state, date);
      PressPromiseEngine.evaluate(data, state, date);
      _applyMediaPressure(state, date);
      _checkPlayerUnhappiness(data, state, date);
      TransferEngine.processAIUnhappiness(data, state, date);
    }

    PlayerCareerEngine.processDay(data, state, date);

    // События клубной жизни и настроение болельщиков.
    ClubEventEngine.processDaily(data, state, date);
    // Живые игроки, Режиссёр историй, цепочки, арки, кат-сцены и хроника.
    StoryEngine.processDay(data, state, date);

    // Новости о закрытии/дедлайне трансферного окна.
    if (state.clubId.isNotEmpty &&
        ((date.month == 8 && date.day == 31) ||
            (date.month == 2 && date.day == 1))) {
      final isSummer = date.month == 8;
      state.addArticle(
        category: 'transfer',
        headline: isSummer
            ? 'Летнее трансферное окно закрыто'
            : 'Зимнее трансферное окно закрыто',
        body: isSummer
            ? 'Клубы завершили летнюю трансферную кампанию. Новые сделки возможны только с января.'
            : 'Зимнее окно закрыто. Следующая возможность укрепить состав появится летом.',
        date: date,
        outletId: 'transfer_radar',
        relatedClubIds: [state.clubId],
      );
    }
  }

  /// Медийное давление имеет реальные последствия: при высоком уровне
  /// страдает мораль команды и доверие совета, затем давление постепенно спадает.
  static void _applyMediaPressure(CareerState state, DateTime date) {
    if (state.clubId.isEmpty) return;
    final pressure = state.mediaMemory.pressure;
    if (pressure >= 60) {
      for (final ps in state.players.values) {
        if (ps.clubId != state.clubId) continue;
        ps.addMorale(-1);
      }
      BoardEngine.adjustConfidence(
        state,
        -1,
        reason: 'Медийное давление вокруг тренера ($pressure%)',
        date: date,
      );
    }
    if (pressure > 0) {
      state.mediaMemory.pressure = (pressure - 1).clamp(0, 100);
    }
  }

  /// Игроки с низкой моралью и без игрового времени просят внимания тренера.
  static void _checkPlayerUnhappiness(GameData data, CareerState state, DateTime date) {
    if (state.clubId.isEmpty) return;
    final clubState = state.clubState(state.clubId);
    if (clubState == null || clubState.matchesPlayed < 6) return;
    var added = 0;
    for (final entry in state.players.entries) {
      if (added >= 2) break;
      final ps = entry.value;
      if (ps.clubId != state.clubId) continue;
      if (ps.promisedRole != null) continue;
      if (ps.morale >= 45) continue;
      if (ps.appearances * 3 >= clubState.matchesPlayed) continue;
      final player = data.playerById(entry.key);
      if (player == null) continue;
      final already = state.inbox.any(
        (message) =>
            message.actionType == 'squad' &&
            message.targetId == entry.key &&
            message.title.startsWith('Недовольство'),
      );
      if (already) continue;
      state.addInboxMessage(
        category: 'squad',
        title: 'Недовольство: ${player.shortName}',
        body: '${player.shortName} недоволен игровым временем: ${ps.appearances} матчей при '
            '${clubState.matchesPlayed} играх клуба, мораль ${ps.morale.round()}%. '
            'Поговорите с игроком или выставьте его на трансфер.',
        requiresAction: true,
        actionType: 'squad',
        targetId: entry.key,
        date: date,
      );
      added++;
    }
  }

  /// Начисляет месячные финансы за месяцы, которые не попадают под
  /// ежемесячный триггер `date.day == 1`: сезон стартует 1 июля (первый
  /// `advanceOneDay` уходит на 2 июля) и заканчивается в мае. Вызывается при
  /// переходе между сезонами, чтобы за сезон начислялись все 12 месяцев.
  static void applyMissedSeasonFinances(GameData data, CareerState state, DateTime newSeasonStart) {
    // Июнь завершившегося сезона.
    _applyMonthlyFinances(data, state, DateTime(newSeasonStart.year, 6, 1));
    // Стартовый июль сезона, который так и не был посещён 1-м числом.
    _applyMonthlyFinances(data, state, DateTime(newSeasonStart.year, 6, 30));
  }

  static void _applyMonthlyFinances(GameData data, CareerState state, DateTime date) {
    // Считаем таблицы один раз на лигу, а затем P&L для каждого клуба:
    // доходы, зарплаты и баланс меняются у всех, но леджер ведётся только для пользователя.
    final tables = <String, List<TableRow>>{
      for (final league in data.leagues) league.id: LeagueTable.compute(data, state, league.id),
    };
    for (final club in data.clubs) {
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      final clubState = state.clubState(club.id);
      if (clubState == null) continue;
      final forecast = BoardAdvisor.forecastForClub(
        data,
        state,
        club.id,
        table: tables[club.leagueId],
      );
      final wages = forecast.monthlyWagesEur;
      final operating = forecast.monthlyOperatingCostsEur;
      final revenue = forecast.monthlyRevenueEur;
      clubState.balanceEur += revenue - wages - operating;
      // Мягкий потолок привязан к текущим доходам клуба, а не к стартовому
      // балансу датасета: успешный и выросший клуб может копить на трансферы
      // и инфраструктуру, а не упираться в навсегда замороженную сумму.
      final annualRevenue = max(forecast.monthlyRevenueEur, 1) * 12;
      final balanceCap = max(annualRevenue * 1.5, 15000000.0).round();
      if (clubState.balanceEur > balanceCap) {
        final excess = clubState.balanceEur - balanceCap;
        clubState.balanceEur = balanceCap;
        if (club.id == state.clubId) {
          state.addLedgerEntry(
            category: 'budget',
            description: 'Резерв и дивиденды владельцам',
            amountEur: -excess,
            date: date,
          );
        }
      }
      if (club.id == state.clubId) {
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
        state.addLedgerEntry(
          category: 'operations',
          description: 'Содержание клуба и инфраструктуры',
          amountEur: -operating,
          date: date,
        );
      }
    }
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

      // День матча пользователя: начинаем день (восстановление и заживление
      // травм), симулируем остальные матчи дня, а все матчи его клуба
      // (включая возможный второй матч в тот же день) оставляем на живой матч (MatchSession).
      _startOfDay(state, nextDate);
      final fixtures = fixturesOnDate(data, nextDate);
      var played = 0;
      final otherMatches = <MatchDayResult>[];
      for (final other in fixtures) {
        if (other.homeClubId == state.clubId || other.awayClubId == state.clubId) continue;
        if (state.results.containsKey(other.id)) continue;
        final report = MatchEngine.simulate(data: data, state: state, fixture: other, detailed: false);
        final result = recordResult(data, state, other, report.homeScore, report.awayScore);
        state.results[other.id] = result;
        final effectiveReport = _withExtraTimeReport(data, state, other, report, result);
        PlayerStatsEngine.applyMatch(data, state, effectiveReport, fixture: other);
        otherMatches.add(MatchDayResult(fixture: other, report: effectiveReport));
        played++;
      }
      state.date = nextDate;
      state.syncTransferWindowRecap();
      final dayNews = NewsEngine.processDay(
        data,
        state,
        date: nextDate,
        matches: otherMatches,
      );
      days.add(DaySummary(
        date: nextDate,
        fixturesPlayed: played,
        userMatch: null,
        news: List.unmodifiable(dayNews),
        inbox: const [],
      ));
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
    state.syncTransferWindowRecap();
    final inboxMessages = <InboxMessage>[];
    final availableBefore = _userPlayers(state)
        .entries
        .where((e) => e.value.isAvailable)
        .map((e) => e.key)
        .toSet();

    final result = recordResult(
      data,
      state,
      fixture,
      report.homeScore,
      report.awayScore,
      shootoutHome: report.shootoutHome,
      shootoutAway: report.shootoutAway,
    );
    state.results[fixture.id] = result;
    final effectiveReport = _withExtraTimeReport(data, state, fixture, report, result);
    PlayerStatsEngine.applyMatch(data, state, effectiveReport, inbox: inboxMessages, date: date, fixture: fixture);
    _applyUserMatchEffects(data, state, effectiveReport, inboxMessages, date, availableBefore);

    // Если у клуба в этот же день есть ещё один матч, завершение дня выполним после него.
    final anotherToday = nextUserFixture(data, state)?.date == isoDate(date);
    if (anotherToday) {
      CupEngine.ensureNextRounds(data, state);
      EuropeanCupEngine.ensureNextRounds(data, state);
    } else {
      _finishDay(data, state, date);
    }
    NewsEngine.processDay(
      data,
      state,
      date: date,
      matches: [MatchDayResult(fixture: fixture, report: effectiveReport)],
      includeRoundReviews: !anotherToday,
    );
    // План замен действует только на ближайший матч.
    state.plannedSubstitutions.clear();
    return effectiveReport;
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
    List<InboxMessage> inboxMessages,
    DateTime date,
    Set<String> availableBefore,
  ) {
    final userClubId = state.clubId;
    final isHome = report.homeClubId == userClubId;
    final userLineup = (isHome ? report.homeLineup : report.awayLineup).toSet();

    // Статистика, усталость, травмы, дисквалификации, мораль и форма всех
    // игроков уже применены в PlayerStatsEngine.applyMatch. Здесь — только
    // специфика пользователя: совет директоров, обещания и новости.
    if (state.mode != CareerMode.player) {
      BoardEngine.onUserMatch(state, report);
    }
    ClubEventEngine.onUserMatch(data, state, report);
    StoryEngine.onUserMatch(data, state, report, date);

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
            inboxMessages.add(state.addInboxMessage(
              category: 'squad',
              title: 'Обещание не выполнено: $name',
              body: 'Игрок не выходил в стартовом составе три матча подряд и потерял доверие к тренеру.',
              requiresAction: true,
              actionType: 'squad',
              targetId: entry.key,
              date: date,
            ));
          }
        }
      } else if (ps.unfulfilledPromiseMatches != 0) {
        ps.unfulfilledPromiseMatches = 0;
      }
    }
  }
}
