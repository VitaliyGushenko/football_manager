import 'dart:math';

import '../contract/player_talks.dart' show formatEuroShort;
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import 'relations.dart';

/// Сценарий мира для новой карьеры: стартовые условия и характер истории.
class WorldScenario {
  const WorldScenario({
    required this.id,
    required this.title,
    required this.description,
    required this.tag,
  });

  final String id;
  final String title;
  final String description;

  /// Короткая метка-акцент: «сложно», «деньги», «молодость»…
  final String tag;
}

/// Шесть сценариев старта карьеры тренера.
class ScenarioLibrary {
  const ScenarioLibrary._();

  static const String classicId = 'classic';

  static const List<WorldScenario> all = <WorldScenario>[
    WorldScenario(
      id: 'classic',
      title: 'Классика',
      description: 'Привычный старт: стандартный бюджет, состав и ожидания совета.',
      tag: 'обычный мир',
    ),
    WorldScenario(
      id: 'crisis',
      title: 'На грани',
      description: 'Бюджет урезан, звёзды недовольны, совет на взводе. Спасите клуб — или станьте легендой.',
      tag: 'испытание',
    ),
    WorldScenario(
      id: 'golden_generation',
      title: 'Золотое поколение',
      description: 'В академии подросли сразу несколько талантов с высоким потенциалом.',
      tag: 'молодость',
    ),
    WorldScenario(
      id: 'sleeping_giant',
      title: 'Спящий гигант',
      description: 'Громкое имя и большая история, но состав и финансы требуют перезапуска.',
      tag: 'возрождение',
    ),
    WorldScenario(
      id: 'money_club',
      title: 'Новый владелец',
      description: 'Большие деньги и большие ожидания: совет требует результата сразу.',
      tag: 'деньги',
    ),
    WorldScenario(
      id: 'underdog',
      title: 'Команда-сюрприз',
      description: 'Скромный бюджет, зато сплочённая раздевалка и терпеливый совет.',
      tag: 'андердог',
    ),
  ];

  static WorldScenario? byId(String id) {
    for (final scenario in all) {
      if (scenario.id == id) return scenario;
    }
    return null;
  }

  static WorldScenario byIdOrClassic(String id) => byId(id) ?? all.first;
}

/// Применение модификаторов сценария к только что созданной карьере.
class ScenarioEngine {
  const ScenarioEngine._();

  static void apply(GameData data, CareerState state, String scenarioId) {
    final scenario = ScenarioLibrary.byId(scenarioId);
    state.scenarioId = scenario?.id ?? ScenarioLibrary.classicId;
    if (scenario == null || scenario.id == ScenarioLibrary.classicId) return;
    final clubId = state.clubId;
    final clubState = state.clubState(clubId);
    final club = data.clubById(clubId);
    if (clubState == null || club == null) return;
    final rng = Random(stableHash('scenario|${scenario.id}|${state.careerSeed}|$clubId'));
    final squad = RelationsEngine.squadIds(data, state);

    switch (scenario.id) {
      case 'crisis':
        clubState.transferBudgetEur = (clubState.transferBudgetEur * 0.4).round();
        clubState.balanceEur = (clubState.balanceEur * 0.6).round();
        state.boardConfidence = 45;
        state.fanMood = 48;
        final stars = [...squad]..sort((a, b) {
            final pa = data.playerById(a)?.overall ?? 0;
            final pb = data.playerById(b)?.overall ?? 0;
            return pb.compareTo(pa);
          });
        for (final id in stars.take(3)) {
          final ps = state.players[id];
          if (ps == null) continue;
          ps.addMorale(-18);
        }
        break;
      case 'golden_generation':
        final young = <String>[];
        for (final entry in state.players.entries) {
          final ps = entry.value;
          if (ps.clubId != clubId) continue;
          final player = data.playerById(entry.key);
          if (player == null || player.age > 21) continue;
          young.add(entry.key);
        }
        young.sort((a, b) {
          final pa = data.playerById(a)!;
          final pb = data.playerById(b)!;
          final byAge = pa.age.compareTo(pb.age);
          if (byAge != 0) return byAge;
          return pa.potential.compareTo(pb.potential);
        });
        for (final id in young.take(3)) {
          final player = data.playerById(id)!;
          final ps = state.players[id]!;
          final boost = 6 + rng.nextInt(5);
          player.potential = (player.potential + boost).clamp(player.overall, 92).toInt();
          player.overall = min(player.potential, player.overall + 3);
          ps.seasonStartOverall = player.overall;
          ps.seasonStartPotential = player.potential;
          if (player.age <= 19) ps.isYouth = true;
          ps.addMorale(8);
        }
        break;
      case 'sleeping_giant':
        state.clubReputation[clubId] = ((state.clubReputation[clubId] ?? club.reputation) + 10).clamp(20, 99).toInt();
        clubState.transferBudgetEur = (clubState.transferBudgetEur * 0.7).round();
        clubState.balanceEur = (clubState.balanceEur * 0.7).round();
        state.fanMood = 65;
        state.boardConfidence = 58;
        break;
      case 'money_club':
        clubState.transferBudgetEur = (clubState.transferBudgetEur * 1.8).round() + 15000000;
        clubState.balanceEur += 20000000;
        state.fanMood = 58;
        state.boardConfidence = 72;
        state.objectiveTarget = max(1, state.objectiveTarget - 2);
        break;
      case 'underdog':
        clubState.transferBudgetEur = (clubState.transferBudgetEur * 0.8).round();
        state.boardConfidence = 70;
        state.fanMood = 68;
        for (final id in squad) {
          state.players[id]?.addMorale(8);
        }
        break;
      default:
        break;
    }
  }
}

