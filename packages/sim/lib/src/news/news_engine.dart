import 'dart:math';

import '../match/match_engine.dart';
import '../models/career_state.dart';
import '../models/club.dart';
import '../models/cup_competition.dart';
import '../models/european_competition.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/league.dart';
import '../models/news_models.dart';
import '../models/player.dart';
import 'competition_stories.dart';
import 'leaders_news_engine.dart';
import 'news_outlets.dart';
import 'news_text_bank.dart';
import 'press_news_engine.dart';
import 'transfer_news_engine.dart';
import 'world_snapshot.dart';

/// Результат одного матча игрового дня — вход для генератора новостей.
class MatchDayResult {
  const MatchDayResult({required this.fixture, required this.report});

  final Fixture fixture;
  final MatchReport report;
}

/// Генератор новостей мира: матчевые отчёты, эмоциональные реакции,
/// тактические разборы, фанатский взгляд и обзоры туров от разных изданий.
class NewsEngine {
  const NewsEngine._();

  /// Главная (передовица) для карточки в меню карьеры и верха раздела
  /// новостей: самая свежая заметная публикация, иначе — самая свежая.
  static NewsArticle? frontPageArticle(Iterable<NewsArticle> feed) {
    NewsArticle? best;
    for (final article in feed) {
      if (best == null) {
        best = article;
        continue;
      }
      if (article.importance > best.importance) {
        best = article;
        continue;
      }
      if (article.importance == best.importance &&
          article.tone == 'neutral' &&
          best.tone != 'neutral') {
        best = article;
      }
    }
    return best;
  }

  static List<NewsArticle> processDay(
    GameData data,
    CareerState state, {
    required DateTime date,
    required List<MatchDayResult> matches,
    bool includeRoundReviews = true,
  }) {
    final generated = <NewsArticle>[];
    final prefs = state.newsPreferences;
    // Трансферные новости и гонка бомбардиров добавляются раньше матчевых
    // материалов, чтобы отчёт о матче пользователя оставался первым в ленте.
    generated.addAll(TransferNewsEngine.processDay(data, state, date: date));
    generated.addAll(LeadersNewsEngine.processDay(data, state, date: date));
    final existingStories = <String>{
      for (final article in state.newsFeed)
        if (article.storyId.isNotEmpty) article.storyId,
      ...state.mediaMemory.recentStoryIds,
    };
    // Травмы: заметные повреждения (свои игроки и звёзды) попадают в ленту,
    // а не только в личные входящие тренера.
    generated.addAll(_buildInjuryArticles(
      data: data,
      state: state,
      date: date,
      matches: matches,
      existingStories: existingStories,
    ));
    final snapshot = matches.isEmpty ? null : WorldSnapshot.build(data, state);

    MatchDayResult? userMatch;
    final aiMatches = <MatchDayResult>[];
    for (final result in matches) {
      final isUser = state.clubId.isNotEmpty &&
          (result.fixture.homeClubId == state.clubId || result.fixture.awayClubId == state.clubId);
      if (isUser) {
        userMatch ??= result;
      } else {
        aiMatches.add(result);
      }
    }

    // Сначала заметные матчи ИИ и обзоры туров, затем сюжеты соревнований
    // и в конце — матч пользователя, чтобы его материалы были вверху ленты.
    if (snapshot != null) {
      final notable = <_MatchFacts>[];
      for (final result in aiMatches) {
        final facts = _MatchFacts(
          data: data,
          state: state,
          fixture: result.fixture,
          report: result.report,
          snapshot: snapshot,
        );
        if (!facts.notable || existingStories.contains(facts.storyId)) continue;
        if (prefs.strongClubsOnly && !facts.involvesStrongClub(prefs.strongClubMinReputation)) {
          continue;
        }
        notable.add(facts);
      }
      notable.sort((a, b) {
        final byScore = b.notability.compareTo(a.notability);
        if (byScore != 0) return byScore;
        return a.fixture.id.compareTo(b.fixture.id);
      });
      for (final facts in notable.take(2)) {
        if (!existingStories.add(facts.storyId)) continue;
        generated.addAll(_buildNotableMatchArticles(state, facts, date));
      }

      if (includeRoundReviews) {
        generated.addAll(_buildRoundReviews(
          data,
          state,
          date: date,
          matches: matches,
          snapshot: snapshot,
          existingStories: existingStories,
        ));
      }
    }

    generated.addAll(CompetitionStoryEngine.processDay(
      data,
      state,
      date: date,
      existingStories: existingStories,
      snapshot: snapshot,
      todayFixtures: [for (final result in matches) result.fixture],
    ));

    if (snapshot != null && userMatch != null) {
      final facts = _MatchFacts(
        data: data,
        state: state,
        fixture: userMatch.fixture,
        report: userMatch.report,
        snapshot: snapshot,
      );
      if (existingStories.add(facts.storyId)) {
        generated.addAll(_buildUserMatchArticles(state, facts, date));
      }
    }

    // Материалы по пресс-конференциям тренера (в т. ч. ожидающие публикации
    // после прошлых дней). Повторно уже освещённые записи не обрабатываются.
    generated.addAll(PressNewsEngine.processPending(data, state, date: date));

    // Финальная чистка по настройкам контента: случайно созданные движками
    // материалы, не проходящие фильтр, не должны засорять ленту и счётчик.
    if (!prefs.isDefault) {
      int reputationOf(String clubId) => data.clubById(clubId)?.reputation ?? 0;
      final hiddenIds = <String>{
        for (final article in generated)
          if (!prefs.allowsArticle(
            article,
            userClubId: state.clubId,
            reputationOf: reputationOf,
          ))
            article.id,
      };
      if (hiddenIds.isNotEmpty) {
        generated.removeWhere((article) => hiddenIds.contains(article.id));
        state.newsFeed.removeWhere((article) => hiddenIds.contains(article.id));
      }
    }

    return generated;
  }

  // ---------------------------------------------------------------------------
  // Травмы
  // ---------------------------------------------------------------------------

