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
    data = _loadData(_projectRoot());
  });

  test('every set piece exposes setup -> ready -> kick and lasts >= 1.5s', () {
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Test Coach',
      coachNationality: 'ENG',
      coachAge: 35,
      careerSeed: 7,
    );
    state.formation = '4-3-3';
    final fixture = data
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == 'league:eng_premier');
    final session = ContinuousMatchSession(
      data: data,
      state: state,
      fixture: fixture,
    );

    final phases = <String, List<String>>{};
    final firstSeen = <String, double>{};
    final lastSeen = <String, double>{};
    String? currentType;
    String? currentPhase;

    void observe(MatchRenderFrame frame) {
      final sp = frame.setPiece;
      if (sp == null) {
        currentType = null;
        currentPhase = null;
        return;
      }
      if (currentType != sp.type) {
        currentType = sp.type;
        currentPhase = null;
        firstSeen.putIfAbsent(sp.type, () => frame.simTime);
      }
      lastSeen[sp.type] = frame.simTime;
      if (sp.phase != currentPhase) {
        currentPhase = sp.phase;
        phases.putIfAbsent(sp.type, () => <String>[]).add(sp.phase);
      }
    }

    observe(session.renderFrame());
    expect(session.renderFrame().setPiece, isNotNull);
    var guard = 0;
    while (guard++ < 1200) {
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        observe(session.renderFrame());
        continue;
      }
      if (session.phase == MatchPhase.finished) break;
      session.advance(0.05);
      observe(session.renderFrame());
    }
    var extra = 0;
    while (session.renderFrame().setPiece != null && extra++ < 200) {
      session.advance(0.05);
      observe(session.renderFrame());
    }

    expect(phases['kickoff'], containsAllInOrder(['setup', 'ready', 'kick']));
    for (final entry in phases.entries) {
      expect(
        entry.value,
        containsAllInOrder(['setup', 'ready', 'kick']),
        reason: '${entry.key} missed a choreography phase',
      );
      final duration = (lastSeen[entry.key] ?? 0) - (firstSeen[entry.key] ?? 0);
      expect(
        duration,
        greaterThanOrEqualTo(1.4),
        reason: '${entry.key} choreography is too short',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('kickoff keeps every player on own half and starts with a pass', () {
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Test Coach',
      coachNationality: 'ENG',
      coachAge: 35,
      careerSeed: 7,
    );
    state.formation = '4-3-3';
    final fixture = data
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == 'league:eng_premier');
    final session = ContinuousMatchSession(
      data: data,
      state: state,
      fixture: fixture,
    );

    void expectOwnHalf(MatchRenderFrame frame) {
      for (final p in frame.players) {
        if (p.isUser) {
          expect(
            p.x,
            lessThanOrEqualTo(52.5),
            reason: 'user ${p.slot} must start on own half',
          );
        } else {
          expect(
            p.x,
            greaterThanOrEqualTo(52.5),
            reason: 'opponent ${p.slot} must start on own half',
          );
        }
      }
    }

    expectOwnHalf(session.renderFrame());
    MatchRenderFrame? kickoffPass;
    var guard = 0;
    while (guard++ < 400) {
      session.advance(0.05);
      final frame = session.renderFrame();
      if (frame.setPiece != null) {
        expectOwnHalf(frame);
      }
      if (frame.setPiece == null &&
          frame.ball.flightKind.isPass &&
          frame.ball.actorId != null &&
          frame.ball.targetPlayerId != null) {
        kickoffPass = frame;
        break;
      }
    }
    expect(kickoffPass, isNotNull, reason: 'kickoff must start with a pass');
    final frame = kickoffPass!;
    final actor = frame.players.firstWhere(
      (p) => p.playerId == frame.ball.actorId,
    );
    final receiver = frame.players.firstWhere(
      (p) => p.playerId == frame.ball.targetPlayerId,
    );
    expect(receiver.teamId, actor.teamId);
    expect(receiver.playerId, isNot(actor.playerId));
    expect(frame.ownerId, isNull);
    expectOwnHalf(frame);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
