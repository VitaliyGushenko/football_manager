import 'dart:convert';
import 'dart:io';

import 'package:footballmanager_sim/coach_career_sim.dart';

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
  final data = _loadData(_projectRoot());
  final state = CareerState.create(
    data: data,
    clubId: 'club:eng_arsenal',
    coachName: 'Производительность',
    coachNationality: 'Россия',
    coachAge: 35,
    careerSeed: 5,
  );
  state.formation = '4-3-3';

  final fixtures = data.fixturesByLeague['league:eng_premier']!.toList();
  final userFixtures = fixtures
      .where((f) => f.homeClubId == 'club:eng_arsenal' || f.awayClubId == 'club:eng_arsenal')
      .toList();

  // 1. Живой матч без анимации (полный поток тактов + помощник + отчёт).
  final detailedCount = 24;
  final detailedWatch = Stopwatch()..start();
  var detailedBeats = 0;
  for (var i = 0; i < detailedCount; i++) {
    final session = MatchSession(data: data, state: state, fixture: userFixtures[i % userFixtures.length]);
    while (session.phase != MatchPhase.finished) {
      session.nextBeat();
      detailedBeats++;
    }
  }
  detailedWatch.stop();

  // 2. Фоновый матч ИИ (быстрый движок на общей тактической модели).
  final fastCount = 400;
  final fastWatch = Stopwatch()..start();
  for (var i = 0; i < fastCount; i++) {
    MatchEngine.simulate(data: data, state: state, fixture: fixtures[i % fixtures.length]);
  }
  fastWatch.stop();

  // 3. Ожидаемая картина матча без розыгрыша событий.
  final modelCount = 400;
  final modelWatch = Stopwatch()..start();
  for (var i = 0; i < modelCount; i++) {
    final fixture = fixtures[i % fixtures.length];
    final homeClub = data.clubById(fixture.homeClubId)!;
    final awayClub = data.clubById(fixture.awayClubId)!;
    final home = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: homeClub.id,
      plan: homeClub.id == state.clubId ? state.tacticalPlan : OpponentPlanBuilder.forClub(homeClub),
      useUserSelection: homeClub.id == state.clubId,
    );
    final away = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: awayClub.id,
      plan: awayClub.id == state.clubId ? state.tacticalPlan : OpponentPlanBuilder.forClub(awayClub),
      useUserSelection: awayClub.id == state.clubId,
    );
    TacticalModel.expected(home: home, away: away);
  }
  modelWatch.stop();

  String per(int totalMs, int count) => (totalMs / count).toStringAsFixed(2);
  print('Живой матч (без анимации): $detailedCount матчей за ${detailedWatch.elapsedMilliseconds} мс, '
      'в среднем ${per(detailedWatch.elapsedMilliseconds, detailedCount)} мс/матч, тактов: $detailedBeats');
  print('Фоновый матч ИИ: $fastCount матчей за ${fastWatch.elapsedMilliseconds} мс, '
      'в среднем ${per(fastWatch.elapsedMilliseconds, fastCount)} мс/матч');
  print('Ожидаемая картина (resolve + TacticalModel.expected): $modelCount расчётов за ${modelWatch.elapsedMilliseconds} мс, '
      'в среднем ${per(modelWatch.elapsedMilliseconds, modelCount)} мс');
  print('Оценка сезона (2 419 фоновых матчей): '
      '${(fastWatch.elapsedMilliseconds / fastCount * 2419 / 1000).toStringAsFixed(1)} с (без учёта остальной логики карьеры)');
}
