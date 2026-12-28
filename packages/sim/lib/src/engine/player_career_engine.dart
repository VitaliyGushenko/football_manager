import 'dart:math';

import '../match/match_engine.dart';
import '../models/attribute_defs.dart';
import '../models/career_state.dart';
import '../models/club.dart';
import '../models/fixture.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/nationality.dart';
import '../models/player.dart';
import '../models/player_career.dart';
import '../tactics/tactical_plan.dart';
import '../tactics/tactical_resolver.dart';
import '../transfer/transfer_calendar.dart';
import 'pyramid_engine.dart';
import 'value_estimator.dart';
import 'wage_model.dart';

/// Результат работы AI-тренера клуба игрока на матч.
class CoachPlanResult {
  const CoachPlanResult({
    required this.plan,
    required this.decision,
    required this.reason,
  });

  final TacticalPlan plan;
  final PlayerCoachDecision decision;
  final String reason;
}

/// Политика доступных экранов и действий для режима карьеры.
class CareerModePolicy {
  const CareerModePolicy({
    required this.canEditTactics,
    required this.canEditLineup,
    required this.canUseTeamTalk,
    required this.canAccessBoard,
    required this.canAccessFinance,
    required this.canAccessTransfers,
    required this.canAccessScouting,
    required this.canAccessYouth,
    required this.canManageTeamTraining,
    required this.canOpenPlayerProfile,
    required this.canAccessPress,
    required this.isPlayerCareer,
  });

  final bool canEditTactics;
  final bool canEditLineup;
  final bool canUseTeamTalk;
  final bool canAccessBoard;
  final bool canAccessFinance;
  final bool canAccessTransfers;
  final bool canAccessScouting;
  final bool canAccessYouth;
  final bool canManageTeamTraining;
  final bool canOpenPlayerProfile;
  final bool canAccessPress;
  final bool isPlayerCareer;

  static const CareerModePolicy coach = CareerModePolicy(
    canEditTactics: true,
    canEditLineup: true,
    canUseTeamTalk: true,
    canAccessBoard: true,
    canAccessFinance: true,
    canAccessTransfers: true,
    canAccessScouting: true,
    canAccessYouth: true,
    canManageTeamTraining: true,
    canOpenPlayerProfile: false,
    canAccessPress: true,
    isPlayerCareer: false,
  );

  static const CareerModePolicy player = CareerModePolicy(
    canEditTactics: false,
    canEditLineup: false,
    canUseTeamTalk: false,
    canAccessBoard: false,
    canAccessFinance: false,
    canAccessTransfers: false,
    canAccessScouting: false,
    canAccessYouth: false,
    canManageTeamTraining: false,
    canOpenPlayerProfile: true,
    canAccessPress: true,
    isPlayerCareer: true,
  );

  static CareerModePolicy of(CareerState state) =>
      state.mode == CareerMode.player ? player : coach;
}

/// Создание карьеры игрока, генерация персонажа, выбор слабого клуба и
/// базовая логика AI-тренера.
class PlayerCareerEngine {
  const PlayerCareerEngine._();

  static const List<String> fieldPositions = [
    'CB',
    'LB',
    'RB',
    'DM',
    'CM',
    'AM',
    'LW',
    'RW',
    'ST',
  ];

  static const List<String> archetypes = [
    'finisher',
    'playmaker',
    'winger',
    'destroyer',
    'universal',
  ];

  static const List<int> minAge = [16];
  static const List<int> maxAge = [21];

  static const Map<String, List<String>> _adjacentPositions = {
    'CB': ['CB', 'DM'],
    'LB': ['LB', 'LW', 'CB'],
    'RB': ['RB', 'RW', 'CB'],
    'DM': ['DM', 'CM', 'CB'],
    'CM': ['CM', 'DM', 'AM'],
    'AM': ['AM', 'CM', 'LW', 'RW'],
    'LW': ['LW', 'RW', 'AM', 'ST'],
    'RW': ['RW', 'LW', 'AM', 'ST'],
    'ST': ['ST', 'LW', 'RW'],
  };

  static const Map<String, Map<String, int>> _archetypeOffsets = {
    'finisher': {
      'finishing': 11,
      'longShots': 6,
      'offTheBall': 8,
      'composure': 6,
      'heading': 4,
      'passing': -5,
      'tackling': -8,
      'marking': -8,
      'crossing': -2,
    },
    'playmaker': {
      'passing': 11,
      'vision': 11,
      'technique': 8,
      'decisions': 6,
      'firstTouch': 6,
      'finishing': -5,
      'tackling': -5,
      'pace': -3,
      'marking': -4,
    },
    'winger': {
      'dribbling': 11,
      'pace': 10,
      'acceleration': 10,
      'crossing': 8,
      'agility': 6,
      'tackling': -8,
      'marking': -9,
      'strength': -4,
    },
    'destroyer': {
      'tackling': 11,
      'marking': 10,
      'positioning': 8,
      'strength': 8,
      'stamina': 6,
      'decisions': 4,
      'finishing': -10,
      'dribbling': -6,
      'crossing': -5,
    },
    'universal': {
      'anticipation': 5,
      'decisions': 4,
      'teamwork': 6,
      'stamina': 5,
      'passing': 3,
      'technique': 3,
    },
  };

