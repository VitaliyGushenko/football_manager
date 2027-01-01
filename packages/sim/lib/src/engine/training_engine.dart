import 'dart:math';

import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';
import '../models/player_career.dart';
import '../models/player_traits.dart';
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
    this.potentialImproved = 0,
    this.potentialDeclined = 0,
  });

  final int attributesImproved;
  final int overallImproved;
  final List<String> players;
  final int potentialImproved;
  final int potentialDeclined;
}

/// Тренировки пользовательского клуба: недельный прогресс атрибутов,
/// рост overall с учётом возраста, потенциала, игрового времени, статистики
/// и среднего рейтинга, физика, интенсивность и возрастной спад.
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
    'finishing': ['finishing', 'longShots', 'composure', 'offTheBall', 'firstTouch', 'heading'],
    'passing': ['passing', 'vision', 'firstTouch', 'technique', 'decisions', 'teamwork', 'crossing'],
    'dribbling': ['dribbling', 'agility', 'balance', 'technique', 'acceleration', 'firstTouch'],
    'tactical': ['positioning', 'anticipation', 'concentration', 'decisions', 'offTheBall', 'teamwork'],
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

  /// Дополнительные индивидуальные фокусы карьеры игрока.
  static const Set<String> personalFocusKeys = {
    'finishing',
    'passing',
    'dribbling',
    'tactical',
  };

  static bool isValidIndividualFocus(String key) =>
      isValidFocus(key) || personalFocusKeys.contains(key);

  /// Доля сыгранных минут от возможных (0..1) с учётом всех матчей клуба в сезоне.
  static double playingTimeShare(PlayerState ps, int clubMatches) {
    if (clubMatches <= 0) return 0;
    return (ps.minutesPlayed / (clubMatches * 90)).clamp(0.0, 1.0);
  }

  /// Молодые игроки, не попавшие в основу, всё равно набирают опыт в
  /// молодёжной команде и на тренировках. Возвращает эффективную долю
  /// игрового времени с учётом этого резерва.
  static double effectivePlayingTimeShare(int age, double share) {
    if (age <= 19) return max(share, 0.55);
    if (age <= 21) return max(share, 0.48);
    if (age <= 23) return max(share, 0.36);
    return share;
  }

  /// Вес результативности (голы + 0.6 ассиста) по позиции для оценки статистики.
  static double positionStatsWeight(String positionGroup) {
    switch (positionGroup) {
      case 'FWD':
        return 0.22;
      case 'MID':
        return 0.18;
      case 'DEF':
        return 0.10;
      default:
        return 0.04;
    }
  }

  /// База недельного развития. Едина для пользователя и ИИ: преимущество
  /// тренера-игрока — только в осмысленном выборе фокуса, интенсивности,
  /// индивидуальных программ и инфраструктуры, а не в скрытом множителе.
  static const double weeklyDevelopmentBase = 0.80;

  /// Опыт молодёжной команды: действует одинаково для всех клубов.
  static double developmentYouthFactor(int age) {
    if (age <= 18) return 1.20;
    if (age <= 20) return 1.12;
    if (age <= 22) return 1.05;
    return 1.0;
  }

  /// Единая формула недельных очков развития игрока (до деления на 10).
  static double weeklyDevelopmentPoints({
    required Player player,
    required PlayerState ps,
    required int clubMatches,
    required int trainingLevel,
    String focusKey = 'balanced',
    double intensityFactor = 1.0,
    double individualBonus = 1.0,
  }) {
    final share = playingTimeShare(ps, clubMatches);
    final effectiveShare = effectivePlayingTimeShare(player.age, share);
    final averageRating = ps.ratingCount > 0 ? ps.ratingSum / ps.ratingCount : 6.5;
    final ratingFactor = (1 + (averageRating - 6.5) * 0.11).clamp(0.78, 1.32).toDouble();
    final apps = max(1, ps.appearances);
    final contributionsPerMatch = (ps.goals + 0.6 * ps.assists) / apps;
    final statsFactor = (1 + min(0.32, contributionsPerMatch * positionStatsWeight(player.positionGroup))).toDouble();
    final timeFactor = (0.40 + effectiveShare).clamp(0.40, 1.40).toDouble();
    final ageFactor = ageGrowthFactor(player.age);
    final gap = max(0, player.potential - player.overall);
    final gapFactor = gap <= 0 ? 0.40 : 1 + min(gap, 12) * 0.04;
    final focusFactor = _focusFactor(focusKey, player) * individualBonus;
    final facilityFactor = 1.0 + 0.07 * (trainingLevel - 1);
    var traitFactor = PlayerTraits.has(player, PlayerTrait.workhorse) ? 1.08 : 1.0;
    if (PlayerTraits.has(player, PlayerTrait.leader)) traitFactor += 0.04;
    if (PlayerTraits.has(player, PlayerTrait.loyal)) traitFactor += 0.02;
    return weeklyDevelopmentBase *
        ageFactor *
        gapFactor *
        focusFactor *
        timeFactor *
        ratingFactor *
        statsFactor *
        intensityFactor *
        facilityFactor *
        traitFactor *
        developmentYouthFactor(player.age);
  }

  /// Порог накопленного баланса, после которого меняется динамический потенциал.
  static const double dynamicPotentialThreshold = 10;

  /// Динамический потенциал: стабильно хорошая игра и игровое время могут
  /// поднять потолок даже над исходным потенциалом, а простой без практики или
  /// провальная игра — опустить и потенциал, и общий рейтинг.
  ///
  /// Возвращает +1 при росте потенциала, -1 при снижении и 0 без изменений.
  static int updateDynamicPotential({
    required Player player,
    required PlayerState ps,
    required int clubMatches,
    required double periodScale,
  }) {
    if (clubMatches <= 0 || ps.injuryWeeks > 0) return 0;
    final share = playingTimeShare(ps, clubMatches);
    final apps = ps.appearances;
    final hasRating = ps.ratingCount > 0;
    final averageRating = hasRating ? ps.ratingSum / ps.ratingCount : 0.0;
    final contributionsPerMatch =
        apps > 0 ? (ps.goals + 0.6 * ps.assists) / apps : 0.0;

    var momentumDelta = 0.0;

    // Рост: высокие оценки и результативность при реальном игровом времени.
    if (hasRating && share > 0.15 && averageRating > 6.65) {
      final ratingSignal = averageRating - 6.65;
      final outputSignal = min(
        0.8,
        contributionsPerMatch * positionStatsWeight(player.positionGroup) * 2.0,
      );
      final playingFactor = share.clamp(0.0, 1.0).toDouble();
      final double ageFactor;
      if (player.age <= 21) {
        ageFactor = 1.25;
      } else if (player.age <= 25) {
        ageFactor = 1.0;
      } else if (player.age <= 29) {
        ageFactor = 0.7;
      } else if (player.age <= 32) {
        ageFactor = 0.35;
      } else {
        ageFactor = 0.15;
      }
      // Чем ниже текущий потолок, тем легче его поднять; у 90+ рост редкий.
      final headroom = ((99 - player.potential) / 40).clamp(0.35, 1.0).toDouble();
      momentumDelta +=
          (ratingSignal * 1.25 + outputSignal) * playingFactor * ageFactor * headroom * 0.5;
    }

    // Спад: высокий уровень без практики — потенциал и рейтинг ржавеют.
    if (share < 0.25 && player.overall >= 68) {
      final lack = ((0.25 - share) / 0.25).clamp(0.0, 1.0).toDouble();
      final quality = ((player.overall - 60) / 25).clamp(0.35, 1.0).toDouble();
      final ageFactor = player.age >= 30 ? 1.2 : 1.0;
      momentumDelta -= lack * quality * ageFactor * 0.85;
    }
    // Спад: регулярные матчи с провальными оценками тоже снижают потолок.
    if (hasRating &&
        apps >= 5 &&
        share >= 0.25 &&
        averageRating < 6.3) {
      final poor = (6.3 - averageRating).clamp(0.0, 2.0).toDouble();
      momentumDelta -= poor * 0.8;
    }

    if (momentumDelta == 0) return 0;
    ps.potentialMomentum += momentumDelta * periodScale;

    if (ps.potentialMomentum >= dynamicPotentialThreshold) {
      ps.potentialMomentum -= dynamicPotentialThreshold;
      final oldPotential = player.potential;
      final newPotential = min(99, oldPotential + 1);
      if (newPotential == oldPotential) return 0;
      player.potential = max(newPotential, player.overall);
      // На потолке рост потенциала сразу открывает и рост общего рейтинга.
      if (player.overall >= oldPotential && player.overall < player.potential) {
        player.overall += 1;
      }
      ps.marketValueEur = estimateMarketValue(player.overall, player.potential, player.age);
      player.marketValueEur = ps.marketValueEur;
      return 1;
    }
    if (ps.potentialMomentum <= -dynamicPotentialThreshold) {
      ps.potentialMomentum += dynamicPotentialThreshold;
      final oldPotential = player.potential;
      final newPotential = max(40, oldPotential - 1);
      if (newPotential == oldPotential) return 0;
      player.potential = newPotential;
      if (player.overall > 40) player.overall -= 1;
      if (player.overall > player.potential) player.overall = player.potential;
      ps.marketValueEur = estimateMarketValue(player.overall, player.potential, player.age);
      player.marketValueEur = ps.marketValueEur;
      return -1;
    }
    return 0;
  }

  /// Еженедельное обновление тренировок клуба пользователя (по понедельникам).
  static TrainingReport weeklyUpdate(GameData data, CareerState state, DateTime date) {
    final club = data.clubById(state.clubId);
    if (club == null) {
      return const TrainingReport(attributesImproved: 0, overallImproved: 0, players: []);
    }
    final focusKey = isValidFocus(state.trainingFocus) ? state.trainingFocus : 'balanced';
    final intensity = state.trainingIntensity.clamp(0, 2);
    final intensityFactor = intensity == 0 ? 0.7 : (intensity == 2 ? 1.35 : 1.0);
    final fitnessDelta = intensity == 0 ? 4.0 : (intensity == 2 ? -3.0 : 1.0);
    final clubMatches = state.clubState(state.clubId)?.matchesPlayed ?? 0;

    final squad = <Player>[];
    for (final entry in state.players.entries) {
      if (entry.value.clubId != state.clubId) continue;
      final player = data.playerById(entry.key);
      if (player != null) squad.add(player);
    }
    if (squad.isEmpty) {
      return const TrainingReport(attributesImproved: 0, overallImproved: 0, players: []);
    }

    var attributesImproved = 0;
    var overallImproved = 0;
    var potentialImproved = 0;
    var potentialDeclined = 0;
    final improvedNames = <String>[];

    for (final player in squad) {
      final ps = state.players[player.id];
      if (ps == null) continue;
      final oldOverall = player.overall;

      // Индивидуальный фокус персонажа влияет на утомляемость.
      var personalFitness = fitnessDelta;
      if (state.mode == CareerMode.player && player.id == state.careerPlayerId) {
        final focus = state.playerCareer?.trainingFocus;
        if (focus == 'physical') {
          personalFitness -= 1.5;
        } else if (focus == 'tactical' || focus == 'passing') {
          personalFitness += 0.5;
        }
      }
      ps.addFitness(personalFitness + (focusKey == 'recovery' ? 4.0 : 0.0));
      final rng = Random(stableHash('training|${player.id}|${isoDate(date)}|${state.season}|${state.careerSeed}'));
      var changed = false;

      // Интенсивные тренировки несут риск травмы: тем выше, чем выше
      // интенсивность, возраст и предрасположенность игрока.
      if (ps.injuryWeeks <= 0 && intensity == 2) {
        final injuryRng = Random(stableHash('training_injury|${player.id}|${isoDate(date)}|${state.season}|${state.careerSeed}'));
        final focusRisk = focusKey == 'physical' ? 1.5 : (focusKey == 'recovery' ? 0.4 : 1.0);
        final ageRisk = player.age >= 32 ? 1.4 : (player.age >= 29 ? 1.15 : 1.0);
        final traitRisk = PlayerTraits.has(player, PlayerTrait.injuryProne) ? 1.6 : 1.0;
        final risk = 0.035 * focusRisk * ageRisk * traitRisk;
        if (injuryRng.nextDouble() < risk) {
          final weeks = 1 + injuryRng.nextInt(3);
          ps.injuryWeeks = weeks;
          ps.injuryTotalWeeks = weeks;
          ps.injuryReturnDate = null;
          ps.addMorale(-4);
          state.addInboxMessage(
            category: 'injury',
            title: 'Травма на тренировке: ${player.shortName}',
            body: '${player.shortName} получил повреждение на интенсивной тренировке '
                'и выбыл на $weeks нед. Стоит снизить нагрузку или дать игроку восстановление.',
            requiresAction: true,
            actionType: 'squad',
            targetId: player.id,
            date: date,
          );
          continue;
        }
      }

      // Возрастной спад идёт независимо от травм и выбранного фокуса.
      if (applyDecline(player: player, ps: ps, periodScale: 1.0, rng: rng)) {
        changed = true;
      }

      if (ps.injuryWeeks <= 0) {
        final individualRaw = state.individualPrograms[player.id];
        final individualFocus = individualRaw != null && isValidIndividualFocus(individualRaw) ? individualRaw : null;
        final playerFocus = individualFocus ?? focusKey;
        final trainingFacility = state.clubState(state.clubId)?.trainingLevel ?? 1;
        // Та же формула, что и у ИИ (ProgressionEngine): пользователь
        // выделяется только выбранным фокусом, интенсивностью и индивидуальной
        // программой, а не скрытой надбавкой к базе.
        final points = weeklyDevelopmentPoints(
          player: player,
          ps: ps,
          clubMatches: clubMatches,
          trainingLevel: trainingFacility,
          focusKey: playerFocus,
          intensityFactor: intensityFactor,
          individualBonus: individualFocus != null ? 1.12 : 1.0,
        );
        ps.trainingProgress += points;

        var guard = 0;
        while (ps.trainingProgress >= 10 && guard < 3) {
          guard++;
          ps.trainingProgress -= 10;
          final improved = improveAttribute(player, playerFocus, rng);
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
            state.addArticle(
              category: 'training',
              headline: 'Прогресс: ${player.shortName}',
              body: '${player.shortName} повысил общий рейтинг до ${player.overall} благодаря тренировкам.',
              date: date,
            );
          }
        }
        if (player.overall >= player.potential && ps.trainingAttributeGains > 2) {
          ps.trainingAttributeGains = 2;
        }
      }
      final potentialDelta = updateDynamicPotential(
        player: player,
        ps: ps,
        clubMatches: clubMatches,
        periodScale: 1.0,
      );
      if (potentialDelta != 0) {
        changed = true;
        if (potentialDelta > 0) {
          potentialImproved++;
          if (player.overall > oldOverall) overallImproved++;
          improvedNames.add(player.shortName);
          state.addArticle(
            category: 'training',
            headline: 'Потенциал вырос: ${player.shortName}',
            body: player.overall > oldOverall
                ? '${player.shortName} стабильно проявляет себя: потенциал вырос до ${player.potential}, рейтинг — до ${player.overall}.'
                : '${player.shortName} стабильно проявляет себя: потенциал вырос до ${player.potential}.',
            relatedPlayerIds: [player.id],
            date: date,
          );
        } else {
          potentialDeclined++;
          state.addArticle(
            category: 'training',
            headline: 'Спад: ${player.shortName}',
            body: '${player.shortName} потерял игровую практику и форму: потенциал снизился до ${player.potential}, рейтинг — до ${player.overall}.',
            relatedPlayerIds: [player.id],
            date: date,
          );
        }
      }
      if (changed) savePlayerDevelopment(state, player);
    }

    return TrainingReport(
      attributesImproved: attributesImproved,
      overallImproved: overallImproved,
      players: improvedNames,
      potentialImproved: potentialImproved,
      potentialDeclined: potentialDeclined,
    );
  }

  /// Сохраняет снимок прогресса игрока для загрузки поверх клона датасета.
  static void savePlayerDevelopment(CareerState state, Player player) {
    state.playerDevelopment[player.id] = PlayerDevelopment(
      age: player.age,
      overall: player.overall,
      potential: player.potential,
      attributes: Map<String, int>.of(player.attributes),
      goalkeeping: Map<String, int>.of(player.goalkeeping),
      positions: List<String>.of(player.positions),
      primaryPosition: player.primaryPosition,
    );
  }

  static double ageGrowthFactor(int age) {
    if (age <= 19) return 1.40;
    if (age <= 22) return 1.18;
    if (age <= 25) return 0.90;
    if (age <= 28) return 0.58;
    if (age <= 30) return 0.36;
    if (age <= 32) return 0.20;
    return 0.08;
  }

  static double declineAgeFactor(int age) {
    if (age < 29) return 0;
    if (age <= 30) return 0.25;
    if (age <= 32) return 0.58;
    if (age <= 34) return 0.92;
    if (age <= 36) return 1.28;
    return 1.55;
  }

  /// Постепенный возрастной спад: атрибуты теряются, каждые 3 потери снижают overall.
  static bool applyDecline({
    required Player player,
    required PlayerState ps,
    required double periodScale,
    required Random rng,
  }) {
    final factor = declineAgeFactor(player.age);
    if (factor <= 0) return false;
    ps.declineProgress += factor * periodScale * 0.9;
    var changed = false;
    var guard = 0;
    while (ps.declineProgress >= 10 && guard < 3) {
      guard++;
      ps.declineProgress -= 10;
      final dropped = _dropAttribute(player, rng);
      if (!dropped) {
        ps.declineProgress = min(ps.declineProgress, 9.5);
        break;
      }
      ps.declineAttributeLosses += 1;
      changed = true;
      if (ps.declineAttributeLosses >= 3 && player.overall > 40) {
        player.overall -= 1;
        ps.declineAttributeLosses -= 3;
        ps.marketValueEur = estimateMarketValue(player.overall, player.potential, player.age);
        player.marketValueEur = ps.marketValueEur;
      }
    }
    return changed;
  }

  static bool _dropAttribute(Player player, Random rng) {
    const physical = ['pace', 'acceleration', 'stamina', 'strength', 'agility', 'balance'];
    if (player.isGoalkeeper) {
      final pool = player.goalkeeping;
      final candidates = pool.keys.where((key) => pool[key]! > 1).toList();
      if (candidates.isEmpty) return false;
      final key = candidates[rng.nextInt(candidates.length)];
      pool[key] = pool[key]! - 1;
      return true;
    }
    final attrs = player.attributes;
    var candidates = physical.where((key) => attrs.containsKey(key) && attrs[key]! > 1).toList();
    if (candidates.isEmpty) {
      candidates = attrs.keys.where((key) => attrs[key]! > 1).toList();
    }
    if (candidates.isEmpty) return false;
    final key = candidates[rng.nextInt(candidates.length)];
    attrs[key] = attrs[key]! - 1;
    return true;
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
      case 'finishing':
        return group == 'FWD' ? 1.35 : (group == 'MID' ? 1.0 : 0.7);
      case 'passing':
        return group == 'MID' ? 1.35 : (group == 'DEF' ? 1.1 : 1.05);
      case 'dribbling':
        return group == 'FWD' ? 1.3 : (group == 'MID' ? 1.15 : 0.85);
      case 'tactical':
        return group == 'DEF' || group == 'MID' ? 1.15 : 1.05;
      case 'goalkeeping':
        return group == 'GK' ? 1.7 : 0.3;
      case 'recovery':
        return 0.35;
      default:
        return 1.0;
    }
  }

  static bool improveAttribute(Player player, String focusKey, Random rng) {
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
