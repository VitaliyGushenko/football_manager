import 'dart:math';

import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../analysis/match_review.dart';
import '../analysis/pre_match_analysis.dart';
import '../engine/cohesion_engine.dart';
import '../engine/matchday_engine.dart';
import '../engine/player_career_engine.dart';
import '../models/hash.dart';
import '../models/player.dart';
import '../models/player_career.dart';
import '../models/player_traits.dart';
import '../tactics/opponent_plan.dart';
import '../tactics/tactical_model.dart';
import '../tactics/tactical_resolver.dart';

enum MatchEventType { goal, yellowCard, redCard, injury, substitution, halftime, fulltime, penaltyMissed }

class MatchEvent {
  const MatchEvent({
    required this.minute,
    required this.type,
    required this.text,
    this.clubId,
    this.playerId,
    this.playerName,
    this.assistPlayerId,
    this.assistName,
    this.playerInId,
    this.playerInName,
    this.weeks,
  });

  final int minute;
  final MatchEventType type;
  final String text;
  final String? clubId;
  final String? playerId;
  final String? playerName;
  final String? assistPlayerId;
  final String? assistName;
  final String? playerInId;
  final String? playerInName;
  final int? weeks;

  Map<String, dynamic> toJson() => {
        'minute': minute,
        'type': type.name,
        'text': text,
        if (clubId != null) 'clubId': clubId,
        if (playerId != null) 'playerId': playerId,
        if (playerName != null) 'playerName': playerName,
        if (assistPlayerId != null) 'assistPlayerId': assistPlayerId,
        if (assistName != null) 'assistName': assistName,
        if (playerInId != null) 'playerInId': playerInId,
        if (playerInName != null) 'playerInName': playerInName,
        if (weeks != null) 'weeks': weeks,
      };

  factory MatchEvent.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String? ?? '';
    final type = MatchEventType.values.firstWhere(
      (value) => value.name == typeName,
      orElse: () => MatchEventType.fulltime,
    );
    return MatchEvent(
      minute: (json['minute'] as num?)?.toInt() ?? 0,
      type: type,
      text: json['text'] as String? ?? '',
      clubId: json['clubId'] as String?,
      playerId: json['playerId'] as String?,
      playerName: json['playerName'] as String?,
      assistPlayerId: json['assistPlayerId'] as String?,
      assistName: json['assistName'] as String?,
      playerInId: json['playerInId'] as String?,
      playerInName: json['playerInName'] as String?,
      weeks: (json['weeks'] as num?)?.toInt(),
    );
  }
}

class MatchStats {
  const MatchStats({
    required this.homePossession,
    required this.awayPossession,
    required this.homeShots,
    required this.awayShots,
    required this.homeShotsOnTarget,
    required this.awayShotsOnTarget,
    required this.homeCorners,
    required this.awayCorners,
    required this.homeFouls,
    required this.awayFouls,
    required this.homeYellowCards,
    required this.awayYellowCards,
    required this.homeRedCards,
    required this.awayRedCards,
    required this.homeInjuries,
    required this.awayInjuries,
    required this.homeXg,
    required this.awayXg,
    this.homePasses = 0,
    this.awayPasses = 0,
    this.homeCompletedPasses = 0,
    this.awayCompletedPasses = 0,
    this.homeLongPasses = 0,
    this.awayLongPasses = 0,
    this.homeCompletedLongPasses = 0,
    this.awayCompletedLongPasses = 0,
    this.homeDribbles = 0,
    this.awayDribbles = 0,
    this.homeSuccessfulDribbles = 0,
    this.awaySuccessfulDribbles = 0,
    this.homeInterceptions = 0,
    this.awayInterceptions = 0,
  });

  final int homePossession;
  final int awayPossession;
  final int homeShots;
  final int awayShots;
  final int homeShotsOnTarget;
  final int awayShotsOnTarget;
  final int homeCorners;
  final int awayCorners;
  final int homeFouls;
  final int awayFouls;
  final int homeYellowCards;
  final int awayYellowCards;
  final int homeRedCards;
  final int awayRedCards;
  final int homeInjuries;
  final int awayInjuries;
  final double homeXg;
  final double awayXg;

  /// Передачи: попытки и точные (принятые партнёром).
  final int homePasses;
  final int awayPasses;
  final int homeCompletedPasses;
  final int awayCompletedPasses;

  /// Длинные передачи (дальше порога длинного паса).
  final int homeLongPasses;
  final int awayLongPasses;
  final int homeCompletedLongPasses;
  final int awayCompletedLongPasses;

  /// Ведение мяча и успешные обыгрыши.
  final int homeDribbles;
  final int awayDribbles;
  final int homeSuccessfulDribbles;
  final int awaySuccessfulDribbles;