  static const Map<String, Map<String, int>> _positionOffsets = {
    'CB': {
      'marking': 4,
      'tackling': 4,
      'heading': 4,
      'strength': 3,
      'pace': -3,
      'finishing': -5,
      'passing': -2,
    },
    'LB': {
      'pace': 4,
      'stamina': 4,
      'crossing': 3,
      'tackling': 2,
      'finishing': -4,
    },
    'RB': {
      'pace': 4,
      'stamina': 4,
      'crossing': 3,
      'tackling': 2,
      'finishing': -4,
    },
    'DM': {
      'tackling': 3,
      'positioning': 4,
      'passing': 2,
      'finishing': -5,
      'pace': -2,
    },
    'CM': {
      'passing': 4,
      'vision': 3,
      'stamina': 4,
      'teamwork': 3,
      'finishing': -2,
    },
    'AM': {
      'passing': 4,
      'vision': 5,
      'technique': 4,
      'finishing': 3,
      'offTheBall': 4,
      'tackling': -4,
    },
    'LW': {
      'pace': 5,
      'acceleration': 5,
      'dribbling': 5,
      'crossing': 3,
      'finishing': 2,
      'tackling': -6,
      'marking': -6,
    },
    'RW': {
      'pace': 5,
      'acceleration': 5,
      'dribbling': 5,
      'crossing': 3,
      'finishing': 2,
      'tackling': -6,
      'marking': -6,
    },
    'ST': {
      'finishing': 6,
      'offTheBall': 5,
      'heading': 4,
      'strength': 3,
      'composure': 4,
      'passing': -3,
      'tackling': -8,
      'marking': -8,
    },
  };

  /// Проверка полей создания персонажа. Возвращает код ошибки или null.
  static String? validateProfile({
    required String name,
    required int age,
    required String position,
    required int heightCm,
    required int weightKg,
    required String preferredFoot,
    required String archetype,
  }) {
    final trimmed = name.trim();
    if (trimmed.length < 2 || trimmed.length > 24) return 'name';
    if (age < 16 || age > 21) return 'age';
    if (!fieldPositions.contains(position)) return 'position';
    if (heightCm < 155 || heightCm > 205) return 'height';
    if (weightKg < 45 || weightKg > 110) return 'weight';
    if (!const {'right', 'left', 'both'}.contains(preferredFoot)) return 'foot';
    if (!archetypes.contains(archetype)) return 'archetype';
    return null;
  }

  /// Детерминированный взвешенный выбор клуба из нижних 4 (или нижнего
  /// квартиля в маленькой лиге) по силе состава и репутации.
  static Club selectWeakClub(GameData data, String leagueId, int seed) {
    final candidates = <Club>[];
    for (final club in data.clubsOfLeague(leagueId)) {
      if (data.playersOfClub(club.id).length >= 16) candidates.add(club);
    }
    final pool = candidates.isNotEmpty ? candidates : data.clubsOfLeague(leagueId);
    if (pool.isEmpty) {
      throw ArgumentError.value(leagueId, 'leagueId', 'В лиге нет клубов');
    }
    final sorted = [...pool]..sort((a, b) {
        final byStrength = _clubStrength(a).compareTo(_clubStrength(b));
        return byStrength != 0 ? byStrength : a.id.compareTo(b.id);
      });
    final bottomCount = sorted.length >= 8 ? 4 : max(1, sorted.length ~/ 4);
    final bottom = sorted.take(bottomCount).toList(growable: false);
    final weights = <double>[];
    var total = 0.0;
    for (var i = 0; i < bottom.length; i++) {
      // Чем слабее клуб (меньше i), тем чуть выше вес.
      final weight = (bottom.length - i).toDouble();
      weights.add(weight);
      total += weight;
    }
    final rng = Random(stableHash('player_club|$leagueId|$seed'));
    var roll = rng.nextDouble() * total;
    for (var i = 0; i < bottom.length; i++) {
      roll -= weights[i];
      if (roll <= 0) return bottom[i];
    }
    return bottom.last;
  }

  static double _clubStrength(Club club) {
    final overall = club.squadOverall.clamp(0, 100) / 100.0;
    final reputation = club.reputation.clamp(0, 100) / 100.0;
    return overall * 0.65 + reputation * 0.35;
  }

  /// Генерация персонажа с атрибутами по архетипу и позиции.
  static Player generatePlayer({
    required GameData data,
    required Club club,
    required String id,
    required String name,
    required Nationality nationality,
    required int age,
    required String position,
    required int heightCm,
    required int weightKg,
    required String preferredFoot,
    required String archetype,
    required int seed,
    DateTime? startDate,
  }) {
    final start = startDate ?? DateTime(2025, 7, 1);
    final rng = Random(stableHash('player_gen|$seed|$id|$name|$position'));
    final overall = 56 + rng.nextInt(7); // 56..62
    final ageBonus = (21 - age).clamp(0, 5);
    final potential = (overall + 8 + ageBonus + rng.nextInt(4)).clamp(68, 86).toInt();
    final attrs = <String, int>{};
    for (final def in outfieldAttributeDefs) {
      final base = overall;
      final arche = _archetypeOffsets[archetype]?[def.key] ?? 0;
      final pos = _positionOffsets[position]?[def.key] ?? 0;
      final jitter = rng.nextInt(5) - 2;
      attrs[def.key] = (base + arche + pos + jitter).clamp(25, 88).toInt();
    }
    final positions = _adjacentPositions[position] ?? [position];
    final dob = isoDate(DateTime(start.year - age, start.month, start.day));
    final contractUntil = '${start.year + 2}-06-30';
    final marketValue = estimateMarketValue(overall, potential, age);
    final weeklyWage = estimateWeeklyWage(overall, age);
    final number = _nextSquadNumber(data, club.id);
    final trimmed = name.trim();
    final parts = trimmed.split(RegExp(r'\s+'));
    final shortName = parts.length > 1 ? parts.last : trimmed;
    return Player(
      id: id,
      sourceId: null,
      name: trimmed,
      shortName: shortName,
      nationality: nationality,
      age: age,
      dateOfBirth: dob,
      heightCm: heightCm,
      weightKg: weightKg,
      preferredFoot: preferredFoot,
      positions: positions,
      primaryPosition: position,
      overall: overall,
      potential: potential,
      attributes: attrs,
      goalkeeping: const <String, int>{},
      marketValueEur: marketValue,
      weeklyWageEur: weeklyWage,
      contractUntil: contractUntil,
      morale: 65,
      fitness: 100,
      form: 0,
      isGenerated: true,
      isLoanedIn: false,
      squadNumber: number,
      clubId: club.id,
    );
  }

