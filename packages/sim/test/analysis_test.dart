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
  (files['players'] as Map).forEach((key, value) => playersFiles[key.toString()] = _readJson(root, value.toString()));
  (files['fixtures'] as Map).forEach((key, value) => fixturesFiles[key.toString()] = _readJson(root, value.toString()));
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

  CareerState newCareer({String formation = '4-3-3'}) {
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 11,
    );
    state.formation = formation;
    return state;
  }

  Fixture nextFixture() => data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == 'league:eng_premier');

  group('Предматчевый анализ', () {
    test('базовый отчёт: выводы с доказательствами, дуэли и ожидаемая картина', () {
      final state = newCareer();
      final fixture = nextFixture();
      final analysis = PreMatchAnalyzer.analyze(data: data, state: state, fixture: fixture);
      expect(analysis.fixtureId, fixture.id);
      expect(analysis.userClubId, arsenalId);
      expect(analysis.findings.length, greaterThanOrEqualTo(3));
      expect(analysis.duels.length, inInclusiveRange(3, 5));
      expect(analysis.userExpected.xg, greaterThan(0));
      expect(analysis.opponentExpected.xg, greaterThan(0));
      expect(analysis.userWinProbability + analysis.drawProbability + analysis.opponentWinProbability, closeTo(1.0, 1e-6));
      expect(analysis.opponentSetupLabel, contains(analysis.opponentResolved.formation));

      for (final finding in analysis.findings) {
        expect(finding.title, isNotEmpty);
        expect(finding.detail, isNotEmpty);
        expect(finding.evidence, isNotEmpty);
        expect(finding.impact, inInclusiveRange(0.0, 1.0));
      }
      for (final duel in analysis.duels) {
        expect(duel.userPlayerName, isNotEmpty);
        expect(duel.opponentPlayerName, isNotEmpty);
        expect(duel.verdict, isNotEmpty);
        expect(duel.edge, closeTo(duel.userRating - duel.opponentRating, 1e-9));
      }

      expect(analysis.findings.any((f) => f.kind == FindingKind.strength), isTrue);
      expect(analysis.findings.length, greaterThanOrEqualTo(3));
    });

    test('рекомендации действительно улучшают ожидаемую разницу голов и являются валидными планами', () {
      final state = newCareer();
      // Заведомо осторожный план против более слабого соперника — должны появиться
      // предложения агрессивнее играть впереди.
      final fixture = data
          .fixturesOfClub(arsenalId)
          .firstWhere((f) => f.leagueId == 'league:eng_premier' && f.homeClubId == arsenalId);
      state.mentality = 'defensive';
      state.pressing = 0;
      state.tempo = 0;
      state.width = 0;
      state.passingStyle = 0;
      state.defensiveLine = 0;
      state.attackFocus = 'right';
      final analysis = PreMatchAnalyzer.analyze(data: data, state: state, fixture: fixture);
      expect(analysis.recommendations, isNotEmpty);
      final baseDiff = analysis.userExpected.xg - analysis.opponentExpected.xg;
      for (final rec in analysis.recommendations) {
        expect(rec.deltaXgDiff, greaterThan(0));
        expect(rec.plan.validate().where((i) => i.isError), isEmpty);
        expect(rec.changes, isNotEmpty);
        final applied = PreMatchAnalyzer.analyze(data: data, state: state, fixture: fixture, userPlan: rec.plan);
        final newDiff = applied.userExpected.xg - applied.opponentExpected.xg;
        expect(newDiff, closeTo(baseDiff + rec.deltaXgDiff, 1e-6));
        expect(newDiff, greaterThan(baseDiff));
      }
      expect(analysis.findings.length, greaterThanOrEqualTo(3));
      expect(analysis.recommendations.length, lessThanOrEqualTo(4));
    });

    test('смена схемы в рекомендации переставляет всех 11 игроков без дублей', () {
      final state = newCareer();
      final fixture = nextFixture();
      final analysis = PreMatchAnalyzer.analyze(data: data, state: state, fixture: fixture);
      // Проверяем все планы рекомендаций, включая возможные смены схемы.
      for (final rec in analysis.recommendations) {
        expect(rec.plan.lineup.length, 11);
        expect(rec.plan.lineup.toSet().length, 11);
        expect(formationSlots.containsKey(rec.plan.formation), isTrue);
        expect(rec.plan.bench.length, lessThanOrEqualTo(7));
      }
    });

    test('детерминированность и независимость от порядка вызовов', () {
      final state = newCareer();
      final fixture = nextFixture();
      final a = PreMatchAnalyzer.analyze(data: data, state: state, fixture: fixture);
      final b = PreMatchAnalyzer.analyze(data: data, state: state, fixture: fixture);
      expect(a.recommendations.map((r) => '${r.id}|${r.deltaXgDiff}').toList(),
          b.recommendations.map((r) => '${r.id}|${r.deltaXgDiff}').toList());
      expect(a.findings.map((f) => f.id).toList(), b.findings.map((f) => f.id).toList());
    });
  });
}
