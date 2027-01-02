import '../models/formations.dart';
import 'player_instructions.dart';

/// Допустимые акценты атаки.
const List<String> attackFocusKeys = ['balanced', 'center', 'left', 'right'];
const Map<String, String> attackFocusLabelsRu = {
  'balanced': 'Сбалансированно',
  'center': 'Через центр',
  'left': 'Через левый фланг',
  'right': 'Через правый фланг',
};

const List<String> defensiveLineLabelsRu = ['Низкая', 'Средняя', 'Высокая'];

/// Проблема тактического плана (для валидации в конструкторе и при применении).
class TacticalPlanIssue {
  const TacticalPlanIssue({
    required this.code,
    required this.message,
    this.isError = true,
    this.playerId,
  });

  final String code;
  final String message;
  final bool isError;
  final String? playerId;

  @override
  String toString() => '[$code] $message';
}

/// Заранее заданная замена на ближайший матч: на какой минуте выпустить
/// игрока со скамейки и кого заменить. Помощник выполняет её автоматически.
class PlannedSubstitution {
  const PlannedSubstitution({
    required this.minute,
    required this.outPlayerId,
    required this.inPlayerId,
  });

  /// Игровая минута, на которой нужно сделать замену (1–120).
  final int minute;

  /// Кого меняем (id игрока стартового состава).
  final String outPlayerId;

  /// Кто выходит со скамейки (id запасного).
  final String inPlayerId;

  PlannedSubstitution copyWith({int? minute, String? outPlayerId, String? inPlayerId}) =>
      PlannedSubstitution(
        minute: minute ?? this.minute,
        outPlayerId: outPlayerId ?? this.outPlayerId,
        inPlayerId: inPlayerId ?? this.inPlayerId,
      );

  Map<String, dynamic> toJson() => {
        'minute': minute,
        'outPlayerId': outPlayerId,
        'inPlayerId': inPlayerId,
      };

  factory PlannedSubstitution.fromJson(Map<String, dynamic> json) => PlannedSubstitution(
        minute: ((json['minute'] as num?)?.toInt() ?? 60).clamp(1, 120),
        outPlayerId: json['outPlayerId']?.toString() ?? '',
        inPlayerId: json['inPlayerId']?.toString() ?? '',
      );

  @override
  bool operator ==(Object other) =>
      other is PlannedSubstitution &&
      other.minute == minute &&
      other.outPlayerId == outPlayerId &&
      other.inPlayerId == inPlayerId;

  @override
  int get hashCode => Object.hash(minute, outPlayerId, inPlayerId);

  @override
  String toString() => 'PlannedSubstitution($minute\', $outPlayerId -> $inPlayerId)';
}

/// Полный тактический план: схема, состав, командные установки и индивидуальные указания.
///
/// Не зависит от карьеры и данных: это значение можно свободно копировать, сравнивать
/// и применять к матчу или к [CareerState] через `applyTacticalPlan`.
class TacticalPlan {
  TacticalPlan({
    this.formation = '4-3-3',
    List<String>? lineup,
    List<String>? bench,
    this.mentality = 'balanced',
    this.pressing = 1,
    this.tempo = 1,
    this.width = 1,
    this.passingStyle = 1,
    this.defensiveLine = 1,
    this.attackFocus = 'balanced',
    Map<String, PlayerDuty>? playerDuties,
    Map<String, List<PlayerInstruction>>? playerInstructions,
    List<PlannedSubstitution>? plannedSubstitutions,
  })  : lineup = List<String>.unmodifiable(lineup ?? const <String>[]),
        bench = List<String>.unmodifiable(bench ?? const <String>[]),
        plannedSubstitutions =
            List<PlannedSubstitution>.unmodifiable(plannedSubstitutions ?? const <PlannedSubstitution>[]),
        playerDuties = Map<String, PlayerDuty>.unmodifiable(playerDuties ?? const <String, PlayerDuty>{}),
        playerInstructions = Map<String, List<PlayerInstruction>>.unmodifiable({
          if (playerInstructions != null)
            for (final entry in playerInstructions.entries)
              entry.key: List<PlayerInstruction>.unmodifiable(entry.value),
        });

  final String formation;
  final List<String> lineup;
  final List<String> bench;
  final List<PlannedSubstitution> plannedSubstitutions;
  final String mentality;
  final int pressing;
  final int tempo;
  final int width;
  final int passingStyle;
  final int defensiveLine;
  final String attackFocus;
  final Map<String, PlayerDuty> playerDuties;
  final Map<String, List<PlayerInstruction>> playerInstructions;

