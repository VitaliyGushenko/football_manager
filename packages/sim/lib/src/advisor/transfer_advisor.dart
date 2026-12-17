import 'dart:math';

import '../contract/player_talks.dart' show formatEuroShort;
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/player.dart';
import '../transfer/transfer_calendar.dart';
import '../transfer/transfer_engine.dart';
import 'squad_profile.dart';

/// Итог оценки игрока для клуба.
enum TransferVerdictKind { strengthen, depth, prospect, notNeeded, blocked, ownPlayer }

/// Развёрнутый вердикт по игроку: что он даст команде, сходится ли сделка по
/// деньгам и заявке и какие есть риски.
class TransferVerdict {
  const TransferVerdict({
    required this.playerId,
    required this.kind,
    required this.headline,
    required this.reasons,
    required this.risks,
    required this.askingPriceEur,
    required this.wageDemandEur,
    required this.transferBudgetAfterEur,
    required this.wageRoomAfterEur,
    required this.isFreeAgent,
  });

  final String playerId;
  final TransferVerdictKind kind;
  final String headline;
  final List<String> reasons;
  final List<String> risks;
  final int askingPriceEur;
  final int wageDemandEur;
  final int transferBudgetAfterEur;
  final int wageRoomAfterEur;
  final bool isFreeAgent;

  bool get isBlocked => kind == TransferVerdictKind.blocked;
}

/// Кандидат на продажу или аренду из состава пользователя.
class SellCandidate {
  const SellCandidate({
    required this.playerId,
    required this.name,
    required this.slot,
    required this.reason,
    required this.suggestion,
    required this.priority,
  });

  final String playerId;
  final String name;
  final String slot;
  final String reason;
  final String suggestion;
  final double priority;
}

/// Помощник по трансферам: объясняет, зачем клубу игрок (или почему не нужен),
/// считает влияние на бюджет и заявку, подсказывает, кого продать или отдать в аренду.
class TransferAdvisor {
  const TransferAdvisor._();

  static String slotLabel(String slot) => SquadProfile.slotNamesRu[slot] ?? slot;

