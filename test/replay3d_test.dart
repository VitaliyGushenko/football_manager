import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/match_view_settings_controller.dart';
import 'package:footballmanager/features/match/match_replay.dart';
import 'package:footballmanager/features/match/match_replay_screen.dart';
import 'package:footballmanager/features/match/render3d/match_camera.dart';
import 'package:footballmanager/features/match/render3d/pitch3d_view.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _readJson(String path) => (jsonDecode(
  File('${Directory.current.path}/$path').readAsStringSync(),
) as Map).cast<String, dynamic>();

GameData _loadData() {
  final manifest = _readJson('assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach(
    (key, value) => playersFiles[key.toString()] = _readJson(value.toString()),
  );
  (files['fixtures'] as Map).forEach(
    (key, value) => fixturesFiles[key.toString()] = _readJson(value.toString()),
  );
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson('assets/data/leagues.json'),
    clubsJson: _readJson('assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: files['freeAgents'] == null
        ? null
        : _readJson(files['freeAgents'] as String),
  );
}

CareerState _newCareer(GameData data) {
  final state = CareerState.create(
    data: data,
    clubId: 'club:eng_arsenal',
    coachName: 'Test Coach',
    coachNationality: 'ENG',
    coachAge: 35,
    careerSeed: 7,
  );
  state.formation = '4-3-3';
  return state;
}

Fixture _nextFixture(GameData data) => data
    .fixturesOfClub('club:eng_arsenal')
    .firstWhere((f) => f.leagueId == 'league:eng_premier');

void main() {
  late GameData data;

  setUpAll(() {
    data = _loadData();
  });

  ContinuousMatchSession buildSession() {
    final session = ContinuousMatchSession(
      data: data,
      state: _newCareer(data),
      fixture: _nextFixture(data),
    );
    for (var i = 0; i < 120; i++) {
      session.advance(0.1);
    }
    return session;
  }

  List<MatchReplayFrame> framesOf(ContinuousMatchSession session) => [
    for (final f in session.replayFrames)
      MatchReplayFrame(
        beat: f.beat,
        snapshotBefore: f.snapshotBefore,
        phaseAfter: f.phaseAfter,
        renderTrack: f.renderTrack,
      ),
  ];

  test('replay controller exposes interpolated 3D frames and seek is deterministic', () {
    final session = buildSession();
    final frames = framesOf(session);
    expect(frames, isNotEmpty);
    expect(frames.every((f) => f.renderTrack != null), isTrue);

    final controller = MatchReplayController(
      frames: frames,
      userClub: session.userClub,
      firstHalfEnd: 45 * 60 + session.firstHalfStoppageSeconds,
      homeClubId: session.homeClub.id,
      awayClubId: session.awayClub.id,
    );
    addTearDown(controller.dispose);

    final first = controller.renderFrame;
    expect(first, isNotNull);
    expect(first!.players.length, inInclusiveRange(20, 22));
    expect(first.ball.x.isFinite && first.ball.y.isFinite, isTrue);

    controller.seekProgress(0.5);
    final mid = controller.renderFrame!;
    expect(mid.players.length, first.players.length);
    final moved =
        (mid.ball.x - first.ball.x).abs() + (mid.ball.y - first.ball.y).abs();
    final playerMoved = mid.players.any((p) {
      for (final q in first.players) {
        if (q.playerId == p.playerId) {
          return (q.x - p.x).abs() + (q.y - p.y).abs() > 1e-4;
        }
      }
      return false;
    });
    expect(moved > 1e-4 || playerMoved, isTrue);

    // Seeking away and back yields exactly the same frame.
    controller.seekProgress(0.9);
    controller.renderFrame;
    controller.seekProgress(0.0);
    final back = controller.renderFrame!;
    expect(back.ball.x, first.ball.x);
    expect(back.ball.y, first.ball.y);
    expect(back.ball.z, first.ball.z);
    expect(back.players.length, first.players.length);
    for (var i = 0; i < first.players.length; i++) {
      expect(back.players[i].playerId, first.players[i].playerId);
      expect(back.players[i].x, first.players[i].x);
      expect(back.players[i].y, first.players[i].y);
    }

    // Frame stepping works and updates the render frame source.
    controller.stepFrame(1);
    expect(controller.frameIndex, 1);
    expect(controller.renderFrame, isNotNull);
    expect(controller.renderFrame!.players.length, inInclusiveRange(20, 22));
  });

  testWidgets('Pitch3DView renders a replay controller', (tester) async {
    final session = buildSession();
    final controller = MatchReplayController(
      frames: framesOf(session),
      userClub: session.userClub,
      firstHalfEnd: 45 * 60 + session.firstHalfStoppageSeconds,
      homeClubId: session.homeClub.id,
      awayClubId: session.awayClub.id,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            height: 360,
            child: Pitch3DView(
              controller: controller,
              homeClub: session.homeClub,
              awayClub: session.awayClub,
              cameraMode: Pitch3DCameraMode.auto,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 32));
    expect(tester.takeException(), isNull);
    controller.seekProgress(0.4);
    await tester.pump(const Duration(milliseconds: 32));
    expect(tester.takeException(), isNull);
  });

  testWidgets('MatchReplayScreen supports 3D replay toggle when tracks exist', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // Fire-and-forget: the state flips synchronously, persistence is async.
    MatchViewSettingsController.instance.setUse3D(true);
    addTearDown(() {
      MatchViewSettingsController.instance.setUse3D(true);
    });

    final session = buildSession();
    final frames = framesOf(session);
    await tester.pumpWidget(
      MaterialApp(
        home: MatchReplayScreen(
          frames: frames,
          homeClub: session.homeClub,
          awayClub: session.awayClub,
          userClub: session.userClub,
          firstHalfEnd: 45 * 60 + session.firstHalfStoppageSeconds,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 32));
    expect(tester.takeException(), isNull);
    final toggle = find.byKey(const ValueKey('replay-3d-toggle'));
    expect(toggle, findsOneWidget);
    // Setting is on, so replay opens in 3D and shows the switch back to 2D.
    expect(find.text('2D'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pump(const Duration(milliseconds: 32));
    expect(find.text('3D'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('replay-play-pause')));
    await tester.pump(const Duration(milliseconds: 64));
    expect(tester.takeException(), isNull);
  });
}
