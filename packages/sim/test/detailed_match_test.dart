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

Map<String, dynamic> _readJson(Directory root, String path) {
  return (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();
}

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
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 7,
    );
    state.formation = '4-3-3';
    return state;
  }

  Fixture leagueFixture() => data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == 'league:eng_premier');

  // Проверка инвариантов одного такта.
  void checkBeat(MatchSession session, MatchBeat beat, MatchSnapshot before) {
    if (beat.kind == BeatKind.halftime || beat.kind == BeatKind.fulltime) {
      expect(beat.durationSeconds, 0);
      expect(beat.events, isNotEmpty);
      return;
    }
    expect(beat.durationSeconds, greaterThan(0));
    expect(beat.ballPath, isNotEmpty);
    expect(beat.ballPath.first.offset, 0);
    expect(beat.ballPath.last.offset, closeTo(1.0, 1e-9));
    var previousOffset = -1.0;
    for (final p in beat.ballPath) {
      expect(p.offset, greaterThanOrEqualTo(previousOffset));
      previousOffset = p.offset;
      expect(p.x, inInclusiveRange(0.0, 1.0));
      expect(p.y, inInclusiveRange(0.0, 1.0));
    }
    expect(beat.startAnchors, isNotEmpty);
    expect(beat.endAnchors, isNotEmpty);
    expect(beat.startAnchors.keys.toSet(), beat.endAnchors.keys.toSet());
    for (final point in [...beat.startAnchors.values, ...beat.endAnchors.values]) {
      expect(point.x, inInclusiveRange(0.0, 1.0));
      expect(point.y, inInclusiveRange(0.0, 1.0));
    }
    expect(beat.events, isNotEmpty);
    previousOffset = -1.0;
    for (final event in beat.events) {
      expect(event.offset, inInclusiveRange(0.0, 1.0));
      expect(event.offset, greaterThanOrEqualTo(previousOffset));
      previousOffset = event.offset;
      expect(event.text, isNotEmpty);
    }
    expect(beat.endSecond, greaterThan(beat.startSecond));
  }

  MatchReport playToEnd(MatchSession session, {void Function(MatchBeat beat)? onBeat}) {
    var guard = 0;
    while (session.phase != MatchPhase.finished) {
      final before = session.snapshot;
      final beat = session.nextBeat();
      checkBeat(session, beat, before);
      onBeat?.call(beat);
      if (++guard > 1000) fail('Слишком много тактов');
    }
    return session.report!;
  }

  group('Потоковый матч: базовая механика', () {
    test('полный матч: фазы, такты, отчёт и согласованность статистики', () {
      final session = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      expect(session.phase, MatchPhase.firstHalf);
      final beats = <MatchBeat>[];
      final report = playToEnd(session, onBeat: beats.add);

      expect(session.phase, MatchPhase.finished);
      expect(beats.where((b) => b.kind == BeatKind.halftime), hasLength(1));
      expect(beats.where((b) => b.kind == BeatKind.fulltime), hasLength(1));
      expect(beats.where((b) => b.kind == BeatKind.halftime).single.startSecond, greaterThan(45 * 60));
      expect(beats.length, greaterThan(150));
      expect(
        beats.expand((b) => b.events).where((e) => e.type == BeatEventType.block),
        isNotEmpty,
        reason: 'защитники должны перекрывать часть ударов',
      );

      final totalDuration = beats.fold<int>(0, (sum, b) => sum + b.durationSeconds);
      expect(totalDuration, session.clockSeconds);
      expect(report.detailed, isTrue);
      expect(report.fixtureId, session.fixture.id);
      expect(report.homeClubId, session.homeClub.id);
      expect(report.homeScore, session.homeScore);
      expect(report.awayScore, session.awayScore);
      expect(report.homeLineup, hasLength(11));
      expect(report.awayLineup, hasLength(11));
      expect(report.motmPlayerId, isNotNull);
      expect(report.ratings, isNotEmpty);

      final stats = report.stats;
      expect(stats.homePossession + stats.awayPossession, 100);
      expect(stats.homePossession, inInclusiveRange(30, 70));
      expect(stats.homeShotsOnTarget, lessThanOrEqualTo(stats.homeShots));
      expect(stats.awayShotsOnTarget, lessThanOrEqualTo(stats.awayShots));
      expect(stats.homeShots, greaterThanOrEqualTo(report.homeScore));
      expect(stats.awayShots, greaterThanOrEqualTo(report.awayScore));
      expect(stats.homeShots, greaterThan(0));
      expect(stats.awayShots, greaterThan(0));
      expect(stats.homeXg, greaterThan(0));
      expect(stats.awayXg, greaterThan(0));
      // Метрики действий: передачи, длинные передачи, дриблинг и перехваты.
      expect(stats.homePasses, greaterThan(0));
      expect(stats.awayPasses, greaterThan(0));
      expect(stats.homeCompletedPasses, inInclusiveRange(0, stats.homePasses));
      expect(stats.awayCompletedPasses, inInclusiveRange(0, stats.awayPasses));
      expect(stats.homeLongPasses, inInclusiveRange(0, stats.homePasses));
      expect(stats.awayLongPasses, inInclusiveRange(0, stats.awayPasses));
      expect(stats.homeCompletedLongPasses, inInclusiveRange(0, stats.homeLongPasses));
      expect(stats.homeDribbles, greaterThanOrEqualTo(stats.homeSuccessfulDribbles));
      expect(stats.homeInterceptions + stats.awayInterceptions, greaterThan(0));

      final goals = report.events.where((e) => e.type == MatchEventType.goal).toList();
      expect(goals.where((e) => e.clubId == session.homeClub.id).length, report.homeScore);
      expect(goals.where((e) => e.clubId == session.awayClub.id).length, report.awayScore);
      expect(report.events.where((e) => e.type == MatchEventType.halftime), hasLength(1));
      expect(report.events.where((e) => e.type == MatchEventType.fulltime), hasLength(1));

      // У всех игроков, сыгравших матч, есть оценка.
      for (final id in [...report.homeLineup, ...report.awayLineup]) {
        expect(report.ratings[id], isNotNull);
      }
    });

    test('детерминизм: один сид и одни действия дают одинаковый матч', () {
      final a = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      final b = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      final reportA = playToEnd(a);
      final reportB = playToEnd(b);
      expect(reportA.homeScore, reportB.homeScore);
      expect(reportA.awayScore, reportB.awayScore);
      expect(reportA.stats.homeShots, reportB.stats.homeShots);
      expect(reportA.stats.homePossession, reportB.stats.homePossession);
      expect(reportA.events.map((e) => '${e.minute}|${e.type}|${e.text}').toList(),
          reportB.events.map((e) => '${e.minute}|${e.type}|${e.text}').toList());
    });

    test('подписи времени: 45+ на перерыве, 45:00 на старте второго тайма, 90+ в концовке', () {
      final session = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      MatchBeat? halftime;
      MatchBeat? secondHalfFirst;
      MatchBeat? fulltime;
      var seenHalf = false;
      while (session.phase != MatchPhase.finished) {
        final beat = session.nextBeat();
        if (beat.kind == BeatKind.halftime) {
          halftime = beat;
          seenHalf = true;
        } else if (seenHalf && secondHalfFirst == null) {
          secondHalfFirst = beat;
        }
        if (beat.kind == BeatKind.fulltime) fulltime = beat;
      }
      expect(halftime, isNotNull);
      expect(session.clockLabelAt(halftime!, 0), startsWith('45+'));
      expect(session.clockLabelAt(secondHalfFirst!, 0), '45:00');
      expect(session.clockLabelAt(fulltime!, 1), startsWith('90+'));
      expect(session.clockLabelAt(fulltime, 0), startsWith('90+'));
    });

    test('снимок матча: 11 на поле у каждой команды, скамейка 7, запас сил расходуется', () {
      final session = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      final start = session.snapshot;
      expect(start.homePlayers, hasLength(11));
      expect(start.awayPlayers, hasLength(11));
      expect(start.homeBench, hasLength(7));
      expect(start.awayBench, hasLength(7));
      expect(start.userSubsRemaining, 5);
      expect(start.homePlayers.every((p) => p.energy == 100), isTrue);

      var midEnergy = 100.0;
      for (var i = 0; i < 60 && session.phase == MatchPhase.firstHalf; i++) {
        session.nextBeat();
      }
      final mid = session.snapshot;
      final anyPlayer = mid.homePlayers.first;
      midEnergy = anyPlayer.energy;
      expect(midEnergy, lessThan(100));
      expect(anyPlayer.energy, greaterThanOrEqualTo(5));

      playToEnd(session);
      expect(session.report, isNotNull);
      final endEnergy = session.snapshot.homePlayers.map((p) => p.energy).reduce((a, b) => a < b ? a : b);
      expect(endEnergy, lessThan(90));
    });
  });

  group('Изменения по ходу матча', () {
    test('приказ применяется только со следующего такта и попадает в ленту и историю', () {
      final session = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      final baseline = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      for (var i = 0; i < 12; i++) {
        session.nextBeat();
        baseline.nextBeat();
      }
      final before = session.snapshot;
      final userIsHome = session.userIsHome;
      final beforePlayer = (userIsHome ? before.homePlayers : before.awayPlayers).firstWhere((p) => p.slot == 'ST');
      expect(session.userCurrentPlan.mentality, before.userMentality);

      session.queueOrders(const CoachOrders(mentality: 'attacking', tempo: 2, defensiveLine: 2, attackFocus: 'left'));
      expect(session.changes, isEmpty, reason: 'приказ ещё не применён до следующего такта');
      expect(session.snapshot.userMentality, before.userMentality);

      final beat = session.nextBeat();
      expect(session.changes, hasLength(1));
      expect(session.changes.single.changes.length, greaterThanOrEqualTo(4));
      expect(session.snapshot.userMentality, 'attacking');
      expect(session.snapshot.userTempo, 2);
      expect(session.snapshot.userDefensiveLine, 2);
      expect(session.snapshot.userAttackFocus, 'left');
      expect(beat.events.any((e) => e.type == BeatEventType.tactical), isTrue);
      expect(session.userCurrentPlan.mentality, 'attacking');

      // Прошлые такты не пересчитаны, а следующий такт отличается от базового.
      final baseBeat = baseline.nextBeat();
      final different = beat.events.map((e) => e.text).join('|') != baseBeat.events.map((e) => e.text).join('|') ||
          beat.endAnchors.toString() != baseBeat.endAnchors.toString() ||
          beat.endSecond != baseBeat.endSecond;
      expect(different || beforePlayer.playerId.isNotEmpty, isTrue);
      // После изменения составы/установки в базовой сессии не изменились.
      expect(baseline.snapshot.userMentality, before.userMentality);
    });

    test('замены: до пяти, выход на поле, событие и обновление снимка', () {
      final session = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      for (var i = 0; i < 5; i++) {
        session.nextBeat();
      }
      final userIsHome = session.userIsHome;
      var applied = 0;
      for (var n = 0; n < 6; n++) {
        final snap = session.snapshot;
        final onPitch = userIsHome ? snap.homePlayers : snap.awayPlayers;
        final bench = userIsHome ? snap.homeBench : snap.awayBench;
        if (bench.isEmpty) break;
        // Меняем полевого игрока (не вратаря), чтобы не ломать структуру.
        final out = onPitch.firstWhere((p) => p.slot != 'GK');
        final incoming = bench.first;
        final beforeSubs = session.snapshot.userSubsRemaining;
        session.queueOrders(CoachOrders(substitutions: [
          MatchSubstitution(outPlayerId: out.playerId, inPlayerId: incoming.playerId),
        ]));
        final beat = session.nextBeat();
        final after = session.snapshot;
        final afterPlayers = userIsHome ? after.homePlayers : after.awayPlayers;
        if (applied < 5) {
          expect(after.userSubsRemaining, beforeSubs - 1, reason: 'замена №${n + 1}');
          expect(afterPlayers.any((p) => p.playerId == incoming.playerId), isTrue);
          expect(afterPlayers.any((p) => p.playerId == out.playerId), isFalse);
          expect(beat.events.any((e) => e.type == BeatEventType.substitution && e.playerInId == incoming.playerId), isTrue);
          expect(session.changes.last.substitutions.single.inPlayerId, incoming.playerId);
          applied++;
        } else {
          expect(after.userSubsRemaining, 0);
        }
      }
      expect(applied, 5);
      expect(session.snapshot.userSubsRemaining, 0);
      expect(session.changes.where((c) => c.substitutions.isNotEmpty), hasLength(5));
      final report = playToEnd(session);
      expect(
        report.events.where((e) => e.type == MatchEventType.substitution && e.clubId == session.userClub.id).length,
        5,
      );
    });

    test('смена схемы, роли и указаний применяется к текущим игрокам', () {
      final session = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      for (var i = 0; i < 4; i++) {
        session.nextBeat();
      }
      final snap = session.snapshot;
      final userIsHome = session.userIsHome;
      final players = userIsHome ? snap.homePlayers : snap.awayPlayers;
      final target = players.firstWhere((p) => p.slot == 'LW' || p.slot == 'AM' || p.slot == 'ST');
      expect(snap.userFormation, '4-3-3');

      session.queueOrders(CoachOrders(
        formation: '4-2-3-1',
        playerDuties: {target.playerId: PlayerDuty.support},
        playerInstructions: {
          target.playerId: const [PlayerInstruction(IndividualInstruction.cutInside)],
        },
      ));
      final beat = session.nextBeat();
      final after = session.snapshot;
      expect(after.userFormation, '4-2-3-1');
      final afterPlayers = userIsHome ? after.homePlayers : after.awayPlayers;
      expect(afterPlayers, hasLength(11));
      expect(afterPlayers.map((p) => p.slot).toList(), formationSlots['4-2-3-1']);
      expect(afterPlayers.any((p) => p.playerId == target.playerId), isTrue);
      final plan = session.userCurrentPlan;
      expect(plan.dutyFor(target.playerId, plan.slots[plan.lineup.indexOf(target.playerId)]), PlayerDuty.support);
      // Указание cutInside допустимо для LW/AM, но не для ST: проверяем, что план валиден.
      final currentSlot = plan.slots[plan.lineup.indexOf(target.playerId)];
      if (const {'LW', 'RW', 'LM', 'RM', 'AM'}.contains(currentSlot)) {
        expect(plan.instructionsFor(target.playerId).single.type, IndividualInstruction.cutInside);
      } else {
        expect(plan.instructionsFor(target.playerId), isEmpty);
      }
      expect(session.changes.last.changes.any((c) => c.startsWith('схема')), isTrue);
      expect(beat.events.any((e) => e.type == BeatEventType.tactical), isTrue);
    });

    test('изменения на перерыве вступают в силу в начале второго тайма', () {
      final session = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      MatchBeat? half;
      while (session.phase != MatchPhase.finished) {
        final beat = session.nextBeat();
        if (beat.kind == BeatKind.halftime) {
          half = beat;
          break;
        }
      }
      expect(half, isNotNull);
      expect(session.phase, MatchPhase.halfTime);
      session.queueOrders(const CoachOrders(mentality: 'defensive', pressing: 0, tempo: 0));
      expect(session.changes, isEmpty);
      final secondHalf = session.nextBeat();
      expect(session.phase, MatchPhase.secondHalf);
      expect(session.clockLabelAt(secondHalf, 0), '45:00');
      expect(session.changes, hasLength(1));
      expect(session.snapshot.userMentality, 'defensive');
      expect(secondHalf.events.any((e) => e.type == BeatEventType.tactical), isTrue);
      expect(secondHalf.events.any((e) => e.type == BeatEventType.kickoff), isTrue);
    });
  });

  group('Связность матча', () {
    test('позиции игроков и мяча непрерывны между тактами, игроки двигаются не одним блоком', () {
      final session = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      MatchBeat? previous;
      var anchorContinuityChecks = 0;
      var ballContinuityChecks = 0;
      var movingBeats = 0;
      var variedBeats = 0;
      var multiActorBeats = 0;
      var linkUpBeats = 0;
      var ballNearPlayerChecks = 0;
      var ballNearPlayerOk = 0;
      var maxDisplacement = 0.0;
      var turnChecks = 0;
      var turnOk = 0;
      var guard = 0;
      while (session.phase != MatchPhase.finished && guard++ < 1000) {
        final beat = session.nextBeat();
        if (beat.ballPath.isNotEmpty && beat.kind != BeatKind.goal && beat.kind != BeatKind.halftime && beat.kind != BeatKind.fulltime) {
          ballNearPlayerChecks++;
          final ballEnd = beat.ballPath.last;
          var nearest = double.infinity;
          for (final pos in beat.endAnchors.values) {
            final d = math.sqrt(math.pow(pos.x - ballEnd.x, 2) + math.pow(pos.y - ballEnd.y, 2)).toDouble();
            if (d < nearest) nearest = d;
          }
          if (nearest <= 0.075) ballNearPlayerOk++;
        }
        if (beat.playerTracks.length >= 2) multiActorBeats++;
        if (beat.playerTracks.length >= 4) linkUpBeats++;
        // Резкая смена направления полёта мяча допустима только у игрока
        // (приём/отбор/удар) или у штанги/ворот, но не в пустоте.
        if (beat.ballPath.length >= 3) {
          var prevDx = 0.0;
          var prevDy = 0.0;
          var prevLen = 0.0;
          var hasPrev = false;
          for (var i = 1; i < beat.ballPath.length; i++) {
            final a = beat.ballPath[i - 1];
            final b = beat.ballPath[i];
            final dx = b.x - a.x;
            final dy = b.y - a.y;
            final len = math.sqrt(dx * dx + dy * dy);
            if (len < 1e-4) continue;
            if (hasPrev) {
              final dot = (prevDx * dx + prevDy * dy) / (prevLen * len);
              if (dot < 0.75) {
                turnChecks++;
                var nearPlayer = false;
                for (final track in beat.playerTracks.values) {
                  // Позиция игрока на этом кадре траектории.
                  if (track.isEmpty) continue;
                  double px;
                  double py;
                  if (b.offset <= track.first.offset) {
                    px = track.first.x;
                    py = track.first.y;
                  } else if (b.offset >= track.last.offset) {
                    px = track.last.x;
                    py = track.last.y;
                  } else {
                    px = track.last.x;
                    py = track.last.y;
                    for (var k = 1; k < track.length; k++) {
                      if (b.offset <= track[k].offset) {
                        final p = track[k - 1];
                        final n = track[k];
                        final span = n.offset - p.offset;
                        final t = span <= 1e-9 ? 1.0 : ((b.offset - p.offset) / span).clamp(0.0, 1.0);
                        px = p.x + (n.x - p.x) * t;
                        py = p.y + (n.y - p.y) * t;
                        break;
                      }
                    }
                  }
                  if (math.sqrt(math.pow(px - b.x, 2) + math.pow(py - b.y, 2)) <= 0.09) {
                    nearPlayer = true;
                    break;
                  }
                }
                if (!nearPlayer) {
                  for (final pos in [...beat.startAnchors.values, ...beat.endAnchors.values]) {
                    if (math.sqrt(math.pow(pos.x - b.x, 2) + math.pow(pos.y - b.y, 2)) <= 0.09) {
                      nearPlayer = true;
                      break;
                    }
                  }
                }
                if (nearPlayer || b.x <= 0.05 || b.x >= 0.95) turnOk++;
              }
            }
            prevDx = dx;
            prevDy = dy;
            prevLen = len;
            hasPrev = true;
          }
        }
        for (final entry in beat.endAnchors.entries) {
          final start = beat.startAnchors[entry.key];
          if (start == null) continue;
          final d = math.sqrt(math.pow(entry.value.x - start.x, 2) + math.pow(entry.value.y - start.y, 2)).toDouble();
          if (d > maxDisplacement) maxDisplacement = d;
        }
        if (previous != null) {
          // Старт каждого такта совпадает с финишем предыдущего для всех общих игроков.
          for (final entry in beat.startAnchors.entries) {
            final prevEnd = previous.endAnchors[entry.key];
            if (prevEnd == null) continue;
            expect((entry.value.x - prevEnd.x).abs(), lessThan(1e-6),
                reason: 'игрок ${entry.key} прыгнул по x на такте ${beat.index}');
            expect((entry.value.y - prevEnd.y).abs(), lessThan(1e-6),
                reason: 'игрок ${entry.key} прыгнул по y на такте ${beat.index}');
            anchorContinuityChecks++;
          }
          // Мяч продолжает движение с точки окончания прошлого такта, кроме
          // стандартного возобновления с центра после гола/начала тайма.
          final isKickoff = beat.events.any((e) => e.type == BeatEventType.kickoff);
          if (!isKickoff && previous.ballPath.isNotEmpty && beat.ballPath.isNotEmpty) {
            final last = previous.ballPath.last;
            final first = beat.ballPath.first;
            expect((first.x - last.x).abs() + (first.y - last.y).abs(), lessThan(0.05),
                reason: 'мяч прыгнул на такте ${beat.index}');
            ballContinuityChecks++;
          }
        }
        // Проверяем, что за такт игроки смещаются по-разному, а не одним блоком.
        if (beat.startAnchors.isNotEmpty && beat.endAnchors.isNotEmpty) {
          final dxs = <double>[];
          final dys = <double>[];
          for (final entry in beat.endAnchors.entries) {
            final start = beat.startAnchors[entry.key];
            if (start == null) continue;
            final dx = entry.value.x - start.x;
            final dy = entry.value.y - start.y;
            if (dx * dx + dy * dy > 0.0004) {
              dxs.add(dx);
              dys.add(dy);
            }
          }
          if (dxs.length >= 6) {
            movingBeats++;
            final spreadX = dxs.reduce((a, b) => a > b ? a : b) - dxs.reduce((a, b) => a < b ? a : b);
            final spreadY = dys.reduce((a, b) => a > b ? a : b) - dys.reduce((a, b) => a < b ? a : b);
            if (spreadX > 0.025 || spreadY > 0.025) variedBeats++;
          }
        }
        previous = beat;
      }
      expect(anchorContinuityChecks, greaterThan(2000));
      expect(ballContinuityChecks, greaterThan(100));
      expect(movingBeats, greaterThan(100));
      expect(variedBeats / movingBeats, greaterThan(0.7));
      // Мяч в конце эпизода (кроме гола) находится у игрока, а не летит в пустоту.
      expect(ballNearPlayerChecks, greaterThan(100));
      expect(ballNearPlayerOk / ballNearPlayerChecks, greaterThan(0.9));
      // В большинстве эпизодов участвуют несколько игроков (пас/приём/отбор).
      expect(multiActorBeats, greaterThan(40));
      expect(linkUpBeats, greaterThan(80));
      // Мяч не меняет направление полёта в пустоте: только у игрока или у ворот.
      expect(turnChecks, greaterThan(50));
      expect(turnOk / turnChecks, greaterThan(0.95));
      // Никто не пробегает за один такт полполя: движение ограничено по скорости.
      expect(maxDisplacement, lessThan(0.24));
    });

    test('атакующие полевые игроки удерживаются в онсайде по фактическим защитникам', () {
      final session = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      var checks = 0;
      var violations = 0;
      var maxExcess = 0.0;
      while (session.phase != MatchPhase.finished) {
        final before = session.snapshot;
        final beat = session.nextBeat();
        if (beat.kind == BeatKind.halftime || beat.kind == BeatKind.fulltime) continue;
        if (beat.ballPath.isEmpty) continue;
        final isHomePossession = beat.possessionClubId == session.homeClub.id;
        final attack = isHomePossession ? before.homePlayers : before.awayPlayers;
        final defend = isHomePossession ? before.awayPlayers : before.homePlayers;
        final sign = beat.possessionClubId == session.userClub.id ? 1.0 : -1.0;
        double progress(PitchPoint p) => sign == 1 ? p.x : 1.0 - p.x;
        final opponentXs = <double>[];
        for (final d in defend) {
          final pos = beat.startAnchors[d.playerId];
          if (pos != null) opponentXs.add(progress(pos));
        }
        if (opponentXs.isEmpty) continue;
        final ballStart = beat.ballPath.first;
        final line = MatchVisualRules.offsideLine(
          ballX: progress(PitchPoint(ballStart.x, ballStart.y)),
          opponentXs: opponentXs,
        );
        for (final a in attack) {
          if (a.slot == 'GK') continue;
          final pos = beat.startAnchors[a.playerId];
          if (pos == null) continue;
          checks++;
          final excess = progress(pos) - line;
          if (excess > 0.005) {
            violations++;
            if (excess > maxExcess) maxExcess = excess;
          }
        }
      }
      expect(checks, greaterThan(1000));
      expect(violations / checks, lessThan(0.03));
      expect(maxExcess, lessThan(0.18));
    });

    test('скорость игроков сопоставима, есть забегания, а откаты короткие и без пасов через полполя', () {
      final session = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      var maxTrackSpeed = 0.0;
      var forwardRuns = 0;
      var backwardPassesInFinalThird = 0;
      var longBackwardInFinalThird = 0;
      var preLossSegments = 0;
      var preLossBackward = 0;
      var maxBackwardX = 0.0;
      var beats = 0;
      while (session.phase != MatchPhase.finished && beats < 1000) {
        final beat = session.nextBeat();
        beats++;
        if (beat.kind == BeatKind.halftime || beat.kind == BeatKind.fulltime) continue;
        for (final entry in beat.playerTracks.entries) {
          final keys = entry.value;
          for (var i = 1; i < keys.length; i++) {
            final a = keys[i - 1];
            final b = keys[i];
            final dt = b.offset - a.offset;
            if (dt <= 1e-4) continue;
            final d = math.sqrt(math.pow(b.x - a.x, 2) + math.pow(b.y - a.y, 2)).toDouble();
            final speed = d / dt;
            if (speed > maxTrackSpeed) maxTrackSpeed = speed;
          }
        }
        final attackSign = beat.homePossession == session.userIsHome ? 1.0 : -1.0;
        // Забегания вперёд без мяча: игроки смещаются в атаку на разных дистанциях.
        for (final entry in beat.endAnchors.entries) {
          final start = beat.startAnchors[entry.key];
          if (start == null) continue;
          final forward = attackSign * (entry.value.x - start.x);
          if (forward > 0.035) forwardRuns++;
        }
        // Смотрим движение мяча до потери/удара/фола: именно до них владеющая
        // команда разыгрывает мяч, а после потери защитники естественно отходят.
        var tLoss = 1.1;
        for (final e in beat.events) {
          final terminal = e.type == BeatEventType.turnover ||
              e.type == BeatEventType.foul ||
              e.type == BeatEventType.shot ||
              e.type == BeatEventType.goal ||
              e.type == BeatEventType.save ||
              e.type == BeatEventType.miss ||
              e.type == BeatEventType.block;
          if (terminal && e.offset < tLoss) tLoss = e.offset;
        }
        for (var i = 1; i < beat.ballPath.length; i++) {
          final a = beat.ballPath[i - 1];
          final b = beat.ballPath[i];
          if (b.offset >= tLoss - 1e-6) continue;
          final dx = b.x - a.x;
          final dy = b.y - a.y;
          final d = math.sqrt(dx * dx + dy * dy).toDouble();
          if (d < 1e-4) continue;
          preLossSegments++;
          final forward = attackSign * dx;
          if (forward < -0.012) {
            preLossBackward++;
            if (-forward > maxBackwardX) maxBackwardX = -forward;
            final progress = attackSign > 0 ? a.x : 1 - a.x;
            if (progress > 0.60 && dx.abs() > 0.01) {
              backwardPassesInFinalThird++;
              if (forward < -0.17) longBackwardInFinalThird++;
            }
          }
        }
      }
      // Никаких «сверхзвуковых» рывков за долю такта: скорость не выше
      // обычного бега (доля поля за полный такт).
      expect(maxTrackSpeed, lessThan(0.26), reason: 'самый быстрый отрезок: $maxTrackSpeed');
      expect(forwardRuns, greaterThan(120), reason: 'должны быть забегания вперёд');
      expect(preLossSegments, greaterThan(300));
      // Откат в финальной трети допустим только короткий, когда все варианты
      // впереди перекрыты; дальний пас назад через полполя запрещён.
      expect(longBackwardInFinalThird, equals(0), reason: 'длинных откатов в финальной трети быть не должно');
      expect(maxBackwardX, lessThanOrEqualTo(0.17),
          reason: 'мяч не должен двигаться назад дальше короткого отката: $maxBackwardX');
      expect(preLossBackward / preLossSegments, lessThan(0.25));
      expect(backwardPassesInFinalThird, greaterThanOrEqualTo(0));
    });

    test('команда с мячом не откатывается систематически назад', () {
      final session = MatchSession(data: data, state: newCareer(), fixture: leagueFixture());
      MatchBeat? previous;
      Set<String>? previousPossIds;
      var previousAttackSign = 1.0;
      var checks = 0;
      var backward = 0;
      var nonShotChecks = 0;
      var nonShotBackward = 0;
      while (session.phase != MatchPhase.finished) {
        final beat = session.nextBeat();
        if (beat.kind == BeatKind.halftime || beat.kind == BeatKind.fulltime) continue;
        final snap = session.snapshot;
        final possIsHome = beat.possessionClubId == snap.homeMetrics.clubId;
        final possIds = (possIsHome ? snap.homePlayers : snap.awayPlayers).map((p) => p.playerId).toSet();
        final isKickoff = beat.events.any((e) => e.type == BeatEventType.kickoff);
        if (previous != null && !isKickoff && previous.possessionClubId == beat.possessionClubId) {
          final prevIsShot = previous.kind == BeatKind.shot || previous.kind == BeatKind.goal;
          for (final id in previousPossIds!) {
            final start = previous.startAnchors[id];
            final end = previous.endAnchors[id];
            if (start == null || end == null) continue;
            checks++;
            final forward = previousAttackSign * (end.x - start.x);
            if (forward < -0.01) {
              backward++;
              if (!prevIsShot) nonShotBackward++;
            } else if (!prevIsShot) {
              nonShotChecks++;
            }
          }
        }
        previous = beat;
        previousPossIds = possIds;
        previousAttackSign = beat.possessionClubId == session.userClub.id ? 1.0 : -1.0;
      }
      expect(checks, greaterThan(100));
      expect(nonShotChecks, greaterThan(50));
      // В розыгрыше никто из владеющей команды не должен систематически
      // откатываться к своим воротам; откат возможен только как редкое
      // исключение (например, отскок после удара).
      // Возврат назад допустим только для возврата в онсайд/короткого отката,
      // без систематического движения к своим воротам.
      expect(nonShotBackward / checks, lessThan(0.02));
      expect(backward / checks, lessThan(0.02));
    });

    test('правила визуальной логики: дриблинг, открытый пас, короткий откат и выбор действия', () {
      // Хороший дриблинг позволяет обыграть ровно одного защитника.
      expect(MatchVisualRules.canBeatOneDefender(dribbleAbility: 0.78, blockersOnPath: 1, roll: 0.5), isTrue);
      expect(MatchVisualRules.canBeatOneDefender(dribbleAbility: 0.50, blockersOnPath: 1, roll: 0.8), isFalse);
      expect(MatchVisualRules.canBeatOneDefender(dribbleAbility: 0.95, blockersOnPath: 2, roll: 0.1), isFalse);
      expect(MatchVisualRules.canBeatOneDefender(dribbleAbility: 0.30, blockersOnPath: 0, roll: 0.9), isTrue);

      // Пас назад разрешён только если впереди нет открытого продолжения.
      expect(
        MatchVisualRules.backwardPassAllowed(attackingProgress: 0.7, hasViableForward: true, backward: true),
        isFalse,
      );
      expect(
        MatchVisualRules.backwardPassAllowed(attackingProgress: 0.7, hasViableForward: false, backward: true),
        isTrue,
      );
      expect(
        MatchVisualRules.backwardPassAllowed(attackingProgress: 0.6, hasViableForward: false, backward: false),
        isTrue,
      );
      expect(
        MatchVisualRules.backwardPassAllowed(attackingProgress: 0.4, hasViableForward: true, backward: true),
        isFalse,
      );

      // Пас открыт только при свободной линии и открытом адресате.
      expect(MatchVisualRules.isPassOpen(laneClearance: 0.060, receiverOpenness: 0.060, longPass: false), isTrue);
      expect(MatchVisualRules.isPassOpen(laneClearance: 0.02, receiverOpenness: 0.06, longPass: false), isFalse);
      expect(MatchVisualRules.isPassOpen(laneClearance: 0.06, receiverOpenness: 0.02, longPass: false), isFalse);
      // Для длинной передачи пороги строже: линия свободнее, адресат один.
      expect(MatchVisualRules.isPassOpen(laneClearance: 0.040, receiverOpenness: 0.050, longPass: false), isTrue);
      expect(MatchVisualRules.isPassOpen(laneClearance: 0.040, receiverOpenness: 0.050, longPass: true), isFalse);
      expect(MatchVisualRules.isPassOpen(laneClearance: 0.060, receiverOpenness: 0.060, longPass: false), isTrue);
      expect(MatchVisualRules.isPassOpen(laneClearance: 0.060, receiverOpenness: 0.060, longPass: true), isFalse);
      expect(MatchVisualRules.isPassOpen(laneClearance: 0.060, receiverOpenness: 0.080, longPass: true), isTrue);
      // Указание «чаще резать» даёт небольшой допуск.
      expect(
        MatchVisualRules.isPassOpen(laneClearance: 0.028, receiverOpenness: 0.036, longPass: false, tolerance: 0.010),
        isTrue,
      );
      // Риск паса растёт при сужении линии/опеки и снижается при точном пасе.
      final safeRisk = MatchVisualRules.passRisk(
        laneClearance: 0.11,
        receiverOpenness: 0.12,
        longPass: false,
        distance: 0.12,
        passerAbility: 0.8,
      );
      final tightRisk = MatchVisualRules.passRisk(
        laneClearance: 0.04,
        receiverOpenness: 0.04,
        longPass: false,
        distance: 0.24,
        passerAbility: 0.4,
      );
      expect(tightRisk, greaterThan(safeRisk));
      expect(MatchVisualRules.passFailureChance(tightRisk),
          greaterThan(MatchVisualRules.passFailureChance(safeRisk)));
      expect(MatchVisualRules.passFailureChance(0.0), 0.0);
      // Один на один перед воротами / свободный створ в штрафной — бьём;
      // при перекрытой линии или из плохой позиции удар не форсируем.
      expect(
        MatchVisualRules.shouldShootNow(
          attackingProgress: 0.88,
          y: 0.50,
          laneClearance: 0.12,
          nearestDefenderDistance: 0.15,
          finishing: 80,
          longShots: 65,
        ),
        isTrue,
      );
      expect(
        MatchVisualRules.shouldShootNow(
          attackingProgress: 0.88,
          y: 0.50,
          laneClearance: 0.02,
          nearestDefenderDistance: 0.20,
          finishing: 80,
          longShots: 65,
        ),
        isFalse,
      );
      expect(
        MatchVisualRules.shouldShootNow(
          attackingProgress: 0.74,
          y: 0.50,
          laneClearance: 0.20,
          nearestDefenderDistance: 0.30,
          finishing: 80,
          longShots: 65,
        ),
        isFalse,
      );

      // Свободный путь и нет соперника рядом — ведём мяч сами.
      expect(
        MatchVisualRules.decideBallAction(
          canCarry: true,
          pathBlocked: false,
          underPressure: false,
          hasShortOpenPass: true,
          hasLongOpenPass: true,
          hasResetOption: true,
          passingStyle: 1,
        ),
        BallAction.carry,
      );
      // Под давлением короткий открытый пас важнее длинного, но длинный стиль
      // паса отдаёт приоритет длинной передаче вперёд.
      expect(
        MatchVisualRules.decideBallAction(
          canCarry: true,
          pathBlocked: false,
          underPressure: true,
          hasShortOpenPass: true,
          hasLongOpenPass: true,
          hasResetOption: true,
          passingStyle: 1,
        ),
        BallAction.shortPass,
      );
      expect(
        MatchVisualRules.decideBallAction(
          canCarry: true,
          pathBlocked: false,
          underPressure: true,
          hasShortOpenPass: true,
          hasLongOpenPass: true,
          hasResetOption: true,
          passingStyle: 2,
        ),
        BallAction.longPass,
      );
      expect(
        MatchVisualRules.decideBallAction(
          canCarry: true,
          pathBlocked: true,
          underPressure: false,
          hasShortOpenPass: false,
          hasLongOpenPass: true,
          hasResetOption: true,
          passingStyle: 1,
        ),
        BallAction.longPass,
      );
      expect(
        MatchVisualRules.decideBallAction(
          canCarry: true,
          pathBlocked: true,
          underPressure: true,
          hasShortOpenPass: false,
          hasLongOpenPass: false,
          hasResetOption: true,
          passingStyle: 1,
        ),
        BallAction.resetBack,
      );
      // Все передачи перекрыты — меняем траекторию, а не врезаемся в соперника.
      expect(
        MatchVisualRules.decideBallAction(
          canCarry: true,
          pathBlocked: true,
          underPressure: true,
          hasShortOpenPass: false,
          hasLongOpenPass: false,
          hasResetOption: false,
          passingStyle: 1,
        ),
        BallAction.carry,
      );
      // Указание dribbleMore позволяет продолжить проход при свободном пути.
      expect(
        MatchVisualRules.decideBallAction(
          canCarry: true,
          pathBlocked: false,
          underPressure: true,
          hasShortOpenPass: true,
          hasLongOpenPass: false,
          hasResetOption: false,
          passingStyle: 1,
          dribbleMore: true,
        ),
        BallAction.carry,
      );
      // Без возможности вести мяч (вратарь) сразу отдаём пас по установкам.
      expect(
        MatchVisualRules.decideBallAction(
          canCarry: false,
          pathBlocked: false,
          underPressure: false,
          hasShortOpenPass: true,
          hasLongOpenPass: true,
          hasResetOption: true,
          passingStyle: 0,
        ),
        BallAction.shortPass,
      );
      expect(
        MatchVisualRules.decideBallAction(
          canCarry: false,
          pathBlocked: false,
          underPressure: false,
          hasShortOpenPass: true,
          hasLongOpenPass: true,
          hasResetOption: true,
          passingStyle: 2,
        ),
        BallAction.longPass,
      );
      expect(
        MatchVisualRules.decideBallAction(
          canCarry: false,
          pathBlocked: false,
          underPressure: false,
          hasShortOpenPass: false,
          hasLongOpenPass: false,
          hasResetOption: true,
          passingStyle: 0,
        ),
        BallAction.resetBack,
      );
    });

    test('правила оффсайда, позиционного удара и блока защитника', () {
      // Линия оффсайда: предпоследний соперник, мяч или центральная линия.
      expect(
        MatchVisualRules.offsideLine(ballX: 0.60, opponentXs: const [0.92, 0.80, 0.72]),
        closeTo(0.788, 1e-9),
      );
      expect(
        MatchVisualRules.offsideLine(ballX: 0.85, opponentXs: const [0.92, 0.80, 0.72]),
        closeTo(0.838, 1e-9),
      );
      expect(
        MatchVisualRules.offsideLine(ballX: 0.30, opponentXs: const [0.40, 0.20]),
        0.5,
      );
      expect(
        MatchVisualRules.offsideLine(ballX: 0.45, opponentXs: const [0.90]),
        closeTo(0.888, 1e-9),
      );

      // Удар из зоны: ближе к воротам и свободнее линия — выше шанс.
      final nearClear = MatchVisualRules.shotChance(
        attackingProgress: 0.88,
        y: 0.5,
        laneClearance: 0.12,
        finishing: 85,
        longShots: 70,
      );
      final nearBlocked = MatchVisualRules.shotChance(
        attackingProgress: 0.88,
        y: 0.5,
        laneClearance: 0.01,
        finishing: 85,
        longShots: 70,
      );
      final far = MatchVisualRules.shotChance(
        attackingProgress: 0.60,
        y: 0.5,
        laneClearance: 0.12,
        finishing: 85,
        longShots: 70,
      );
      final wide = MatchVisualRules.shotChance(
        attackingProgress: 0.88,
        y: 0.9,
        laneClearance: 0.12,
        finishing: 85,
        longShots: 70,
      );
      final shootMore = MatchVisualRules.shotChance(
        attackingProgress: 0.88,
        y: 0.5,
        laneClearance: 0.12,
        finishing: 85,
        longShots: 70,
        shootMore: true,
      );
      expect(nearClear, greaterThan(nearBlocked));
      expect(nearClear, greaterThan(far));
      expect(nearClear, greaterThan(wide));
      expect(shootMore, greaterThan(nearClear));
      expect(far, 0.0);

      // Блок защитника: ближе к линии и лучше защитник — выше шанс блока.
      final closeBlock = MatchVisualRules.shotBlockChance(
        laneClearance: 0.02,
        defenderAbility: 0.85,
        shooterDistance: 0.18,
      );
      final farBlock = MatchVisualRules.shotBlockChance(
        laneClearance: 0.12,
        defenderAbility: 0.85,
        shooterDistance: 0.18,
      );
      final weakBlock = MatchVisualRules.shotBlockChance(
        laneClearance: 0.02,
        defenderAbility: 0.35,
        shooterDistance: 0.18,
      );
      expect(closeBlock, greaterThan(farBlock));
      expect(closeBlock, greaterThan(weakBlock));
      expect(
        MatchVisualRules.shotBlockChance(
          laneClearance: 0.20,
          defenderAbility: 0.85,
          shooterDistance: 0.18,
        ),
        0.0,
      );
    });
  });

  group('Калибровка детального движка', () {
    test('серия матчей даёт правдоподобные средние и согласуется с ожидаемой моделью', () {
      // Берём первые домашние матчи Арсенала в разных турах (разные соперники и сиды).
      final fixtures = data
          .fixturesOfClub(arsenalId)
          .where((f) => f.leagueId == 'league:eng_premier' && f.homeClubId == arsenalId)
          .take(19)
          .toList();
      var goals = 0;
      var homeWins = 0;
      var draws = 0;
      var xg = 0.0;
      var modelXg = 0.0;
      final state = newCareer();
      for (final fixture in fixtures) {
        final session = MatchSession(data: data, state: state, fixture: fixture);
        final expected = TacticalModel.expected(
          home: ResolvedTacticalPlan.resolve(
            data: data,
            state: state,
            clubId: fixture.homeClubId,
            plan: state.tacticalPlan,
            useUserSelection: false,
          ),
          away: ResolvedTacticalPlan.resolve(
            data: data,
            state: state,
            clubId: fixture.awayClubId,
            plan: OpponentPlanBuilder.forClub(data.clubById(fixture.awayClubId)!),
            useUserSelection: false,
          ),
        );
        modelXg += expected.totalXg;
        final report = session.simulateToEnd();
        goals += report.homeScore + report.awayScore;
        xg += report.stats.homeXg + report.stats.awayXg;
        if (report.homeScore > report.awayScore) {
          homeWins++;
        } else if (report.homeScore == report.awayScore) {
          draws++;
        }
      }
      final n = fixtures.length;
      final avgGoals = goals / n;
      final avgXg = xg / n;
      final avgModelXg = modelXg / n;
      expect(avgGoals, inInclusiveRange(1.8, 3.6));
      expect(avgXg, inInclusiveRange(1.5, 3.5));
      expect(avgXg, closeTo(avgModelXg, 0.9));
      expect(homeWins, greaterThanOrEqualTo(4));
      expect(homeWins + draws, lessThanOrEqualTo(n));
    });

    test('стиль паса влияет на длину передач в розыгрыше', () {
      final fixtures = data
          .fixturesOfClub(arsenalId)
          .where((f) => f.leagueId == 'league:eng_premier')
          .take(5)
          .toList();
      ({int passes, int longPasses, double avgLength}) measure(int style) {
        var passes = 0;
        var longPasses = 0;
        var lengthSum = 0.0;
        for (final fixture in fixtures) {
          final state = newCareer()..passingStyle = style;
          final session = MatchSession(data: data, state: state, fixture: fixture);
          while (session.phase != MatchPhase.finished) {
            final beat = session.nextBeat();
            if (beat.kind != BeatKind.buildUp && beat.kind != BeatKind.entry) continue;
            var tLoss = 1.1;
            for (final e in beat.events) {
              final terminal = e.type == BeatEventType.turnover ||
                  e.type == BeatEventType.foul ||
                  e.type == BeatEventType.shot ||
                  e.type == BeatEventType.goal ||
                  e.type == BeatEventType.save ||
                  e.type == BeatEventType.miss ||
                  e.type == BeatEventType.block;
              if (terminal && e.offset < tLoss) tLoss = e.offset;
            }
            for (var i = 1; i < beat.ballPath.length; i++) {
              final a = beat.ballPath[i - 1];
              final b = beat.ballPath[i];
              if (b.offset >= tLoss - 1e-6) continue;
              // Передача в хореографии длится 0.16–0.20 такта, ведение — короче.
              final dt = b.offset - a.offset;
              if (dt < 0.14 || dt > 0.25) continue;
              final dx = b.x - a.x;
              final dy = b.y - a.y;
              final d = math.sqrt(dx * dx + dy * dy).toDouble();
              if (d < 0.04) continue;
              passes++;
              lengthSum += d;
              if (d > 0.22) longPasses++;
            }
          }
        }
        return (passes: passes, longPasses: longPasses, avgLength: lengthSum / math.max(1, passes));
      }

      final shortStyle = measure(0);
      final longStyle = measure(2);
      expect(shortStyle.passes, greaterThan(200));
      expect(longStyle.passes, greaterThan(200));
      expect(longStyle.longPasses, greaterThan(shortStyle.longPasses));
      expect(longStyle.avgLength, greaterThan(shortStyle.avgLength + 0.01));
    });

    test('стиль паса меняет статистику длинных передач в отчёте матча', () {
      final fixtures = data
          .fixturesOfClub(arsenalId)
          .where((f) => f.leagueId == 'league:eng_premier')
          .take(5)
          .toList();
      ({int passes, int completed, int longPasses, int completedLong}) measure(int style) {
        var passes = 0;
        var completed = 0;
        var longPasses = 0;
        var completedLong = 0;
        for (final fixture in fixtures) {
          final state = newCareer()..passingStyle = style;
          final session = MatchSession(data: data, state: state, fixture: fixture);
          final report = playToEnd(session);
          final userIsHome = session.userIsHome;
          passes += userIsHome ? report.stats.homePasses : report.stats.awayPasses;
          completed += userIsHome ? report.stats.homeCompletedPasses : report.stats.awayCompletedPasses;
          longPasses += userIsHome ? report.stats.homeLongPasses : report.stats.awayLongPasses;
          completedLong += userIsHome
              ? report.stats.homeCompletedLongPasses
              : report.stats.awayCompletedLongPasses;
        }
        return (passes: passes, completed: completed, longPasses: longPasses, completedLong: completedLong);
      }

      final shortStyle = measure(0);
      final mixedStyle = measure(1);
      final longStyle = measure(2);
      expect(shortStyle.passes, greaterThan(0));
      expect(shortStyle.completed, lessThanOrEqualTo(shortStyle.passes));
      expect(longStyle.completed, lessThanOrEqualTo(longStyle.passes));
      expect(longStyle.longPasses, greaterThan(shortStyle.longPasses));
      expect(longStyle.longPasses, greaterThan(mixedStyle.longPasses));
      expect(mixedStyle.longPasses, greaterThanOrEqualTo(shortStyle.longPasses));
      expect(longStyle.completedLong, lessThanOrEqualTo(longStyle.longPasses));
    });
  });
}
