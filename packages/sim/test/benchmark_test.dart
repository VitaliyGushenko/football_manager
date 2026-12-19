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
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
    honoursJson: _readJson(root, 'assets/data/honours.json'),
  );
}

void main() {
  late GameData baseData;

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  test('бенчмарк: фоновые матчи и расчёт таблиц укладываются в бюджет', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Бенчмарк',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 61,
    );
    final fixtures = data.fixturesOfLeague('league:eng_premier').take(80).toList(growable: false);
    expect(fixtures, isNotEmpty);

    final matchWatch = Stopwatch()..start();
    for (var i = 0; i < 80; i++) {
      MatchEngine.simulate(
        data: data,
        state: state,
        fixture: fixtures[i % fixtures.length],
        detailed: i % 10 == 0,
      );
    }
    matchWatch.stop();
    // ignore: avoid_print
    print('BENCHMARK matches(80): ${matchWatch.elapsedMilliseconds} ms');
    expect(matchWatch.elapsed, lessThan(const Duration(seconds: 45)));

    final leagueIds = [for (final league in data.leagues) league.id];
    final tableWatch = Stopwatch()..start();
    for (var i = 0; i < 100; i++) {
      for (final id in leagueIds) {
        LeagueTable.compute(data, state, id);
      }
    }
    tableWatch.stop();
    // ignore: avoid_print
    print('BENCHMARK tables(100x12): ${tableWatch.elapsedMilliseconds} ms');
    expect(tableWatch.elapsed, lessThan(const Duration(seconds: 20)));
  });
}
