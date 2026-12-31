import '../models/career_state.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/player.dart';
import 'player_instructions.dart';
import 'player_ratings.dart';
import 'tactical_plan.dart';

/// Игрок, поставленный на конкретный слот схемы с ролью и указаниями.
class ResolvedSlot {
  const ResolvedSlot({
    required this.index,
    required this.slot,
    required this.player,
    required this.duty,
    required this.instructions,
    required this.familiarity,
    required this.conditionFactor,
    this.energyFactor = 1.0,
  });

  final int index;
  final String slot;
  final Player player;
  final PlayerDuty duty;
  final List<PlayerInstruction> instructions;

  /// 1.0 — естественная позиция, 0.65 и ниже — вне позиции.
  final double familiarity;

  /// Форма, мораль и свежесть из карьеры (0.80–1.07).
  final double conditionFactor;

  /// Запас сил внутри матча (1.0 — свежий, 0.75 — на пределе).
  final double energyFactor;

  /// Штраф за игру не на своей позиции.
  double get fitFactor => 0.68 + 0.32 * familiarity;

  /// Общий множитель эффективности атрибутов.
  double get effectiveness => fitFactor * conditionFactor * energyFactor;

  bool get isNatural => familiarity >= 0.99;

  ResolvedSlot copyWith({
    Player? player,
    PlayerDuty? duty,
    List<PlayerInstruction>? instructions,
    double? conditionFactor,
    double? energyFactor,
  }) {
    return ResolvedSlot(
      index: index,
      slot: slot,
      player: player ?? this.player,
      duty: duty ?? this.duty,
      instructions: instructions ?? this.instructions,
      familiarity: familiarity,
      conditionFactor: conditionFactor ?? this.conditionFactor,
      energyFactor: energyFactor ?? this.energyFactor,
    );
  }
}

/// Результат проверки пользовательского состава перед матчем.
class LineupValidationResult {
  const LineupValidationResult({
    this.invalidStarters = false,
    this.unknownPlayerIds = const [],
    this.unavailableStarterIds = const [],
    this.unavailableBenchIds = const [],
    this.benchOverlapsStarters = false,
  });

  /// Старт не пустой, но в нём не 11 уникальных игроков.
  final bool invalidStarters;
  final List<String> unknownPlayerIds;
  final List<String> unavailableStarterIds;
  final List<String> unavailableBenchIds;
  final bool benchOverlapsStarters;

  bool get isValid =>
      !invalidStarters &&
      unknownPlayerIds.isEmpty &&
      unavailableStarterIds.isEmpty &&
      unavailableBenchIds.isEmpty &&
      !benchOverlapsStarters;

  bool get hasUnavailable =>
      unavailableStarterIds.isNotEmpty || unavailableBenchIds.isNotEmpty;

  bool get hasUnknown => unknownPlayerIds.isNotEmpty;
}

/// Полностью разрешённый план: кто именно и на каком слоте играет.
class ResolvedTacticalPlan {
  ResolvedTacticalPlan({
    required this.plan,
    required this.clubId,
    required this.slots,
    required this.bench,
    this.autoFilled = false,
    this.unavailablePlayerIds = const [],
  });

  final TacticalPlan plan;
  final String clubId;
  final List<ResolvedSlot> slots;
  final List<Player> bench;

  /// true, если стартовый состав пришлось подбирать автоматически.
  final bool autoFilled;

  /// Игроки из явного состава пользователя, недоступные на момент матча.
  final List<String> unavailablePlayerIds;

  bool get hasUnavailablePlayers => unavailablePlayerIds.isNotEmpty;

  /// Проверяет пользовательский план перед стартом матча: травмированные,
  /// дисквалифицированные, неизвестные игроки и неполный старт блокируют матч.
  static LineupValidationResult validateUserLineup({
    required GameData data,
    required CareerState state,
    required TacticalPlan plan,
  }) {
    if (plan.lineup.isEmpty) return const LineupValidationResult();
    final unknown = <String>[];
    final unavailableStarters = <String>[];
    final unavailableBench = <String>[];
    void check(String id, List<String>? unavailable) {
      final player = data.playerById(id);
      final ps = state.players[id];
      if (player == null || ps == null || ps.clubId != state.clubId) {
        if (!unknown.contains(id)) unknown.add(id);
        return;
      }
      if (!ps.isAvailable) unavailable?.add(id);
    }

    for (final id in plan.lineup) {
      check(id, unavailableStarters);
    }
    for (final id in plan.bench) {
      check(id, unavailableBench);
    }
    final lineupSet = plan.lineup.toSet();
    final invalidStarters =
        plan.lineup.length != 11 || lineupSet.length != 11;
    final benchOverlap = plan.bench.any(lineupSet.contains);
    return LineupValidationResult(
      invalidStarters: invalidStarters,
      unknownPlayerIds: List.unmodifiable(unknown),
      unavailableStarterIds: List.unmodifiable(unavailableStarters),
      unavailableBenchIds: List.unmodifiable(unavailableBench),
      benchOverlapsStarters: benchOverlap,
    );
  }

