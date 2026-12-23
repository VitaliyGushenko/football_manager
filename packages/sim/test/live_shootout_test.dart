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
  );
}

const _fixtureId = 'fixture:cup_eng_fa_202526_r1_002';

({ContinuousMatchSession session, Fixture fixture}) _liveCupSession(
  GameData data, {
  required int seed,
}) {
  final probeState = CareerState.create(
    data: data,
    clubId: 'club:eng_arsenal',
    coachName: 'Test Coach',
    coachNationality: 'ENG',
    coachAge: 35,
    careerSeed: 1,
  );
  final template = probeState.fixtures.firstWhere((f) => f.id == _fixtureId);
  final state = CareerState.create(
    data: data,
    clubId: template.homeClubId,
    coachName: 'Test Coach',
    coachNationality: 'ENG',
    coachAge: 35,
    careerSeed: seed,
  );
  final fixture = state.fixtures.firstWhere((f) => f.id == _fixtureId);
  return (
    session: ContinuousMatchSession(
      data: data,
      state: state,
      fixture: fixture,
    ),
    fixture: fixture,
  );
}

int _findShootoutSeed(GameData data) {
  for (var seed = 1; seed <= 160; seed++) {
    final candidate = _liveCupSession(data, seed: seed).session;
    var guard = 0;
    while (candidate.phase != MatchPhase.finished && guard++ < 20000) {
      if (candidate.phase == MatchPhase.halfTime) {
        candidate.startSecondHalf();
        continue;
      }
      candidate.advance(0.5);
    }
    if (candidate.report?.decidedOnPenalties == true) return seed;
  }
  fail('No career seed produced a cup shootout');
}

({int home, int away}) _runToFinish(
  ContinuousMatchSession session, {
  required void Function(ContinuousMatchSession session)? onTick,
}) {
  var guard = 0;
  while (session.phase != MatchPhase.finished && guard++ < 40000) {
    if (session.phase == MatchPhase.halfTime) {
      session.startSecondHalf();
      continue;
    }
    session.advance(0.05);
    onTick?.call(session);
  }
  expect(session.phase, MatchPhase.finished);
  final report = session.report!;
  return (home: report.homeScore, away: report.awayScore);
}