  static List<NewsArticle> _buildInjuryArticles({
    required GameData data,
    required CareerState state,
    required DateTime date,
    required List<MatchDayResult> matches,
    required Set<String> existingStories,
  }) {
    final candidates = <({
      MatchDayResult result,
      MatchEvent event,
      Player player,
      bool userSide,
      int weeks,
    })>[];
    for (final result in matches) {
      for (final event in result.report.events) {
        if (event.type != MatchEventType.injury) continue;
        final playerId = event.playerId;
        final clubId = event.clubId;
        if (playerId == null || clubId == null) continue;
        final player = data.playerById(playerId);
        if (player == null) continue;
        final userSide = state.clubId.isNotEmpty && clubId == state.clubId;
        if (!userSide && player.overall < 78) continue;
        final storyId = 'story:injury:${result.fixture.id}:$playerId';
        if (!existingStories.add(storyId)) continue;
        candidates.add((
          result: result,
          event: event,
          player: player,
          userSide: userSide,
          weeks: event.weeks ?? 1,
        ));
      }
    }
    if (candidates.isEmpty) return const [];
    candidates.sort((a, b) {
      final bySide = (b.userSide ? 1 : 0).compareTo(a.userSide ? 1 : 0);
      if (bySide != 0) return bySide;
      final byWeeks = b.weeks.compareTo(a.weeks);
      if (byWeeks != 0) return byWeeks;
      final byOverall = b.player.overall.compareTo(a.player.overall);
      if (byOverall != 0) return byOverall;
      return a.player.id.compareTo(b.player.id);
    });
    final out = <NewsArticle>[];
    for (final item in candidates.take(2)) {
      final event = item.event;
      final report = item.result.report;
      final clubId = event.clubId!;
      final club = data.clubById(clubId);
      final isHome = clubId == report.homeClubId;
      final opponentId = isHome ? report.awayClubId : report.homeClubId;
      final opponent = data.clubById(opponentId);
      final playerName = item.player.shortName;
      final weeks = item.weeks;
      final storyId = 'story:injury:${item.result.fixture.id}:${item.player.id}';
      final headline = item.userSide
          ? 'Травма: $playerName выбыл на $weeks нед.'
          : '${club?.name ?? clubId}: $playerName выбыл на $weeks нед.';
      final lead = '$playerName получил повреждение в матче против ${opponent?.name ?? opponentId}.';
      final body = 'В матче ${report.homeClubName} — ${report.awayClubName} (${report.homeScore}:${report.awayScore}) '
          '$playerName (${club?.name ?? clubId}) получил травму и пропустит ближайшие $weeks нед. '
          'Тренерскому штабу предстоит перестроить состав на несколько туров.';
      final article = state.addArticle(
        category: 'club',
        outletId: item.userSide ? 'club' : 'match_center',
        storyId: storyId,
        headline: headline,
        lead: lead,
        body: body,
        tone: 'negative',
        importance: item.userSide ? 2 : 1,
        relatedClubIds: [clubId],
        relatedPlayerIds: [item.player.id],
        fixtureId: item.result.fixture.id,
        date: date,
      );
      out.add(article);
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Матчевые материалы
  // ---------------------------------------------------------------------------

  static List<NewsArticle> _buildUserMatchArticles(CareerState state, _MatchFacts facts, DateTime date) {
    final rng = Random(stableHash('news|${state.careerSeed}|${state.season}|${isoDate(date)}|${facts.fixture.id}|user'));
    final out = <NewsArticle>[];
    final used = <String>{};

    NewsOutlet pick(List<String> ids) {
      final candidates = [
        for (final id in ids)
          if (!used.contains(id)) NewsOutlets.resolve(id),
      ];
      final outlet = candidates.isEmpty
          ? NewsOutlets.resolve(ids[rng.nextInt(ids.length)])
          : candidates[rng.nextInt(candidates.length)];
      used.add(outlet.id);
      return outlet;
    }

    final reportOutlet = pick(['football_herald', 'match_center', 'regional_courier']);
    final reactionOutlet = pick(['tribuna', 'zheltaya_kartochka']);
    final analyticsOutlet = pick(['tactical_board']);
    final generateFan = facts.derby || facts.marginAbs >= 2 || facts.goalFest || facts.upset;
    final fanOutlet = generateFan && !used.contains('fan_voice')
        ? pick(['fan_voice'])
        : null;
    // Публикуем в обратном порядке значимости: итоговый отчёт оказывается
    // последним добавленным и потому верхним в ленте.
    if (fanOutlet != null) {
      out.add(_buildFanArticle(state, facts, date, fanOutlet, rng));
    }
    out.add(_buildAnalyticsArticle(state, facts, date, analyticsOutlet, rng));
    out.add(_buildReactionArticle(state, facts, date, reactionOutlet, rng));
    out.add(_buildReportArticle(state, facts, date, reportOutlet, rng));
    return out;
  }

  static List<NewsArticle> _buildNotableMatchArticles(CareerState state, _MatchFacts facts, DateTime date) {
    final rng = Random(stableHash('news|${state.careerSeed}|${state.season}|${isoDate(date)}|${facts.fixture.id}|ai'));
    final out = <NewsArticle>[];
    final reportOutlet = NewsOutlets.resolve(
      ['match_center', 'football_herald', 'world_football', 'regional_courier'][rng.nextInt(4)],
    );
    out.add(_buildReportArticle(state, facts, date, reportOutlet, rng));

    if (facts.upset || facts.thrashing || facts.derby || facts.goalFest) {
      final reactionOutlet = NewsOutlets.resolve(
        ['tribuna', 'zheltaya_kartochka'][rng.nextInt(2)],
      );
      if (reactionOutlet.id != reportOutlet.id) {
        out.add(_buildReactionArticle(state, facts, date, reactionOutlet, rng));
      } else {
        out.add(_buildAnalyticsArticle(state, facts, date, NewsOutlets.resolve('tactical_board'), rng));
      }
    } else if (facts.topClash) {
      out.add(_buildAnalyticsArticle(state, facts, date, NewsOutlets.resolve('tactical_board'), rng));
    }
    return out;
  }

  static NewsArticle _buildReportArticle(
    CareerState state,
    _MatchFacts facts,
    DateTime date,
    NewsOutlet outlet,
    Random rng,
  ) {
    final slots = facts.slots;
    final headlinePool = facts.isDraw ? NewsTextBank.reportHeadlinesDraw : NewsTextBank.reportHeadlinesWin;
    final leadPool = facts.isDraw ? NewsTextBank.reportLeadsDraw : NewsTextBank.reportLeadsWin;
    final openerPool = facts.isDraw ? NewsTextBank.reportOpenersDraw : NewsTextBank.reportOpenersWin;
    final branch = facts.isDraw ? 'draw' : 'win';
    final headline = _fill(
      _pickTemplate(state, rng, 'report_headline:${outlet.id}:$branch', headlinePool),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'report_lead:${outlet.id}:$branch', leadPool),
      slots,
    );
    final expertVoice = _fill(
      _pickTemplate(
        state,
        rng,
        'report_expert:${outlet.id}:$branch',
        facts.isDraw ? NewsTextBank.expertVoicesDraw : NewsTextBank.expertVoicesWin,
      ),
      slots,
    );
    final paragraphs = <String>[
      _fill(_pickTemplate(state, rng, 'report_opener:${outlet.id}:$branch', openerPool), slots),
      facts.scorersSentence,
      facts.statsProse,
      expertVoice,
    ];
    if (facts.tableLine.isNotEmpty) paragraphs.add(facts.tableLine);
    if (facts.redCardLine != null) paragraphs.add(facts.redCardLine!);
    if (facts.injuryLine != null) paragraphs.add(facts.injuryLine!);
    paragraphs.add(
      _fill(
        _pickTemplate(state, rng, 'report_extra:${outlet.id}', _reportExtras),
        slots,
      ),
    );
    final standout = facts.ratingLine;
    if (standout != null) paragraphs.insert(paragraphs.length - 1, standout);
    return _emit(
      state,
      date: date,
      outlet: outlet,
      rng: rng,
      category: 'match',
      storyId: facts.storyId,
      headline: headline,
      lead: lead,
      body: paragraphs.join('\n\n'),
      tone: 'neutral',
      importance: facts.importance,
      relatedClubIds: [facts.home.id, facts.away.id],
      relatedPlayerIds: facts.relatedPlayerIds,
      competitionId: facts.fixture.leagueId,
      fixtureId: facts.fixture.id,
    );
  }

  static NewsArticle _buildReactionArticle(
    CareerState state,
    _MatchFacts facts,
    DateTime date,
    NewsOutlet outlet,
    Random rng,
  ) {
    final slots = facts.slots;
    final String branch;
    final List<String> headlinePool;
    final List<String> openerPool;
    final List<String> verdictPool;
    final String tone;
    if (facts.focusWon) {
      branch = 'win';
      headlinePool = NewsTextBank.reactionHeadlinesWin;
      openerPool = NewsTextBank.reactionOpenersWin;
      verdictPool = NewsTextBank.reactionVerdictsWin;
      tone = outlet.kind == NewsOutletKind.tabloid ? 'hype' : 'positive';
    } else if (facts.focusLost) {
      branch = 'loss';
      headlinePool = NewsTextBank.reactionHeadlinesLoss;
      openerPool = NewsTextBank.reactionOpenersLoss;
      verdictPool = NewsTextBank.reactionVerdictsLoss;
      tone = outlet.kind == NewsOutletKind.tabloid ? 'alarm' : 'negative';
    } else {
      branch = 'draw';
      headlinePool = NewsTextBank.reactionHeadlinesDraw;
      openerPool = NewsTextBank.reactionOpenersDraw;
      verdictPool = NewsTextBank.reactionVerdictsDraw;
      tone = outlet.kind == NewsOutletKind.tabloid ? 'dramatic' : 'neutral';
    }
    final headline = _fill(
      _pickTemplate(state, rng, 'reaction_headline:${outlet.id}:$branch', headlinePool),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'reaction_opener:${outlet.id}:$branch', openerPool),
      slots,
    );
    final fanVoice = _fill(
      _pickTemplate(
        state,
        rng,
        'reaction_fan:${outlet.id}:$branch',
        branch == 'win'
            ? NewsTextBank.fanVoicesWin
            : (branch == 'loss' ? NewsTextBank.fanVoicesLoss : NewsTextBank.fanVoicesDraw),
      ),
      slots,
    );
    final paragraphs = <String>[
      facts.scorersSentence,
      facts.heroLine,
      facts.statsProse,
    ];
    if (facts.tableLine.isNotEmpty) paragraphs.add(facts.tableLine);
    paragraphs.add(fanVoice);
    paragraphs.add(_fill(_pickTemplate(state, rng, 'reaction_verdict:${outlet.id}:$branch', verdictPool), slots));
    return _emit(
      state,
      date: date,
      outlet: outlet,
      rng: rng,
      category: 'match',
      storyId: facts.storyId,
      headline: headline,
      lead: lead,
      body: paragraphs.join('\n\n'),
      tone: tone,
      importance: facts.importance,
      relatedClubIds: [facts.home.id, facts.away.id],
      relatedPlayerIds: facts.relatedPlayerIds,
      competitionId: facts.fixture.leagueId,
      fixtureId: facts.fixture.id,
    );
  }

