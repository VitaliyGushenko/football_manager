import 'dart:math';

import '../contract/player_talks.dart' show PlayerTalks, formatEuroShort;
import '../engine/cohesion_engine.dart';
import '../models/career_state.dart';
import '../models/club.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/news_models.dart';
import '../models/player.dart';
import '../engine/pyramid_engine.dart';
import '../engine/wage_model.dart';
import '../models/player_traits.dart';
import 'transfer_calendar.dart';
import 'transfer_models.dart';

class _Need {
  const _Need(this.slot, this.score);

  final String slot;
  final double score;
}

class _MoveAssessment {
  const _MoveAssessment({
    required this.score,
    required this.demand,
    required this.reasons,
  });

  final int score;
  final int demand;
  final List<String> reasons;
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

class _IncomingTarget {
  const _IncomingTarget({
    required this.playerId,
    required this.isLoan,
    required this.priority,
    required this.chance,
  });

  final String playerId;
  final bool isLoan;
  final int priority;
  final double chance;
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
    for (final roster in ctx.rosters.values) {
      for (var i = 0; i < roster.length; i++) {
        ctx._rosterRank[roster[i].id] = i;
      }
    }
    for (final pool in ctx.slotCandidates.values) {
      pool.sort((a, b) => b.overall.compareTo(a.overall));
    }
    final clubIds = <String>{...ctx.rosters.keys, ...data.clubs.map((c) => c.id)};
    for (final record in state.transferHistory) {
      if (record.isLoan) continue;
      final arrival = parseIsoDate(record.date);
      final key = '${record.playerId}|${record.toClubId}';
      final existing = ctx._permanentArrivals[key];
      if (existing == null || arrival.isAfter(existing)) {
        ctx._permanentArrivals[key] = arrival;
      }
    }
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
  final Map<String, int> _rosterRank = {};
  final Map<String, double> _leagueStrengthCache = {};
  final Map<String, DateTime> _permanentArrivals = {};

  double leagueStrengthOf(String leagueId) => _leagueStrengthCache.putIfAbsent(
        leagueId,
        () => TransferEngine.leagueStrength(data, leagueId),
      );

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

  /// Игрок провёл в текущем клубе не меньше двух лет (или истории перехода нет).
  bool completedMinimumStay(String playerId) {
    final clubId = state.playerState(playerId)?.clubId;
    if (clubId == null) return true;
    final arrival = _permanentArrivals['$playerId|$clubId'];
    return TransferEngine.minimumStayCompleted(arrival: arrival, now: state.date);
  }

