import 'dart:math';

import '../models/career_state.dart';
import '../models/club.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import 'league_table.dart';

/// Молодёжная лига: детерминированные матчи дублирующих составов клубов
/// лиги пользователя. Таблица не хранится в сейве, а пересчитывается от
/// даты сезона, поэтому всегда согласована с текущим днём карьеры.
class YouthLeagueEngine {
  const YouthLeagueEngine._();

  static const int _seasonStartMonth = 7;
  static const int _seasonStartDay = 1;

  /// Число сыгранных туров молодёжной лиги к дате карьеры.
  static int roundsPlayed(CareerState state, int clubCount) {
    final startYear = int.tryParse(state.season.split('/').first) ?? state.date.year;
    final seasonStart = DateTime(startYear, _seasonStartMonth, _seasonStartDay);
    final days = state.date.difference(seasonStart).inDays;
    if (days <= 0) return 0;
    // Первый месяц — предсезонная подготовка, затем один тур в неделю.
    final weeks = (days - 28) ~/ 7 + 1;
    if (weeks <= 0) return 0;
    final maxRounds = clubCount <= 1 ? 0 : (clubCount - 1) * 2;
    return weeks.clamp(0, maxRounds);
  }

  static double _strength(GameData data, CareerState state, Club club) {
    var total = 0.0;
    var count = 0;
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != club.id) continue;
      final player = data.playerById(entry.key);
      if (player == null) continue;
      if (!ps.isYouth && player.age > 20) continue;
      total += player.overall;
      count++;
    }
    if (count == 0) return (club.reputation * 0.55).clamp(30.0, 78.0);
    final average = total / count;
    return (average * 0.85 + club.reputation * 0.15).clamp(30.0, 90.0);
  }

  /// Турнирная таблица молодёжной лиги лиги пользователя.
  static List<TableRow> table(GameData data, CareerState state) {
    final club = data.clubById(state.clubId);
    final league = club == null ? null : data.leagueById(club.leagueId);
    if (league == null || league.clubIds.length < 2) return const [];
    final clubs = <String>[
      for (final id in league.clubIds)
        if (data.clubById(id) != null) id,
    ];
    if (clubs.length < 2) return const [];
    final rows = <String, TableRow>{
      for (final id in clubs) id: TableRow(clubId: id),
    };
    final strengths = <String, double>{
      for (final id in clubs) id: _strength(data, state, data.clubById(id)!),
    };
    final schedule = _schedule(clubs);
    final playedRounds = roundsPlayed(state, clubs.length);
    for (var round = 0; round < playedRounds && round < schedule.length; round++) {
      for (final (homeId, awayId) in schedule[round]) {
        final home = rows[homeId]!;
        final away = rows[awayId]!;
        final rng = Random(stableHash(
          'youth_league|${state.season}|$round|$homeId|$awayId|${state.careerSeed}',
        ));
        final homeLambda = (1.15 + (strengths[homeId]! - strengths[awayId]!) / 28 + 0.25).clamp(0.2, 4.5);
        final awayLambda = (1.05 + (strengths[awayId]! - strengths[homeId]!) / 28).clamp(0.2, 4.5);
        final homeGoals = _poisson(rng, homeLambda);
        final awayGoals = _poisson(rng, awayLambda);
        home.played++;
        away.played++;
        home.goalsFor += homeGoals;
        home.goalsAgainst += awayGoals;
        away.goalsFor += awayGoals;
        away.goalsAgainst += homeGoals;
        if (homeGoals > awayGoals) {
          home.won++;
          home.points += 3;
          away.lost++;
          home.form.add('W');
          away.form.add('L');
        } else if (homeGoals < awayGoals) {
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

  /// Круговой календарь (два круга) методом «карусели».
  static List<List<(String, String)>> _schedule(List<String> clubs) {
    final teams = List<String>.of(clubs);
    if (teams.length.isOdd) teams.add('');
    final n = teams.length;
    final rounds = <List<(String, String)>>[];
    var current = List<String>.of(teams);
    for (var round = 0; round < n - 1; round++) {
      final pairs = <(String, String)>[];
      for (var i = 0; i < n ~/ 2; i++) {
        final a = current[i];
        final b = current[n - 1 - i];
        if (a.isEmpty || b.isEmpty) continue;
        pairs.add((round.isEven || i > 0) ? (a, b) : (b, a));
      }
      rounds.add(pairs);
      current = [current.first, current.last, ...current.sublist(1, n - 1)];
    }
    // Второй круг с зеркальными парами.
    final second = <List<(String, String)>>[
      for (final pairs in rounds)
        [for (final (home, away) in pairs) (away, home)],
    ];
    return [...rounds, ...second];
  }

  static int _poisson(Random rng, double lambda) {
    final limit = exp(-lambda);
    var k = 0;
    var p = 1.0;
    do {
      k++;
      p *= rng.nextDouble();
    } while (p > limit && k < 10);
    return (k - 1).clamp(0, 8);
  }
}