  static NewsArticle _buildAnalyticsArticle(
    CareerState state,
    _MatchFacts facts,
    DateTime date,
    NewsOutlet outlet,
    Random rng,
  ) {
    final slots = facts.slots;
    final branch = facts.isDraw ? 'draw' : 'win';
    final headlinePool = facts.isDraw ? NewsTextBank.analyticsHeadlinesDraw : NewsTextBank.analyticsHeadlinesWin;
    final headline = _fill(
      _pickTemplate(state, rng, 'analytics_headline:${outlet.id}:$branch', headlinePool),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'analytics_opener:${outlet.id}', NewsTextBank.analyticsOpeners),
      slots,
    );
    final expertVoice = _fill(
      _pickTemplate(
        state,
        rng,
        'analytics_expert:${outlet.id}:$branch',
        facts.isDraw ? NewsTextBank.expertVoicesDraw : NewsTextBank.expertVoicesWin,
      ),
      slots,
    );
    final paragraphs = <String>[
      facts.xgLine,
      facts.statsProse,
      expertVoice,
    ];
    if (facts.redCardLine != null) paragraphs.add(facts.redCardLine!);
    final standout = facts.ratingLine;
    if (standout != null) paragraphs.add(standout);
    if (facts.tableLine.isNotEmpty) paragraphs.add(facts.tableLine);
    paragraphs.add(
      _fill(
        _pickTemplate(state, rng, 'analytics_verdict:${outlet.id}', NewsTextBank.analyticsVerdicts),
        slots,
      ),
    );
    return _emit(
      state,
      date: date,
      outlet: outlet,
      rng: rng,
      category: 'match',
      storyId: facts.storyId,
      headline: headline,
      lead: lead,
      body: paragraphs.join('\n\n'),
      tone: 'analytical',
      importance: facts.importance,
      relatedClubIds: [facts.home.id, facts.away.id],
      relatedPlayerIds: facts.relatedPlayerIds,
      competitionId: facts.fixture.leagueId,
      fixtureId: facts.fixture.id,
    );
  }

  static NewsArticle _buildFanArticle(
    CareerState state,
    _MatchFacts facts,
    DateTime date,
    NewsOutlet outlet,
    Random rng,
  ) {
    final slots = facts.slots;
    final String branch;
    final List<String> headlinePool;
    final List<String> openerPool;
    final List<String> verdictPool;
    final String tone;
    if (facts.focusWon) {
      branch = 'win';
      headlinePool = NewsTextBank.fanHeadlinesWin;
      openerPool = NewsTextBank.fanOpenersWin;
      verdictPool = NewsTextBank.fanVerdictsWin;
      tone = 'positive';
    } else if (facts.focusLost) {
      branch = 'loss';
      headlinePool = NewsTextBank.fanHeadlinesLoss;
      openerPool = NewsTextBank.fanOpenersLoss;
      verdictPool = NewsTextBank.fanVerdictsLoss;
      tone = 'negative';
    } else {
      branch = 'draw';
      headlinePool = NewsTextBank.fanHeadlinesDraw;
      openerPool = NewsTextBank.fanOpenersDraw;
      verdictPool = NewsTextBank.fanVerdictsDraw;
      tone = 'dramatic';
    }
    final headline = _fill(
      _pickTemplate(state, rng, 'fan_headline:${outlet.id}:$branch', headlinePool),
      slots,
    );
    final lead = _fill(_pickTemplate(state, rng, 'fan_opener:${outlet.id}:$branch', openerPool), slots);
    final fanVoice = _fill(
      _pickTemplate(
        state,
        rng,
        'fan_voice:${outlet.id}:$branch',
        branch == 'win'
            ? NewsTextBank.fanVoicesWin
            : (branch == 'loss' ? NewsTextBank.fanVoicesLoss : NewsTextBank.fanVoicesDraw),
      ),
      slots,
    );
    final body = [
      facts.scorersSentence,
      facts.heroLine,
      facts.statsProse,
      fanVoice,
      _fill(_pickTemplate(state, rng, 'fan_verdict:${outlet.id}:$branch', verdictPool), slots),
    ].join('\n\n');
    return _emit(
      state,
      date: date,
      outlet: outlet,
      rng: rng,
      category: 'match',
      storyId: facts.storyId,
      headline: headline,
      lead: lead,
      body: body,
      tone: tone,
      importance: facts.importance,
      relatedClubIds: [facts.home.id, facts.away.id],
      relatedPlayerIds: facts.relatedPlayerIds,
      competitionId: facts.fixture.leagueId,
      fixtureId: facts.fixture.id,
    );
  }

  static const List<String> _reportExtras = [
    'Лучшим игроком встречи признаётся {hero}.',
    'Отдельно стоит отметить {hero}: именно этот игрок делает разницу.',
    'Главный герой вечера — {hero}.',
    'В центре внимания оказывается {hero} — и на это были причины.',
  ];

  // ---------------------------------------------------------------------------
  // Обзоры туров
  // ---------------------------------------------------------------------------

  static List<NewsArticle> _buildRoundReviews(
    GameData data,
    CareerState state, {
    required DateTime date,
    required List<MatchDayResult> matches,
    required WorldSnapshot snapshot,
    required Set<String> existingStories,
  }) {
    final candidates = <String, _RoundKey>{};
    for (final result in matches) {
      final league = data.leagueById(result.fixture.leagueId);
      if (league == null) continue;
      if (result.fixture.stage != null) continue;
      final key = '${result.fixture.leagueId}|${result.fixture.season}|${result.fixture.round}|${result.fixture.roundLabel}';
      candidates[key] = _RoundKey(
        leagueId: result.fixture.leagueId,
        season: result.fixture.season,
        round: result.fixture.round,
        roundLabel: result.fixture.roundLabel,
      );
    }
    if (candidates.isEmpty) return const [];

    final userLeagueId = data.clubById(state.clubId)?.leagueId;
    final reviews = <_RoundFacts>[];
    for (final key in candidates.values) {
      final league = data.leagueById(key.leagueId);
      if (league == null) continue;
      final storyId = 'story:round:${key.leagueId}:${key.season}:${key.round}:${key.roundLabel}';
      if (existingStories.contains(storyId)) continue;
      final fixtures = [
        for (final fixture in data.fixturesOfLeague(key.leagueId))
          if (fixture.season == key.season &&
              fixture.round == key.round &&
              fixture.roundLabel == key.roundLabel &&
              fixture.stage == null)
            fixture,
      ];
      if (fixtures.isEmpty) continue;
      if (!fixtures.every((fixture) => state.results.containsKey(fixture.id))) continue;
      final facts = _RoundFacts(
        data: data,
        state: state,
        league: league,
        roundKey: key,
        storyId: storyId,
        fixtures: fixtures,
        snapshot: snapshot,
        isUserLeague: league.id == userLeagueId,
      );
      if (facts.matchCount == 0) continue;
      reviews.add(facts);
    }
    if (reviews.isEmpty) return const [];

    reviews.sort((a, b) {
      if (a.isUserLeague != b.isUserLeague) return a.isUserLeague ? -1 : 1;
      final byTier = a.league.tier.compareTo(b.league.tier);
      if (byTier != 0) return byTier;
      return a.league.id.compareTo(b.league.id);
    });

    final generated = <NewsArticle>[];
    var otherCount = 0;
    for (final facts in reviews) {
      if (!existingStories.add(facts.storyId)) continue;
      if (facts.isUserLeague) {
        generated.addAll(_buildRoundupArticles(state, facts, date, twoAngles: true));
      } else {
        if (otherCount >= 2) continue;
        otherCount++;
        generated.addAll(_buildRoundupArticles(state, facts, date, twoAngles: false));
      }
      if (!facts.isUserLeague && otherCount >= 2) break;
    }
    return generated;
  }

  static List<NewsArticle> _buildRoundupArticles(
    CareerState state,
    _RoundFacts facts,
    DateTime date, {
    required bool twoAngles,
  }) {
    final rng = Random(stableHash('news|${state.careerSeed}|${state.season}|${isoDate(date)}|${facts.storyId}'));
    final slots = facts.slots;
    final out = <NewsArticle>[];
    final reportOutlet = NewsOutlets.resolve(
      ['match_center', 'football_herald', 'world_football', 'regional_courier'][rng.nextInt(4)],
    );
    final headline = _fill(
      _pickTemplate(state, rng, 'roundup_headline:${reportOutlet.id}', NewsTextBank.roundupHeadlines),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'roundup_lead:${reportOutlet.id}', NewsTextBank.roundupLeads),
      slots,
    );
    final body = [
      facts.resultsSummary,
      '${facts.featureSentence} ${facts.leaderSentence}',
      _fill(
        _pickTemplate(state, rng, 'roundup_verdict:${reportOutlet.id}', NewsTextBank.roundupVerdicts),
        slots,
      ),
    ].join('\n\n');
    out.add(_emit(
      state,
      date: date,
      outlet: reportOutlet,
      rng: rng,
      category: 'roundup',
      storyId: facts.storyId,
      headline: headline,
      lead: lead,
      body: body,
      tone: facts.hasUpset ? 'dramatic' : 'neutral',
      importance: facts.isUserLeague ? 2 : 1,
      relatedClubIds: facts.relatedClubIds,
      competitionId: facts.league.id,
    ));

    if (twoAngles) {
      final opinionOutlet = NewsOutlets.resolve(
        ['tribuna', 'tactical_board'][rng.nextInt(2)],
      );
      final opinionHeadline = _fill(
        _pickTemplate(
          state,
          rng,
          'roundup_opinion_headline:${opinionOutlet.id}',
          NewsTextBank.roundupOpinionHeadlines,
        ),
        slots,
      );
      final opinionBody = [
        lead,
        facts.resultsSummary,
        '${facts.featureSentence} ${facts.leaderSentence}',
        _fill(
          _pickTemplate(state, rng, 'roundup_opinion_verdict:${opinionOutlet.id}', NewsTextBank.roundupVerdicts),
          slots,
        ),
      ].join('\n\n');
      out.add(_emit(
        state,
        date: date,
        outlet: opinionOutlet,
        rng: rng,
        category: 'roundup',
        storyId: facts.storyId,
        headline: opinionHeadline,
        lead: lead,
        body: opinionBody,
        tone: opinionOutlet.kind == NewsOutletKind.analytical ? 'analytical' : 'dramatic',
        importance: 2,
        relatedClubIds: facts.relatedClubIds,
        competitionId: facts.league.id,
      ));
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Вспомогательные методы
  // ---------------------------------------------------------------------------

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
    List<String> relatedPlayerIds = const [],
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
      relatedPlayerIds: relatedPlayerIds,
      competitionId: competitionId,
      fixtureId: fixtureId,
      date: date,
    );
  }

  static String _fill(String template, Map<String, String> slots) {
    return template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
      final key = match.group(1)!;
      return slots[key] ?? match.group(0)!;
    });
  }

  /// Выбирает вариант шаблона, по возможности не повторяя недавно
  /// использованные в этом же пуле (издание + тип материала).
  static String _pickTemplate(CareerState state, Random rng, String key, List<String> options) {
    NewsOutlet? outlet;
    for (final candidate in NewsOutlets.all) {
      if (candidate.id == 'club' || candidate.id == 'archive') continue;
      if (key.contains(':${candidate.id}') || key.endsWith(candidate.id)) {
        outlet = candidate;
        break;
      }
    }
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
    var index = available[rng.nextInt(available.length)];
    if (outlet != null && available.length > 1) {
      final weights = <double>[];
      var total = 0.0;
      for (final i in available) {
        final affinity = NewsOutletStyle.templateAffinity(outlet, options[i]);
        final weight = (0.65 + affinity.clamp(-0.5, 1.3)).clamp(0.15, 2.2).toDouble();
        weights.add(weight);
        total += weight;
      }
      var roll = rng.nextDouble() * total;
      for (var j = 0; j < available.length; j++) {
        roll -= weights[j];
        if (roll <= 0) {
          index = available[j];
          break;
        }
      }
    }
    state.mediaMemory.rememberTemplate('$prefix$index');
    return options[index];
  }

  static String _goalsWord(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'гол';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'гола';
    return 'голов';
  }

  static String _competitionName(GameData data, Fixture fixture) {
    final league = data.leagueById(fixture.leagueId);
    if (league != null) return league.name;
    for (final cup in cupCompetitions) {
      if (cup.id == fixture.leagueId) return cup.name;
    }
    final euro = europeanCompetitionById(fixture.leagueId);
    if (euro != null) return euro.name;
    return 'Турнир';
  }
}

