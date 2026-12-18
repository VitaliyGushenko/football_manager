import '../models/career_state.dart';
import '../models/cup_competition.dart';
import '../models/european_competition.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/league.dart';
import 'cup_engine.dart';
import 'league_table.dart';

/// Описание турнира для трофейной комнаты.
class TrophyCompetition {
  const TrophyCompetition({
    required this.id,
    required this.name,
    required this.shortName,
    required this.kind,
  });

  final String id;
  final String name;
  final String shortName;

  /// `league` | `cup` | `euro`
  final String kind;
}

/// Трофеи клубов: реальная база из датасета + победители игровых сезонов.
class TrophyEngine {
  const TrophyEngine._();

  static List<TrophyCompetition> catalog(GameData data) => [
        for (final league in data.leagues)
          TrophyCompetition(
            id: league.id,
            name: league.name,
            shortName: league.shortName,
            kind: 'league',
          ),
        for (final cup in cupCompetitions)
          TrophyCompetition(
            id: cup.id,
            name: cup.name,
            shortName: cup.shortName,
            kind: 'cup',
          ),
        for (final comp in europeanCompetitions)
          TrophyCompetition(
            id: comp.id,
            name: comp.name,
            shortName: comp.shortName,
            kind: 'euro',
          ),
      ];

  static String competitionName(GameData data, String competitionId) {
    final league = data.leagueById(competitionId);
    if (league != null) return league.name;
    final cup = cupCompetitionById(competitionId);
    if (cup != null) return cup.name;
    final euro = europeanCompetitionById(competitionId);
    if (euro != null) return euro.name;
    return competitionId;
  }

  static String trophyAssetPath(String competitionId) =>
      'assets/trophies/${competitionId.replaceAll(':', '_')}.png';

  /// Русский порядковый номер: 1-й, 2-й, 11-й, 22-й...
  static String ordinalRu(int value) => '$value-й';

  static int _total(Map<String, int> counts) =>
      counts.values.fold<int>(0, (sum, value) => sum + value);

  /// Победители завершённых соревнований текущего сезона.
  static Map<String, String> currentSeasonWinners(
    GameData data,
    CareerState state, {
    String? excludeFixtureId,
  }) {
    final winners = <String, String>{};
    for (final league in data.leagues) {
      final fixtures = data
          .fixturesOfLeague(league.id)
          .where((f) => f.season == state.season && f.stage == null)
          .toList(growable: false);
      if (fixtures.isEmpty) continue;
      if (fixtures.any((f) => !state.results.containsKey(f.id))) continue;
      final table = LeagueTable.compute(data, state, league.id);
      if (table.isNotEmpty && table.first.played > 0) {
        winners[league.id] = table.first.clubId;
      }
    }
    for (final cup in cupCompetitions) {
      Fixture? finalFixture;
      for (final fixture in data.fixturesOfLeague(cup.id)) {
        if (fixture.season != state.season) continue;
        if (fixture.id == excludeFixtureId) continue;
        if (fixture.roundLabel == 'Финал') finalFixture = fixture;
      }
      if (finalFixture == null) continue;
      final result = state.results[finalFixture.id];
      if (result == null) continue;
      final winner = CupEngine.winnerOf(finalFixture, result);
      if (winner != null) winners[cup.id] = winner;
    }
    for (final comp in europeanCompetitions) {
      Fixture? finalFixture;
      for (final fixture in data.fixturesOfLeague(comp.id)) {
        if (fixture.season != state.season) continue;
        if (fixture.id == excludeFixtureId) continue;
        if (fixture.stage == 'final') finalFixture = fixture;
      }
      if (finalFixture == null) continue;
      final result = state.results[finalFixture.id];
      if (result == null) continue;
      final winner = CupEngine.winnerOf(finalFixture, result);
      if (winner != null) winners[comp.id] = winner;
    }
    return winners;
  }

  /// Все трофеи клуба: база датасета + архив сезонов + текущий сезон.
  static Map<String, int> clubHonours(
    GameData data,
    CareerState state,
    String clubId, {
    String? excludeFixtureId,
  }) {
    final result = <String, int>{};
    final baseline = data.baselineHonours[clubId];
    if (baseline != null) {
      for (final entry in baseline.entries) {
        if (entry.value > 0) result[entry.key] = entry.value;
      }
    }
    for (final archive in state.seasonHistory) {
      for (final comp in archive.competitions.values) {
        if (comp.winnerClubId != clubId) continue;
        final id = comp.competitionId;
        if (id.isEmpty) continue;
        result[id] = (result[id] ?? 0) + 1;
      }
    }
    final current = currentSeasonWinners(data, state, excludeFixtureId: excludeFixtureId);
    for (final entry in current.entries) {
      if (entry.value != clubId) continue;
      result[entry.key] = (result[entry.key] ?? 0) + 1;
    }
    return result;
  }

