import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
      coachName: 'Test Coach',
      coachNationality: 'ENG',
      coachAge: 35,
      careerSeed: 7,
    );
    state.formation = '4-3-3';
    return state;
  }

  Fixture fixture() => data
      .fixturesOfClub(arsenalId)
      .firstWhere((f) => f.leagueId == 'league:eng_premier');

  test('renderFrame matches debug positions and exposes 22 players', () {
    final session = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );
    final frame = session.renderFrame();
    expect(frame.players, hasLength(22));
    expect(frame.players.where((p) => p.isHome), hasLength(11));
    expect(frame.players.where((p) => !p.isHome), hasLength(11));
    expect(frame.phase, MatchPhase.firstHalf);
    expect(frame.homeClubId, session.homeClub.id);
    expect(frame.awayClubId, session.awayClub.id);
    expect([frame.homeClubId, frame.awayClubId], contains('club:eng_arsenal'));

    final meters = session.debugPositionsMeters;
    for (final p in frame.players) {
      final m = meters[p.playerId];
      expect(m, isNotNull, reason: 'missing debug position for ${p.playerId}');
      expect(p.x, closeTo(m!.x, 1e-6));
      expect(p.y, closeTo(m.y, 1e-6));
      expect(p.x, inInclusiveRange(0, 105));
      expect(p.y, inInclusiveRange(0, 68));
      expect(p.slot, isNotEmpty);
      expect(p.name, isNotEmpty);
      expect(p.vx.isFinite && p.vy.isFinite, isTrue);
      expect(p.intent, isNotEmpty);
    }

    final ball = session.debugBallMeters;
    expect(frame.ball.x, closeTo(ball['x']!, 1e-6));
    expect(frame.ball.y, closeTo(ball['y']!, 1e-6));
    expect(frame.ball.z, 0);
    expect(frame.ball.flightKind, RenderBallFlight.none);
    expect(frame.ball.actorId, isNull);
    expect(frame.ball.isShot, isFalse);
    expect(frame.ownerId, frame.ball.ownerId);
  });

  test(
    'advancing the match produces flights with height and ball velocity',
    () {
      final session = ContinuousMatchSession(
        data: data,
        state: newCareer(),
        fixture: fixture(),
      );
      final seenKinds = <RenderBallFlight>{};
      var maxZ = 0.0;
      var sawVz = false;
      var sawOwner = false;
      var sawPlayerVelocity = false;
      var sawBallVelocity = false;

      var guard = 0;
      while (session.phase != MatchPhase.finished && guard++ < 6000) {
        if (session.phase == MatchPhase.halfTime) {
          session.startSecondHalf();
          continue;
        }
        session.advance(0.1);
        final f = session.renderFrame();
        expect(f.ball.z.isFinite, isTrue);
        expect(f.ball.z, greaterThanOrEqualTo(0));
        expect(
          f.ball.vx.isFinite && f.ball.vy.isFinite && f.ball.vz.isFinite,
          isTrue,
        );
        for (final p in f.players) {
          expect(p.vx.isFinite && p.vy.isFinite, isTrue);
          if (p.vx.abs() + p.vy.abs() > 0.1) sawPlayerVelocity = true;
        }
        expect(f.ownerId, f.ball.ownerId);
        if (f.ownerId != null) {
          sawOwner = true;
        }
        if (f.ball.z > 0) sawBallVelocity = true;
        if (f.ball.flightKind.isFlight) {
          seenKinds.add(f.ball.flightKind);
          expect(
            f.ball.actorId,
            isNotNull,
            reason: 'flight ${f.ball.flightKind} must expose its actor',
          );
          if (f.ball.z > maxZ) maxZ = f.ball.z;
          if (f.ball.vz.abs() > 0.01) sawVz = true;
        } else {
          expect(f.ball.actorId, isNull);
          if (f.ball.state == RenderBallState.held ||
              f.ball.state == RenderBallState.dead) {
            expect(f.ball.z, 0);
          }
          expect(f.ball.z, greaterThanOrEqualTo(0));
        }
        if (f.ball.isShot) {
          expect(f.ball.flightKind.isShot, isTrue);
        }
        if (seenKinds.length >= 2 &&
            maxZ > 0.05 &&
            sawVz &&
            sawOwner &&
            sawPlayerVelocity) {
          break;
        }
      }

      expect(seenKinds, isNotEmpty);
      expect(
        seenKinds.any((k) => k.isPass),
        isTrue,
        reason: 'expected at least one pass/longPass flight, got $seenKinds',
      );
      expect(maxZ, greaterThan(0.05));
      expect(sawVz, isTrue);
      expect(sawOwner, isTrue);
      expect(sawPlayerVelocity, isTrue);
      expect(sawBallVelocity, isTrue);
    },
  );

  test(
    'replay chunks carry dense render tracks with deterministic interpolation',
    () {
      final session = ContinuousMatchSession(
        data: data,
        state: newCareer(),
        fixture: fixture(),
      );
      final captured = <double, MatchRenderFrame>{};
      for (var i = 0; i < 300; i++) {
        session.advance(0.1);
        if (i % 20 == 0) {
          captured[session.simTimeSeconds] = session.renderFrame();
        }
      }
      final frames = session.replayFrames;
      expect(frames.length, greaterThanOrEqualTo(5));

      var totalFloats = 0;
      for (final f in frames) {
        final track = f.renderTrack;
        expect(track, isNotNull, reason: 'chunk ${f.beat.index} has no track');
        expect(track!.sampleCount, greaterThanOrEqualTo(1));
        expect(track.roster, isNotEmpty);
        expect(track.endTime, greaterThanOrEqualTo(track.startTime));
        final mid = (track.startTime + track.endTime) / 2;
        final frame = track.frameAtSimTime(
          mid,
          homeClubId: session.homeClub.id,
          awayClubId: session.awayClub.id,
          phase: MatchPhase.firstHalf,
          homeScore: 0,
          awayScore: 0,
        );
        expect(frame, isNotNull);
        expect(frame!.players.length, inInclusiveRange(20, 22));
        expect(frame.ball.x.isFinite, isTrue);
        expect(frame.ball.y.isFinite, isTrue);
        expect(frame.ball.z.isFinite, isTrue);
        expect(frame.ball.flightKind, isA<RenderBallFlight>());
        totalFloats +=
            track.times.length +
            track.playerData.length +
            track.ballData.length;
      }
      expect(totalFloats, lessThan(300000));

      var checked = 0;
      for (final entry in captured.entries) {
        final t = entry.key;
        final live = entry.value;
        ReplayRenderTrack? track;
        ContinuousReplayFrame? chunk;
        for (final f in frames) {
          final tr = f.renderTrack;
          if (tr != null &&
              t >= tr.startTime - 1e-3 &&
              t <= tr.endTime + 1e-3) {
            track = tr;
            chunk = f;
            break;
          }
        }
        if (track == null || chunk == null) continue;
        final rep = track.frameAtSimTime(
          t,
          homeClubId: session.homeClub.id,
          awayClubId: session.awayClub.id,
          phase: chunk.phaseAfter,
          homeScore: 0,
          awayScore: 0,
        );
        expect(rep, isNotNull);
        expect(rep!.ball.x, closeTo(live.ball.x, 0.05));
        expect(rep.ball.y, closeTo(live.ball.y, 0.05));
        expect(rep.ball.z, closeTo(live.ball.z, 0.05));
        for (final lp in live.players) {
          RenderPlayer? rp;
          for (final candidate in rep.players) {
            if (candidate.playerId == lp.playerId) {
              rp = candidate;
              break;
            }
          }
          expect(rp, isNotNull, reason: 'missing ${lp.playerId} at $t');
          expect(rp!.x, closeTo(lp.x, 0.05));
          expect(rp.y, closeTo(lp.y, 0.05));
        }
        // Deterministic: asking for the same time again gives identical data.
        final again = track.frameAtSimTime(
          t,
          homeClubId: session.homeClub.id,
          awayClubId: session.awayClub.id,
          phase: chunk.phaseAfter,
          homeScore: 0,
          awayScore: 0,
        )!;
        expect(again.ball.x, rep.ball.x);
        expect(again.ball.z, rep.ball.z);
        expect(again.players.length, rep.players.length);
        checked++;
      }
      expect(checked, greaterThan(3));
    },
  );

  test('renderFrame is side-effect free and keeps determinism', () {
    final a = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );
    final b = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );

    for (var i = 0; i < 500; i++) {
      if (a.phase == MatchPhase.halfTime) {
        a.startSecondHalf();
        b.startSecondHalf();
        continue;
      }
      a.advance(0.1);
      b.advance(0.1);
      // A reads render frames twice per step; B never reads them.
      a.renderFrame();
      a.renderFrame();
      expect(a.simTimeSeconds, closeTo(b.simTimeSeconds, 1e-9));
    }

    final fa = a.renderFrame();
    final fb = b.renderFrame();
    expect(fa.simTime, closeTo(fb.simTime, 1e-9));
    expect(fa.homeScore, fb.homeScore);
    expect(fa.awayScore, fb.awayScore);
    expect(fa.possessionClubId, fb.possessionClubId);
    expect(fa.ownerId, fb.ownerId);
    expect(fa.ball.x, closeTo(fb.ball.x, 1e-9));
    expect(fa.ball.y, closeTo(fb.ball.y, 1e-9));
    expect(fa.ball.z, closeTo(fb.ball.z, 1e-9));
    expect(fa.ball.flightKind, fb.ball.flightKind);
    expect(fa.ball.actorId, fb.ball.actorId);
    expect(fa.players.length, fb.players.length);
    for (var i = 0; i < fa.players.length; i++) {
      final pa = fa.players[i];
      final pb = fb.players[i];
      expect(pa.playerId, pb.playerId);
      expect(pa.x, closeTo(pb.x, 1e-9));
      expect(pa.y, closeTo(pb.y, 1e-9));
      expect(pa.vx, closeTo(pb.vx, 1e-9));
      expect(pa.vy, closeTo(pb.vy, 1e-9));
      expect(pa.intent, pb.intent);
    }
    expect(a.allEvents.length, b.allEvents.length);
  });

  test('interpolated render frame is smooth, side-effect free and deterministic', () {
    final a = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );
    final b = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );
    final f0 = a.renderFrame();
    b.renderFrame();
    // Enable fixed-step render history before advancing.
    a.renderFrameInterpolated(0.0);
    b.renderFrameInterpolated(0.0);
    a.advance(0.05);
    b.advance(0.05);
    final f1 = a.renderFrame();
    final mid = a.renderFrameInterpolated(0.5);
    final end = a.renderFrameInterpolated(1.0);
    final start = a.renderFrameInterpolated(0.0);

    expect(a.renderAlpha, inInclusiveRange(0.0, 1.0));
    expect(mid.simTime, closeTo((f0.simTime + f1.simTime) / 2, 1e-9));
    expect(mid.players.length, f1.players.length);
    for (final p in mid.players) {
      final p0 = f0.players.firstWhere((q) => q.playerId == p.playerId);
      final p1 = f1.players.firstWhere((q) => q.playerId == p.playerId);
      final moved = (p1.x - p0.x).abs() + (p1.y - p0.y).abs();
      if (moved < 5.0) {
        expect(p.x, closeTo((p0.x + p1.x) / 2, 1e-6));
        expect(p.y, closeTo((p0.y + p1.y) / 2, 1e-6));
      }
    }
    expect(start.simTime, closeTo(f0.simTime, 1e-9));
    expect(end.simTime, closeTo(f1.simTime, 1e-9));
    final bMid = b.renderFrameInterpolated(0.5);
    expect(bMid.simTime, closeTo(mid.simTime, 1e-9));
    expect(bMid.ball.x, closeTo(mid.ball.x, 1e-9));
    expect(a.simTimeSeconds, closeTo(b.simTimeSeconds, 1e-9));
  });

  test('render frame exposes actions, hints and replay energy', () {
    final session = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );
    final seenActions = <String>{};
    var sawDanger = false;
    var sawSetPiece = false;
    var sawOffsideHint = false;
    var sawEnergyBelowFull = false;
    for (var i = 0; i < 2400; i++) {
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        continue;
      }
      if (session.phase == MatchPhase.finished) break;
      session.advance(0.1);
      final f = session.renderFrame();
      expect(f.dangerLevel, inInclusiveRange(0.0, 1.0));
      expect(f.homeAttackDirection, anyOf(1.0, -1.0));
      expect(f.ballInPlay, isA<bool>());
      if (f.dangerLevel > 0.4) sawDanger = true;
      if (f.setPieceType.isNotEmpty) sawSetPiece = true;
      if (f.offsideFlag) sawOffsideHint = true;
      for (final p in f.players) {
        if (p.action.isNotEmpty) {
          seenActions.add(p.action);
          expect(p.actionProgress, inInclusiveRange(0.0, 1.0));
        }
        if (p.energy < 95.0) sawEnergyBelowFull = true;
      }
      for (final p in f.inactivePlayers) {
        expect(p.sentOff || p.injured, isTrue);
      }
    }
    expect(seenActions, containsAll(<String>['pass', 'shot']));
    expect(seenActions.any((a) => a == 'tackle' || a == 'save' || a == 'clear'), isTrue);
    expect(sawDanger, isTrue);
    expect(sawEnergyBelowFull, isTrue);
    expect(sawSetPiece || sawOffsideHint || seenActions.isNotEmpty, isTrue);

    final track = session.replayFrames
        .map((f) => f.renderTrack)
        .whereType<ReplayRenderTrack>()
        .lastWhere((t) => t.sampleCount > 2);
    final frame = track.frameAtSimTime(
      (track.startTime + track.endTime) / 2,
      homeClubId: session.homeClub.id,
      awayClubId: session.awayClub.id,
      phase: MatchPhase.firstHalf,
      homeScore: 0,
      awayScore: 0,
    )!;
    expect(frame.players, isNotEmpty);
    expect(frame.players.any((p) => p.energy < 100.0), isTrue);
    expect(track.playerData.length, greaterThan(0));
  });

  test('replay track decodes actions, hints, inactive players and penalties', () {
    const roster = <RenderPlayerInfo>[
      RenderPlayerInfo(
        playerId: 'h1',
        name: 'Home One',
        shortName: 'H1',
        squadNumber: 9,
        slot: 'ST',
        teamId: 'home',
        isHome: true,
        isUser: true,
      ),
      RenderPlayerInfo(
        playerId: 'a1',
        name: 'Away One',
        shortName: 'A1',
        squadNumber: 1,
        slot: 'GK',
        teamId: 'away',
        isHome: false,
        isUser: false,
      ),
    ];
    final playerData = Float32List(
      roster.length * ReplayRenderTrack.playerStride,
    );
    const p0 = 0;
    playerData[p0] = 10.0;
    playerData[p0 + 1] = 20.0;
    playerData[p0 + 2] = 1.5;
    playerData[p0 + 3] = -0.5;
    playerData[p0 + 4] = 1.0;
    playerData[p0 + 5] = 1.0;
    playerData[p0 + 6] = renderIntentCode('shoot').toDouble();
    playerData[p0 + 7] = 80.0;
    playerData[p0 + 8] = renderActionCode('shot').toDouble();
    playerData[p0 + 9] = 0.5;
    playerData[p0 + 10] = 1.0;
    playerData[p0 + 11] = 0.0;
    const p1 = ReplayRenderTrack.playerStride;
    playerData[p1] = 5.0;
    playerData[p1 + 1] = 6.0;
    playerData[p1 + 4] = 0.0;
    playerData[p1 + 6] = renderIntentCode('shape').toDouble();
    playerData[p1 + 7] = 50.0;
    playerData[p1 + 10] = -1.0;
    playerData[p1 + 11] = 1.0;

    final ballData = Float32List(ReplayRenderTrack.ballStride);
    ballData[0] = 50.0;
    ballData[1] = 30.0;
    ballData[2] = 1.2;
    ballData[3] = 12.0;
    ballData[4] = 0.5;
    ballData[5] = -1.0;
    ballData[6] = RenderBallFlight.shot.index.toDouble();
    ballData[7] = 0.0;
    ballData[8] = -1.0;
    ballData[9] = 0.0;
    final metaData = Float32List(ReplayRenderTrack.metaStride);
    metaData[0] = 0.7;
    metaData[1] = 0.0;
    metaData[2] = renderSetPieceCode('penalty').toDouble();
    metaData[3] = 1.0;
    metaData[4] = -1.0;
    final penaltyData = Float32List(ReplayRenderTrack.penaltyStride);
    penaltyData[0] = renderPenaltyPhaseCode('kick').toDouble();
    penaltyData[1] = 0.4;
    penaltyData[2] = 90.0;
    penaltyData[3] = 34.0;
    penaltyData[4] = 105.0;
    penaltyData[5] = 33.0;
    penaltyData[6] = 1.0;
    penaltyData[7] = 0.0;
    penaltyData[8] = 1.0;
    penaltyData[9] = -1.0;
    penaltyData[10] = 0.0;

    final track = ReplayRenderTrack(
      roster: roster,
      times: Float32List.fromList([3.0]),
      playerData: playerData,
      ballData: ballData,
      metaData: metaData,
      penaltyData: penaltyData,
      sampleCount: 1,
    );
    final frame = track.frameAtSimTime(
      3.0,
      homeClubId: 'home',
      awayClubId: 'away',
      phase: MatchPhase.firstHalf,
      homeScore: 2,
      awayScore: 1,
    )!;
    expect(frame.players, hasLength(1));
    final active = frame.players.single;
    expect(active.playerId, 'h1');
    expect(active.action, 'shot');
    expect(active.actionProgress, closeTo(0.5, 1e-6));
    expect(active.actionTargetId, 'a1');
    expect(active.yellowCards, 1);
    expect(active.energy, closeTo(80.0, 1e-6));
    expect(active.intent, 'shoot');
    expect(frame.inactivePlayers, hasLength(1));
    final inactive = frame.inactivePlayers.single;
    expect(inactive.playerId, 'a1');
    expect(inactive.sentOff, isTrue);
    expect(inactive.injured, isFalse);
    expect(frame.dangerLevel, closeTo(0.7, 1e-6));
    expect(frame.ballInPlay, isFalse);
    expect(frame.setPieceType, 'penalty');
    expect(frame.offsideFlag, isTrue);
    expect(frame.homeAttackDirection, -1.0);
    expect(frame.ball.flightKind, RenderBallFlight.shot);
    expect(frame.ball.actorId, 'h1');
    expect(frame.ball.ownerId, 'h1');
    expect(frame.penalty, isNotNull);
    expect(frame.penalty!.phase, 'kick');
    expect(frame.penalty!.progress, closeTo(0.4, 1e-6));
    expect(frame.penalty!.takerId, 'h1');
    expect(frame.penalty!.keeperId, 'a1');
    expect(frame.penalty!.victimId, isNull);
    expect(frame.penalty!.isShootout, isFalse);
    // Old track without contactData remains readable (format version 1).
    expect(active.actionContactFraction, 0.0);
    expect(track.version, 1);
  });

  test('replay contact timeline and off-balance flag survive encoding', () {
    const roster = <RenderPlayerInfo>[
      RenderPlayerInfo(
        playerId: 'h1',
        name: 'Home One',
        shortName: 'H1',
        squadNumber: 9,
        slot: 'ST',
        teamId: 'home',
        isHome: true,
        isUser: true,
      ),
    ];
    final playerData = Float32List(ReplayRenderTrack.playerStride);
    playerData[0] = 10.0;
    playerData[1] = 20.0;
    playerData[4] = 1.0;
    playerData[6] = renderIntentCode('shape').toDouble();
    playerData[7] = 90.0;
    playerData[8] = renderActionCode('pass').toDouble();
    playerData[9] = 0.5;
    playerData[10] = -1.0;
    playerData[11] = 4.0; // bit 2: offBalance
    final ballData = Float32List(ReplayRenderTrack.ballStride);
    final track = ReplayRenderTrack(
      roster: roster,
      times: Float32List.fromList([1.0]),
      playerData: playerData,
      ballData: ballData,
      sampleCount: 1,
      contactData: Float32List.fromList([0.42]),
      version: ReplayRenderTrack.currentVersion,
    );
    final frame = track.frameAtSimTime(
      1.0,
      homeClubId: 'home',
      awayClubId: 'away',
      phase: MatchPhase.firstHalf,
      homeScore: 0,
      awayScore: 0,
    )!;
    final p = frame.players.single;
    expect(p.action, 'pass');
    expect(p.actionContactFraction, closeTo(0.42, 1e-6));
    expect(p.offBalance, isTrue);
    expect(track.version, ReplayRenderTrack.currentVersion);
  });

  test('match replay tracks persist contact fraction for actions', () {
    final session = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );
    var found = false;
    for (var i = 0; i < 700 && !found; i++) {
      session.advance(0.05);
      for (final chunk in session.replayFrames) {
        final track = chunk.renderTrack;
        if (track == null || track.contactData == null) continue;
        final frame = session.renderFrame();
        if (frame.players.any((p) => p.action.isNotEmpty)) {
          expect(
            track.contactData!
                .any((v) => v > 0.0 && v <= 1.0),
            isTrue,
          );
          found = true;
          break;
        }
      }
    }
    expect(found, isTrue);
  });
}
