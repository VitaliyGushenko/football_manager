import 'package:footballmanager_sim/coach_career_sim.dart';

import '../common/format.dart';

import '../../l10n/arb_consts.dart';
enum CompetitionKind { league, cup, euro }

/// Ссылка на соревнование для браузера мира (лига, национальный кубок или еврокубок).
class CompetitionRef {
  const CompetitionRef({
    required this.id,
    required this.name,
    required this.shortName,
    required this.kind,
    this.country = '',
  });

  final String id;
  final String name;
  final String shortName;
  final CompetitionKind kind;
  final String country;

  String get kindLabel => switch (kind) {
        CompetitionKind.league => ArbStrings.ui_870,
        CompetitionKind.cup => ArbStrings.ui_871,
        CompetitionKind.euro => ArbStrings.ui_872,
      };
}

CompetitionRef? resolveCompetition(GameData data, String competitionId) {
  final league = data.leagueById(competitionId);
  if (league != null) {
    return CompetitionRef(
      id: league.id,
      name: league.name,
      shortName: league.shortName,
      kind: CompetitionKind.league,
      country: countryNameRu(league.country),
    );
  }
  final cup = cupCompetitionById(competitionId);
  if (cup != null) {
    return CompetitionRef(
      id: cup.id,
      name: cup.name,
      shortName: cup.shortName,
      kind: CompetitionKind.cup,
      country: cup.country,
    );
  }
  final euro = europeanCompetitionById(competitionId);
  if (euro != null) {
    return CompetitionRef(
      id: euro.id,
      name: euro.name,
      shortName: euro.shortName,
      kind: CompetitionKind.euro,
      country: ArbStrings.ui_873,
    );
  }
  return null;
}

String competitionShortName(GameData data, String competitionId) {
  return resolveCompetition(data, competitionId)?.shortName ?? competitionId;
}

String competitionFullName(GameData data, String competitionId) {
  return resolveCompetition(data, competitionId)?.name ?? competitionId;
}

List<CompetitionRef> allCompetitionRefs(GameData data) {
  return [
    for (final comp in europeanCompetitions)
      CompetitionRef(id: comp.id, name: comp.name, shortName: comp.shortName, kind: CompetitionKind.euro, country: ArbStrings.ui_873),
    for (final league in data.leagues)
      CompetitionRef(
        id: league.id,
        name: league.name,
        shortName: league.shortName,
        kind: CompetitionKind.league,
        country: countryNameRu(league.country),
      ),
    for (final cup in cupCompetitions)
      CompetitionRef(id: cup.id, name: cup.name, shortName: cup.shortName, kind: CompetitionKind.cup, country: cup.country),
  ];
}

/// Таблица соревнования: для лиги — LeagueTable, для еврокубка — общий этап, для кубка — пусто.
List<TableRow> competitionTable(GameData data, CareerState career, CompetitionRef ref) {
  switch (ref.kind) {
    case CompetitionKind.league:
      return LeagueTable.compute(data, career, ref.id);
    case CompetitionKind.euro:
      return EuropeanCupEngine.standings(data, career, ref.id);
    case CompetitionKind.cup:
      return const [];
  }
}

/// Победитель соревнования, если турнир завершён (в текущем сезоне).
String? competitionWinner(GameData data, CareerState career, CompetitionRef ref) {
  if (ref.kind == CompetitionKind.league) {
    final fixtures = data.fixturesOfLeague(ref.id).where((fixture) => fixture.season == career.season).toList();
    if (fixtures.isEmpty || fixtures.any((fixture) => !career.results.containsKey(fixture.id))) return null;
    final table = LeagueTable.compute(data, career, ref.id);
    return table.isEmpty ? null : table.first.clubId;
  }
  final fixtures = data.fixturesOfLeague(ref.id).where((fixture) => fixture.season == career.season).toList();
  Fixture? finalFixture;
  for (final fixture in fixtures) {
    if (fixture.roundLabel == ArbStrings.ui_156 || fixture.stage == 'final') finalFixture = fixture;
  }
  if (finalFixture == null) return null;
  final result = career.results[finalFixture.id];
  if (result == null) return null;
  return CupEngine.winnerOf(finalFixture, result);
}

