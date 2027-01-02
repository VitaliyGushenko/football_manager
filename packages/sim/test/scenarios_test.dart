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

  CareerState newCareer(GameData data, {String scenarioId = 'classic', int seed = 31}) => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 40,
        careerSeed: seed,
        scenarioId: scenarioId,
      );

  group('Сценарии мира', () {
    test('шесть сценариев, классика по умолчанию', () {
      expect(ScenarioLibrary.all.length, 6);
      final ids = ScenarioLibrary.all.map((s) => s.id).toSet();
      expect(ids, {'classic', 'crisis', 'golden_generation', 'sleeping_giant', 'money_club', 'underdog'});
      for (final scenario in ScenarioLibrary.all) {
        expect(scenario.title, isNotEmpty);
        expect(scenario.description, isNotEmpty);
      }
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      expect(state.scenarioId, 'classic');
    });

    test('«На грани»: бюджет урезан, звёзды недовольны, совет на взводе', () {
      final classic = newCareer(baseData.cloneForCareer());
      final data = baseData.cloneForCareer();
      final crisis = newCareer(data, scenarioId: 'crisis');
      expect(crisis.scenarioId, 'crisis');
      expect(crisis.clubState(arsenalId)!.transferBudgetEur,
          lessThan(classic.clubState(arsenalId)!.transferBudgetEur));
      expect(crisis.boardConfidence, lessThan(classic.boardConfidence));
      expect(crisis.fanMood, lessThan(classic.fanMood));
      final topId = RelationsEngine.squadIds(data, crisis).first;
      expect(crisis.players[topId]!.morale, lessThan(classic.players[topId]!.morale));
    });

    test('«Золотое поколение»: 2–3 молодых игрока получают рост потенциала', () {
      final classicData = baseData.cloneForCareer();
      final data = baseData.cloneForCareer();
      final golden = newCareer(data, scenarioId: 'golden_generation');
      var changed = 0;
      var youthProspects = 0;
      for (final entry in golden.players.entries) {
        if (entry.value.clubId != arsenalId) continue;
        final player = data.playerById(entry.key);
        if (player == null) continue;
        final basePlayer = classicData.playerById(entry.key);
        if (basePlayer != null && player.potential > basePlayer.potential) changed++;
        if (entry.value.isYouth && player.age <= 19) youthProspects++;
      }
      expect(changed, inInclusiveRange(2, 3));
      expect(youthProspects, greaterThanOrEqualTo(2));
      // Классика не трогает датасет: все игроки совпадают с базой.
      for (final player in classicData.allPlayers.where((p) => p.clubId == arsenalId)) {
        expect(player.overall, baseData.playerById(player.id)!.overall);
        expect(player.potential, baseData.playerById(player.id)!.potential);
      }
    });

    test('«Новый владелец», «Спящий гигант» и «Команда-сюрприз» меняют старт', () {
      final classicData = baseData.cloneForCareer();
      final classic = newCareer(classicData);
      final moneyData = baseData.cloneForCareer();
      final money = newCareer(moneyData, scenarioId: 'money_club');
      expect(money.clubState(arsenalId)!.transferBudgetEur,
          greaterThan(classic.clubState(arsenalId)!.transferBudgetEur + 10000000));
      expect(money.clubState(arsenalId)!.transferBudgetEur,
          greaterThan(classic.clubState(arsenalId)!.transferBudgetEur * 1.5));
      expect(money.objectiveTarget, lessThan(classic.objectiveTarget));

      final giantData = baseData.cloneForCareer();
      final giant = newCareer(giantData, scenarioId: 'sleeping_giant');
      expect(giant.clubReputation[arsenalId]!,
          greaterThan(classic.clubReputation[arsenalId]!));
      expect(giant.clubState(arsenalId)!.balanceEur, lessThan(classic.clubState(arsenalId)!.balanceEur));

      final underdogData = baseData.cloneForCareer();
      final underdog = newCareer(underdogData, scenarioId: 'underdog');
      expect(underdog.boardConfidence, greaterThan(classic.boardConfidence));
      expect(underdog.fanMood, greaterThan(classic.fanMood));
      final id = RelationsEngine.squadIds(underdogData, underdog).first;
      expect(underdog.players[id]!.morale, greaterThan(classic.players[id]!.morale));
    });

    test('сценарий и челлендж сохраняются, старые сейвы получают классику', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, scenarioId: 'money_club');
      state.challenge = ChallengeState(
        weekKey: '2026-W01',
        title: 'Тестовый челлендж',
        objective: 'wins',
        target: 4,
        objectiveText: 'Одержать 4 победы',
        startDate: '2025-07-01',
        deadlineDate: '2025-08-12',
        progress: 2,
      );
      final encoded = SaveCodec.encode(state);
      final restored = SaveCodec.decode(encoded);
      expect(restored.scenarioId, 'money_club');
      expect(restored.challenge, isNotNull);
      expect(restored.challenge!.progress, 2);
      expect(restored.challenge!.status, 'active');

      final raw = (jsonDecode(encoded) as Map).cast<String, dynamic>();
      raw.remove('scenarioId');
      raw.remove('challenge');
      raw['schemaVersion'] = 26;
      final old = SaveCodec.decodeMap(raw);
      expect(old.scenarioId, 'classic');
      expect(old.challenge, isNull);
    });
  });

  group('Сценарий недели', () {
    test('челлендж недели детерминирован и меняется на следующей неделе', () {
      final data = baseData.cloneForCareer();
      final monday = DateTime(2026, 3, 2);
      final a = ChallengeEngine.weekly(data, monday);
      final b = ChallengeEngine.weekly(data, monday.add(const Duration(days: 4)));
      expect(a.weekKey, b.weekKey);
      expect(a.seed, b.seed);
      expect(a.clubId, b.clubId);
      expect(a.scenarioId, b.scenarioId);
      expect(a.objective, b.objective);
      expect(a.title, contains(a.clubName));
      expect(data.clubById(a.clubId), isNotNull);
      expect(ScenarioLibrary.byId(a.scenarioId), isNotNull);
      expect(a.target, greaterThan(0));
      expect(a.durationDays, 42);

      // В пределах разных недель наборы различаются (проверяем на 6 неделях).
      final signatures = <String>{};
      for (var w = 0; w < 6; w++) {
        final def = ChallengeEngine.weekly(data, monday.add(Duration(days: 7 * w)));
        signatures.add('${def.weekKey}|${def.clubId}|${def.scenarioId}|${def.objective}');
      }
      expect(signatures.length, greaterThanOrEqualTo(5));
    });

    test('карьера-челлендж стартует с нужным клубом, сценарием и сидом', () {
      final def = ChallengeEngine.weekly(baseData, DateTime(2026, 3, 2));
      final created = ChallengeEngine.createCareer(baseData, def);
      final state = created.state;
      expect(state.clubId, def.clubId);
      expect(state.scenarioId, def.scenarioId);
      expect(state.careerSeed, def.seed);
      expect(state.challenge, isNotNull);
      expect(state.challenge!.isActive, isTrue);
      expect(state.challenge!.objective, def.objective);
      expect(state.challenge!.target, def.target);
      expect(state.chronicle.any((e) => e.kind == 'challenge'), isTrue);
      // Повторное создание даёт идентичную карьеру.
      final again = ChallengeEngine.createCareer(baseData, def).state;
      expect(again.clubId, state.clubId);
      expect(again.careerSeed, state.careerSeed);
      expect(again.challenge!.weekKey, state.challenge!.weekKey);
    });

    test('прогресс челленджа считается по матчам, завершается и пишется в хронику', () {
      final def = ChallengeDef(
        weekKey: '2025-W27',
        seed: 1234,
        clubId: arsenalId,
        clubName: 'Arsenal',
        scenarioId: 'classic',
        title: 'Тест · Arsenal',
        objective: 'goals',
        target: 12,
        objectiveText: 'Забить 12 голов',
        durationDays: 60,
      );
      final created = ChallengeEngine.createCareer(baseData, def);
      final data = created.data;
      final state = created.state;
      expect(state.challenge!.isActive, isTrue);
      // Забиваем по 5 голов в первых трёх матчах после старта.
      final fixtures = data.fixturesOfClub(arsenalId)
          .where((f) => f.season == state.season && f.date.compareTo(state.challenge!.startDate) >= 0)
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      final played = <String>[];
      for (final fixture in fixtures.take(3)) {
        final home = fixture.homeClubId == arsenalId;
        state.results[fixture.id] = FixtureResult(
          homeScore: home ? 5 : 0,
          awayScore: home ? 0 : 5,
        );
        played.add(fixture.date);
      }
      final date = DateTime.tryParse(played.last)!.add(const Duration(days: 1));
      final messages = ChallengeEngine.processDay(data, state, date);
      expect(messages, isNotEmpty);
      expect(state.challenge!.isDone, isTrue);
      expect(state.challenge!.grade, 'S'); // 15 голов при цели 12 → запас 3
      expect(state.chronicle.any((e) => e.kind == 'challenge' && e.weight == 3), isTrue);
      expect(state.newsFeed.any((a) => a.headline.contains('Челлендж недели выполнен')), isTrue);
    });

    test('просроченный челлендж помечается как не пройденный', () {
      final def = ChallengeDef(
        weekKey: '2025-W27',
        seed: 1234,
        clubId: arsenalId,
        clubName: 'Arsenal',
        scenarioId: 'classic',
        title: 'Тест · Arsenal',
        objective: 'wins',
        target: 4,
        objectiveText: 'Одержать 4 победы',
        durationDays: 10,
      );
      final created = ChallengeEngine.createCareer(baseData, def);
      final state = created.state;
      final date = DateTime.tryParse(state.challenge!.deadlineDate)!.add(const Duration(days: 1));
      final messages = ChallengeEngine.processDay(created.data, state, date);
      expect(messages, isNotEmpty);
      expect(state.challenge!.isFailed, isTrue);
      expect(ChallengeEngine.describe(state.challenge!), contains('Не пройдено'));
    });
  });

  group('Газета сезона и итоги карьеры', () {
    test('газета собирает заголовок, архивные итоги и записи хроники', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      state.seasonHistory.add(SeasonArchive(
        season: '2025/26',
        competitions: {
          'league:eng_premier': const ArchivedCompetition(
            competitionId: 'league:eng_premier',
            name: 'Английская Премьер-лига',
            kind: 'league',
            winnerClubId: arsenalId,
            winnerClubName: 'Arsenal',
          ),
        },
        awards: const SeasonAwards(
          playerOfSeasonId: 'p1',
          playerOfSeasonName: 'Игрок Арсенала',
          playerOfSeasonClubId: arsenalId,
          playerOfSeasonRating: 7.8,
          topScorerName: 'Игрок Арсенала',
          topScorerClubId: arsenalId,
          topScorerGoals: 24,
        ),
      ));
      state.addChronicle(kind: 'trophy', title: 'Премьер-лига: золото!', text: 'Arsenal выигрывает титул.', weight: 3, season: '2025/26');
      state.addChronicle(kind: 'transfer', title: 'Рекордный трансфер', text: 'Клуб подписал звезду.', weight: 2, season: '2025/26');
      state.addChronicle(kind: 'season', title: 'Старт сезона', text: '', weight: 1, season: '2025/26');

      final paper = ChronicleEngine.newspaper(data, state);
      expect(paper.season, '2025/26');
      expect(paper.headline, isNotEmpty);
      expect(paper.stories, isNotEmpty);
      expect(paper.stories.any((s) => s.title.contains('чемпион')), isTrue);
      expect(paper.stories.any((s) => s.title.contains('Игрок сезона')), isTrue);
      expect(paper.stories.length, lessThanOrEqualTo(6));

      expect(ChronicleEngine.trophiesCount(state), 1);
      expect(ChronicleEngine.careerScore(state), greaterThan(0));
      final highlights = ChronicleEngine.careerHighlights(state);
      expect(highlights, isNotEmpty);
      expect(highlights.first, contains('титул'));
      final summary = ChronicleEngine.careerSummary(state);
      expect(summary['trophies'], 1);
      expect(summary['seasons'], 1);

      // Пустая карьера не ломает газету.
      final fresh = newCareer(baseData.cloneForCareer());
      final freshPaper = ChronicleEngine.newspaper(data, fresh);
      expect(freshPaper.headline, isNotEmpty);
    });
  });
}
