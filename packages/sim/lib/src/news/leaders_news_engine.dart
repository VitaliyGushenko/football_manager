import 'dart:math';

import '../engine/statistics_engine.dart';
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/news_models.dart';
import 'news_outlets.dart';

/// Новости о гонке бомбардиров и ассистентов лиги пользователя: каждые 5 туров
/// выходит материал с лидерами по голам и передачам.
class LeadersNewsEngine {
  const LeadersNewsEngine._();

  static List<NewsArticle> processDay(
    GameData data,
    CareerState state, {
    required DateTime date,
  }) {
    if (state.clubId.isEmpty) return const [];
    final club = data.clubById(state.clubId);
    if (club == null) return const [];
    final league = data.leagueById(club.leagueId);
    if (league == null || league.clubIds.isEmpty) return const [];

    final fixtures = data.fixturesOfLeague(league.id).where((fixture) => fixture.season == state.season).toList();
    final played = fixtures.where((fixture) => state.results.containsKey(fixture.id)).length;
    final matchesPerRound = league.clubIds.length ~/ 2;
    if (matchesPerRound <= 0) return const [];
    final step = matchesPerRound * 5;
    if (played == 0 || played % step != 0) return const [];
    final round = played ~/ matchesPerRound;
    final storyId = 'story:leaders:${league.id}:${state.season}:$round';
    final existing = <String>{
      for (final article in state.newsFeed)
        if (article.storyId.isNotEmpty) article.storyId,
      ...state.mediaMemory.recentStoryIds,
    };
    if (existing.contains(storyId)) return const [];

    final scorers = StatisticsEngine.topScorers(data, state, competitionId: league.id, limit: 3);
    if (scorers.isEmpty) return const [];
    final assists = StatisticsEngine.topAssists(data, state, competitionId: league.id, limit: 3);
    final top = scorers.first;
    final topPlayer = data.playerById(top.playerId);
    if (topPlayer == null) return const [];
    final topClub = top.clubId == null ? null : data.clubById(top.clubId!);

    final rng = Random(stableHash('leaders_news|${league.id}|${state.season}|$round|${state.careerSeed}'));
    final outlet = NewsOutlets.resolve(
      ['football_herald', 'tactical_board', 'tribuna', 'world_football'][rng.nextInt(4)],
    );
    final author = outlet.authors.isEmpty ? '' : outlet.authors[rng.nextInt(outlet.authors.length)];
    final headlines = [
      'Гонка бомбардиров ${league.shortName}: ${top.name} — ${top.goals}',
      '${top.name} возглавляет гонку снайперов ${league.shortName}',
      'Бомбардирская гонка ${league.shortName}: лидер — ${top.name} (${top.goals})',
    ];
    final scorersLine = [
      for (var i = 0; i < scorers.length; i++)
        '${i + 1}. ${scorers[i].name} (${_clubShort(data, scorers[i].clubId)}) — '
            '${scorers[i].goals} ${_goalsWord(scorers[i].goals)}',
    ].join('; ');
    final assistsLine = assists.isEmpty
        ? ''
        : '\n\nЛучшие ассистенты: ${[
            for (var i = 0; i < assists.length; i++)
              '${i + 1}. ${assists[i].name} (${_clubShort(data, assists[i].clubId)}) — ${assists[i].assists}',
          ].join('; ')}.';
    final body = 'После $round ${_roundsWord(round)} ${league.name} лидирует в гонке бомбардиров: '
        '${top.name} (${topClub?.name ?? '—'}) — ${top.goals} ${_goalsWord(top.goals)} в ${top.appearances} матчах.\n\n'
        'Тройка лучших: $scorersLine.$assistsLine';

    state.mediaMemory.rememberStory(storyId);
    final article = state.addArticle(
      category: 'leaders',
      headline: headlines[rng.nextInt(headlines.length)],
      lead: '${top.name} — лучший снайпер ${league.shortName} после $round ${_roundsWord(round)}.',
      body: body,
      outletId: outlet.id,
      authorName: author,
      storyId: storyId,
      tone: 'neutral',
      importance: 2,
      relatedClubIds: [if (top.clubId != null) top.clubId!],
      relatedPlayerIds: [top.playerId],
      competitionId: league.id,
      date: date,
    );
    return [article];
  }

  static String _clubShort(GameData data, String? clubId) {
    if (clubId == null) return 'Свободный агент';
    return data.clubById(clubId)?.shortName ?? '—';
  }

  static String _goalsWord(int value) {
    final mod10 = value % 10;
    final mod100 = value % 100;
    if (mod10 == 1 && mod100 != 11) return 'гол';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'гола';
    return 'голов';
  }

  static String _roundsWord(int value) {
    final mod10 = value % 10;
    final mod100 = value % 100;
    if (mod10 == 1 && mod100 != 11) return 'тура';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'туров';
    return 'туров';
  }
}
