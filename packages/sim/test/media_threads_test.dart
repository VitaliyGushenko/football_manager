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
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
  );
}

CareerState _newCareer(GameData data, {int seed = 31}) => CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: seed,
    );

Fixture _fixture({
  required String id,
  required String homeId,
  required String awayId,
  required String date,
  int round = 1,
  String roundLabel = 'Тур 1',
}) =>
    Fixture(
      id: id,
      leagueId: 'league:eng_premier',
      season: '2025/26',
      round: round,
      roundLabel: roundLabel,
      date: date,
      time: '20:00',
      homeClubId: homeId,
      awayClubId: awayId,
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );

MatchReport _report({
  required String fixtureId,
  required String homeId,
  required String awayId,
  required String homeName,
  required String awayName,
  required int homeScore,
  required int awayScore,
  List<String> homeLineup = const [],
}) =>
    MatchReport(
      fixtureId: fixtureId,
      homeClubId: homeId,
      awayClubId: awayId,
      homeClubName: homeName,
      awayClubName: awayName,
      homeScore: homeScore,
      awayScore: awayScore,
      events: const [],
      stats: MatchStats.fromJson(const {}),
      ratings: const {},
      homeLineup: homeLineup,
      awayLineup: const [],
      motmPlayerId: null,
      motmPlayerName: null,
      detailed: true,
    );

