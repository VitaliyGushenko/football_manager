/// Роли и индивидуальные указания игроков.
library;

/// Роль игрока в рамках слота: насколько он остаётся в обороне или идёт вперёд.
enum PlayerDuty {
  defend('defend', 'Защита'),
  support('support', 'Поддержка'),
  attack('attack', 'Атака');

  const PlayerDuty(this.key, this.label);

  final String key;
  final String label;

  static PlayerDuty? tryParse(String? key) {
    for (final duty in PlayerDuty.values) {
      if (duty.key == key) return duty;
    }
    return null;
  }
}

/// Роль по умолчанию для позиционного слота.
PlayerDuty defaultDutyForSlot(String slot) {
  switch (slot) {
    case 'CB':
    case 'DM':
      return PlayerDuty.defend;
    case 'AM':
    case 'LW':
    case 'RW':
    case 'ST':
      return PlayerDuty.attack;
    default:
      return PlayerDuty.support;
  }
}

/// Индивидуальное указание игроку. Часть указаний требует параметра:
/// [targetPlayerId] для персональной опеки, [value] для ввода вратаря.
enum IndividualInstruction {
  stayWide(
    'stayWide',
    'Держать ширину',
    'Шире открывается на фланге и растягивает оборону соперника.',
    'Реже оказывается в полуфланге и в центре.',
  ),
  cutInside(
    'cutInside',
    'Смещаться в центр',
    'Добавляет игрока в полуфланг и в зону перед штрафной.',
    'Оголяет свой фланг для контратаки соперника.',
  ),
  runsBehind(
    'runsBehind',
    'Открываться в глубину',
    'Чаще делает рывки за спину защитникам.',
    'Реже участвует в розыгрыше, выше риск потери мяча.',
  ),
  dropDeep(
    'dropDeep',
    'Опускаться глубже',
    'Усиливает опорную зону и помогает выходить из-под прессинга.',
    'Реже угрожает чужим воротам.',
  ),
  holdPosition(
    'holdPosition',
    'Держать позицию',
    'Страхует тылы и сокращает разрывы между линиями.',
    'Реже подключается к атакам.',
  ),
  manMark(
    'manMark',
    'Персонально опекать',
    'Снижает число касаний выбранного игрока соперника в его зоне.',
    'Может оторваться от зоны, чаще фолит и теряет подстраховку.',
  ),
  pressAggressive(
    'pressAggressive',
    'Агрессивнее прессинговать',
    'Чаще вступает в отбор и давит на владеющего мячом.',
    'Быстрее устаёт, чаще фолит и получает карточки.',
  ),
  shootMore(
    'shootMore',
    'Чаще бить',
    'Берёт на себя больше ударов, в том числе из-за штрафной.',
    'Удары становятся менее качественными, владение снижается.',
  ),
  crossMore(
    'crossMore',
    'Чаще навешивать',
    'Чаще доставляет мяч в штрафную верхом.',
    'Теряет владение; нужен перевес в воздухе и адресаты в штрафной.',
  ),
  throughBalls(
    'throughBalls',
    'Искать разрезающий пас',
    'Чаще отдаёт передачи в штрафную на ход партнёрам.',
    'Больше потерь, особенно под плотным прессингом.',
  ),
  dribbleMore(
    'dribbleMore',
    'Чаще идти в обыгрыш',
    'Берёт игру на себя и идёт в обводку против своего опекуна.',
    'Риск потери мяча и контратаки соперника.',
  ),
  easeOffTackle(
    'easeOffTackle',
    'Осторожнее в отборе',
    'Реже идёт в рискованный стык, меньше фолов и карточек.',
    'Меньше выигранных единоборств.',
  ),
  gkDistribution(
    'gkDistribution',
    'Ввод мяча',
    'Меняет начало атак вратарём: коротко через защитников или длинно на форварда.',
    'Короткий ввод рискован под прессингом, длинный чаще теряет владение.',
  );

  const IndividualInstruction(
    this.key,
    this.label,
    this.effectSummary,
    this.riskSummary,
  );

  final String key;
  final String label;
  final String effectSummary;
  final String riskSummary;

  static IndividualInstruction? tryParse(String? key) {
    for (final instruction in IndividualInstruction.values) {
      if (instruction.key == key) return instruction;
    }
    return null;
  }

  bool isAllowedForSlot(String slot) {
    switch (this) {
      case IndividualInstruction.stayWide:
        return const {'LB', 'RB', 'LM', 'RM', 'LW', 'RW'}.contains(slot);
      case IndividualInstruction.cutInside:
        return const {'LW', 'RW', 'LM', 'RM', 'AM'}.contains(slot);
      case IndividualInstruction.runsBehind:
        return const {'ST', 'LW', 'RW', 'AM'}.contains(slot);
      case IndividualInstruction.dropDeep:
        return const {'DM', 'CM', 'AM'}.contains(slot);
      case IndividualInstruction.holdPosition:
        return const {'CB', 'LB', 'RB', 'DM'}.contains(slot);
      case IndividualInstruction.manMark:
        return const {'CB', 'LB', 'RB', 'DM', 'CM'}.contains(slot);
      case IndividualInstruction.pressAggressive:
      case IndividualInstruction.easeOffTackle:
        return slot != 'GK';
      case IndividualInstruction.shootMore:
        return const {'AM', 'LW', 'RW', 'ST'}.contains(slot);
      case IndividualInstruction.crossMore:
        return const {'LB', 'RB', 'LM', 'RM', 'LW', 'RW'}.contains(slot);
      case IndividualInstruction.throughBalls:
        return const {'DM', 'CM', 'AM'}.contains(slot);
      case IndividualInstruction.dribbleMore:
        return const {'LW', 'RW', 'LM', 'RM', 'AM', 'ST'}.contains(slot);
      case IndividualInstruction.gkDistribution:
        return slot == 'GK';
    }
  }
}