  List<String> get slots => formationSlots[formation] ?? formationSlots['4-3-3']!;

  String? playerIdAtSlot(int slotIndex) {
    if (slotIndex < 0 || slotIndex >= lineup.length) return null;
    return lineup[slotIndex];
  }

  /// Роль игрока: явное переопределение или роль слота по умолчанию.
  PlayerDuty dutyFor(String playerId, String slot) => playerDuties[playerId] ?? defaultDutyForSlot(slot);

  /// Указания игрока (без фильтра по слоту).
  List<PlayerInstruction> instructionsFor(String playerId) => playerInstructions[playerId] ?? const [];

  /// Указания, допустимые в конкретном слоте (с ограничением количества).
  List<PlayerInstruction> effectiveInstructions(String playerId, String slot) {
    final limit = instructionLimitForSlot(slot);
    final result = <PlayerInstruction>[];
    for (final instruction in instructionsFor(playerId)) {
      if (result.length >= limit) break;
      if (!instruction.isValid) continue;
      if (!instruction.type.isAllowedForSlot(slot)) continue;
      result.add(instruction);
    }
    return result;
  }

  TacticalPlan copyWith({
    String? formation,
    List<String>? lineup,
    List<String>? bench,
    String? mentality,
    int? pressing,
    int? tempo,
    int? width,
    int? passingStyle,
    int? defensiveLine,
    String? attackFocus,
    Map<String, PlayerDuty>? playerDuties,
    Map<String, List<PlayerInstruction>>? playerInstructions,
    List<PlannedSubstitution>? plannedSubstitutions,
  }) {
    return TacticalPlan(
      formation: formation ?? this.formation,
      lineup: lineup ?? this.lineup,
      bench: bench ?? this.bench,
      mentality: mentality ?? this.mentality,
      pressing: pressing ?? this.pressing,
      tempo: tempo ?? this.tempo,
      width: width ?? this.width,
      passingStyle: passingStyle ?? this.passingStyle,
      defensiveLine: defensiveLine ?? this.defensiveLine,
      attackFocus: attackFocus ?? this.attackFocus,
      playerDuties: playerDuties ?? this.playerDuties,
      playerInstructions: playerInstructions ?? this.playerInstructions,
      plannedSubstitutions: plannedSubstitutions ?? this.plannedSubstitutions,
    );
  }

  /// Копия плана с новым списком запланированных замен.
  TacticalPlan withPlannedSubstitutions(List<PlannedSubstitution> subs) =>
      copyWith(plannedSubstitutions: subs);

  /// Возвращает копию с заменённым набором указаний игрока.
  /// Недопустимые для слота указания отбрасываются, лишние — обрезаются.
  TacticalPlan withInstruction(String playerId, String slot, PlayerInstruction instruction) {
    return _replaceInstructions(playerId, slot, [...instructionsFor(playerId), instruction]);
  }

  /// Убирает конкретное указание (по типу, а для опеки — по цели).
  TacticalPlan withoutInstructionType(String playerId, String slot, IndividualInstruction type, {String? targetPlayerId}) {
    final kept = instructionsFor(playerId).where((item) {
      if (item.type != type) return true;
      if (targetPlayerId != null && item.targetPlayerId != targetPlayerId) return true;
      return false;
    }).toList();
    return _replaceInstructions(playerId, slot, kept);
  }

  /// Убирает все указания игрока.
  TacticalPlan clearInstructions(String playerId) {
    final next = Map<String, List<PlayerInstruction>>.of(playerInstructions)..remove(playerId);
    return copyWith(playerInstructions: next);
  }

  TacticalPlan withDuty(String playerId, PlayerDuty duty) {
    final next = Map<String, PlayerDuty>.of(playerDuties)..[playerId] = duty;
    return copyWith(playerDuties: next);
  }

  TacticalPlan withoutDuty(String playerId) {
    final next = Map<String, PlayerDuty>.of(playerDuties)..remove(playerId);
    return copyWith(playerDuties: next);
  }

  TacticalPlan _replaceInstructions(String playerId, String slot, List<PlayerInstruction> raw) {
    final cleaned = <PlayerInstruction>[];
    final limit = instructionLimitForSlot(slot);
    final seen = <String>{};
    for (final item in raw) {
      if (cleaned.length >= limit) break;
      if (!item.isValid) continue;
      if (!item.type.isAllowedForSlot(slot)) continue;
      final key = '${item.type.key}|${item.targetPlayerId ?? ''}|${item.value ?? ''}';
      if (!seen.add(key)) continue;
      cleaned.add(item);
    }
    final next = Map<String, List<PlayerInstruction>>.of(playerInstructions);
    if (cleaned.isEmpty) {
      next.remove(playerId);
    } else {
      next[playerId] = cleaned;
    }
    return copyWith(playerInstructions: next);
  }

