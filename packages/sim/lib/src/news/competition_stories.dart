import 'dart:math';

import '../engine/league_table.dart';
import '../models/career_state.dart';
import '../models/club.dart';
import '../models/cup_competition.dart';
import '../models/european_competition.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/league.dart';
import '../models/news_models.dart';
import 'news_competition_text_bank.dart';
import 'news_outlets.dart';
import 'world_snapshot.dart';

/// Прогнозы и рейтинг сил клубов для изданий. Детерминированы от сида
/// карьеры, сезона и турнира: разные издания по-разному взвешивают
/// репутацию, состав и бюджет, поэтому их фавориты могут не совпадать.
class SeasonForecast {
  const SeasonForecast._();

  static double _budgetScaled(Club club) {
    if (club.transferBudgetEur <= 0) return 2.0;
    final value = (log(club.transferBudgetEur) / ln10).clamp(6.0, 9.0);
    return (value - 6.0) * 4.0;
  }

  static _ForecastWeights _weights(String outletId) {
    switch (outletId) {
      case 'tactical_board':
        return const _ForecastWeights(rep: 0.35, squad: 0.55, budget: 0.10, noise: 0.7);
      case 'transfer_radar':
        return const _ForecastWeights(rep: 0.30, squad: 0.35, budget: 0.35, noise: 1.2);
      case 'tribuna':
        return const _ForecastWeights(rep: 0.60, squad: 0.35, budget: 0.05, noise: 2.2);
      case 'zheltaya_kartochka':
        return const _ForecastWeights(rep: 0.45, squad: 0.50, budget: 0.05, noise: 4.0);
      case 'fan_voice':
        return const _ForecastWeights(rep: 0.50, squad: 0.40, budget: 0.10, noise: 4.5);
      case 'world_football':
        return const _ForecastWeights(rep: 0.65, squad: 0.35, budget: 0.00, noise: 1.5);
      case 'regional_courier':
        return const _ForecastWeights(rep: 0.50, squad: 0.40, budget: 0.10, noise: 2.0);
      case 'sport_arbiter':
        return const _ForecastWeights(rep: 0.45, squad: 0.45, budget: 0.10, noise: 1.0);
      default:
        return const _ForecastWeights(rep: 0.50, squad: 0.45, budget: 0.05, noise: 0.8);
    }
  }

  static double score(
    Club club,
    CareerState state,
    String competitionId,
    String outletId,
  ) {
    final weights = _weights(outletId);
    final budget = _budgetScaled(club);
    final jitterRng = Random(stableHash(
      'forecast|${state.careerSeed}|${state.season}|$competitionId|$outletId|${club.id}',
    ));
    final jitter = (jitterRng.nextDouble() * 2 - 1) * weights.noise;
    return club.reputation * weights.rep +
        club.squadOverall * weights.squad +
        budget * weights.budget +
        jitter;
  }

  static List<Club> rankedClubs(
    GameData data,
    CareerState state,
    String competitionId,
    Iterable<Club> clubs, {
    String outletId = 'football_herald',
  }) {
    final list = clubs.where((club) => data.clubById(club.id) != null).toList();
    list.sort((a, b) {
      final byScore = score(b, state, competitionId, outletId)
          .compareTo(score(a, state, competitionId, outletId));
      if (byScore != 0) return byScore;
      return a.id.compareTo(b.id);
    });
    return list;
  }

  /// Ожидаемое место каждого клуба лиги (консенсусный прогноз без
  /// выраженной клубной/издательской симпатии).
  static Map<String, int> expectedRanks(GameData data, CareerState state, String leagueId) {
    final clubs = data.clubsOfLeague(leagueId);
    final ranked = rankedClubs(data, state, leagueId, clubs);
    final result = <String, int>{};
    for (var i = 0; i < ranked.length; i++) {
      result[ranked[i].id] = i + 1;
    }
    return result;
  }

  /// Участники турнира в текущем сезоне: по календарю, а если его ещё нет —
  /// по составу лиги/кубка.
  static List<Club> participants(GameData data, CareerState state, String competitionId) {
    final ids = <String>{};
    for (final fixture in data.fixturesOfLeague(competitionId)) {
      if (fixture.season != state.season) continue;
      ids.add(fixture.homeClubId);
      ids.add(fixture.awayClubId);
    }
    if (ids.isNotEmpty) {
      return [
        for (final id in ids)
          if (data.clubById(id) != null) data.clubById(id)!,
      ];
    }
    final league = data.leagueById(competitionId);
    if (league != null) return data.clubsOfLeague(league.id);
    final cup = cupCompetitionById(competitionId);
    if (cup != null) {
      for (final leagueId in cup.leagueIds) {
        for (final club in data.clubsOfLeague(leagueId)) {
          ids.add(club.id);
        }
      }
      return [
        for (final id in ids)
          if (data.clubById(id) != null) data.clubById(id)!,
      ];
    }
    final euro = europeanCompetitionById(competitionId);
    if (euro != null) {
      final ranked = [...data.clubs]..sort((a, b) => b.reputation.compareTo(a.reputation));
      return ranked.take(europeanLeaguePhaseSize).toList();
    }
    return const [];
  }
}

class _ForecastWeights {
  const _ForecastWeights({
    required this.rep,
    required this.squad,
    required this.budget,
    required this.noise,
  });

  final double rep;
  final double squad;
  final double budget;
  final double noise;
}

/// Сюжеты соревнований: предсезонные прогнозы, чемпионская гонка,
/// овер/андерперформеры, борьба за выживание, фавориты кубков и итоги сезона.
class CompetitionStoryEngine {
  const CompetitionStoryEngine._();

  static List<NewsArticle> processDay(
    GameData data,
    CareerState state, {
    required DateTime date,
    required Set<String> existingStories,
    WorldSnapshot? snapshot,
    List<Fixture> todayFixtures = const [],
    int maxStories = 3,
  }) {
    final generated = <NewsArticle>[];
    final previews = _processPreviews(data, state, date, existingStories);
    generated.addAll(previews);

    final reviews = _processSeasonReviews(
      data,
      state,
      date,
      existingStories,
      snapshot,
    );
    if (reviews.isNotEmpty) {
      generated.addAll(reviews);
      return generated;
    }

    if (snapshot == null) return generated;

    final candidates = <_Candidate>[];
    _collectTitleRaces(data, state, snapshot, existingStories, candidates);
    _collectOverUnder(data, state, snapshot, existingStories, candidates);
    _collectRelegation(data, state, snapshot, existingStories, candidates);
    if (todayFixtures.isNotEmpty) {
      _collectCupFavorites(data, state, snapshot, todayFixtures, existingStories, candidates);
    }
    if (candidates.isEmpty) return generated;

    candidates.sort((a, b) {
      final byPriority = b.priority.compareTo(a.priority);
      if (byPriority != 0) return byPriority;
      return a.storyId.compareTo(b.storyId);
    });
    final selected = candidates.take(maxStories).toList();
    // Генерируем в обратном порядке приоритета: самые важные материалы
    // оказываются последними добавленными и потому выше в ленте.
    for (final candidate in selected.reversed) {
      if (!existingStories.add(candidate.storyId)) continue;
      generated.addAll(candidate.build());
    }
    return generated;
  }