  int askingPrice(String playerId) {
    final cached = _askingCache[playerId];
    if (cached != null) return cached;
    final ps = state.playerState(playerId);
    final sellerId = ps?.clubId;
    final player = playerId.isEmpty ? null : data.playerById(playerId);
    final value = sellerId == null
        ? 0
        : TransferEngine._askingPriceWithRoster(
            data,
            state,
            playerId,
            roster(sellerId),
            rank: _rosterRank[playerId],
            groupCount: player == null ? null : (groupCounts[sellerId]?[player.positionGroup] ?? 0),
          );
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
  static const int maxPerSlotPerWindow = 3;
  static const int maxSigningsPerWindowAI = 8;
  static const int maxAILoansPerClubPerWindow = 3;

  /// Обмены — редкое явление: не больше одного обмена ИИ за окно во всём мире.
  static const int maxAISwapsPerWindow = 1;

  /// Входящие предложения: не больше 2 новых в день и 5 активных сразу.
  static const int maxIncomingOffersPerDay = 2;
  static const int maxActiveIncomingOffers = 5;

  /// Один клуб может пытаться купить игрока не больше 3 раз за окно,
  /// делая паузу минимум 14 дней между попытками и повышая условия.
  static const int maxOfferAttemptsPerClubPlayer = 3;
  static const int offerRetryCooldownDays = 14;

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

  /// Целевая глубина состава под конкретную схему клуба: два запасных на
  /// каждый используемый слот. Позиции LW/RW/LM/RM считаются вингерами (W).
  static Map<String, int> targetsForFormation(String formation) {
    final slots = formationSlots[formation] ?? formationSlots['4-3-3']!;
    final counts = <String, int>{};
    for (final slot in slots) {
      final key = switch (slot) {
        'LW' || 'RW' || 'LM' || 'RM' => 'W',
        _ => slot,
      };
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return {
      for (final entry in counts.entries) entry.key: entry.value + 2,
    };
  }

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

  static String _formatOfferDate(String iso) {
    final date = DateTime.tryParse(iso);
    if (date == null) return iso;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}.${two(date.month)}.${date.year}';
  }

  static ({String title, String body}) _incomingOfferMessageContent(
    GameData data,
    CareerState state,
    TransferOffer offer,
  ) {
    final player = data.playerById(offer.playerId);
    final playerName = player?.shortName ?? 'Игрок';
    final buyerName = _clubName(data, offer.fromClubId);
    final expires = _formatOfferDate(offer.expiresDate);
    if (offer.isSwap) {
      final incoming = offer.incomingPlayerId == null ? null : data.playerById(offer.incomingPlayerId!);
      final cashNote = offer.cashAdjustmentEur > 0
          ? ' и доплату ${formatEuroShort(offer.cashAdjustmentEur)}'
          : (offer.cashAdjustmentEur < 0
              ? ' (с вашей доплатой ${formatEuroShort(-offer.cashAdjustmentEur)})'
              : '');
      return (
        title: 'Предложение обмена: $playerName',
        body: '$buyerName предлагает ${incoming?.shortName ?? 'игрока'} в обмен на $playerName$cashNote. '
            'Предложение действует до $expires. Откройте раздел «Трансферы» → «Предложения», '
            'чтобы принять, отклонить или обсудить условия.',
      );
    }
    if (offer.isLoan) {
      return (
        title: 'Предложение аренды: $playerName',
        body: '$buyerName хочет взять $playerName в аренду и платить ${offer.loanWageSharePct}% зарплаты. '
            'Предложение действует до $expires. Откройте раздел «Трансферы» → «Предложения», '
            'чтобы принять, отклонить или обсудить условия.',
      );
    }
    return (
      title: 'Предложение по игроку: $playerName',
      body: '$buyerName предлагает ${formatEuroShort(offer.feeEur)} за $playerName '
          '(зарплата ${formatEuroShort(offer.wageEur)}/нед, контракт на ${offer.years} сез.). '
          'Предложение действует до $expires. Откройте раздел «Трансферы» → «Предложения», '
          'чтобы принять, отклонить или обсудить условия.',
    );
  }

  static void _addIncomingOfferInbox(
    GameData data,
    CareerState state,
    TransferOffer offer,
  ) {
    final content = _incomingOfferMessageContent(data, state, offer);
    state.addInboxMessage(
      category: 'transfer',
      title: content.title,
      body: content.body,
      requiresAction: true,
      actionType: transferOfferInboxAction,
      targetId: offer.id,
      relatedIds: [offer.playerId, offer.fromClubId],
    );
  }

  static void _updateIncomingOfferInbox(
    GameData data,
    CareerState state,
    TransferOffer offer,
  ) {
    final content = _incomingOfferMessageContent(data, state, offer);
    final index = state.inbox.indexWhere(
      (message) => message.actionType == transferOfferInboxAction && message.targetId == offer.id,
    );
    if (index < 0) {
      _addIncomingOfferInbox(data, state, offer);
      return;
    }
    final current = state.inbox[index];
    state.inbox[index] = InboxMessage(
      id: current.id,
      date: current.date,
      category: current.category,
      title: content.title,
      body: content.body,
      isRead: false,
      requiresAction: true,
      actionType: transferOfferInboxAction,
      targetId: offer.id,
      relatedIds: List<String>.of(current.relatedIds),
    );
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

  /// Минимальный срок пребывания игрока в клубе ИИ перед новым переходом.
  static const int minStayYearsAtClub = 2;

  /// Проверяет, прошло ли [now] не меньше двух лет с момента [arrival].
  static bool minimumStayCompleted({required DateTime? arrival, required DateTime now}) {
    if (arrival == null) return true;
    final threshold = DateTime(
      arrival.year + minStayYearsAtClub,
      arrival.month,
      arrival.day,
    );
    return !now.isBefore(threshold);
  }

  /// Последняя дата постоянного перехода игрока в клуб [clubId].
  static DateTime? permanentArrivalDate(CareerState state, String playerId, String clubId) {
    DateTime? latest;
    for (final record in state.transferHistory) {
      if (record.isLoan || record.playerId != playerId || record.toClubId != clubId) continue;
      final date = parseIsoDate(record.date);
      if (latest == null || date.isAfter(latest)) latest = date;
    }
    return latest;
  }

  /// Индекс последних постоянных переходов: ключ `playerId|clubId` -> дата.
  static Map<String, DateTime> permanentArrivalIndex(CareerState state) {
    final result = <String, DateTime>{};
    for (final record in state.transferHistory) {
      if (record.isLoan) continue;
      final date = parseIsoDate(record.date);
      final key = '${record.playerId}|${record.toClubId}';
      final existing = result[key];
      if (existing == null || date.isAfter(existing)) result[key] = date;
    }
    return result;
  }

  /// Игрок уже провёл в текущем клубе минимум два года.
  static bool hasCompletedMinimumStay(
    CareerState state,
    String playerId, {
    DateTime? date,
  }) {
    final clubId = state.playerState(playerId)?.clubId;
    if (clubId == null) return true;
    final arrival = permanentArrivalDate(state, playerId, clubId);
    return minimumStayCompleted(arrival: arrival, now: date ?? state.date);
  }

  /// Игрок уже менял клуб (полный переход, аренда или обмен) в текущем
  /// трансферном окне. Повторный переход в то же окно запрещён, чтобы игрок
  /// не переходил «туда-обратно» за несколько дней.
  static bool hasMovedThisWindow(CareerState state, String playerId) {
    final window = TransferCalendar.windowFor(state.date);
    if (window == TransferWindow.closed) return false;
    for (final record in state.transferHistory) {
      if (record.playerId != playerId && record.swapPlayerId != playerId) continue;
      final recordDate = parseIsoDate(record.date);
      if (recordDate.year != state.date.year) continue;
      if (TransferCalendar.windowFor(recordDate) != window) continue;
      return true;
    }
    return false;
  }

  static Set<String> _playersMovedThisWindow(CareerState state) {
    final moved = <String>{};
    final window = TransferCalendar.windowFor(state.date);
    if (window == TransferWindow.closed) return moved;
    for (final record in state.transferHistory) {
      final recordDate = parseIsoDate(record.date);
      if (recordDate.year != state.date.year) continue;
      if (TransferCalendar.windowFor(recordDate) != window) continue;
      moved.add(record.playerId);
      final swapId = record.swapPlayerId;
      if (swapId != null) moved.add(swapId);
    }
    return moved;
  }

  static Map<String, int> signingsThisWindow(GameData data, CareerState state, String clubId) {
    final window = TransferCalendar.windowFor(state.date);
    final result = <String, int>{};
    if (window == TransferWindow.closed) return result;
    for (final record in state.transferHistory) {
      if (record.toClubId != clubId) continue;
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

  /// Ключевой игрок основы клуба: не в списке на трансфер/аренду, входит в
  /// топ-3 состава по рейтингу, в расцвете сил (до 30 лет) и не ниже 80.
  /// Такой игрок не продаётся по рыночной цене: клуб просит премию, а торг
  /// почти не сбивает цену.
  static bool isKeyPlayer(GameData data, CareerState state, String playerId) {
    if (state.transferListed.contains(playerId) || state.loanListed.contains(playerId)) return false;
    final ps = state.playerState(playerId);
    final player = data.playerById(playerId);
    if (ps == null || player == null || ps.clubId == null) return false;
    // Правило действует для клубов ИИ: своими ключевыми игроками управляет
    // пользователь, а входящие предложения по его звёздам оцениваются как раньше.
    if (ps.clubId == state.clubId) return false;
    if (player.age > 29 || player.overall < 80) return false;
    final roster = _rosterPlayers(data, state, ps.clubId!)
      ..sort((a, b) => b.overall.compareTo(a.overall));
    final rank = roster.indexWhere((p) => p.id == playerId);
    return rank >= 0 && rank < 3;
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
    List<Player> rosterSorted, {
    int? rank,
    int? groupCount,
  }) {
    final player = data.playerById(playerId);
    final ps = state.playerState(playerId);
    if (player == null || ps == null || ps.clubId == null || ps.loanParentClubId != null) return 0;
    final market = max(ps.marketValueEur, 100000).toDouble();
    var multiplier = 1.0;

    final rosterRank = rank ?? rosterSorted.indexWhere((p) => p.id == playerId);
    final listed = state.transferListed.contains(playerId) || state.loanListed.contains(playerId);
    final keyPlayer = !listed &&
        ps.clubId != state.clubId &&
        rosterRank >= 0 &&
        rosterRank < 3 &&
        player.age <= 29 &&
        player.overall >= 80;
    if (state.transferListed.contains(playerId)) {
      multiplier *= 0.82;
    } else if (keyPlayer) {
      // Клуб не продаёт ключевого игрока по рыночной цене.
      multiplier *= 2.4;
    } else if (rosterRank >= 0 && rosterRank < 3) {
      multiplier *= 1.35;
    } else if (rosterRank >= 0 && rosterRank < 8) {
      multiplier *= 1.10;
    }

    // Контрактные пороги сравниваем как ISO-строки: это заметно дешевле,
    // чем разбирать дату для каждого из сотен кандидатов за день.
    final current = DateTime(state.date.year, state.date.month, state.date.day);
    final oneYearIso = isoDate(current.add(const Duration(days: 365)));
    final fourYearsIso = isoDate(current.add(const Duration(days: 365 * 4)));
    if (ps.contractUntil.compareTo(oneYearIso) <= 0) {
      multiplier *= 0.80;
    } else if (ps.contractUntil.compareTo(fourYearsIso) >= 0) {
      multiplier *= 1.10;
    }

    if (player.age <= 23 && (player.potential - player.overall) >= 5) {
      multiplier *= 1.15;
    } else if (player.age >= 32) {
      multiplier *= 0.80;
    }

    final group = player.positionGroup;
    final groupCountForRoster =
        groupCount ?? rosterSorted.where((p) => p.positionGroup == group).length;
    if (groupCountForRoster <= (groupMin[group] ?? 0)) {
      multiplier *= 1.6;
    } else if (group == 'GK' && groupCountForRoster == 3) {
      // Первый/второй вратарь из тройки — дорогой актив: клуб расстанется
      // с ним только за существенную компенсацию.
      multiplier *= 1.25;
    }

    final raw = market * multiplier;
    final step = raw >= 20000000 ? 1000000 : (raw >= 2000000 ? 100000 : 10000);
    final rounded = (raw / step).round() * step;
    return max(step, rounded);
  }

  /// Зарплата, которую запросит игрок при переходе в [buyingClubId].
  /// Единая рыночная модель: уровень игрока, возраст и репутация клуба-
  /// покупателя, а текущая зарплата — только нижняя граница.
  static int wageDemand(GameData data, CareerState state, String playerId, String buyingClubId) {
    final player = data.playerById(playerId);
    final ps = state.playerState(playerId);
    if (player == null || ps == null) return 0;
    final toClub = data.clubById(buyingClubId);
    return WageModel.transferDemand(
      currentWage: ps.weeklyWageEur,
      overall: player.overall,
      age: player.age,
      buyerReputation: toClub?.reputation ?? 60,
      form: ps.form,
      unhappy: ps.morale < 45 || state.transferListed.contains(playerId),
    );
  }

  /// Средняя репутация клубов лиги — грубый показатель силы чемпионата.
  static double leagueStrength(GameData data, String leagueId) {
    final clubs = data.clubsOfLeague(leagueId);
    if (clubs.isEmpty) return 50;
    var sum = 0.0;
    for (final club in clubs) {
      sum += club.reputation;
    }
    return sum / clubs.length;
  }

  static _MoveAssessment _assessMove({
    required GameData data,
    required CareerState state,
    required String playerId,
    required String buyingClubId,
    int? offeredWageEur,
    String rolePromise = 'rotation',
    int? rivalsCount,
    int? demandWageEur,
    double Function(String leagueId)? leagueStrengthOf,
  }) {
    final player = data.playerById(playerId);
    final ps = state.playerState(playerId);
    final toClub = data.clubById(buyingClubId);
    if (player == null || ps == null || toClub == null) {
      return const _MoveAssessment(
        score: 0,
        demand: 0,
        reasons: ['Игрок или клуб не найдены'],
      );
    }
    final fromClub = ps.clubId == null ? null : data.clubById(ps.clubId!);
    final demand = demandWageEur ?? wageDemand(data, state, playerId, buyingClubId);
    final offered = offeredWageEur ?? demand;
    final reasons = <String>[];
    void addReason(String reason) {
      if (!reasons.contains(reason)) reasons.add(reason);
    }

    double leaguePower(String id) => leagueStrengthOf?.call(id) ?? leagueStrength(data, id);
    var score = 65;
    if (fromClub != null) {
      final repGap = fromClub.reputation - toClub.reputation;
      if (repGap > 0) {
        score -= min(35, (repGap * 1.4).round());
        if (repGap >= 8) addReason('клуб с меньшей репутацией');
      } else if (repGap < -4) {
        score += min(12, (-repGap * 0.6).round());
        addReason('более сильный спортивный проект');
      }
      final fromLeague = data.leagueById(fromClub.leagueId);
      final toLeague = data.leagueById(toClub.leagueId);
      if (fromLeague != null && toLeague != null && fromLeague.id != toLeague.id) {
        final diff = leaguePower(fromLeague.id) - leaguePower(toLeague.id);
        if (diff >= 6) {
          score -= min(28, (diff * 1.1).round());
          addReason('не хочет менять свою лигу на более слабый чемпионат');
        } else if (diff <= -6) {
          score += 8;
          addReason('хочет попробовать силы в более сильной лиге');
        } else {
          score -= 3;
          addReason('смена лиги — дополнительный риск');
        }
        if (diff >= 8 && player.age >= 24 && player.age <= 31 && player.overall >= 76) {
          final needed = (demand * 1.25).round();
          if (!(offered >= needed && rolePromise == 'key_player')) {
            score = min(score, 35);
          }
        }
      }
      if (toClub.rivalClubIds.contains(fromClub.id)) {
        score -= 45;
        addReason('принципиальный соперник');
      }
    } else if (toClub.reputation >= 75) {
      score += 8;
      addReason('сильный клуб для продолжения карьеры');
    }

    switch (rolePromise) {
      case 'key_player':
        score += 8;
        addReason('клуб предлагает роль ключевого игрока');
        break;
      case 'first_team':
        score += 4;
        addReason('клуб предлагает место в основе');
        break;
      case 'rotation':
        addReason('роль в ротации');
        break;
      default:
        score -= 3;
        addReason('пока только роль в перспективе');
        break;
    }

    final rivals = rivalsCount ??
        _rosterPlayers(data, state, buyingClubId)
            .where((p) => p.positionGroup == player.positionGroup && p.overall >= player.overall - 1)
            .length;
    if (rivals >= 3 && rolePromise != 'key_player') {
      score -= 8;
      addReason('высокая конкуренция за место в основе');
      final needed = (demand * 1.15).round();
      if (offered < needed) {
        score = min(score, 40);
        addReason('хочет гарантий игрового времени');
      }
    }

    if (offered >= (demand * 1.05).round()) {
      score += 6;
      addReason('зарплата выше запросов');
    } else if (offered < (demand * 0.9).round()) {
      score = min(score, 30);
      score -= 25;
      addReason('предложенная зарплата ниже ожиданий');
    } else if (offered < (demand * 0.95).round()) {
      score -= 10;
      addReason('зарплата чуть ниже запросов');
    }

    if (player.age <= 22 && toClub.reputation >= 70) {
      score += 5;
      addReason('шаг вперёд для молодого игрока');
    }
    if (player.age >= 31 && fromClub != null && fromClub.reputation - toClub.reputation > 8) {
      score -= 8;
      addReason('возраст и стабильность');
    }
    if (state.transferListed.contains(playerId)) {
      score += 8;
      addReason('клуб готов отпустить игрока');
    }
    if (ps.morale < 45) {
      score += 5;
      addReason('хочет сменить обстановку');
    }
    if (PlayerTraits.has(player, PlayerTrait.ambitious) &&
        fromClub != null &&
        toClub.reputation > fromClub.reputation) {
      score += 5;
      addReason('амбициозен и хочет расти');
    }
    if (PlayerTraits.has(player, PlayerTrait.loyal) &&
        fromClub != null &&
        fromClub.reputation >= toClub.reputation - 5) {
      score -= 8;
      addReason('лоялен своему клубу');
    }

    if (fromClub != null) {
      final gap = fromClub.reputation - toClub.reputation;
      if (player.age >= 23 && player.age <= 29 && player.overall >= 80 && gap > 12) {
        final needed = (demand * 1.4).round();
        if (!(offered >= needed && rolePromise == 'key_player')) {
          score = min(score, 20);
          addReason('не готов к переходу в клуб с меньшей репутацией');
        } else {
          // Игрок согласен сделать исключение ради роли ключевого игрока и
          // зарплаты существенно выше запросов.
          score = max(score, 46);
        }
      } else if (player.overall >= 75 && gap > 18) {
        final needed = (demand * 1.15).round();
        if (!(offered >= needed && rolePromise == 'key_player')) {
          score = min(score, 25);
          addReason('сомневается в спортивных перспективах клуба');
        }
      }
    }

    return _MoveAssessment(
      score: score.clamp(0, 100),
      demand: demand,
      reasons: reasons,
    );
  }

  /// Публичная оценка желания игрока перейти в клуб [buyingClubId].
  /// Используется в интерфейсе трансферов и в движке переговоров — единый
  /// источник правды, чтобы превью совпадало с решением движка.
  static TransferInterest playerInterest({
    required GameData data,
    required CareerState state,
    required String playerId,
    required String buyingClubId,
    int? offeredWageEur,
    int? years,
    String rolePromise = 'rotation',
  }) {
    final player = data.playerById(playerId);
    final ps = state.playerState(playerId);
    final toClub = data.clubById(buyingClubId);
    if (player == null || ps == null || toClub == null) {
      return const TransferInterest(
        score: 0,
        level: 'refuse',
        headline: 'Переход невозможен',
        reasons: ['Игрок или клуб не найдены'],
      );
    }
    final result = _assessMove(
      data: data,
      state: state,
      playerId: playerId,
      buyingClubId: buyingClubId,
      offeredWageEur: offeredWageEur,
      rolePromise: rolePromise,
    );
    final clamped = result.score;
    final level = clamped >= 65 ? 'want' : (clamped >= 45 ? 'doubt' : 'refuse');
    final headline = switch (level) {
      'want' => 'хочет перейти',
      'doubt' => 'сомневается',
      _ => 'не хочет переходить',
    };
    return TransferInterest(
      score: clamped,
      level: level,
      headline: headline,
      reasons: List<String>.unmodifiable(result.reasons.take(4)),
    );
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
    int? demandWageEur,
    double Function(String leagueId)? leagueStrengthOf,
  }) {
    final player = data.playerById(playerId);
    final ps = state.playerState(playerId);
    final toClub = data.clubById(buyingClubId);
    if (player == null || ps == null || toClub == null) {
      return const TransferNegotiationResult(accepted: false, message: 'Игрок или клуб не найдены.');
    }
    final fromClub = ps.clubId == null ? null : data.clubById(ps.clubId!);
    final demand = demandWageEur ?? wageDemand(data, state, playerId, buyingClubId);
    double leaguePower(String id) => leagueStrengthOf?.call(id) ?? leagueStrength(data, id);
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

    final assessment = _assessMove(
      data: data,
      state: state,
      playerId: playerId,
      buyingClubId: buyingClubId,
      offeredWageEur: offeredWageEur,
      rolePromise: rolePromise,
      rivalsCount: rivalsCount,
      demandWageEur: demand,
      leagueStrengthOf: leagueStrengthOf,
    );
    final accepted = assessment.score >= 45;
    if (accepted) {
      return TransferNegotiationResult(
        accepted: true,
        message: '${player.shortName} согласен на переход.',
        demandWageEur: demand,
      );
    }

    // Не принято: подбираем понятное контрпредложение, сохраняя единые
    // с превью условия отказа.
    final strongReputationBarrier =
        player.age >= 23 && player.age <= 29 && player.overall >= 80 && reputationGap > 12;
    final midReputationBarrier = player.overall >= 75 && reputationGap > 18;
    if (strongReputationBarrier) {
      final neededWage = (demand * 1.4).round();
      return TransferNegotiationResult(
        accepted: false,
        countered: true,
        message: '${player.shortName} не хочет переходить в клуб с меньшей репутацией. '
            'Он готов обсуждать переход только как ключевой игрок с зарплатой от ${formatEuroShort(neededWage)}/нед.',
        demandWageEur: neededWage,
        nextWageEur: neededWage,
      );
    }
    if (midReputationBarrier) {
      final neededWage = (demand * 1.15).round();
      return TransferNegotiationResult(
        accepted: false,
        countered: true,
        message: '${player.shortName} сомневается в спортивных перспективах клуба. '
            'Нужна роль ключевого игрока и зарплата от ${formatEuroShort(neededWage)}/нед.',
        demandWageEur: neededWage,
        nextWageEur: neededWage,
      );
    }
    if (fromClub != null && toClub.rivalClubIds.contains(fromClub.id)) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${player.shortName} не хочет переходить в принципиально вражеский клуб.',
        demandWageEur: demand,
      );
    }
    if (fromClub != null) {
      final fromLeague = data.leagueById(fromClub.leagueId);
      final toLeague = data.leagueById(toClub.leagueId);
      if (fromLeague != null &&
          toLeague != null &&
          fromLeague.id != toLeague.id &&
          leaguePower(fromLeague.id) - leaguePower(toLeague.id) >= 8 &&
          player.age >= 24 &&
          player.age <= 31 &&
          player.overall >= 76) {
        final neededWage = (demand * 1.25).round();
        return TransferNegotiationResult(
          accepted: false,
          countered: true,
          message: '${player.shortName} не хочет менять свою лигу на более слабый чемпионат. '
              'Он готов обсудить переход только как ключевой игрок с зарплатой от ${formatEuroShort(neededWage)}/нед.',
          demandWageEur: neededWage,
          nextWageEur: neededWage,
        );
      }
    }
    final rivals = rivalsCount ??
        _rosterPlayers(data, state, buyingClubId)
            .where((p) => p.positionGroup == player.positionGroup && p.overall >= player.overall - 1)
            .length;
    if (rivals >= 3 && rolePromise != 'key_player') {
      final neededWage = (demand * 1.15).round();
      return TransferNegotiationResult(
        accepted: false,
        countered: true,
        message: '${player.shortName} хочет гарантий игрового времени: роль ключевого игрока '
            'или зарплата от ${formatEuroShort(neededWage)}/нед.',
        demandWageEur: neededWage,
        nextWageEur: neededWage,
      );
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
      accepted: false,
      message: '${player.shortName} не хочет переходить в ${toClub.name}: '
          '${assessment.reasons.isEmpty ? 'неподходящие условия' : assessment.reasons.first}.',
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

  /// Число платежей по рассрочке: 0/1 — оплата сразу, иначе 2–4 платежа.
  static int installmentCountFor(int installmentYears) =>
      installmentYears <= 1 ? 1 : installmentYears.clamp(2, 4);

  /// Первый (немедленный) платёж по сделке с рассрочкой.
  static int installmentUpfront(int feeEur, int installmentYears) {
    final count = installmentCountFor(installmentYears);
    if (count <= 1 || feeEur <= 0) return feeEur;
    return max(1, feeEur ~/ count);
  }

  /// Скидка к требованию продавца за селл-он (до 12% при 30%).
  static double sellOnDiscountRate(int sellOnPercent) =>
      sellOnPercent.clamp(0, 30) * 0.004;

  /// Сумма будущих платежей по рассрочкам, уже взятых клубом.
  static int outstandingInstallmentsEur(CareerState state, String clubId) {
    var total = 0;
    for (final item in state.transferInstallments) {
      if (item.buyerClubId == clubId) total += item.amountEur;
    }
    return total;
  }

  /// Закрывает наступившие платежи по рассрочкам трансферов, включая
  /// селл-он прежнему клубу с каждого взноса.
  static void settleInstallments(GameData data, CareerState state) {
    if (state.transferInstallments.isEmpty) return;
    final today = isoDate(state.date);
    final due = state.transferInstallments.where((item) => item.dueDate.compareTo(today) <= 0).toList();
    if (due.isEmpty) return;
    state.transferInstallments.removeWhere((item) => item.dueDate.compareTo(today) <= 0);
    for (final item in due) {
      final buyer = state.clubState(item.buyerClubId);
      final seller = state.clubState(item.sellerClubId);
      final sellOnPart = item.sellOnBeneficiaryClubId != null && item.sellOnPercent > 0
          ? (item.amountEur * item.sellOnPercent / 100).round()
          : 0;
      final sellerPart = item.amountEur - sellOnPart;
      buyer?.transferBudgetEur -= item.amountEur;
      buyer?.balanceEur -= item.amountEur;
      seller?.transferBudgetEur += (sellerPart * 0.7).round();
      seller?.balanceEur += sellerPart;
      if (sellOnPart > 0 && item.sellOnBeneficiaryClubId != null) {
        final beneficiary = state.clubState(item.sellOnBeneficiaryClubId!);
        beneficiary?.transferBudgetEur += (sellOnPart * 0.7).round();
        beneficiary?.balanceEur += sellOnPart;
      }
      final playerName = data.playerById(item.playerId)?.shortName ?? 'Игрок';
      if (item.buyerClubId == state.clubId) {
        state.addLedgerEntry(
          category: 'transfer',
          description: 'Рассрочка трансфера: $playerName',
          amountEur: -item.amountEur,
          date: parseIsoDate(today),
        );
      }
      if (item.sellerClubId == state.clubId) {
        state.addLedgerEntry(
          category: 'transfer',
          description: 'Платёж по рассрочке: $playerName',
          amountEur: sellerPart,
          date: parseIsoDate(today),
        );
      }
      if (sellOnPart > 0 &&
          item.sellOnBeneficiaryClubId == state.clubId &&
          item.sellerClubId != state.clubId) {
        state.addLedgerEntry(
          category: 'transfer',
          description: 'Селл-он (рассрочка): $playerName',
          amountEur: sellOnPart,
          date: parseIsoDate(today),
        );
      }
    }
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
    int installmentYears = 0,
    int sellOnPercent = 0,
    int signingBonusEur = 0,
    int loanFeeEur = 0,
  }) {
    final ps = state.players[playerId]!;
    final fromState = fromClubId == null ? null : state.clubState(fromClubId);
    final toState = state.clubState(toClubId);
    final safeInstallments = isLoan ? 0 : installmentCountFor(installmentYears);
    final safeSellOn = isLoan ? 0 : sellOnPercent.clamp(0, 30);
    final safeBonus = isLoan ? 0 : max(0, signingBonusEur);

    // Селл-он: бывший клуб игрока получает процент от следующей продажи.
    String? sellOnBeneficiary;
    var inheritedSellOnPercent = 0;
    var sellOnAmount = 0;
    if (!isLoan && fromClubId != null && feeEur > 0) {
      for (final previous in state.transferHistory.reversed) {
        if (previous.playerId != playerId || previous.isLoan) continue;
        if (previous.toClubId != fromClubId) continue;
        if (previous.sellOnPercent > 0 &&
            previous.fromClubId != null &&
            previous.fromClubId != fromClubId &&
            previous.fromClubId != toClubId) {
          sellOnBeneficiary = previous.fromClubId;
          inheritedSellOnPercent = previous.sellOnPercent;
          sellOnAmount = (feeEur * previous.sellOnPercent / 100).round();
        }
        break;
      }
    }

    if (isLoan) {
      final endYear = state.date.month >= 7 ? state.date.year + 1 : state.date.year;
      ps.loanParentClubId = fromClubId;
      ps.loanWageSharePct = loanWageSharePct.clamp(0, 100);
      ps.loanEndDate = '$endYear-06-30';
      ps.clubId = toClubId;
      data.reassignPlayer(playerId, toClubId);
      ps.squadNumber = _nextSquadNumber(state, toClubId);
      final safeLoanFee = max(0, loanFeeEur);
      if (safeLoanFee > 0) {
        toState?.transferBudgetEur -= safeLoanFee;
        toState?.balanceEur -= safeLoanFee;
        fromState?.transferBudgetEur += (safeLoanFee * 0.7).round();
        fromState?.balanceEur += safeLoanFee;
      }
    } else {
      final upfront = installmentUpfront(feeEur, safeInstallments);
      final paidSellOn = sellOnBeneficiary == null ? 0 : min(sellOnAmount, upfront);
      final immediateSeller = upfront - paidSellOn;
      fromState?.transferBudgetEur += (immediateSeller * 0.7).round();
      fromState?.balanceEur += immediateSeller;
      toState?.transferBudgetEur -= upfront + safeBonus;
      toState?.balanceEur -= upfront + safeBonus;
      if (sellOnBeneficiary != null && paidSellOn > 0) {
        final beneficiaryState = state.clubState(sellOnBeneficiary);
        beneficiaryState?.transferBudgetEur += (paidSellOn * 0.7).round();
        beneficiaryState?.balanceEur += paidSellOn;
      }
      ps.contractUntil = '${state.date.year + years}-06-30';
      ps.weeklyWageEur = wageEur;
      ps.clubId = toClubId;
      data.reassignPlayer(playerId, toClubId);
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
    state.syncTransferOfferInbox();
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
      installmentYears: safeInstallments > 1 ? safeInstallments : 0,
      sellOnPercent: safeSellOn,
      signingBonusEur: safeBonus,
      loanFeeEur: isLoan ? max(0, loanFeeEur) : 0,
    );
    state.transferHistory.add(record);

    if (!isLoan && safeInstallments > 1 && feeEur > 0) {
      final upfront = installmentUpfront(feeEur, safeInstallments);
      final remaining = feeEur - upfront;
      if (remaining > 0) {
        final parts = safeInstallments - 1;
        final base = remaining ~/ parts;
        final extra = remaining - base * parts;
        final firstDueYear = state.date.month >= 7 ? state.date.year + 1 : state.date.year;
        for (var i = 0; i < parts; i++) {
          final amount = base + (i == parts - 1 ? extra : 0);
          if (amount <= 0) continue;
          state.transferInstallments.add(TransferInstallment(
            id: '${record.id}:installment:${i + 1}',
            playerId: playerId,
            buyerClubId: toClubId,
            sellerClubId: fromClubId ?? '',
            amountEur: amount,
            dueDate: '${firstDueYear + i}-07-01',
            sellOnBeneficiaryClubId: sellOnBeneficiary,
            sellOnPercent: inheritedSellOnPercent,
          ));
        }
      }
    } else if (!isLoan && sellOnBeneficiary != null && feeEur > 0) {
      // Для мгновенной оплаты селл-он уже выплачен при сделке; сохраняем
      // только данные о процентах в истории (см. TransferRecord выше).
    }

    final playerName = data.playerById(playerId)?.shortName ?? 'Игрок';
    if (toClubId == state.clubId) {
      final immediate = isLoan ? 0 : installmentUpfront(feeEur, safeInstallments) + safeBonus;
      final description = isLoan
          ? 'Аренда: $playerName (из ${_clubName(data, fromClubId)})'
          : (fromClubId == null
              ? 'Подписание свободного агента: $playerName'
              : 'Покупка: $playerName (из ${_clubName(data, fromClubId)})');
      state.addLedgerEntry(
        category: 'transfer',
        description: description,
        amountEur: isLoan ? 0 : -immediate,
        date: parseIsoDate(dateIso),
      );
      if (!isLoan && safeBonus > 0) {
        state.addLedgerEntry(
          category: 'transfer',
          description: 'Подписной бонус: $playerName',
          amountEur: -safeBonus,
          date: parseIsoDate(dateIso),
        );
      }
    } else if (fromClubId == state.clubId) {
      final description = isLoan
          ? 'Аренда: $playerName (в ${_clubName(data, toClubId)})'
          : 'Продажа: $playerName (в ${_clubName(data, toClubId)})';
      final int immediateSeller = isLoan
          ? 0
          : installmentUpfront(feeEur, safeInstallments) -
              (sellOnBeneficiary == null ? 0 : min(sellOnAmount, installmentUpfront(feeEur, safeInstallments)));
      state.addLedgerEntry(
        category: 'transfer',
        description: description,
        amountEur: immediateSeller,
        date: parseIsoDate(dateIso),
      );
    }
    if (sellOnBeneficiary == state.clubId && sellOnAmount > 0) {
      final paidSellOn = isLoan ? 0 : min(sellOnAmount, installmentUpfront(feeEur, safeInstallments));
      if (paidSellOn > 0) {
        state.addLedgerEntry(
          category: 'transfer',
          description: 'Селл-он: $playerName (${_clubName(data, fromClubId)})',
          amountEur: paidSellOn,
          date: parseIsoDate(dateIso),
        );
      }
    }
    return record;
  }

  static bool _swapKeepsSquadValid(
    GameData data,
    CareerState state, {
    required String clubId,
    required String outPlayerId,
    required Player inPlayer,
  }) {
    final roster = _rosterPlayers(data, state, clubId);
    final after = <Player>[
      for (final player in roster)
        if (player.id != outPlayerId) player,
      inPlayer,
    ];
    if (after.length < minSquadSize || after.length > maxSquadSize) return false;
    for (final entry in groupMin.entries) {
      final count = after.where((p) => p.positionGroup == entry.key).length;
      if (count < entry.value) return false;
    }
    return true;
  }

  /// Ищет действующую оговорку о селл-оне для игрока, который уходит из
  /// [fromClubId] в [toClubId].
  static ({String? beneficiary, int percent}) _sellOnFor(
    CareerState state,
    String playerId,
    String fromClubId,
    String toClubId,
  ) {
    for (final previous in state.transferHistory.reversed) {
      if (previous.playerId != playerId || previous.isLoan) continue;
      if (previous.toClubId != fromClubId) continue;
      if (previous.sellOnPercent > 0 &&
          previous.fromClubId != null &&
          previous.fromClubId != fromClubId &&
          previous.fromClubId != toClubId) {
        return (beneficiary: previous.fromClubId, percent: previous.sellOnPercent);
      }
      break;
    }
    return (beneficiary: null, percent: 0);
  }

  /// Атомарный обмен игроками с денежной доплатой с любой стороны.
  /// [cashFromBuyerEur] > 0 — доплачивает покупатель, < 0 — продавец.
  static TransferRecord _executeSwap({
    required GameData data,
    required CareerState state,
    required String buyerClubId,
    required String sellerClubId,
    required String playerToBuyerId,
    required String playerToSellerId,
    required int cashFromBuyerEur,
    required int buyerWageEur,
    required int sellerWageEur,
    required int buyerYears,
    required int sellerYears,
    required String buyerRolePromise,
    required String sellerRolePromise,
    required String dateIso,
    int installmentYears = 0,
    int sellOnPercent = 0,
  }) {
    final playerToBuyer = data.playerById(playerToBuyerId)!;
    final playerToSeller = data.playerById(playerToSellerId)!;
    final buyerState = state.clubState(buyerClubId);
    final sellerState = state.clubState(sellerClubId);
    final safeInstallments = installmentCountFor(installmentYears);
    final safeSellOn = sellOnPercent.clamp(0, 30);

    // Учитываем существующие оговорки о селл-оне у обоих игроков, а также
    // рассрочку по денежной доплате покупателя.
    final targetSellOn = cashFromBuyerEur > 0
        ? _sellOnFor(state, playerToBuyerId, sellerClubId, buyerClubId)
        : (beneficiary: null, percent: 0);
    final outgoingSellOn = cashFromBuyerEur < 0
        ? _sellOnFor(state, playerToSellerId, buyerClubId, sellerClubId)
        : (beneficiary: null, percent: 0);
    final dealId = 'swap:${state.nextTransferId}';
    if (cashFromBuyerEur > 0) {
      final upfront = installmentUpfront(cashFromBuyerEur, safeInstallments);
      final sellOnAmount = (cashFromBuyerEur * targetSellOn.percent / 100).round();
      final paidSellOn = min(sellOnAmount, upfront);
      final immediateSeller = upfront - paidSellOn;
      buyerState?.transferBudgetEur -= upfront;
      buyerState?.balanceEur -= upfront;
      sellerState?.transferBudgetEur += (immediateSeller * 0.7).round();
      sellerState?.balanceEur += immediateSeller;
      if (targetSellOn.beneficiary != null && paidSellOn > 0) {
        final beneficiaryState = state.clubState(targetSellOn.beneficiary!);
        beneficiaryState?.transferBudgetEur += (paidSellOn * 0.7).round();
        beneficiaryState?.balanceEur += paidSellOn;
        if (targetSellOn.beneficiary == state.clubId) {
          state.addLedgerEntry(
            category: 'transfer',
            description: 'Селл-он: ${playerToBuyer.shortName} (обмен)',
            amountEur: paidSellOn,
            date: parseIsoDate(dateIso),
          );
        }
      }
      if (safeInstallments > 1) {
        final remaining = cashFromBuyerEur - upfront;
        final parts = safeInstallments - 1;
        if (remaining > 0) {
          final base = remaining ~/ parts;
          final extra = remaining - base * parts;
          final firstDueYear = state.date.month >= 7 ? state.date.year + 1 : state.date.year;
          for (var i = 0; i < parts; i++) {
            final amount = base + (i == parts - 1 ? extra : 0);
            if (amount <= 0) continue;
            state.transferInstallments.add(TransferInstallment(
              id: '$dealId:buyer:${i + 1}',
              playerId: playerToBuyerId,
              buyerClubId: buyerClubId,
              sellerClubId: sellerClubId,
              amountEur: amount,
              dueDate: '${firstDueYear + i}-07-01',
              sellOnBeneficiaryClubId: targetSellOn.beneficiary,
              sellOnPercent: targetSellOn.percent,
            ));
          }
        }
      }
    } else if (cashFromBuyerEur < 0) {
      final amount = -cashFromBuyerEur;
      final sellOnAmount = (amount * outgoingSellOn.percent / 100).round();
      final paidSellOn = min(sellOnAmount, amount);
      sellerState?.transferBudgetEur -= amount;
      sellerState?.balanceEur -= amount;
      buyerState?.transferBudgetEur += ((amount - paidSellOn) * 0.7).round();
      buyerState?.balanceEur += amount - paidSellOn;
      if (outgoingSellOn.beneficiary != null && paidSellOn > 0) {
        final beneficiaryState = state.clubState(outgoingSellOn.beneficiary!);
        beneficiaryState?.transferBudgetEur += (paidSellOn * 0.7).round();
        beneficiaryState?.balanceEur += paidSellOn;
        if (outgoingSellOn.beneficiary == state.clubId) {
          state.addLedgerEntry(
            category: 'transfer',
            description: 'Селл-он: ${playerToSeller.shortName} (обмен)',
            amountEur: paidSellOn,
            date: parseIsoDate(dateIso),
          );
        }
      }
    }

    void movePlayer(String playerId, String toClubId, int wageEur, int years, String rolePromise) {
      final ps = state.players[playerId]!;
      ps.clubId = toClubId;
      data.reassignPlayer(playerId, toClubId);
      ps.squadNumber = null;
      ps.squadNumber = _nextSquadNumber(state, toClubId);
      ps.contractUntil = '${state.date.year + years}-06-30';
      ps.weeklyWageEur = wageEur;
      ps.loanParentClubId = null;
      ps.loanWageSharePct = 50;
      ps.loanEndDate = null;
      ps.promisedRole = (rolePromise == 'key_player' || rolePromise == 'first_team') ? 'starter' : null;
      ps.unfulfilledPromiseMatches = 0;
      ps.lastTalkDate = null;
      ps.morale = (ps.morale + 5).clamp(15.0, 98.0).toDouble();
      ps.addForm(0.05);
    }

    movePlayer(playerToBuyerId, buyerClubId, buyerWageEur, buyerYears, buyerRolePromise);
    movePlayer(playerToSellerId, sellerClubId, sellerWageEur, sellerYears, sellerRolePromise);

    if (state.clubId == sellerClubId) {
      state.lineup = state.lineup.where((id) => id != playerToBuyerId).toList();
      state.bench = state.bench.where((id) => id != playerToBuyerId).toList();
      state.transferListed.remove(playerToBuyerId);
      state.loanListed.remove(playerToBuyerId);
    }
    if (state.clubId == buyerClubId) {
      state.lineup = state.lineup.where((id) => id != playerToSellerId).toList();
      state.bench = state.bench.where((id) => id != playerToSellerId).toList();
      state.transferListed.remove(playerToSellerId);
      state.loanListed.remove(playerToSellerId);
    }
    state.incomingOffers.removeWhere(
      (offer) =>
          offer.playerId == playerToBuyerId ||
          offer.playerId == playerToSellerId ||
          offer.incomingPlayerId == playerToBuyerId ||
          offer.incomingPlayerId == playerToSellerId,
    );
    state.syncTransferOfferInbox();
    CohesionEngine.forgetPlayer(state, playerToBuyerId);
    CohesionEngine.forgetPlayer(state, playerToSellerId);

    final buyerRecord = TransferRecord(
      id: 'transfer:${state.nextTransferId++}',
      date: dateIso,
      playerId: playerToBuyerId,
      fromClubId: sellerClubId,
      toClubId: buyerClubId,
      feeEur: cashFromBuyerEur,
      wageEur: buyerWageEur,
      years: buyerYears,
      isLoan: false,
      installmentYears: safeInstallments > 1 ? safeInstallments : 0,
      sellOnPercent: safeSellOn,
      swapPlayerId: playerToSellerId,
      dealId: dealId,
    );
    final sellerRecord = TransferRecord(
      id: 'transfer:${state.nextTransferId++}',
      date: dateIso,
      playerId: playerToSellerId,
      fromClubId: buyerClubId,
      toClubId: sellerClubId,
      feeEur: -cashFromBuyerEur,
      wageEur: sellerWageEur,
      years: sellerYears,
      isLoan: false,
      swapPlayerId: playerToBuyerId,
      dealId: dealId,
    );
    state.transferHistory
      ..add(buyerRecord)
      ..add(sellerRecord);

    if (state.clubId == buyerClubId) {
      final int paidNow;
      if (cashFromBuyerEur > 0) {
        paidNow = installmentUpfront(cashFromBuyerEur, safeInstallments);
      } else if (cashFromBuyerEur < 0) {
        final amount = -cashFromBuyerEur;
        final paidSellOn = min(
          (amount * outgoingSellOn.percent / 100).round(),
          amount,
        );
        paidNow = -(amount - paidSellOn);
      } else {
        paidNow = 0;
      }
      state.addLedgerEntry(
        category: 'transfer',
        description: 'Обмен: ${playerToBuyer.shortName} (из ${_clubName(data, sellerClubId)})',
        amountEur: -paidNow,
        date: parseIsoDate(dateIso),
      );
    } else if (state.clubId == sellerClubId) {
      final int received;
      if (cashFromBuyerEur > 0) {
        final upfront = installmentUpfront(cashFromBuyerEur, safeInstallments);
        final paidSellOn = min(
          (cashFromBuyerEur * targetSellOn.percent / 100).round(),
          upfront,
        );
        received = upfront - paidSellOn;
      } else {
        received = cashFromBuyerEur;
      }
      state.addLedgerEntry(
        category: 'transfer',
        description: 'Обмен: ${playerToSeller.shortName} (в ${_clubName(data, buyerClubId)})',
        amountEur: received,
        date: parseIsoDate(dateIso),
      );
    }

    final cashNote = cashFromBuyerEur > 0
        ? ' ${_clubName(data, buyerClubId)} доплатил ${formatEuroShort(cashFromBuyerEur)}.'
        : (cashFromBuyerEur < 0
            ? ' ${_clubName(data, sellerClubId)} доплатил ${formatEuroShort(-cashFromBuyerEur)}.'
            : '');
    state.addArticle(
      category: 'transfer',
      headline: 'Обмен: ${playerToBuyer.shortName} → ${_clubName(data, buyerClubId)}, '
          '${playerToSeller.shortName} → ${_clubName(data, sellerClubId)}',
      body: '${_clubName(data, buyerClubId)} и ${_clubName(data, sellerClubId)} оформили обмен игроками. '
          '${playerToBuyer.shortName} продолжит карьеру в ${_clubName(data, buyerClubId)}, '
          '${playerToSeller.shortName} — в ${_clubName(data, sellerClubId)}.$cashNote',
      date: parseIsoDate(dateIso),
      relatedClubIds: [buyerClubId, sellerClubId],
      relatedPlayerIds: [playerToBuyerId, playerToSellerId],
      transferFeeEur: cashFromBuyerEur.abs(),
    );
    return buyerRecord;
  }

  /// Пользователь предлагает обмен: получает [targetPlayerId] из клуба ИИ,
  /// отдаёт своего [userPlayerId] и доплату [cashAdjustmentEur]
  /// (положительная — доплачивает пользователь, отрицательная — клуб ИИ).
  static TransferNegotiationResult proposeSwap({
    required GameData data,
    required CareerState state,
    required String targetPlayerId,
    required String userPlayerId,
    required int cashAdjustmentEur,
    String rolePromise = 'first_team',
    int negotiationRound = 0,
    int installmentYears = 0,
    int sellOnPercent = 0,
  }) {
    final buyingClubId = state.clubId;
    final target = data.playerById(targetPlayerId);
    final targetPs = state.playerState(targetPlayerId);
    final outgoing = data.playerById(userPlayerId);
    final outgoingPs = state.playerState(userPlayerId);
    if (target == null || targetPs == null || outgoing == null || outgoingPs == null) {
      return const TransferNegotiationResult(accepted: false, message: 'Игрок не найден.');
    }
    if (targetPs.clubId == null) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${target.shortName} — свободный агент: его можно подписать без обмена.',
      );
    }
    if (targetPs.clubId == buyingClubId) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${target.shortName} уже выступает за ваш клуб.',
      );
    }
    if (targetPs.loanParentClubId != null) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${target.shortName} находится в аренде — обмен невозможен до её окончания.',
      );
    }
    if (outgoingPs.clubId != buyingClubId) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${outgoing.shortName} не принадлежит вашему клубу.',
      );
    }
    if (outgoingPs.loanParentClubId != null) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${outgoing.shortName} находится в аренде и не может участвовать в обмене.',
      );
    }
    if (hasMovedThisWindow(state, targetPlayerId) || hasMovedThisWindow(state, userPlayerId)) {
      final moved = hasMovedThisWindow(state, targetPlayerId) ? target : outgoing;
      return TransferNegotiationResult(
        accepted: false,
        message: '${moved.shortName} уже менял клуб в это трансферное окно — обмен невозможен.',
      );
    }
    if (TransferCalendar.windowFor(state.date) == TransferWindow.closed) {
      return const TransferNegotiationResult(
        accepted: false,
        message: 'Трансферное окно закрыто — обмен невозможен.',
      );
    }
    final sellerId = targetPs.clubId!;
    if (!hasCompletedMinimumStay(state, targetPlayerId)) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${target.shortName} перешёл в ${_clubName(data, sellerId)} менее двух лет назад — клуб не готов его отпускать.',
      );
    }
    final buyerState = state.clubState(buyingClubId);
    final sellerState = state.clubState(sellerId);
    if (buyerState == null || sellerState == null) {
      return const TransferNegotiationResult(accepted: false, message: 'Клуб не найден.');
    }
    if (!_swapKeepsSquadValid(data, state, clubId: buyingClubId, outPlayerId: userPlayerId, inPlayer: target)) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'После обмена в вашем клубе не хватит игроков на некоторых позициях.',
      );
    }
    if (!_swapKeepsSquadValid(data, state, clubId: sellerId, outPlayerId: targetPlayerId, inPlayer: outgoing)) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${_clubName(data, sellerId)} не может отпустить ${target.shortName}: '
            'после обмена не хватит игроков на позиции.',
      );
    }

    final targetWage = wageDemand(data, state, targetPlayerId, buyingClubId);
    final outgoingWage = wageDemand(data, state, userPlayerId, sellerId);
    final buyerWageAfter = wageBill(state, buyingClubId) - outgoingPs.weeklyWageEur + targetWage;
    if (buyerWageAfter > buyerState.wageBudgetEurPerWeek) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'Не укладываемся в зарплатный бюджет: после обмена ведомость превысит лимит.',
      );
    }
    final sellerWageAfter = wageBill(state, sellerId) - targetPs.weeklyWageEur + outgoingWage;
    if (sellerWageAfter > sellerState.wageBudgetEurPerWeek) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${_clubName(data, sellerId)} не укладывается в зарплатный бюджет после обмена.',
      );
    }
    final buyerOutstanding = outstandingInstallmentsEur(state, buyingClubId);
    if (cashAdjustmentEur > 0 &&
        cashAdjustmentEur + buyerOutstanding > buyerState.transferBudgetEur) {
      final available = max(0, buyerState.transferBudgetEur - buyerOutstanding);
      return TransferNegotiationResult(
        accepted: false,
        message: 'Недостаточно трансферного бюджета для доплаты: '
            'нужно ${formatEuroShort(cashAdjustmentEur)}, доступно ${formatEuroShort(available)} '
            'с учётом рассрочек.',
      );
    }
    if (cashAdjustmentEur < 0 && -cashAdjustmentEur > sellerState.transferBudgetEur) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${_clubName(data, sellerId)} не может позволить себе такую доплату.',
      );
    }

    final safeInstallments = installmentCountFor(installmentYears);
    final safeSellOn = sellOnPercent.clamp(0, 30);
    final targetAsking = askingPrice(data, state, targetPlayerId);
    final outgoingValue = askingPrice(data, state, userPlayerId);
    final floorRatio = _sellerFloorRatio(data, state, targetPlayerId);
    final acceptThresholdRaw = negotiationRound <= 0
        ? (targetAsking * 0.92).round()
        : sellerCounter(targetAsking, negotiationRound, floorRatio);
    // Как и в обычном трансфере, селл-он снижает требуемую сумму.
    final acceptThreshold = (acceptThresholdRaw * (1 - sellOnDiscountRate(safeSellOn))).round();
    final packageValue = outgoingValue + cashAdjustmentEur;
    if (packageValue < acceptThreshold) {
      final neededCash = acceptThreshold - outgoingValue;
      final message = neededCash >= 0
          ? '${_clubName(data, sellerId)} готов обсудить обмен, если вы доплатите ${formatEuroShort(neededCash)}.'
          : '${_clubName(data, sellerId)} готов обсудить обмен, если доплатит вам ${formatEuroShort(-neededCash)}.';
      return TransferNegotiationResult(
        accepted: false,
        countered: true,
        message: message,
        askingPriceEur: targetAsking,
        nextCashAdjustmentEur: neededCash,
      );
    }

    final targetYears = PlayerTalks.preferredContractYears(data, targetPlayerId);
    final outgoingYears = PlayerTalks.preferredContractYears(data, userPlayerId);
    final targetResult = _evaluatePlayerMove(
      data: data,
      state: state,
      playerId: targetPlayerId,
      buyingClubId: buyingClubId,
      offeredWageEur: targetWage,
      years: targetYears,
      rolePromise: rolePromise,
      isLoan: false,
      loanWageSharePct: 50,
    );
    if (!targetResult.accepted) {
      return TransferNegotiationResult(
        accepted: false,
        countered: true,
        message: targetResult.message,
        askingPriceEur: targetAsking,
        demandWageEur: targetResult.demandWageEur,
        nextWageEur: targetResult.nextWageEur,
      );
    }
    final outgoingResult = _evaluatePlayerMove(
      data: data,
      state: state,
      playerId: userPlayerId,
      buyingClubId: sellerId,
      offeredWageEur: outgoingWage,
      years: outgoingYears,
      rolePromise: 'first_team',
      isLoan: false,
      loanWageSharePct: 50,
    );
    if (!outgoingResult.accepted) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${outgoing.shortName} не хочет переходить в ${_clubName(data, sellerId)}: ${outgoingResult.message}',
        askingPriceEur: targetAsking,
      );
    }

    final buyerRecord = _executeSwap(
      data: data,
      state: state,
      buyerClubId: buyingClubId,
      sellerClubId: sellerId,
      playerToBuyerId: targetPlayerId,
      playerToSellerId: userPlayerId,
      cashFromBuyerEur: cashAdjustmentEur,
      buyerWageEur: targetWage,
      sellerWageEur: outgoingWage,
      buyerYears: targetYears,
      sellerYears: outgoingYears,
      buyerRolePromise: rolePromise,
      sellerRolePromise: 'first_team',
      dateIso: isoDate(state.date),
      installmentYears: safeInstallments,
      sellOnPercent: safeSellOn,
    );
    final cashPhrase = cashAdjustmentEur > 0
        ? ' Вы доплатили ${formatEuroShort(cashAdjustmentEur)}.'
        : (cashAdjustmentEur < 0
            ? ' ${_clubName(data, sellerId)} доплатил вам ${formatEuroShort(-cashAdjustmentEur)}.'
            : '');
    return TransferNegotiationResult(
      accepted: true,
      message: 'Обмен совершён: ${outgoing.shortName} → ${_clubName(data, sellerId)}, '
          '${target.shortName} → ${_clubName(data, buyingClubId)}.$cashPhrase',
      askingPriceEur: targetAsking,
      record: buyerRecord,
    );
  }

  /// Число обменов, уже проведённых в текущем трансферном окне.
  static int swapsThisWindow(CareerState state) {
    final window = TransferCalendar.windowFor(state.date);
    if (window == TransferWindow.closed) return 0;
    final deals = <String>{};
    for (final record in state.transferHistory) {
      if (!record.isSwap) continue;
      final date = parseIsoDate(record.date);
      if (date.year != state.date.year) continue;
      if (TransferCalendar.windowFor(date) != window) continue;
      deals.add(record.dealId ?? record.id);
    }
    return deals.length;
  }

  static double _sellerFloorRatio(GameData data, CareerState state, String playerId) {
    var floor = 0.84;
    final ps = state.playerState(playerId);
    if (ps == null) return floor;
    if (state.transferListed.contains(playerId)) floor -= 0.06;
    if (ps.morale < 45) floor -= 0.04;
    final end = parseIsoDate(ps.contractUntil);
    final daysLeft = end.difference(state.date).inDays;
    if (daysLeft <= 365) floor -= 0.05;
    final player = data.playerById(playerId);
    if (player != null && player.age >= 32) floor -= 0.04;
    if (isKeyPlayer(data, state, playerId)) floor = max(floor, 0.93);
    return floor.clamp(0.68, 0.95).toDouble();
  }

  /// Контрпредложение продавца на раунде переговоров [round].
  static int sellerCounter(int asking, int round, double floorRatio) {
    if (round <= 0) return asking;
    const ratios = [1.0, 0.94, 0.88, 0.83, 0.78, 0.74];
    final ratio = round >= ratios.length
        ? floorRatio
        : max(floorRatio, ratios[round]).clamp(0.68, 1.0);
    final raw = (asking * ratio).round();
    return min(asking, max((asking * floorRatio).round(), raw));
  }

  /// Предложение пользователя о покупке игрока (или подписании свободного агента).
  /// [negotiationRound] растёт с каждым новым предложением, позволяя продавцу
  /// постепенно снижать требования, но не ниже его резервной цены.
  static TransferNegotiationResult bidForPlayer({
    required GameData data,
    required CareerState state,
    required String playerId,
    required int feeEur,
    required int wageEur,
    required int years,
    String rolePromise = 'rotation',
    int negotiationRound = 0,
    int installmentYears = 0,
    int sellOnPercent = 0,
    int signingBonusEur = 0,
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
    if (hasMovedThisWindow(state, playerId)) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${player.shortName} уже менял клуб в это трансферное окно — повторный переход невозможен.',
      );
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
    if (buyingState.balanceEur < 0) {
      return const TransferNegotiationResult(
        accepted: false,
        message: 'Отрицательный баланс клуба: трансферы заблокированы до оздоровления финансов.',
      );
    }
    if (squadSize(state, buyingClubId) >= maxSquadSize) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'В заявке уже $maxSquadSize игроков. Сначала продайте или отпустите кого-нибудь.',
      );
    }
    final effectiveFee = isFreeAgent ? 0 : feeEur;
    final safeInstallments = installmentCountFor(installmentYears);
    final safeSellOn = sellOnPercent.clamp(0, 30);
    final safeBonus = max(0, signingBonusEur);
    // Учитываем в бюджете не только первый взнос, но и все будущие платежи
    // по рассрочкам: иначе можно перерасходовать будущие бюджеты.
    final outstanding = outstandingInstallmentsEur(state, buyingClubId);
    final totalCommitment = effectiveFee + safeBonus;
    if (totalCommitment + outstanding > buyingState.transferBudgetEur) {
      final available = max(0, buyingState.transferBudgetEur - outstanding);
      return TransferNegotiationResult(
        accepted: false,
        message: 'Недостаточно трансферного бюджета: нужно ${formatEuroShort(totalCommitment)}, '
            'доступно ${formatEuroShort(available)} с учётом будущих рассрочек '
            '(${formatEuroShort(outstanding)}).',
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
      if (!hasCompletedMinimumStay(state, playerId)) {
        return TransferNegotiationResult(
          accepted: false,
          message: '${player.shortName} перешёл в ${_clubName(data, sellerId)} менее двух лет назад — клуб не готов его отпускать.',
          askingPriceEur: asking,
        );
      }
      if (!_canSellFromClub(data, state, sellerId!, playerId)) {
        return TransferNegotiationResult(
          accepted: false,
          message: '${_clubName(data, sellerId)} не готов отпустить ${player.shortName}: не хватает игроков на позиции.',
          askingPriceEur: asking,
        );
      }
      final floorRatio = _sellerFloorRatio(data, state, playerId);
      final counterTarget = sellerCounter(asking, negotiationRound, floorRatio);
      final sellOnFactor = 1 - sellOnDiscountRate(safeSellOn);
      final acceptThresholdRaw =
          negotiationRound <= 0 ? (asking * 0.97).round() : counterTarget;
      final acceptThreshold = (acceptThresholdRaw * sellOnFactor).round();
      if (feeEur < acceptThreshold) {
        if (negotiationRound <= 0 && feeEur < (asking * 0.82 * sellOnFactor).round()) {
          return TransferNegotiationResult(
            accepted: false,
            message: '${_clubName(data, sellerId)} требует около ${formatEuroShort(asking)}.',
            askingPriceEur: asking,
            nextFeeEur: asking,
          );
        }
        if (isKeyPlayer(data, state, playerId) && negotiationRound >= 5) {
          // Ключевой игрок: после пяти раундов без встречного предложения
          // клуб прекращает переговоры.
          return TransferNegotiationResult(
            accepted: false,
            message: '${_clubName(data, sellerId)} прекращает переговоры: ${player.shortName} не продаётся.',
            askingPriceEur: asking,
          );
        }
        return TransferNegotiationResult(
          accepted: false,
          countered: true,
          message: '${_clubName(data, sellerId)} готов отпустить ${player.shortName} за ${formatEuroShort(counterTarget)}.',
          askingPriceEur: asking,
          nextFeeEur: counterTarget,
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
      installmentYears: safeInstallments,
      sellOnPercent: safeSellOn,
      signingBonusEur: safeBonus,
    );
    if (isFreeAgent) {
      state.addArticle(
        category: 'transfer',
        headline: 'Свободный агент: ${player.shortName} — ваш игрок',
        body: 'Подписан контракт на $years лет. Зарплата — ${formatEuroShort(wageEur)}/нед.',
        relatedClubIds: [buyingClubId],
        relatedPlayerIds: [playerId],
        transferFeeEur: 0,
      );
    } else {
      state.addArticle(
        category: 'transfer',
        headline: 'Трансфер: ${player.shortName} переходит в ${_clubName(data, buyingClubId)}',
        body: 'Сумма сделки — ${formatEuroShort(effectiveFee)}, зарплата — ${formatEuroShort(wageEur)}/нед, '
            'контракт на $years лет.',
        relatedClubIds: [?sellerId, buyingClubId],
        relatedPlayerIds: [playerId],
        transferFeeEur: effectiveFee,
      );
    }
    return TransferNegotiationResult(
      accepted: true,
      message: '${player.shortName} — игрок ${_clubName(data, buyingClubId)}! '
          'Сумма: ${formatEuroShort(effectiveFee)}'
          '${safeInstallments > 1 ? ' (рассрочка на $safeInstallments лет)' : ''}'
          '${safeSellOn > 0 ? ', селл-он $safeSellOn%' : ''}, '
          'зарплата: ${formatEuroShort(wageEur)}/нед.',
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
    if (hasMovedThisWindow(state, playerId)) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${player.shortName} уже менял клуб в это трансферное окно — аренда невозможна.',
      );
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
    if (buyingState.balanceEur < 0) {
      return const TransferNegotiationResult(
        accepted: false,
        message: 'Отрицательный баланс клуба: аренды заблокированы до оздоровления финансов.',
      );
    }
    if (squadSize(state, buyingClubId) >= maxSquadSize) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'В заявке уже $maxSquadSize игроков. Сначала продайте или отпустите кого-нибудь.',
      );
    }
    if (loansThisWindow(state, buyingClubId) >= maxAILoansPerClubPerWindow) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'В это окно клуб уже оформил максимум аренд ($maxAILoansPerClubPerWindow).',
      );
    }
    if (loanWageSharePct < 20 || loanWageSharePct > 100) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'Доля зарплаты по аренде должна быть от 20% до 100%.',
      );
    }
    final share = loanWageSharePct.clamp(20, 100);
    final shareWage = (ps.weeklyWageEur * share / 100).round();
    final loanFee = _loanFeeEur(ps.marketValueEur);
    final currentWageBill = wageBill(state, buyingClubId);
    if (currentWageBill + shareWage > buyingState.wageBudgetEurPerWeek) {
      final room = max(0, buyingState.wageBudgetEurPerWeek - currentWageBill);
      return TransferNegotiationResult(
        accepted: false,
        message: 'Превышен зарплатный бюджет: аренда потребует ${formatEuroShort(shareWage)}/нед, '
            'свободно ${formatEuroShort(room)}/нед.',
      );
    }
    if (loanFee + outstandingInstallmentsEur(state, buyingClubId) > buyingState.transferBudgetEur) {
      return TransferNegotiationResult(
        accepted: false,
        message: 'Недостаточно трансферного бюджета для арендного сбора ${formatEuroShort(loanFee)}.',
      );
    }
    final sellerId = ps.clubId!;
    if (!hasCompletedMinimumStay(state, playerId)) {
      return TransferNegotiationResult(
        accepted: false,
        message: '${player.shortName} перешёл в ${_clubName(data, sellerId)} менее двух лет назад — клуб не отдаёт его в аренду.',
        askingPriceEur: 0,
      );
    }
    final sellerRoster = _rosterPlayers(data, state, sellerId)..sort((a, b) => b.overall.compareTo(a.overall));
    final rank = sellerRoster.indexWhere((p) => p.id == playerId);
    // В аренду не отдаются игроки основы из топ-3 состава в расцвете сил:
    // раньше порог 80 overall позволял взять 79-го лидера клуба за 2% стоимости.
    final isKey = rank >= 0 && rank < 3 && player.age <= 29 && player.overall >= 75;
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
      loanFeeEur: loanFee,
    );
    final endYear = state.date.month >= 7 ? state.date.year + 1 : state.date.year;
    state.addArticle(
      category: 'transfer',
      headline: 'Аренда: ${player.shortName} → ${_clubName(data, buyingClubId)}',
      body: 'Аренда до 30 июня $endYear года. Ваш клуб платит $share% зарплаты (${formatEuroShort(shareWage)}/нед) '
          'и арендный сбор ${formatEuroShort(loanFee)}.',
      relatedClubIds: [sellerId, buyingClubId],
      relatedPlayerIds: [playerId],
      transferFeeEur: 0,
    );
    return TransferNegotiationResult(
      accepted: true,
      message: '${player.shortName} переходит в ваш клуб на правах аренды до конца сезона. '
          'Ваша доля зарплаты — $share% (${formatEuroShort(shareWage)}/нед), '
          'арендный сбор — ${formatEuroShort(loanFee)}.',
      askingPriceEur: 0,
      record: record,
    );
  }

  static int _loanFeeEur(int marketValueEur) {
    return (marketValueEur * 0.02).round().clamp(50000, 3000000);
  }

  /// Число аренд, оформленных клубом в текущем трансферном окне.
  static int loansThisWindow(CareerState state, String clubId) {
    final window = TransferCalendar.windowFor(state.date);
    if (window == TransferWindow.closed) return 0;
    var count = 0;
    for (final record in state.transferHistory) {
      if (!record.isLoan || record.toClubId != clubId) continue;
      final date = parseIsoDate(record.date);
      if (date.year != state.date.year) continue;
      if (TransferCalendar.windowFor(date) != window) continue;
      count++;
    }
    return count;
  }

  /// Возврат из аренды по наступившей дате окончания (поддерживает
  /// досрочный возврат и январское окно для старых сохранений).
  static void processLoanReturns(GameData data, CareerState state, DateTime date) {
    final today = isoDate(date);
    final returning = state.players.entries
        .where((entry) =>
            entry.value.loanParentClubId != null &&
            entry.value.loanEndDate != null &&
            entry.value.loanEndDate!.compareTo(today) <= 0)
        .map((entry) => entry.key)
        .toList(growable: false);
    for (final id in returning) {
      final ps = state.players[id]!;
      final parentId = ps.loanParentClubId!;
      ps.clubId = parentId;
      data.reassignPlayer(id, parentId);
      ps.loanParentClubId = null;
      ps.loanWageSharePct = 50;
      ps.loanEndDate = null;
      ps.squadNumber = _nextSquadNumber(state, parentId);
      state.transferListed.remove(id);
      state.loanListed.remove(id);
    }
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
    void removeOffer() {
      state.incomingOffers.removeAt(index);
      state.resolveTransferOfferInbox(offer.id);
    }
    final today = isoDate(state.date);
    if (offer.expiresDate.compareTo(today) < 0) {
      removeOffer();
      return const TransferActionResult(success: false, message: 'Предложение уже истекло.');
    }
    if (!accept) {
      removeOffer();
      return const TransferActionResult(success: true, message: 'Предложение отклонено.');
    }
    if (TransferCalendar.windowFor(state.date) == TransferWindow.closed) {
      return const TransferActionResult(success: false, message: 'Трансферное окно закрыто — сделка невозможна.');
    }
    final player = data.playerById(offer.playerId);
    final ps = state.playerState(offer.playerId);
    if (player == null || ps == null || ps.clubId != state.clubId) {
      removeOffer();
      return const TransferActionResult(success: false, message: 'Игрок уже не в вашем клубе.');
    }
    if (ps.loanParentClubId != null) {
      removeOffer();
      return const TransferActionResult(success: false, message: 'Игрок находится в аренде.');
    }
    if (hasMovedThisWindow(state, offer.playerId)) {
      removeOffer();
      return const TransferActionResult(
        success: false,
        message: 'Игрок уже менял клуб в это трансферное окно — повторный переход невозможен.',
      );
    }
    if (offer.isSwap) {
      final incomingId = offer.incomingPlayerId;
      final incoming = incomingId == null ? null : data.playerById(incomingId);
      final incomingPs = incomingId == null ? null : state.playerState(incomingId);
      if (incoming == null ||
          incomingPs == null ||
          incomingPs.clubId != offer.fromClubId ||
          incomingPs.loanParentClubId != null ||
          hasMovedThisWindow(state, incoming.id)) {
        removeOffer();
        return const TransferActionResult(
          success: false,
          message: 'Предложение обмена устарело: игрок больше не принадлежит клубу-отправителю.',
        );
      }
      final swapResult = proposeSwap(
        data: data,
        state: state,
        targetPlayerId: offer.incomingPlayerId!,
        userPlayerId: offer.playerId,
        cashAdjustmentEur: -offer.cashAdjustmentEur,
        rolePromise: offer.rolePromise,
      );
      if (!swapResult.accepted) {
        return TransferActionResult(success: false, message: swapResult.message);
      }
      state.incomingOffers.removeWhere((item) => item.id == offer.id);
      state.resolveTransferOfferInbox(offer.id);
      return TransferActionResult(
        success: true,
        message: swapResult.message,
        record: swapResult.record,
      );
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
      removeOffer();
      return const TransferActionResult(success: false, message: 'Покупатель больше не может оформить сделку.');
    }
    if (!offer.isLoan) {
      final outstanding = outstandingInstallmentsEur(state, offer.fromClubId);
      if (buyerState.transferBudgetEur < offer.feeEur + outstanding) {
        removeOffer();
        return const TransferActionResult(success: false, message: 'У покупателя недостаточно трансферного бюджета.');
      }
      if (wageBill(state, offer.fromClubId) + offer.wageEur > buyerState.wageBudgetEurPerWeek) {
        removeOffer();
        return const TransferActionResult(success: false, message: 'Покупатель не укладывается в зарплатный бюджет.');
      }
    } else {
      final shareWage = (ps.weeklyWageEur * offer.loanWageSharePct / 100).round();
      if (wageBill(state, offer.fromClubId) + shareWage > buyerState.wageBudgetEurPerWeek ||
          loansThisWindow(state, offer.fromClubId) >= maxAILoansPerClubPerWindow) {
        removeOffer();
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
      installmentYears: offer.installmentYears,
      sellOnPercent: offer.sellOnPercent,
      signingBonusEur: offer.signingBonusEur,
    );
    final buyerName = _clubName(data, offer.fromClubId);
    if (offer.isLoan) {
      state.addArticle(
        category: 'transfer',
        headline: 'Игрок отдан в аренду: ${player.shortName} → $buyerName',
        body: 'Аренда до конца сезона. Доля зарплаты покупателя: ${offer.loanWageSharePct}%.',
        relatedClubIds: [state.clubId, offer.fromClubId],
        relatedPlayerIds: [offer.playerId],
        transferFeeEur: 0,
      );
    } else {
      state.addArticle(
        category: 'transfer',
        headline: 'Игрок продан: ${player.shortName} → $buyerName',
        body: 'Сумма сделки — ${formatEuroShort(offer.feeEur)}. Средства зачислены в трансферный бюджет.',
        relatedClubIds: [state.clubId, offer.fromClubId],
        relatedPlayerIds: [offer.playerId],
        transferFeeEur: offer.feeEur,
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

  /// Встречное предложение пользователя по входящему предложению клуба ИИ.
  /// Для продажи меняется сумма трансфера, для аренды — доля зарплаты
  /// покупателя, для обмена — доплата со стороны клуба ИИ.
  static TransferNegotiationResult counterIncomingOffer({
    required GameData data,
    required CareerState state,
    required String offerId,
    int? feeEur,
    int? loanWageSharePct,
    int? cashAdjustmentEur,
  }) {
    final index = state.incomingOffers.indexWhere((offer) => offer.id == offerId);
    if (index < 0) {
      return const TransferNegotiationResult(accepted: false, message: 'Предложение не найдено.');
    }
    final offer = state.incomingOffers[index];
    final today = isoDate(state.date);
    void removeOffer() {
      state.incomingOffers.removeAt(index);
      state.resolveTransferOfferInbox(offer.id);
    }

    if (offer.expiresDate.compareTo(today) < 0) {
      removeOffer();
      return const TransferNegotiationResult(accepted: false, message: 'Предложение уже истекло.');
    }
    if (TransferCalendar.windowFor(state.date) == TransferWindow.closed) {
      return const TransferNegotiationResult(
        accepted: false,
        message: 'Трансферное окно закрыто — сделка невозможна.',
      );
    }
    final player = data.playerById(offer.playerId);
    final ps = state.playerState(offer.playerId);
    if (player == null || ps == null || ps.clubId != state.clubId) {
      removeOffer();
      return const TransferNegotiationResult(accepted: false, message: 'Игрок уже не в вашем клубе.');
    }
    if (ps.loanParentClubId != null) {
      removeOffer();
      return const TransferNegotiationResult(accepted: false, message: 'Игрок находится в аренде.');
    }
    if (hasMovedThisWindow(state, offer.playerId)) {
      removeOffer();
      return const TransferNegotiationResult(
        accepted: false,
        message: 'Игрок уже менял клуб в это трансферное окно — повторный переход невозможен.',
      );
    }
    final buyerState = state.clubState(offer.fromClubId);
    if (buyerState == null || squadSize(state, offer.fromClubId) >= maxSquadSize) {
      removeOffer();
      return const TransferNegotiationResult(
        accepted: false,
        message: 'Покупатель больше не может оформить сделку.',
      );
    }
    final buyerName = _clubName(data, offer.fromClubId);

    if (offer.isSwap) {
      final incomingId = offer.incomingPlayerId;
      final incoming = incomingId == null ? null : data.playerById(incomingId);
      final incomingPs = incomingId == null ? null : state.playerState(incomingId);
      if (incoming == null ||
          incomingPs == null ||
          incomingPs.clubId != offer.fromClubId ||
          incomingPs.loanParentClubId != null ||
          hasMovedThisWindow(state, incoming.id)) {
        removeOffer();
        return const TransferNegotiationResult(
          accepted: false,
          message: 'Предложение обмена устарело: игрок больше не принадлежит клубу-отправителю.',
        );
      }
      final userState = state.clubState(state.clubId);
      if (userState == null) {
        return const TransferNegotiationResult(accepted: false, message: 'Ваш клуб не найден.');
      }
      final userValue = askingPrice(data, state, offer.playerId);
      final incomingValue = askingPrice(data, state, incoming.id);
      final currentCash = offer.cashAdjustmentEur;
      final availableForBuyer = max(
        0,
        buyerState.transferBudgetEur - outstandingInstallmentsEur(state, offer.fromClubId),
      );
      if (currentCash > availableForBuyer) {
        removeOffer();
        return const TransferNegotiationResult(
          accepted: false,
          message: 'У покупателя недостаточно трансферного бюджета для доплаты.',
        );
      }
      final int valueCeiling = (userValue * 1.15).round() - incomingValue;
      final int maxWilling = max(currentCash, min(availableForBuyer, valueCeiling));
      final int demand = cashAdjustmentEur ?? currentCash;
      if (demand <= maxWilling) {
        if (demand < 0 &&
            -demand + outstandingInstallmentsEur(state, state.clubId) > userState.transferBudgetEur) {
          return TransferNegotiationResult(
            accepted: false,
            message: 'Недостаточно трансферного бюджета для доплаты ${formatEuroShort(-demand)}.',
          );
        }
        if (!_swapKeepsSquadValid(
          data,
          state,
          clubId: state.clubId,
          outPlayerId: offer.playerId,
          inPlayer: incoming,
        )) {
          return const TransferNegotiationResult(
            accepted: false,
            message: 'После обмена в вашем клубе не хватит игроков на некоторых позициях.',
          );
        }
        if (!_swapKeepsSquadValid(
          data,
          state,
          clubId: offer.fromClubId,
          outPlayerId: incoming.id,
          inPlayer: player,
        )) {
          return TransferNegotiationResult(
            accepted: false,
            message: '$buyerName не может отпустить ${incoming.shortName}: '
                'после обмена не хватит игроков на позиции.',
          );
        }
        final incomingWage = wageDemand(data, state, incoming.id, state.clubId);
        final outgoingWage = wageDemand(data, state, offer.playerId, offer.fromClubId);
        final userWageAfter = wageBill(state, state.clubId) - ps.weeklyWageEur + incomingWage;
        if (userWageAfter > userState.wageBudgetEurPerWeek) {
          return const TransferNegotiationResult(
            accepted: false,
            message: 'Не укладываемся в зарплатный бюджет: после обмена ведомость превысит лимит.',
          );
        }
        final aiWageAfter = wageBill(state, offer.fromClubId) - incomingPs.weeklyWageEur + outgoingWage;
        if (aiWageAfter > buyerState.wageBudgetEurPerWeek) {
          return TransferNegotiationResult(
            accepted: false,
            message: '$buyerName не укладывается в зарплатный бюджет после обмена.',
          );
        }
        final incomingYears = PlayerTalks.preferredContractYears(data, incoming.id);
        final outgoingYears = PlayerTalks.preferredContractYears(data, offer.playerId);
        final record = _executeSwap(
          data: data,
          state: state,
          buyerClubId: state.clubId,
          sellerClubId: offer.fromClubId,
          playerToBuyerId: incoming.id,
          playerToSellerId: offer.playerId,
          cashFromBuyerEur: -demand,
          buyerWageEur: incomingWage,
          sellerWageEur: outgoingWage,
          buyerYears: incomingYears,
          sellerYears: outgoingYears,
          buyerRolePromise: offer.rolePromise,
          sellerRolePromise: 'first_team',
          dateIso: today,
        );
        final cashPhrase = demand > 0
            ? ' $buyerName доплатил ${formatEuroShort(demand)}.'
            : (demand < 0 ? ' Вы доплатили ${formatEuroShort(-demand)}.' : '');
        return TransferNegotiationResult(
          accepted: true,
          message: 'Обмен согласован: ${incoming.shortName} → ${_clubName(data, state.clubId)}, '
              '${player.shortName} → $buyerName.$cashPhrase',
          record: record,
        );
      }
      final int gap = maxWilling - currentCash;
      if (gap <= 0) {
        return TransferNegotiationResult(
          accepted: false,
          message: '$buyerName не готов обсуждать доплату больше ${formatEuroShort(currentCash)}.',
        );
      }
      final int rawNext = currentCash +
          max(10000, max((currentCash.abs() * 0.03).round(), (gap * 0.4).ceil()));
      int nextCash = min(maxWilling, rawNext);
      if (nextCash <= currentCash) nextCash = maxWilling;
      final updated = offer.copyWith(cashAdjustmentEur: nextCash);
      state.incomingOffers[index] = updated;
      _updateIncomingOfferInbox(data, state, updated);
      final direction = nextCash >= 0
          ? 'доплату ${formatEuroShort(nextCash)}'
          : 'вашу доплату ${formatEuroShort(-nextCash)}';
      return TransferNegotiationResult(
        accepted: false,
        countered: true,
        message: '$buyerName готов пересмотреть условия обмена: $direction.',
        nextCashAdjustmentEur: nextCash,
      );
    }

    final sellerRoster = _rosterPlayers(data, state, state.clubId);
    final group = player.positionGroup;
    if (sellerRoster.length <= minSquadSize ||
        sellerRoster.where((p) => p.positionGroup == group).length <= (groupMin[group] ?? 0)) {
      return const TransferNegotiationResult(
        accepted: false,
        message: 'Нельзя отпустить игрока: в составе останется слишком мало игроков на позиции.',
      );
    }

    if (offer.isLoan) {
      final requested = loanWageSharePct ?? offer.loanWageSharePct;
      if (requested < 20 || requested > 100) {
        return const TransferNegotiationResult(
          accepted: false,
          message: 'Доля зарплаты по аренде должна быть от 20% до 100%.',
        );
      }
      if (loansThisWindow(state, offer.fromClubId) >= maxAILoansPerClubPerWindow) {
        removeOffer();
        return const TransferNegotiationResult(
          accepted: false,
          message: 'Покупатель уже исчерпал лимит аренд в это окно.',
        );
      }
      final currentShare = offer.loanWageSharePct.clamp(20, 100);
      final room = max(0, buyerState.wageBudgetEurPerWeek - wageBill(state, offer.fromClubId));
      final affordable = ps.weeklyWageEur <= 0
          ? 100
          : ((room * 100) ~/ ps.weeklyWageEur).clamp(0, 100);
      final ceiling = max(currentShare, affordable).clamp(0, 100);
      if (requested <= ceiling) {
        final shareWage = (ps.weeklyWageEur * requested / 100).round();
        if (wageBill(state, offer.fromClubId) + shareWage > buyerState.wageBudgetEurPerWeek) {
          removeOffer();
          return const TransferNegotiationResult(
            accepted: false,
            message: 'Покупатель не укладывается в зарплатный бюджет по аренде.',
          );
        }
        final record = _executeTransfer(
          data: data,
          state: state,
          playerId: offer.playerId,
          fromClubId: state.clubId,
          toClubId: offer.fromClubId,
          feeEur: 0,
          wageEur: ps.weeklyWageEur,
          years: 0,
          isLoan: true,
          loanWageSharePct: requested,
          rolePromise: offer.rolePromise,
          dateIso: today,
        );
        state.addArticle(
          category: 'transfer',
          headline: 'Игрок отдан в аренду: ${player.shortName} → $buyerName',
          body: 'Аренда до конца сезона. Доля зарплаты покупателя: $requested%.',
          relatedClubIds: [state.clubId, offer.fromClubId],
          relatedPlayerIds: [offer.playerId],
          transferFeeEur: 0,
        );
        return TransferNegotiationResult(
          accepted: true,
          message: '${player.shortName} отправлен в аренду в $buyerName. '
              'Доля зарплаты покупателя — $requested%.',
          record: record,
        );
      }
      if (ceiling <= currentShare) {
        return TransferNegotiationResult(
          accepted: false,
          message: '$buyerName не готов платить большую долю зарплаты по аренде.',
        );
      }
      final gap = ceiling - currentShare;
      final step = max(5, (gap * 0.5).ceil());
      var nextShare = min(ceiling, ((currentShare + step + 4) ~/ 5) * 5);
      if (nextShare <= currentShare) nextShare = ceiling;
      final updated = offer.copyWith(loanWageSharePct: nextShare);
      state.incomingOffers[index] = updated;
      _updateIncomingOfferInbox(data, state, updated);
      return TransferNegotiationResult(
        accepted: false,
        countered: true,
        message: '$buyerName готов увеличить долю зарплаты до $nextShare%.',
        nextLoanWageSharePct: nextShare,
      );
    }

    final requestedFee = feeEur ?? offer.feeEur;
    if (requestedFee < 0) {
      return const TransferNegotiationResult(accepted: false, message: 'Сумма не может быть отрицательной.');
    }
    final outstanding = outstandingInstallmentsEur(state, offer.fromClubId);
    if (buyerState.transferBudgetEur < offer.feeEur + outstanding) {
      removeOffer();
      return const TransferNegotiationResult(
        accepted: false,
        message: 'У покупателя недостаточно трансферного бюджета.',
      );
    }
    if (wageBill(state, offer.fromClubId) + offer.wageEur > buyerState.wageBudgetEurPerWeek) {
      removeOffer();
      return const TransferNegotiationResult(
        accepted: false,
        message: 'Покупатель не укладывается в зарплатный бюджет.',
      );
    }
    final asking = askingPrice(data, state, offer.playerId);
    final availableBudget = max(0, buyerState.transferBudgetEur - outstanding);
    final ceiling = max(offer.feeEur, min(availableBudget, max(offer.feeEur, (asking * 1.15).round())));
    if (requestedFee <= ceiling) {
      final record = _executeTransfer(
        data: data,
        state: state,
        playerId: offer.playerId,
        fromClubId: state.clubId,
        toClubId: offer.fromClubId,
        feeEur: requestedFee,
        wageEur: offer.wageEur,
        years: offer.years,
        isLoan: false,
        loanWageSharePct: 50,
        rolePromise: offer.rolePromise,
        dateIso: today,
        installmentYears: offer.installmentYears,
        sellOnPercent: offer.sellOnPercent,
        signingBonusEur: offer.signingBonusEur,
      );
      state.addArticle(
        category: 'transfer',
        headline: 'Игрок продан: ${player.shortName} → $buyerName',
        body: 'Сумма сделки — ${formatEuroShort(requestedFee)}. Средства зачислены в трансферный бюджет.',
        relatedClubIds: [state.clubId, offer.fromClubId],
        relatedPlayerIds: [offer.playerId],
        transferFeeEur: requestedFee,
      );
      return TransferNegotiationResult(
        accepted: true,
        message: '${player.shortName} продан в $buyerName за ${formatEuroShort(requestedFee)}.',
        askingPriceEur: asking,
        record: record,
      );
    }
    final gap = ceiling - offer.feeEur;
    if (gap <= 0) {
      return TransferNegotiationResult(
        accepted: false,
        message: '$buyerName не готов платить больше ${formatEuroShort(offer.feeEur)}.',
      );
    }
    final int rawNext = offer.feeEur +
        max(10000, max((offer.feeEur * 0.03).round(), (gap * 0.4).ceil()));
    int nextFee = min(ceiling, _roundOfferFeeUp(rawNext));
    if (nextFee <= offer.feeEur) nextFee = ceiling;
    if (nextFee <= offer.feeEur) nextFee = ceiling;
    final updated = offer.copyWith(feeEur: nextFee);
    state.incomingOffers[index] = updated;
    _updateIncomingOfferInbox(data, state, updated);
    return TransferNegotiationResult(
      accepted: false,
      countered: true,
      message: '$buyerName готов поднять предложение до ${formatEuroShort(nextFee)}.',
      askingPriceEur: asking,
      nextFeeEur: nextFee,
    );
  }

  /// Ежедневная активность ИИ: предложения по игрокам пользователя и трансферы клубов.
  static void processDailyAI(GameData data, CareerState state) {
    final todayIso = isoDate(state.date);
    final window = TransferCalendar.windowFor(state.date);
    if (window == TransferWindow.closed) {
      state.incomingOffers.clear();
      state.syncTransferOfferInbox();
      return;
    }
    state.incomingOffers.removeWhere((offer) => offer.expiresDate.compareTo(todayIso) < 0);
    state.syncTransferOfferInbox();
    final rng = Random(stableHash('transfers|${state.season}|$todayIso|${state.careerSeed}'));
    final windowStart = TransferCalendar.windowStart(state.date)!;
    final dayIndex = DateTime(state.date.year, state.date.month, state.date.day)
        .difference(DateTime(windowStart.year, windowStart.month, windowStart.day))
        .inDays;
    // Клубы работают на рынке каждый день окна (четверть клубов в день по
    // скользящему расписанию) — без «раз в 15 дней» и с пересборкой контекста.
    var ctx = _MarketContext.build(data, state);
    final movedToday = <String>{};
    final movedThisWindow = _playersMovedThisWindow(state);
    _generateIncomingOffers(data, state, rng, todayIso, ctx);

    var aiTransfersToday = 0;
    var aiRumorsToday = 0;
    final clubs = data.clubs;
    // Старт обхода сдвигается каждый день: при фиксированном порядке клубы
    // в конце списка (поздние лиги) почти никогда не успевали к дневному
    // лимиту сделок, и их нужды (например, третий вратарь) не закрывались.
    final startOffset = clubs.isEmpty ? 0 : (dayIndex * 13) % clubs.length;
    for (var step = 0; step < clubs.length; step++) {
      final i = (startOffset + step) % clubs.length;
      if (((i + dayIndex) % 4) != 0) continue;
      if (aiTransfersToday >= 12) break;
      final club = clubs[i];
      if (club.id == state.clubId) continue; // клубом пользователя управляет только игрок
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      final signings = signingsThisWindow(data, state, club.id);
      var totalSignings = signings.values.fold<int>(0, (sum, value) => sum + value);
      if (totalSignings >= maxSigningsPerWindowAI) continue;
      final clubState = state.clubState(club.id);
      if (clubState == null) continue;

      _maybeReleaseSurplus(data, state, club.id, rng, ctx);

      // Финансовые трудности: если клуб ушёл в минус или ведомость заметно
      // превышает бюджет, он выставляет на трансфер самого высокооплачиваемого
      // из не незаменимых игроков.
      final overWages = clubState.wageBudgetEurPerWeek > 0 &&
          ctx.wageBill(club.id) > clubState.wageBudgetEurPerWeek;
      if (clubState.balanceEur < 0 || overWages) {
        _listForFinancialReasons(data, state, club, ctx, todayIso);
      }

      final needs = ctx.needs(club.id);
      if (needs.isEmpty) continue;
      // Пробуем до двух приоритетных нужд, пока одна не закроется сделкой:
      // если по первой рынок не дал варианта, клуб не простаивает весь день.
      for (final need in needs.take(2)) {
        if (aiTransfersToday >= 12) break;
        if (totalSignings >= maxSigningsPerWindowAI) break;
        if ((signings[need.slot] ?? 0) >= maxPerSlotPerWindow) continue;
        if (squadSize(state, club.id) >= maxSquadSize) {
          if (need.slot != 'GK') break;
          // Клубу с двумя вратарями нужно освободить место под третьего даже
          // при полной заявке, иначе вратарский рынок снова замрёт.
          if (!_maybeReleaseSurplus(data, state, club.id, rng, ctx, force: true)) break;
          ctx = _MarketContext.build(data, state);
        }
        final candidate = _findAICandidate(
          data,
          state,
          club,
          need,
          rng,
          ctx,
          movedToday,
          movedThisWindow,
        );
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
        // При аренде клуб платит долю от текущей зарплаты игрока (так её
        // считает wageBill/_executeTransfer), а не от запрошенной зарплаты.
        final playerPs = state.playerState(candidate.playerId);
        final loanShareWage = ((playerPs?.weeklyWageEur ?? candidate.wageEur) * 50 / 100).round();
        final loanFee = _loanFeeEur(playerPs?.marketValueEur ?? 0);
        final loanWageFits =
            clubState.wageBudgetEurPerWeek > 0 && ctx.wageBill(club.id) + loanShareWage <= clubState.wageBudgetEurPerWeek;
        final useLoan = loanCandidate &&
            loanWageFits &&
            loansThisWindow(state, club.id) < maxAILoansPerClubPerWindow &&
            loanFee <= clubState.transferBudgetEur;
        // Живая проверка зарплатного бюджета: рыночный запрос игрока мог
        // вырасти после пересборки снимка рынка, и клуб не должен выходить
        // за ведомость.
        final addedWage = useLoan ? loanShareWage : candidate.wageEur;
        if (clubState.wageBudgetEurPerWeek > 0 &&
            ctx.wageBill(club.id) + addedWage > clubState.wageBudgetEurPerWeek) {
          continue;
        }
        // Слух появляется ДО сделки — из реального интереса клуба к игроку.
        if (aiRumorsToday < 2 &&
            _maybePublishRumor(
              data: data,
              state: state,
              candidate: candidate,
              buyerClub: club,
              isLoan: useLoan,
              todayIso: todayIso,
              rng: rng,
            )) {
          aiRumorsToday++;
        }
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
          loanFeeEur: loanFee,
        );
        signings[need.slot] = (signings[need.slot] ?? 0) + 1;
        totalSignings++;
        aiTransfersToday++;
        movedToday.add(candidate.playerId);
        movedThisWindow.add(candidate.playerId);
        // Рынок изменился после сделки — пересобираем снимок, чтобы не
        // совершать следующие сделки дня по устаревшим составам и бюджетам.
        ctx = _MarketContext.build(data, state);
        break;
      }
    }

    // Редкие обмены между клубами ИИ: не чаще одного за окно во всём мире
    // и только в отдельные дни, чтобы таких сделок было немного.
    if (swapsThisWindow(state) < maxAISwapsPerWindow &&
        (dayIndex == 7 || dayIndex == 15 || dayIndex == 23) &&
        rng.nextDouble() < 0.65) {
      _tryAISwap(data, state, rng, todayIso, ctx, movedToday, movedThisWindow);
    }
  }

  static void _generateIncomingOffers(
    GameData data,
    CareerState state,
    Random rng,
    String todayIso,
    _MarketContext ctx,
  ) {
    if (state.clubId.isEmpty) return;
    final userClubId = state.clubId;
    final activeOffers = state.incomingOffers
        .where((offer) => offer.expiresDate.compareTo(todayIso) >= 0)
        .length;
    if (activeOffers >= maxActiveIncomingOffers) return;

    final targetMap = <String, _IncomingTarget>{};
    for (final id in state.transferListed) {
      targetMap[id] = _IncomingTarget(
        playerId: id,
        isLoan: false,
        priority: 3,
        chance: 0.75,
      );
    }
    for (final id in state.loanListed) {
      targetMap.putIfAbsent(
        id,
        () => _IncomingTarget(
          playerId: id,
          isLoan: true,
          priority: 3,
          chance: 0.75,
        ),
      );
    }

    // Недовольные игроки и игроки с истекающим контрактом привлекают внимание
    // рынка, даже если не выставлены на трансфер вручную.
    final contractCutoff = isoDate(state.date.add(const Duration(days: 180)));
    final userTeamLevel = ctx.teamLevel(userClubId);
    final proactive = <Player>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != userClubId || ps.loanParentClubId != null) continue;
      final player = data.playerById(entry.key);
      if (player == null) continue;
      if (targetMap.containsKey(entry.key)) continue;
      if (ps.morale < 45 || ps.contractUntil.compareTo(contractCutoff) <= 0) {
        targetMap[entry.key] = _IncomingTarget(
          playerId: entry.key,
          isLoan: false,
          priority: 2,
          chance: 0.4,
        );
        continue;
      }
      if (hasMovedThisWindow(state, entry.key)) continue;
      if (!ctx.canSell(userClubId, entry.key)) continue;
      // Свежих новичков пользователя ИИ не выдёргивает сам: только по
      // инициативе пользователя (трансфер/аренда-лист) или при недовольстве.
      if (!ctx.completedMinimumStay(entry.key)) continue;
      final corePlayer = player.overall >= max(52.0, userTeamLevel - 4);
      final prospect = player.age <= 23 &&
          player.potential >= userTeamLevel &&
          player.potential - player.overall >= 3;
      if (!corePlayer && !prospect) continue;
      proactive.add(player);
    }

    // Клубы сами интересуются сильными игроками и перспективной молодёжью:
    // это не спамит каждый день, но за окно такие запросы регулярно приходят.
    proactive.sort((a, b) {
      double value(Player p) =>
          p.overall +
          (p.age <= 23 ? (p.potential - p.overall) * 0.4 + 2 : 0) -
          (p.age >= 33 ? 4 : 0);
      final byValue = value(b).compareTo(value(a));
      return byValue != 0 ? byValue : a.id.compareTo(b.id);
    });
    for (final player in proactive.take(16)) {
      final ps = state.playerState(player.id);
      final isLoan = player.age <= 22 &&
          (ps?.appearances ?? 0) < 5 &&
          player.potential - player.overall >= 4;
      targetMap[player.id] = _IncomingTarget(
        playerId: player.id,
        isLoan: isLoan,
        priority: 1,
        chance: isLoan ? 0.08 : 0.06,
      );
    }
    if (targetMap.isEmpty) return;

    // Сначала обрабатываем выставленных/недовольных, внутри группы порядок
    // случайный, чтобы шансы были у разных игроков.
    final orderedTargets = <_IncomingTarget>[];
    for (final priority in const [3, 2, 1]) {
      final group = targetMap.values
          .where((target) => target.priority == priority)
          .toList()
        ..shuffle(rng);
      orderedTargets.addAll(group);
    }

    var offersToday = 0;
    for (final target in orderedTargets) {
      if (offersToday >= maxIncomingOffersPerDay) break;
      final active = state.incomingOffers
          .where((offer) => offer.expiresDate.compareTo(todayIso) >= 0)
          .length;
      if (active >= maxActiveIncomingOffers) break;
      final playerId = target.playerId;
      final player = data.playerById(playerId);
      final ps = state.playerState(playerId);
      if (player == null || ps == null || ps.clubId != userClubId || ps.loanParentClubId != null) {
        continue;
      }
      if (hasMovedThisWindow(state, playerId)) continue;
      if (!ctx.canSell(userClubId, playerId)) continue;
      if (state.incomingOffers.any(
        (offer) => offer.playerId == playerId && offer.expiresDate.compareTo(todayIso) >= 0,
      )) {
        continue;
      }
      final attemptsByClub = _offerAttemptsByClub(state, playerId, state.date);
      // Если клуб уже делал предложение и пауза истекла, вероятность повторного
      // захода повышается: иначе «улучшенное предложение после паузы» зависело
      // бы от редкого совпадения случайных бросков.
      var chance = target.chance;
      if (attemptsByClub.isNotEmpty) {
        final eligibleRepeat = attemptsByClub.values.any((list) {
          if (list.isEmpty || list.length >= maxOfferAttemptsPerClubPlayer) return false;
          final latest = list.reduce((a, b) => a.date.compareTo(b.date) >= 0 ? a : b);
          if (latest.isSwap) return false;
          return state.date.difference(parseIsoDate(latest.date)).inDays >= offerRetryCooldownDays;
        });
        if (eligibleRepeat) chance = max(chance, 0.35);
      }
      if (rng.nextDouble() >= chance) continue;

      final baseFee = ctx.askingPrice(playerId);
      _AICandidate? best;
      var bestScore = -1e9;
      var bestIsLoan = target.isLoan;
      var bestLoanShare = 50;
      var bestAttemptCount = 0;

      for (final club in data.clubs) {
        if (club.id == userClubId) continue;
        if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
        if (ctx.squadSize(club.id) >= maxSquadSize) continue;
        final clubState = state.clubState(club.id);
        if (clubState == null) continue;

        final previousAttempts = attemptsByClub[club.id] ?? const <TransferOfferAttempt>[];
        var isLoan = target.isLoan;
        var loanShare = 50;
        var fee = baseFee;
        if (previousAttempts.isNotEmpty) {
          if (previousAttempts.length >= maxOfferAttemptsPerClubPlayer) continue;
          final latest = previousAttempts.reduce(
            (a, b) => a.date.compareTo(b.date) >= 0 ? a : b,
          );
          final daysSince = state.date.difference(parseIsoDate(latest.date)).inDays;
          if (daysSince < offerRetryCooldownDays) continue;
          if (latest.isSwap) continue;
          if (latest.isLoan) {
            isLoan = true;
            loanShare = min(90, latest.loanWageSharePct + 15);
            if (loanShare <= latest.loanWageSharePct) continue;
          } else {
            isLoan = false;
            var raised = _roundOfferFeeUp((latest.feeEur * 1.15).ceil());
            if (raised <= latest.feeEur) raised = _roundOfferFeeUp(latest.feeEur + 1);
            fee = max(baseFee, raised);
            if (fee <= latest.feeEur) continue;
          }
        }
        if (!isLoan && fee <= 0) continue;

        final fitScore = _incomingOfferFitScore(player, club, ctx, isLoan: isLoan);
        if (fitScore <= 0) continue;

        final shareWage = (ps.weeklyWageEur * loanShare / 100).round();
        final demandWage = isLoan ? ps.weeklyWageEur : wageDemand(data, state, playerId, club.id);
        if (isLoan) {
          if (ctx.wageBill(club.id) + shareWage > clubState.wageBudgetEurPerWeek) continue;
          if (loansThisWindow(state, club.id) >= maxAILoansPerClubPerWindow) continue;
        } else {
          final outstanding = outstandingInstallmentsEur(state, club.id);
          if (fee + outstanding > clubState.transferBudgetEur) continue;
          if (fee > max(0, clubState.balanceEur)) continue;
          if (ctx.wageBill(club.id) + demandWage > clubState.wageBudgetEurPerWeek) continue;
        }

        final teamLevel = ctx.teamLevel(club.id);
        final role = isLoan
            ? 'first_team'
            : (player.overall >= teamLevel - 1
                ? 'key_player'
                : (player.overall >= teamLevel - 5 ? 'first_team' : 'rotation'));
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
          loanWageSharePct: loanShare,
          rivalsCount: rivalsCount,
          demandWageEur: demandWage,
          leagueStrengthOf: ctx.leagueStrengthOf,
        );
        if (!evaluation.accepted) continue;

        final score =
            fitScore + club.reputation * 0.04 + (clubState.transferBudgetEur - fee) / 60000000.0;
        if (score > bestScore) {
          bestScore = score;
          best = _AICandidate(
            playerId: playerId,
            fromClubId: userClubId,
            toClubId: club.id,
            feeEur: fee,
            wageEur: demandWage,
            years: years,
            rolePromise: role,
            needScore: fitScore,
          );
          bestIsLoan = isLoan;
          bestLoanShare = loanShare;
          bestAttemptCount = previousAttempts.length;
        }
      }
      if (best == null) continue;

      final listedForTransfer = state.transferListed.contains(playerId);
      final bestAttempts = attemptsByClub[best.toClubId] ?? const <TransferOfferAttempt>[];
      if (!bestIsLoan &&
          !listedForTransfer &&
          !state.loanListed.contains(playerId) &&
          bestAttempts.isEmpty &&
          swapsThisWindow(state) < maxAISwapsPerWindow &&
          rng.nextDouble() < 0.22) {
        final swapOffer = _buildIncomingSwapOffer(
          data: data,
          state: state,
          rng: rng,
          todayIso: todayIso,
          ctx: ctx,
          player: player,
          buyerClubId: best.toClubId,
        );
        if (swapOffer != null) {
          final incoming = data.playerById(swapOffer.incomingPlayerId!);
          state.incomingOffers.add(swapOffer);
          state.recordTransferOfferAttempt(TransferOfferAttempt(
            id: swapOffer.id,
            playerId: playerId,
            clubId: best.toClubId,
            date: todayIso,
            feeEur: 0,
            isLoan: false,
            cashAdjustmentEur: swapOffer.cashAdjustmentEur,
            incomingPlayerId: swapOffer.incomingPlayerId,
          ));
          final cashNote = swapOffer.cashAdjustmentEur > 0
              ? ' и доплату ${formatEuroShort(swapOffer.cashAdjustmentEur)}'
              : (swapOffer.cashAdjustmentEur < 0
                  ? ' (с вашей доплатой ${formatEuroShort(-swapOffer.cashAdjustmentEur)})'
                  : '');
          state.addArticle(
            category: 'transfer',
            headline: 'Обмен: ${_clubName(data, best.toClubId)} хочет получить ${player.shortName}',
            body: '${_clubName(data, best.toClubId)} предлагает ${incoming?.shortName ?? 'игрока'} в обмен на ${player.shortName}$cashNote. '
                'Предложение действует 7 дней. Ответить можно на экране «Трансферы».',
            relatedClubIds: [state.clubId, best.toClubId],
            relatedPlayerIds: [
              player.id,
              if (swapOffer.incomingPlayerId != null) swapOffer.incomingPlayerId!,
            ],
            transferFeeEur: swapOffer.cashAdjustmentEur.abs(),
          );
          _addIncomingOfferInbox(data, state, swapOffer);
          offersToday++;
          continue;
        }
      }

      final offer = TransferOffer(
        id: 'offer:${state.nextTransferId++}',
        playerId: playerId,
        fromClubId: best.toClubId,
        toClubId: state.clubId,
        feeEur: best.feeEur,
        wageEur: best.wageEur,
        years: best.years,
        rolePromise: best.rolePromise,
        isLoan: bestIsLoan,
        loanWageSharePct: bestLoanShare,
        createdDate: todayIso,
        expiresDate: isoDate(state.date.add(const Duration(days: 7))),
      );
      state.incomingOffers.add(offer);
      state.recordTransferOfferAttempt(TransferOfferAttempt(
        id: offer.id,
        playerId: playerId,
        clubId: best.toClubId,
        date: todayIso,
        feeEur: offer.feeEur,
        isLoan: offer.isLoan,
        loanWageSharePct: offer.loanWageSharePct,
      ));
      final improvedNote = bestAttemptCount > 0
          ? ' Это улучшенное предложение после предыдущих переговоров.'
          : '';
      state.addArticle(
        category: 'transfer',
        headline: 'Предложение по игроку: ${player.shortName}',
        body: '${_clubName(data, best.toClubId)} ${bestIsLoan ? 'хочет взять игрока в аренду' : 'предлагает ${formatEuroShort(best.feeEur)}'}.$improvedNote '
            'Предложение действует 7 дней. Ответить можно на экране «Трансферы».',
        relatedClubIds: [state.clubId, best.toClubId],
        relatedPlayerIds: [player.id],
        transferFeeEur: bestIsLoan ? 0 : best.feeEur,
      );
      _addIncomingOfferInbox(data, state, offer);
      offersToday++;
    }
  }

  static Map<String, List<TransferOfferAttempt>> _offerAttemptsByClub(
    CareerState state,
    String playerId,
    DateTime currentDate,
  ) {
    final result = <String, List<TransferOfferAttempt>>{};
    final currentWindow = TransferCalendar.windowFor(currentDate);
    if (currentWindow == TransferWindow.closed) return result;
    for (final attempt in state.transferOfferAttempts) {
      if (attempt.playerId != playerId) continue;
      final date = parseIsoDate(attempt.date);
      if (date.year != currentDate.year) continue;
      if (TransferCalendar.windowFor(date) != currentWindow) continue;
      result.putIfAbsent(attempt.clubId, () => <TransferOfferAttempt>[]).add(attempt);
    }
    return result;
  }

  /// Насколько клубу ИИ интересен игрок пользователя: нужда в позиции,
  /// явное усиление слота или аренда молодого игрока с потенциалом.
  static double _incomingOfferFitScore(
    Player player,
    Club club,
    _MarketContext ctx, {
    required bool isLoan,
  }) {
    final roster = ctx.roster(club.id);
    if (roster.isEmpty) return 0;
    final level = ctx.teamLevel(club.id);
    if (player.overall < level - 9 || player.overall > level + 8) return 0;
    final slot = _slotOf(player);
    var count = 0;
    var topOverall = 0;
    for (final candidate in roster) {
      if (_slotOf(candidate) != slot) continue;
      if (count == 0) topOverall = candidate.overall;
      count++;
    }
    final targetCount = targetsForFormation(club.preferredFormation)[slot] ?? slotTargets[slot] ?? 2;
    final depthNeed = max(0, targetCount - count);
    final upgrade = count == 0 || player.overall >= topOverall + (isLoan ? 0 : 1);
    final loanDepth = isLoan && count < targetCount + 1;
    final prospect = isLoan && player.age <= 23 && player.potential >= level;
    if (!upgrade && !loanDepth && !prospect) return 0;
    if (!isLoan && !upgrade && depthNeed <= 0) return 0;
    return 1.0 +
        max(0, player.overall - topOverall) * 0.35 +
        depthNeed * 1.0 +
        (player.overall >= level - 1 ? 0.8 : 0.0) +
        (isLoan ? 0.5 : 0.0);
  }

  static int _roundOfferFeeUp(int value) {
    final step = value >= 20000000
        ? 1000000
        : (value >= 5000000 ? 500000 : (value >= 1000000 ? 100000 : 10000));
    return ((value + step - 1) ~/ step) * step;
  }

  static TransferOffer? _buildIncomingSwapOffer({
    required GameData data,
    required CareerState state,
    required Random rng,
    required String todayIso,
    required _MarketContext ctx,
    required Player player,
    required String buyerClubId,
  }) {
    if (state.incomingOffers.any((offer) => offer.isSwap)) return null;
    final buyerState = state.clubState(buyerClubId);
    final userState = state.clubState(state.clubId);
    if (buyerState == null || userState == null) return null;
    final userPs = state.playerState(player.id);
    if (userPs == null) return null;
    final userValue = ctx.askingPrice(player.id);
    if (userValue <= 0) return null;
    final candidates = ctx
        .roster(buyerClubId)
        .where((candidate) {
          if (candidate.id == player.id) return false;
          if (candidate.age < 20 || candidate.age > 31) return false;
          if (hasMovedThisWindow(state, candidate.id)) return false;
          if (!ctx.completedMinimumStay(candidate.id)) return false;
          final ps = state.playerState(candidate.id);
          return ps != null && ps.clubId == buyerClubId && ps.loanParentClubId == null;
        })
        .toList()
      ..sort((a, b) {
        final diffA = (ctx.askingPrice(a.id) - userValue).abs();
        final diffB = (ctx.askingPrice(b.id) - userValue).abs();
        return diffA.compareTo(diffB);
      });
    for (final candidate in candidates.take(8)) {
      if (!_swapKeepsSquadValid(
        data,
        state,
        clubId: buyerClubId,
        outPlayerId: candidate.id,
        inPlayer: player,
      )) {
        continue;
      }
      if (!_swapKeepsSquadValid(
        data,
        state,
        clubId: state.clubId,
        outPlayerId: player.id,
        inPlayer: candidate,
      )) {
        continue;
      }
      final candidatePs = state.playerState(candidate.id)!;
      final incomingWage = wageDemand(data, state, candidate.id, state.clubId);
      final incomingYears = PlayerTalks.preferredContractYears(data, candidate.id);
      final userWageAfter = wageBill(state, state.clubId) - userPs.weeklyWageEur + incomingWage;
      if (userWageAfter > userState.wageBudgetEurPerWeek) continue;
      final outgoingWage = wageDemand(data, state, player.id, buyerClubId);
      final outgoingYears = PlayerTalks.preferredContractYears(data, player.id);
      final aiWageAfter = wageBill(state, buyerClubId) - candidatePs.weeklyWageEur + outgoingWage;
      if (aiWageAfter > buyerState.wageBudgetEurPerWeek) continue;
      final incomingValue = ctx.askingPrice(candidate.id);
      final cashToUser = userValue - incomingValue;
      if (cashToUser > 0 && cashToUser > buyerState.transferBudgetEur) continue;
      if (cashToUser < 0 && -cashToUser > userState.transferBudgetEur) continue;
      final incomingOk = _evaluatePlayerMove(
        data: data,
        state: state,
        playerId: candidate.id,
        buyingClubId: state.clubId,
        offeredWageEur: incomingWage,
        years: incomingYears,
        rolePromise: 'first_team',
        isLoan: false,
        loanWageSharePct: 50,
      );
      if (!incomingOk.accepted) continue;
      final outgoingOk = _evaluatePlayerMove(
        data: data,
        state: state,
        playerId: player.id,
        buyingClubId: buyerClubId,
        offeredWageEur: outgoingWage,
        years: outgoingYears,
        rolePromise: 'first_team',
        isLoan: false,
        loanWageSharePct: 50,
      );
      if (!outgoingOk.accepted) continue;
      return TransferOffer(
        id: 'offer:${state.nextTransferId++}',
        playerId: player.id,
        fromClubId: buyerClubId,
        toClubId: state.clubId,
        feeEur: 0,
        wageEur: incomingWage,
        years: incomingYears,
        rolePromise: 'first_team',
        isLoan: false,
        loanWageSharePct: 50,
        createdDate: todayIso,
        expiresDate: isoDate(state.date.add(const Duration(days: 7))),
        incomingPlayerId: candidate.id,
        cashAdjustmentEur: cashToUser,
      );
    }
    return null;
  }

  static bool _tryAISwap(
    GameData data,
    CareerState state,
    Random rng,
    String todayIso,
    _MarketContext ctx,
    Set<String> movedToday,
    Set<String> movedThisWindow,
  ) {
    final clubs = data.clubs.where((club) => club.id != state.clubId).toList(growable: false);
    if (clubs.length < 2) return false;
    final start = rng.nextInt(clubs.length);
    final attempts = min(clubs.length, 80);
    for (var i = 0; i < attempts; i++) {
      final buyer = clubs[(start + i) % clubs.length];
      final buyerState = state.clubState(buyer.id);
      if (buyerState == null) continue;
      final buyerSigningsMap = signingsThisWindow(data, state, buyer.id);
      final buyerSignings = buyerSigningsMap.values.fold<int>(0, (sum, value) => sum + value);
      if (buyerSignings >= maxSigningsPerWindowAI) continue;
      final buyerNeeds = ctx.needs(buyer.id);
      if (buyerNeeds.isEmpty) continue;
      final buyerLevel = ctx.teamLevel(buyer.id);
      final buyerRoster = ctx.roster(buyer.id);
      for (final need in buyerNeeds.take(1)) {
        if ((buyerSigningsMap[need.slot] ?? 0) >= maxPerSlotPerWindow) continue;
        final allInSlot = ctx.slotCandidates[need.slot] ?? const <Player>[];
        final pool = [
          for (final p in allInSlot)
            if (p.age >= 21 &&
                p.age <= 31 &&
                p.overall >= max(50, buyerLevel - 6) &&
                p.overall <= buyerLevel + 5)
              p,
        ];
        for (final target in pool.take(80)) {
          if (movedToday.contains(target.id) || movedThisWindow.contains(target.id)) continue;
          final targetPs = state.playerState(target.id);
          if (targetPs == null || targetPs.clubId == null || targetPs.loanParentClubId != null) continue;
          final sellerId = targetPs.clubId!;
          if (sellerId == buyer.id || sellerId == state.clubId) continue;
          if (!ctx.completedMinimumStay(target.id)) continue;
          final seller = data.clubById(sellerId);
          final sellerState = state.clubState(sellerId);
          if (seller == null || sellerState == null) continue;
          if (seller.reputation > buyer.reputation + 10) continue;
          final sellerSigningsMap = signingsThisWindow(data, state, sellerId);
          final sellerSignings = sellerSigningsMap.values.fold<int>(0, (sum, value) => sum + value);
          if (sellerSignings >= maxSigningsPerWindowAI) continue;
          final sellerNeeds = ctx.needs(sellerId);
          if (sellerNeeds.isEmpty) continue;
          final targetAsking = ctx.askingPrice(target.id);
          if (targetAsking <= 0) continue;
          for (final out in buyerRoster) {
            if (out.id == target.id ||
                movedToday.contains(out.id) ||
                movedThisWindow.contains(out.id)) {
              continue;
            }
            if (out.age < 20 || out.age > 32) continue;
            final outPs = state.playerState(out.id);
            if (outPs == null || outPs.clubId != buyer.id || outPs.loanParentClubId != null) continue;
            if (!ctx.completedMinimumStay(out.id)) continue;
            final outSlot = _slotOf(out);
            if ((sellerSigningsMap[outSlot] ?? 0) >= maxPerSlotPerWindow) continue;
            if (!sellerNeeds.any((sellerNeed) => sellerNeed.slot == outSlot)) continue;
            final outAsking = ctx.askingPrice(out.id);
            if (outAsking <= 0) continue;
            if (max(targetAsking, outAsking) > min(targetAsking, outAsking) * 2.5) continue;
            final cashFromBuyer = targetAsking - outAsking;
            if (cashFromBuyer > 0 && cashFromBuyer > buyerState.transferBudgetEur) continue;
            if (cashFromBuyer < 0 && -cashFromBuyer > sellerState.transferBudgetEur) continue;
            if (!_swapKeepsSquadValid(
              data,
              state,
              clubId: buyer.id,
              outPlayerId: out.id,
              inPlayer: target,
            )) {
              continue;
            }
            if (!_swapKeepsSquadValid(
              data,
              state,
              clubId: sellerId,
              outPlayerId: target.id,
              inPlayer: out,
            )) {
              continue;
            }
            final buyerWage = wageDemand(data, state, target.id, buyer.id);
            final sellerWage = wageDemand(data, state, out.id, sellerId);
            final buyerWageAfter = ctx.wageBill(buyer.id) - outPs.weeklyWageEur + buyerWage;
            final sellerWageAfter = ctx.wageBill(sellerId) - targetPs.weeklyWageEur + sellerWage;
            if (buyerWageAfter > buyerState.wageBudgetEurPerWeek ||
                sellerWageAfter > sellerState.wageBudgetEurPerWeek) {
              continue;
            }
            final buyerRole = target.overall >= ctx.teamLevel(buyer.id) - 1 ? 'key_player' : 'first_team';
            final sellerRole = out.overall >= ctx.teamLevel(sellerId) - 1 ? 'key_player' : 'first_team';
            final targetYears = PlayerTalks.preferredContractYears(data, target.id);
            final outYears = PlayerTalks.preferredContractYears(data, out.id);
            final targetMove = _evaluatePlayerMove(
              data: data,
              state: state,
              playerId: target.id,
              buyingClubId: buyer.id,
              offeredWageEur: buyerWage,
              years: targetYears,
              rolePromise: buyerRole,
              isLoan: false,
              loanWageSharePct: 50,
            );
            if (!targetMove.accepted) continue;
            final outMove = _evaluatePlayerMove(
              data: data,
              state: state,
              playerId: out.id,
              buyingClubId: sellerId,
              offeredWageEur: sellerWage,
              years: outYears,
              rolePromise: sellerRole,
              isLoan: false,
              loanWageSharePct: 50,
            );
            if (!outMove.accepted) continue;
            _executeSwap(
              data: data,
              state: state,
              buyerClubId: buyer.id,
              sellerClubId: sellerId,
              playerToBuyerId: target.id,
              playerToSellerId: out.id,
              cashFromBuyerEur: cashFromBuyer,
              buyerWageEur: buyerWage,
              sellerWageEur: sellerWage,
              buyerYears: targetYears,
              sellerYears: outYears,
              buyerRolePromise: buyerRole,
              sellerRolePromise: sellerRole,
              dateIso: todayIso,
            );
            movedToday.add(target.id);
            movedToday.add(out.id);
            movedThisWindow.add(target.id);
            movedThisWindow.add(out.id);
            return true;
          }
        }
      }
    }
    return false;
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
    final formation = data.clubById(clubId)?.preferredFormation ?? '4-3-3';
    final targets = targetsForFormation(formation);
    // Схема клуба определяет, какие позиции вообще нужны: клубу с 4-4-2 не
    // нужен атакующий полузащитник, а с 3-5-2 — четыре чистых вингера.
    for (final entry in targets.entries) {
      final slot = entry.key;
      final targetCount = entry.value;
      final inSlot = sortedRoster.where((p) => _slotOf(p) == slot).toList();
      final count = inSlot.length;
      if (count > targetCount + 1) continue;
      // Вратарей в клубе должно быть не меньше трёх: при двух голкиперах
      // клуб обязан искать третьего, даже если оба основных достаточно сильны.
      // Иначе рынок вратарей замерзает: такой клуб не может ни продать, ни купить.
      if (slot == 'GK' && count >= targetCount) continue;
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
      final score = max(
        depthNeed + qualityNeed + ageNeed,
        slot == 'GK' && count < targetCount ? 6.0 : 0.0,
      );
      final needThreshold = slot == 'GK' ? 2.0 : 2.5;
      if (score >= needThreshold) needs.add(_Need(slot, score));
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
    Set<String> movedThisWindow,
  ) {
    final clubState = state.clubState(club.id);
    if (clubState == null) return null;
    final teamLevel = ctx.teamLevel(club.id);
    final currentWageBill = ctx.wageBill(club.id);
    final candidates = <_AICandidate>[];
    final pool = ctx.slotCandidates[need.slot] ?? const <Player>[];
    final regularMinOverall = need.slot == 'GK'
        ? max(45.0, teamLevel - 24)
        : max(50.0, teamLevel - 8);
    // Перспективных молодых клуб может подписывать и чуть ниже уровнем,
    // если у них высокий потенциал: это вложения в будущее, а не в текущий сезон.
    final prospectMinOverall = need.slot == 'GK'
        ? max(45.0, teamLevel - 22)
        : max(50.0, teamLevel - 14);
    final regularMaxOverall = teamLevel + 6;
    final prospectMaxOverall = teamLevel + 11;

    // Пул отсортирован по overall: лучшие по силе варианты находятся в начале
    // диапазона. Ограничиваем число дорогих проверок за один запрос, чтобы
    // ежедневная активность ИИ не перебирала сотни игроков на каждую нужду.
    var checked = 0;
    var prospectChecked = 0;
    for (final player in pool) {
      // Пул отсортирован по overall по убыванию.
      if (player.overall < prospectMinOverall) break;
      final isProspect = player.age <= 23 &&
          player.potential >= teamLevel + 3 &&
          player.potential - player.overall >= 4;
      final maxOverall = isProspect ? prospectMaxOverall : regularMaxOverall;
      final minOverall = isProspect ? prospectMinOverall : regularMinOverall;
      if (player.overall > maxOverall) continue;
      if (player.overall < minOverall) continue;
      final playerId = player.id;
      if (movedToday.contains(playerId) || movedThisWindow.contains(playerId)) continue;
      final ps = state.players[playerId];
      if (ps == null) continue;
      if (ps.clubId == club.id) continue;
      if (ps.clubId == state.clubId) continue; // игроков пользователя покупаем только через предложения
      if (ps.loanParentClubId != null) continue;
      if (player.age > 34) continue;
      if (!ctx.completedMinimumStay(playerId)) continue;

      final isFreeAgent = ps.clubId == null;
      final fee = isFreeAgent ? 0 : ctx.askingPrice(playerId);
      // ИИ не уходит в минус: учитываем и рассрочки, и реальный баланс клуба.
      final outstanding = outstandingInstallmentsEur(state, club.id);
      final budgetRoom = clubState.transferBudgetEur - outstanding;
      if (fee > budgetRoom) continue;
      if (!isFreeAgent && fee > max(0, clubState.balanceEur)) continue;
      if (!isFreeAgent && fee > (budgetRoom * 0.75).round() && fee > 2000000) continue;
      if (!isFreeAgent && !ctx.canSell(ps.clubId!, playerId)) continue;
      if (need.slot == 'GK' && !isFreeAgent) {
        final sellerGkCount = ctx.groupCounts[ps.clubId!]?['GK'] ?? 0;
        // ИИ-клубы не разбирают вратарскую тройку ради ещё одного вратаря:
        // продажа возможна из запаса (4+ голкиперов), либо третий вратарь
        // тройки (не первый и не второй выбор), либо игрок в списке на
        // трансфер. Пользователь при этом может выкупить вратаря даже из
        // клуба с тремя вратарями.
        if (sellerGkCount <= 2) continue;
        if (sellerGkCount == 3 && !state.transferListed.contains(playerId)) {
          final sellerGks = _rosterPlayers(data, state, ps.clubId!)
              .where((p) => p.positionGroup == 'GK')
              .toList()
            ..sort((a, b) => b.overall.compareTo(a.overall));
          final rank = sellerGks.indexWhere((p) => p.id == playerId);
          if (rank >= 0 && rank < 2) continue;
        }
      }

      final demand = wageDemand(data, state, playerId, club.id);
      if (currentWageBill + demand > clubState.wageBudgetEurPerWeek) continue;
      if (isProspect) {
        if (prospectChecked >= 20) continue;
        prospectChecked++;
      } else {
        if (checked >= 55) break;
        checked++;
      }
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
        demandWageEur: demand,
        leagueStrengthOf: ctx.leagueStrengthOf,
      );
      if (!evaluation.accepted) continue;

      final value = max(ps.marketValueEur, 1);
      var score = (player.overall - (teamLevel - 4)) * 1.5;
      score -= (fee / value - 1.0) * 4.0;
      score -= max(0, player.age - 27) * 0.3;
      if (player.age <= 23) {
        final double upside = max(0.0, player.potential - max(player.overall.toDouble(), teamLevel));
        score += upside * 1.2 +
            (player.potential - player.overall) * 0.25 +
            (23 - player.age) * 0.35;
      } else {
        score += (player.potential - player.overall) * 0.15;
      }
      // Стиль клуба влияет на приоритеты: владение ценит технику и пас,
      // контратака — скорость и завершение.
      final attrs = player.attributes;
      if (club.preferredStyle == 'possession') {
        final tech = ((attrs['passing'] ?? 60) + (attrs['technique'] ?? 60) + (attrs['vision'] ?? 60)) / 3.0;
        score += (tech - 65.0) * 0.05;
      } else if (club.preferredStyle == 'counter') {
        final speed = ((attrs['pace'] ?? 60) + (attrs['acceleration'] ?? 60) + (attrs['finishing'] ?? 60)) / 3.0;
        score += (speed - 65.0) * 0.05;
      }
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

  /// Публикует слух о реальном интересе клуба ИИ к игроку до завершения
  /// сделки. Один слух на игрока за окно; не для каждого мелкого перехода.
  /// Выставляет на трансфер высокооплачиваемого игрока, если клуб ИИ в минусе
  /// или превысил зарплатный бюджет. Игрок попадает в общий список трансферов
  /// (с пониженной ценой) и может быть продан другим клубом.
  static void _listForFinancialReasons(
    GameData data,
    CareerState state,
    Club club,
    _MarketContext ctx,
    String todayIso,
  ) {
    final roster = List.of(ctx.roster(club.id));
    roster.sort((a, b) {
      final wageA = state.playerState(a.id)?.weeklyWageEur ?? 0;
      final wageB = state.playerState(b.id)?.weeklyWageEur ?? 0;
      final byWage = wageB.compareTo(wageA);
      return byWage != 0 ? byWage : a.overall.compareTo(b.overall);
    });
    for (final player in roster) {
      final ps = state.playerState(player.id);
      if (ps == null || ps.clubId != club.id || ps.loanParentClubId != null) continue;
      if (state.transferListed.contains(player.id)) continue;
      final group = player.positionGroup;
      final groupCount = ctx.groupCounts[club.id]?[group] ?? 0;
      if (groupCount <= (groupMin[group] ?? 0)) continue;
      if (ctx.squadSize(club.id) <= minSquadSize) continue;
      state.transferListed.add(player.id);
      state.addArticle(
        category: 'transfer',
        outletId: 'transfer_radar',
        headline: '${club.name} выставляет ${player.shortName} на трансфер',
        lead: 'Финансовые трудности заставляют ${club.name} расстаться с высокооплачиваемым игроком.',
        body: '${club.name} испытывает финансовые трудности и выставила ${player.shortName} '
            'на трансфер, чтобы разгрузить зарплатную ведомость. Цена игрока может быть снижена.',
        tone: 'neutral',
        importance: player.overall >= 78 ? 2 : 1,
        relatedClubIds: [club.id],
        relatedPlayerIds: [player.id],
        transferFeeEur: ctx.askingPrice(player.id),
        date: parseIsoDate(todayIso),
      );
      return;
    }
  }

  static bool _maybePublishRumor({
    required GameData data,
    required CareerState state,
    required _AICandidate candidate,
    required Club buyerClub,
    required bool isLoan,
    required String todayIso,
    required Random rng,
  }) {
    final player = data.playerById(candidate.playerId);
    if (player == null) return false;
    final prefs = state.newsPreferences;
    if (!prefs.showRumors) return false;
    final rumorFee = isLoan ? 0 : candidate.feeEur;
    if (prefs.minTransferFeeEur > 0 && rumorFee < prefs.minTransferFeeEur) return false;
    final notable = player.overall >= 75 ||
        candidate.feeEur >= 3000000 ||
        (isLoan && player.overall >= 72 && player.age <= 23);
    if (!notable) return false;
    final windowKey = '${state.season}:${todayIso.substring(0, 4)}:${int.parse(todayIso.substring(5, 7)) <= 2 ? 'w' : 's'}';
    final storyId = 'story:rumor:${player.id}:$windowKey';
    if (state.newsFeed.any((article) => article.storyId == storyId) ||
        state.mediaMemory.hasRecentStory(storyId)) {
      return false;
    }
    final buyer = buyerClub.name;
    final fromClub = candidate.fromClubId == null ? null : data.clubById(candidate.fromClubId!);
    final fromName = fromClub?.name ?? 'свободный агент';
    final outlets = ['transfer_radar', 'zheltaya_kartochka', 'tribuna'];
    final headline = switch (rng.nextInt(3)) {
      0 => 'Слух: $buyer интересуется ${player.shortName}',
      1 => '${player.shortName} может перейти в $buyer',
      _ => 'Инсайд: $buyer ведёт переговоры по ${player.shortName}',
    };
    final loanNote = isLoan ? ' Речь может идти об аренде.' : '';
    state.addArticle(
      category: 'transfer',
      outletId: outlets[rng.nextInt(outlets.length)],
      storyId: storyId,
      headline: headline,
      lead: 'По данным источников, $buyer проявляет интерес к ${player.shortName} ($fromName).',
      body: 'По данным источников, $buyer рассматривает ${isLoan ? 'аренду' : 'подписание'} '
          '${player.shortName} из $fromName.${isLoan ? loanNote : ' Сумма возможной сделки — около ${formatEuroShort(candidate.feeEur)}.'} '
          'Официального подтверждения пока нет, стороны продолжают переговоры.',
      tone: 'neutral',
      importance: 1,
      isRumor: true,
      confidence: 0.55 + rng.nextDouble() * 0.25,
      relatedClubIds: [
        if (candidate.fromClubId != null) candidate.fromClubId!,
        buyerClub.id,
      ],
      relatedPlayerIds: [player.id],
      transferFeeEur: rumorFee,
      date: parseIsoDate(todayIso),
    );
    state.mediaMemory.rememberStory(storyId);
    return true;
  }

  /// Недовольство игроков клубов ИИ: те, кто мало играет при достаточной
  /// силе и низкой морали, просят выставить их на трансфер. Это снижает
  /// цену выкупа и делает рынок следствием внутренней жизни клубов.
  static int processAIUnhappiness(GameData data, CareerState state, DateTime date) {
    final todayIso = isoDate(date);
    var added = 0;
    for (final entry in state.players.entries) {
      if (added >= 3) break;
      final ps = entry.value;
      final clubId = ps.clubId;
      if (clubId == null || clubId == state.clubId) continue;
      if (ps.loanParentClubId != null) continue;
      if (state.transferListed.contains(entry.key) || state.loanListed.contains(entry.key)) continue;
      final clubState = state.clubState(clubId);
      if (clubState == null || clubState.matchesPlayed < 8) continue;
      final player = data.playerById(entry.key);
      if (player == null || player.age > 33 || player.overall < 62) continue;
      final maxMinutes = clubState.matchesPlayed * 90.0;
      final share = ps.minutesPlayed / (maxMinutes <= 0 ? 1 : maxMinutes);
      if (share >= 0.35 || ps.morale >= 58) continue;
      final club = data.clubById(clubId);
      if (club == null) continue;
      if (!hasCompletedMinimumStay(state, entry.key, date: date)) continue;
      final rng = Random(stableHash('ai_unhappy|${entry.key}|$todayIso|${state.careerSeed}'));
      if (rng.nextDouble() > 0.35) continue;
      state.transferListed.add(entry.key);
      ps.addMorale(-2);
      added++;
      state.addArticle(
        category: 'transfer',
        outletId: 'transfer_radar',
        headline: '${player.shortName} просит выставить его на трансфер',
        lead: '${player.shortName} недоволен нехваткой игрового времени в ${club.name}.',
        body: '${player.shortName} провёл на поле ${ps.minutesPlayed} минут в ${clubState.matchesPlayed} матчах '
            'сезона и просит руководство ${club.name} рассмотреть варианты перехода. '
            'Клуб готов обсуждать предложения; цена игрока может быть снижена.',
        tone: 'neutral',
        importance: player.overall >= 78 ? 2 : 1,
        relatedClubIds: [club.id],
        relatedPlayerIds: [player.id],
        transferFeeEur: askingPrice(data, state, player.id),
        date: date,
      );
    }
    return added;
  }

  static bool _maybeReleaseSurplus(
    GameData data,
    CareerState state,
    String clubId,
    Random rng,
    _MarketContext ctx, {
    bool force = false,
  }) {
    final roster = ctx.roster(clubId);
    // Освобождаем место только при переполненной заявке и редко: иначе ИИ
    // сам создаёт поток свободных агентов, заполняющий рынок.
    if (roster.length < maxSquadSize) return false;
    if (!force && rng.nextDouble() > 0.05) return false;
    final sorted = [...roster]..sort((a, b) => a.overall.compareTo(b.overall));
    // Сначала пытаемся сохранить новичков клуба (меньше двух лет), и только
    // если иных вариантов нет — освобождаем защищённого игрока.
    for (var pass = 0; pass < 2; pass++) {
      for (final player in sorted) {
        final ps = state.players[player.id];
        if (ps == null) continue;
        if (ps.loanParentClubId != null) continue;
        // Молодёжь и свежие выпускники академии — не балласт для расчистки места.
        if (ps.isYouth || player.age < 21) continue;
        if (pass == 0 && !ctx.completedMinimumStay(player.id)) continue;
        final group = player.positionGroup;
        final groupCount = roster.where((p) => p.positionGroup == group).length;
        final minKeep = group == 'GK' ? 3 : (groupMin[group] ?? 0);
        if (groupCount <= minKeep) continue;
        if (roster.length <= minSquadSize + 2) continue;
        ps.clubId = null;
        data.reassignPlayer(player.id, null);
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
    }
    return false;
  }
}
