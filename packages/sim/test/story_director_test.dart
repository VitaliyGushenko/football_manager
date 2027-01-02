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
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer(GameData data, {int seed = 31}) => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 40,
        careerSeed: seed,
      );

  ClubEvent eventFor(String templateId, {String? actorId}) {
    final template = EventLibrary.byId(templateId)!;
    return ClubEvent(
      id: 'club_event:test_$templateId',
      templateId: templateId,
      date: '2025-09-01',
      category: template.category,
      delivery: ClubEventDelivery.inboxChoice,
      title: template.title,
      body: template.body,
      choices: [
        for (final choice in template.choices)
          ClubEventChoice(
            id: choice.id,
            label: choice.label,
            description: choice.description,
            reaction: choice.reaction,
          ),
      ],
      targetPlayerId: actorId,
      requiresAction: true,
    );
  }

  group('Библиотека событий и арок', () {
    test('id уникальны, шаги цепочек и биты арок существуют', () {
      final ids = EventLibrary.all.map((t) => t.id).toSet();
      expect(ids.length, EventLibrary.all.length);
      expect(EventLibrary.all.length, greaterThanOrEqualTo(100));
      expect(StoryArcLibrary.all.length, greaterThanOrEqualTo(12));
      expect(EventLibrary.freeByDelivery(StoryDelivery.decision).length, greaterThanOrEqualTo(30));
      expect(EventLibrary.freeByDelivery(StoryDelivery.news).length, greaterThanOrEqualTo(15));

      for (final arc in StoryArcLibrary.all) {
        expect(arc.stages, isNotEmpty, reason: arc.id);
        for (final stage in arc.stages) {
          if (stage.beatTemplateId != null) {
            expect(EventLibrary.has(stage.beatTemplateId!), isTrue, reason: '${arc.id}/${stage.id}');
            expect(EventLibrary.isArcBeat(stage.beatTemplateId!), isTrue);
          }
          if (stage.advanceNext != null) {
            expect(arc.stageById(stage.advanceNext!), isNotNull, reason: '${arc.id} advanceNext');
          }
          if (stage.timeoutNext != null) {
            expect(arc.stageById(stage.timeoutNext!), isNotNull, reason: '${arc.id} timeoutNext');
          }
        }
      }

      // Шаги каждой цепочки идут подряд с 0 и заканчиваются решением или новостью.
      final chainIds = <String>{for (final t in EventLibrary.chainTemplates) t.chainId!};
      expect(chainIds.length, greaterThanOrEqualTo(10));
      for (final chainId in chainIds) {
        final length = EventLibrary.chainLength(chainId);
        expect(length, greaterThanOrEqualTo(2), reason: chainId);
        for (var step = 0; step < length; step++) {
          final template = EventLibrary.chainStep(chainId, step);
          expect(template, isNotNull, reason: '$chainId/$step');
          // Шаги-решения имеют варианты ответа и не содержат служебного ignore.
          if (template!.isDecision) {
            expect(template.choices.length, greaterThanOrEqualTo(2), reason: template.id);
          }
          expect(template.choices.any((c) => c.id == 'ignore'), isFalse, reason: template.id);
        }
      }
      // У каждой цепочки есть завязка среди свободных событий или выборов.
      final starters = <String>{
        for (final t in EventLibrary.all)
          if (t.followUpChainId != null) t.followUpChainId!,
        for (final t in EventLibrary.all)
          for (final c in t.choices)
            if (c.followUpChainId != null) c.followUpChainId!,
      };
      for (final chainId in chainIds) {
        expect(starters.contains(chainId), isTrue, reason: 'нет завязки для $chainId');
      }
    });
  });

  group('Режиссёр историй', () {
    test('арка «Ультиматум совета»: стадии, кат-сцена, финал и хроника', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, seed: 77);
      final clubState = state.clubState(arsenalId)!;
      clubState.matchesPlayed = 12;
      state.boardConfidence = 30;
      state.fanMood = 60;
      state.mediaMemory.pressure = 0;
      final start = DateTime(2025, 9, 15);
      state.story.activeArcs.add(StoryArcState(
        arcId: 'board_ultimatum',
        stageId: 'warning',
        startedDate: isoDate(start),
        stageSince: isoDate(start),
      ));
      final stageTrace = <String>[];
      final seenCues = <String>{};
      var resolvedTarget = false;
      for (var i = 0; i < 60; i++) {
        final date = start.add(Duration(days: i));
        state.date = date;
        StoryEngine.processDay(data, state, date);
        final arc = state.story.arc('board_ultimatum');
        if (arc != null) {
          final label = '${arc.stageId}:${arc.beatFired}:${arc.beatResolved}';
          if (stageTrace.isEmpty || stageTrace.last.split(':').first != arc.stageId) {
            stageTrace.add(label);
          }
        }
        for (final cue in [...state.story.cues]) {
          seenCues.add(cue.sceneId);
          StoryEngine.takeCue(state, cue.id);
        }
        final active = state.clubEvents.activeEvent;
        if (active != null) {
          if (active.templateId == 'board_target') resolvedTarget = true;
          ClubEventEngine.resolve(data, state, active.id, active.choices.first.id, date: date);
        }
        // Не даём совету «выздороветь» — ультиматум должен дойти до финала.
        if (state.boardConfidence > 35) state.boardConfidence = 35;
      }
      expect(stageTrace.map((e) => e.split(':').first).toList(),
          containsAllInOrder(['warning', 'ultimatum', 'target', 'verdict']));
      expect(seenCues, contains('board_ultimatum'));
      expect(resolvedTarget, isTrue);
      expect(state.story.arc('board_ultimatum'), isNull);
      final completed = state.story.completedArcs.firstWhere((a) => a.arcId == 'board_ultimatum');
      expect(completed.completed, isTrue);
      expect(completed.outcome, isNotEmpty);
      expect(state.story.cooldowns.containsKey('board_ultimatum'), isTrue);
      expect(state.story.isArcOnCooldown('board_ultimatum', isoDate(DateTime(2025, 11, 1)), 180), isTrue);
      expect(state.story.isArcOnCooldown('board_ultimatum', isoDate(DateTime(2027, 1, 1)), 180), isFalse);
      // Хроника содержит записи об арке.
      expect(state.chronicle.any((e) => e.kind == 'arc' && e.arcId == 'board_ultimatum'), isTrue);
    });

    test('арки запускаются сами: за сезон несколько историй и завершённых арок', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, seed: 202);
      final seen = <String>{};
      var guard = 0;
      while (!CareerEngine.isSeasonFinished(data, state) && guard < 400) {
        CareerEngine.advanceOneDay(data, state);
        for (final arc in state.story.activeArcs) {
          seen.add(arc.arcId);
        }
        final active = state.clubEvents.activeEvent;
        if (active != null) {
          ClubEventEngine.resolve(data, state, active.id, active.choices.first.id, date: state.date);
        }
        guard++;
      }
      for (final arc in state.story.completedArcs) {
        seen.add(arc.arcId);
      }
      expect(seen.length, greaterThanOrEqualTo(4));
      expect(state.story.counters['arcs_started'] ?? 0, greaterThanOrEqualTo(4));
      expect(state.story.counters['arcs_completed'] ?? 0, greaterThanOrEqualTo(2));
      // Активные арки не дублируются.
      final activeIds = state.story.activeArcs.map((a) => a.arcId).toList();
      expect(activeIds.length, activeIds.toSet().length);
      // Завершённые арки имеют итог и ушли на кулдаун.
      for (final arc in state.story.completedArcs) {
        expect(arc.completed, isTrue);
        expect(state.story.cooldowns.containsKey(arc.arcId), isTrue);
      }
      // За сезон накопилась хроника и очередь кат-сцен работала.
      expect(state.chronicle, isNotEmpty);
      expect(state.story.counters['cues_total'] ?? 0, greaterThan(0));
    });

    test('цепочка «Диалог с болельщиками»: выбор запускает продолжения', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, seed: 5);
      final squad = RelationsEngine.squadIds(data, state);
      final start = DateTime(2025, 9, 1);
      state.date = start;
      state.clubEvents.history.clear();
      state.clubEvents.activeEvent = null;
      state.clubEvents.pending.clear();
      final starter = eventFor('fans_open_training', actorId: squad.first);
      state.clubEvents.activeEvent = starter;
      final outcome = ClubEventEngine.resolve(data, state, starter.id, 'open', date: start);
      expect(outcome.applied, isTrue);
      expect(state.story.chains.containsKey('fan_dialogue'), isTrue);
      // Решение нельзя применить повторно.
      expect(ClubEventEngine.resolve(data, state, starter.id, 'open', date: start).applied, isFalse);

      final fired = <String>[];
      for (var i = 1; i <= 24; i++) {
        final date = start.add(Duration(days: i));
        state.date = date;
        StoryEngine.processDay(data, state, date);
        final active = state.clubEvents.activeEvent;
        if (active != null) {
          fired.add(active.templateId);
          ClubEventEngine.resolve(data, state, active.id, active.choices.first.id, date: date);
        }
      }
      expect(fired, contains('fan_dialogue_1'));
      // Новостные шаги цепочек отмечаются в счётчиках событий и ленте новостей.
      expect(state.story.eventCount('fan_dialogue_0'), greaterThanOrEqualTo(1));
      expect(state.story.eventCount('fan_dialogue_2'), greaterThanOrEqualTo(1));
      expect(state.newsFeed.any((a) => a.headline.contains('Трибуны и команда')), isTrue);
      expect(state.story.chains.containsKey('fan_dialogue'), isFalse);
    });

    test('кат-сцены: подписание, дедупликация, once-ключ, снятие из очереди', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, seed: 11);
      final date = DateTime(2025, 9, 10);
      state.date = date;
      final player = data.allPlayers.firstWhere((p) => p.clubId != null && p.clubId != arsenalId);
      state.transferHistory.add(TransferRecord(
        id: 'transfer:test_signing',
        date: isoDate(date),
        playerId: player.id,
        fromClubId: player.clubId,
        toClubId: arsenalId,
        feeEur: 12000000,
        wageEur: 80000,
        years: 4,
        isLoan: false,
      ));
      StoryEngine.processDay(data, state, date);
      final signing = state.story.cues.where((c) => c.sceneId == 'signing_presentation').toList();
      expect(signing, hasLength(1));
      expect(signing.first.params['playerId'], player.id);
      expect(signing.first.params['clubId'], arsenalId);
      expect(signing.first.priority, 2);

      // Повторный день не создаёт дубль.
      StoryEngine.processDay(data, state, date.add(const Duration(days: 1)));
      expect(state.story.cues.where((c) => c.sceneId == 'signing_presentation').length, 1);

      // Снятие из очереди.
      final taken = StoryEngine.takeCue(state, signing.first.id);
      expect(taken, isNotNull);
      expect(taken!.seen, isTrue);
      expect(state.story.cues.any((c) => c.id == taken.id), isFalse);

      // Ключевые катсцены не ограничены паузой.
      final cue = StoryEngine.enqueueCutscene(
        state,
        'trophy_lift',
        params: const {'clubId': arsenalId, 'competitionId': 'league:eng_premier'},
        priority: 3,
        source: 'test',
      );
      expect(cue, isNotNull);
    });

    test('старт сезона: трофеи и награды попадают в хронику и очередь кат-сцен', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, seed: 21);
      state.seasonHistory.add(SeasonArchive(
        season: '2025/26',
        competitions: {
          'league:eng_premier': ArchivedCompetition(
            competitionId: 'league:eng_premier',
            name: 'Английская Премьер-лига',
            kind: 'league',
            winnerClubId: arsenalId,
            winnerClubName: 'Arsenal',
          ),
        },
        awards: const SeasonAwards(
          playerOfSeasonName: 'Игрок Арсенала',
          playerOfSeasonClubId: arsenalId,
          topScorerName: 'Игрок Арсенала',
          topScorerClubId: arsenalId,
          topScorerGoals: 24,
        ),
      ));
      final newDate = DateTime(2026, 7, 1);
      StoryEngine.onSeasonStart(
        data,
        state,
        previousClubId: arsenalId,
        date: newDate,
        previousLeagueId: 'league:eng_premier',
      );
      expect(state.chronicle.any((e) => e.kind == 'trophy' && e.weight == 3), isTrue);
      final scenes = state.story.cues.map((c) => c.sceneId).toList();
      expect(scenes, contains('trophy_lift'));
      expect(scenes, contains('award_gala'));
      expect(state.playerGoals, isEmpty);
      expect(state.story.activeArcs, isEmpty);
    });

    test('сезонный прогон: решения, арки и цепочки укладываются в бюджет внимания', () {
      List<String> runSeason(int seed) {
        final data = baseData.cloneForCareer();
        final state = newCareer(data, seed: seed);
        final log = <String>[];
        var guard = 0;
        while (!CareerEngine.isSeasonFinished(data, state) && guard < 400) {
          CareerEngine.advanceOneDay(data, state);
          final active = state.clubEvents.activeEvent;
          if (active != null) {
            log.add('${isoDate(state.date)}:${active.templateId}');
            ClubEventEngine.resolve(data, state, active.id, active.choices.first.id, date: state.date);
          }
          guard++;
        }
        return log;
      }

      final logA = runSeason(101);
      final logB = runSeason(101);
      expect(logA, logB);
      final newDecisionIds = logA
          .map((line) => line.split(':').last)
          .where((id) => EventLibrary.has(id))
          .toList();
      expect(newDecisionIds.length, greaterThanOrEqualTo(8));
      expect(logA.length, inInclusiveRange(18, 55));
      // Кулдауны шаблонов соблюдаются: между повторами не меньше cooldownDays.
      final lastSeen = <String, DateTime>{};
      for (final line in logA) {
        final parts = line.split(':');
        final date = DateTime.parse(parts[0]);
        final templateId = parts[1];
        final cooldown = ClubEventEngine.templateById(templateId)?.cooldownDays ??
            EventLibrary.byId(templateId)?.cooldownDays ??
            0;
        final previous = lastSeen[templateId];
        if (previous != null && cooldown > 0) {
          expect(date.difference(previous).inDays, greaterThanOrEqualTo(cooldown), reason: templateId);
        }
        lastSeen[templateId] = date;
      }
      final logC = runSeason(303);
      expect(logC, isNot(logA));
    });

    test('состояние Режиссёра сохраняется и загружается', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, seed: 33);
      state.story.activeArcs.add(StoryArcState(
        arcId: 'wonderkid',
        stageId: 'debut',
        startedDate: '2025-09-01',
        stageSince: '2025-09-03',
        beatFired: true,
        targetPlayerId: RelationsEngine.squadIds(data, state).first,
      ));
      state.story.chains['leak_chain'] = EventChainState(
        chainId: 'leak_chain',
        step: 1,
        nextDate: '2025-09-10',
        targetPlayerId: RelationsEngine.squadIds(data, state).first,
      );
      state.story.remember('cue_once:test', '2025-09-01');
      state.story.lastDecisionDate = '2025-09-05';
      state.story.cooldowns['captain'] = '2025-08-01';
      state.addChronicle(kind: 'arc', title: 'Тест', text: 'Проверка', weight: 2, arcId: 'wonderkid');
      final encoded = SaveCodec.encode(state);
      final restored = SaveCodec.decode(encoded);
      expect(restored.story.activeArcs, hasLength(1));
      expect(restored.story.activeArcs.first.arcId, 'wonderkid');
      expect(restored.story.activeArcs.first.stageId, 'debut');
      expect(restored.story.chains['leak_chain']?.step, 1);
      expect(restored.story.hasMemory('cue_once:test'), isTrue);
      expect(restored.story.lastDecisionDate, '2025-09-05');
      expect(restored.story.cooldowns['captain'], '2025-08-01');
      expect(restored.chronicle, hasLength(state.chronicle.length));
    });
  });
}
