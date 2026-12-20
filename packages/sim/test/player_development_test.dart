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
  late Directory root;
  late GameData base;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    root = _projectRoot();
    base = _loadData(root);
  });

  CareerState newCareer(GameData data) {
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 9,
    );
    state.formation = '4-3-3';
    return state;
  }

  group('Сравнение игроков под позицию', () {
    test('помощник выбирает подходящего под позицию и объясняет выбор', () {
      final data = base.cloneForCareer();
      final state = newCareer(data);
      final squad = data.playersOfClub(arsenalId);
      final winger = squad.firstWhere((p) => p.primaryPosition == 'RW' && p.overall >= 80);
      final centreBack = squad.firstWhere((p) => p.primaryPosition == 'CB' && p.overall >= 80);

      final asStriker = PlayerComparisonAdvisor.compare(
        data: data,
        state: state,
        first: winger,
        second: centreBack,
        position: 'ST',
      );
      expect(asStriker.preferredPlayerId, winger.id);
      expect(asStriker.summary, contains('Центральный нападающий'));
      expect(asStriker.reasonsForPreferred, isNotEmpty);
      expect(asStriker.reasonsForPreferred.any((line) => line.contains('Оценка на позиции')), isTrue);
      expect(asStriker.attributes, isNotEmpty);

      final asDefender = PlayerComparisonAdvisor.compare(
        data: data,
        state: state,
        first: winger,
        second: centreBack,
        position: 'CB',
      );
      expect(asDefender.preferredPlayerId, centreBack.id);
      expect(asDefender.summary, contains('Центральный защитник'));
    });

    test('сравнение объясняет переобучение для игрока вне позиции', () {
      final data = base.cloneForCareer();
      final state = newCareer(data);
      final squad = data.playersOfClub(arsenalId);
      final winger = squad.firstWhere((p) => p.primaryPosition == 'RW' && p.overall >= 80);
      final striker = squad.firstWhere((p) => p.primaryPosition == 'ST');
      final report = PlayerComparisonAdvisor.compare(
        data: data,
        state: state,
        first: winger,
        second: striker,
        position: 'ST',
      );
      expect(report.retrainNotes, isNotEmpty);
      expect(report.tacticalNotes, isNotEmpty);
    });
  });

  group('Переобучение игроков', () {
    test('вратаря нельзя переучить в нападающего, а нападающего во вратаря', () {
      final data = base.cloneForCareer();
      final state = newCareer(data);
      final squad = data.playersOfClub(arsenalId);
      final gk = squad.firstWhere((p) => p.primaryPosition == 'GK');
      final striker = squad.firstWhere((p) => p.primaryPosition == 'ST');

      final gkToSt = RetrainEngine.assess(data: data, state: state, player: gk, targetPosition: 'ST');
      expect(gkToSt.allowed, isFalse);
      expect(gkToSt.blockReason, isNotNull);
      expect(gkToSt.durationDays, anyOf(0, greaterThan(0)));

      final stToGk = RetrainEngine.assess(data: data, state: state, player: striker, targetPosition: 'GK');
      expect(stToGk.allowed, isFalse);
      expect(stToGk.blockReason, contains('вратар'));

      final start = RetrainEngine.start(data: data, state: state, player: gk, targetPosition: 'ST');
      expect(start.success, isFalse);
      expect(state.playerState(gk.id)?.retrainPosition, isNull);
    });

    test('слишком далёкая позиция не рекомендуется, а смежная доступна с апгрейдом времени', () {
      final data = base.cloneForCareer();
      final state = newCareer(data);
      final squad = data.playersOfClub(arsenalId);
      final centreBack = squad.firstWhere((p) => p.primaryPosition == 'CB' && p.overall >= 80);
      final defenderToSt = RetrainEngine.assess(
        data: data,
        state: state,
        player: centreBack,
        targetPosition: 'ST',
      );
      expect(defenderToSt.allowed, isFalse);
      expect(defenderToSt.verdictKey, 'blocked');

      final already = RetrainEngine.assess(
        data: data,
        state: state,
        player: centreBack,
        targetPosition: 'CB',
      );
      expect(already.allowed, isFalse);
      expect(already.alreadyKnown, isTrue);

      final mid = squad.firstWhere((p) => p.primaryPosition == 'DM');
      final move = RetrainEngine.assess(
        data: data,
        state: state,
        player: mid,
        targetPosition: 'CB',
      );
      expect(move.allowed, isTrue);
      expect(move.durationDays, greaterThan(0));
      expect(move.verdictKey, anyOf('excellent', 'good', 'risky'));
    });

    test('переобучение идёт по дням, завершается и сохраняет новую позицию', () {
      final data = base.cloneForCareer();
      final state = newCareer(data);
      final squad = data.playersOfClub(arsenalId);
      final player = squad.firstWhere((p) => p.primaryPosition == 'DM');
      final target = 'CB';
      final assessment = RetrainEngine.assess(
        data: data,
        state: state,
        player: player,
        targetPosition: target,
      );
      expect(assessment.allowed, isTrue);
      final start = RetrainEngine.start(
        data: data,
        state: state,
        player: player,
        targetPosition: target,
      );
      expect(start.success, isTrue);
      final ps = state.playerState(player.id)!;
      expect(ps.retrainPosition, target);
      expect(ps.retrainDaysLeft, assessment.durationDays);
      expect(ps.isRetraining, isTrue);

      // Состояние переобучения переживает сохранение и загрузку.
      final encoded = SaveCodec.encode(state);
      final restored = SaveCodec.decode(encoded);
      expect(restored.playerState(player.id)?.retrainPosition, target);
      expect(restored.playerState(player.id)?.retrainDaysLeft, assessment.durationDays);

      // Второй старт во время активного обучения запрещён.
      final again = RetrainEngine.start(
        data: data,
        state: state,
        player: player,
        targetPosition: 'CM',
      );
      expect(again.success, isFalse);

      final oldOverall = player.overall;
      for (var day = 0; day < assessment.durationDays; day++) {
        final date = DateTime(state.date.year, state.date.month, state.date.day).add(Duration(days: day + 1));
        RetrainEngine.processDaily(data, state, date);
      }
      expect(ps.retrainPosition, isNull);
      expect(ps.isRetraining, isFalse);
      expect(player.primaryPosition, target);
      expect(player.positions, contains(target));
      expect(player.positions, contains('DM'));
      final expectedOverall = (oldOverall + assessment.expectedOverallDelta).clamp(40, 99);
      expect(player.overall, expectedOverall);
      expect(state.playerDevelopment[player.id]?.primaryPosition, target);
      expect(state.playerDevelopment[player.id]?.positions, contains(target));

      // После загрузки карьеры новая позиция применяется к датасету.
      final restoredCareer = SaveCodec.decode(SaveCodec.encode(state));
      final freshData = base.cloneForCareer();
      restoredCareer.applyToData(freshData);
      final restoredPlayer = freshData.playerById(player.id)!;
      expect(restoredPlayer.primaryPosition, target);
      expect(restoredPlayer.positions, contains(target));
    });

    test('рост рейтинга возможен, если навыки игрока лучше раскрываются на новой позиции', () {
      final data = base.cloneForCareer();
      final state = newCareer(data);
      RetrainAssessment? improving;
      Player? improvingPlayer;
      for (final player in data.allPlayers.take(3000)) {
        if (player.isGoalkeeper || player.attributes.isEmpty) continue;
        for (final position in retrainPositions) {
          final item = RetrainEngine.assess(
            data: data,
            state: state,
            player: player,
            targetPosition: position,
          );
          if (item.allowed && item.expectedOverallDelta > 0) {
            improving = item;
            improvingPlayer = player;
            break;
          }
        }
        if (improving != null) break;
      }
      expect(improving, isNotNull);
      expect(improvingPlayer, isNotNull);
      expect(improving!.expectedOverallDelta, greaterThan(0));
      expect(improving.expectedOverall, greaterThan(improving.overall));
    });
  });
}
