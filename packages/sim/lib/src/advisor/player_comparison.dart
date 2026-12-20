import '../engine/retrain_engine.dart';
import '../models/attribute_defs.dart';
import '../models/career_state.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/player.dart';
import '../tactics/player_instructions.dart';
import '../tactics/player_ratings.dart';

class AttributeComparison {
  const AttributeComparison({
    required this.key,
    required this.label,
    required this.first,
    required this.second,
    required this.isKey,
  });

  final String key;
  final String label;
  final int first;
  final int second;
  final bool isKey;

  int get delta => first - second;
}

/// Разбор сравнения двух игроков на выбранной позиции.
class PlayerComparisonReport {
  const PlayerComparisonReport({
    required this.position,
    required this.first,
    required this.second,
    required this.firstScore,
    required this.secondScore,
    required this.firstRating,
    required this.secondRating,
    required this.firstFamiliarity,
    required this.secondFamiliarity,
    required this.firstOverall,
    required this.secondOverall,
    required this.preferredPlayerId,
    required this.preferredName,
    required this.otherName,
    required this.isClose,
    required this.verdictTitle,
    required this.summary,
    required this.reasonsForPreferred,
    required this.reasonsForOther,
    required this.risks,
    required this.tacticalNotes,
    required this.retrainNotes,
    required this.attributes,
  });

  final String position;
  final Player first;
  final Player second;
  final double firstScore;
  final double secondScore;
  final double firstRating;
  final double secondRating;
  final double firstFamiliarity;
  final double secondFamiliarity;
  final int firstOverall;
  final int secondOverall;
  final String preferredPlayerId;
  final String preferredName;
  final String otherName;
  final bool isClose;
  final String verdictTitle;
  final String summary;
  final List<String> reasonsForPreferred;
  final List<String> reasonsForOther;
  final List<String> risks;
  final List<String> tacticalNotes;
  final List<String> retrainNotes;
  final List<AttributeComparison> attributes;

  Player get preferred => preferredPlayerId == first.id ? first : second;
  Player get other => preferredPlayerId == first.id ? second : first;
  double get scoreDelta => (firstScore - secondScore).abs();
}

/// Помощник сравнивает двух игроков именно под конкретную позицию и
/// объясняет, почему один вариант предпочтительнее другого.
class PlayerComparisonAdvisor {
  const PlayerComparisonAdvisor._();

  static double conditionFactor(CareerState state, Player player) {
    final ps = state.playerState(player.id);
    if (ps == null) return 1.0;
    final fitness = ps.fitness.clamp(0.0, 100.0) / 100.0;
    final morale = ((ps.morale - 65.0) / 35.0).clamp(-1.0, 1.0);
    final form = ps.form.clamp(-1.0, 1.0);
    return (0.88 + 0.12 * fitness + 0.035 * morale + 0.02 * form).clamp(0.80, 1.07).toDouble();
  }

  static double scoreFor(Player player, String position, CareerState state) {
    final rating = ratingForSlot(player, position);
    final familiarity = slotFamiliarity(
      positions: player.positions,
      primaryPosition: player.primaryPosition,
      slot: position,
    );
    final fitFactor = 0.68 + 0.32 * familiarity;
    return rating * fitFactor * conditionFactor(state, player);
  }

