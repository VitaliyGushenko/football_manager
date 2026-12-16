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
  throw StateError('Не найден корень проекта');
}

Map<String, dynamic> _readJson(Directory root, String path) =>
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();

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
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
  );
}

void _finish(ContinuousMatchSession session) {
  var guard = 0;
  while (session.phase != MatchPhase.finished && guard++ < 100000) {
    if (session.phase == MatchPhase.halfTime) {
      session.startSecondHalf();
      continue;
    }
    session.advance(0.5);
  }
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
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 7,
    );
    state.formation = '4-3-3';
    return state;
  }

  Fixture fixture() => data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == 'league:eng_premier');

  test('непрерывный матч: завершение, отчёт, события и повтор', () {
    final session = ContinuousMatchSession(data: data, state: newCareer(), fixture: fixture());
    expect(session.phase, MatchPhase.firstHalf);
    expect(session.snapshot.homePlayers, hasLength(11));
    expect(session.snapshot.awayPlayers, hasLength(11));
    final startPositions = session.renderAnchors();
    session.advance(5.0);
    expect(session.simTimeSeconds, greaterThan(4.0));
    final moved = session.renderAnchors();
    var changed = 0;
    for (final entry in moved.entries) {
      final old = startPositions[entry.key];
      if (old == null) continue;
      if ((old.x - entry.value.x).abs() + (old.y - entry.value.y).abs() > 0.005) changed++;
    }
    expect(changed, greaterThan(5), reason: 'игроки двигаются непрерывно');
    expect(session.debugPlayerStates, isNotEmpty);
    expect(session.allEvents, isNotEmpty);

    _finish(session);
    expect(session.phase, MatchPhase.finished);
    final report = session.report;
    expect(report, isNotNull);
    expect(report!.fixtureId, session.fixture.id);
    expect(report.homeScore, session.snapshot.homeScore);
    expect(report.stats.homePossession + report.stats.awayPossession, 100);
    expect(report.stats.homeShotsOnTarget, lessThanOrEqualTo(report.stats.homeShots));
    expect(report.stats.awayShotsOnTarget, lessThanOrEqualTo(report.stats.awayShots));
    expect(report.stats.homeShots, greaterThanOrEqualTo(report.homeScore));
    expect(report.stats.awayShots, greaterThanOrEqualTo(report.awayScore));
    expect(report.stats.homePasses, greaterThan(0));
    expect(report.stats.awayPasses, greaterThan(0));
    expect(session.replayFrames.length, greaterThan(50));
    expect(session.replayFrames.every((f) => f.beat.durationSeconds > 0), isTrue);
  });

  test('непрерывный матч детерминирован при одинаковом сиде', () {
    ContinuousMatchSession build() => ContinuousMatchSession(
          data: data,
          state: newCareer(),
          fixture: fixture(),
        );
    final a = build();
    final b = build();
    _finish(a);
    _finish(b);
    expect(a.report!.homeScore, b.report!.homeScore);
    expect(a.report!.awayScore, b.report!.awayScore);
    expect(a.report!.stats.homeShots, b.report!.stats.homeShots);
    expect(a.report!.stats.homePasses, b.report!.stats.homePasses);
    expect(
      a.allEvents.map((e) => '${e.simTime.toStringAsFixed(2)}|${e.type.name}|${e.text}').toList(),
      b.allEvents.map((e) => '${e.simTime.toStringAsFixed(2)}|${e.type.name}|${e.text}').toList(),
    );
  });

  test('непрерывный матч: замены и тактические приказы применяются', () async {
    final state = newCareer();
    final session = ContinuousMatchSession(data: data, state: state, fixture: fixture());
    session.advance(10.0);
    final snap = session.snapshot;
    final userIsHome = session.userIsHome;
    final outPlayer = userIsHome
        ? snap.homePlayers.firstWhere((p) => p.slot != 'GK')
        : snap.awayPlayers.firstWhere((p) => p.slot != 'GK');
    final inPlayer = userIsHome ? snap.homeBench.first : snap.awayBench.first;
    session.queueOrders(CoachOrders(
      tempo: 2,
      passingStyle: 2,
      substitutions: [MatchSubstitution(outPlayerId: outPlayer.playerId, inPlayerId: inPlayer.playerId)],
    ));
    session.advance(2.0);
    final after = session.snapshot;
    expect(after.userTempo, 2);
    expect(after.userPassingStyle, 2);
    final userPlayers = session.userIsHome ? after.homePlayers : after.awayPlayers;
    expect(userPlayers.any((p) => p.playerId == inPlayer.playerId), isTrue);
    expect(userPlayers.any((p) => p.playerId == outPlayer.playerId), isFalse);
    expect(session.changes, isNotEmpty);
  });
}