  static TransferVerdict evaluate(
    GameData data,
    CareerState state,
    String playerId, {
    String? forClubId,
  }) {
    final clubId = forClubId ?? state.clubId;
    final player = data.playerById(playerId);
    final ps = state.playerState(playerId);
    final club = data.clubById(clubId);
    final clubState = state.clubState(clubId);
    if (player == null || ps == null || club == null || clubState == null) {
      return TransferVerdict(
        playerId: playerId,
        kind: TransferVerdictKind.blocked,
        headline: 'Данные недоступны',
        reasons: const ['Игрок или клуб не найден в текущей карьере.'],
        risks: const [],
        askingPriceEur: 0,
        wageDemandEur: 0,
        transferBudgetAfterEur: clubState?.transferBudgetEur ?? 0,
        wageRoomAfterEur: 0,
        isFreeAgent: false,
      );
    }
    final profile = SquadProfile.build(data, state, clubId);
    final slot = SquadProfile.slotOf(player);
    final slotLabel = slotLabel(slot);
    final isOwn = ps.clubId == clubId;
    final isLoaned = ps.loanParentClubId != null;
    final isFree = ps.clubId == null;
    final fee = isFree ? 0 : TransferEngine.askingPrice(data, state, playerId);
    final wageDemand = TransferEngine.wageDemand(data, state, playerId, clubId);
    final budget = clubState.transferBudgetEur;
    final budgetAfter = budget - fee;
    final wageRoom = profile.wageRoomEur;
    final wageRoomAfter = wageRoom - wageDemand;
    final sameSlot = profile.roster.where((p) => SquadProfile.slotOf(p) == slot).toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    final count = sameSlot.length;
    final target = TransferEngine.slotTargets[slot] ?? 0;
    final topCount = min(2, count);
    final topQuality = topCount == 0
        ? 0.0
        : sameSlot.take(topCount).fold<int>(0, (sum, p) => sum + p.overall) / topCount;
    final need = profile.needForSlot(slot);

    final reasons = <String>[];
    final risks = <String>[];
    if (isOwn) {
      reasons.add('Игрок уже в вашем клубе: ${ps.appearances} матчей, ${ps.goals} голов, ${ps.assists} ассистов в сезоне.');
      reasons.add('Рейтинг ${player.overall} (потенциал ${player.potential}, ${player.age} лет), зарплата ${formatEuroShort(ps.weeklyWageEur)}/нед.');
      return TransferVerdict(
        playerId: playerId,
        kind: TransferVerdictKind.ownPlayer,
        headline: 'Игрок вашего клуба',
        reasons: List.unmodifiable(reasons),
        risks: const [],
        askingPriceEur: fee,
        wageDemandEur: ps.weeklyWageEur,
        transferBudgetAfterEur: budget,
        wageRoomAfterEur: wageRoom,
        isFreeAgent: false,
      );
    }

    reasons.add(
      'Позиция «$slotLabel»: в составе $count ${_playersWord(count)} при цели $target; '
      'лучшие двое — средний рейтинг ${topQuality > 0 ? topQuality.round() : '—'} '
      '(уровень команды ${profile.teamLevel.round()}).',
    );
    reasons.add(
      'Игрок: рейтинг ${player.overall}, потенциал ${player.potential}, ${player.age} лет'
      '${topQuality > 0 ? '; разница с лидерами позиции ${_signed(player.overall - topQuality.round())}' : ''}.',
    );
    if (isFree) {
      reasons.add('Свободный агент — компенсация не нужна.');
    } else {
      reasons.add(
        budgetAfter >= 0
            ? 'Цена клуба ${formatEuroShort(fee)}; бюджет ${formatEuroShort(budget)}, после сделки останется ${formatEuroShort(budgetAfter)}.'
            : 'Цена клуба ${formatEuroShort(fee)}; бюджет ${formatEuroShort(budget)} — не хватает ${formatEuroShort(-budgetAfter)}.',
      );
    }
    reasons.add(
      wageRoomAfter >= 0
          ? 'Запросит ${formatEuroShort(wageDemand)}/нед; свободно ${formatEuroShort(wageRoom)}/нед, после сделки останется ${formatEuroShort(wageRoomAfter)}/нед.'
          : 'Запросит ${formatEuroShort(wageDemand)}/нед; свободно только ${formatEuroShort(wageRoom)}/нед — не хватает ${formatEuroShort(-wageRoomAfter)}/нед.',
    );

    // Проверки, блокирующие сделку.
    final blockedReasons = <String>[];
    if (isLoaned) {
      final parent = data.clubById(ps.loanParentClubId!);
      blockedReasons.add('Игрок в аренде у ${parent?.name ?? ps.loanParentClubId} до ${ps.loanEndDate ?? 'конца сезона'} — переход невозможен.');
    }
    if (!isFree && TransferCalendar.windowFor(state.date) == TransferWindow.closed) {
      blockedReasons.add('Трансферное окно закрыто — доступны только свободные агенты.');
    }
    if (TransferEngine.squadSize(state, clubId) >= TransferEngine.maxSquadSize) {
      blockedReasons.add('Заявка заполнена: ${TransferEngine.squadSize(state, clubId)}/${TransferEngine.maxSquadSize} игроков. Нужно сначала продать или отпустить кого-то.');
    }
    final slotSignings = TransferEngine.signingsThisWindow(data, state, clubId)[slot] ?? 0;
    if (slotSignings >= TransferEngine.maxPerSlotPerWindow) {
      blockedReasons.add(
        'В это окно уже подписано $slotSignings ${_playersWord(slotSignings)} на позицию «$slotLabel» '
        '(лимит ${TransferEngine.maxPerSlotPerWindow}).',
      );
    }
    if (fee > budget) {
      blockedReasons.add('Не хватает ${formatEuroShort(fee - budget)} трансферного бюджета: нужно освободить средства или выбрать игрока дешевле.');
    }
    if (wageDemand > wageRoom) {
      blockedReasons.add(
        'Не хватает ${formatEuroShort(wageDemand - wageRoom)}/нед зарплатного бюджета: '
        'нужно продать/отпустить игрока или договориться о меньшей зарплате.',
      );
    }
    final sellerId = ps.clubId;
    if (sellerId != null) {
      final sellerRoster = <Player>[];
      var groupCount = 0;
      for (final entry in state.players.entries) {
        if (entry.value.clubId != sellerId) continue;
        final rosterPlayer = data.playerById(entry.key);
        if (rosterPlayer == null) continue;
        sellerRoster.add(rosterPlayer);
        if (rosterPlayer.positionGroup == player.positionGroup) groupCount++;
      }
      if (sellerRoster.length <= TransferEngine.minSquadSize) {
        blockedReasons.add('Клуб-продавец не отпустит игрока: у него минимальная заявка (${sellerRoster.length} игроков).');
      } else if (groupCount <= (TransferEngine.groupMin[player.positionGroup] ?? 0)) {
        blockedReasons.add('Клуб-продавец не отпустит игрока: не хватает игроков на позиции (${player.positionGroup}).');
      }
      final seller = data.clubById(sellerId);
      if (seller != null) {
        final repGap = seller.reputation - club.reputation;
        if (player.overall >= 80 && player.age >= 23 && player.age <= 29 && repGap > 12) {
          blockedReasons.add(
            'Игрок не согласится на переход: репутация клуба-продавца (${seller.reputation}) выше вашей (${club.reputation}) более чем на 12 пунктов.',
          );
        } else if (player.overall >= 75 && repGap > 18) {
          blockedReasons.add(
            'Игрок не согласится на переход: репутация клуба-продавца (${seller.reputation}) заметно выше вашей (${club.reputation}).',
          );
        }
      }
    }

    // Риски.
    if (ps.injuryWeeks > 0) risks.add('Сейчас травмирован: пропустит ещё ${ps.injuryWeeks} нед.');
    if (player.age >= 31) risks.add('Возраст ${player.age}: возможен спад рейтинга в ближайшие сезоны.');
    if (player.age <= 19) risks.add('Юный возраст: стабильность и готовность к основе не гарантированы.');
    if (clubId == state.clubId) {
      final attrs = player.attributes;
      final stamina = attrs['stamina'] ?? 0;
      final pace = max(attrs['pace'] ?? 0, attrs['acceleration'] ?? 0);
      final passing = attrs['passing'] ?? 0;
      if (state.pressing == 2 && player.positionGroup != 'GK' && stamina < 12) {
        risks.add('Высокий прессинг: выносливость $stamina ниже комфортной — может выдохнуться к концу матча.');
      }
      if (state.defensiveLine == 2 && player.positionGroup == 'DEF' && pace < 12) {
        risks.add('Высокая линия обороны: скорость/ускорение $pace — риск рывков за спину.');
      }
      if (state.passingStyle == 0 && player.positionGroup != 'FWD' && player.positionGroup != 'GK' && passing < 12) {
        risks.add('Короткий пас: техника паса $passing — возможны потери под давлением.');
      }
    }

    if (blockedReasons.isNotEmpty) {
      return TransferVerdict(
        playerId: playerId,
        kind: TransferVerdictKind.blocked,
        headline: 'Сделка заблокирована',
        reasons: List.unmodifiable(blockedReasons),
        risks: List.unmodifiable(risks),
        askingPriceEur: fee,
        wageDemandEur: wageDemand,
        transferBudgetAfterEur: budgetAfter,
        wageRoomAfterEur: wageRoomAfter,
        isFreeAgent: isFree,
      );
    }

    final improves = player.overall >= profile.teamLevel + 1 || (topQuality > 0 && player.overall >= topQuality.round() + 1);
    final depthDeficit = count < target || (need != null && need.kind == 'depth');
    final qualityDeficit = need != null && need.kind == 'quality';
    final prospect = player.age <= 23 && player.potential >= player.overall + 5;

    final TransferVerdictKind kind;
    final String headline;
    if (improves) {
      kind = TransferVerdictKind.strengthen;
      headline = 'Усилит основу';
      reasons.insert(0, 'Сильнее текущих лидеров позиции: ${player.overall} против ${topQuality > 0 ? topQuality.round() : '—'} и уровня команды ${profile.teamLevel.round()}.');
    } else if (depthDeficit) {
      kind = TransferVerdictKind.depth;
      headline = 'Добавит глубину';
      reasons.insert(0, 'Закрывает дефицит глубины: $count из $target игроков на позиции «$slotLabel».');
    } else if (prospect) {
      kind = TransferVerdictKind.prospect;
      headline = 'На перспективу';
      reasons.insert(0, 'Перспективный: ${player.age} лет, потенциал ${player.potential} (+${player.potential - player.overall} к рейтингу).');
    } else if (qualityDeficit && player.overall >= profile.teamLevel - 4) {
      kind = TransferVerdictKind.depth;
      headline = 'Добавит глубину';
      reasons.insert(0, 'Даст конкуренцию на позиции «$slotLabel»: рейтинг ${player.overall} близок к уровню команды ${profile.teamLevel.round()}.');
    } else {
      kind = TransferVerdictKind.notNeeded;
      headline = 'Не нужен';
      reasons.insert(
        0,
        'Не усилит состав: на позиции «$slotLabel» уже $count ${_playersWord(count)} (цель $target), '
        'а рейтинг ${player.overall} не выше текущих лидеров (${topQuality > 0 ? topQuality.round() : '—'}).',
      );
    }

    return TransferVerdict(
      playerId: playerId,
      kind: kind,
      headline: headline,
      reasons: List.unmodifiable(reasons),
      risks: List.unmodifiable(risks),
      askingPriceEur: fee,
      wageDemandEur: wageDemand,
      transferBudgetAfterEur: budgetAfter,
      wageRoomAfterEur: wageRoomAfter,
      isFreeAgent: isFree,
    );
  }