  static PlayerComparisonReport compare({
    required GameData data,
    required CareerState state,
    required Player first,
    required Player second,
    required String position,
  }) {
    final slot = RetrainEngine.isValidPosition(position) ? position : first.primaryPosition;
    final firstFam = slotFamiliarity(
      positions: first.positions,
      primaryPosition: first.primaryPosition,
      slot: slot,
    );
    final secondFam = slotFamiliarity(
      positions: second.positions,
      primaryPosition: second.primaryPosition,
      slot: slot,
    );
    final firstRating = ratingForSlot(first, slot);
    final secondRating = ratingForSlot(second, slot);
    final firstScore = scoreFor(first, slot, state);
    final secondScore = scoreFor(second, slot, state);
    final firstBetter = firstScore >= secondScore;
    final preferred = firstBetter ? first : second;
    final other = firstBetter ? second : first;
    final preferredScore = firstBetter ? firstScore : secondScore;
    final otherScore = firstBetter ? secondScore : firstScore;
    final preferredRating = firstBetter ? firstRating : secondRating;
    final otherRating = firstBetter ? secondRating : firstRating;
    final preferredFam = firstBetter ? firstFam : secondFam;
    final otherFam = firstBetter ? secondFam : firstFam;
    final scoreDelta = preferredScore - otherScore;
    final isClose = scoreDelta < 1.2;
    final posName = positionFullLabel(slot);

    final keyAttrs = positionKeyAttributes[slot] ?? const <String>[];
    final attributes = <AttributeComparison>[
      for (final key in keyAttrs)
        AttributeComparison(
          key: key,
          label: attributeLabelRu(key),
          first: attr(first, key).round(),
          second: attr(second, key).round(),
          isKey: true,
        ),
    ];
    final preferredAttrs = firstBetter
        ? attributes
        : [
            for (final item in attributes)
              AttributeComparison(
                key: item.key,
                label: item.label,
                first: item.second,
                second: item.first,
                isKey: item.isKey,
              ),
          ];
    final stronger = preferredAttrs.where((item) => item.delta >= 3).toList()
      ..sort((a, b) => b.delta.compareTo(a.delta));
    final weaker = preferredAttrs.where((item) => item.delta <= -3).toList()
      ..sort((a, b) => a.delta.compareTo(b.delta));

    final reasonsPreferred = <String>[
      'Оценка на позиции $posName: ${preferredRating.toStringAsFixed(1)} против '
          '${otherRating.toStringAsFixed(1)} у ${other.shortName}'
          '${isClose ? ' — разница минимальна.' : ' (${(preferredRating - otherRating) >= 0 ? '+' : ''}${(preferredRating - otherRating).toStringAsFixed(1)}).'}',
      _familiarityLine(preferred, preferredFam, slot),
      if (stronger.isNotEmpty)
        'Сильнее в ключевых качествах: ${stronger.take(3).map((a) => '${a.label} ${a.first} против ${a.second}').join(', ')}.',
      if (preferredFam >= 0.8 && otherFam < preferredFam - 0.05)
        '${other.shortName} на этой позиции менее привычен: пригодность ${(otherFam * 100).round()}% против ${(preferredFam * 100).round()}%.',
      _conditionLine(state, preferred, other),
      if (preferred.overall < other.overall)
        'Несмотря на более низкий общий рейтинг (${preferred.overall} против ${other.overall}), '
            'на этой позиции ${preferred.shortName} полезнее.',
    ].where((line) => line.isNotEmpty).toList();

    final otherStrong = _otherStrong(other, firstBetter, attributes);
    final reasonsForOther = <String>[
      if (other.overall > preferred.overall)
        'Общий рейтинг выше: ${other.overall} против ${preferred.overall}.',
      if (otherStrong.isNotEmpty)
        'Сильные стороны ${other.shortName}: ${otherStrong.join(', ')}.',
      if (otherFam < 0.99)
        'Пригодность к позиции ${positionLabel(slot)}: ${(otherFam * 100).round()}% '
            '(${familiarityLabel(otherFam)}).',
      if (otherScore < preferredScore && otherFam >= preferredFam && otherRating < preferredRating)
        'Проигрывает по ключевым навыкам для этой позиции.',
    ];

    final risks = <String>[
      for (final item in weaker.take(2))
        '${preferred.shortName} уступает ${other.shortName} по качеству «${item.label}»: '
            '${item.first} против ${item.second}.',
      for (final item in preferredAttrs.where((a) => a.first < 50).take(2))
        'Слабое качество для позиции $posName у ${preferred.shortName}: ${item.label} ${item.first}.',
    ];

    final tacticalNotes = _tacticalNotes(state, slot, first, second);
    final retrainNotes = <String>[
      _retrainNote(data, state, first, slot, firstFam),
      _retrainNote(data, state, second, slot, secondFam),
    ].where((line) => line.isNotEmpty).toList();

    final summary = isClose
        ? '${preferred.shortName} и ${other.shortName} близки по оценке на позиции $posName '
            '(${preferredScore.toStringAsFixed(1)} против ${otherScore.toStringAsFixed(1)}). '
            'Выбор стоит делать по свежести, форме и роли в тактике.'
        : '${preferred.shortName} лучше подходит на позицию $posName: '
            'итоговая оценка ${preferredScore.toStringAsFixed(1)} против ${otherScore.toStringAsFixed(1)} '
            'у ${other.shortName}.';
    final verdictTitle = isClose
        ? 'На позиции $posName варианты близки'
        : '${preferred.shortName} предпочтительнее на позиции $posName';

    return PlayerComparisonReport(
      position: slot,
      first: first,
      second: second,
      firstScore: firstScore,
      secondScore: secondScore,
      firstRating: firstRating,
      secondRating: secondRating,
      firstFamiliarity: firstFam,
      secondFamiliarity: secondFam,
      firstOverall: first.overall,
      secondOverall: second.overall,
      preferredPlayerId: preferred.id,
      preferredName: preferred.shortName,
      otherName: other.shortName,
      isClose: isClose,
      verdictTitle: verdictTitle,
      summary: summary,
      reasonsForPreferred: List.unmodifiable(reasonsPreferred),
      reasonsForOther: List.unmodifiable(reasonsForOther),
      risks: List.unmodifiable(risks),
      tacticalNotes: List.unmodifiable(tacticalNotes),
      retrainNotes: List.unmodifiable(retrainNotes),
      attributes: List.unmodifiable(attributes),
    );
  }

  static List<String> _otherStrong(
    Player other,
    bool firstBetter,
    List<AttributeComparison> attributes,
  ) {
    final values = <String>[];
    for (final item in attributes) {
      final otherValue = firstBetter ? item.second : item.first;
      final preferredValue = firstBetter ? item.first : item.second;
      if (otherValue >= preferredValue + 3) {
        values.add('${item.label} $otherValue против $preferredValue');
      }
    }
    return values.take(3).toList();
  }

