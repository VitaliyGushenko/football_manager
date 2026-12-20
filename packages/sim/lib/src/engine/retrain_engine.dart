import '../models/attribute_defs.dart';
import '../models/career_state.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/player.dart';
import '../tactics/player_instructions.dart';
import '../tactics/player_ratings.dart';
import 'training_engine.dart';
import 'value_estimator.dart';

/// Ключевые качества, на которые опирается оценка позиции.
const Map<String, List<String>> positionKeyAttributes = {
  'GK': [
    'reflexes',
    'handling',
    'oneOnOnes',
    'aerialReach',
    'commandOfArea',
    'positioning',
    'kicking',
    'rushingOut',
    'communication',
    'throwing',
  ],
  'CB': ['tackling', 'marking', 'positioning', 'heading', 'strength', 'concentration', 'anticipation'],
  'LB': ['tackling', 'marking', 'positioning', 'pace', 'acceleration', 'stamina', 'crossing'],
  'RB': ['tackling', 'marking', 'positioning', 'pace', 'acceleration', 'stamina', 'crossing'],
  'DM': ['tackling', 'positioning', 'anticipation', 'passing', 'stamina', 'teamwork', 'decisions'],
  'CM': ['passing', 'vision', 'firstTouch', 'technique', 'decisions', 'stamina', 'teamwork'],
  'AM': ['passing', 'vision', 'technique', 'dribbling', 'offTheBall', 'firstTouch', 'decisions'],
  'LM': ['passing', 'crossing', 'dribbling', 'stamina', 'pace', 'teamwork', 'vision'],
  'RM': ['passing', 'crossing', 'dribbling', 'stamina', 'pace', 'teamwork', 'vision'],
  'LW': ['pace', 'acceleration', 'dribbling', 'finishing', 'offTheBall', 'crossing', 'technique'],
  'RW': ['pace', 'acceleration', 'dribbling', 'finishing', 'offTheBall', 'crossing', 'technique'],
  'ST': ['finishing', 'offTheBall', 'composure', 'heading', 'pace', 'acceleration', 'strength'],
};

/// Все позиции, доступные для переобучения, в порядке от вратаря к атаке.
const List<String> retrainPositions = [
  'GK',
  'CB',
  'LB',
  'RB',
  'DM',
  'CM',
  'AM',
  'LM',
  'RM',
  'LW',
  'RW',
  'ST',
];

String attributeLabelRu(String key) {
  for (final def in outfieldAttributeDefs) {
    if (def.key == key) return def.label;
  }
  for (final def in goalkeeperAttributeDefs) {
    if (def.key == key) return def.label;
  }
  return key;
}

/// Оценка готовности игрока к переобучению на конкретную позицию.
class RetrainAssessment {
  const RetrainAssessment({
    required this.playerId,
    required this.currentPosition,
    required this.targetPosition,
    required this.allowed,
    required this.alreadyKnown,
    required this.hasActiveRetraining,
    required this.currentRating,
    required this.targetRating,
    required this.overall,
    required this.expectedOverallDelta,
    required this.compatibility,
    required this.durationDays,
    required this.tacticFits,
    required this.verdictKey,
    required this.verdictLabel,
    required this.recommendation,
    required this.tacticNote,
    required this.strengths,
    required this.weaknesses,
    this.blockReason,
    this.activeTarget,
    this.activeDaysLeft = 0,
  });

  final String playerId;
  final String currentPosition;
  final String targetPosition;
  final bool allowed;
  final bool alreadyKnown;
  final bool hasActiveRetraining;

  /// Текущая оценка игрока на привычной позиции.
  final double currentRating;

  /// Оценка игрока на целевой позиции.
  final double targetRating;

  final int overall;

  /// Ожидаемое изменение общего рейтинга после завершения обучения.
  final int expectedOverallDelta;

  /// Знакомство позиций: 1.0 — естественная, ниже — дальше от привычной.
  final double compatibility;

  /// Сколько дней займёт переобучение.
  final int durationDays;

  /// Используется ли целевая позиция в текущей схеме команды.
  final bool tacticFits;

  /// Ключ вердикта: excellent / good / risky / blocked.
  final String verdictKey;
  final String verdictLabel;
  final String recommendation;
  final String tacticNote;
  final List<String> strengths;
  final List<String> weaknesses;
  final String? blockReason;
  final String? activeTarget;
  final int activeDaysLeft;

  int get expectedOverall => (overall + expectedOverallDelta).clamp(40, 99);
  bool get improves => expectedOverallDelta > 0;
  bool get declines => expectedOverallDelta < 0;
}

class RetrainStartResult {
  const RetrainStartResult({
    required this.success,
    required this.message,
    required this.assessment,
  });

