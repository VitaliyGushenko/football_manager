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

String _reportSignature(MatchReport report) {
  final events = report.events.map((e) => '${e.minute}:${e.type.name}:${e.playerId}:${e.text}').join(';');
  return '${report.homeScore}:${report.awayScore}|$events|${report.motmPlayerId}|${report.stats.homePossession}';
}

void main() {
  late Directory root;
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';
  const premierId = 'league:eng_premier';

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  CareerState newCareer(GameData data, {int? careerSeed, String clubId = arsenalId}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: careerSeed,
      );

  test('новая карьера без явного сида получает случайный сид', () {
    final a = newCareer(baseData.cloneForCareer());
    final b = newCareer(baseData.cloneForCareer());
    expect(a.careerSeed, isNot(b.careerSeed));
    expect(a.careerSeed, isNot(0));
    expect(b.careerSeed, isNot(0));

    // Явно заданный сид сохраняется как есть.
    final fixed1 = newCareer(baseData.cloneForCareer(), careerSeed: 777);
    final fixed2 = newCareer(baseData.cloneForCareer(), careerSeed: 777);
    expect(fixed1.careerSeed, 777);
    expect(fixed2.careerSeed, 777);
  });

  test('разные карьеры дают разные результаты одного и того же матча', () {
    final signatures = <String>{};
    for (final seed in [1, 2, 3, 4, 5, 6, 7, 8]) {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, careerSeed: seed);
      final fixture = data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == premierId);
      final report = MatchEngine.simulate(data: data, state: state, fixture: fixture, detailed: true);
      signatures.add(_reportSignature(report));
    }
    expect(signatures.length, greaterThanOrEqualTo(6), reason: 'Матч не должен быть предопределён одинаково для всех карьер');
  });

  test('живой матч тоже зависит от сида карьеры', () {
    final signatures = <String>{};
    for (final seed in [11, 12, 13, 14, 15, 16]) {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, careerSeed: seed);
      final fixture = data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == premierId);
      final report = MatchSession(data: data, state: state, fixture: fixture).simulateToEnd();
      signatures.add(_reportSignature(report));
    }
    expect(signatures.length, greaterThanOrEqualTo(5));
  });

  test('первый матч новой карьеры через CareerEngine различается при разных сидах', () {
    final signatures = <String>{};
    for (final seed in [21, 22, 23]) {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, careerSeed: seed);
      final result = CareerEngine.advanceToNextUserMatch(data, state);
      expect(result.userMatch, isNotNull);
      signatures.add(_reportSignature(result.userMatch!));
    }
    expect(signatures.length, greaterThanOrEqualTo(2));
  });

  test('в рамках одной карьеры матч детерминирован, а сид и кубковая сетка сохраняются', () {
    // Один и тот же сид — одинаковый результат при повторной симуляции.
    final data = baseData.cloneForCareer();
    final state = newCareer(data, careerSeed: 99);
    final fixture = data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == premierId);
    final first = MatchEngine.simulate(data: data, state: state, fixture: fixture, detailed: true);
    final second = MatchEngine.simulate(data: data, state: state, fixture: fixture, detailed: true);
    expect(_reportSignature(first), _reportSignature(second));

    // Сид переживает сохранение/загрузку и используется после загрузки.
    final encoded = SaveCodec.encode(state);
    final loaded = SaveCodec.decode(encoded);
    expect(loaded.careerSeed, 99);
    final freshData = baseData.cloneForCareer();
    SeasonEngine.applyLoadedState(freshData, loaded);
    final loadedReport = MatchEngine.simulate(data: freshData, state: loaded, fixture: fixture, detailed: true);
    expect(_reportSignature(loadedReport), _reportSignature(first));

    // Кубковая жеребьёвка тоже зависит от сида карьеры.
    final cupPairings = <String>{};
    for (final seed in [31, 32, 33, 34, 35]) {
      final cupState = newCareer(baseData.cloneForCareer(), careerSeed: seed);
      final pairs = cupState.fixtures
          .where((f) => f.leagueId == 'cup:eng_fa')
          .map((f) => '${f.homeClubId}-${f.awayClubId}')
          .join(',');
      cupPairings.add(pairs);
    }
    expect(cupPairings.length, greaterThan(1));

    // Старые сохранения без careerSeed читаются (сид по умолчанию 0).
    final json = (jsonDecode(encoded) as Map).cast<String, dynamic>();
    json['schemaVersion'] = 6;
    json.remove('careerSeed');
    final legacy = SaveCodec.decodeMap(json);
    expect(legacy.careerSeed, 0);
  });
}