  String get formation => plan.formation;

  ResolvedSlot? slotByPlayerId(String playerId) {
    for (final slot in slots) {
      if (slot.player.id == playerId) return slot;
    }
    return null;
  }

  ResolvedSlot? slotByIndex(int index) {
    if (index < 0 || index >= slots.length) return null;
    return slots[index];
  }

  List<ResolvedSlot> get outfield => slots.where((slot) => slot.slot != 'GK').toList(growable: false);

  double get averageFamiliarity =>
      slots.isEmpty ? 0 : slots.fold<double>(0, (sum, slot) => sum + slot.familiarity) / slots.length;

  bool get hasNaturalGoalkeeper => slots.any((slot) => slot.slot == 'GK' && slot.familiarity >= 0.99);

  /// Разрешает план в конкретный состав команды.
  ///
  /// [useUserSelection] = true — сначала пытается взять состав из плана (если он
  /// валиден и все игроки доступны), иначе подбирает лучших по пригодности.
  /// Для команд ИИ всегда используется автоподбор с учётом формы и свежести.
  static ResolvedTacticalPlan resolve({
    required GameData data,
    required CareerState state,
    required String clubId,
    required TacticalPlan plan,
    bool useUserSelection = true,
    bool applyCondition = true,
    Map<String, double>? energy,
  }) {
    final roster = <Player>[];
    final rosterById = <String, Player>{};
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      final player = data.playerById(entry.key);
      if (player == null) continue;
      roster.add(player);
      rosterById[player.id] = player;
    }
    if (roster.isEmpty) {
      throw ArgumentError('В клубе $clubId нет игроков для разрешения состава');
    }

    final formation = formationSlots.containsKey(plan.formation) ? plan.formation : '4-3-3';
    final slots = formationSlots[formation]!;
    final available = roster.where((p) => state.players[p.id]?.isAvailable ?? true).toList(growable: false);
    final pool = available.length >= 11 ? available : roster;

    final picked = <int, Player>{};
    var autoFilled = false;
    final unavailableIds = <String>[];
    if (useUserSelection) {
      for (final id in [...plan.lineup, ...plan.bench]) {
        if (rosterById.containsKey(id) &&
            !(state.players[id]?.isAvailable ?? true) &&
            !unavailableIds.contains(id)) {
          unavailableIds.add(id);
        }
      }
    }

    bool lineupShapeUsable(List<String> ids) {
      if (ids.length != 11 || ids.toSet().length != 11) return false;
      for (final id in ids) {
        if (!rosterById.containsKey(id) || state.players[id] == null) return false;
      }
      return true;
    }

    if (useUserSelection && lineupShapeUsable(plan.lineup)) {
      // Явный состав пользователя сохраняем как есть, даже если кто-то
      // травмирован или дисквалифицирован: замена выполняется вручную.
      for (var i = 0; i < 11; i++) {
        picked[i] = rosterById[plan.lineup[i]]!;
      }
    } else {
      autoFilled = true;
      if (!useUserSelection) {
        // ИИ сначала набирает лучших по позиционным группам с учётом свежести,
        // формы и морали, а затем расставляет их по слотам формации.
        picked.addAll(_pickAiLineup(formation, slots, pool, state.players));
      } else {
        final used = <String>{};
        for (var i = 0; i < slots.length; i++) {
          final slot = slots[i];
          Player? best;
          var bestScore = double.negativeInfinity;
          for (final player in pool) {
            if (used.contains(player.id)) continue;
            final score = _autoPickScore(player, slot, state.players[player.id]);
            if (score > bestScore) {
              bestScore = score;
              best = player;
            }
          }
          if (best == null) break;
          used.add(best.id);
          picked[i] = best;
        }
      }
    }

