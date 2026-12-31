import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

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

  Fixture fixture() => data
      .fixturesOfClub(arsenalId)
      .firstWhere((f) => f.leagueId == 'league:eng_premier');

  Fixture strongVsWeakFixture() {
    final base = fixture();
    return Fixture(
      id: 'fixture:test_arsenal_charlton',
      leagueId: base.leagueId,
      season: base.season,
      round: base.round,
      roundLabel: base.roundLabel,
      date: base.date,
      time: base.time,
      homeClubId: 'club:eng_charlton_athletic',
      awayClubId: arsenalId,
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );
  }

  Fixture fixtureWithUser({required bool home}) => data
      .fixturesOfClub(arsenalId)
      .firstWhere(
        (f) =>
            f.leagueId == 'league:eng_premier' &&
            (home ? f.homeClubId == arsenalId : f.awayClubId == arsenalId),
      );

  test('непрерывный матч: завершение, отчёт, события и повтор', () {
    final session = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );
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
      if ((old.x - entry.value.x).abs() + (old.y - entry.value.y).abs() > 0.005) {
        changed++;
      }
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
    expect(
      report.stats.homeShotsOnTarget,
      lessThanOrEqualTo(report.stats.homeShots),
    );
    expect(
      report.stats.awayShotsOnTarget,
      lessThanOrEqualTo(report.stats.awayShots),
    );
    expect(report.stats.homeShots, greaterThanOrEqualTo(report.homeScore));
    expect(report.stats.awayShots, greaterThanOrEqualTo(report.awayScore));
    expect(report.stats.homePasses, greaterThan(0));
    expect(report.stats.awayPasses, greaterThan(0));
    expect(session.replayFrames.length, greaterThan(50));
    expect(
      session.replayFrames.every((f) => f.beat.durationSeconds > 0),
      isTrue,
    );
    // Разбор матча должен строиться и в continuous-движке (release-путь).
    expect(report.review, isNotNull);
    expect(report.review!.userClubId, arsenalId);
    expect(report.review!.userIsHome, report.homeClubId == arsenalId);
    expect(report.review!.findings, isNotEmpty);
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
      a.allEvents
          .map(
            (e) => '${e.simTime.toStringAsFixed(2)}|${e.type.name}|${e.text}',
          )
          .toList(),
      b.allEvents
          .map(
            (e) => '${e.simTime.toStringAsFixed(2)}|${e.type.name}|${e.text}',
          )
          .toList(),
    );
  });

  test('непрерывный матч: замены и тактические приказы применяются', () async {
    final state = newCareer();
    final session = ContinuousMatchSession(
      data: data,
      state: state,
      fixture: fixture(),
    );
    session.advance(10.0);
    final snap = session.snapshot;
    final userIsHome = session.userIsHome;
    final outPlayer = userIsHome
        ? snap.homePlayers.firstWhere((p) => p.slot != 'GK')
        : snap.awayPlayers.firstWhere((p) => p.slot != 'GK');
    final inPlayer = userIsHome ? snap.homeBench.first : snap.awayBench.first;
    session.queueOrders(
      CoachOrders(
        tempo: 2,
        passingStyle: 2,
        substitutions: [
          MatchSubstitution(
            outPlayerId: outPlayer.playerId,
            inPlayerId: inPlayer.playerId,
          ),
        ],
      ),
    );
    session.advance(2.0);
    final after = session.snapshot;
    expect(after.userTempo, 2);
    expect(after.userPassingStyle, 2);
    final userPlayers = session.userIsHome
        ? after.homePlayers
        : after.awayPlayers;
    expect(userPlayers.any((p) => p.playerId == inPlayer.playerId), isTrue);
    expect(userPlayers.any((p) => p.playerId == outPlayer.playerId), isFalse);
    expect(session.changes, isNotEmpty);
  });

  test('вратарь обеих команд держится своих ворот, включая гостевой матч', () {
    for (final home in [true, false]) {
      final session = ContinuousMatchSession(
        data: data,
        state: newCareer(),
        fixture: fixtureWithUser(home: home),
      );
      expect(session.userIsHome, home);
      for (var i = 0; i < 80; i++) {
        if (session.phase == MatchPhase.halfTime) {
          session.startSecondHalf();
        }
        session.advance(0.5);
        if (session.phase == MatchPhase.finished) break;
        final snap = session.snapshot;
        final pos = session.debugPositionsMeters;
        final userGK =
            (session.userIsHome ? snap.homePlayers : snap.awayPlayers)
                .firstWhere((p) => p.slot == 'GK');
        final oppGK = (session.userIsHome ? snap.awayPlayers : snap.homePlayers)
            .firstWhere((p) => p.slot == 'GK');
        final userGkPos = pos[userGK.playerId]!;
        final oppGkPos = pos[oppGK.playerId]!;
        expect(
          userGkPos.x,
          lessThan(20),
          reason: 'вратарь пользователя у своих ворот',
        );
        expect(
          oppGkPos.x,
          greaterThan(85),
          reason: 'вратарь соперника у своих ворот',
        );
      }
    }
  });

  test(
    'вратарь не спасает, находясь вне створа: удар в пустые ворота — гол',
    () {
      var goals = 0;
      var farSaves = 0;
      for (var seed = 1; seed <= 30; seed++) {
        final state = CareerState.create(
          data: data,
          clubId: arsenalId,
          coachName: 'Тест',
          coachNationality: 'Россия',
          coachAge: 35,
          careerSeed: seed,
        )..formation = '4-3-3';
        final session = ContinuousMatchSession(
          data: data,
          state: state,
          fixture: fixtureWithUser(home: true),
        );
        final snap = session.snapshot;
        final userStriker = snap.homePlayers.firstWhere((p) => p.slot == 'ST');
        final oppGk = snap.awayPlayers.firstWhere((p) => p.slot == 'GK');
        for (final p in snap.awayPlayers) {
          if (p.slot == 'GK') continue;
          session.debugPlacePlayer(
            p.playerId,
            6.0 + (p.slotIndex % 3) * 2.0,
            6.0,
          );
        }
        session.debugPlacePlayer(oppGk.playerId, 42.0, 10.0);
        session.debugPlacePlayer(userStriker.playerId, 92.0, 34.0);
        session.debugGiveBallTo(userStriker.playerId);
        session.advance(2.0);
        final userScore =
            snap.homeScore; // snap до сценария; берём актуальный ниже
        final after = session.snapshot;
        expect(after.homeScore, greaterThanOrEqualTo(userScore));
        goals += after.homeScore;
        final events = session.drainEvents();
        farSaves += events.where((e) => e.type == BeatEventType.save).length;
      }
      expect(
        goals,
        greaterThanOrEqualTo(8),
        reason: 'пустые ворота должны приводить к голам',
      );
      expect(
        farSaves,
        0,
        reason: 'вратарь далеко от ворот не должен записывать сейв',
      );
    },
  );

  test('структура: нет кучи у мяча, партнёры держат дистанцию', () {
    final session = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );
    var nearBallSum = 0.0;
    var pairDistSum = 0.0;
    var samples = 0;
    var maxNear = 0;
    var savesChecked = 0;
    var guard = 0;
    while (session.phase != MatchPhase.finished && guard++ < 5000) {
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        continue;
      }
      session.advance(0.5);
      if (session.phase == MatchPhase.finished) break;
      final snap = session.snapshot;
      final pos = session.debugPositionsMeters;
      final ball = session.debugBallMeters;
      final homeIds = snap.homePlayers
          .map((p) => p.playerId)
          .where(pos.containsKey)
          .toList();
      final awayIds = snap.awayPlayers
          .map((p) => p.playerId)
          .where(pos.containsKey)
          .toList();
      nearBallSum += pos.values
          .where(
            (p) =>
                math.sqrt(
                  math.pow(p.x - ball['x']!, 2) + math.pow(p.y - ball['y']!, 2),
                ) <
                8.0,
          )
          .length;
      if (pos.values
              .where(
                (p) =>
                    math.sqrt(
                      math.pow(p.x - ball['x']!, 2) +
                          math.pow(p.y - ball['y']!, 2),
                    ) <
                    8.0,
              )
              .length >
          maxNear) {
        maxNear = pos.values
            .where(
              (p) =>
                  math.sqrt(
                    math.pow(p.x - ball['x']!, 2) +
                        math.pow(p.y - ball['y']!, 2),
                  ) <
                  8.0,
            )
            .length;
      }
      double avgPair(List<String> ids) {
        var sum = 0.0;
        var n = 0;
        for (var a = 0; a < ids.length; a++) {
          for (var b = a + 1; b < ids.length; b++) {
            final pa = pos[ids[a]]!;
            final pb = pos[ids[b]]!;
            sum += math.sqrt(
              math.pow(pa.x - pb.x, 2) + math.pow(pa.y - pb.y, 2),
            );
            n++;
          }
        }
        return n == 0 ? 0 : sum / n;
      }

      pairDistSum += avgPair(homeIds) + avgPair(awayIds);
      samples++;
      final events = session.drainEvents();
      for (final e in events) {
        if (e.type != BeatEventType.save) continue;
        savesChecked++;
        final shooterIsUser = e.clubId == session.userClub.id;
        final defendingIsUser = !shooterIsUser;
        final homeAttacksRight =
            session.renderFrame().homeAttackDirection > 0;
        final userAttacksRight =
            session.userIsHome ? homeAttacksRight : !homeAttacksRight;
        final defendingGoalX =
            defendingIsUser == userAttacksRight ? 0.0 : 105.0;
        final defIds = defendingIsUser
            ? (session.userIsHome ? snap.homePlayers : snap.awayPlayers)
            : (session.userIsHome ? snap.awayPlayers : snap.homePlayers);
        final gk = defIds.firstWhere((p) => p.slot == 'GK');
        final gkPos = pos[gk.playerId]!;
        final d = math.sqrt(
          math.pow(gkPos.x - defendingGoalX, 2) + math.pow(gkPos.y - 34.0, 2),
        );
        expect(
          d,
          lessThan(18.0),
          reason: 'сейв только когда вратарь у своих ворот',
        );
      }
    }
    expect(samples, greaterThan(100));
    expect(savesChecked, greaterThan(0));
    final avgNear = nearBallSum / samples;
    expect(
      avgNear,
      lessThan(3.5),
      reason: 'в среднем у мяча не должно быть кучи игроков',
    );
    expect(
      maxNear,
      // На розыгрыше углового/навеса в штрафной по плану стандартов
      // закономерно оказывается 5 атакующих + 6–7 защитников рядом с мячом;
      // вне стандартов средняя плотность (avgNear) остаётся прежней.
      lessThanOrEqualTo(12),
      reason: 'в кадре не более 12 игроков в 8 м от мяча (стандарт в штрафной)',
    );
    expect(
      pairDistSum / samples,
      greaterThan(55.0),
      reason: 'команды держат структуру',
    );
  });

  test(
    'усталость: к концу матча силы снижаются, высокий темп расходует больше',
    () {
      double endEnergy(int tempo) {
        final state = newCareer()..tempo = tempo;
        final session = ContinuousMatchSession(
          data: data,
          state: state,
          fixture: fixture(),
        );
        _finish(session);
        final snap = session.snapshot;
        final energies = [
          for (final p in [...snap.homePlayers, ...snap.awayPlayers])
            if (p.slot != 'GK') p.energy,
        ];
        return energies.reduce((a, b) => a + b) / energies.length;
      }

      final lowTempo = endEnergy(0);
      final highTempo = endEnergy(2);
      expect(
        lowTempo,
        lessThan(85),
        reason: 'к концу матча не должно быть свежих',
      );
      expect(lowTempo, greaterThan(35));
      expect(
        highTempo,
        lessThan(lowTempo - 2.0),
        reason: 'высокий темп должен расходовать больше сил',
      );
    },
  );

  test('передачи точнее, перехватов меньше', () {
    final session = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );
    _finish(session);
    final stats = session.report!.stats;
    final passes = stats.homePasses + stats.awayPasses;
    final completed = stats.homeCompletedPasses + stats.awayCompletedPasses;
    expect(passes, greaterThan(40));
    expect(
      completed / passes,
      greaterThan(0.70),
      reason: 'большинство передач должно доходить до партнёра',
    );
    expect(stats.homeInterceptions, lessThan(30));
    expect(stats.awayInterceptions, lessThan(30));
  });

  test('помощник работает в процессе матча, в перерыве и в ручном разборе', () {
    final session = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );
    var sawAlert = false;
    var guard = 0;
    while (session.phase != MatchPhase.finished && guard++ < 5000) {
      if (session.phase == MatchPhase.halfTime) {
        final summary = session.halfTimeSummary;
        expect(summary, isNotNull);
        expect(summary!.userShots + summary.opponentShots, greaterThan(0));
        expect(session.assistantMessages, isNotEmpty);
        expect(
          session.assistantMessages.any(
            (m) => m.title.contains('Сводка первого тайма'),
          ),
          isTrue,
        );
        final ctx = session.assistantContext;
        expect(ctx.minute, 45);
        final snap = session.snapshot;
        expect(
          ctx.userScore,
          session.userIsHome ? snap.homeScore : snap.awayScore,
        );
        expect(ctx.userMetrics.passes, greaterThan(0));
        final review = session.manualAssistantReview();
        expect(review.title, contains('Разбор'));
        expect(review.body, contains('Счёт'));
        expect(review.body, contains('xG'));
        session.startSecondHalf();
        continue;
      }
      session.advance(0.5);
      if (!sawAlert && session.activeAssistantAlert != null) {
        sawAlert = true;
        final alert = session.activeAssistantAlert!;
        expect(alert.title, isNotEmpty);
        session.queueAssistantAction(alert, alert.primary);
        session.advance(0.2);
        expect(session.pendingAssistantEvaluation, isNotNull);
        expect(
          session.changes.any((c) => c.note.startsWith('assistant:')),
          isTrue,
        );
      }
    }
    expect(guard, lessThan(5000));
    expect(
      sawAlert,
      isTrue,
      reason: 'помощник должен выдать сигнал по ходу матча',
    );
    expect(session.halfTimeSummary, isNotNull);
    final finalReview = session.manualAssistantReview();
    expect(finalReview.title, contains('90'));
    expect(finalReview.body, contains('Счёт'));
    expect(session.assistantMessages, isNotEmpty);
    session.markAssistantRead();
    expect(session.assistantUnreadCount, 0);
  });

  test('индивидуальные указания из приказа применяются к игрокам на поле', () {
    final session = ContinuousMatchSession(
      data: data,
      state: newCareer(),
      fixture: fixture(),
    );
    final target = session.assistantContext.userPlayers.firstWhere(
      (p) => const {'CB', 'DM', 'CM'}.contains(p.slot),
    );
    final instruction = target.slot == 'CB'
        ? const PlayerInstruction(IndividualInstruction.holdPosition)
        : const PlayerInstruction(IndividualInstruction.dropDeep);
    session.queueOrders(
      CoachOrders(playerInstructions: {
        target.playerId: [instruction],
      }),
    );
    session.advance(0.2);

    final updated = session.assistantContext.userPlayers.firstWhere(
      (p) => p.playerId == target.playerId,
    );
    expect(
      updated.instructions.any((i) => i.type == instruction.type),
      isTrue,
      reason: 'указание должно попасть в контекст помощника и движок матча',
    );
    expect(
      session.changes.any((c) => c.changes.any((s) => s.contains('указания'))),
      isTrue,
      reason: 'применение указания должно фиксироваться в изменениях матча',
    );
  });

  test('сильная команда доминирует над слабой: серия Arsenal — Charlton', () {
    const n = 12;
    final f = strongVsWeakFixture();
    var goalsFor = 0;
    var goalsAgainst = 0;
    var wins = 0;
    var draws = 0;
    var losses = 0;
    var xgFor = 0.0;
    var xgAgainst = 0.0;
    var shotsFor = 0.0;
    var shotsAgainst = 0.0;
    var possession = 0.0;
    var passesFor = 0;
    var completedFor = 0;
    var passesAgainst = 0;
    var completedAgainst = 0;

    for (var seed = 1; seed <= n; seed++) {
      final state = CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тест',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: seed,
      );
      final session = ContinuousMatchSession(
        data: data,
        state: state,
        fixture: f,
      );
      _finish(session);
      final r = session.report!;
      final userIsHome = session.userIsHome;
      final gFor = userIsHome ? r.homeScore : r.awayScore;
      final gAgainst = userIsHome ? r.awayScore : r.homeScore;
      goalsFor += gFor;
      goalsAgainst += gAgainst;
      if (gFor > gAgainst) {
        wins++;
      } else if (gFor == gAgainst) {
        draws++;
      } else {
        losses++;
      }
      xgFor += userIsHome ? r.stats.homeXg : r.stats.awayXg;
      xgAgainst += userIsHome ? r.stats.awayXg : r.stats.homeXg;
      shotsFor += userIsHome ? r.stats.homeShots : r.stats.awayShots;
      shotsAgainst += userIsHome ? r.stats.awayShots : r.stats.homeShots;
      possession += userIsHome
          ? r.stats.homePossession
          : r.stats.awayPossession;
      passesFor += userIsHome ? r.stats.homePasses : r.stats.awayPasses;
      completedFor += userIsHome
          ? r.stats.homeCompletedPasses
          : r.stats.awayCompletedPasses;
      passesAgainst += userIsHome ? r.stats.awayPasses : r.stats.homePasses;
      completedAgainst += userIsHome
          ? r.stats.awayCompletedPasses
          : r.stats.homeCompletedPasses;
    }

    expect(
      wins,
      greaterThanOrEqualTo(8),
      reason: 'сильная команда должна чаще побеждать',
    );
    expect(losses, lessThanOrEqualTo(2));
    expect(
      goalsFor / n,
      greaterThan(goalsAgainst / n + 1.2),
      reason: 'сильная команда должна забивать заметно больше',
    );
    expect(
      xgFor / n,
      greaterThan((xgAgainst / n) * 2.0),
      reason: 'сильная команда должна создавать заметно больше моментов',
    );
    expect(
      shotsFor / n,
      greaterThan((shotsAgainst / n) * 1.6),
      reason: 'сильная команда должна чаще бить по воротам',
    );
    expect(
      possession / n,
      greaterThan(56.0),
      reason: 'сильная команда должна больше владеть мячом',
    );
    expect(
      completedFor / passesFor,
      greaterThan(completedAgainst / passesAgainst + 0.10),
      reason: 'сильная команда должна точнее пасовать',
    );
    expect(draws + losses, lessThanOrEqualTo(4));
  });

  test('предматчевая свежесть снижает стартовый запас сил игрока', () {
    final state = newCareer();
    for (final entry in state.players.entries) {
      if (entry.value.clubId == arsenalId) entry.value.fitness = 50;
    }
    final session = ContinuousMatchSession(
      data: data,
      state: state,
      fixture: fixture(),
    );
    final snap = session.snapshot;
    final userPlayers = session.userIsHome ? snap.homePlayers : snap.awayPlayers;
    expect(userPlayers, isNotEmpty);
    expect(userPlayers.every((p) => p.energy < 100), isTrue);
    expect(userPlayers.every((p) => p.energy >= 75), isTrue);
  });
}