  final bool success;
  final String message;
  final RetrainAssessment assessment;
}

class RetrainCompletion {
  const RetrainCompletion({
    required this.playerId,
    required this.playerName,
    required this.position,
    required this.oldPosition,
    required this.oldOverall,
    required this.newOverall,
  });

  final String playerId;
  final String playerName;
  final String position;
  final String oldPosition;
  final int oldOverall;
  final int newOverall;

  int get overallDelta => newOverall - oldOverall;
}

/// Переобучение игроков на новые позиции с учётом их навыков, возраста,
/// инфраструктуры клуба и тактической схемы.
class RetrainEngine {
  const RetrainEngine._();

  static bool isValidPosition(String position) => positionFullRu.containsKey(position);

  static String _verdictLabel(String key) {
    switch (key) {
      case 'excellent':
        return 'Отличное соответствие';
      case 'good':
        return 'Хорошее соответствие';
      case 'risky':
        return 'Рискованно';
      default:
        return 'Не рекомендуется';
    }
  }

  static int _expectedDelta(double gap, double compatibility) {
    if (gap >= 2.0) return 1;
    if (gap >= -2.0) return 0;
    final raw = ((-gap - 2.0) / 4.0).ceil();
    var delta = -raw.clamp(1, 3);
    if (compatibility <= 0.68 && delta == 0) delta = -1;
    return delta;
  }

  static int _durationDays({
    required Player player,
    required CareerState state,
    required double compatibility,
  }) {
    final distance = (1.0 - compatibility).clamp(0.0, 1.0);
    var days = 7.0 + distance * 60.0;
    final age = player.age;
    if (age <= 21) {
      days *= 0.8;
    } else if (age <= 25) {
      days *= 0.9;
    } else if (age <= 29) {
      days *= 1.0;
    } else if (age <= 32) {
      days *= 1.15;
    } else {
      days *= 1.3;
    }
    final determination = player.attributes['determination'] ?? 55;
    days *= 1.15 - (determination.clamp(1, 99) / 99.0) * 0.3;
    final trainingLevel = state.clubState(state.clubId)?.trainingLevel ?? 1;
    days /= 1.0 + 0.05 * (trainingLevel - 1);
    return days.round().clamp(5, 60);
  }

  static String _tacticNote(CareerState state, String targetPosition) {
    final formation = state.formation;
    final slots = formationSlots[formation] ?? formationSlots['4-3-3']!;
    if (slots.contains(targetPosition)) {
      return 'В текущей схеме $formation позиция ${positionLabel(targetPosition)} используется — '
          'игрок станет дополнительным вариантом для этого слота.';
    }
    return 'В текущей схеме $formation позиции ${positionLabel(targetPosition)} нет — '
        'переобучение имеет смысл только если вы планируете менять схему.';
  }

