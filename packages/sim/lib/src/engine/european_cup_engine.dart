import 'dart:math';

import '../models/career_state.dart';
import '../models/cup_competition.dart';
import '../models/european_competition.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import 'board_engine.dart';
import 'cup_engine.dart';
import 'european_coefficients.dart';
import 'penalty_shootout.dart';
import 'trophy_engine.dart';
import 'league_table.dart';

/// Еврокубки УЕФА: Лига чемпионов, Лига Европы и Лига конференций.
///
/// Формат каждого турнира: общий этап из 36 команд (8 туров, по 8 матчей,
/// 4 дома и 4 в гостях, без соперников из своей страны), затем плей-офф:
/// стыковые матчи (9–24 места), 1/8, 1/4, 1/2 (двухматчевые пары) и финал.
class EuropeanCupEngine {
  const EuropeanCupEngine._();

  static const int _leagueRounds = europeanLeaguePhaseMatchesPerTeam;

  static EuropeanCompetition? competitionForFixture(Fixture fixture) =>
      europeanCompetitionById(fixture.leagueId);

  // ---------------------------------------------------------------------------
  // Квалификация
  // ---------------------------------------------------------------------------

  /// Участники еврокубков сезона 2025/26 по репутации клубов (стартовый сезон).
  static Map<String, List<String>> qualifiersFromReputation(GameData data) {
    final ordered = <String, List<String>>{};
    for (final leagueId in europeanSlotsByLeague.keys) {
      final league = data.leagueById(leagueId);
      if (league == null) continue;
      final ids = List<String>.of(league.clubIds)
        ..sort((a, b) {
          final repA = data.clubById(a)?.reputation ?? 50;
          final repB = data.clubById(b)?.reputation ?? 50;
          final byRep = repB.compareTo(repA);
          if (byRep != 0) return byRep;
          return a.compareTo(b);
        });
      ordered[leagueId] = ids;
    }
    return _allocateQualifiers(data, ordered);
  }

  /// Участники следующего сезона по итоговым таблицам, обладателям
  /// национальных кубков и силе стран в еврокубках.
  ///
  /// Если переданы [data] и [state], обладатель кубка получает путёвку в
  /// Лигу Европы (занимая место одной из лиговых путёвок своей страны), а
  /// одна путёвка ЛЕ/ЛК перераспределяется между сильнейшей и слабейшей
  /// странами по клубным коэффициентам. Без них метод работает по-старому —
  /// только по таблицам.
  static Map<String, List<String>> qualifiersFromTables(
    Map<String, List<TableRow>> tables, {
    GameData? data,
    CareerState? state,
  }) {
    final ordered = <String, List<String>>{};
    for (final leagueId in europeanSlotsByLeague.keys) {
      final rows = tables[leagueId];
      if (rows != null) {
        ordered[leagueId] = rows.map((row) => row.clubId).toList(growable: false);
      }
    }
    final useContext = data != null && state != null;
    final slotsByLeague = useContext
        ? _adjustedSlots(data, state)
        : europeanSlotsByLeague;
    final cupWinners = useContext ? cupWinnersByCountry(data, state) : const <String, String>{};
    final result = <String, List<String>>{
      for (final comp in europeanCompetitions) comp.id: <String>[],
    };
    final used = <String>{};
    for (final entry in slotsByLeague.entries) {
      final slots = entry.value;
      final ids = ordered[entry.key] ?? const <String>[];
      var index = 0;

      void take(int count, String compId) {
        var taken = 0;
        while (taken < count && index < ids.length) {
          final id = ids[index++];
          if (used.add(id)) {
            result[compId]!.add(id);
            taken++;
          }
        }
      }

      take(slots.championsLeague, 'euro:ucl');
      // Обладатель кубка попадает в Лигу Европы, если ещё не квалифицировался
      // в Лигу чемпионов. Он занимает одну из путёвок ЛЕ своей страны.
      var europaSlots = slots.europaLeague;
      if (useContext) {
        final league = data.leagueById(entry.key);
        final winner = league == null ? null : cupWinners[league.country];
        if (winner != null && used.add(winner)) {
          result['euro:uel']!.add(winner);
          if (europaSlots > 0) europaSlots -= 1;
        }
      }
      take(europaSlots, 'euro:uel');
      take(slots.conferenceLeague, 'euro:uecl');
    }
    // Добор на случай неполных таблиц (например, старых сохранений).
    final fallback = <String>[
      for (final ids in ordered.values)
        for (final id in ids)
          if (!used.contains(id)) id,
    ];
    for (final comp in europeanCompetitions) {
      for (final id in fallback) {
        if (result[comp.id]!.length >= europeanLeaguePhaseSize) break;
        if (used.add(id)) result[comp.id]!.add(id);
      }
    }
    return result;
  }

  /// Обладатели национальных кубков по странам в завершившемся сезоне.
  static Map<String, String> cupWinnersByCountry(GameData data, CareerState state) {
    final winners = <String, String>{};
    for (final cup in cupCompetitions) {
      Fixture? finalFixture;
      for (final fixture in data.fixturesOfLeague(cup.id)) {
        if (fixture.season != state.season) continue;
        if (fixture.roundLabel == 'Финал') finalFixture = fixture;
      }
      if (finalFixture == null) continue;
      final result = state.results[finalFixture.id];
      if (result == null) continue;
      final winner = CupEngine.winnerOf(finalFixture, result);
      if (winner == null) continue;
      final league = cup.leagueIds.isEmpty ? null : data.leagueById(cup.leagueIds.first);
      final countryCode = league?.country;
      if (countryCode != null) winners[countryCode] = winner;
    }
    return winners;
  }

  /// Перераспределение одной путёвки ЛЕ/ЛК между сильнейшей и слабейшей
  /// странами по сумме коэффициентов трёх сильнейших клубов. Размеры
  /// турниров (по 36 команд) и минимальное представительство не меняются.
  static Map<String, EuropeanSlots> _adjustedSlots(GameData data, CareerState state) {
    final result = Map<String, EuropeanSlots>.of(europeanSlotsByLeague);
    final strength = <String, double>{};
    for (final leagueId in europeanSlotsByLeague.keys) {
      final league = data.leagueById(leagueId);
      if (league == null) continue;
      final values = league.clubIds
          .map((id) => EuropeanCoefficientEngine.coefficient(data, state, id))
          .toList()
        ..sort((a, b) => b.compareTo(a));
      strength[leagueId] = values.take(3).fold<double>(0.0, (sum, value) => sum + value);
    }
    if (strength.length < 2) return result;
    final ranked = strength.keys.toList()
      ..sort((a, b) {
        final byStrength = strength[b]!.compareTo(strength[a]!);
        return byStrength != 0 ? byStrength : a.compareTo(b);
      });
    final top = ranked.first;
    final low = ranked.last;
    if (top == low) return result;
    final topSlots = result[top]!;
    final lowSlots = result[low]!;
    if (topSlots.conferenceLeague > 0 && lowSlots.europaLeague > 0) {
      result[top] = EuropeanSlots(
        topSlots.championsLeague,
        topSlots.europaLeague + 1,
        topSlots.conferenceLeague - 1,
      );
      result[low] = EuropeanSlots(
        lowSlots.championsLeague,
        lowSlots.europaLeague - 1,
        lowSlots.conferenceLeague + 1,
      );
    }
    return result;
  }

