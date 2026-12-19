import 'dart:convert';
import 'dart:io';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

Directory _projectRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/assets/data/manifest.json').existsSync()) return dir;
    dir = dir.parent;
  }
  throw StateError('Не найден корень проекта');
}

Map<String, dynamic> _readJson(Directory root, String path) =>
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();

GameData _loadData(Directory root) {
  final manifest = _readJson(root, 'assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((key, value) {
    playersFiles[key.toString()] = _readJson(root, value.toString());
  });
  (files['fixtures'] as Map).forEach((key, value) {
    fixturesFiles[key.toString()] = _readJson(root, value.toString());
  });
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
  );
}

CareerState _newCareer(GameData data, {int seed = 13}) => CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: seed,
    );

final RegExp _placeholder = RegExp(r'\{[a-zA-Z]+\}');

void _expectCleanArticle(NewsArticle article) {
  expect(article.headline.trim(), isNotEmpty, reason: article.storyId);
  expect(article.lead.trim(), isNotEmpty, reason: article.storyId);
  expect(article.authorName.trim(), isNotEmpty, reason: article.storyId);
  expect(article.body.contains('\n\n'), isTrue, reason: article.storyId);
  expect(_placeholder.hasMatch(article.headline), isFalse, reason: article.headline);
  expect(_placeholder.hasMatch(article.lead), isFalse, reason: article.lead);
  expect(_placeholder.hasMatch(article.body), isFalse, reason: article.body);
  expect(article.body.startsWith(article.lead), isFalse, reason: 'лид не должен дублироваться в теле: ${article.headline}');
  expect(article.body.contains('никто'), isFalse, reason: 'не должно быть заглушки «никто»: ${article.body}');
  expect(article.body.contains('был(а)'), isFalse, reason: article.body);
}

