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

Fixture _fixture({
  required String id,
  required String homeId,
  required String awayId,
  String date = '2025-09-12',
  String leagueId = 'league:eng_premier',
  int round = 5,
  String roundLabel = 'Тур 5',
}) =>
    Fixture(
      id: id,
      leagueId: leagueId,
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
  required int homeScore,
  required int awayScore,
  Map<String, double> ratings = const {},
  List<MatchEvent> events = const [],
  int? shootoutHome,
  int? shootoutAway,
}) =>
    MatchReport(
      fixtureId: fixtureId,
      homeClubId: homeId,
      awayClubId: awayId,
      homeClubName: homeId,
      awayClubName: awayId,
      homeScore: homeScore,
      awayScore: awayScore,
      events: events,
      stats: MatchStats.fromJson(const {}),
      ratings: ratings,
      homeLineup: const [],
      awayLineup: const [],
      motmPlayerId: null,
      motmPlayerName: null,
      detailed: true,
      shootoutHome: shootoutHome,
      shootoutAway: shootoutAway,
    );

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';
  const burnleyId = 'club:eng_burnley';
  const chelseaId = 'club:eng_chelsea';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer(GameData data, {String clubId = arsenalId, int seed = 13}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 40,
        careerSeed: seed,
      );

  Fixture nextLeagueFixture(CareerState state, {String date = '2025-09-12'}) => _fixture(
        id: 'fixture:v2_next',
        homeId: state.clubId,
        awayId: burnleyId,
        date: date,
      );

  void addResult(
    CareerState state,
    String id,
    String opponentId,
    String date, {
    required bool userHome,
    required int userGoals,
    required int opponentGoals,
  }) {
    final homeId = userHome ? state.clubId : opponentId;
    final awayId = userHome ? opponentId : state.clubId;
    final fixture = _fixture(
      id: id,
      homeId: homeId,
      awayId: awayId,
      date: date,
      round: 1,
      roundLabel: 'Тур 1',
    );
    state.fixtures.add(fixture);
    state.results[id] = FixtureResult(
      homeScore: userHome ? userGoals : opponentGoals,
      awayScore: userHome ? opponentGoals : userGoals,
    );
  }

  PressQuestion? findTopicQuestion(
    GameData data,
    CareerState state,
    Fixture Function(int i) fixtureAt,
    String topic, {
    int attempts = 100,
  }) {
    for (var i = 0; i < attempts; i++) {
      final conference = PressConference.beforeMatch(data, state, fixtureAt(i));
      for (final question in conference.questions) {
        if (question.topic == topic) return question;
      }
    }
    return null;
  }

  test('truth-table: без фактов проблемные темы недоступны и нет ложных предпосылок', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    for (var i = 0; i < 40; i++) {
      final fixture = _fixture(
        id: 'fixture:truth_pre_$i',
        homeId: arsenalId,
        awayId: burnleyId,
        date: '2025-07-${(10 + i % 15).toString().padLeft(2, '0')}',
      );
      final conference = PressConference.beforeMatch(data, state, fixture);
      expect(conference.questions, hasLength(3));
      for (final question in conference.questions) {
        expect(question.reason, isNotEmpty, reason: question.topic);
        expect(question.outletProfile, isNotEmpty, reason: question.topic);
        expect(
          {
            'streak',
            'fatigue',
            'ex_club',
            'transfer_rumors',
            'rotation',
          }.contains(question.topic),
          isFalse,
          reason: 'тема без факта: ${question.topic}',
        );
        if (question.topic == 'opponent_form') {
          expect(question.text.contains('на ходу'), isFalse, reason: question.text);
          expect(question.text.contains('кризис'), isFalse, reason: question.text);
          expect(question.text.contains('буксует'), isFalse, reason: question.text);
        }
        if (question.topic == 'coach_future') {
          expect(question.text.contains('переменах на тренерском'), isFalse, reason: question.text);
          expect(question.text.contains('смене тренера'), isFalse, reason: question.text);
        }
      }
    }
  });

  test('truth-table: streak и fatigue открываются только по реальному факту', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    addResult(state, 'fixture:st1', burnleyId, '2025-09-01', userHome: true, userGoals: 2, opponentGoals: 0);
    addResult(state, 'fixture:st2', chelseaId, '2025-09-05', userHome: false, userGoals: 1, opponentGoals: 0);
    addResult(state, 'fixture:st3', burnleyId, '2025-09-09', userHome: true, userGoals: 3, opponentGoals: 1);
    final good = findTopicQuestion(
      data,
      state,
      (i) => _fixture(id: 'fixture:st_good_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      'streak',
    );
    expect(good, isNotNull);
    expect(good!.text.contains('неудач'), isFalse);
    expect(good.text.contains('без побед'), isFalse);
    expect(good.reason, contains('побед'));

    final badData = baseData.cloneForCareer();
    final badState = newCareer(badData);
    addResult(badState, 'fixture:bad1', burnleyId, '2025-09-01', userHome: true, userGoals: 0, opponentGoals: 1);
    addResult(badState, 'fixture:bad2', chelseaId, '2025-09-05', userHome: false, userGoals: 0, opponentGoals: 2);
    addResult(badState, 'fixture:bad3', burnleyId, '2025-09-09', userHome: true, userGoals: 1, opponentGoals: 2);
    final bad = findTopicQuestion(
      badData,
      badState,
      (i) => _fixture(id: 'fixture:st_bad_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      'streak',
    );
    expect(bad, isNotNull);
    expect(bad!.text.contains('удачная серия'), isFalse);
    expect(bad.reason, anyOf(contains('поражени'), contains('без побед')));

    // Плотный календарь: два матча за 10 дней до целевого + сам целевой.
    final denseData = baseData.cloneForCareer();
    final denseState = newCareer(denseData);
    addResult(denseState, 'fixture:dense1', burnleyId, '2025-09-04', userHome: true, userGoals: 1, opponentGoals: 0);
    addResult(denseState, 'fixture:dense2', chelseaId, '2025-09-08', userHome: false, userGoals: 1, opponentGoals: 1);
    addResult(denseState, 'fixture:dense3', burnleyId, '2025-09-10', userHome: true, userGoals: 0, opponentGoals: 0);
    final fatigue = findTopicQuestion(
      denseData,
      denseState,
      (i) => _fixture(id: 'fixture:fatigue_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      'fatigue',
    );
    expect(fatigue, isNotNull);
    expect(fatigue!.reason, contains('10 дней'));

    // Низкая свежесть состава без плотного календаря.
    final tiredData = baseData.cloneForCareer();
    final tiredState = newCareer(tiredData);
    for (final entry in tiredState.players.entries) {
      if (entry.value.clubId == arsenalId && !entry.value.isYouth) {
        entry.value.fitness = 60;
      }
    }
    final lowFresh = findTopicQuestion(
      tiredData,
      tiredState,
      (i) => _fixture(id: 'fixture:fresh_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-07-15'),
      'fatigue',
    );
    expect(lowFresh, isNotNull);
    expect(lowFresh!.reason, contains('свежесть'));
  });

  test('truth-table: ex_club, transfer_rumors, rotation, coach_future, opponent_form', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final rivalId = data.clubById(arsenalId)!.rivalClubIds.first;
    final derby = findTopicQuestion(
      data,
      state,
      (i) => _fixture(id: 'fixture:derby_$i', homeId: arsenalId, awayId: rivalId, date: '2025-09-12'),
      'ex_club',
    );
    expect(derby, isNotNull);
    expect(derby!.text.contains('личная история'), isFalse);
    expect(derby.text.contains('знакомыми'), isFalse);

    // Бывший клуб игрока.
    final exData = baseData.cloneForCareer();
    final exState = newCareer(exData);
    final playerId = exState.players.entries.firstWhere(
      (e) => e.value.clubId == arsenalId && !e.value.isYouth && e.value.isAvailable,
    ).key;
    exState.transferHistory.add(TransferRecord(
      id: 'transfer:ex1',
      date: '2025-07-20',
      playerId: playerId,
      fromClubId: burnleyId,
      toClubId: arsenalId,
      feeEur: 1000000,
      wageEur: 10000,
      years: 3,
      isLoan: false,
    ));
    final exQ = findTopicQuestion(
      exData,
      exState,
      (i) => _fixture(id: 'fixture:ex_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      'ex_club',
    );
    expect(exQ, isNotNull);
    expect(exQ!.reason, contains('бывшего клуба'));

    // Трансферные слухи: без фактов не появляются, с watchlist — появляются.
    final watchData = baseData.cloneForCareer();
    final watchState = newCareer(watchData);
    watchState.watchlist.add(playerId);
    final rumor = findTopicQuestion(
      watchData,
      watchState,
      (i) => _fixture(id: 'fixture:rumor_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-10-15'),
      'transfer_rumors',
    );
    expect(rumor, isNotNull);

    // Кубковый матч открывает ротацию.
    final cupData = baseData.cloneForCareer();
    final cupState = newCareer(cupData);
    final rotation = findTopicQuestion(
      cupData,
      cupState,
      (i) => _fixture(
        id: 'fixture:cup_rot_$i',
        homeId: arsenalId,
        awayId: burnleyId,
        date: '2025-09-12',
        leagueId: 'cup:eng_fa',
        roundLabel: '1/8 финала',
      ),
      'rotation',
    );
    expect(rotation, isNotNull);

    // Будущее тренера: без давления нет слухов о смене, при давлении они появляются.
    final pressData = baseData.cloneForCareer();
    final pressState = newCareer(pressData);
    pressState.boardConfidence = 35;
    String? futureRumorText;
    for (var i = 0; i < 120 && futureRumorText == null; i++) {
      final conference = PressConference.beforeMatch(
        pressData,
        pressState,
        _fixture(id: 'fixture:future_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      );
      for (final question in conference.questions) {
        if (question.topic != 'coach_future') continue;
        if (question.text.contains('переменах на тренерском') ||
            question.text.contains('смене тренера') ||
            question.text.contains('слухи') ||
            question.text.contains('руководство')) {
          futureRumorText = question.text;
        }
      }
    }
    expect(futureRumorText, isNotNull);

    // Форма соперника: плохая форма даёт кризисные формулировки.
    final formData = baseData.cloneForCareer();
    final formState = newCareer(formData);
    addResult(formState, 'fixture:opp1', burnleyId, '2025-09-01', userHome: false, userGoals: 2, opponentGoals: 0);
    // Результаты выше: это матчи Бернли против Арсенала? Нужны поражения Бернли.
    formState.results['fixture:opp1'] = const FixtureResult(homeScore: 2, awayScore: 0);
    // Проще: добавим три поражения Бернли в его матчах с другими клубами.
    final oppData = baseData.cloneForCareer();
    final oppState = newCareer(oppData);
    void addOppLoss(String id, String date) {
      final f = _fixture(id: id, homeId: burnleyId, awayId: chelseaId, date: date);
      oppState.fixtures.add(f);
      oppState.results[id] = const FixtureResult(homeScore: 0, awayScore: 1);
    }

    addOppLoss('fixture:oppl1', '2025-09-01');
    addOppLoss('fixture:oppl2', '2025-09-05');
    addOppLoss('fixture:oppl3', '2025-09-09');
    String? oppBadText;
    for (var i = 0; i < 120 && oppBadText == null; i++) {
      final conference = PressConference.beforeMatch(
        oppData,
        oppState,
        _fixture(id: 'fixture:oppbad_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      );
      for (final question in conference.questions) {
        if (question.topic != 'opponent_form') continue;
        expect(question.text.contains('на ходу'), isFalse);
        if (question.text.contains('буксует') || question.text.contains('кризис')) {
          oppBadText = question.text;
        }
      }
    }
    expect(oppBadText, isNotNull);
  });

  test('новые фактические темы: травма, юбилей, новичок, табличные дуэли', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final playerId = state.players.entries.firstWhere(
      (e) => e.value.clubId == arsenalId && !e.value.isYouth && e.value.isAvailable,
    ).key;
    final playerName = data.playerById(playerId)!.shortName;

    // Возвращение после травмы.
    final injuryState = state.players[playerId]!;
    injuryState.injuryReturnDate = '2025-09-10';
    injuryState.injuryTotalWeeks = 3;
    final returned = findTopicQuestion(
      data,
      state,
      (i) => _fixture(id: 'fixture:ret_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      'return_from_injury',
    );
    expect(returned, isNotNull);
    expect(returned!.text, contains(playerName));
    expect(returned.reason, contains('травмы'));

    // Юбилей.
    state.players[playerId]!.appearances = 49;
    final milestone = findTopicQuestion(
      data,
      state,
      (i) => _fixture(id: 'fixture:ms_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      'milestone',
    );
    expect(milestone, isNotNull);
    expect(milestone!.text, contains('50 матчей'));
    expect(milestone.reason, contains(playerName));

    // Новичок в последние 14 дней.
    final signData = baseData.cloneForCareer();
    final signState = newCareer(signData);
    final signId = signState.players.entries.firstWhere(
      (e) => e.value.clubId == arsenalId && !e.value.isYouth && e.value.isAvailable,
    ).key;
    final signName = signData.playerById(signId)!.shortName;
    signState.transferHistory.add(TransferRecord(
      id: 'transfer:new1',
      date: '2025-09-05',
      playerId: signId,
      fromClubId: chelseaId,
      toClubId: arsenalId,
      feeEur: 5000000,
      wageEur: 20000,
      years: 4,
      isLoan: false,
    ));
    final signing = findTopicQuestion(
      signData,
      signState,
      (i) => _fixture(id: 'fixture:sign_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      'new_signing',
    );
    expect(signing, isNotNull);
    expect(signing!.text, contains(signName));
    expect(signing.reason, contains('Новичок'));

    // Верхушка таблицы: обе команды выиграли с крупным счётом.
    final topData = baseData.cloneForCareer();
    final topState = newCareer(topData);
    void addTableResult(GameData d, CareerState s, String id, String home, String away, int hg, int ag) {
      final f = _fixture(id: id, homeId: home, awayId: away, date: '2025-08-20');
      d.appendFixtures(f.leagueId, [f]);
      s.results[id] = FixtureResult(homeScore: hg, awayScore: ag);
    }

    addTableResult(topData, topState, 'fixture:top1', arsenalId, chelseaId, 5, 0);
    addTableResult(topData, topState, 'fixture:top2', burnleyId, 'club:eng_everton', 5, 0);
    final topQ = findTopicQuestion(
      topData,
      topState,
      (i) => _fixture(id: 'fixture:top_query_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      'top_clash',
    );
    expect(topQ, isNotNull);
    expect(topQ!.reason, contains('наверху'));

    final sixData = baseData.cloneForCareer();
    final sixState = newCareer(sixData);
    addTableResult(sixData, sixState, 'fixture:low1', arsenalId, chelseaId, 0, 5);
    addTableResult(sixData, sixState, 'fixture:low2', burnleyId, 'club:eng_everton', 0, 5);
    final sixQ = findTopicQuestion(
      sixData,
      sixState,
      (i) => _fixture(id: 'fixture:six_query_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      'six_pointer',
    );
    expect(sixQ, isNotNull);
    expect(sixQ!.reason, contains('внизу'));
  });

  test('post-match truth-table: streak_post, rotation_post, dressing_room, fatigue_post', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    MatchReport reportFor(String id, String date) {
      return _report(
        fixtureId: id,
        homeId: arsenalId,
        awayId: burnleyId,
        homeScore: 2,
        awayScore: 0,
      );
    }

    // Первая победа без серии и без замен: темы недоступны.
    for (var i = 0; i < 30; i++) {
      final report = reportFor('fixture:post_plain_$i', '2025-09-12');
      final post = PressConference.afterMatch(data, state, report);
      for (final question in post.questions) {
        expect(question.topic, isNot('streak_post'));
        expect(question.topic, isNot('rotation_post'));
        if (question.topic == 'dressing_room') {
          expect(question.text.contains('напряжение'), isFalse, reason: question.text);
          expect(question.text.contains('веру в ваши идеи'), isFalse, reason: question.text);
          expect(question.text.contains('критику'), isFalse, reason: question.text);
        }
      }
    }

    // Три победы подряд и замены дают соответствующие темы.
    final data2 = baseData.cloneForCareer();
    final state2 = newCareer(data2);
    void addPrevWin(String id, String date) => addResult(
          state2,
          id,
          burnleyId,
          date,
          userHome: true,
          userGoals: 1,
          opponentGoals: 0,
        );

    addPrevWin('fixture:post_w1', '2025-09-01');
    addPrevWin('fixture:post_w2', '2025-09-05');
    var seenStreak = false;
    var seenRotation = false;
    for (var i = 0; i < 40; i++) {
      final id = 'fixture:post_series_$i';
      final report = _report(
        fixtureId: id,
        homeId: arsenalId,
        awayId: burnleyId,
        homeScore: 1,
        awayScore: 0,
        events: [
          MatchEvent(
            minute: 60,
            type: MatchEventType.substitution,
            clubId: arsenalId,
            playerId: null,
            playerInId: state2.players.keys.first,
            text: '60\' Замена',
          ),
        ],
      );
      final post = PressConference.afterMatch(data2, state2, report);
      for (final question in post.questions) {
        if (question.topic == 'streak_post') {
          seenStreak = true;
          expect(question.reason, contains('побед'));
        }
        if (question.topic == 'rotation_post') seenRotation = true;
      }
    }
    expect(seenStreak, isTrue);
    expect(seenRotation, isTrue);
  });

  test('издание подбирается под тему и помнит журналиста/отношение', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    var total = 0;
    var preferred = 0;
    for (var i = 0; i < 60; i++) {
      final fixture = _fixture(
        id: 'fixture:outlets_$i',
        homeId: arsenalId,
        awayId: burnleyId,
        date: '2025-09-${(1 + i % 27).toString().padLeft(2, '0')}',
      );
      final conference = PressConference.beforeMatch(data, state, fixture);
      for (final question in conference.questions) {
        total++;
        final topic = PressQuestionBank.preMatch.firstWhere((t) => t.topic == question.topic);
        if (topic.preferredOutlets.contains(question.outletId)) preferred++;
        expect(question.outletProfile, contains('·'));
        expect(question.reason, isNotEmpty);
      }
      final responses = <PressResponseRecord>[];
      for (final question in conference.questions) {
        final answer = question.answers[i % question.answers.length];
        PressConference.applyOutcome(state, question, answer);
        responses.add(PressResponseRecord.fromAnswer(question, answer));
      }
      PressConference.complete(state, conference, responses);
    }
    expect(total, greaterThan(0));
    expect(preferred / total, greaterThanOrEqualTo(0.7));
    expect(state.pressMemory.outletMemory, isNotEmpty);
    final memory = state.pressMemory.outletMemory.values.first;
    expect(memory.journalistName, isNotEmpty);
    expect(memory.lastTopic, isNotEmpty);
    expect(memory.lastTone, isNotEmpty);
    expect(memory.score, inInclusiveRange(0, 100));

    // Сохранение памяти изданий.
    final encoded = SaveCodec.encode(state);
    final restored = SaveCodec.decode(encoded);
    expect(restored.pressMemory.outletMemory.length, state.pressMemory.outletMemory.length);
    expect(restored.pressMemory.outletMemory[memory.outletId]?.journalistName, memory.journalistName);
  });

  test('follow-up зависит от ответа, последствия прозрачны и применяются к доступным', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final fixture = _fixture(
      id: 'fixture:outcome_check',
      homeId: arsenalId,
      awayId: burnleyId,
      date: '2025-09-12',
    );
    final squad = TeamTalkEngine.matchdaySquad(data, state, fixture);
    String idOf(PlayerState target) =>
        state.players.entries.firstWhere((entry) => identical(entry.value, target)).key;
    final targetId = idOf(squad[0]);
    final injuredId = idOf(squad[1]);
    state.players[injuredId]!.injuryWeeks = 3;
    state.players[targetId]!.morale = 70;
    state.players[injuredId]!.morale = 50;
    final injuredBefore = state.players[injuredId]!.morale;
    state.mediaMemory.pressure = 50;

    final question = PressQuestion(
      id: 'pre:outcome#1',
      topic: 'test',
      topicLabel: 'Проверка',
      text: 'Готовы?',
      journalistName: 'Журналист',
      outletId: 'tribuna',
      targetPlayerId: targetId,
      answers: const [
        PressAnswer(
          id: 'a',
          text: 'Мы готовы.',
          reaction: 'Команда услышала.',
          tone: PressTones.aggressive,
          teamMoraleDelta: 4.0,
          targetMoraleDelta: 3.0,
        ),
      ],
    );
    final answer = question.answers.first;
    final beforeTarget = state.players[targetId]!.morale;
    final outcome = PressConference.applyDetailed(
      state,
      question,
      answer,
      data: data,
      fixture: fixture,
      preMatch: true,
    );
    expect(outcome.teamMoraleDelta, greaterThan(0));
    expect(outcome.targetMoraleDelta, closeTo(state.players[targetId]!.morale - beforeTarget, 0.001));
    expect(outcome.mediaPressureDelta, state.mediaMemory.pressure - 50);
    expect(state.mediaMemory.pressure, greaterThan(50));
    expect(state.players[injuredId]!.morale, closeTo(injuredBefore, 0.001));
    expect(outcome.effectLines.join(' '), contains('Команда: мораль'));
    expect(outcome.effectLines.join(' '), contains('Давление СМИ'));

    // Повторное применение того же вопроса не удваивает эффект.
    final pressureAfter = state.mediaMemory.pressure;
    final repeated = PressConference.applyOutcome(
      state,
      question,
      answer,
      data: data,
      fixture: fixture,
      preMatch: true,
    );
    expect(repeated.teamMoraleDelta, 0);
    expect(repeated.mediaPressureDelta, 0);
    expect(state.mediaMemory.pressure, pressureAfter);

    // Снятие обещания и его прозрачность.
    state.pressMemory.rememberPromise(PressPromise(
      date: '2025-09-01',
      key: PressPromises.attackingFootball,
      answerText: 'Будем атаковать.',
      deadline: '2025-09-29',
      status: PressPromise.active,
    ));
    final cancelQuestion = PressQuestion(
      id: 'pre:cancel#1',
      topic: 'promise_followup',
      topicLabel: 'Обещания',
      text: 'Что с обещанием?',
      journalistName: 'Журналист',
      outletId: 'tribuna',
      answers: const [
        PressAnswer(
          id: 'cancel',
          text: 'Готов скорректировать обещание.',
          reaction: 'Пресса отметила отказ от обещания.',
          tone: PressTones.humble,
          teamMoraleDelta: -2.0,
          cancelsPromise: true,
        ),
      ],
    );
    final cancelOutcome = PressConference.applyOutcome(state, cancelQuestion, cancelQuestion.answers.first);
    expect(cancelOutcome.cancelsPromise, isTrue);
    expect(cancelOutcome.effectLines.join(' '), contains('Обещание снято'));
    expect(state.pressMemory.activePromises, isEmpty);

    // Follow-up строится под конкретный ответ и содержит цитату/факт.
    final baseFixture = nextLeagueFixture(state);
    PressQuestion? sample;
    for (var i = 0; i < 40 && sample == null; i++) {
      final conference = PressConference.beforeMatch(
        data,
        state,
        _fixture(id: 'fixture:fu_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      );
      for (final q in conference.questions) {
        if (q.answers.length >= 2 && q.followUps.length >= 2) {
          sample = q;
          break;
        }
      }
    }
    expect(sample, isNotNull);
    final q = sample!;
    final firstAnswer = q.answers.first;
    final secondAnswer = q.answers[1];
    final fu1 = q.followUpFor(firstAnswer);
    final fu2 = q.followUpFor(secondAnswer);
    expect(fu1, isNotNull);
    expect(fu2, isNotNull);
    expect(fu1!.text, isNot(fu2!.text));
    for (final follow in [fu1, fu2]) {
      expect(follow.answers.length, inInclusiveRange(4, 5));
      expect(follow.answers.any((a) => a.tone == PressTones.confident), isTrue);
      expect(follow.answers.any((a) => a.tone == PressTones.evasive), isTrue);
      expect(follow.answers.any((a) => a.tone == PressTones.conflict), isTrue);
      expect(follow.id, '${q.id}:followup');
    }

    // Итоговые заголовки и активные обещания для сводки.
    final promiseQuestion = PressQuestion(
      id: 'pre:promise#1',
      topic: 'style_of_play',
      topicLabel: 'Стиль игры',
      text: 'Какой стиль?',
      journalistName: 'Журналист',
      outletId: 'tactical_board',
      answers: const [
        PressAnswer(
          id: 'p',
          text: 'Будем играть в атакующий футбол.',
          reaction: 'Игроки воодушевлены.',
          tone: PressTones.confident,
          teamMoraleDelta: 2.0,
          promise: PressPromises.attackingFootball,
        ),
      ],
    );
    final promiseAnswer = promiseQuestion.answers.first;
    PressConference.applyOutcome(state, promiseQuestion, promiseAnswer);
    final response = PressResponseRecord.fromAnswer(promiseQuestion, promiseAnswer);
    final conference = PressConference(
      title: 'Пресс-конференция',
      preMatch: true,
      fixtureId: baseFixture.id,
      date: '2025-09-12',
      questions: [promiseQuestion],
    );
    PressConference.complete(state, conference, [response]);
    final headlines = PressConference.probableHeadlines(state, conference, [response]);
    expect(headlines.length, inInclusiveRange(2, 3));
    expect(headlines.any((line) => line.contains('обещание')), isTrue);
    final promises = PressConference.activePromiseLines(state);
    expect(promises, isNotEmpty);
    expect(promises.first, contains('атакующий футбол'));
    expect(promises.first, contains('до'));
    expect(baseFixture.id, isNotEmpty);
  });
}