  static Map<String, List<String>> _allocateQualifiers(
    GameData data,
    Map<String, List<String>> orderedByLeague,
  ) {
    final result = <String, List<String>>{
      for (final comp in europeanCompetitions) comp.id: <String>[],
    };
    final used = <String>{};
    for (final entry in europeanSlotsByLeague.entries) {
      final slots = entry.value;
      final ids = orderedByLeague[entry.key] ?? const <String>[];
      var index = 0;

      void take(int count, String compId) {
        var taken = 0;
        while (taken < count && index < ids.length) {
          final id = ids[index++];
          if (data.clubById(id) == null) continue;
          if (used.add(id)) {
            result[compId]!.add(id);
            taken++;
          }
        }
      }

      take(slots.championsLeague, 'euro:ucl');
      take(slots.europaLeague, 'euro:uel');
      take(slots.conferenceLeague, 'euro:uecl');
    }
    // Добор из клубов высших дивизионов по репутации.
    final topLeagues = europeanSlotsByLeague.keys.toSet();
    final pool = <String>[
      for (final club in data.clubs)
        if (topLeagues.contains(club.leagueId) && !used.contains(club.id)) club.id,
    ]..sort((a, b) {
        final repA = data.clubById(a)?.reputation ?? 50;
        final repB = data.clubById(b)?.reputation ?? 50;
        final byRep = repB.compareTo(repA);
        if (byRep != 0) return byRep;
        return a.compareTo(b);
      });
    for (final comp in europeanCompetitions) {
      for (final id in pool) {
        if (result[comp.id]!.length >= europeanLeaguePhaseSize) break;
        if (used.add(id)) result[comp.id]!.add(id);
      }
    }
    return result;
  }

