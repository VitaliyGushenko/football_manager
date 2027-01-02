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

CareerState _newCareer(GameData data, {int seed = 11}) => CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: seed,
    );

Fixture _fixtureOn(Fixture source, String date) => Fixture(
      id: source.id,
      leagueId: source.leagueId,
      season: source.season,
      round: source.round,
      roundLabel: source.roundLabel,
      date: date,
      time: source.time,
      homeClubId: source.homeClubId,
      awayClubId: source.awayClubId,
      status: source.status,
      homeScore: source.homeScore,
      awayScore: source.awayScore,
      stage: source.stage,
      leg: source.leg,
    );

final RegExp _placeholder = RegExp(r'\{([a-zA-Z]+)\}');
final Set<String> _knownSlots = {
  'club',
  'opponent',
  'competition',
  'score',
  'shootout',
  'result',
  'bestPlayer',
  'worstPlayer',
  'player',
  'subPlayer',
  'keyPlayer',
  'injuredPlayer',
  'sentOffPlayer',
  'nextOpponent',
  'promise',
  'coach',
  'position',
  'venue',
  'lastAnswer',
  'returnedPlayer',
  'returnedWeeks',
  'milestonePlayer',
  'milestone',
  'newSigning',
  'exPlayer',
  'pointsGap',
  'userPosition',
  'opponentPosition',
  'opponentCoach',
  'opponentStyle',
  'opponentFormation',
  'fanMood',
  'talkMood',
};

Fixture _fixtureWithId(Fixture source, String id) => Fixture(
      id: id,
      leagueId: source.leagueId,
      season: source.season,
      round: source.round,
      roundLabel: source.roundLabel,
      date: source.date,
      time: source.time,
      homeClubId: source.homeClubId,
      awayClubId: source.awayClubId,
      status: source.status,
      homeScore: source.homeScore,
      awayScore: source.awayScore,
      stage: source.stage,
      leg: source.leg,
    );

MatchReport _syntheticReport(
  GameData data,
  CareerState state,
  Fixture fixture, {
  required int userGoals,
  required int opponentGoals,
  List<MatchEvent> events = const [],
  Map<String, double>? ratings,
  String? motmPlayerId,
  int? shootoutHome,
  int? shootoutAway,
}) {
  final homeIsUser = fixture.homeClubId == state.clubId;
  final opponentId = homeIsUser ? fixture.awayClubId : fixture.homeClubId;
  final userLineup = data.playersOfClub(state.clubId).take(11).map((p) => p.id).toList();
  final opponentLineup = data.playersOfClub(opponentId).take(11).map((p) => p.id).toList();
  final homeLineup = homeIsUser ? userLineup : opponentLineup;
  final awayLineup = homeIsUser ? opponentLineup : userLineup;
  final effectiveRatings = ratings ??
      {
        for (final id in [...homeLineup, ...awayLineup]) id: 6.5,
      };
  return MatchReport(
    fixtureId: fixture.id,
    homeClubId: fixture.homeClubId,
    awayClubId: fixture.awayClubId,
    homeClubName: data.clubById(fixture.homeClubId)?.name ?? fixture.homeClubId,
    awayClubName: data.clubById(fixture.awayClubId)?.name ?? fixture.awayClubId,
    homeScore: homeIsUser ? userGoals : opponentGoals,
    awayScore: homeIsUser ? opponentGoals : userGoals,
    events: events,
    stats: MatchStats.fromJson(const {}),
    ratings: effectiveRatings,
    homeLineup: homeLineup,
    awayLineup: awayLineup,
    motmPlayerId: motmPlayerId,
    motmPlayerName: motmPlayerId == null ? null : data.playerById(motmPlayerId)?.shortName,
    detailed: true,
    shootoutHome: shootoutHome,
    shootoutAway: shootoutAway,
  );
}

