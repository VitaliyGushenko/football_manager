import 'dart:math';

import '../advisor/board_advisor.dart';
import '../models/attribute_defs.dart';
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/job_offer.dart';
import '../models/league.dart';
import '../models/player.dart';
import '../transfer/transfer_engine.dart';
import 'archive_engine.dart';
import 'board_engine.dart';
import 'career_engine.dart';
import 'cohesion_engine.dart';
import 'european_cup_engine.dart';
import 'job_offer_engine.dart';
import 'league_table.dart';
import 'sponsor_engine.dart';
import 'trophy_engine.dart';
import 'value_estimator.dart';
import 'youth_engine.dart';

class SeasonTransitionResult {
  const SeasonTransitionResult({
    required this.success,
    required this.message,
    this.newSeason,
    this.promoted = const [],
    this.relegated = const [],
    this.userFinalPosition,
    this.dismissed = false,
    this.objectiveMet,
    this.boardVerdict,
    this.jobOffers = const [],
  });

  final bool success;
  final String message;
  final String? newSeason;
  final List<String> promoted;
  final List<String> relegated;
  final int? userFinalPosition;

  /// Совет директоров уволил тренера по итогам сезона — карьера завершена.
  final bool dismissed;
  final bool? objectiveMet;
  final String? boardVerdict;

  /// Предложения возглавить другие клубы (после сезона или после увольнения).
  final List<JobOffer> jobOffers;
}

/// Переход между сезонами: повышение/понижение, призовые, возврат аренд,
/// контракты, развитие игроков и новый календарь.
class SeasonEngine {
  const SeasonEngine._();

  /// Применяет сохранённые составы лиг, календарь и прогресс игроков
  /// к свежему клону датасета (вызывается после загрузки сохранения).
  static void applyLoadedState(GameData data, CareerState state) {
    state.applyToData(data);
    // Старые сохранения (v1–v4) не содержали цель совета директоров.
    if (state.objectiveText.isEmpty) {
      BoardEngine.assignObjective(data, state);
    }
    // Страховка для старых сохранений с опустевшими заявками.
    for (final club in data.clubs) {
      _ensureClubMinimums(data, state, club.id, state.date);
    }
  }

