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
  (files['players'] as Map).forEach((key, value) => playersFiles[key.toString()] = _readJson(root, value.toString()));
  (files['fixtures'] as Map).forEach((key, value) => fixturesFiles[key.toString()] = _readJson(root, value.toString()));
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
    honoursJson: _readJson(root, 'assets/data/honours.json'),
  );
}

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  GameData clone() => baseData.cloneForCareer();

  CareerState newCareer(GameData data, {String clubId = arsenalId, int seed = 41}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тренер',
        coachNationality: 'Россия',
        coachAge: 38,
        careerSeed: seed,
      );

  test('совет: второе подряд 2-е место при высоком доверии не увольняет', () {
    final data = clone();
    final state = newCareer(data, clubId: 'club:fra_paris_saint_germain');
    state
      ..objectiveType = 'title'
      ..objectiveText = 'Выиграть чемпионат'
      ..objectiveTarget = 1
      ..boardConfidence = 100
      ..boardObjectiveMisses = 1;
    final verdict = BoardEngine.evaluateSeason(
      data,
      state,
      leagueId: 'league:fra_ligue_1',
      finalPosition: 2,
    );
    expect(verdict.dismissed, isFalse);
    expect(verdict.confidence, greaterThan(20));
    expect(verdict.verdict, isNot(contains('исчерпано')));
    expect(verdict.verdict, contains('второй сезон подряд'));
    expect(state.boardObjectiveMisses, 2);
  });

  test('совет: провал ниже порога и низкое доверие по-прежнему ведут к увольнению', () {
    final data = clone();
    final state = newCareer(data);
    state
      ..objectiveType = 'top4'
      ..objectiveText = 'Финишировать в топ-4'
      ..objectiveTarget = 4
      ..boardConfidence = 15;
    final low = BoardEngine.evaluateSeason(data, state, leagueId: 'league:eng_premier', finalPosition: 5);
    expect(low.dismissed, isTrue);
    expect(low.verdict, contains('исчерпано'));
    expect(low.verdict, contains('%'));

    final state2 = newCareer(clone());
    state2
      ..objectiveType = 'top4'
      ..objectiveText = 'Финишировать в топ-4'
      ..objectiveTarget = 4
      ..boardConfidence = 90;
    final collapse = BoardEngine.evaluateSeason(data, state2, leagueId: 'league:eng_premier', finalPosition: 14);
    expect(collapse.dismissed, isTrue);
    expect(collapse.verdict, contains('недопустимым'));
  });

  test('финансы: потолок баланса привязан к доходам, а не к стартовому балансу', () {
    final data = clone();
    final state = newCareer(data, clubId: 'club:eng_wrexham');
    final cs = state.clubState('club:eng_wrexham')!..balanceEur = 20000000;
    // Старый потолок от стартового баланса (2,15 × 2,5 = 5,4 млн) обрезал бы
    // сумму уже в первый месяц. Новый привязан к текущим доходам клуба.
    for (var i = 0; i < 31; i++) {
      CareerEngine.advanceOneDay(data, state);
    }
    expect(cs.balanceEur, greaterThan(10000000));
    final cap = (BoardAdvisor.forecastForClub(data, state, 'club:eng_wrexham').monthlyRevenueEur * 12 * 1.5).round();
    expect(cs.balanceEur, lessThanOrEqualTo(cap + 1));
  });

  test('репутация: победа и перевыполнение цели повышают репутацию, провал — понижает', () {
    // Прямая проверка через межсезонный пересчёт: строим таблицы по репутации
    // и меняем местами сильный и слабый клубы.
    final data = clone();
    final state = newCareer(data, clubId: 'club:eng_wrexham');
    final league = data.leagueById('league:ger_bundesliga')!;
    final ordered = List<String>.of(league.clubIds)
      ..sort((a, b) => (data.clubById(b)?.reputation ?? 50).compareTo(data.clubById(a)?.reputation ?? 50));
    final strongest = ordered.first;
    final weakest = ordered.last;
    final beforeStrong = data.clubById(strongest)!.reputation;
    final beforeWeak = data.clubById(weakest)!.reputation;
    // Слабая команда выигрывает лигу, сильная финиширует последней.
    final table = [
      TableRow(clubId: weakest),
      for (final id in ordered.skip(1).take(ordered.length - 2)) TableRow(clubId: id),
      TableRow(clubId: strongest),
    ];
    final oldLeagues = {for (final club in data.clubs) club.id: data.leagueById(club.leagueId)!};
    final archive = ArchiveEngine.build(data, state, {league.id: table});
    // Вызываем публичный межсезонный цикл на минимальном наборе данных:
    // таблица только для Бундеслиги, остальные лиги без изменений.
    state.seasonHistory.add(archive);
    final updated = _applyReputationOnly(
      data,
      state,
      leagueId: league.id,
      table: table,
      oldLeagueId: league.id,
    );
    expect(updated, isTrue);
    expect(data.clubById(strongest)!.reputation, lessThan(beforeStrong));
    expect(data.clubById(weakest)!.reputation, greaterThan(beforeWeak));
    expect(state.clubReputationChange[weakest], greaterThan(0));
    expect(state.clubReputationChange[strongest], lessThan(0));
    // Сохранение и загрузка переносят динамическую репутацию.
    state.clubId = 'club:eng_wrexham';
    final loaded = SaveCodec.decode(SaveCodec.encode(state));
    final fresh = clone();
    SeasonEngine.applyLoadedState(fresh, loaded);
    expect(fresh.clubById(strongest)!.reputation, data.clubById(strongest)!.reputation);
    expect(fresh.clubById(weakest)!.reputation, data.clubById(weakest)!.reputation);
    expect(oldLeagues.length, greaterThan(200));
  });

  test('тренеры ИИ: провал сезона приводит к отставке, смене схемы и стиля', () {
    final data = clone();
    final state = newCareer(data);
    const bayern = 'club:ger_fc_bayern_munchen';
    final league = data.leagueById('league:ger_bundesliga')!;
    final strategy = state.clubStrategies[bayern]!;
    final oldName = strategy.managerName;
    final table = [
      for (final id in league.clubIds)
        if (id != bayern) TableRow(clubId: id),
      TableRow(clubId: bayern),
    ];
    ClubStrategyEngine.processSeasonEnd(
      data: data,
      state: state,
      tables: {league.id: table},
      date: DateTime(2026, 7, 1),
    );
    expect(strategy.managerName, isNot(oldName));
    expect(formationSlots.containsKey(strategy.formation), isTrue);
    expect(strategy.seasonsAtClub, 0);
    expect(data.clubById(bayern)!.preferredFormation, strategy.formation);
    expect(state.newsFeed.any((a) => a.headline.contains('новый главный тренер')), isTrue);
  });

  test('агентность ИИ: недовольный игрок просит трансфер и попадает в список', () {
    final data = clone();
    final state = newCareer(data);
    final candidate = state.players.entries.firstWhere((entry) {
      final p = data.playerById(entry.key);
      return entry.value.clubId != null &&
          entry.value.clubId != state.clubId &&
          p != null &&
          p.age <= 32 &&
          p.overall >= 62 &&
          p.positionGroup != 'GK';
    });
    final clubId = candidate.value.clubId!;
    final clubState = state.clubState(clubId)!..matchesPlayed = 14;
    // Берём первого подходящего игрока в порядке обхода, чтобы он попал в
    // недельный лимит просьб о трансфере (не более 3 за раз).
    final player = data.playerById(candidate.key)!;
    final ps = candidate.value
      ..minutesPlayed = 0
      ..morale = 40;
    var added = 0;
    for (var day = 0; day < 40 && !state.transferListed.contains(player.id); day++) {
      added += TransferEngine.processAIUnhappiness(data, state, DateTime(2025, 9, 1 + day));
    }
    expect(added, greaterThan(0));
    expect(state.transferListed, contains(player.id));
    expect(ps.morale, lessThan(40));
    expect(
      state.newsFeed.any((a) => a.category == 'transfer' && a.headline.contains(player.shortName)),
      isTrue,
    );
    // Список ИИ не должен попадать в офферы пользователю.
    final offers = state.incomingOffers.where((o) => o.playerId == player.id);
    expect(offers, isEmpty);
    expect(clubState.matchesPlayed, 14);
  });

  test('слухи о трансферах появляются до сделки, а не задним числом', () {
    final data = clone();
    final state = newCareer(data, clubId: 'club:eng_wrexham');
    for (var day = 0; day < 62; day++) {
      final date = DateTime(2025, 7, 1).add(Duration(days: day));
      state.date = date;
      TransferEngine.processDailyAI(data, state);
    }
    final rumors = state.newsFeed.where((a) => a.isRumor && a.storyId.startsWith('story:rumor:')).toList();
    expect(rumors, isNotEmpty, reason: 'за летнее окно должны появиться слухи о реальном интересе ИИ');
    for (final rumor in rumors) {
      final playerId = rumor.relatedPlayerIds.first;
      final deals = state.transferHistory.where((r) =>
          r.playerId == playerId &&
          rumor.relatedClubIds.contains(r.toClubId) &&
          r.date.compareTo(rumor.date) >= 0).toList();
      expect(deals, isNotEmpty, reason: 'слух должен быть связан с реальным интересом, а не случайным игроком');
      // Слух опубликован в тот же день, когда клуб приступил к сделке,
      // а не задним числом после её завершения.
      expect(deals.first.date, rumor.date);
    }
    expect(state.transferHistory, isNotEmpty);
  });

  test('еврокубки: обладатель кубка попадает в Лигу Европы, коэффициент затухает', () {
    final data = clone();
    final state = newCareer(data);
    const winner = 'club:eng_wrexham';
    final finalFixture = Fixture(
      id: 'fixture:cup_fa_final_test',
      leagueId: 'cup:eng_fa',
      season: state.season,
      round: 6,
      roundLabel: 'Финал',
      date: '2026-05-30',
      time: '18:00',
      homeClubId: winner,
      awayClubId: arsenalId,
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );
    data.appendFixtures('cup:eng_fa', [finalFixture]);
    state.results[finalFixture.id] = const FixtureResult(homeScore: 2, awayScore: 1);
    expect(data.leagueById('league:eng_premier')!.country, 'ENG');
    expect(EuropeanCupEngine.cupWinnersByCountry(data, state)['ENG'], winner);
    final qualifiers = EuropeanCupEngine.qualifiersFromTables(
      <String, List<TableRow>>{},
      data: data,
      state: state,
    );
    expect(qualifiers['euro:uel'], contains(winner));
    expect(qualifiers['euro:ucl'], isNot(contains(winner)));

    state.europeanCoefficients['club:eng_arsenal'] = 10;
    EuropeanCoefficientEngine.decayForNewSeason(state);
    expect(state.europeanCoefficients['club:eng_arsenal'], 7.5);
  });

  test('тренировки: интенсивная нагрузка несёт риск травм', () {
    final data = clone();
    final state = newCareer(data)
      ..trainingIntensity = 2
      ..trainingFocus = 'physical';
    for (var week = 0; week < 12; week++) {
      TrainingEngine.weeklyUpdate(data, state, DateTime(2025, 7, 7).add(Duration(days: week * 7)));
    }
    final injured = state.players.values.where((ps) => ps.clubId == arsenalId && ps.injuryWeeks > 0).length;
    expect(injured, greaterThan(0));
    expect(state.inbox.any((m) => m.category == 'injury' && m.title.contains('на тренировке')), isTrue);
  });

  test('посещаемость: отчёт матча и матч-центр получают вместимость стадиона', () {
    final data = clone();
    final state = newCareer(data);
    final fixture = data
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == 'league:eng_premier' && f.season == state.season);
    final report = MatchEngine.simulate(data: data, state: state, fixture: fixture);
    expect(report.attendance, greaterThan(0));
    final capacity = MatchdayEngine.effectiveCapacity(data, state, report.homeClubId);
    expect(report.attendance, lessThanOrEqualTo(capacity));
    expect(report.attendance, greaterThanOrEqualTo((capacity * 0.35).floor()));
    final restored = MatchReport.fromJson(report.toJson());
    expect(restored.attendance, report.attendance);

    final summary = MatchSummary(
      fixtureId: fixture.id,
      competitionId: fixture.leagueId,
      date: fixture.date,
      homeClubId: fixture.homeClubId,
      awayClubId: fixture.awayClubId,
      homeScore: 1,
      awayScore: 0,
      attendance: report.attendance,
    );
    expect(MatchSummary.fromJson(summary.toJson()).attendance, report.attendance);

    // Апгрейд стадиона увеличивает вместимость и посещаемость того же матча.
    state.clubState(report.homeClubId)!.stadiumLevel = 5;
    final afterUpgrade = MatchdayEngine.attendanceFor(
      data: data,
      state: state,
      homeClubId: report.homeClubId,
      fixtureId: fixture.id,
    );
    expect(afterUpgrade, greaterThan(report.attendance));
    // Матчи ИИ тоже получают посещаемость в отчёте.
    final aiFixture = data
        .fixturesOfLeague('league:eng_premier')
        .firstWhere((f) => f.season == state.season && f.homeClubId != arsenalId && f.awayClubId != arsenalId);
    final aiReport = MatchEngine.simulate(data: data, state: state, fixture: aiFixture);
    expect(aiReport.attendance, greaterThan(0));
  });

  test('спонсорские бонусы: выплата за место в таблице и отсутствие выплаты при провале', () {
    final data = clone();
    final state = newCareer(data);
    final offers = SponsorEngine.offers(data, state);
    expect(offers, hasLength(3));
    expect(offers.every((o) => o.bonusEur > 0 && o.bonusTargetPosition > 0), isTrue);
    final offer = offers[1]; // 2 сезона, бонус за место не ниже 6-го
    final accepted = SponsorEngine.accept(data: data, state: state, offerId: offer.id);
    expect(accepted.success, isTrue);
    final cs = state.clubState(arsenalId)!;
    expect(cs.sponsorBonusEur, offer.bonusEur);
    expect(cs.sponsorBonusTarget, offer.bonusTargetPosition);
    final table = LeagueTable.compute(data, state, 'league:eng_premier');
    final ordered = [arsenalId, ...table.map((r) => r.clubId).where((id) => id != arsenalId)];
    final balanceBefore = cs.balanceEur;
    final budgetBefore = cs.transferBudgetEur;
    SponsorEngine.applyPerformanceBonuses(
      data: data,
      state: state,
      tables: {'league:eng_premier': [for (final id in ordered) TableRow(clubId: id)]},
      date: DateTime(2026, 7, 1),
    );
    expect(cs.balanceEur, balanceBefore + offer.bonusEur);
    expect(cs.transferBudgetEur, budgetBefore + (offer.bonusEur * 0.25).round());
    expect(state.ledger.any((e) => e.category == 'sponsor' && e.amountEur == offer.bonusEur), isTrue);
    expect(state.inbox.any((m) => m.title == 'Спонсорский бонус'), isTrue);
    expect(state.newsFeed.any((a) => a.headline.contains('спонсорский бонус')), isTrue);

    // Финиш ниже целевого места — бонус не выплачивается.
    final failedData = clone();
    final failedState = newCareer(failedData);
    final failedCs = failedState.clubState(arsenalId)!;
    final failedOffer = SponsorEngine.offers(failedData, failedState)[0];
    SponsorEngine.accept(data: failedData, state: failedState, offerId: failedOffer.id);
    final failedBudget = failedCs.balanceEur;
    final bottomTable = [
      ...leagueClubsExcept(failedData, 'league:eng_premier', arsenalId).take(15),
      arsenalId,
      ...leagueClubsExcept(failedData, 'league:eng_premier', arsenalId).skip(15),
    ];
    // Ставим Арсенал на 16-е место (ниже верхней половины для АПЛ).
    SponsorEngine.applyPerformanceBonuses(
      data: failedData,
      state: failedState,
      tables: {'league:eng_premier': [for (final id in bottomTable) TableRow(clubId: id)]},
      date: DateTime(2026, 7, 1),
    );
    expect(failedCs.balanceEur, failedBudget);
  });

  test('новости о травмах: повреждение игрока пользователя попадает в ленту', () {
    final data = clone();
    final state = newCareer(data);
    final fixture = data
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == 'league:eng_premier' && f.season == state.season);
    final player = data.playersOfClub(arsenalId).first;
    final report = _fakeReport(
      data,
      fixture,
      events: [
        MatchEvent(
          minute: 23,
          type: MatchEventType.injury,
          clubId: arsenalId,
          playerId: player.id,
          playerName: player.shortName,
          weeks: 3,
          text: "23' Травма: ${player.shortName}",
        ),
      ],
    );
    final generated = NewsEngine.processDay(
      data,
      state,
      date: DateTime(2025, 8, 20),
      matches: [MatchDayResult(fixture: fixture, report: report)],
    );
    final article = generated.where((a) => a.storyId == 'story:injury:${fixture.id}:${player.id}').toList();
    expect(article, hasLength(1));
    expect(article.single.headline, contains(player.shortName));
    expect(article.single.headline, contains('выбыл на 3 нед.'));
    expect(article.single.relatedPlayerIds, contains(player.id));
    // Повторная обработка того же дня не дублирует новость.
    expect(
      NewsEngine.processDay(
        data,
        state,
        date: DateTime(2025, 8, 20),
        matches: [MatchDayResult(fixture: fixture, report: report)],
      ).where((a) => a.storyId == 'story:injury:${fixture.id}:${player.id}'),
      isEmpty,
    );
  });

  test('новости о жеребьёвке кубка: соперник и дата матча в ленте', () {
    final data = clone();
    final state = newCareer(data);
    var found = false;
    for (var round = 0; round < 3 && !found; round++) {
      final cupFixtures = [
        for (final list in data.fixturesByLeague.values)
          for (final f in list)
            if (isCupId(f.leagueId) && f.season == state.season && !state.results.containsKey(f.id)) f,
      ];
      if (cupFixtures.isEmpty) break;
      for (final fixture in cupFixtures) {
        final userHome = fixture.homeClubId == arsenalId;
        final userAway = fixture.awayClubId == arsenalId;
        final result = userHome
            ? const FixtureResult(homeScore: 2, awayScore: 0)
            : (userAway ? const FixtureResult(homeScore: 0, awayScore: 2) : const FixtureResult(homeScore: 1, awayScore: 0));
        state.results[fixture.id] = result;
      }
      CupEngine.ensureNextRounds(data, state);
      found = state.newsFeed.any(
        (a) => a.category == 'cup' && a.headline.contains('жеребьёвка') && a.relatedClubIds.contains(arsenalId),
      );
    }
    expect(found, isTrue, reason: 'после прохождения раунда должна появиться новость о жеребьёвке');
    final draw = state.newsFeed.firstWhere(
      (a) => a.category == 'cup' && a.headline.contains('жеребьёвка') && a.relatedClubIds.contains(arsenalId),
    );
    expect(draw.body, contains('запланирован на'));
  });

  test('новости о дедлайне: итоговая заметка о сделках последних дней', () {
    final data = clone();
    final state = newCareer(data);
    final player = data.playersOfClub('club:eng_chelsea').first;
    final date = DateTime(2025, 8, 31);
    state.transferHistory.add(TransferRecord(
      id: 'transfer:deadline_test',
      date: isoDate(date),
      playerId: player.id,
      fromClubId: 'club:eng_chelsea',
      toClubId: 'club:eng_liverpool',
      feeEur: 25000000,
      wageEur: 150000,
      years: 4,
      isLoan: false,
    ));
    final generated = TransferNewsEngine.processDay(data, state, date: date);
    final deadline = generated.where((a) => a.storyId == 'story:deadline:2025/26:2025-08-31').toList();
    expect(deadline, hasLength(1));
    expect(deadline.single.headline, contains('дедлайн'));
    expect(deadline.single.body, contains(player.shortName));
    expect(deadline.single.relatedPlayerIds, contains(player.id));
    // Повторный вызов не создаёт дубль.
    final again = TransferNewsEngine.processDay(data, state, date: date);
    expect(again.where((a) => a.storyId == 'story:deadline:2025/26:2025-08-31'), isEmpty);
  });

  test('пирамида: после сезона во всех 11 странах появляются повышения и понижения', () {
    final data = clone();
    final state = newCareer(data, clubId: 'club:eng_arsenal', seed: 77);
    final beforeLeagues = {
      for (final league in data.leagues) league.id: List<String>.of(league.clubIds),
    };
    final result = CareerEngine.advanceToEndOfSeason(data, state);
    expect(result.seasonFinished, isTrue);
    final transition = SeasonEngine.startNextSeason(data, state);
    expect(transition.success, isTrue, reason: transition.message);
    expect(transition.promoted, hasLength(39));
    expect(transition.relegated, hasLength(39));
    expect(state.newClubs, hasLength(33));
    expect(data.clubs.length, 236 + 33);
    // Каждая лига (13 из 13) изменила состав.
    for (final entry in beforeLeagues.entries) {
      final after = data.leagueById(entry.key)!.clubIds;
      expect(after.toSet().difference(entry.value.toSet()), isNotEmpty, reason: '${entry.key} не обновилась');
    }
    // В каждой стране есть клуб из пула нижнего дивизиона.
    for (final league in data.leagues.where((l) => l.tier == 1)) {
      final allCountryLeagues = data.leagues.where((l) => l.country == league.country);
      final inCountry = allCountryLeagues.expand((l) => l.clubIds).toList();
      expect(inCountry.any(PyramidEngine.isPoolClub), isTrue, reason: league.country);
    }
    expect(state.clubReputation.length, data.clubs.length);
    expect(state.clubStrategies.length, data.clubs.length);
    expect(state.clubReputationChange, isNotEmpty);
    // У части клубов репутация выросла, у части — снизилась; повысившиеся
    // из пула клубы получили положительный импульс.
    expect(state.clubReputationChange.values.any((d) => d > 0), isTrue);
    expect(state.clubReputationChange.values.any((d) => d < 0), isTrue);
    final movedPool = state.newClubs.where((c) => (state.clubReputationChange[c.id] ?? 0) > 0);
    expect(movedPool, isNotEmpty);
    // Сохранение/загрузка переносит клубы пула, репутацию и тренеров.
    final loaded = SaveCodec.decode(SaveCodec.encode(state));
    final fresh = clone();
    SeasonEngine.applyLoadedState(fresh, loaded);
    expect(fresh.clubs.length, data.clubs.length);
    expect(fresh.leagueById('league:ger_bundesliga')!.clubIds, data.leagueById('league:ger_bundesliga')!.clubIds);
    expect(loaded.newClubs, hasLength(33));
    final poolClub = fresh.clubs.firstWhere((c) => PyramidEngine.isPoolClub(c.id));
    expect(loaded.clubReputation[poolClub.id], poolClub.reputation);
    expect(loaded.clubStrategies[poolClub.id], isNotNull);
  }, timeout: const Timeout(Duration(minutes: 4)));
}