  static Map<String, List<String>> _completeQualifiers(
    GameData data,
    Map<String, List<String>> qualifiers,
  ) {
    final result = <String, List<String>>{
      for (final comp in europeanCompetitions)
        comp.id: [
          ...?qualifiers[comp.id],
        ].where((id) => data.clubById(id) != null).toList(),
    };
    final used = <String>{};
    for (final comp in europeanCompetitions) {
      result[comp.id] = result[comp.id]!.where(used.add).toList();
    }
    final topLeagues = europeanSlotsByLeague.keys.toSet();
    final pool = <String>[
      for (final club in data.clubs)
        if (!used.contains(club.id) && topLeagues.contains(club.leagueId)) club.id,
    ]..sort((a, b) {
        final repA = data.clubById(a)?.reputation ?? 50;
        final repB = data.clubById(b)?.reputation ?? 50;
        final byRep = repB.compareTo(repA);
        if (byRep != 0) return byRep;
        return a.compareTo(b);
      });
    for (final comp in europeanCompetitions) {
      for (final id in pool) {
        if (result[comp.id]!.length >= europeanLeaguePhaseSize) break;
        if (used.add(id)) result[comp.id]!.add(id);
      }
    }
    // Если клубов высших дивизионов всё ещё не хватает, добираем остальных.
    if (europeanCompetitions.any((comp) => result[comp.id]!.length < europeanLeaguePhaseSize)) {
      for (final comp in europeanCompetitions) {
        for (final club in data.clubs) {
          if (result[comp.id]!.length >= europeanLeaguePhaseSize) break;
          if (used.add(club.id)) result[comp.id]!.add(club.id);
        }
      }
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // Генерация календаря
  // ---------------------------------------------------------------------------

  static int _startYear(String season) => int.tryParse(season.split('/').first) ?? 2025;

  static String _seasonCode(String season) => season.replaceAll('/', '');

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _fixtureId(EuropeanCompetition comp, String season, String suffix) =>
      'fixture:${comp.id.replaceFirst('euro:', 'euro_')}_${_seasonCode(season)}_$suffix';

  /// Генерирует стартовые матчи общего этапа всех трёх еврокубков.
  ///
  /// [existingFixtures] — уже сформированный календарь сезона (лиги, кубки),
  /// чтобы еврокубковые матчи не попадали на дни других игр этих клубов.
  static Map<String, List<Fixture>> generateSeasonFixtures(
    GameData data,
    String season, {
    required Map<String, List<String>> qualifiers,
    Map<String, List<Fixture>>? existingFixtures,
    int seed = 0,
  }) {
    final completed = _completeQualifiers(data, qualifiers);
    final existing = <Fixture>[];
    final source = existingFixtures ?? data.fixturesByLeague;
    for (final list in source.values) {
      for (final fixture in list) {
        if (fixture.season == season) existing.add(fixture);
      }
    }
    final planner = _FixturePlanner(existing);
    final startYear = _startYear(season);
    final result = <String, List<Fixture>>{};
    for (final comp in europeanCompetitions) {
      final teams = completed[comp.id] ?? const <String>[];
      if (teams.length < 4 || teams.length.isOdd) continue;
      result[comp.id] = _buildLeaguePhase(
        data,
        comp,
        teams,
        season,
        startYear,
        planner,
        seed,
      );
    }
    return result;
  }

  static List<Fixture> _buildLeaguePhase(
    GameData data,
    EuropeanCompetition comp,
    List<String> teams,
    String season,
    int startYear,
    _FixturePlanner planner,
    int seed,
  ) {
    final countryOf = <String, String>{
      for (final id in teams) id: data.clubById(id)?.country ?? '',
    };
    final rng = Random(stableHash('euro_pairs|${comp.id}|$season|$seed'));
    final usedPairs = <String>{};
    final rounds = <List<(String, String)>>[];
    for (var round = 0; round < _leagueRounds; round++) {
      var pairing = _pairTeams(
        List<String>.of(teams),
        usedPairs,
        countryOf,
        rng,
        avoidCountry: true,
      );
      pairing ??= _pairTeams(
        List<String>.of(teams),
        usedPairs,
        countryOf,
        rng,
        avoidCountry: false,
      );
      if (pairing == null) {
        throw StateError('Не удалось составить календарь ${comp.id} на сезон $season');
      }
      rounds.add(pairing);
    }

    final edges = <_LeagueEdge>[];
    for (var round = 0; round < rounds.length; round++) {
      for (final (a, b) in rounds[round]) {
        edges.add(_LeagueEdge(a, b, round));
      }
    }
    if (edges.length != teams.length * _leagueRounds ~/ 2) {
      throw StateError('Неверное число матчей общего этапа ${comp.id}');
    }
    final homeByEdge = _orientEdges(teams, edges);
    final baseDates = _leagueBaseDates(startYear, comp.tier);
    final fixtures = <Fixture>[];
    var counter = 1;
    for (var round = 0; round < _leagueRounds; round++) {
      final roundEdges = <int>[
        for (var i = 0; i < edges.length; i++)
          if (edges[i].round == round) i,
      ]..sort((a, b) {
          final keyA = _pairKey(edges[a].a, edges[a].b);
          final keyB = _pairKey(edges[b].a, edges[b].b);
          return keyA.compareTo(keyB);
        });
      for (final edgeIndex in roundEdges) {
        final edge = edges[edgeIndex];
        final home = homeByEdge[edgeIndex]!;
        final away = home == edge.a ? edge.b : edge.a;
        final date = planner.choose(baseDates[round], home, away);
        fixtures.add(Fixture(
          id: _fixtureId(comp, season, 'l${counter.toString().padLeft(3, '0')}'),
          leagueId: comp.id,
          season: season,
          round: round + 1,
          roundLabel: 'Общий этап · Тур ${round + 1}',
          date: date,
          time: '21:00',
          homeClubId: home,
          awayClubId: away,
          status: 'scheduled',
          homeScore: null,
          awayScore: null,
          stage: 'league',
        ));
        counter++;
      }
    }
    return fixtures;
  }

  static String _pairKey(String a, String b) => a.compareTo(b) <= 0 ? '$a|$b' : '$b|$a';

  static List<(String, String)>? _pairTeams(
    List<String> remaining,
    Set<String> usedPairs,
    Map<String, String> countryOf,
    Random rng, {
    required bool avoidCountry,
  }) {
    if (remaining.isEmpty) return const [];
    String? best;
    var bestCandidates = <String>[];
    var bestCount = 1 << 30;
    for (final a in remaining) {
      final candidates = <String>[];
      for (final b in remaining) {
        if (a == b) continue;
        if (usedPairs.contains(_pairKey(a, b))) continue;
        if (avoidCountry && countryOf[a] == countryOf[b]) continue;
        candidates.add(b);
      }
      if (candidates.length < bestCount) {
        bestCount = candidates.length;
        best = a;
        bestCandidates = candidates;
        if (bestCount == 0) break;
      }
    }
    if (best == null || bestCount == 0) return null;
    final first = best;
    bestCandidates.shuffle(rng);
    final restBase = remaining.where((id) => id != first).toList();
    for (final partner in bestCandidates) {
      final rest = restBase.where((id) => id != partner).toList();
      final key = _pairKey(first, partner);
      usedPairs.add(key);
      final sub = _pairTeams(rest, usedPairs, countryOf, rng, avoidCountry: avoidCountry);
      if (sub != null) return [(first, partner), ...sub];
      usedPairs.remove(key);
    }
    return null;
  }

  /// Ориентирует рёбра 8-регулярного графа так, чтобы у каждого клуба было
  /// ровно 4 домашних и 4 гостевых матча (через эйлеров цикл).
  static Map<int, String> _orientEdges(List<String> teams, List<_LeagueEdge> edges) {
    final adjacency = <String, List<int>>{
      for (final team in teams) team: <int>[],
    };
    for (var i = 0; i < edges.length; i++) {
      adjacency[edges[i].a]!.add(i);
      adjacency[edges[i].b]!.add(i);
    }
    final ptr = <String, int>{for (final team in teams) team: 0};
    final used = List<bool>.filled(edges.length, false);
    final home = <int, String>{};

    void visit(String club) {
      while (ptr[club]! < adjacency[club]!.length) {
        final edgeIndex = adjacency[club]![ptr[club]!];
        ptr[club] = ptr[club]! + 1;
        if (used[edgeIndex]) continue;
        used[edgeIndex] = true;
        final edge = edges[edgeIndex];
        final other = edge.a == club ? edge.b : edge.a;
        visit(other);
        home[edgeIndex] = club;
      }
    }

    for (final team in teams) {
      visit(team);
    }
    for (var i = 0; i < edges.length; i++) {
      home.putIfAbsent(i, () => edges[i].a);
    }
    return home;
  }

  static List<DateTime> _leagueBaseDates(int startYear, int tier) {
    final shift = tier == 1 ? 0 : 2;
    final raw = <DateTime>[
      DateTime(startYear, 9, 16),
      DateTime(startYear, 10, 1),
      DateTime(startYear, 10, 21),
      DateTime(startYear, 11, 4),
      DateTime(startYear, 11, 25),
      DateTime(startYear, 12, 9),
      DateTime(startYear + 1, 1, 20),
      DateTime(startYear + 1, 1, 28),
    ];
    return [for (final date in raw) date.add(Duration(days: shift))];
  }

  // ---------------------------------------------------------------------------
  // Таблица общего этапа
  // ---------------------------------------------------------------------------

  static List<String> participants(GameData data, String compId, String season) {
    final ids = <String>{};
    for (final fixture in data.fixturesOfLeague(compId)) {
      if (fixture.season != season) continue;
      if (fixture.stage != null && fixture.stage != 'league') continue;
      ids.add(fixture.homeClubId);
      ids.add(fixture.awayClubId);
    }
    return ids.toList(growable: false);
  }

  static List<TableRow> standings(GameData data, CareerState state, String compId) {
    final fixtures = data
        .fixturesOfLeague(compId)
        .where((fixture) => fixture.season == state.season && fixture.stage == 'league')
        .toList()
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        final byTime = (a.time ?? '').compareTo(b.time ?? '');
        if (byTime != 0) return byTime;
        return a.id.compareTo(b.id);
      });
    final clubIds = <String>{};
    for (final fixture in fixtures) {
      clubIds.add(fixture.homeClubId);
      clubIds.add(fixture.awayClubId);
    }
    final rows = <String, TableRow>{
      for (final id in clubIds) id: TableRow(clubId: id),
    };
    for (final fixture in fixtures) {
      final result = state.results[fixture.id];
      if (result == null) continue;
      final home = rows[fixture.homeClubId];
      final away = rows[fixture.awayClubId];
      if (home == null || away == null) continue;
      home.played++;
      away.played++;
      home.goalsFor += result.homeScore;
      home.goalsAgainst += result.awayScore;
      away.goalsFor += result.awayScore;
      away.goalsAgainst += result.homeScore;
      if (result.homeScore > result.awayScore) {
        home.won++;
        home.points += 3;
        away.lost++;
        home.form.add('W');
        away.form.add('L');
      } else if (result.homeScore < result.awayScore) {
        away.won++;
        away.points += 3;
        home.lost++;
        away.form.add('W');
        home.form.add('L');
      } else {
        home.drawn++;
        away.drawn++;
        home.points++;
        away.points++;
        home.form.add('D');
        away.form.add('D');
      }
    }
    final list = rows.values.toList(growable: false);
    list.sort((a, b) {
      final byPoints = b.points.compareTo(a.points);
      if (byPoints != 0) return byPoints;
      final byGd = b.goalDifference.compareTo(a.goalDifference);
      if (byGd != 0) return byGd;
      final byGf = b.goalsFor.compareTo(a.goalsFor);
      if (byGf != 0) return byGf;
      final byWins = b.won.compareTo(a.won);
      if (byWins != 0) return byWins;
      final nameA = data.clubById(a.clubId)?.name ?? a.clubId;
      final nameB = data.clubById(b.clubId)?.name ?? b.clubId;
      return nameA.compareTo(nameB);
    });
    return list;
  }

