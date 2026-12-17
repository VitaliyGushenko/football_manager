import 'dart:math';

import '../advisor/squad_profile.dart';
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

  static String slotOf(Player p) => SquadProfile.slotOf(p);

  static List<ScoutRecommendation> recommendations(GameData data, CareerState state, {int limit = 8}) {
    final club = data.clubById(state.clubId);
    final clubState = state.clubState(state.clubId);
    if (club == null || clubState == null) return const [];
    final profile = SquadProfile.build(data, state, state.clubId);
    if (profile.roster.isEmpty) return const [];
    final teamLevel = profile.teamLevel;
    if (profile.needs.isEmpty) return const [];
    final needSlots = {for (final need in profile.needs.take(5)) need.slot: need.priority};
    final needBySlot = {for (final need in profile.needs) need.slot: need};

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

    final transferBudget = profile.transferBudgetEur;
    final wageBill = profile.wageBillEur;
    final wageBudget = profile.wageBudgetEurPerWeek;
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
      final needReason = needBySlot[slot]?.reason ?? 'закрывает проблемную позицию.';
      final reason = isFreeAgent
          ? '$positionLabel · свободный агент; $needReason'
          : '$positionLabel · $needReason';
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