    final resolvedSlots = <ResolvedSlot>[];
    final lineupIds = <String>[];
    for (var i = 0; i < slots.length; i++) {
      final slot = slots[i];
      final player = picked[i];
      if (player == null) continue;
      lineupIds.add(player.id);
      final ps = state.players[player.id];
      final familiarity = slotFamiliarity(
        positions: player.positions,
        primaryPosition: player.primaryPosition,
        slot: slot,
      );
      final resolved = ResolvedSlot(
        index: i,
        slot: slot,
        player: player,
        duty: plan.dutyFor(player.id, slot),
        instructions: List<PlayerInstruction>.unmodifiable(plan.effectiveInstructions(player.id, slot)),
        familiarity: familiarity,
        conditionFactor: applyCondition ? _conditionFactor(ps) : 1.0,
        energyFactor: _energyFactor(energy?[player.id]),
      );
      resolvedSlots.add(resolved);
    }

    // Скамейка: сначала выбранные пользователем, затем лучшие оставшиеся доступные.
    final bench = <Player>[];
    final benchIds = <String>{};
    if (useUserSelection) {
      for (final id in plan.bench) {
        if (bench.length >= 7) break;
        final player = rosterById[id];
        if (player == null || lineupIds.contains(id) || benchIds.contains(id)) continue;
        final ps = state.players[id];
        if (ps != null && !ps.isAvailable) continue;
        bench.add(player);
        benchIds.add(id);
      }
    }
    final rest = available
        .where((p) => !lineupIds.contains(p.id) && !benchIds.contains(p.id))
        .toList()
      ..sort((a, b) => _rotationScore(b, state.players[b.id]).compareTo(_rotationScore(a, state.players[a.id])));
    for (final player in rest) {
      if (bench.length >= 7) break;
      bench.add(player);
      benchIds.add(player.id);
    }
    // В заявке на матч всегда должен быть запасной вратарь: иначе при
    // травме/удалении основного голкипера команда остаётся без замены.
    final hasBenchKeeper = bench.any((p) => p.positionGroup == 'GK');
    if (!hasBenchKeeper) {
      final backupKeepers = available
          .where(
            (p) =>
                p.positionGroup == 'GK' &&
                !lineupIds.contains(p.id) &&
                !benchIds.contains(p.id),
          )
          .toList()
        ..sort((a, b) => _rotationScore(
              b,
              state.players[b.id],
            ).compareTo(_rotationScore(a, state.players[a.id])));
      if (backupKeepers.isNotEmpty) {
        if (bench.length >= 7) {
          final removed = bench.removeLast();
          benchIds.remove(removed.id);
        }
        bench.add(backupKeepers.first);
        benchIds.add(backupKeepers.first.id);
      }
    }

