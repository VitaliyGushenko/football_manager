/// Формации и позиционные слоты для тактического экрана и матч-движка.
const List<String> formationNames = [
  '4-3-3',
  '4-2-3-1',
  '4-4-2',
  '4-1-4-1',
  '3-5-2',
  '5-3-2',
];

const Map<String, List<String>> formationSlots = {
  '4-3-3': ['GK', 'LB', 'CB', 'CB', 'RB', 'CM', 'CM', 'CM', 'LW', 'ST', 'RW'],
  '4-2-3-1': ['GK', 'LB', 'CB', 'CB', 'RB', 'DM', 'DM', 'AM', 'AM', 'AM', 'ST'],
  '4-4-2': ['GK', 'LB', 'CB', 'CB', 'RB', 'LM', 'CM', 'CM', 'RM', 'ST', 'ST'],
  '4-1-4-1': ['GK', 'LB', 'CB', 'CB', 'RB', 'DM', 'LM', 'CM', 'CM', 'RM', 'ST'],
  '3-5-2': ['GK', 'CB', 'CB', 'CB', 'LM', 'CM', 'DM', 'CM', 'RM', 'ST', 'ST'],
  '5-3-2': ['GK', 'LB', 'CB', 'CB', 'CB', 'RB', 'CM', 'CM', 'CM', 'ST', 'ST'],
};

const List<String> mentalityKeys = ['defensive', 'cautious', 'balanced', 'positive', 'attacking'];
const Map<String, String> mentalityLabelsRu = {
  'defensive': 'Оборонительная',
  'cautious': 'Осторожная',
  'balanced': 'Сбалансированная',
  'positive': 'Позитивная',
  'attacking': 'Атакующая',
};

const List<String> pressingLabelsRu = ['Низкий', 'Средний', 'Высокий'];
const List<String> tempoLabelsRu = ['Низкий', 'Средний', 'Высокий'];
const List<String> widthLabelsRu = ['Узкая', 'Обычная', 'Широкая'];
const List<String> passingStyleLabelsRu = ['Короткий', 'Смешанный', 'Длинный'];

String slotGroup(String slot) {
  if (slot == 'GK') return 'GK';
  if (const {'LB', 'CB', 'RB'}.contains(slot)) return 'DEF';
  if (const {'DM', 'CM', 'AM', 'LM', 'RM'}.contains(slot)) return 'MID';
  return 'FWD';
}

List<String> formationLines(String formation) {
  final slots = formationSlots[formation] ?? formationSlots['4-3-3']!;
  return slots;
}