  // ---------------------------------------------------------------------------
  // Предсезонные прогнозы и фавориты
  // ---------------------------------------------------------------------------

  static List<NewsArticle> _processPreviews(
    GameData data,
    CareerState state,
    DateTime date,
    Set<String> existingStories,
  ) {
    if (date.month != 7 || date.day < 2 || date.day > 15) return const [];
    final competitions = _orderedCompetitions(data, state);
    if (competitions.isEmpty) return const [];
    final out = <NewsArticle>[];
    for (var i = 0; i < competitions.length; i++) {
      final scheduledDay = 2 + i ~/ 2;
      if (date.day != scheduledDay) continue;
      final competitionId = competitions[i];
      final storyId = 'story:preview:$competitionId:${state.season}';
      if (existingStories.contains(storyId)) continue;
      existingStories.add(storyId);
      final isCup = cupCompetitionById(competitionId) != null ||
          europeanCompetitionById(competitionId) != null;
      out.addAll(_buildPreviewArticles(
        data,
        state,
        date,
        competitionId: competitionId,
        isCup: isCup,
        storyId: storyId,
      ));
    }
    return out;
  }

  static List<String> _orderedCompetitions(GameData data, CareerState state) {
    final ids = <String>[];
    final userClub = data.clubById(state.clubId);
    final userLeagueId = userClub?.leagueId;
    if (userLeagueId != null && data.leagueById(userLeagueId) != null) {
      ids.add(userLeagueId);
    }
    final userCup = userLeagueId == null ? null : cupCompetitionForLeague(userLeagueId);
    if (userCup != null) ids.add(userCup.id);
    if (userClub != null) {
      for (final euro in europeanCompetitions) {
        final participates = data.fixturesOfLeague(euro.id).any(
              (fixture) =>
                  fixture.season == state.season &&
                  (fixture.homeClubId == userClub.id || fixture.awayClubId == userClub.id),
            );
        if (participates) ids.add(euro.id);
      }
    }
    final leagues = [...data.leagues]..sort((a, b) {
        final byTier = a.tier.compareTo(b.tier);
        if (byTier != 0) return byTier;
        return a.id.compareTo(b.id);
      });
    for (final league in leagues) {
      if (!ids.contains(league.id)) ids.add(league.id);
    }
    for (final cup in cupCompetitions) {
      if (!ids.contains(cup.id)) ids.add(cup.id);
    }
    for (final euro in europeanCompetitions) {
      if (!ids.contains(euro.id)) ids.add(euro.id);
    }
    return ids;
  }

  static String _competitionName(GameData data, String competitionId) {
    final league = data.leagueById(competitionId);
    if (league != null) return league.name;
    final cup = cupCompetitionById(competitionId);
    if (cup != null) return cup.name;
    final euro = europeanCompetitionById(competitionId);
    if (euro != null) return euro.name;
    return 'Турнир';
  }

  static List<NewsArticle> _buildPreviewArticles(
    GameData data,
    CareerState state,
    DateTime date, {
    required String competitionId,
    required bool isCup,
    required String storyId,
  }) {
    final clubs = SeasonForecast.participants(data, state, competitionId);
    if (clubs.length < 2) return const [];
    final rng = Random(stableHash(
      'comp|preview|${state.careerSeed}|${state.season}|$competitionId',
    ));
    final primaryOutlet = NewsOutlets.resolve(
      ['football_herald', 'world_football', 'tactical_board'][rng.nextInt(3)],
    );
    final secondaryOutlet = NewsOutlets.resolve(
      ['tribuna', 'zheltaya_kartochka', 'fan_voice', 'transfer_radar'][rng.nextInt(4)],
    );
    final rankedPrimary = SeasonForecast.rankedClubs(
      data,
      state,
      competitionId,
      clubs,
      outletId: primaryOutlet.id,
    );
    final rankedSecondary = SeasonForecast.rankedClubs(
      data,
      state,
      competitionId,
      clubs,
      outletId: secondaryOutlet.id,
    );
    final primaryTop = rankedPrimary[0];
    final secondaryTop = rankedSecondary[0];
    final sameTop = primaryTop.id == secondaryTop.id;
    final secondaryPick = sameTop && rankedSecondary.length > 1 ? rankedSecondary[1] : secondaryTop;
    final topFavorite = primaryTop;
    final competitionName = _competitionName(data, competitionId);
    final userComp = _isUserCompetition(data, state, competitionId);

    final out = <NewsArticle>[];
    out.add(_buildPreviewArticle(
      data,
      state,
      date: date,
      outlet: primaryOutlet,
      rng: rng,
      competitionId: competitionId,
      competitionName: competitionName,
      isCup: isCup,
      storyId: storyId,
      ranked: rankedPrimary,
      favorite: primaryTop,
      topFavorite: topFavorite,
      altAngle: false,
      importance: userComp ? 2 : 1,
    ));
    out.add(_buildPreviewArticle(
      data,
      state,
      date: date,
      outlet: secondaryOutlet,
      rng: rng,
      competitionId: competitionId,
      competitionName: competitionName,
      isCup: isCup,
      storyId: storyId,
      ranked: rankedSecondary,
      favorite: secondaryPick,
      topFavorite: topFavorite,
      altAngle: sameTop,
      importance: userComp ? 2 : 1,
    ));
    return out;
  }