void main() {
  late GameData data;

  setUpAll(() {
    data = _loadData(_projectRoot());
  });

  test('shootout decision covers early clinch and sudden death', () {
    expect(
      PenaltyShootout.isDecided(
        homeScore: 3,
        awayScore: 0,
        homeKicks: 3,
        awayKicks: 2,
      ),
      isFalse,
    );
    expect(
      PenaltyShootout.isDecided(
        homeScore: 3,
        awayScore: 0,
        homeKicks: 3,
        awayKicks: 3,
      ),
      isTrue,
    );
    expect(
      PenaltyShootout.isDecided(
        homeScore: 4,
        awayScore: 2,
        homeKicks: 5,
        awayKicks: 4,
      ),
      isTrue,
    );
    expect(
      PenaltyShootout.isDecided(
        homeScore: 4,
        awayScore: 3,
        homeKicks: 5,
        awayKicks: 4,
      ),
      isFalse,
    );
    expect(
      PenaltyShootout.isDecided(
        homeScore: 4,
        awayScore: 4,
        homeKicks: 5,
        awayKicks: 5,
      ),
      isFalse,
    );
    expect(
      PenaltyShootout.isDecided(
        homeScore: 5,
        awayScore: 4,
        homeKicks: 6,
        awayKicks: 5,
      ),
      isFalse,
    );
    expect(
      PenaltyShootout.isDecided(
        homeScore: 5,
        awayScore: 4,
        homeKicks: 6,
        awayKicks: 6,
      ),
      isTrue,
    );
  });

  test('live cup shootout is shown kick by kick and stored in the report', () {
    final seed = _findShootoutSeed(data);
    final live = _liveCupSession(data, seed: seed);
    final session = live.session;
    final fixture = live.fixture;
    final kickPhases = <List<String>>[];
    final kickIsHome = <bool>[];
    final kickTakers = <String>[];
    var sawShootout = false;
    var sawLiveScore = false;
    var sawPenaltyFoul = false;

    _runToFinish(
      session,
      onTick: (session) {
        final frame = session.renderFrame();
        final penalty = frame.penalty;
        if (penalty == null || !penalty.isShootout) {
          return;
        }
        sawShootout = true;
        expect(session.inShootout, isTrue);
        expect(session.shootoutHome, isNotNull);
        expect(session.shootoutAway, isNotNull);
        sawLiveScore = true;
        expect(frame.setPieceType, 'penalty');
        expect(frame.ballInPlay, isFalse);
        expect(frame.dangerLevel, greaterThanOrEqualTo(0.7));
        final taker = frame.players.firstWhere(
          (p) => p.playerId == penalty.takerId,
        );
        if (kickIsHome.isEmpty || kickTakers.last != penalty.takerId) {
          kickTakers.add(penalty.takerId);
          kickIsHome.add(taker.isHome);
          kickPhases.add(<String>[]);
        }
        if (kickPhases.last.isEmpty || kickPhases.last.last != penalty.phase) {
          kickPhases.last.add(penalty.phase);
        }
        if (penalty.phase == 'foul' || penalty.phase == 'referee') {
          sawPenaltyFoul = true;
        }
      },
    );

    expect(sawShootout, isTrue);
    expect(sawLiveScore, isTrue);
    expect(sawPenaltyFoul, isFalse);
    expect(session.inShootout, isFalse);
    expect(kickPhases.length, greaterThanOrEqualTo(6));
    for (final phases in kickPhases) {
      expect(phases, ['setup', 'runUp', 'kick']);
    }
    for (var i = 0; i < kickIsHome.length; i++) {
      expect(kickIsHome[i], i.isEven, reason: 'kick $i should alternate');
    }

    final report = session.report!;
    expect(report.homeScore, report.awayScore);
    expect(report.decidedOnPenalties, isTrue);
    expect(report.shootoutHome, isNot(report.shootoutAway));
    final kicks = kickTakers.length;
    const shootoutPrefixes = <String>[
      'Серия пенальти:',
      'Судьба матча решится с точки:',
      'Пенальти! Серия одиннадцатиметровых',
      'После серии пенальти:',
    ];
    final shootoutEvents = session.allEvents
        .where(
          (e) => shootoutPrefixes.any((prefix) => e.text.startsWith(prefix)),
        )
        .toList();
    expect(shootoutEvents.length, kicks + 1);
    final misses = shootoutEvents.where((e) => e.text.contains('не забивает')).length;
    expect(
      report.shootoutHome! + report.shootoutAway!,
      kicks - misses,
    );

    final stored = FixtureResult(
      homeScore: report.homeScore,
      awayScore: report.awayScore,
      shootoutHome: report.shootoutHome,
      shootoutAway: report.shootoutAway,
    );
    expect(stored.decidedOnPenalties, isTrue);
    final expectedWinner = report.shootoutHome! > report.shootoutAway!
        ? fixture.homeClubId
        : fixture.awayClubId;
    expect(CupEngine.winnerOf(fixture, stored), expectedWinner);

    // The same fixture/seed produces the same shootout regardless of advance
    // chunking (fixed-step simulation keeps RNG deterministic).
    final replay = _liveCupSession(data, seed: seed);
    var guard = 0;
    while (replay.session.phase != MatchPhase.finished && guard++ < 10000) {
      if (replay.session.phase == MatchPhase.halfTime) {
        replay.session.startSecondHalf();
        continue;
      }
      replay.session.advance(0.25);
    }
    final replayReport = replay.session.report!;
    expect(replayReport.homeScore, report.homeScore);
    expect(replayReport.awayScore, report.awayScore);
    expect(replayReport.shootoutHome, report.shootoutHome);
    expect(replayReport.shootoutAway, report.shootoutAway);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
