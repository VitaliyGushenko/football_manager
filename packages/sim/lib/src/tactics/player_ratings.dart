import '../models/player.dart';

/// Сырое значение атрибута игрока (для вратарей — из блока goalkeeping).
double attr(Player player, String key) {
  final value = player.goalkeeping[key] ?? player.attributes[key] ?? player.overall;
  return value.toDouble();
}

double heightFactor(Player player) {
  if (player.heightCm <= 0) return 0.5;
  return ((player.heightCm - 165) / 35).clamp(0.0, 1.0).toDouble();
}

/// Завершение и игра в штрафной.
double attackRating(Player p) =>
    0.24 * attr(p, 'finishing') +
    0.15 * attr(p, 'offTheBall') +
    0.12 * attr(p, 'composure') +
    0.10 * attr(p, 'acceleration') +
    0.10 * attr(p, 'pace') +
    0.10 * attr(p, 'dribbling') +
    0.08 * attr(p, 'technique') +
    0.06 * attr(p, 'heading') +
    0.05 * attr(p, 'longShots');

/// Создание моментов и последний пас.
double creationRating(Player p) =>
    0.22 * attr(p, 'passing') +
    0.20 * attr(p, 'vision') +
    0.13 * attr(p, 'technique') +
    0.11 * attr(p, 'firstTouch') +
    0.10 * attr(p, 'decisions') +
    0.08 * attr(p, 'dribbling') +
    0.08 * attr(p, 'crossing') +
    0.08 * attr(p, 'offTheBall');

/// Оборона: отбор, опека, позиционная игра.
double defenseRating(Player p) =>
    0.18 * attr(p, 'tackling') +
    0.18 * attr(p, 'marking') +
    0.15 * attr(p, 'positioning') +
    0.11 * attr(p, 'anticipation') +
    0.08 * attr(p, 'concentration') +
    0.08 * attr(p, 'heading') +
    0.08 * attr(p, 'strength') +
    0.06 * attr(p, 'pace') +
    0.05 * attr(p, 'balance') +
    0.03 * attr(p, 'teamwork');

/// Прессинг и работа без мяча.
double pressRating(Player p) =>
    0.22 * attr(p, 'stamina') +
    0.18 * attr(p, 'teamwork') +
    0.15 * attr(p, 'determination') +
    0.13 * attr(p, 'tackling') +
    0.10 * attr(p, 'anticipation') +
    0.08 * attr(p, 'acceleration') +
    0.07 * attr(p, 'pace') +
    0.07 * attr(p, 'positioning');

/// Владение и контроль мяча.
double possessionRating(Player p) =>
    0.22 * attr(p, 'passing') +
    0.16 * attr(p, 'firstTouch') +
    0.14 * attr(p, 'technique') +
    0.16 * attr(p, 'vision') +
    0.12 * attr(p, 'decisions') +
    0.08 * attr(p, 'composure') +
    0.06 * attr(p, 'teamwork') +
    0.06 * attr(p, 'stamina');

/// Выход из обороны и продвижение мяча.
double buildUpRating(Player p) =>
    0.25 * attr(p, 'passing') +
    0.15 * attr(p, 'vision') +
    0.12 * attr(p, 'firstTouch') +
    0.10 * attr(p, 'technique') +
    0.12 * attr(p, 'decisions') +
    0.10 * attr(p, 'composure') +
    0.08 * attr(p, 'dribbling') +
    0.04 * attr(p, 'offTheBall') +
    0.04 * attr(p, 'teamwork');

/// Качество удара.
double finishingRating(Player p) =>
    0.55 * attr(p, 'finishing') + 0.25 * attr(p, 'composure') + 0.10 * attr(p, 'technique') + 0.10 * attr(p, 'longShots');

/// Игра в воздухе.
double aerialRating(Player p) =>
    0.40 * attr(p, 'heading') +
    0.24 * attr(p, 'strength') +
    0.14 * 100 * heightFactor(p) +
    0.10 * attr(p, 'anticipation') +
    0.06 * attr(p, 'offTheBall') +
    0.06 * attr(p, 'composure');

/// Дисциплина (чем выше, тем меньше риск фолов и карточек).
double disciplineRating(Player p) =>
    0.35 * attr(p, 'decisions') +
    0.25 * attr(p, 'concentration') +
    0.20 * attr(p, 'composure') +
    0.20 * attr(p, 'teamwork');

/// Выносливость и способность держать темп.
double staminaRating(Player p) =>
    0.55 * attr(p, 'stamina') + 0.20 * attr(p, 'determination') + 0.15 * attr(p, 'teamwork') + 0.10 * attr(p, 'acceleration');

/// Обыгрыш один в один.
double dribbleRating(Player p) =>
    0.35 * attr(p, 'dribbling') +
    0.25 * attr(p, 'agility') +
    0.15 * attr(p, 'acceleration') +
    0.15 * attr(p, 'technique') +
    0.10 * attr(p, 'balance');

/// Отбор и готовность встретить дриблёра.
double tackleRating(Player p) =>
    0.35 * attr(p, 'tackling') +
    0.25 * attr(p, 'marking') +
    0.15 * attr(p, 'strength') +
    0.15 * attr(p, 'anticipation') +
    0.10 * attr(p, 'pace');

/// Вратарские качества.
double goalkeeperRating(Player p) =>
    0.22 * attr(p, 'reflexes') +
    0.18 * attr(p, 'handling') +
    0.10 * attr(p, 'oneOnOnes') +
    0.10 * attr(p, 'aerialReach') +
    0.10 * attr(p, 'commandOfArea') +
    0.10 * attr(p, 'positioning') +
    0.05 * attr(p, 'kicking') +
    0.05 * attr(p, 'rushingOut') +
    0.05 * attr(p, 'communication') +
    0.05 * attr(p, 'throwing');

/// Базовая оценка игрока для слота (используется при автоподборе состава).
double ratingForSlot(Player p, String slot) {
  switch (slot) {
    case 'GK':
      return goalkeeperRating(p);
    case 'CB':
    case 'LB':
    case 'RB':
      return 0.70 * defenseRating(p) + 0.30 * pressRating(p);
    case 'DM':
      return 0.45 * defenseRating(p) + 0.30 * possessionRating(p) + 0.25 * pressRating(p);
    case 'CM':
      return 0.50 * possessionRating(p) + 0.25 * defenseRating(p) + 0.25 * pressRating(p);
    case 'AM':
      return 0.45 * creationRating(p) + 0.35 * attackRating(p) + 0.20 * possessionRating(p);
    case 'LM':
    case 'RM':
      return 0.40 * possessionRating(p) + 0.30 * creationRating(p) + 0.30 * pressRating(p);
    case 'LW':
    case 'RW':
      return 0.40 * attackRating(p) + 0.35 * creationRating(p) + 0.25 * dribbleRating(p);
    case 'ST':
      return 0.55 * attackRating(p) + 0.25 * finishingRating(p) + 0.20 * possessionRating(p);
    default:
      return attackRating(p);
  }
}
