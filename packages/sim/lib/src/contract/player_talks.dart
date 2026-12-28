import 'dart:math';

import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/player.dart';
import '../models/player_traits.dart';

/// Результат разговора с игроком или контрактного действия.
class TalkOutcome {
  const TalkOutcome({
    required this.changed,
    required this.message,
    this.accepted = false,
    this.countered = false,
    this.positive = true,
    this.demandWageEur,
  });

  final bool changed;
  final String message;
  final bool accepted;
  final bool countered;
  final bool positive;
  final int? demandWageEur;
}

String formatEuroShort(int value) {
  final abs = value.abs();
  final sign = value < 0 ? '-' : '';
  if (abs >= 1000000000) {
    final v = abs / 1000000000;
    return '$sign€${v.toStringAsFixed(v >= 10 ? 0 : 1)}B';
  }
  if (abs >= 1000000) {
    final v = abs / 1000000;
    return '$sign€${v.toStringAsFixed(v >= 10 ? 0 : 1)}M';
  }
  if (abs >= 1000) {
    final v = abs / 1000;
    return '$sign€${v.toStringAsFixed(v >= 10 ? 0 : 1)}K';
  }
  return '$sign€$abs';
}

/// Базовые разговоры с игроками, продление и расторжение контракта.
class PlayerTalks {
  const PlayerTalks._();

  static const int talkCooldownDays = 6;

  static bool canTalk(CareerState state, String playerId) {
    final ps = state.playerState(playerId);
    if (ps == null) return false;
    final last = ps.lastTalkDate;
    if (last == null) return true;
    final lastDate = parseIsoDate(last);
    final current = DateTime(state.date.year, state.date.month, state.date.day);
    return current.difference(lastDate).inDays >= talkCooldownDays;
  }

  static String _cooldownMessage(CareerState state, String playerId, String playerName) {
    final ps = state.playerState(playerId);
    if (ps == null || ps.lastTalkDate == null) return 'Разговор сейчас недоступен.';
    final lastDate = parseIsoDate(ps.lastTalkDate!);
    final current = DateTime(state.date.year, state.date.month, state.date.day);
    final daysLeft = talkCooldownDays - current.difference(lastDate).inDays;
    return 'Вы недавно общались с $playerName. Попробуйте снова через ${max(1, daysLeft)} дн.';
  }

  static bool _validate(CareerState state, String playerId, List<String> errors) {
    final ps = state.playerState(playerId);
    if (ps == null || ps.clubId != state.clubId) {
      errors.add('Игрок не принадлежит вашему клубу.');
      return false;
    }
    return true;
  }

  static TalkOutcome praise(GameData data, CareerState state, String playerId) {
    final errors = <String>[];
    if (!_validate(state, playerId, errors)) return TalkOutcome(changed: false, message: errors.first);
    final player = data.playerById(playerId)!;
    final ps = state.playerState(playerId)!;
    if (!canTalk(state, playerId)) {
      return TalkOutcome(changed: false, message: _cooldownMessage(state, playerId, player.shortName));
    }
    ps.lastTalkDate = isoDate(state.date);
    if (ps.morale >= 85) {
      ps.addMorale(1);
      return TalkOutcome(
        changed: true,
        message: '${player.shortName} и так на подъёме — похвала почти ничего не изменила.',
      );
    }
    if (ps.form >= 0.15) {
      ps.addMorale(6);
      return TalkOutcome(
        changed: true,
        message: '${player.shortName} польщён похвалой и готов продолжать в том же духе.',
      );
    }
    ps.addMorale(4);
    return TalkOutcome(
      changed: true,
      message: '${player.shortName} ценит поддержку тренера. Мораль выросла.',
    );
  }