class _RoundKey {
  const _RoundKey({
    required this.leagueId,
    required this.season,
    required this.round,
    required this.roundLabel,
  });

  final String leagueId;
  final String season;
  final int round;
  final String roundLabel;
}

class _MatchFacts {
  _MatchFacts({
    required this.data,
    required this.state,
    required this.fixture,
    required this.report,
    required this.snapshot,
  })  : competitionName = NewsEngine._competitionName(data, fixture),
        home = data.clubById(fixture.homeClubId)!,
        away = data.clubById(fixture.awayClubId)!;

  final GameData data;
  final CareerState state;
  final Fixture fixture;
  final MatchReport report;
  final WorldSnapshot snapshot;
  final String competitionName;
  final Club home;
  final Club away;

  String get homeName => home.name;
  String get awayName => away.name;
  String get homeClub => '«${home.name}»';
  String get awayClub => '«${away.name}»';
  String get score => '${report.homeScore}:${report.awayScore}';
  int get homeScore => report.homeScore;
  int get awayScore => report.awayScore;
  bool get isDraw => report.homeScore == report.awayScore;
  bool get homeWon => report.homeScore > report.awayScore;
  bool get awayWon => report.awayScore > report.homeScore;
  String get winnerName => homeWon ? home.name : away.name;
  String get loserName => homeWon ? away.name : home.name;
  String get winnerClub => '«$winnerName»';
  String get loserClub => '«$loserName»';
  int get marginAbs => (report.homeScore - report.awayScore).abs();
  int get totalGoals => report.homeScore + report.awayScore;
  String get matchLabel => '$competitionName · ${fixture.roundLabel}';
  bool get isUserMatch =>
      state.clubId.isNotEmpty && (home.id == state.clubId || away.id == state.clubId);
  bool get derby =>
      home.rivalClubIds.contains(away.id) || away.rivalClubIds.contains(home.id);
  bool get upset {
    if (isDraw) return false;
    final winnerRep = homeWon ? home.reputation : away.reputation;
    final loserRep = homeWon ? away.reputation : home.reputation;
    return winnerRep <= loserRep - 5;
  }