  static SeasonTransitionResult startNextSeason(GameData data, CareerState state) {
    if (state.careerOver) {
      return SeasonTransitionResult(
        success: false,
        dismissed: true,
        message: state.careerOverReason.isNotEmpty
            ? state.careerOverReason
            : 'Карьера завершена: совет директоров расторг контракт.',
      );
    }
    if (!CareerEngine.isSeasonFinished(data, state)) {
      return const SeasonTransitionResult(
        success: false,
        message: 'Сезон ещё не завершён: остались несыгранные матчи.',
      );
    }
    final seasonStartYear = int.tryParse(state.season.split('/').first) ?? state.date.year;
    final endYear = seasonStartYear + 1;
    final newSeason = '$endYear/${((endYear + 1) % 100).toString().padLeft(2, '0')}';
    final newDate = DateTime(endYear, 7, 1);
    String clubName(String id) => data.clubById(id)?.name ?? id;
    final previousClubId = state.clubId;
    final previousClubName = clubName(previousClubId);

    // 1. Итоговые таблицы до изменения составов лиг.
    final tables = <String, List<TableRow>>{};
    for (final league in data.leagues) {
      tables[league.id] = LeagueTable.compute(data, state, league.id);
    }
    // Таблица для каждого клуба до повышения/понижения — для пересчёта бюджетов.
    final tableByClubId = <String, List<TableRow>>{};
    for (final league in data.leagues) {
      final table = tables[league.id]!;
      for (final clubId in league.clubIds) {
        tableByClubId[clubId] = table;
      }
    }
    // Участники еврокубков следующего сезона определяются по итоговым таблицам
    // высших дивизионов до изменения составов лиг (повышения/понижения).
    final euroQualifiers = EuropeanCupEngine.qualifiersFromTables(tables);
    final userLeague = data.clubById(state.clubId)?.leagueId;
    int? userFinalPosition;
    if (userLeague != null && tables[userLeague] != null) {
      final index = tables[userLeague]!.indexWhere((row) => row.clubId == state.clubId);
      if (index >= 0) userFinalPosition = index + 1;
    }

    // 1b. Оценка совета директоров: цель сезона, доверие и возможное увольнение.
    BoardSeasonEvaluation? boardEvaluation;
    if (userLeague != null && userFinalPosition != null) {
      boardEvaluation = BoardEngine.evaluateSeason(
        data,
        state,
        leagueId: userLeague,
        finalPosition: userFinalPosition,
      );
      state.addInboxMessage(
        category: 'board',
        title: 'Совет директоров: итоги сезона',
        body: boardEvaluation.verdict,
        requiresAction: true,
        actionType: 'board',
        date: newDate,
      );
    }
    final dismissed = boardEvaluation?.dismissed ?? false;

    // 1c. Архив сезона: фиксируем таблицы, победителей, бомбардиров и награды
    // до изменения составов лиг и сброса статистики.
    final archive = ArchiveEngine.build(data, state, tables);
    state.seasonHistory.add(archive);
    if (state.seasonHistory.length > CareerState.maxSeasonHistory) {
      state.seasonHistory.removeRange(0, state.seasonHistory.length - CareerState.maxSeasonHistory);
    }
    if (userLeague != null) {
      final league = data.leagueById(userLeague);
      final championId = archive.competitions[userLeague]?.winnerClubId;
      if (league != null && championId != null) {
        TrophyEngine.addLeagueWinNews(
          data: data,
          state: state,
          league: league,
          winnerId: championId,
          date: newDate,
        );
      }
    }

    // 2. Повышение/понижение по правилам лиг: для каждой пары соседних
    // дивизионов одной страны с заданными promotionSpots/relegationSpots.
    final newLeagueClubs = <String, List<String>>{
      for (final league in data.leagues) league.id: List<String>.of(league.clubIds),
    };
    final promotedIds = <String>[];
    final relegatedIds = <String>[];
    final movedIds = <String>{};
    final leaguesByCountry = <String, List<League>>{};
    for (final league in data.leagues) {
      leaguesByCountry.putIfAbsent(league.country, () => <League>[]).add(league);
    }
    for (final countryLeagues in leaguesByCountry.values) {
      countryLeagues.sort((a, b) => a.tier.compareTo(b.tier));
      for (var i = 0; i + 1 < countryLeagues.length; i++) {
        final upper = countryLeagues[i];
        final lower = countryLeagues[i + 1];
        if (lower.tier != upper.tier + 1) continue;
        if (lower.promotionSpots <= 0 || upper.relegationSpots <= 0) continue;
        final upperTable = tables[upper.id];
        final lowerTable = tables[lower.id];
        if (upperTable == null || lowerTable == null) continue;
        final spots = min(lower.promotionSpots, upper.relegationSpots);
        if (spots <= 0 || upperTable.length < spots || lowerTable.length < spots) continue;
        final relegated = upperTable
            .sublist(upperTable.length - spots)
            .map((row) => row.clubId)
            .where((id) => !movedIds.contains(id))
            .toList();
        final promoted = lowerTable
            .sublist(0, spots)
            .map((row) => row.clubId)
            .where((id) => !movedIds.contains(id))
            .toList();
        if (promoted.isEmpty || relegated.isEmpty) continue;
        movedIds.addAll(promoted);
        movedIds.addAll(relegated);
        promotedIds.addAll(promoted);
        relegatedIds.addAll(relegated);
        newLeagueClubs[upper.id] = [
          ...newLeagueClubs[upper.id]!.where((id) => !relegated.contains(id)),
          ...promoted,
        ]..sort((a, b) => clubName(a).compareTo(clubName(b)));
        newLeagueClubs[lower.id] = [
          ...newLeagueClubs[lower.id]!.where((id) => !promoted.contains(id)),
          ...relegated,
        ]..sort((a, b) => clubName(a).compareTo(clubName(b)));
      }
    }
    for (final entry in newLeagueClubs.entries) {
      entry.value.sort((a, b) => clubName(a).compareTo(clubName(b)));
    }
    state.leagueClubs
      ..clear()
      ..addAll({for (final entry in newLeagueClubs.entries) entry.key: List<String>.of(entry.value)});
    for (final entry in newLeagueClubs.entries) {
      final league = data.leagueById(entry.key);
      if (league == null) continue;
      league.clubIds
        ..clear()
        ..addAll(entry.value);
      for (final clubId in entry.value) {
        final club = data.clubById(clubId);
        if (club != null) club.leagueId = entry.key;
      }
    }
    final promotedNames = promotedIds.map(clubName).toList();
    final relegatedNames = relegatedIds.map(clubName).toList();
    if (promotedNames.isNotEmpty) {
      state.addArticle(
        category: 'league',
        headline: 'Повышение и понижение',
        body: 'Повышение получили: ${promotedNames.join(', ')}. '
            'Вылетели: ${relegatedNames.join(', ')}.',
        date: newDate,
      );
    }

    // Репутация тренера меняется по итогам сезона и влияет на предложения клубов.
    if (boardEvaluation != null && userFinalPosition != null) {
      _updateCoachReputation(
        state,
        boardEvaluation,
        finalPosition: userFinalPosition,
        promoted: promotedIds.contains(previousClubId),
        relegated: relegatedIds.contains(previousClubId),
        dismissed: dismissed,
      );
    }

    // 3. Призовые пользовательского клуба и бюджеты на новый сезон.
    if (!dismissed && userLeague != null && userFinalPosition != null) {
      final leagueSize = tables[userLeague]!.length;
      final prize = 5000000 + (leagueSize - userFinalPosition) * 2000000;
      final clubState = state.clubState(state.clubId);
      if (clubState != null) {
        clubState.balanceEur += prize;
        clubState.transferBudgetEur += (prize * 0.5).round();
        state.addLedgerEntry(
          category: 'prize',
          description: 'Призовые за сезон ($userFinalPosition-е место)',
          amountEur: prize,
          date: newDate,
        );
        if (boardEvaluation != null && boardEvaluation.objectiveMet) {
          final bonus = (clubState.transferBudgetEur * 0.1).round();
          if (bonus > 0) {
            clubState.transferBudgetEur += bonus;
            clubState.balanceEur += bonus;
            state.addLedgerEntry(
              category: 'budget',
              description: 'Бонус совета за выполнение цели сезона',
              amountEur: bonus,
              date: newDate,
            );
          }
        }
      }
    }
    for (final club in data.clubs) {
      final clubState = state.clubState(club.id);
      if (clubState == null) continue;
      final topUp = (club.transferBudgetEur * 0.4).round();
      clubState.transferBudgetEur += topUp;
      clubState.balanceEur += topUp;
      // Пересматриваем зарплатный бюджет на новый сезон по фактическим доходам
      // клуба (с учётом таблицы прошедшего сезона), а не оставляем статичный.
      final forecast = BoardAdvisor.forecastForClub(
        data,
        state,
        club.id,
        table: tableByClubId[club.id],
      );
      final annualRevenue = forecast.monthlyRevenueEur * 12;
      final recalculatedWageBudget = (annualRevenue / 52 * 0.95).round();
      clubState.wageBudgetEurPerWeek = recalculatedWageBudget > 150000 ? recalculatedWageBudget : 150000;
      if (club.id == state.clubId) {
        state.addLedgerEntry(
          category: 'budget',
          description: 'Бюджет на сезон $newSeason',
          amountEur: topUp,
          date: newDate,
        );
      }
    }

    // 4. Возврат игроков из аренды.
    final loanedIds = state.players.entries
        .where((entry) => entry.value.loanParentClubId != null)
        .map((entry) => entry.key)
        .toList();
    for (final id in loanedIds) {
      final ps = state.players[id]!;
      final parentId = ps.loanParentClubId!;
      ps.clubId = parentId;
      ps.squadNumber = _nextSquadNumber(state, parentId);
      ps.loanParentClubId = null;
      ps.loanWageSharePct = 50;
      ps.loanEndDate = null;
      ps.promisedRole = null;
      ps.unfulfilledPromiseMatches = 0;
    }

    // 5. Истечение контрактов: у пользователя — свободные агенты, но клуб
    //    автоматически продлевает минимум для сохранения заявки (20 человек
    //    и позиционные минимумы), чтобы карьера не осталась без состава;
    //    у ИИ — продление нужных игроков или выход на рынок.
    final expiredUser = <String>[];
    final autoRenewedUser = <String>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      final clubId = ps.clubId;
      if (clubId == null) continue;
      final contractEnd = parseIsoDate(ps.contractUntil);
      if (contractEnd.isAfter(DateTime(endYear, 6, 30))) continue;
      final player = data.playerById(entry.key);
      if (player == null) continue;
      if (!dismissed && clubId == previousClubId) {
        final roster = _roster(data, state, clubId);
        final groupCount = roster.where((p) => p.positionGroup == player.positionGroup).length;
        final minGroup = TransferEngine.groupMin[player.positionGroup] ?? 0;
        final mustKeep = roster.length <= 20 || groupCount <= minGroup;
        if (mustKeep) {
          final years = player.age <= 24 ? 3 : (player.age <= 29 ? 2 : 1);
          ps.contractUntil = '${endYear + years}-06-30';
          ps.weeklyWageEur = _renewalWage(ps.weeklyWageEur, player.overall, player.age);
          ps.morale = (ps.morale + 2).clamp(15.0, 98.0).toDouble();
          autoRenewedUser.add(player.shortName);
        } else {
          expiredUser.add(player.shortName);
          _releasePlayer(state, entry.key, newDate);
        }
        continue;
      }
      final roster = _roster(data, state, clubId);
      final teamLevel = _teamLevel(roster);
      final wageBill = TransferEngine.wageBill(state, clubId);
      final clubState = state.clubState(clubId);
      final demand = _renewalWage(ps.weeklyWageEur, player.overall, player.age);
      final groupCount = roster.where((p) => p.positionGroup == player.positionGroup).length;
      final minGroup = TransferEngine.groupMin[player.positionGroup] ?? 0;
      final wanted = player.age <= 33 && player.overall >= teamLevel - 7;
      final affordable = clubState != null &&
          wageBill - ps.weeklyWageEur + demand <= clubState.wageBudgetEurPerWeek;
      final mustKeep = groupCount <= minGroup || roster.length <= 20;
      if (mustKeep || (wanted && affordable)) {
        final years = player.age <= 24 ? 4 : (player.age <= 29 ? 3 : (player.age <= 32 ? 2 : 1));
        ps.contractUntil = '${endYear + years}-06-30';
        ps.weeklyWageEur = demand;
        ps.morale = (ps.morale + 3).clamp(15.0, 98.0).toDouble();
      } else {
        _releasePlayer(state, entry.key, newDate);
      }
    }
    if (expiredUser.isNotEmpty) {
      state.addInboxMessage(
        category: 'contract',
        title: 'Истекли контракты',
        body: 'Ваш клуб покинули свободные агенты: ${expiredUser.join(', ')}.',
        requiresAction: true,
        actionType: 'squad',
        date: newDate,
      );
    }
    if (autoRenewedUser.isNotEmpty) {
      state.addArticle(
        category: 'contract',
        headline: 'Клуб продлил контракты',
        body: 'Для сохранения минимальной заявки продлены контракты: ${autoRenewedUser.join(', ')}.',
        date: newDate,
      );
    }