  /// Перехваты передач соперника.
  final int homeInterceptions;
  final int awayInterceptions;

  Map<String, dynamic> toJson() => {
        'homePossession': homePossession,
        'awayPossession': awayPossession,
        'homeShots': homeShots,
        'awayShots': awayShots,
        'homeShotsOnTarget': homeShotsOnTarget,
        'awayShotsOnTarget': awayShotsOnTarget,
        'homeCorners': homeCorners,
        'awayCorners': awayCorners,
        'homeFouls': homeFouls,
        'awayFouls': awayFouls,
        'homeYellowCards': homeYellowCards,
        'awayYellowCards': awayYellowCards,
        'homeRedCards': homeRedCards,
        'awayRedCards': awayRedCards,
        'homeInjuries': homeInjuries,
        'awayInjuries': awayInjuries,
        'homeXg': homeXg,
        'awayXg': awayXg,
        'homePasses': homePasses,
        'awayPasses': awayPasses,
        'homeCompletedPasses': homeCompletedPasses,
        'awayCompletedPasses': awayCompletedPasses,
        'homeLongPasses': homeLongPasses,
        'awayLongPasses': awayLongPasses,
        'homeCompletedLongPasses': homeCompletedLongPasses,
        'awayCompletedLongPasses': awayCompletedLongPasses,
        'homeDribbles': homeDribbles,
        'awayDribbles': awayDribbles,
        'homeSuccessfulDribbles': homeSuccessfulDribbles,
        'awaySuccessfulDribbles': awaySuccessfulDribbles,
        'homeInterceptions': homeInterceptions,
        'awayInterceptions': awayInterceptions,
      };

  factory MatchStats.fromJson(Map<String, dynamic> json) {
    int readInt(String key) => (json[key] as num?)?.toInt() ?? 0;
    double readDouble(String key) => (json[key] as num?)?.toDouble() ?? 0;
    return MatchStats(
      homePossession: readInt('homePossession'),
      awayPossession: readInt('awayPossession'),
      homeShots: readInt('homeShots'),
      awayShots: readInt('awayShots'),
      homeShotsOnTarget: readInt('homeShotsOnTarget'),
      awayShotsOnTarget: readInt('awayShotsOnTarget'),
      homeCorners: readInt('homeCorners'),
      awayCorners: readInt('awayCorners'),
      homeFouls: readInt('homeFouls'),
      awayFouls: readInt('awayFouls'),
      homeYellowCards: readInt('homeYellowCards'),
      awayYellowCards: readInt('awayYellowCards'),
      homeRedCards: readInt('homeRedCards'),
      awayRedCards: readInt('awayRedCards'),
      homeInjuries: readInt('homeInjuries'),
      awayInjuries: readInt('awayInjuries'),
      homeXg: readDouble('homeXg'),
      awayXg: readDouble('awayXg'),
      homePasses: readInt('homePasses'),
      awayPasses: readInt('awayPasses'),
      homeCompletedPasses: readInt('homeCompletedPasses'),
      awayCompletedPasses: readInt('awayCompletedPasses'),
      homeLongPasses: readInt('homeLongPasses'),
      awayLongPasses: readInt('awayLongPasses'),
      homeCompletedLongPasses: readInt('homeCompletedLongPasses'),
      awayCompletedLongPasses: readInt('awayCompletedLongPasses'),
      homeDribbles: readInt('homeDribbles'),
      awayDribbles: readInt('awayDribbles'),
      homeSuccessfulDribbles: readInt('homeSuccessfulDribbles'),
      awaySuccessfulDribbles: readInt('awaySuccessfulDribbles'),
      homeInterceptions: readInt('homeInterceptions'),
      awayInterceptions: readInt('awayInterceptions'),
    );
  }
}

class MatchReport {
  const MatchReport({
    required this.fixtureId,
    required this.homeClubId,
    required this.awayClubId,
    required this.homeClubName,
    required this.awayClubName,
    required this.homeScore,
    required this.awayScore,
    required this.events,
    required this.stats,
    required this.ratings,
    required this.homeLineup,
    required this.awayLineup,
    required this.motmPlayerId,
    required this.motmPlayerName,
    required this.detailed,
    this.review,
    this.expectation,
    this.shootoutHome,
    this.shootoutAway,
    this.attendance = 0,
  });

  final String fixtureId;
  final String homeClubId;
  final String awayClubId;
  final String homeClubName;
  final String awayClubName;
  final int homeScore;
  final int awayScore;
  final List<MatchEvent> events;
  final MatchStats stats;
  final Map<String, double> ratings;
  final List<String> homeLineup;
  final List<String> awayLineup;
  final String? motmPlayerId;
  final String? motmPlayerName;
  final bool detailed;

