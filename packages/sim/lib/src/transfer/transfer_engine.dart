import 'dart:math';

import '../contract/player_talks.dart' show PlayerTalks, formatEuroShort;
import '../engine/cohesion_engine.dart';
import '../models/career_state.dart';
import '../models/club.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';
import 'transfer_calendar.dart';
import 'transfer_models.dart';

class _Need {
  const _Need(this.slot, this.score);

  final String slot;
  final double score;
}

class _AICandidate {
  const _AICandidate({
    required this.playerId,
    required this.fromClubId,
    required this.toClubId,
    required this.feeEur,
    required this.wageEur,
    required this.years,
    required this.rolePromise,
    required this.needScore,
    this.score = 0,
  });

  final String playerId;
  final String? fromClubId;
  final String toClubId;
  final int feeEur;
  final int wageEur;
  final int years;
  final String rolePromise;
  final double needScore;
  final double score;
}

/// Снимок рынка на один день: росторы, ведомости, нужды и кэш цен.
/// Пересобирается после каждой сделки, чтобы не сканировать всех игроков на каждый запрос.
class _MarketContext {
  _MarketContext._(this.data, this.state);

  factory _MarketContext.build(GameData data, CareerState state) {
    final ctx = _MarketContext._(data, state);
    for (final entry in state.players.entries) {
      final ps = entry.value;
      final clubId = ps.clubId;
      if (clubId != null) {
        final player = data.playerById(entry.key);
        if (player != null) {
          ctx.rosters.putIfAbsent(clubId, () => <Player>[]).add(player);
          ctx.squadSizes[clubId] = (ctx.squadSizes[clubId] ?? 0) + 1;
          final share = ps.loanParentClubId != null ? ps.loanWageSharePct : 100;
          ctx.wageBills[clubId] = (ctx.wageBills[clubId] ?? 0) + (ps.weeklyWageEur * share / 100).round();
          if (clubId != state.clubId && ps.loanParentClubId == null) {
            ctx.slotCandidates.putIfAbsent(TransferEngine._slotOf(player), () => <Player>[]).add(player);
          }
        }
      } else if (ps.loanParentClubId == null) {
        final player = data.playerById(entry.key);
        if (player != null) {
          ctx.slotCandidates.putIfAbsent(TransferEngine._slotOf(player), () => <Player>[]).add(player);
        }
      }
      final parent = ps.loanParentClubId;
      if (parent != null) {
        ctx.wageBills[parent] =
            (ctx.wageBills[parent] ?? 0) + (ps.weeklyWageEur * (100 - ps.loanWageSharePct) / 100).round();
      }
    }
    for (final roster in ctx.rosters.values) {
      roster.sort((a, b) => b.overall.compareTo(a.overall));
    }
    for (final pool in ctx.slotCandidates.values) {
      pool.sort((a, b) => b.overall.compareTo(a.overall));
    }
    final clubIds = <String>{...ctx.rosters.keys, ...data.clubs.map((c) => c.id)};
    for (final clubId in clubIds) {
      final roster = ctx.rosters[clubId] ?? const <Player>[];
      final counts = <String, int>{};
      for (final player in roster) {
        final group = player.positionGroup;
        counts[group] = (counts[group] ?? 0) + 1;
      }
      ctx.groupCounts[clubId] = counts;
      if (roster.isEmpty) {
        ctx.teamLevels[clubId] = 60;
      } else {
        final top = roster.take(11).toList(growable: false);
        ctx.teamLevels[clubId] = top.fold<double>(0, (sum, p) => sum + p.overall) / top.length;
      }
    }
    return ctx;
  }

  final GameData data;
  final CareerState state;
  final Map<String, List<Player>> rosters = {};
  final Map<String, int> squadSizes = {};
  final Map<String, int> wageBills = {};
  final Map<String, Map<String, int>> groupCounts = {};
  final Map<String, double> teamLevels = {};
  final Map<String, List<Player>> slotCandidates = {};
  final Map<String, int> _askingCache = {};
  final Map<String, List<_Need>> _needsCache = {};

  List<Player> roster(String clubId) => rosters[clubId] ?? const [];
  int squadSize(String clubId) => squadSizes[clubId] ?? 0;
  int wageBill(String clubId) => wageBills[clubId] ?? 0;
  double teamLevel(String clubId) => teamLevels[clubId] ?? 60;

  bool canSell(String clubId, String playerId) {
    final player = data.playerById(playerId);
    if (player == null) return false;
    if (squadSize(clubId) <= TransferEngine.minSquadSize) return false;
    final count = groupCounts[clubId]?[player.positionGroup] ?? 0;
    return count > (TransferEngine.groupMin[player.positionGroup] ?? 0);
  }

  int askingPrice(String playerId) {
    final cached = _askingCache[playerId];
    if (cached != null) return cached;
    final ps = state.playerState(playerId);
    final sellerId = ps?.clubId;
    final value = sellerId == null
        ? 0
        : TransferEngine._askingPriceWithRoster(data, state, playerId, roster(sellerId));
    _askingCache[playerId] = value;
    return value;
  }

  List<_Need> needs(String clubId) {
    return _needsCache.putIfAbsent(
      clubId,
      () => TransferEngine._computeNeeds(data, state, clubId, roster(clubId), teamLevel(clubId)),
    );
  }
}

/// Трансферный рынок: оценка, переговоры, аренды, свободные агенты,
/// входящие предложения и активность ИИ.
class TransferEngine {
  const TransferEngine._();

  static const int maxSquadSize = 30;
  static const int minSquadSize = 18;
  static const int maxPerSlotPerWindow = 2;
  static const int maxSigningsPerWindowAI = 4;

  static const Map<String, int> groupMin = {'GK': 2, 'DEF': 7, 'MID': 7, 'FWD': 3};

  static const Map<String, int> slotTargets = {
    'GK': 3,
    'CB': 4,
    'LB': 2,
    'RB': 2,
    'DM': 2,
    'CM': 3,
    'AM': 2,
    'W': 4,
    'ST': 3,
  };

  static const Map<String, String> slotLabelsRu = {
    'GK': 'вратаря',
    'CB': 'центрального защитника',
    'LB': 'левого защитника',
    'RB': 'правого защитника',
    'DM': 'опорного полузащитника',
    'CM': 'центрального полузащитника',
    'AM': 'атакующего полузащитника',
    'W': 'вингера',
    'ST': 'нападающего',
  };

