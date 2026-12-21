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

Fixture _leagueFixture(GameData data) {
  final club = data.clubById('club:eng_arsenal')!;
  return data.fixturesOfClub(club.id).firstWhere((f) => f.leagueId == club.leagueId);
}

void _finishContinuous(ContinuousMatchSession session) {
  var guard = 0;
  while (session.phase != MatchPhase.finished && guard++ < 120000) {
    if (session.phase == MatchPhase.halfTime) {
      session.startSecondHalf();
      continue;
    }
    session.advance(0.5);
  }
  expect(session.phase, MatchPhase.finished);
}

void _finishDetailed(MatchSession session) {
  var guard = 0;
  while (session.phase != MatchPhase.finished && guard++ < 10000) {
    session.nextBeat();
  }
  expect(session.phase, MatchPhase.finished);
}

void _checkReportInvariants(MatchReport report) {
  expect(report.detailed, isTrue);
  final goals = report.events.where((e) => e.type == MatchEventType.goal).length;
  expect(goals, report.homeScore + report.awayScore);
  final yellows = report.events.where((e) => e.type == MatchEventType.yellowCard).length;
  expect(yellows, report.stats.homeYellowCards + report.stats.awayYellowCards);
  final reds = report.events.where((e) => e.type == MatchEventType.redCard).length;
  expect(reds, report.stats.homeRedCards + report.stats.awayRedCards);
  final injuries = report.events.where((e) => e.type == MatchEventType.injury).length;
  expect(injuries, report.stats.homeInjuries + report.stats.awayInjuries);
  final subs = report.events.where((e) => e.type == MatchEventType.substitution).toList();
  expect(subs.length, lessThanOrEqualTo(10));
  for (final sub in subs) {
    expect(sub.playerInId, isNotNull);
    expect(sub.playerInId, isNotEmpty);
  }
  for (var i = 1; i < report.events.length; i++) {
    expect(report.events[i].minute, greaterThanOrEqualTo(report.events[i - 1].minute));
  }
  if (report.shootoutHome == null || report.shootoutAway == null) {
    expect(report.shootoutHome, isNull);
    expect(report.shootoutAway, isNull);
  } else {
    expect(report.shootoutHome, isNot(report.shootoutAway));
  }
}