  /// Послематчевый разбор для живых матчей (таймлайн изменений и вердиктов).
  final MatchReview? review;

  /// Предматчевый прогноз (экран подготовки) для сравнения с фактом.
  final PreMatchExpectation? expectation;

  /// Серия пенальти (если матч дошёл до неё в live-движке).
  final int? shootoutHome;
  final int? shootoutAway;

  /// Посещаемость матча (0 — старые сохранения или матч без трибун).
  final int attendance;

  bool get decidedOnPenalties =>
      shootoutHome != null && shootoutAway != null && shootoutHome != shootoutAway;

  /// Сериализация для сохранения последнего матча в сейве.
  Map<String, dynamic> toJson() => {
        'fixtureId': fixtureId,
        'homeClubId': homeClubId,
        'awayClubId': awayClubId,
        'homeClubName': homeClubName,
        'awayClubName': awayClubName,
        'homeScore': homeScore,
        'awayScore': awayScore,
        'events': events.map((event) => event.toJson()).toList(growable: false),
        'stats': stats.toJson(),
        'ratings': ratings,
        'homeLineup': homeLineup,
        'awayLineup': awayLineup,
        if (motmPlayerId != null) 'motmPlayerId': motmPlayerId,
        if (motmPlayerName != null) 'motmPlayerName': motmPlayerName,
        'detailed': detailed,
        if (review != null) 'review': review!.toJson(),
        if (expectation != null) 'expectation': expectation!.toJson(),
        if (shootoutHome != null) 'shootoutHome': shootoutHome,
        if (shootoutAway != null) 'shootoutAway': shootoutAway,
        if (attendance > 0) 'attendance': attendance,
      };

  factory MatchReport.fromJson(Map<String, dynamic> json) {
    final ratings = <String, double>{};
    (json['ratings'] as Map?)?.forEach((key, value) {
      if (value is num) ratings[key.toString()] = value.toDouble();
    });
    return MatchReport(
      fixtureId: json['fixtureId'] as String? ?? '',
      homeClubId: json['homeClubId'] as String? ?? '',
      awayClubId: json['awayClubId'] as String? ?? '',
      homeClubName: json['homeClubName'] as String? ?? '',
      awayClubName: json['awayClubName'] as String? ?? '',
      homeScore: (json['homeScore'] as num?)?.toInt() ?? 0,
      awayScore: (json['awayScore'] as num?)?.toInt() ?? 0,
      events: [
        for (final raw in (json['events'] as List?) ?? const [])
          if (raw is Map) MatchEvent.fromJson(raw.cast<String, dynamic>()),
      ],
      stats: json['stats'] is Map
          ? MatchStats.fromJson((json['stats'] as Map).cast<String, dynamic>())
          : MatchStats.fromJson(const {}),
      ratings: ratings,
      homeLineup: ((json['homeLineup'] as List?) ?? const []).map((e) => e.toString()).toList(),
      awayLineup: ((json['awayLineup'] as List?) ?? const []).map((e) => e.toString()).toList(),
      motmPlayerId: json['motmPlayerId'] as String?,
      motmPlayerName: json['motmPlayerName'] as String?,
      detailed: json['detailed'] == true,
      review: json['review'] is Map
          ? MatchReview.fromJson((json['review'] as Map).cast<String, dynamic>())
          : null,
      expectation: json['expectation'] is Map
          ? PreMatchExpectation.fromJson((json['expectation'] as Map).cast<String, dynamic>())
          : null,
      shootoutHome: (json['shootoutHome'] as num?)?.toInt(),
      shootoutAway: (json['shootoutAway'] as num?)?.toInt(),
      attendance: (json['attendance'] as num?)?.toInt() ?? 0,
    );
  }
}

class _LineupPlayer {
  const _LineupPlayer(this.player, this.role);

  final Player player;
  final String role;
}

class _Lineup {
  _Lineup(this.players);

  final List<_LineupPlayer> players;

  List<_LineupPlayer> byRole(String role) =>
      players.where((item) => item.role == role).toList(growable: false);
}

class MatchEngine {
  const MatchEngine._();

