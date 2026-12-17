import 'dart:math';

import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/player.dart';
import '../transfer/transfer_engine.dart';

/// Потребность состава в конкретной позиции (слотe).
class SquadNeed {
  const SquadNeed({
    required this.slot,
    required this.kind,
    required this.priority,
    required this.count,
    required this.targetCount,
    required this.topQuality,
    required this.teamLevel,
    required this.reason,
  });

  final String slot;

  /// 'depth' — не хватает игроков, 'quality' — не хватает класса.
  final String kind;
  final double priority;
  final int count;
  final int targetCount;
  final double topQuality;
  final double teamLevel;
  final String reason;
}

/// Единый профиль состава клуба: уровень команды, глубина и качество по позициям,
/// бюджеты и список потребностей. Используется скаутами, помощниками и экранами.
class SquadProfile {
  const SquadProfile({
    required this.clubId,
    required this.teamLevel,
    required this.squadSize,
    required this.transferBudgetEur,
    required this.wageBudgetEurPerWeek,
    required this.wageBillEur,
    required this.wageRoomEur,
    required this.needs,
    required this.slotCounts,
    required this.slotQuality,
    required this.roster,
  });

  final String clubId;
  final double teamLevel;
  final int squadSize;
  final int transferBudgetEur;
  final int wageBudgetEurPerWeek;
  final int wageBillEur;
  final int wageRoomEur;
  final List<SquadNeed> needs;
  final Map<String, int> slotCounts;
  final Map<String, double> slotQuality;
  final List<Player> roster;

  static const Map<String, String> slotNamesRu = {
    'GK': 'Вратарь',
    'CB': 'Центральный защитник',
    'LB': 'Левый защитник',
    'RB': 'Правый защитник',
    'DM': 'Опорный полузащитник',
    'CM': 'Центральный полузащитник',
    'AM': 'Атакующий полузащитник',
    'W': 'Вингер',
    'ST': 'Нападающий',
  };

  SquadNeed? needForSlot(String slot) {
    for (final need in needs) {
      if (need.slot == slot) return need;
    }
    return null;
  }

  static String slotOf(Player player) {
    switch (player.primaryPosition) {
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

  static SquadProfile build(GameData data, CareerState state, String clubId) {
    final roster = <Player>[];
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      final player = data.playerById(entry.key);
      if (player != null) roster.add(player);
    }
    final overalls = roster.map((player) => player.overall).toList()..sort((a, b) => b.compareTo(a));
    final top = overalls.take(11).toList();
    final teamLevel = top.isEmpty ? 60.0 : top.fold<int>(0, (sum, value) => sum + value) / top.length;

    final slotCounts = <String, int>{};
    final slotQuality = <String, double>{};
    final needs = <SquadNeed>[];
    for (final entry in TransferEngine.slotTargets.entries) {
      final slot = entry.key;
      final target = entry.value;
      final inSlot = roster.where((player) => slotOf(player) == slot).toList()
        ..sort((a, b) => b.overall.compareTo(a.overall));
      final count = inSlot.length;
      slotCounts[slot] = count;
      final topCount = min(2, count);
      final topQuality = topCount == 0
          ? 40.0
          : inSlot.take(topCount).fold<double>(0, (sum, player) => sum + player.overall) / topCount;
      slotQuality[slot] = topQuality;
      final depthNeed = max(0, target - count) * 2.5;
      final qualityNeed = max(0.0, teamLevel - 2.5 - topQuality) * 0.8;
      final priority = depthNeed + qualityNeed;
      if (priority < 1.0) continue;
      final label = slotNamesRu[slot] ?? slot;
      final parts = <String>[];
      if (depthNeed > 0) parts.add('$label: $count из $target игроков — нужна глубина');
      if (qualityNeed > 0) {
        parts.add('$label: средний рейтинг лучших двух ${topQuality.round()} ниже уровня команды ${teamLevel.round()}');
      }
      needs.add(SquadNeed(
        slot: slot,
        kind: depthNeed >= qualityNeed ? 'depth' : 'quality',
        priority: priority,
        count: count,
        targetCount: target,
        topQuality: topQuality,
        teamLevel: teamLevel,
        reason: '${parts.join('; ')}.',
      ));
    }
    needs.sort((a, b) {
      final byPriority = b.priority.compareTo(a.priority);
      if (byPriority != 0) return byPriority;
      return a.slot.compareTo(b.slot);
    });

    final clubState = state.clubState(clubId);
    final transferBudget = clubState?.transferBudgetEur ?? 0;
    final wageBudget = clubState?.wageBudgetEurPerWeek ?? 0;
    final wageBill = TransferEngine.wageBill(state, clubId);
    return SquadProfile(
      clubId: clubId,
      teamLevel: teamLevel,
      squadSize: roster.length,
      transferBudgetEur: transferBudget,
      wageBudgetEurPerWeek: wageBudget,
      wageBillEur: wageBill,
      wageRoomEur: max(0, wageBudget - wageBill),
      needs: List.unmodifiable(needs),
      slotCounts: Map.unmodifiable(slotCounts),
      slotQuality: Map.unmodifiable(slotQuality),
      roster: List.unmodifiable(roster),
    );
  }
}