  /// Анализ переобучения до старта: подходит ли игрок, сколько займёт
  /// обучение и как изменится его рейтинг.
  static RetrainAssessment assess({
    required GameData data,
    required CareerState state,
    required Player player,
    required String targetPosition,
  }) {
    final ps = state.playerState(player.id);
    final currentPosition = player.primaryPosition;
    final currentRating = ratingForSlot(player, currentPosition);
    final targetRating = isValidPosition(targetPosition) ? ratingForSlot(player, targetPosition) : 0.0;
    final compatibility = isValidPosition(targetPosition)
        ? slotFamiliarity(
            positions: player.positions,
            primaryPosition: player.primaryPosition,
            slot: targetPosition,
          )
        : 0.5;
    final gap = targetRating - currentRating;
    final duration = isValidPosition(targetPosition)
        ? _durationDays(player: player, state: state, compatibility: compatibility)
        : 0;

    final alreadyKnown = isValidPosition(targetPosition) &&
        (player.primaryPosition == targetPosition || player.positions.contains(targetPosition));
    final gkMismatch = isValidPosition(targetPosition) &&
        ((player.isGoalkeeper && targetPosition != 'GK') ||
            (!player.isGoalkeeper && targetPosition == 'GK'));
    final hasActive = ps?.retrainPosition != null;
    final activeTarget = ps?.retrainPosition;
    final activeDays = ps?.retrainDaysLeft ?? 0;

    String? blockReason;
    if (!isValidPosition(targetPosition)) {
      blockReason = 'Неизвестная позиция.';
    } else if (alreadyKnown) {
      blockReason = 'Игрок уже умеет играть на позиции ${positionLabel(targetPosition)}.';
    } else if (gkMismatch) {
      blockReason = player.isGoalkeeper
          ? 'Вратарь не может переквалифицироваться в полевого игрока: навыки слишком разные.'
          : 'Полевой игрок не может стать вратарём: вратарские навыки отсутствуют.';
    } else if (ps == null || ps.clubId != state.clubId) {
      blockReason = 'Переобучать можно только игроков своего клуба.';
    } else if (hasActive) {
      blockReason = 'У игрока уже идёт переобучение на позицию ${positionLabel(activeTarget!)} '
          '(${activeDays == 1 ? 'остался 1 день' : 'осталось $activeDays дн.'}).';
    } else if (targetRating < player.overall - 20 || gap < -18) {
      blockReason = 'Навыки игрока слишком далеки от требований позиции '
          '${positionLabel(targetPosition)} — переобучение не имеет смысла.';
    }

    final allowed = blockReason == null;
    int expectedDelta = _expectedDelta(gap, compatibility);
    final expectedOverall = (player.overall + expectedDelta).clamp(40, 99);
    expectedDelta = expectedOverall - player.overall;
    if (!allowed) expectedDelta = 0;

    final keyAttrs = positionKeyAttributes[targetPosition] ?? const <String>[];
    final strengths = <String>[];
    final weaknesses = <String>[];
    for (final key in keyAttrs) {
      final value = attr(player, key);
      if (value >= 60) strengths.add('${attributeLabelRu(key)} ${value.round()}');
      if (value < 55) weaknesses.add('${attributeLabelRu(key)} ${value.round()}');
    }
    strengths.sort((a, b) => _trailingNumber(b).compareTo(_trailingNumber(a)));
    weaknesses.sort((a, b) => _trailingNumber(a).compareTo(_trailingNumber(b)));

    final slots = formationSlots[state.formation] ?? formationSlots['4-3-3']!;
    final tacticFits = isValidPosition(targetPosition) && slots.contains(targetPosition);
    final tacticNote = isValidPosition(targetPosition) ? _tacticNote(state, targetPosition) : '';

    String verdictKey;
    if (!allowed) {
      verdictKey = 'blocked';
    } else if (targetRating >= player.overall - 5 && gap >= -3) {
      verdictKey = 'excellent';
    } else if (gap >= -8) {
      verdictKey = 'good';
    } else {
      verdictKey = 'risky';
    }

    String recommendation;
    if (blockReason != null) {
      recommendation = 'Переобучение не рекомендуется. $blockReason';
    } else {
      final deltaText = expectedDelta > 0
          ? 'рейтинг вырастет до $expectedOverall (+$expectedDelta)'
          : (expectedDelta < 0
              ? 'рейтинг может снизиться до $expectedOverall ($expectedDelta)'
              : 'рейтинг останется прежним ($expectedOverall)');
      final skillText = weaknesses.isEmpty
          ? 'Все ключевые навыки для позиции уже есть.'
          : 'Слабые места для позиции: ${weaknesses.take(3).join(', ')}.';
      final tacticWarning = tacticFits
          ? ''
          : ' Внимание: в текущей схеме ${state.formation} позиции ${positionLabel(targetPosition)} нет.';
      recommendation = 'Навыки подходят на позицию ${positionLabel(targetPosition)} '
          '(оценка ${targetRating.toStringAsFixed(1)} против ${currentRating.toStringAsFixed(1)} сейчас). '
          '$skillText После обучения за $duration дн. $deltaText.$tacticWarning';
    }

    return RetrainAssessment(
      playerId: player.id,
      currentPosition: currentPosition,
      targetPosition: targetPosition,
      allowed: allowed,
      alreadyKnown: alreadyKnown,
      hasActiveRetraining: hasActive,
      currentRating: currentRating,
      targetRating: targetRating,
      overall: player.overall,
      expectedOverallDelta: expectedDelta,
      compatibility: compatibility,
      durationDays: duration,
      tacticFits: tacticFits,
      verdictKey: verdictKey,
      verdictLabel: _verdictLabel(verdictKey),
      recommendation: recommendation,
      tacticNote: tacticNote,
      strengths: List.unmodifiable(strengths.take(4)),
      weaknesses: List.unmodifiable(weaknesses.take(4)),
      blockReason: blockReason,
      activeTarget: activeTarget,
      activeDaysLeft: activeDays,
    );
  }