  // ---------------------------------------------------------------------------
  // Результаты, двухматчевые пары и новости
  // ---------------------------------------------------------------------------

  static FixtureResult _extraTimeOrShootout(
    GameData data,
    CareerState state,
    Fixture fixture,
    FixtureResult base, {
    required String seedTag,
    bool forceShootout = false,
    int? providedShootoutHome,
    int? providedShootoutAway,
  }) {
    if (providedShootoutHome != null &&
        providedShootoutAway != null &&
        providedShootoutHome != providedShootoutAway) {
      return FixtureResult(
        homeScore: base.homeScore,
        awayScore: base.awayScore,
        shootoutHome: providedShootoutHome,
        shootoutAway: providedShootoutAway,
      );
    }
    if (!forceShootout) {
      final et = PenaltyShootout.extraTimeGoals(
        data: data,
        state: state,
        homeClubId: fixture.homeClubId,
        awayClubId: fixture.awayClubId,
        seedTag: seedTag,
      );
      final etHome = base.homeScore + et.homeGoals;
      final etAway = base.awayScore + et.awayGoals;
      if (etHome != etAway) {
        return FixtureResult(homeScore: etHome, awayScore: etAway);
      }
      base = FixtureResult(homeScore: etHome, awayScore: etAway);
    }
    final (shootoutHome, shootoutAway) = PenaltyShootout.simulate(
      data: data,
      state: state,
      homeClubId: fixture.homeClubId,
      awayClubId: fixture.awayClubId,
      seedTag: seedTag,
    );
    return FixtureResult(
      homeScore: base.homeScore,
      awayScore: base.awayScore,
      shootoutHome: shootoutHome,
      shootoutAway: shootoutAway,
    );
  }

  static Fixture? firstLegOf(GameData data, Fixture fixture) {
    final stage = fixture.stage;
    if (stage == null || stage == 'league' || stage == 'final') return null;
    if (fixture.leg == 1) return fixture;
    if (fixture.leg != 2) return null;
    for (final other in data.fixturesOfLeague(fixture.leagueId)) {
      if (other.season != fixture.season || other.stage != stage || other.leg != 1) continue;
      if (other.round != fixture.round - 1) continue;
      if (other.homeClubId == fixture.awayClubId && other.awayClubId == fixture.homeClubId) {
        return other;
      }
    }
    return null;
  }

  static Fixture? secondLegOf(GameData data, Fixture fixture) {
    final stage = fixture.stage;
    if (stage == null || stage == 'league' || stage == 'final') return null;
    if (fixture.leg == 2) return fixture;
    if (fixture.leg != 1) return null;
    for (final other in data.fixturesOfLeague(fixture.leagueId)) {
      if (other.season != fixture.season || other.stage != stage || other.leg != 2) continue;
      if (other.round != fixture.round + 1) continue;
      if (other.homeClubId == fixture.awayClubId && other.awayClubId == fixture.homeClubId) {
        return other;
      }
    }
    return null;
  }

  /// Победитель серии (по сумме двух матчей; при равенстве — пенальти).
  static String? tieWinner(GameData data, CareerState state, Fixture fixture) {
    final stage = fixture.stage;
    if (stage == null || stage == 'league') return null;
    if (stage == 'final') {
      final result = state.results[fixture.id];
      return result == null ? null : CupEngine.winnerOf(fixture, result);
    }
    final first = firstLegOf(data, fixture);
    final second = fixture.leg == 2 ? fixture : secondLegOf(data, fixture);
    if (first == null || second == null) return null;
    final r1 = state.results[first.id];
    final r2 = state.results[second.id];
    if (r1 == null || r2 == null) return null;
    final teamX = first.homeClubId;
    final teamY = first.awayClubId;
    final aggX = r1.homeScore + r2.awayScore;
    final aggY = r1.awayScore + r2.homeScore;
    if (aggX > aggY) return teamX;
    if (aggY > aggX) return teamY;
    final sh = r2.shootoutHome;
    final sa = r2.shootoutAway;
    if (sh == null || sa == null || sh == sa) return null;
    return sh > sa ? second.homeClubId : second.awayClubId;
  }

  /// Победитель с учётом только что записанного результата [currentResult]
  /// для второго матча или финала.
  static String? _winnerWithCurrent(
    GameData data,
    CareerState state,
    Fixture fixture,
    FixtureResult currentResult,
  ) {
    final stage = fixture.stage;
    if (stage == 'final') return CupEngine.winnerOf(fixture, currentResult);
    if (fixture.leg != 2) return null;
    final first = firstLegOf(data, fixture);
    if (first == null) return null;
    final firstResult = state.results[first.id];
    if (firstResult == null) return null;
    final teamX = first.homeClubId;
    final teamY = first.awayClubId;
    final aggX = firstResult.homeScore + currentResult.awayScore;
    final aggY = firstResult.awayScore + currentResult.homeScore;
    if (aggX > aggY) return teamX;
    if (aggY > aggX) return teamY;
    final sh = currentResult.shootoutHome;
    final sa = currentResult.shootoutAway;
    if (sh == null || sa == null || sh == sa) return null;
    return sh > sa ? fixture.homeClubId : fixture.awayClubId;
  }

