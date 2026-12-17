import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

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
  );
}

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer(GameData data) => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 21,
      );

  test('сыгранность пары растёт с минутами вместе и ограничена 0..1', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final roster = data.playersOfClub(arsenalId).take(11).toList();
    final ids = roster.map((p) => p.id).toList();
    expect(CohesionEngine.pairLevel(state, ids[0], ids[1]), 0);

    final minutes = <String, int>{for (final id in ids) id: 90};
    CohesionEngine.recordTeamMatch(state, arsenalId, minutes);
    final oneMatch = CohesionEngine.pairLevel(state, ids[0], ids[1]);
    expect(oneMatch, closeTo(1 - math.exp(-90 / 900), 1e-9));
    expect(oneMatch, inInclusiveRange(0.0, 1.0));

    for (var i = 0; i < 24; i++) {
      CohesionEngine.recordTeamMatch(state, arsenalId, minutes);
    }
    final manyMatches = CohesionEngine.pairLevel(state, ids[0], ids[1]);
    expect(manyMatches, greaterThan(oneMatch));
    expect(manyMatches, inInclusiveRange(0.8, 1.0));
    expect(CohesionEngine.teamCohesion(state, ids), closeTo(manyMatches, 1e-9));

    // Игрок ушёл в другой клуб — связь забывается.
    CohesionEngine.forgetPlayer(state, ids[1]);
    expect(CohesionEngine.pairLevel(state, ids[0], ids[1]), 0);
    expect(CohesionEngine.pairLevel(state, ids[0], ids[2]), greaterThan(0));
  });

  test('матч записывает сыгранность состава и знакомство с тактикой; prune чистит старые пары', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final fixture = data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == 'league:eng_premier');
    final report = MatchEngine.simulate(data: data, state: state, fixture: fixture, detailed: true);
    state.results[fixture.id] = FixtureResult(homeScore: report.homeScore, awayScore: report.awayScore);
    PlayerStatsEngine.applyMatch(data, state, report, fixture: fixture);

    expect(state.pairCohesion, isNotEmpty);
    final starters = report.homeClubId == arsenalId ? report.homeLineup : report.awayLineup;
    if (starters.length >= 2) {
      expect(CohesionEngine.pairLevel(state, starters[0], starters[1]), greaterThan(0));
    }
    expect(state.tacticUsage, hasLength(1));
    expect(CohesionEngine.tacticFamiliarity(state, state.tacticalPlan), closeTo(1 - math.exp(-1 / 8), 1e-9));

    // Слабая связь (меньше порога prune) удаляется.
    final weakKey = 'player:weak_a|player:weak_b';
    state.pairCohesion[weakKey] = PairCohesion(clubId: arsenalId, sharedMinutes: 20, sharedMatches: 1);
    CohesionEngine.prune(state);
    expect(state.pairCohesion.containsKey(weakKey), isFalse);
    expect(state.pairCohesion, isNotEmpty);

    // Сохранение/загрузка и совместимость со старым сейвом.
    final restored = SaveCodec.decode(SaveCodec.encode(state));
    expect(restored.pairCohesion.length, state.pairCohesion.length);
    expect(restored.tacticUsage, state.tacticUsage);
    final raw = (jsonDecode(SaveCodec.encode(state)) as Map).cast<String, dynamic>();
    raw['schemaVersion'] = 16;
    raw.remove('pairCohesion');
    raw.remove('tacticUsage');
    final legacy = SaveCodec.decodeMap(raw);
    expect(legacy.pairCohesion, isEmpty);
    expect(legacy.tacticUsage, isEmpty);
  });

  test('сохранённые варианты тактики: создание, лимит, удаление, сохранение/загрузка', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final planA = state.tacticalPlan.copyWith(formation: '4-4-2', mentality: 'positive', pressing: 2);
    final planB = state.tacticalPlan.copyWith(formation: '4-2-3-1', mentality: 'cautious');
    final first = state.addSavedPlan('Атака 4-4-2', planA);
    final second = state.addSavedPlan('  ', planB);
    expect(first.id, 'plan:1');
    expect(first.name, 'Атака 4-4-2');
    expect(second.id, 'plan:2');
    expect(second.name, 'Вариант 2');
    expect(state.nextPlanId, 3);

    final restored = SaveCodec.decode(SaveCodec.encode(state));
    expect(restored.savedPlans, hasLength(2));
    expect(restored.savedPlans.first.name, 'Атака 4-4-2');
    expect(restored.savedPlans.first.plan.formation, '4-4-2');
    expect(restored.savedPlans.first.plan.mentality, 'positive');
    expect(restored.savedPlans.first.plan.pressing, 2);
    expect(restored.savedPlans.last.plan.formation, '4-2-3-1');
    expect(restored.nextPlanId, 3);

    restored.removeSavedPlan('plan:1');
    expect(restored.savedPlans.map((item) => item.id), ['plan:2']);

    // Не больше 10 вариантов: старые вытесняются.
    for (var i = 0; i < 12; i++) {
      state.addSavedPlan('Вариант $i', planA);
    }
    expect(state.savedPlans.length, CareerState.maxSavedPlans);
    expect(state.savedPlans.last.name, 'Вариант 11');

    // Старый сейв без вариантов читается с пустым списком.
    final raw = (jsonDecode(SaveCodec.encode(state)) as Map).cast<String, dynamic>();
    raw['schemaVersion'] = 17;
    raw.remove('savedPlans');
    raw.remove('nextPlanId');
    final legacy = SaveCodec.decodeMap(raw);
    expect(legacy.savedPlans, isEmpty);
    expect(legacy.nextPlanId, 1);
  });

  test('сыгранность ограниченно влияет на модель матча и не ломает баланс', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final fixture = data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == 'league:eng_premier');
    final homeResolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: fixture.homeClubId,
      plan: fixture.homeClubId == arsenalId ? state.tacticalPlan : OpponentPlanBuilder.forClub(data.clubById(fixture.homeClubId)!),
      useUserSelection: fixture.homeClubId == arsenalId,
    );
    final awayResolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: fixture.awayClubId,
      plan: fixture.awayClubId == arsenalId ? state.tacticalPlan : OpponentPlanBuilder.forClub(data.clubById(fixture.awayClubId)!),
      useUserSelection: fixture.awayClubId == arsenalId,
    );
    final low = TacticalModel.expected(home: homeResolved, away: awayResolved, homeCohesion: 0, awayCohesion: 0);
    final neutral = TacticalModel.expected(home: homeResolved, away: awayResolved);
    final high = TacticalModel.expected(home: homeResolved, away: awayResolved, homeCohesion: 1, awayCohesion: 1);
    // Нейтральное значение 0.5 не меняет базовую модель (ровно середина шкалы).
    expect(neutral.home.xg, closeTo((low.home.xg + high.home.xg) / 2, 1e-9));
    expect(high.home.xg, greaterThan(low.home.xg));
    expect(high.away.xg, greaterThan(low.away.xg));
    expect((high.home.xg / low.home.xg - 1).abs(), lessThan(0.08));
    expect((high.away.xg / low.away.xg - 1).abs(), lessThan(0.08));
  });

  test('тактическая доска: узлы, стрелки атаки и связи с сыгранностью', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final resolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: arsenalId,
      plan: state.tacticalPlan,
      useUserSelection: true,
    );
    state.applyTacticalPlan(resolved.plan);
    final lineup = List<String?>.filled(11, null);
    for (final slot in resolved.slots) {
      if (slot.index < 11) lineup[slot.index] = slot.player.id;
    }
    final plan = state.tacticalPlan.copyWith(lineup: lineup.whereType<String>().toList());
    final board = TacticalBoardData.build(data: data, state: state, clubId: arsenalId, plan: plan);
    expect(board.nodes, hasLength(11));
    expect(board.links, isNotEmpty);

    final striker = board.nodes.firstWhere((node) => node.slot == 'ST');
    expect(striker.arrow.active, isTrue);
    expect(striker.arrow.dy, greaterThan(0));
    final keeper = board.nodes.firstWhere((node) => node.slot == 'GK');
    expect(keeper.arrow.active, isFalse);
    expect(board.averageCohesion, 0);

    // После совместных матчей связи становятся крепче, сыгранность растёт.
    final minutes = {for (final node in board.nodes) node.playerId: 90};
    for (var i = 0; i < 10; i++) {
      CohesionEngine.recordTeamMatch(state, arsenalId, minutes);
    }
    final trained = TacticalBoardData.buildFromLineup(
      data: data,
      state: state,
      plan: plan,
      lineup: lineup,
      energyOverride: {for (final node in board.nodes) node.playerId: 0.5},
      yellowOverride: {striker.playerId: 1},
    );
    expect(trained.averageCohesion, greaterThan(0.4));
    expect(trained.links.any((link) => link.cohesion > 0.4), isTrue);
    final trainedStriker = trained.nodes.firstWhere((node) => node.slot == 'ST');
    expect(trainedStriker.energy, 0.5);
    expect(trainedStriker.yellowCards, 1);

    // Сравнение тактик: изменение ментальности меняет прогноз и дельту.
    final basePlan = plan.copyWith(mentality: 'defensive', pressing: 0, tempo: 0, width: 0, defensiveLine: 0);
    final candidatePlan = plan.copyWith(mentality: 'attacking', pressing: 2, tempo: 2, width: 2, defensiveLine: 2);
    state.applyTacticalPlan(basePlan);
    CohesionEngine.recordTacticUse(state);
    final comparison = TacticalComparison.compare(data, state, base: basePlan, candidate: candidatePlan);
    expect(comparison.baseXg, greaterThan(0));
    expect(comparison.candidateXg, greaterThan(0));
    expect(comparison.deltaXgDiff, closeTo((comparison.candidateXg - comparison.candidateOpponentXg) - (comparison.baseXg - comparison.baseOpponentXg), 1e-9));
    expect(comparison.improves, comparison.deltaXgDiff > 0.02);
    expect(comparison.worsens, comparison.deltaXgDiff < -0.02);
    expect(comparison.deltaFamiliarity, isNot(0));
  });
}
