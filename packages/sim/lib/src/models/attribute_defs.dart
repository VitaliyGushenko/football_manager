enum AttributeGroup { technical, mental, physical, goalkeeping }

class AttributeDef {
  const AttributeDef(this.key, this.label, this.group);

  final String key;
  final String label;
  final AttributeGroup group;
}

const List<AttributeDef> outfieldAttributeDefs = [
  AttributeDef('finishing', 'Завершение', AttributeGroup.technical),
  AttributeDef('passing', 'Пас', AttributeGroup.technical),
  AttributeDef('dribbling', 'Дриблинг', AttributeGroup.technical),
  AttributeDef('firstTouch', 'Первое касание', AttributeGroup.technical),
  AttributeDef('crossing', 'Навесы', AttributeGroup.technical),
  AttributeDef('tackling', 'Отбор', AttributeGroup.technical),
  AttributeDef('marking', 'Опека', AttributeGroup.technical),
  AttributeDef('heading', 'Игра головой', AttributeGroup.technical),
  AttributeDef('technique', 'Техника', AttributeGroup.technical),
  AttributeDef('longShots', 'Дальние удары', AttributeGroup.technical),
  AttributeDef('anticipation', 'Предвидение', AttributeGroup.mental),
  AttributeDef('composure', 'Хладнокровие', AttributeGroup.mental),
  AttributeDef('concentration', 'Концентрация', AttributeGroup.mental),
  AttributeDef('decisions', 'Решения', AttributeGroup.mental),
  AttributeDef('determination', 'Целеустремлённость', AttributeGroup.mental),
  AttributeDef('offTheBall', 'Игра без мяча', AttributeGroup.mental),
  AttributeDef('positioning', 'Позиционная игра', AttributeGroup.mental),
  AttributeDef('teamwork', 'Командная игра', AttributeGroup.mental),
  AttributeDef('vision', 'Видение поля', AttributeGroup.mental),
  AttributeDef('acceleration', 'Ускорение', AttributeGroup.physical),
  AttributeDef('pace', 'Скорость', AttributeGroup.physical),
  AttributeDef('stamina', 'Выносливость', AttributeGroup.physical),
  AttributeDef('strength', 'Сила', AttributeGroup.physical),
  AttributeDef('agility', 'Ловкость', AttributeGroup.physical),
  AttributeDef('balance', 'Баланс', AttributeGroup.physical),
];

const List<AttributeDef> goalkeeperAttributeDefs = [
  AttributeDef('reflexes', 'Реакция', AttributeGroup.goalkeeping),
  AttributeDef('handling', 'Обработка мяча', AttributeGroup.goalkeeping),
  AttributeDef('oneOnOnes', 'Выходы 1-на-1', AttributeGroup.goalkeeping),
  AttributeDef('aerialReach', 'Игра на выходах', AttributeGroup.goalkeeping),
  AttributeDef('commandOfArea', 'Управление штрафной', AttributeGroup.goalkeeping),
  AttributeDef('kicking', 'Удары от ворот', AttributeGroup.goalkeeping),
  AttributeDef('rushingOut', 'Смелость выходов', AttributeGroup.goalkeeping),
  AttributeDef('communication', 'Взаимодействие с защитой', AttributeGroup.goalkeeping),
  AttributeDef('throwing', 'Ввод мяча руками', AttributeGroup.goalkeeping),
];

const Map<String, String> positionShortRu = {
  'GK': 'ВРТ',
  'CB': 'ЦЗ',
  'LB': 'ЛЗ',
  'RB': 'ПЗ',
  'DM': 'ОПЗ',
  'CM': 'ЦПЗ',
  'AM': 'АПЗ',
  'LM': 'ЛПЗ',
  'RM': 'ППЗ',
  'LW': 'ЛФА',
  'RW': 'ПФА',
  'ST': 'ФРВ',
};

const Map<String, String> positionFullRu = {
  'GK': 'Вратарь',
  'CB': 'Центральный защитник',
  'LB': 'Левый защитник',
  'RB': 'Правый защитник',
  'DM': 'Опорный полузащитник',
  'CM': 'Центральный полузащитник',
  'AM': 'Атакующий полузащитник',
  'LM': 'Левый полузащитник',
  'RM': 'Правый полузащитник',
  'LW': 'Левый вингер',
  'RW': 'Правый вингер',
  'ST': 'Центральный нападающий',
};

const Map<String, String> positionGroupRu = {
  'GK': 'Вратари',
  'DEF': 'Защитники',
  'MID': 'Полузащитники',
  'FWD': 'Нападающие',
};

String positionLabel(String position) => positionShortRu[position] ?? position;

String positionFullLabel(String position) => positionFullRu[position] ?? position;
