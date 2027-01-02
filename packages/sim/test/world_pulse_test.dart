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
  const cityId = 'club:eng_manchester_city';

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

  group('Тренеры ИИ как персонажи', () {
    test('персона, репутация и давление создаются и сохраняются', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final strategy = ClubStrategyEngine.strategyOf(data, state, cityId);
      expect(ClubStrategy.personas, contains(strategy.persona));
      expect(strategy.personaLabelRu, isNotEmpty);
      expect(strategy.reputation, inInclusiveRange(0, 100));
      expect(strategy.pressure, inInclusiveRange(0, 100));

      final encoded = SaveCodec.encode(state);
      final restored = SaveCodec.decode(encoded);
      final restoredStrategy = ClubStrategyEngine.strategyOf(data, restored, cityId);
      expect(restoredStrategy.persona, strategy.persona);
      expect(restoredStrategy.reputation, strategy.reputation);

      // Назначение нового тренера меняет персону и обнуляет давление.
      final oldName = strategy.managerName;
      ClubStrategyEngine.replaceManager(data, state, cityId, tag: 'test', date: state.date);
      final replaced = ClubStrategyEngine.strategyOf(data, state, cityId);
      expect(replaced.managerName, isNot(oldName));
      expect(ClubStrategy.personas, contains(replaced.persona));
      expect(replaced.pressure, lessThanOrEqualTo(15));
    });

    test('старые сохранения без персоны читаются с дефолтами', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final json = (jsonDecode(SaveCodec.encode(state)) as Map).cast<String, dynamic>();
      final strategies = (json['clubStrategies'] as Map).cast<String, dynamic>();
      final raw = (strategies[cityId] as Map).cast<String, dynamic>();
      raw.remove('persona');
      raw.remove('reputation');
      raw.remove('pressure');
      strategies[cityId] = raw;
      final restored = SaveCodec.decodeMap(json);
      final strategy = restored.clubStrategies[cityId]!;
      expect(ClubStrategy.personas, contains(strategy.persona));
      expect(strategy.pressure, 15);
      expect(strategy.reputation, 55);
    });
  });

  group('Лента мира', () {
    test('за сезон мир выдаёт события разных типов, детерминированно и без переполнения', () {
      List<String> run(int seed) {
        final data = baseData.cloneForCareer();
        final state = newCareer(data, seed: seed);
        var guard = 0;
        while (!CareerEngine.isSeasonFinished(data, state) && guard < 400) {
          CareerEngine.advanceOneDay(data, state);
          final active = state.clubEvents.activeEvent;
          if (active != null) {
            ClubEventEngine.resolve(data, state, active.id, active.choices.first.id, date: state.date);
          }
          guard++;
        }
        final kinds = <String>[];
        // За сезон лента вытесняет старые записи — собираем по ходу нельзя,
        // поэтому проверяем итоговую ленту и счётчики.
        for (final item in state.story.worldFeed) {
          kinds.add(item.kind);
        }
        return [
          ...kinds.map((k) => 'feed:$k'),
          'total=${state.story.counters['world_feed_total'] ?? 0}',
          'takeovers=${state.story.counters['world_takeovers'] ?? 0}',
          'wonderkids=${state.story.counters['world_wonderkids'] ?? 0}',
        ];
      }

      final a = run(101);
      final b = run(101);
      expect(a, b);
      final total = int.parse(a.firstWhere((e) => e.startsWith('total=')).split('=').last);
      expect(total, greaterThan(80));
      final kinds = a.where((e) => e.startsWith('feed:')).map((e) => e.substring(5)).toSet();
      expect(kinds.length, greaterThanOrEqualTo(3));
      final c = run(303);
      expect(c, isNot(a));
    });

    test('провальный клуб давит на тренера: давление растёт, появляется лента', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, seed: 7);
      // Сити проигрывает все матчи сезона, остальные матчи лиги доиграны.
      final fixtures = data.fixturesOfLeague('league:eng_premier').where((f) => f.round <= 14).toList();
      for (final f in fixtures) {
        final home = f.homeClubId == cityId;
        if (f.homeClubId == cityId || f.awayClubId == cityId) {
          state.results[f.id] = FixtureResult(homeScore: home ? 0 : 3, awayScore: home ? 3 : 0);
        } else {
          state.results.putIfAbsent(f.id, () => const FixtureResult(homeScore: 1, awayScore: 0));
        }
      }
      final strategy = ClubStrategyEngine.strategyOf(data, state, cityId);
      final pressureBefore = strategy.pressure;
      final seenKinds = <String>{};
      for (var i = 0; i < 20; i++) {
        final date = DateTime(2025, 11, 1 + i);
        state.date = date;
        WorldPulseEngine.processDay(data, state, date);
        for (final item in state.story.worldFeed) {
          seenKinds.add(item.kind);
        }
      }
      expect(strategy.pressure, greaterThan(pressureBefore));
      expect(strategy.pressure, greaterThanOrEqualTo(40));
      expect(seenKinds.any((k) => k == 'pressure' || k == 'leader' || k == 'bottom'), isTrue);
      // Лента ограничена по размеру.
      expect(state.story.worldFeed.length, lessThanOrEqualTo(StoryDirectorState.maxFeed));
    });

    test('смена владельца: редкое событие с инвестициями, новостью и записью в ленте', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, seed: 505);
      // Наполняем таблицы результатами, чтобы появились проблемные клубы.
      for (final league in data.leagues) {
        final fixtures = data.fixturesOfLeague(league.id).where((f) => f.round <= 10).toList();
        for (var i = 0; i < fixtures.length; i++) {
          final f = fixtures[i];
          final homeWin = i.isEven;
          state.results[f.id] = FixtureResult(homeScore: homeWin ? 2 : 0, awayScore: homeWin ? 0 : 2);
        }
      }
      var found = false;
      for (var i = 0; i < 160 && !found; i++) {
        final date = DateTime(2025, 10, 1).add(Duration(days: i));
        state.date = date;
        WorldPulseEngine.processDay(data, state, date);
        found = state.story.worldFeed.any((item) => item.kind == 'takeover');
      }
      expect(found, isTrue);
      expect(state.story.counters['world_takeovers'] ?? 0, greaterThanOrEqualTo(1));
      expect(state.newsFeed.any((a) => a.headline.contains('Новый владелец')), isTrue);
      final takeoverItem = state.story.worldFeed.firstWhere((item) => item.kind == 'takeover');
      expect(takeoverItem.clubId, isNotNull);
      expect(takeoverItem.clubId, isNot(arsenalId));
      expect(takeoverItem.importance, 3);
      // В одном сезоне смена владельца мира случается не больше раза.
      final takeoversInSeason = state.story.worldFeed.where((item) => item.kind == 'takeover').length;
      expect(takeoversInSeason, 1);
    });
  });

  group('Арки 0.53', () {
    test('финальная библиотека: 30 арок, 130+ событий, 20+ цепочек', () {
      expect(StoryArcLibrary.all.length, greaterThanOrEqualTo(30));
      expect(EventLibrary.all.length, greaterThanOrEqualTo(130));
      final chainIds = {for (final t in EventLibrary.chainTemplates) t.chainId!};
      expect(chainIds.length, greaterThanOrEqualTo(20));
      for (final arc in StoryArcLibrary.all) {
        for (final stage in arc.stages) {
          if (stage.beatTemplateId != null) {
            expect(EventLibrary.has(stage.beatTemplateId!), isTrue, reason: '${arc.id}/${stage.id}');
          }
        }
      }
      final ids = StoryArcLibrary.all.map((a) => a.id).toSet();
      expect(ids.length, StoryArcLibrary.all.length);
      final eventIds = EventLibrary.all.map((t) => t.id).toSet();
      expect(eventIds.length, EventLibrary.all.length);
    });

    test('сохранение переносит ленту мира и персоны тренеров', () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data, seed: 13);
      state.story.addFeed(const WorldFeedItem(
        id: 'feed:test',
        date: '2025-09-01',
        kind: 'takeover',
        text: 'Тестовое событие мира',
        clubId: cityId,
        importance: 3,
      ));
      final encoded = SaveCodec.encode(state);
      final restored = SaveCodec.decode(encoded);
      expect(restored.story.worldFeed, hasLength(1));
      expect(restored.story.worldFeed.first.kind, 'takeover');
      expect(restored.story.worldFeed.first.clubId, cityId);
    });
  });
}