  bool get bigWin => !isDraw && marginAbs >= 3;
  bool get thrashing => !isDraw && marginAbs >= 4;
  bool get goalFest => totalGoals >= 5;
  bool get topClash {
    final homePos = snapshot.positionFor(home.id);
    final awayPos = snapshot.positionFor(away.id);
    if (homePos == null || awayPos == null) return false;
    return homePos <= 5 && awayPos <= 5;
  }

  int get notability {
    var value = 0;
    if (derby) value += 5;
    if (upset) value += 5;
    if (thrashing) {
      value += 4;
    } else if (bigWin) {
      value += 1;
    }
    if (topClash) value += 3;
    if (goalFest) value += 2;
    return value;
  }

  bool get notable => notability > 0;

  bool involvesStrongClub(int minReputation) =>
      isUserMatch || home.reputation >= minReputation || away.reputation >= minReputation;

  int get importance {
    if (isUserMatch) return 3;
    return 2;
  }

  String get storyId => 'story:match:${fixture.id}';

  // --- Фокус для эмоциональных материалов ---
  Club get focusClubObj {
    if (isUserMatch) return state.clubId == home.id ? home : away;
    if (homeWon) return home;
    if (awayWon) return away;
    return home;
  }

  Club get rivalClubObj => focusClubObj.id == home.id ? away : home;
  int get focusScore => focusClubObj.id == home.id ? report.homeScore : report.awayScore;
  int get rivalScore => focusClubObj.id == home.id ? report.awayScore : report.homeScore;
  bool get focusWon => focusScore > rivalScore;
  bool get focusLost => focusScore < rivalScore;
  String get focusClub => '«${focusClubObj.name}»';
  String get rivalClub => '«${rivalClubObj.name}»';

