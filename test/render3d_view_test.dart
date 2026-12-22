import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/match_view_settings_controller.dart';
import 'package:footballmanager/features/match/match_flow_controller.dart';
import 'package:footballmanager/features/match/render3d/match_camera.dart';
import 'package:footballmanager/features/match/render3d/pitch3d_painter.dart';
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
    careerSeed: 3,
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

  testWidgets('Pitch3DView renders live controller with engine render frames', (
    tester,
  ) async {
    final controller = MatchFlowController(
      data: data,
      career: _newCareer(data),
      fixture: _nextFixture(data),
      forceContinuous: true,
    );
    addTearDown(controller.dispose);

    final initial = controller.renderFrame;
    expect(initial, isNotNull);
    expect(initial!.players, hasLength(22));
    expect(initial.ball.x, inInclusiveRange(0, 105));
    expect(initial.ball.y, inInclusiveRange(0, 68));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            height: 360,
            child: Pitch3DView(
              controller: controller,
              homeClub: controller.session.homeClub,
              awayClub: controller.session.awayClub,
              showZones: true,
            ),
          ),
        ),
      ),
    );

    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 32));
    }
    expect(tester.takeException(), isNull);

    final later = controller.renderFrame!;
    expect(later.simTime, greaterThan(initial.simTime));
    expect(later.players, hasLength(22));
    final moved = later.players.any((p) {
      for (final q in initial.players) {
        if (q.playerId == p.playerId) {
          return (q.x - p.x).abs() + (q.y - p.y).abs() > 0.001;
        }
      }
      return false;
    });
    expect(moved, isTrue);

    // Tap the centre of the pitch: must not throw and must not break rendering.
    await tester.tapAt(const Offset(300, 180));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
  });

  testWidgets('controller exposes interpolated frames and lightweight replay access', (
    tester,
  ) async {
    final controller = MatchFlowController(
      data: data,
      career: _newCareer(data),
      fixture: _nextFixture(data),
      forceContinuous: true,
    );
    addTearDown(controller.dispose);
    for (var i = 0; i < 240; i++) {
      await tester.pump(const Duration(milliseconds: 32));
    }
    expect(controller.renderAlpha, inInclusiveRange(0.0, 1.0));
    final frame = controller.renderFrameAt(controller.renderAlpha);
    expect(frame, isNotNull);
    expect(frame!.players, hasLength(22));
    expect(frame.dangerLevel, inInclusiveRange(0.0, 1.0));
    expect(frame.ballInPlay, isA<bool>());
    expect(controller.replayFrameCount, greaterThanOrEqualTo(1));
    expect(controller.replayFrameAt(0), isNotNull);
    expect(controller.recentReplayFrames(1), hasLength(1));
    expect(controller.recentReplayFrames(0), isEmpty);
    // Pause/resume must not throw and must freeze scene time.
    controller.togglePause();
    await tester.pump(const Duration(milliseconds: 32));
    expect(controller.isPaused, isTrue);
    controller.togglePause();
    await tester.pump(const Duration(milliseconds: 32));
    expect(controller.isPaused, isFalse);
  });

  testWidgets('Pitch3DView renders action poses, hints and all camera modes', (
    tester,
  ) async {
    final controller = MatchFlowController(
      data: data,
      career: _newCareer(data),
      fixture: _nextFixture(data),
      forceContinuous: true,
    );
    addTearDown(controller.dispose);
    controller.setSpeed(4.0);
    for (final mode in [
      Pitch3DCameraMode.auto,
      Pitch3DCameraMode.follow,
      Pitch3DCameraMode.wide,
      Pitch3DCameraMode.behindGoal,
      Pitch3DCameraMode.tactical,
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 700,
              height: 400,
              child: Pitch3DView(
                controller: controller,
                homeClub: controller.session.homeClub,
                awayClub: controller.session.awayClub,
                cameraMode: mode,
                showTactical: true,
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 32));
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Pitch3DView zoom buttons and pinch change camera zoom and persist', (
    tester,
  ) async {
    await MatchViewSettingsController.instance.setZoom(1.0);
    addTearDown(() => MatchViewSettingsController.instance.setZoom(1.0));
    final controller = MatchFlowController(
      data: data,
      career: _newCareer(data),
      fixture: _nextFixture(data),
      forceContinuous: true,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 700,
            height: 400,
            child: Pitch3DView(
              controller: controller,
              homeClub: controller.session.homeClub,
              awayClub: controller.session.awayClub,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 32));
    }
    Pitch3DPainter painter() {
      final paints = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(Pitch3DView),
              matching: find.byType(CustomPaint),
            ),
          )
          .where((w) => w.painter is Pitch3DPainter);
      return paints.first.painter! as Pitch3DPainter;
    }

    expect(painter().camera.zoom, closeTo(1.0, 0.02));
    await tester.tap(find.byKey(const ValueKey('pitch-zoom-in')));
    await tester.pump(const Duration(milliseconds: 32));
    expect(painter().camera.zoom, greaterThan(1.1));
    expect(MatchViewSettingsController.instance.zoom, greaterThan(1.0));

    await tester.tap(find.byKey(const ValueKey('pitch-zoom-reset')));
    await tester.pump(const Duration(milliseconds: 32));
    expect(painter().camera.zoom, closeTo(1.0, 0.02));
    expect(MatchViewSettingsController.instance.zoom, 1.0);

    // Two-finger spread zooms in; a single tap still works for player select.
    final center = tester.getCenter(find.byType(Pitch3DView));
    final g1 = await tester.startGesture(center - const Offset(30, 0), pointer: 1);
    final g2 = await tester.startGesture(center + const Offset(30, 0), pointer: 2);
    await tester.pump();
    await g1.moveTo(center - const Offset(90, 0));
    await g2.moveTo(center + const Offset(90, 0));
    await tester.pump(const Duration(milliseconds: 32));
    await g1.up();
    await g2.up();
    await tester.pump(const Duration(milliseconds: 32));
    expect(painter().camera.zoom, greaterThan(1.2));
    await tester.tapAt(const Offset(350, 200));
    await tester.pump(const Duration(milliseconds: 32));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pitch3DView renders zoomed phone framing without exceptions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 220);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = MatchFlowController(
      data: data,
      career: _newCareer(data),
      fixture: _nextFixture(data),
      forceContinuous: true,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 220,
            child: Pitch3DView(
              controller: controller,
              homeClub: controller.session.homeClub,
              awayClub: controller.session.awayClub,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 32));
    }
    expect(tester.takeException(), isNull);
    expect(controller.renderFrame!.players, hasLength(22));
  });
}
