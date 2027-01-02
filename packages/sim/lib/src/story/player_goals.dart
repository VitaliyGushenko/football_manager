import 'dart:math';

import '../engine/league_table.dart';
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';
import 'player_persona.dart';
import 'relations.dart';

/// Тип личной цели игрока на сезон.
enum PlayerGoalType { minutes, contract, captaincy, bigClub, goals, recovery, mentor, trophy }

extension PlayerGoalTypeInfo on PlayerGoalType {
  String get key => name;

  static PlayerGoalType parse(String? value) {
    for (final type in PlayerGoalType.values) {
      if (type.name == value) return type;
    }
    return PlayerGoalType.minutes;
  }
}

/// Личная цель игрока: чего он хочет добиться и насколько близок к этому.
class PlayerGoal {
  PlayerGoal({
    required this.type,
    required this.label,
    required this.target,
    this.progress = 0,
    this.deadline = '',
    this.status = 'active',
  });

  final PlayerGoalType type;

  /// Короткая формулировка цели для профиля: «Закрепиться в основе».
  final String label;

  /// Целевое значение (зависит от типа): число матчей в старте, голов,
  /// исходный контракт, id клуба и т.п.
  final String target;

  /// Прогресс 0..100.
  int progress;

  /// ISO-дата, после которой незакрытая цель считается проваленной.
  final String deadline;

  /// `active` | `done` | `failed`.
  String status;

  bool get isActive => status == 'active';

  factory PlayerGoal.fromJson(Map<String, dynamic> json) => PlayerGoal(
        type: PlayerGoalTypeInfo.parse(json['type'] as String?),
        label: json['label'] as String? ?? '',
        target: json['target'] as String? ?? '',
        progress: ((json['progress'] as num?)?.toInt() ?? 0).clamp(0, 100),
        deadline: json['deadline'] as String? ?? '',
        status: json['status'] as String? ?? 'active',
      );

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'label': label,
        'target': target,
        'progress': progress.clamp(0, 100),
        if (deadline.isNotEmpty) 'deadline': deadline,
        'status': status,
      };

  String get progressLine {
    final percent = progress.clamp(0, 100);
    return '$label · $percent%';
  }
}

/// Итог обновления цели: выполнена или провалена.
class PlayerGoalUpdate {
  const PlayerGoalUpdate({required this.playerId, required this.goal, required this.outcome});

  final String playerId;
  final PlayerGoal goal;

  /// `done` | `failed`.
  final String outcome;

  bool get completed => outcome == 'done';
  bool get failed => outcome == 'failed';
}

/// Движок личных целей игроков клуба пользователя.
class PlayerGoalsEngine {
  const PlayerGoalsEngine._();

  static const int maxActive = 6;
  static const int maxStored = 12;
  static const int defaultDurationDays = 120;

  static String _isoPlus(DateTime date, int days) {
    final next = DateTime(date.year, date.month, date.day).add(Duration(days: days));
    return isoDate(next);
  }

  static PlayerGoal? goalOf(CareerState state, String playerId) => state.playerGoals[playerId];

  static int activeCount(CareerState state) =>
      state.playerGoals.values.where((goal) => goal.isActive).length;

  /// Пересчёт целей (по понедельникам или принудительно): прогресс, финализация,
  /// подбор новых целей для состава. Возвращает только что завершённые цели.
  static List<PlayerGoalUpdate> refresh(
    GameData data,
    CareerState state,
    DateTime date, {
    bool force = false,
  }) {
    if (state.clubId.isEmpty) return const [];
    final today = isoDate(date);
    final updates = <PlayerGoalUpdate>[];
    final finished = <String>[];

    for (final entry in state.playerGoals.entries.toList()) {
      final playerId = entry.key;
      final goal = entry.value;
      if (!goal.isActive) {
        finished.add(playerId);
        continue;
      }
      final ps = state.players[playerId];
      if (ps == null || ps.clubId != state.clubId) {
        finished.add(playerId);
        continue;
      }
      final player = data.playerById(playerId);
      if (player == null) {
        finished.add(playerId);
        continue;
      }
      final update = _evaluate(data, state, player, ps, goal, today);
      if (update != null) {
        updates.add(update);
        finished.add(playerId);
      }
    }
    for (final id in finished) {
      state.playerGoals.remove(id);
    }

    final shouldPick = force || date.weekday == DateTime.monday || state.playerGoals.isEmpty;
    if (shouldPick) {
      // Игроку, только что закрывшему цель, новую в этот же день не выдаём.
      _pickGoals(data, state, date, today, exclude: finished.toSet());
    }
    _trim(state);
    return updates;
  }

  /// Быстрое обновление прогресса без подбора новых целей (после матча).
  static List<PlayerGoalUpdate> onMatch(GameData data, CareerState state, DateTime date) {
    if (state.clubId.isEmpty) return const [];
    final today = isoDate(date);
    final updates = <PlayerGoalUpdate>[];
    final finished = <String>[];
    for (final entry in state.playerGoals.entries.toList()) {
      final goal = entry.value;
      if (!goal.isActive) continue;
      final ps = state.players[entry.key];
      final player = data.playerById(entry.key);
      if (ps == null || player == null) continue;
      final update = _evaluate(data, state, player, ps, goal, today);
      if (update != null) {
        updates.add(update);
        finished.add(entry.key);
      }
    }
    for (final id in finished) {
      state.playerGoals.remove(id);
    }
    return updates;
  }