  static String _familiarityLine(Player preferred, double preferredFam, String slot) {
    if (preferredFam >= 0.99) {
      return '${preferred.shortName} — естественная позиция ${positionLabel(slot)}.';
    }
    if (preferredFam >= 0.80) {
      return '${preferred.shortName} играет на смежной позиции (пригодность ${(preferredFam * 100).round()}%).';
    }
    return '${preferred.shortName} действует вне позиции (пригодность ${(preferredFam * 100).round()}%).';
  }

  static String _conditionLine(CareerState state, Player preferred, Player other) {
    final a = state.playerState(preferred.id);
    final b = state.playerState(other.id);
    if (a == null || b == null) return '';
    final fitnessGap = a.fitness - b.fitness;
    final formGap = a.form - b.form;
    final moraleGap = a.morale - b.morale;
    if (fitnessGap.abs() >= 8) {
      return 'Свежесть: ${preferred.shortName} ${a.fitness.round()}% против ${b.fitness.round()}% у ${other.shortName}.';
    }
    if (formGap.abs() >= 0.25) {
      return 'Форма: ${preferred.shortName} ${formGap > 0 ? 'лучше' : 'хуже'} '
          '(${a.form.toStringAsFixed(2)} против ${b.form.toStringAsFixed(2)}).';
    }
    if (moraleGap.abs() >= 12) {
      return 'Мораль: ${preferred.shortName} ${a.morale.round()}% против ${b.morale.round()}%.';
    }
    return '';
  }

  static List<String> _tacticalNotes(CareerState state, String slot, Player first, Player second) {
    final notes = <String>[];
    final formation = state.formation;
    final slots = formationSlots[formation] ?? formationSlots['4-3-3']!;
    if (!slots.contains(slot)) {
      notes.add('В текущей схеме $formation позиция ${positionLabel(slot)} не используется — '
          'сравнение носит справочный характер.');
    } else {
      notes.add('В схеме $formation позиция ${positionLabel(slot)} востребована.');
    }
    int attrOf(Player p, String key) => p.attributeValue(key) ?? p.overall;
    if (state.pressing >= 2 || state.tempo >= 2) {
      final a = attrOf(first, 'stamina');
      final b = attrOf(second, 'stamina');
      final better = a >= b ? first : second;
      final betterValue = a >= b ? a : b;
      final worseValue = a >= b ? b : a;
      notes.add('Высокий прессинг/темп требует выносливости: у ${better.shortName} '
          '$betterValue против $worseValue.');
    }
    if (state.passingStyle == 0) {
      final a = attrOf(first, 'passing');
      final b = attrOf(second, 'passing');
      final better = a >= b ? first : second;
      notes.add('Короткий пас под давлением: точнее пас у ${better.shortName} '
          '(${a >= b ? a : b} против ${a >= b ? b : a}).');
    }
    if (state.defensiveLine == 2 && slotGroup(slot) == 'DEF') {
      final a = (attrOf(first, 'pace') + attrOf(first, 'acceleration')) / 2;
      final b = (attrOf(second, 'pace') + attrOf(second, 'acceleration')) / 2;
      final better = a >= b ? first : second;
      notes.add('Высокая линия обороны: быстрее ${better.shortName} '
          '(${a >= b ? a.round() : b.round()} против ${a >= b ? b.round() : a.round()}).');
    }
    if (const {'attacking', 'positive'}.contains(state.mentality) &&
        const {'FWD'}.contains(slotGroup(slot))) {
      final a = attrOf(first, 'offTheBall');
      final b = attrOf(second, 'offTheBall');
      final better = a >= b ? first : second;
      notes.add('Атакующая установка ценит открывания: ${better.shortName} '
          '(${a >= b ? a : b} против ${a >= b ? b : a}).');
    }
    return notes;
  }

  static String _retrainNote(
    GameData data,
    CareerState state,
    Player player,
    String slot,
    double familiarity,
  ) {
    if (familiarity >= 0.99) return '';
    final assessment = RetrainEngine.assess(
      data: data,
      state: state,
      player: player,
      targetPosition: slot,
    );
    if (assessment.allowed) {
      final delta = assessment.expectedOverallDelta;
      final effect = delta > 0
          ? 'рейтинг вырастет до ${assessment.expectedOverall}'
          : (delta < 0
              ? 'рейтинг может снизиться до ${assessment.expectedOverall}'
              : 'рейтинг останется прежним');
      return '${player.shortName} пока не обучен на ${positionLabel(slot)} '
          '(пригодность ${(familiarity * 100).round()}%). Переобучение займёт '
          '${assessment.durationDays} дн., $effect.';
    }
    if (assessment.blockReason != null) {
      return '${player.shortName}: ${assessment.blockReason}';
    }
    return '';
  }
}
