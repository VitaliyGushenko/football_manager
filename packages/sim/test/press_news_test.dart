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

final RegExp _placeholder = RegExp(r'\{[a-zA-Z]+\}');

void _expectCleanArticle(NewsArticle article) {
  expect(article.headline.trim(), isNotEmpty, reason: article.storyId);
  expect(article.lead.trim(), isNotEmpty, reason: article.storyId);
  expect(article.authorName.trim(), isNotEmpty, reason: article.storyId);
  expect(article.body.trim(), isNotEmpty, reason: article.storyId);
  expect(article.body.contains('\n\n'), isTrue, reason: article.storyId);
  expect(_placeholder.hasMatch(article.headline), isFalse, reason: article.headline);
  expect(_placeholder.hasMatch(article.lead), isFalse, reason: article.lead);
  expect(_placeholder.hasMatch(article.body), isFalse, reason: article.body);
  expect(article.category, 'media');
  expect(article.outletId, isNot('club'));
  expect(article.outletId, isNot('archive'));
  expect(article.importance, inInclusiveRange(1, 3));
}

PressResponseRecord _response(
  PressQuestion question, {
  required String answer,
  required String tone,
  String? promise,
}) =>
    PressResponseRecord(
      questionId: question.id,
      topic: question.topic,
      topicLabel: question.topicLabel,
      questionText: question.text,
      journalistName: question.journalistName,
      outletId: question.outletId,
      answerId: 'test:$tone',
      answerText: answer,
      tone: tone,
      reaction: 'Реакция прессы.',
      promise: promise,
    );

void _setLeagueResults(
  GameData data,
  CareerState state, {
  required bool userWins,
  int count = 12,
}) {
  final club = data.clubById(state.clubId)!;
  final fixtures = data
      .fixturesOfClub(state.clubId)
      .where((fixture) => fixture.leagueId == club.leagueId)
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  var applied = 0;
  for (final fixture in fixtures) {
    if (applied >= count) break;
    final isHome = fixture.homeClubId == state.clubId;
    final userGoals = userWins ? 3 : 0;
    final opponentGoals = userWins ? 0 : 3;
    state.results[fixture.id] = FixtureResult(
      homeScore: isHome ? userGoals : opponentGoals,
      awayScore: isHome ? opponentGoals : userGoals,
    );
    applied++;
  }
}

List<NewsArticle> _pressArticles(CareerState state, PressConferenceRecord record) =>
    state.newsFeed.where((article) => article.storyId == 'story:${record.id}').toList();