  static String _slotOf(Player p) {
    switch (p.primaryPosition) {
      case 'GK':
        return 'GK';
      case 'CB':
        return 'CB';
      case 'LB':
        return 'LB';
      case 'RB':
        return 'RB';
      case 'DM':
        return 'DM';
      case 'CM':
        return 'CM';
      case 'AM':
        return 'AM';
      case 'LW':
      case 'RW':
        return 'W';
      default:
        return 'ST';
    }
  }

  static String _clubName(GameData data, String? clubId) {
    if (clubId == null) return 'Свободный агент';
    return data.clubById(clubId)?.name ?? 'клуб';
  }

  static List<Player> _rosterPlayers(GameData data, CareerState state, String clubId) {
    final result = <Player>[];
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      final player = data.playerById(entry.key);
      if (player != null) result.add(player);
    }
    return result;
  }

  static int squadSize(CareerState state, String clubId) {
    var count = 0;
    for (final ps in state.players.values) {
      if (ps.clubId == clubId) count++;
    }
    return count;
  }

  /// Зарплатная ведомость клуба с учётом долей по арендам.
  static int wageBill(CareerState state, String clubId) {
    var total = 0;
    for (final ps in state.players.values) {
      if (ps.clubId == clubId) {
        if (ps.loanParentClubId != null) {
          total += (ps.weeklyWageEur * ps.loanWageSharePct / 100).round();
        } else {
          total += ps.weeklyWageEur;
        }
      } else if (ps.loanParentClubId == clubId) {
        total += (ps.weeklyWageEur * (100 - ps.loanWageSharePct) / 100).round();
      }
    }
    return total;
  }

  static bool _canSellFromClub(GameData data, CareerState state, String clubId, String playerId) {
    final player = data.playerById(playerId);
    if (player == null) return false;
    final roster = _rosterPlayers(data, state, clubId);
    if (roster.length <= minSquadSize) return false;
    final group = player.positionGroup;
    final groupCount = roster.where((p) => p.positionGroup == group).length;
    return groupCount > (groupMin[group] ?? 0);
  }

  static Map<String, int> signingsThisWindow(GameData data, CareerState state, String clubId) {
    final window = TransferCalendar.windowFor(state.date);
    final result = <String, int>{};
    if (window == TransferWindow.closed) return result;
    for (final record in state.transferHistory) {
      if (record.toClubId != clubId || record.isLoan) continue;
      final recordDate = parseIsoDate(record.date);
      if (recordDate.year != state.date.year) continue;
      if (TransferCalendar.windowFor(recordDate) != window) continue;
      final player = data.playerById(record.playerId);
      if (player == null) continue;
      final slot = _slotOf(player);
      result[slot] = (result[slot] ?? 0) + 1;
    }
    return result;
  }

  /// Запрашиваемая цена клуба за игрока (0 для свободного агента).
  static int askingPrice(GameData data, CareerState state, String playerId) {
    final ps = state.playerState(playerId);
    if (ps == null || ps.clubId == null || ps.loanParentClubId != null) return 0;
    final roster = _rosterPlayers(data, state, ps.clubId!)..sort((a, b) => b.overall.compareTo(a.overall));
    return _askingPriceWithRoster(data, state, playerId, roster);
  }

  static int _askingPriceWithRoster(
    GameData data,
    CareerState state,
    String playerId,
    List<Player> rosterSorted,
  ) {
    final player = data.playerById(playerId);
    final ps = state.playerState(playerId);
    if (player == null || ps == null || ps.clubId == null || ps.loanParentClubId != null) return 0;
    final market = max(ps.marketValueEur, 100000).toDouble();
    var multiplier = 1.0;

    final rank = rosterSorted.indexWhere((p) => p.id == playerId);
    if (state.transferListed.contains(playerId)) {
      multiplier *= 0.82;
    } else if (rank >= 0 && rank < 3) {
      multiplier *= 1.35;
    } else if (rank >= 0 && rank < 8) {
      multiplier *= 1.10;
    }

    final end = parseIsoDate(ps.contractUntil);
    final current = DateTime(state.date.year, state.date.month, state.date.day);
    final daysLeft = end.difference(current).inDays;
    if (daysLeft <= 365) {
      multiplier *= 0.80;
    } else if (daysLeft >= 365 * 4) {
      multiplier *= 1.10;
    }

    if (player.age <= 23 && (player.potential - player.overall) >= 5) {
      multiplier *= 1.15;
    } else if (player.age >= 32) {
      multiplier *= 0.80;
    }

    final group = player.positionGroup;
    final groupCount = rosterSorted.where((p) => p.positionGroup == group).length;
    if (groupCount <= (groupMin[group] ?? 0)) {
      multiplier *= 1.6;
    }

    final raw = market * multiplier;
    final step = raw >= 20000000 ? 1000000 : (raw >= 2000000 ? 100000 : 10000);
    final rounded = (raw / step).round() * step;
    return max(step, rounded);
  }

  /// Зарплата, которую запросит игрок при переходе в [buyingClubId].
  static int wageDemand(GameData data, CareerState state, String playerId, String buyingClubId) {
    final player = data.playerById(playerId);
    final ps = state.playerState(playerId);
    if (player == null || ps == null) return 0;
    final base = max(ps.weeklyWageEur, 1000).toDouble();
    final overallFactor = 1.0 + max(0, player.overall - 72) * 0.012;
    final double ageFactor;
    if (player.age <= 23) {
      ageFactor = 1.08;
    } else if (player.age <= 29) {
      ageFactor = 1.03;
    } else if (player.age <= 32) {
      ageFactor = 0.98;
    } else {
      ageFactor = 0.90;
    }
    final formFactor = 1.0 + max(0.0, ps.form) * 0.12;
    final fromClub = ps.clubId == null ? null : data.clubById(ps.clubId!);
    final toClub = data.clubById(buyingClubId);
    final repDiff = (fromClub?.reputation ?? 55) - (toClub?.reputation ?? 60);
    var repFactor = 1.0;
    if (repDiff > 0) {
      repFactor += min(0.35, repDiff * 0.012);
    } else if (repDiff < -8) {
      repFactor -= 0.05;
    }
    final unhappyFactor = (ps.morale < 45 || state.transferListed.contains(playerId)) ? 0.90 : 1.0;
    final raw = base * overallFactor * ageFactor * formFactor * repFactor * unhappyFactor;
    final rounded = (raw / 500).round() * 500;
    return max(1000, min(rounded, (base * 3.0).round() + 5000));
  }

  static TransferNegotiationResult _evaluatePlayerMove({
    required GameData data,
    required CareerState state,
    required String playerId,
    required String buyingClubId,
    required int offeredWageEur,
    required int years,
    required String rolePromise,
    required bool isLoan,
    required int loanWageSharePct,
    int? rivalsCount,
  }) {
    final player = data.playerById(playerId);
    final ps = state.playerState(playerId);
    final toClub = data.clubById(buyingClubId);
    if (player == null || ps == null || toClub == null) {
      return const TransferNegotiationResult(accepted: false, message: 'Игрок или клуб не найдены.');
    }
    final fromClub = ps.clubId == null ? null : data.clubById(ps.clubId!);
    final demand = wageDemand(data, state, playerId, buyingClubId);
    final reputationGap = (fromClub?.reputation ?? 55) - toClub.reputation;

    if (isLoan) {
      if (player.age >= 27 && player.overall >= 80 && reputationGap > 10) {
        return TransferNegotiationResult(
          accepted: false,
          message: '${player.shortName} не хочет уходить в аренду в менее сильный клуб.',
          demandWageEur: demand,
        );
      }
      if (player.age > 25 && player.overall > 78 && rolePromise != 'key_player') {
        return TransferNegotiationResult(
          accepted: false,
          message: '${player.shortName} не заинтересован в аренде без гарантии игрового времени.',
          demandWageEur: demand,
        );
      }
      return TransferNegotiationResult(
        accepted: true,
        message: '${player.shortName} согласен на аренду.',
        demandWageEur: demand,
      );
    }

    if (years < 1 || years > 5) {
      return const TransferNegotiationResult(
        accepted: false,
        message: 'Срок контракта должен быть от 1 до 5 лет.',
      );
    }

    // Сильные игроки в расцвете не идут в заметно более слабые клубы.
    if (player.age >= 23 && player.age <= 29 && player.overall >= 80 && reputationGap > 12) {
      final neededWage = (demand * 1.4).round();
      if (!(offeredWageEur >= neededWage && rolePromise == 'key_player')) {
        return TransferNegotiationResult(
          accepted: false,
          countered: true,
          message: '${player.shortName} не хочет переходить в клуб с меньшей репутацией. '
              'Он готов обсуждать переход только как ключевой игрок с зарплатой от ${formatEuroShort(neededWage)}/нед.',
          demandWageEur: neededWage,
          nextWageEur: neededWage,
        );
      }
    } else if (player.overall >= 75 && reputationGap > 18) {
      final neededWage = (demand * 1.15).round();
      if (!(offeredWageEur >= neededWage && rolePromise == 'key_player')) {
        return TransferNegotiationResult(
          accepted: false,
          countered: true,
          message: '${player.shortName} сомневается в спортивных перспективах клуба. '
              'Нужна роль ключевого игрока и зарплата от ${formatEuroShort(neededWage)}/нед.',
          demandWageEur: neededWage,
          nextWageEur: neededWage,
        );
      }
    }

    // Конкуренция за место в составе.
    final rivals = rivalsCount ??
        _rosterPlayers(data, state, buyingClubId)
            .where((p) => p.positionGroup == player.positionGroup && p.overall >= player.overall - 1)
            .length;
    if (rivals >= 3 && rolePromise != 'key_player') {
      final neededWage = (demand * 1.15).round();
      if (offeredWageEur < neededWage) {
        return TransferNegotiationResult(
          accepted: false,
          countered: true,
          message: '${player.shortName} хочет гарантий игрового времени: роль ключевого игрока '
              'или зарплата от ${formatEuroShort(neededWage)}/нед.',
          demandWageEur: neededWage,
          nextWageEur: neededWage,
        );
      }
    }

    if (offeredWageEur < (demand * 0.9).round()) {
      return TransferNegotiationResult(
        accepted: false,
        countered: true,
        message: '${player.shortName} просит зарплату около ${formatEuroShort(demand)}/нед.',
        demandWageEur: demand,
        nextWageEur: demand,
      );
    }

    return TransferNegotiationResult(
      accepted: true,
      message: '${player.shortName} согласен на переход.',
      demandWageEur: demand,
    );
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

  static TransferRecord _executeTransfer({
    required GameData data,
    required CareerState state,
    required String playerId,
    required String? fromClubId,
    required String toClubId,
    required int feeEur,
    required int wageEur,
    required int years,
    required bool isLoan,
    required int loanWageSharePct,
    required String rolePromise,
    required String dateIso,
  }) {
    final ps = state.players[playerId]!;
    final fromState = fromClubId == null ? null : state.clubState(fromClubId);
    final toState = state.clubState(toClubId);

    if (isLoan) {
      final endYear = state.date.month >= 7 ? state.date.year + 1 : state.date.year;
      ps.loanParentClubId = fromClubId;
      ps.loanWageSharePct = loanWageSharePct.clamp(0, 100);
      ps.loanEndDate = '$endYear-06-30';
      ps.clubId = toClubId;
      ps.squadNumber = _nextSquadNumber(state, toClubId);
    } else {
      fromState?.transferBudgetEur += (feeEur * 0.7).round();
      fromState?.balanceEur += feeEur;
      toState?.transferBudgetEur -= feeEur;
      toState?.balanceEur -= feeEur;
      ps.contractUntil = '${state.date.year + years}-06-30';
      ps.weeklyWageEur = wageEur;
      ps.clubId = toClubId;
      ps.squadNumber = _nextSquadNumber(state, toClubId);
      ps.loanParentClubId = null;
      ps.loanWageSharePct = 50;
      ps.loanEndDate = null;
      ps.promisedRole = (rolePromise == 'key_player' || rolePromise == 'first_team') ? 'starter' : null;
      ps.unfulfilledPromiseMatches = 0;
      ps.lastTalkDate = null;
      ps.morale = (ps.morale + 5).clamp(15.0, 98.0).toDouble();
      ps.addForm(0.05);
    }

    if (state.clubId == fromClubId) {
      state.lineup = state.lineup.where((id) => id != playerId).toList();
      state.bench = state.bench.where((id) => id != playerId).toList();
      state.transferListed.remove(playerId);
      state.loanListed.remove(playerId);
    }
    state.incomingOffers.removeWhere((offer) => offer.playerId == playerId);
    CohesionEngine.forgetPlayer(state, playerId);

    final record = TransferRecord(
      id: 'transfer:${state.nextTransferId++}',
      date: dateIso,
      playerId: playerId,
      fromClubId: fromClubId,
      toClubId: toClubId,
      feeEur: isLoan ? 0 : feeEur,
      wageEur: isLoan ? ps.weeklyWageEur : wageEur,
      years: isLoan ? 0 : years,
      isLoan: isLoan,
      loanWageSharePct: loanWageSharePct,
    );
    state.transferHistory.add(record);

    final playerName = data.playerById(playerId)?.shortName ?? 'Игрок';
    if (toClubId == state.clubId) {
      final description = isLoan
          ? 'Аренда: $playerName (из ${_clubName(data, fromClubId)})'
          : (fromClubId == null
              ? 'Подписание свободного агента: $playerName'
              : 'Покупка: $playerName (из ${_clubName(data, fromClubId)})');
      state.addLedgerEntry(
        category: 'transfer',
        description: description,
        amountEur: isLoan ? 0 : -feeEur,
        date: parseIsoDate(dateIso),
      );
    } else if (fromClubId == state.clubId) {
      final description = isLoan
          ? 'Аренда: $playerName (в ${_clubName(data, toClubId)})'
          : 'Продажа: $playerName (в ${_clubName(data, toClubId)})';
      state.addLedgerEntry(
        category: 'transfer',
        description: description,
        amountEur: isLoan ? 0 : feeEur,
        date: parseIsoDate(dateIso),
      );
    }
    return record;
  }

  /// Предложение пользователя о покупке игрока (или подписании свободного агента).
  static TransferNegotiationResult bidForPlayer({
    required GameData data,
    required CareerState state,
    required String playerId,
    required int feeEur,
    required int wageEur,
    required int years,
    String rolePromise = 'rotation',
  }) {
    final player = data.playerById(playerId);
    final ps = state.playerState(playerId);
    if (player == null || ps == null) {
      return const TransferNegotiationResult(accepted: false, message: 'Игрок не найден.');
    }
    final buyingClubId = state.clubId;
    if (ps.loanParentClubId != null) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${player.shortName} находится в аренде — переход невозможен до её окончания.',
      );
    }
    if (ps.clubId == buyingClubId) {
      return TransferNegotiationResult(accepted: false, message: '${player.shortName} уже выступает за ваш клуб.');
    }
    final isFreeAgent = ps.clubId == null;
    if (!isFreeAgent && TransferCalendar.windowFor(state.date) == TransferWindow.closed) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'Трансферное окно закрыто. Доступны только свободные агенты.',
      );
    }
    final buyingState = state.clubState(buyingClubId);
    if (buyingState == null) {
      return const TransferNegotiationResult(accepted: false, message: 'Ваш клуб не найден.');
    }
    if (squadSize(state, buyingClubId) >= maxSquadSize) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'В заявке уже $maxSquadSize игроков. Сначала продайте или отпустите кого-нибудь.',
      );
    }
    final effectiveFee = isFreeAgent ? 0 : feeEur;
    if (effectiveFee > buyingState.transferBudgetEur) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'Недостаточно трансферного бюджета: нужно ${formatEuroShort(effectiveFee)}, '
            'доступно ${formatEuroShort(buyingState.transferBudgetEur)}.',
        askingPriceEur: isFreeAgent ? 0 : askingPrice(data, state, playerId),
      );
    }
    final currentWageBill = wageBill(state, buyingClubId);
    if (currentWageBill + wageEur > buyingState.wageBudgetEurPerWeek) {
      final room = max(0, buyingState.wageBudgetEurPerWeek - currentWageBill);
      return TransferNegotiationResult(
        accepted: false,
        message: 'Превышен зарплатный бюджет: свободно ${formatEuroShort(room)}/нед, '
            'а игрок просит ${formatEuroShort(wageEur)}/нед.',
      );
    }
    final slot = _slotOf(player);
    final slotSignings = signingsThisWindow(data, state, buyingClubId)[slot] ?? 0;
    if (slotSignings >= maxPerSlotPerWindow) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'В это окно клуб уже подписал $maxPerSlotPerWindow игроков на позицию ${slotLabelsRu[slot]} — '
            'нужно укреплять другие позиции.',
      );
    }

    String? sellerId = ps.clubId;
    int? asking;
    if (!isFreeAgent) {
      asking = askingPrice(data, state, playerId);
      if (!_canSellFromClub(data, state, sellerId!, playerId)) {
        return TransferNegotiationResult(
          accepted: false,
          message: '${_clubName(data, sellerId)} не готов отпустить ${player.shortName}: не хватает игроков на позиции.',
          askingPriceEur: asking,
        );
      }
      if (feeEur < (asking * 0.82).round()) {
        return TransferNegotiationResult(
          accepted: false,
          message: '${_clubName(data, sellerId)} требует около ${formatEuroShort(asking)}.',
          askingPriceEur: asking,
          nextFeeEur: asking,
        );
      }
      if (feeEur < (asking * 0.97).round()) {
        return TransferNegotiationResult(
          accepted: false,
          countered: true,
          message: '${_clubName(data, sellerId)} готов отпустить ${player.shortName} за ${formatEuroShort(asking)}.',
          askingPriceEur: asking,
          nextFeeEur: asking,
        );
      }
    }

    final playerResult = _evaluatePlayerMove(
      data: data,
      state: state,
      playerId: playerId,
      buyingClubId: buyingClubId,
      offeredWageEur: wageEur,
      years: years,
      rolePromise: rolePromise,
      isLoan: false,
      loanWageSharePct: 50,
    );
    if (!playerResult.accepted) {
      return TransferNegotiationResult(
        accepted: false,
        countered: true,
        message: playerResult.message,
        askingPriceEur: asking,
        demandWageEur: playerResult.demandWageEur,
        nextWageEur: playerResult.nextWageEur,
      );
    }

    final record = _executeTransfer(
      data: data,
      state: state,
      playerId: playerId,
      fromClubId: sellerId,
      toClubId: buyingClubId,
      feeEur: effectiveFee,
      wageEur: wageEur,
      years: years,
      isLoan: false,
      loanWageSharePct: 50,
      rolePromise: rolePromise,
      dateIso: isoDate(state.date),
    );
    if (isFreeAgent) {
      state.addArticle(
        category: 'transfer',
        headline: 'Свободный агент: ${player.shortName} — ваш игрок',
        body: 'Подписан контракт на $years лет. Зарплата — ${formatEuroShort(wageEur)}/нед.',
      );
    } else {
      state.addArticle(
        category: 'transfer',
        headline: 'Трансфер: ${player.shortName} переходит в ${_clubName(data, buyingClubId)}',
        body: 'Сумма сделки — ${formatEuroShort(effectiveFee)}, зарплата — ${formatEuroShort(wageEur)}/нед, '
            'контракт на $years лет.',
      );
    }
    return TransferNegotiationResult(
      accepted: true,
      message: '${player.shortName} — игрок ${_clubName(data, buyingClubId)}! '
          'Сумма: ${formatEuroShort(effectiveFee)}, зарплата: ${formatEuroShort(wageEur)}/нед.',
      askingPriceEur: asking,
      demandWageEur: playerResult.demandWageEur,
      record: record,
    );
  }

  /// Запрос аренды игрока у его клуба.
  static TransferNegotiationResult loanRequest({
    required GameData data,
    required CareerState state,
    required String playerId,
    int loanWageSharePct = 50,
    String rolePromise = 'first_team',
  }) {
    final player = data.playerById(playerId);
    final ps = state.playerState(playerId);
    if (player == null || ps == null) {
      return const TransferNegotiationResult(accepted: false, message: 'Игрок не найден.');
    }
    final buyingClubId = state.clubId;
    if (ps.loanParentClubId != null) {
      return TransferNegotiationResult(accepted: false, message: '${player.shortName} уже находится в аренде.');
    }
    if (ps.clubId == buyingClubId) {
      return TransferNegotiationResult(accepted: false, message: '${player.shortName} уже в вашем клубе.');
    }
    if (ps.clubId == null) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${player.shortName} — свободный агент. Его можно подписать по контракту, а не взять в аренду.',
      );
    }
    if (TransferCalendar.windowFor(state.date) == TransferWindow.closed) {
      return TransferNegotiationResult(accepted: false, message: 'Трансферное окно закрыто.');
    }
    final buyingState = state.clubState(buyingClubId);
    if (buyingState == null) {
      return const TransferNegotiationResult(accepted: false, message: 'Ваш клуб не найден.');
    }
    if (squadSize(state, buyingClubId) >= maxSquadSize) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'В заявке уже $maxSquadSize игроков. Сначала продайте или отпустите кого-нибудь.',
      );
    }
    final share = loanWageSharePct.clamp(0, 100);
    final shareWage = (ps.weeklyWageEur * share / 100).round();
    final currentWageBill = wageBill(state, buyingClubId);
    if (currentWageBill + shareWage > buyingState.wageBudgetEurPerWeek) {
      final room = max(0, buyingState.wageBudgetEurPerWeek - currentWageBill);
      return TransferNegotiationResult(
        accepted: false,
        message: 'Превышен зарплатный бюджет: аренда потребует ${formatEuroShort(shareWage)}/нед, '
            'свободно ${formatEuroShort(room)}/нед.',
      );
    }
    final sellerId = ps.clubId!;
    final sellerRoster = _rosterPlayers(data, state, sellerId)..sort((a, b) => b.overall.compareTo(a.overall));
    final rank = sellerRoster.indexWhere((p) => p.id == playerId);
    final isKey = rank >= 0 && rank < 3 && player.overall >= 80;
    if (isKey) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${_clubName(data, sellerId)} не отдаст ключевого игрока в аренду.',
      );
    }
    final group = player.positionGroup;
    final groupCount = sellerRoster.where((p) => p.positionGroup == group).length;
    if (sellerRoster.length <= 20 || groupCount <= (groupMin[group] ?? 0)) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${_clubName(data, sellerId)} не может отпустить игрока в аренду: не хватает глубины состава.',
      );
    }
    final playerResult = _evaluatePlayerMove(
      data: data,
      state: state,
      playerId: playerId,
      buyingClubId: buyingClubId,
      offeredWageEur: ps.weeklyWageEur,
      years: 1,
      rolePromise: rolePromise,
      isLoan: true,
      loanWageSharePct: share,
    );
    if (!playerResult.accepted) {
      return TransferNegotiationResult(accepted: false, message: playerResult.message, askingPriceEur: 0);
    }
    final record = _executeTransfer(
      data: data,
      state: state,
      playerId: playerId,
      fromClubId: sellerId,
      toClubId: buyingClubId,
      feeEur: 0,
      wageEur: ps.weeklyWageEur,
      years: 0,
      isLoan: true,
      loanWageSharePct: share,
      rolePromise: rolePromise,
      dateIso: isoDate(state.date),
    );
    final endYear = state.date.month >= 7 ? state.date.year + 1 : state.date.year;
    state.addArticle(
      category: 'transfer',
      headline: 'Аренда: ${player.shortName} → ${_clubName(data, buyingClubId)}',
      body: 'Аренда до 30 июня $endYear года. Ваш клуб платит $share% зарплаты (${formatEuroShort(shareWage)}/нед).',
    );
    return TransferNegotiationResult(
      accepted: true,
      message: '${player.shortName} переходит в ваш клуб на правах аренды до конца сезона. '
          'Ваша доля зарплаты — $share% (${formatEuroShort(shareWage)}/нед).',
      askingPriceEur: 0,
      record: record,
    );
  }

  static TransferActionResult toggleTransferListed(CareerState state, String playerId) {
    final ps = state.playerState(playerId);
    if (ps == null || ps.clubId != state.clubId) {
      return const TransferActionResult(success: false, message: 'Игрок не принадлежит вашему клубу.');
    }
    if (ps.loanParentClubId != null) {
      return const TransferActionResult(success: false, message: 'Игрок находится в аренде — его нельзя выставить на трансфер.');
    }
    if (state.transferListed.contains(playerId)) {
      state.transferListed.remove(playerId);
      return const TransferActionResult(success: true, message: 'Игрок снят с трансфера.');
    }
    state.transferListed.add(playerId);
    state.loanListed.remove(playerId);
    return const TransferActionResult(
      success: true,
      message: 'Игрок выставлен на трансфер. Предложения клубов появятся в трансферном окне.',
    );
  }

  static TransferActionResult toggleLoanListed(CareerState state, String playerId) {
    final ps = state.playerState(playerId);
    if (ps == null || ps.clubId != state.clubId) {
      return const TransferActionResult(success: false, message: 'Игрок не принадлежит вашему клубу.');
    }
    if (ps.loanParentClubId != null) {
      return const TransferActionResult(success: false, message: 'Игрок уже находится в аренде.');
    }
    if (state.loanListed.contains(playerId)) {
      state.loanListed.remove(playerId);
      return const TransferActionResult(success: true, message: 'Игрок снят с аренды.');
    }
    state.loanListed.add(playerId);
    state.transferListed.remove(playerId);
    return const TransferActionResult(
      success: true,
      message: 'Игрок выставлен в аренду. Предложения клубов появятся в трансферном окне.',
    );
  }

  static TransferActionResult respondToOffer(
    GameData data,
    CareerState state,
    String offerId, {
    required bool accept,
  }) {
    final index = state.incomingOffers.indexWhere((offer) => offer.id == offerId);
    if (index < 0) {
      return const TransferActionResult(success: false, message: 'Предложение не найдено.');
    }
    final offer = state.incomingOffers[index];
    final today = isoDate(state.date);
    if (offer.expiresDate.compareTo(today) < 0) {
      state.incomingOffers.removeAt(index);
      return const TransferActionResult(success: false, message: 'Предложение уже истекло.');
    }
    if (!accept) {
      state.incomingOffers.removeAt(index);
      return const TransferActionResult(success: true, message: 'Предложение отклонено.');
    }
    if (TransferCalendar.windowFor(state.date) == TransferWindow.closed) {
      return const TransferActionResult(success: false, message: 'Трансферное окно закрыто — сделка невозможна.');
    }
    final player = data.playerById(offer.playerId);
    final ps = state.playerState(offer.playerId);
    if (player == null || ps == null || ps.clubId != state.clubId) {
      state.incomingOffers.removeAt(index);
      return const TransferActionResult(success: false, message: 'Игрок уже не в вашем клубе.');
    }
    if (ps.loanParentClubId != null) {
      state.incomingOffers.removeAt(index);
      return const TransferActionResult(success: false, message: 'Игрок находится в аренде.');
    }
    final sellerRoster = _rosterPlayers(data, state, state.clubId);
    final group = player.positionGroup;
    if (sellerRoster.length <= minSquadSize ||
        sellerRoster.where((p) => p.positionGroup == group).length <= (groupMin[group] ?? 0)) {
      return const TransferActionResult(
        success: false,
        message: 'Нельзя отпустить игрока: в составе останется слишком мало игроков на позиции.',
      );
    }
    final buyerState = state.clubState(offer.fromClubId);
    if (buyerState == null || squadSize(state, offer.fromClubId) >= maxSquadSize) {
      state.incomingOffers.removeAt(index);
      return const TransferActionResult(success: false, message: 'Покупатель больше не может оформить сделку.');
    }
    if (!offer.isLoan) {
      if (buyerState.transferBudgetEur < offer.feeEur) {
        state.incomingOffers.removeAt(index);
        return const TransferActionResult(success: false, message: 'У покупателя недостаточно трансферного бюджета.');
      }
      if (wageBill(state, offer.fromClubId) + offer.wageEur > buyerState.wageBudgetEurPerWeek) {
        state.incomingOffers.removeAt(index);
        return const TransferActionResult(success: false, message: 'Покупатель не укладывается в зарплатный бюджет.');
      }
    } else {
      final shareWage = (ps.weeklyWageEur * offer.loanWageSharePct / 100).round();
      if (wageBill(state, offer.fromClubId) + shareWage > buyerState.wageBudgetEurPerWeek) {
        state.incomingOffers.removeAt(index);
        return const TransferActionResult(success: false, message: 'Покупатель не укладывается в зарплатный бюджет по аренде.');
      }
    }
    final record = _executeTransfer(
      data: data,
      state: state,
      playerId: offer.playerId,
      fromClubId: state.clubId,
      toClubId: offer.fromClubId,
      feeEur: offer.feeEur,
      wageEur: offer.wageEur,
      years: offer.years,
      isLoan: offer.isLoan,
      loanWageSharePct: offer.loanWageSharePct,
      rolePromise: offer.rolePromise,
      dateIso: today,
    );
    final buyerName = _clubName(data, offer.fromClubId);
    if (offer.isLoan) {
      state.addArticle(
        category: 'transfer',
        headline: 'Игрок отдан в аренду: ${player.shortName} → $buyerName',
        body: 'Аренда до конца сезона. Доля зарплаты покупателя: ${offer.loanWageSharePct}%.',
      );
    } else {
      state.addArticle(
        category: 'transfer',
        headline: 'Игрок продан: ${player.shortName} → $buyerName',
        body: 'Сумма сделки — ${formatEuroShort(offer.feeEur)}. Средства зачислены в трансферный бюджет.',
      );
    }
    return TransferActionResult(
      success: true,
      message: offer.isLoan
          ? '${player.shortName} отправлен в аренду в $buyerName.'
          : '${player.shortName} продан в $buyerName за ${formatEuroShort(offer.feeEur)}.',
      record: record,
    );
  }

  /// Ежедневная активность ИИ: предложения по игрокам пользователя и трансферы клубов.
  static void processDailyAI(GameData data, CareerState state) {
    final todayIso = isoDate(state.date);
    final window = TransferCalendar.windowFor(state.date);
    if (window == TransferWindow.closed) {
      state.incomingOffers.clear();
      return;
    }
    state.incomingOffers.removeWhere((offer) => offer.expiresDate.compareTo(todayIso) < 0);
    final rng = Random(stableHash('transfers|${state.season}|$todayIso|${state.careerSeed}'));
    final windowStart = TransferCalendar.windowStart(state.date)!;
    final dayIndex = DateTime(state.date.year, state.date.month, state.date.day)
        .difference(DateTime(windowStart.year, windowStart.month, windowStart.day))
        .inDays;
    final activeMod = dayIndex % 15;

    final ctx = _MarketContext.build(data, state);
    final movedToday = <String>{};
    _generateIncomingOffers(data, state, rng, todayIso, ctx);

    var aiTransfersToday = 0;
    final clubs = data.clubs;
    for (var i = 0; i < clubs.length; i++) {
      if (i % 15 != activeMod) continue;
      if (aiTransfersToday >= 3) break;
      final club = clubs[i];
      if (club.id == state.clubId) continue; // клубом пользователя управляет только игрок
      final signings = signingsThisWindow(data, state, club.id);
      var totalSignings = signings.values.fold<int>(0, (sum, value) => sum + value);
      if (totalSignings >= maxSigningsPerWindowAI) continue;
      final clubState = state.clubState(club.id);
      if (clubState == null) continue;

      _maybeReleaseSurplus(data, state, club.id, rng, ctx);

      final needs = ctx.needs(club.id);
      if (needs.isEmpty) continue;
      for (final need in needs.take(1)) {
        if (aiTransfersToday >= 3) break;
        if (totalSignings >= maxSigningsPerWindowAI) break;
        if (ctx.squadSize(club.id) >= maxSquadSize) break;
        if ((signings[need.slot] ?? 0) >= maxPerSlotPerWindow) continue;
        final candidate = _findAICandidate(data, state, club, need, rng, ctx, movedToday);
        if (candidate == null) continue;
        // Живая проверка продавца: снимок рынка мог устареть после более ранних сделок дня.
        if (candidate.fromClubId != null && !_canSellFromClub(data, state, candidate.fromClubId!, candidate.playerId)) {
          continue;
        }
        final player = data.playerById(candidate.playerId);
        // Молодых игроков ИИ иногда берёт в аренду, а не покупает.
        final loanCandidate = candidate.fromClubId != null &&
            player != null &&
            player.age <= 23 &&
            rng.nextDouble() < 0.3;
        final loanShareWage = (candidate.wageEur * 50 / 100).round();
        final loanWageFits =
            clubState.wageBudgetEurPerWeek > 0 && ctx.wageBill(club.id) + loanShareWage <= clubState.wageBudgetEurPerWeek;
        final useLoan = loanCandidate && loanWageFits;
        _executeTransfer(
          data: data,
          state: state,
          playerId: candidate.playerId,
          fromClubId: candidate.fromClubId,
          toClubId: club.id,
          feeEur: useLoan ? 0 : candidate.feeEur,
          wageEur: candidate.wageEur,
          years: useLoan ? 0 : candidate.years,
          isLoan: useLoan,
          loanWageSharePct: 50,
          rolePromise: candidate.rolePromise,
          dateIso: todayIso,
        );
        signings[need.slot] = (signings[need.slot] ?? 0) + 1;
        totalSignings++;
        aiTransfersToday++;
        movedToday.add(candidate.playerId);
      }
    }
  }

  static void _generateIncomingOffers(
    GameData data,
    CareerState state,
    Random rng,
    String todayIso,
    _MarketContext ctx,
  ) {
    final targets = <String, bool>{};
    for (final id in state.transferListed) {
      targets[id] = false;
    }
    for (final id in state.loanListed) {
      if (!targets.containsKey(id)) targets[id] = true;
    }
    if (targets.isEmpty) return;

    var offersToday = 0;
    for (final entry in targets.entries) {
      if (offersToday >= 2) break;
      final playerId = entry.key;
      final isLoan = entry.value;
      final player = data.playerById(playerId);
      final ps = state.playerState(playerId);
      if (player == null || ps == null || ps.clubId != state.clubId || ps.loanParentClubId != null) continue;
      if (state.incomingOffers.any((offer) => offer.playerId == playerId && offer.expiresDate.compareTo(todayIso) >= 0)) {
        continue;
      }
      if (rng.nextInt(100) >= 60) continue;

      final slot = _slotOf(player);
      final fee = isLoan ? 0 : ctx.askingPrice(playerId);
      _AICandidate? best;
      var bestScore = -1e9;
      for (final club in data.clubs) {
        if (club.id == state.clubId) continue;
        if (ctx.squadSize(club.id) >= maxSquadSize) continue;
        final clubState = state.clubState(club.id);
        if (clubState == null) continue;
        var needScore = 0.0;
        for (final need in ctx.needs(club.id)) {
          if (need.slot == slot) {
            needScore = need.score;
            break;
          }
        }
        if (needScore < 2.0) continue;
        final shareWage = (ps.weeklyWageEur * 50 / 100).round();
        final demandWage = isLoan ? ps.weeklyWageEur : wageDemand(data, state, playerId, club.id);
        if (isLoan) {
          if (ctx.wageBill(club.id) + shareWage > clubState.wageBudgetEurPerWeek) continue;
        } else {
          if (fee > clubState.transferBudgetEur) continue;
          if (ctx.wageBill(club.id) + demandWage > clubState.wageBudgetEurPerWeek) continue;
        }
        final teamLevel = ctx.teamLevel(club.id);
        final role = isLoan ? 'first_team' : (player.overall >= teamLevel - 1 ? 'key_player' : 'first_team');
        final years = PlayerTalks.preferredContractYears(data, playerId);
        final rivalsCount = ctx
            .roster(club.id)
            .where((p) => p.positionGroup == player.positionGroup && p.overall >= player.overall - 1)
            .length;
        final evaluation = _evaluatePlayerMove(
          data: data,
          state: state,
          playerId: playerId,
          buyingClubId: club.id,
          offeredWageEur: demandWage,
          years: years,
          rolePromise: role,
          isLoan: isLoan,
          loanWageSharePct: 50,
          rivalsCount: rivalsCount,
        );
        if (!evaluation.accepted) continue;
        final score = needScore + club.reputation * 0.05 + (clubState.transferBudgetEur - fee) / 50000000.0;
        if (score > bestScore) {
          bestScore = score;
          best = _AICandidate(
            playerId: playerId,
            fromClubId: state.clubId,
            toClubId: club.id,
            feeEur: fee,
            wageEur: demandWage,
            years: years,
            rolePromise: role,
            needScore: needScore,
          );
        }
      }
      if (best == null) continue;
      final offer = TransferOffer(
        id: 'offer:${state.nextTransferId++}',
        playerId: playerId,
        fromClubId: best.toClubId,
        toClubId: state.clubId,
        feeEur: best.feeEur,
        wageEur: best.wageEur,
        years: best.years,
        rolePromise: best.rolePromise,
        isLoan: isLoan,
        loanWageSharePct: 50,
        createdDate: todayIso,
        expiresDate: isoDate(state.date.add(const Duration(days: 7))),
      );
      state.incomingOffers.add(offer);
      state.addArticle(
        category: 'transfer',
        headline: 'Предложение по игроку: ${player.shortName}',
        body: '${_clubName(data, best.toClubId)} ${isLoan ? 'хочет взять игрока в аренду' : 'предлагает ${formatEuroShort(best.feeEur)}'}. '
            'Предложение действует 7 дней. Ответить можно на экране «Трансферы».',
      );
      offersToday++;
    }
  }

  static List<_Need> _computeNeeds(
    GameData data,
    CareerState state,
    String clubId,
    List<Player> sortedRoster,
    double teamLevel,
  ) {
    if (sortedRoster.isEmpty) return const [];
    final needs = <_Need>[];
    for (final entry in slotTargets.entries) {
      final slot = entry.key;
      final targetCount = entry.value;
      final inSlot = sortedRoster.where((p) => _slotOf(p) == slot).toList();
      final count = inSlot.length;
      if (count > targetCount + 1) continue;
      final topCount = min(2, count);
      final topQuality = topCount == 0
          ? 40.0
          : inSlot.take(topCount).fold<double>(0, (sum, p) => sum + p.overall) / topCount;
      final desired = teamLevel + 1.0;
      final depthNeed = max(0, targetCount - count) * 2.2;
      final qualityNeed = max(0.0, desired - topQuality) * 1.1;
      var ageNeed = 0.0;
      if (count > 0 && inSlot.first.age >= 33) {
        ageNeed = 2.0;
      } else if (count > 0 && inSlot.first.age >= 31) {
        ageNeed = 1.0;
      }
      final score = depthNeed + qualityNeed + ageNeed;
      if (score >= 2.5) needs.add(_Need(slot, score));
    }
    needs.sort((a, b) => b.score.compareTo(a.score));
    return needs;
  }

  static _AICandidate? _findAICandidate(
    GameData data,
    CareerState state,
    Club club,
    _Need need,
    Random rng,
    _MarketContext ctx,
    Set<String> movedToday,
  ) {
    final clubState = state.clubState(club.id);
    if (clubState == null) return null;
    final teamLevel = ctx.teamLevel(club.id);
    final currentWageBill = ctx.wageBill(club.id);
    final candidates = <_AICandidate>[];
    final pool = ctx.slotCandidates[need.slot] ?? const <Player>[];
    final minOverall = max(50.0, teamLevel - 8);
    final maxOverall = teamLevel + 6;

    for (final player in pool) {
      // Пул отсортирован по overall по убыванию.
      if (player.overall > maxOverall) continue;
      if (player.overall < minOverall) break;
      final playerId = player.id;
      if (movedToday.contains(playerId)) continue;
      final ps = state.players[playerId];
      if (ps == null) continue;
      if (ps.clubId == club.id) continue;
      if (ps.clubId == state.clubId) continue; // игроков пользователя покупаем только через предложения
      if (ps.loanParentClubId != null) continue;
      if (player.age > 32) continue;

      final isFreeAgent = ps.clubId == null;
      final fee = isFreeAgent ? 0 : ctx.askingPrice(playerId);
      if (fee > clubState.transferBudgetEur) continue;
      if (!isFreeAgent && fee > (clubState.transferBudgetEur * 0.75).round() && fee > 2000000) continue;
      if (!isFreeAgent && !ctx.canSell(ps.clubId!, playerId)) continue;

      final demand = wageDemand(data, state, playerId, club.id);
      if (currentWageBill + demand > clubState.wageBudgetEurPerWeek) continue;
      final role = player.overall >= teamLevel - 1
          ? 'key_player'
          : (player.overall >= teamLevel - 5 ? 'first_team' : 'rotation');
      final years = PlayerTalks.preferredContractYears(data, playerId);
      final rivalsCount = ctx
          .roster(club.id)
          .where((p) => p.positionGroup == player.positionGroup && p.overall >= player.overall - 1)
          .length;
      final evaluation = _evaluatePlayerMove(
        data: data,
        state: state,
        playerId: playerId,
        buyingClubId: club.id,
        offeredWageEur: demand,
        years: years,
        rolePromise: role,
        isLoan: false,
        loanWageSharePct: 50,
        rivalsCount: rivalsCount,
      );
      if (!evaluation.accepted) continue;

      final value = max(ps.marketValueEur, 1);
      var score = (player.overall - (teamLevel - 4)) * 1.5;
      score -= (fee / value - 1.0) * 4.0;
      score -= max(0, player.age - 27) * 0.3;
      score += (player.potential - player.overall) * 0.15;
      score += rng.nextDouble() * 1.5;
      candidates.add(_AICandidate(
        playerId: playerId,
        fromClubId: ps.clubId,
        toClubId: club.id,
        feeEur: fee,
        wageEur: demand,
        years: years,
        rolePromise: role,
        needScore: need.score,
        score: score,
      ));
    }

    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => b.score.compareTo(a.score));
    final top = candidates.take(3).toList(growable: false);
    return top[rng.nextInt(top.length)];
  }

  static bool _maybeReleaseSurplus(
    GameData data,
    CareerState state,
    String clubId,
    Random rng,
    _MarketContext ctx,
  ) {
    final roster = ctx.roster(clubId);
    if (roster.length <= 27) return false;
    if (rng.nextDouble() > 0.25) return false;
    final sorted = [...roster]..sort((a, b) => a.overall.compareTo(b.overall));
    for (final player in sorted) {
      final ps = state.players[player.id];
      if (ps == null) continue;
      if (ps.loanParentClubId != null) continue;
      final group = player.positionGroup;
      final groupCount = roster.where((p) => p.positionGroup == group).length;
      if (groupCount <= (groupMin[group] ?? 0)) continue;
      if (roster.length <= minSquadSize + 2) continue;
      ps.clubId = null;
      ps.squadNumber = null;
      ps.contractUntil = isoDate(state.date);
      ps.loanParentClubId = null;
      ps.loanWageSharePct = 50;
      ps.loanEndDate = null;
      ps.morale = 60;
      ps.promisedRole = null;
      ps.unfulfilledPromiseMatches = 0;
      ps.lastTalkDate = null;
      return true;
    }
    return false;
  }
}
