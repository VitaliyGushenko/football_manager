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

CareerState _newCareer(GameData data, {int seed = 7}) => CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: seed,
    );

void main() {
  late Directory root;
  late GameData baseData;

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  test('каталог изданий: уникальные id, авторы и осмысленные названия', () {
    expect(NewsOutlets.all.length, greaterThanOrEqualTo(12));
    final ids = NewsOutlets.all.map((outlet) => outlet.id).toList();
    expect(ids.toSet().length, ids.length);
    for (final outlet in NewsOutlets.all) {
      expect(outlet.name, isNotEmpty);
      expect(outlet.tagline, isNotEmpty);
      if (outlet.id != 'archive') expect(outlet.authors, isNotEmpty, reason: outlet.id);
    }
    expect(NewsOutlets.resolve('unknown'), same(NewsOutlets.clubPress));
    expect(NewsOutlets.resolve('tactical_board').kind, NewsOutletKind.analytical);
  });

  test('матч пользователя: несколько изданий и углов в одном сюжете без повторов и сырых слотов', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data);
    final result = CareerEngine.advanceToNextUserMatch(data, state);
    final report = result.userMatch!;
    final storyId = 'story:match:${report.fixtureId}';
    final story = state.newsFeed.where((article) => article.storyId == storyId).toList();
    expect(story.length, greaterThanOrEqualTo(3));
    expect(story.every((article) => article.category == 'match'), isTrue);
    expect(story.every((article) => article.fixtureId == report.fixtureId), isTrue);
    expect(story.every((article) => article.importance == 3), isTrue);
    expect(story.every((article) => article.headline.isNotEmpty), isTrue);
    expect(story.every((article) => article.lead.isNotEmpty), isTrue);
    expect(story.every((article) => article.authorName.isNotEmpty), isTrue);
    expect(story.every((article) => article.body.contains('\n\n')), isTrue);

    final outletIds = story.map((article) => article.outletId).toSet();
    expect(outletIds.length, story.length, reason: 'каждое издание даёт свой угол');
    expect(outletIds, contains('tactical_board'));
    final tones = story.map((article) => article.tone).toSet();
    expect(tones, contains('neutral'));
    expect(tones, contains('analytical'));
    expect(tones.any((tone) => tone == 'positive' || tone == 'negative' || tone == 'hype' || tone == 'alarm'), isTrue);

    final placeholder = RegExp(r'\{[a-zA-Z]+\}');
    for (final article in story) {
      expect(placeholder.hasMatch(article.headline), isFalse, reason: article.headline);
      expect(placeholder.hasMatch(article.lead), isFalse, reason: article.lead);
      expect(placeholder.hasMatch(article.body), isFalse, reason: article.body);
      expect(article.body.contains('был(а)'), isFalse);
    }

    // Передовица — итоговый отчёт о матче пользователя, а не случайный обзор.
    final main = NewsEngine.frontPageArticle(state.newsFeed)!;
    expect(main.storyId, storyId);
    expect(main.tone, 'neutral');
    expect(state.newsFeed.first.storyId, storyId);
    expect(state.mediaMemory.recentTemplateIds, isNotEmpty);
  });

  test('обзор тура: у тура пользовательской лиги есть два взгляда от разных изданий', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 9);
    Story? found;
    for (var i = 0; i < 70 && found == null; i++) {
      CareerEngine.advanceOneDay(data, state);
      final roundups = state.newsFeed.where((article) =>
          article.category == 'roundup' &&
          article.competitionId == 'league:eng_premier' &&
          article.storyId.isNotEmpty).toList();
      if (roundups.isNotEmpty) {
        final storyId = roundups.first.storyId;
        final group = state.newsFeed.where((article) => article.storyId == storyId).toList();
        if (group.length >= 2) {
          found = Story(storyId, group);
        }
      }
    }
    expect(found, isNotNull, reason: 'за 70 дней должен появиться обзор завершённого тура АПЛ');
    final group = found!.articles;
    expect(group.every((article) => article.category == 'roundup'), isTrue);
    expect(group.every((article) => article.lead.isNotEmpty && article.body.contains('\n\n')), isTrue);
    expect(group.map((article) => article.outletId).toSet().length, greaterThanOrEqualTo(2));
    expect(group.every((article) => article.importance >= 1 && article.importance <= 3), isTrue);
    final placeholder = RegExp(r'\{[a-zA-Z]+\}');
    expect(group.any((article) => placeholder.hasMatch(article.headline) || placeholder.hasMatch(article.body)), isFalse);
    expect(group.any((article) => article.headline.contains('тур') || article.headline.contains('Тур') ||
        article.headline.contains('обзор') || article.headline.contains('Обзор') ||
        article.headline.contains('итоги') || article.headline.contains('Итоги') ||
        article.headline.contains('разбор') || article.headline.contains('Разбор')), isTrue);
  });

  test('генератор детерминирован при одинаковом сиде и не дублирует сюжет при повторном вызове', () {
    final dataA = baseData.cloneForCareer();
    final dataB = baseData.cloneForCareer();
    final stateA = _newCareer(dataA, seed: 42);
    final stateB = _newCareer(dataB, seed: 42);
    CareerEngine.advanceToNextUserMatch(dataA, stateA);
    CareerEngine.advanceToNextUserMatch(dataB, stateB);
    final jsonA = jsonEncode(stateA.newsFeed.map((article) => article.toJson()).toList());
    final jsonB = jsonEncode(stateB.newsFeed.map((article) => article.toJson()).toList());
    expect(jsonA, jsonB);

    // Повторная обработка того же матча не создаёт дубликатов сюжета.
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 5);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final report = MatchEngine.simulate(data: data, state: state, fixture: fixture, detailed: true);
    final before = state.newsFeed.length;
    final first = NewsEngine.processDay(
      data,
      state,
      date: parseIsoDate(fixture.date),
      matches: [MatchDayResult(fixture: fixture, report: report)],
      includeRoundReviews: false,
    );
    expect(first, isNotEmpty);
    final second = NewsEngine.processDay(
      data,
      state,
      date: parseIsoDate(fixture.date),
      matches: [MatchDayResult(fixture: fixture, report: report)],
      includeRoundReviews: false,
    );
    expect(second, isEmpty);
    expect(state.newsFeed.length, before + first.length);
  });

  test('длинная дистанция: лента разнообразна, без сырых шаблонов и переполнения истории', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 13);
    final seenIds = <String>{};
    final collected = <NewsArticle>[];
    for (var i = 0; i < 90; i++) {
      final summary = CareerEngine.advanceOneDay(data, state);
      for (final article in summary.news) {
        if (seenIds.add(article.id)) collected.add(article);
      }
    }
    final serious = collected
        .where((article) => article.category == 'match' || article.category == 'roundup')
        .toList();
    expect(serious.length, greaterThanOrEqualTo(60));
    expect(serious.map((article) => article.outletId).toSet().length, greaterThanOrEqualTo(6));
    expect(serious.map((article) => article.tone).toSet().length, greaterThanOrEqualTo(4));
    final placeholder = RegExp(r'\{[a-zA-Z]+\}');
    final headlines = <String>{};
    for (final article in serious) {
      expect(article.headline.trim(), isNotEmpty);
      expect(article.lead.trim(), isNotEmpty);
      expect(article.body.contains('\n\n'), isTrue);
      expect(placeholder.hasMatch(article.headline), isFalse, reason: article.headline);
      expect(placeholder.hasMatch(article.body), isFalse, reason: article.body);
      expect(article.authorName, isNotEmpty);
      headlines.add(article.headline);
    }
    expect(headlines.length / serious.length, greaterThan(0.65));
    expect(state.newsFeed.length, lessThanOrEqualTo(400));
    expect(state.mediaMemory.recentTemplateIds.length, greaterThan(20));
  });
}

class Story {
  const Story(this.id, this.articles);
  final String id;
  final List<NewsArticle> articles;
}