  /// Записывает результат еврокубкового матча: пенальти в финале или при
  /// равенстве суммы двух матчей, новости, призовые и репутация за титул.
  static FixtureResult recordResult(
    GameData data,
    CareerState state,
    Fixture fixture,
    int homeScore,
    int awayScore, {
    int? shootoutHome,
    int? shootoutAway,
  }) {
    final comp = europeanCompetitionById(fixture.leagueId);
    if (comp == null) return FixtureResult(homeScore: homeScore, awayScore: awayScore);
    final stage = fixture.stage;
    var result = FixtureResult(homeScore: homeScore, awayScore: awayScore);
    if (stage == 'league') {
      EuropeanCoefficientEngine.recordMatch(
        data: data,
        state: state,
        fixture: fixture,
        homeScore: result.homeScore,
        awayScore: result.awayScore,
      );
      final date = parseIsoDate(fixture.date);
      if (result.homeScore > result.awayScore) {
        _awardClubPrize(
          state,
          fixture.homeClubId,
          comp.leagueWinPrizeEur,
          '${comp.name}: призовые за победу в общем этапе',
          date,
        );
      } else if (result.awayScore > result.homeScore) {
        _awardClubPrize(
          state,
          fixture.awayClubId,
          comp.leagueWinPrizeEur,
          '${comp.name}: призовые за победу в общем этапе',
          date,
        );
      } else {
        _awardClubPrize(
          state,
          fixture.homeClubId,
          comp.leagueDrawPrizeEur,
          '${comp.name}: призовые за ничью в общем этапе',
          date,
        );
        _awardClubPrize(
          state,
          fixture.awayClubId,
          comp.leagueDrawPrizeEur,
          '${comp.name}: призовые за ничью в общем этапе',
          date,
        );
      }
      return result;
    }

    if (stage == 'final') {
      if (homeScore == awayScore) {
        // Дополнительное время, затем пенальти, если счёт остался равным.
        result = _extraTimeOrShootout(
          data,
          state,
          fixture,
          result,
          seedTag: 'euro|${fixture.id}|${state.season}',
          providedShootoutHome: shootoutHome,
          providedShootoutAway: shootoutAway,
        );
      }
      final winnerId = _winnerWithCurrent(data, state, fixture, result);
      EuropeanCoefficientEngine.recordMatch(
        data: data,
        state: state,
        fixture: fixture,
        homeScore: result.homeScore,
        awayScore: result.awayScore,
        winnerClubId: winnerId,
      );
      _recordKnockoutNews(
        data: data,
        state: state,
        comp: comp,
        fixture: fixture,
        result: result,
        winnerId: winnerId,
      );
      return result;
    }

    if (fixture.leg == 1) {
      EuropeanCoefficientEngine.recordMatch(
        data: data,
        state: state,
        fixture: fixture,
        homeScore: result.homeScore,
        awayScore: result.awayScore,
      );
      return result;
    }

    if (fixture.leg == 2) {
      final first = firstLegOf(data, fixture);
      final firstResult = first == null ? null : state.results[first.id];
      if (first != null && firstResult != null) {
        final aggX = firstResult.homeScore + awayScore;
        final aggY = firstResult.awayScore + homeScore;
        if (aggX == aggY) {
          // Дополнительное время во втором матче; если сумма голов всё ещё
          // равна — серия пенальти. Для live-матча используем его результат.
          final liveShootout = shootoutHome != null &&
              shootoutAway != null &&
              shootoutHome != shootoutAway;
          late int etHome;
          late int etAway;
          if (liveShootout) {
            etHome = homeScore;
            etAway = awayScore;
          } else {
            final et = PenaltyShootout.extraTimeGoals(
              data: data,
              state: state,
              homeClubId: fixture.homeClubId,
              awayClubId: fixture.awayClubId,
              seedTag: 'euro_et|${fixture.id}|${state.season}',
            );
            etHome = homeScore + et.homeGoals;
            etAway = awayScore + et.awayGoals;
          }
          final newAggX = firstResult.homeScore + etAway;
          final newAggY = firstResult.awayScore + etHome;
          final etBase = FixtureResult(homeScore: etHome, awayScore: etAway);
          if (newAggX == newAggY) {
            result = _extraTimeOrShootout(
              data,
              state,
              fixture,
              etBase,
              seedTag: 'euro|${fixture.id}|${state.season}',
              forceShootout: true,
              providedShootoutHome: shootoutHome,
              providedShootoutAway: shootoutAway,
            );
          } else {
            result = etBase;
          }
        }
      } else if (homeScore == awayScore) {
        result = _extraTimeOrShootout(
          data,
          state,
          fixture,
          result,
          seedTag: 'euro|${fixture.id}|${state.season}',
          providedShootoutHome: shootoutHome,
          providedShootoutAway: shootoutAway,
        );
      }
      final winnerId = _winnerWithCurrent(data, state, fixture, result);
      EuropeanCoefficientEngine.recordMatch(
        data: data,
        state: state,
        fixture: fixture,
        homeScore: result.homeScore,
        awayScore: result.awayScore,
        winnerClubId: winnerId,
      );
      _recordKnockoutNews(
        data: data,
        state: state,
        comp: comp,
        fixture: fixture,
        result: result,
        winnerId: winnerId,
      );
      if (winnerId != null) {
        final prize = switch (stage) {
          'playoff' => comp.r16PrizeEur,
          'r16' => comp.qfPrizeEur,
          'qf' => comp.sfPrizeEur,
          'sf' => comp.finalistPrizeEur,
          _ => 0,
        };
        _awardClubPrize(
          state,
          winnerId,
          prize,
          '${comp.name}: призовые за проход стадии «${fixture.roundLabel}»',
          parseIsoDate(fixture.date),
        );
      }
      return result;
    }
    return result;
  }

  static void _awardClubPrize(
    CareerState state,
    String clubId,
    int amountEur,
    String description,
    DateTime date,
  ) {
    if (amountEur <= 0 || clubId.isEmpty) return;
    final clubState = state.clubState(clubId);
    if (clubState == null) return;
    clubState.balanceEur += amountEur;
    if (clubId == state.clubId) {
      state.addLedgerEntry(
        category: 'prize',
        description: description,
        amountEur: amountEur,
        date: date,
      );
    }
  }

  static void _awardUserPrize(
    CareerState state,
    int amountEur,
    String description,
    DateTime date,
  ) {
    if (state.clubId.isEmpty) return;
    _awardClubPrize(state, state.clubId, amountEur, description, date);
  }