  static NewsArticle _buildPreviewArticle(
    GameData data,
    CareerState state, {
    required DateTime date,
    required NewsOutlet outlet,
    required Random rng,
    required String competitionId,
    required String competitionName,
    required bool isCup,
    required String storyId,
    required List<Club> ranked,
    required Club favorite,
    required Club topFavorite,
    required bool altAngle,
    required int importance,
  }) {
    final slots = _previewSlots(
      data: data,
      state: state,
      competitionId: competitionId,
      competitionName: competitionName,
      outlet: outlet,
      rng: rng,
      ranked: ranked,
      favorite: favorite,
      topFavorite: topFavorite,
    );
    final headlinePool = altAngle
        ? CompetitionTextBank.previewAltHeadlines
        : CompetitionTextBank.previewHeadlines;
    final leadPool = altAngle
        ? CompetitionTextBank.previewAltLeads
        : CompetitionTextBank.previewLeads;
    final openerPool = altAngle
        ? CompetitionTextBank.previewAltOpeners
        : CompetitionTextBank.previewOpeners;
    final branch = altAngle ? 'alt' : 'regular';
    final headline = _fill(
      _pickTemplate(state, rng, 'preview_headline:${outlet.id}:$branch', headlinePool),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'preview_lead:${outlet.id}:$branch', leadPool),
      slots,
    );
    final paragraphs = <String>[
      _fill(_pickTemplate(state, rng, 'preview_opener:${outlet.id}:$branch', openerPool), slots),
      _fill(
        _pickTemplate(state, rng, 'preview_contenders:${outlet.id}', CompetitionTextBank.previewContenders),
        slots,
      ),
      _fill(
        _pickTemplate(state, rng, 'preview_verdict:${outlet.id}:$branch', CompetitionTextBank.previewVerdicts),
        slots,
      ),
    ];
    final tone = outlet.kind == NewsOutletKind.analytical || outlet.kind == NewsOutletKind.broadsheet
        ? 'analytical'
        : (outlet.kind == NewsOutletKind.tabloid
            ? 'hype'
            : (altAngle ? 'dramatic' : 'neutral'));
    return _emit(
      state,
      date: date,
      outlet: outlet,
      rng: rng,
      category: isCup ? 'cup' : 'forecast',
      storyId: storyId,
      headline: headline,
      lead: lead,
      body: paragraphs.join('\n\n'),
      tone: tone,
      importance: importance,
      competitionId: competitionId,
      relatedClubIds: [
        for (final club in ranked.take(4)) club.id,
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Чемпионская гонка
  // ---------------------------------------------------------------------------

  static void _collectTitleRaces(
    GameData data,
    CareerState state,
    WorldSnapshot snapshot,
    Set<String> existingStories,
    List<_Candidate> candidates,
  ) {
    final userLeagueId = data.clubById(state.clubId)?.leagueId;
    for (final league in data.leagues) {
      final table = snapshot.tableFor(league.id);
      if (table.length < 3) continue;
      final leaderRow = table[0];
      final played = leaderRow.played;
      if (played < 5) continue;
      final bucket = played ~/ 5;
      final storyId = 'story:title:${league.id}:${state.season}:$bucket';
      if (existingStories.contains(storyId)) continue;
      final gap = leaderRow.points - table[1].points;
      final isUserLeague = league.id == userLeagueId;
      final priority = isUserLeague ? 103 : (league.tier == 1 ? 52 : 34) + (gap <= 3 ? 4 : 0);
      final fixtures = [...table];
      final clubs = [
        for (final row in fixtures)
          if (data.clubById(row.clubId) != null) data.clubById(row.clubId)!,
      ];
      if (clubs.length < 3) continue;
      candidates.add(_Candidate(
        priority: priority,
        storyId: storyId,
        build: () => _buildTitleRaceArticles(
          data,
          state,
          league,
          fixtures,
          storyId,
          isUserLeague: isUserLeague,
        ),
      ));
    }
  }

  static List<NewsArticle> _buildTitleRaceArticles(
    GameData data,
    CareerState state,
    League league,
    List<TableRow> table,
    String storyId, {
    required bool isUserLeague,
  }) {
    final leaderRow = table[0];
    final secondRow = table[1];
    final thirdRow = table[2];
    final leader = data.clubById(leaderRow.clubId);
    final second = data.clubById(secondRow.clubId);
    final third = data.clubById(thirdRow.clubId);
    if (leader == null || second == null || third == null) return const [];
    final played = leaderRow.played;
    final gap = leaderRow.points - secondRow.points;
    final gapBranch = gap >= 5;
    final slots = <String, String>{
      'leagueName': league.name,
      'leaderClub': _quote(leader.name),
      'secondClub': _quote(second.name),
      'thirdClub': _quote(third.name),
      'leaderPoints': '${leaderRow.points}',
      'secondPoints': '${secondRow.points}',
      'thirdPoints': '${thirdRow.points}',
      'gap': '$gap',
      'played': '$played',
      'leaderForm': _formLine(leaderRow),
      'chasersList': _joinClubs([
        for (final row in table.skip(3).take(3))
          if (data.clubById(row.clubId) != null) data.clubById(row.clubId)!,
      ]),
    };
    final rng = Random(stableHash(
      'comp|title|${state.careerSeed}|${state.season}|${league.id}|${played ~/ 5}',
    ));
    final out = <NewsArticle>[];
    final date = state.date;
    if (isUserLeague) {
      final opinionOutlet = NewsOutlets.resolve(['tribuna', 'fan_voice'][rng.nextInt(2)]);
      final analysisOutlet = NewsOutlets.resolve(['football_herald', 'tactical_board'][rng.nextInt(2)]);
      out.add(_buildTitleRaceArticle(
        data,
        state,
        date: date,
        outlet: opinionOutlet,
        rng: rng,
        league: league,
        storyId: storyId,
        slots: slots,
        gapBranch: gap >= 6,
        importance: 2,
        relatedClubIds: [leader.id, second.id, third.id],
      ));
      out.add(_buildTitleRaceArticle(
        data,
        state,
        date: date,
        outlet: analysisOutlet,
        rng: rng,
        league: league,
        storyId: storyId,
        slots: slots,
        gapBranch: gap >= 4,
        importance: 2,
        relatedClubIds: [leader.id, second.id, third.id],
      ));
    } else {
      final outlet = NewsOutlets.resolve(
        ['football_herald', 'world_football', 'tactical_board', 'tribuna'][rng.nextInt(4)],
      );
      out.add(_buildTitleRaceArticle(
        data,
        state,
        date: date,
        outlet: outlet,
        rng: rng,
        league: league,
        storyId: storyId,
        slots: slots,
        gapBranch: gapBranch,
        importance: league.tier == 1 ? 2 : 1,
        relatedClubIds: [leader.id, second.id, third.id],
      ));
    }
    return out;
  }

  static NewsArticle _buildTitleRaceArticle(
    GameData data,
    CareerState state, {
    required DateTime date,
    required NewsOutlet outlet,
    required Random rng,
    required League league,
    required String storyId,
    required Map<String, String> slots,
    required bool gapBranch,
    required int importance,
    required List<String> relatedClubIds,
  }) {
    final branch = gapBranch ? 'gap' : 'alive';
    final headlinePool = gapBranch
        ? CompetitionTextBank.titleRaceGapHeadlines
        : CompetitionTextBank.titleRaceAliveHeadlines;
    final leadPool = gapBranch
        ? CompetitionTextBank.titleRaceGapLeads
        : CompetitionTextBank.titleRaceAliveLeads;
    final verdictPool = gapBranch
        ? CompetitionTextBank.titleRaceGapVerdicts
        : CompetitionTextBank.titleRaceAliveVerdicts;
    final headline = _fill(
      _pickTemplate(state, rng, 'title_headline:${outlet.id}:$branch', headlinePool),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'title_lead:${outlet.id}:$branch', leadPool),
      slots,
    );
    final body = [
      _fill(
        _pickTemplate(state, rng, 'title_body:${outlet.id}', CompetitionTextBank.titleRaceBody),
        slots,
      ),
      _fill(
        _pickTemplate(state, rng, 'title_verdict:${outlet.id}:$branch', verdictPool),
        slots,
      ),
    ].join('\n\n');
    final tone = outlet.kind == NewsOutletKind.analytical || outlet.kind == NewsOutletKind.broadsheet
        ? 'analytical'
        : (gapBranch ? 'dramatic' : 'positive');
    return _emit(
      state,
      date: date,
      outlet: outlet,
      rng: rng,
      category: 'title_race',
      storyId: storyId,
      headline: headline,
      lead: lead,
      body: body,
      tone: tone,
      importance: importance,
      competitionId: league.id,
      relatedClubIds: relatedClubIds,
    );
  }

  // ---------------------------------------------------------------------------
  // Овер/андерперформеры
  // ---------------------------------------------------------------------------

  static void _collectOverUnder(
    GameData data,
    CareerState state,
    WorldSnapshot snapshot,
    Set<String> existingStories,
    List<_Candidate> candidates,
  ) {
    final userLeagueId = data.clubById(state.clubId)?.leagueId;
    for (final league in data.leagues) {
      final table = snapshot.tableFor(league.id);
      if (table.length < 4) continue;
      final played = table.first.played;
      if (played < 5) continue;
      final bucket = played ~/ 6;
      final expectedRanks = SeasonForecast.expectedRanks(data, state, league.id);
      _OverUnder? bestOver;
      _OverUnder? bestUnder;
      for (var i = 0; i < table.length; i++) {
        final row = table[i];
        final actual = i + 1;
        final expected = expectedRanks[row.clubId] ?? actual;
        final overDiff = expected - actual;
        final underDiff = actual - expected;
        if (expected >= 6 && overDiff >= 5) {
          if (bestOver == null || overDiff > bestOver.diff) {
            bestOver = _OverUnder(row: row, actual: actual, expected: expected, diff: overDiff);
          }
        }
        if (expected <= 8 && underDiff >= 5) {
          if (bestUnder == null || underDiff > bestUnder.diff) {
            bestUnder = _OverUnder(row: row, actual: actual, expected: expected, diff: underDiff);
          }
        }
      }
      for (final entry in [
        if (bestOver != null) ('over', bestOver),
        if (bestUnder != null) ('under', bestUnder),
      ]) {
        final kind = entry.$1;
        final info = entry.$2;
        final club = data.clubById(info.row.clubId);
        if (club == null) continue;
        final storyId = 'story:$kind:${league.id}:${club.id}:${state.season}:$bucket';
        if (existingStories.contains(storyId)) continue;
        final isUserClub = club.id == state.clubId;
        final isUserLeague = league.id == userLeagueId;
        final priority = isUserClub
            ? 120
            : (isUserLeague ? 100 : (league.tier == 1 ? 40 : 28)) + info.diff;
        final snapshotTable = [...table];
        candidates.add(_Candidate(
          priority: priority,
          storyId: storyId,
          build: () => _buildOverUnderArticles(
            data,
            state,
            league,
            club,
            info,
            snapshotTable,
            storyId,
            kind: kind,
            twoAngles: isUserClub || isUserLeague,
          ),
        ));
      }
    }
  }

  static List<NewsArticle> _buildOverUnderArticles(
    GameData data,
    CareerState state,
    League league,
    Club club,
    _OverUnder info,
    List<TableRow> table,
    String storyId, {
    required String kind,
    required bool twoAngles,
  }) {
    final isOver = kind == 'over';
    final row = info.row;
    final played = row.played > 0 ? row.played : table.first.played;
    final slots = <String, String>{
      'club': _quote(club.name),
      'leagueName': league.name,
      'position': '${info.actual}',
      'expectedPosition': '${info.expected}',
      'points': '${row.points}',
      'played': '$played',
      'formSentence': _formSentence(club, row),
      'heroLine': _clubHeroLine(data, state, club),
    };
    final rng = Random(stableHash(
      'comp|$kind|${state.careerSeed}|${state.season}|${league.id}|${club.id}|${played ~/ 6}',
    ));
    final date = state.date;
    final out = <NewsArticle>[];
    String toneFor(NewsOutlet outlet, String branch) {
      if (isOver) {
        if (branch == 'doubt') return 'analytical';
        return outlet.kind == NewsOutletKind.tabloid ? 'hype' : 'positive';
      }
      if (branch == 'calm') return 'analytical';
      return outlet.kind == NewsOutletKind.tabloid ? 'alarm' : 'negative';
    }

    NewsArticle build(NewsOutlet outlet, String branch, {required bool alt}) {
      final headlinePool = isOver
          ? (branch == 'doubt' ? CompetitionTextBank.overDoubtHeadlines : CompetitionTextBank.overPraiseHeadlines)
          : (branch == 'calm' ? CompetitionTextBank.underCalmHeadlines : CompetitionTextBank.underCrisisHeadlines);
      final lead = _fill(
        _pickTemplate(
          state,
          rng,
          'overunder_lead:${outlet.id}:$kind:$branch',
          isOver
              ? (branch == 'doubt' ? CompetitionTextBank.overDoubtOpeners : CompetitionTextBank.overPraiseOpeners)
              : (branch == 'calm' ? CompetitionTextBank.underCalmOpeners : CompetitionTextBank.underCrisisOpeners),
        ),
        slots,
      );
      final headline = _fill(
        _pickTemplate(state, rng, 'overunder_headline:${outlet.id}:$kind:$branch', headlinePool),
        slots,
      );
      final body = [
        _fill(
          _pickTemplate(
            state,
            rng,
            'overunder_body:${outlet.id}:$kind:$branch',
            isOver
                ? (branch == 'doubt' ? CompetitionTextBank.overBodyDoubt : CompetitionTextBank.overBodyPraise)
                : (branch == 'calm' ? CompetitionTextBank.underBodyCalm : CompetitionTextBank.underBodyCrisis),
          ),
          slots,
        ),
        _fill(
          _pickTemplate(
            state,
            rng,
            'overunder_verdict:${outlet.id}:$kind:$branch',
            isOver
                ? (branch == 'doubt' ? CompetitionTextBank.overVerdictsDoubt : CompetitionTextBank.overVerdictsPraise)
                : (branch == 'calm' ? CompetitionTextBank.underVerdictsCalm : CompetitionTextBank.underVerdictsCrisis),
          ),
          slots,
        ),
      ].join('\n\n');
      return _emit(
        state,
        date: date,
        outlet: outlet,
        rng: rng,
        category: isOver ? 'overachiever' : 'underachiever',
        storyId: storyId,
        headline: headline,
        lead: lead,
        body: body,
        tone: toneFor(outlet, branch),
        importance: club.id == state.clubId || league.id == data.clubById(state.clubId)?.leagueId ? 2 : 1,
        competitionId: league.id,
        relatedClubIds: [club.id],
      );
    }

    if (twoAngles) {
      if (isOver) {
        final praiseOutlet = NewsOutlets.resolve(
          ['tribuna', 'fan_voice', 'regional_courier'][rng.nextInt(3)],
        );
        final doubtOutlet = NewsOutlets.resolve(
          ['tactical_board', 'football_herald'][rng.nextInt(2)],
        );
        out.add(build(doubtOutlet, 'doubt', alt: false));
        out.add(build(praiseOutlet, 'praise', alt: false));
      } else {
        final crisisOutlet = NewsOutlets.resolve(
          ['zheltaya_kartochka', 'tribuna'][rng.nextInt(2)],
        );
        final calmOutlet = NewsOutlets.resolve(
          ['football_herald', 'tactical_board'][rng.nextInt(2)],
        );
        out.add(build(calmOutlet, 'calm', alt: false));
        out.add(build(crisisOutlet, 'crisis', alt: false));
      }
    } else {
      final outlet = isOver
          ? NewsOutlets.resolve(
              ['regional_courier', 'tribuna', 'tactical_board', 'football_herald'][rng.nextInt(4)],
            )
          : NewsOutlets.resolve(
              ['football_herald', 'tribuna', 'zheltaya_kartochka', 'tactical_board'][rng.nextInt(4)],
            );
      final branch = isOver
          ? (outlet.kind == NewsOutletKind.analytical || outlet.kind == NewsOutletKind.broadsheet ? 'doubt' : 'praise')
          : (outlet.kind == NewsOutletKind.tabloid || outlet.kind == NewsOutletKind.mass ? 'crisis' : 'calm');
      out.add(build(outlet, branch, alt: false));
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Борьба за выживание
  // ---------------------------------------------------------------------------

  static void _collectRelegation(
    GameData data,
    CareerState state,
    WorldSnapshot snapshot,
    Set<String> existingStories,
    List<_Candidate> candidates,
  ) {
    final userLeagueId = data.clubById(state.clubId)?.leagueId;
    for (final league in data.leagues) {
      final table = snapshot.tableFor(league.id);
      final spots = league.relegationSpots;
      if (spots <= 0 || table.length < spots + 2) continue;
      final played = table.first.played;
      if (played < 6) continue;
      final bucket = played ~/ 6;
      final storyId = 'story:relegation:${league.id}:${state.season}:$bucket';
      if (existingStories.contains(storyId)) continue;
      final isUserLeague = league.id == userLeagueId;
      final priority = isUserLeague ? 98 : (league.tier == 1 ? 36 : 25);
      final snapshotTable = [...table];
      candidates.add(_Candidate(
        priority: priority,
        storyId: storyId,
        build: () => _buildRelegationArticles(data, state, league, snapshotTable, storyId),
      ));
    }
  }

  static List<NewsArticle> _buildRelegationArticles(
    GameData data,
    CareerState state,
    League league,
    List<TableRow> table,
    String storyId,
  ) {
    final spots = league.relegationSpots;
    final safeIndex = table.length - spots - 1;
    if (safeIndex < 0) return const [];
    final safeRow = table[safeIndex];
    final bottomRow = table.last;
    final safeClub = data.clubById(safeRow.clubId);
    final bottomClub = data.clubById(bottomRow.clubId);
    if (safeClub == null || bottomClub == null) return const [];
    final zoneRows = table.sublist(max(0, table.length - spots));
    final candidateClubs = [
      for (final row in zoneRows)
        if (data.clubById(row.clubId) != null) data.clubById(row.clubId)!,
    ];
    final gap = safeRow.points - bottomRow.points;
    final played = bottomRow.played > 0 ? bottomRow.played : table.first.played;
    final slots = <String, String>{
      'leagueName': league.name,
      'candidatesList': _joinClubs(candidateClubs.take(3).toList()),
      'candidatesLine': [
        for (final row in zoneRows)
          '${_quote(data.clubById(row.clubId)?.name ?? row.clubId)} (${row.points} очк.)',
      ].join(', '),
      'bottomClub': _quote(bottomClub.name),
      'safeClub': _quote(safeClub.name),
      'bottomPoints': '${bottomRow.points}',
      'safePoints': '${safeRow.points}',
      'gap': '$gap',
      'played': '$played',
      'formSentence': _formSentence(bottomClub, bottomRow),
    };
    final rng = Random(stableHash(
      'comp|relegation|${state.careerSeed}|${state.season}|${league.id}|${played ~/ 6}',
    ));
    final outlet = NewsOutlets.resolve(
      ['tribuna', 'zheltaya_kartochka', 'football_herald', 'regional_courier'][rng.nextInt(4)],
    );
    final headline = _fill(
      _pickTemplate(state, rng, 'relegation_headline:${outlet.id}', CompetitionTextBank.relegationHeadlines),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'relegation_lead:${outlet.id}', CompetitionTextBank.relegationLeads),
      slots,
    );
    final body = [
      _fill(
        _pickTemplate(state, rng, 'relegation_body:${outlet.id}', CompetitionTextBank.relegationBody),
        slots,
      ),
      _fill(
        _pickTemplate(state, rng, 'relegation_verdict:${outlet.id}', CompetitionTextBank.relegationVerdicts),
        slots,
      ),
    ].join('\n\n');
    final article = _emit(
      state,
      date: state.date,
      outlet: outlet,
      rng: rng,
      category: 'relegation',
      storyId: storyId,
      headline: headline,
      lead: lead,
      body: body,
      tone: outlet.kind == NewsOutletKind.tabloid ? 'alarm' : 'dramatic',
      importance: league.id == data.clubById(state.clubId)?.leagueId ? 2 : 1,
      competitionId: league.id,
      relatedClubIds: [bottomClub.id, safeClub.id, for (final club in candidateClubs) club.id],
    );
    return [article];
  }

  // ---------------------------------------------------------------------------
  // Фавориты кубков и еврокубков по ходу сезона
  // ---------------------------------------------------------------------------

  static void _collectCupFavorites(
    GameData data,
    CareerState state,
    WorldSnapshot snapshot,
    List<Fixture> todayFixtures,
    Set<String> existingStories,
    List<_Candidate> candidates,
  ) {
    final byComp = <String, List<Fixture>>{};
    for (final fixture in todayFixtures) {
      final isCup = cupCompetitionById(fixture.leagueId) != null;
      final isEuro = europeanCompetitionById(fixture.leagueId) != null;
      if (!isCup && !isEuro) continue;
      byComp.putIfAbsent(fixture.leagueId, () => <Fixture>[]).add(fixture);
    }
    for (final entry in byComp.entries) {
      final compId = entry.key;
      final compFixtures = entry.value;
      final maxRound = compFixtures.map((fixture) => fixture.round).reduce(max);
      final roundFixture = compFixtures.firstWhere((fixture) => fixture.round == maxRound);
      final storyId = 'story:cup_fav:$compId:${state.season}:$maxRound:${roundFixture.roundLabel}';
      if (existingStories.contains(storyId)) continue;
      final remainingIds = <String>{};
      for (final fixture in data.fixturesOfLeague(compId)) {
        if (fixture.season != state.season) continue;
        if (state.results.containsKey(fixture.id)) continue;
        remainingIds.add(fixture.homeClubId);
        remainingIds.add(fixture.awayClubId);
      }
      final remaining = [
        for (final id in remainingIds)
          if (data.clubById(id) != null) data.clubById(id)!,
      ];
      // На стадии полуфинала/финала (2–3 команды) формат прогноза с
      // преследователями и тёмной лошадкой неинформативен — пропускаем.
      if (remaining.length < 4) continue;
      final isUserComp = _isUserCompetition(data, state, compId);
      final isEuro = europeanCompetitionById(compId) != null;
      final priority = isUserComp ? 110 : (isEuro ? 62 : 38);
      final roundLabel = roundFixture.roundLabel;
      candidates.add(_Candidate(
        priority: priority,
        storyId: storyId,
        build: () => _buildCupFavoritesArticles(
          data,
          state,
          compId,
          remaining,
          roundLabel,
          storyId,
          isUserComp: isUserComp,
        ),
      ));
    }
  }

  static List<NewsArticle> _buildCupFavoritesArticles(
    GameData data,
    CareerState state,
    String compId,
    List<Club> remaining,
    String roundLabel,
    String storyId, {
    required bool isUserComp,
  }) {
    final competitionName = _competitionName(data, compId);
    final rng = Random(stableHash(
      'comp|cupfav|${state.careerSeed}|${state.season}|$compId|$roundLabel',
    ));
    final primaryOutlet = NewsOutlets.resolve(
      ['football_herald', 'world_football', 'tactical_board'][rng.nextInt(3)],
    );
    final secondaryOutlet = NewsOutlets.resolve(
      ['tribuna', 'zheltaya_kartochka', 'fan_voice', 'transfer_radar'][rng.nextInt(4)],
    );
    final rankedPrimary = SeasonForecast.rankedClubs(
      data,
      state,
      compId,
      remaining,
      outletId: primaryOutlet.id,
    );
    final rankedSecondary = SeasonForecast.rankedClubs(
      data,
      state,
      compId,
      remaining,
      outletId: secondaryOutlet.id,
    );
    final primaryTop = rankedPrimary[0];
    final secondaryTop = rankedSecondary[0];
    final sameTop = primaryTop.id == secondaryTop.id;
    final secondaryPick = sameTop && rankedSecondary.length > 1 ? rankedSecondary[1] : secondaryTop;
    final out = <NewsArticle>[];
    out.add(_buildCupFavoritesArticle(
      data,
      state,
      date: state.date,
      outlet: primaryOutlet,
      rng: rng,
      compId: compId,
      competitionName: competitionName,
      roundLabel: roundLabel,
      storyId: storyId,
      remaining: remaining,
      ranked: rankedPrimary,
      favorite: primaryTop,
      topFavorite: primaryTop,
      altAngle: false,
      importance: isUserComp ? 2 : 1,
    ));
    out.add(_buildCupFavoritesArticle(
      data,
      state,
      date: state.date,
      outlet: secondaryOutlet,
      rng: rng,
      compId: compId,
      competitionName: competitionName,
      roundLabel: roundLabel,
      storyId: storyId,
      remaining: remaining,
      ranked: rankedSecondary,
      favorite: secondaryPick,
      topFavorite: primaryTop,
      altAngle: sameTop,
      importance: isUserComp ? 2 : 1,
    ));
    return out;
  }

  static NewsArticle _buildCupFavoritesArticle(
    GameData data,
    CareerState state, {
    required DateTime date,
    required NewsOutlet outlet,
    required Random rng,
    required String compId,
    required String competitionName,
    required String roundLabel,
    required String storyId,
    required List<Club> remaining,
    required List<Club> ranked,
    required Club favorite,
    required Club topFavorite,
    required bool altAngle,
    required int importance,
  }) {
    final slots = _previewSlots(
      data: data,
      state: state,
      competitionId: compId,
      competitionName: competitionName,
      outlet: outlet,
      rng: rng,
      ranked: ranked,
      favorite: favorite,
      topFavorite: topFavorite,
      altAngle: altAngle,
    );
    final stageLabel = roundLabel;
    slots['stageLabel'] = stageLabel;
    slots['remainingCount'] = '${remaining.length}';
    slots['resultsLine'] = '';
    final headlinePool = altAngle
        ? CompetitionTextBank.cupFavoritesAltHeadlines
        : CompetitionTextBank.cupFavoritesHeadlines;
    final openerPool = altAngle
        ? CompetitionTextBank.cupFavoritesAltOpeners
        : CompetitionTextBank.cupFavoritesOpeners;
    final branch = altAngle ? 'alt' : 'regular';
    final headline = _fill(
      _pickTemplate(state, rng, 'cupfav_headline:${outlet.id}:$branch', headlinePool),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'cupfav_opener:${outlet.id}:$branch', openerPool),
      slots,
    );
    final body = [
      _fill(
        _pickTemplate(state, rng, 'preview_contenders:${outlet.id}', CompetitionTextBank.previewContenders),
        slots,
      ),
      _fill(
        _pickTemplate(state, rng, 'cupfav_verdict:${outlet.id}:$branch', CompetitionTextBank.cupFavoritesVerdicts),
        slots,
      ),
    ].join('\n\n');
    final tone = outlet.kind == NewsOutletKind.analytical || outlet.kind == NewsOutletKind.broadsheet
        ? 'analytical'
        : (outlet.kind == NewsOutletKind.tabloid ? 'hype' : 'dramatic');
    return _emit(
      state,
      date: date,
      outlet: outlet,
      rng: rng,
      category: 'cup',
      storyId: storyId,
      headline: headline,
      lead: lead,
      body: body,
      tone: tone,
      importance: importance,
      competitionId: compId,
      relatedClubIds: [for (final club in ranked.take(4)) club.id],
    );
  }

  // ---------------------------------------------------------------------------
  // Итоги сезона
  // ---------------------------------------------------------------------------

  static List<NewsArticle> _processSeasonReviews(
    GameData data,
    CareerState state,
    DateTime date,
    Set<String> existingStories,
    WorldSnapshot? snapshot,
  ) {
    final userLeagueId = data.clubById(state.clubId)?.leagueId;
    final completed = <League>[];
    for (final league in data.leagues) {
      if (!_leagueCompleted(data, state, league.id)) continue;
      final storyId = 'story:season_review:${league.id}:${state.season}';
      if (existingStories.contains(storyId)) continue;
      completed.add(league);
    }
    if (completed.isEmpty) return const [];
    completed.sort((a, b) {
      if (a.id == userLeagueId) return -1;
      if (b.id == userLeagueId) return 1;
      final byTier = a.tier.compareTo(b.tier);
      if (byTier != 0) return byTier;
      return a.id.compareTo(b.id);
    });
    final world = snapshot ?? WorldSnapshot.build(data, state);
    final out = <NewsArticle>[];
    for (final league in completed.take(4)) {
      final storyId = 'story:season_review:${league.id}:${state.season}';
      if (!existingStories.add(storyId)) continue;
      out.addAll(_buildSeasonReviewArticles(
        data,
        state,
        league,
        world,
        storyId,
        twoAngles: league.id == userLeagueId,
      ));
    }
    return out;
  }

  static bool _leagueCompleted(GameData data, CareerState state, String leagueId) {
    final fixtures = data.fixturesOfLeague(leagueId);
    var hasSeasonFixture = false;
    for (final fixture in fixtures) {
      if (fixture.season != state.season) continue;
      hasSeasonFixture = true;
      if (!state.results.containsKey(fixture.id)) return false;
    }
    return hasSeasonFixture;
  }

  static List<NewsArticle> _buildSeasonReviewArticles(
    GameData data,
    CareerState state,
    League league,
    WorldSnapshot snapshot,
    String storyId, {
    required bool twoAngles,
  }) {
    final table = snapshot.tableFor(league.id);
    if (table.length < 3) return const [];
    final champion = data.clubById(table[0].clubId);
    final runnerUp = data.clubById(table[1].clubId);
    final third = data.clubById(table[2].clubId);
    if (champion == null || runnerUp == null || third == null) return const [];
    final hasRelegation = league.relegationSpots > 0;
    final relegated = hasRelegation
        ? [
            for (final row in table.skip(max(0, table.length - league.relegationSpots)))
              if (data.clubById(row.clubId) != null) data.clubById(row.clubId)!,
          ]
        : const <Club>[];
    final topScorerLine = _leagueTopScorerLine(data, state, league.id);
    final expected = SeasonForecast.expectedRanks(data, state, league.id);
    String overClub = champion.name;
    String underClub = table.last.clubId;
    var bestOver = 0;
    var bestUnder = 0;
    for (var i = 0; i < table.length; i++) {
      final clubId = table[i].clubId;
      final clubName = data.clubById(clubId)?.name ?? clubId;
      final actual = i + 1;
      final expectedPos = expected[clubId] ?? actual;
      final over = expectedPos - actual;
      final under = actual - expectedPos;
      if (over > bestOver) {
        bestOver = over;
        overClub = clubName;
      }
      if (under > bestUnder) {
        bestUnder = under;
        underClub = clubName;
      }
    }
    if (bestOver <= 0) overClub = runnerUp.name;
    if (bestUnder <= 0) underClub = (data.clubById(table.last.clubId)?.name ?? table.last.clubId);
    final relegatedList = relegated.map((club) => _quote(club.name)).join(', ');
    final slots = <String, String>{
      'leagueName': league.name,
      'season': state.season,
      'championClub': _quote(champion.name),
      'runnerUpClub': _quote(runnerUp.name),
      'thirdClub': _quote(third.name),
      'relegatedList': relegatedList.isEmpty ? '—' : relegatedList,
      'topScorerLine': topScorerLine,
      'championPoints': '${table[0].points}',
      'runnerUpPoints': '${table[1].points}',
      'thirdPoints': '${table[2].points}',
      'overClub': _quote(overClub),
      'underClub': _quote(underClub),
      'relegatedSentence': relegatedList.isEmpty
          ? 'Зона вылета осталась без громких сюрпризов.'
          : 'Лигу покидают: $relegatedList.',
    };
    final rng = Random(stableHash(
      'comp|review|${state.careerSeed}|${state.season}|${league.id}',
    ));
    final date = state.date;
    final out = <NewsArticle>[];
    final reportOutlet = NewsOutlets.resolve(
      ['football_herald', 'match_center', 'world_football'][rng.nextInt(3)],
    );
    out.add(_buildSeasonReviewArticle(
      state,
      date: date,
      outlet: reportOutlet,
      rng: rng,
      league: league,
      storyId: storyId,
      slots: slots,
      analytic: false,
      importance: league.tier == 1 ? 2 : 1,
      withRelegation: hasRelegation,
    ));
    if (twoAngles) {
      final analyticsOutlet = NewsOutlets.resolve(
        ['tactical_board', 'tribuna'][rng.nextInt(2)],
      );
      out.add(_buildSeasonReviewArticle(
        state,
        date: date,
        outlet: analyticsOutlet,
        rng: rng,
        league: league,
        storyId: storyId,
        slots: slots,
        analytic: true,
        importance: 2,
        withRelegation: hasRelegation,
      ));
    }
    return out;
  }

  static NewsArticle _buildSeasonReviewArticle(
    CareerState state, {
    required DateTime date,
    required NewsOutlet outlet,
    required Random rng,
    required League league,
    required String storyId,
    required Map<String, String> slots,
    required bool analytic,
    required int importance,
    required bool withRelegation,
  }) {
    final headlinePool = analytic
        ? CompetitionTextBank.seasonReviewAnalyticsHeadlines
        : (withRelegation
            ? CompetitionTextBank.seasonReviewHeadlines
            : CompetitionTextBank.seasonReviewHeadlinesNoRelegation);
    final leadPool = withRelegation
        ? CompetitionTextBank.seasonReviewLeads
        : CompetitionTextBank.seasonReviewLeadsNoRelegation;
    final verdictPool = withRelegation
        ? CompetitionTextBank.seasonReviewVerdicts
        : CompetitionTextBank.seasonReviewVerdictsNoRelegation;
    final branch = analytic ? 'analytics' : 'report';
    final relegationKey = withRelegation ? 'rel' : 'norel';
    final headline = _fill(
      _pickTemplate(state, rng, 'review_headline:${outlet.id}:$branch:$relegationKey', headlinePool),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'review_lead:${outlet.id}:$branch:$relegationKey', leadPool),
      slots,
    );
    final body = [
      _fill(
        _pickTemplate(state, rng, 'review_body:${outlet.id}', CompetitionTextBank.seasonReviewBody),
        slots,
      ),
      _fill(
        _pickTemplate(state, rng, 'review_verdict:${outlet.id}:$branch:$relegationKey', verdictPool),
        slots,
      ),
    ].join('\n\n');
    return _emit(
      state,
      date: date,
      outlet: outlet,
      rng: rng,
      category: 'season_review',
      storyId: storyId,
      headline: headline,
      lead: lead,
      body: body,
      tone: analytic ? 'analytical' : 'neutral',
      importance: importance,
      competitionId: league.id,
    );
  }

