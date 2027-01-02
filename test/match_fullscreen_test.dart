import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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
    final controller = MatchFlowController(
      data: data,
      career: _newCareer(data),
      fixture: _nextFixture(data),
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

  testWidgets('match is always fullscreen 2.5D with speed and skip-half controls', (
    tester,
  ) async {
    final controller = await pumpMatch(tester);

    expect(find.byKey(const ValueKey('match-fullscreen')), findsOneWidget);
    expect(find.byKey(const ValueKey('pitch-fullscreen-button')), findsNothing);
    expect(find.byKey(const ValueKey('pitch-3d-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('match-exit-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('transport-skip-match')), findsOneWidget);
    expect(find.byKey(const ValueKey('skip-half-button')), findsOneWidget);
    expect(find.text('0.5×'), findsOneWidget);
    expect(find.text('2×'), findsOneWidget);
    expect(find.byType(Pitch3DView), findsOneWidget);
    final pitch = tester.widget<Pitch3DView>(find.byType(Pitch3DView));
    expect(pitch.minimal, isTrue);

    // Speed controls work in fullscreen.
    final speed2 = find.text('2×');
    await tester.ensureVisible(speed2);
    await tester.pumpAndSettle();
    await tester.tap(speed2);
    await tester.pump();
    expect(controller.speed, 2.0);
    final speed1 = find.text('1×');
    await tester.ensureVisible(speed1);
    await tester.pumpAndSettle();
    await tester.tap(speed1);
    await tester.pump();
    expect(controller.speed, 1.0);

    // Pause / resume via HUD.
    final pauseButton = find.byKey(const ValueKey('transport-pause'));
    await tester.ensureVisible(pauseButton);
    await tester.pumpAndSettle();
    await tester.tap(pauseButton);
    await tester.pump();
    expect(controller.isPaused, isTrue);
    await tester.tap(pauseButton);
    await tester.pump();
    expect(controller.isPaused, isFalse);

    // Skip half opens the half-time modal.
    await tester.tap(find.byKey(const ValueKey('skip-half-button')));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('match-halftime-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('start-second-half')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('start-second-half')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('match-halftime-dialog')), findsNothing);
    expect(find.byKey(const ValueKey('match-fullscreen')), findsOneWidget);
  });

  testWidgets('assistant indicator opens assistant modal and resets unread', (
    tester,
  ) async {
    final controller = await pumpMatch(tester);
    expect(find.byKey(const ValueKey('match-fullscreen-assistant')), findsNothing);

    controller.manualAssistantReview();
    await tester.pump();
    expect(controller.assistantUnreadCount, greaterThan(0));
    final indicator = find.byKey(const ValueKey('match-fullscreen-assistant'));
    expect(indicator, findsOneWidget);
    expect(
      find.descendant(
        of: indicator,
        matching: find.text('${controller.assistantUnreadCount}'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('match-fullscreen-assistant')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('match-panel-dialog')), findsOneWidget);
    expect(controller.assistantUnreadCount, 0);
    expect(find.byKey(const ValueKey('assistant-manual-review')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('match-panel-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('match-panel-dialog')), findsNothing);
    expect(find.byKey(const ValueKey('match-fullscreen')), findsOneWidget);
  });

  testWidgets('full time opens the match result dialog directly', (tester) async {
    final controller = await pumpMatch(tester);

    unawaited(controller.skipToEnd());
    for (var i = 0; i < 500 && controller.phase != MatchPhase.finished; i++) {
      await tester.pump(const Duration(milliseconds: 5));
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('report-score')), findsOneWidget);
    expect(find.byKey(const ValueKey('live-continue')), findsOneWidget);
    expect(find.byKey(const ValueKey('fulltime-replay')), findsOneWidget);
    expect(find.byKey(const ValueKey('save-plan-toggle')), findsOneWidget);
    // Old full-time side panel is gone: no separate «Разбор матча» button panel.
    expect(find.byKey(const ValueKey('fulltime-review')), findsNothing);
  });

  testWidgets('closing full-time report returns match result to caller', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = _newCareer(data);
    final fixture = _nextFixture(data);
    LiveMatchResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showLiveMatchScreen(
                    context,
                    data: data,
                    career: state,
                    fixture: fixture,
                  );
                },
                child: const Text('open-live'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open-live'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('transport-skip-match')));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-score')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('live-continue')));
    for (var i = 0; i < 20 && result == null; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-score')), findsNothing);
    expect(find.byType(LiveMatchScreen), findsNothing);
    expect(result, isNotNull);
    expect(result!.reportShown, isTrue);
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

    final replayButton = find.byKey(const ValueKey('pitch-mini-replay-button'));
    await tester.ensureVisible(replayButton);
    await tester.pump();
    await tester.tap(replayButton);
    await tester.pump();
    expect(find.byKey(const ValueKey('pitch-mini-replay')), findsOneWidget);
    expect(find.byKey(const ValueKey('pitch-mini-replay-close')), findsOneWidget);
    expect(controller.isPaused, isTrue);
    expect(find.byKey(const ValueKey('pitch-mini-replay-button')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('pitch-mini-replay-close')));
    await tester.pump();
    expect(find.byKey(const ValueKey('pitch-mini-replay')), findsNothing);
    expect(find.byKey(const ValueKey('pitch-mini-replay-button')), findsOneWidget);
    expect(controller.isPaused, isFalse);
  });

  testWidgets('fullscreen renders 2.5D pitch without 2D toggle', (tester) async {
    await pumpMatch(tester);
    expect(find.byKey(const ValueKey('match-fullscreen')), findsOneWidget);
    expect(find.byType(Pitch3DView), findsOneWidget);
    expect(find.byKey(const ValueKey('pitch-3d-toggle')), findsNothing);
  });
}