  // --- События ---
  List<MatchEvent> _goalsFor(String clubId) {
    final goals = report.events
        .where((event) => event.type == MatchEventType.goal && event.clubId == clubId)
        .toList()
      ..sort((a, b) => a.minute.compareTo(b.minute));
    return goals;
  }

  String _scorerList(String clubId) {
    return _goalsFor(clubId)
        .map((event) => "${event.playerName ?? 'автор гола'} (${event.minute}')")
        .join(', ');
  }

  String get scorersSentence {
    final homeScorers = _scorerList(home.id);
    final awayScorers = _scorerList(away.id);
    if (homeScorers.isEmpty && awayScorers.isEmpty) {
      return 'Болельщики так и не увидели забитых мячей.';
    }
    if (awayScorers.isEmpty) {
      return 'В составе клуба $homeClub отличились: $homeScorers.';
    }
    if (homeScorers.isEmpty) {
      return 'В составе клуба $awayClub отличились: $awayScorers.';
    }
    return 'В составе клуба $homeClub отличились: $homeScorers; в составе клуба $awayClub: $awayScorers.';
  }

  String? get redCardLine {
    final cards = report.events.where((event) => event.type == MatchEventType.redCard).toList();
    if (cards.isEmpty) return null;
    final names = cards.map((event) => "${event.playerName ?? 'игрок'} (${event.minute}')").join(', ');
    return cards.length == 1 ? 'Красная карточка: $names.' : 'Красные карточки: $names.';
  }

  String? get injuryLine {
    final injuries = report.events.where((event) => event.type == MatchEventType.injury).toList();
    if (injuries.isEmpty) return null;
    final names = injuries
        .map((event) => "${event.playerName ?? 'игрок'} (${event.weeks ?? 1} нед.)")
        .join(', ');
    return 'Не обошлось без потерь: травмы получили $names.';
  }