  // ---------------------------------------------------------------------------
  // Вспомогательные методы
  // ---------------------------------------------------------------------------

  static Map<String, String> _previewSlots({
    required GameData data,
    required CareerState state,
    required String competitionId,
    required String competitionName,
    required NewsOutlet outlet,
    required Random rng,
    required List<Club> ranked,
    required Club favorite,
    required Club topFavorite,
    bool altAngle = false,
  }) {
    final used = <String>{favorite.id};
    Club nextDistinct() {
      for (final club in ranked) {
        if (!used.contains(club.id)) {
          used.add(club.id);
          return club;
        }
      }
      return ranked.first;
    }

    final rival = nextDistinct();
    final darkHorse = ranked.length > 2 ? _pickDarkHorse(ranked, used) : rival;
    final contenders = <Club>[];
    for (final club in ranked) {
      if (club.id == favorite.id || club.id == rival.id || club.id == darkHorse.id) continue;
      if (used.contains(club.id)) continue;
      contenders.add(club);
      used.add(club.id);
      if (contenders.length >= 3) break;
    }
    final reasonPool = _reasonPool(outlet.id);
    final reason = _pickTemplate(state, rng, 'comp_reason:${outlet.id}', reasonPool);
    final darkReason = _pickTemplate(
      state,
      rng,
      'comp_dark_reason:${outlet.id}',
      _darkHorseReasons,
    );
    return {
      'competitionName': competitionName,
      'favoriteClub': _quote(favorite.name),
      'topFavorite': _quote(topFavorite.name),
      'rivalClub': _quote(rival.name),
      'darkHorseClub': _quote(darkHorse.name),
      'contendersList': _joinClubs(contenders),
      'topFourList': _joinClubs(ranked.take(4).toList()),
      'favoriteFacts': _favoriteFacts(favorite),
      'favoriteReason': 'ставка — на $reason',
      'favoriteReasonSentence': 'Ставка — на $reason.',
      'darkHorseReason': darkReason,
    };
  }

