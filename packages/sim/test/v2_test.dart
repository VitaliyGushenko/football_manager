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

MatchReport _fakeReport({
  required String fixtureId,
  required String homeId,
  required String awayId,
  required int homeScore,
  required int awayScore,
}) {
  return MatchReport(
    fixtureId: fixtureId,
    homeClubId: homeId,
    awayClubId: awayId,
    homeClubName: 'Хозяева',
    awayClubName: 'Гости',
    homeScore: homeScore,
    awayScore: awayScore,
    events: const [],
    stats: const MatchStats(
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
    ),
    ratings: const {},
    homeLineup: const [],
    awayLineup: const [],
    motmPlayerId: null,
    motmPlayerName: null,
    detailed: false,
  );
}

void main() {
  late Directory root;
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';
  const cityId = 'club:eng_manchester_city';
  const premierId = 'league:eng_premier';

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  CareerState newCareer(GameData data, {String clubId = arsenalId}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 1,
      );

  test('живой матч: первый тайм, замены и тактика по ходу, второй тайм и отчёт', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final fixture = data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == premierId);

    final session = MatchSession(data: data, state: state, fixture: fixture);
    expect(session.phase, MatchPhase.firstHalf);
    expect(session.report, isNull);

    final firstBeats = <MatchBeat>[];
    while (session.phase != MatchPhase.halfTime) {
      firstBeats.add(session.nextBeat());
    }
    expect(firstBeats.last.kind, BeatKind.halftime);
    expect(session.phase, MatchPhase.halfTime);
    expect(session.report, isNull);
    expect(firstBeats.every((b) => b.kind == BeatKind.halftime || b.endSecond <= firstBeats.last.startSecond), isTrue);

    final halfEvents = session.reportEvents;
    expect(halfEvents, isNotEmpty);
    expect(halfEvents.every((e) => e.minute <= 45), isTrue);
    final firstHalfGoals = firstBeats.expand((b) => b.events).where((e) => e.type == BeatEventType.goal).length;
    expect(firstHalfGoals, session.homeScore + session.awayScore);

    final snapshot = session.snapshot;
    final onPitch = session.userIsHome ? snapshot.homePlayers : snapshot.awayPlayers;
    final bench = session.userIsHome ? snapshot.homeBench : snapshot.awayBench;
    expect(onPitch.length, inInclusiveRange(10, 11));
    final outPlayer = onPitch.firstWhere((p) => p.slot != 'GK');
    expect(bench, isNotEmpty);
    final inPlayer = bench.first;
    final subsBefore = snapshot.userSubsRemaining;

    // Неверная замена (игрок не на поле) игнорируется.
    session.queueOrders(CoachOrders(substitutions: [
      MatchSubstitution(outPlayerId: inPlayer.playerId, inPlayerId: outPlayer.playerId),
    ]));
    final secondHalfFirst = session.nextBeat();
    expect(secondHalfFirst.events, isNotEmpty);
    expect(session.snapshot.userSubsRemaining, subsBefore);

    // Верная замена и смена установок по ходу второго тайма.
    session.queueOrders(CoachOrders(
      mentality: 'attacking',
      pressing: 2,
      tempo: 2,
      substitutions: [MatchSubstitution(outPlayerId: outPlayer.playerId, inPlayerId: inPlayer.playerId)],
    ));
    final changedBeat = session.nextBeat();
    final after = session.snapshot;
    expect(after.userSubsRemaining, subsBefore - 1);
    final afterPlayers = session.userIsHome ? after.homePlayers : after.awayPlayers;
    expect(afterPlayers.any((p) => p.playerId == inPlayer.playerId), isTrue);
    expect(afterPlayers.any((p) => p.playerId == outPlayer.playerId), isFalse);
    expect(
      changedBeat.events.where((e) => e.type == BeatEventType.substitution && e.playerInId == inPlayer.playerId),
      isNotEmpty,
    );
    expect(after.userMentality, 'attacking');
    expect(after.userPressing, 2);
    expect(after.userTempo, 2);

    while (session.phase != MatchPhase.finished) {
      session.nextBeat();
    }
    final report = session.report!;
    expect(report.homeScore, session.homeScore);
    expect(report.awayScore, session.awayScore);
    expect(report.events.last.type, MatchEventType.fulltime);
    expect(report.events.where((e) => e.type == MatchEventType.goal).length, report.homeScore + report.awayScore);
    expect(report.events.where((e) => e.type == MatchEventType.halftime).length, 1);
    for (var i = 1; i < report.events.length; i++) {
      expect(report.events[i].minute, greaterThanOrEqualTo(report.events[i - 1].minute));
    }
    expect(report.ratings.length, greaterThanOrEqualTo(22));
    expect(report.ratings, contains(report.motmPlayerId));
    expect(report.detailed, isTrue);
    expect(report.homeLineup, hasLength(11));
    expect(report.awayLineup, hasLength(11));
    expect(report.stats.homePossession + report.stats.awayPossession, 100);
    expect(report.review, isNotNull);

    // Детерминированность: два одинаковых живых матча без вмешательства совпадают.
    final a = MatchSession(data: data, state: state, fixture: fixture).simulateToEnd();
    final b = MatchSession(data: data, state: state, fixture: fixture).simulateToEnd();
    expect(a.homeScore, b.homeScore);
    expect(a.awayScore, b.awayScore);
    expect(a.events.length, b.events.length);
  });

  test('живой матч: advanceToKickoff оставляет матч пользователя, completePendingUserMatch завершает день', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);

    final kickoff = CareerEngine.advanceToKickoff(data, state);
    expect(kickoff.userMatch, isNull);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    expect(isoDate(state.date), fixture.date);
    expect(state.results.containsKey(fixture.id), isFalse);

    // Матчи других клубов в этот день уже сыграны.
    final others = CareerEngine.fixturesOnDate(data, state.date).where((f) => f.id != fixture.id);
    expect(others.every((f) => state.results.containsKey(f.id)), isTrue);

    // Повторный вызов в день матча идемпотентен.
    final again = CareerEngine.advanceToKickoff(data, state);
    expect(again.daysAdvanced, 0);
    expect(isoDate(state.date), fixture.date);

    final before = LeagueTable.compute(data, state, premierId).firstWhere((r) => r.clubId == arsenalId).played;
    final report = MatchSession(data: data, state: state, fixture: fixture).simulateToEnd();
    expect(report.fixtureId, fixture.id);
    final completed = CareerEngine.completePendingUserMatch(data, state, report);
    expect(completed, same(report));
    expect(state.results.containsKey(fixture.id), isTrue);

    final after = LeagueTable.compute(data, state, premierId).firstWhere((r) => r.clubId == arsenalId).played;
    expect(after, before + 1);
    final starters = report.homeClubId == arsenalId ? report.homeLineup : report.awayLineup;
    for (final id in starters) {
      final ps = state.players[id]!;
      expect(ps.appearances, 1);
      expect(ps.fitness, lessThan(100));
    }
    expect(state.newsFeed.any((item) => item.category == 'match'), isTrue);
    final next = CareerEngine.nextUserFixture(data, state)!;
    expect(next.id, isNot(fixture.id));
    expect(next.date.compareTo(fixture.date), greaterThanOrEqualTo(0));
    expect(CareerEngine.completePendingUserMatch(data, state, report), isNull);
  });

  test('совет директоров: цели по силе клуба, реакция на матчи и недельный обзор', () {
    final data = baseData.cloneForCareer();

    final city = newCareer(data, clubId: cityId);
    expect(city.objectiveType, 'title');
    expect(city.objectiveTarget, 1);
    expect(city.objectiveText, 'Выиграть чемпионат');
    expect(city.boardConfidence, 65);

    final burnley = newCareer(data, clubId: 'club:eng_burnley');
    expect(burnley.objectiveType, 'avoidRelegation');
    expect(burnley.objectiveTarget, 17);

    final leicester = newCareer(data, clubId: 'club:eng_leicester_city');
    expect(leicester.objectiveType, 'promotion');
    expect(leicester.objectiveTarget, 3);

    final birmingham = newCareer(data, clubId: 'club:eng_birmingham_city');
    expect(birmingham.objectiveType, 'topHalf');
    expect(birmingham.objectiveTarget, 12);

    // Реакция на результаты матчей.
    city.boardConfidence = 65;
    BoardEngine.onUserMatch(
      city,
      _fakeReport(fixtureId: 'f1', homeId: cityId, awayId: arsenalId, homeScore: 1, awayScore: 0),
    );
    expect(city.boardConfidence, 67);
    BoardEngine.onUserMatch(
      city,
      _fakeReport(fixtureId: 'f2', homeId: arsenalId, awayId: cityId, homeScore: 0, awayScore: 3),
    );
    expect(city.boardConfidence, 70);
    BoardEngine.onUserMatch(
      city,
      _fakeReport(fixtureId: 'f3', homeId: cityId, awayId: arsenalId, homeScore: 1, awayScore: 1),
    );
    expect(city.boardConfidence, 70);
    BoardEngine.onUserMatch(
      city,
      _fakeReport(fixtureId: 'f4', homeId: cityId, awayId: arsenalId, homeScore: 0, awayScore: 3),
    );
    expect(city.boardConfidence, 67);

    // Недельный обзор: лидер таблицы получает плюс к доверию, кризис — минус.
    city.boardConfidence = 50;
    final leagueFixtures = data.fixturesOfClub(cityId).where((f) => f.leagueId == premierId).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    for (final fixture in leagueFixtures.take(3)) {
      city.results[fixture.id] = fixture.homeClubId == cityId
          ? const FixtureResult(homeScore: 3, awayScore: 0)
          : const FixtureResult(homeScore: 0, awayScore: 3);
    }
    BoardEngine.weeklyReview(data, city, DateTime(2025, 9, 1));
    expect(city.boardConfidence, greaterThan(50));

    city.boardConfidence = 50;
    city.results.clear();
    for (final fixture in leagueFixtures.take(3)) {
      city.results[fixture.id] = fixture.homeClubId == cityId
          ? const FixtureResult(homeScore: 0, awayScore: 3)
          : const FixtureResult(homeScore: 3, awayScore: 0);
    }
    BoardEngine.weeklyReview(data, city, DateTime(2025, 9, 1));
    expect(city.boardConfidence, lessThan(50));

    // Меньше трёх матчей — обзор не меняет доверие.
    city.boardConfidence = 60;
    city.results.clear();
    BoardEngine.weeklyReview(data, city, DateTime(2025, 9, 1));
    expect(city.boardConfidence, 60);
  });

  test('совет директоров: провальный сезон — увольнение, успешный — выполнение цели', () {
    // Провал: Манчестер Сити проигрывает все матчи чемпионата.
    final failData = baseData.cloneForCareer();
    final failState = newCareer(failData, clubId: cityId);
    for (final fixture in failData.fixturesOfClub(cityId).where((f) => f.leagueId == premierId)) {
      failState.results[fixture.id] = fixture.homeClubId == cityId
          ? const FixtureResult(homeScore: 0, awayScore: 1)
          : const FixtureResult(homeScore: 1, awayScore: 0);
    }
    final failSeason = CareerEngine.advanceToEndOfSeason(failData, failState);
    expect(failSeason.seasonFinished, isTrue);
    final failTable = LeagueTable.compute(failData, failState, premierId);
    expect(failTable.last.clubId, cityId);

    final verdict = SeasonEngine.startNextSeason(failData, failState);
    expect(verdict.success, isTrue);
    expect(verdict.dismissed, isTrue);
    expect(verdict.newSeason, '2026/27');
    expect(verdict.userFinalPosition, 20);
    expect(verdict.objectiveMet, isFalse);
    expect(verdict.message, contains('не выполнена'));
    expect(verdict.message, contains('Manchester City'));
    expect(failState.careerOver, isFalse, reason: 'После увольнения карьера продолжается через предложения клубов');
    expect(failState.careerOverReason, contains('не выполнена'));
    expect(failState.season, '2026/27');
    expect(isoDate(failState.date), '2026-07-01');
    expect(failState.clubId, isEmpty);
    expect(failState.jobOffers, isNotEmpty);
    expect(failState.jobOffers.length, lessThanOrEqualTo(3));
    expect(verdict.jobOffers, failState.jobOffers);
    expect(failState.jobOffers.every((offer) => offer.clubId != cityId), isTrue);
    expect(failState.jobOffers.every((offer) => failData.clubById(offer.clubId) != null), isTrue);
    expect(failState.inbox.any((n) => n.category == 'board' && n.title.contains('итоги сезона')), isTrue);

    // Принимаем одно из предложений — карьера продолжается в новом клубе.
    final acceptedOffer = failState.jobOffers.first;
    final newClub = failData.clubById(acceptedOffer.clubId)!;
    expect(JobOfferEngine.acceptOffer(failData, failState, acceptedOffer.id), isTrue);
    expect(failState.clubId, newClub.id);
    expect(failState.careerOver, isFalse);
    expect(failState.careerOverReason, isEmpty);
    expect(failState.jobOffers, isEmpty);
    expect(failState.objectiveText, isNotEmpty);
    expect(failState.boardConfidence, 60);
    expect(failState.ledger, hasLength(1));
    expect(failState.ledger.first.category, 'budget');
    expect(failState.results, isEmpty);
    expect(failState.inbox.first.category, 'club');
    expect(failState.inbox.first.title, contains(newClub.name));
    expect(CareerEngine.nextUserFixture(failData, failState), isNotNull);
    CareerEngine.advanceOneDay(failData, failState);

    // Успех: Бернли выигрывает все матчи чемпионата и выполняет цель.
    final okData = baseData.cloneForCareer();
    final okState = newCareer(okData, clubId: 'club:eng_burnley');
    expect(okState.objectiveType, 'avoidRelegation');
    for (final fixture in okData.fixturesOfClub('club:eng_burnley').where((f) => f.leagueId == premierId)) {
      okState.results[fixture.id] = fixture.homeClubId == 'club:eng_burnley'
          ? const FixtureResult(homeScore: 2, awayScore: 0)
          : const FixtureResult(homeScore: 0, awayScore: 2);
    }
    final okSeason = CareerEngine.advanceToEndOfSeason(okData, okState);
    expect(okSeason.seasonFinished, isTrue);
    final okTable = LeagueTable.compute(okData, okState, premierId);
    expect(okTable.first.clubId, 'club:eng_burnley');
    final ledgerBefore = okState.ledger.length;

    final transition = SeasonEngine.startNextSeason(okData, okState);
    expect(transition.success, isTrue, reason: transition.message);
    expect(transition.dismissed, isFalse);
    expect(transition.objectiveMet, isTrue);
    expect(transition.boardVerdict, isNotNull);
    expect(transition.newSeason, '2026/27');
    expect(okState.careerOver, isFalse);
    expect(okState.season, '2026/27');
    expect(okState.objectiveText, isNotEmpty);
    expect(okState.boardConfidence, greaterThan(65));
    // Сезонная статистика обнулена; у молодых до 23 лет сохраняется
    // недобранный тренировочный прогресс, у остальных счётчики развития с нуля.
    expect(
      okState.players.entries.every((entry) {
        final ps = entry.value;
        final player = okData.playerById(entry.key);
        final young = player != null && player.age <= 23;
        final progressOk = young
            ? ps.trainingProgress <= 9.5 && ps.trainingAttributeGains <= 2
            : ps.trainingProgress == 0 && ps.trainingAttributeGains == 0;
        return ps.appearances == 0 &&
            ps.minutesPlayed == 0 &&
            ps.ratingCount == 0 &&
            ps.ratingSum == 0 &&
            ps.goals == 0 &&
            ps.assists == 0 &&
            ps.yellowCards == 0 &&
            ps.redCards == 0 &&
            progressOk &&
            ps.declineProgress == 0 &&
            ps.declineAttributeLosses == 0;
      }),
      isTrue,
    );
    expect(okState.clubs.values.every((cs) => cs.matchesPlayed == 0), isTrue);
    expect(
      okState.ledger.sublist(ledgerBefore).any((e) => e.description.contains('Бонус совета')),
      isTrue,
    );
    expect(okState.inbox.any((n) => n.category == 'board' && n.title.contains('цель на сезон 2026/27')), isTrue);
    // Предложения от других клубов после успешного сезона и рост репутации тренера.
    expect(okState.coachReputation, greaterThan(50));
    expect(transition.jobOffers, okState.jobOffers);
    expect(okState.jobOffers.length, lessThanOrEqualTo(3));
    expect(okState.jobOffers.every((offer) => offer.clubId != 'club:eng_burnley'), isTrue);
    expect(okState.jobOffers.every((offer) => okData.clubById(offer.clubId) != null), isTrue);
  });

  test('кубки: стартовая сетка, пенальти, доигрывание сезона и чемпионы', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);

    expect(CupEngine.cupForClub(data, arsenalId)!.id, 'cup:eng_fa');
    final laLigaClub = data.clubsOfLeague('league:esp_la_liga').first.id;
    expect(CupEngine.cupForClub(data, laLigaClub)!.id, 'cup:esp_copa');

    final initialCups = state.fixtures.where((f) => isCupId(f.leagueId)).toList();
    expect(initialCups, hasLength(52));
    expect(initialCups.every((f) => f.round == 1), isTrue);
    expect(
      initialCups.every((f) => f.roundLabel == 'Предварительный раунд' || f.roundLabel == '1/8 финала'),
      isTrue,
    );
    expect(initialCups.every((f) => f.season == '2025/26'), isTrue);
    expect(initialCups.every((f) => f.leagueId.startsWith('cup:')), isTrue);
    for (final cup in cupCompetitions) {
      expect(data.fixturesOfLeague(cup.id).where((f) => f.season == '2025/26'), isNotEmpty, reason: cup.id);
    }

    // Следующий раунд достраивается после завершения предыдущего.
    final firstRound = data.fixturesOfLeague('cup:eng_fa').where((f) => f.season == '2025/26').toList();
    for (final fixture in firstRound) {
      final report = MatchEngine.simulate(data: data, state: state, fixture: fixture);
      state.results[fixture.id] = CupEngine.recordResult(data, state, fixture, report.homeScore, report.awayScore);
    }
    CupEngine.ensureNextRounds(data, state);
    final round2 = data.fixturesOfLeague('cup:eng_fa').where((f) => f.round == 2).toList();
    expect(round2, hasLength(16));
    expect(round2.every((f) => f.roundLabel == '1/16 финала' && f.season == '2025/26'), isTrue);
    final r2Clubs = <String>{for (final f in round2) ...[f.homeClubId, f.awayClubId]};
    expect(r2Clubs, hasLength(32));
    final winners = firstRound.map((f) => CupEngine.winnerOf(f, state.results[f.id]!)).toSet();
    expect(winners, hasLength(12));
    expect(r2Clubs.containsAll(winners), isTrue);
    expect(state.fixtures.where((f) => f.leagueId == 'cup:eng_fa' && f.round == 2), hasLength(16));

    // Ничейный кубковый матч: дополнительное время или серия пенальти.
    final shootoutFixture = round2.first;
    final shootout = CupEngine.recordResult(data, state, shootoutFixture, 1, 1);
    expect(CupEngine.winnerOf(shootoutFixture, shootout), isNotNull);
    if (shootout.homeScore == shootout.awayScore) {
      expect(shootout.decidedOnPenalties, isTrue);
      expect(shootout.shootoutHome, isNot(shootout.shootoutAway));
    } else {
      expect(shootout.decidedOnPenalties, isFalse);
      expect(shootout.homeScore + shootout.awayScore, 3);
    }
    final regular = CupEngine.recordResult(data, state, round2[1], 2, 0);
    expect(regular.decidedOnPenalties, isFalse);
    expect(CupEngine.winnerOf(round2[1], regular), round2[1].homeClubId);

    // Полный сезон: все кубки доиграны, у каждого есть обладатель.
    final fullData = baseData.cloneForCareer();
    final fullState = newCareer(fullData);
    final finished = CareerEngine.advanceToEndOfSeason(fullData, fullState);
    expect(finished.seasonFinished, isTrue);
    const expectedMatches = {
      'cup:eng_fa': 43,
      'cup:esp_copa': 41,
      'cup:ger_pokal': 17,
      'cup:fra_coupe': 17,
      'cup:ita_coppa': 19,
      'cup:por_taca': 17,
      'cup:ned_knvb': 17,
      'cup:bel_cup': 15,
      'cup:tur_cup': 17,
      'cup:aut_cup': 11,
      'cup:sco_cup': 11,
    };
    var penalties = 0;
    for (final entry in expectedMatches.entries) {
      final fixtures = fullData.fixturesOfLeague(entry.key);
      expect(fixtures, hasLength(entry.value), reason: entry.key);
      expect(fixtures.every((f) => fullState.results.containsKey(f.id)), isTrue, reason: entry.key);
      final finals = fixtures.where((f) => f.roundLabel == 'Финал').toList();
      expect(finals, hasLength(1), reason: entry.key);
      final finalFixture = finals.single;
      final finalResult = fullState.results[finalFixture.id]!;
      final champion = CupEngine.winnerOf(finalFixture, finalResult);
      expect(champion, isNotNull, reason: entry.key);
      expect({finalFixture.homeClubId, finalFixture.awayClubId}, contains(champion));
      for (final fixture in fixtures) {
        final result = fullState.results[fixture.id]!;
        expect(CupEngine.winnerOf(fixture, result), isNotNull, reason: fixture.id);
        if (result.homeScore == result.awayScore) {
          expect(result.decidedOnPenalties, isTrue, reason: fixture.id);
          penalties++;
        }
      }
    }
    expect(penalties, greaterThan(0));
    expect(fullState.results, hasLength(4254 + 225 + 3 * 189));

    // Кубковые матчи не накладываются на матчи лиг тех же клубов.
    for (final league in fullData.leagues) {
      final leagueDatesByClub = <String, Set<String>>{};
      for (final fixture in fullData.fixturesOfLeague(league.id)) {
        leagueDatesByClub.putIfAbsent(fixture.homeClubId, () => <String>{}).add(fixture.date);
        leagueDatesByClub.putIfAbsent(fixture.awayClubId, () => <String>{}).add(fixture.date);
      }
      for (final cup in cupCompetitions) {
        for (final fixture in fullData.fixturesOfLeague(cup.id)) {
          if (fixture.season != fullState.season) continue;
          expect(leagueDatesByClub[fixture.homeClubId]?.contains(fixture.date) ?? false, isFalse,
              reason: '${fixture.id}: ${fixture.homeClubId} ${fixture.date}');
          expect(leagueDatesByClub[fixture.awayClubId]?.contains(fixture.date) ?? false, isFalse,
              reason: '${fixture.id}: ${fixture.awayClubId} ${fixture.date}');
        }
      }
    }

    // Победа пользователя в финале: призовые, леджер и доверие совета.
    final prizeData = baseData.cloneForCareer();
    final prizeState = newCareer(prizeData);
    final balanceBefore = prizeState.clubState(arsenalId)!.balanceEur;
    final confidenceBefore = prizeState.boardConfidence;
    final finalFixture = Fixture(
      id: 'fixture:cup_eng_fa_test_final',
      leagueId: 'cup:eng_fa',
      season: prizeState.season,
      round: 6,
      roundLabel: 'Финал',
      date: '2026-05-10',
      time: '20:00',
      homeClubId: arsenalId,
      awayClubId: 'club:eng_chelsea',
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );
    final prizeResult = CupEngine.recordResult(prizeData, prizeState, finalFixture, 2, 0);
    expect(CupEngine.winnerOf(finalFixture, prizeResult), arsenalId);
    expect(prizeState.clubState(arsenalId)!.balanceEur, balanceBefore + 2500000);
    expect(prizeState.boardConfidence, confidenceBefore + 6);
    expect(prizeState.coachReputation, 54);
    expect(
      prizeState.ledger.any((e) => e.category == 'prize' && e.description.contains('Кубок Англии') && e.amountEur == 2500000),
      isTrue,
    );
    expect(prizeState.newsFeed.first.category, 'cup');
    expect(prizeState.newsFeed.first.headline, contains('обладатель кубка'));
  });

  test('кубки: сохранение/загрузка посреди сезона и продолжение до конца', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    for (var i = 0; i < 85; i++) {
      CareerEngine.advanceOneDay(data, state);
    }
    expect(isoDate(state.date), '2025-09-24');
    expect(state.results.keys.where((id) => id.contains('cup_')).length, greaterThan(0));
    expect(data.fixturesOfLeague('cup:eng_fa').where((f) => f.round == 2), hasLength(16));
    final cupIdsBefore = {for (final f in data.fixturesOfLeague('cup:eng_fa')) f.id};

    final encoded = SaveCodec.encode(state);
    final loaded = SaveCodec.decode(encoded);
    expect(loaded.trainingFocus, state.trainingFocus);
    expect(loaded.boardConfidence, state.boardConfidence);
    expect(loaded.results.keys.toSet(), state.results.keys.toSet());

    final freshData = baseData.cloneForCareer();
    SeasonEngine.applyLoadedState(freshData, loaded);
    expect({for (final f in freshData.fixturesOfLeague('cup:eng_fa')) f.id}, cupIdsBefore);
    expect(freshData.fixturesOfLeague(premierId), hasLength(380));
    expect(loaded.results[data.fixturesOfLeague('cup:eng_fa').first.id], isNotNull);

    final finished = CareerEngine.advanceToEndOfSeason(freshData, loaded);
    expect(finished.seasonFinished, isTrue);
    expect(freshData.fixturesOfLeague('cup:eng_fa'), hasLength(43));
    final finalFixture = freshData.fixturesOfLeague('cup:eng_fa').firstWhere((f) => f.roundLabel == 'Финал');
    expect(CupEngine.winnerOf(finalFixture, loaded.results[finalFixture.id]!), isNotNull);
  });

  test('тренировки: недельный прогресс, интенсивность, травмы и сохранение', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    expect(TrainingEngine.focuses, hasLength(7));
    expect(state.trainingFocus, 'balanced');
    expect(state.trainingIntensity, 1);

    state.trainingFocus = 'attack';
    state.trainingIntensity = 2;
    final squad = data.playersOfClub(arsenalId);
    final prospect = squad.firstWhere((p) => p.positionGroup != 'GK' && p.age <= 21 && p.potential - p.overall >= 5);
    final attrsBefore = <String, int>{...prospect.attributes};
    final fitnessBefore = state.players[prospect.id]!.fitness;
    final overallBefore = prospect.overall;
    final valueBefore = state.players[prospect.id]!.marketValueEur;

    var attributesImproved = 0;
    var overallImproved = 0;
    for (var week = 0; week < 20; week++) {
      final report = TrainingEngine.weeklyUpdate(data, state, DateTime(2025, 7, 7).add(Duration(days: 7 * week)));
      attributesImproved += report.attributesImproved;
      overallImproved += report.overallImproved;
    }
    expect(attributesImproved, greaterThan(10));
    expect(overallImproved, greaterThan(0));
    expect(state.players[prospect.id]!.fitness, lessThan(fitnessBefore));
    expect(prospect.overall, lessThanOrEqualTo(prospect.potential));
    final attrsAfter = prospect.attributes.values.fold<int>(0, (sum, v) => sum + v);
    final attrsBeforeSum = attrsBefore.values.fold<int>(0, (sum, v) => sum + v);
    expect(attrsAfter, greaterThan(attrsBeforeSum));
    final development = state.playerDevelopment[prospect.id]!;
    expect(development.overall, prospect.overall);
    expect(development.age, prospect.age);
    expect(development.attributes, prospect.attributes);
    expect(state.players[prospect.id]!.trainingProgress, inInclusiveRange(0, 10));
    if (prospect.overall > overallBefore) {
      final expectedValue = estimateMarketValue(prospect.overall, prospect.potential, prospect.age);
      expect(state.players[prospect.id]!.marketValueEur, expectedValue);
      expect(prospect.marketValueEur, expectedValue);
    } else {
      expect(state.players[prospect.id]!.marketValueEur, valueBefore);
    }

    // Сохранение/загрузка прогресса тренировок.
    final loaded = SaveCodec.decode(SaveCodec.encode(state));
    expect(loaded.trainingFocus, 'attack');
    expect(loaded.trainingIntensity, 2);
    expect(loaded.players[prospect.id]!.trainingProgress, state.players[prospect.id]!.trainingProgress);
    final freshData = baseData.cloneForCareer();
    SeasonEngine.applyLoadedState(freshData, loaded);
    final restored = freshData.playerById(prospect.id)!;
    expect(restored.overall, prospect.overall);
    expect(restored.attributes, prospect.attributes);

    // Лёгкий режим и восстановление: физика растёт, травмированные не тренируются.
    final data2 = baseData.cloneForCareer();
    final state2 = newCareer(data2);
    for (final entry in state2.players.entries) {
      if (entry.value.clubId == arsenalId) entry.value.fitness = 60;
    }
    final injured = data2.playersOfClub(arsenalId).firstWhere((p) => p.positionGroup != 'GK');
    final injuredPs = state2.players[injured.id]!;
    injuredPs.injuryWeeks = 2;
    injuredPs.trainingProgress = 9.5;
    final injuredAttrs = <String, int>{...injured.attributes};
    state2.trainingFocus = 'recovery';
    state2.trainingIntensity = 0;
    final recoveryReport = TrainingEngine.weeklyUpdate(data2, state2, DateTime(2025, 7, 7));
    expect(recoveryReport.attributesImproved, 0);
    expect(injuredPs.trainingProgress, 9.5);
    expect(injured.attributes, injuredAttrs);
    expect(injuredPs.fitness, greaterThan(60));
    expect(
      state2.players.values.where((ps) => ps.clubId == arsenalId).every((ps) => ps.fitness > 60),
      isTrue,
    );
  });

  test('тренировки: автообновление по понедельникам в CareerEngine', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    for (var i = 0; i < 6; i++) {
      CareerEngine.advanceOneDay(data, state);
    }
    expect(isoDate(state.date), '2025-07-07');
    expect(state.date.weekday, DateTime.monday);
    final squadStates = state.players.values.where((ps) => ps.clubId == arsenalId).toList();
    expect(squadStates.any((ps) => ps.trainingProgress > 0), isTrue);
    expect(state.boardConfidence, 65);

    // Следующий понедельник: прогресс продолжает накапливаться.
    final maxBefore = squadStates.map((ps) => ps.trainingProgress).reduce((a, b) => a > b ? a : b);
    for (var i = 0; i < 7; i++) {
      CareerEngine.advanceOneDay(data, state);
    }
    expect(isoDate(state.date), '2025-07-14');
    final totalProgress = squadStates.fold<double>(0, (sum, ps) => sum + ps.trainingProgress);
    expect(totalProgress, greaterThan(maxBefore));
  });
}