  static int? _nextSquadNumber(GameData data, String clubId, {int? preferred}) {
    final used = <int>{
      for (final p in data.playersOfClub(clubId))
        if (p.squadNumber != null) p.squadNumber!,
    };
    if (preferred != null && preferred >= 1 && preferred <= 99 && !used.contains(preferred)) {
      return preferred;
    }
    for (var n = 1; n <= 99; n++) {
      if (!used.contains(n)) return n;
    }
    return null;
  }

  /// Создаёт полноценную карьеру игрока и возвращает состояние.
  static CareerState createPlayerCareer({
    required GameData data,
    required String name,
    required Nationality nationality,
    required int age,
    required String position,
    required int heightCm,
    required int weightKg,
    required String preferredFoot,
    required String archetype,
    required String leagueId,
    int? careerSeed,
    DateTime? startDate,
    int? preferredNumber,
  }) {
    final error = validateProfile(
      name: name,
      age: age,
      position: position,
      heightCm: heightCm,
      weightKg: weightKg,
      preferredFoot: preferredFoot,
      archetype: archetype,
    );
    if (error != null) {
      throw ArgumentError.value(error, 'profile', 'Некорректные данные игрока: $error');
    }
    final start = startDate ?? DateTime(2025, 7, 1);
    final seed = careerSeed ?? CareerState.generateCareerSeed();
    final club = selectWeakClub(data, leagueId, seed);
    final playerId = 'player:career:$seed';
    final player = generatePlayer(
      data: data,
      club: club,
      id: playerId,
      name: name,
      nationality: nationality,
      age: age,
      position: position,
      heightCm: heightCm,
      weightKg: weightKg,
      preferredFoot: preferredFoot,
      archetype: archetype,
      seed: seed,
      startDate: start,
    );
    final preferred = preferredNumber != null
        ? _nextSquadNumber(data, club.id, preferred: preferredNumber)
        : player.squadNumber;
    final finalPlayer = preferred == player.squadNumber
        ? player
        : _withNumber(player, preferred);
    data.registerPlayer(finalPlayer, leagueId);

    final state = CareerState.create(
      data: data,
      clubId: club.id,
      coachName: 'Главный тренер',
      coachNationality: 'Россия',
      coachAge: 42,
      startDate: start,
      careerSeed: seed,
    );
    final strategy = state.clubStrategies[club.id];
    final aiCoach = PlayerAICoach(
      name: strategy?.managerName ?? 'Главный тренер',
      quality: strategy?.managerQuality ?? 60,
      style: strategy?.style ?? 'balanced',
    );
    state.mode = CareerMode.player;
    state.playerCareer = PlayerCareerState(
      playerId: finalPlayer.id,
      aiCoach: aiCoach,
      agent: PlayerAgent(name: 'Независимый агент', quality: 45),
      coachTrust: 50,
      fanAffinity: 50,
      mediaReputation: 40,
    );
    state.coachName = aiCoach.name;
    state.coachAge = 42;
    state.newPlayers.add(finalPlayer);
    final ps = state.players[finalPlayer.id];
    if (ps != null) {
      ps.isYouth = false;
      ps.clubId = club.id;
      data.reassignPlayer(finalPlayer.id, club.id);
      ps.squadNumber = finalPlayer.squadNumber;
      ps.contractUntil = finalPlayer.contractUntil;
      ps.weeklyWageEur = finalPlayer.weeklyWageEur;
      ps.marketValueEur = finalPlayer.marketValueEur;
    }
    state.individualPrograms[finalPlayer.id] = 'balanced';

    // В режиме игрока нет цели совета директоров и тренерского приветствия.
    state.objectiveType = '';
    state.objectiveText = '';
    state.objectiveTarget = 0;
    state.cupObjectiveText = '';
    state.cupObjectiveTargetRound = 0;
    state.euroObjectiveText = '';
    state.euroObjectiveTargetStage = '';
    state.boardObjectiveMisses = 0;
    state.inbox.removeWhere((m) => m.category == 'board');
    state.newsFeed.removeWhere((a) => a.body.contains('главным тренером'));
    state.addArticle(
      category: 'club',
      headline: 'Добро пожаловать, ${finalPlayer.shortName}!',
      body: 'Вы начинаете карьеру игрока в ${club.name}. '
          'Позиция: ${positionFullLabel(finalPlayer.primaryPosition)}, '
          'номер ${finalPlayer.squadNumber ?? '—'}. '
          'Тренерский штаб оценит вас в тренировках и матчах.',
      relatedClubIds: [club.id],
      relatedPlayerIds: [finalPlayer.id],
      date: state.date,
    );
    return state;
  }