  /// Структурная проверка плана. Проверка принадлежности игроков клубу и их
  /// доступности выполняется резолвером состава, когда известны данные карьеры.
  List<TacticalPlanIssue> validate() {
    final issues = <TacticalPlanIssue>[];
    if (!formationSlots.containsKey(formation)) {
      issues.add(TacticalPlanIssue(code: 'formation', message: 'Неизвестная формация: $formation'));
    }
    if (!mentalityKeys.contains(mentality)) {
      issues.add(TacticalPlanIssue(code: 'mentality', message: 'Неизвестная ментальность: $mentality'));
    }
    if (pressing < 0 || pressing > 2) {
      issues.add(const TacticalPlanIssue(code: 'pressing', message: 'Прессинг должен быть в диапазоне 0–2'));
    }
    if (tempo < 0 || tempo > 2) {
      issues.add(const TacticalPlanIssue(code: 'tempo', message: 'Темп должен быть в диапазоне 0–2'));
    }
    if (width < 0 || width > 2) {
      issues.add(const TacticalPlanIssue(code: 'width', message: 'Ширина должна быть в диапазоне 0–2'));
    }
    if (passingStyle < 0 || passingStyle > 2) {
      issues.add(const TacticalPlanIssue(code: 'passingStyle', message: 'Стиль паса должен быть в диапазоне 0–2'));
    }
    if (defensiveLine < 0 || defensiveLine > 2) {
      issues.add(const TacticalPlanIssue(code: 'defensiveLine', message: 'Линия обороны должна быть в диапазоне 0–2'));
    }
    if (!attackFocusKeys.contains(attackFocus)) {
      issues.add(TacticalPlanIssue(code: 'attackFocus', message: 'Неизвестный акцент атаки: $attackFocus'));
    }
    if (lineup.isNotEmpty && lineup.length != 11) {
      issues.add(TacticalPlanIssue(code: 'lineupSize', message: 'В стартовом составе должно быть 11 игроков (сейчас ${lineup.length})'));
    }
    if (lineup.toSet().length != lineup.length) {
      issues.add(const TacticalPlanIssue(code: 'lineupDuplicate', message: 'В стартовом составе есть повторяющиеся игроки'));
    }
    if (bench.length > 7) {
      issues.add(TacticalPlanIssue(code: 'benchSize', message: 'На скамейке может быть не более 7 игроков (сейчас ${bench.length})'));
    }
    if (bench.toSet().length != bench.length) {
      issues.add(const TacticalPlanIssue(code: 'benchDuplicate', message: 'На скамейке есть повторяющиеся игроки'));
    }
    final lineupSet = lineup.toSet();
    for (final id in bench) {
      if (lineupSet.contains(id)) {
        issues.add(TacticalPlanIssue(code: 'benchStarter', message: 'Игрок одновременно в старте и на скамейке', playerId: id));
      }
    }

    final slots = this.slots;
    if (lineup.length == 11) {
      for (var i = 0; i < 11; i++) {
        final playerId = lineup[i];
        final slot = slots[i];
        final raw = playerInstructions[playerId];
        if (raw == null) continue;
        final limit = instructionLimitForSlot(slot);
        if (raw.length > limit) {
          issues.add(TacticalPlanIssue(
            code: 'instructionCount',
            message: 'У игрока больше ${limit == 1 ? 'одного указания' : 'двух указаний'} для слота $slot',
            playerId: playerId,
          ));
        }
        for (final instruction in raw) {
          if (!instruction.isValid) {
            issues.add(TacticalPlanIssue(
              code: 'instructionInvalid',
              message: 'Указание «${instruction.type.label}» заполнено не полностью',
              playerId: playerId,
            ));
          } else if (!instruction.type.isAllowedForSlot(slot)) {
            issues.add(TacticalPlanIssue(
              code: 'instructionSlot',
              message: 'Указание «${instruction.type.label}» недоступно для слота $slot',
              playerId: playerId,
            ));
          } else if (instruction.type == IndividualInstruction.manMark && instruction.targetPlayerId == playerId) {
            issues.add(TacticalPlanIssue(
              code: 'manMarkSelf',
              message: 'Игрок не может опекать сам себя',
              playerId: playerId,
            ));
          }
        }
      }
    }
    return issues;
  }

