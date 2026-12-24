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
  throw StateError('project root not found');
}

Map<String, dynamic> _readJson(Directory root, String path) =>
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map)
        .cast<String, dynamic>();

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

CareerState _playerCareer(GameData data, {int seed = 17}) => CareerState.createPlayer(
      data: data,
      name: 'Иван Тестов',
      nationality: const Nationality(name: 'Россия', nameRu: 'Россия', iso3: 'RUS'),
      age: 18,
      position: 'ST',
      heightCm: 180,
      weightKg: 74,
      preferredFoot: 'right',
      archetype: 'finisher',
      leagueId: 'league:eng_premier',
      careerSeed: seed,
    );

Fixture _fixture(GameData data, CareerState state) {
  final club = data.clubById(state.clubId)!;
  return data.fixturesOfClub(club.id).firstWhere((f) => f.leagueId == club.leagueId);
}

int _starterSeedFor(GameData data, Fixture Function(GameData, CareerState) fixtureOf) {
  for (var seed = 1; seed <= 120; seed++) {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData, seed: seed);
    final fixture = fixtureOf(careerData, state);
    final decision = PlayerCareerEngine.coachPlan(careerData, state, fixture).decision;
    if (decision == PlayerCoachDecision.starter) return seed;
  }
  throw StateError('no starter seed found');
}

({GameData data, CareerState state, Fixture fixture}) _playedMatch(GameData base, {int? seed}) {
  final careerData = base.cloneForCareer();
  final state = _playerCareer(
    careerData,
    seed: seed ?? _starterSeedFor(base, _fixture),
  );
  final fixture = _fixture(careerData, state);
  final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
  final report = MatchEngine.simulate(
    data: careerData,
    state: state,
    fixture: fixture,
    detailed: true,
  );
  // Для стабильного состава используем план AI-тренера в журнале.
  expect(plan.lineup, isNotEmpty);
  PlayerStatsEngine.applyMatch(careerData, state, report, fixture: fixture);
  return (data: careerData, state: state, fixture: fixture);
}

