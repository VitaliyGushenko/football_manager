import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/match_view_settings_controller.dart';
import 'package:footballmanager/features/match/live_match_screen.dart';
import 'package:footballmanager/features/match/match_flow_controller.dart';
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

  Future<MatchFlowController> pumpMatch(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    MatchViewSettingsController.instance.setUse3D(true);
    addTearDown(() => MatchViewSettingsController.instance.setUse3D(true));

    final controller = MatchFlowController(
      data: data,
      career: _newCareer(data),
      fixture: _nextFixture(data),
      forceContinuous: true,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchScreen(
          data: data,
          career: controller.career,
          fixture: controller.fixture,
          controller: controller,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
    return controller;
  }

  testWidgets('fullscreen hides HUD and returns via button, Back and Esc', (
    tester,
  ) async {
    final controller = await pumpMatch(tester);

    expect(find.byKey(const ValueKey('pitch-fullscreen-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('transport-skip-match')), findsOneWidget);
    expect(find.byKey(const ValueKey('pitch-3d-toggle')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pitch-fullscreen-button')));
    await tester.pump();

    expect(find.byKey(const ValueKey('match-fullscreen')), findsOneWidget);
    expect(find.byKey(const ValueKey('match-fullscreen-exit')), findsOneWidget);
    expect(find.byKey(const ValueKey('pitch-fullscreen-button')), findsNothing);
    expect(find.byKey(const ValueKey('pitch-3d-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('transport-skip-match')), findsNothing);
    final pitch = tester.widget<Pitch3DView>(find.byType(Pitch3DView));
    expect(pitch.minimal, isTrue);
    expect(controller.isPaused, isFalse);

    // Exit via the collapse button.
    await tester.tap(find.byKey(const ValueKey('match-fullscreen-exit')));
    await tester.pump();
    expect(find.byKey(const ValueKey('match-fullscreen')), findsNothing);
    expect(find.byKey(const ValueKey('transport-skip-match')), findsOneWidget);
    expect(controller.isPaused, isFalse);

    // Enter again and exit via system Back.
    await tester.tap(find.byKey(const ValueKey('pitch-fullscreen-button')));
    await tester.pump();
    expect(find.byKey(const ValueKey('match-fullscreen')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const ValueKey('match-fullscreen')), findsNothing);
    expect(find.byKey(const ValueKey('transport-skip-match')), findsOneWidget);
    expect(controller.isPaused, isFalse);

    // Enter again and exit via Escape.
    await tester.tap(find.byKey(const ValueKey('pitch-fullscreen-button')));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const ValueKey('match-fullscreen')), findsNothing);
    expect(controller.isPaused, isFalse);
  });

  testWidgets('fullscreen assistant indicator opens assistant tab and resets unread', (
    tester,
  ) async {
    final controller = await pumpMatch(tester);

    await tester.tap(find.byKey(const ValueKey('pitch-fullscreen-button')));
    await tester.pump();
    expect(find.byKey(const ValueKey('match-fullscreen-assistant')), findsNothing);

    controller.manualAssistantReview();
    await tester.pump();
    expect(controller.assistantUnreadCount, greaterThan(0));
    expect(find.byKey(const ValueKey('match-fullscreen-assistant')), findsOneWidget);
    expect(find.text('${controller.assistantUnreadCount}'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('match-fullscreen-assistant')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('match-fullscreen')), findsNothing);
    expect(controller.assistantUnreadCount, 0);
    expect(find.byKey(const ValueKey('assistant-manual-review')), findsOneWidget);
  });

  testWidgets('fullscreen auto-exits at full time', (tester) async {
    final controller = await pumpMatch(tester);

    await tester.tap(find.byKey(const ValueKey('pitch-fullscreen-button')));
    await tester.pump();
    expect(find.byKey(const ValueKey('match-fullscreen')), findsOneWidget);

    unawaited(controller.skipToEnd());
    for (var i = 0; i < 500 && controller.phase != MatchPhase.finished; i++) {
      await tester.pump(const Duration(milliseconds: 5));
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('match-fullscreen')), findsNothing);
    expect(find.byKey(const ValueKey('live-continue')), findsOneWidget);
  });

  testWidgets('mini replay overlays the pitch, pauses live match and closes', (
    tester,
  ) async {
    final controller = await pumpMatch(tester);
    // Let continuous match record at least one replay chunk (~3 sim seconds).
    for (var i = 0; i < 400 && controller.replayFrames.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 32));
    }
    expect(
      controller.replayFrames,
      isNotEmpty,
      reason: 'simTime=${controller.renderFrame?.simTime}',
    );

    await tester.tap(find.byKey(const ValueKey('pitch-mini-replay-button')));
    await tester.pump();
    expect(find.byKey(const ValueKey('pitch-mini-replay')), findsOneWidget);
    expect(find.byKey(const ValueKey('pitch-mini-replay-close')), findsOneWidget);
    expect(controller.isPaused, isTrue);
    expect(find.byKey(const ValueKey('pitch-fullscreen-button')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('pitch-mini-replay-close')));
    await tester.pump();
    expect(find.byKey(const ValueKey('pitch-mini-replay')), findsNothing);
    expect(find.byKey(const ValueKey('pitch-fullscreen-button')), findsOneWidget);
    expect(controller.isPaused, isFalse);
  });

  testWidgets('2D fullscreen hides possession label and legend', (tester) async {
    final controller = await pumpMatch(tester);
    await tester.tap(find.byKey(const ValueKey('pitch-3d-toggle')));
    await tester.pump();
    expect(find.byKey(const ValueKey('pitch-legend-button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pitch-fullscreen-button')));
    await tester.pump();
    expect(find.byKey(const ValueKey('match-fullscreen')), findsOneWidget);
    expect(find.byKey(const ValueKey('pitch-legend-button')), findsNothing);
    expect(controller.isPaused, isFalse);
  });
}
