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

void main() {
  late Directory root;
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  CareerState newCareer(GameData data, {String clubId = arsenalId, int seed = 1}) =>
      CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: seed,
      );

  test('еврокубки: 3 турнира по 36 команд без пересечений', () {
    final data = baseData.cloneForCareer();
    newCareer(data);
    final allClubs = <String>{};
    final topLeagues = europeanSlotsByLeague.keys.toSet();
    for (final comp in europeanCompetitions) {
      final leagueFixtures = data
          .fixturesOfLeague(comp.id)
          .where((f) => f.season == '2025/26' && f.stage == 'league')
          .toList();
      final clubs = <String>{
        for (final f in leagueFixtures) ...[f.homeClubId, f.awayClubId],
      };
      expect(clubs, hasLength(36), reason: comp.id);
      for (final clubId in clubs) {
        expect(allClubs.add(clubId), isTrue, reason: '$clubId в двух еврокубках');
        final club = data.clubById(clubId);
        expect(club, isNotNull, reason: clubId);
        expect(topLeagues, contains(club!.leagueId), reason: clubId);
      }
    }
    expect(allClubs, hasLength(108));
    expect(allClubs.contains('club:por_fc_porto'), isTrue);
    expect(allClubs.contains('club:ned_ajax'), isTrue);
    expect(allClubs.contains('club:tur_galatasaray_sk'), isTrue);
    expect(allClubs.contains('club:sco_celtic'), isTrue);
    expect(CupEngine.cupForClub(data, 'club:por_fc_porto')?.id, 'cup:por_taca');
    expect(CupEngine.cupForClub(data, 'club:ned_ajax')?.id, 'cup:ned_knvb');
    expect(CupEngine.cupForClub(data, 'club:sco_celtic')?.id, 'cup:sco_cup');
  });

  test('календарь общего этапа: 8 туров, 4 дома и 4 в гостях, без повторов', () {
    final data = baseData.cloneForCareer();
    newCareer(data);
    final allOtherDates = <String, Set<String>>{};
    for (final list in data.fixturesByLeague.values) {
      for (final f in list) {
        if (isEuropeanId(f.leagueId)) continue;
        allOtherDates.putIfAbsent(f.homeClubId, () => {}).add(f.date);
        allOtherDates.putIfAbsent(f.awayClubId, () => {}).add(f.date);
      }
    }
    for (final comp in europeanCompetitions) {
      final fixtures = data
          .fixturesOfLeague(comp.id)
          .where((f) => f.season == '2025/26')
          .toList();
      expect(fixtures, hasLength(144), reason: comp.id);
      expect(fixtures.every((f) => f.stage == 'league'), isTrue);
      final byRound = <int, List<Fixture>>{};
      final home = <String, int>{};
      final away = <String, int>{};
      final played = <String, int>{};
      final opponents = <String, Set<String>>{};
      final pairs = <String>{};
      for (final f in fixtures) {
        byRound.putIfAbsent(f.round, () => []).add(f);
        home[f.homeClubId] = (home[f.homeClubId] ?? 0) + 1;
        away[f.awayClubId] = (away[f.awayClubId] ?? 0) + 1;
        played[f.homeClubId] = (played[f.homeClubId] ?? 0) + 1;
        played[f.awayClubId] = (played[f.awayClubId] ?? 0) + 1;
        final pairKey = ([f.homeClubId, f.awayClubId]..sort()).join('|');
        expect(pairs.add(pairKey), isTrue, reason: '${comp.id} повтор пары $pairKey');
        final countryHome = data.clubById(f.homeClubId)!.country;
        final countryAway = data.clubById(f.awayClubId)!.country;
        expect(countryHome, isNot(countryAway), reason: '${comp.id} ${f.id}');
        expect(
          opponents.putIfAbsent(f.homeClubId, () => {}).add(f.awayClubId),
          isTrue,
          reason: '${f.homeClubId} дважды играет с ${f.awayClubId}',
        );
        expect(opponents.putIfAbsent(f.awayClubId, () => {}).add(f.homeClubId), isTrue);
        expect(allOtherDates[f.homeClubId]?.contains(f.date) ?? false, isFalse, reason: f.id);
        expect(allOtherDates[f.awayClubId]?.contains(f.date) ?? false, isFalse, reason: f.id);
      }
      expect(byRound.keys.toSet(), {1, 2, 3, 4, 5, 6, 7, 8});
      for (final entry in byRound.entries) {
        expect(entry.value, hasLength(18), reason: '${comp.id} тур ${entry.key}');
        final clubsInRound = <String>{};
        for (final f in entry.value) {
          expect(clubsInRound.add(f.homeClubId), isTrue);
          expect(clubsInRound.add(f.awayClubId), isTrue);
        }
        expect(clubsInRound, hasLength(36));
      }
      expect(played.length, 36);
      expect(played.values.every((v) => v == 8), isTrue, reason: comp.id);
      expect(home.values.every((v) => v == 4), isTrue, reason: comp.id);
      expect(away.values.every((v) => v == 4), isTrue, reason: comp.id);
    }
  });

  test('еврокубки сохраняются и загружаются посреди сезона', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    for (var i = 0; i < 120; i++) {
      CareerEngine.advanceOneDay(data, state);
    }
    final playedEuro = state.results.keys.where((id) => id.contains('euro_')).length;
    expect(playedEuro, greaterThan(0));
    final fixturesBefore = data
        .fixturesOfLeague('euro:ucl')
        .where((f) => f.season == '2025/26')
        .toList();
    expect(fixturesBefore.every((f) => f.stage == 'league'), isTrue);

    final encoded = SaveCodec.encode(state);
    final loaded = SaveCodec.decode(encoded);
    expect(loaded.results.keys.toSet(), state.results.keys.toSet());
    final freshData = baseData.cloneForCareer();
    SeasonEngine.applyLoadedState(freshData, loaded);
    final restored = freshData.fixturesOfLeague('euro:ucl').where((f) => f.season == '2025/26').toList();
    expect(restored, hasLength(144));
    expect(restored.every((f) => f.stage == 'league'), isTrue);
    final savedStageFixture = restored.firstWhere((f) => loaded.results.containsKey(f.id));
    expect(restored.any((f) => f.id == savedStageFixture.id), isTrue);
  });

  test(
    'полный сезон еврокубков: общий этап, плей-офф, финалы и переход сезона',
    () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final sw = Stopwatch()..start();
      final result = CareerEngine.advanceToEndOfSeason(data, state);
      sw.stop();
      expect(result.seasonFinished, isTrue);
      expect(sw.elapsed, lessThan(const Duration(seconds: 90)));
      expect(state.results.length, 5046);

      // Ни один клуб не играет два матча в один день.
      final clubDate = <String, String>{};
      for (final list in data.fixturesByLeague.values) {
        for (final f in list) {
          if (f.season != state.season) continue;
          for (final clubId in [f.homeClubId, f.awayClubId]) {
            final key = '$clubId|${f.date}';
            expect(clubDate.containsKey(key), isFalse,
                reason: '$key: ${clubDate[key]} / ${f.leagueId} ${f.id}');
            clubDate[key] = '${f.leagueId} ${f.id}';
          }
        }
      }

      for (final comp in europeanCompetitions) {
        final fixtures = data.fixturesOfLeague(comp.id).where((f) => f.season == '2025/26').toList();
        expect(fixtures, hasLength(189), reason: comp.id);
        expect(fixtures.every((f) => state.results.containsKey(f.id)), isTrue, reason: comp.id);
        int countStage(String stage) => fixtures.where((f) => f.stage == stage).length;
        expect(countStage('league'), 144);
        expect(countStage('playoff'), 16);
        expect(countStage('r16'), 16);
        expect(countStage('qf'), 8);
        expect(countStage('sf'), 4);
        expect(countStage('final'), 1);

        final table = EuropeanCupEngine.standings(data, state, comp.id);
        expect(table, hasLength(36), reason: comp.id);
        expect(table.every((row) => row.played == 8), isTrue, reason: comp.id);
        final leagueFixtures = fixtures.where((f) => f.stage == 'league').toList();
        var draws = 0;
        for (final f in leagueFixtures) {
          final r = state.results[f.id]!;
          if (r.homeScore == r.awayScore) draws++;
        }
        final expectedPoints = 3 * (leagueFixtures.length - draws) + 2 * draws;
        expect(table.fold<int>(0, (sum, row) => sum + row.points), expectedPoints, reason: comp.id);

        final knockout = fixtures.where((f) => f.stage != 'league' && f.stage != 'final').toList();
        for (final fixture in knockout) {
          if (fixture.leg == 1) {
            final second = EuropeanCupEngine.secondLegOf(data, fixture);
            expect(second, isNotNull, reason: fixture.id);
            expect(EuropeanCupEngine.tieWinner(data, state, second!), isNotNull, reason: second.id);
          }
        }
        final finalFixture = fixtures.firstWhere((f) => f.stage == 'final');
        final finalResult = state.results[finalFixture.id]!;
        final champion = EuropeanCupEngine.tieWinner(data, state, finalFixture);
        expect(champion, isNotNull, reason: comp.id);
        expect({finalFixture.homeClubId, finalFixture.awayClubId}, contains(champion));
        if (finalResult.homeScore == finalResult.awayScore) {
          expect(finalResult.decidedOnPenalties, isTrue, reason: finalFixture.id);
        }
        expect(
          state.newsFeed.any((n) => n.category == 'cup' && n.headline == '${comp.name}: победитель — ${data.clubById(champion!)?.name}'),
          isTrue,
          reason: comp.id,
        );
      }

      // Пользовательский клуб (Арсенал) играет в Лиге чемпионов 8 матчей общего этапа.
      final userEuro = data
          .fixturesOfClub(arsenalId)
          .where((f) => isEuropeanId(f.leagueId) && f.season == '2025/26')
          .toList();
      expect(userEuro.length, greaterThanOrEqualTo(8));
      expect(userEuro.where((f) => f.stage == 'league').length, 8);
      expect(userEuro.every((f) => state.results.containsKey(f.id)), isTrue);

      // Переход сезона: новые участники определяются по итоговым таблицам.
      final tables = <String, List<TableRow>>{
        for (final leagueId in europeanSlotsByLeague.keys)
          leagueId: LeagueTable.compute(data, state, leagueId),
      };
      final expectedQualifiers = EuropeanCupEngine.qualifiersFromTables(
        tables,
        data: data,
        state: state,
      );
      for (final comp in europeanCompetitions) {
        expect(expectedQualifiers[comp.id], hasLength(36), reason: comp.id);
        expect(expectedQualifiers[comp.id]!.toSet(), hasLength(36));
      }
      final transition = SeasonEngine.startNextSeason(data, state);
      expect(transition.success, isTrue, reason: transition.message);
      for (final comp in europeanCompetitions) {
        final fixtures = data
            .fixturesOfLeague(comp.id)
            .where((f) => f.season == '2026/27' && f.stage == 'league')
            .toList();
        expect(fixtures, hasLength(144), reason: comp.id);
        final participants = <String>{
          for (final f in fixtures) ...[f.homeClubId, f.awayClubId],
        };
        expect(participants, expectedQualifiers[comp.id]!.toSet(), reason: comp.id);
      }
      expect(
        state.fixtures.where((f) => f.season == '2026/27' && isEuropeanId(f.leagueId)),
        hasLength(432),
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('финал еврокубка: пенальти, призовые, репутация и новости', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final comp = europeanCompetitionById('euro:ucl')!;
    final balanceBefore = state.clubState(arsenalId)!.balanceEur;
    final budgetBefore = state.clubState(arsenalId)!.transferBudgetEur;
    final confidenceBefore = state.boardConfidence;
    final reputationBefore = state.coachReputation;
    final finalFixture = Fixture(
      id: 'fixture:euro_ucl_202526_final_test',
      leagueId: comp.id,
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
    final result = EuropeanCupEngine.recordResult(data, state, finalFixture, 2, 0);
    expect(EuropeanCupEngine.tieWinner(data, state, finalFixture), isNull);
    state.results[finalFixture.id] = result;
    expect(EuropeanCupEngine.tieWinner(data, state, finalFixture), arsenalId);
    expect(state.clubState(arsenalId)!.balanceEur, balanceBefore + comp.finalPrizeEur);
    expect(state.clubState(arsenalId)!.transferBudgetEur, budgetBefore + comp.transferBonusEur);
    expect(state.boardConfidence, (confidenceBefore + comp.boardBonus).clamp(0, 100));
    expect(state.coachReputation, (reputationBefore + comp.reputationBonus).clamp(20, 95));
    expect(
      state.ledger.any((e) =>
          e.category == 'prize' && e.description.contains(comp.name) && e.amountEur == comp.finalPrizeEur),
      isTrue,
    );
    expect(state.newsFeed.first.category, 'cup');
    expect(state.newsFeed.first.headline, contains('победитель'));
    expect(state.newsFeed.first.headline, contains(comp.name));

    final drawData = baseData.cloneForCareer();
    final drawState = newCareer(drawData);
    final drawFixture = Fixture(
      id: 'fixture:euro_uel_202526_final_draw_test',
      leagueId: 'euro:uel',
      season: drawState.season,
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
    final drawResult = EuropeanCupEngine.recordResult(drawData, drawState, drawFixture, 1, 1);
    drawState.results[drawFixture.id] = drawResult;
    expect(EuropeanCupEngine.tieWinner(drawData, drawState, drawFixture), isNotNull);
    if (drawResult.homeScore == drawResult.awayScore) {
      expect(drawResult.decidedOnPenalties, isTrue);
      expect(drawResult.shootoutHome, isNot(drawResult.shootoutAway));
    } else {
      expect(drawResult.decidedOnPenalties, isFalse);
    }
  });
}
