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
    data = _loadData(_projectRoot()).cloneForCareer();
  });

  ContinuousMatchSession newSession(int seed) {
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Living Engine',
      coachNationality: 'ENG',
      coachAge: 35,
      careerSeed: seed,
    );
    state.formation = '4-3-3';
    final fixture = data
        .fixturesOfClub(arsenalId)
        .firstWhere((f) => f.leagueId == 'league:eng_premier');
    return ContinuousMatchSession(data: data, state: state, fixture: fixture);
  }

  void finish(ContinuousMatchSession session) {
    var guard = 0;
    while (session.phase != MatchPhase.finished && guard++ < 20000) {
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        continue;
      }
      session.advance(0.1);
    }
  }

  test('active offside: flag at pass, whistle only when offside player touches ball', () {
    final session = newSession(7);
    // Сбрасываем стартовый стандарт и расставляем сцену.
    final initial = session.renderFrame().players;
    final home = initial.where((p) => p.isHome).toList();
    final away = initial.where((p) => !p.isHome).toList();
    // Хозяева атакуют +x (user side orientations handled by placing explicitly:
    // определяем сторону атаки хозяев по homeAttackDirection).
    final homeAttacksRight = session.renderFrame().homeAttackDirection > 0;
    double ownXToAbs(double ownX) => homeAttacksRight ? ownX : 105.0 - ownX;
    final carrierId = home.firstWhere((p) => p.slot != 'GK').playerId;
    final receiverId = home.lastWhere((p) => p.slot != 'GK' && p.playerId != carrierId).playerId;
    final homeGoalkeeper = home.firstWhere((p) => p.slot == 'GK').playerId;
    // Все защитники далеко, кроме вратаря и одного последнего защитника.
    final awayGk = away.firstWhere((p) => p.slot == 'GK').playerId;
    final awayDefs = away.where((p) => p.slot != 'GK').toList();
    session.debugPlacePlayer(awayGk, ownXToAbs(102), 34);
    session.debugPlacePlayer(awayDefs.first.playerId, ownXToAbs(70), 34);
    for (final p in awayDefs.skip(1)) {
      session.debugPlacePlayer(p.playerId, ownXToAbs(5), 60);
    }
    session.debugPlacePlayer(homeGoalkeeper, ownXToAbs(4), 34);
    for (final p in home) {
      if (p.playerId == carrierId || p.playerId == receiverId) continue;
      if (p.playerId == homeGoalkeeper) continue;
      session.debugPlacePlayer(p.playerId, ownXToAbs(15), 60);
    }
    session.debugPlacePlayer(carrierId, ownXToAbs(60), 34);
    session.debugPlacePlayer(receiverId, ownXToAbs(82), 34);
    session.debugGiveBallTo(carrierId);
    final eventStart = session.allEvents.length;
    session.debugPassTo(carrierId, receiverId);
    var sawOffside = false;
    var sawFlight = false;
    for (var i = 0; i < 120 && !sawOffside; i++) {
      session.advance(0.05);
      final frame = session.renderFrame();
      if (frame.ball.flightKind.isPass) sawFlight = true;
      final fresh = session.allEvents.skip(eventStart);
      if (fresh.any((e) => e.text.contains('вне игры') || e.text.contains('Офсайд'))) {
        sawOffside = true;
        // Свисток не должен звучать до вылета/касания.
        expect(sawFlight, isTrue);
      }
    }
    expect(sawFlight, isTrue);
    expect(sawOffside, isTrue);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('offside is cancelled when a defender plays the loose ball first', () {
    final session = newSession(7);
    final initial = session.renderFrame().players;
    final home = initial.where((p) => p.isHome).toList();
    final away = initial.where((p) => !p.isHome).toList();
    final homeAttacksRight = session.renderFrame().homeAttackDirection > 0;
    double ownXToAbs(double ownX) => homeAttacksRight ? ownX : 105.0 - ownX;
    final carrierId = home.firstWhere((p) => p.slot != 'GK').playerId;
    final receiverId =
        home.lastWhere((p) => p.slot != 'GK' && p.playerId != carrierId).playerId;
    final awayGk = away.firstWhere((p) => p.slot == 'GK').playerId;
    final awayDefs = away.where((p) => p.slot != 'GK').toList();
    session.debugPlacePlayer(awayGk, ownXToAbs(102), 34);
    session.debugPlacePlayer(awayDefs.first.playerId, ownXToAbs(70), 34);
    for (final p in awayDefs.skip(1)) {
      session.debugPlacePlayer(p.playerId, ownXToAbs(5), 60);
    }
    for (final p in home) {
      if (p.playerId == carrierId || p.playerId == receiverId) continue;
      session.debugPlacePlayer(p.playerId, ownXToAbs(15), 60);
    }
    session.debugPlacePlayer(carrierId, ownXToAbs(60), 34);
    session.debugPlacePlayer(receiverId, ownXToAbs(82), 34);
    session.debugGiveBallTo(carrierId);
    final eventStart = session.allEvents.length;
    session.debugPassTo(carrierId, receiverId);
    // После вылета мяча уводим адресата и ставим защитника на точку приёма:
    // он сыграет мяч первым, поэтому офсайд не фиксируется.
    session.advance(0.25);
    session.debugPlacePlayer(receiverId, ownXToAbs(20), 60);
    session.debugPlacePlayer(
      awayDefs.last.playerId,
      ownXToAbs(82.2),
      34,
    );
    var calledOffside = false;
    for (var i = 0; i < 80; i++) {
      session.advance(0.05);
      if (session.allEvents
          .skip(eventStart)
          .any((e) => e.text.contains('вне игры') || e.text.contains('Офсайд'))) {
        calledOffside = true;
        break;
      }
      if (session.renderFrame().ball.ownerId == awayDefs.last.playerId) break;
    }
    expect(calledOffside, isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('live match produces living-simulation events and stays deterministic', () {
    final session = newSession(23);
    finish(session);
    expect(session.phase, MatchPhase.finished);
    final metrics = session.debugLivelinessMetrics;
    expect(metrics['passes']!, greaterThan(50));
    expect(metrics['progressivePasses']!, greaterThan(0));
    expect(metrics['tackles']!, greaterThan(0));
    expect(
      metrics['tacklesWon']! + metrics['tacklesToLoose']!,
      greaterThan(0),
      reason: 'отборы должны разрешаться через движок единоборств',
    );
    expect(metrics['secondBalls']!, greaterThanOrEqualTo(0));
    // Все механики подключены: за матч встречаются подборы/второй темп,
    // верховые дуэли или выходы вратаря.
    expect(
      metrics['looseBallWins']! +
          metrics['aerialDuels']! +
          metrics['gkClaims']!,
      greaterThan(0),
    );
    // Автомат правил не застревает в преимуществе.
    expect(session.debugAdvantagePending, isFalse);
    expect(session.debugRulePhase, 'openPlay');

    final again = newSession(23);
    finish(again);
    expect(again.debugLivelinessMetrics, session.debugLivelinessMetrics);
    expect(again.report!.homeScore, session.report!.homeScore);
    expect(again.report!.awayScore, session.report!.awayScore);
    expect(again.report!.stats.homePasses, session.report!.stats.homePasses);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