/// Описание челленджа «Сценарий недели» (детерминирован по ISO-неделе).
class ChallengeDef {
  const ChallengeDef({
    required this.weekKey,
    required this.seed,
    required this.clubId,
    required this.clubName,
    required this.scenarioId,
    required this.title,
    required this.objective,
    required this.target,
    required this.objectiveText,
    required this.durationDays,
  });

  final String weekKey;
  final int seed;
  final String clubId;
  final String clubName;
  final String scenarioId;
  final String title;

  /// `unbeaten` | `wins` | `clean_sheets` | `goals`.
  final String objective;
  final int target;
  final String objectiveText;
  final int durationDays;
}

/// Состояние активного челленджа в сохранении.
class ChallengeState {
  ChallengeState({
    required this.weekKey,
    required this.title,
    required this.objective,
    required this.target,
    required this.objectiveText,
    required this.startDate,
    required this.deadlineDate,
    this.progress = 0,
    this.status = 'active',
  });

  final String weekKey;
  final String title;
  final String objective;
  final int target;
  final String objectiveText;
  final String startDate;
  final String deadlineDate;
  int progress;
  String status;

  bool get isActive => status == 'active';
  bool get isDone => status == 'done';
  bool get isFailed => status == 'failed';

  /// Оценка результата: S — с запасом, A — уверенно, B — впритык.
  String get grade {
    if (!isDone) return '—';
    final over = progress - target;
    if (over >= 2) return 'S';
    if (over >= 1) return 'A';
    return 'B';
  }

  factory ChallengeState.fromJson(Map<String, dynamic> json) => ChallengeState(
        weekKey: json['weekKey'] as String? ?? '',
        title: json['title'] as String? ?? '',
        objective: json['objective'] as String? ?? 'wins',
        target: (json['target'] as num?)?.toInt() ?? 1,
        objectiveText: json['objectiveText'] as String? ?? '',
        startDate: json['startDate'] as String? ?? '',
        deadlineDate: json['deadlineDate'] as String? ?? '',
        progress: (json['progress'] as num?)?.toInt() ?? 0,
        status: json['status'] as String? ?? 'active',
      );

  Map<String, dynamic> toJson() => {
        'weekKey': weekKey,
        'title': title,
        'objective': objective,
        'target': target,
        'objectiveText': objectiveText,
        'startDate': startDate,
        'deadlineDate': deadlineDate,
        'progress': progress,
        'status': status,
      };
}

/// Движок «Сценария недели»: офлайн-челлендж с детерминированным сидом.
class ChallengeEngine {
  const ChallengeEngine._();

  static const List<String> _scenarios = ['crisis', 'underdog', 'sleeping_giant', 'golden_generation'];

  /// ISO-неделя: возвращает (год, номер недели).
  static (int, int) isoWeek(DateTime date) {
    final day = DateTime.utc(date.year, date.month, date.day);
    final thursday = day.add(Duration(days: 4 - (day.weekday == DateTime.sunday ? 7 : day.weekday)));
    final year = thursday.year;
    final firstThursday = DateTime.utc(year, 1, 1).add(Duration(days: 4 - (DateTime.utc(year, 1, 1).weekday == DateTime.sunday ? 7 : DateTime.utc(year, 1, 1).weekday)));
    final week = 1 + thursday.difference(firstThursday).inDays ~/ 7;
    return (year, week);
  }

  static String weekKeyFor(DateTime now) {
    final iso = isoWeek(now);
    return '${iso.$1}-W${iso.$2.toString().padLeft(2, '0')}';
  }

  /// Детерминированный челлендж текущей недели: одинаков на всех устройствах.
  static ChallengeDef weekly(GameData data, DateTime now) {
    final weekKey = weekKeyFor(now);
    final rng = Random(stableHash('challenge|$weekKey|v1'));
    final pool = data.clubs
        .where((c) => c.reputation >= 55 && c.reputation <= 80 && c.country != 'RUS')
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    if (pool.isEmpty) {
      final sorted = [...data.clubs]..sort((a, b) => a.id.compareTo(b.id));
      pool.addAll(sorted.take(1));
    }
    final club = pool[rng.nextInt(pool.length)];
    final scenarioId = _scenarios[rng.nextInt(_scenarios.length)];
    final objectives = <(String, int, String)>[
      ('unbeaten', 5, 'Не проигрывать 5 матчей подряд'),
      ('wins', 4, 'Одержать 4 победы'),
      ('clean_sheets', 3, 'Сохранить ворота на замке 3 раза'),
      ('goals', 12, 'Забить 12 голов'),
    ];
    final pick = objectives[rng.nextInt(objectives.length)];
    return ChallengeDef(
      weekKey: weekKey,
      seed: stableHash('challenge_seed|$weekKey|v1').abs() % 900000 + 100000,
      clubId: club.id,
      clubName: club.name,
      scenarioId: scenarioId,
      title: 'Сценарий недели $weekKey · ${club.name}',
      objective: pick.$1,
      target: pick.$2,
      objectiveText: pick.$3,
      durationDays: 42,
    );
  }