  String? _topScorerName() {
    final counts = <String, int>{};
    for (final event in report.events) {
      if (event.type != MatchEventType.goal) continue;
      final name = event.playerName;
      if (name == null || name.isEmpty) continue;
      counts[name] = (counts[name] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    final sorted = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return sorted.first.key;
  }

  String? get motmName => report.motmPlayerName ?? _topScorerName();

  String get heroLine {
    final hero = motmName;
    if (hero != null) return 'Главный герой матча — $hero.';
    return 'Главный герой матча — $focusClub.';
  }

  List<String> get relatedPlayerIds {
    final ids = <String>{};
    if (report.motmPlayerId != null) ids.add(report.motmPlayerId!);
    for (final event in report.events) {
      if (event.type == MatchEventType.goal && event.playerId != null) {
        ids.add(event.playerId!);
      }
    }
    return ids.toList(growable: false);
  }

  String get statsProse {
    final s = report.stats;
    final parts = <String>[];
    final possessionDiff = s.homePossession - s.awayPossession;
    if (possessionDiff >= 8) {
      parts.add('Заметно больше времени с мячом провёл $homeClub — команда задавала темп.');
    } else if (possessionDiff <= -8) {
      parts.add('Заметно больше времени с мячом провёл $awayClub — команда задавала темп.');
    } else {
      parts.add('Владение мячом распределилось примерно поровну, без явного преимущества.');
    }
    final shotDiff = s.homeShots - s.awayShots;
    if (shotDiff >= 3) {
      parts.add('$homeClub чаще угрожал воротам и нанёс больше ударов.');
    } else if (shotDiff <= -3) {
      parts.add('$awayClub чаще угрожал воротам и нанёс больше ударов.');
    } else {
      parts.add('По количеству ударов соперники были близки.');
    }
    final onTargetDiff = s.homeShotsOnTarget - s.awayShotsOnTarget;
    if (onTargetDiff >= 2) {
      parts.add('В створ чаще попадал $homeClub.');
    } else if (onTargetDiff <= -2) {
      parts.add('В створ чаще попадал $awayClub.');
    }
    final xgDiff = s.homeXg - s.awayXg;
    if (xgDiff >= 0.5) {
      parts.add('По созданным моментам $homeClub выглядел опаснее.');
    } else if (xgDiff <= -0.5) {
      parts.add('По созданным моментам $awayClub выглядел опаснее.');
    } else {
      parts.add('По остроте моментов команды были близки.');
    }
    return parts.join(' ');
  }

  String get statsLine => statsProse;

  String get xgLine {
    final s = report.stats;
    final diff = s.homeXg - s.awayXg;
    if (isDraw) {
      if (diff.abs() < 0.25) {
        return 'По созданным моментам команды были близки — ничья выглядит справедливым итогом.';
      }
      final closer = diff > 0 ? homeClub : awayClub;
      return 'По остроте моментов ближе к победе был $closer, но счёт остался ничейным.';
    }
    final winnerXg = homeWon ? s.homeXg : s.awayXg;
    final loserXg = homeWon ? s.awayXg : s.homeXg;
    if (winnerXg >= loserXg + 0.25) {
      return 'По созданным моментам преимущество $winnerClub выглядит закономерным.';
    }
    if (winnerXg > loserXg) {
      return 'По остроте моментов $winnerClub был чуть убедительнее.';
    }
    return 'Парадокс матча: больше моментов создал $loserClub, но $winnerClub забрал результат за счёт реализации.';
  }

  String? get ratingLine {
    if (report.ratings.isEmpty) return null;
    String? bestId;
    var best = -1.0;
    for (final entry in report.ratings.entries) {
      if (entry.value > best) {
        best = entry.value;
        bestId = entry.key;
      }
    }
    if (bestId == null) return null;
    final bestName = data.playerById(bestId)?.shortName ??
        (bestId == report.motmPlayerId ? report.motmPlayerName : null);
    if (bestName == null) return null;
    return 'Отдельно стоит выделить $bestName: его игра стала одним из главных украшений матча.';
  }

  String _tableStatus(Club club) {
    final pos = snapshot.positionFor(club.id);
    if (pos == null) return '';
    final table = snapshot.tableFor(club.leagueId);
    final total = table.isEmpty ? 20 : table.length;
    if (pos == 1) return 'лидирует в таблице';
    if (pos <= 3) return 'держится в лидирующей группе';
    if (pos <= total ~/ 2) return 'идёт в верхней половине таблицы';
    if (pos <= total - 3) return 'находится в середине таблицы';
    return 'борется за выживание';
  }

  String get tableLine {
    final homeStatus = _tableStatus(home);
    final awayStatus = _tableStatus(away);
    if (homeStatus.isEmpty && awayStatus.isEmpty) return '';
    if (homeStatus.isNotEmpty && awayStatus.isNotEmpty) {
      return 'После матча $homeClub $homeStatus, а $awayClub $awayStatus.';
    }
    final club = homeStatus.isNotEmpty ? homeClub : awayClub;
    final status = homeStatus.isNotEmpty ? homeStatus : awayStatus;
    return 'После матча $club $status.';
  }

  Map<String, String> get slots {
    final focus = focusClubObj;
    final rival = rivalClubObj;
    return {
      'home': homeName,
      'away': awayName,
      'homeClub': homeClub,
      'awayClub': awayClub,
      'winner': winnerName,
      'loser': loserName,
      'winnerClub': isDraw ? homeClub : winnerClub,
      'loserClub': isDraw ? awayClub : loserClub,
      'score': score,
      'margin': '$marginAbs',
      'totalGoals': '$totalGoals',
      'round': fixture.roundLabel,
      'league': competitionName,
      'matchLabel': matchLabel,
      'focusClub': focusClub,
      'rivalClub': rivalClub,
      'focus': focus.name,
      'rival': rival.name,
      'focusScore': '$focusScore',
      'rivalScore': '$rivalScore',
      'userClub': isUserMatch ? '«${focus.name}»' : winnerClub,
      'opponentClub': isUserMatch ? '«${rival.name}»' : loserClub,
      'motm': motmName ?? focus.name,
      'hero': motmName ?? focus.name,
      'scorers': scorersSentence,
      'statsLine': statsProse,
      'xgLine': xgLine,
      'tableLine': tableLine,
      'ratingLine': ratingLine ?? '',
      'redCardLine': redCardLine ?? '',
      'injuryLine': injuryLine ?? '',
    };
  }
}

class _RoundFacts {
  _RoundFacts({
    required this.data,
    required this.state,
    required this.league,
    required this.roundKey,
    required this.storyId,
    required this.fixtures,
    required this.snapshot,
    required this.isUserLeague,
  }) {
    final prefs = state.newsPreferences;
    for (final fixture in fixtures) {
      final result = state.results[fixture.id];
      if (result == null) continue;
      final home = data.clubById(fixture.homeClubId);
      final away = data.clubById(fixture.awayClubId);
      if (home == null || away == null) continue;
      if (prefs.strongClubsOnly &&
          home.id != state.clubId &&
          away.id != state.clubId &&
          home.reputation < prefs.strongClubMinReputation &&
          away.reputation < prefs.strongClubMinReputation) {
        continue;
      }
      _matches.add(_RoundMatch(
        fixture: fixture,
        home: home,
        away: away,
        homeScore: result.homeScore,
        awayScore: result.awayScore,
      ));
    }
  }

  final GameData data;
  final CareerState state;
  final League league;
  final _RoundKey roundKey;
  final String storyId;
  final List<Fixture> fixtures;
  final WorldSnapshot snapshot;
  final bool isUserLeague;
  final List<_RoundMatch> _matches = [];

  int get matchCount => _matches.length;
  int get totalGoals => _matches.fold(0, (sum, match) => sum + match.homeScore + match.awayScore);
  bool get hasUpset => _upsetMatch != null;

  _RoundMatch? get _biggestWin {
    if (_matches.isEmpty) return null;
    final sorted = [..._matches]..sort((a, b) {
        final byMargin = b.margin.compareTo(a.margin);
        if (byMargin != 0) return byMargin;
        final byGoals = (b.homeScore + b.awayScore).compareTo(a.homeScore + a.awayScore);
        if (byGoals != 0) return byGoals;
        return a.fixture.id.compareTo(b.fixture.id);
      });
    return sorted.first;
  }

  _RoundMatch? get _upsetMatch {
    _RoundMatch? best;
    var bestGap = 0;
    for (final match in _matches) {
      if (match.isDraw) continue;
      final winnerRep = match.winner.reputation;
      final loserRep = match.loser.reputation;
      final gap = loserRep - winnerRep;
      if (gap >= 5 && gap > bestGap) {
        bestGap = gap;
        best = match;
      }
    }
    return best;
  }

  String get leagueName => league.name;

  _RoundMatch? get _mostEventful => _matches.isEmpty
      ? null
      : ([..._matches]..sort((a, b) {
            final byGoals = (b.homeScore + b.awayScore).compareTo(a.homeScore + a.awayScore);
            if (byGoals != 0) return byGoals;
            return a.fixture.id.compareTo(b.fixture.id);
          }))
          .first;

  String get _feature {
    final upsetMatch = _upsetMatch;
    final biggest = _biggestWin;
    if (upsetMatch != null && biggest != null && biggest.margin >= 3) return 'разгром и сенсация';
    if (upsetMatch != null) return 'сенсация тура';
    if (biggest != null && biggest.margin >= 4) return 'разгром';
    if (matchCount > 0 && totalGoals >= matchCount * 3) return 'голевая феерия';
    return 'борьба до последних минут';
  }

  String get featureSentence {
    final upsetMatch = _upsetMatch;
    if (upsetMatch != null) {
      return 'Главная сенсация: ${upsetMatch.winnerClub} обыгрывает ${upsetMatch.loserClub} — ${upsetMatch.score}.';
    }
    final biggest = _biggestWin;
    if (biggest != null && biggest.margin >= 3) {
      return 'Самый громкий результат: ${biggest.winnerClub} — ${biggest.loserClub} — ${biggest.score}.';
    }
    final eventful = _mostEventful;
    if (eventful != null) {
      return 'Самый результативный матч: ${eventful.homeClub} — ${eventful.awayClub} — ${eventful.score}.';
    }
    return '';
  }

  String get leaderSentence {
    final table = snapshot.tableFor(roundKey.leagueId);
    if (table.isEmpty) return '';
    final leader = table.first;
    final leaderName = data.clubById(leader.clubId)?.name ?? leader.clubId;
    final parts = <String>[];
    if (leader.played > 0) {
      parts.add('Таблицу возглавляет «$leaderName».');
    } else {
      parts.add('Турнирная таблица только начинает формироваться.');
    }
    if (isUserLeague) {
      final userPos = snapshot.positionFor(state.clubId);
      if (userPos != null) {
        final userName = data.clubById(state.clubId)?.name ?? state.clubId;
        final total = table.length;
        final String status;
        if (userPos == 1) {
          status = 'лидирует в таблице';
        } else if (userPos <= 3) {
          status = 'держится в лидирующей группе';
        } else if (userPos <= total ~/ 2) {
          status = 'идёт в верхней половине таблицы';
        } else if (userPos <= total - 3) {
          status = 'находится в середине таблицы';
        } else {
          status = 'борется за выживание';
        }
        parts.add('«$userName» $status.');
      }
    }
    return parts.join(' ');
  }

  String get resultsSummary {
    final sorted = [..._matches]..sort((a, b) {
        final byRelevance = b.importance.compareTo(a.importance);
        if (byRelevance != 0) return byRelevance;
        return a.fixture.id.compareTo(b.fixture.id);
      });
    final picked = sorted.take(5).toList();
    final lines = picked.map((match) => '${match.homeClub} — ${match.awayClub} — ${match.score}').join('; ');
    return 'Результаты тура: $lines.';
  }

  List<String> get relatedClubIds {
    final ids = <String>[];
    void add(String id) {
      if (!ids.contains(id)) ids.add(id);
    }

    final table = snapshot.tableFor(roundKey.leagueId);
    if (table.isNotEmpty) add(table.first.clubId);
    final upsetMatch = _upsetMatch;
    if (upsetMatch != null) {
      add(upsetMatch.winner.id);
      add(upsetMatch.loser.id);
    }
    final biggest = _biggestWin;
    if (biggest != null) {
      add(biggest.winner.id);
      add(biggest.loser.id);
    }
    if (isUserLeague && state.clubId.isNotEmpty) add(state.clubId);
    return ids;
  }

  Map<String, String> get slots {
    return {
      'leagueName': leagueName,
      'roundLabel': roundKey.roundLabel,
      'matchCount': '$matchCount',
      'totalGoals': '$totalGoals',
      'goalWord': NewsEngine._goalsWord(totalGoals),
      'feature': _feature,
      'featureSentence': featureSentence,
      'leaderSentence': leaderSentence,
      'leaderClub': _leaderClub,
      'hero': _hero,
    };
  }

  String get _leaderClub {
    final table = snapshot.tableFor(roundKey.leagueId);
    if (table.isEmpty) return 'лидер';
    final name = data.clubById(table.first.clubId)?.name ?? table.first.clubId;
    return '«$name»';
  }

  String get _hero {
    final biggest = _biggestWin;
    if (biggest != null) return biggest.winnerClub;
    return _leaderClub;
  }
}

class _RoundMatch {
  _RoundMatch({
    required this.fixture,
    required this.home,
    required this.away,
    required this.homeScore,
    required this.awayScore,
  });

  final Fixture fixture;
  final Club home;
  final Club away;
  final int homeScore;
  final int awayScore;

  bool get isDraw => homeScore == awayScore;
  bool get homeWon => homeScore > awayScore;
  int get margin => (homeScore - awayScore).abs();
  String get score => '$homeScore:$awayScore';
  String get homeClub => '«${home.name}»';
  String get awayClub => '«${away.name}»';
  Club get winner => homeWon ? home : away;
  Club get loser => homeWon ? away : home;
  String get winnerClub => '«${winner.name}»';
  String get loserClub => '«${loser.name}»';

  int get importance {
    var value = 0;
    if (margin >= 3) {
      value += 4;
    } else if (margin > 0) {
      value += 1;
    }
    if (!isDraw && loser.reputation - winner.reputation >= 5) value += 5;
    if (home.rivalClubIds.contains(away.id) || away.rivalClubIds.contains(home.id)) value += 3;
    value += (homeScore + awayScore) ~/ 2;
    return value;
  }
}
