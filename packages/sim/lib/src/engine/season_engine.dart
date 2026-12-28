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
import '../models/player_career.dart';
import '../models/season_archive.dart';
import '../transfer/transfer_engine.dart';
import 'archive_engine.dart';
import 'board_engine.dart';
import 'career_engine.dart';
import 'club_strategy_engine.dart';
import 'cohesion_engine.dart';
import 'european_coefficients.dart';
import 'european_cup_engine.dart';
import 'job_offer_engine.dart';
import 'league_table.dart';
import 'player_career_engine.dart';
import 'pyramid_engine.dart';
import 'press_promise_engine.dart';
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
    // Старые сохранения могли не содержать тренеров и стилей клубов ИИ.
    ClubStrategyEngine.ensure(data, state);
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
    final isPlayerMode = state.mode == CareerMode.player;
    final seasonStartYear = int.tryParse(state.season.split('/').first) ?? state.date.year;
    final endYear = seasonStartYear + 1;
    final newSeason = '$endYear/${((endYear + 1) % 100).toString().padLeft(2, '0')}';
    final newDate = DateTime(endYear, 7, 1);
    String clubName(String id) => data.clubById(id)?.name ?? id;
    final previousClubId = state.clubId;
    final previousClubName = clubName(previousClubId);

    // Нижние дивизионы: при первом межсезонье создаём пул клубов-претендентов
    // и включаем обмен 3 вверх / 3 вниз для всех 11 стран.
    PyramidEngine.ensurePool(data, state);
    PyramidEngine.normalizeLeagues(data);

    // 1. Итоговые таблицы до изменения составов лиг.
    final tables = <String, List<TableRow>>{};
    for (final league in data.leagues) {
      tables[league.id] = LeagueTable.compute(data, state, league.id);
    }
    // Таблица и лига каждого клуба до повышения/понижения — для пересчёта
    // бюджетов и призовых (составы лиг меняются ниже).
    final tableByClubId = <String, List<TableRow>>{};
    final oldLeagueByClubId = <String, League>{};
    for (final league in data.leagues) {
      final table = tables[league.id]!;
      for (final clubId in league.clubIds) {
        tableByClubId[clubId] = table;
        oldLeagueByClubId[clubId] = league;
      }
    }
    // Участники еврокубков следующего сезона определяются по итоговым таблицам
    // высших дивизионов до изменения составов лиг (повышения/понижения).
    final euroQualifiers = EuropeanCupEngine.qualifiersFromTables(
      tables,
      data: data,
      state: state,
    );
    final userLeague = data.clubById(state.clubId)?.leagueId;
    int? userFinalPosition;
    if (userLeague != null && tables[userLeague] != null) {
      final index = tables[userLeague]!.indexWhere((row) => row.clubId == state.clubId);
      if (index >= 0) userFinalPosition = index + 1;
    }

    // 1a. Обещания прессы оцениваются до сброса результатов сезона и
    // изменения составов лиг, чтобы просроченные в межсезонье обещания
    // не превращались ложно в «проваленные».
    PressPromiseEngine.evaluate(data, state, DateTime(endYear, 6, 30));

    // 1b. Оценка совета директоров: цель сезона, доверие и возможное увольнение.
    BoardSeasonEvaluation? boardEvaluation;
    if (!isPlayerMode && userLeague != null && userFinalPosition != null) {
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
    final dismissed = isPlayerMode ? false : (boardEvaluation?.dismissed ?? false);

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

    // 2a. Тренеры ИИ: отставки за провал, новый стиль и схема, вложения в
    // инфраструктуру. Делается до изменения составов лиг и пересчёта
    // репутации, чтобы ожидания считались по стартовым силам лиги.
    ClubStrategyEngine.processSeasonEnd(
      data: data,
      state: state,
      tables: tables,
      date: newDate,
    );

    // 2. Повышение/понижение по правилам лиг: для каждой пары соседних
    // дивизионов одной страны с заданными promotionSpots/relegationSpots.
    final newLeagueClubs = <String, List<String>>{
      for (final league in data.leagues) league.id: List<String>.of(league.clubIds),
    };
    final promotedIds = <String>[];
    final relegatedIds = <String>[];
    final promotedByLeague = <String, List<String>>{};
    final relegatedByLeague = <String, List<String>>{};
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
        promotedByLeague.putIfAbsent(upper.id, () => <String>[]).addAll(promoted);
        relegatedByLeague.putIfAbsent(lower.id, () => <String>[]).addAll(relegated);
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
    // 2b. Обмен с нижними дивизионами: в каждой стране нижняя часть таблицы
    // меняется с пулом клубов нижнего дивизиона (для Англии и Испании —
    // во втором дивизионе, для остальных 9 стран — в высшем).
    final departedFromLeagueLines = <String>[];
    PyramidEngine.applyMovement(
      data: data,
      state: state,
      newLeagueClubs: newLeagueClubs,
      tables: tables,
      movedIds: movedIds,
      promotedIds: promotedIds,
      relegatedIds: relegatedIds,
      promotedByLeague: promotedByLeague,
      relegatedByLeague: relegatedByLeague,
      departedFromLeagueLines: departedFromLeagueLines,
    );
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
    final leagueNameById = {for (final league in data.leagues) league.id: league.name};
    final promotionLines = <String>[];
    for (final entry in promotedByLeague.entries) {
      promotionLines.add(
        'В ${leagueNameById[entry.key] ?? entry.key} вышли: ${entry.value.map(clubName).join(', ')}.',
      );
    }
    final relegationLines = <String>[...departedFromLeagueLines];
    for (final entry in relegatedByLeague.entries) {
      if (entry.key.startsWith('out:')) continue;
      relegationLines.add(
        'В ${leagueNameById[entry.key] ?? entry.key} опустились: ${entry.value.map(clubName).join(', ')}.',
      );
    }
    if (promotedNames.isNotEmpty) {
      state.addArticle(
        category: 'league',
        headline: 'Повышение и понижение',
        body: [...promotionLines, ...relegationLines].join(' '),
        date: newDate,
      );
    }

    // 2c. Динамическая репутация клубов: спортивный результат меняет бренд,
    // коммерческие доходы, цели совета, трансферную привлекательность и
    // качество академии в следующих сезонах.
    _updateClubReputations(
      data: data,
      state: state,
      tables: tables,
      archive: archive,
      oldLeagueByClubId: oldLeagueByClubId,
      promotedIds: promotedIds.toSet(),
      relegatedIds: relegatedIds.toSet(),
    );
    final userRepChange = state.clubReputationChange[previousClubId] ?? 0;
    if (!isPlayerMode && userRepChange != 0) {
      final newRep = state.getReputation(previousClubId);
      state.addInboxMessage(
        category: 'board',
        title: userRepChange > 0 ? 'Репутация клуба выросла' : 'Репутация клуба снизилась',
        body: 'Репутация $previousClubName изменилась на ${userRepChange > 0 ? '+' : ''}$userRepChange '
            'и теперь составляет $newRep. От неё зависят коммерческие доходы, спонсоры, '
            'цели совета, интерес игроков и качество выпускников академии.',
        requiresAction: false,
        actionType: 'board',
        date: newDate,
      );
    }

    // Спонсорские бонусы за итоговое место в лиге (до перезаключения
    // спонсорских контрактов на новый сезон).
    SponsorEngine.applyPerformanceBonuses(
      data: data,
      state: state,
      tables: tables,
      date: newDate,
    );

    // Репутация тренера меняется по итогам сезона и влияет на предложения клубов.
    if (!isPlayerMode && boardEvaluation != null && userFinalPosition != null) {
      _updateCoachReputation(
        state,
        boardEvaluation,
        finalPosition: userFinalPosition,
        promoted: promotedIds.contains(previousClubId),
        relegated: relegatedIds.contains(previousClubId),
        dismissed: dismissed,
      );
    }

    // 3. Призовые всех клубов, масштабированные доходами лиги, и бюджеты
    // на новый сезон. Раньше призовые получал только пользователь, а
    // фиксированный top-up 40% бесконечно раздувал бюджеты.
    for (final league in data.leagues) {
      final table = tables[league.id] ?? const <TableRow>[];
      final n = table.length;
      if (n == 0) continue;
      for (var i = 0; i < n; i++) {
        final clubId = table[i].clubId;
        final clubState = state.clubState(clubId);
        if (clubState == null) continue;
        final position = i + 1;
        final prize = leaguePrizeEur(league, position, n);
        if (dismissed && clubId == previousClubId) continue;
        clubState.balanceEur += prize;
        clubState.transferBudgetEur += (prize * 0.35).round();
        if (clubId == state.clubId) {
          state.addLedgerEntry(
            category: 'prize',
            description: 'Призовые за сезон ($position-е место)',
            amountEur: prize,
            date: newDate,
          );
        }
      }
    }
    if (!dismissed && userLeague != null && userFinalPosition != null) {
      final clubState = state.clubState(state.clubId);
      if (clubState != null &&
          boardEvaluation != null &&
          boardEvaluation.objectiveMet) {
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

    // Доначисляем пропущенные месяцы завершившегося сезона (июнь и стартовый
    // июль), пока действуют ещё старые составы лиг и старые спонсоры.
    CareerEngine.applyMissedSeasonFinances(data, state, newDate);

    // Спонсорские контракты ИИ-клубов продлеваются/заключаются до расчёта
    // бюджетов, чтобы их доход учитывался в финансовом прогнозе.
    SponsorEngine.processNewSeason(data, state);

    for (final club in data.clubs) {
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      final clubState = state.clubState(club.id);
      if (clubState == null) continue;
      final forecast = BoardAdvisor.forecastForClub(
        data,
        state,
        club.id,
        table: tableByClubId[club.id] ?? tables[oldLeagueByClubId[club.id]?.id ?? ''],
      );
      final annualRevenue = forecast.monthlyRevenueEur * 12;
      // Зарплатный бюджет считается от текущих доходов лиги и клуба. Если
      // после вылета ведомость выше новых доходов, клуб вынужден сокращать
      // расходы, а не получает автоматическую прибавку к старой ведомости.
      final recalculatedWageBudget = (annualRevenue / 52 * 0.95).round();
      clubState.wageBudgetEurPerWeek = max(150000, recalculatedWageBudget);

      // Трансферный бюджет и баланс — от текущих доходов, без потолков от
      // стартовых значений датасета. Старый завышенный бюджет плавно
      // сокращается на 10% в год, а сверхприбыль уходит владельцам.
      final targetBudget = max(
        clubState.transferBudgetEur * 0.9,
        annualRevenue * 0.5,
      ).round();
      final dynamicBudgetCap = max(annualRevenue * 1.1, 3000000.0).round();
      clubState.transferBudgetEur = min(targetBudget, dynamicBudgetCap);

      final balanceCap = max(annualRevenue * 1.5, 15000000.0).round();
      if (clubState.balanceEur > balanceCap) {
        final excess = clubState.balanceEur - balanceCap;
        clubState.balanceEur = balanceCap;
        if (club.id == state.clubId) {
          state.addLedgerEntry(
            category: 'budget',
            description: 'Резерв и дивиденды владельцам',
            amountEur: -excess,
            date: newDate,
          );
        }
      }
      if (club.id == state.clubId) {
        state.addLedgerEntry(
          category: 'budget',
          description: 'Бюджет на сезон $newSeason',
          amountEur: clubState.transferBudgetEur,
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
      data.reassignPlayer(id, parentId);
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
      if (isPlayerMode && entry.key == state.careerPlayerId) continue;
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
          final newWage = _renewalWage(ps.weeklyWageEur, player.overall, player.age);
          final userClubState = state.clubState(clubId);
          final projectedBill = TransferEngine.wageBill(state, clubId) -
              ps.weeklyWageEur +
              newWage;
          final fitsBudget = userClubState == null ||
              userClubState.wageBudgetEurPerWeek <= 0 ||
              projectedBill <= userClubState.wageBudgetEurPerWeek;
          if (fitsBudget) {
            ps.contractUntil = '${endYear + years}-06-30';
            ps.weeklyWageEur = newWage;
            ps.morale = (ps.morale + 2).clamp(15.0, 98.0).toDouble();
            autoRenewedUser.add(player.shortName);
          } else {
            // Авто-продление не должно выводить ведомость за бюджет: игрок
            // покидает клуб, а заявка добирается доступными свободными агентами.
            expiredUser.add(player.shortName);
            _releasePlayer(data, state, entry.key, newDate);
          }
        } else {
          expiredUser.add(player.shortName);
          _releasePlayer(data, state, entry.key, newDate);
        }
        continue;
      }
      final roster = _roster(data, state, clubId);
      final teamLevel = _teamLevel(roster);
      final wageBill = TransferEngine.wageBill(state, clubId);
      final clubState = state.clubState(clubId);
      final demand = _renewalWage(ps.weeklyWageEur, player.overall, player.age);
      final groupCount = roster.where((p) => p.positionGroup == player.positionGroup).length;
      final minGroup = player.positionGroup == 'GK'
          ? max(TransferEngine.groupMin[player.positionGroup] ?? 0, 3)
          : (TransferEngine.groupMin[player.positionGroup] ?? 0);
      // ИИ продлевает не только звёзд, но и глубину состава: иначе каждый
      // сезон клубы массово отпускали игроков ротации и рынок свободных
      // агентов разрастался быстрее, чем его успевал поглощать.
      final minOverall = max(45, teamLevel - 13);
      // Если в заявке 30 игроков, это не повод отпускать всех, у кого
      // истёк контракт: лишние при необходимости отсекаются после возврата
      // аренд. Иначе клубы с полной заявкой массово пополняли рынок
      // свободных агентов каждый сезон.
      final wanted = player.age <= 34 &&
          player.overall >= minOverall &&
          roster.length <= TransferEngine.maxSquadSize;
      final affordable = clubState != null &&
          wageBill - ps.weeklyWageEur + demand <= clubState.wageBudgetEurPerWeek;
      final mustKeep = groupCount <= minGroup || roster.length <= 20;
      if (mustKeep || (wanted && affordable)) {
        final years = player.age <= 24 ? 4 : (player.age <= 29 ? 3 : (player.age <= 32 ? 2 : 1));
        ps.contractUntil = '${endYear + years}-06-30';
        ps.weeklyWageEur = demand;
        ps.morale = (ps.morale + 3).clamp(15.0, 98.0).toDouble();
      } else {
        _releasePlayer(data, state, entry.key, newDate);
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
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      _enforceSquadLimit(data, state, club.id, newDate);
    }
    // Страховка: в каждом клубе должны быть заявка (18–30) и позиционные минимумы.
    for (final club in data.clubs) {
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      _ensureClubMinimums(data, state, club.id, newDate);
    }

    // 5b. Завершение карьеры: ветераны 36+ лет уходят из футбола.
    final retiredUser = <String>[];
    final retireIds = <String>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      final player = data.playerById(entry.key);
      if (player == null || player.age < 36) continue;
      if (isPlayerMode && entry.key == state.careerPlayerId) continue;
      retireIds.add(entry.key);
      if (ps.clubId == state.clubId) retiredUser.add('${player.shortName} (${player.age})');
    }
    for (final id in retireIds) {
      _retirePlayer(data, state, id);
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
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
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
        // Умеренный взрослый прирост: раньше молодёжь гарантированно
        // прибавляла 2–3 overall за сезон, что раздувало долю 80+.
        delta = min(cap, rng.nextDouble() < 0.55 ? 1 : 0);
        if (ps.appearances >= 18 && rng.nextDouble() < 0.35) {
          delta = min(cap, delta + 1);
        }
      } else if (oldAge <= 25) {
        final cap = max(0, potential - oldOverall);
        delta = min(cap, rng.nextDouble() < 0.30 ? 1 : 0);
        if (ps.appearances >= 18 && rng.nextDouble() < 0.20) {
          delta = min(cap, delta + 1);
        }
      } else if (oldAge <= 28) {
        delta = rng.nextDouble() < 0.08 ? 1 : 0;
      } else if (oldAge <= 30) {
        delta = -rng.nextInt(2);
      } else if (oldAge <= 32) {
        delta = -(rng.nextDouble() < 0.65 ? 1 : 0);
      } else if (oldAge <= 34) {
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
        positions: List<String>.of(player.positions),
        primaryPosition: player.primaryPosition,
      );

      // Сброс сезонной статистики и состояния.
      ps.goals = 0;
      ps.assists = 0;
      ps.appearances = 0;
      ps.starts = 0;
      ps.yellowCards = 0;
      ps.injuryWeeks = 0;
      ps.injuryTotalWeeks = 0;
      ps.injuryReturnDate = null;
      ps.suspensionMatches = 0;
      ps.fitness = 100;
      ps.form = 0;
      ps.promisedRole = null;
      ps.unfulfilledPromiseMatches = 0;
      ps.lastTalkDate = null;
      // Молодые сохраняют недобранный прогресс до следующего сезона,
      // чтобы низкий годовой прирост не сгорал впустую.
      if (player.age > 23) {
        ps.trainingProgress = 0;
        ps.trainingAttributeGains = 0;
      } else {
        ps.trainingProgress = min(ps.trainingProgress, 9.5);
        ps.trainingAttributeGains = min(ps.trainingAttributeGains, 2);
      }
      ps.minutesPlayed = 0;
      ps.ratingSum = 0;
      ps.ratingCount = 0;
      ps.redCards = 0;
      ps.competitionStats.clear();
      ps.declineProgress = 0;
      ps.declineAttributeLosses = 0;
      ps.morale = (ps.morale * 0.65 + 65 * 0.35).clamp(35.0, 92.0).toDouble();
      // Пересчитываем стоимость только если рейтинг или возраст реально
      // изменились: иначе значения датасета затираются одинаковой формулой.
      if (actualDelta != 0 || oldAge >= 30) {
        ps.marketValueEur = estimateMarketValue(player.overall, player.potential, player.age);
        player.marketValueEur = ps.marketValueEur;
      }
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
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      _ensureClubMinimums(data, state, club.id, newDate);
    }

    // 6c. Рынок свободных агентов не должен разрастаться бесконечно: самая
    // возрастная и слабая часть невостребованных игроков завершает карьеру.
    _trimFreeAgentPool(data, state);

    // 6d. Коэффициенты прошлых еврокубковых сезонов плавно затухают:
    // путёвки следующего сезона уже распределены по старым значениям.
    EuropeanCoefficientEngine.decayForNewSeason(state);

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

    state.season = newSeason;
    state.date = newDate;
    state.coachAge += 1;
    state.results.clear();
    state.matchSummaries.clear();
    CohesionEngine.prune(state);
    state.lastMatchReport = null;
    state.incomingOffers.clear();
    state.syncTransferOfferInbox();
    state.transferOfferAttempts.clear();
    state.transferListed.clear();
    state.loanListed.clear();
    state.lineup = <String>[];
    state.bench = <String>[];
    if (isPlayerMode) {
      PlayerCareerEngine.onSeasonStart(data, state, newDate, endYear);
    }

    state.addArticle(
      category: 'season',
      headline: 'Новый сезон $newSeason',
      body: 'Стартует сезон $newSeason. Трансферное окно открыто до 31 августа. '
          'Календарь и составы обновлены, аренды завершены, игроки прошли этап развития.',
      date: newDate,
    );

    if (dismissed) {
      // Тренер покинул клуб, но карьера может продолжиться в другом клубе.
      ClubStrategyEngine.replaceManager(data, state, previousClubId, tag: 'user_out');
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

    if (isPlayerMode) {
      state.objectiveType = '';
      state.objectiveText = '';
      state.objectiveTarget = 0;
      state.cupObjectiveText = '';
      state.cupObjectiveTargetRound = 0;
      state.euroObjectiveText = '';
      state.euroObjectiveTargetStage = '';
      state.boardConfidence = 65;
      state.jobOffers.clear();
      final pc = state.playerCareer;
      final freeAgent = state.clubId.isEmpty;
      final message = StringBuffer(
        'Сезон $newSeason начался. ${freeAgent ? 'Вы свободный агент — выберите новый клуб.' : 'Ваш клуб: ${data.clubById(state.clubId)?.name ?? state.clubId}.'}',
      );
      if (pc != null && pc.offers.isNotEmpty) {
        message.write('\nПредложений клубов: ${pc.offers.length}.');
      }
      return SeasonTransitionResult(
        success: true,
        message: message.toString(),
        newSeason: newSeason,
        promoted: promotedNames,
        relegated: relegatedNames,
        userFinalPosition: userFinalPosition,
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
    for (final line in promotionLines) {
      buffer.write('\n$line');
    }
    for (final line in relegationLines) {
      buffer.write('\n$line');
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

  /// Пересчитывает репутацию всех клубов по итогам сезона: результат
  /// относительно ожиданий (по стартовой репутации), титул, еврокубки, кубок,
  /// повышение/понижение. Изменение за сезон ограничено ±6 пунктами.
  static void _updateClubReputations({
    required GameData data,
    required CareerState state,
    required Map<String, List<TableRow>> tables,
    required SeasonArchive archive,
    required Map<String, League> oldLeagueByClubId,
    required Set<String> promotedIds,
    required Set<String> relegatedIds,
  }) {
    state.clubReputationChange.clear();
    final applied = <String>{};
    int baseDelta(int actual, int expected) {
      final diff = expected - actual;
      if (diff >= 6) return 3;
      if (diff >= 3) return 2;
      if (diff >= 1) return 1;
      if (diff <= -6) return -3;
      if (diff <= -3) return -2;
      if (diff <= -1) return -1;
      return 0;
    }

    void applyDelta(String clubId, int delta) {
      final club = data.clubById(clubId);
      if (club == null) return;
      final oldRep = club.reputation;
      final newRep = (oldRep + delta).clamp(35, 97);
      final actualDelta = newRep - oldRep;
      club.reputation = newRep;
      state.clubReputation[clubId] = newRep;
      if (actualDelta != 0) state.clubReputationChange[clubId] = actualDelta;
    }

    for (final league in data.leagues) {
      final table = tables[league.id];
      if (table == null || table.isEmpty) continue;
      // Ожидаемое место — по репутации на старте сезона и старому составу
      // лиги (до повышения/понижения и пересчёта репутации).
      final oldMembers = oldLeagueByClubId.entries
          .where((entry) => entry.value.id == league.id)
          .map((entry) => entry.key)
          .toList();
      final expectedOrder = oldMembers
        ..sort((a, b) {
          final repA = data.clubById(a)?.reputation ?? 50;
          final repB = data.clubById(b)?.reputation ?? 50;
          final byRep = repB.compareTo(repA);
          return byRep != 0 ? byRep : a.compareTo(b);
        });
      final expectedRank = <String, int>{
        for (var i = 0; i < expectedOrder.length; i++) expectedOrder[i]: i + 1,
      };
      for (var i = 0; i < table.length; i++) {
        final clubId = table[i].clubId;
        if (data.clubById(clubId) == null) continue;
        applied.add(clubId);
        final actual = i + 1;
        var delta = baseDelta(actual, expectedRank[clubId] ?? actual);
        if (actual == 1) delta = max(delta, 2);
        if (promotedIds.contains(clubId)) delta += 3;
        if (relegatedIds.contains(clubId)) delta -= 3;
        // Еврокубковый титул и национальный кубок — дополнительный импульс.
        for (final comp in archive.competitions.values) {
          if (comp.winnerClubId != clubId) continue;
          if (comp.kind == 'euro') {
            delta += 2;
          } else if (comp.kind == 'cup') {
            delta += 1;
          }
        }
        applyDelta(clubId, delta.clamp(-6, 6));
      }
    }
    // Клубы, поднявшиеся из пула нижнего дивизиона (или опустившиеся туда),
    // не фигурируют в таблицах сильнейших лиг — учитываем их переход отдельно.
    for (final clubId in {...promotedIds, ...relegatedIds}) {
      if (applied.contains(clubId)) continue;
      final delta = promotedIds.contains(clubId) ? 3 : -3;
      applyDelta(clubId, delta);
    }
  }

  /// Публичная обёртка для тестов и инструментов: пересчитывает репутацию
  /// клубов по переданным таблицам без запуска полного межсезонья.
  static void recalculateClubReputationsForTest({
    required GameData data,
    required CareerState state,
    required Map<String, List<TableRow>> tables,
    required Map<String, League> oldLeagueByClubId,
    Set<String> promotedIds = const {},
    Set<String> relegatedIds = const {},
  }) {
    _updateClubReputations(
      data: data,
      state: state,
      tables: tables,
      archive: SeasonArchive(season: state.season, competitions: const {}),
      oldLeagueByClubId: oldLeagueByClubId,
      promotedIds: promotedIds,
      relegatedIds: relegatedIds,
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
  static int leaguePrizeEur(League league, int position, int tableSize) {
    final tv = max(1000000, league.tvRevenueEurPerSeason);
    final n = max(1, tableSize);
    final performance = n <= 1 ? 1.0 : (n - position) / (n - 1);
    final prize = tv * (0.35 + 0.21 * performance);
    return max(500000, prize.round());
  }

  static void _ensureClubMinimums(GameData data, CareerState state, String clubId, DateTime date) {
    final clubState = state.clubState(clubId);
    final wageBudget = clubState?.wageBudgetEurPerWeek ?? 0;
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
      final projectedBill = TransferEngine.wageBill(state, clubId);

      // Приоритет: нужная позиция в рамках бюджета -> любая позиция в рамках
      // бюджета -> нужная позиция с минимальной зарплатой (правило минимальной
      // заявки важнее бюджета) -> любая позиция с минимальной зарплатой.
      // Если свободных агентов нет вовсе — экстренный выпускник академии.
      Player? candidate;
      var candidateWage = 0;
      for (var pass = 0; pass < 4 && candidate == null; pass++) {
        final ignoreBudget = pass >= 2;
        final requireGroup = missingGroup != null && (pass == 0 || pass == 2);
        for (final entry in state.players.entries) {
          final ps = entry.value;
          if (ps.clubId != null || ps.loanParentClubId != null) continue;
          final player = data.playerById(entry.key);
          if (player == null || player.age > 34) continue;
          if (requireGroup && player.positionGroup != missingGroup) continue;
          final wage = max(ps.weeklyWageEur, estimateWeeklyWage(player.overall, player.age));
          if (!ignoreBudget && wageBudget > 0 && projectedBill + wage > wageBudget) continue;
          if (candidate == null) {
            candidate = player;
            candidateWage = wage;
            continue;
          }
          if (ignoreBudget) {
            // Вне бюджета выбираем самого дешёвого, чтобы не раздувать ведомость.
            if (wage < candidateWage || (wage == candidateWage && player.overall > candidate.overall)) {
              candidate = player;
              candidateWage = wage;
            }
          } else if (player.overall > candidate.overall) {
            candidate = player;
            candidateWage = wage;
          }
        }
      }
      if (candidate == null) {
        // Свободных агентов нет совсем: правило минимальной заявки сильнее
        // бюджета, поэтому вызываем экстренного выпускника академии.
        final club = data.clubById(clubId);
        if (club == null) break;
        final group = missingGroup ?? 'MID';
        YouthEngine.createEmergencyPlayer(
          data: data,
          state: state,
          club: club,
          positionGroup: group,
          date: date,
        );
        continue;
      }
      final ps = state.players[candidate.id]!;
      ps.clubId = clubId;
      data.reassignPlayer(candidate.id, clubId);
      ps.squadNumber = _nextSquadNumber(state, clubId);
      ps.contractUntil = '${date.year + 1}-06-30';
      ps.weeklyWageEur = candidateWage;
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

  static void _retirePlayer(GameData data, CareerState state, String playerId) {
    state.players.remove(playerId);
    state.playerDevelopment.remove(playerId);
    state.newPlayers.removeWhere((player) => player.id == playerId);
    state.individualPrograms.remove(playerId);
    state.pairCohesion.removeWhere(
      (key, _) => key.startsWith('$playerId|') || key.endsWith('|$playerId'),
    );
    state.forgetPlayerTactics(playerId);
    state.transferListed.remove(playerId);
    state.loanListed.remove(playerId);
    state.watchlist.remove(playerId);
    state.incomingOffers.removeWhere(
      (offer) => offer.playerId == playerId || offer.incomingPlayerId == playerId,
    );
    state.syncTransferOfferInbox();
    data.removePlayer(playerId);
  }

  /// Оставляет на рынке свободных агентов ограниченный пул: без этого
  /// ежегодные отчисления из переполненных заявок и академий накапливались
  /// бы быстрее, чем клубы успевают подписывать игроков.
  static void _trimFreeAgentPool(GameData data, CareerState state) {
    const maxFreeAgents = 360;
    final freeIds = <String>[
      for (final entry in state.players.entries)
        if (entry.value.clubId == null &&
            entry.value.loanParentClubId == null &&
            !(state.mode == CareerMode.player && entry.key == state.careerPlayerId))
          entry.key,
    ];
    if (freeIds.length <= maxFreeAgents) return;
    freeIds.sort((a, b) {
      final pa = data.playerById(a);
      final pb = data.playerById(b);
      final ageA = pa?.age ?? 99;
      final ageB = pb?.age ?? 99;
      final byAge = ageB.compareTo(ageA);
      if (byAge != 0) return byAge;
      final overallA = pa?.overall ?? 0;
      final overallB = pb?.overall ?? 0;
      final byOverall = overallA.compareTo(overallB);
      if (byOverall != 0) return byOverall;
      return a.compareTo(b);
    });
    final removeCount = freeIds.length - maxFreeAgents;
    for (var i = 0; i < removeCount; i++) {
      _retirePlayer(data, state, freeIds[i]);
    }
  }

  static void _releasePlayer(GameData data, CareerState state, String playerId, DateTime date) {
    final ps = state.players[playerId];
    if (ps == null) return;
    ps.clubId = null;
    data.reassignPlayer(playerId, null);
    ps.squadNumber = null;
    ps.contractUntil = isoDate(date);
    ps.loanParentClubId = null;
    ps.loanWageSharePct = 50;
    ps.loanEndDate = null;
    ps.promisedRole = null;
    ps.unfulfilledPromiseMatches = 0;
    ps.lastTalkDate = null;
    state.individualPrograms.remove(playerId);
    state.pairCohesion.removeWhere(
      (key, _) => key.startsWith('$playerId|') || key.endsWith('|$playerId'),
    );
    state.forgetPlayerTactics(playerId);
    state.transferListed.remove(playerId);
    state.loanListed.remove(playerId);
    state.incomingOffers.removeWhere(
      (offer) => offer.playerId == playerId || offer.incomingPlayerId == playerId,
    );
    state.syncTransferOfferInbox();
  }

  static void _enforceSquadLimit(GameData data, CareerState state, String clubId, DateTime date) {
    final arrivals = TransferEngine.permanentArrivalIndex(state);
    var guard = 0;
    while (TransferEngine.squadSize(state, clubId) > TransferEngine.maxSquadSize && guard < 40) {
      guard++;
      final roster = _roster(data, state, clubId)..sort((a, b) => a.overall.compareTo(b.overall));
      Player? candidate;
      // Сначала сохраняем недавних новичков (меньше двух лет в клубе);
      // если иных вариантов нет — освобождаем и их ради лимита заявки.
      for (var pass = 0; pass < 2 && candidate == null; pass++) {
        for (final player in roster) {
          final ps = state.players[player.id];
          if (ps == null || ps.loanParentClubId != null) continue;
          if (state.mode == CareerMode.player && player.id == state.careerPlayerId) {
            continue;
          }
          if (pass == 0 &&
              !TransferEngine.minimumStayCompleted(
                arrival: arrivals['${player.id}|$clubId'],
                now: date,
              )) {
            continue;
          }
          final groupCount = roster.where((p) => p.positionGroup == player.positionGroup).length;
          final minKeep = player.positionGroup == 'GK'
              ? 3
              : (TransferEngine.groupMin[player.positionGroup] ?? 0);
          if (groupCount > minKeep) {
            candidate = player;
            break;
          }
        }
      }
      if (candidate == null) break;
      _releasePlayer(data, state, candidate.id, date);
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
