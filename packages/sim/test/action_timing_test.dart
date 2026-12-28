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
      coachName: 'Action Timing',
      coachNationality: 'ENG',
      coachAge: 35,
      careerSeed: seed,
    );
    state.formation = '4-3-3';
    final fixture = data
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == 'league:eng_premier');
    return ContinuousMatchSession(
      data: data,
      state: state,
      fixture: fixture,
    );
  }

  test('pass ball leaves at contact with physical speed and pose timing', () {
    final session = newSession(7);
    var checked = 0;
    var guard = 0;
    String? previousPassActor;
    var wasPassFlight = false;
    while (checked < 8 && guard++ < 4000) {
      if (session.phase == MatchPhase.finished) break;
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        continue;
      }
      if (session.phase == MatchPhase.secondHalf && session.simTimeSeconds > 420) {
        break;
      }
      session.advance(0.05);
      final frame = session.renderFrame();
      final ball = frame.ball;
      if (!ball.flightKind.isPass) {
        wasPassFlight = false;
        previousPassActor = null;
        continue;
      }
      final actorId = ball.actorId;
      if (actorId == null) continue;
      if (wasPassFlight && previousPassActor == actorId) continue;
      wasPassFlight = true;
      previousPassActor = actorId;
      RenderPlayer? actor;
      for (final p in frame.players) {
        if (p.playerId == actorId) {
          actor = p;
          break;
        }
      }
      if (actor == null) continue;
      if (!const {
        'pass',
        'longPass',
        'cross',
        'kickoff',
        'cornerKick',
        'freeKick',
      }.contains(actor.action)) {
        continue;
      }
      final speed = (ball.vx * ball.vx +
              ball.vy * ball.vy +
              ball.vz * ball.vz)
          .abs();
      // Short/medium/long passes start fast (>= ~10.5 m/s).
      expect(speed, greaterThan(10.5 * 10.5));
      expect(actor.actionContactFraction, greaterThan(0.0));
      expect(
        (actor.actionProgress - actor.actionContactFraction).abs(),
        lessThan(0.25),
        reason:
            'ball releases close to action contact phase: action=${actor.action} '
            'progress=${actor.actionProgress} contact=${actor.actionContactFraction} '
            'speed=${ball.vx}/${ball.vy}',
      );
      checked++;
    }
    expect(checked, greaterThanOrEqualTo(3));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('reception actions follow ball height', () {
    final session = newSession(11);
    var firstTouch = 0;
    var chest = 0;
    var header = 0;
    var guard = 0;
    while (session.phase != MatchPhase.finished && guard++ < 8000) {
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        continue;
      }
      session.advance(0.05);
      final frame = session.renderFrame();
      for (final p in frame.players) {
        switch (p.action) {
          case 'firstTouch':
            firstTouch++;
          case 'chestControl':
            chest++;
          case 'jumpHeader':
            header++;
        }
      }
    }
    expect(firstTouch, greaterThan(0));
    // Across a full match there is at least one aerial/chest reception from
    // crosses, goal kicks or clearances.
    expect(chest + header, greaterThan(0));
    expect(firstTouch, greaterThan(chest + header));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