  /// Создаёт карьеру-челлендж: фиксированный клуб, сценарий и сид.
  static ({GameData data, CareerState state}) createCareer(GameData baseData, ChallengeDef def) {
    final careerData = baseData.cloneForCareer();
    final state = CareerState.create(
      data: careerData,
      clubId: def.clubId,
      coachName: 'Челлендж-тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: def.seed,
      scenarioId: def.scenarioId,
    );
    state.challenge = ChallengeState(
      weekKey: def.weekKey,
      title: def.title,
      objective: def.objective,
      target: def.target,
      objectiveText: def.objectiveText,
      startDate: isoDate(state.date),
      deadlineDate: isoDate(state.date.add(Duration(days: def.durationDays))),
    );
    state.addChronicle(
      kind: 'challenge',
      title: def.title,
      text: 'Челлендж недели: ${def.objectiveText}. Срок — ${def.durationDays} дней.',
      weight: 2,
      date: state.date,
    );
    return (data: careerData, state: state);
  }

  /// Прогресс по результатам матчей пользователя с начала челленджа.
  static int progressFor(GameData data, CareerState state, ChallengeState challenge) {
    final clubId = state.clubId;
    final byId = <String, Fixture>{};
    for (final fixture in data.fixturesOfClub(clubId)) {
      byId[fixture.id] = fixture;
    }
    for (final fixture in state.fixtures) {
      if (fixture.homeClubId == clubId || fixture.awayClubId == clubId) byId[fixture.id] = fixture;
    }
    final played = <(String, int, int)>[];
    for (final fixture in byId.values) {
      if (fixture.date.compareTo(challenge.startDate) < 0) continue;
      final result = state.results[fixture.id];
      if (result == null) continue;
      final isHome = fixture.homeClubId == clubId;
      played.add((fixture.date, isHome ? result.homeScore : result.awayScore, isHome ? result.awayScore : result.homeScore));
    }
    played.sort((a, b) => a.$1.compareTo(b.$1));
    switch (challenge.objective) {
      case 'unbeaten':
        // Текущая серия без поражений (серия может начаться заново после поражения).
        var streak = 0;
        for (final match in played) {
          if (match.$2 >= match.$3) {
            streak++;
          } else {
            streak = 0;
          }
        }
        return streak;
      case 'wins':
        return played.where((m) => m.$2 > m.$3).length;
      case 'clean_sheets':
        return played.where((m) => m.$3 == 0).length;
      case 'goals':
        return played.fold<int>(0, (sum, m) => sum + m.$2);
      default:
        return 0;
    }
  }

  /// Ежедневная проверка челленджа. Возвращает сообщения о завершении.
  static List<String> processDay(GameData data, CareerState state, DateTime date) {
    final challenge = state.challenge;
    if (challenge == null || !challenge.isActive || state.clubId.isEmpty) return const [];
    final today = isoDate(date);
    final progress = progressFor(data, state, challenge);
    challenge.progress = progress;
    if (progress >= challenge.target) {
      challenge.status = 'done';
      challenge.progress = max(progress, challenge.target);
      final message = 'Челлендж недели выполнен: ${challenge.objectiveText}! Оценка: ${challenge.grade}.';
      state.addChronicle(
        kind: 'challenge',
        title: 'Челлендж недели выполнен',
        text: message,
        weight: 3,
        date: date,
      );
      state.addArticle(
        category: 'club',
        headline: 'Челлендж недели выполнен!',
        body: '$message (${challenge.title})',
        outletId: 'club',
        date: date,
        importance: 2,
      );
      return [message];
    }
    if (today.compareTo(challenge.deadlineDate) > 0) {
      challenge.status = 'failed';
      final message = 'Челлендж недели не пройден: ${challenge.objectiveText} — ${challenge.progress}/${challenge.target}.';
      state.addChronicle(
        kind: 'challenge',
        title: 'Челлендж недели не пройден',
        text: message,
        weight: 2,
        date: date,
      );
      return [message];
    }
    return const [];
  }

  /// Короткое описание состояния челленджа для UI.
  static String describe(ChallengeState challenge) {
    final status = challenge.isDone
        ? 'Выполнено · оценка ${challenge.grade}'
        : (challenge.isFailed ? 'Не пройдено' : 'В процессе');
    return '${challenge.objectiveText} · ${challenge.progress}/${challenge.target} · $status';
  }

  /// Строка с инвестициями сценария (для карточки в новой игре).
  static String budgetHint(WorldScenario scenario) => switch (scenario.id) {
        'money_club' => 'Бюджет: ${formatEuroShort(15000000)}+',
        'crisis' => 'Бюджет: −60%',
        _ => '',
      };
}