List<String> leagueClubsExcept(GameData data, String leagueId, String exceptId) =>
    data.leagueById(leagueId)!.clubIds.where((id) => id != exceptId).toList(growable: false);

MatchReport _fakeReport(
  GameData data,
  Fixture fixture, {
  required List<MatchEvent> events,
}) {
  final home = data.clubById(fixture.homeClubId)!;
  final away = data.clubById(fixture.awayClubId)!;
  final homeLineup = data.playersOfClub(home.id).take(11).map((p) => p.id).toList(growable: false);
  final awayLineup = data.playersOfClub(away.id).take(11).map((p) => p.id).toList(growable: false);
  return MatchReport(
    fixtureId: fixture.id,
    homeClubId: home.id,
    awayClubId: away.id,
    homeClubName: home.name,
    awayClubName: away.name,
    homeScore: 1,
    awayScore: 0,
    events: events,
    stats: const MatchStats(
      homePossession: 52,
      awayPossession: 48,
      homeShots: 11,
      awayShots: 8,
      homeShotsOnTarget: 4,
      awayShotsOnTarget: 3,
      homeCorners: 5,
      awayCorners: 4,
      homeFouls: 10,
      awayFouls: 12,
      homeYellowCards: 1,
      awayYellowCards: 2,
      homeRedCards: 0,
      awayRedCards: 0,
      homeInjuries: 1,
      awayInjuries: 0,
      homeXg: 1.3,
      awayXg: 0.9,
    ),
    ratings: {
      for (final id in [...homeLineup, ...awayLineup]) id: 6.8,
    },
    homeLineup: homeLineup,
    awayLineup: awayLineup,
    motmPlayerId: homeLineup.first,
    motmPlayerName: data.playerById(homeLineup.first)?.shortName,
    detailed: true,
    attendance: 40000,
  );
}

/// Мини-обёртка над пересчётом репутации для теста: использует межсезонный
/// цикл на одном клубе, не запуская полный переход сезона.
bool _applyReputationOnly(
  GameData data,
  CareerState state, {
  required String leagueId,
  required List<TableRow> table,
  required String oldLeagueId,
}) {
  // Полный переход сезона недоступен без сыгранных матчей всех лиг, поэтому
  // проверяем формулу через публичный вспомогательный метод ниже.
  final before = {for (final club in data.clubs) club.id: club.reputation};
  SeasonEngine.recalculateClubReputationsForTest(
    data: data,
    state: state,
    tables: {leagueId: table},
    oldLeagueByClubId: {
      for (final clubId in table.map((r) => r.clubId)) clubId: data.leagueById(oldLeagueId)!,
    },
  );
  return before[table.first.clubId] != data.clubById(table.first.clubId)!.reputation;
}