  static TalkOutcome reassure(GameData data, CareerState state, String playerId) {
    final errors = <String>[];
    if (!_validate(state, playerId, errors)) return TalkOutcome(changed: false, message: errors.first);
    final player = data.playerById(playerId)!;
    final ps = state.playerState(playerId)!;
    if (!canTalk(state, playerId)) {
      return TalkOutcome(changed: false, message: _cooldownMessage(state, playerId, player.shortName));
    }
    ps.lastTalkDate = isoDate(state.date);
    if (ps.morale < 50) {
      ps.addMorale(6);
      return TalkOutcome(
        changed: true,
        message: '${player.shortName} почувствовал поддержку и стал увереннее.',
      );
    }
    ps.addMorale(2);
    return TalkOutcome(
      changed: true,
      message: 'Разговор помог ${player.shortName} сохранить спокойствие.',
    );
  }

  static TalkOutcome criticize(GameData data, CareerState state, String playerId) {
    final errors = <String>[];
    if (!_validate(state, playerId, errors)) return TalkOutcome(changed: false, message: errors.first);
    final player = data.playerById(playerId)!;
    final ps = state.playerState(playerId)!;
    if (!canTalk(state, playerId)) {
      return TalkOutcome(changed: false, message: _cooldownMessage(state, playerId, player.shortName));
    }
    ps.lastTalkDate = isoDate(state.date);
    if (ps.morale < 40) {
      ps.addMorale(-6);
      return TalkOutcome(
        changed: true,
        positive: false,
        message: '${player.shortName} подавлен критикой — сейчас ему нужна поддержка.',
      );
    }
    if (ps.form < -0.1) {
      ps.addMorale(-2);
      ps.addForm(0.12);
      return TalkOutcome(
        changed: true,
        message: 'Критика пошла ${player.shortName} на пользу: игрок настроен исправиться.',
      );
    }
    ps.addMorale(-4);
    ps.addForm(-0.03);
    return TalkOutcome(
      changed: true,
      positive: false,
      message: '${player.shortName} недоволен критикой в свой адрес.',
    );
  }

  static TalkOutcome promisePlayingTime(GameData data, CareerState state, String playerId) {
    final errors = <String>[];
    if (!_validate(state, playerId, errors)) return TalkOutcome(changed: false, message: errors.first);
    final player = data.playerById(playerId)!;
    final ps = state.playerState(playerId)!;
    if (ps.promisedRole == 'starter') {
      return TalkOutcome(
        changed: false,
        message: 'Вы уже обещали ${player.shortName} место в стартовом составе.',
      );
    }
    if (!canTalk(state, playerId)) {
      return TalkOutcome(changed: false, message: _cooldownMessage(state, playerId, player.shortName));
    }
    ps.lastTalkDate = isoDate(state.date);
    ps.promisedRole = 'starter';
    ps.unfulfilledPromiseMatches = 0;
    ps.addMorale(7);
    return TalkOutcome(
      changed: true,
      message: 'Вы пообещали ${player.shortName} место в стартовом составе. '
          'Если он не будет выходить в основе три матча подряд, мораль упадёт.',
    );
  }

  static int contractDemandWage(GameData data, CareerState state, String playerId) {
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
    final moraleFactor = ps.morale >= 80 ? 1.04 : (ps.morale < 45 ? 0.94 : 1.0);
    final end = parseIsoDate(ps.contractUntil);
    final current = DateTime(state.date.year, state.date.month, state.date.day);
    final yearsLeft = max(0, end.difference(current).inDays) / 365.0;
    final leverage = yearsLeft < 1.0 ? 0.94 : 1.0;
    final ambitionFactor = PlayerTraits.has(player, PlayerTrait.ambitious)
        ? 1.05
        : (PlayerTraits.has(player, PlayerTrait.loyal) ? 0.96 : 1.0);
    final raw = base *
        overallFactor *
        ageFactor *
        formFactor *
        moraleFactor *
        leverage *
        ambitionFactor;
    final rounded = (raw / 500).round() * 500;
    return max(1000, min(rounded, (base * 2.5).round() + 5000));
  }