  static Player _withNumber(Player player, int? number) {
    return Player(
      id: player.id,
      sourceId: player.sourceId,
      name: player.name,
      shortName: player.shortName,
      nationality: player.nationality,
      age: player.age,
      dateOfBirth: player.dateOfBirth,
      heightCm: player.heightCm,
      weightKg: player.weightKg,
      preferredFoot: player.preferredFoot,
      positions: player.positions,
      primaryPosition: player.primaryPosition,
      overall: player.overall,
      potential: player.potential,
      attributes: player.attributes,
      goalkeeping: player.goalkeeping,
      marketValueEur: player.marketValueEur,
      weeklyWageEur: player.weeklyWageEur,
      contractUntil: player.contractUntil,
      morale: player.morale,
      fitness: player.fitness,
      form: player.form,
      isGenerated: player.isGenerated,
      isLoanedIn: player.isLoanedIn,
      squadNumber: number,
      clubId: player.clubId,
    );
  }

  /// Единый план AI-тренера клуба игрока для live-мата и быстрой симуляции.
  /// Решение по персонажу (старт / запас / вне заявки) сохраняется в состоянии.
  static CoachPlanResult coachPlan(GameData data, CareerState state, Fixture fixture) {
    final clubId = state.clubId;
    final club = data.clubById(clubId);
    final strategy = state.clubStrategies[clubId];
    final formation = formationSlots.containsKey(strategy?.formation)
        ? strategy!.formation
        : (club != null && formationSlots.containsKey(club.preferredFormation)
            ? club.preferredFormation
            : '4-3-3');
    final style = strategy?.style ?? 'balanced';
    final mentality = style == 'counter'
        ? 'defensive'
        : (style == 'possession' ? 'attacking' : 'balanced');
    final basePlan = TacticalPlan(
      formation: formation,
      mentality: mentality,
      pressing: style == 'possession' ? 2 : (style == 'counter' ? 0 : 1),
      tempo: style == 'counter' ? 2 : 1,
      width: style == 'possession' ? 1 : 1,
      passingStyle: style == 'counter' ? 0 : 1,
      defensiveLine: style == 'possession' ? 2 : 1,
    );
    final resolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: clubId,
      plan: basePlan,
      useUserSelection: false,
    );
    final lineup = List<String>.of(resolved.plan.lineup);
    final bench = <String>[for (final p in resolved.bench) p.id];
    var decision = PlayerCoachDecision.outOfSquad;
    var reason = 'Тренер не включил игрока в заявку';

