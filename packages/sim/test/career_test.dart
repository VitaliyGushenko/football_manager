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

Map<String, dynamic> _readJson(Directory root, String path) {
  return (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();
}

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

void main() {
  late Directory root;
  late GameData data;
  const arsenalId = 'club:eng_arsenal';
  const premierLeagueId = 'league:eng_premier';

  setUpAll(() {
    root = _projectRoot();
    data = _loadData(root);
  });

  CareerState newCareer({String clubId = arsenalId}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 1,
      );

  test('CareerState.create создаёт карьеру на 1 июля 2025', () {
    final state = newCareer();
    expect(state.clubId, arsenalId);
    expect(isoDate(state.date), '2025-07-01');
    expect(state.season, '2025/26');
    expect(state.results, isEmpty);
    expect(state.players.length, data.allPlayers.length);
    expect(data.freeAgents, isNotEmpty);
    expect(state.players.values.where((p) => p.clubId == null).length, data.freeAgents.length);
    expect(state.clubs.length, 236);
    expect(state.players.values.where((p) => p.clubId == arsenalId).length, inInclusiveRange(25, 30));
    expect(state.inbox, hasLength(1));
    expect(state.inbox.first.category, 'board');
    expect(state.inbox.first.requiresAction, isTrue);
    expect(state.newsFeed, hasLength(1));
    expect(state.newsFeed.first.category, 'club');
    expect(state.newsFeed.first.headline, contains('Arsenal'));
    expect(state.unreadInboxCount, 1);
    expect(state.unreadNewsCount, 1);
    expect(state.objectiveText, isNotEmpty);
    expect(state.boardConfidence, 65);
  });

  test('CareerState переживает SaveCodec encode/decode', () {
    final state = newCareer();
    state.results['fixture:test'] = const FixtureResult(homeScore: 2, awayScore: 1);
    state.players.values.first.morale = 77.5;
    state.players.values.first.injuryWeeks = 2;
    state.addArticle(
      category: 'test',
      headline: 'Заголовок',
      lead: 'Лид',
      body: 'Текст',
      outletId: 'test_outlet',
      storyId: 'story:1',
      tone: 'positive',
      importance: 2,
      isRumor: true,
      confidence: 0.6,
      relatedClubIds: [arsenalId],
    );
    state.addInboxMessage(
      category: 'board',
      title: 'Письмо совета',
      body: 'Важно',
      requiresAction: true,
      actionType: 'board',
      targetId: 'board:1',
    );
    state.mediaMemory
      ..rememberTemplate('tpl:1')
      ..rememberQuestion('q:1')
      ..rememberStory('story:1')
      ..pressure = 42;
    state.mediaMemory.topicCooldowns['press'] = '2025-09-01';
    state.date = DateTime(2025, 8, 20);

    final encoded = SaveCodec.encode(state);
    final restored = SaveCodec.decode(encoded);

    expect(restored.coachName, state.coachName);
    expect(restored.coachNationality, 'Россия');
    expect(restored.clubId, arsenalId);
    expect(isoDate(restored.date), '2025-08-20');
    expect(restored.results['fixture:test']?.homeScore, 2);
    expect(restored.results['fixture:test']?.awayScore, 1);
    expect(restored.players.values.first.morale, 77.5);
    expect(restored.players.values.first.injuryWeeks, 2);
    expect(restored.newsFeed.first.headline, 'Заголовок');
    expect(restored.newsFeed.first.lead, 'Лид');
    expect(restored.newsFeed.first.outletId, 'test_outlet');
    expect(restored.newsFeed.first.storyId, 'story:1');
    expect(restored.newsFeed.first.importance, 2);
    expect(restored.newsFeed.first.isRumor, isTrue);
    expect(restored.newsFeed.first.confidence, 0.6);
    expect(restored.newsFeed.first.relatedClubIds, [arsenalId]);
    expect(restored.inbox.first.title, 'Письмо совета');
    expect(restored.inbox.first.requiresAction, isTrue);
    expect(restored.inbox.first.actionType, 'board');
    expect(restored.inbox.first.targetId, 'board:1');
    expect(restored.mediaMemory.recentTemplateIds, ['tpl:1']);
    expect(restored.mediaMemory.recentQuestionIds, ['q:1']);
    expect(restored.mediaMemory.recentStoryIds, ['story:1']);
    expect(restored.mediaMemory.pressure, 42);
    expect(restored.mediaMemory.topicCooldowns['press'], '2025-09-01');
    expect(restored.nextNewsId, state.nextNewsId);
    expect(restored.nextInboxId, state.nextInboxId);
    expect(SaveCodec.encode(restored), encoded);
  });

  test('миграция v11: старый общий инбокс делится на входящие и архив новостей', () {
    final state = newCareer();
    final json = (jsonDecode(SaveCodec.encode(state)) as Map).cast<String, dynamic>();
    // Приводим карту к формату v11: один список inbox со старыми записями.
    json['schemaVersion'] = 11;
    json.remove('newsFeed');
    json.remove('nextInboxId');
    json.remove('mediaMemory');
    json['inbox'] = [
      {
        'id': 'news:4',
        'date': '2025-08-01',
        'category': 'transfer',
        'title': 'Трансфер: игрок перешёл в клуб',
        'body': 'Сумма сделки — €10M.',
        'isRead': false,
      },
      {
        'id': 'news:3',
        'date': '2025-07-31',
        'category': 'match',
        'title': 'Победа над соперником (2:0)',
        'body': 'Голы: игрок.',
        'isRead': true,
      },
      {
        'id': 'news:2',
        'date': '2025-07-30',
        'category': 'board',
        'title': 'Совет директоров: цель на сезон',
        'body': 'Цель — топ-4.',
        'isRead': false,
      },
      {
        'id': 'news:1',
        'date': '2025-07-29',
        'category': 'contract',
        'title': 'Истекли контракты',
        'body': 'Клуб покинули свободные агенты.',
        'isRead': true,
      },
    ];
    json['nextNewsId'] = 5;

    final migrated = SaveCodec.decodeMap(json);
    expect(CareerState.schemaVersion, 21);
    expect(migrated.inbox, hasLength(2));
    expect(migrated.inbox.map((m) => m.category), ['board', 'contract']);
    expect(migrated.inbox.first.title, 'Совет директоров: цель на сезон');
    expect(migrated.inbox.first.requiresAction, isTrue);
    expect(migrated.inbox.first.id, startsWith('inbox:'));
    expect(migrated.inbox.last.isRead, isTrue);
    expect(migrated.newsFeed, hasLength(2));
    expect(migrated.newsFeed.map((a) => a.category), ['transfer', 'match']);
    expect(migrated.newsFeed.first.headline, 'Трансфер: игрок перешёл в клуб');
    expect(migrated.newsFeed.first.body, 'Сумма сделки — €10M.');
    expect(migrated.newsFeed.first.outletId, 'archive');
    expect(migrated.newsFeed.first.id, 'news:4');
    expect(migrated.newsFeed.last.isRead, isTrue);
    expect(migrated.newsFeed.any((a) => a.id == 'news:0' || a.id == 'news:1'), isFalse);
    // Счётчики продолжают нумерацию без коллизий.
    final nextArticle = migrated.addArticle(category: 'test', headline: 'Новая', body: 'Текст');
    expect(nextArticle.id, 'news:5');
    final nextMessage = migrated.addInboxMessage(category: 'board', title: 'Новое письмо', body: 'Текст');
    expect(nextMessage.id, 'inbox:3');
    expect(migrated.unreadNewsCount, 2);
    expect(migrated.unreadInboxCount, 2);
  });

  test('SaveCodec отклоняет сохранение из будущей версии', () {
    expect(
      () => SaveCodec.decodeMap({'schemaVersion': SaveCodec.currentVersion + 1}),
      throwsFormatException,
    );
    expect(() => SaveCodec.decodeMap({'schemaVersion': 0}), throwsFormatException);
  });

  test('стартовая таблица АПЛ содержит 20 клубов с нулями', () {
    final state = newCareer();
    final table = LeagueTable.compute(data, state, premierLeagueId);
    expect(table, hasLength(20));
    expect(table.every((row) => row.played == 0 && row.points == 0), isTrue);
  });

  test('MatchEngine симулирует матч детерминированно и заполняет отчёт', () {
    final state = newCareer();
    final fixture = data.fixturesOfClub(arsenalId).first;
    final report1 = MatchEngine.simulate(data: data, state: state, fixture: fixture, detailed: true);
    final report2 = MatchEngine.simulate(data: data, state: state, fixture: fixture, detailed: true);

    expect(report1.homeScore, report2.homeScore);
    expect(report1.awayScore, report2.awayScore);
    expect(report1.events.length, report2.events.length);
    expect(report1.homeScore, greaterThanOrEqualTo(0));
    expect(report1.awayScore, greaterThanOrEqualTo(0));
    expect(report1.homeLineup, hasLength(11));
    expect(report1.awayLineup, hasLength(11));
    expect(report1.events.any((e) => e.type == MatchEventType.halftime), isTrue);
    expect(report1.events.last.type, MatchEventType.fulltime);
    expect(report1.stats.homePossession + report1.stats.awayPossession, 100);
    expect(report1.ratings.length, 22);
    expect(report1.motmPlayerId, isNotNull);
    expect(report1.ratings, contains(report1.motmPlayerId));
    expect(report1.ratings.values.every((r) => r >= 4.5 && r <= 9.9), isTrue);
    final goals = report1.events.where((e) => e.type == MatchEventType.goal).length;
    expect(goals, report1.homeScore + report1.awayScore);
  });

  test('быстрый матч ИИ не считает оценки игроков', () {
    final state = newCareer();
    final fixture = data.fixturesOfLeague(premierLeagueId).firstWhere(
      (f) => f.homeClubId != arsenalId && f.awayClubId != arsenalId,
    );
    final report = MatchEngine.simulate(data: data, state: state, fixture: fixture);
    expect(report.ratings, isEmpty);
    expect(report.motmPlayerId, isNull);
    expect(report.events.any((e) => e.type == MatchEventType.fulltime), isTrue);
  });

  test('advanceOneDay двигает дату и симулирует матчи дня', () {
    final state = newCareer(clubId: 'club:eng_birmingham_city');
    // Первый матч Чемпионшипа — 8 августа 2025 (Бирмингем — Ипсвич).
    final firstFixtureDate = DateTime.parse(data.fixturesOfClub(state.clubId).first.date);
    DaySummary? matchDay;
    while (isoDate(state.date).compareTo(isoDate(firstFixtureDate)) < 0) {
      final summary = CareerEngine.advanceOneDay(data, state);
      if (summary.userMatch != null) matchDay = summary;
    }
    expect(matchDay, isNotNull);
    expect(isoDate(state.date), isoDate(firstFixtureDate));
    expect(state.results, isNotEmpty);
    expect(matchDay!.fixturesPlayed, greaterThan(0));
    expect(matchDay.userMatch!.homeClubId, state.clubId);
    expect(state.newsFeed.any((item) => item.category == 'match'), isTrue);
  });

  test('advanceToNextUserMatch доигрывает до ближайшего матча Арсенала', () {
    final state = newCareer();
    final next = CareerEngine.nextUserFixture(data, state);
    expect(next, isNotNull);

    final result = CareerEngine.advanceToNextUserMatch(data, state);
    expect(result.userMatch, isNotNull);
    expect(result.seasonFinished, isFalse);
    expect(isoDate(state.date), next!.date);
    expect(result.daysAdvanced, greaterThan(0));

    final report = result.userMatch!;
    expect(report.homeClubId == arsenalId || report.awayClubId == arsenalId, isTrue);
    expect(report.ratings, isNotEmpty);

    final starters = report.homeClubId == arsenalId ? report.homeLineup : report.awayLineup;
    for (final id in starters) {
      final ps = state.players[id]!;
      expect(ps.appearances, 1);
      expect(ps.fitness, lessThan(100));
    }

    final table = CareerEngine.tableFor(data, state, premierLeagueId);
    final arsenalRow = table.firstWhere((row) => row.clubId == arsenalId);
    expect(arsenalRow.played, 1);
    final totalPlayed = table.fold<int>(0, (sum, row) => sum + row.played);
    expect(totalPlayed, inInclusiveRange(2, 20));
    expect(totalPlayed.isEven, isTrue);
  });

  test('полный сезон доигрывается, таблицы согласованы и результативность реалистична', () {
    final initialOverall = {for (final player in data.allPlayers) player.id: player.overall};
    final state = newCareer();
    final sw = Stopwatch()..start();
    final result = CareerEngine.advanceToEndOfSeason(data, state);
    sw.stop();

    expect(result.seasonFinished, isTrue);
    // 3 792 матча лиг + 203 матча национальных кубков + 3×189 матчей еврокубков.
    expect(state.results.length, 5046);
    expect(state.inbox.length, lessThanOrEqualTo(100));
    expect(state.newsFeed.length, lessThanOrEqualTo(400));
    expect(state.inbox.every((m) => m.id.startsWith('inbox:')), isTrue);
    expect(state.newsFeed.every((a) => a.id.startsWith('news:')), isTrue);
    // Щедрый предел только для грубой защиты от деградации: на медленных
    // CI-раннерах полный сезон может занимать больше минуты. Целевой ориентир
    // по производительности — 15–20 с на рабочей машине.
    expect(sw.elapsed, lessThan(const Duration(seconds: 180)), reason: 'симуляция сезона слишком медленная: ${sw.elapsed}');

    var totalGoals = 0;
    for (final entry in state.results.entries) {
      totalGoals += entry.value.homeScore + entry.value.awayScore;
      expect(entry.value.homeScore, inInclusiveRange(0, 12), reason: entry.key);
      expect(entry.value.awayScore, inInclusiveRange(0, 12), reason: entry.key);
    }
    final goalsPerMatch = totalGoals / state.results.length;
    expect(goalsPerMatch, inInclusiveRange(2.0, 3.6), reason: 'голов за матч: $goalsPerMatch');

    // Статистика игроков всех клубов: голы сходятся с протоколами, игровое время учтено.
    var playerGoals = 0;
    for (final entry in state.players.entries) {
      final ps = entry.value;
      playerGoals += ps.goals;
      if (ps.clubId != null && ps.appearances > 0) {
        expect(ps.minutesPlayed, inInclusiveRange(1, 90 * ps.appearances), reason: entry.key);
        expect(ps.ratingCount, ps.appearances, reason: entry.key);
        expect(ps.averageRating, inInclusiveRange(4.5, 9.9), reason: entry.key);
      }
    }
    expect(playerGoals, totalGoals, reason: 'Голы игроков должны совпадать с голами в матчах');

    final aiWithMinutes = data.allPlayers
        .where((p) => p.clubId != null && p.clubId != arsenalId && state.players[p.id]!.minutesPlayed > 0)
        .length;
    expect(aiWithMinutes, greaterThan(100), reason: 'Минуты должны учитываться у игроков всех клубов');
    final aiChanged = data.allPlayers
        .where((p) => p.clubId != null && p.clubId != arsenalId && p.overall != initialOverall[p.id])
        .length;
    expect(aiChanged, greaterThan(0), reason: 'Игроки клубов ИИ должны развиваться по ходу сезона');
    final arsenalMatches = data.fixturesOfClub(arsenalId).where((f) => state.results.containsKey(f.id)).length;
    expect(state.clubState(arsenalId)!.matchesPlayed, arsenalMatches);

    // У клубов ИИ есть ротация состава, карточки и дисквалификации.
    var aiClubsWithRotation = 0;
    for (final club in data.clubs) {
      if (club.id == arsenalId) continue;
      final starters = data.playersOfClub(club.id).where((p) => state.players[p.id]!.starts > 0).length;
      if (starters > 11) aiClubsWithRotation++;
    }
    expect(aiClubsWithRotation, greaterThanOrEqualTo(80), reason: 'Клубы ИИ должны ротировать состав');
    final aiRedCards = state.players.values
        .where((ps) => ps.clubId != null && ps.clubId != arsenalId && ps.redCards > 0)
        .length;
    expect(aiRedCards, greaterThan(0), reason: 'Красные карточки должны учитываться у игроков ИИ');

    for (final league in data.leagues) {
      final fixtures = data.fixturesOfLeague(league.id);
      final table = LeagueTable.compute(data, state, league.id);
      final n = league.clubIds.length;
      expect(table, hasLength(n));
      expect(table.fold<int>(0, (s, r) => s + r.played), fixtures.length * 2, reason: league.id);
      expect(table.fold<int>(0, (s, r) => s + r.goalsFor), totalGoalsForLeague(state, fixtures), reason: league.id);
      final gamesPerClub = league.id == 'league:sco_premiership' ? 33 : 2 * (n - 1);
      expect(table.every((r) => r.played == gamesPerClub), isTrue, reason: league.id);
      // Сумма очков = 3 за каждый матч с победителем + 2 за каждую ничью.
      var draws = 0;
      for (final f in fixtures) {
        final res = state.results[f.id]!;
        if (res.homeScore == res.awayScore) draws++;
      }
      final expectedPoints = 3 * (fixtures.length - draws) + 2 * draws;
      expect(table.fold<int>(0, (s, r) => s + r.points), expectedPoints, reason: league.id);
      expect(table.map((r) => r.clubId).toSet().length, n, reason: league.id);
    }
  });
}

int totalGoalsForLeague(CareerState state, List<Fixture> fixtures) {
  var total = 0;
  for (final fixture in fixtures) {
    final res = state.results[fixture.id]!;
    total += res.homeScore + res.awayScore;
  }
  return total;
}
