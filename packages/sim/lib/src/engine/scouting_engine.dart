import 'dart:math';

import '../advisor/squad_profile.dart';
import '../models/scouting_models.dart';
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';
import '../transfer/transfer_engine.dart';

/// Скаутинг: подбор реалистичных целей под потребности и бюджет клуба.
class ScoutingEngine {
  const ScoutingEngine._();

  static const int missionDurationDays = 14;
  static const List<int> missionBudgets = [1000000, 3000000, 6000000];

  static int missionCost(int budgetEur) => max(500000, budgetEur ~/ 4);

  static ScoutingMission? activeMissionFor(CareerState state, String slot) {
    for (final mission in state.scoutingMissions) {
      if (mission.isActive && mission.slot == slot) return mission;
    }
    return null;
  }

  static ScoutingMissionResult startMission({
    required GameData data,
    required CareerState state,
    required String slot,
    required int budgetEur,
  }) {
    final club = data.clubById(state.clubId);
    final clubState = state.clubState(state.clubId);
    if (club == null || clubState == null) {
      return const ScoutingMissionResult(success: false, message: 'Клуб не найден.');
    }
    if (!slotNamesRu.containsKey(slot)) {
      return const ScoutingMissionResult(success: false, message: 'Неизвестная позиция скаутинга.');
    }
    if (budgetEur <= 0) {
      return const ScoutingMissionResult(success: false, message: 'Некорректный бюджет миссии.');
    }
    if (activeMissionFor(state, slot) != null) {
      return ScoutingMissionResult(
        success: false,
        message: 'Скауты уже работают по позиции «${slotNamesRu[slot]}».',
      );
    }
    final cost = missionCost(budgetEur);
    if (clubState.balanceEur < cost) {
      return const ScoutingMissionResult(
        success: false,
        message: 'Недостаточно средств на скаутинговую миссию.',
      );
    }
    clubState.balanceEur -= cost;
    state.addLedgerEntry(
      category: 'scouting',
      description: 'Скаутинг: ${slotNamesRu[slot]}',
      amountEur: -cost,
      date: state.date,
    );
    final start = DateTime(state.date.year, state.date.month, state.date.day);
    final mission = ScoutingMission(
      id: 'scout:${state.nextScoutingMissionId++}',
      slot: slot,
      budgetEur: budgetEur,
      startDate: isoDate(start),
      readyDate: isoDate(start.add(const Duration(days: missionDurationDays))),
    );
    state.scoutingMissions.add(mission);
    if (state.scoutingMissions.length > 12) {
      state.scoutingMissions.removeRange(0, state.scoutingMissions.length - 12);
    }
    return ScoutingMissionResult(
      success: true,
      message: 'Скауты отправлены искать: ${slotNamesRu[slot]}. Отчёт через $missionDurationDays дн.',
      mission: mission,
    );
  }

  /// Завершает готовые скаутинговые миссии. Вызывается ежедневно движком карьеры.
  static int processDaily(GameData data, CareerState state, DateTime date) {
    var completed = 0;
    final today = isoDate(date);
    for (final mission in state.scoutingMissions) {
      if (!mission.isActive) continue;
      if (today.compareTo(mission.readyDate) < 0) continue;
      mission.status = ScoutingMission.completed;
      mission.reports.addAll(_missionReports(data, state, mission));
      completed++;
      state.addInboxMessage(
        category: 'scouting',
        title: 'Отчёт скаутов готов: ${slotNamesRu[mission.slot] ?? mission.slot}',
        body: 'Миссия по позиции «${slotNamesRu[mission.slot] ?? mission.slot}» завершена. '
            'Найдено целей: ${mission.reports.length}. Отчёт доступен в разделе тренировок/скаутов.',
        requiresAction: true,
        actionType: 'squad',
        targetId: mission.id,
        date: date,
      );
    }
    return completed;
  }

  static List<ScoutRecommendation> _missionReports(
    GameData data,
    CareerState state,
    ScoutingMission mission,
  ) {
    final club = data.clubById(state.clubId);
    final clubState = state.clubState(state.clubId);
    if (club == null || clubState == null) return const [];
    final profile = SquadProfile.build(data, state, state.clubId);
    if (profile.roster.isEmpty) return const [];
    final teamLevel = profile.teamLevel;
    final budget = mission.budgetEur;
    final limit = budget >= 5000000 ? 8 : (budget >= 2500000 ? 6 : 4);
    final overallSpread = budget >= 5000000 ? 1 : (budget >= 2500000 ? 2 : 4);
    final potentialSpread = budget >= 5000000 ? 2 : (budget >= 2500000 ? 4 : 7);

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
    final rng = Random(stableHash('scout_mission|${mission.id}|${state.season}|${state.careerSeed}'));
    final candidates = <(ScoutRecommendation, double)>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId == state.clubId || ps.loanParentClubId != null) continue;
      final player = data.playerById(entry.key);
      if (player == null || player.age > 33) continue;
      if (slotOf(player) != mission.slot) continue;
      if (player.overall > teamLevel + 7) continue;
      if (player.overall < max(48, teamLevel - 10)) continue;
      final fromClubId = ps.clubId;
      final isFreeAgent = fromClubId == null;
      final fee = isFreeAgent ? 0 : TransferEngine.askingPrice(data, state, entry.key);
      if (fee > transferBudget) continue;
      if (!isFreeAgent && fee > (transferBudget * 0.85).round() && fee > 2000000) continue;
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
      score += rng.nextDouble() * 1.5;
      final potentialMin = max(player.overall, player.potential - potentialSpread).clamp(40, 99);
      final potentialMax = min(99, player.potential + potentialSpread);
      final rec = ScoutRecommendation(
        playerId: entry.key,
        slot: mission.slot,
        askingPriceEur: fee,
        wageDemandEur: wage,
        estimatedMin: max(40, player.overall - overallSpread),
        estimatedMax: min(99, player.overall + overallSpread),
        potentialMin: potentialMin,
        potentialMax: potentialMax,
        reason: '${slotNamesRu[mission.slot] ?? mission.slot}: '
            '${isFreeAgent ? 'свободный агент' : 'клуб готов к переговорам'}; отчёт миссии.',
      );
      candidates.add((rec, score));
    }
    candidates.sort((a, b) => b.$2.compareTo(a.$2));
    return List.unmodifiable([for (final c in candidates.take(limit)) c.$1]);
  }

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
        estimatedMin: max(40, player.overall - 3),
        estimatedMax: min(99, player.overall + 3),
        potentialMin: max(player.overall, player.potential - 4).clamp(40, 99),
        potentialMax: min(99, player.potential + 4),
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
