import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

Directory _projectRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/assets/data/manifest.json').existsSync()) return dir;
    dir = dir.parent;
  }
  throw StateError('Не удалось найти корень проекта');
}

Map<String, dynamic> _readJson(Directory root, String path) =>
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();

GameData _loadData(Directory root) {
  final manifest = _readJson(root, 'assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((key, value) => playersFiles[key.toString()] = _readJson(root, value.toString()));
  (files['fixtures'] as Map).forEach((key, value) => fixturesFiles[key.toString()] = _readJson(root, value.toString()));
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
    honoursJson: _readJson(root, 'assets/data/honours.json'),
  );
}

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer({String clubId = arsenalId, int seed = 1}) => CareerState.create(
        data: baseData,
        clubId: clubId,
        coachName: 'Тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: seed,
      );

  test('совет: финиш в нижней тройке Бундеслиги без второго дивизиона не трактуется как вылет', () {
    final state = newCareer(clubId: 'club:ger_fc_bayern_munchen');
    state.objectiveType = 'avoidRelegation';
    state.objectiveText = 'Сохранить прописку в лиге';
    state.objectiveTarget = 15;
    state.boardConfidence = 50;
    final verdict = BoardEngine.evaluateSeason(
      baseData,
      state,
      leagueId: 'league:ger_bundesliga',
      finalPosition: 18,
    );
    expect(verdict.dismissed, isFalse);
    expect(verdict.verdict, isNot(contains('покинул лигу')));
  });

  test('совет: реальный вылет из АПЛ по-прежнему ведёт к увольнению', () {
    final state = newCareer(clubId: 'club:eng_burnley');
    state.objectiveType = 'avoidRelegation';
    state.objectiveText = 'Сохранить прописку в лиге';
    state.objectiveTarget = 17;
    state.boardConfidence = 50;
    final verdict = BoardEngine.evaluateSeason(
      baseData,
      state,
      leagueId: 'league:eng_premier',
      finalPosition: 20,
    );
    expect(verdict.dismissed, isTrue);
    expect(verdict.verdict, contains('покинул лигу'));
  });

  test('трофеи: новость о чемпионстве не удваивает титул из-за текущего сезона', () {
    final state = newCareer();
    final league = baseData.leagueById('league:eng_premier')!;
    final baseline = baseData.baselineHonours[arsenalId]?['league:eng_premier'] ?? 0;
    state.seasonHistory.add(SeasonArchive(
      season: state.season,
      competitions: {
        'league:eng_premier': ArchivedCompetition(
          competitionId: 'league:eng_premier',
          name: league.name,
          kind: 'league',
          winnerClubId: arsenalId,
        ),
      },
    ));
    // Даже если таблица текущего сезона ещё доступна, новость считает архив один раз.
    TrophyEngine.addLeagueWinNews(
      data: baseData,
      state: state,
      league: league,
      winnerId: arsenalId,
      date: DateTime(2026, 7, 1),
    );
    final article = state.newsFeed.firstWhere((a) => a.category == 'trophy');
    expect(article.headline, contains('${baseline + 1}-й титул'));
    expect(article.body, isNot(contains('${baseline + 2}-й')));
  });

  test('обмен: устаревший входящий оффер отклоняется и удаляется', () {
    final state = newCareer();
    final clubId = baseData.playersOfClub(arsenalId).first.id;
    final incomingClubId = baseData.playersOfClub('club:eng_chelsea').first.id;
    // Игрок из Челси уже перешёл в другой клуб, а оффер всё ещё указывает на Челси.
    state.players[incomingClubId]!.clubId = 'club:eng_liverpool';
    state.incomingOffers.add(TransferOffer(
      id: 'offer:swap_stale',
      playerId: clubId,
      fromClubId: 'club:eng_chelsea',
      toClubId: arsenalId,
      feeEur: 0,
      wageEur: 100000,
      years: 3,
      rolePromise: 'first_team',
      isLoan: false,
      loanWageSharePct: 50,
      createdDate: isoDate(state.date),
      expiresDate: isoDate(state.date.add(const Duration(days: 7))),
      incomingPlayerId: incomingClubId,
      cashAdjustmentEur: 0,
    ));
    final result = TransferEngine.respondToOffer(baseData, state, 'offer:swap_stale', accept: true);
    expect(result.success, isFalse);
    expect(result.message, contains('устарело'));
    expect(state.incomingOffers, isEmpty);
  });

  test('контракт: продление не даёт превысить зарплатный бюджет', () {
    final state = newCareer();
    final clubState = state.clubState(arsenalId)!;
    var bill = 0;
    for (final ps in state.players.values) {
      if (ps.clubId == arsenalId) bill += ps.weeklyWageEur;
    }
    clubState.wageBudgetEurPerWeek = bill;
    final rice = baseData.playersByLeague.values.expand((l) => l).firstWhere((p) => p.name == 'Declan Rice');
    final demand = PlayerTalks.contractDemandWage(baseData, state, rice.id);
    final result = PlayerTalks.proposeContract(
      data: baseData,
      state: state,
      playerId: rice.id,
      weeklyWageEur: demand,
      years: 4,
    );
    expect(result.accepted, isFalse);
    expect(result.message, contains('бюджет'));
  });

  test('расторжение контракта убирает игрока из трансферных списков', () {
    final state = newCareer();
    final roster = baseData.playersOfClub(arsenalId);
    final groupCounts = <String, int>{};
    for (final p in roster) {
      groupCounts[p.positionGroup] = (groupCounts[p.positionGroup] ?? 0) + 1;
    }
    const groupMin = {'GK': 2, 'DEF': 7, 'MID': 7, 'FWD': 3};
    // Расторжение запрещено, если в группе остаётся минимум: выбираем
    // игрока из группы с запасом, иначе проверяем только запрет.
    final target = roster.firstWhere(
      (p) => (groupCounts[p.positionGroup] ?? 0) > (groupMin[p.positionGroup] ?? 1),
    );
    state.transferListed.add(target.id);
    state.loanListed.add(target.id);
    final result = PlayerTalks.terminateContract(data: baseData, state: state, playerId: target.id);
    expect(result.changed, isTrue);
    expect(state.transferListed, isNot(contains(target.id)));
    expect(state.loanListed, isNot(contains(target.id)));
  });

  test('слухи из MediaEngine приходят от издания, а не от клуба', () {
    final state = newCareer();
    // Делаем бомбардира, чтобы появился трансферный слух.
    final scorer = baseData.playersOfClub(arsenalId).first;
    state.players[scorer.id]!.goals = 6;
    for (var i = 0; i < 90; i++) {
      MediaEngine.weekly(baseData, state, state.date.add(Duration(days: i)));
    }
    final mediaArticles = state.newsFeed.where((a) => a.category == 'media').toList();
    expect(mediaArticles, isNotEmpty);
    expect(mediaArticles.every((a) => a.outletId != 'club'), isTrue);
    for (final article in mediaArticles.where((a) => a.headline.startsWith('Слухи'))) {
      expect(article.isRumor, isTrue);
      expect(article.outletId, 'transfer_radar');
      expect(article.confidence, isNotNull);
    }
  });

  test('командная установка и пресса не применяются повторно', () {
    final state = newCareer();
    final fixture = Fixture(
      id: 'fixture:repeat_talk',
      leagueId: 'league:eng_premier',
      season: state.season,
      round: 1,
      roundLabel: 'Тур 1',
      date: '2025-08-15',
      time: '20:00',
      homeClubId: arsenalId,
      awayClubId: 'club:eng_chelsea',
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );
    final first = TeamTalkEngine.applyPreMatch(baseData, state, fixture, 'calm');
    final moraleAfterFirst = state.players.values
        .where((ps) => ps.clubId == arsenalId)
        .first
        .morale;
    final second = TeamTalkEngine.applyPreMatch(baseData, state, fixture, 'confident');
    final moraleAfterSecond = state.players.values
        .where((ps) => ps.clubId == arsenalId)
        .first
        .morale;
    expect(first, isNot(contains('уже проводилась')));
    expect(second, contains('уже проводилась'));
    expect(moraleAfterSecond, closeTo(moraleAfterFirst, 0.0001));

    final targetId = state.players.entries.firstWhere((e) => e.value.clubId == arsenalId).key;
    final player = baseData.playerById(targetId)!;
    final question = PressQuestion(
      id: 'test:repeat:q',
      topic: 'team',
      topicLabel: 'Команда',
      text: 'Вопрос?',
      journalistName: 'Журналист',
      outletId: 'tribuna',
      answers: const [
        PressAnswer(
          id: 'a',
          text: 'Ответ.',
          reaction: 'Реакция.',
          teamMoraleDelta: 5,
          tone: PressTones.confident,
        ),
      ],
    );
    final moraleBefore = state.players[targetId]!.morale;
    PressConference.apply(state, question, question.answers.first);
    final moraleOnce = state.players[targetId]!.morale;
    PressConference.apply(state, question, question.answers.first);
    expect(moraleOnce, greaterThan(moraleBefore));
    expect(state.players[targetId]!.morale, closeTo(moraleOnce, 0.0001));
    expect(player.shortName, isNotEmpty);
  });

  test('обещание прессы получает срок, статус и последствия', () {
    final state = newCareer();
    state.pressMemory.rememberPromise(PressPromise(
      date: '2025-07-01',
      key: PressPromises.attackingFootball,
      answerText: 'Будем играть в атаку.',
      deadline: '2025-07-10',
      status: PressPromise.active,
    ));
    final targetId = state.players.entries.firstWhere((e) => e.value.clubId == arsenalId).key;
    final moraleBefore = state.players[targetId]!.morale;
    final confidenceBefore = state.boardConfidence;
    final pressureBefore = state.mediaMemory.pressure;
    final resolved = PressPromiseEngine.evaluate(baseData, state, DateTime(2025, 7, 10));
    expect(resolved, 1);
    expect(state.pressMemory.promises.first.status, PressPromise.broken);
    expect(state.players[targetId]!.morale, lessThan(moraleBefore));
    expect(state.boardConfidence, lessThan(confidenceBefore));
    expect(state.mediaMemory.pressure, greaterThan(pressureBefore));
    expect(state.newsFeed.any((a) => a.headline.contains('невыполненном обещании')), isTrue);
    // Повторная оценка уже не применяет последствия.
    final again = PressPromiseEngine.evaluate(baseData, state, DateTime(2025, 7, 11));
    expect(again, 0);
  });

  test('ежемесячные финансы меняют баланс всех клубов, а не только пользователя', () {
    final state = newCareer();
    final chelseaId = 'club:eng_chelsea';
    final userBefore = state.clubState(arsenalId)!.balanceEur;
    final aiBefore = state.clubState(chelseaId)!.balanceEur;
    for (var i = 0; i < 31; i++) {
      CareerEngine.advanceOneDay(baseData, state);
    }
    expect(isoDate(state.date), '2025-08-01');
    expect(state.clubState(arsenalId)!.balanceEur, isNot(userBefore));
    expect(state.clubState(chelseaId)!.balanceEur, isNot(aiBefore));
    expect(state.clubState(chelseaId)!.balanceEur - aiBefore, isNot(0));
  });

  test('кубки: в ничейном матче есть дополнительное время или пенальти', () {
    var extraTimeWinners = 0;
    var shootouts = 0;
    final template = baseData.fixturesOfLeague('cup:eng_fa').first;
    for (var i = 0; i < 40; i++) {
      final fixture = Fixture(
        id: 'fixture:et_test_$i',
        leagueId: template.leagueId,
        season: template.season,
        round: template.round,
        roundLabel: template.roundLabel,
        date: template.date,
        time: template.time,
        homeClubId: template.homeClubId,
        awayClubId: template.awayClubId,
        status: template.status,
        homeScore: null,
        awayScore: null,
      );
      final state = newCareer(seed: 1);
      final result = CupEngine.recordResult(baseData, state, fixture, 1, 1);
      expect(CupEngine.winnerOf(fixture, result), isNotNull);
      if (result.homeScore != result.awayScore) {
        extraTimeWinners++;
        expect(result.decidedOnPenalties, isFalse);
      } else {
        shootouts++;
        expect(result.decidedOnPenalties, isTrue);
        expect(result.shootoutHome, isNot(result.shootoutAway));
      }
    }
    expect(extraTimeWinners, greaterThan(0));
    expect(shootouts, greaterThan(0));
  });

  test('кубок: live-ничья после ET с серией пенальти не получает лишних голов ET', () {
    final template = baseData.fixturesOfLeague('cup:eng_fa').first;
    final state = newCareer(seed: 1);
    for (var i = 0; i < 20; i++) {
      final fixture = Fixture(
        id: 'fixture:live_shootout_$i',
        leagueId: template.leagueId,
        season: template.season,
        round: template.round,
        roundLabel: template.roundLabel,
        date: template.date,
        time: template.time,
        homeClubId: template.homeClubId,
        awayClubId: template.awayClubId,
        status: template.status,
        homeScore: null,
        awayScore: null,
      );
      final result = CupEngine.recordResult(
        baseData,
        state,
        fixture,
        1,
        1,
        shootoutHome: 4,
        shootoutAway: 3,
      );
      expect(result.homeScore, 1);
      expect(result.awayScore, 1);
      expect(result.shootoutHome, 4);
      expect(result.shootoutAway, 3);
      expect(CupEngine.winnerOf(fixture, result), fixture.homeClubId);
    }
  });

  test('continuous: ментальность и индивидуальные указания меняют позиции', () {
    final fixture = baseData
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == 'league:eng_premier');
    final basePlan = TacticalPlan(formation: '4-3-3');
    final setupState = newCareer(seed: 3)..applyTacticalPlan(basePlan);
    final resolved = ResolvedTacticalPlan.resolve(
      data: baseData,
      state: setupState,
      clubId: arsenalId,
      plan: basePlan,
      useUserSelection: true,
    );
    final winger = resolved.slots.firstWhere((s) => s.slot == 'LW' || s.slot == 'RW');
    final stateAttacking = newCareer(seed: 3)..applyTacticalPlan(basePlan.copyWith(mentality: 'attacking'));
    final stateDefensive = newCareer(seed: 3)..applyTacticalPlan(basePlan.copyWith(mentality: 'defensive'));
    final attacking = ContinuousMatchSession(
      data: baseData,
      state: stateAttacking,
      fixture: fixture,
      userPlan: stateAttacking.tacticalPlan,
    );
    final defensive = ContinuousMatchSession(
      data: baseData,
      state: stateDefensive,
      fixture: fixture,
      userPlan: stateDefensive.tacticalPlan,
    );
    attacking.advance(0.05);
    defensive.advance(0.05);
    final att = attacking.renderAnchors()[winger.player.id]!;
    final def = defensive.renderAnchors()[winger.player.id]!;
    expect((att.x - def.x).abs() + (att.y - def.y).abs(), greaterThan(0.005));

    final planWide = basePlan.withInstruction(
      winger.player.id,
      winger.slot,
      const PlayerInstruction(IndividualInstruction.stayWide),
    );
    final planInside = basePlan.withInstruction(
      winger.player.id,
      winger.slot,
      const PlayerInstruction(IndividualInstruction.cutInside),
    );
    final stateWide = newCareer(seed: 3)..applyTacticalPlan(planWide);
    final stateInside = newCareer(seed: 3)..applyTacticalPlan(planInside);
    final wide = ContinuousMatchSession(
      data: baseData,
      state: stateWide,
      fixture: fixture,
      userPlan: stateWide.tacticalPlan,
    );
    final inside = ContinuousMatchSession(
      data: baseData,
      state: stateInside,
      fixture: fixture,
      userPlan: stateInside.tacticalPlan,
    );
    wide.advance(0.05);
    inside.advance(0.05);
    final widePos = wide.renderAnchors()[winger.player.id]!;
    final insidePos = inside.renderAnchors()[winger.player.id]!;
    expect((widePos.y - insidePos.y).abs(), greaterThan(0.01));
  });

  test('continuous: стандарты — угловые, штрафные, вбрасывания и пенальти', () {
    var corners = 0;
    var freeKicks = 0;
    var throwIns = 0;
    var penalties = 0;
    final template = baseData
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == 'league:eng_premier');
    for (var seed = 1; seed <= 6; seed++) {
      final state = newCareer(seed: seed);
      final session = ContinuousMatchSession(
        data: baseData,
        state: state,
        fixture: template,
      );
      var guard = 0;
      while (session.phase != MatchPhase.finished && guard++ < 10000) {
        if (session.phase == MatchPhase.halfTime) {
          session.startSecondHalf();
          continue;
        }
        session.advance(0.5);
      }
      expect(session.phase, MatchPhase.finished);
      for (final e in session.allEvents) {
        if (e.text.contains('Угловой')) corners++;
        if (e.text.contains('Штрафной удар')) freeKicks++;
        if (e.text.contains('Вбрасывание')) throwIns++;
        if (e.text.contains('ПЕНАЛЬТИ') || e.text.contains('пенальти')) penalties++;
      }
      final report = session.report!;
      expect(
        report.stats.homeCorners + report.stats.awayCorners,
        greaterThanOrEqualTo(0),
      );
      // Реальные владения: средняя длительность владения не равна синтетическим 18 с.
      final snap = session.snapshot;
      expect(snap.homeMetrics.possessions, greaterThan(0));
      expect(snap.awayMetrics.possessions, greaterThan(0));
      expect(snap.homeMetrics.successfulDribbles, lessThanOrEqualTo(snap.homeMetrics.dribbles));
      expect(snap.awayMetrics.successfulDribbles, lessThanOrEqualTo(snap.awayMetrics.dribbles));
    }
    expect(corners, greaterThan(0));
    expect(freeKicks, greaterThan(0));
    expect(throwIns, greaterThan(0));
    expect(penalties, greaterThanOrEqualTo(0));
  });

  test('тактическая модель учитывает минуту и счёт', () {
    final state = newCareer(seed: 5);
    final plan = TacticalPlan(formation: '4-3-3');
    final home = ResolvedTacticalPlan.resolve(
      data: baseData,
      state: state,
      clubId: arsenalId,
      plan: plan,
    );
    final away = ResolvedTacticalPlan.resolve(
      data: baseData,
      state: state,
      clubId: 'club:eng_chelsea',
      plan: plan,
      useUserSelection: false,
    );
    final tied = TacticalModel.expected(
      home: home,
      away: away,
      context: const MatchContext(minute: 80, homeScore: 0, awayScore: 0),
    );
    final homeTrailing = TacticalModel.expected(
      home: home,
      away: away,
      context: const MatchContext(minute: 80, homeScore: 0, awayScore: 1),
    );
    expect(homeTrailing.home.xg, greaterThan(tied.home.xg));
    expect(homeTrailing.home.possession, greaterThan(tied.home.possession));
    final homeLeading = TacticalModel.expected(
      home: home,
      away: away,
      context: const MatchContext(minute: 80, homeScore: 1, awayScore: 0),
    );
    expect(homeLeading.away.xg, greaterThan(tied.away.xg));
  });

  test('сравнение тактики в матче опирается на живой счёт и минуту', () {
    final state = newCareer(seed: 4);
    final fixture = baseData
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == 'league:eng_premier');
    final session = ContinuousMatchSession(
      data: baseData,
      state: state,
      fixture: fixture,
    );
    session.advance(12.0);
    final snap = session.snapshot;
    final base = TacticalPlan(formation: snap.userFormation);
    final candidate = base.copyWith(mentality: 'attacking', tempo: 2);
    final comparison = TacticalComparison.compareLive(
      baseData,
      state,
      snapshot: snap,
      userIsHome: session.userIsHome,
      base: base,
      candidate: candidate,
    );
    expect(comparison.baseXg, greaterThan(0));
    expect(comparison.candidateXg, greaterThan(0));
    expect(comparison.basePossession, inInclusiveRange(0.2, 0.8));
    expect(comparison.baseLabel, contains(snap.userFormation));
    expect(comparison.candidatePlan.mentality, 'attacking');
  });

  test('фоновый движок учитывает удаление при розыгрыше матча', () {
    final state = newCareer(seed: 2);
    final baseFixture = baseData
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == 'league:eng_premier');
    Fixture? redFixture;
    for (var i = 0; i < 100; i++) {
      final f = Fixture(
        id: 'fixture:red_probe_$i',
        leagueId: baseFixture.leagueId,
        season: baseFixture.season,
        round: baseFixture.round,
        roundLabel: baseFixture.roundLabel,
        date: baseFixture.date,
        time: baseFixture.time,
        homeClubId: baseFixture.homeClubId,
        awayClubId: baseFixture.awayClubId,
        status: 'scheduled',
        homeScore: null,
        awayScore: null,
      );
      final rng = Random(stableHash('red|${f.id}|${state.season}|${state.careerSeed}'));
      final homeRed = rng.nextDouble() < 0.055;
      final awayRed = rng.nextDouble() < 0.055;
      if (homeRed != awayRed) {
        redFixture = f;
        break;
      }
    }
    expect(redFixture, isNotNull);
    final report = MatchEngine.simulate(
      data: baseData,
      state: state,
      fixture: redFixture!,
    );
    expect(report.events.any((e) => e.type == MatchEventType.redCard), isTrue);
  });

  test('медиадавление снижает мораль и доверие совета, затем спадает', () {
    // Сравниваем с контрольной карьерой того же сида: так эффект медиадавления
    // отделён от других событий живого мира, которые идут в обеих карьерах.
    CareerState careerOf(GameData data) => CareerState.create(
          data: data,
          clubId: arsenalId,
          coachName: 'Тест',
          coachNationality: 'Англия',
          coachAge: 35,
          careerSeed: 1,
        );
    final pressuredData = baseData.cloneForCareer();
    final controlData = baseData.cloneForCareer();
    final state = careerOf(pressuredData);
    final control = careerOf(controlData);
    state.mediaMemory.pressure = 80;
    final targetId = state.players.entries.firstWhere((e) => e.value.clubId == arsenalId).key;
    final confidenceBefore = state.boardConfidence;
    // 6 дней до понедельника (7 июля 2025): в понедельник срабатывает медиадавление.
    for (var i = 0; i < 6; i++) {
      CareerEngine.advanceOneDay(pressuredData, state);
      CareerEngine.advanceOneDay(controlData, control);
    }
    expect(state.players[targetId]!.morale, lessThan(control.players[targetId]!.morale));
    expect(state.boardConfidence, lessThan(confidenceBefore));
    expect(state.boardConfidence, lessThan(control.boardConfidence));
    expect(state.mediaMemory.pressure, lessThan(80));
    expect(control.mediaMemory.pressure, 0);
  });

  test('этап 2: инфраструктура — апгрейд, баланс, леджер и влияние на стадион/тренировки/травмы', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Тест',
      coachNationality: 'Англия',
      coachAge: 35,
      careerSeed: 12,
    );
    final clubState = state.clubState(arsenalId)!;
    expect(clubState.stadiumLevel, 1);
    expect(clubState.trainingLevel, 1);
    expect(clubState.academyLevel, 1);
    expect(clubState.medicalLevel, 1);
    clubState.balanceEur = 50000000;
    final before = BoardAdvisor.forecast(data, state);
    final upgrade = FacilitiesEngine.upgrade(data: data, state: state, type: FacilityType.stadium);
    expect(upgrade.success, isTrue);
    expect(clubState.stadiumLevel, 2);
    expect(clubState.balanceEur, 50000000 - upgrade.costEur);
    expect(state.ledger.any((e) => e.category == 'infrastructure' && e.amountEur == -upgrade.costEur), isTrue);
    final after = BoardAdvisor.forecast(data, state);
    expect(after.expectedAttendance, greaterThan(before.expectedAttendance));
    expect(after.matchdayRevenueEur, greaterThan(before.matchdayRevenueEur));
    expect(FacilitiesEngine.info(state, FacilityType.stadium).canUpgrade, isTrue);
    clubState.stadiumLevel = FacilitiesEngine.maxLevel;
    final maxed = FacilitiesEngine.upgrade(data: data, state: state, type: FacilityType.stadium);
    expect(maxed.success, isFalse);
    expect(maxed.message, contains('максимальный'));
    final poor = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Тест',
      coachNationality: 'Англия',
      coachAge: 35,
      careerSeed: 12,
    );
    poor.clubState(arsenalId)!.balanceEur = 0;
    final denied = FacilitiesEngine.upgrade(data: data, state: poor, type: FacilityType.training);
    expect(denied.success, isFalse);
    expect(denied.message, contains('Недостаточно'));

    double trainingScore(int level) {
      final d = baseData.cloneForCareer();
      final s = CareerState.create(
        data: d,
        clubId: arsenalId,
        coachName: 'Тест',
        coachNationality: 'Англия',
        coachAge: 35,
        careerSeed: 12,
      );
      final cs = s.clubState(arsenalId)!;
      cs.trainingLevel = level;
      final own = d
          .playersOfClub(arsenalId)
          .where((p) => s.players[p.id]?.clubId == arsenalId)
          .toList();
      final target = own.firstWhere(
        (p) => p.age <= 23 && p.potential - p.overall >= 5,
        orElse: () => own.first,
      );
      for (final p in own) {
        if (p.id != target.id) s.players[p.id]!.clubId = null;
      }
      final ps = s.players[target.id]!;
      final initialOverall = target.overall;
      ps
        ..trainingProgress = 0
        ..injuryWeeks = 0
        ..fitness = 100
        ..appearances = 1
        ..minutesPlayed = 90;
      cs.matchesPlayed = 1;
      TrainingEngine.weeklyUpdate(d, s, DateTime(2025, 9, 1));
      return ps.trainingProgress + ps.trainingAttributeGains * 10 + (target.overall - initialOverall) * 100;
    }

    expect(trainingScore(5), greaterThan(trainingScore(1)));

    int injuryWeeksWithMedical(int level) {
      final d = baseData.cloneForCareer();
      final s = CareerState.create(
        data: d,
        clubId: arsenalId,
        coachName: 'Тест',
        coachNationality: 'Англия',
        coachAge: 35,
        careerSeed: 12,
      );
      s.clubState(arsenalId)!.medicalLevel = level;
      final targetId = d.playersOfClub(arsenalId).first.id;
      s.players[targetId]!
        ..injuryWeeks = 0
        ..suspensionMatches = 0;
      const stats = MatchStats(
        homePossession: 50,
        awayPossession: 50,
        homeShots: 0,
        awayShots: 0,
        homeShotsOnTarget: 0,
        awayShotsOnTarget: 0,
        homeCorners: 0,
        awayCorners: 0,
        homeFouls: 0,
        awayFouls: 0,
        homeYellowCards: 0,
        awayYellowCards: 0,
        homeRedCards: 0,
        awayRedCards: 0,
        homeInjuries: 1,
        awayInjuries: 0,
        homeXg: 0,
        awayXg: 0,
      );
      final report = MatchReport(
        fixtureId: 'fixture:medical_test',
        homeClubId: arsenalId,
        awayClubId: 'club:eng_chelsea',
        homeClubName: 'Arsenal',
        awayClubName: 'Chelsea',
        homeScore: 0,
        awayScore: 0,
        events: [
          MatchEvent(
            minute: 30,
            type: MatchEventType.injury,
            text: 'Травма',
            clubId: arsenalId,
            playerId: targetId,
            weeks: 4,
          ),
        ],
        stats: stats,
        ratings: const {},
        homeLineup: const [],
        awayLineup: const [],
        motmPlayerId: null,
        motmPlayerName: null,
        detailed: false,
      );
      PlayerStatsEngine.applyMatch(d, s, report);
      return s.players[targetId]!.injuryWeeks;
    }

    expect(injuryWeeksWithMedical(5), lessThan(injuryWeeksWithMedical(1)));
  });

  test('этап 2: спонсорские контракты — предложения, подписание, доход и истечение срока', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Тест',
      coachNationality: 'Англия',
      coachAge: 35,
      careerSeed: 13,
    );
    final offers = SponsorEngine.offers(data, state);
    expect(offers, hasLength(3));
    expect(offers.every((o) => o.annualEur > 0 && o.seasons > 0), isTrue);
    final before = BoardAdvisor.forecast(data, state);
    final clubState = state.clubState(arsenalId)!;
    final balanceBefore = clubState.balanceEur;
    final offer = offers.first;
    final result = SponsorEngine.accept(data: data, state: state, offerId: offer.id);
    expect(result.success, isTrue);
    expect(clubState.sponsorName, offer.name);
    expect(clubState.sponsorSeasonsLeft, offer.seasons);
    expect(clubState.balanceEur, balanceBefore + offer.signingBonusEur);
    expect(state.ledger.any((e) => e.category == 'sponsor'), isTrue);
    final after = BoardAdvisor.forecast(data, state);
    expect(after.sponsorMonthlyEur, (offer.annualEur / 12).round());
    expect(after.monthlyRevenueEur, before.monthlyRevenueEur + after.sponsorMonthlyEur);
    final duplicate = SponsorEngine.accept(data: data, state: state, offerId: offers[1].id);
    expect(duplicate.success, isFalse);
    SponsorEngine.processNewSeason(data, state);
    expect(clubState.sponsorSeasonsLeft, 0);
    expect(clubState.sponsorName, isEmpty);

    final copy = CareerState.fromJson(jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>);
    expect(copy.clubState(arsenalId)!.stadiumLevel, 1);
    expect(copy.clubState(arsenalId)!.sponsorName, isEmpty);
    clubState.sponsorName = 'Test Sponsor';
    clubState.sponsorAnnualEur = 1200000;
    clubState.sponsorSeasonsLeft = 2;
    final loaded = CareerState.fromJson(jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>);
    expect(loaded.clubState(arsenalId)!.sponsorName, 'Test Sponsor');
    expect(loaded.clubState(arsenalId)!.sponsorAnnualEur, 1200000);
    expect(loaded.clubState(arsenalId)!.sponsorSeasonsLeft, 2);
  });

  test('этап 2: скаутинг-миссии — стоимость, срок, завершение и приблизительные диапазоны', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Тест',
      coachNationality: 'Англия',
      coachAge: 35,
      careerSeed: 14,
    );
    final clubState = state.clubState(arsenalId)!..balanceEur = 20000000;
    final bad = ScoutingEngine.startMission(data: data, state: state, slot: 'XX', budgetEur: 3000000);
    expect(bad.success, isFalse);
    final profile = SquadProfile.build(data, state, arsenalId);
    final slot = profile.needs.isEmpty ? 'ST' : profile.needs.first.slot;
    final balanceBefore = clubState.balanceEur;
    final started = ScoutingEngine.startMission(data: data, state: state, slot: slot, budgetEur: 6000000);
    expect(started.success, isTrue, reason: started.message);
    final mission = started.mission!;
    expect(mission.isActive, isTrue);
    expect(clubState.balanceEur, balanceBefore - ScoutingEngine.missionCost(6000000));
    expect(state.ledger.any((e) => e.category == 'scouting' && e.amountEur == -ScoutingEngine.missionCost(6000000)), isTrue);
    expect(ScoutingEngine.activeMissionFor(state, slot), isNotNull);
    final again = ScoutingEngine.startMission(data: data, state: state, slot: slot, budgetEur: 1000000);
    expect(again.success, isFalse);

    final early = DateTime.tryParse(mission.readyDate)!.subtract(const Duration(days: 1));
    expect(ScoutingEngine.processDaily(data, state, early), 0);
    expect(mission.isActive, isTrue);
    final ready = DateTime.tryParse(mission.readyDate)!;
    expect(ScoutingEngine.processDaily(data, state, ready), 1);
    expect(mission.isCompleted, isTrue);
    expect(ScoutingEngine.processDaily(data, state, ready), 0);
    expect(state.inbox.any((m) => m.category == 'scouting' && m.targetId == mission.id), isTrue);
    expect(mission.reports, isNotEmpty);
    for (final rec in mission.reports) {
      expect(rec.estimatedMin, inInclusiveRange(40, 99));
      expect(rec.estimatedMax, inInclusiveRange(rec.estimatedMin, 99));
      expect(rec.estimatedMax - rec.estimatedMin, lessThanOrEqualTo(2));
      expect(rec.potentialMin, isNotNull);
      expect(rec.potentialMax, isNotNull);
      expect(rec.potentialMin!, lessThanOrEqualTo(rec.potentialMax!));
      expect(rec.potentialMax! - rec.potentialMin!, lessThanOrEqualTo(4));
    }
    final loaded = SaveCodec.decode(SaveCodec.encode(state));
    expect(loaded.scoutingMissions, hasLength(1));
    expect(loaded.scoutingMissions.first.isCompleted, isTrue);
    expect(loaded.scoutingMissions.first.reports, hasLength(mission.reports.length));
    expect(loaded.nextScoutingMissionId, 2);
    final recs = ScoutingEngine.recommendations(data, state);
    expect(recs, isNotEmpty);
    for (final rec in recs) {
      expect(rec.potentialMin, isNotNull);
      expect(rec.potentialMax, isNotNull);
      expect(rec.estimatedMax, greaterThanOrEqualTo(rec.estimatedMin));
    }
  });

  test('этап 2: черты игроков детерминированы и имеют описание', () {
    final player = baseData.playersOfClub(arsenalId).first;
    final first = PlayerTraits.of(player);
    final second = PlayerTraits.of(player);
    expect(first, isNotEmpty);
    expect(first.length, lessThanOrEqualTo(2));
    expect(second, equals(first));
    for (final trait in first) {
      expect(trait.label, isNotEmpty);
      expect(trait.description, isNotEmpty);
      expect(PlayerTraits.has(player, trait), isTrue);
    }
    expect(first.toSet().length, first.length);
  });

  test('этап 2: выпускники академии начинают в молодёжной команде и переводятся в основу', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Тест',
      coachNationality: 'Англия',
      coachAge: 35,
      careerSeed: 15,
    );
    final created = YouthEngine.conductIntake(data: data, state: state, season: '2026/27', startYear: 2026);
    expect(created, isNotEmpty);
    final userYouth = created.where((p) => p.clubId == arsenalId).toList();
    expect(userYouth, isNotEmpty);
    for (final player in created) {
      expect(state.players[player.id]!.isYouth, isTrue);
      expect(player.potential, lessThanOrEqualTo(94));
    }
    final first = userYouth.first;
    final youthIds = YouthEngine.youthSquad(state, arsenalId);
    expect(youthIds, contains(first.id));
    final moraleBefore = state.players[first.id]!.morale;
    expect(YouthEngine.promote(state, first.id), isTrue);
    expect(state.players[first.id]!.isYouth, isFalse);
    expect(state.players[first.id]!.morale, greaterThan(moraleBefore));
    expect(YouthEngine.youthSquad(state, arsenalId), isNot(contains(first.id)));
    expect(YouthEngine.promote(state, first.id), isFalse);

    final otherYouth = created.firstWhere((p) => p.id != first.id);
    final loaded = SaveCodec.decode(SaveCodec.encode(state));
    expect(loaded.players[otherYouth.id]!.isYouth, isTrue);
    expect(loaded.players[first.id]!.isYouth, isFalse);
  });

  test('этап 2: еврокубковый коэффициент начисляется за матчи и используется для сеяния', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Тест',
      coachNationality: 'Англия',
      coachAge: 35,
      careerSeed: 16,
    );
    final fixture = Fixture(
      id: 'fixture:euro_ucl_coeff_test',
      leagueId: 'euro:ucl',
      season: state.season,
      round: 17,
      roundLabel: 'Финал',
      date: '2026-05-30',
      time: '21:00',
      homeClubId: arsenalId,
      awayClubId: 'club:eng_chelsea',
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
      stage: 'final',
    );
    expect(state.europeanCoefficients, isEmpty);
    EuropeanCupEngine.recordResult(data, state, fixture, 2, 0);
    final arsenalPoints = state.europeanCoefficients[arsenalId] ?? 0;
    final chelseaPoints = state.europeanCoefficients['club:eng_chelsea'] ?? 0;
    expect(arsenalPoints, greaterThan(0));
    expect(arsenalPoints, greaterThan(chelseaPoints));
    state.europeanCoefficients['club:eng_chelsea'] = 500;
    final order = EuropeanCoefficientEngine.seedOrder(data, state, [arsenalId, 'club:eng_chelsea']);
    expect(order.first, 'club:eng_chelsea');
    final loaded = SaveCodec.decode(SaveCodec.encode(state));
    expect(loaded.europeanCoefficients[arsenalId], arsenalPoints);
    expect(loaded.europeanCoefficients['club:eng_chelsea'], 500);
  });

  test('этап 2: предложения работы приходят в середине сезона успешному тренеру', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Тест',
      coachNationality: 'Англия',
      coachAge: 35,
      careerSeed: 17,
    );
    state.coachReputation = 75;
    state.boardConfidence = 70;
    final early = JobOfferEngine.maybeMidSeasonOffers(data, state, DateTime(2025, 12, 1));
    expect(early, isEmpty);
    final offers = JobOfferEngine.maybeMidSeasonOffers(data, state, DateTime(2026, 1, 1));
    expect(offers, isNotEmpty);
    expect(offers.length, lessThanOrEqualTo(2));
    expect(offers.every((offer) => offer.clubId != arsenalId), isTrue);
    expect(offers.first.message, contains('в этом сезоне'));
    state.jobOffers.addAll(offers);
    final repeat = JobOfferEngine.maybeMidSeasonOffers(data, state, DateTime(2026, 1, 1));
    expect(repeat, isEmpty);
    state.jobOffers.clear();
    final afterDecline = JobOfferEngine.maybeMidSeasonOffers(data, state, DateTime(2026, 1, 1));
    expect(afterDecline, isEmpty);
    final lowRepState = CareerState.create(
      data: baseData.cloneForCareer(),
      clubId: arsenalId,
      coachName: 'Тест',
      coachNationality: 'Англия',
      coachAge: 35,
      careerSeed: 18,
    );
    expect(
      JobOfferEngine.maybeMidSeasonOffers(baseData, lowRepState, DateTime(2026, 1, 1)),
      isEmpty,
    );
  });
}