  static void _recordKnockoutNews({
    required GameData data,
    required CareerState state,
    required EuropeanCompetition comp,
    required Fixture fixture,
    required FixtureResult result,
    required String? winnerId,
  }) {
    if (winnerId == null) return;
    final homeName = data.clubById(fixture.homeClubId)?.name ?? fixture.homeClubId;
    final awayName = data.clubById(fixture.awayClubId)?.name ?? fixture.awayClubId;
    final winnerName = data.clubById(winnerId)?.name ?? winnerId;
    final penaltyNote = result.decidedOnPenalties
        ? ' По пенальти: ${result.shootoutHome}:${result.shootoutAway}.'
        : '';
    final date = parseIsoDate(fixture.date);

    if (fixture.stage == 'final') {
      final userWon = winnerId == state.clubId;
      final body = '$homeName $result.homeScore:${result.awayScore} $awayName.$penaltyNote '
          'Победитель — $winnerName.'
          '${userWon ? ' Клуб получает призовые €${(comp.finalPrizeEur / 1000000).toStringAsFixed(2)} млн.' : ''}';
      TrophyEngine.addFinalWinNews(
        data: data,
        state: state,
        competitionId: comp.id,
        winnerId: winnerId,
        date: date,
        excludeFixtureId: fixture.id,
      );
      state.addArticle(
        category: 'cup',
        headline: '${comp.name}: победитель — $winnerName',
        body: body,
        date: date,
      );
      final winnerState = state.clubState(winnerId);
      if (winnerState != null) {
        winnerState.balanceEur += comp.finalPrizeEur;
        winnerState.transferBudgetEur += comp.transferBonusEur;
      }
      final loserId = winnerId == fixture.homeClubId
          ? fixture.awayClubId
          : fixture.homeClubId;
      _awardClubPrize(
        state,
        loserId,
        comp.finalistPrizeEur,
        '${comp.name}: призовые финалиста',
        date,
      );
      if (userWon) {
        state.addLedgerEntry(
          category: 'prize',
          description: 'Победа в ${comp.name}',
          amountEur: comp.finalPrizeEur,
          date: date,
        );
        BoardEngine.adjustConfidence(
          state,
          comp.boardBonus,
          reason: 'Победа в ${comp.name}',
          date: date,
        );
        state.coachReputation = (state.coachReputation + comp.reputationBonus).clamp(20, 95);
      } else if (fixture.homeClubId == state.clubId || fixture.awayClubId == state.clubId) {
        state.addLedgerEntry(
          category: 'prize',
          description: '${comp.name}: призовые финалиста',
          amountEur: comp.finalistPrizeEur,
          date: date,
        );
      }
      return;
    }

    final userInvolved = fixture.homeClubId == state.clubId || fixture.awayClubId == state.clubId;
    if (!userInvolved) return;
    final userName = data.clubById(state.clubId)?.name ?? state.clubId;
    final userWon = winnerId == state.clubId;
    var aggregateNote = '';
    final first = firstLegOf(data, fixture);
    final firstResult = first == null ? null : state.results[first.id];
    if (first != null && firstResult != null) {
      final teamX = first.homeClubId;
      final teamY = first.awayClubId;
      final aggX = firstResult.homeScore + result.awayScore;
      final aggY = firstResult.awayScore + result.homeScore;
      final xName = data.clubById(teamX)?.shortName ?? teamX;
      final yName = data.clubById(teamY)?.shortName ?? teamY;
      aggregateNote = ' По сумме двух матчей: $xName $aggX:$aggY $yName.';
    }
    state.addArticle(
      category: 'cup',
      headline: userWon
          ? '${comp.shortName}: $userName проходит дальше'
          : '${comp.shortName}: $userName выбывает',
      body: '$homeName $result.homeScore:${result.awayScore} $awayName.$penaltyNote$aggregateNote',
      date: date,
    );
  }

  // ---------------------------------------------------------------------------
  // Следующие раунды
  // ---------------------------------------------------------------------------

  /// После завершения очередной стадии генерирует следующую:
  /// плей-офф → 1/8 → 1/4 → 1/2 → финал.
  static void ensureNextRounds(GameData data, CareerState state) {
    for (final comp in europeanCompetitions) {
      final seasonFixtures = data
          .fixturesOfLeague(comp.id)
          .where((fixture) => fixture.season == state.season)
          .toList(growable: false);
      if (seasonFixtures.isEmpty) continue;
      final leagueFixtures = seasonFixtures.where((fixture) => fixture.stage == 'league').toList();
      if (leagueFixtures.isEmpty) continue;
      if (leagueFixtures.any((fixture) => !state.results.containsKey(fixture.id))) continue;
      final table = standings(data, state, comp.id);
      if (table.length < 24) continue;
      final planner = _FixturePlanner(
        [for (final list in data.fixturesByLeague.values) ...list],
        minDate: state.date,
      );
      final startYear = _startYear(state.season);

      bool stagePresent(String stage) => seasonFixtures.any((fixture) => fixture.stage == stage);
      List<Fixture> stageFixtures(String stage) =>
          seasonFixtures.where((fixture) => fixture.stage == stage).toList();
      bool stageDone(String stage) {
        final list = stageFixtures(stage);
        return list.isNotEmpty && list.every((fixture) => state.results.containsKey(fixture.id));
      }

      if (!stagePresent('playoff')) {
        _announceLeaguePhaseStatus(data, state, comp, table);
        final seeded = table.sublist(8, 16).map((row) => row.clubId).toList();
        final unseeded = table.sublist(16, 24).map((row) => row.clubId).toList().reversed.toList();
        final ties = <(String, String)>[
          for (var i = 0; i < 8; i++) (seeded[i], unseeded[i]),
        ];
        final next = _generateTwoLegStage(
          comp: comp,
          season: state.season,
          planner: planner,
          ties: ties,
          stage: 'playoff',
          label: 'Плей-офф',
          round1: 9,
          round2: 10,
          baseDate: DateTime(startYear + 1, 2, 10),
        );
        _appendFixtures(data, state, comp, next);
        continue;
      }
      if (!stageDone('playoff')) continue;

      final playoffTies = _tiesFromFixtures(data, state, comp, seasonFixtures, 'playoff');
      final playoffWinners = <String>[];
      for (final tie in playoffTies) {
        final winner = tie.winnerId;
        if (winner != null) playoffWinners.add(winner);
      }
      // Сеяние по еврокубковому коэффициенту: слабейшие по коэффициенту
      // получают в соперники лучшие сеяные команды общего этапа.
      final seededOpponents = EuropeanCoefficientEngine.seedOrder(data, state, playoffWinners).reversed.toList();
      playoffWinners
        ..clear()
        ..addAll(seededOpponents);
      final top8 = EuropeanCoefficientEngine.seedOrder(
        data,
        state,
        table.sublist(0, 8).map((row) => row.clubId),
      );

      if (!stagePresent('r16')) {
        if (playoffWinners.length != 8) continue;
        final opponents = _drawOpponents(
          data,
          comp,
          state,
          top8,
          playoffWinners,
          'r16',
        );
        final ties = <(String, String)>[
          for (var i = 0; i < 8; i++) (top8[i], opponents[i]),
        ];
        final next = _generateTwoLegStage(
          comp: comp,
          season: state.season,
          planner: planner,
          ties: ties,
          stage: 'r16',
          label: '1/8 финала',
          round1: 11,
          round2: 12,
          baseDate: DateTime(startYear + 1, 3, 10),
        );
        _appendFixtures(data, state, comp, next);
        continue;
      }
      if (!stageDone('r16')) continue;

      final r16Winners = _winnersOfStage(data, state, comp, seasonFixtures, 'r16');
      if (!stagePresent('qf')) {
        if (r16Winners.length != 8) continue;
        final ties = _pairWinners(data, r16Winners, comp, state, 'qf');
        final next = _generateTwoLegStage(
          comp: comp,
          season: state.season,
          planner: planner,
          ties: ties,
          stage: 'qf',
          label: '1/4 финала',
          round1: 13,
          round2: 14,
          baseDate: DateTime(startYear + 1, 4, 7),
        );
        _appendFixtures(data, state, comp, next);
        continue;
      }
      if (!stageDone('qf')) continue;

      final qfWinners = _winnersOfStage(data, state, comp, seasonFixtures, 'qf');
      if (!stagePresent('sf')) {
        if (qfWinners.length != 4) continue;
        final ties = _pairWinners(data, qfWinners, comp, state, 'sf');
        final next = _generateTwoLegStage(
          comp: comp,
          season: state.season,
          planner: planner,
          ties: ties,
          stage: 'sf',
          label: '1/2 финала',
          round1: 15,
          round2: 16,
          baseDate: DateTime(startYear + 1, 4, 28),
        );
        _appendFixtures(data, state, comp, next);
        continue;
      }
      if (!stageDone('sf')) continue;

      if (!stagePresent('final')) {
        final finalists = _winnersOfStage(data, state, comp, seasonFixtures, 'sf');
        if (finalists.length != 2) continue;
        final rng = Random(stableHash(
          'euro_final|${comp.id}|${state.season}|${state.careerSeed}',
        ));
        final ordered = List<String>.of(finalists)..shuffle(rng);
        final baseDate = DateTime(startYear + 1, 5, 30)
            .add(Duration(days: comp.tier == 1 ? 0 : 2));
        final date = planner.choose(baseDate, ordered[0], ordered[1]);
        final next = <Fixture>[
          Fixture(
            id: _fixtureId(comp, state.season, 'r17_01'),
            leagueId: comp.id,
            season: state.season,
            round: 17,
            roundLabel: 'Финал',
            date: date,
            time: '21:00',
            homeClubId: ordered[0],
            awayClubId: ordered[1],
            status: 'scheduled',
            homeScore: null,
            awayScore: null,
            stage: 'final',
          ),
        ];
        _appendFixtures(data, state, comp, next);
      }
    }
  }

