import 'dart:math';

import '../models/career_state.dart';
import '../models/cohesion.dart';
import '../tactics/tactical_plan.dart';

/// Сыгранность игроков и знакомая тактика.
///
/// За каждый матч парам, реально сыгравшим вместе минуты, добавляются
/// совместные минуты. Уровень пары = 1 − exp(−минуты / 900): около 10 полных
/// матчей дают ~60%, около 25 — ~85%. Значение ограничено 0..1 и используется
/// в движках с небольшим коэффициентом, чтобы не ломать баланс.
class CohesionEngine {
  const CohesionEngine._();

  static const double saturationMinutes = 900;
  static const double tacticSaturationMatches = 8;
  static const int minPairMinutesPerMatch = 10;

  static String pairKey(String a, String b) => a.compareTo(b) <= 0 ? '$a|$b' : '$b|$a';

  /// Уровень сыгранности пары 0..1 (0 — не играли вместе или в разных клубах).
  static double pairLevel(CareerState state, String a, String b) {
    if (a == b) return 1.0;
    final psA = state.players[a];
    final psB = state.players[b];
    if (psA == null || psB == null) return 0.0;
    if (psA.clubId == null || psA.clubId != psB.clubId) return 0.0;
    final pair = state.pairCohesion[pairKey(a, b)];
    if (pair == null || pair.clubId != psA.clubId) return 0.0;
    final level = 1.0 - exp(-pair.sharedMinutes / saturationMinutes);
    return level.clamp(0.0, 1.0);
  }

  /// Средняя сыгранность всех пар в списке игроков (0..1).
  static double teamCohesion(CareerState state, Iterable<String> playerIds) {
    final ids = playerIds.toSet().toList();
    if (ids.length < 2) return 0.0;
    var sum = 0.0;
    var pairs = 0;
    for (var i = 0; i < ids.length; i++) {
      for (var j = i + 1; j < ids.length; j++) {
        sum += pairLevel(state, ids[i], ids[j]);
        pairs++;
      }
    }
    return pairs == 0 ? 0.0 : sum / pairs;
  }

  /// Записывает совместные минуты пар игроков одной команды за матч.
  static void recordTeamMatch(CareerState state, String clubId, Map<String, int> minutes) {
    final ids = minutes.keys.where((id) => (minutes[id] ?? 0) >= 1).toList()..sort();
    for (var i = 0; i < ids.length; i++) {
      for (var j = i + 1; j < ids.length; j++) {
        final shared = min(minutes[ids[i]] ?? 0, minutes[ids[j]] ?? 0);
        if (shared < minPairMinutesPerMatch) continue;
        final key = pairKey(ids[i], ids[j]);
        final existing = state.pairCohesion[key];
        if (existing != null && existing.clubId == clubId) {
          existing.sharedMinutes += shared;
          existing.sharedMatches += 1;
        } else {
          state.pairCohesion[key] = PairCohesion(
            clubId: clubId,
            sharedMinutes: shared,
            sharedMatches: 1,
          );
        }
      }
    }
  }

  static String tacticSignature(TacticalPlan plan) =>
      '${plan.formation}|${plan.mentality}|${plan.pressing}|${plan.tempo}|${plan.width}|'
      '${plan.passingStyle}|${plan.defensiveLine}|${plan.attackFocus}';

  /// Отмечает использование тактики в матче пользователя.
  static void recordTacticUse(CareerState state) {
    final signature = tacticSignature(state.tacticalPlan);
    state.tacticUsage[signature] = (state.tacticUsage[signature] ?? 0) + 1;
  }

  /// Знакомство команды с тактикой 0..1 (растёт с каждым матчем в этой схеме).
  static double tacticFamiliarity(CareerState state, TacticalPlan plan) {
    final count = state.tacticUsage[tacticSignature(plan)] ?? 0;
    if (count <= 0) return 0.0;
    return (1.0 - exp(-count / tacticSaturationMatches)).clamp(0.0, 1.0);
  }

  /// Забывает связи игрока (переход в другой клуб).
  static void forgetPlayer(CareerState state, String playerId) {
    state.pairCohesion.removeWhere((key, _) => key.startsWith('$playerId|') || key.endsWith('|$playerId'));
  }

  /// Чистит устаревшие/слабые связи при смене сезона и трансферах.
  static void prune(CareerState state, {int minMinutes = 90}) {
    state.pairCohesion.removeWhere((key, pair) {
      final parts = key.split('|');
      if (parts.length != 2) return true;
      final a = state.players[parts[0]];
      final b = state.players[parts[1]];
      if (a == null || b == null) return true;
      if (a.clubId == null || a.clubId != b.clubId || pair.clubId != a.clubId) return true;
      return pair.sharedMinutes < minMinutes;
    });
  }
}
