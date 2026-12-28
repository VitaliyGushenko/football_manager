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
  throw StateError('project root not found');
}

Map<String, dynamic> _readJson(Directory root, String path) =>
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map)
        .cast<String, dynamic>();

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
    freeAgentsJson: files['freeAgents'] == null
        ? null
        : _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  late GameData data;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    data = _loadData(_projectRoot()).cloneForCareer();
  });

  ContinuousMatchSession newSession(int seed) {
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Living Engine',
      coachNationality: 'ENG',
      coachAge: 35,
      careerSeed: seed,
    );
    state.formation = '4-3-3';
    final fixture = data
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == 'league:eng_premier');
    return ContinuousMatchSession(data: data, state: state, fixture: fixture);
  }

  void finish(ContinuousMatchSession session) {
    var guard = 0;
    while (session.phase != MatchPhase.finished && guard++ < 20000) {
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        continue;
      }
      session.advance(0.1);
    }
  }

  test('live match produces living-simulation events and stays deterministic', () {
    final session = newSession(23);
    finish(session);
    expect(session.phase, MatchPhase.finished);
    final metrics = session.debugLivelinessMetrics;
    expect(metrics['passes']!, greaterThan(50));
    expect(metrics['progressivePasses']!, greaterThan(0));
    expect(metrics['tackles']!, greaterThan(0));
    expect(
      metrics['tacklesWon']! + metrics['tacklesToLoose']!,
      greaterThan(0),
      reason: 'отборы должны разрешаться через движок единоборств',
    );
    expect(metrics['secondBalls']!, greaterThanOrEqualTo(0));
    // Все механики подключены: за матч встречаются подборы/второй темп,
    // верховые дуэли или выходы вратаря.
    expect(
      metrics['looseBallWins']! +
          metrics['aerialDuels']! +
          metrics['gkClaims']!,
      greaterThan(0),
    );
    // Автомат правил не застревает в преимуществе.
    expect(session.debugAdvantagePending, isFalse);
    expect(session.debugRulePhase, 'openPlay');

    final again = newSession(23);
    finish(again);
    expect(again.debugLivelinessMetrics, session.debugLivelinessMetrics);
    expect(again.report!.homeScore, session.report!.homeScore);
    expect(again.report!.awayScore, session.report!.awayScore);
    expect(again.report!.stats.homePasses, session.report!.stats.homePasses);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