    return ResolvedTacticalPlan(
      plan: plan.copyWith(formation: formation, lineup: useUserSelection && !autoFilled ? plan.lineup : lineupIds),
      clubId: clubId,
      slots: List<ResolvedSlot>.unmodifiable(resolvedSlots),
      bench: List<Player>.unmodifiable(bench),
      autoFilled: autoFilled,
      unavailablePlayerIds: List<String>.unmodifiable(unavailableIds),
    );
  }

  /// Набор состава для ИИ: лучшие по группам с учётом свежести, формы и морали,
  /// затем бережная расстановка по слотам (знакомая позиция важнее).
  static Map<int, Player> _pickAiLineup(
    String formation,
    List<String> slots,
    List<Player> pool,
    Map<String, PlayerState> states,
  ) {
    int countFor(String group) {
      switch (formation) {
        case '4-4-2':
          return group == 'DEF' ? 4 : (group == 'MID' ? 4 : 2);
        case '4-2-3-1':
        case '4-1-4-1':
          return group == 'DEF' ? 4 : (group == 'MID' ? 5 : 1);
        case '3-5-2':
          return group == 'DEF' ? 3 : (group == 'MID' ? 5 : 2);
        case '5-3-2':
          return group == 'DEF' ? 5 : (group == 'MID' ? 3 : 2);
        default:
          return group == 'DEF' ? 4 : (group == 'MID' ? 3 : 3);
      }
    }

    double aiScore(Player p) {
      final ps = states[p.id];
      var score = p.overall.toDouble();
      if (ps != null) {
        if (ps.fitness < 95.0) score -= (95.0 - ps.fitness.clamp(40.0, 100.0)) * 0.55;
        score += ps.form.clamp(-1.0, 1.0) * 1.5;
        score += (ps.morale.clamp(20.0, 95.0) - 65.0) * 0.04;
      }
      return score;
    }

    final remaining = [...pool];
    final selectedByGroup = <String, List<Player>>{'GK': [], 'DEF': [], 'MID': [], 'FWD': []};
    for (final group in const ['GK', 'DEF', 'MID', 'FWD']) {
      final need = group == 'GK' ? 1 : countFor(group);
      final candidates = remaining.where((p) => p.positionGroup == group).toList()
        ..sort((a, b) {
          final byScore = aiScore(b).compareTo(aiScore(a));
          return byScore != 0 ? byScore : b.overall.compareTo(a.overall);
        });
      for (final p in candidates) {
        if (selectedByGroup[group]!.length >= need) break;
        selectedByGroup[group]!.add(p);
        remaining.remove(p);
      }
    }
    // Если в группе не хватило игроков — добираем лучших из оставшихся.
    final selected = <Player>[
      for (final list in selectedByGroup.values) ...list,
    ];
    remaining.sort((a, b) => aiScore(b).compareTo(aiScore(a)));
    for (final p in remaining) {
      if (selected.length >= 11) break;
      selected.add(p);
    }

    final result = <int, Player>{};
    final available = List<Player>.of(selected);
    // Сначала вратарь.
    for (var i = 0; i < slots.length; i++) {
      if (slots[i] != 'GK') continue;
      if (available.isEmpty) break;
      final goalkeepers = available.where((p) => p.positionGroup == 'GK').toList();
      final pick = goalkeepers.isNotEmpty ? goalkeepers.first : available.first;
      result[i] = pick;
      available.remove(pick);
    }
    // Затем каждая группа — на свои слоты по пригодности.
    for (final group in const ['DEF', 'MID', 'FWD']) {
      for (var i = 0; i < slots.length; i++) {
        if (result.containsKey(i)) continue;
        if (slotGroup(slots[i]) != group) continue;
        if (available.isEmpty) break;
        Player? best;
        var bestScore = double.negativeInfinity;
        for (final p in available) {
          final familiarity = slotFamiliarity(positions: p.positions, primaryPosition: p.primaryPosition, slot: slots[i]);
          final score = familiarity * 100.0 + ratingForSlot(p, slots[i]) * 0.35;
          if (score > bestScore) {
            bestScore = score;
            best = p;
          }
        }
        if (best == null) break;
        result[i] = best;
        available.remove(best);
      }
    }
    // Остатки (если группы не совпали со слотами) — в свободные слоты.
    for (var i = 0; i < slots.length && available.isNotEmpty; i++) {
      if (result.containsKey(i)) continue;
      Player? best;
      var bestScore = double.negativeInfinity;
      for (final p in available) {
        final familiarity = slotFamiliarity(positions: p.positions, primaryPosition: p.primaryPosition, slot: slots[i]);
        final score = familiarity * 100.0 + ratingForSlot(p, slots[i]) * 0.35;
        if (score > bestScore) {
          bestScore = score;
          best = p;
        }
      }
      if (best == null) break;
      result[i] = best;
      available.remove(best);
    }
    return result;
  }

  static double _autoPickScore(Player player, String slot, PlayerState? ps) {
    final familiarity = slotFamiliarity(
      positions: player.positions,
      primaryPosition: player.primaryPosition,
      slot: slot,
    );
    var score = familiarity * 52.0 + ratingForSlot(player, slot) * 0.42 + player.overall * 0.22;
    if (ps != null) {
      // Уставший игрок должен уступать место свежему запасному той же позиции:
      // крутая поправка на свежесть повторяет прежнюю ротацию ИИ.
      if (ps.fitness < 95.0) {
        score -= (95.0 - ps.fitness.clamp(40.0, 100.0)) * 0.55;
      }
      score += ps.form.clamp(-1.0, 1.0) * 1.8;
      score += (ps.morale.clamp(20.0, 95.0) - 65.0) * 0.03;
    }
    return score;
  }

  static double _rotationScore(Player player, PlayerState? ps) {
    var score = player.overall.toDouble();
    if (ps != null) {
      score += ps.form.clamp(-1.0, 1.0) * 1.5;
      score += (ps.morale.clamp(20.0, 95.0) - 65.0) * 0.04;
      score -= (100.0 - ps.fitness.clamp(30.0, 100.0)) * 0.15;
    }
    return score;
  }

  static double _conditionFactor(PlayerState? ps) {
    if (ps == null) return 1.0;
    final fitness = ps.fitness.clamp(0.0, 100.0) / 100.0;
    final morale = ((ps.morale - 65.0) / 35.0).clamp(-1.0, 1.0);
    final form = ps.form.clamp(-1.0, 1.0);
    return (0.88 + 0.12 * fitness + 0.035 * morale + 0.02 * form).clamp(0.80, 1.07).toDouble();
  }

  static double _energyFactor(double? energy) {
    if (energy == null) return 1.0;
    final value = energy.clamp(0.0, 100.0) / 100.0;
    return (0.75 + 0.25 * value).clamp(0.75, 1.0).toDouble();
  }
}
