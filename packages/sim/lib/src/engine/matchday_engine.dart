import 'dart:math';

import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';

/// Посещаемость матча: вместимость стадиона с учётом уровня инфраструктуры,
/// заполняемость от репутации клуба и детерминированный разброс по конкретному
/// матчу. Значение используется в отчёте матча и матч-центре; расчёт не зависит
/// от турнирной таблицы, чтобы не замедлять симуляцию тысяч фоновых матчей.
class MatchdayEngine {
  const MatchdayEngine._();

  static int effectiveCapacity(GameData data, CareerState state, String clubId) {
    final club = data.clubById(clubId);
    if (club == null) return 0;
    final stadiumLevel = state.clubState(clubId)?.stadiumLevel ?? 1;
    final capacity = club.capacity ?? 20000;
    return (capacity + (stadiumLevel - 1) * 2500).clamp(1000, 95000).toInt();
  }

  static int attendanceFor({
    required GameData data,
    required CareerState state,
    required String homeClubId,
    required String fixtureId,
  }) {
    final club = data.clubById(homeClubId);
    if (club == null) return 0;
    final capacity = effectiveCapacity(data, state, homeClubId);
    if (capacity <= 0) return 0;
    final baseFill = (0.55 + club.reputation / 250.0).clamp(0.55, 0.98).toDouble();
    final rng = Random(stableHash('attendance|$fixtureId|$homeClubId|${state.season}|${state.careerSeed}'));
    // Небольшой разброс по матчам (ажиотаж, день недели, погода): ±5%.
    final jitter = 0.95 + rng.nextDouble() * 0.10;
    final raw = capacity * baseFill * jitter;
    final minAttendance = max(500, (capacity * 0.35).round());
    return raw.round().clamp(minAttendance, capacity);
  }
}