  static PlayerGoalUpdate? _evaluate(
    GameData data,
    CareerState state,
    Player player,
    PlayerState ps,
    PlayerGoal goal,
    String today,
  ) {
    bool expired() => goal.deadline.isNotEmpty && today.compareTo(goal.deadline) > 0;

    var done = false;
    var failed = false;
    switch (goal.type) {
      case PlayerGoalType.minutes:
        final targetStarts = max(1, int.tryParse(goal.target) ?? 8);
        goal.progress = ((ps.starts / targetStarts) * 100).round().clamp(0, 100);
        done = ps.starts >= targetStarts;
      case PlayerGoalType.goals:
        final targetGoals = max(1, int.tryParse(goal.target) ?? 10);
        goal.progress = ((ps.goals / targetGoals) * 100).round().clamp(0, 100);
        done = ps.goals >= targetGoals;
      case PlayerGoalType.contract:
        // Цель выполнена, если контракт продлён (дата окончания изменилась).
        done = ps.contractUntil != goal.target && ps.contractUntil.compareTo(goal.target) > 0;
        goal.progress = done ? 100 : 20;
      case PlayerGoalType.captaincy:
        done = state.captainId == player.id;
        goal.progress = done ? 100 : 10;
      case PlayerGoalType.recovery:
        final total = max(1, int.tryParse(goal.target) ?? 4);
        if (ps.injuryWeeks <= 0 && ps.isAvailable) {
          done = true;
          goal.progress = 100;
        } else {
          goal.progress = ((1 - ps.injuryWeeks / total) * 100).round().clamp(0, 99);
        }
      case PlayerGoalType.mentor:
        var promoted = 0;
        for (final entry in state.players.entries) {
          final other = entry.value;
          if (other.clubId != state.clubId || entry.key == player.id) continue;
          final otherPlayer = data.playerById(entry.key);
          if (otherPlayer == null || otherPlayer.age > 21) continue;
          if (other.appearances >= 3) promoted++;
        }
        final target = max(1, int.tryParse(goal.target) ?? 2);
        goal.progress = ((promoted / target) * 100).round().clamp(0, 100);
        done = promoted >= target;
      case PlayerGoalType.trophy:
        final archive = state.seasonHistory.isEmpty ? null : state.seasonHistory.last;
        if (archive != null && archive.competitions.values.any((c) => c.winnerClubId == state.clubId)) {
          done = true;
          goal.progress = 100;
        } else {
          goal.progress = max(goal.progress, 20);
        }
      case PlayerGoalType.bigClub:
        // Цель — перейти в клуб выше по репутации (или получить предложение).
        done = ps.clubId != goal.target;
        goal.progress = done ? 100 : 15;
    }

    if (!done && goal.type != PlayerGoalType.trophy && expired()) {
      failed = ps.clubId == state.clubId;
    }
    if (done) {
      goal.status = 'done';
      goal.progress = 100;
      return PlayerGoalUpdate(playerId: player.id, goal: goal, outcome: 'done');
    }
    if (failed) {
      goal.status = 'failed';
      return PlayerGoalUpdate(playerId: player.id, goal: goal, outcome: 'failed');
    }
    return null;
  }

  static void _pickGoals(
    GameData data,
    CareerState state,
    DateTime date,
    String today, {
    Set<String> exclude = const <String>{},
  }) {
    final active = activeCount(state);
    var slots = maxActive - active;
    if (slots <= 0) return;
    final squad = RelationsEngine.squadIds(data, state);
    if (squad.isEmpty) return;
    final clubState = state.clubState(state.clubId);
    final matches = clubState?.matchesPlayed ?? 0;
    final rng = Random(stableHash('goals_v1|${state.careerSeed}|$today|${state.season}'));
    final candidates = <_GoalCandidate>[];
    final youthCount = state.players.values
        .where((ps) => ps.clubId == state.clubId && ps.isYouth)
        .length;

    for (final id in squad) {
      if (state.playerGoals.containsKey(id) || exclude.contains(id)) continue;
      final player = data.playerById(id);
      final ps = state.players[id];
      if (player == null || ps == null || !ps.isAvailable) continue;
      final persona = PlayerPersonaEngine.of(player);
      final candidate = _candidateFor(
        data: data,
        state: state,
        player: player,
        ps: ps,
        persona: persona,
        matches: matches,
        youthCount: youthCount,
        today: today,
        rng: rng,
      );
      if (candidate != null) candidates.add(candidate);
    }
    candidates.sort((a, b) {
      final byPriority = b.priority.compareTo(a.priority);
      if (byPriority != 0) return byPriority;
      return a.playerId.compareTo(b.playerId);
    });
    for (final candidate in candidates) {
      if (slots <= 0) break;
      if (state.playerGoals.containsKey(candidate.playerId)) continue;
      state.playerGoals[candidate.playerId] = candidate.goal;
      slots--;
    }
  }