  /// Только ошибки (без предупреждений).
  List<TacticalPlanIssue> get errors => validate().where((issue) => issue.isError).toList(growable: false);

  Map<String, dynamic> toJson() => {
        'formation': formation,
        'lineup': lineup,
        'bench': bench,
        'mentality': mentality,
        'pressing': pressing,
        'tempo': tempo,
        'width': width,
        'passingStyle': passingStyle,
        'defensiveLine': defensiveLine,
        'attackFocus': attackFocus,
        'playerDuties': {
          for (final entry in playerDuties.entries) entry.key: entry.value.key,
        },
        'playerInstructions': {
          for (final entry in playerInstructions.entries)
            if (entry.value.isNotEmpty) entry.key: entry.value.map((item) => item.toJson()).toList(growable: false),
        },
        if (plannedSubstitutions.isNotEmpty)
          'plannedSubstitutions': plannedSubstitutions.map((item) => item.toJson()).toList(growable: false),
      };

  /// Мягкое чтение плана: неизвестные значения заменяются безопасными по умолчанию.
  factory TacticalPlan.fromJson(Map<String, dynamic> json, {String fallbackFormation = '4-3-3'}) {
    final formation = formationSlots.containsKey(json['formation']) ? json['formation'] as String : fallbackFormation;
    final slots = formationSlots[formation] ?? formationSlots['4-3-3']!;

    final lineup = ((json['lineup'] as List?) ?? const []).map((e) => e.toString()).toList(growable: false);
    final bench = ((json['bench'] as List?) ?? const []).map((e) => e.toString()).take(7).toList(growable: false);

    final duties = <String, PlayerDuty>{};
    final rawDuties = json['playerDuties'];
    if (rawDuties is Map) {
      rawDuties.forEach((key, value) {
        final duty = PlayerDuty.tryParse(value?.toString());
        if (duty != null) duties[key.toString()] = duty;
      });
    }

    final instructions = <String, List<PlayerInstruction>>{};
    final rawInstructions = json['playerInstructions'];
    if (rawInstructions is Map) {
      rawInstructions.forEach((key, value) {
        if (value is! List) return;
        final playerId = key.toString();
        final slotIndex = lineup.indexOf(playerId);
        final slot = slotIndex >= 0 && slotIndex < slots.length ? slots[slotIndex] : null;
        final limit = slot == null ? 2 : instructionLimitForSlot(slot);
        final parsed = <PlayerInstruction>[];
        for (final item in value) {
          if (parsed.length >= limit) break;
          final instruction = PlayerInstruction.tryFromJson(item);
          if (instruction == null) continue;
          if (slot != null && !instruction.type.isAllowedForSlot(slot)) continue;
          if (instruction.type == IndividualInstruction.manMark && instruction.targetPlayerId == playerId) continue;
          parsed.add(instruction);
        }
        if (parsed.isNotEmpty) instructions[playerId] = parsed;
      });
    }

    final plannedSubs = <PlannedSubstitution>[];
    final rawPlanned = json['plannedSubstitutions'];
    if (rawPlanned is List) {
      for (final item in rawPlanned) {
        if (item is! Map) continue;
        final sub = PlannedSubstitution.fromJson(item.cast<String, dynamic>());
        if (sub.outPlayerId.isEmpty || sub.inPlayerId.isEmpty || sub.outPlayerId == sub.inPlayerId) continue;
        if (plannedSubs.length >= 5) break;
        plannedSubs.add(sub);
      }
    }

    return TacticalPlan(
      formation: formation,
      lineup: lineup,
      bench: bench,
      plannedSubstitutions: plannedSubs,
      mentality: mentalityKeys.contains(json['mentality']) ? json['mentality'] as String : 'balanced',
      pressing: ((json['pressing'] as num?)?.toInt() ?? 1).clamp(0, 2),
      tempo: ((json['tempo'] as num?)?.toInt() ?? 1).clamp(0, 2),
      width: ((json['width'] as num?)?.toInt() ?? 1).clamp(0, 2),
      passingStyle: ((json['passingStyle'] as num?)?.toInt() ?? 1).clamp(0, 2),
      defensiveLine: ((json['defensiveLine'] as num?)?.toInt() ?? 1).clamp(0, 2),
      attackFocus: attackFocusKeys.contains(json['attackFocus']) ? json['attackFocus'] as String : 'balanced',
      playerDuties: duties,
      playerInstructions: instructions,
    );
  }

  @override
  String toString() =>
      'TacticalPlan($formation, $mentality, line=$defensiveLine, focus=$attackFocus, instructions=${playerInstructions.length})';
}
