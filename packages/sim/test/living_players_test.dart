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

  group('Личность игрока', () {
    test('детерминирована, оси в диапазоне, архетипы распределены', () {
      final data = baseData.cloneForCareer();
      final counts = <PersonaArchetype, int>{};
      final players = data.allPlayers.take(1500).toList();
      for (final player in players) {
        final a = PlayerPersonaEngine.of(player);
        final b = PlayerPersonaEngine.of(player);
        expect(a.ambition, b.ambition);
        expect(a.archetype, b.archetype);
        for (final value in [a.ambition, a.loyalty, a.professionalism, a.temperament, a.ego, a.mediaFriendly]) {
          expect(value, inInclusiveRange(0, 100));
        }
        expect(a.archetypeLabel, isNotEmpty);
        expect(a.traitWords, isNotEmpty);
        counts[a.archetype] = (counts[a.archetype] ?? 0) + 1;
      }
      // Каждый архетип встречается хотя бы раз на большой выборке.
      expect(counts.length, greaterThanOrEqualTo(7));
      expect(counts[PersonaArchetype.reliable] ?? 0, greaterThan(0));
    });

    test('личность меняется вместе с атрибутами (не только от id)', () {
      final data = baseData.cloneForCareer();
      final player = data.allPlayers.firstWhere((p) => p.positionGroup != 'GK' && p.attributes.isNotEmpty);
      Player withMental(int value) => player.copy()
        ..age = 28
        ..overall = 80
        ..potential = 84
        ..attributes = {
          ...player.attributes,
          'determination': value,
          'teamwork': value,
          'concentration': value,
          'composure': value,
        };
      final high = PlayerPersonaEngine.of(withMental(95));
      final low = PlayerPersonaEngine.of(withMental(25));
      expect(high.professionalism, greaterThan(low.professionalism + 20));
      expect(high.ambition, greaterThan(low.ambition + 15));
      expect(high.archetype, isNot(low.archetype));
      expect(
        high.archetype,
        anyOf(PersonaArchetype.leader, PersonaArchetype.professional, PersonaArchetype.mentor),
      );
    });
  });

  group('Отношения в клубе', () {
    test('доверие, связи, легендарность и капитан инициализируются', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final squad = RelationsEngine.squadIds(data, state);
      expect(squad, isNotEmpty);
      expect(state.captainId, isNotNull);
      expect(squad.contains(state.captainId), isTrue);
      expect(state.playerTrust.length, squad.length);
      for (final id in squad) {
        expect(RelationsEngine.trustOf(data, state, id), inInclusiveRange(0, 100));
      }
      // Доверие меняется и зажимается по границам.
      final first = squad.first;
      final before = RelationsEngine.trustOf(data, state, first);
      RelationsEngine.addTrust(data, state, first, 7);
      expect(RelationsEngine.trustOf(data, state, first), closeTo(before + 7, 0.001));
      RelationsEngine.addTrust(data, state, first, 500);
      expect(RelationsEngine.trustOf(data, state, first), 100);
      RelationsEngine.addTrust(data, state, first, -500);
      expect(RelationsEngine.trustOf(data, state, first), 0);
    });

    test('связи в раздевалке детерминированы и меняются событиями', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final squad = RelationsEngine.squadIds(data, state);
      final a = squad[0];
      final b = squad[1];
      final initial = RelationsEngine.bondOf(data, state, a, b);
      final otherState = newCareer(baseData.cloneForCareer());
      expect(RelationsEngine.bondOf(data, otherState, a, b), initial);
      final delta = RelationsEngine.addBond(data, state, a, b, 20);
      expect(delta, greaterThan(0));
      expect(RelationsEngine.bondOf(data, state, a, b), greaterThanOrEqualTo(initial));
      // После загрузки из сохранения связь сохраняется.
      final encoded = SaveCodec.encode(state);
      final restored = SaveCodec.decodeMap((jsonDecode(encoded) as Map).cast<String, dynamic>());
      expect(RelationsEngine.bondOf(data, restored, a, b), RelationsEngine.bondOf(data, state, a, b));
    });

    test('легендарность растёт после матча за основу', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final squad = RelationsEngine.squadIds(data, state);
      final playerId = squad.first;
      final report = MatchReport(
        fixtureId: 'f:legend',
        homeClubId: arsenalId,
        awayClubId: 'club:eng_burnley',
        homeClubName: 'Arsenal',
        awayClubName: 'Burnley',
        homeScore: 2,
        awayScore: 0,
        events: const [],
        stats: MatchStats.fromJson(const {}),
        ratings: const {},
        homeLineup: [playerId],
        awayLineup: const [],
        motmPlayerId: null,
        motmPlayerName: null,
        detailed: false,
      );
      final trustBefore = RelationsEngine.trustOf(data, state, playerId);
      RelationsEngine.onUserMatch(data, state, report);
      expect(RelationsEngine.legendOf(state, playerId), greaterThan(0));
      expect(RelationsEngine.trustOf(data, state, playerId), greaterThanOrEqualTo(trustBefore));
    });
  });

  group('Личные цели игроков', () {
    test('цели создаются при старте, прогрессируют и завершаются', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      expect(state.playerGoals, isNotEmpty);
      expect(state.playerGoals.length, lessThanOrEqualTo(PlayerGoalsEngine.maxActive));

      // Найдём цель «Закрепиться в основе» (или создадим вручную) и завершим её.
      final goalPlayerId = state.playerGoals.keys.first;
      final goal = state.playerGoals[goalPlayerId]!;
      final ps = state.players[goalPlayerId]!;
      switch (goal.type) {
        case PlayerGoalType.minutes:
          ps.starts = int.tryParse(goal.target) ?? 8;
        case PlayerGoalType.goals:
          ps.goals = int.tryParse(goal.target) ?? 10;
        case PlayerGoalType.captaincy:
          state.captainId = goalPlayerId;
        case PlayerGoalType.contract:
          ps.contractUntil = '2030-06-30';
          if (goal.target == ps.contractUntil) ps.contractUntil = '2031-06-30';
        case PlayerGoalType.recovery:
          ps.injuryWeeks = 0;
          ps.suspensionMatches = 0;
        case PlayerGoalType.bigClub:
          ps.clubId = 'club:eng_chelsea';
        case PlayerGoalType.mentor:
          var promoted = 0;
          for (final entry in state.players.entries) {
            if (entry.value.clubId != state.clubId || entry.key == goalPlayerId) continue;
            final p = data.playerById(entry.key);
            if (p == null || p.age > 21) continue;
            entry.value.appearances = 3;
            promoted++;
            if (promoted >= (int.tryParse(goal.target) ?? 2)) break;
          }
        case PlayerGoalType.trophy:
          break;
      }
      final updates = PlayerGoalsEngine.refresh(data, state, state.date.add(const Duration(days: 1)));
      expect(updates.any((u) => u.playerId == goalPlayerId && u.completed), isTrue);
      expect(state.playerGoals.containsKey(goalPlayerId), isFalse);
    });

    test('цель с истёкшим сроком проваливается', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final id = RelationsEngine.squadIds(data, state).firstWhere((id) => !state.playerGoals.containsKey(id));
      state.playerGoals[id] = PlayerGoal(
        type: PlayerGoalType.goals,
        label: 'Забить 30 голов',
        target: '30',
        deadline: isoDate(state.date),
      );
      final updates = PlayerGoalsEngine.refresh(data, state, state.date.add(const Duration(days: 3)));
      expect(updates.any((u) => u.playerId == id && u.failed), isTrue);
    });
  });

  group('События живых игроков', () {
    ClubEvent eventFor(String templateId, String actorId) {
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

    test('в библиотеке не меньше 24 шаблонов, id уникальны и заполняют слоты', () {
      expect(EventLibrary.all.length, greaterThanOrEqualTo(24));
      final ids = EventLibrary.all.map((t) => t.id).toSet();
      expect(ids.length, EventLibrary.all.length);
      for (final template in EventLibrary.all) {
        expect(template.title, isNotEmpty);
        expect(template.body, isNotEmpty);
        if (template.isDecision) {
          expect(template.choices.length, greaterThanOrEqualTo(2), reason: template.id);
        }
        expect(template.choices.any((c) => c.id == 'ignore'), isFalse, reason: template.id);
      }
    });

    test('выбор применяет декларативные эффекты один раз (доверие, мораль)', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final playerId = RelationsEngine.squadIds(data, state).first;
      final ps = state.players[playerId]!;
      ps.morale = 60;
      final trustBefore = RelationsEngine.trustOf(data, state, playerId);
      final event = eventFor('player_requests_talk', playerId);
      state.clubEvents.activeEvent = event;
      final outcome = ClubEventEngine.resolve(data, state, event.id, 'listen');
      expect(outcome.applied, isTrue);
      expect(outcome.effects.join(' '), contains('Доверие'));
      expect(RelationsEngine.trustOf(data, state, playerId), greaterThan(trustBefore));
      expect(ps.morale, greaterThan(60));
      // Повторное применение невозможно.
      expect(ClubEventEngine.resolve(data, state, event.id, 'listen').applied, isFalse);
    });

    test('очередь решений: после первого активным становится следующее', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final squad = RelationsEngine.squadIds(data, state);
      final first = eventFor('player_requests_talk', squad[0]);
      final second = eventFor('veteran_rest_request', squad[1]);
      state.clubEvents.enqueueDecision(first);
      state.clubEvents.enqueueDecision(second);
      expect(state.clubEvents.activeEvent?.id, first.id);
      expect(state.clubEvents.pending.length, 1);
      expect(state.clubEvents.decisionCount, 2);
      final outcome = ClubEventEngine.resolve(data, state, first.id, 'challenge');
      expect(outcome.applied, isTrue);
      expect(state.clubEvents.activeEvent?.id, second.id);
      expect(state.clubEvents.pending, isEmpty);
      // Решение из очереди можно разрешить и по id, минуя активное.
      final third = eventFor('captain_dressing_room', squad[2]);
      state.clubEvents.enqueueDecision(third);
      expect(state.clubEvents.pending.single.id, third.id);
      final queuedOutcome = ClubEventEngine.resolve(data, state, third.id, 'support');
      expect(queuedOutcome.applied, isTrue);
      expect(state.clubEvents.activeEvent?.id, second.id);
      expect(state.clubEvents.pending, isEmpty);
    });

    test('StoryEngine.processDay создаёт события и решения за сезон, детерминирован', () {
      List<String> runSeason(int seed) {
        final data = baseData.cloneForCareer();
        final state = newCareer(data, seed: seed);
        // Старые события не мешают: очищаем активные и историю на старте.
        state.clubEvents.activeEvent = null;
        state.clubEvents.pending.clear();
        state.clubEvents.history.clear();
        state.newsFeed.clear();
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

      final a = runSeason(101);
      final b = runSeason(101);
      expect(a, b);
      final newOnes = a.where((line) {
        final id = line.split(':').last;
        return EventLibrary.has(id);
      }).length;
      expect(newOnes, greaterThanOrEqualTo(10));
      final c = runSeason(202);
      expect(c, isNot(a));
    });

    test('сохранение и загрузка v25: личность, связи, цели, хроника и очередь', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final squad = RelationsEngine.squadIds(data, state);
      RelationsEngine.addTrust(data, state, squad.first, 9);
      RelationsEngine.addBond(data, state, squad[0], squad[1], 15);
      state.clubEvents.enqueueDecision(eventFor('captain_dressing_room', squad[2]));
      state.clubEvents.enqueueDecision(eventFor('veteran_rest_request', squad[3]));
      expect(state.clubEvents.pending.length, 1);
      final encoded = SaveCodec.encode(state);
      final raw = (jsonDecode(encoded) as Map).cast<String, dynamic>();
      expect(raw['schemaVersion'], CareerState.schemaVersion);
      final restored = SaveCodec.decode(encoded);
      expect(restored.playerTrust[squad.first], state.playerTrust[squad.first]);
      expect(restored.squadBonds, state.squadBonds);
      expect(restored.captainId, state.captainId);
      expect(restored.playerGoals.length, state.playerGoals.length);
      expect(restored.story.cues.length, state.story.cues.length);
      expect(restored.chronicle.length, state.chronicle.length);
      expect(restored.clubEvents.pending.length, 1);
      expect(restored.clubEvents.activeEvent, isNotNull);
      expect(restored.eventDensity, 'standard');

      // Старый сейв без новых полей читается с дефолтами.
      raw.remove('playerTrust');
      raw.remove('squadBonds');
      raw.remove('playerGoals');
      raw.remove('captainId');
      raw.remove('story');
      raw.remove('chronicle');
      raw['schemaVersion'] = 24;
      final old = SaveCodec.decodeMap(raw);
      expect(old.playerTrust, isEmpty);
      expect(old.squadBonds, isEmpty);
      expect(old.story.isNotEmpty, isFalse);
      expect(old.chronicle, isEmpty);
    });
  });
}
