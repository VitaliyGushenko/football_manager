import '../models/career_state.dart';
import '../models/cup_competition.dart';
import '../models/european_competition.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/season_archive.dart';
import 'cup_engine.dart';
import 'european_cup_engine.dart';
import 'league_table.dart';

/// Сборка архива завершённого сезона: таблицы всех лиг, победители кубков и
/// еврокубков, лучшие бомбардиры/ассистенты по турнирам и награды.
class ArchiveEngine {
  const ArchiveEngine._();

  /// Сколько игроков хранить в списках бомбардиров и ассистентов каждого турнира.
  static const int topListSize = 10;

  static SeasonArchive build(
    GameData data,
    CareerState state,
    Map<String, List<TableRow>> tables,
  ) {
    final competitions = <String, ArchivedCompetition>{};

    for (final league in data.leagues) {
      final table = tables[league.id] ?? LeagueTable.compute(data, state, league.id);
      final standings = _archivedStandings(table);
      final championId = standings.isNotEmpty && standings.first.played > 0 ? standings.first.clubId : null;
      competitions[league.id] = ArchivedCompetition(
        competitionId: league.id,
        name: league.name,
        kind: 'league',
        winnerClubId: championId,
        winnerClubName: championId == null ? '' : (data.clubById(championId)?.name ?? ''),
        standings: standings,
        topScorers: _topStats(data, state, league.id, byGoals: true),
        topAssists: _topStats(data, state, league.id, byGoals: false),
      );
    }

    for (final cup in cupCompetitions) {
      final winnerId = _winnerOf(data, state, cup.id, isCup: true);
      competitions[cup.id] = ArchivedCompetition(
        competitionId: cup.id,
        name: cup.name,
        kind: 'cup',
        winnerClubId: winnerId,
        winnerClubName: winnerId == null ? '' : (data.clubById(winnerId)?.name ?? ''),
        topScorers: _topStats(data, state, cup.id, byGoals: true),
        topAssists: _topStats(data, state, cup.id, byGoals: false),
      );
    }

    for (final comp in europeanCompetitions) {
      final winnerId = _winnerOf(data, state, comp.id, isCup: false);
      final standings = _archivedStandings(EuropeanCupEngine.standings(data, state, comp.id));
      competitions[comp.id] = ArchivedCompetition(
        competitionId: comp.id,
        name: comp.name,
        kind: 'euro',
        winnerClubId: winnerId,
        winnerClubName: winnerId == null ? '' : (data.clubById(winnerId)?.name ?? ''),
        standings: standings,
        topScorers: _topStats(data, state, comp.id, byGoals: true),
        topAssists: _topStats(data, state, comp.id, byGoals: false),
      );
    }

    final userClubId = state.clubId.isEmpty ? null : state.clubId;
    final userClub = userClubId == null ? null : data.clubById(userClubId);
    final userLeagueId = userClub?.leagueId;
    int? userFinalPosition;
    if (userLeagueId != null) {
      final table = tables[userLeagueId] ?? LeagueTable.compute(data, state, userLeagueId);
      final index = table.indexWhere((row) => row.clubId == userClubId);
      if (index >= 0) userFinalPosition = index + 1;
    }

    return SeasonArchive(
      season: state.season,
      competitions: Map.unmodifiable(competitions),
      awards: _awards(data, state),
      userClubId: userClubId,
      userClubName: userClub?.name ?? '',
      userLeagueId: userLeagueId,
      userFinalPosition: userFinalPosition,
    );
  }

  static List<ArchivedStanding> _archivedStandings(List<TableRow> table) => [
        for (var i = 0; i < table.length; i++)
          ArchivedStanding(
            clubId: table[i].clubId,
            position: i + 1,
            played: table[i].played,
            won: table[i].won,
            drawn: table[i].drawn,
            lost: table[i].lost,
            goalsFor: table[i].goalsFor,
            goalsAgainst: table[i].goalsAgainst,
            points: table[i].points,
          ),
      ];

  static String? _winnerOf(GameData data, CareerState state, String competitionId, {required bool isCup}) {
    Fixture? finalFixture;
    for (final fixture in data.fixturesOfLeague(competitionId)) {
      if (fixture.season != state.season) continue;
      final isFinal = isCup ? fixture.roundLabel == 'Финал' : (fixture.stage == 'final' || fixture.roundLabel == 'Финал');
      if (isFinal) finalFixture = fixture;
    }
    if (finalFixture == null) return null;
    final result = state.results[finalFixture.id];
    if (result == null) return null;
    return CupEngine.winnerOf(finalFixture, result);
  }