  static int preferredContractYears(GameData data, String playerId) {
    final player = data.playerById(playerId);
    if (player == null) return 3;
    if (player.age <= 24) return 5;
    if (player.age <= 29) return 4;
    if (player.age <= 32) return 3;
    return 1;
  }

  static int _clubWageBill(CareerState state, String clubId) {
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

  static TalkOutcome proposeContract({
    required GameData data,
    required CareerState state,
    required String playerId,
    required int weeklyWageEur,
    required int years,
    String? rolePromise,
  }) {
    final errors = <String>[];
    if (!_validate(state, playerId, errors)) return TalkOutcome(changed: false, message: errors.first);
    final player = data.playerById(playerId)!;
    final ps = state.playerState(playerId)!;
    if (ps.loanParentClubId != null) {
      return TalkOutcome(
        changed: false,
        message: '${player.shortName} находится в аренде — продлить контракт может только его клуб.',
      );
    }
    final clubState = state.clubState(state.clubId);
    if (clubState != null && clubState.wageBudgetEurPerWeek > 0) {
      final currentBill = _clubWageBill(state, state.clubId);
      final projected = currentBill - ps.weeklyWageEur + weeklyWageEur;
      if (projected > clubState.wageBudgetEurPerWeek) {
        final room = max(0, clubState.wageBudgetEurPerWeek - (currentBill - ps.weeklyWageEur));
        return TalkOutcome(
          changed: false,
          message: 'Продление превысит зарплатный бюджет клуба. '
              'Доступно на этой позиции: ${formatEuroShort(room)}/нед.',
        );
      }
    }
    final demand = contractDemandWage(data, state, playerId);
    if (years < 1 || years > 5) {
      return TalkOutcome(
        changed: false,
        message: 'Срок контракта должен быть от 1 до 5 лет.',
        demandWageEur: demand,
      );
    }
    if (weeklyWageEur < (demand * 0.82).round()) {
      return TalkOutcome(
        changed: false,
        message: '${player.shortName} не готов обсуждать такие условия. '
            'Он просит около ${formatEuroShort(demand)}/нед.',
        demandWageEur: demand,
      );
    }
    if (weeklyWageEur < (demand * 0.97).round()) {
      return TalkOutcome(
        changed: false,
        countered: true,
        message: '${player.shortName} готов продлить контракт на ${formatEuroShort(demand)}/нед '
            'сроком на $years лет.',
        demandWageEur: demand,
      );
    }
    // Продление не может сократить действующий контракт: новый срок
    // отсчитывается от текущей даты окончания, если она позже.
    final currentEnd = parseIsoDate(ps.contractUntil);
    final baseYear = currentEnd.year > state.date.year
        ? currentEnd.year
        : state.date.year;
    final endYear = baseYear + years;
    ps.weeklyWageEur = weeklyWageEur;
    ps.contractUntil = '${endYear.toString().padLeft(4, '0')}-06-30';
    ps.addMorale(8);
    ps.lastTalkDate = isoDate(state.date);
    if (rolePromise != null) {
      ps.promisedRole = rolePromise == 'none' ? null : rolePromise;
      ps.unfulfilledPromiseMatches = 0;
    }
    state.addArticle(
      category: 'contract',
      headline: 'Контракт продлён: ${player.shortName}',
      body: 'Новые условия: ${formatEuroShort(weeklyWageEur)}/нед, срок — до ${ps.contractUntil.substring(0, 4)} года.',
    );
    return TalkOutcome(
      changed: true,
      accepted: true,
      message: '${player.shortName} согласен! Контракт продлён до ${ps.contractUntil.substring(0, 4)} года '
          'с зарплатой ${formatEuroShort(weeklyWageEur)}/нед.',
      demandWageEur: demand,
    );
  }

  static TalkOutcome terminateContract({
    required GameData data,
    required CareerState state,
    required String playerId,
  }) {
    final errors = <String>[];
    if (!_validate(state, playerId, errors)) return TalkOutcome(changed: false, message: errors.first);
    final player = data.playerById(playerId)!;
    final ps = state.playerState(playerId)!;
    if (ps.loanParentClubId != null) {
      return TalkOutcome(
        changed: false,
        message: '${player.shortName} находится в аренде — расторгнуть контракт может только его клуб.',
      );
    }
    // Нельзя оставить клуб без минимальной заявки или позиционной глубины.
    final roster = <Player>[];
    for (final entry in state.players.entries) {
      if (entry.value.clubId != state.clubId) continue;
      final p = data.playerById(entry.key);
      if (p != null) roster.add(p);
    }
    final group = player.positionGroup;
    final sameGroup = roster.where((p) => p.positionGroup == group).length;
    const groupMin = {'GK': 2, 'DEF': 7, 'MID': 7, 'FWD': 3};
    if (roster.length <= 18 || sameGroup <= (groupMin[group] ?? 1)) {
      return TalkOutcome(
        changed: false,
        message: 'Нельзя расторгнуть контракт: клуб останется без минимально допустимой заявки на позиции.',
      );
    }
    final end = parseIsoDate(ps.contractUntil);
    final current = DateTime(state.date.year, state.date.month, state.date.day);
    final days = end.difference(current).inDays;
    final weeks = max(0, days) / 7.0;
    // Компенсация — полный остаток заработной платы по действующему контракту:
    // 30% позволяли бесплатно пересобирать состав через расторжение.
    final compensation = weeks <= 0 ? 0 : (ps.weeklyWageEur * weeks / 1000).round() * 1000;
    final club = state.clubState(state.clubId);
    if (club != null && club.balanceEur < compensation) {
      return TalkOutcome(
        changed: false,
        message: 'Недостаточно средств: компенсация составит ${formatEuroShort(compensation)}.',
      );
    }
    club?.balanceEur -= compensation;
    ps.clubId = null;
    data.reassignPlayer(playerId, null);
    ps.squadNumber = null;
    ps.contractUntil = isoDate(state.date);
    ps.morale = 60;
    ps.form = 0;
    ps.injuryWeeks = 0;
    ps.injuryTotalWeeks = 0;
    ps.injuryReturnDate = null;
    ps.suspensionMatches = 0;
    ps.promisedRole = null;
    ps.unfulfilledPromiseMatches = 0;
    ps.lastTalkDate = isoDate(state.date);
    state.lineup = state.lineup.where((id) => id != playerId).toList();
    state.bench = state.bench.where((id) => id != playerId).toList();
    state.transferListed.remove(playerId);
    state.loanListed.remove(playerId);
    state.incomingOffers.removeWhere((offer) => offer.playerId == playerId);
    state.playerDuties.remove(playerId);
    state.playerInstructions.remove(playerId);
    state.individualPrograms.remove(playerId);
    state.pairCohesion.removeWhere((key, _) => key.startsWith('$playerId|') || key.endsWith('|$playerId'));
    state.incomingOffers.removeWhere(
      (offer) => offer.playerId == playerId || offer.incomingPlayerId == playerId,
    );
    state.syncTransferOfferInbox();
    state.addInboxMessage(
      category: 'contract',
      title: 'Контракт расторгнут: ${player.shortName}',
      body: 'Клуб выплатил компенсацию ${formatEuroShort(compensation)}.',
      requiresAction: true,
      actionType: 'squad',
      targetId: playerId,
    );
    state.addLedgerEntry(
      category: 'contract',
      description: 'Расторжение контракта: ${player.shortName}',
      amountEur: -compensation,
      date: state.date,
    );
    return TalkOutcome(
      changed: true,
      message: 'Контракт с ${player.shortName} расторгнут. Компенсация: ${formatEuroShort(compensation)}.',
    );
  }
}
