import 'dart:math';

import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';
import '../transfer/transfer_engine.dart';

class ScoutRecommendation {
  const ScoutRecommendation({
    required this.playerId,
    required this.slot,
    required this.askingPriceEur,
    required this.wageDemandEur,
    required this.estimatedMin,
    required this.estimatedMax,
    required this.reason,
  });

  final String playerId;
  final String slot;
  final int askingPriceEur;
  final int wageDemandEur;

  /// Оценочный диапазон рейтинга от скаута.
  final int estimatedMin;
  final int estimatedMax;
  final String reason;
}

/// Скаутинг: подбор реалистичных целей под потребности и бюджет клуба.
class ScoutingEngine {
  const ScoutingEngine._();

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

  static String slotOf(Player p) {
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

  static List<ScoutRecommendation> recommendations(GameData data, CareerState state, {int limit = 8}) {
    final club = data.clubById(state.clubId);
    final clubState = state.clubState(state.clubId);
    if (club == null || clubState == null) return const [];
    final roster = <Player>[];
    for (final entry in state.players.entries) {
      if (entry.value.clubId != state.clubId) continue;
      final player = data.playerById(entry.key);
      if (player != null) roster.add(player);
    }
    if (roster.isEmpty) return const [];

    final overalls = roster.map((p) => p.overall).toList()..sort((a, b) => b.compareTo(a));
    final top = overalls.take(11).toList();
    final teamLevel = top.fold<int>(0, (sum, value) => sum + value) / top.length;

    final countsByClub = <String, int>{};
    final groupCounts = <String, Map<String, int>>{};
    for (final entry in state.players.entries) {
      final ps = entry.value;
      final clubId = ps.clubId;
      if (clubId == null) continue;
      countsByClub[clubId] = (countsByClub[clubId] ?? 0) + 1;
      final player = data.playerById(entry.key);
      if (player == null) continue;
      final groups = groupCounts.putIfAbsent(clubId, () => <String, int>{});
      groups[player.positionGroup] = (groups[player.positionGroup] ?? 0) + 1;
    }

    // Потребности по слотам: нехватка глубины или качества.
    final needs = <(String, double)>[];
    for (final entry in TransferEngine.slotTargets.entries) {
      final slot = entry.key;
      final target = entry.value;
      final inSlot = roster.where((p) => slotOf(p) == slot).toList()
        ..sort((a, b) => b.overall.compareTo(a.overall));
      final count = inSlot.length;
      final topCount = min(2, count);
      final topQuality = topCount == 0
          ? 40.0
          : inSlot.take(topCount).fold<double>(0, (sum, p) => sum + p.overall) / topCount;
      final depthNeed = max(0, target - count) * 2.5;
      final qualityNeed = max(0.0, teamLevel - 2.5 - topQuality) * 0.8;
      final priority = depthNeed + qualityNeed;
      if (priority >= 1.0) needs.add((slot, priority));
    }
    needs.sort((a, b) => b.$2.compareTo(a.$2));
    if (needs.isEmpty) return const [];
    final needSlots = {for (final need in needs.take(5)) need.$1: need.$2};

    final transferBudget = clubState.transferBudgetEur;
    final wageBill = TransferEngine.wageBill(state, state.clubId);
    final wageBudget = clubState.wageBudgetEurPerWeek;
    final rng = Random(stableHash('scouting|${state.season}|${isoDate(state.date)}|${state.careerSeed}'));

    final candidates = <(ScoutRecommendation, double)>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId == state.clubId) continue;
      if (ps.loanParentClubId != null) continue;
      final player = data.playerById(entry.key);
      if (player == null || player.age > 32) continue;
      final slot = slotOf(player);
      final priority = needSlots[slot];
      if (priority == null) continue;
      if (player.overall > teamLevel + 6) continue;
      if (player.overall < max(50, teamLevel - 8)) continue;

      final fromClubId = ps.clubId;
      final isFreeAgent = fromClubId == null;
      final fee = isFreeAgent ? 0 : TransferEngine.askingPrice(data, state, entry.key);
      if (fee > transferBudget) continue;
      if (!isFreeAgent && fee > (transferBudget * 0.75).round() && fee > 2000000) continue;
      if (fromClubId != null) {
        if ((countsByClub[fromClubId] ?? 0) <= TransferEngine.minSquadSize) continue;
        final groupCount = groupCounts[fromClubId]?[player.positionGroup] ?? 0;
        if (groupCount <= (TransferEngine.groupMin[player.positionGroup] ?? 0)) continue;
        final fromClub = data.clubById(fromClubId);
        if (fromClub != null) {
          final repGap = fromClub.reputation - club.reputation;
          if (player.overall >= 80 && player.age >= 23 && player.age <= 29 && repGap > 12) continue;
          if (player.overall >= 75 && repGap > 18) continue;
        }
      }
      final wage = TransferEngine.wageDemand(data, state, entry.key, state.clubId);
      if (wageBudget > 0 && wageBill + wage > wageBudget) continue;

      final value = max(ps.marketValueEur, 1);
      var score = (player.overall - (teamLevel - 4)) * 1.5;
      score -= (fee / value - 1.0) * 4.0;
      score -= max(0, player.age - 27) * 0.3;
      score += (player.potential - player.overall) * 0.15;
      score += priority;
      score += rng.nextDouble() * 1.5;

      final positionLabel = slotNamesRu[slot] ?? slot;
      final reason = isFreeAgent
          ? '$positionLabel · свободный агент, закрывает проблемную позицию'
          : '$positionLabel · усилит позицию «${positionLabel.toLowerCase()}»';
      final recommendation = ScoutRecommendation(
        playerId: entry.key,
        slot: slot,
        askingPriceEur: fee,
        wageDemandEur: wage,
        estimatedMin: max(40, player.overall - 1),
        estimatedMax: min(99, player.overall + 1),
        reason: reason,
      );
      candidates.add((recommendation, score));
    }
    candidates.sort((a, b) => b.$2.compareTo(a.$2));
    final result = <ScoutRecommendation>[];
    final perSlot = <String, int>{};
    final picked = <String>{};
    for (final candidate in candidates) {
      if (result.length >= limit) break;
      final rec = candidate.$1;
      if (picked.contains(rec.playerId)) continue;
      if ((perSlot[rec.slot] ?? 0) >= 2) continue;
      result.add(rec);
      picked.add(rec.playerId);
      perSlot[rec.slot] = (perSlot[rec.slot] ?? 0) + 1;
    }
    return result;
  }
}
