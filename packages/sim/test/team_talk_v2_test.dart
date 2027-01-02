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

const _stats = MatchStats(
  homePossession: 50,
  awayPossession: 50,
  homeShots: 10,
  awayShots: 10,
  homeShotsOnTarget: 4,
  awayShotsOnTarget: 4,
  homeCorners: 5,
  awayCorners: 5,
  homeFouls: 10,
  awayFouls: 10,
  homeYellowCards: 0,
  awayYellowCards: 0,
  homeRedCards: 0,
  awayRedCards: 0,
  homeInjuries: 0,
  awayInjuries: 0,
  homeXg: 1.0,
  awayXg: 1.0,
);

Fixture _fixture({
  required String id,
  required String homeId,
  required String awayId,
  String date = '2025-09-15',
  String leagueId = 'league:eng_premier',
  int round = 5,
  String roundLabel = 'Тур 5',
  String? stage,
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
      stage: stage,
    );

MatchReport _report({
  required String fixtureId,
  required String homeId,
  required String awayId,
  required int homeScore,
  required int awayScore,
  Map<String, double> ratings = const {},
  List<String> homeLineup = const [],
  List<String> awayLineup = const [],
  String? motmPlayerId,
  int? shootoutHome,
  int? shootoutAway,
  List<MatchEvent> events = const [],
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
      stats: _stats,
      ratings: ratings,
      homeLineup: homeLineup,
      awayLineup: awayLineup,
      motmPlayerId: motmPlayerId,
      motmPlayerName: null,
      detailed: false,
      shootoutHome: shootoutHome,
      shootoutAway: shootoutAway,
    );

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';
  const burnleyId = 'club:eng_burnley';
  const chelseaId = 'club:eng_chelsea';
  const realMadridId = 'club:esp_real_madrid';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer(GameData data, {String clubId = arsenalId}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 5,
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

  test('сценарии контекста: серия, кубок, еврокубок, дерби, крупное поражение', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final target = _fixture(
      id: 'fixture:ctx_target',
      homeId: arsenalId,
      awayId: burnleyId,
      date: '2025-09-30',
    );

    // Три победы подряд.
    addResult(state, 'fixture:ctx_w1', burnleyId, '2025-09-10', userHome: true, userGoals: 2, opponentGoals: 0);
    addResult(state, 'fixture:ctx_w2', chelseaId, '2025-09-17', userHome: false, userGoals: 1, opponentGoals: 0);
    addResult(state, 'fixture:ctx_w3', burnleyId, '2025-09-24', userHome: true, userGoals: 3, opponentGoals: 1);
    final goodTalk = TeamTalkEngine.preMatch(data, state, target);
    final good = TeamTalkEngine.preMatchContext(data, state, target);
    expect(good.scenario, 'good_run');
    expect(good.winStreak, 3);
    expect(goodTalk.scenario, 'good_run');
    expect(goodTalk.contextLines.any((line) => line.contains('3 победы подряд')), isTrue);

    // Кубик: добавляем дерби-матч с принципиальным соперником.
    final rivalId = data.clubById(arsenalId)!.rivalClubIds.first;
    final derbyFixture = _fixture(
      id: 'fixture:ctx_derby',
      homeId: arsenalId,
      awayId: rivalId,
      date: '2025-09-30',
    );
    final derby = TeamTalkEngine.preMatchContext(data, state, derbyFixture);
    expect(derby.isDerby, isTrue);
    expect(derby.scenario, 'derby');
    final derbyTalk = TeamTalkEngine.preMatch(data, state, derbyFixture);
    expect(derbyTalk.scenario, 'derby');
    expect(derbyTalk.options.any((o) => o.id == 'derby_fans'), isTrue);
    expect(derbyTalk.options.any((o) => o.id == 'none'), isTrue);

    // Кубковый матч.
    final cupFixture = _fixture(
      id: 'fixture:ctx_cup',
      homeId: arsenalId,
      awayId: burnleyId,
      date: '2025-09-30',
      leagueId: 'cup:eng_fa_cup',
      round: 3,
      roundLabel: '1/8 финала',
    );
    final cup = TeamTalkEngine.preMatchContext(data, state, cupFixture);
    expect(cup.isCup, isTrue);
    expect(cup.scenario, 'cup_rotation');
    final cupTalk = TeamTalkEngine.preMatch(data, state, cupFixture);
    expect(cupTalk.options.map((o) => o.id), containsAll(['cup_rotate', 'cup_youngsters']));

    // Еврокубковый вечер.
    final euroFixture = _fixture(
      id: 'fixture:ctx_euro',
      homeId: arsenalId,
      awayId: realMadridId,
      date: '2025-09-30',
      leagueId: 'euro:ucl',
      round: 1,
      roundLabel: 'Общий этап',
      stage: 'league',
    );
    final euro = TeamTalkEngine.preMatchContext(data, state, euroFixture);
    expect(euro.isEuropean, isTrue);
    expect(euro.scenario, 'euro_night');
    final euroTalk = TeamTalkEngine.preMatch(data, state, euroFixture);
    expect(euroTalk.options.map((o) => o.id), containsAll(['euro_history', 'euro_discipline']));

    // После крупного поражения — обратный эффект жёсткого тона.
    final data2 = baseData.cloneForCareer();
    final state2 = newCareer(data2);
    addResult(state2, 'fixture:ctx_l1', burnleyId, '2025-09-10', userHome: true, userGoals: 0, opponentGoals: 4);
    final heavy = TeamTalkEngine.preMatchContext(
      data2,
      state2,
      _fixture(id: 'fixture:ctx_next', homeId: arsenalId, awayId: burnleyId, date: '2025-09-18'),
    );
    expect(heavy.lastWasHeavyLoss, isTrue);
    expect(heavy.scenario, 'after_heavy_loss');
    final heavyTalk = TeamTalkEngine.preMatch(
      data2,
      state2,
      _fixture(id: 'fixture:ctx_next2', homeId: arsenalId, awayId: burnleyId, date: '2025-09-18'),
    );
    expect(heavyTalk.options.map((o) => o.id), containsAll(['heavy_own_it', 'heavy_reset', 'heavy_anger']));
    final heavySquad = TeamTalkEngine.matchdaySquad(
      data2,
      state2,
      _fixture(id: 'fixture:ctx_next3', homeId: arsenalId, awayId: burnleyId, date: '2025-09-18'),
    );
    for (final ps in heavySquad) {
      ps.morale = 75;
    }
    TeamTalkEngine.applyPreMatchDetailed(
      data2,
      state2,
      _fixture(id: 'fixture:ctx_next4', homeId: arsenalId, awayId: burnleyId, date: '2025-09-18'),
      'heavy_anger',
    );
    expect(heavySquad.every((ps) => ps.morale < 75.0), isTrue);

    // Три поражения подряд — кризисный сценарий.
    final data3 = baseData.cloneForCareer();
    final state3 = newCareer(data3);
    addResult(state3, 'fixture:ctx_l1', burnleyId, '2025-09-10', userHome: true, userGoals: 0, opponentGoals: 1);
    addResult(state3, 'fixture:ctx_l2', chelseaId, '2025-09-17', userHome: false, userGoals: 1, opponentGoals: 2);
    addResult(state3, 'fixture:ctx_l3', burnleyId, '2025-09-24', userHome: true, userGoals: 0, opponentGoals: 2);
    final crisis = TeamTalkEngine.preMatchContext(
      data3,
      state3,
      _fixture(id: 'fixture:ctx_next', homeId: arsenalId, awayId: burnleyId, date: '2025-09-30'),
    );
    expect(crisis.scenario, 'crisis_run');
    expect(crisis.lossStreak, 3);
  });

  test('пресса влияет на контекст и формулировки установки, есть память тона', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final fixture = _fixture(id: 'fixture:press_link', homeId: arsenalId, awayId: burnleyId, date: '2025-09-15');
    state.pressHistory.insert(
      0,
      PressConferenceRecord(
        id: 'press:1',
        date: '2025-09-14',
        fixtureId: fixture.id,
        preMatch: true,
        title: 'Пресс-конференция',
        responses: const [
          PressResponseRecord(
            questionId: 'q1',
            topic: 'team',
            topicLabel: 'Команда',
            questionText: 'Вопрос',
            journalistName: 'Журналист',
            outletId: 'tribuna',
            answerId: 'a1',
            answerText: 'Мы сильнее всех.',
            tone: PressTones.confident,
            reaction: 'Реакция',
            promise: PressPromises.attackingFootball,
          ),
        ],
      ),
    );
    final ctx = TeamTalkEngine.preMatchContext(data, state, fixture);
    expect(ctx.hasPressContext, isTrue);
    expect(ctx.pressTone, PressTones.confident);
    expect(ctx.pressPromise, PressPromises.attackingFootball);
    final talk = TeamTalkEngine.preMatch(data, state, fixture);
    expect(talk.contextLines.any((line) => line.contains('Пресса')), isTrue);
    final confidentOption = talk.options.firstWhere((o) => o.id == 'confident');
    expect(confidentOption.description, contains('Пресса уже услышала'));

    // После резкой прессы вариант «Требую максимум» получает предупреждение.
    final stateHostile = newCareer(data.cloneForCareer());
    final fixtureHostile = _fixture(id: 'fixture:press_hostile', homeId: arsenalId, awayId: burnleyId, date: '2025-09-15');
    stateHostile.pressHistory.insert(
      0,
      PressConferenceRecord(
        id: 'press:2',
        date: '2025-09-14',
        fixtureId: fixtureHostile.id,
        preMatch: true,
        title: 'Пресс-конференция',
        responses: const [
          PressResponseRecord(
            questionId: 'q2',
            topic: 'team',
            topicLabel: 'Команда',
            questionText: 'Вопрос',
            journalistName: 'Журналист',
            outletId: 'tribuna',
            answerId: 'a2',
            answerText: 'Без комментариев.',
            tone: PressTones.aggressive,
            reaction: 'Реакция',
          ),
        ],
      ),
    );
    final hostileTalk = TeamTalkEngine.preMatch(data.cloneForCareer(), stateHostile, fixtureHostile);
    // Для сценария favorite demanding не входит в набор, проверяем описание calm.
    final calm = hostileTalk.options.firstWhere((o) => o.id == 'calm');
    expect(calm.description, contains('снять напряжение'));

    // Строка для подготовки отражает настрой и прессу.
    final lineBefore = TeamTalkEngine.motivationLine(data.cloneForCareer(), state, fixture);
    expect(lineBefore, contains('Установка ещё не проводилась'));
    expect(lineBefore, contains('Пресса: уверенно'));
    TeamTalkEngine.applyPreMatchDetailed(data.cloneForCareer(), state, fixture, 'calm');
    final lineAfter = TeamTalkEngine.motivationLine(data.cloneForCareer(), state, fixture);
    expect(lineAfter, contains('Настрой'));
    expect(lineAfter, contains('заряжена'));

    // «Без разговора» сохраняется в подготовке как отсутствие установки.
    final stateSkip = newCareer(data.cloneForCareer());
    final fixtureSkip = _fixture(id: 'fixture:skip', homeId: arsenalId, awayId: burnleyId, date: '2025-09-16');
    TeamTalkEngine.applyPreMatchDetailed(data.cloneForCareer(), stateSkip, fixtureSkip, 'none');
    final lineSkip = TeamTalkEngine.motivationLine(data.cloneForCareer(), stateSkip, fixtureSkip);
    expect(lineSkip, contains('Без установки'));
  });

  test('эффекты установки адресные: только заявка, недоступные и молодёжь не тронуты', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final fixture = _fixture(id: 'fixture:squad_only', homeId: arsenalId, awayId: burnleyId, date: '2025-09-15');
    final squad = TeamTalkEngine.matchdaySquad(data, state, fixture);
    final squadSet = {for (final ps in squad) ps};
    final excluded = <PlayerState>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != arsenalId) continue;
      if (!squadSet.contains(ps)) excluded.add(ps);
    }
    expect(excluded, isNotEmpty);
    for (final ps in excluded) {
      ps.morale = 50;
      ps.form = 0;
    }
    for (final ps in squad) {
      ps.morale = 70;
      ps.form = 0;
    }
    final outcome = TeamTalkEngine.applyPreMatchDetailed(data, state, fixture, 'confident');
    expect(outcome.applied, isTrue);
    expect(outcome.affectedCount, greaterThan(0));
    expect(outcome.moraleDelta, greaterThan(0));
    expect(outcome.attenuated, isFalse);
    for (final ps in excluded) {
      expect(ps.morale, closeTo(50, 0.001));
      expect(ps.form, closeTo(0, 0.001));
    }
    expect(squad.every((ps) => ps.morale > 70), isTrue);
    // Реплики — от реальных игроков заявки.
    final squadNames = {
      for (final ps in squad)
        for (final entry in state.players.entries)
          if (identical(entry.value, ps)) data.playerById(entry.key)!.shortName,
    };
    expect(outcome.reactions, isNotEmpty);
    expect(outcome.reactions.every((r) => squadNames.contains(r.playerName)), isTrue);
    expect(outcome.effects.join(' '), contains('Мораль команды'));
  });

  test('старое сохранение v20 без памяти установок читается и сохраняется как v21', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final raw = (jsonDecode(SaveCodec.encode(state)) as Map).cast<String, dynamic>();
    expect(raw['schemaVersion'], CareerState.schemaVersion);
    raw['schemaVersion'] = 20;
    raw.remove('talkMemory');
    final migrated = SaveCodec.decodeMap(raw);
    expect(migrated.talkMemory, isEmpty);
    final resaved = (jsonDecode(SaveCodec.encode(migrated)) as Map).cast<String, dynamic>();
    expect(resaved['schemaVersion'], CareerState.schemaVersion);
  });

  test('после матча: разгром, серия побед, пенальти и похвала после поражения', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final squad = TeamTalkEngine.matchdaySquad(
      data,
      state,
      _fixture(id: 'fixture:post_squad', homeId: arsenalId, awayId: burnleyId, date: '2025-09-15'),
    );
    final ids = [
      for (final entry in state.players.entries)
        if (squad.any((ps) => identical(ps, entry.value))) entry.key,
    ].take(3).toList();
    final ratings = {for (var i = 0; i < ids.length; i++) ids[i]: 7.0 + i * 0.5};

    // Крупное поражение — есть варианты «беру удар на себя» и «разберём».
    final heavy = _report(
      fixtureId: 'fixture:post_heavy',
      homeId: arsenalId,
      awayId: burnleyId,
      homeScore: 0,
      awayScore: 4,
      ratings: ratings,
      homeLineup: ids,
    );
    final heavyCtx = TeamTalkEngine.postMatchContext(data, state, heavy);
    expect(heavyCtx.heavyLoss, isTrue);
    expect(heavyCtx.outcome, 'loss');
    final heavyTalk = TeamTalkEngine.postMatch(data, state, heavy);
    expect(heavyTalk.options.map((o) => o.id), containsAll(['heavy_loss_own', 'heavy_loss_reset']));

    // Похвала после поражения мораль не поднимает.
    for (final id in ids) {
      state.players[id]!.morale = 70;
      state.players[id]!.form = 0;
    }
    final praise = TeamTalkEngine.applyPostMatchDetailed(data, state, heavy, 'praise');
    expect(praise.message, contains('похвала звучит неубедительно'));
    for (final id in ids) {
      expect(state.players[id]!.morale, closeTo(70, 0.001));
    }

    // Серия побед после матча.
    final data2 = baseData.cloneForCareer();
    final state2 = newCareer(data2);
    addResult(state2, 'fixture:post_w1', burnleyId, '2025-09-01', userHome: true, userGoals: 1, opponentGoals: 0);
    addResult(state2, 'fixture:post_w2', chelseaId, '2025-09-08', userHome: false, userGoals: 2, opponentGoals: 1);
    final winReport = _report(
      fixtureId: 'fixture:post_w3',
      homeId: arsenalId,
      awayId: burnleyId,
      homeScore: 2,
      awayScore: 0,
      ratings: ratings,
      homeLineup: ids,
    );
    final winCtx = TeamTalkEngine.postMatchContext(data2, state2, winReport);
    expect(winCtx.outcome, 'win');
    expect(winCtx.winStreak, 3);
    expect(winCtx.scenario, 'good_run');
    final winTalk = TeamTalkEngine.postMatch(data2, state2, winReport);
    expect(winTalk.options.map((o) => o.id), containsAll(['win_streak_keep', 'win_streak_humble']));

    // Победа по пенальти не считается ничьей.
    final shootoutWin = _report(
      fixtureId: 'fixture:post_so_win',
      homeId: arsenalId,
      awayId: burnleyId,
      homeScore: 1,
      awayScore: 1,
      ratings: ratings,
      homeLineup: ids,
      shootoutHome: 4,
      shootoutAway: 3,
    );
    final soWinTalk = TeamTalkEngine.postMatch(data2.cloneForCareer(), newCareer(data2.cloneForCareer()), shootoutWin);
    expect(soWinTalk.subtitle, contains('победа по пенальти'));
    expect(soWinTalk.options.map((o) => o.id), contains('shootout_win_cool'));

    // Красная карточка и гол в концовке — фактические поводы.
    final events = [
      MatchEvent(
        minute: 60,
        type: MatchEventType.redCard,
        text: 'Красная',
        clubId: arsenalId,
        playerId: ids.first,
        playerName: 'Игрок',
      ),
      MatchEvent(
        minute: 88,
        type: MatchEventType.goal,
        text: 'Гол',
        clubId: burnleyId,
        playerId: null,
        playerName: 'Соперник',
      ),
    ];
    final lateLoss = _report(
      fixtureId: 'fixture:post_late',
      homeId: arsenalId,
      awayId: burnleyId,
      homeScore: 0,
      awayScore: 1,
      ratings: ratings,
      homeLineup: ids,
      events: events,
    );
    final lateCtx = TeamTalkEngine.postMatchContext(data2.cloneForCareer(), newCareer(data2.cloneForCareer()), lateLoss);
    expect(lateCtx.redCard, isTrue);
    expect(lateCtx.lateGoalConceded, isTrue);
    final lateTalk = TeamTalkEngine.postMatch(data2.cloneForCareer(), newCareer(data2.cloneForCareer()), lateLoss);
    expect(lateTalk.options.map((o) => o.id), containsAll(['loss_red_card', 'loss_late_goal']));
  });
}
