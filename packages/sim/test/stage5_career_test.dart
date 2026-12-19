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
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  test('этап 5: цели совета по кубку и еврокубку назначаются и оцениваются', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 36,
      careerSeed: 71,
    );
    expect(state.cupObjectiveText, contains('Кубок Англии'));
    expect(state.cupObjectiveTargetRound, greaterThan(0));
    expect(state.euroObjectiveText, isNotEmpty);
    expect(state.euroObjectiveTargetStage, isNotEmpty);

    final encoded = SaveCodec.encode(state);
    final decoded = SaveCodec.decode(encoded);
    expect(decoded.cupObjectiveText, state.cupObjectiveText);
    expect(decoded.cupObjectiveTargetRound, state.cupObjectiveTargetRound);
    expect(decoded.euroObjectiveText, state.euroObjectiveText);
    expect(decoded.euroObjectiveTargetStage, state.euroObjectiveTargetStage);

    // Кубок: выходим в целевой раунд — цель выполнена.
    final targetRound = state.cupObjectiveTargetRound;
    final cupFixture = Fixture(
      id: 'fixture:stage5_cup_target',
      leagueId: 'cup:eng_fa',
      season: state.season,
      round: targetRound,
      roundLabel: CupBracket.roundLabel(targetRound, 44),
      date: '2026-03-01',
      time: '20:00',
      homeClubId: arsenalId,
      awayClubId: 'club:eng_chelsea',
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );
    data.appendFixtures('cup:eng_fa', [cupFixture]);
    state.results[cupFixture.id] = const FixtureResult(homeScore: 2, awayScore: 0);
    state.euroObjectiveText = '';
    state.euroObjectiveTargetStage = '';
    final cupEval = BoardEngine.evaluateSeason(data, state, leagueId: 'league:eng_premier', finalPosition: 2);
    expect(cupEval.cupObjectiveMet, isTrue);
    expect(cupEval.verdict, contains('выполнено'));
    expect(cupEval.confidenceDelta, greaterThan(8));

    // Еврокубок: только общий этап — цель «выйти из общего этапа» не выполнена.
    final euroData = baseData.cloneForCareer();
    final euroState = CareerState.create(
      data: euroData,
      clubId: arsenalId,
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 36,
      careerSeed: 71,
    );
    final leagueFixture = Fixture(
      id: 'fixture:stage5_euro_league',
      leagueId: 'euro:ucl',
      season: euroState.season,
      round: 1,
      roundLabel: 'Общий этап · тур 1',
      date: '2025-09-16',
      time: '21:00',
      homeClubId: arsenalId,
      awayClubId: 'club:esp_real_madrid',
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
      stage: 'league',
    );
    euroData.appendFixtures('euro:ucl', [leagueFixture]);
    euroState.results[leagueFixture.id] = const FixtureResult(homeScore: 1, awayScore: 0);
    euroState.cupObjectiveText = '';
    euroState.cupObjectiveTargetRound = 0;
    euroState.euroObjectiveTargetStage = 'playoff';
    final failedEval = BoardEngine.evaluateSeason(euroData, euroState, leagueId: 'league:eng_premier', finalPosition: 2);
    expect(failedEval.euroObjectiveMet, isFalse);
    expect(failedEval.verdict, contains('не выполнено'));
    expect(failedEval.confidenceDelta, lessThan(8));

    final r16Fixture = Fixture(
      id: 'fixture:stage5_euro_r16',
      leagueId: 'euro:ucl',
      season: euroState.season,
      round: 11,
      roundLabel: '1/8 финала',
      date: '2026-03-10',
      time: '21:00',
      homeClubId: arsenalId,
      awayClubId: 'club:ita_inter',
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
      stage: 'r16',
      leg: 1,
    );
    euroData.appendFixtures('euro:ucl', [r16Fixture]);
    euroState.results[r16Fixture.id] = const FixtureResult(homeScore: 2, awayScore: 1);
    final okState = CareerState.fromJson(jsonDecode(jsonEncode(euroState.toJson())) as Map<String, dynamic>);
    final okEval = BoardEngine.evaluateSeason(euroData, okState, leagueId: 'league:eng_premier', finalPosition: 2);
    expect(okEval.euroObjectiveMet, isTrue);
    expect(okEval.verdict, contains('выполнено'));
    expect(okEval.confidenceDelta, greaterThan(8));
  });
}