  static _GoalCandidate? _candidateFor({
    required GameData data,
    required CareerState state,
    required Player player,
    required PlayerState ps,
    required PlayerPersona persona,
    required int matches,
    required int youthCount,
    required String today,
    required Random rng,
  }) {
    final deadline = _isoPlus(parseIsoDate(today.isEmpty ? isoDate(state.date) : today), defaultDurationDays);
    // Приоритет выше — цель интереснее и важнее для истории.
    if (ps.injuryWeeks > 0 && ps.injuryTotalWeeks >= 3) {
      return _GoalCandidate(
        player.id,
        95,
        PlayerGoal(
          type: PlayerGoalType.recovery,
          label: 'Вернуться после травмы',
          target: '${max(3, ps.injuryTotalWeeks)}',
          deadline: deadline,
        ),
      );
    }
    final contractDate = DateTime.tryParse(ps.contractUntil);
    final contractDays = contractDate == null
        ? 999
        : contractDate.difference(parseIsoDate(today)).inDays;
    if (contractDays <= 270 && contractDays >= -30) {
      return _GoalCandidate(
        player.id,
        85,
        PlayerGoal(
          type: PlayerGoalType.contract,
          label: 'Подписать новый контракт',
          target: ps.contractUntil,
          deadline: deadline,
        ),
      );
    }
    if (persona.archetype == PersonaArchetype.leader &&
        player.age >= 24 &&
        state.captainId != null &&
        state.captainId != player.id) {
      return _GoalCandidate(
        player.id,
        75,
        PlayerGoal(
          type: PlayerGoalType.captaincy,
          label: 'Стать капитаном команды',
          target: 'captain',
          deadline: deadline,
        ),
      );
    }
    if (player.positionGroup == 'FWD' && (ps.goals >= 3 || player.age <= 27)) {
      final target = (ps.goals >= 3 ? ps.goals + 5 : max(8, ps.goals + 10)) + rng.nextInt(4);
      return _GoalCandidate(
        player.id,
        70,
        PlayerGoal(
          type: PlayerGoalType.goals,
          label: 'Забить $target ${target % 10 == 1 && target % 100 != 11 ? 'гол' : (target % 10 >= 2 && target % 10 <= 4 && (target % 100 < 12 || target % 100 > 14) ? 'гола' : 'голов')}',
          target: '$target',
          progress: ((ps.goals / target) * 100).round().clamp(0, 99),
          deadline: deadline,
        ),
      );
    }
    if (player.age <= 24 && (matches < 3 || ps.starts * 2 < matches)) {
      final targetStarts = max(6, (matches / 2).ceil());
      return _GoalCandidate(
        player.id,
        65,
        PlayerGoal(
          type: PlayerGoalType.minutes,
          label: 'Закрепиться в основе',
          target: '$targetStarts',
          progress: ((ps.starts / targetStarts) * 100).round().clamp(0, 99),
          deadline: deadline,
        ),
      );
    }
    if (persona.archetype == PersonaArchetype.mentor && youthCount >= 1) {
      return _GoalCandidate(
        player.id,
        55,
        PlayerGoal(
          type: PlayerGoalType.mentor,
          label: 'Подтянуть молодёжь в основу',
          target: '2',
          deadline: deadline,
        ),
      );
    }
    if (state.transferListed.contains(player.id) || persona.ambition >= 70) {
      if (persona.ambition >= 72 && (state.transferListed.contains(player.id) || ps.appearances >= 5)) {
        return _GoalCandidate(
          player.id,
          50,
          PlayerGoal(
            type: PlayerGoalType.bigClub,
            label: 'Шагнуть в клуб выше',
            target: state.clubId,
            deadline: deadline,
          ),
        );
      }
    }
    if (state.boardConfidence >= 55 && matches >= 12) {
      final table = _userPosition(data, state);
      if (table != null && table <= 3) {
        return _GoalCandidate(
          player.id,
          45,
          PlayerGoal(
            type: PlayerGoalType.trophy,
            label: 'Побороться за титул',
            target: state.season,
            deadline: deadline,
          ),
        );
      }
    }
    return null;
  }

  static int? _userPosition(GameData data, CareerState state) {
    final club = data.clubById(state.clubId);
    if (club == null) return null;
    final table = LeagueTable.compute(data, state, club.leagueId);
    final index = table.indexWhere((row) => row.clubId == state.clubId);
    return index < 0 ? null : index + 1;
  }

  static void _trim(CareerState state) {
    if (state.playerGoals.length <= maxStored) return;
    final finished = state.playerGoals.entries
        .where((e) => !e.value.isActive)
        .map((e) => e.key)
        .toList();
    for (final id in finished) {
      if (state.playerGoals.length <= maxStored) break;
      state.playerGoals.remove(id);
    }
    while (state.playerGoals.length > maxStored) {
      final key = state.playerGoals.keys.first;
      state.playerGoals.remove(key);
    }
  }
}

class _GoalCandidate {
  const _GoalCandidate(this.playerId, this.priority, this.goal);

  final String playerId;
  final int priority;
  final PlayerGoal goal;
}