  static String _favoriteFacts(Club club) {
    final traits = <String>[];
    if (club.reputation >= 78) {
      traits.add('репутация одного из грандов');
    } else if (club.reputation >= 68) {
      traits.add('крепкая репутация');
    } else {
      traits.add('боевой характер');
    }
    if (club.squadOverall >= 78) {
      traits.add('глубина состава');
    } else if (club.squadOverall >= 72) {
      traits.add('сбалансированная заявка');
    } else {
      traits.add('сыгранный коллектив');
    }
    if (club.transferBudgetEur >= 15000000) {
      traits.add('широкие финансовые возможности');
    } else if (club.transferBudgetEur >= 5000000) {
      traits.add('возможность усиления');
    } else {
      traits.add('ставка на внутренние резервы');
    }
    return traits.join(', ');
  }

  static Club _pickDarkHorse(List<Club> ranked, Set<String> used) {
    final start = min(2, ranked.length - 1);
    for (var i = start; i < ranked.length; i++) {
      if (!used.contains(ranked[i].id)) {
        used.add(ranked[i].id);
        return ranked[i];
      }
    }
    return ranked.last;
  }

  static List<String> _reasonPool(String outletId) {
    switch (outletId) {
      case 'tactical_board':
        return const [
          'глубину состава и баланс линий',
          'системность игры и качество исполнителей в каждой линии',
          'тактическую гибкость и сыгранность основы',
        ];
      case 'transfer_radar':
        return const [
          'ресурсы на трансферном рынке и свежие усиления',
          'финансовую мощь и возможность закрыть проблемные позиции',
          'глубину заявки и трансферные возможности клуба',
        ];
      case 'tribuna':
        return const [
          'статус, опыт и умение брать своё в ключевых матчах',
          'характер лидера и психологию победителей',
          'традиции и способность выдерживать давление',
        ];
      case 'zheltaya_kartochka':
        return const [
          'звёздные имена и громкую вывеску',
          'харизму лидеров и умение устраивать шоу',
          'звёздный состав и уверенность в раздевалке',
        ];
      case 'fan_voice':
        return const [
          'характер команды и веру болельщиков',
          'сердце команды и поддержку трибун',
          'упорство и умение играть за клуб',
        ];
      case 'world_football':
        return const [
          'международный опыт и репутацию на континентальной арене',
          'опыт больших матчей и статус клуба',
          'узнаваемость и класс исполнителей',
        ];
      case 'regional_courier':
        return const [
          'сыгранность и поддержку домашних трибун',
          'местный характер и умение играть на своём поле',
          'стабильность состава и близость к болельщикам',
        ];
      default:
        return const [
          'сочетание опыта и глубины состава',
          'сбалансированную заявку и стабильность',
          'класс исполнителей и глубину скамейки',
        ];
    }
  }

