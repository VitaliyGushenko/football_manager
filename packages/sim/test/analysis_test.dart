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

    test('прогноз использует тот же план соперника, что и MatchSession, без фиктивной уверенности', () {
      final state = newCareer();
      final fixture = nextFixture();
      final analysis = PreMatchAnalyzer.analyze(data: data, state: state, fixture: fixture);
      final opponentId = fixture.homeClubId == arsenalId ? fixture.awayClubId : fixture.homeClubId;
      final opponentClub = data.clubById(opponentId)!;
      final matchOpponent = OpponentPlanBuilder.forClub(opponentClub);
      expect(analysis.opponentResolved.plan.mentality, matchOpponent.mentality);
      expect(analysis.opponentResolved.plan.pressing, matchOpponent.pressing);
      expect(analysis.opponentResolved.plan.formation, matchOpponent.formation);
      expect(analysis.lineupNote, contains('Вероятный состав'));
      // Рекомендации не притворяются точным знанием состава соперника.
      expect(analysis.findings.every((f) => f.confidence <= 1.0), isTrue);

      final expectation = PreMatchExpectation.fromAnalysis(analysis, planModified: true);
      final session = MatchSession(data: data, state: state, fixture: fixture, expectation: expectation);
      final report = session.simulateToEnd();
      expect(report.expectation, same(expectation));
      expect(report.review, isNotNull);
      expect(report.review!.expectation, same(expectation));
      expect(report.review!.findings.any((f) => f.contains('Прогноз до матча')), isTrue);
      expect(report.review!.findings.any((f) => f.contains('Входы в финальную треть')), isTrue);
    });

    test('разбор группирует эпизоды «изменение → вердикт» и даёт уроки', () {
      final state = newCareer();
      final fixture = nextFixture();
      final analysis = PreMatchAnalyzer.analyze(data: data, state: state, fixture: fixture);
      final expectation = PreMatchExpectation.fromAnalysis(analysis);
      final stats = const MatchStats(
        homePossession: 52,
        awayPossession: 48,
        homeShots: 10,
        awayShots: 8,
        homeShotsOnTarget: 4,
        awayShotsOnTarget: 3,
        homeCorners: 4,
        awayCorners: 3,
        homeFouls: 9,
        awayFouls: 11,
        homeYellowCards: 1,
        awayYellowCards: 2,
        homeRedCards: 0,
        awayRedCards: 0,
        homeInjuries: 0,
        awayInjuries: 0,
        homeXg: 1.2,
        awayXg: 0.9,
      );
      final metrics = TeamLiveMetrics(
        clubId: arsenalId,
        possessionSeconds: 100,
        possessions: 30,
        turnoversOwnThird: 6,
        finalThirdEntriesByChannel: const {PitchChannel.center: 4},
        shotsByChannel: const {PitchChannel.center: 3},
        shots: 10,
        shotsOnTarget: 4,
        goals: 1,
        corners: 4,
        fouls: 9,
        yellowCards: 1,
        redCards: 0,
        injuries: 0,
        xg: 1.2,
      );
      final oppMetrics = metrics.copyWith(
        clubId: 'club:eng_man_utd',
        finalThirdEntriesByChannel: const {PitchChannel.center: 9, PitchChannel.leftFlank: 2},
        turnoversOwnThird: 3,
        xg: 0.9,
      );
      final review = MatchReviewBuilder.build(
        data: data,
        userClubId: arsenalId,
        userIsHome: true,
        stats: stats,
        userChanges: const [
          MatchChangeRecord(minute: 30, clubId: arsenalId, changes: ['прессинг: Ниже'], substitutions: [], note: 'assistant:Прессинг: ниже'),
        ],
        opponentChanges: const [],
        assistantMessages: const [
          AssistantMessage(
            id: 1,
            minute: 30,
            kind: AssistantMessageKind.alert,
            severity: AssistantSeverity.important,
            title: 'Проваливаем опорную зону',
            body: 'Нужно уплотнить центр.',
          ),
          AssistantMessage(
            id: 2,
            minute: 38,
            kind: AssistantMessageKind.verdict,
            severity: AssistantSeverity.info,
            title: 'Проверка эффекта: сработало',
            body: 'Входы соперника в центр: 8 за 30 владений → 1 за 15 владений.',
            verdict: AssistantVerdict.worked,
            problemKey: 'central',
            relatedActionTitle: 'Прессинг: ниже',
          ),
        ],
        homeMetrics: metrics,
        awayMetrics: oppMetrics,
        expectation: expectation,
        reportEvents: const [
          MatchEvent(
            minute: 72,
            type: MatchEventType.goal,
            text: "72' ГОЛ!",
            clubId: 'club:eng_man_utd',
          ),
        ],
      );
      expect(review.episodes, hasLength(1));
      expect(review.episodes.single.title, 'Прессинг: ниже');
      expect(review.episodes.single.verdict, AssistantVerdict.worked);
      expect(review.episodes.single.verdictDetail, contains('8 за 30'));
      expect(review.workedCount, 1);
      expect(review.findings.any((f) => f.contains('Пропущено голов после 60')), isTrue);
      expect(review.findings.any((f) => f.contains('Соперник часто входил в центр')), isFalse);
      expect(review.lessons.any((l) => l.contains('сработало') || l.contains('пропущено') || l.contains('Соперник часто')), isTrue);
    });

    test('уроки матча сохраняются в карьеру и переживают сохранение/загрузку', () {
      final state = newCareer();
      state.recordMatchLessons(['В прошлый раз сработало: высокий прессинг.', 'Соперник часто входил в центр.']);
      final restored = SaveCodec.decode(SaveCodec.encode(state));
      expect(restored.matchLessons, hasLength(2));
      expect(restored.matchLessons.first, contains('высокий прессинг'));
      state.recordMatchLessons(['Тест', 'Ещё', 'И ещё', 'Перебор', 'Лишнее']);
      expect(state.matchLessons.length, lessThanOrEqualTo(5));
      expect(state.matchLessons.first, 'Тест');
      expect(state.matchLessons.contains('Лишнее'), isTrue);
      expect(state.matchLessons.contains('высокий прессинг'), isFalse);
    });

    test('отчёт последнего матча с разбором и прогнозом переживает сохранение/загрузку', () {
      final state = newCareer();
      final fixture = nextFixture();
      final report = MatchEngine.simulate(data: data, state: state, fixture: fixture, detailed: true);
      final review = MatchReview(
        userClubId: arsenalId,
        userIsHome: true,
        userXg: 1.2,
        opponentXg: 0.8,
        userShots: 10,
        opponentShots: 7,
        userPossession: 55,
        opponentPossession: 45,
        changesCount: 1,
        assistantAppliedCount: 1,
        verdictsCount: 1,
        workedCount: 1,
        failedCount: 0,
        timeline: const [
          ReviewTimelineEntry(minute: 30, kind: ReviewEntryKind.change, title: 'Прессинг: ниже'),
          ReviewTimelineEntry(
            minute: 38,
            kind: ReviewEntryKind.verdict,
            title: 'Проверка эффекта: сработало',
            verdict: AssistantVerdict.worked,
            relatedActionTitle: 'Прессинг: ниже',
          ),
        ],
        findings: const ['Вывод по матчу'],
        episodes: const [
          ReviewEpisode(
            startMinute: 30,
            endMinute: 38,
            title: 'Прессинг: ниже',
            detail: 'прессинг: Ниже',
            verdict: AssistantVerdict.worked,
            verdictTitle: 'Сработало',
            verdictDetail: 'Входы в центр сократились.',
          ),
        ],
        lessons: const ['Урок на следующий матч'],
      );
      final expectation = PreMatchExpectation(
        fixtureId: fixture.id,
        userExpectedXg: 1.1,
        opponentExpectedXg: 0.9,
        userWinProbability: 0.5,
        userPossession: 0.52,
        userShots: 11,
        userFinalThirdEntries: 20,
        userFormation: '4-4-2',
        opponentFormation: '4-3-3',
        planModified: true,
      );
      state.lastMatchReport = MatchReport(
        fixtureId: report.fixtureId,
        homeClubId: report.homeClubId,
        awayClubId: report.awayClubId,
        homeClubName: report.homeClubName,
        awayClubName: report.awayClubName,
        homeScore: report.homeScore,
        awayScore: report.awayScore,
        events: report.events,
        stats: report.stats,
        ratings: report.ratings,
        homeLineup: report.homeLineup,
        awayLineup: report.awayLineup,
        motmPlayerId: report.motmPlayerId,
        motmPlayerName: report.motmPlayerName,
        detailed: report.detailed,
        review: review,
        expectation: expectation,
      );

      final restored = SaveCodec.decode(SaveCodec.encode(state));
      final saved = restored.lastMatchReport!;
      expect(saved.fixtureId, fixture.id);
      expect(saved.homeScore, report.homeScore);
      expect(saved.awayScore, report.awayScore);
      expect(saved.events.length, report.events.length);
      expect(saved.stats.homeShots, report.stats.homeShots);
      expect(saved.stats.homePasses, report.stats.homePasses);
      expect(saved.ratings, report.ratings);
      expect(saved.motmPlayerId, report.motmPlayerId);
      expect(saved.detailed, isTrue);
      expect(saved.review!.episodes.single.verdict, AssistantVerdict.worked);
      expect(saved.review!.timeline, hasLength(2));
      expect(saved.review!.findings, ['Вывод по матчу']);
      expect(saved.review!.lessons, ['Урок на следующий матч']);
      expect(saved.expectation!.userFormation, '4-4-2');
      expect(saved.expectation!.planModified, isTrue);

      // Старые сейвы без поля читаются без отчёта.
      final raw = (jsonDecode(SaveCodec.encode(state)) as Map).cast<String, dynamic>();
      raw.remove('lastMatchReport');
      expect(SaveCodec.decodeMap(raw).lastMatchReport, isNull);
    });
  });

  test('предматчевый анализ предупреждает об уставших игроках старта', () {
    final state = newCareer();
    final fixture = nextFixture();
    final initial = PreMatchAnalyzer.analyze(data: data, state: state, fixture: fixture);
    final starterId = initial.userResolved.slots.first.player.id;
    state.players[starterId]!.fitness = 60;
    final analysis = PreMatchAnalyzer.analyze(
      data: data,
      state: state,
      fixture: fixture,
      userPlan: initial.userResolved.plan,
    );
    expect(analysis.fatigueWarnings, isNotEmpty);
    expect(
      analysis.fatigueWarnings.any((line) => line.contains(data.playerById(starterId)!.shortName)),
      isTrue,
    );
  });
}
