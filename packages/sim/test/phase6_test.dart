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
      careerSeed: 23,
    );
    state.formation = formation;
    return state;
  }

  group('Этап 6: адаптация ИИ', () {
    test('соперник перестраивается по ходу матча: события, история и сообщение помощника', () {
      MatchSession? found;
      Fixture? foundFixture;
      List<MatchBeat>? foundBeats;
      for (final fixture in data.fixturesOfClub(arsenalId).where((f) => f.leagueId == 'league:eng_premier').take(8)) {
        final state = newCareer();
        final session = MatchSession(data: data, state: state, fixture: fixture);
        final beats = <MatchBeat>[];
        var guard = 0;
        while (session.phase != MatchPhase.finished && guard++ < 400) {
          beats.add(session.nextBeat());
        }
        if (session.opponentChanges.isNotEmpty) {
          found = session;
          foundFixture = fixture;
          foundBeats = beats;
          break;
        }
      }
      expect(found, isNotNull, reason: 'ИИ должен хотя бы в одном из матчей перестроиться по ходу игры');
      final session = found!;
      final changes = session.opponentChanges;
      expect(changes.every((c) => c.clubId == session.opponentClub.id), isTrue);
      expect(changes.every((c) => c.changes.isNotEmpty || c.substitutions.isNotEmpty), isTrue);
      expect(changes.every((c) => c.minute >= 15), isTrue);

      final adaptEvents = foundBeats!
          .expand((b) => b.events)
          .where((e) => e.type == BeatEventType.tactical && e.clubId == session.opponentClub.id)
          .toList();
      final subEvents = foundBeats
          .expand((b) => b.events)
          .where((e) => e.type == BeatEventType.substitution && e.clubId == session.opponentClub.id)
          .toList();
      expect(adaptEvents.isNotEmpty || subEvents.isNotEmpty, isTrue);
      expect(session.assistantMessages.any((m) => m.title == 'Соперник перестроился'), isTrue);
      final review = session.report!.review;
      expect(review, isNotNull);
      expect(review!.timeline.where((e) => e.kind == ReviewEntryKind.opponentChange), isNotEmpty);
      expect(foundFixture, isNotNull);
    });

    test('адаптация детерминирована для одного сида и фикстуры', () {
      final fixture = data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == 'league:eng_premier');
      final a = MatchSession(data: data, state: newCareer(), fixture: fixture);
      final b = MatchSession(data: data, state: newCareer(), fixture: fixture);
      final reportA = a.simulateToEnd();
      final reportB = b.simulateToEnd();
      expect(a.opponentChanges.map((c) => '${c.minute}:${c.changes.join(';')}:${c.substitutions.length}').toList(),
          b.opponentChanges.map((c) => '${c.minute}:${c.changes.join(';')}:${c.substitutions.length}').toList());
      expect(reportA.homeScore, reportB.homeScore);
      expect(reportA.awayScore, reportB.awayScore);
    });

    test('смена плана соперника сбрасывает активную проверку эффекта помощника', () async {
      final state = newCareer();
      final fixture = data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == 'league:eng_premier');
      final session = MatchSession(data: data, state: state, fixture: fixture);
      while (session.clockSeconds < 15 * 60 && session.phase == MatchPhase.firstHalf) {
        session.nextBeat();
      }
      final base = session.assistantContext;
      final engine = AssistantEngine(data: data, state: state, fixture: fixture);
      // Создаём проблему центра и применяем рекомендованное действие.
      final ctx = base.copyWith(
        minute: 25,
        opponentMetrics: base.opponentMetrics.copyWith(
          possessions: 30,
          finalThirdEntriesByChannel: const {
            PitchChannel.leftFlank: 1,
            PitchChannel.leftHalfSpace: 2,
            PitchChannel.center: 8,
            PitchChannel.rightHalfSpace: 2,
            PitchChannel.rightFlank: 1,
          },
          shots: 4,
          shotsByChannel: const {
            PitchChannel.leftFlank: 0,
            PitchChannel.leftHalfSpace: 1,
            PitchChannel.center: 2,
            PitchChannel.rightHalfSpace: 1,
            PitchChannel.rightFlank: 0,
          },
        ),
      );
      engine.observe(ctx);
      expect(engine.activeAlert, isNotNull);
      final alert = engine.activeAlert!;
      engine.onActionApplied(alert.primary, ctx, alert.problemKey);
      expect(engine.pendingEvaluation, isNotNull);

      final changed = ctx.copyWith(
        minute: 28,
        opponentPlanSignature: '${ctx.opponentPlanSignature}|changed',
      );
      engine.observe(changed);
      expect(engine.pendingEvaluation, isNull);
      expect(engine.messages.any((m) => m.verdict == AssistantVerdict.reset), isTrue);
    });
  });

  group('Этап 6: послематчевый разбор', () {
    test('MatchReviewBuilder собирает таймлайн, вердикты и выводы', () {
      final data2 = data.cloneForCareer();
      final state = newCareer();
      final fixture = data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == 'league:eng_premier');
      final session = MatchSession(data: data2, state: state, fixture: fixture);
      final report = session.simulateToEnd();
      final userIsHome = session.userIsHome;
      final stats = report.stats;
      final review = MatchReviewBuilder.build(
        data: data2,
        userClubId: arsenalId,
        userIsHome: userIsHome,
        stats: stats,
        userChanges: [
          const MatchChangeRecord(
            minute: 55,
            clubId: arsenalId,
            changes: ['ментальность: Сбалансированная → Атакующая'],
            substitutions: [],
            note: '',
          ),
          MatchChangeRecord(
            minute: 62,
            clubId: arsenalId,
            changes: [],
            substitutions: const [MatchSubstitution(outPlayerId: 'out', inPlayerId: 'in')],
            note: 'assistant:Замена: уставший',
          ),
        ],
        opponentChanges: const [
          MatchChangeRecord(
            minute: 40,
            clubId: 'club:opp',
            changes: ['линия обороны: Средняя → Низкая'],
            substitutions: [],
          ),
        ],
        assistantMessages: [
          const AssistantMessage(
            id: 1,
            minute: 70,
            kind: AssistantMessageKind.verdict,
            severity: AssistantSeverity.info,
            title: 'Проверка эффекта: сработало',
            body: 'Стало лучше.',
            verdict: AssistantVerdict.worked,
          ),
          const AssistantMessage(
            id: 2,
            minute: 80,
            kind: AssistantMessageKind.verdict,
            severity: AssistantSeverity.important,
            title: 'Проверка эффекта: без явного улучшения',
            body: 'Не помогло.',
            verdict: AssistantVerdict.noEffect,
          ),
        ],
        motmPlayerName: 'Игрок матча',
      );
      expect(review.userXg, userIsHome ? stats.homeXg : stats.awayXg);
      expect(review.opponentShots, userIsHome ? stats.awayShots : stats.homeShots);
      expect(review.changesCount, 2);
      expect(review.assistantAppliedCount, 1);
      expect(review.verdictsCount, 2);
      expect(review.workedCount, 1);
      expect(review.failedCount, 1);
      expect(review.timeline.map((e) => e.minute).toList(), [40, 55, 62, 70, 80]);
      expect(review.timeline[2].kind, ReviewEntryKind.assistantAction);
      expect(review.timeline[0].kind, ReviewEntryKind.opponentChange);
      expect(review.timeline.where((e) => e.kind == ReviewEntryKind.verdict), hasLength(2));
      expect(review.findings.any((f) => f.contains('Ожидаемые голы')), isTrue);
      expect(review.findings.any((f) => f.contains('менялась')), isTrue);
      expect(review.findings.any((f) => f.contains('Соперник перестраивался')), isTrue);
      expect(review.findings.any((f) => f.contains('Игрок матча')), isTrue);
    });

    test('живой матч с действием помощника кладёт разбор в MatchReport', () {
      final state = newCareer();
      Fixture? foundFixture;
      MatchSession? found;
      for (final fixture in data.fixturesOfClub(arsenalId).where((f) => f.leagueId == 'league:eng_premier').take(8)) {
        final session = MatchSession(data: data, state: state, fixture: fixture);
        while (session.phase != MatchPhase.finished && session.activeAssistantAlert == null) {
          session.nextBeat();
        }
        if (session.activeAssistantAlert != null) {
          found = session;
          foundFixture = fixture;
          break;
        }
      }
      expect(found, isNotNull);
      final session = found!;
      final alert = session.activeAssistantAlert!;
      session.queueAssistantAction(alert, alert.primary);
      final report = session.simulateToEnd();
      expect(foundFixture, isNotNull);
      final review = report.review;
      expect(review, isNotNull);
      expect(review!.timeline.any((e) => e.kind == ReviewEntryKind.assistantAction), isTrue);
      expect(review.timeline.any((e) => e.kind == ReviewEntryKind.verdict), isTrue);
      expect(review.assistantAppliedCount, 1);
      expect(review.verdictsCount, greaterThanOrEqualTo(1));
      final report2 = MatchSession(data: data, state: newCareer(), fixture: foundFixture!).simulateToEnd();
      expect(report2.review, isNotNull);
    });
  });

  group('Этап 6: быстрый движок на общей тактической модели', () {
    test('калибровка выборки матчей: голы, домашние победы и ничьи в целевых коридорах', () {
      final state = newCareer();
      final fixtures = data.fixturesByLeague['league:eng_premier']!.take(190).toList();
      var goals = 0;
      var homeWins = 0;
      var draws = 0;
      var modelProbabilitySum = 0.0;
      for (final fixture in fixtures) {
        final report = MatchEngine.simulate(data: data, state: state, fixture: fixture);
        goals += report.homeScore + report.awayScore;
        if (report.homeScore > report.awayScore) {
          homeWins++;
        } else if (report.homeScore == report.awayScore) {
          draws++;
        }
        modelProbabilitySum += _modelHomeWinProbability(data, state, fixture);
      }
      final avgGoals = goals / fixtures.length;
      final homeWinShare = homeWins / fixtures.length;
      final drawShare = draws / fixtures.length;
      expect(avgGoals, inInclusiveRange(2.2, 3.1));
      expect(homeWinShare, inInclusiveRange(0.38, 0.58));
      expect(drawShare, inInclusiveRange(0.15, 0.31));
      // Эмпирическая доля побед хозяев согласуется с модельной вероятностью.
      expect(homeWinShare, closeTo(modelProbabilitySum / fixtures.length, 0.12));
    });

    test('тактика пользователя влияет на фоновый матч через общую модель', () {
      final cityFixture = data
          .fixturesByLeague['league:eng_premier']!
          .firstWhere((f) => f.homeClubId == 'club:eng_manchester_city' && f.awayClubId == arsenalId);

      double avgUserXg(CareerState state, Fixture f, int count) {
        var total = 0.0;
        final base = f;
        for (var i = 0; i < count; i++) {
          // Один и тот же матч с разными сидами карьеры.
          final seedState = CareerState.create(
            data: data,
            clubId: arsenalId,
            coachName: 'Т',
            coachNationality: 'Россия',
            coachAge: 35,
            careerSeed: 100 + i,
          );
          seedState.formation = state.formation;
          seedState.mentality = state.mentality;
          seedState.pressing = state.pressing;
          seedState.tempo = state.tempo;
          seedState.width = state.width;
          seedState.passingStyle = state.passingStyle;
          seedState.defensiveLine = state.defensiveLine;
          seedState.attackFocus = state.attackFocus;
          final report = MatchEngine.simulate(data: data, state: seedState, fixture: base);
          total += seedState.clubId == base.homeClubId ? report.stats.homeXg : report.stats.awayXg;
        }
        return total / count;
      }

      final attacking = newCareer()..mentality = 'attacking'..tempo = 2..pressing = 2;
      final cautious = newCareer()..mentality = 'cautious'..tempo = 0..pressing = 0;
      // Для чистоты сравниваем ожидаемую статистику на большом числе сидов.
      final attackXg = avgUserXg(attacking, cityFixture, 24);
      final cautiousXg = avgUserXg(cautious, cityFixture, 24);
      expect(attackXg, greaterThan(cautiousXg));
      expect(cityFixture.awayClubId, arsenalId);
    });
  });
}

double _modelHomeWinProbability(GameData data, CareerState state, Fixture fixture) {
  final homeClub = data.clubById(fixture.homeClubId)!;
  final awayClub = data.clubById(fixture.awayClubId)!;
  final homeIsUser = homeClub.id == state.clubId;
  final awayIsUser = awayClub.id == state.clubId;
  final home = ResolvedTacticalPlan.resolve(
    data: data,
    state: state,
    clubId: homeClub.id,
    plan: homeIsUser ? state.tacticalPlan : OpponentPlanBuilder.forClub(homeClub),
    useUserSelection: homeIsUser,
  );
  final away = ResolvedTacticalPlan.resolve(
    data: data,
    state: state,
    clubId: awayClub.id,
    plan: awayIsUser ? state.tacticalPlan : OpponentPlanBuilder.forClub(awayClub),
    useUserSelection: awayIsUser,
  );
  return TacticalModel.expected(home: home, away: away).homeWinProbability;
}