    // Возврат аренд мог переполнить заявку — освобождаем лишних игроков.
    for (final club in data.clubs) {
      _enforceSquadLimit(data, state, club.id, newDate);
    }
    // Страховка: в каждом клубе должны быть заявка (18–30) и позиционные минимумы.
    for (final club in data.clubs) {
      _ensureClubMinimums(data, state, club.id, newDate);
    }

    // 5b. Завершение карьеры: ветераны 36+ лет уходят из футбола.
    final retiredUser = <String>[];
    final retireIds = <String>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      final player = data.playerById(entry.key);
      if (player == null || player.age < 36) continue;
      retireIds.add(entry.key);
      if (ps.clubId == state.clubId) retiredUser.add('${player.shortName} (${player.age})');
    }
    for (final id in retireIds) {
      _retirePlayer(state, id);
    }
    if (retiredUser.isNotEmpty) {
      state.addArticle(
        category: 'contract',
        headline: 'Завершение карьеры',
        body: 'Завершили карьеру: ${retiredUser.join(', ')}.',
        date: newDate,
      );
    }
    for (final club in data.clubs) {
      _ensureClubMinimums(data, state, club.id, newDate);
    }

    // 6. Взросление игроков: возраст +1 и небольшой итоговый сдвиг.
    // Основной прогресс и спад идут плавно в течение сезона (TrainingEngine /
    // ProgressionEngine: своя лига — каждую неделю, остальные — раз в месяц).
    for (final player in data.allPlayers) {
      final ps = state.players[player.id];
      if (ps == null) continue;
      final oldAge = player.age;
      final oldOverall = player.overall;
      final potential = max(player.potential, oldOverall);
      final rng = Random(stableHash('dev|${player.id}|$newSeason|${state.careerSeed}'));
      var delta = 0;
      if (oldAge <= 21) {
        final cap = max(0, potential - oldOverall);
        delta = min(cap, 1 + rng.nextInt(2));
        if (ps.appearances >= 12) {
          delta = min(cap, delta + 1);
        }
      } else if (oldAge <= 25) {
        final cap = max(0, potential - oldOverall);
        delta = min(cap, rng.nextInt(2));
        if (ps.appearances >= 15) delta = min(cap, delta + 1);
      } else if (oldAge <= 29) {
        delta = 0;
      } else if (oldAge <= 31) {
        delta = -rng.nextInt(2);
      } else if (oldAge <= 33) {
        delta = -1;
      } else {
        delta = -(1 + rng.nextInt(2));
      }
      final newOverall = (oldOverall + delta).clamp(40, 99);
      final actualDelta = newOverall - oldOverall;
      player.age = oldAge + 1;
      player.overall = newOverall;
      player.potential = max(newOverall, potential - max(0, oldAge - 29));

      final attrs = Map<String, int>.of(player.attributes);
      final goalkeeping = Map<String, int>.of(player.goalkeeping);
      _adjustAttributes(attrs, actualDelta, rng, player.isGoalkeeper ? goalkeeping : null);
      player.attributes = attrs;
      player.goalkeeping = goalkeeping;
      state.playerDevelopment[player.id] = PlayerDevelopment(
        age: player.age,
        overall: player.overall,
        potential: player.potential,
        attributes: Map<String, int>.of(attrs),
        goalkeeping: Map<String, int>.of(goalkeeping),
      );

      // Сброс сезонной статистики и состояния.
      ps.goals = 0;
      ps.assists = 0;
      ps.appearances = 0;
      ps.starts = 0;
      ps.yellowCards = 0;
      ps.injuryWeeks = 0;
      ps.suspensionMatches = 0;
      ps.fitness = 100;
      ps.form = 0;
      ps.promisedRole = null;
      ps.unfulfilledPromiseMatches = 0;
      ps.lastTalkDate = null;
      ps.trainingProgress = 0;
      ps.trainingAttributeGains = 0;
      ps.minutesPlayed = 0;
      ps.ratingSum = 0;
      ps.ratingCount = 0;
      ps.redCards = 0;
      ps.competitionStats.clear();
      ps.declineProgress = 0;
      ps.declineAttributeLosses = 0;
      ps.morale = (ps.morale * 0.65 + 65 * 0.35).clamp(35.0, 92.0).toDouble();
      ps.marketValueEur = estimateMarketValue(player.overall, player.potential, player.age);
      if (ps.clubId == null) {
        ps.weeklyWageEur = estimateWeeklyWage(player.overall, player.age);
      }
    }
    for (final clubState in state.clubs.values) {
      clubState.matchesPlayed = 0;
    }

    // 6b. Выпуск академий: по 1–2 молодых игрока в каждый клуб.
    final youth = YouthEngine.conductIntake(data: data, state: state, season: newSeason, startYear: endYear);
    if (youth.isNotEmpty) {
      final userYouth = youth.where((p) => p.clubId == previousClubId).toList();
      if (!dismissed && userYouth.isNotEmpty) {
        state.addArticle(
          category: 'youth',
          headline: 'Академия: выпуск ${userYouth.length} ${userYouth.length == 1 ? 'игрока' : 'игроков'}',
          body: 'К основе присоединились: ${userYouth.map((p) => '${p.shortName} (${positionFullLabel(p.primaryPosition)}, ${p.age} лет, ${p.overall}/${p.potential})').join(', ')}.',
          date: newDate,
        );
      }
    }
    for (final club in data.clubs) {
      _ensureClubMinimums(data, state, club.id, newDate);
    }

    // 7. Новый календарь для сезонов 2+ (круговой метод) и стартовые раунды кубков.
    final newFixturesByLeague = <String, List<Fixture>>{};
    for (final league in data.leagues) {
      final clubs = newLeagueClubs[league.id] ?? league.clubIds;
      newFixturesByLeague[league.id] = _generateFixtures(league, clubs, newSeason, endYear);
    }
    final cupFixtures = CareerState.generateCupSeasonFixtures(
      data,
      newSeason,
      leagueFixtures: newFixturesByLeague,
      seed: state.careerSeed,
    );
    for (final fixture in cupFixtures) {
      newFixturesByLeague.putIfAbsent(fixture.leagueId, () => <Fixture>[]).add(fixture);
    }
    final euroFixtures = EuropeanCupEngine.generateSeasonFixtures(
      data,
      newSeason,
      qualifiers: euroQualifiers,
      existingFixtures: newFixturesByLeague,
      seed: state.careerSeed,
    );
    for (final entry in euroFixtures.entries) {
      newFixturesByLeague[entry.key] = entry.value;
    }
    state.fixtures
      ..clear()
      ..addAll([for (final list in newFixturesByLeague.values) ...list]);
    data.replaceFixtures(newFixturesByLeague);

    SponsorEngine.processNewSeason(data, state);

    state.season = newSeason;
    state.date = newDate;
    state.results.clear();
    state.matchSummaries.clear();
    CohesionEngine.prune(state);
    state.lastMatchReport = null;
    state.incomingOffers.clear();
    state.transferListed.clear();
    state.loanListed.clear();
    state.lineup = <String>[];
    state.bench = <String>[];

    state.addArticle(
      category: 'season',
      headline: 'Новый сезон $newSeason',
      body: 'Стартует сезон $newSeason. Трансферное окно открыто до 31 августа. '
          'Календарь и составы обновлены, аренды завершены, игроки прошли этап развития.',
      date: newDate,
    );

    if (dismissed) {
      // Тренер покинул клуб, но карьера может продолжиться в другом клубе.
      state.clubId = '';
      state.objectiveType = '';
      state.objectiveText = '';
      state.objectiveTarget = 10;
      state.boardConfidence = 0;
      state.careerOverReason = boardEvaluation?.verdict ?? '';
      state.ledger.clear();
      state.jobOffers
        ..clear()
        ..addAll(JobOfferEngine.generateOffers(
          data,
          state,
          afterDismissal: true,
          fromClubId: previousClubId,
        ));
      final offerNames = state.jobOffers.map((offer) => data.clubById(offer.clubId)?.name ?? offer.clubId).toList();
      final message = StringBuffer('${boardEvaluation?.verdict ?? 'Совет директоров расторг контракт.'}\n'
          'Вы покинули $previousClubName.');
      if (offerNames.isNotEmpty) {
        message.write('\nПредложения возглавить клуб: ${offerNames.join(', ')}.');
      } else {
        message.write('\nНовых предложений пока нет.');
      }
      return SeasonTransitionResult(
        success: true,
        dismissed: true,
        message: message.toString(),
        newSeason: newSeason,
        promoted: promotedNames,
        relegated: relegatedNames,
        userFinalPosition: userFinalPosition,
        objectiveMet: boardEvaluation?.objectiveMet,
        boardVerdict: boardEvaluation?.verdict,
        jobOffers: state.jobOffers,
      );
    }

    // Новые цели совета директоров с учётом изменившихся составов лиг.
    BoardEngine.assignObjective(data, state);
    state.addInboxMessage(
      category: 'board',
      title: 'Совет директоров: цель на сезон $newSeason',
      body: 'Цель сезона — ${state.objectiveText.toLowerCase()} (не ниже ${state.objectiveTarget}-го места). '
          'Доверие совета директоров: ${state.boardConfidence}%.',
      requiresAction: true,
      actionType: 'board',
      date: newDate,
    );

    // Предложения от других клубов по итогам сезона.
    state.jobOffers
      ..clear()
      ..addAll(JobOfferEngine.generateOffers(
        data,
        state,
        afterDismissal: false,
        fromClubId: previousClubId,
      ));

    final buffer = StringBuffer('Сезон $newSeason начался. '
        'Ваше итоговое место в прошлом сезоне: ${userFinalPosition ?? '—'}.');
    if (boardEvaluation != null) {
      buffer.write('\n${boardEvaluation.verdict}');
    }
    if (promotedNames.isNotEmpty) {
      buffer.write('\nВ АПЛ вышли: ${promotedNames.join(', ')}.');
      buffer.write('\nВ Чемпионшип опустились: ${relegatedNames.join(', ')}.');
    }
    buffer.write('\nЦель нового сезона: ${state.objectiveText.toLowerCase()} '
        '(не ниже ${state.objectiveTarget}-го места).');
    if (state.jobOffers.isNotEmpty) {
      final offerNames = state.jobOffers.map((offer) => data.clubById(offer.clubId)?.name ?? offer.clubId).join(', ');
      buffer.write('\nПредложения от других клубов: $offerNames.');
    }
    return SeasonTransitionResult(
      success: true,
      message: buffer.toString(),
      newSeason: newSeason,
      promoted: promotedNames,
      relegated: relegatedNames,
      userFinalPosition: userFinalPosition,
      objectiveMet: boardEvaluation?.objectiveMet,
      boardVerdict: boardEvaluation?.verdict,
      jobOffers: state.jobOffers,
    );
  }

  static void _updateCoachReputation(
    CareerState state,
    BoardSeasonEvaluation evaluation, {
    required int finalPosition,
    required bool promoted,
    required bool relegated,
    required bool dismissed,
  }) {
    var reputation = state.coachReputation;
    if (finalPosition == 1) {
      reputation += 8;
    } else if (evaluation.objectiveMet) {
      reputation += 4;
    } else {
      reputation -= min(6, 1 + max(0, finalPosition - state.objectiveTarget) ~/ 2);
    }
    if (promoted) reputation += 6;
    if (relegated) reputation -= 6;
    if (dismissed) reputation -= 8;
    state.coachReputation = reputation.clamp(20, 95);
  }

  /// Доводит заявку клуба до минимальных требований (18 игроков и позиционные
  /// минимумы), подписывая подходящих свободных агентов на год. Нужна как
  /// страховка для старых сохранений и любых нештатных ситуаций.
  static void _ensureClubMinimums(GameData data, CareerState state, String clubId, DateTime date) {
    for (var guard = 0; guard < 40; guard++) {
      final roster = _roster(data, state, clubId);
      String? missingGroup;
      for (final entry in TransferEngine.groupMin.entries) {
        final count = roster.where((p) => p.positionGroup == entry.key).length;
        if (count < entry.value) {
          missingGroup = entry.key;
          break;
        }
      }
      final needSize = roster.length < TransferEngine.minSquadSize;
      if (missingGroup == null && !needSize) break;

      Player? candidate;
      for (var pass = 0; pass < 2 && candidate == null; pass++) {
        for (final entry in state.players.entries) {
          final ps = entry.value;
          if (ps.clubId != null || ps.loanParentClubId != null) continue;
          final player = data.playerById(entry.key);
          if (player == null || player.age > 34) continue;
          if (pass == 0 && missingGroup != null && player.positionGroup != missingGroup) continue;
          if (candidate == null || player.overall > candidate.overall) candidate = player;
        }
      }
      if (candidate == null) break;
      final ps = state.players[candidate.id]!;
      ps.clubId = clubId;
      ps.squadNumber = _nextSquadNumber(state, clubId);
      ps.contractUntil = '${date.year + 1}-06-30';
      ps.weeklyWageEur = max(ps.weeklyWageEur, estimateWeeklyWage(candidate.overall, candidate.age));
      ps.morale = max(ps.morale, 60).clamp(15.0, 98.0).toDouble();
      ps.loanParentClubId = null;
      ps.loanEndDate = null;
      state.transferListed.remove(candidate.id);
      state.loanListed.remove(candidate.id);
    }
  }

  static List<Player> _roster(GameData data, CareerState state, String clubId) {
    final result = <Player>[];
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      final player = data.playerById(entry.key);
      if (player != null) result.add(player);
    }
    return result;
  }

  static double _teamLevel(List<Player> roster) {
    if (roster.isEmpty) return 60;
    final sorted = [...roster]..sort((a, b) => b.overall.compareTo(a.overall));
    final top = sorted.take(11).toList(growable: false);
    return top.fold<double>(0, (sum, p) => sum + p.overall) / top.length;
  }

  static int _nextSquadNumber(CareerState state, String clubId) {
    final used = <int>{};
    for (final ps in state.players.values) {
      if (ps.clubId == clubId && ps.squadNumber != null) used.add(ps.squadNumber!);
    }
    for (var n = 2; n <= 99; n++) {
      if (!used.contains(n)) return n;
    }
    return 99;
  }

  static void _retirePlayer(CareerState state, String playerId) {
    state.players.remove(playerId);
    state.playerDevelopment.remove(playerId);
    state.newPlayers.removeWhere((player) => player.id == playerId);
    state.transferListed.remove(playerId);
    state.loanListed.remove(playerId);
    state.incomingOffers.removeWhere((offer) => offer.playerId == playerId);
    state.lineup = state.lineup.where((id) => id != playerId).toList();
    state.bench = state.bench.where((id) => id != playerId).toList();
  }

  static void _releasePlayer(CareerState state, String playerId, DateTime date) {
    final ps = state.players[playerId];
    if (ps == null) return;
    ps.clubId = null;
    ps.squadNumber = null;
    ps.contractUntil = isoDate(date);
    ps.loanParentClubId = null;
    ps.loanWageSharePct = 50;
    ps.loanEndDate = null;
    ps.promisedRole = null;
    ps.unfulfilledPromiseMatches = 0;
    ps.lastTalkDate = null;
    state.transferListed.remove(playerId);
    state.loanListed.remove(playerId);
    state.incomingOffers.removeWhere((offer) => offer.playerId == playerId);
    state.lineup = state.lineup.where((id) => id != playerId).toList();
    state.bench = state.bench.where((id) => id != playerId).toList();
  }

  static void _enforceSquadLimit(GameData data, CareerState state, String clubId, DateTime date) {
    var guard = 0;
    while (TransferEngine.squadSize(state, clubId) > TransferEngine.maxSquadSize && guard < 40) {
      guard++;
      final roster = _roster(data, state, clubId)..sort((a, b) => a.overall.compareTo(b.overall));
      Player? candidate;
      for (final player in roster) {
        final ps = state.players[player.id];
        if (ps == null || ps.loanParentClubId != null) continue;
        final groupCount = roster.where((p) => p.positionGroup == player.positionGroup).length;
        if (groupCount > (TransferEngine.groupMin[player.positionGroup] ?? 0)) {
          candidate = player;
          break;
        }
      }
      if (candidate == null) break;
      _releasePlayer(state, candidate.id, date);
    }
  }

  static int _renewalWage(int currentWage, int overall, int age) {
    final base = max(currentWage, 1000).toDouble();
    final overallFactor = 1.0 + max(0, overall - 72) * 0.012;
    final double ageFactor;
    if (age <= 23) {
      ageFactor = 1.08;
    } else if (age <= 29) {
      ageFactor = 1.04;
    } else if (age <= 32) {
      ageFactor = 0.98;
    } else {
      ageFactor = 0.90;
    }
    final rounded = (base * overallFactor * ageFactor / 500).round() * 500;
    return max(1000, rounded);
  }

  static void _adjustAttributes(
    Map<String, int> attrs,
    int delta,
    Random rng,
    Map<String, int>? goalkeeping,
  ) {
    if (delta == 0) return;
    final keys = attrs.keys.toList();
    if (keys.isEmpty) return;
    int clampInt(int value, int lo, int hi) => value < lo ? lo : (value > hi ? hi : value);
    if (delta > 0) {
      final count = min(keys.length, max(1, delta * 3));
      final shuffled = [...keys]..shuffle(rng);
      var updated = 0;
      if (goalkeeping != null && goalkeeping.isNotEmpty) {
        final gkKeys = goalkeeping.keys.toList()..shuffle(rng);
        final gkCount = min(gkKeys.length, max(1, count ~/ 2));
        for (var i = 0; i < gkCount; i++) {
          final key = gkKeys[i];
          goalkeeping[key] = clampInt(goalkeeping[key]! + 1, 1, 99);
        }
      }
      for (final key in shuffled) {
        if (updated >= count) break;
        attrs[key] = clampInt(attrs[key]! + 1, 1, 99);
        updated++;
      }
    } else {
      final drop = min(keys.length, max(1, delta.abs() * 3));
      const physical = {'pace', 'acceleration', 'stamina', 'strength', 'agility', 'balance', 'jumping', 'flexibility'};
      final preferred = keys.where(physical.contains).toList()..shuffle(rng);
      final rest = keys.where((k) => !physical.contains(k)).toList()..shuffle(rng);
      var updated = 0;
      for (final key in [...preferred, ...rest]) {
        if (updated >= drop) break;
        attrs[key] = clampInt(attrs[key]! - 1, 1, 99);
        updated++;
      }
      if (goalkeeping != null && goalkeeping.isNotEmpty) {
        final gkKeys = goalkeeping.keys.toList()..shuffle(rng);
        final gkDrop = min(gkKeys.length, max(1, drop ~/ 2));
        for (var i = 0; i < gkDrop; i++) {
          final key = gkKeys[i];
          goalkeeping[key] = clampInt(goalkeeping[key]! - 1, 1, 99);
        }
      }
    }
  }

  static List<Fixture> _generateFixtures(
    League league,
    List<String> clubIds,
    String newSeason,
    int startYear,
  ) {
    final teams = List<String>.of(clubIds);
    if (teams.length.isOdd) teams.add('BYE');
    final n = teams.length;
    final firstHalf = <List<(String, String)>>[];
    final fixed = teams[0];
    var rotating = teams.sublist(1);
    for (var round = 0; round < n - 1; round++) {
      final pairs = <(String, String)>[];
      if (round.isEven) {
        pairs.add((fixed, rotating[0]));
      } else {
        pairs.add((rotating[0], fixed));
      }
      for (var i = 1; i < n ~/ 2; i++) {
        final a = rotating[i];
        final b = rotating[n - 1 - i];
        if ((round + i).isEven) {
          pairs.add((a, b));
        } else {
          pairs.add((b, a));
        }
      }
      firstHalf.add(pairs);
      rotating = [rotating.last, ...rotating.sublist(0, rotating.length - 1)];
    }
    final allRounds = <List<(String, String)>>[...firstHalf];
    for (final pairs in firstHalf) {
      allRounds.add([for (final (home, away) in pairs) (away, home)]);
    }
    final leagueKey = league.id.replaceFirst('league:', '');
    final seasonCode = '${(startYear % 100).toString().padLeft(2, '0')}${((startYear + 1) % 100).toString().padLeft(2, '0')}';
    final start = DateTime(startYear, 8, 8);
    final end = DateTime(startYear + 1, 5, 24);
    final spanDays = end.difference(start).inDays;
    final fixtures = <Fixture>[];
    var index = 1;
    for (var r = 0; r < allRounds.length; r++) {
      final offsetDays = allRounds.length <= 1 ? 0 : (spanDays * r / (allRounds.length - 1)).round();
      final date = start.add(Duration(days: offsetDays));
      for (final (home, away) in allRounds[r]) {
        if (home == 'BYE' || away == 'BYE') continue;
        fixtures.add(Fixture(
          id: 'fixture:${leagueKey}_${seasonCode}_${index.toString().padLeft(4, '0')}',
          leagueId: league.id,
          season: newSeason,
          round: r + 1,
          roundLabel: 'Тур ${r + 1}',
          date: isoDate(date),
          time: '15:00',
          homeClubId: home,
          awayClubId: away,
          status: 'scheduled',
          homeScore: null,
          awayScore: null,
        ));
        index++;
      }
    }
    fixtures.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      return a.id.compareTo(b.id);
    });
    return fixtures;
  }
}