void main() {
  late Directory root;
  late GameData data;

  setUpAll(() {
    root = _projectRoot();
    data = _loadData(root);
  });

  test('player match is recorded in personal log', () {
    final match = _playedMatch(data);
    final log = match.state.playerCareer!.lastMatch;
    expect(log, isNotNull);
    expect(log!.fixtureId, match.fixture.id);
    expect(log.played, isTrue);
    expect(match.state.playerCareer!.matchLog, hasLength(1));
  });

  test('press auto-offer and personal effects do not touch coach fields', () {
    final match = _playedMatch(data);
    final state = match.state;
    final fixture = match.fixture;
    expect(PlayerPressEngine.canInterview(state, fixture.id), isTrue);
    expect(PlayerPressEngine.autoOffer(state, fixture.id), isTrue);
    final conference = PlayerPressEngine.buildConference(match.data, state, fixture.id);
    expect(conference, isNotNull);
    expect(conference!.questions, isNotEmpty);
    final question = conference.questions.first;
    expect(question.answers.length, greaterThanOrEqualTo(3));

    final boardBefore = state.boardConfidence;
    final promisesBefore = state.pressMemory.promises.length;
    final offersBefore = state.jobOffers.length;
    final career = state.playerCareer!;
    final trustBefore = career.coachTrust;
    final fansBefore = career.fanAffinity;
    final mediaBefore = career.mediaReputation;

    final answer = question.answers.firstWhere((a) => a.id == 'team');
    final outcome = PlayerPressEngine.applyAnswer(match.data, state, question, answer);
    expect(career.coachTrust, greaterThan(trustBefore));
    expect(career.fanAffinity, greaterThanOrEqualTo(fansBefore));
    expect(career.mediaReputation, greaterThanOrEqualTo(mediaBefore));
    expect(outcome.probableHeadline, isNotEmpty);
    expect(state.boardConfidence, boardBefore);
    expect(state.pressMemory.promises.length, promisesBefore);
    expect(state.jobOffers.length, offersBefore);

    final record = PlayerPressEngine.complete(
      match.data,
      state,
      conference,
      responses: [
        PlayerPressResponseRecord(
          questionId: question.id,
          topic: question.topic,
          answerId: answer.id,
          tone: answer.tone,
          text: answer.text,
        ),
      ],
      headline: outcome.probableHeadline,
    );
    expect(record.skipped, isFalse);
    expect(PlayerPressEngine.canInterview(state, fixture.id), isFalse);
    expect(PlayerPressEngine.autoOffer(state, fixture.id), isFalse);
    final storyId = 'player-press:${fixture.id}';
    final news = state.newsFeed.where((a) => a.storyId == storyId).toList();
    expect(news, hasLength(1));
    expect(news.first.relatedPlayerIds, contains(career.playerId));

    // Повторное завершение не создаёт дубль новости/записи.
    final newsCount = state.newsFeed.length;
    PlayerPressEngine.complete(
      match.data,
      state,
      conference,
      responses: const [],
      headline: 'Другой заголовок',
    );
    expect(state.newsFeed.length, newsCount);
    expect(state.playerCareer!.pressHistory.where((r) => r.fixtureId == fixture.id), hasLength(1));
  });

  test('press negative answer and repetition have diminishing effects', () {
    final match = _playedMatch(data);
    final state = match.state;
    final fixture = match.fixture;
    final conference = PlayerPressEngine.buildConference(match.data, state, fixture.id)!;
    final question = conference.questions.first;
    final individual = question.answers.firstWhere((a) => a.id == 'individual');
    final career = state.playerCareer!;
    final trustBefore = career.coachTrust;
    final mediaBefore = career.mediaReputation;
    final first = PlayerPressEngine.applyAnswer(match.data, state, question, individual);
    expect(career.coachTrust, lessThan(trustBefore));
    expect(career.mediaReputation, greaterThan(mediaBefore));
    expect(first.coachTrustDelta, lessThan(0));
    final second = PlayerPressEngine.applyAnswer(match.data, state, question, individual);
    expect(second.mediaReputationDelta.abs(), lessThanOrEqualTo(first.mediaReputationDelta.abs()));
    expect(second.coachTrustDelta.abs(), lessThanOrEqualTo(first.coachTrustDelta.abs()));
  });

  test('skip records history without news; non-playing match has no press', () {
    final match = _playedMatch(data);
    final state = match.state;
    final fixture = match.fixture;
    final conference = PlayerPressEngine.buildConference(match.data, state, fixture.id)!;
    final newsBefore = state.newsFeed.length;
    final record = PlayerPressEngine.complete(
      match.data,
      state,
      conference,
      responses: const [],
      headline: '',
      skipped: true,
    );
    expect(record.skipped, isTrue);
    expect(state.newsFeed.length, newsBefore);
    expect(PlayerPressEngine.canInterview(state, fixture.id), isFalse);

    // Травмированный персонаж не играет — пресса недоступна.
    final careerData2 = data.cloneForCareer();
    final state2 = _playerCareer(careerData2, seed: 3);
    state2.players[state2.careerPlayerId!]!.injuryWeeks = 2;
    final fixture2 = _fixture(careerData2, state2);
    final report2 = MatchEngine.simulate(
      data: careerData2,
      state: state2,
      fixture: fixture2,
      detailed: true,
    );
    PlayerStatsEngine.applyMatch(careerData2, state2, report2, fixture: fixture2);
    expect(PlayerPressEngine.canInterview(state2, fixture2.id), isFalse);
    expect(PlayerPressEngine.buildConference(careerData2, state2, fixture2.id), isNull);
  });

  test('press history and memory survive save/load', () {
    final match = _playedMatch(data);
    final state = match.state;
    final fixture = match.fixture;
    final conference = PlayerPressEngine.buildConference(match.data, state, fixture.id)!;
    final question = conference.questions.first;
    final answer = question.answers.first;
    final outcome = PlayerPressEngine.applyAnswer(match.data, state, question, answer);
    PlayerPressEngine.complete(
      match.data,
      state,
      conference,
      responses: [
        PlayerPressResponseRecord(
          questionId: question.id,
          topic: question.topic,
          answerId: answer.id,
          tone: answer.tone,
          text: answer.text,
        ),
      ],
      headline: outcome.probableHeadline,
    );
    final encoded = jsonEncode(state.toJson());
    final decoded = CareerState.fromJson(jsonDecode(encoded) as Map<String, dynamic>);
    final pc = decoded.playerCareer!;
    expect(pc.pressHistory, hasLength(1));
    expect(pc.pressHistory.first.fixtureId, fixture.id);
    expect(pc.pressMemory.repetitionsFor(question.topic), 1);
    expect(pc.pressMemory.lastAnswers[question.topic], answer.id);
    expect(decoded.mode, CareerMode.player);
  });

  test('press answers differ by topic', () {
    PlayerPressQuestion build(String topic) => PlayerPressQuestionBank.build(
          topic: topic,
          clubName: 'Клуб',
          playerName: 'Игрок',
          opponentName: 'Соперник',
          score: '1:0',
          rating: '7.0',
        );
    final goal = build('goal');
    final criticism = build('criticism');
    final contract = build('contract');
    final goalTexts = goal.answers.map((a) => a.text).toSet();
    final criticismTexts = criticism.answers.map((a) => a.text).toSet();
    final contractTexts = contract.answers.map((a) => a.text).toSet();
    expect(goalTexts.intersection(criticismTexts), isEmpty);
    expect(goalTexts.intersection(contractTexts), isEmpty);
    expect(criticismTexts.intersection(contractTexts), isEmpty);
    for (final q in [goal, criticism, contract]) {
      expect(q.answers.any((a) => a.id == 'team'), isTrue);
      expect(q.answers.any((a) => a.id == 'individual'), isTrue);
    }
  });

  test('press follow-up does not count as extra repetition of the topic', () {
    final match = _playedMatch(data);
    final state = match.state;
    final career = state.playerCareer!;
    final question = PlayerPressQuestionBank.build(
      topic: 'goal',
      clubName: 'Клуб',
      playerName: 'Игрок',
      opponentName: 'Соперник',
      score: '2:0',
      rating: '8.0',
    );
    final individual = question.answers.firstWhere((a) => a.id == 'individual');
    PlayerPressEngine.applyAnswer(match.data, state, question, individual);
    expect(career.pressMemory.repetitionsFor(question.topic), 1);
    final followUp = question.followUpFor(individual);
    expect(followUp, isNotNull);
    final stand = followUp!.answers.firstWhere((a) => a.id == 'stand');
    final outcome = PlayerPressEngine.applyAnswer(match.data, state, followUp, stand);
    expect(career.pressMemory.repetitionsFor(question.topic), 1);
    expect(outcome.coachTrustDelta, -1);
    expect(outcome.fanAffinityDelta, -1);
    expect(outcome.mediaReputationDelta, 2);
  });
}
