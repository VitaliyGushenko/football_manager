import 'dart:math';

import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';

/// Серия послематчевых пенальти: результат зависит от силы бьющих и вратаря
/// соперника, а не от простого случайного броска.
class PenaltyShootout {
  const PenaltyShootout._();

  static double _finishingRating(GameData data, CareerState state, String clubId) {
    final candidates = <Player>[];
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      final player = data.playerById(entry.key);
      if (player == null || player.isGoalkeeper) continue;
      candidates.add(player);
    }
    if (candidates.isEmpty) {
      return (data.clubById(clubId)?.reputation ?? 60).toDouble();
    }
    candidates.sort((a, b) {
      double score(Player p) =>
          (p.attributes['finishing'] ?? p.overall) * 0.6 +
          (p.attributes['composure'] ?? p.overall) * 0.25 +
          p.overall * 0.15;
      return score(b).compareTo(score(a));
    });
    final top = candidates.take(5).toList();
    var sum = 0.0;
    for (final p in top) {
      sum += (p.attributes['finishing'] ?? p.overall) * 0.6 +
          (p.attributes['composure'] ?? p.overall) * 0.25 +
          p.overall * 0.15;
    }
    return sum / top.length;
  }

  static double _keeperRating(GameData data, CareerState state, String clubId) {
    Player? best;
    var bestScore = -1.0;
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      final player = data.playerById(entry.key);
      if (player == null || !player.isGoalkeeper) continue;
      final score = (player.goalkeeping['reflexes'] ?? player.overall) * 0.5 +
          (player.goalkeeping['handling'] ?? player.overall) * 0.25 +
          player.overall * 0.25;
      if (score > bestScore) {
        bestScore = score;
        best = player;
      }
    }
    if (best != null) return bestScore;
    return _finishingRating(data, state, clubId) - 6.0;
  }

  /// Голы, забитые в дополнительное время (0 или 1 на команду).
  static ({int homeGoals, int awayGoals}) extraTimeGoals({
    required GameData data,
    required CareerState state,
    required String homeClubId,
    required String awayClubId,
    required String seedTag,
  }) {
    final rng = Random(stableHash('et|$seedTag|$homeClubId|$awayClubId|${state.careerSeed}'));
    final homeKick = _finishingRating(data, state, homeClubId);
    final awayKick = _finishingRating(data, state, awayClubId);
    final homeKeeper = _keeperRating(data, state, homeClubId);
    final awayKeeper = _keeperRating(data, state, awayClubId);
    final homeChance = (0.14 + (homeKick - awayKeeper) / 320.0).clamp(0.05, 0.30).toDouble();
    final awayChance = (0.14 + (awayKick - homeKeeper) / 320.0).clamp(0.05, 0.30).toDouble();
    return (
      homeGoals: rng.nextDouble() < homeChance ? 1 : 0,
      awayGoals: rng.nextDouble() < awayChance ? 1 : 0,
    );
  }

  /// Whether a shootout is already decided after the latest kick. Covers the
  /// best-of-five early clinch and the sudden-death rounds (one kick each).
  static bool isDecided({
    required int homeScore,
    required int awayScore,
    required int homeKicks,
    required int awayKicks,
  }) {
    if (homeKicks < 5 || awayKicks < 5) {
      final remainingHome = max(0, 5 - homeKicks);
      final remainingAway = max(0, 5 - awayKicks);
      return homeScore > awayScore + remainingAway ||
          awayScore > homeScore + remainingHome;
    }
    return homeKicks == awayKicks && homeScore != awayScore;
  }

  /// Возвращает счёт серии (голы хозяев, голы гостей). Ничья невозможна.
  static (int home, int away) simulate({
    required GameData data,
    required CareerState state,
    required String homeClubId,
    required String awayClubId,
    required String seedTag,
  }) {
    final rng = Random(stableHash('pen|$seedTag|$homeClubId|$awayClubId|${state.careerSeed}'));
    final homeKick = _finishingRating(data, state, homeClubId);
    final awayKick = _finishingRating(data, state, awayClubId);
    final homeKeeper = _keeperRating(data, state, homeClubId);
    final awayKeeper = _keeperRating(data, state, awayClubId);
    final homeChance = (0.74 + (homeKick - awayKeeper) / 220.0).clamp(0.55, 0.92).toDouble();
    final awayChance = (0.74 + (awayKick - homeKeeper) / 220.0).clamp(0.55, 0.92).toDouble();

    var home = 0;
    var away = 0;
    for (var i = 0; i < 5; i++) {
      if (rng.nextDouble() < homeChance) home++;
      if (rng.nextDouble() < awayChance) away++;
    }
    // Внезапная смерть: пары ударов до первого преимущества.
    var round = 0;
    while (home == away && round < 15) {
      round++;
      final homeScores = rng.nextDouble() < homeChance * 0.96;
      final awayScores = rng.nextDouble() < awayChance * 0.96;
      if (homeScores) home++;
      if (awayScores) away++;
    }
    if (home == away) {
      if (rng.nextBool()) {
        home++;
      } else {
        away++;
      }
    }
    return (home, away);
  }
}