  static void _announceLeaguePhaseStatus(
    GameData data,
    CareerState state,
    EuropeanCompetition comp,
    List<TableRow> table,
  ) {
    final rank = table.indexWhere((row) => row.clubId == state.clubId);
    if (rank < 0) return;
    final place = rank + 1;
    final user = data.clubById(state.clubId)?.name ?? state.clubId;
    final String title;
    final String body;
    if (place <= 8) {
      title = '${comp.shortName}: $user напрямую вышел в 1/8 финала';
      body = 'Общий этап завершён: $place-е место. Клуб пропускает стыковые матчи.';
      _awardUserPrize(
        state,
        comp.r16PrizeEur,
        '${comp.name}: призовые за прямой выход в 1/8 финала',
        state.date,
      );
    } else if (place <= 24) {
      title = '${comp.shortName}: $user вышел в плей-офф';
      body = 'Общий этап завершён: $place-е место. Клуб сыграет в стыковых матчах.';
      _awardUserPrize(
        state,
        comp.playoffPrizeEur,
        '${comp.name}: призовые за выход в плей-офф',
        state.date,
      );
    } else {
      title = '${comp.shortName}: $user завершил еврокубковый сезон';
      body = 'Общий этап завершён: $place-е место. Клуб не вышел в плей-офф.';
    }
    state.addArticle(
      category: 'cup',
      headline: title,
      body: body,
      date: state.date,
    );
  }

  static List<Fixture> _generateTwoLegStage({
    required EuropeanCompetition comp,
    required String season,
    required _FixturePlanner planner,
    required List<(String, String)> ties,
    required String stage,
    required String label,
    required int round1,
    required int round2,
    required DateTime baseDate,
  }) {
    final fixtures = <Fixture>[];
    final shift = comp.tier == 1 ? 0 : 2;
    final base = baseDate.add(Duration(days: shift));
    var index = 1;
    for (final (seeded, opponent) in ties) {
      final suffix = index.toString().padLeft(2, '0');
      final date1 = planner.choose(base, opponent, seeded);
      fixtures.add(Fixture(
        id: _fixtureId(comp, season, 'r${round1.toString().padLeft(2, '0')}_${suffix}l1'),
        leagueId: comp.id,
        season: season,
        round: round1,
        roundLabel: '$label · 1-й матч',
        date: date1,
        time: '21:00',
        homeClubId: opponent,
        awayClubId: seeded,
        status: 'scheduled',
        homeScore: null,
        awayScore: null,
        stage: stage,
        leg: 1,
      ));
      final base2 = DateTime.parse(date1).add(const Duration(days: 7));
      final date2 = planner.choose(base2, seeded, opponent);
      fixtures.add(Fixture(
        id: _fixtureId(comp, season, 'r${round2.toString().padLeft(2, '0')}_${suffix}l2'),
        leagueId: comp.id,
        season: season,
        round: round2,
        roundLabel: '$label · 2-й матч',
        date: date2,
        time: '21:00',
        homeClubId: seeded,
        awayClubId: opponent,
        status: 'scheduled',
        homeScore: null,
        awayScore: null,
        stage: stage,
        leg: 2,
      ));
      index++;
    }
    return fixtures;
  }