String competitionStatusLine(GameData data, CareerState career, CompetitionRef ref) {
  final fixtures = data.fixturesOfLeague(ref.id).where((fixture) => fixture.season == career.season).toList();
  final played = fixtures.where((fixture) => career.results.containsKey(fixture.id)).length;
  final winner = competitionWinner(data, career, ref);
  if (winner != null) {
    return ArbStrings.ui_1190((ref.country), (data.clubById(winner)?.shortName ?? winner));
  }
  if (ref.kind == CompetitionKind.league) {
    final table = LeagueTable.compute(data, career, ref.id);
    if (table.isNotEmpty && table.first.played > 0) {
      final leader = data.clubById(table.first.clubId)?.shortName ?? table.first.clubId;
      return ArbStrings.ui_1191((ref.country), (leader), (table.first.points));
    }
    return ArbStrings.ui_1192((ref.country), (table.length), (played), (fixtures.length));
  }
  return ArbStrings.ui_1193((ref.country), (played), (fixtures.length));
}

/// Турнирная позиция клуба в его лиге (1-based) или null.
int? clubLeaguePosition(GameData data, CareerState career, Club club) {
  final table = LeagueTable.compute(data, career, club.leagueId);
  final index = table.indexWhere((row) => row.clubId == club.id);
  return index < 0 ? null : index + 1;
}

/// Динамическая сила состава клуба: средний overall лучших 11 игроков.
int dynamicSquadOverall(GameData data, CareerState career, String clubId) {
  final players = <Player>[];
  for (final entry in career.players.entries) {
    if (entry.value.clubId != clubId) continue;
    final player = data.playerById(entry.key);
    if (player != null) players.add(player);
  }
  if (players.isEmpty) return data.clubById(clubId)?.squadOverall ?? 0;
  players.sort((a, b) => b.overall.compareTo(a.overall));
  final top = players.take(11).toList();
  return (top.fold<int>(0, (sum, player) => sum + player.overall) / top.length).round();
}

List<Player> clubRoster(GameData data, CareerState career, String clubId) {
  final players = <Player>[];
  for (final entry in career.players.entries) {
    if (entry.value.clubId != clubId) continue;
    final player = data.playerById(entry.key);
    if (player != null) players.add(player);
  }
  players.sort((a, b) {
    final byOverall = b.overall.compareTo(a.overall);
    if (byOverall != 0) return byOverall;
    return a.shortName.compareTo(b.shortName);
  });
  return players;
}

Fixture? fixtureById(GameData data, String fixtureId) {
  for (final fixtures in data.fixturesByLeague.values) {
    for (final fixture in fixtures) {
      if (fixture.id == fixtureId) return fixture;
    }
  }
  return null;
}

List<Fixture> competitionFixtures(GameData data, CareerState career, String competitionId) {
  final fixtures = data
      .fixturesOfLeague(competitionId)
      .where((fixture) => fixture.season == career.season)
      .toList()
    ..sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      final byTime = (a.time ?? '').compareTo(b.time ?? '');
      if (byTime != 0) return byTime;
      final byRound = a.round.compareTo(b.round);
      if (byRound != 0) return byRound;
      return a.id.compareTo(b.id);
    });
  return fixtures;
}

List<Fixture> clubFixtures(GameData data, CareerState career, String clubId) {
  final fixtures = data
      .fixturesOfClub(clubId)
      .where((fixture) => fixture.season == career.season)
      .toList()
    ..sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      final byTime = (a.time ?? '').compareTo(b.time ?? '');
      if (byTime != 0) return byTime;
      return a.id.compareTo(b.id);
    });
  return fixtures;
}
