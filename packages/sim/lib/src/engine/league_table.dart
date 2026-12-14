import '../models/career_state.dart';
import '../models/game_data.dart';

class TableRow {
  TableRow({required this.clubId});

  final String clubId;
  int played = 0;
  int won = 0;
  int drawn = 0;
  int lost = 0;
  int goalsFor = 0;
  int goalsAgainst = 0;
  int points = 0;
  final List<String> form = [];

  int get goalDifference => goalsFor - goalsAgainst;

  List<String> get lastFive {
    if (form.length <= 5) return List.unmodifiable(form);
    return List.unmodifiable(form.sublist(form.length - 5));
  }
}

/// Считает турнирную таблицу лиги по результатам из состояния карьеры.
class LeagueTable {
  const LeagueTable._();

  static List<TableRow> compute(GameData data, CareerState state, String leagueId) {
    final league = data.leagueById(leagueId);
    if (league == null) return const [];

    final rows = <String, TableRow>{
      for (final id in league.clubIds) id: TableRow(clubId: id),
    };

    final fixtures = [...data.fixturesOfLeague(leagueId)]..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        final byTime = (a.time ?? '').compareTo(b.time ?? '');
        if (byTime != 0) return byTime;
        return a.id.compareTo(b.id);
      });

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
}
