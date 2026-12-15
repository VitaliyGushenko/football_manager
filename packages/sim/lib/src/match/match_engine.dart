import 'dart:math';

import '../models/career_state.dart';
import '../models/club.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';

part 'live_match.dart';

enum MatchEventType { goal, yellowCard, redCard, injury, substitution, halftime, fulltime }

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

class _TeamStrength {
  const _TeamStrength({
    required this.attack,
    required this.midfield,
    required this.defense,
    required this.goalkeeper,
    required this.overall,
  });

  final double attack;
  final double midfield;
  final double defense;
  final double goalkeeper;
  final double overall;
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
    final homeFormation = homeIsUser ? state.formation : homeClub.preferredFormation;
    final awayFormation = awayIsUser ? state.formation : awayClub.preferredFormation;
    final homeLineup = _pickLineup(data, state, homeClub.id, homeFormation, useUserSelection: homeIsUser);
    final awayLineup = _pickLineup(data, state, awayClub.id, awayFormation, useUserSelection: awayIsUser);
    final homeBench = _pickBench(
      data,
      state,
      homeClub.id,
      homeLineup.players.map((p) => p.player.id).toSet(),
      useUserSelection: homeIsUser,
    );
    final awayBench = _pickBench(
      data,
      state,
      awayClub.id,
      awayLineup.players.map((p) => p.player.id).toSet(),
      useUserSelection: awayIsUser,
    );
    final homeStrength = _teamStrength(homeLineup, state, applyTactics: homeIsUser);
    final awayStrength = _teamStrength(awayLineup, state, applyTactics: awayIsUser);

    final diff = (homeStrength.overall + 1.6) - awayStrength.overall;
    final homeLambda = (1.40 * exp(diff * 0.045)).clamp(0.35, 3.8).toDouble();
    final awayLambda = (1.15 * exp(-diff * 0.045)).clamp(0.25, 3.2).toDouble();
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

