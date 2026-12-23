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

({GameData data, CareerState state}) _career(GameData base, {int seed = 17}) {
  final data = base.cloneForCareer();
  final state = CareerState.createPlayer(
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
  return (data: data, state: state);
}

void main() {
  late Directory root;
  late GameData base;

  setUpAll(() {
    root = _projectRoot();
    base = _loadData(root);
  });

  test('contract renewal offer appears, can be accepted and declined', () {
    final c = _career(base);
    final state = c.state;
    final data = c.data;
    final pc = state.playerCareer!;
    final ps = state.players[pc.playerId]!;
    ps.contractUntil = '2026-06-30';
    state.date = DateTime(2026, 1, 1);
    PlayerCareerEngine.processDay(data, state, DateTime(2026, 1, 1));
    final renewal = pc.offers
        .where((o) => o.kind == PlayerOfferKind.contract && o.clubId == state.clubId)
        .toList();
    expect(renewal, hasLength(1));
    final oldWage = ps.weeklyWageEur;
    expect(PlayerCareerEngine.acceptOffer(data, state, renewal.first.id), isTrue);
    expect(ps.contractUntil, isNot('2026-06-30'));
    expect(ps.weeklyWageEur, greaterThanOrEqualTo(oldWage));
    expect(pc.offers.any((o) => o.id == renewal.first.id), isFalse);

    // Отклонение предложения убирает его из списка.
    ps.contractUntil = '2026-06-30';
    state.date = DateTime(2026, 2, 1);
    PlayerCareerEngine.processDay(data, state, DateTime(2026, 2, 1));
    final second = pc.offers.where((o) => o.kind == PlayerOfferKind.contract).toList();
    expect(second, isNotEmpty);
    expect(PlayerCareerEngine.declineOffer(state, second.first.id), isTrue);
    expect(pc.offers.any((o) => o.id == second.first.id), isFalse);
  });

  test('transfer request and offer move player to another club', () {
    final c = _career(base);
    final state = c.state;
    final data = c.data;
    final pc = state.playerCareer!;
    final ps = state.players[pc.playerId]!;
    final oldClubId = ps.clubId!;
    final oldCoach = pc.aiCoach.name;
    expect(PlayerCareerEngine.requestTransfer(data, state), isTrue);
    expect(pc.transferRequested, isTrue);
    expect(pc.coachTrust, lessThan(50));

    state.date = DateTime(2026, 8, 10);
    PlayerCareerEngine.processDay(data, state, DateTime(2026, 8, 10));
    final transfers = pc.offers.where((o) => o.kind == PlayerOfferKind.transfer).toList();
    expect(transfers, isNotEmpty);
    final offer = transfers.first;
    expect(PlayerCareerEngine.acceptOffer(data, state, offer.id), isTrue);
    expect(state.clubId, offer.clubId);
    expect(ps.clubId, offer.clubId);
    expect(data.playerById(pc.playerId)!.clubId, offer.clubId);
    expect(data.playersOfClub(oldClubId).any((p) => p.id == pc.playerId), isFalse);
    expect(data.playersOfClub(offer.clubId).any((p) => p.id == pc.playerId), isTrue);
    expect(pc.transferRequested, isFalse);
    expect(pc.offers, isEmpty);
    // AI-тренер нового клуба (если стратегия клуба существует).
    final strategy = state.clubStrategies[offer.clubId];
    if (strategy != null) {
      expect(pc.aiCoach.name, strategy.managerName);
      expect(pc.aiCoach.quality, strategy.managerQuality);
    } else {
      expect(pc.aiCoach.name, oldCoach);
    }
    // После перехода игрок снова доступен для матчей нового клуба.
    final fixture = CareerEngine.nextUserFixture(data, state);
    expect(fixture, isNotNull);
    expect(fixture!.homeClubId == offer.clubId || fixture.awayClubId == offer.clubId, isTrue);
  });

  test('season transition for player skips dismissal and job offers', () {
    final c = _career(base);
    final state = c.state;
    final data = c.data;
    CareerEngine.advanceToEndOfSeason(data, state);
    expect(CareerEngine.isSeasonFinished(data, state), isTrue);
    final previousClub = state.clubId;
    final result = SeasonEngine.startNextSeason(data, state);
    expect(result.success, isTrue);
    expect(result.dismissed, isFalse);
    expect(state.mode, CareerMode.player);
    expect(state.season, '2026/27');
    expect(state.jobOffers, isEmpty);
    expect(state.objectiveText, isEmpty);
    expect(state.boardConfidence, 65);
    expect(state.clubId, previousClub);
    expect(result.jobOffers, isEmpty);
    // Сезон 2 доигрывается без тупика.
    expect(state.players[state.careerPlayerId!], isNotNull);
  });

  test('expired contract makes player a free agent and offers restore club', () {
    final c = _career(base);
    final state = c.state;
    final data = c.data;
    final pc = state.playerCareer!;
    final ps = state.players[pc.playerId]!;
    ps.contractUntil = '2026-06-30';
    CareerEngine.advanceToEndOfSeason(data, state);
    final result = SeasonEngine.startNextSeason(data, state);
    expect(result.success, isTrue);
    expect(state.clubId, isEmpty);
    expect(ps.clubId, isNull);
    expect(data.playerById(pc.playerId)!.clubId, isNull);
    expect(pc.offers.where((o) => o.kind == PlayerOfferKind.contract), isNotEmpty);
    // Ждём дни свободным агентом — движок не падает и даёт предложения.
    if (pc.offers.isEmpty) {
      for (var i = 0; i < 10 && pc.offers.isEmpty; i++) {
        CareerEngine.advanceOneDay(data, state);
      }
    }
    final freeOffer = pc.offers.firstWhere((o) => o.kind == PlayerOfferKind.contract);
    expect(PlayerCareerEngine.acceptOffer(data, state, freeOffer.id), isTrue);
    expect(state.clubId, freeOffer.clubId);
    expect(ps.clubId, freeOffer.clubId);
    expect(data.playersOfClub(freeOffer.clubId).any((p) => p.id == pc.playerId), isTrue);
  });

  test('personal training focus is valid and progression respects potential', () {
    final c = _career(base);
    final state = c.state;
    final data = c.data;
    final pc = state.playerCareer!;
    final player = data.playerById(pc.playerId)!;
    PlayerCareerEngine.setTrainingFocus(state, PlayerTrainingFocus.finishing);
    expect(pc.trainingFocus, 'finishing');
    expect(state.individualPrograms[pc.playerId], 'finishing');
    expect(TrainingEngine.isValidIndividualFocus('finishing'), isTrue);
    player.potential = player.overall + 1;
    final ps = state.players[pc.playerId]!;
    // Имитируем много недель тренировок: overall не выходит за potential.
    var date = DateTime(2025, 7, 7);
    for (var i = 0; i < 120; i++) {
      TrainingEngine.weeklyUpdate(data, state, date);
      date = date.add(const Duration(days: 7));
      expect(player.overall, lessThanOrEqualTo(player.potential));
      expect(player.potential, greaterThanOrEqualTo(player.overall));
    }
    expect(ps.trainingProgress, lessThan(10.5));
  });

  test('player is not auto-retired at 36 and career age continues', () {
    final c = _career(base);
    final state = c.state;
    final data = c.data;
    final pc = state.playerCareer!;
    final player = data.playerById(pc.playerId)!;
    player.age = 37;
    CareerEngine.advanceToEndOfSeason(data, state);
    final result = SeasonEngine.startNextSeason(data, state);
    expect(result.success, isTrue);
    expect(data.playerById(pc.playerId), isNotNull);
    expect(state.players[pc.playerId], isNotNull);
    expect(player.age, 38);
  });
}