void main() {
  late Directory root;
  late GameData baseData;

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  test('банк комментариев: 4–6 вариантов на тип, без незаполненных слотов', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data);
    final fixture = _leagueFixture(data);
    final ctx = MatchCommentaryBank.contextForMatch(
      data: data,
      state: state,
      fixture: fixture,
      minute: 78,
      homeScore: 2,
      awayScore: 1,
      playerName: 'Иванов',
      clubName: 'Арсенал',
      assistName: 'Петров',
      keeperName: 'Сидоров',
      blockerName: 'Кузнецов',
      playerInName: 'Смирнов',
      playerGoals: 2,
      playerSeasonGoals: 10,
      weeks: 3,
      frame: 'bar',
      extra: '1.25',
      seed: 'bank-test',
    );
    final placeholder = RegExp(r'\{[a-zA-Z]+\}');
    for (final type in MatchCommentaryType.values) {
      final variants = MatchCommentaryBank.variantsFor(type);
      expect(variants.length, inInclusiveRange(4, 6), reason: type.name);
      for (var i = 0; i < 8; i++) {
        final text = MatchCommentaryBank.text(
          type,
          ctx.copyWith(seed: 'seed-$i'),
          variantSeed: 'variant-$i',
        );
        expect(text, isNotEmpty, reason: '${type.name}#$i');
        expect(placeholder.hasMatch(text), isFalse, reason: '$text');
      }
    }
    // Контекст действительно влияет на формулировку.
    expect(MatchCommentaryBank.goal(ctx), contains('Иванов'));
    expect(MatchCommentaryBank.goal(ctx), contains('Арсенал'));
    expect(MatchCommentaryBank.goal(ctx), contains('2:1'));
    expect(MatchCommentaryBank.goal(ctx.copyWith(playerGoals: 3)), contains('Хет-трик'));
    expect(MatchCommentaryBank.woodwork(ctx), contains('перекладину'));
    expect(MatchCommentaryBank.injury(ctx), contains('3 нед.'));
    expect(MatchCommentaryBank.substitution(ctx.copyWith(extra: 'forced')), contains('Вынужденная замена'));

    final intro = MatchCommentaryBank.intro(data: data, state: state, fixture: fixture);
    expect(placeholder.hasMatch(intro), isFalse);
    expect(intro, contains('Тренер:'));
    expect(
      MatchCommentaryBank.intro(data: data, state: state, fixture: fixture),
      intro,
      reason: 'вступление детерминировано',
    );
    // Контекст дерби, кубка и еврокубка.
    final rivalId = data.clubById('club:eng_arsenal')!.rivalClubIds.first;
    final derby = Fixture(
      id: 'fixture:stage5_derby',
      leagueId: 'league:eng_premier',
      season: state.season,
      round: 10,
      roundLabel: 'Тур 10',
      date: fixture.date,
      time: '20:00',
      homeClubId: 'club:eng_arsenal',
      awayClubId: rivalId,
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );
    expect(MatchCommentaryBank.intro(data: data, state: state, fixture: derby).toLowerCase(), contains('дерби'));
    final cup = Fixture(
      id: 'fixture:stage5_cup',
      leagueId: 'cup:stage5_test',
      season: state.season,
      round: 1,
      roundLabel: 'Кубок',
      date: fixture.date,
      time: '20:00',
      homeClubId: 'club:eng_arsenal',
      awayClubId: 'club:eng_burnley',
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );
    expect(MatchCommentaryBank.intro(data: data, state: state, fixture: cup).toLowerCase(), contains('кубков'));
    final euro = Fixture(
      id: 'fixture:stage5_euro',
      leagueId: 'euro:stage5_test',
      season: state.season,
      round: 1,
      roundLabel: 'Еврокубок',
      date: fixture.date,
      time: '20:00',
      homeClubId: 'club:eng_arsenal',
      awayClubId: 'club:eng_burnley',
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );
    expect(MatchCommentaryBank.intro(data: data, state: state, fixture: euro).toLowerCase(), contains('еврокуб'));
  });

  test('вступление и комментарии матча: серия, одинаковый банк и отсутствие слотов', () {
    final dataA = baseData.cloneForCareer();
    final dataB = baseData.cloneForCareer();
    final stateA = _newCareer(dataA, seed: 55);
    final stateB = _newCareer(dataB, seed: 55);
    final fixtureA = _leagueFixture(dataA);
    final fixtureB = _leagueFixture(dataB);
    // Серия из трёх побед для вступления.
    final club = dataA.clubById('club:eng_arsenal')!;
    final clubFixtures = dataA
        .fixturesOfClub(club.id)
        .where((f) => f.leagueId == club.leagueId)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    for (final fixture in clubFixtures.take(3)) {
      final isHome = fixture.homeClubId == club.id;
      stateA.results[fixture.id] = FixtureResult(
        homeScore: isHome ? 2 : 0,
        awayScore: isHome ? 0 : 2,
      );
    }
    final intro = MatchCommentaryBank.intro(data: dataA, state: stateA, fixture: fixtureA);
    expect(intro, contains('3 побед подряд'));

    final continuous = ContinuousMatchSession(
      data: dataA,
      state: stateA,
      fixture: fixtureA,
    );
    expect(continuous.allEvents.first.type, BeatEventType.commentary);
    expect(continuous.allEvents.first.text, contains('Тренер:'));
    expect(
      continuous.allEvents.map((e) => e.text).join('\n'),
      isNot(contains('{')),
    );

    final detailed = MatchSession(
      data: dataB,
      state: stateB,
      fixture: fixtureB,
    );
    final firstBeat = detailed.nextBeat();
    final detailedIntro = firstBeat.events.where((e) => e.type == BeatEventType.commentary).first;
    expect(detailedIntro.text, contains('Тренер:'));
    expect(detailedIntro.text, contains('Английская Премьер-лига'));
    expect(
      detailedIntro.text,
      MatchCommentaryBank.intro(data: dataB, state: stateB, fixture: fixtureB),
      reason: 'оба движка используют один метод вступления',
    );
    expect(intro, isNot(equals(detailedIntro.text)), reason: 'серия матчей влияет на вступление');
  });

  test('parity continuous и detailed: голы, карточки, травмы, замены и счёт согласованы', () {
    final dataA = baseData.cloneForCareer();
    final dataB = baseData.cloneForCareer();
    final stateA = _newCareer(dataA, seed: 73);
    final stateB = _newCareer(dataB, seed: 73);
    final fixtureA = _leagueFixture(dataA);
    final fixtureB = _leagueFixture(dataB);

    final continuous = ContinuousMatchSession(data: dataA, state: stateA, fixture: fixtureA);
    _finishContinuous(continuous);
    final detailed = MatchSession(data: dataB, state: stateB, fixture: fixtureB);
    _finishDetailed(detailed);

    _checkReportInvariants(continuous.report!);
    _checkReportInvariants(detailed.report!);
    expect(continuous.report!.fixtureId, fixtureA.id);
    expect(detailed.report!.fixtureId, fixtureB.id);
    expect(continuous.report!.homeScore, continuous.snapshot.homeScore);
    expect(continuous.report!.awayScore, continuous.snapshot.awayScore);
    expect(detailed.report!.homeScore, detailed.homeScore);
    expect(detailed.report!.awayScore, detailed.awayScore);
    // Оба движка умеют завершать матч детерминированно: повторный прогон
    // на том же состоянии даёт тот же счёт.
    final continuousAgain = ContinuousMatchSession(
      data: baseData.cloneForCareer(),
      state: _newCareer(baseData.cloneForCareer(), seed: 73),
      fixture: _leagueFixture(baseData.cloneForCareer()),
    );
    _finishContinuous(continuousAgain);
    expect(continuousAgain.report!.homeScore, continuous.report!.homeScore);
    expect(continuousAgain.report!.awayScore, continuous.report!.awayScore);
  });

  test('выводы помощника ссылаются на выбранную установку', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 77);
    final fixture = _leagueFixture(data);
    TeamTalkEngine.applyPreMatchDetailed(data, state, fixture, 'calm');
    expect(
      TeamTalkEngine.preMatchTalkSummary(state, fixture.id),
      contains('Установка перед матчем:'),
    );

    final continuous = ContinuousMatchSession(data: data, state: state, fixture: fixture);
    expect(continuous.assistantContext.talkNote, contains('Установка перед матчем:'));
    final continuousReview = continuous.assistant.manualReview(continuous.assistantContext);
    expect(continuousReview.body, contains('Установка перед матчем:'));

    final detailed = MatchSession(data: data, state: state, fixture: fixture);
    expect(detailed.assistantContext.talkNote, contains('Установка перед матчем:'));
    final detailedReview = detailed.assistant.manualReview(detailed.assistantContext);
    expect(detailedReview.body, contains('Установка перед матчем:'));
  });

  test('подготовка показывает имя и стиль тренера соперника', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 81);
    final fixture = _leagueFixture(data);
    final analysis = PreMatchAnalyzer.analyze(
      data: data,
      state: state,
      fixture: fixture,
      userPlan: state.tacticalPlan,
    );
    expect(analysis.opponentManagerLine, contains('Тренер:'));
    expect(analysis.opponentManagerLine, contains('·'));
    final opponentId =
        fixture.homeClubId == state.clubId ? fixture.awayClubId : fixture.homeClubId;
    final strategy = ClubStrategyEngine.strategyOf(data, state, opponentId);
    expect(analysis.opponentManagerLine, contains(strategy.managerName));
    expect(analysis.opponentManagerLine, contains(ClubStrategyEngine.styleLabel(strategy.style)));
  });

  test('финансы: источник события в леджере, коммерческое событие и прогноз с расшифровкой', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 91);
    final clubState = state.clubState(state.clubId)!;
    clubState.sponsorName = 'Тест-Спонсор';
    clubState.sponsorAnnualEur = 4000000;
    final template = ClubEventEngine.templateById('sponsor_community_day')!;
    state.clubEvents.activeEvent = ClubEvent(
      id: 'club_event:stage5_sponsor',
      templateId: template.id,
      date: isoDate(state.date),
      category: template.category,
      delivery: ClubEventDelivery.inboxChoice,
      title: template.title,
      body: template.body,
      choices: template.choices,
      requiresAction: true,
    );
    final balanceBefore = clubState.balanceEur;
    final ledgerBefore = state.ledger.length;
    final outcome = ClubEventEngine.resolve(data, state, 'club_event:stage5_sponsor', 'commercial');
    expect(outcome.applied, isTrue);
    expect(clubState.balanceEur, greaterThan(balanceBefore));
    expect(state.ledger.length, ledgerBefore + 1);
    final entry = state.ledger.last;
    expect(entry.category, 'sponsor');
    expect(entry.amountEur, greaterThan(0));
    expect(entry.source, contains('Событие клуба'));
    final restoredEntry = FinanceEntry.fromJson(jsonDecode(jsonEncode(entry.toJson())) as Map<String, dynamic>);
    expect(restoredEntry.source, entry.source);
    final legacyEntry = FinanceEntry.fromJson({
      'id': 'finance:1',
      'date': '2025-07-01',
      'category': 'sponsor',
      'description': 'Старая запись',
      'amountEur': 1000,
    });
    expect(legacyEntry.source, isEmpty);

    final forecast = BoardAdvisor.forecast(data, state);
    expect(forecast.tvRevenueEur, greaterThanOrEqualTo(0));
    expect(forecast.commercialRevenueEur, greaterThanOrEqualTo(0));
    expect(
      forecast.monthlyRevenueEur,
      forecast.tvRevenueEur +
          forecast.commercialRevenueEur +
          forecast.matchdayRevenueEur +
          forecast.sponsorMonthlyEur,
    );
    expect(forecast.warnings, isNotEmpty);
  });

  test('совет директоров: публичное заявление пишется в журнал доверия', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 95);
    state.boardConfidence = 70;
    final before = state.boardConfidence;
    final logBefore = state.boardConfidenceLog.length;
    final template = ClubEventEngine.templateById('board_statement')!;
    state.clubEvents.activeEvent = ClubEvent(
      id: 'club_event:stage5_board',
      templateId: template.id,
      date: isoDate(state.date),
      category: template.category,
      delivery: ClubEventDelivery.inboxChoice,
      title: template.title,
      body: template.body,
      choices: template.choices,
      requiresAction: true,
    );
    final outcome = ClubEventEngine.resolve(data, state, 'club_event:stage5_board', 'thank_board');
    expect(outcome.applied, isTrue);
    expect(state.boardConfidence, greaterThan(before));
    expect(state.boardConfidenceLog.length, greaterThan(logBefore));
    expect(state.boardConfidenceLog.last.reason, contains('благодарность'));
  });

  test('связь материалов прессы с игроком и сохранение новых полей', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 99);
    final fixture = _leagueFixture(data);
    final conference = PressConference.beforeMatch(data, state, fixture);
    final question = conference.questions.firstWhere(
      (q) => q.targetPlayerId != null && q.targetPlayerId!.isNotEmpty,
      orElse: () => conference.questions.first,
    );
    final response = PressResponseRecord.fromAnswer(question, question.answers.first);
    final record = PressConference.complete(state, conference, [response]);
    final articles = PressNewsEngine.processPending(data, state, date: parseIsoDate(fixture.date));
    expect(articles, isNotEmpty);
    if (question.targetPlayerId != null && question.targetPlayerId!.isNotEmpty) {
      expect(articles.every((a) => a.relatedPlayerIds.contains(question.targetPlayerId)), isTrue);
    }
    final stored = PressResponseRecord.fromJson(
      jsonDecode(jsonEncode(response.toJson())) as Map<String, dynamic>,
    );
    expect(stored.targetPlayerId, response.targetPlayerId);
    expect(state.pressHistory.first.id, record.id);
  });
}
