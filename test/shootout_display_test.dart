import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/hub/hub_screen.dart';
import 'package:footballmanager/features/match/live_match_screen.dart';
import 'package:footballmanager/features/match/match_flow_controller.dart';
import 'package:footballmanager/features/match/match_report_dialog.dart';
import 'package:footballmanager/features/world/match_centre_dialog.dart';
import 'package:footballmanager/features/world/player_screen.dart';
import 'package:footballmanager/features/world/world_widgets.dart';
import 'package:footballmanager/services/save/save_repository.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _readJson(String path) {
  final file = File('${Directory.current.path}/$path');
  return (jsonDecode(file.readAsStringSync()) as Map).cast<String, dynamic>();
}

GameData _loadDatasetFromFiles() {
  final manifest = _readJson('assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((key, value) {
    playersFiles[key.toString()] = _readJson(value.toString());
  });
  (files['fixtures'] as Map).forEach((key, value) {
    fixturesFiles[key.toString()] = _readJson(value.toString());
  });
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson('assets/data/leagues.json'),
    clubsJson: _readJson('assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson:
        files['freeAgents'] == null ? null : _readJson(files['freeAgents'] as String),
  );
}

const _arsenalId = 'club:eng_arsenal';
const _shootoutFixtureId = 'fixture:cup_eng_fa_202526_r1_002';

