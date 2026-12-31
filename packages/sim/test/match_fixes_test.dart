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

  CareerState newCareer() {
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Test',
      coachNationality: 'ENG',
      coachAge: 35,
      careerSeed: 7,
    );
    state.formation = '4-3-3';
    return state;
  }

  Fixture fixture() => data
      .fixturesOfClub(arsenalId)
      .firstWhere(
        (f) => f.leagueId == 'league:eng_premier' && f.homeClubId == arsenalId,
      );

  ContinuousMatchSession newSession({CareerState? state}) =>
      ContinuousMatchSession(
        data: data,
        state: state ?? newCareer(),
        fixture: fixture(),
      );

  test('teams swap ends at half-time', () {
    final session = newSession();
    final firstHalf = session.renderFrame();
    final firstDir = firstHalf.homeAttackDirection;
    final firstGk = firstHalf.players.firstWhere(
      (p) => p.isHome && p.slot == 'GK',
    );
    final half = firstDir > 0 ? firstGk.x < 52.5 : firstGk.x > 52.5;
    expect(half, isTrue, reason: 'в первом тайме вратарь в своей половине');
    var guard = 0;
    while (session.phase == MatchPhase.firstHalf && guard++ < 100000) {
      session.advance(0.5);
    }
    expect(session.phase, MatchPhase.halfTime);
    session.startSecondHalf();
    final secondHalf = session.renderFrame();
    expect(secondHalf.homeAttackDirection, -firstDir);
    final secondGk = secondHalf.players.firstWhere(
      (p) => p.isHome && p.slot == 'GK',
    );
    final swappedHalf = secondHalf.homeAttackDirection > 0
        ? secondGk.x < 52.5
        : secondGk.x > 52.5;
    expect(swappedHalf, isTrue, reason: 'во втором тайме команды меняются воротами');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('short lofted cross stays on the pitch (physics solver)', () {
    const spec = BallKickSpec(
      style: BallKickStyle.loftedCross,
      startX: 85.74,
      startY: 36.23,
      targetX: 99.0,
      targetY: 27.5,
      targetZ: 1.95,
      spin: 0.48,
      skill: 0.65,
    );
    final result = BallPhysicsSolver.solveKick(spec);
    expect(result.finalState.x, inInclusiveRange(0.0, 105.0));
    expect(result.finalState.y, inInclusiveRange(0.0, 68.0));
    final dx = result.finalState.x - spec.targetX;
    final dy = result.finalState.y - spec.targetY;
    expect(dx * dx + dy * dy, lessThan(9.0));
  });

  test('ball never remains out of bounds during live play', () {
    // Fixture index 4 previously reproduced a cross that overshot the pitch
    // and left all players standing until half-time.
    final fixtures = data
        .fixturesOfClub(arsenalId)
        .where((f) => f.leagueId == 'league:eng_premier')
        .take(5)
        .toList();
    final targetFixture = fixtures[4];
    final session = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: targetFixture,
    );
    var outSeconds = 0.0;
    var guard = 0;
    while (session.phase != MatchPhase.finished && guard++ < 100000) {
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        continue;
      }
      session.advance(0.1);
      final frame = session.renderFrame();
      final out = frame.ballInPlay &&
          (frame.ball.x < -0.05 ||
              frame.ball.x > 105.05 ||
              frame.ball.y < -0.05 ||
              frame.ball.y > 68.05);
      outSeconds = out ? outSeconds + 0.1 : 0.0;
      expect(outSeconds, lessThan(2.0), reason: 'мяч завис за полем без розыгрыша');
    }
    expect(session.phase, MatchPhase.finished);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('injury triggers automatic substitution, including goalkeeper', () {
    final state = newCareer();
    final session = newSession(state: state);
    final snapBefore = session.snapshot;
    final userPlayers = session.userIsHome
        ? snapBefore.homePlayers
        : snapBefore.awayPlayers;
    final bench = session.userIsHome ? snapBefore.homeBench : snapBefore.awayBench;
    expect(
      bench.any((p) => p.positionGroup == 'GK'),
      isTrue,
      reason: 'в заявке на матч всегда есть запасной вратарь',
    );
    final starterGk = userPlayers.firstWhere((p) => p.slot == 'GK');
    final backupGk = bench.firstWhere((p) => p.positionGroup == 'GK');
    session.debugInjurePlayer(starterGk.playerId);
    final snapAfter = session.snapshot;
    final userPlayersAfter =
        session.userIsHome ? snapAfter.homePlayers : snapAfter.awayPlayers;
    final gksAfter = userPlayersAfter.where((p) => p.slot == 'GK').toList();
    expect(gksAfter, hasLength(1));
    expect(gksAfter.first.playerId, backupGk.playerId);
    expect(
      userPlayersAfter.any((p) => p.playerId == starterGk.playerId && p.injured),
      isFalse,
    );
    final events = session.drainEvents();
    expect(events.any((e) => e.type == BeatEventType.injury), isTrue);
    expect(events.any((e) => e.type == BeatEventType.substitution), isTrue);

    // Outfield injury is substituted as well.
    final outfield = userPlayersAfter.firstWhere((p) => p.slot != 'GK');
    session.debugInjurePlayer(outfield.playerId);
    final snapFinal = session.snapshot;
    final userFinal =
        session.userIsHome ? snapFinal.homePlayers : snapFinal.awayPlayers;
    expect(userFinal.any((p) => p.playerId == outfield.playerId), isFalse);
    expect(
      userFinal.where((p) => p.slot != 'GK').length,
      10,
      reason: 'после двух замен на поле по-прежнему 11 игроков',
    );
  });

  test('match squad bench always includes a backup goalkeeper', () {
    final state = newCareer();
    final plan = state.tacticalPlan;
    final roster = data
        .playersOfClub(arsenalId)
        .where((p) => state.players[p.id]?.isAvailable ?? true)
        .toList();
    final outfieldIds = roster
        .where((p) => p.positionGroup != 'GK')
        .map((p) => p.id)
        .toList();
    final lineup = outfieldIds.take(10).toList();
    final gk = roster.firstWhere((p) => p.positionGroup == 'GK');
    lineup.add(gk.id);
    final bench = outfieldIds.skip(10).take(4).toList();
    final customPlan = plan.copyWith(
      lineup: lineup,
      bench: bench,
    );
    final resolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: arsenalId,
      plan: customPlan,
      useUserSelection: true,
    );
    expect(
      resolved.bench.any((p) => p.positionGroup == 'GK'),
      isTrue,
      reason: 'запасной вратарь добавляется, даже если его не выбрали вручную',
    );
  });
}