  /// Кого из игроков пользовательского клуба логично продать или отдать в аренду.
  static List<SellCandidate> sellCandidates(GameData data, CareerState state, {int limit = 5}) {
    final clubId = state.clubId;
    final profile = SquadProfile.build(data, state, clubId);
    if (profile.roster.isEmpty) return const [];
    final clubState = state.clubState(clubId);
    final matchesPlayed = clubState?.matchesPlayed ?? 0;
    final candidates = <SellCandidate>[];
    for (final player in profile.roster) {
      final ps = state.playerState(player.id);
      if (ps == null || ps.loanParentClubId != null) continue;
      final slot = SquadProfile.slotOf(player);
      final label = slotLabel(slot);
      final count = profile.slotCounts[slot] ?? 0;
      final target = TransferEngine.slotTargets[slot] ?? 0;
      final topQuality = profile.slotQuality[slot] ?? 0;
      final reasons = <String>[];
      var priority = 0.0;
      var suggestion = 'Выставить на трансфер';

      if (count > target && player.overall < topQuality - 2) {
        reasons.add('переизбыток на позиции «$label»: $count при цели $target, уступает лидерам (${topQuality.round()})');
        priority += 2.0;
      }
      if (player.age >= 32 && ps.weeklyWageEur >= 40000) {
        reasons.add('ветеран (${player.age} лет) с зарплатой ${formatEuroShort(ps.weeklyWageEur)}/нед');
        priority += 1.6;
      }
      if (matchesPlayed >= 5 && ps.appearances == 0) {
        reasons.add('не провёл ни одного матча при $matchesPlayed матчах клуба');
        priority += 1.3;
        if (player.age <= 23) suggestion = 'Отдать в аренду за игровым временем';
      }
      if (player.overall < profile.teamLevel - 6) {
        reasons.add('рейтинг ${player.overall} ниже среднего уровня команды ${profile.teamLevel.round()}');
        priority += 1.1;
        if (player.age <= 23) suggestion = 'Отдать в аренду за игровым временем';
      }
      if (reasons.isEmpty) continue;
      candidates.add(SellCandidate(
        playerId: player.id,
        name: player.shortName,
        slot: slot,
        reason: reasons.join('; '),
        suggestion: suggestion,
        priority: priority + (ps.weeklyWageEur / 1000000.0),
      ));
    }
    candidates.sort((a, b) {
      final byPriority = b.priority.compareTo(a.priority);
      if (byPriority != 0) return byPriority;
      return a.name.compareTo(b.name);
    });
    return List.unmodifiable(candidates.take(limit));
  }

  static String _playersWord(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'игрок';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'игрока';
    return 'игроков';
  }

  static String _signed(int value) => value > 0 ? '+$value' : '$value';
}
