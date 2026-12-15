import 'dart:math';

import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';
import 'value_estimator.dart';

class TrainingFocusInfo {
  const TrainingFocusInfo({required this.key, required this.label, required this.description});

  final String key;
  final String label;
  final String description;
}

class TrainingReport {
  const TrainingReport({
    required this.attributesImproved,
    required this.overallImproved,
    required this.players,
  });

  final int attributesImproved;
  final int overallImproved;
  final List<String> players;
}

/// Тренировки пользовательского клуба: недельный прогресс атрибутов,
/// рост overall с учётом возраста и потенциала, физика и интенсивность.
class TrainingEngine {
  const TrainingEngine._();

  static const List<TrainingFocusInfo> focuses = [
    TrainingFocusInfo(
      key: 'balanced',
      label: 'Сбалансированная',
      description: 'Равномерное развитие всех качеств без выраженного акцента.',
    ),
    TrainingFocusInfo(
      key: 'attack',
      label: 'Атака',
      description: 'Завершение, игра без мяча, дриблинг и скорость атакующих игроков.',
    ),
    TrainingFocusInfo(
      key: 'defense',
      label: 'Оборона',
      description: 'Отбор, опека, позиционная игра и силовые качества защитников.',
    ),
    TrainingFocusInfo(
      key: 'possession',
      label: 'Владение и пас',
      description: 'Пас, видение поля, первое касание, техника и принятие решений.',
    ),
    TrainingFocusInfo(
      key: 'physical',
      label: 'Физподготовка',
      description: 'Скорость, выносливость, сила, ловкость и баланс.',
    ),
    TrainingFocusInfo(
      key: 'goalkeeping',
      label: 'Вратарская',
      description: 'Реакция, игра на выходе и другие навыки голкиперов.',
    ),
    TrainingFocusInfo(
      key: 'recovery',
      label: 'Восстановление',
      description: 'Минимум нагрузки: быстрее восстанавливается физика, но почти нет роста атрибутов.',
    ),
  ];

  static const List<String> intensityLabels = ['Лёгкая', 'Обычная', 'Интенсивная'];

  static const List<String> _goalkeepingKeys = [
    'reflexes',
    'handling',
    'oneOnOnes',
    'aerialReach',
    'commandOfArea',
    'kicking',
    'rushingOut',
    'communication',
    'throwing',
  ];

  static const Map<String, List<String>> _focusAttributes = {
    'attack': ['finishing', 'offTheBall', 'composure', 'dribbling', 'heading', 'acceleration', 'pace', 'longShots'],
    'defense': ['tackling', 'marking', 'positioning', 'anticipation', 'concentration', 'strength', 'heading'],
    'possession': ['passing', 'vision', 'firstTouch', 'technique', 'decisions', 'teamwork', 'composure', 'crossing'],
    'physical': ['pace', 'acceleration', 'stamina', 'strength', 'agility', 'balance'],
    'goalkeeping': _goalkeepingKeys,
  };

  static TrainingFocusInfo focusInfo(String key) {
    for (final focus in focuses) {
      if (focus.key == key) return focus;
    }
    return focuses.first;
  }

  static String focusLabel(String key) => focusInfo(key).label;

  static bool isValidFocus(String key) => focuses.any((focus) => focus.key == key);