void main() {
  late Directory root;
  late GameData baseData;

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  test('пресс-конференция превращается в материалы СМИ с цитатами и разными изданиями', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final conference = PressConference.beforeMatch(data, state, fixture);
    final responses = <PressResponseRecord>[];
    for (final question in conference.questions) {
      final answer = question.answers.first;
      PressConference.apply(state, question, answer);
      responses.add(PressResponseRecord.fromAnswer(question, answer));
    }
    final record = PressConference.complete(state, conference, responses);
    expect(record.covered, isFalse);
    final beforeCount = state.newsFeed.length;

    final date = parseIsoDate(fixture.date);
    final generated = NewsEngine.processDay(data, state, date: date, matches: const []);
    final press = _pressArticles(state, record);
    expect(record.coveredDate, isoDate(date));
    expect(press.length, inInclusiveRange(2, 3));
    expect(press.map((a) => a.id).toSet().length, press.length);
    expect(press.map((a) => a.outletId).toSet().length, press.length);
    for (final article in press) {
      _expectCleanArticle(article);
      expect(article.date, isoDate(date));
      expect(article.storyId, 'story:${record.id}');
    }
    final main = press.first;
    expect(main.body, contains(responses.first.answerText));
    expect(generated.where((a) => a.storyId == 'story:${record.id}').length, press.length);
    expect(state.newsFeed.length, greaterThan(beforeCount));

    // Повторная обработка дня не публикует те же материалы заново.
    final again = NewsEngine.processDay(data, state, date: date, matches: const []);
    expect(again.where((a) => a.storyId == 'story:${record.id}'), isEmpty);
    expect(_pressArticles(state, record).length, press.length);
    expect(PressNewsEngine.processPending(data, state, date: date), isEmpty);
  });

  test('пропуск конференции освещается прессой как уход от общения', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 7);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final conference = PressConference.beforeMatch(data, state, fixture);
    final record = PressConference.complete(state, conference, const [], skipped: true);
    final date = parseIsoDate(fixture.date);
    PressNewsEngine.processPending(data, state, date: date);
    final press = _pressArticles(state, record);
    expect(press, isNotEmpty);
    expect(press.length, inInclusiveRange(1, 3));
    final allText = press.map((a) => '${a.headline} ${a.lead} ${a.body}').join(' ');
    expect(
      allText.contains('пропустил') ||
          allText.contains('молчание') ||
          allText.contains('не вышел') ||
          allText.contains('уход') ||
          allText.contains('ушёл') ||
          allText.contains('отказ') ||
          allText.contains('предпочёл'),
      isTrue,
    );
    for (final article in press) {
      _expectCleanArticle(article);
      expect(article.storyId, 'story:${record.id}');
    }
    expect(record.coveredDate, isoDate(date));
  });

  test('негатив при разрыве славы и результатов: критика, обещания и защита', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 41);
    _setLeagueResults(data, state, userWins: false);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    state.objectiveTarget = 1;
    state.objectiveText = 'Выиграть чемпионат';
    state.boardConfidence = 20;
    state.coachReputation = 85;
    state.mediaMemory.pressure = 75;

    final conference = PressConference.beforeMatch(data, state, fixture);
    final question = conference.questions.first;
    final record = PressConference.complete(state, conference, [
      _response(
        question,
        answer: 'Мы играем в атакующий футбол, скоро все увидят результат.',
        tone: PressTones.aggressive,
        promise: PressPromises.attackingFootball,
      ),
      _response(
        question,
        answer: 'Игроки не выполнили установку.',
        tone: PressTones.blamePlayers,
      ),
      _response(
        question,
        answer: 'Я уверен в себе и в команде.',
        tone: PressTones.confident,
      ),
    ]);

    PressNewsEngine.processPending(data, state, date: parseIsoDate(fixture.date));
    final press = _pressArticles(state, record);
    expect(press, hasLength(3));
    expect(press.map((a) => a.outletId).toSet().length, 3);
    for (final article in press) {
      _expectCleanArticle(article);
    }
    expect(press.first.tone, 'negative');
    expect(press.first.importance, 3);
    expect(press.any((a) => a.tone == 'analytical'), isTrue, reason: 'должен быть альтернативный взгляд/защита');
    expect(press.any((a) => a.body.contains('атакующий футбол')), isTrue, reason: 'обещание должно попасть в статьи');
    final criticalHeadline = press.first.headline.toLowerCase();
    expect(
      criticalHeadline.contains('слова') ||
          criticalHeadline.contains('прошлым') ||
          criticalHeadline.contains('обещан') ||
          criticalHeadline.contains('риторика') ||
          criticalHeadline.contains('кризис') ||
          criticalHeadline.contains('тонет') ||
          criticalHeadline.contains('обещает') ||
          criticalHeadline.contains('игры нет'),
      isTrue,
      reason: press.first.headline,
    );
  });

  test('позитив при скромном тренере и результате выше ожиданий: поддержка и контраргумент', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 43);
    _setLeagueResults(data, state, userWins: true);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    state.objectiveTarget = 10;
    state.objectiveText = 'Финишировать в верхней половине таблицы';
    state.boardConfidence = 90;
    state.coachReputation = 40;
    state.mediaMemory.pressure = 10;

    final conference = PressConference.beforeMatch(data, state, fixture);
    final question = conference.questions.first;
    final record = PressConference.complete(state, conference, [
      _response(
        question,
        answer: 'Мы просто делаем свою работу и не думаем о таблице.',
        tone: PressTones.humble,
        promise: PressPromises.attackingFootball,
      ),
      _response(
        question,
        answer: 'Победа — заслуга игроков.',
        tone: PressTones.accountable,
      ),
      _response(
        question,
        answer: 'Парни сегодня были молодцами.',
        tone: PressTones.praisePlayer,
      ),
    ]);

    PressNewsEngine.processPending(data, state, date: parseIsoDate(fixture.date));
    final press = _pressArticles(state, record);
    expect(press, hasLength(3));
    expect(press.map((a) => a.outletId).toSet().length, 3);
    for (final article in press) {
      _expectCleanArticle(article);
    }
    expect(press.first.tone, 'positive');
    expect(press.any((a) => a.tone == 'positive' || a.tone == 'hype'), isTrue);
    expect(press.any((a) => a.tone == 'analytical'), isTrue, reason: 'у успехов должен быть контраргумент');
    expect(
      press.any((a) =>
          a.headline.contains('скромн') ||
          a.headline.contains('Скромный') ||
          a.headline.contains('Работа') ||
          a.headline.contains('Тихая') ||
          a.headline.contains('уважать') ||
          a.headline.contains('Класс')),
      isTrue,
    );
    expect(press.any((a) => a.body.contains('атакующий футбол')), isTrue);
  });

  test('будущие вопросы возвращаются к обещаниям и прошлым словам под давлением', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 53);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final firstConference = PressConference.beforeMatch(data, state, fixture);
    final question = firstConference.questions.first;
    const lastAnswer = 'Обещаю атакующий футбол и борьбу за высокие места.';
    PressConference.complete(state, firstConference, [
      _response(
        question,
        answer: lastAnswer,
        tone: PressTones.confident,
        promise: PressPromises.attackingFootball,
      ),
    ]);
    state.boardConfidence = 30;
    state.mediaMemory.pressure = 70;

    final nextFixture = CareerEngine.nextUserFixture(data, state)!;
    final next = PressConference.beforeMatch(
      data,
      state,
      Fixture(
        id: nextFixture.id,
        leagueId: nextFixture.leagueId,
        season: nextFixture.season,
        round: nextFixture.round,
        roundLabel: nextFixture.roundLabel,
        date: isoDate(parseIsoDate(fixture.date).add(const Duration(days: 7))),
        time: nextFixture.time,
        homeClubId: nextFixture.homeClubId,
        awayClubId: nextFixture.awayClubId,
        status: nextFixture.status,
        homeScore: nextFixture.homeScore,
        awayScore: nextFixture.awayScore,
        stage: nextFixture.stage,
        leg: nextFixture.leg,
      ),
    );
    final promiseQuestion = next.questions.where((q) => q.topic == 'promise_followup').toList();
    expect(promiseQuestion, isNotEmpty, reason: 'под давлением пресса должна вернуться к обещанию');
    final text = promiseQuestion.first.text;
    expect(text, contains(PressPromises.label(PressPromises.attackingFootball)));
    expect(
      PressQuestionBank.preMatch
          .firstWhere((topic) => topic.topic == 'promise_followup')
          .variants
          .any((variant) => variant.contains('{lastAnswer}')),
      isTrue,
    );
    expect(_placeholder.hasMatch(text), isFalse, reason: text);
    expect(promiseQuestion.first.answers.length, inInclusiveRange(4, 5));
  });

  test('сейв v14 хранит coveredDate, а записи из v13 не публикуются задним числом', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 67);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final conference = PressConference.beforeMatch(data, state, fixture);
    final record = PressConference.complete(
      state,
      conference,
      [_response(conference.questions.first, answer: 'Команда готова.', tone: PressTones.cautious)],
    );
    final date = parseIsoDate(fixture.date);
    PressNewsEngine.processPending(data, state, date: date);
    expect(record.coveredDate, isoDate(date));

    final restored = SaveCodec.decode(SaveCodec.encode(state));
    expect(restored.pressHistory.first.coveredDate, isoDate(date));
    expect(PressNewsEngine.processPending(data, restored, date: date), isEmpty);

    // Сейв v13 с той же записью, но без coveredDate: миграция не публикует её.
    final raw = (jsonDecode(SaveCodec.encode(state)) as Map).cast<String, dynamic>();
    raw['schemaVersion'] = 13;
    final history = (raw['pressHistory'] as List).cast<Map>();
    history.first.remove('coveredDate');
    final migrated = SaveCodec.decodeMap(raw);
    expect(migrated.pressHistory.first.coveredDate, migrated.pressHistory.first.date);
    expect(PressNewsEngine.processPending(data, migrated, date: date), isEmpty);

    // А вот v14 с явно неосвещённой записью должен её опубликовать.
    final raw14 = (jsonDecode(SaveCodec.encode(state)) as Map).cast<String, dynamic>();
    final rawHistory = (raw14['pressHistory'] as List).cast<Map>();
    rawHistory.first.remove('coveredDate');
    final pending = SaveCodec.decodeMap(raw14);
    expect(pending.pressHistory.first.coveredDate, isNull);
    final generated = PressNewsEngine.processPending(data, pending, date: date);
    expect(generated, isNotEmpty);
  });
}