  static MatchReport simulate({
    required GameData data,
    required CareerState state,
    required Fixture fixture,
    bool detailed = false,
  }) {
    final homeClub = data.clubById(fixture.homeClubId);
    final awayClub = data.clubById(fixture.awayClubId);
    if (homeClub == null || awayClub == null) {
      throw ArgumentError('Клуб из матча ${fixture.id} не найден в датасете');
    }

    final rng = Random(stableHash('${fixture.id}|${state.season}|${state.careerSeed}'));
    final homeIsUser = homeClub.id == state.clubId;
    final awayIsUser = awayClub.id == state.clubId;

    // Фоновый движок использует ту же тактическую модель, что и живой матч:
    // составы, роли, указания и установки влияют на ожидаемые голы и статистику.
    // В карьере игрока состав и тактику клуба определяет AI-тренер.
    CoachPlanResult? playerCoachPlan;
    if (state.mode == CareerMode.player && (homeIsUser || awayIsUser)) {
      playerCoachPlan = PlayerCareerEngine.coachPlan(data, state, fixture);
    }
    final homeResolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: homeClub.id,
      plan: homeIsUser
          ? (playerCoachPlan?.plan ?? state.tacticalPlan)
          : OpponentPlanBuilder.forClub(homeClub),
      useUserSelection: homeIsUser,
    );
    final awayResolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: awayClub.id,
      plan: awayIsUser
          ? (playerCoachPlan?.plan ?? state.tacticalPlan)
          : OpponentPlanBuilder.forClub(awayClub),
      useUserSelection: awayIsUser,
    );
    final homeCohesion = CohesionEngine.teamCohesion(
      state,
      homeResolved.slots.map((slot) => slot.player.id),
    );
    final awayCohesion = CohesionEngine.teamCohesion(
      state,
      awayResolved.slots.map((slot) => slot.player.id),
    );
    final expected = TacticalModel.expected(
      home: homeResolved,
      away: awayResolved,
      homeCohesion: homeCohesion,
      awayCohesion: awayCohesion,
    );

    _Lineup toLineup(ResolvedTacticalPlan plan) => _Lineup([
          for (final slot in plan.slots) _LineupPlayer(slot.player, slotGroup(slot.slot)),
        ]);

    final homeLineup = toLineup(homeResolved);
    final awayLineup = toLineup(awayResolved);
    final homeBench = [
      for (final p in homeResolved.bench) _LineupPlayer(p, p.positionGroup),
    ];
    final awayBench = [
      for (final p in awayResolved.bench) _LineupPlayer(p, p.positionGroup),
    ];

    // Удаления учитываются до розыгрыша голов: команда в меньшинстве
    // теряет в атакующей угрозе, а соперник получает небольшое преимущество.
    final redRng = Random(stableHash('red|${fixture.id}|${state.season}|${state.careerSeed}'));
    double redChance(ResolvedTacticalPlan resolved) =>
        0.055 +
        0.025 * max(0, resolved.plan.pressing - 1) +
        (resolved.plan.mentality == 'attacking' ? 0.015 : 0.0) +
        (resolved.plan.tempo > 1 ? 0.010 : 0.0);
    final homeHasRed = redRng.nextDouble() < redChance(homeResolved);
    final awayHasRed = redRng.nextDouble() < redChance(awayResolved);
    var homeLambda = expected.home.xg.clamp(0.12, 4.2).toDouble();
    var awayLambda = expected.away.xg.clamp(0.12, 4.2).toDouble();
    if (homeHasRed) {
      homeLambda *= 0.78;
      awayLambda = (awayLambda * 1.12).clamp(0.12, 4.2);
    }
    if (awayHasRed) {
      awayLambda *= 0.78;
      homeLambda = (homeLambda * 1.12).clamp(0.12, 4.2);
    }
    final homeGoals = _poisson(rng, homeLambda);
    final awayGoals = _poisson(rng, awayLambda);

    final events = <MatchEvent>[];
    final goalCount = <String, int>{};
    final assistCount = <String, int>{};
    final yellowCount = <String, int>{};
    final redCount = <String, int>{};

    void addGoal(_Lineup lineup, String clubId, String clubName, int minute) {
      final scorer = _pickScorer(rng, lineup.players);
      final hasAssist = rng.nextDouble() < 0.68;
      _LineupPlayer? assister;
      if (hasAssist) {
        final candidates = lineup.players.where((p) => p.player.id != scorer.player.id).toList(growable: false);
        if (candidates.isNotEmpty) {
          assister = _pickAssister(rng, candidates);
        }
      }
      goalCount[scorer.player.id] = (goalCount[scorer.player.id] ?? 0) + 1;
      String text = '$minute\' ГОЛ! ${scorer.player.shortName} ($clubName)';
      if (assister != null) {
        assistCount[assister.player.id] = (assistCount[assister.player.id] ?? 0) + 1;
        text += ', ассист — ${assister.player.shortName}';
      }
      events.add(MatchEvent(
        minute: minute,
        type: MatchEventType.goal,
        clubId: clubId,
        playerId: scorer.player.id,
        playerName: scorer.player.shortName,
        assistPlayerId: assister?.player.id,
        assistName: assister?.player.shortName,
        text: text,
      ));
    }

    for (var i = 0; i < homeGoals; i++) {
      addGoal(homeLineup, homeClub.id, homeClub.name, 1 + rng.nextInt(90));
    }
    for (var i = 0; i < awayGoals; i++) {
      addGoal(awayLineup, awayClub.id, awayClub.name, 1 + rng.nextInt(90));
    }

    int addCards(
      _Lineup lineup,
      String clubId,
      String clubName,
      double expectedYellow,
      bool hasRed,
      double injuryChance,
    ) {
      // Число жёлтых согласовано с тактической моделью: агрессивный прессинг и
      // жёсткий отбор повышают ожидание, осторожный отбор — понижает.
      final yellowCountForTeam = _poisson(rng, expectedYellow.clamp(0.15, 4.0)).clamp(0, 7);
      for (var i = 0; i < yellowCountForTeam; i++) {
        final picked = lineup.players[rng.nextInt(lineup.players.length)];
        yellowCount[picked.player.id] = (yellowCount[picked.player.id] ?? 0) + 1;
        events.add(MatchEvent(
          minute: 15 + rng.nextInt(75),
          type: MatchEventType.yellowCard,
          clubId: clubId,
          playerId: picked.player.id,
          playerName: picked.player.shortName,
          text: 'Жёлтая карточка: ${picked.player.shortName} ($clubName)',
        ));
      }
      if (hasRed) {
        final picked = lineup.players[rng.nextInt(lineup.players.length)];
        redCount[picked.player.id] = (redCount[picked.player.id] ?? 0) + 1;
        events.add(MatchEvent(
          minute: 25 + rng.nextInt(65),
          type: MatchEventType.redCard,
          clubId: clubId,
          playerId: picked.player.id,
          playerName: picked.player.shortName,
          text: 'Красная карточка: ${picked.player.shortName} ($clubName)',
        ));
      }
      var injuryCount = 0;
      if (rng.nextDouble() < injuryChance) {
        final picked = lineup.players[rng.nextInt(lineup.players.length)];
        var weeks = 1 + rng.nextInt(4);
        if (PlayerTraits.has(picked.player, PlayerTrait.injuryProne)) {
          weeks = (weeks + 1).clamp(1, 5);
        }
        injuryCount = 1;
        events.add(MatchEvent(
          minute: 15 + rng.nextInt(70),
          type: MatchEventType.injury,
          clubId: clubId,
          playerId: picked.player.id,
          playerName: picked.player.shortName,
          weeks: weeks,
          text: 'Травма: ${picked.player.shortName} ($clubName) — выбыл на $weeks нед.',
        ));
      }
      return injuryCount;
    }

    double injuryChanceFor(ResolvedTacticalPlan resolved) {
      final prone = resolved.slots.any(
        (slot) => PlayerTraits.has(slot.player, PlayerTrait.injuryProne),
      );
      return (0.11 +
              0.03 * resolved.plan.pressing +
              0.02 * max(0, resolved.plan.tempo - 1) +
              (prone ? 0.03 : 0.0))
          .clamp(0.07, 0.28)
          .toDouble();
    }

    final homeInjuries = addCards(
      homeLineup,
      homeClub.id,
      homeClub.name,
      expected.home.yellowCards,
      homeHasRed,
      injuryChanceFor(homeResolved),
    );
    final awayInjuries = addCards(
      awayLineup,
      awayClub.id,
      awayClub.name,
      expected.away.yellowCards,
      awayHasRed,
      injuryChanceFor(awayResolved),
    );

    void addSubstitutions(_Lineup lineup, List<_LineupPlayer> bench, String clubId, String clubName) {
      final usedOut = <String>{};
      final usedIn = <String>{};
      var subsMade = 0;

      void makeSub(_LineupPlayer out, int minute) {
        if (subsMade >= 5) return;
        final incoming = MatchEngine._pickIncoming(bench, usedIn, out.role);
        if (incoming == null) return;
        usedOut.add(out.player.id);
        usedIn.add(incoming.player.id);
        subsMade++;
        final subMinute = minute > 89 ? 89 : (minute < 1 ? 1 : minute);
        events.add(MatchEvent(
          minute: subMinute,
          type: MatchEventType.substitution,
          clubId: clubId,
          playerId: out.player.id,
          playerName: out.player.shortName,
          playerInId: incoming.player.id,
          playerInName: incoming.player.shortName,
          text: '$subMinute\' Замена: ${out.player.shortName} → ${incoming.player.shortName} ($clubName)',
        ));
      }

      // Вынужденные замены травмированных.
      for (final event in List<MatchEvent>.of(events)) {
        if (event.type != MatchEventType.injury || event.clubId != clubId || event.playerId == null) continue;
        if (usedOut.contains(event.playerId)) continue;
        _LineupPlayer? out;
        for (final p in lineup.players) {
          if (p.player.id == event.playerId) {
            out = p;
            break;
          }
        }
        if (out == null) continue;
        makeSub(out, event.minute + 1);
      }

      // Плановые замены зависят от счёта и свежести состава: отстающая
      // команда освежает состав раньше, ведущая — позже и осторожнее.
      final isHomeClub = clubId == homeClub.id;
      final teamGoals = isHomeClub ? homeGoals : awayGoals;
      final oppGoals = isHomeClub ? awayGoals : homeGoals;
      final subMinutes = teamGoals < oppGoals
          ? const [58, 66, 74]
          : (teamGoals > oppGoals ? const [68, 76, 83] : const [62, 70, 78]);
      for (final minute in subMinutes) {
        if (subsMade >= 5) break;
        final candidates = lineup.players.where((p) {
          final id = p.player.id;
          return !usedOut.contains(id) && !(redCount[id] != null && (redCount[id] ?? 0) > 0);
        }).toList();
        if (candidates.isEmpty) break;
        final outfield = candidates.where((p) => p.role != 'GK').toList();
        final pool = outfield.isNotEmpty ? outfield : candidates;
        pool.sort((a, b) {
          final fitA = state.players[a.player.id]?.fitness ?? 100;
          final fitB = state.players[b.player.id]?.fitness ?? 100;
          final byFitness = fitA.compareTo(fitB);
          if (byFitness != 0) return byFitness;
          return a.player.overall.compareTo(b.player.overall);
        });
        makeSub(pool.first, minute);
      }
    }

    addSubstitutions(homeLineup, homeBench, homeClub.id, homeClub.name);
    addSubstitutions(awayLineup, awayBench, awayClub.id, awayClub.name);

    events.sort((a, b) {
      final byMinute = a.minute.compareTo(b.minute);
      if (byMinute != 0) return byMinute;
      return a.type.index.compareTo(b.type.index);
    });

    final halftimeIndex = events.indexWhere((event) => event.minute > 45);
    final halftimeEvent = MatchEvent(
      minute: 45,
      type: MatchEventType.halftime,
      text: "45' Перерыв: ${homeClub.name} $homeGoals–$awayGoals ${awayClub.name}",
    );
    if (halftimeIndex < 0) {
      events.add(halftimeEvent);
    } else {
      events.insert(halftimeIndex, halftimeEvent);
    }
    events.add(MatchEvent(
      minute: 90,
      type: MatchEventType.fulltime,
      text: "90' Матч завершён: ${homeClub.name} $homeGoals–$awayGoals ${awayClub.name}",
    ));

    final stats = _buildStatsFromExpected(
      rng: rng,
      expected: expected,
      homeGoals: homeGoals,
      awayGoals: awayGoals,
      homeRed: redCount.entries.where((e) => homeLineup.players.any((p) => p.player.id == e.key)).fold<int>(0, (sum, e) => sum + e.value),
      awayRed: redCount.entries.where((e) => awayLineup.players.any((p) => p.player.id == e.key)).fold<int>(0, (sum, e) => sum + e.value),
      homeYellow: yellowCount.entries.where((e) => homeLineup.players.any((p) => p.player.id == e.key)).fold<int>(0, (sum, e) => sum + e.value),
      awayYellow: yellowCount.entries.where((e) => awayLineup.players.any((p) => p.player.id == e.key)).fold<int>(0, (sum, e) => sum + e.value),
      homeInjuries: homeInjuries,
      awayInjuries: awayInjuries,
    );

    final computeRatings = detailed || homeClub.id == state.clubId || awayClub.id == state.clubId;
    final ratings = <String, double>{};
    String? motmPlayerId;
    String? motmPlayerName;
    if (computeRatings) {
      final ratingRng = Random(stableHash('ratings|${fixture.id}|${state.season}|${state.careerSeed}'));
      void rateTeam(_Lineup lineup, int goalsFor, int goalsAgainst) {
        final resultBonus = goalsFor > goalsAgainst ? 0.4 : (goalsFor == goalsAgainst ? 0.0 : -0.35);
        for (final item in lineup.players) {
          final id = item.player.id;
          double value = 6.2 + resultBonus;
          value += (goalCount[id] ?? 0) * 1.1;
          value += (assistCount[id] ?? 0) * 0.55;
          value -= (yellowCount[id] ?? 0) * 0.2;
          value -= (redCount[id] ?? 0) * 1.2;
          if (goalsAgainst == 0 && item.role == 'GK') value += 0.5;
          if (goalsAgainst == 0 && item.role == 'DEF') value += 0.3;
          if (item.role == 'GK') value -= goalsAgainst * 0.15;
          if (item.role == 'DEF') value -= goalsAgainst * 0.08;
          value += ratingRng.nextDouble() * 0.8 - 0.35;
          final rounded = (value.clamp(4.5, 9.9) * 10).round() / 10.0;
          ratings[id] = rounded;
        }
      }

      rateTeam(homeLineup, homeGoals, awayGoals);
      rateTeam(awayLineup, awayGoals, homeGoals);
      var best = -1.0;
      for (final entry in ratings.entries) {
        if (entry.value > best) {
          best = entry.value;
          motmPlayerId = entry.key;
        }
      }
      if (motmPlayerId != null) {
        motmPlayerName = data.playerById(motmPlayerId)?.shortName;
      }
    }

    return MatchReport(
      fixtureId: fixture.id,
      homeClubId: homeClub.id,
      awayClubId: awayClub.id,
      homeClubName: homeClub.name,
      awayClubName: awayClub.name,
      homeScore: homeGoals,
      awayScore: awayGoals,
      events: List.unmodifiable(events),
      stats: stats,
      ratings: Map.unmodifiable(ratings),
      homeLineup: homeLineup.players.map((p) => p.player.id).toList(growable: false),
      awayLineup: awayLineup.players.map((p) => p.player.id).toList(growable: false),
      motmPlayerId: motmPlayerId,
      motmPlayerName: motmPlayerName,
      detailed: computeRatings,
      attendance: MatchdayEngine.attendanceFor(
        data: data,
        state: state,
        homeClubId: homeClub.id,
        fixtureId: fixture.id,
      ),
    );
  }

  /// Статистика фонового матча из ожидаемой картины общей тактической модели.
  static MatchStats _buildStatsFromExpected({
    required Random rng,
    required ExpectedMatch expected,
    required int homeGoals,
    required int awayGoals,
    required int homeYellow,
    required int awayYellow,
    required int homeRed,
    required int awayRed,
    required int homeInjuries,
    required int awayInjuries,
  }) {
    final homePossession = (expected.home.possession * 100 + rng.nextInt(9) - 4).round().clamp(30, 70);
    final awayPossession = 100 - homePossession;

    int sampleShots(double expectedShots, int goals) {
      final noisy = expectedShots + rng.nextDouble() * 4.0 - 2.0;
      return max(goals, max(1, noisy.round()));
    }

    int sampleOnTarget(double expectedOnTarget, int shots, int goals) {
      final noisy = expectedOnTarget + rng.nextDouble() * 2.0 - 1.0;
      return max(goals, min(shots, max(0, noisy.round())));
    }

    final homeShots = sampleShots(expected.home.shots, homeGoals);
    final awayShots = sampleShots(expected.away.shots, awayGoals);
    final homeOnTarget = sampleOnTarget(expected.home.shotsOnTarget, homeShots, homeGoals);
    final awayOnTarget = sampleOnTarget(expected.away.shotsOnTarget, awayShots, awayGoals);

    int sampleCount(double expectedCount, double spread, [int minValue = 0]) {
      final value = (expectedCount + rng.nextDouble() * spread - spread / 2.0).round();
      return max(minValue, value);
    }

    // Фоновая статистика пасов, дриблинга и перехватов согласована с live:
    // владение и число владений задают объём пасов, командные стили — точность.
    int passesFor(ExpectedTeamMetrics side, bool home) {
      final base = side.expectedPossessions * 1.65 + rng.nextDouble() * 70 - 35;
      return max(90, base.round());
    }

    final homePasses = passesFor(expected.home, true);
    final awayPasses = passesFor(expected.away, false);
    int completedFor(int passes, ExpectedTeamMetrics side, double p) {
      final rate = (0.76 + 0.12 * side.possession + (p - 0.5) * 0.18 + rng.nextDouble() * 0.06 - 0.03)
          .clamp(0.62, 0.93);
      return (passes * rate).round().clamp(0, passes);
    }

    final homeCompleted = completedFor(homePasses, expected.home, expected.home.possession);
    final awayCompleted = completedFor(awayPasses, expected.away, expected.away.possession);
    final homeLong = (homePasses * (0.15 + rng.nextDouble() * 0.07)).round();
    final awayLong = (awayPasses * (0.15 + rng.nextDouble() * 0.07)).round();
    final homeLongCompleted = (homeLong * (0.52 + rng.nextDouble() * 0.15)).round().clamp(0, homeLong);
    final awayLongCompleted = (awayLong * (0.52 + rng.nextDouble() * 0.15)).round().clamp(0, awayLong);
    final homeDribbles = max(2, (expected.home.boxEntries * 0.55 + rng.nextDouble() * 8 - 4).round());
    final awayDribbles = max(2, (expected.away.boxEntries * 0.55 + rng.nextDouble() * 8 - 4).round());
    final homeDribbleOk = (homeDribbles * (0.48 + rng.nextDouble() * 0.22)).round().clamp(0, homeDribbles);
    final awayDribbleOk = (awayDribbles * (0.48 + rng.nextDouble() * 0.22)).round().clamp(0, awayDribbles);
    final homeInterceptions = max(1, (expected.away.expectedPossessions * 0.055 + rng.nextDouble() * 5 - 2.5).round());
    final awayInterceptions = max(1, (expected.home.expectedPossessions * 0.055 + rng.nextDouble() * 5 - 2.5).round());

    return MatchStats(
      homePossession: homePossession,
      awayPossession: awayPossession,
      homeShots: homeShots,
      awayShots: awayShots,
      homeShotsOnTarget: homeOnTarget,
      awayShotsOnTarget: awayOnTarget,
      homeCorners: sampleCount(expected.home.corners, 3.0),
      awayCorners: sampleCount(expected.away.corners, 3.0),
      homeFouls: sampleCount(expected.home.fouls, 5.0),
      awayFouls: sampleCount(expected.away.fouls, 5.0),
      homeYellowCards: homeYellow,
      awayYellowCards: awayYellow,
      homeRedCards: homeRed,
      awayRedCards: awayRed,
      homeInjuries: homeInjuries,
      awayInjuries: awayInjuries,
      homeXg: double.parse((expected.home.xg * (0.88 + rng.nextDouble() * 0.24)).toStringAsFixed(2)),
      awayXg: double.parse((expected.away.xg * (0.88 + rng.nextDouble() * 0.24)).toStringAsFixed(2)),
      homePasses: homePasses,
      awayPasses: awayPasses,
      homeCompletedPasses: homeCompleted,
      awayCompletedPasses: awayCompleted,
      homeLongPasses: homeLong,
      awayLongPasses: awayLong,
      homeCompletedLongPasses: homeLongCompleted,
      awayCompletedLongPasses: awayLongCompleted,
      homeDribbles: homeDribbles,
      awayDribbles: awayDribbles,
      homeSuccessfulDribbles: homeDribbleOk,
      awaySuccessfulDribbles: awayDribbleOk,
      homeInterceptions: homeInterceptions,
      awayInterceptions: awayInterceptions,
    );
  }

  static _LineupPlayer? _pickIncoming(List<_LineupPlayer> bench, Set<String> usedIn, String outRole) {
    _LineupPlayer? nonGoalkeeper;
    _LineupPlayer? fallback;
    for (final candidate in bench) {
      if (usedIn.contains(candidate.player.id)) continue;
      fallback ??= candidate;
      if (candidate.role == outRole) return candidate;
      if (outRole != 'GK' && candidate.role != 'GK') nonGoalkeeper ??= candidate;
    }
    return nonGoalkeeper ?? fallback;
  }

  static double _attr(Player player, String key) {
    final value = player.goalkeeping[key] ?? player.attributes[key];
    return (value ?? player.overall).toDouble();
  }

  static _LineupPlayer _pickScorer(Random rng, List<_LineupPlayer> players) {
    return _weightedPick<_LineupPlayer>(rng, players, (item) {
      final p = item.player;
      switch (item.role) {
        case 'FWD':
          return 6.0 * (0.55 + _attr(p, 'finishing') / 100);
        case 'MID':
          return 2.5 * (0.55 + _attr(p, 'finishing') / 100);
        case 'DEF':
          return 0.8 * (0.55 + _attr(p, 'heading') / 100);
        default:
          return 0.01;
      }
    });
  }

  static _LineupPlayer _pickAssister(Random rng, List<_LineupPlayer> players) {
    return _weightedPick<_LineupPlayer>(rng, players, (item) {
      final p = item.player;
      final creativity = (0.5 + (_attr(p, 'passing') + _attr(p, 'vision')) / 200);
      switch (item.role) {
        case 'MID':
          return 3.5 * creativity;
        case 'FWD':
          return 1.8 * creativity;
        case 'DEF':
          return 0.9 * creativity;
        default:
          return 0.03;
      }
    });
  }

  static T _weightedPick<T>(Random rng, List<T> items, double Function(T) weight) {
    var total = 0.0;
    for (final item in items) {
      total += max(0.0001, weight(item));
    }
    var roll = rng.nextDouble() * total;
    for (final item in items) {
      roll -= max(0.0001, weight(item));
      if (roll <= 0) return item;
    }
    return items.last;
  }

  static int _poisson(Random rng, double lambda) {
    final limit = exp(-lambda);
    var k = 0;
    var p = 1.0;
    do {
      k++;
      p *= rng.nextDouble();
    } while (p > limit);
    return k - 1;
  }

}