  /// Еженедельное обновление тренировок (вызывается по понедельникам).
  static TrainingReport weeklyUpdate(GameData data, CareerState state, DateTime date) {
    final club = data.clubById(state.clubId);
    if (club == null) {
      return const TrainingReport(attributesImproved: 0, overallImproved: 0, players: []);
    }
    final focusKey = isValidFocus(state.trainingFocus) ? state.trainingFocus : 'balanced';
    final intensity = state.trainingIntensity.clamp(0, 2);
    final intensityFactor = intensity == 0 ? 0.7 : (intensity == 2 ? 1.35 : 1.0);
    final fitnessDelta = intensity == 0 ? 4.0 : (intensity == 2 ? -3.0 : 1.0);

    final squad = <Player>[];
    for (final entry in state.players.entries) {
      if (entry.value.clubId != state.clubId) continue;
      final player = data.playerById(entry.key);
      if (player != null) squad.add(player);
    }
    if (squad.isEmpty) {
      return const TrainingReport(attributesImproved: 0, overallImproved: 0, players: []);
    }
    final sortedByOverall = [...squad]..sort((a, b) => b.overall.compareTo(a.overall));
    final starterIds = sortedByOverall.take(11).map((player) => player.id).toSet();

    var attributesImproved = 0;
    var overallImproved = 0;
    final improvedNames = <String>[];

    for (final player in squad) {
      final ps = state.players[player.id];
      if (ps == null) continue;

      ps.addFitness(fitnessDelta + (focusKey == 'recovery' ? 4.0 : 0.0));
      if (ps.injuryWeeks > 0) continue; // травмированные игроки не тренируются

      final rng = Random(stableHash('training|${player.id}|${isoDate(date)}|${state.season}'));
      final ageFactor = _ageFactor(player.age);
      final gap = max(0, player.potential - player.overall);
      final gapFactor = gap <= 0 ? 0.45 : 1 + min(gap, 12) * 0.04;
      final focusFactor = _focusFactor(focusKey, player);
      final timeFactor = (starterIds.contains(player.id) ? 1.15 : 0.85) * (ps.fitness < 50 ? 0.8 : 1.0);
      final points = ageFactor * gapFactor * focusFactor * timeFactor * intensityFactor;
      ps.trainingProgress += points;

      var changed = false;
      var guard = 0;
      while (ps.trainingProgress >= 10 && guard < 3) {
        guard++;
        ps.trainingProgress -= 10;
        final improved = _improveAttribute(player, focusKey, rng);
        if (!improved) {
          ps.trainingProgress = min(ps.trainingProgress, 9.5);
          break;
        }
        attributesImproved++;
        ps.trainingAttributeGains += 1;
        changed = true;
        if (ps.trainingAttributeGains >= 3 && player.overall < player.potential) {
          player.overall += 1;
          ps.trainingAttributeGains -= 3;
          overallImproved++;
          ps.marketValueEur = estimateMarketValue(player.overall, player.potential, player.age);
          player.marketValueEur = ps.marketValueEur;
          ps.addMorale(1.5);
          improvedNames.add(player.shortName);
          state.addNews(
            category: 'training',
            title: 'Прогресс: ${player.shortName}',
            body: '${player.shortName} повысил общий рейтинг до ${player.overall} благодаря тренировкам.',
            date: date,
          );
        }
      }
      if (player.overall >= player.potential && ps.trainingAttributeGains > 2) {
        ps.trainingAttributeGains = 2;
      }
      if (changed) {
        state.playerDevelopment[player.id] = PlayerDevelopment(
          age: player.age,
          overall: player.overall,
          potential: player.potential,
          attributes: Map<String, int>.of(player.attributes),
          goalkeeping: Map<String, int>.of(player.goalkeeping),
        );
      }
    }

    return TrainingReport(
      attributesImproved: attributesImproved,
      overallImproved: overallImproved,
      players: improvedNames,
    );
  }

  static double _ageFactor(int age) {
    if (age <= 19) return 1.5;
    if (age <= 22) return 1.3;
    if (age <= 25) return 1.05;
    if (age <= 28) return 0.8;
    if (age <= 30) return 0.55;
    if (age <= 32) return 0.35;
    return 0.15;
  }

  static double _focusFactor(String focus, Player player) {
    final group = player.positionGroup;
    switch (focus) {
      case 'attack':
        return group == 'FWD' ? 1.35 : (group == 'MID' ? 1.05 : (group == 'DEF' ? 0.65 : 0.25));
      case 'defense':
        return group == 'DEF' ? 1.35 : (group == 'MID' ? 1.05 : (group == 'FWD' ? 0.65 : 0.35));
      case 'possession':
        return group == 'MID' ? 1.35 : (group == 'DEF' ? 1.05 : (group == 'FWD' ? 1.0 : 0.55));
      case 'physical':
        return group == 'GK' ? 0.9 : (group == 'DEF' ? 1.15 : 1.1);
      case 'goalkeeping':
        return group == 'GK' ? 1.7 : 0.3;
      case 'recovery':
        return 0.35;
      default:
        return 1.0;
    }
  }

  static bool _improveAttribute(Player player, String focusKey, Random rng) {
    final isGoalkeeper = player.isGoalkeeper;
    final Map<String, int> pool;
    final List<String> preferred;

    if (isGoalkeeper) {
      if (focusKey == 'physical') {
        pool = player.attributes;
        preferred = _focusAttributes['physical']!;
      } else {
        // Вратарь в любом фокусе (кроме физподготовки) работает над вратарскими навыками.
        pool = player.goalkeeping;
        preferred = _goalkeepingKeys;
      }
    } else {
      pool = player.attributes;
      if (focusKey == 'balanced' || focusKey == 'recovery') {
        preferred = pool.keys.toList();
      } else if (focusKey == 'goalkeeping') {
        preferred = const ['positioning', 'concentration', 'composure', 'decisions'];
      } else {
        preferred = _focusAttributes[focusKey] ?? pool.keys.toList();
      }
    }

    final candidates = preferred.where((key) => pool.containsKey(key) && pool[key]! < 99).toList();
    if (candidates.isEmpty) {
      candidates.addAll(pool.keys.where((key) => pool[key]! < 99));
    }
    if (candidates.isEmpty) return false;

    // Слабые атрибуты подтягиваются охотнее: выбираем из нижних 60% списка.
    candidates.sort((a, b) => pool[a]!.compareTo(pool[b]!));
    final window = max(1, (candidates.length * 0.6).ceil());
    final key = candidates[rng.nextInt(window)];
    pool[key] = pool[key]! + 1;
    return true;
  }
}