  static void _appendFixtures(
    GameData data,
    CareerState state,
    EuropeanCompetition comp,
    List<Fixture> fixtures,
  ) {
    if (fixtures.isEmpty) return;
    state.fixtures.addAll(fixtures);
    data.appendFixtures(comp.id, fixtures);
    // Жеребьёвка плей-офф еврокубка: новость для клуба пользователя.
    if (state.clubId.isNotEmpty) {
      for (final fixture in fixtures) {
        if (fixture.homeClubId != state.clubId && fixture.awayClubId != state.clubId) continue;
        final opponentId = fixture.homeClubId == state.clubId ? fixture.awayClubId : fixture.homeClubId;
        final opponentName = data.clubById(opponentId)?.name ?? opponentId;
        final isHome = fixture.homeClubId == state.clubId;
        final stageLabel = fixture.roundLabel.isNotEmpty ? fixture.roundLabel : 'плей-офф';
        state.addArticle(
          category: 'cup',
          outletId: 'club',
          headline: '${comp.shortName}: жеребьёвка — ${isHome ? 'дома' : 'в гостях'} с $opponentName',
          lead: '$stageLabel: соперник вашей команды — $opponentName.',
          body: '${comp.name}: в стадии «$stageLabel» ваша команда встретится с $opponentName. '
              'Первый матч запланирован на ${fixture.date}${isHome ? ' дома' : ' на выезде'}.',
          importance: 2,
          relatedClubIds: [state.clubId, opponentId],
          fixtureId: fixture.id,
          date: state.date,
        );
        break;
      }
    }
  }

  static List<_TiePair> _tiesFromFixtures(
    GameData data,
    CareerState state,
    EuropeanCompetition comp,
    List<Fixture> seasonFixtures,
    String stage,
  ) {
    final firstLegs = seasonFixtures
        .where((fixture) => fixture.stage == stage && fixture.leg == 1)
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    final result = <_TiePair>[];
    for (final first in firstLegs) {
      final second = secondLegOf(data, first);
      if (second == null) continue;
      final seeded = first.awayClubId;
      final opponent = first.homeClubId;
      final winner = tieWinner(data, state, second);
      result.add(_TiePair(seeded, opponent, winner));
    }
    return result;
  }

  static List<String> _winnersOfStage(
    GameData data,
    CareerState state,
    EuropeanCompetition comp,
    List<Fixture> seasonFixtures,
    String stage,
  ) {
    final winners = <String>[];
    for (final tie in _tiesFromFixtures(data, state, comp, seasonFixtures, stage)) {
      if (tie.winnerId != null) winners.add(tie.winnerId!);
    }
    return winners;
  }

  static List<String> _drawOpponents(
    GameData data,
    EuropeanCompetition comp,
    CareerState state,
    List<String> seeded,
    List<String> opponents,
    String stageKey,
  ) {
    // Сохраняем порядок сеяния (слабейший соперник — лучшему сеяному),
    // при конфликте стран циклически сдвигаем список соперников.
    var best = List<String>.of(opponents);
    for (var attempt = 0; attempt < 30 && best.isNotEmpty; attempt++) {
      var clashes = 0;
      for (var i = 0; i < seeded.length && i < best.length; i++) {
        final countryA = data.clubById(seeded[i])?.country;
        final countryB = data.clubById(best[i])?.country;
        if (countryA != null && countryA == countryB) clashes++;
      }
      if (clashes == 0) break;
      final shift = (attempt + 1) % best.length;
      best = [
        ...best.skip(shift),
        ...best.take(shift),
      ];
    }
    return best;
  }

  static List<(String, String)> _pairWinners(
    GameData data,
    List<String> winners,
    EuropeanCompetition comp,
    CareerState state,
    String stageKey,
  ) {
    // Сеяные (высокий коэффициент) против несеяных (низкий коэффициент).
    final ordered = EuropeanCoefficientEngine.seedOrder(data, state, winners);
    final half = ordered.length ~/ 2;
    final strong = ordered.take(half).toList();
    final weak = ordered.skip(half).toList().reversed.toList();
    final ties = <(String, String)>[];
    for (var i = 0; i < strong.length && i < weak.length; i++) {
      ties.add((strong[i], weak[i]));
    }
    return ties;
  }
}

class _LeagueEdge {
  const _LeagueEdge(this.a, this.b, this.round);

  final String a;
  final String b;
  final int round;
}

class _TiePair {
  const _TiePair(this.seeded, this.opponent, this.winnerId);

  final String seeded;
  final String opponent;
  final String? winnerId;
}

/// Планировщик дат: не ставит матчи клуба на день, когда у него уже есть игра,
/// и по возможности избегает соседних дней.
class _FixturePlanner {
  _FixturePlanner(Iterable<Fixture> fixtures, {DateTime? minDate}) {
    if (minDate != null) {
      _notBefore = DateTime(minDate.year, minDate.month, minDate.day)
          .add(const Duration(days: 1));
    }
    for (final fixture in fixtures) {
      _book(fixture.homeClubId, fixture.date);
      _book(fixture.awayClubId, fixture.date);
    }
  }

  final Map<String, Set<String>> _busy = {};
  DateTime? _notBefore;

  bool _allowed(DateTime date) {
    final limit = _notBefore;
    if (limit == null) return true;
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(limit);
  }

  void _book(String clubId, String iso) {
    _busy.putIfAbsent(clubId, () => <String>{}).add(iso);
  }

  bool _isBusy(String clubId, String iso) => _busy[clubId]?.contains(iso) ?? false;

  bool _hasNear(String clubId, DateTime date) {
    final dates = _busy[clubId];
    if (dates == null) return false;
    final target = DateTime(date.year, date.month, date.day);
    for (final iso in dates) {
      final parsed = DateTime.tryParse(iso);
      if (parsed == null) continue;
      final other = DateTime(parsed.year, parsed.month, parsed.day);
      if (target.difference(other).inDays.abs() <= 1) return true;
    }
    return false;
  }

  String choose(DateTime base, String home, String away) {
    String? fallback;
    for (var offset = 0; offset <= 12; offset++) {
      final candidates = offset == 0 ? [0] : [offset, -offset];
      for (final shift in candidates) {
        final date = base.add(Duration(days: shift));
        if (!_allowed(date)) continue;
        final iso = EuropeanCupEngine._iso(date);
        if (_isBusy(home, iso) || _isBusy(away, iso)) continue;
        fallback ??= iso;
        if (!_hasNear(home, date) && !_hasNear(away, date)) {
          _book(home, iso);
          _book(away, iso);
          return iso;
        }
      }
    }
    if (fallback != null) {
      _book(home, fallback);
      _book(away, fallback);
      return fallback;
    }
    // Крайний случай: ищем любой свободный день в окне ±45 дней.
    for (var offset = 13; offset <= 120; offset++) {
      for (final shift in [offset, -offset]) {
        final date = base.add(Duration(days: shift));
        if (!_allowed(date)) continue;
        final iso = EuropeanCupEngine._iso(date);
        if (_isBusy(home, iso) || _isBusy(away, iso)) continue;
        _book(home, iso);
        _book(away, iso);
        return iso;
      }
    }
    final iso = EuropeanCupEngine._iso(
      _notBefore != null && base.isBefore(_notBefore!) ? _notBefore! : base,
    );
    _book(home, iso);
    _book(away, iso);
    return iso;
  }
}
