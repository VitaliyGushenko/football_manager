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
  test('penalty presentation goes through foul, referee, setup, run-up and kick', () {
    final data = _loadData(_projectRoot());
    const arsenalId = 'club:eng_arsenal';
    final fixtures = data
        .fixturesOfClub(arsenalId)
        .where((f) => f.leagueId == 'league:eng_premier')
        // Шире выборка: после изменения логики стандартов/передач пенальти
        // в первых четырёх матчах может не встретиться (событие вероятностное).
        .take(14)
        .toList();
    var checked = false;
    for (final fixture in fixtures) {
      final state = CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Test Coach',
        coachNationality: 'ENG',
        coachAge: 35,
        careerSeed: 7,
      );
      state.formation = '4-3-3';
      final session = ContinuousMatchSession(
        data: data,
        state: state,
        fixture: fixture,
      );
      final phases = <String>[];
      final actions = <String>{};
      var penaltyTakerId = '';
      var spotOk = true;
      var guard = 0;
      while (session.phase != MatchPhase.finished && guard++ < 9000) {
        if (session.phase == MatchPhase.halfTime) {
          session.startSecondHalf();
          continue;
        }
        session.advance(0.1);
        final frame = session.renderFrame();
        final penalty = frame.penalty;
        if (penalty != null) {
          if (phases.isEmpty || phases.last != penalty.phase) {
            phases.add(penalty.phase);
          }
          expect(frame.setPieceType, 'penalty');
          expect(frame.ballInPlay, isFalse);
          expect(frame.dangerLevel, greaterThanOrEqualTo(0.7));
          expect(penalty.spotX, anyOf(closeTo(93.7, 0.01), closeTo(11.3, 0.01)));
          expect(penalty.spotY, closeTo(34.0, 0.01));
          expect(penalty.attackDirection, anyOf(1.0, -1.0));
          expect(penalty.goalX, anyOf(0.0, 105.0));
          penaltyTakerId = penalty.takerId;
          expect(
            frame.players.any((p) => p.playerId == penalty.takerId),
            isTrue,
          );
          expect(
            (penalty.spotX - penalty.goalX).abs(),
            anyOf(closeTo(11.3, 0.01), closeTo(93.7, 0.01)),
          );
          for (final p in frame.players) {
            if (p.action.isNotEmpty) actions.add(p.action);
            expect(p.x.isFinite && p.y.isFinite, isTrue);
            expect(p.x, inInclusiveRange(0.0, 105.0));
            expect(p.y, inInclusiveRange(0.0, 68.0));
          }
          expect(frame.ball.x.isFinite && frame.ball.y.isFinite, isTrue);
        } else if (phases.isNotEmpty && phases.last != 'done') {
          phases.add('done');
        }
        if (phases.length > 1 && phases.last == 'done') {
          // Let a couple of steps pass to make sure normal play resumes.
          session.advance(0.2);
          expect(session.renderFrame().penalty, isNull);
          break;
        }
      }
      if (phases.isEmpty) continue;
      expect(phases, containsAllInOrder([
        'foul',
        'referee',
        'setup',
        'runUp',
        'kick',
      ]));
      expect(phases.last, 'done');
      expect(actions, contains('penaltyFoul'));
      expect(actions, contains('penaltyKick'));
      expect(penaltyTakerId, isNotEmpty);
      expect(
        session.allEvents.any((e) => e.text.toLowerCase().contains('пенал')),
        isTrue,
      );
      expect(spotOk, isTrue);
      checked = true;
      break;
    }
    expect(checked, isTrue, reason: 'no penalty found in sampled fixtures');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