    int addCards(_Lineup lineup, String clubId, String clubName) {
      final yellowDistribution = [0.12, 0.28, 0.28, 0.18, 0.09, 0.05];
      final roll = rng.nextDouble();
      var cumulative = 0.0;
      var yellowCountForTeam = 0;
      for (var i = 0; i < yellowDistribution.length; i++) {
        cumulative += yellowDistribution[i];
        if (roll <= cumulative) {
          yellowCountForTeam = i;
          break;
        }
      }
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
      if (rng.nextDouble() < 0.055) {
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
      if (rng.nextDouble() < 0.14) {
        final picked = lineup.players[rng.nextInt(lineup.players.length)];
        final weeks = 1 + rng.nextInt(4);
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

    final homeInjuries = addCards(homeLineup, homeClub.id, homeClub.name);
    final awayInjuries = addCards(awayLineup, awayClub.id, awayClub.name);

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

      // Плановые замены: самые уставшие полевые игроки.
      for (final minute in const [62, 70, 78]) {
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

    final stats = _buildStats(
      rng: rng,
      diff: diff,
      homeLambda: homeLambda,
      awayLambda: awayLambda,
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
    );
  }

  static MatchStats _buildStats({
    required Random rng,
    required double diff,
    required double homeLambda,
    required double awayLambda,
    required int homeGoals,
    required int awayGoals,
    required int homeYellow,
    required int awayYellow,
    required int homeRed,
    required int awayRed,
    required int homeInjuries,
    required int awayInjuries,
  }) {
    final possessionBase = 50 + 14 * _tanh(diff / 12) + (rng.nextInt(9) - 4);
    final homePossession = possessionBase.round().clamp(32, 68);
    final awayPossession = 100 - homePossession;
    final homeShots = max(homeGoals, (homeLambda * 7.2 + 3 + rng.nextInt(5)).round());
    final awayShots = max(awayGoals, (awayLambda * 7.2 + 3 + rng.nextInt(5)).round());
    final homeShotsOnTarget = max(homeGoals, min(homeShots, homeGoals + 1 + rng.nextInt(4)));
    final awayShotsOnTarget = max(awayGoals, min(awayShots, awayGoals + 1 + rng.nextInt(4)));
    final homeXg = double.parse((homeLambda * (0.85 + rng.nextDouble() * 0.3)).toStringAsFixed(2));
    final awayXg = double.parse((awayLambda * (0.85 + rng.nextDouble() * 0.3)).toStringAsFixed(2));
    return MatchStats(
      homePossession: homePossession,
      awayPossession: awayPossession,
      homeShots: homeShots,
      awayShots: awayShots,
      homeShotsOnTarget: homeShotsOnTarget,
      awayShotsOnTarget: awayShotsOnTarget,
      homeCorners: 3 + rng.nextInt(7),
      awayCorners: 2 + rng.nextInt(7),
      homeFouls: 7 + rng.nextInt(9),
      awayFouls: 8 + rng.nextInt(9),
      homeYellowCards: homeYellow,
      awayYellowCards: awayYellow,
      homeRedCards: homeRed,
      awayRedCards: awayRed,
      homeInjuries: homeInjuries,
      awayInjuries: awayInjuries,
      homeXg: homeXg,
      awayXg: awayXg,
    );
  }

  static _Lineup _pickLineup(
    GameData data,
    CareerState state,
    String clubId,
    String formation, {
    bool useUserSelection = false,
  }) {
    final roster = <Player>[];
    final rosterById = <String, Player>{};
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      final player = data.playerById(entry.key);
      if (player != null) {
        roster.add(player);
        rosterById[player.id] = player;
      }
    }

    // Пользовательский состав используется, только если он валиден и все игроки доступны.
    if (useUserSelection && state.lineup.length == 11 && state.lineup.toSet().length == 11) {
      final selected = <_LineupPlayer>[];
      var valid = true;
      for (final id in state.lineup) {
        final player = rosterById[id];
        final ps = state.players[id];
        if (player == null || ps == null || !ps.isAvailable) {
          valid = false;
          break;
        }
        selected.add(_LineupPlayer(player, player.positionGroup));
      }
      if (valid) return _Lineup(selected);
    }

    roster.sort((a, b) => b.overall.compareTo(a.overall));

    final available = roster.where((p) => state.players[p.id]?.isAvailable ?? true).toList();
    final pool = available.length >= 11 ? available : roster;
    // Клубы ИИ выбирают состав с учётом свежести, формы и морали, а не только overall.
    if (!useUserSelection) {
      pool.sort((a, b) => _comparePlayers(a, b, state, byScore: true));
    }
    final counts = _formationCounts(formation);
    final picked = <Player>[];
    final pickedIds = <String>{};

    void pickRole(String role, int count) {
      final candidates = pool.where((p) => p.positionGroup == role && !pickedIds.contains(p.id)).toList()
        ..sort((a, b) => _comparePlayers(a, b, state, byScore: !useUserSelection));
      for (final player in candidates) {
        if (picked.where((p) => p.positionGroup == role).length >= count) break;
        picked.add(player);
        pickedIds.add(player.id);
      }
    }

    pickRole('GK', 1);
    pickRole('DEF', counts['DEF']!);
    pickRole('MID', counts['MID']!);
    pickRole('FWD', counts['FWD']!);
    for (final player in pool) {
      if (picked.length >= 11) break;
      if (pickedIds.add(player.id)) picked.add(player);
    }
    for (final player in roster) {
      if (picked.length >= 11) break;
      if (pickedIds.add(player.id)) picked.add(player);
    }
    final players = picked.take(11).map((p) => _LineupPlayer(p, p.positionGroup)).toList(growable: false);
    return _Lineup(players);
  }

  static List<_LineupPlayer> _pickBench(
    GameData data,
    CareerState state,
    String clubId,
    Set<String> lineupIds, {
    bool useUserSelection = false,
  }) {
    final rosterById = <String, Player>{};
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      final player = data.playerById(entry.key);
      if (player != null) rosterById[player.id] = player;
    }
    final result = <_LineupPlayer>[];
    final added = <String>{};

    bool eligible(String id) {
      final player = rosterById[id];
      if (player == null || lineupIds.contains(id)) return false;
      return state.players[id]?.isAvailable ?? true;
    }

    if (useUserSelection && state.bench.isNotEmpty) {
      for (final id in state.bench) {
        if (result.length >= 7) break;
        if (!eligible(id) || added.contains(id)) continue;
        final player = rosterById[id]!;
        result.add(_LineupPlayer(player, player.positionGroup));
        added.add(id);
      }
    }

    final available = rosterById.values
        .where((p) => !lineupIds.contains(p.id) && !added.contains(p.id) && (state.players[p.id]?.isAvailable ?? true))
        .toList();
    if (useUserSelection) {
      available.sort((a, b) => b.overall.compareTo(a.overall));
      for (final player in available) {
        if (result.length >= 7) break;
        result.add(_LineupPlayer(player, player.positionGroup));
        added.add(player.id);
      }
      return result;
    }

    available.sort((a, b) => _comparePlayers(a, b, state, byScore: true));
    // Запасной вратарь.
    for (final player in available) {
      if (result.length >= 7) break;
      if (player.positionGroup == 'GK') {
        result.add(_LineupPlayer(player, player.positionGroup));
        added.add(player.id);
        break;
      }
    }
    // Сначала набираем скамейку по позициям (не более трёх в группе), затем — лучших по оценке.
    for (var pass = 0; pass < 2; pass++) {
      for (final player in available) {
        if (result.length >= 7) break;
        if (added.contains(player.id)) continue;
        final group = player.positionGroup;
        if (pass == 0 && group != 'GK' && result.where((item) => item.player.positionGroup == group).length >= 3) {
          continue;
        }
        result.add(_LineupPlayer(player, group));
        added.add(player.id);
      }
    }
    return result;
  }

  /// Оценка игрока для выбора состава ИИ: overall с поправкой на свежесть, форму и мораль.
  static double _aiSelectionScore(Player player, PlayerState? ps) {
    var score = player.overall.toDouble();
    if (ps != null) {
      final fitness = ps.fitness;
      if (fitness < 95) score -= (95 - fitness) * 0.55;
      score += ps.form.clamp(-1.0, 1.0) * 1.5;
      score += (ps.morale - 65).clamp(-35.0, 35.0) * 0.04;
    }
    return score;
  }

  static int _comparePlayers(Player a, Player b, CareerState state, {required bool byScore}) {
    if (!byScore) return b.overall.compareTo(a.overall);
    final scoreA = _aiSelectionScore(a, state.players[a.id]);
    final scoreB = _aiSelectionScore(b, state.players[b.id]);
    final diff = scoreB.compareTo(scoreA);
    if (diff != 0) return diff;
    return b.overall.compareTo(a.overall);
  }

  /// Выбор выходящего на замену: сначала игрок той же позиционной группы,
  /// затем лучший доступный не вратарь.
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

  static Map<String, int> _formationCounts(String formation) {
    switch (formation) {
      case '4-4-2':
        return {'DEF': 4, 'MID': 4, 'FWD': 2};
      case '4-2-3-1':
        return {'DEF': 4, 'MID': 5, 'FWD': 1};
      case '3-5-2':
        return {'DEF': 3, 'MID': 5, 'FWD': 2};
      case '5-3-2':
        return {'DEF': 5, 'MID': 3, 'FWD': 2};
      case '4-1-4-1':
        return {'DEF': 4, 'MID': 5, 'FWD': 1};
      default:
        return {'DEF': 4, 'MID': 3, 'FWD': 3};
    }
  }

  static _TeamStrength _teamStrength(
    _Lineup lineup,
    CareerState state, {
    bool applyTactics = false,
    String? mentality,
    int? pressing,
    int? tempo,
    int? width,
    int? passingStyle,
  }) {
    double avgOverall() {
      final total = lineup.players.fold<double>(0, (sum, p) => sum + p.player.overall);
      return total / max(1, lineup.players.length);
    }

    double roleAverage(String role, double Function(Player) scorer) {
      final players = lineup.byRole(role);
      if (players.isEmpty) return avgOverall();
      final total = players.fold<double>(0, (sum, p) => sum + scorer(p.player));
      return total / players.length;
    }

    var attack = roleAverage('FWD', _attackRating);
    var midfield = roleAverage('MID', _midfieldRating);
    var defense = roleAverage('DEF', _defenseRating);
    final goalkeeper = roleAverage('GK', _goalkeeperRating);

    if (applyTactics) {
      final effectiveMentality = mentality ?? state.mentality;
      final effectivePressing = pressing ?? state.pressing;
      final effectiveTempo = tempo ?? state.tempo;
      final effectiveWidth = width ?? state.width;
      final effectivePassing = passingStyle ?? state.passingStyle;
      var attackMod = 0.0;
      var midMod = 0.0;
      var defMod = 0.0;
      switch (effectiveMentality) {
        case 'defensive':
          attackMod -= 4;
          defMod += 4;
          break;
        case 'cautious':
          attackMod -= 2;
          defMod += 2;
          break;
        case 'positive':
          attackMod += 2.5;
          defMod -= 2;
          break;
        case 'attacking':
          attackMod += 5;
          defMod -= 4;
          break;
        default:
          break;
      }
      switch (effectivePressing) {
        case 0:
          midMod -= 1.5;
          defMod += 1;
          break;
        case 2:
          midMod += 2.5;
          defMod -= 1.5;
          break;
        default:
          break;
      }
      switch (effectiveTempo) {
        case 0:
          attackMod -= 1.5;
          defMod += 1.5;
          break;
        case 2:
          attackMod += 2;
          defMod -= 1.5;
          break;
        default:
          break;
      }
      switch (effectiveWidth) {
        case 0:
          midMod += 1.5;
          attackMod -= 1;
          break;
        case 2:
          attackMod += 1.5;
          midMod -= 1;
          break;
        default:
          break;
      }
      switch (effectivePassing) {
        case 0:
          midMod += 1.5;
          attackMod -= 1;
          break;
        case 2:
          attackMod += 1.5;
          midMod -= 1.5;
          break;
        default:
          break;
      }
      attack = (attack + attackMod).clamp(20.0, 99.0).toDouble();
      midfield = (midfield + midMod).clamp(20.0, 99.0).toDouble();
      defense = (defense + defMod).clamp(20.0, 99.0).toDouble();
    }

    var moraleTotal = 0.0;
    var fitnessTotal = 0.0;
    for (final item in lineup.players) {
      final ps = state.players[item.player.id];
      moraleTotal += ps?.morale ?? 65;
      fitnessTotal += ps?.fitness ?? 100;
    }
    final moraleAvg = moraleTotal / max(1, lineup.players.length);
    final fitnessAvg = fitnessTotal / max(1, lineup.players.length);

    final overall = 0.30 * attack +
        0.30 * midfield +
        0.25 * defense +
        0.15 * goalkeeper +
        (moraleAvg - 65) * 0.03 +
        (fitnessAvg - 100) * 0.02;

    return _TeamStrength(
      attack: attack,
      midfield: midfield,
      defense: defense,
      goalkeeper: goalkeeper,
      overall: overall,
    );
  }

  static double _attr(Player player, String key) {
    final value = player.goalkeeping[key] ?? player.attributes[key];
    return (value ?? player.overall).toDouble();
  }

  static double _attackRating(Player p) {
    return 0.30 * _attr(p, 'finishing') +
        0.15 * _attr(p, 'offTheBall') +
        0.15 * _attr(p, 'composure') +
        0.10 * _attr(p, 'acceleration') +
        0.10 * _attr(p, 'pace') +
        0.10 * _attr(p, 'dribbling') +
        0.10 * _attr(p, 'heading');
  }

  static double _midfieldRating(Player p) {
    return 0.20 * _attr(p, 'passing') +
        0.15 * _attr(p, 'vision') +
        0.10 * _attr(p, 'firstTouch') +
        0.10 * _attr(p, 'technique') +
        0.10 * _attr(p, 'decisions') +
        0.08 * _attr(p, 'teamwork') +
        0.07 * _attr(p, 'stamina') +
        0.10 * _attr(p, 'tackling') +
        0.10 * _attr(p, 'offTheBall');
  }

  static double _defenseRating(Player p) {
    return 0.18 * _attr(p, 'tackling') +
        0.18 * _attr(p, 'marking') +
        0.15 * _attr(p, 'positioning') +
        0.10 * _attr(p, 'anticipation') +
        0.08 * _attr(p, 'concentration') +
        0.10 * _attr(p, 'heading') +
        0.08 * _attr(p, 'strength') +
        0.07 * _attr(p, 'pace') +
        0.06 * _attr(p, 'balance');
  }

  static double _goalkeeperRating(Player p) {
    return 0.22 * _attr(p, 'reflexes') +
        0.18 * _attr(p, 'handling') +
        0.10 * _attr(p, 'oneOnOnes') +
        0.10 * _attr(p, 'aerialReach') +
        0.10 * _attr(p, 'commandOfArea') +
        0.10 * _attr(p, 'positioning') +
        0.05 * _attr(p, 'kicking') +
        0.05 * _attr(p, 'rushingOut') +
        0.05 * _attr(p, 'communication') +
        0.05 * _attr(p, 'throwing');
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

  static double _tanh(double x) {
    final e2 = exp(2 * x);
    return (e2 - 1) / (e2 + 1);
  }
}