void main() {
  late Directory root;
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';
  const burnleyId = 'club:eng_burnley';

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  test('NewsArticle JSON: threadId и источники сохраняются, старые сейвы читаются с дефолтами', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data);
    final article = state.addArticle(
      category: 'media',
      headline: 'Заголовок',
      lead: 'Лид',
      body: 'Текст материала',
      outletId: 'football_herald',
      threadId: 'thread:promise:attacking_football',
      sourceConferenceId: 'press:7',
      sourceQuestionId: 'pre:style#1',
      sourceAnswerId: 'confident',
      relatedPlayerIds: const [],
    );
    final json = article.toJson();
    final restored = NewsArticle.fromJson(json);
    expect(restored.threadId, 'thread:promise:attacking_football');
    expect(restored.sourceConferenceId, 'press:7');
    expect(restored.sourceQuestionId, 'pre:style#1');
    expect(restored.sourceAnswerId, 'confident');

    final legacy = Map<String, dynamic>.from(json)
      ..remove('threadId')
      ..remove('sourceConferenceId')
      ..remove('sourceQuestionId')
      ..remove('sourceAnswerId');
    final old = NewsArticle.fromJson(legacy);
    expect(old.threadId, isEmpty);
    expect(old.sourceConferenceId, isNull);
    expect(old.sourceQuestionId, isNull);
    expect(old.sourceAnswerId, isNull);
  });

  test('MediaMemory: сюжетные цепочки, лимиты, дедупликация и JSON', () {
    final memory = MediaMemory();
    for (var i = 0; i < 10; i++) {
      memory.rememberThreadArticle(
        threadId: 'thread:t1',
        articleId: 'a$i',
        headline: 'Заголовок $i',
        date: '2025-07-0${(i % 9) + 1}',
        outletId: 'football_herald',
        category: 'media',
      );
    }
    expect(memory.threads['thread:t1']!.length, MediaMemory.maxThreadRefs);
    expect(memory.threads['thread:t1']!.first.articleId, 'a9');
    memory.rememberThreadArticle(
      threadId: 'thread:t1',
      articleId: 'a4',
      headline: 'Обновлённый заголовок 4',
      date: '2025-07-09',
      outletId: 'match_center',
      category: 'media',
    );
    expect(memory.threads['thread:t1']!.first.articleId, 'a4');
    expect(memory.threads['thread:t1']!.where((r) => r.articleId == 'a4').length, 1);
    expect(
      memory.threadRefs('thread:t1', excludeArticleId: 'a4').any((r) => r.articleId == 'a4'),
      isFalse,
    );

    for (var i = 0; i < MediaMemory.maxThreads + 5; i++) {
      memory.rememberThreadArticle(
        threadId: 'thread:bulk$i',
        articleId: 'b$i',
        headline: 'Bulk $i',
        date: '2025-07-01',
        outletId: 'tribuna',
        category: 'media',
      );
    }
    expect(memory.threads.length, MediaMemory.maxThreads);
    expect(memory.threads.containsKey('thread:bulk${MediaMemory.maxThreads + 4}'), isTrue);

    final restored = MediaMemory.fromJson(jsonDecode(jsonEncode(memory.toJson())) as Map<String, dynamic>);
    expect(restored.threads.length, memory.threads.length);
    expect(
      restored.threadRefs('thread:t1').map((r) => '${r.articleId}|${r.articleId == 'a4' ? r.outletId : ''}').toList(),
      memory.threadRefs('thread:t1').map((r) => '${r.articleId}|${r.articleId == 'a4' ? r.outletId : ''}').toList(),
    );
    final legacy = MediaMemory.fromJson({'pressure': 12});
    expect(legacy.threads, isEmpty);
    expect(legacy.pressure, 12);
  });

  test('CareerState.addArticle: автоцепочки слухов, переходов, дебютов и травм, сейв/загрузка', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data);
    final playerId = state.players.entries.firstWhere((e) => e.value.clubId == arsenalId).key;
    final rumor = state.addArticle(
      category: 'transfer',
      headline: 'Слухи: интерес к игроку',
      body: 'Текст слуха',
      outletId: 'transfer_radar',
      storyId: 'story:rumor:$playerId:2025:w',
      isRumor: true,
      confidence: 0.6,
      relatedPlayerIds: [playerId],
    );
    expect(rumor.threadId, 'thread:transfer:$playerId');
    final transfer = state.addArticle(
      category: 'transfer',
      headline: 'Переход состоялся',
      body: 'Текст перехода',
      outletId: 'football_herald',
      storyId: 'story:transfer:stage4',
      relatedPlayerIds: [playerId],
    );
    expect(transfer.threadId, 'thread:transfer:$playerId');
    expect(
      state.mediaMemory.threadRefs(transfer.threadId, excludeArticleId: transfer.id).map((r) => r.articleId).toList(),
      [rumor.id],
    );
    final debut = state.addArticle(
      category: 'club',
      headline: 'Дебют',
      body: 'Текст дебюта',
      outletId: 'club',
      storyId: 'story:debut:$playerId:fixture:x',
      relatedPlayerIds: [playerId],
    );
    expect(debut.threadId, 'thread:transfer:$playerId');
    final injury = state.addArticle(
      category: 'injury',
      headline: 'Травма',
      body: 'Текст травмы',
      outletId: 'club',
      storyId: 'story:injury:$playerId:w4',
      relatedPlayerIds: [playerId],
    );
    expect(injury.threadId, 'thread:injury:$playerId');
    final digest = state.addArticle(
      category: 'transfer',
      headline: 'Дайджест',
      body: 'Текст дайджеста',
      outletId: 'world_football',
      storyId: 'story:transfer_digest:x',
      relatedPlayerIds: [playerId, '$playerId:2'],
    );
    expect(digest.threadId, isEmpty);
    expect(state.mediaMemory.threads[transfer.threadId]!.length, 3);

    final restored = CareerState.fromJson(jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>);
    final restoredRumor = restored.newsFeed.firstWhere((a) => a.id == rumor.id);
    expect(restoredRumor.threadId, 'thread:transfer:$playerId');
    expect(restored.mediaMemory.threads[transfer.threadId]!.length, 3);
    expect(
      restored.mediaMemory.threads[transfer.threadId]!.first.articleId,
      debut.id,
    );
  });

  test('обещание, конференция, материалы прессы и исполнение связаны одним сюжетом', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 51);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final conference = PressConference.beforeMatch(data, state, fixture);
    final question = conference.questions.first;
    final response = PressResponseRecord(
      questionId: question.id,
      topic: question.topic,
      topicLabel: question.topicLabel,
      questionText: question.text,
      journalistName: question.journalistName,
      outletId: question.outletId,
      answerId: 'stage4:confident',
      answerText: 'Будем играть в атакующий футбол.',
      tone: PressTones.confident,
      reaction: 'Реакция прессы.',
      promise: PressPromises.attackingFootball,
    );
    final record = PressConference.complete(state, conference, [response]);
    final promise = state.pressMemory.latestPromise!;
    expect(promise.key, PressPromises.attackingFootball);
    expect(promise.conferenceId, record.id);
    expect(promise.questionId, question.id);
    expect(promise.answerId, 'stage4:confident');

    final articles = PressNewsEngine.processPending(data, state, date: parseIsoDate(fixture.date));
    expect(articles, isNotEmpty);
    final threadId = 'thread:promise:${PressPromises.attackingFootball}';
    for (final article in articles) {
      expect(article.threadId, threadId);
      expect(article.sourceConferenceId, record.id);
      expect(article.sourceQuestionId, question.id);
      expect(article.sourceAnswerId, 'stage4:confident');
    }
    expect(
      state.mediaMemory.threadRefs(threadId).map((r) => r.articleId).toSet(),
      articles.map((a) => a.id).toSet(),
    );

    final resolved = PressPromiseEngine.evaluate(
      data,
      state,
      parseIsoDate(fixture.date).add(const Duration(days: 40)),
    );
    expect(resolved, 1);
    expect(promise.status, isNot(PressPromise.active));
    final followUp = state.newsFeed.first;
    expect(followUp.threadId, threadId);
    expect(followUp.sourceConferenceId, record.id);
    expect(followUp.sourceQuestionId, question.id);
    expect(followUp.sourceAnswerId, 'stage4:confident');
    final refs = state.mediaMemory.threadRefs(threadId);
    expect(refs.first.articleId, followUp.id);
    expect(refs.length, greaterThanOrEqualTo(articles.length + 1));

    // Конференция без обещания даёт сюжет по матчу.
    final plainFixture = _fixture(
      id: 'fixture:stage4_plain',
      homeId: arsenalId,
      awayId: burnleyId,
      date: isoDate(parseIsoDate(fixture.date).add(const Duration(days: 7))),
      round: 2,
      roundLabel: 'Тур 2',
    );
    final plainConference = PressConference.beforeMatch(data, state, plainFixture);
    final plainQuestion = plainConference.questions.first;
    final plainRecord = PressConference.complete(state, plainConference, [
      PressResponseRecord.fromAnswer(plainQuestion, plainQuestion.answers.first),
    ]);
    final plainArticles = PressNewsEngine.processPending(
      data,
      state,
      date: parseIsoDate(plainFixture.date),
    );
    expect(plainArticles, isNotEmpty);
    for (final article in plainArticles) {
      expect(article.threadId, 'thread:press:${plainFixture.id}');
      expect(article.sourceConferenceId, plainRecord.id);
      expect(article.sourceQuestionId, isNotNull);
      expect(article.sourceAnswerId, isNotNull);
    }
  });

  test('MediaEngine.weekly: профили изданий, сюжеты, отсутствие шаблонных дыр и детерминизм', () {
    final dataA = baseData.cloneForCareer();
    final dataB = baseData.cloneForCareer();
    final stateA = _newCareer(dataA, seed: 77);
    final stateB = _newCareer(dataB, seed: 77);
    final scorer = dataA.playersOfClub(arsenalId).first;
    stateA.players[scorer.id]!.goals = 8;
    stateB.players[scorer.id]!.goals = 8;
    for (var i = 0; i < 120; i++) {
      final date = DateTime(2025, 9, 1).add(Duration(days: i));
      final a = MediaEngine.weekly(dataA, stateA, date);
      final b = MediaEngine.weekly(dataB, stateB, date);
      expect(a, b);
    }
    final media = stateA.newsFeed.where((a) => a.category == 'media').toList();
    expect(media.length, greaterThanOrEqualTo(10));
    expect(media.every((a) => a.outletId != 'club' && a.outletId != 'archive'), isTrue);
    final placeholder = RegExp(r'\{[a-zA-Z]+\}');
    var rumors = 0;
    for (final article in media) {
      expect(placeholder.hasMatch('${article.headline}${article.lead}${article.body}'), isFalse);
      if (article.isRumor) {
        rumors++;
        expect(article.outletId, 'transfer_radar');
        expect(article.confidence, isNotNull);
        expect(article.threadId, 'thread:transfer:${scorer.id}');
      } else {
        expect(article.threadId, startsWith('thread:media:'));
      }
      expect(stateA.mediaMemory.threadRefs(article.threadId, excludeArticleId: article.id), isNotEmpty);
    }
    expect(rumors, greaterThan(0));

    final analytical = NewsOutlets.resolve('tactical_board');
    final fan = NewsOutlets.resolve('fan_voice');
    const analyticsTemplate = 'Аналитики разобрали игру {club}: цифры и статистика на стороне тренера';
    const dramaTemplate = 'Шок! Драма и разгром: болельщики в ярости';
    expect(
      NewsOutletStyle.templateAffinity(analytical, analyticsTemplate),
      greaterThan(NewsOutletStyle.templateAffinity(fan, analyticsTemplate)),
    );
    expect(
      NewsOutletStyle.templateAffinity(fan, dramaTemplate),
      greaterThanOrEqualTo(NewsOutletStyle.templateAffinity(analytical, dramaTemplate)),
    );
    expect(
      NewsOutlets.all
          .where((o) => o.id != 'club' && o.id != 'archive')
          .map((o) => o.optimism)
          .toSet()
          .length,
      greaterThan(1),
    );
  });

  test('дебют новичка после перехода продолжает трансферный сюжет', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 61);
    final newcomer = data.playersOfClub(burnleyId).first;
    final ps = state.players[newcomer.id]!;
    ps.clubId = arsenalId;
    ps.appearances = 0;
    ps.starts = 0;
    ps.minutesPlayed = 0;
    ps.goals = 0;
    final today = isoDate(state.date);
    state.transferHistory.add(TransferRecord(
      id: 'transfer:stage4_debut',
      date: today,
      playerId: newcomer.id,
      fromClubId: burnleyId,
      toClubId: arsenalId,
      feeEur: 1000000,
      wageEur: 10000,
      years: 3,
      isLoan: false,
    ));
    final threadId = 'thread:transfer:${newcomer.id}';
    final rumor = state.addArticle(
      category: 'transfer',
      headline: 'Слухи: ${newcomer.shortName} в сфере интересов',
      body: 'Текст слуха',
      outletId: 'transfer_radar',
      storyId: 'story:rumor:${newcomer.id}:w',
      isRumor: true,
      confidence: 0.6,
      relatedPlayerIds: [newcomer.id],
      relatedClubIds: const [burnleyId, arsenalId],
    );
    expect(rumor.threadId, threadId);
    final matchDate = isoDate(parseIsoDate(today).add(const Duration(days: 3)));
    final fixture = _fixture(
      id: 'fixture:stage4_debut',
      homeId: arsenalId,
      awayId: burnleyId,
      date: matchDate,
    );
    final report = _report(
      fixtureId: fixture.id,
      homeId: arsenalId,
      awayId: burnleyId,
      homeName: data.clubById(arsenalId)!.name,
      awayName: data.clubById(burnleyId)!.name,
      homeScore: 1,
      awayScore: 0,
      homeLineup: [newcomer.id],
    );
    PlayerStatsEngine.applyMatch(
      data,
      state,
      report,
      date: parseIsoDate(matchDate),
      fixture: fixture,
    );
    final storyId = 'story:debut:${newcomer.id}:${fixture.id}';
    final debut = state.newsFeed.firstWhere((a) => a.storyId == storyId);
    expect(debut.threadId, threadId);
    expect(
      state.mediaMemory.threadRefs(threadId, excludeArticleId: debut.id).map((r) => r.articleId),
      contains(rumor.id),
    );
    final restored = CareerState.fromJson(jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>);
    expect(restored.newsFeed.firstWhere((a) => a.storyId == storyId).threadId, threadId);
    expect(restored.mediaMemory.threads[threadId]!.map((r) => r.articleId), contains(rumor.id));
  });

  test('тон установки влияет на послематчевые вопросы прессы', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 81);
    final fixture = _fixture(
      id: 'fixture:stage4_talk_post',
      homeId: arsenalId,
      awayId: burnleyId,
      date: '2025-09-12',
    );
    state.date = DateTime(2025, 9, 12);
    final report = _report(
      fixtureId: fixture.id,
      homeId: arsenalId,
      awayId: burnleyId,
      homeName: data.clubById(arsenalId)!.name,
      awayName: data.clubById(burnleyId)!.name,
      homeScore: 2,
      awayScore: 1,
    );
    TeamTalkEngine.applyPreMatchDetailed(data, state, fixture, 'calm');
    final dressingRoom = PressQuestionBank.postMatch.firstWhere((t) => t.topic == 'dressing_room');
    expect(dressingRoom.variantRequires[8], 'talk_context');
    expect(dressingRoom.variantRequires[9], 'talk_positive');
    expect(dressingRoom.variantRequires[10], 'talk_negative');

    var talkQuestions = 0;
    for (var i = 0; i < 120 && talkQuestions == 0; i++) {
      state.date = DateTime(2025, 9, 12).add(Duration(days: i));
      final conference = PressConference.afterMatch(data, state, report);
      for (final question in conference.questions) {
        if (question.topic == 'dressing_room' &&
            const ['post:dressing_room#8', 'post:dressing_room#9', 'post:dressing_room#10']
                .contains(question.id)) {
          talkQuestions++;
        }
      }
    }
    expect(talkQuestions, greaterThan(0));
  });

  test('шаги матчевого дня: статусы, пресса и разбор, отдельная послематчевая пресса', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 71);
    final leagueId = data.clubById(arsenalId)!.leagueId;
    final fixture = data
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == leagueId);
    final fixtureDay = parseIsoDate(fixture.date);
    state.date = fixtureDay.subtract(const Duration(days: 5));
    var steps = MatchDayStepsEngine.build(data, state, fixture);
    expect(steps.map((s) => s.id).toList(), ['press', 'talk', 'prep', 'match', 'review', 'post_press']);
    expect(steps.every((s) => s.status == 'optional'), isTrue);

    state.date = fixtureDay.subtract(const Duration(days: 1));
    steps = MatchDayStepsEngine.build(data, state, fixture);
    expect(steps.firstWhere((s) => s.id == 'press').isAvailable, isTrue);
    expect(steps.firstWhere((s) => s.id == 'talk').isAvailable, isTrue);
    expect(steps.firstWhere((s) => s.id == 'prep').isAvailable, isTrue);
    expect(steps.firstWhere((s) => s.id == 'match').isAvailable, isTrue);
    expect(steps.firstWhere((s) => s.id == 'review').isOptional, isTrue);
    expect(steps.firstWhere((s) => s.id == 'post_press').isOptional, isTrue);

    final preConference = PressConference.beforeMatch(data, state, fixture);
    PressConference.complete(state, preConference, []);
    steps = MatchDayStepsEngine.build(data, state, fixture, talkDone: true, analysisDone: true);
    expect(steps.firstWhere((s) => s.id == 'press').isDone, isTrue);
    expect(steps.firstWhere((s) => s.id == 'talk').isDone, isTrue);
    expect(steps.firstWhere((s) => s.id == 'prep').isDone, isTrue);
    expect(steps.firstWhere((s) => s.id == 'match').isAvailable, isTrue);
    expect(steps.firstWhere((s) => s.id == 'post_press').isOptional, isTrue);
    expect(MatchDayStepsEngine.hasPrePress(state, fixture.id), isTrue);
    expect(MatchDayStepsEngine.hasPostPress(state, fixture.id), isFalse);

    final report = _report(
      fixtureId: fixture.id,
      homeId: fixture.homeClubId,
      awayId: fixture.awayClubId,
      homeName: data.clubById(fixture.homeClubId)?.name ?? fixture.homeClubId,
      awayName: data.clubById(fixture.awayClubId)?.name ?? fixture.awayClubId,
      homeScore: 2,
      awayScore: 1,
    );
    state.date = fixtureDay;
    state.results[fixture.id] = const FixtureResult(homeScore: 2, awayScore: 1);
    state.lastMatchReport = report;
    steps = MatchDayStepsEngine.build(data, state, fixture);
    expect(steps.firstWhere((s) => s.id == 'match').isDone, isTrue);
    expect(steps.firstWhere((s) => s.id == 'review').isDone, isTrue);
    expect(steps.firstWhere((s) => s.id == 'post_press').isAvailable, isTrue);

    final postConference = PressConference.afterMatch(data, state, report);
    PressConference.complete(state, postConference, [], skipped: true);
    steps = MatchDayStepsEngine.build(data, state, fixture);
    expect(steps.firstWhere((s) => s.id == 'post_press').isDone, isTrue);
    expect(MatchDayStepsEngine.hasPostPress(state, fixture.id), isTrue);
  });
}