void _expectCleanQuestion(PressQuestion question) {
  expect(question.id, isNotEmpty);
  expect(question.topic, isNotEmpty);
  expect(question.topicLabel, isNotEmpty);
  expect(question.text.trim(), isNotEmpty);
  expect(question.text.contains('  '), isFalse, reason: question.text);
  expect(_placeholder.hasMatch(question.text), isFalse, reason: question.text);
  expect(question.journalistName, isNotEmpty);
  expect(question.outletId, isNotEmpty);
  expect(question.outletId, isNot('club'));
  expect(question.outletId, isNot('archive'));
  expect(question.intensity, inInclusiveRange(1, 3));
  expect(question.answers.length, inInclusiveRange(4, 5));
  expect(question.followUp, isNotNull);
  expect(_placeholder.hasMatch(question.followUp!.text), isFalse, reason: question.followUp!.text);
  expect(question.followUp!.answers.length, inInclusiveRange(4, 5));
  for (final answer in question.answers) {
    expect(answer.text.trim(), isNotEmpty);
    expect(answer.reaction.trim(), isNotEmpty);
    expect(_placeholder.hasMatch(answer.text), isFalse, reason: answer.text);
    expect(_placeholder.hasMatch(answer.reaction), isFalse, reason: answer.reaction);
    expect(PressTones.labels.containsKey(answer.tone), isTrue, reason: answer.tone);
    expect(answer.effectiveImpression, isNotEmpty);
  }
}