  /// Запускает переобучение игрока. Возвращает результат с сообщением.
  static RetrainStartResult start({
    required GameData data,
    required CareerState state,
    required Player player,
    required String targetPosition,
  }) {
    final assessment = assess(data: data, state: state, player: player, targetPosition: targetPosition);
    if (!assessment.allowed) {
      return RetrainStartResult(
        success: false,
        message: assessment.blockReason ?? 'Переобучение недоступно.',
        assessment: assessment,
      );
    }
    final ps = state.playerState(player.id);
    if (ps == null) {
      return RetrainStartResult(
        success: false,
        message: 'Игрок не найден в карьере.',
        assessment: assessment,
      );
    }
    ps.retrainPosition = targetPosition;
    ps.retrainDaysLeft = assessment.durationDays;
    ps.retrainTotalDays = assessment.durationDays;
    ps.retrainStartDate = isoDate(state.date);
    final deltaText = assessment.expectedOverallDelta > 0
        ? 'Ожидается рост рейтинга до ${assessment.expectedOverall}.'
        : (assessment.expectedOverallDelta < 0
            ? 'После обучения рейтинг может снизиться до ${assessment.expectedOverall}.'
            : 'Рейтинг должен остаться прежним.');
    return RetrainStartResult(
      success: true,
      message: '${player.shortName} начал переобучение на позицию '
          '${positionLabel(targetPosition)}: ${assessment.durationDays} дн. $deltaText',
      assessment: assessment,
    );
  }

  /// Отменяет активное переобучение игрока.
  static bool cancel(CareerState state, String playerId) {
    final ps = state.playerState(playerId);
    if (ps == null || ps.retrainPosition == null) return false;
    ps.retrainPosition = null;
    ps.retrainDaysLeft = 0;
    ps.retrainTotalDays = 0;
    ps.retrainStartDate = null;
    return true;
  }

  /// Ежедневный тик переобучений. При достижении нуля игрок получает новую
  /// позицию, а его общий рейтинг пересчитывается по итогам обучения.
  static List<RetrainCompletion> processDaily(GameData data, CareerState state, DateTime date) {
    final completions = <RetrainCompletion>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      final target = ps.retrainPosition;
      if (target == null || ps.retrainDaysLeft <= 0) continue;
      ps.retrainDaysLeft -= 1;
      if (ps.retrainDaysLeft > 0) continue;
      final player = data.playerById(entry.key);
      if (player == null || !isValidPosition(target) || player.primaryPosition == target) {
        ps.retrainPosition = null;
        ps.retrainDaysLeft = 0;
        ps.retrainTotalDays = 0;
        ps.retrainStartDate = null;
        continue;
      }
      final oldPosition = player.primaryPosition;
      final currentRating = ratingForSlot(player, oldPosition);
      final targetRating = ratingForSlot(player, target);
      final compatibility = slotFamiliarity(
        positions: player.positions,
        primaryPosition: player.primaryPosition,
        slot: target,
      );
      final delta = _expectedDelta(targetRating - currentRating, compatibility);
      final oldOverall = player.overall;
      final newOverall = (oldOverall + delta).clamp(40, 99);
      if (!player.positions.contains(oldPosition)) player.positions.add(oldPosition);
      if (!player.positions.contains(target)) player.positions.add(target);
      player.primaryPosition = target;
      player.overall = newOverall;
      ps.marketValueEur = estimateMarketValue(player.overall, player.potential, player.age);
      player.marketValueEur = ps.marketValueEur;
      ps.addMorale(delta >= 0 ? 2 : -2);
      ps.retrainPosition = null;
      ps.retrainDaysLeft = 0;
      ps.retrainTotalDays = 0;
      ps.retrainStartDate = null;
      TrainingEngine.savePlayerDevelopment(state, player);
      final completion = RetrainCompletion(
        playerId: player.id,
        playerName: player.shortName,
        position: target,
        oldPosition: oldPosition,
        oldOverall: oldOverall,
        newOverall: newOverall,
      );
      completions.add(completion);
      final changedText = newOverall == oldOverall
          ? 'Рейтинг остался прежним ($newOverall).'
          : (newOverall > oldOverall
              ? 'Рейтинг вырос до $newOverall (+${newOverall - oldOverall}).'
              : 'Рейтинг снизился до $newOverall (${newOverall - oldOverall}).');
      if (ps.clubId == state.clubId) {
        state.addInboxMessage(
          category: 'squad',
          title: 'Переобучение завершено: ${player.shortName}',
          body: '${player.shortName} освоил новую позицию ${positionLabel(target)} '
              '(${positionFullLabel(oldPosition)} → ${positionFullLabel(target)}). $changedText',
          actionType: 'squad',
          targetId: player.id,
          date: date,
        );
        state.addArticle(
          category: 'training',
          headline: 'Новая позиция: ${player.shortName}',
          body: '${player.shortName} завершил переобучение на позицию ${positionLabel(target)}. $changedText',
          date: date,
        );
      }
    }
    return completions;
  }

  static double _trailingNumber(String text) {
    final match = RegExp(r'(\d+)\s*$').firstMatch(text);
    return double.tryParse(match?.group(1) ?? '') ?? 0;
  }
}