  static int clubTotalHonours(GameData data, CareerState state, String clubId) =>
      _total(clubHonours(data, state, clubId));

  /// Турниры, в которых у клуба есть хотя бы один трофей (включая
  /// национальные кубки и победы в текущей карьере). Порядок — как в каталоге:
  /// лиги, национальные кубки, еврокубки.
  static List<TrophyCompetition> clubCatalog(
    GameData data,
    CareerState state,
    String clubId,
  ) {
    if (clubId.isEmpty) return const [];
    final honours = clubHonours(data, state, clubId);
    return [
      for (final competition in catalog(data))
        if ((honours[competition.id] ?? 0) > 0) competition,
    ];
  }

  static List<String> currentSeasonHonours(
    GameData data,
    CareerState state,
    String clubId,
  ) =>
      [
        for (final entry in currentSeasonWinners(data, state).entries)
          if (entry.value == clubId) entry.key,
      ];

  /// Трофеи, выигранные пользователем за карьеру (по архивам и текущему сезону).
  static int coachHonours(GameData data, CareerState state) {
    var count = 0;
    for (final archive in state.seasonHistory) {
      final userClubId = archive.userClubId;
      if (userClubId == null || userClubId.isEmpty) continue;
      for (final comp in archive.competitions.values) {
        if (comp.winnerClubId == userClubId) count++;
      }
    }
    if (state.clubId.isNotEmpty) {
      count += currentSeasonHonours(data, state, state.clubId).length;
    }
    return count;
  }

  /// Новость о победе в финале кубка/еврокубка с порядковым номером трофея.
  static void addFinalWinNews({
    required GameData data,
    required CareerState state,
    required String competitionId,
    required String winnerId,
    required DateTime date,
    String? excludeFixtureId,
  }) {
    final club = data.clubById(winnerId);
    if (club == null) return;
    final previous = clubHonours(data, state, winnerId, excludeFixtureId: excludeFixtureId);
    final competitionCount = (previous[competitionId] ?? 0) + 1;
    final totalCount = _total(previous) + 1;
    final competition = competitionName(data, competitionId);
    state.addArticle(
      category: 'trophy',
      headline: '$competition: ${club.name} — ${ordinalRu(competitionCount)} трофей в истории клуба',
      body: '${club.name} становится победителем турнира «$competition». '
          'Это ${ordinalRu(competitionCount)} титул клуба в этом соревновании и '
          '${ordinalRu(totalCount)} трофей в истории. Трофейная комната пополнилась!',
      date: date,
      competitionId: competitionId,
      relatedClubIds: [winnerId],
    );
  }

  /// Новость о чемпионстве в лиге в конце сезона (после добавления архива).
  static void addLeagueWinNews({
    required GameData data,
    required CareerState state,
    required League league,
    required String winnerId,
    required DateTime date,
  }) {
    final club = data.clubById(winnerId);
    if (club == null) return;
    final honours = clubHonours(data, state, winnerId);
    final competitionCount = honours[league.id] ?? 1;
    final totalCount = _total(honours);
    state.addArticle(
      category: 'trophy',
      headline: '${league.name}: ${club.name} — ${ordinalRu(competitionCount)} титул чемпиона в истории клуба',
      body: '${club.name} завоевал титул в ${league.name}. '
          'Это ${ordinalRu(competitionCount)} чемпионство клуба и ${ordinalRu(totalCount)} трофей в истории. '
          'Трофейная комната пополнилась!',
      date: date,
      competitionId: league.id,
      relatedClubIds: [winnerId],
    );
  }

  static int _archivedWinnerCount(
    CareerState state,
    String clubId,
    String competitionId,
  ) {
    var count = 0;
    for (final archive in state.seasonHistory) {
      final comp = archive.competition(competitionId);
      if (comp?.winnerClubId == clubId) count++;
    }
    return count;
  }

  /// Количество трофеев клуба в конкретном турнире без текущего сезона —
  /// используется для проверки истории архива.
  static int historicalCompetitionCount(
    GameData data,
    CareerState state,
    String clubId,
    String competitionId,
  ) {
    final baseline = data.baselineHonours[clubId]?[competitionId] ?? 0;
    return baseline + _archivedWinnerCount(state, clubId, competitionId);
  }
}