void main() {
  late Directory root;
  late GameData baseData;

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  test('предсезонные прогнозы: все турниры, по два издания с разными фаворитами и без повторов', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 13);
    final collected = <String, List<NewsArticle>>{};
    final seen = <String>{};
    for (var i = 0; i < 16; i++) {
      final summary = CareerEngine.advanceOneDay(data, state);
      for (final article in summary.news) {
        if (!article.storyId.startsWith('story:preview:')) continue;
        if (!seen.add(article.id)) continue;
        collected.putIfAbsent(article.storyId, () => []).add(article);
      }
    }

    // 13 лиг + 11 национальных кубков + 3 еврокубка.
    expect(collected.length, 27, reason: 'прогнозы должны выйти для всех турниров, найдено: ${collected.keys.toList()}');
    final expectedPrefix = 'story:preview:';
    expect(collected.keys.every((id) => id.startsWith(expectedPrefix)), isTrue);
    for (final entry in collected.entries) {
      final group = entry.value;
      expect(group.length, 2, reason: entry.key);
      expect(group.map((a) => a.outletId).toSet().length, 2, reason: entry.key);
      expect(group[0].outletId, isNot(group[1].outletId));
      expect(group[0].headline, isNot(group[1].headline));
      expect(group[0].lead, isNot(group[1].lead));
      for (final article in group) {
        _expectCleanArticle(article);
        expect(article.competitionId, isNotNull, reason: entry.key);
        expect(article.importance, inInclusiveRange(1, 3));
      }
    }

    final userLeagueId = 'story:preview:league:eng_premier:${state.season}';
    final userCupId = 'story:preview:cup:eng_fa:${state.season}';
    expect(collected.containsKey(userLeagueId), isTrue);
    expect(collected.containsKey(userCupId), isTrue);
    expect(collected[userLeagueId]!.every((a) => a.importance == 2), isTrue);
    final categories = collected.values.expand((group) => group).map((a) => a.category).toSet();
    expect(categories, containsAll(['forecast', 'cup']));

    // Разные издания по-разному взвешивают клубы — фавориты расходятся.
    var differingPicks = 0;
    for (final league in data.leagues) {
      final clubs = data.clubsOfLeague(league.id);
      final topA = SeasonForecast.rankedClubs(data, state, league.id, clubs, outletId: 'tactical_board').first;
      final topB = SeasonForecast.rankedClubs(data, state, league.id, clubs, outletId: 'transfer_radar').first;
      if (topA.id != topB.id) differingPicks++;
    }
    expect(differingPicks, greaterThan(0), reason: 'у разных изданий должны встречаться разные фавориты');
  });

  test('сюжеты по ходу сезона: гонка, сенсации, кризисы, выживание и фавориты кубков', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 13);
    final collected = <NewsArticle>[];
    final seen = <String>{};
    for (var i = 0; i < 220; i++) {
      final summary = CareerEngine.advanceOneDay(data, state);
      for (final article in summary.news) {
        if (!seen.add(article.id)) continue;
        collected.add(article);
      }
    }
    final byCategory = <String, List<NewsArticle>>{};
    for (final article in collected) {
      byCategory.putIfAbsent(article.category, () => []).add(article);
    }
    for (final category in ['title_race', 'overachiever', 'underachiever', 'relegation']) {
      expect(byCategory[category], isNotNull, reason: category);
      expect(byCategory[category]!.isNotEmpty, isTrue, reason: category);
      for (final article in byCategory[category]!) {
        _expectCleanArticle(article);
        expect(article.competitionId, isNotNull, reason: article.category);
        expect(article.storyId, isNotEmpty);
      }
    }

    final cupFav = collected.where((a) => a.storyId.startsWith('story:cup_fav:')).toList();
    expect(cupFav, isNotEmpty, reason: 'по ходу кубков должны появляться материалы о фаворитах');
    for (final article in cupFav) {
      _expectCleanArticle(article);
      expect(article.category, 'cup');
    }

    final titleGroups = <String, List<NewsArticle>>{};
    for (final article in byCategory['title_race']!) {
      titleGroups.putIfAbsent(article.storyId, () => []).add(article);
    }
    final userTitleStories = titleGroups.entries
        .where((entry) => entry.key.startsWith('story:title:league:eng_premier:'))
        .toList();
    expect(userTitleStories, isNotEmpty, reason: 'должна быть гонка в лиге пользователя');
    final userTitle = userTitleStories.first.value;
    expect(userTitle.length, greaterThanOrEqualTo(2));
    expect(userTitle.map((a) => a.outletId).toSet().length, userTitle.length);
    expect(userTitle.map((a) => a.tone).toSet().length, greaterThanOrEqualTo(2));
    expect(userTitle.every((a) => a.competitionId == 'league:eng_premier'), isTrue);

    final overStories = <String, List<NewsArticle>>{};
    for (final article in byCategory['overachiever']!) {
      overStories.putIfAbsent(article.storyId, () => []).add(article);
    }
    final multiOver = overStories.values.where((group) => group.length >= 2).toList();
    expect(multiOver, isNotEmpty, reason: 'у сенсации должны быть позитивный и скептический взгляды');
    expect(multiOver.first.map((a) => a.outletId).toSet().length, multiOver.first.length);

    final underStories = <String, List<NewsArticle>>{};
    for (final article in byCategory['underachiever']!) {
      underStories.putIfAbsent(article.storyId, () => []).add(article);
    }
    final multiUnder = underStories.values.where((group) => group.length >= 2).toList();
    expect(multiUnder, isNotEmpty, reason: 'у кризиса должны быть тревожный и спокойный взгляды');

    // Борьба за выживание — только там, где в игре реально есть зона вылета.
    expect(
      byCategory['relegation']!.every((a) =>
          a.competitionId == 'league:eng_premier' ||
          a.competitionId == 'league:eng_championship' ||
          a.competitionId == 'league:esp_la_liga' ||
          a.competitionId == 'league:esp_la_liga_2'),
      isTrue,
    );
  });

  test('итоги сезона: чемпион, призёры, бомбардир и разные взгляды для лиги пользователя', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 7);
    CareerEngine.advanceToEndOfSeason(data, state);
    expect(CareerEngine.isSeasonFinished(data, state), isTrue);

    final reviews = state.newsFeed.where((a) => a.category == 'season_review').toList();
    expect(reviews.length, greaterThanOrEqualTo(4));
    for (final article in reviews) {
      _expectCleanArticle(article);
      expect(article.competitionId, isNotNull);
      expect(article.storyId, startsWith('story:season_review:'));
      final isRelegatingLeague =
          article.competitionId == 'league:eng_premier' ||
          article.competitionId == 'league:eng_championship' ||
          article.competitionId == 'league:esp_la_liga' ||
          article.competitionId == 'league:esp_la_liga_2';
      if (!isRelegatingLeague) {
        expect(article.body.contains('покидают лигу'), isFalse, reason: article.body);
        expect(article.lead.contains('покидают лигу'), isFalse, reason: article.lead);
      }
    }
    final userStoryId = 'story:season_review:league:eng_premier:${state.season}';
    final userReview = reviews.where((a) => a.storyId == userStoryId).toList();
    expect(userReview.length, 2);
    expect(userReview.map((a) => a.outletId).toSet().length, 2);
    expect(userReview.map((a) => a.tone).toSet(), containsAll(['neutral', 'analytical']));
    expect(userReview.any((a) => a.lead.contains('чемпион') || a.lead.contains('титул') || a.lead.contains('первом месте')), isTrue);
  });
}