/// Максимум индивидуальных указаний на игрока: вратарю — одно, полевым — два.
int instructionLimitForSlot(String slot) => slot == 'GK' ? 1 : 2;

/// Конкретное указание игроку с параметрами.
class PlayerInstruction {
  const PlayerInstruction(this.type, {this.targetPlayerId, this.value});

  const PlayerInstruction.manMark(this.targetPlayerId)
      : type = IndividualInstruction.manMark,
        value = null;

  const PlayerInstruction.gkDistribution(this.value)
      : type = IndividualInstruction.gkDistribution,
        targetPlayerId = null;

  final IndividualInstruction type;
  final String? targetPlayerId;
  final String? value;

  bool get isValid {
    if (type == IndividualInstruction.manMark) {
      return targetPlayerId != null && targetPlayerId!.isNotEmpty;
    }
    if (type == IndividualInstruction.gkDistribution) {
      return value == 'short' || value == 'long';
    }
    return true;
  }

  /// Короткое пояснение для карточки игрока и отчётов.
  String get displayLabel {
    if (type == IndividualInstruction.manMark) {
      return targetPlayerId == null ? type.label : '${type.label}: $targetPlayerId';
    }
    if (type == IndividualInstruction.gkDistribution) {
      return value == 'long' ? '${type.label}: длинный' : '${type.label}: короткий';
    }
    return type.label;
  }

  Map<String, dynamic> toJson() => {
        'type': type.key,
        if (targetPlayerId != null) 'targetPlayerId': targetPlayerId,
        if (value != null) 'value': value,
      };

  /// Мягкое чтение: неизвестные указания пропускаются, а не ломают сейв.
  static PlayerInstruction? tryFromJson(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final type = IndividualInstruction.tryParse(map['type']?.toString());
    if (type == null) return null;
    final instruction = PlayerInstruction(
      type,
      targetPlayerId: map['targetPlayerId']?.toString(),
      value: map['value']?.toString(),
    );
    return instruction.isValid ? instruction : null;
  }

  @override
  String toString() => 'PlayerInstruction(${type.key}${targetPlayerId == null ? '' : ':$targetPlayerId'}${value == null ? '' : ':$value'})';

  @override
  bool operator ==(Object other) =>
      other is PlayerInstruction && other.type == type && other.targetPlayerId == targetPlayerId && other.value == value;

  @override
  int get hashCode => Object.hash(type, targetPlayerId, value);
}

/// Близость позиций: насколько игрок знаком со слотом.
/// 1.0 — естественная позиция, 0.65 — игра вне позиции.
double slotFamiliarity({required List<String> positions, required String primaryPosition, required String slot}) {
  final known = positions.isEmpty ? <String>[primaryPosition] : positions;
  if (known.contains(slot) || primaryPosition == slot) return 1.0;
  if (slot == 'GK') return 0.5;
  if (primaryPosition == 'GK') return 0.5;
  var best = 0.65;
  for (final position in known) {
    final related = _relatedSlots[slot]?[position];
    if (related != null && related > best) best = related;
  }
  return best;
}

String familiarityLabel(double familiarity) {
  if (familiarity >= 0.99) return 'естественная позиция';
  if (familiarity >= 0.80) return 'смежная позиция';
  return 'вне позиции';
}

/// Таблица смежных позиций: слот → {позиция игрока: коэффициент}.
const Map<String, Map<String, double>> _relatedSlots = {
  'GK': {},
  'LB': {'LM': 0.86, 'LW': 0.80, 'CB': 0.78, 'RB': 0.74, 'CM': 0.68},
  'RB': {'RM': 0.86, 'RW': 0.80, 'CB': 0.78, 'LB': 0.74, 'CM': 0.68},
  'CB': {'DM': 0.82, 'LB': 0.78, 'RB': 0.78, 'CM': 0.68},
  'DM': {'CM': 0.92, 'CB': 0.82, 'AM': 0.72},
  'CM': {'DM': 0.92, 'AM': 0.90, 'LM': 0.82, 'RM': 0.82, 'ST': 0.66},
  'AM': {'CM': 0.90, 'LW': 0.84, 'RW': 0.84, 'LM': 0.82, 'RM': 0.82, 'ST': 0.82},
  'LM': {'LW': 0.90, 'LB': 0.86, 'CM': 0.82, 'AM': 0.80},
  'RM': {'RW': 0.90, 'RB': 0.86, 'CM': 0.82, 'AM': 0.80},
  'LW': {'LM': 0.90, 'RW': 0.84, 'ST': 0.82, 'AM': 0.84, 'LB': 0.70},
  'RW': {'RM': 0.90, 'LW': 0.84, 'ST': 0.82, 'AM': 0.84, 'RB': 0.70},
  'ST': {'AM': 0.80, 'LW': 0.78, 'RW': 0.78, 'CM': 0.64},
};

const Map<String, String> instructionValueLabels = {
  'short': 'короткий',
  'long': 'длинный',
};