void main() {
  late Directory root;
  late GameData baseData;

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  test('банк прессы: 27 тем до и 20 тем после матча, варианты и ответы заполнены', () {
    expect(PressQuestionBank.preMatch.map((t) => t.topic).toSet().length, 27);
    expect(PressQuestionBank.preMatch.length, greaterThanOrEqualTo(27));
    final postLabels = PressQuestionBank.postMatch.map((t) => t.label).toSet();
    expect(postLabels.length, greaterThanOrEqualTo(20));
    expect(PressQuestionBank.postMatch.length, greaterThanOrEqualTo(20));

    for (final topic in [...PressQuestionBank.preMatch, ...PressQuestionBank.postMatch]) {
      expect(topic.label.trim(), isNotEmpty);
      expect(topic.preferredOutlets, isNotEmpty, reason: topic.topic);
      expect(
        topic.variantRequires.isEmpty || topic.variantRequires.length == topic.variants.length,
        isTrue,
        reason: 'variantRequires не совпадает с variants: ${topic.topic}',
      );
      expect(topic.variants.length, inInclusiveRange(8, 15), reason: topic.topic);
      expect(topic.answers.length, inInclusiveRange(4, 5), reason: topic.topic);
      expect(topic.variants.toSet().length, topic.variants.length, reason: 'повтор формулировок: ${topic.topic}');
      expect(topic.answers.map((a) => a.id).toSet().length, topic.answers.length, reason: topic.topic);
      final tones = topic.answers.map((a) => a.tone).toSet();
      expect(tones.length, greaterThanOrEqualTo(3), reason: 'мало тонов в теме ${topic.topic}');
      for (final variant in topic.variants) {
        expect(variant.trim(), isNotEmpty);
        for (final match in _placeholder.allMatches(variant)) {
          expect(_knownSlots, contains(match.group(1)), reason: '$variant (${topic.topic})');
        }
      }
      for (final answer in topic.answers) {
        expect(answer.text.trim(), isNotEmpty, reason: topic.topic);
        expect(answer.reaction.trim(), isNotEmpty, reason: topic.topic);
        expect(PressTones.labels.containsKey(answer.tone), isTrue, reason: answer.tone);
        if (answer.promise != null) {
          expect(PressPromises.labels, contains(answer.promise), reason: answer.promise);
        }
        for (final match in _placeholder.allMatches('${answer.text} ${answer.reaction}')) {
          expect(_knownSlots, contains(match.group(1)), reason: '${answer.text} (${topic.topic})');
        }
      }
    }
  });

  test('конференция до матча: 3 вопроса, разные издания, без сырых слотов, детерминированность', () {
    final dataA = baseData.cloneForCareer();
    final dataB = baseData.cloneForCareer();
    final stateA = _newCareer(dataA);
    final stateB = _newCareer(dataB);
    final fixtureA = CareerEngine.nextUserFixture(dataA, stateA)!;
    final fixtureB = CareerEngine.nextUserFixture(dataB, stateB)!;
    final preA = PressConference.beforeMatch(dataA, stateA, fixtureA);
    final preB = PressConference.beforeMatch(dataB, stateB, fixtureB);

    expect(preA.preMatch, isTrue);
    expect(preA.date, fixtureA.date);
    expect(preA.fixtureId, fixtureA.id);
    expect(preA.questions, hasLength(3));
    expect(preA.questions.map((q) => q.topic).toSet().length, 3);
    expect(preA.questions.map((q) => q.outletId).toSet().length, 3);
    expect(preA.questions.map((q) => q.id).toList(), preB.questions.map((q) => q.id).toList());
    expect(preA.questions.map((q) => q.text).toList(), preB.questions.map((q) => q.text).toList());
    expect(preA.questions.map((q) => q.outletId).toList(), preB.questions.map((q) => q.outletId).toList());
    for (final question in preA.questions) {
      _expectCleanQuestion(question);
    }
  });

  test('конференция после матча: 3-4 вопроса, без сырых слотов, учитывает контекст', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 17);
    final result = CareerEngine.advanceToNextUserMatch(data, state);
    final report = result.userMatch!;
    final post = PressConference.afterMatch(data, state, report);
    expect(post.preMatch, isFalse);
    expect(post.questions.length, inInclusiveRange(3, 4));
    expect(post.questions.map((q) => q.topic).toSet().length, post.questions.length);
    for (final question in post.questions) {
      _expectCleanQuestion(question);
    }
    // Контекстные слоты заполнены реальными данными матча.
    final allText = post.questions.map((q) => '${q.text} ${q.answers.map((a) => a.text).join(' ')}').join(' ');
    expect(allText.contains(report.homeClubName) || allText.contains(report.awayClubName), isTrue);
  });

  test('антиповторы: вопросы не повторяются в окне 6 конференций, темы не дублируются внутри одной', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 23);
    final baseFixture = CareerEngine.nextUserFixture(data, state)!;
    final seenQuestions = <String>{};
    final allTones = <String>{};
    for (var i = 0; i < 6; i++) {
      final date = '2025-08-${(10 + i).toString().padLeft(2, '0')}';
      final conference = PressConference.beforeMatch(data, state, _fixtureOn(baseFixture, date));
      expect(conference.questions.map((q) => q.topic).toSet().length, conference.questions.length);
      final responses = <PressResponseRecord>[];
      for (final question in conference.questions) {
        expect(seenQuestions.add(question.id), isTrue, reason: 'вопрос повторился: ${question.id}');
        final answer = question.answers[i % question.answers.length];
        PressConference.apply(state, question, answer);
        allTones.add(answer.tone);
        responses.add(PressResponseRecord.fromAnswer(question, answer));
      }
      PressConference.complete(state, conference, responses);
    }
    expect(seenQuestions.length, 18);
    expect(state.pressHistory, hasLength(6));
    expect(allTones.length, greaterThanOrEqualTo(3));
    expect(state.pressMemory.latestAnswer, isNotNull);
  });

  test('память прессы: кулдаун тем, лимиты истории, обещания и ответы', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 3);
    final memory = state.pressMemory;
    final date = parseIsoDate('2026-01-10');
    memory.rememberTopic('pressure', date);
    expect(memory.isTopicOnCooldown('pressure', parseIsoDate('2026-01-12')), isTrue);
    expect(memory.isTopicOnCooldown('pressure', parseIsoDate('2026-01-17')), isFalse);
    expect(memory.isTopicOnCooldown('style_of_play', parseIsoDate('2026-01-12')), isFalse);

    for (var i = 0; i < 60; i++) {
      memory.rememberQuestion('q:$i');
    }
    expect(memory.recentQuestionIds.length, PressMemory.maxQuestionHistory);
    expect(memory.hasRecentQuestion('q:59'), isTrue);
    expect(memory.hasRecentQuestion('q:0'), isFalse);

    final clubPlayer = state.players.values.firstWhere((p) => p.clubId == state.clubId);
    final targetId = state.players.entries.firstWhere((e) => e.value == clubPlayer).key;
    final question = PressQuestion(
      id: 'pre:key_player#0',
      topic: 'key_player',
      topicLabel: 'Лидеры и молодёжь',
      text: 'Как оцените игру лидера?',
      journalistName: 'Андрей Соловьёв',
      outletId: 'football_herald',
      targetPlayerId: targetId,
      answers: const [
        PressAnswer(
          id: 'praise',
          text: 'Он был лучшим на поле.',
          reaction: 'Игрок польщён.',
          tone: PressTones.praisePlayer,
          targetMoraleDelta: 4.0,
          promise: PressPromises.attackingFootball,
        ),
      ],
    );
    final moraleBefore = clubPlayer.morale;
    final reaction = PressConference.apply(state, question, question.answers.first);
    expect(reaction, 'Игрок польщён.');
    expect(clubPlayer.morale, greaterThan(moraleBefore));

    final conference = PressConference(
      title: 'Пресс-конференция',
      preMatch: true,
      fixtureId: 'f:test',
      date: '2026-01-10',
      questions: [question],
    );
    final response = PressResponseRecord.fromAnswer(question, question.answers.first);
    PressConference.complete(state, conference, [response]);
    expect(state.pressHistory.first.responses, hasLength(1));
    expect(state.pressHistory.first.responses.first.promise, PressPromises.attackingFootball);
    expect(state.pressMemory.latestPromise?.key, PressPromises.attackingFootball);
    expect(state.pressMemory.latestAnswer?.answerText, 'Он был лучшим на поле.');
    expect(state.mediaMemory.pressure, greaterThanOrEqualTo(0));

    // Пропуск конференции фиксируется отдельной записью.
    final skippedConference = PressConference(
      title: conference.title,
      preMatch: conference.preMatch,
      fixtureId: 'f:test_skipped',
      date: '2026-01-11',
      questions: [question],
    );
    PressConference.complete(
      state,
      skippedConference,
      const [],
      skipped: true,
    );
    expect(state.pressHistory.first.skipped, isTrue);
    expect(state.pressHistory.first.responses, isEmpty);

    // Повторное завершение той же конференции не плодит записи.
    final historyBeforeRepeat = state.pressHistory.length;
    PressConference.complete(state, skippedConference, const []);
    expect(state.pressHistory.length, historyBeforeRepeat);

    // История ограничена последними N записями.
    for (var i = 0; i < 25; i++) {
      final extra = PressConference(
        title: conference.title,
        preMatch: conference.preMatch,
        fixtureId: 'f:fill$i',
        date: '2026-01-11',
        questions: const [],
      );
      PressConference.complete(state, extra, const []);
    }
    expect(state.pressHistory.length, CareerState.maxPressHistory);
    expect(state.pressHistory.map((r) => r.id).toSet().length, CareerState.maxPressHistory);
  });

  test('уточняющий вопрос: резкий или уклончивый ответ провоцирует follow-up', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 29);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final conference = PressConference.beforeMatch(data, state, fixture);
    final question = conference.questions.first;
    final followUp = question.followUp!;
    expect(followUp.id, '${question.id}:followup');
    expect(followUp.intensity, greaterThanOrEqualTo(question.intensity));
    expect(followUp.topic, question.topic);
    final aggressive = PressAnswer(
      id: 'sharp',
      text: 'Мы сильнее всех.',
      reaction: 'Пресса оживилась.',
      tone: PressTones.aggressive,
      followUpTrigger: true,
    );
    final evasive = PressAnswer(
      id: 'evasive',
      text: 'Не буду отвечать.',
      reaction: 'Зал зашумел.',
      tone: PressTones.evasive,
    );
    final calm = PressAnswer(
      id: 'calm',
      text: 'Готовимся спокойно.',
      reaction: 'Команда сосредоточена.',
      tone: PressTones.cautious,
    );
    expect(aggressive.provokesFollowUp, isTrue);
    expect(evasive.provokesFollowUp, isTrue);
    expect(calm.provokesFollowUp, isFalse);
    expect(followUp.answers.any((a) => a.tone == PressTones.confident), isTrue);
    expect(followUp.answers.any((a) => a.tone == PressTones.evasive), isTrue);
    expect(followUp.answers.any((a) => a.tone == PressTones.conflict), isTrue);
  });

  test('сохранение и загрузка: pressHistory, pressMemory и nextPressId не теряются', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 41);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final conference = PressConference.beforeMatch(data, state, fixture);
    final responses = <PressResponseRecord>[];
    for (final question in conference.questions) {
      final answer = question.answers.first;
      PressConference.apply(state, question, answer);
      responses.add(PressResponseRecord.fromAnswer(question, answer));
    }
    PressConference.complete(state, conference, responses);
    state.mediaMemory.pressure = 33;

    final encoded = SaveCodec.encode(state);
    final raw = (jsonDecode(encoded) as Map).cast<String, dynamic>();
    expect(raw['schemaVersion'], CareerState.schemaVersion);
    expect(raw['pressHistory'], isA<List>());
    expect(raw['pressMemory'], isA<Map>());
    final restored = SaveCodec.decode(encoded);
    expect(restored.pressHistory, hasLength(1));
    expect(restored.pressHistory.first.title, conference.title);
    expect(restored.pressHistory.first.responses.length, responses.length);
    expect(restored.pressHistory.first.responses.first.answerText, responses.first.answerText);
    expect(restored.pressHistory.first.responses.first.tone, responses.first.tone);
    expect(restored.pressMemory.recentQuestionIds, state.pressMemory.recentQuestionIds);
    expect(restored.pressMemory.topicLastAsked, state.pressMemory.topicLastAsked);
    expect(restored.nextPressId, state.nextPressId);
    expect(restored.mediaMemory.pressure, 33);
  });

  test('старые сейвы без полей прессы читаются с дефолтами', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 5);
    final raw = (jsonDecode(SaveCodec.encode(state)) as Map).cast<String, dynamic>();
    raw['schemaVersion'] = 12;
    raw.remove('pressHistory');
    raw.remove('pressMemory');
    raw.remove('nextPressId');
    final restored = SaveCodec.decodeMap(raw);
    expect(restored.pressHistory, isEmpty);
    expect(restored.pressMemory.recentQuestionIds, isEmpty);
    expect(restored.pressMemory.latestPromise, isNull);
    expect(restored.nextPressId, 1);
  });

  test('банк прессы: темы, варианты и ответы привязаны к событиям матча', () {
    PressTopicTemplate topic(String name) =>
        PressQuestionBank.postMatch.firstWhere((t) => t.topic == name);
    expect(topic('substitutions').requires, 'user_subs');
    expect(topic('comeback_collapse').requires, 'swing');
    expect(topic('next_opponent').requires, 'next_opponent');
    expect(topic('result_shootout_win').requires, 'shootout_win');
    expect(topic('result_shootout_loss').requires, 'shootout_loss');

    final refereeing = topic('refereeing');
    expect(refereeing.variantRequires.length, refereeing.variants.length);
    final redIndex = refereeing.variants.indexWhere((v) => v.contains('удаление'));
    final yellowIndex = refereeing.variants.indexWhere((v) => v.contains('жёлт'));
    expect(redIndex, isNonNegative);
    expect(refereeing.variantRequires[redIndex], 'red_card');
    expect(yellowIndex, isNonNegative);
    expect(refereeing.variantRequires[yellowIndex], 'yellow_cards');

    for (final t in [...PressQuestionBank.preMatch, ...PressQuestionBank.postMatch]) {
      for (final answer in t.answers) {
        expect(answer.text.contains('{player}'), isFalse, reason: '${t.topic}: ${answer.text}');
        expect(answer.reaction.contains('{player}'), isFalse, reason: '${t.topic}: ${answer.reaction}');
      }
    }
  });

  test('пресса после матча: победа 3:0 не даёт тем про камбэк, судейство и замены', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 7);
    final baseFixture = CareerEngine.nextUserFixture(data, state)!;
    final fixture = _fixtureWithId(baseFixture, 'test:press:win3');
    data.appendFixtures(fixture.leagueId, [fixture]);
    final userLineup = data.playersOfClub(state.clubId).take(11).map((p) => p.id).toList();
    final teamName = data.clubById(state.clubId)?.name ?? '';
    final events = <MatchEvent>[
      for (var i = 0; i < 3; i++)
        MatchEvent(
          minute: 10 + i * 20,
          type: MatchEventType.goal,
          clubId: state.clubId,
          playerId: userLineup[i],
          playerName: data.playerById(userLineup[i])?.shortName ?? 'Игрок',
          text: "${10 + i * 20}' ГОЛ! ${data.playerById(userLineup[i])?.shortName ?? 'Игрок'} ($teamName)",
        ),
    ];
    final report = _syntheticReport(
      data,
      state,
      fixture,
      userGoals: 3,
      opponentGoals: 0,
      events: events,
    );
    final post = PressConference.afterMatch(data, state, report);
    expect(post.questions.length, inInclusiveRange(3, 4));
    const forbidden = {
      'comeback_collapse',
      'refereeing',
      'substitutions',
      'result_draw',
      'result_loss',
      'result_shootout_win',
      'result_shootout_loss',
    };
    for (final question in post.questions) {
      _expectCleanQuestion(question);
      expect(forbidden.contains(question.topic), isFalse, reason: question.topic);
      expect(question.text.toLowerCase().contains('удален'), isFalse);
      expect(question.text.toLowerCase().contains('перепад'), isFalse);
      if (question.topic == 'result_win') {
        expect(question.text, contains('3:0'));
      }
    }
  });

  test('пресса после матча: победа и поражение по пенальти не превращаются в ничью', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 13);
    final baseFixture = CareerEngine.nextUserFixture(data, state)!;
    final teamName = data.clubById(state.clubId)?.name ?? '';
    final userLineup = data.playersOfClub(state.clubId).take(11).map((p) => p.id).toList();
    final opponentId =
        baseFixture.homeClubId == state.clubId ? baseFixture.awayClubId : baseFixture.homeClubId;
    final opponentLineup = data.playersOfClub(opponentId).take(11).map((p) => p.id).toList();
    final homeIsUser = baseFixture.homeClubId == state.clubId;

    final events = <MatchEvent>[
      MatchEvent(
        minute: 20,
        type: MatchEventType.goal,
        clubId: state.clubId,
        playerId: userLineup[0],
        playerName: data.playerById(userLineup[0])?.shortName ?? 'Игрок',
        text: "20' ГОЛ! ${data.playerById(userLineup[0])?.shortName ?? 'Игрок'} ($teamName)",
      ),
      MatchEvent(
        minute: 60,
        type: MatchEventType.goal,
        clubId: opponentId,
        playerId: opponentLineup[0],
        playerName: data.playerById(opponentLineup[0])?.shortName ?? 'Игрок',
        text: "60' ГОЛ! ${data.playerById(opponentLineup[0])?.shortName ?? 'Игрок'}",
      ),
    ];

    final winFixture = _fixtureWithId(baseFixture, 'test:press:pens-win');
    data.appendFixtures(winFixture.leagueId, [winFixture]);
    final winReport = _syntheticReport(
      data,
      state,
      winFixture,
      userGoals: 1,
      opponentGoals: 1,
      events: events,
      shootoutHome: homeIsUser ? 4 : 3,
      shootoutAway: homeIsUser ? 3 : 4,
    );
    final winPost = PressConference.afterMatch(data, state, winReport);
    const forbiddenWin = {'result_draw', 'result_loss', 'result_win', 'result_shootout_loss'};
    for (final question in winPost.questions) {
      expect(forbiddenWin.contains(question.topic), isFalse, reason: question.topic);
      _expectCleanQuestion(question);
    }

    final lossFixture = _fixtureWithId(baseFixture, 'test:press:pens-loss');
    data.appendFixtures(lossFixture.leagueId, [lossFixture]);
    final lossReport = _syntheticReport(
      data,
      state,
      lossFixture,
      userGoals: 1,
      opponentGoals: 1,
      events: events,
      shootoutHome: homeIsUser ? 3 : 4,
      shootoutAway: homeIsUser ? 4 : 3,
    );
    final lossPost = PressConference.afterMatch(data, state, lossReport);
    const forbiddenLoss = {'result_draw', 'result_win', 'result_loss', 'result_shootout_win'};
    for (final question in lossPost.questions) {
      expect(forbiddenLoss.contains(question.topic), isFalse, reason: question.topic);
      _expectCleanQuestion(question);
    }
  });

  test('пресса после матча: пенальти без удаления и без жёлтых не даёт вопросов о них', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 19);
    final baseFixture = CareerEngine.nextUserFixture(data, state)!;
    final userLineup = data.playersOfClub(state.clubId).take(11).map((p) => p.id).toList();
    final teamName = data.clubById(state.clubId)?.name ?? '';
    var seenRefereeing = false;
    for (var i = 0; i < 40; i++) {
      final fixture = _fixtureWithId(baseFixture, 'test:press:pen:$i');
      data.appendFixtures(fixture.leagueId, [fixture]);
      final events = <MatchEvent>[
        MatchEvent(
          minute: 25,
          type: MatchEventType.penaltyMissed,
          clubId: state.clubId,
          playerId: userLineup[0],
          playerName: data.playerById(userLineup[0])?.shortName ?? 'Игрок',
          text: "25' Незабитый пенальти: ${data.playerById(userLineup[0])?.shortName ?? 'Игрок'} ($teamName)",
        ),
      ];
      final report = _syntheticReport(
        data,
        state,
        fixture,
        userGoals: 0,
        opponentGoals: 0,
        events: events,
      );
      final post = PressConference.afterMatch(data, state, report);
      for (final question in post.questions) {
        if (question.topic == 'refereeing') {
          seenRefereeing = true;
          expect(question.text.toLowerCase().contains('удален'), isFalse);
          expect(question.text.toLowerCase().contains('жёлт'), isFalse);
        }
      }
    }
    expect(seenRefereeing, isTrue);
  });

  test('пресса после матча: замена и лучший игрок — реальный вышедший на замену', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 23);
    final baseFixture = CareerEngine.nextUserFixture(data, state)!;
    final squad = data.playersOfClub(state.clubId);
    final userLineup = squad.take(11).map((p) => p.id).toList();
    final outId = userLineup[0];
    final subId = squad[11].id;
    final subName = data.playerById(subId)?.shortName ?? 'Игрок';
    final opponentId =
        baseFixture.homeClubId == state.clubId ? baseFixture.awayClubId : baseFixture.homeClubId;
    final opponentLineup = data.playersOfClub(opponentId).take(11).map((p) => p.id).toList();
    final events = <MatchEvent>[
      MatchEvent(
        minute: 60,
        type: MatchEventType.substitution,
        clubId: state.clubId,
        playerId: outId,
        playerName: data.playerById(outId)?.shortName ?? 'Игрок',
        playerInId: subId,
        playerInName: subName,
        text: "60' Замена: ${data.playerById(outId)?.shortName ?? 'Игрок'} → $subName",
      ),
      MatchEvent(
        minute: 70,
        type: MatchEventType.goal,
        clubId: state.clubId,
        playerId: subId,
        playerName: subName,
        text: "70' ГОЛ! $subName (${data.clubById(state.clubId)?.name ?? ''})",
      ),
    ];
    final ratings = <String, double>{
      for (final id in [...userLineup, ...opponentLineup]) id: 6.5,
      subId: 9.0,
    };
    var seenSubstitutions = false;
    var seenBest = false;
    for (var i = 0; i < 40; i++) {
      final fixture = _fixtureWithId(baseFixture, 'test:press:sub:$i');
      data.appendFixtures(fixture.leagueId, [fixture]);
      final report = _syntheticReport(
        data,
        state,
        fixture,
        userGoals: 1,
        opponentGoals: 0,
        events: events,
        ratings: ratings,
        motmPlayerId: subId,
      );
      final post = PressConference.afterMatch(data, state, report);
      for (final question in post.questions) {
        if (question.topic == 'substitutions') {
          seenSubstitutions = true;
          expect(question.targetPlayerId, subId);
          expect(
            question.answers.map((a) => a.text).join(' '),
            contains(subName),
          );
        } else if (question.topic == 'best_player') {
          seenBest = true;
          expect(question.targetPlayerId, subId);
          expect(question.text, contains(subName));
        } else if (question.topic == 'turning_point') {
          expect(question.targetPlayerId, subId);
        }
      }
    }
    expect(seenSubstitutions, isTrue);
    expect(seenBest, isTrue);
  });
}
