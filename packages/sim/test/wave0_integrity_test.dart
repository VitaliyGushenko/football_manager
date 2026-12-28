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
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  late GameData base;
  setUpAll(() {
    base = _loadData(_projectRoot());
  });

  test('волна 0: reassignPlayer держит playersOfClub, freeAgents и allPlayers согласованными', () {
    final data = base.cloneForCareer();
    final career = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 7,
    );
    final freeAgent = data.freeAgents.first;
    final id = freeAgent.id;
    expect(data.allPlayers.where((p) => p.id == id).length, 1);

    data.reassignPlayer(id, 'club:eng_arsenal');
    expect(data.playersOfClub('club:eng_arsenal').any((p) => p.id == id), isTrue);
    expect(data.freeAgents.any((p) => p.id == id), isFalse);
    expect(data.allPlayers.where((p) => p.id == id).length, 1, reason: 'игрок не должен пропадать из allPlayers');
    expect(data.playerById(id)!.clubId, 'club:eng_arsenal');

    data.reassignPlayer(id, 'club:eng_chelsea');
    expect(data.playersOfClub('club:eng_arsenal').any((p) => p.id == id), isFalse);
    expect(data.playersOfClub('club:eng_chelsea').any((p) => p.id == id), isTrue);
    expect(data.allPlayers.where((p) => p.id == id).length, 1);

    data.reassignPlayer(id, null);
    expect(data.playersOfClub('club:eng_chelsea').any((p) => p.id == id), isFalse);
    expect(data.playerById(id)!.clubId, isNull);
    expect(data.allPlayers.where((p) => p.id == id).length, 1);

    // Новая карьера на том же датасете видит всех игроков, включая бывшего свободного агента.
    final next = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тест-2',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 8,
    );
    expect(next.players.containsKey(id), isTrue);
    expect(career.players.containsKey(id), isTrue);
  });

  test('волна 0: клубы пула пирамиды не получают доходы и не подписывают свободных агентов', () {
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 11,
    );
    PyramidEngine.ensurePool(data, state);
    PyramidEngine.normalizeLeagues(data);
    final poolClub = data.clubs.firstWhere((c) => PyramidEngine.isPoolClub(c.id));
    expect(PyramidEngine.isDormantPoolClub(data, poolClub.id), isTrue);
    final balanceBefore = state.clubState(poolClub.id)!.balanceEur;
    final squadBefore = data.playersOfClub(poolClub.id).length;
    // Один месяц: клуб пула не должен получить ТВ/коммерцию (баланс не растёт),
    // а его состав не пополняется академией.
    CareerEngine.advanceOneDay(data, state);
    for (var i = 0; i < 40; i++) {
      CareerEngine.advanceOneDay(data, state);
    }
    expect(state.clubState(poolClub.id)!.balanceEur, balanceBefore);
    expect(data.playersOfClub(poolClub.id).length, squadBefore);
  });
}