void _setLandscape(WidgetTester tester, {Size size = const Size(1400, 800)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

CareerState _newCareer(GameData data, {int seed = 1}) {
  final state = CareerState.create(
    data: data,
    clubId: _arsenalId,
    coachName: 'Тестовый тренер',
    coachNationality: 'Россия',
    coachAge: 40,
    careerSeed: seed,
  );
  for (final message in state.inbox) {
    message.isRead = true;
  }
  return state;
}

({GameData data, CareerState state, Fixture fixture, MatchReport report, String playerId})
    _shootoutMatch() {
  final data = _loadDatasetFromFiles().cloneForCareer();
  final state = _newCareer(data);
  final fixture = state.fixtures.firstWhere((f) => f.leagueId == 'cup:eng_fa');
  final baseReport = MatchEngine.simulate(
    data: data,
    state: state,
    fixture: fixture,
    detailed: true,
  );
  final report = MatchReport(
    fixtureId: baseReport.fixtureId,
    homeClubId: baseReport.homeClubId,
    awayClubId: baseReport.awayClubId,
    homeClubName: baseReport.homeClubName,
    awayClubName: baseReport.awayClubName,
    homeScore: 1,
    awayScore: 1,
    events: baseReport.events,
    stats: baseReport.stats,
    ratings: baseReport.ratings,
    homeLineup: baseReport.homeLineup,
    awayLineup: baseReport.awayLineup,
    motmPlayerId: baseReport.motmPlayerId,
    motmPlayerName: baseReport.motmPlayerName,
    detailed: baseReport.detailed,
    review: baseReport.review,
    expectation: baseReport.expectation,
    shootoutHome: 4,
    shootoutAway: 3,
    attendance: baseReport.attendance,
  );
  state.results[fixture.id] = const FixtureResult(
    homeScore: 1,
    awayScore: 1,
    shootoutHome: 4,
    shootoutAway: 3,
  );
  PlayerStatsEngine.applyMatch(data, state, report, fixture: fixture);
  final playerId = report.homeLineup.isNotEmpty
      ? report.homeLineup.first
      : data.playersOfClub(fixture.homeClubId).first.id;
  return (
    data: data,
    state: state,
    fixture: fixture,
    report: report,
    playerId: playerId,
  );
}

({CareerState state, Fixture fixture, MatchFlowController controller, MatchReport report})
    _findLiveShootout(GameData data) {
  final probe = _newCareer(data);
  final template = probe.fixtures.firstWhere((f) => f.id == _shootoutFixtureId);
  for (var seed = 1; seed <= 160; seed++) {
    final state = CareerState.create(
      data: data,
      clubId: template.homeClubId,
      coachName: 'Тестовый тренер',
      coachNationality: 'ENG',
      coachAge: 40,
      careerSeed: seed,
    );
    for (final message in state.inbox) {
      message.isRead = true;
    }
    final fixture = state.fixtures.firstWhere((f) => f.id == _shootoutFixtureId);
    final controller = MatchFlowController(
      data: data,
      career: state,
      fixture: fixture,
    );
    final session = controller.session as ContinuousMatchSession;
    var guard = 0;
    while (session.phase != MatchPhase.finished && guard++ < 20000) {
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        continue;
      }
      session.advance(0.25);
    }
    final report = session.report;
    if (report != null && report.decidedOnPenalties) {
      return (state: state, fixture: fixture, controller: controller, report: report);
    }
    controller.dispose();
  }
  fail('No career seed produced a live shootout');
}

Future<void> _openFromButton(
  WidgetTester tester,
  Future<void> Function(BuildContext context) open,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              key: const ValueKey('open'),
              onPressed: () => open(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
}

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  testWidgets('match report header shows shootout score in brackets', (tester) async {
    _setLandscape(tester);
    final h = _shootoutMatch();
    await _openFromButton(
      tester,
      (context) => showMatchReportDialog(
        context,
        data: h.data,
        report: h.report,
        userClubId: h.state.clubId,
      ),
    );
    final score = tester.widget<Text>(find.byKey(const ValueKey('report-score')));
    expect(score.data, '1 : 1 (пен. 4:3)');
    expect(tester.takeException(), isNull);
  });

  testWidgets('world fixture row shows shootout score for AI matches', (tester) async {
    _setLandscape(tester);
    final data = base.cloneForCareer();
    final state = _newCareer(data);
    final fixture = state.fixtures.firstWhere((f) => f.leagueId == 'cup:eng_fa');
    state.results[fixture.id] = const FixtureResult(
      homeScore: 2,
      awayScore: 2,
      shootoutHome: 3,
      shootoutAway: 5,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(8),
            child: WorldFixtureTile(
              data: data,
              career: state,
              fixture: fixture,
              onClubTap: (_) {},
              onMatchTap: () {},
              showCompetition: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final score = tester.widget<Text>(
      find.byKey(ValueKey('fixture-score-${fixture.id}')),
    );
    expect(score.data, '2:2 (пен. 3:5)');
    expect(tester.takeException(), isNull);
  });

  testWidgets('match centre and player match log show shootout score', (tester) async {
    _setLandscape(tester, size: const Size(1600, 900));
    final h = _shootoutMatch();
    await _openFromButton(
      tester,
      (context) => showMatchCentreDialog(
        context,
        data: h.data,
        career: h.state,
        fixtureId: h.fixture.id,
      ),
    );
    final centreScore = tester.widget<Text>(
      find.byKey(const ValueKey('match-centre-score')),
    );
    expect(centreScore.data, '1 : 1 (пен. 4:3)');
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: PlayerScreen(
          data: h.data,
          career: h.state,
          playerId: h.playerId,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final logScore = tester.widget<Text>(
      find.byKey(ValueKey('player-match-log-score-${h.fixture.id}')),
    );
    final home = h.data.clubById(h.fixture.homeClubId)!.shortName;
    final away = h.data.clubById(h.fixture.awayClubId)!.shortName;
    expect(logScore.data, '$home 1:1 (пен. 4:3) $away');
    expect(tester.takeException(), isNull);
  });

  testWidgets('hub last match card shows shootout score', (tester) async {
    _setLandscape(tester);
    final h = _shootoutMatch();
    h.state.lastMatchReport = h.report;
    final tempDir = Directory.systemTemp.createTempSync('shootout_hub_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: base);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: HubScreen(
          data: h.data,
          baseData: base,
          initialCareer: h.state,
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final cardScore = tester.widget<Text>(
      find.byKey(const ValueKey('last-match-score')),
    );
    expect(cardScore.data, contains('1:1 (пен. 4:3)'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('live match full-time report and scoreboard show shootout score', (tester) async {
    _setLandscape(tester);
    final data = base.cloneForCareer();
    final found = _findLiveShootout(data);
    final state = found.state;
    final fixture = found.fixture;
    final controller = found.controller;
    final report = found.report;
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: LiveMatchScreen(
          data: data,
          career: state,
          fixture: fixture,
          controller: controller,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    final fullTime = tester.widget<Text>(find.byKey(const ValueKey('report-score')));
    final expectedSuffix = '${report.homeScore} : ${report.awayScore} '
        '(пен. ${report.shootoutHome}:${report.shootoutAway})';
    expect(fullTime.data, contains(expectedSuffix));
    final board = tester.widget<Text>(
      find.byKey(const ValueKey('live-scoreboard-shootout')),
    );
    expect(board.data, '(пен. ${report.shootoutHome}:${report.shootoutAway})');
    expect(tester.takeException(), isNull);
  });
}