  static List<ArchivedPlayerStat> _topStats(
    GameData data,
    CareerState state,
    String competitionId, {
    required bool byGoals,
  }) {
    final rows = <ArchivedPlayerStat>[];
    final minutes = <String, int>{};
    for (final entry in state.players.entries) {
      final line = entry.value.competitionStats[competitionId];
      if (line == null) continue;
      if (line.appearances == 0 && line.goals == 0 && line.assists == 0) continue;
      if (byGoals ? line.goals <= 0 : line.assists <= 0) continue;
      final player = data.playerById(entry.key);
      minutes[entry.key] = line.minutes;
      rows.add(ArchivedPlayerStat(
        playerId: entry.key,
        playerName: player?.shortName ?? entry.key,
        clubId: entry.value.clubId,
        goals: line.goals,
        assists: line.assists,
        appearances: line.appearances,
        averageRating: line.averageRating,
      ));
    }
    rows.sort((a, b) {
      final primaryA = byGoals ? a.goals : a.assists;
      final primaryB = byGoals ? b.goals : b.assists;
      final byPrimary = primaryB.compareTo(primaryA);
      if (byPrimary != 0) return byPrimary;
      final secondaryA = byGoals ? a.assists : a.goals;
      final secondaryB = byGoals ? b.assists : b.goals;
      final bySecondary = secondaryB.compareTo(secondaryA);
      if (bySecondary != 0) return bySecondary;
      final byMinutes = (minutes[a.playerId] ?? 0).compareTo(minutes[b.playerId] ?? 0);
      if (byMinutes != 0) return byMinutes;
      final byName = a.playerName.compareTo(b.playerName);
      if (byName != 0) return byName;
      return a.playerId.compareTo(b.playerId);
    });
    return List.unmodifiable(rows.take(topListSize));
  }

  static SeasonAwards _awards(GameData data, CareerState state) {
    String? bestId;
    String bestName = '';
    String? bestClub;
    double bestRating = 0;
    String? youngId;
    String youngName = '';
    String? youngClub;
    double youngRating = 0;
    String? scorerId;
    String scorerName = '';
    String? scorerClub;
    int scorerGoals = 0;

    bool betterBest(double rating, int contributions, int apps, String id) {
      if (bestId == null) return true;
      if (rating != bestRating) return rating > bestRating;
      final current = state.players[bestId];
      final currentContrib = current == null ? 0 : current.goals * 2 + current.assists;
      if (contributions != currentContrib) return contributions > currentContrib;
      final currentApps = current?.appearances ?? 0;
      if (apps != currentApps) return apps < currentApps;
      return id.compareTo(bestId!) < 0;
    }

    bool betterYoung(double rating, int contributions, int apps, String id) {
      if (youngId == null) return true;
      if (rating != youngRating) return rating > youngRating;
      final current = state.players[youngId];
      final currentContrib = current == null ? 0 : current.goals * 2 + current.assists;
      if (contributions != currentContrib) return contributions > currentContrib;
      final currentApps = current?.appearances ?? 0;
      if (apps != currentApps) return apps < currentApps;
      return id.compareTo(youngId!) < 0;
    }

    bool betterScorer(int goals, int assists, int apps, String id) {
      if (scorerId == null) return true;
      if (goals != scorerGoals) return goals > scorerGoals;
      final current = state.players[scorerId];
      final currentAssists = current?.assists ?? 0;
      if (assists != currentAssists) return assists > currentAssists;
      final currentApps = current?.appearances ?? 0;
      if (apps != currentApps) return apps < currentApps;
      return id.compareTo(scorerId!) < 0;
    }

    for (final entry in state.players.entries) {
      final player = data.playerById(entry.key);
      if (player == null) continue;
      final ps = entry.value;
      final rating = ps.averageRating;
      final apps = ps.appearances;
      final contributions = ps.goals * 2 + ps.assists;
      if (apps >= 10 && rating > 0 && betterBest(rating, contributions, apps, entry.key)) {
        bestId = entry.key;
        bestName = player.shortName;
        bestClub = ps.clubId;
        bestRating = rating;
      }
      if (player.age <= 21 && apps >= 8 && rating > 0 && betterYoung(rating, contributions, apps, entry.key)) {
        youngId = entry.key;
        youngName = player.shortName;
        youngClub = ps.clubId;
        youngRating = rating;
      }
      if (ps.goals > 0 && betterScorer(ps.goals, ps.assists, apps, entry.key)) {
        scorerId = entry.key;
        scorerName = player.shortName;
        scorerClub = ps.clubId;
        scorerGoals = ps.goals;
      }
    }

    return SeasonAwards(
      playerOfSeasonId: bestId,
      playerOfSeasonName: bestName,
      playerOfSeasonClubId: bestClub,
      playerOfSeasonRating: bestRating,
      topScorerId: scorerId,
      topScorerName: scorerName,
      topScorerClubId: scorerClub,
      topScorerGoals: scorerGoals,
      youngPlayerId: youngId,
      youngPlayerName: youngName,
      youngPlayerClubId: youngClub,
      youngPlayerRating: youngRating,
    );
  }
}
