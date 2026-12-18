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

Map<PitchChannel, int> _channels({int lf = 0, int lh = 0, int c = 0, int rh = 0, int rf = 0}) => {
      PitchChannel.leftFlank: lf,
      PitchChannel.leftHalfSpace: lh,
      PitchChannel.center: c,
      PitchChannel.rightHalfSpace: rh,
      PitchChannel.rightFlank: rf,
    };

AssistantPlayer _withState(AssistantPlayer p, {double? energy, int? yellowCards}) => AssistantPlayer(
      playerId: p.playerId,
      name: p.name,
      shortName: p.shortName,
      slot: p.slot,
      slotIndex: p.slotIndex,
      energy: energy ?? p.energy,
      yellowCards: yellowCards ?? p.yellowCards,
      duty: p.duty,
      instructions: p.instructions,
    );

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
      careerSeed: 17,
    );
    state.formation = '4-3-3';
    return state;
  }

  Fixture leagueFixture() => data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == 'league:eng_premier');

  Future<({AssistantContext ctx, CareerState state, Fixture fixture})> baseContext() async {
    final state = newCareer();
    final fixture = leagueFixture();
    final session = MatchSession(data: data, state: state, fixture: fixture);
    while (session.clockSeconds < 15 * 60 && session.phase == MatchPhase.firstHalf) {
      session.nextBeat();
    }
    return (ctx: session.assistantContext, state: state, fixture: fixture);
  }

  AssistantContext neutral(AssistantContext b, {int? minute}) => b.copyWith(
        minute: minute ?? 25,
        userScore: 0,
        opponentScore: 0,
        userMetrics: b.userMetrics.copyWith(
          possessions: 30,
          turnoversOwnThird: 0,
          finalThirdEntriesByChannel: _channels(lf: 1, lh: 2, c: 2, rh: 2, rf: 1),
          shots: 3,
          shotsOnTarget: 1,
          shotsByChannel: _channels(lh: 1, c: 1, rh: 1),
          fouls: 6,
          yellowCards: 0,
          redCards: 0,
        ),
        opponentMetrics: b.opponentMetrics.copyWith(
          possessions: 30,
          turnoversOwnThird: 0,
          finalThirdEntriesByChannel: _channels(lf: 1, lh: 2, c: 2, rh: 2, rf: 1),
          shots: 2,
          shotsOnTarget: 1,
          shotsByChannel: _channels(c: 1, lh: 1),
          fouls: 5,
          yellowCards: 0,
          redCards: 0,
        ),
        // В базовом контексте реального матча у кого-то уже могла быть жёлтая:
        // для сценарных тестов обнуляем карточки, чтобы сценарий был однозначным.
        userPlayers: [for (final p in b.userPlayers) _withState(p, yellowCards: 0)],
        opponentPlayers: [for (final p in b.opponentPlayers) _withState(p, yellowCards: 0)],
      );

  group('Помощник: обнаружение проблем', () {
    test('провал опорной зоны: алерт, доказательство и проверенные моделью варианты', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = neutral(env.ctx, minute: 25).copyWith(
        opponentMetrics: env.ctx.opponentMetrics.copyWith(
          possessions: 30,
          finalThirdEntriesByChannel: _channels(lf: 1, lh: 2, c: 8, rh: 2, rf: 1),
          shots: 4,
          shotsByChannel: _channels(c: 2, lh: 1, rh: 1),
        ),
      );
      engine.observe(ctx);
      final alert = engine.activeAlert;
      expect(alert, isNotNull);
      expect(alert!.problemKey, 'central');
      expect(alert.title, contains('опорн'));
      expect(alert.evidence, contains('центр'));
      expect(alert.primary.changes, isNotEmpty);
      expect(alert.primary.orders.isEmpty, isFalse);
      expect(alert.primary.rationale, isNotEmpty);
      expect(alert.alternative == null || alert.alternative!.group != alert.primary.group, isTrue);
      expect(engine.messages, hasLength(1));
    });

    test('слабый фланг соперника: уставший защитник и модель видят выгоду атаки через него', () async {
      final env = await baseContext();
      final base = neutral(env.ctx, minute: 25);
      // Делаем левого защитника соперника уставшим и в метриках, и в модели.
      final weakSlots = <ResolvedSlot>[
        for (final s in base.opponentResolved.slots)
          s.slot == 'LB' ? s.copyWith(energyFactor: 0.78) : s,
      ];
      final weakOpp = ResolvedTacticalPlan(
        plan: base.opponentResolved.plan,
        clubId: base.opponentResolved.clubId,
        slots: weakSlots,
        bench: base.opponentResolved.bench,
        autoFilled: base.opponentResolved.autoFilled,
      );
      final expected = TacticalModel.expected(
        home: base.userIsHome ? base.userResolved : weakOpp,
        away: base.userIsHome ? weakOpp : base.userResolved,
      );
      final players = [
        for (final p in base.opponentPlayers)
          p.slot == 'LB' ? _withState(p, energy: 22, yellowCards: 1) : p,
      ];
      final ctx = base.copyWith(opponentResolved: weakOpp, expected: expected, opponentPlayers: players);
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      engine.observe(ctx);
      final alert = engine.activeAlert;
      expect(alert, isNotNull);
      expect(alert!.problemKey, 'weak_flank:left');
      expect(alert.title.toLowerCase(), contains('лев'));
      expect(alert.evidence, contains('LB'));
      expect(alert.primary.changes.join(' '), contains('лев'));
      expect(alert.primary.group, anyOf('focus', 'wide', 'dribble', 'width'));
    });

    test('провал выхода из-под прессинга: потери в своей трети и варианты длинного паса/опорника', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = neutral(env.ctx, minute: 24).copyWith(
        userMetrics: env.ctx.userMetrics.copyWith(
          possessions: 25,
          turnoversOwnThird: 6,
          finalThirdEntriesByChannel: _channels(lh: 2, c: 2, rh: 2, lf: 1, rf: 1),
          shots: 3,
          shotsByChannel: _channels(c: 1, lh: 1, rh: 1),
        ),
      );
      engine.observe(ctx);
      final alert = engine.activeAlert;
      expect(alert, isNotNull);
      expect(alert!.problemKey, 'buildup');
      expect(alert.evidence, contains('своей трети'));
      expect(alert.primary.changes, isNotEmpty);
    });

    test('низкий блок: владение без ударов и предложения растянуть оборону', () async {
      final env = await baseContext();
      final base = neutral(env.ctx, minute: 25);
      final lowPlan = base.opponentResolved.plan.copyWith(defensiveLine: 0, pressing: 0, mentality: 'cautious');
      final lowOpp = ResolvedTacticalPlan.resolve(
        data: data,
        state: env.state,
        clubId: base.opponentClubId,
        plan: lowPlan,
        useUserSelection: false,
      );
      final expected = TacticalModel.expected(
        home: base.userIsHome ? base.userResolved : lowOpp,
        away: base.userIsHome ? lowOpp : base.userResolved,
      );
      final ctx = base.copyWith(opponentResolved: lowOpp, expected: expected).copyWith(
        userMetrics: base.userMetrics.copyWith(
          possessions: 35,
          turnoversOwnThird: 0,
          finalThirdEntriesByChannel: _channels(lf: 2, lh: 2, c: 4, rh: 2, rf: 2),
          shots: 1,
          shotsOnTarget: 0,
          shotsByChannel: _channels(c: 1),
        ),
      );
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      engine.observe(ctx);
      final alert = engine.activeAlert;
      expect(alert, isNotNull);
      expect(alert!.problemKey, 'low_block');
      expect(alert.evidence, contains('ударов'));
      expect(alert.primary.changes, isNotEmpty);
    });

    test('усталость: замена уставшего игрока как основное действие и снижение прессинга как альтернатива', () async {
      final env = await baseContext();
      final base = neutral(env.ctx, minute: 70);
      final outfield = base.userPlayers.where((p) => p.slot != 'GK').toList();
      final target = outfield.first;
      final tired = [
        for (final p in base.userPlayers)
          if (p.playerId == target.playerId) _withState(p, energy: 24) else if (p.slot != 'GK') _withState(p, energy: 47) else p,
      ];
      final ctx = base.copyWith(userPlayers: tired);
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      engine.observe(ctx);
      final alert = engine.activeAlert;
      expect(alert, isNotNull);
      expect(alert!.problemKey, 'fatigue');
      expect(alert.primary.group, 'sub');
      expect(alert.primary.title, contains('Замена'));
      expect(alert.evidence, contains('запас сил'));
      expect(alert.alternative == null || alert.alternative!.group == 'pressing', isTrue);

      // Применяем замену и проверяем эффект через 6 минут: свежий игрок поднял средний запас сил.
      engine.onActionApplied(alert.primary, ctx, alert.problemKey);
      expect(engine.pendingEvaluation, isNotNull);
      expect(engine.pendingEvaluation!.endMinute, 76);
      final refreshed = [
        for (final p in tired)
          if (p.playerId == target.playerId) _withState(p, energy: 96) else if (p.slot != 'GK') _withState(p, energy: 41) else p,
      ];
      engine.observe(ctx.copyWith(minute: 76, userPlayers: refreshed));
      final verdict = engine.messages.lastWhere((m) => m.kind == AssistantMessageKind.verdict);
      expect(verdict.verdict, AssistantVerdict.worked);
      expect(verdict.body, contains('запас сил'));
    });

    test('красная карточка: срочный алерт и компактные варианты', () async {
      final env = await baseContext();
      final base = neutral(env.ctx, minute: 58);
      // Убираем одного игрока с поля — имитация красной карточки.
      final removed = base.userResolved.slots.firstWhere((s) => s.slot == 'ST');
      final remaining = base.userResolved.slots.where((s) => s.player.id != removed.player.id).toList();
      final reduced = ResolvedTacticalPlan(
        plan: base.userResolved.plan.copyWith(lineup: remaining.map((s) => s.player.id).toList()),
        clubId: base.userResolved.clubId,
        slots: remaining,
        bench: base.userResolved.bench,
        autoFilled: false,
      );
      final expected = TacticalModel.expected(
        home: base.userIsHome ? reduced : base.opponentResolved,
        away: base.userIsHome ? base.opponentResolved : reduced,
      );
      final ctx = base.copyWith(
        userResolved: reduced,
        userPlan: reduced.plan,
        expected: expected,
        userPlayers: base.userPlayers.where((p) => p.playerId != removed.player.id).toList(),
        userMetrics: base.userMetrics.copyWith(redCards: 1),
      );
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      engine.observe(ctx);
      final alert = engine.activeAlert;
      expect(alert, isNotNull);
      expect(alert!.problemKey, 'red_card');
      expect(alert.severity, AssistantSeverity.urgent);
      expect(alert.primary.changes, isNotEmpty);
      expect(alert.primary.changes.join(' '), anyOf(contains('линия'), contains('ментальность'), contains('прессинг')));
    });

    test('жёлтая карточка: осторожность в отборе важнее замены, эффект проверяется по фолам', () async {
      final env = await baseContext();
      final base = neutral(env.ctx, minute: 30);
      final cm = base.userPlayers.firstWhere((p) => p.slot == 'CM' || p.slot == 'DM');
      final booked = [
        for (final p in base.userPlayers)
          if (p.playerId == cm.playerId) _withState(p, yellowCards: 1) else p,
      ];
      final ctx = base.copyWith(userPlayers: booked);
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      engine.observe(ctx);
      final alert = engine.activeAlert;
      expect(alert, isNotNull);
      expect(alert!.problemKey, 'yellow_card:${cm.playerId}');
      expect(alert.primary.group, 'ease');
      expect(alert.primary.title, contains(cm.shortName));
      expect(alert.primary.changes.join(' '), contains('осторожнее'));
      expect(alert.severity, AssistantSeverity.important);

      engine.onActionApplied(alert.primary, ctx, alert.problemKey);
      // За 8 минут новых фолов нет.
      engine.observe(ctx.copyWith(minute: 38));
      final verdict = engine.messages.last;
      expect(verdict.kind, AssistantMessageKind.verdict);
      expect(verdict.verdict, AssistantVerdict.worked);
      expect(verdict.body, contains('фолы'));
    });

    test('счёт и время: отыгрываться — агрессивнее впереди, удерживать — надёжнее сзади', () async {
      final env = await baseContext();
      final engine1 = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final trailing = neutral(env.ctx, minute: 78).copyWith(userScore: 0, opponentScore: 1);
      engine1.observe(trailing);
      expect(engine1.activeAlert, isNotNull);
      expect(engine1.activeAlert!.problemKey, 'late_trailing');
      expect(engine1.activeAlert!.primary.changes, isNotEmpty);

      final engine2 = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final leading = neutral(env.ctx, minute: 80).copyWith(userScore: 1, opponentScore: 0);
      engine2.observe(leading);
      expect(engine2.activeAlert, isNotNull);
      expect(engine2.activeAlert!.problemKey, 'late_leading');
      expect(engine2.activeAlert!.primary.changes, isNotEmpty);
    });
  });

  group('Помощник: проверка эффекта', () {
    AssistantContext centralProblem(AssistantContext b, {required int minute, required int centerTotal, required int oppPossessions, int shots = 4}) {
      final base = neutral(b, minute: minute);
      return base.copyWith(
        opponentMetrics: b.opponentMetrics.copyWith(
          possessions: oppPossessions,
          finalThirdEntriesByChannel: _channels(lf: 2, lh: 3, c: centerTotal, rh: 3, rf: 2),
          shots: shots,
          shotsByChannel: _channels(c: 2, lh: 1, rh: 1),
        ),
      );
    }

    test('сработало: входы соперника в центр сократились', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = centralProblem(env.ctx, minute: 25, centerTotal: 8, oppPossessions: 30);
      engine.observe(ctx);
      final alert = engine.activeAlert!;
      engine.onActionApplied(alert.primary, ctx, alert.problemKey);
      expect(engine.activeAlert, isNull);
      expect(engine.pendingEvaluation!.startMinute, 25);
      expect(engine.pendingEvaluation!.endMinute, 33);

      final after = centralProblem(env.ctx, minute: 33, centerTotal: 9, oppPossessions: 45, shots: 4);
      engine.observe(after);
      final verdict = engine.messages.last;
      expect(verdict.kind, AssistantMessageKind.verdict);
      expect(verdict.verdict, AssistantVerdict.worked);
      expect(verdict.body, contains('входы соперника в центр'));
      expect(verdict.body, contains('8 за 30'));
      expect(verdict.body, contains('1 за 15'));
      expect(engine.pendingEvaluation, isNull);
    });

    test('не сработало: помощник честно сообщает и предлагает другой вариант', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = centralProblem(env.ctx, minute: 25, centerTotal: 8, oppPossessions: 30);
      engine.observe(ctx);
      final alert = engine.activeAlert!;
      final appliedGroup = alert.primary.group;
      engine.onActionApplied(alert.primary, ctx, alert.problemKey);

      // Центр по-прежнему проваливается: те же ~27% владений соперника.
      final after = centralProblem(env.ctx, minute: 33, centerTotal: 12, oppPossessions: 45);
      engine.observe(after);
      final verdict = engine.messages.lastWhere((m) => m.kind == AssistantMessageKind.verdict);
      expect(verdict.verdict, AssistantVerdict.noEffect);
      expect(verdict.body, contains('Явного улучшения нет'));
      if (engine.activeAlert != null) {
        expect(engine.activeAlert!.primary.group, isNot(appliedGroup));
        expect(engine.activeAlert!.id, isNot(alert.id));
      }
    });

    test('после двух неудачных попыток проблема подавляется и не предлагается снова', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = centralProblem(env.ctx, minute: 25, centerTotal: 8, oppPossessions: 30);
      engine.observe(ctx);
      final first = engine.activeAlert!;
      engine.onActionApplied(first.primary, ctx, first.problemKey);

      final afterFirst = centralProblem(env.ctx, minute: 33, centerTotal: 12, oppPossessions: 45);
      engine.observe(afterFirst);
      final second = engine.activeAlert;
      expect(second, isNotNull);
      expect(second!.primary.group, isNot(first.primary.group));
      engine.onActionApplied(second.primary, afterFirst, second.problemKey);

      final afterSecond = centralProblem(env.ctx, minute: 41, centerTotal: 16, oppPossessions: 60);
      engine.observe(afterSecond);
      expect(engine.activeAlert, isNull);
      final lastVerdict = engine.messages.lastWhere((m) => m.kind == AssistantMessageKind.verdict);
      expect(lastVerdict.verdict, AssistantVerdict.noEffect);

      // В течение паузы проблема не всплывает повторно, даже если сохраняется.
      engine.observe(centralProblem(env.ctx, minute: 47, centerTotal: 19, oppPossessions: 70));
      expect(engine.activeAlert, isNull);
    });

    test('смена условий (красная карточка) сбрасывает оценку эффекта', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = centralProblem(env.ctx, minute: 25, centerTotal: 8, oppPossessions: 30);
      engine.observe(ctx);
      final alert = engine.activeAlert!;
      engine.onActionApplied(alert.primary, ctx, alert.problemKey);

      final removed = ctx.userResolved.slots.firstWhere((s) => s.slot == 'ST');
      final remaining = ctx.userResolved.slots.where((s) => s.player.id != removed.player.id).toList();
      final reduced = ResolvedTacticalPlan(
        plan: ctx.userResolved.plan.copyWith(lineup: remaining.map((s) => s.player.id).toList()),
        clubId: ctx.userResolved.clubId,
        slots: remaining,
        bench: ctx.userResolved.bench,
        autoFilled: false,
      );
      final changed = ctx.copyWith(
        minute: 28,
        userResolved: reduced,
        userPlan: reduced.plan,
        userPlayers: ctx.userPlayers.where((p) => p.playerId != removed.player.id).toList(),
        userMetrics: ctx.userMetrics.copyWith(redCards: 1),
      );
      engine.observe(changed);
      expect(engine.messages.any((m) => m.verdict == AssistantVerdict.reset), isTrue);
      expect(engine.pendingEvaluation, isNull);
      expect(engine.activeAlert, isNotNull);
      expect(engine.activeAlert!.problemKey, 'red_card');
    });

    test('ручное изменение тактики сбрасывает активную оценку', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = centralProblem(env.ctx, minute: 25, centerTotal: 8, oppPossessions: 30);
      engine.observe(ctx);
      final alert = engine.activeAlert!;
      engine.onActionApplied(alert.primary, ctx, alert.problemKey);
      engine.onExternalChange(ctx.copyWith(minute: 27));
      expect(engine.pendingEvaluation, isNull);
      expect(engine.messages.last.verdict, AssistantVerdict.reset);
      expect(engine.messages.last.body, contains('вручную'));
    });
  });

  group('Помощник: честность, объяснимость и анти-спам', () {
    AssistantContext centralProblem(AssistantContext b, {required int minute, required int centerTotal, required int oppPossessions, int shots = 4}) {
      final base = neutral(b, minute: minute);
      return base.copyWith(
        opponentMetrics: b.opponentMetrics.copyWith(
          possessions: oppPossessions,
          finalThirdEntriesByChannel: _channels(lf: 2, lh: 3, c: centerTotal, rh: 3, rf: 2),
          shots: shots,
          shotsByChannel: _channels(c: 2, lh: 1, rh: 1),
        ),
      );
    }

    test('карточка рекомендации содержит ожидаемый эффект и риск, замена помечена как экспертная оценка', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = centralProblem(env.ctx, minute: 25, centerTotal: 8, oppPossessions: 30);
      engine.observe(ctx);
      final alert = engine.activeAlert!;
      expect(alert.primary.expectedEffect, isNotNull);
      expect(alert.primary.expectedEffect, contains('Ожидаемо'));
      expect(alert.primary.riskSummary, isNotNull);
      expect(alert.primary.riskSummary, contains('Риск'));
      expect(alert.primary.expertEstimate, isFalse);

      final env2 = await baseContext();
      final base = neutral(env2.ctx, minute: 70);
      final outfield = base.userPlayers.where((p) => p.slot != 'GK').toList();
      final target = outfield.first;
      final tired = [
        for (final p in base.userPlayers)
          if (p.playerId == target.playerId) _withState(p, energy: 24) else if (p.slot != 'GK') _withState(p, energy: 47) else p,
      ];
      final engine2 = AssistantEngine(data: data, state: env2.state, fixture: env2.fixture);
      engine2.observe(base.copyWith(userPlayers: tired));
      final fatigue = engine2.activeAlert!;
      expect(fatigue.primary.expertEstimate, isTrue);
      expect(fatigue.primary.expectedEffect, contains('Экспертная оценка'));
      expect(fatigue.primary.riskSummary, contains('Риск'));
    });

    test('insufficient: при 2 владениях не объявляет «не сработало», продлевает окно и затем даёт вердикт по выборке', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = centralProblem(env.ctx, minute: 25, centerTotal: 8, oppPossessions: 30);
      engine.observe(ctx);
      final alert = engine.activeAlert!;
      engine.onActionApplied(alert.primary, ctx, alert.problemKey);

      final early = centralProblem(env.ctx, minute: 33, centerTotal: 9, oppPossessions: 32);
      engine.observe(early);
      final insufficient = engine.messages.lastWhere((m) => m.kind == AssistantMessageKind.verdict);
      expect(insufficient.verdict, AssistantVerdict.insufficient);
      expect(insufficient.body, contains('Данных пока мало'));
      expect(insufficient.body, contains('из нужных 6'));
      expect(insufficient.body, contains('Продолжаем наблюдать'));
      expect(engine.pendingEvaluation, isNotNull);
      expect(engine.pendingEvaluation!.endMinute, 39);
      expect(engine.activeAlert, isNull);
      expect(engine.messages.where((m) => m.kind == AssistantMessageKind.alert), hasLength(1));

      // Набрали выборку 6 владений — вердикт по обычным порогам.
      final enough = centralProblem(env.ctx, minute: 36, centerTotal: 9, oppPossessions: 36);
      engine.observe(enough);
      expect(engine.pendingEvaluation, isNull);
      final verdict = engine.messages.lastWhere((m) => m.kind == AssistantMessageKind.verdict);
      expect(verdict.verdict, AssistantVerdict.worked);
      expect(verdict.body, contains('Уверенность'));
      expect(verdict.relatedActionTitle, alert.primary.title);
    });

    test('insufficient на верхней границе окна не порождает новый алерт', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = centralProblem(env.ctx, minute: 25, centerTotal: 8, oppPossessions: 30);
      engine.observe(ctx);
      final alert = engine.activeAlert!;
      engine.onActionApplied(alert.primary, ctx, alert.problemKey);

      engine.observe(centralProblem(env.ctx, minute: 33, centerTotal: 9, oppPossessions: 32));
      engine.observe(centralProblem(env.ctx, minute: 39, centerTotal: 9, oppPossessions: 32));
      expect(engine.pendingEvaluation, isNull);
      final last = engine.messages.lastWhere((m) => m.kind == AssistantMessageKind.verdict);
      expect(last.verdict, AssistantVerdict.insufficient);
      expect(last.body, contains('предварительная'));
      expect(engine.activeAlert, isNull);
      expect(engine.messages.where((m) => m.kind == AssistantMessageKind.alert), hasLength(1));
    });

    test('Позже: та же проблема не повторяется 10 минут без ухудшения, но возвращается при росте метрики', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = centralProblem(env.ctx, minute: 25, centerTotal: 8, oppPossessions: 30);
      engine.observe(ctx);
      expect(engine.activeAlert!.problemKey, 'central');
      engine.dismissActiveAlert(25);
      expect(engine.activeAlert, isNull);
      engine.observe(centralProblem(env.ctx, minute: 29, centerTotal: 8, oppPossessions: 30));
      expect(engine.activeAlert, isNull);
      // Существенное ухудшение (+50% к силе проблемы) снимает паузу раньше.
      engine.observe(centralProblem(env.ctx, minute: 31, centerTotal: 15, oppPossessions: 42, shots: 8));
      expect(engine.activeAlert, isNotNull);
      expect(engine.activeAlert!.problemKey, 'central');

      // Без ухудшения проблема не возвращается до истечения 10 минут.
      final engine2 = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      engine2.observe(ctx);
      engine2.dismissActiveAlert(25);
      engine2.observe(centralProblem(env.ctx, minute: 30, centerTotal: 8, oppPossessions: 30));
      expect(engine2.activeAlert, isNull);
      engine2.observe(centralProblem(env.ctx, minute: 36, centerTotal: 8, oppPossessions: 30));
      expect(engine2.activeAlert, isNotNull);
    });

    test('Разобрать сейчас не меняет активную оценку эффекта и не создаёт алертов', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final ctx = centralProblem(env.ctx, minute: 25, centerTotal: 8, oppPossessions: 30);
      engine.observe(ctx);
      final alert = engine.activeAlert!;
      engine.onActionApplied(alert.primary, ctx, alert.problemKey);
      final before = engine.pendingEvaluation!;
      final messageCount = engine.messages.length;
      final review = engine.manualReview(ctx.copyWith(minute: 30));
      expect(review.evaluationInProgress, isTrue);
      expect(review.body, contains('Идёт проверка эффекта'));
      expect(engine.pendingEvaluation, isNotNull);
      expect(engine.pendingEvaluation!.startMinute, before.startMinute);
      expect(engine.pendingEvaluation!.endMinute, before.endMinute);
      expect(engine.pendingEvaluation!.actionTitle, before.actionTitle);
      expect(engine.activeAlert, isNull);
      expect(engine.messages.length, messageCount + 1);
      expect(engine.messages.last.title, contains('Разбор на 30-й минуте'));
    });

    test('Нас переигрывают по моментам: сценарий по окну xG/ударов с EvaluationSpec', () async {
      final env = await baseContext();
      final engine = AssistantEngine(data: data, state: env.state, fixture: env.fixture);
      final base = neutral(env.ctx, minute: 10);
      final start = base.copyWith(
        userMetrics: base.userMetrics.copyWith(xg: 0.20, shots: 3),
        opponentMetrics: base.opponentMetrics.copyWith(xg: 0.15, shots: 2),
      );
      engine.observe(start);
      expect(engine.activeAlert, isNull);
      final later = neutral(env.ctx, minute: 24).copyWith(
        userMetrics: base.userMetrics.copyWith(xg: 0.35, shots: 4),
        opponentMetrics: base.opponentMetrics.copyWith(xg: 0.95, shots: 8),
      );
      engine.observe(later);
      final alert = engine.activeAlert;
      expect(alert, isNotNull);
      expect(alert!.problemKey, 'under_pressure');
      expect(alert.evidence, contains('xG соперника'));
      expect(alert.primary.evaluation.minSample, greaterThan(0));
      expect(alert.primary.changes, isNotEmpty);
    });

    test('перерыв: детерминированная сводка с числами и не более чем двумя предложениями', () {
      final state = newCareer();
      final session = MatchSession(data: data, state: state, fixture: leagueFixture());
      while (session.phase == MatchPhase.firstHalf) {
        session.nextBeat();
      }
      expect(session.phase, MatchPhase.halfTime);
      final summary = session.halfTimeSummary;
      expect(summary, isNotNull);
      expect(summary!.suggestions.length, lessThanOrEqualTo(2));
      expect(summary.text, contains('Счёт'));
      expect(summary.text, contains('Владение'));
      expect(summary.text, contains('Входы соперника'));
      expect(session.assistantMessages.last.title, 'Сводка первого тайма');
      final manual = session.manualAssistantReview();
      expect(manual.title, contains('Разбор'));
      expect(manual.body, contains('xG'));
    });
  });

  group('Помощник в живом матче', () {
    test('сессия отдаёт контекст, сообщения и принимает действие помощника', () async {
      final state = newCareer();
      MatchSession? found;
      Fixture? foundFixture;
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
      expect(found, isNotNull, reason: 'в одном из матчей помощник должен найти проблему');
      final session = found!;
      final alert = session.activeAssistantAlert!;
      expect(session.assistantMessages, isNotEmpty);
      expect(session.assistantUnreadCount, greaterThan(0));
      final beforeChanges = session.changes.length;
      session.queueAssistantAction(alert, alert.primary);
      final next = session.nextBeat();
      expect(next.events, isNotEmpty);
      expect(session.changes.length, beforeChanges + 1);
      expect(session.activeAssistantAlert, isNull);
      expect(session.pendingAssistantEvaluation, isNotNull, reason: 'матч ${foundFixture!.id}');
      // Доигрываем матч: оценка эффекта рано или поздно завершается вердиктом.
      var guard = 0;
      while (session.phase != MatchPhase.finished && guard++ < 300) {
        session.nextBeat();
      }
      expect(session.report, isNotNull);
      expect(
        session.assistantMessages.any((m) => m.kind == AssistantMessageKind.verdict),
        isTrue,
      );
    });

    test('после каждого такта метрики и помощник доступны без исключений', () {
      final state = newCareer();
      final session = MatchSession(data: data, state: state, fixture: leagueFixture());
      session.nextBeat();
      final ctx = session.assistantContext;
      expect(ctx.userMetrics.possessions + ctx.opponentMetrics.possessions, 1);
      expect(ctx.opponentPlayers, hasLength(11));
      expect(ctx.userBench, isNotEmpty);
      final report = session.simulateToEnd();
      expect(report.stats.homePossession + report.stats.awayPossession, 100);
      final snap = session.snapshot;
      expect(snap.homeMetrics.possessions + snap.awayMetrics.possessions, greaterThan(100));
      expect(snap.homeMetrics.finalThirdEntries, greaterThanOrEqualTo(0));
    });
  });
}