    final career = state.playerCareer;
    final playerId = career?.playerId;
    if (career != null && playerId != null) {
      final player = data.playerById(playerId);
      final ps = state.players[playerId];
      if (player != null && ps != null && ps.clubId == clubId) {
        if (!ps.isAvailable) {
          decision = PlayerCoachDecision.outOfSquad;
          reason = ps.injuryWeeks > 0
              ? 'Травма — игрок не может играть'
              : 'Дисквалификация — игрок пропускает матч';
        } else if (lineup.contains(playerId)) {
          decision = PlayerCoachDecision.starter;
          reason = 'Тренер доверяет вам место в стартовом составе';
        } else {
          // Даём шанс вытеснить более слабого конкурента в линии с учётом
          // доверия тренера, формы и детерминированного разброса на матч.
          final rng = Random(stableHash('player_coach|${fixture.id}|$playerId|${state.careerSeed}'));
          final group = player.positionGroup;
          var weakestSlot = -1;
          var weakestScore = double.infinity;
          for (var i = 0; i < lineup.length && i < resolved.slots.length; i++) {
            final slot = resolved.slots[i];
            if (slot.player.positionGroup != group) continue;
            final st = state.players[slot.player.id];
            final score = slot.player.overall +
                (st?.form.clamp(-1.0, 1.0) ?? 0) * 2 -
                (100 - (st?.fitness ?? 100)).clamp(0, 100) * 0.04;
            if (score < weakestScore) {
              weakestScore = score;
              weakestSlot = i;
            }
          }
          final playerScore = player.overall +
              ps.form.clamp(-1.0, 1.0) * 2 +
              (career.coachTrust - 50) * 0.12 +
              (rng.nextDouble() * 3 - 1.5);
          final startChance = (0.22 +
                  (player.overall - 56) * 0.055 +
                  (career.coachTrust - 50) * 0.004 +
                  (playerScore - weakestScore) * 0.025)
              .clamp(0.08, 0.72)
              .toDouble();
          if (weakestSlot >= 0 && rng.nextDouble() < startChance) {
            lineup[weakestSlot] = playerId;
            decision = PlayerCoachDecision.starter;
            reason = 'Тренер поставил вас в стартовый состав';
          } else if (bench.contains(playerId) || rng.nextDouble() >= 0.22) {
            if (!bench.contains(playerId)) {
              if (bench.length >= 7) bench.removeLast();
              bench.add(playerId);
            }
            decision = PlayerCoachDecision.bench;
            reason = 'Тренер оставил вас на скамейке — выход ожидается по ходу матча';
          } else {
            decision = PlayerCoachDecision.outOfSquad;
            reason = 'Высокая конкуренция — игрок вне заявки на этот матч';
          }
        }
      }
      career.lastDecisionFixtureId = fixture.id;
      career.lastDecisionStatus = switch (decision) {
        PlayerCoachDecision.starter => 'starter',
        PlayerCoachDecision.bench => 'bench',
        PlayerCoachDecision.outOfSquad => 'out',
      };
      career.lastDecisionReason = reason;
    }
    final plan = basePlan.copyWith(
      formation: resolved.plan.formation,
      lineup: lineup,
      bench: bench,
    );
    return CoachPlanResult(plan: plan, decision: decision, reason: reason);
  }

  /// Записывает матч в личный журнал и обновляет личные шкалы.
  static void recordMatch(
    GameData data,
    CareerState state,
    MatchReport report,
    Fixture fixture,
  ) {
    final career = state.playerCareer;
    if (career == null) return;
    final playerId = career.playerId;
    final clubId = state.clubId;
    if (report.homeClubId != clubId && report.awayClubId != clubId) return;
    if (career.matchLog.any((log) => log.fixtureId == report.fixtureId)) return;
    final home = report.homeClubId == clubId;
    final lineup = home ? report.homeLineup : report.awayLineup;
    final started = lineup.contains(playerId);
    var minutes = started ? 90 : 0;
    int? subOnMinute;
    var goals = 0;
    var assists = 0;
    var yellow = 0;
    var red = 0;
    for (final event in report.events) {
      if (event.clubId != clubId) continue;
      switch (event.type) {
        case MatchEventType.goal:
          if (event.playerId == playerId) goals += 1;
          if (event.assistPlayerId == playerId) assists += 1;
          break;
        case MatchEventType.yellowCard:
          if (event.playerId == playerId) yellow += 1;
          break;
        case MatchEventType.redCard:
          if (event.playerId == playerId) {
            red += 1;
            minutes = max(0, minutes - (90 - event.minute.clamp(1, 90)));
          }
          break;
        case MatchEventType.substitution:
          if (event.playerInId == playerId) {
            final minute = event.minute.clamp(1, 90);
            minutes += 90 - minute;
            subOnMinute = minute;
          }
          if (event.playerId == playerId) {
            final minute = event.minute.clamp(1, 90);
            minutes = max(0, minutes - (90 - minute));
          }
          break;
        default:
          break;
      }
    }
    final rating = report.ratings[playerId] ??
        (minutes > 0 ? 6.2 : 0.0);
    final motm = report.motmPlayerId == playerId;
    final opponent = home ? report.awayClubId : report.homeClubId;
    final log = PlayerMatchLog(
      fixtureId: report.fixtureId,
      date: fixture.date,
      season: fixture.season,
      clubId: clubId,
      opponentClubId: opponent,
      competitionId: fixture.leagueId,
      home: home,
      minutes: minutes,
      started: started,
      subOnMinute: subOnMinute,
      goals: goals,
      assists: assists,
      yellowCards: yellow,
      redCards: red,
      rating: rating,
      motm: motm,
      homeScore: report.homeScore,
      awayScore: report.awayScore,
    );
    career.matchLog.add(log);
    if (career.matchLog.length > 200) {
      career.matchLog.removeRange(0, career.matchLog.length - 200);
    }
    if (minutes > 0) {
      final delta = ((rating - 6.5) * 5).round() + goals * 6 + assists * 3 -
          red * 12 - yellow * 2 + (motm ? 6 : 0);
      career.addCoachTrust(delta);
      career.addFanAffinity(((rating - 6.4) * 4).round() + goals * 4 + (motm ? 4 : 0));
      career.addMediaReputation(((rating - 6.5) * 3).round() + goals * 5 + assists * 2 + (motm ? 5 : 0));
    }
    if (goals > 0) {
      career.achievements.add('Гол в матче ${fixture.id}');
    }
    if (motm) {
      career.achievements.add('MOTM в матче ${fixture.id}');
    }
    if (career.achievements.length > 100) {
      career.achievements.removeRange(0, career.achievements.length - 100);
    }
  }

  /// Является ли матч матчем клуба игрока.
  static bool isPlayerClubFixture(CareerState state, Fixture fixture) {
    return state.mode == CareerMode.player &&
        (fixture.homeClubId == state.clubId || fixture.awayClubId == state.clubId);
  }

  /// Устанавливает индивидуальный тренировочный фокус персонажа.
  static void setTrainingFocus(CareerState state, PlayerTrainingFocus focus) {
    final pc = state.playerCareer;
    if (pc == null) return;
    pc.trainingFocus = focus.name;
    state.individualPrograms[pc.playerId] = focus.name;
  }

  static Player _clonePlayer(
    Player player, {
    String? clubId,
    int? squadNumber,
    String? contractUntil,
    int? weeklyWageEur,
    bool clearClub = false,
    bool clearNumber = false,
  }) {
    return Player(
      id: player.id,
      sourceId: player.sourceId,
      name: player.name,
      shortName: player.shortName,
      nationality: player.nationality,
      age: player.age,
      dateOfBirth: player.dateOfBirth,
      heightCm: player.heightCm,
      weightKg: player.weightKg,
      preferredFoot: player.preferredFoot,
      positions: player.positions,
      primaryPosition: player.primaryPosition,
      overall: player.overall,
      potential: player.potential,
      attributes: player.attributes,
      goalkeeping: player.goalkeeping,
      marketValueEur: player.marketValueEur,
      weeklyWageEur: weeklyWageEur ?? player.weeklyWageEur,
      contractUntil: contractUntil ?? player.contractUntil,
      morale: player.morale,
      fitness: player.fitness,
      form: player.form,
      isGenerated: player.isGenerated,
      isLoanedIn: player.isLoanedIn,
      squadNumber: clearNumber ? null : (squadNumber ?? player.squadNumber),
      clubId: clearClub ? null : (clubId ?? player.clubId),
    );
  }

  static void _replacePlayerObject(GameData data, CareerState state, Player updated) {
    data.removePlayer(updated.id);
    final leagueId = updated.clubId == null ? null : data.clubById(updated.clubId!)?.leagueId;
    data.registerPlayer(updated, leagueId);
    final idx = state.newPlayers.indexWhere((p) => p.id == updated.id);
    if (idx >= 0) {
      state.newPlayers[idx] = updated;
    } else {
      state.newPlayers.add(updated);
    }
  }

  static String _contractEndFor(DateTime date, {int years = 3}) {
    final endYear = date.month >= 7 ? date.year + years : date.year + years - 1;
    return '$endYear-06-30';
  }

  /// Ежедневная персональная логика: предложения продления/переходов,
  /// интерес клубов и свободные агенты. Вызывается из CareerEngine.
  static void processDay(GameData data, CareerState state, DateTime date) {
    final pc = state.playerCareer;
    if (state.mode != CareerMode.player || pc == null) return;
    final playerId = pc.playerId;
    final player = data.playerById(playerId);
    final ps = state.players[playerId];
    if (player == null || ps == null) return;
    final today = isoDate(date);

    // Предложения имеют срок действия: просроченные убираем, чтобы игрок не
    // мог принять «старое» предложение через год после его появления.
    pc.offers.removeWhere((offer) => offer.isExpiredOn(date));

    // Свободный агент: предложения приходят регулярно, чтобы не было тупика.
    if (ps.clubId == null || state.clubId.isEmpty) {
      if (pc.offers.where((o) => o.kind == PlayerOfferKind.contract).isEmpty &&
          (date.day == 1 || date.day % 5 == 0)) {
        _generateFreeAgentOffers(data, state, date);
      }
      return;
    }

    // Продление контракта: за 6–12 месяцев до истечения, раз в месяц.
    final contractEnd = DateTime.tryParse(ps.contractUntil);
    final monthsLeft = contractEnd == null
        ? 99
        : ((contractEnd.year - date.year) * 12 + contractEnd.month - date.month);
    final hasRenewal = pc.offers.any(
      (o) => o.kind == PlayerOfferKind.contract && o.clubId == state.clubId,
    );
    if (date.day == 1 &&
        monthsLeft <= 10 &&
        monthsLeft >= -1 &&
        !hasRenewal &&
        pc.lastOfferDate != today) {
      final wage = (ps.weeklyWageEur * 1.2).round().clamp(
            estimateWeeklyWage(player.overall, player.age),
            estimateWeeklyWage(player.overall, player.age) * 2,
          );
      final years = player.age <= 24 ? 3 : (player.age <= 30 ? 2 : 1);
      final offer = PlayerCareerOffer(
        id: 'player-offer:contract:${state.clubId}:$today',
        clubId: state.clubId,
        kind: PlayerOfferKind.contract,
        weeklyWageEur: wage,
        contractUntil: _contractEndFor(date, years: years),
        createdAt: today,
      );
      pc.offers.add(offer);
      pc.lastOfferDate = today;
      state.addArticle(
        category: 'contract',
        headline: '${data.clubById(state.clubId)?.name ?? 'Клуб'} предлагает новый контракт',
        body: '${player.name} получил предложение о продлении контракта до '
            '${offer.contractUntil} с зарплатой ${offer.weeklyWageEur} €/нед.',
        relatedClubIds: [state.clubId],
        relatedPlayerIds: [playerId],
        storyId: 'player-contract-offer:${state.clubId}:$today',
        date: date,
      );
    }

    // Трансферные окна: интерес других клубов (лето/январь), раз в месяц.
    final inWindow = date.month == 1 || date.month == 7 || date.month == 8;
    if (date.day == 10 && inWindow) {
      final transfers = pc.offers.where((o) => o.kind == PlayerOfferKind.transfer).length;
      final avgRating = ps.averageRating;
      final attractive = pc.transferRequested ||
          avgRating >= 6.6 ||
          pc.mediaReputation >= 50 ||
          player.overall >= 60 ||
          player.potential >= 78;
      if (attractive && transfers < 3) {
        _generateTransferOffers(data, state, date, maxCount: pc.transferRequested ? 3 : 2);
      }
    }
  }

  static void _generateFreeAgentOffers(GameData data, CareerState state, DateTime date) {
    final pc = state.playerCareer;
    if (pc == null) return;
    final player = data.playerById(pc.playerId);
    if (player == null) return;
    final rng = Random(stableHash('player_free_agent|${pc.playerId}|${isoDate(date)}|${state.careerSeed}'));
    final clubs = [
      for (final club in data.clubs)
        if (!PyramidEngine.isDormantPoolClub(data, club.id) &&
            data.playersOfClub(club.id).length < 30)
          club,
    ]..sort((a, b) => a.reputation.compareTo(b.reputation));
    if (clubs.isEmpty) return;
    final start = rng.nextInt(clubs.length);
    final count = clampsInt(2 + rng.nextInt(2), 1, clubs.length);
    final today = isoDate(date);
    for (var i = 0; i < count; i++) {
      final club = clubs[(start + i * 3) % clubs.length];
      if (pc.offers.any((o) => o.kind == PlayerOfferKind.contract && o.clubId == club.id)) {
        continue;
      }
      final baseWage = estimateWeeklyWage(player.overall, player.age);
      final wage = (baseWage * (0.9 + rng.nextDouble() * 0.5)).round();
      pc.offers.add(
        PlayerCareerOffer(
          id: 'player-offer:contract:${club.id}:$today:$i',
          clubId: club.id,
          kind: PlayerOfferKind.contract,
          weeklyWageEur: wage,
          contractUntil: _contractEndFor(date, years: player.age <= 26 ? 3 : 2),
          createdAt: today,
          squadNumber: _nextSquadNumber(data, club.id),
          expiresOn: isoDate(date.add(const Duration(days: 30))),
        ),
      );
    }
    pc.lastOfferDate = today;
    if (pc.offers.isNotEmpty) {
      state.addArticle(
        category: 'transfer',
        headline: 'Свободный агент ${player.shortName}: есть предложения',
        body: '${player.name} получил ${pc.offers.length} предложений от клубов.',
        relatedPlayerIds: [player.id],
        storyId: 'player-free-agent-offers:$today',
        date: date,
      );
    }
  }

  static void _generateTransferOffers(
    GameData data,
    CareerState state,
    DateTime date, {
    required int maxCount,
  }) {
    final pc = state.playerCareer;
    if (pc == null) return;
    final player = data.playerById(pc.playerId);
    final ps = state.players[pc.playerId];
    if (player == null || ps == null || ps.clubId == null) return;
    final currentClub = data.clubById(ps.clubId!);
    final currentRep = currentClub?.reputation ?? 50;
    final rng = Random(stableHash('player_transfer|${pc.playerId}|${isoDate(date)}|${state.careerSeed}'));
    // Клуб-кандидат должен реально нуждаться в позиции игрока и быть в
    // пределах досягаемости по репутации: из слабейшего клуба нельзя уйти
    // в гранд в первое же окно, если игрок ещё не звезда.
    final reach = 10 +
        (pc.transferRequested ? 10 : 0) +
        (player.overall >= 80 ? 8 : (player.overall >= 72 ? 4 : 0));
    final positionGroup = player.positionGroup;
    final candidates = [
      for (final club in data.clubs)
        if (club.id != ps.clubId &&
            club.reputation >= currentRep - 8 &&
            club.reputation <= currentRep + reach &&
            data.playersOfClub(club.id).length < 30 &&
            data.playersOfClub(club.id).where((p) => p.positionGroup == positionGroup).length < 10 &&
            !PyramidEngine.isDormantPoolClub(data, club.id) &&
            !club.id.startsWith('club:pool_'))
        club,
    ]..sort((a, b) => b.reputation.compareTo(a.reputation));
    if (candidates.isEmpty) return;
    final today = isoDate(date);
    final existing = pc.offers
        .where((o) => o.kind == PlayerOfferKind.transfer)
        .map((o) => o.clubId)
        .toSet();
    var added = 0;
    final pool = List<Club>.of(candidates);
    while (added < maxCount && pool.isNotEmpty) {
      final pick = pool.removeAt(rng.nextInt(pool.length));
      if (existing.contains(pick.id)) continue;
      final demand = WageModel.transferDemand(
        currentWage: ps.weeklyWageEur,
        overall: player.overall,
        age: player.age,
        buyerReputation: pick.reputation,
        form: ps.form,
      );
      final wage = (demand * (1.03 + rng.nextDouble() * 0.10)).round();
      pc.offers.add(
        PlayerCareerOffer(
          id: 'player-offer:transfer:${pick.id}:$today:$added',
          clubId: pick.id,
          kind: PlayerOfferKind.transfer,
          weeklyWageEur: wage,
          contractUntil: _contractEndFor(date, years: 3),
          createdAt: today,
          squadNumber: _nextSquadNumber(data, pick.id),
          expiresOn: isoDate(date.add(const Duration(days: 21))),
        ),
      );
      added++;
    }
    if (added > 0) {
      state.addArticle(
        category: 'transfer',
        headline: 'Интерес к ${player.shortName}',
        body: 'В прессе появились сообщения об интересе к ${player.name} со стороны других клубов.',
        outletId: 'transfer_radar',
        relatedPlayerIds: [player.id],
        isRumor: true,
        storyId: 'player-transfer-rumor:$today',
        date: date,
      );
    }
  }

  static int clampsInt(int v, int minV, int maxV) => v < minV ? minV : (v > maxV ? maxV : v);

  /// Принимает предложение персонажу: продление или переход в другой клуб.
  static bool acceptOffer(GameData data, CareerState state, String offerId) {
    final pc = state.playerCareer;
    if (pc == null) return false;
    final idx = pc.offers.indexWhere((o) => o.id == offerId);
    if (idx < 0) return false;
    final offer = pc.offers[idx];
    final ps = state.players[pc.playerId];
    final player = data.playerById(pc.playerId);
    if (ps == null || player == null) return false;
    final club = data.clubById(offer.clubId);
    if (club == null) return false;
    final today = isoDate(state.date);
    if (offer.isExpiredOn(state.date)) {
      pc.offers.removeAt(idx);
      return false;
    }

    // Переход в другой клуб возможен только в трансферное окно и при
    // свободном месте в заявке (продление и подписание свободным агентом —
    // без этого ограничения).
    if (offer.kind == PlayerOfferKind.transfer) {
      if (ps.clubId != null && TransferCalendar.windowFor(state.date) == TransferWindow.closed) {
        return false;
      }
      if (data.playersOfClub(club.id).length >= 30) return false;
    }

    if (offer.kind == PlayerOfferKind.contract &&
        ps.clubId != null &&
        ps.clubId == offer.clubId) {
      // Продление контракта с текущим клубом.
      ps.contractUntil = offer.contractUntil;
      ps.weeklyWageEur = offer.weeklyWageEur;
      ps.squadNumber ??= _nextSquadNumber(data, ps.clubId!);
      final updated = _clonePlayer(
        player,
        clubId: ps.clubId,
        squadNumber: ps.squadNumber,
        contractUntil: ps.contractUntil,
        weeklyWageEur: ps.weeklyWageEur,
      );
      _replacePlayerObject(data, state, updated);
      pc.offers.removeAt(idx);
      pc.addCoachTrust(2);
      state.addArticle(
        category: 'contract',
        headline: '${player.shortName} продлил контракт',
        body: '${player.name} продлил контракт с ${club.name} до ${offer.contractUntil}.',
        relatedClubIds: [club.id],
        relatedPlayerIds: [player.id],
        storyId: 'player-contract-signed:${player.id}:$today',
        date: state.date,
      );
      return true;
    }

    // Переход в другой клуб (или подписание свободного агента).
    final oldClubId = ps.clubId;
    final number = _nextSquadNumber(data, club.id) ?? offer.squadNumber;
    ps.clubId = club.id;
    data.reassignPlayer(pc.playerId, club.id);
    ps.squadNumber = number;
    ps.contractUntil = offer.contractUntil;
    ps.weeklyWageEur = offer.weeklyWageEur;
    ps.morale = (ps.morale + 6).clamp(15.0, 98.0).toDouble();
    ps.promisedRole = null;
    ps.unfulfilledPromiseMatches = 0;
    final updated = _clonePlayer(
      player,
      clubId: club.id,
      squadNumber: number,
      contractUntil: offer.contractUntil,
      weeklyWageEur: offer.weeklyWageEur,
    );
    _replacePlayerObject(data, state, updated);
    state.clubId = club.id;
    state.lineup = <String>[];
    state.bench = <String>[];
    state.forgetPlayerTactics(player.id);
    state.incomingOffers.clear();
    state.transferListed.clear();
    state.loanListed.clear();
    pc.offers.clear();
    pc.transferRequested = false;
    pc.coachTrust = 55;
    pc.fanAffinity = 50;
    pc.addMediaReputation(4);
    final strategy = state.clubStrategies[club.id];
    if (strategy != null) {
      pc.aiCoach = PlayerAICoach(
        name: strategy.managerName,
        quality: strategy.managerQuality,
        style: strategy.style,
      );
    }
    state.addArticle(
      category: 'transfer',
      headline: '${player.shortName} переходит в ${club.name}',
      body: oldClubId == null
          ? 'Свободный агент ${player.name} подписал контракт с ${club.name} до ${offer.contractUntil}.'
          : '${player.name} перешёл из ${data.clubById(oldClubId)?.name ?? oldClubId} в ${club.name}. '
              'Новый контракт действует до ${offer.contractUntil}.',
      relatedClubIds: [if (oldClubId != null) oldClubId, club.id],
      relatedPlayerIds: [player.id],
      storyId: 'player-transfer:${player.id}:$today',
      date: state.date,
    );
    return true;
  }

  static bool declineOffer(CareerState state, String offerId) {
    final pc = state.playerCareer;
    if (pc == null) return false;
    final before = pc.offers.length;
    pc.offers.removeWhere((o) => o.id == offerId);
    return pc.offers.length != before;
  }

  /// Запрос на трансфер: доверие тренера и болельщиков падает, интерес клубов растёт.
  static bool requestTransfer(GameData data, CareerState state) {
    final pc = state.playerCareer;
    if (pc == null || state.clubId.isEmpty) return false;
    if (pc.transferRequested) return false;
    pc.transferRequested = true;
    pc.addCoachTrust(-8);
    pc.addFanAffinity(-3);
    final player = data.playerById(pc.playerId);
    state.addArticle(
      category: 'transfer',
      headline: '${player?.shortName ?? 'Игрок'} запросил трансфер',
      body: 'Игрок уведомил клуб о желании сменить команду.',
      outletId: 'transfer_radar',
      relatedClubIds: [state.clubId],
      relatedPlayerIds: [pc.playerId],
      storyId: 'player-transfer-request:${pc.playerId}:${isoDate(state.date)}',
      date: state.date,
    );
    return true;
  }

  /// Межсезонная обработка персонажа: контракт, свободный агент, смена AI-тренера.
  static void onSeasonStart(GameData data, CareerState state, DateTime newDate, int endYear) {
    final pc = state.playerCareer;
    if (state.mode != CareerMode.player || pc == null) return;
    final ps = state.players[pc.playerId];
    final player = data.playerById(pc.playerId);
    if (ps == null || player == null) return;
    final contractEnd = DateTime.tryParse(ps.contractUntil);
    final expired = contractEnd == null || !contractEnd.isAfter(DateTime(endYear, 6, 30));
    if (expired) {
      ps.clubId = null;
      data.reassignPlayer(pc.playerId, null);
      ps.squadNumber = null;
      ps.contractUntil = isoDate(newDate);
      state.clubId = '';
      state.lineup = <String>[];
      state.bench = <String>[];
      state.forgetPlayerTactics(pc.playerId);
      final updated = _clonePlayer(
        player,
        clearClub: true,
        clearNumber: true,
      );
      _replacePlayerObject(data, state, updated);
      pc.offers.clear();
      _generateFreeAgentOffers(data, state, newDate);
      state.addArticle(
        category: 'contract',
        headline: '${player.shortName} стал свободным агентом',
        body: 'Контракт ${player.name} истёк. Игрок ищет новый клуб.',
        relatedPlayerIds: [player.id],
        storyId: 'player-free-agent:${player.id}:${isoDate(newDate)}',
        date: newDate,
      );
      return;
    }
    // Обновляем AI-тренера после межсезонных перестановок в клубе.
    final clubId = ps.clubId;
    if (clubId != null) {
      state.clubId = clubId;
      final strategy = state.clubStrategies[clubId];
      if (strategy != null) {
        pc.aiCoach = PlayerAICoach(
          name: strategy.managerName,
          quality: strategy.managerQuality,
          style: strategy.style,
        );
      }
      ps.addMorale(2);
    }
  }
}