  static const List<String> _darkHorseReasons = [
    'команда способна навязать борьбу в отдельном матче и уже доказала характер',
    'недооценённый состав может громко заявить о себе на длинной дистанции',
    'у этой команды есть ресурсы, чтобы испортить праздник фаворитам',
    'не стоит удивляться, если именно этот клуб окажется в числе главных открытий',
  ];

  static String _fill(String template, Map<String, String> slots) {
    return template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
      final key = match.group(1)!;
      return slots[key] ?? match.group(0)!;
    });
  }

  static String _pickTemplate(CareerState state, Random rng, String key, List<String> options) {
    if (options.length == 1) {
      state.mediaMemory.rememberTemplate('$key#0');
      return options.first;
    }
    final prefix = '$key#';
    final used = <int>{};
    for (final id in state.mediaMemory.recentTemplateIds) {
      if (!id.startsWith(prefix)) continue;
      final index = int.tryParse(id.substring(prefix.length));
      if (index != null) used.add(index);
    }
    var available = [
      for (var i = 0; i < options.length; i++)
        if (!used.contains(i)) i,
    ];
    if (available.isEmpty) {
      state.mediaMemory.recentTemplateIds.removeWhere((id) => id.startsWith(prefix));
      available = [for (var i = 0; i < options.length; i++) i];
    }
    final index = available[rng.nextInt(available.length)];
    state.mediaMemory.rememberTemplate('$prefix$index');
    return options[index];
  }

  static NewsArticle _emit(
    CareerState state, {
    required DateTime date,
    required NewsOutlet outlet,
    required Random rng,
    required String category,
    required String storyId,
    required String headline,
    required String lead,
    required String body,
    required String tone,
    required int importance,
    List<String> relatedClubIds = const [],
    String? competitionId,
    String? fixtureId,
  }) {
    final author = outlet.authors.isEmpty ? '' : outlet.authors[rng.nextInt(outlet.authors.length)];
    if (storyId.isNotEmpty) state.mediaMemory.rememberStory(storyId);
    return state.addArticle(
      category: category,
      headline: headline,
      lead: lead,
      body: body,
      outletId: outlet.id,
      authorName: author,
      storyId: storyId,
      tone: tone,
      importance: importance,
      relatedClubIds: relatedClubIds,
      competitionId: competitionId,
      fixtureId: fixtureId,
      date: date,
    );
  }

  static String _quote(String name) => '«$name»';

  static String _joinClubs(List<Club> clubs, {int max = 4}) {
    if (clubs.isEmpty) return 'другие клубы';
    final limited = clubs.take(max).toList();
    if (limited.length == 1) return _quote(limited.first.name);
    if (limited.length == 2) {
      return '${_quote(limited[0].name)} и ${_quote(limited[1].name)}';
    }
    final head = limited.take(limited.length - 1).map((club) => _quote(club.name)).join(', ');
    return '$head и ${_quote(limited.last.name)}';
  }

  static String _formLine(TableRow row) {
    if (row.form.isEmpty) return 'нет данных';
    return row.lastFive.map((result) {
      switch (result) {
        case 'W':
          return 'В';
        case 'D':
          return 'Н';
        case 'L':
          return 'П';
        default:
          return '?';
      }
    }).join('–');
  }

  static String _formSentence(Club club, TableRow row) {
    return 'Форма ${_quote(club.name)} в последних турах: ${_formLine(row)}.';
  }

  static String _clubHeroLine(GameData data, CareerState state, Club club) {
    String? bestName;
    var goals = 0;
    for (final entry in state.players.entries) {
      if (entry.value.clubId != club.id) continue;
      if (entry.value.goals > goals) {
        goals = entry.value.goals;
        bestName = data.playerById(entry.key)?.shortName;
      }
    }
    if (bestName == null || goals == 0) {
      return 'Командная игра пока важнее индивидуальных достижений.';
    }
    return 'Лучший бомбардир команды — $bestName ($goals ${_goalsWord(goals)}).';
  }

  static String _leagueTopScorerLine(GameData data, CareerState state, String leagueId) {
    final clubIds = {for (final club in data.clubsOfLeague(leagueId)) club.id};
    String? bestName;
    var goals = 0;
    for (final entry in state.players.entries) {
      if (!clubIds.contains(entry.value.clubId)) continue;
      if (entry.value.goals > goals) {
        goals = entry.value.goals;
        bestName = data.playerById(entry.key)?.shortName;
      }
    }
    if (bestName == null || goals == 0) {
      return 'Лучший бомбардир лиги остался без забитых мячей.';
    }
    return 'Лучший бомбардир лиги — $bestName ($goals ${_goalsWord(goals)}).';
  }

  static String _goalsWord(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'гол';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'гола';
    return 'голов';
  }

  static bool _isUserCompetition(GameData data, CareerState state, String competitionId) {
    final userClub = data.clubById(state.clubId);
    if (userClub == null) return false;
    if (userClub.leagueId == competitionId) return true;
    final userCup = cupCompetitionForLeague(userClub.leagueId);
    if (userCup != null && userCup.id == competitionId) return true;
    if (europeanCompetitionById(competitionId) != null) {
      return data.fixturesOfLeague(competitionId).any(
            (fixture) =>
                fixture.season == state.season &&
                (fixture.homeClubId == userClub.id || fixture.awayClubId == userClub.id),
          );
    }
    return false;
  }
}

class _Candidate {
  const _Candidate({
    required this.priority,
    required this.storyId,
    required this.build,
  });

  final int priority;
  final String storyId;
  final List<NewsArticle> Function() build;
}

class _OverUnder {
  const _OverUnder({
    required this.row,
    required this.actual,
    required this.expected,
    required this.diff,
  });

  final TableRow row;
  final int actual;
  final int expected;
  final int diff;
}
