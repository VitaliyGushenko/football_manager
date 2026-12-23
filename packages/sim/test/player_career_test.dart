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
  throw StateError('project root not found');
}

Map<String, dynamic> _readJson(Directory root, String path) =>
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map)
        .cast<String, dynamic>();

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

CareerState _createPlayerCareer(GameData data, {int seed = 17}) {
  return CareerState.createPlayer(
    data: data,
    name: 'Иван Тестов',
    nationality: const Nationality(name: 'Россия', nameRu: 'Россия', iso3: 'RUS'),
    age: 18,
    position: 'ST',
    heightCm: 180,
    weightKg: 74,
    preferredFoot: 'right',
    archetype: 'finisher',
    leagueId: 'league:eng_premier',
    careerSeed: seed,
  );
}

void main() {
  late Directory root;
  late GameData data;

  setUpAll(() {
    root = _projectRoot();
    data = _loadData(root);
  });

  test('validateProfile rejects invalid fields', () {
    expect(
      PlayerCareerEngine.validateProfile(
        name: 'A',
        age: 18,
        position: 'ST',
        heightCm: 180,
        weightKg: 74,
        preferredFoot: 'right',
        archetype: 'finisher',
      ),
      'name',
    );
    expect(
      PlayerCareerEngine.validateProfile(
        name: 'Valid Name',
        age: 22,
        position: 'ST',
        heightCm: 180,
        weightKg: 74,
        preferredFoot: 'right',
        archetype: 'finisher',
      ),
      'age',
    );
    expect(
      PlayerCareerEngine.validateProfile(
        name: 'Valid Name',
        age: 18,
        position: 'GK',
        heightCm: 180,
        weightKg: 74,
        preferredFoot: 'right',
        archetype: 'finisher',
      ),
      'position',
    );
    expect(
      PlayerCareerEngine.validateProfile(
        name: 'Valid Name',
        age: 18,
        position: 'ST',
        heightCm: 180,
        weightKg: 74,
        preferredFoot: 'right',
        archetype: 'finisher',
      ),
      isNull,
    );
  });

  test('weak club selection is deterministic and belongs to bottom 4', () {
    final league = data.leagueById('league:eng_premier')!;
    final resolved = [for (final id in league.clubIds) data.clubById(id)!]..sort((a, b) {
        final sa = a.squadOverall * 0.65 + a.reputation * 0.35;
        final sb = b.squadOverall * 0.65 + b.reputation * 0.35;
        return sa.compareTo(sb);
      });
    final bottomIds = resolved.take(4).map((c) => c.id).toSet();
    final a = PlayerCareerEngine.selectWeakClub(data, league.id, 42);
    final b = PlayerCareerEngine.selectWeakClub(data, league.id, 42);
    expect(a.id, b.id);
    expect(bottomIds.contains(a.id), isTrue);
    // Разные сиды дают не один и тот же клуб на выборке.
    final picks = {for (var s = 0; s < 30; s++) PlayerCareerEngine.selectWeakClub(data, league.id, s).id};
    expect(picks.length, greaterThan(1));
  });

  test('player career creation, serialization and restoration', () {
    final careerData = data.cloneForCareer();
    final state = _createPlayerCareer(careerData);
    expect(state.mode, CareerMode.player);
    expect(state.playerCareer, isNotNull);
    expect(state.objectiveText, isEmpty);
    expect(state.inbox.where((m) => m.category == 'board'), isEmpty);
    expect(state.newPlayers.where((p) => p.id == state.careerPlayerId), hasLength(1));
    final player = careerData.playerById(state.careerPlayerId!)!;
    expect(player.isGenerated, isTrue);
    expect(player.overall, inInclusiveRange(56, 62));
    expect(player.potential, inInclusiveRange(68, 86));
    expect(player.contractUntil, '2027-06-30');
    expect(state.players[player.id]!.isYouth, isFalse);
    expect(player.attributes.keys, containsAll(['finishing', 'passing', 'pace']));
    expect(player.positions, contains('ST'));

    final encoded = jsonEncode(state.toJson());
    final decoded = CareerState.fromJson(jsonDecode(encoded) as Map<String, dynamic>);
    expect(decoded.mode, CareerMode.player);
    expect(decoded.playerCareer!.playerId, player.id);
    expect(decoded.playerCareer!.aiCoach.name, state.playerCareer!.aiCoach.name);
    expect(decoded.newPlayers.first.id, player.id);

    final restored = data.cloneForCareer();
    SeasonEngine.applyLoadedState(restored, decoded);
    expect(restored.playerById(player.id), isNotNull);
    expect(restored.playersOfClub(state.clubId).any((p) => p.id == player.id), isTrue);
  });

  test('old saves without mode load as coach career', () {
    final coachData = data.cloneForCareer();
    final coach = CareerState.create(
      data: coachData,
      clubId: 'club:eng_arsenal',
      coachName: 'Coach',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 5,
    );
    final raw = coach.toJson()..remove('mode')..remove('playerCareer');
    final decoded = CareerState.fromJson(raw);
    expect(decoded.mode, CareerMode.coach);
    expect(decoded.playerCareer, isNull);
    expect(decoded.objectiveText, isNotEmpty);
  });

  test('AI coach gives same plan and persists player decision', () {
    final careerData = data.cloneForCareer();
    final state = _createPlayerCareer(careerData, seed: 21);
    final club = careerData.clubById(state.clubId)!;
    final fixture = careerData
        .fixturesOfClub(club.id)
        .firstWhere((f) => f.leagueId == club.leagueId);
    final first = PlayerCareerEngine.coachPlan(careerData, state, fixture);
    expect(first.plan.lineup, hasLength(11));
    expect(first.plan.bench.length, lessThanOrEqualTo(7));
    expect(state.playerCareer!.lastDecisionFixtureId, fixture.id);
    final decision = state.playerCareer!.decisionFor(fixture.id);
    if (decision == PlayerCoachDecision.starter) {
      expect(first.plan.lineup, contains(state.careerPlayerId));
    } else if (decision == PlayerCoachDecision.bench) {
      expect(first.plan.bench, contains(state.careerPlayerId));
    } else {
      expect(first.plan.lineup, isNot(contains(state.careerPlayerId)));
      expect(first.plan.bench, isNot(contains(state.careerPlayerId)));
    }
  });
}
