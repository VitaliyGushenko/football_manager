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
  late Directory root;
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  CareerState newCareer(GameData data, {String clubId = arsenalId, int seed = 1}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: seed,
      );

  test('предложения клубов зависят от репутации тренера и не включают текущий клуб', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    expect(state.coachReputation, 50);

    state.coachReputation = 40;
    final lowOffers = JobOfferEngine.generateOffers(data, state, afterDismissal: false);
    expect(lowOffers, isNotEmpty);
    expect(lowOffers.length, lessThanOrEqualTo(JobOfferEngine.maxOffers));
    expect(lowOffers.every((offer) => offer.clubId != arsenalId), isTrue);
    expect(lowOffers.every((offer) => data.clubById(offer.clubId) != null), isTrue);
    expect(lowOffers.every((offer) => offer.season == state.season && offer.message.isNotEmpty), isTrue);
    final lowReps = lowOffers.map((offer) => data.clubById(offer.clubId)!.reputation).toList();
    expect(lowReps.every((rep) => rep >= 54 && rep <= 73), isTrue);

    state.coachReputation = 85;
    final highOffers = JobOfferEngine.generateOffers(data, state, afterDismissal: false);
    expect(highOffers, isNotEmpty);
    expect(highOffers.length, lessThanOrEqualTo(JobOfferEngine.maxOffers));
    expect(highOffers.every((offer) => offer.clubId != arsenalId), isTrue);
    final highReps = highOffers.map((offer) => data.clubById(offer.clubId)!.reputation).toList();
    expect(highReps.every((rep) => rep >= 79 && rep <= 95), isTrue);
    expect(highReps.reduce((a, b) => a + b) / highReps.length, greaterThan(lowReps.reduce((a, b) => a + b) / lowReps.length));
    // Стараемся предложить клубы из разных лиг.
    expect(highOffers.map((offer) => data.clubById(offer.clubId)!.leagueId).toSet().length, greaterThan(1));

    // После увольнения клубы скромнее: репутация не выше репутации тренера + 2.
    state.coachReputation = 70;
    final dismissedOffers = JobOfferEngine.generateOffers(data, state, afterDismissal: true, fromClubId: arsenalId);
    expect(dismissedOffers, isNotEmpty);
    expect(dismissedOffers.length, lessThanOrEqualTo(3));
    expect(dismissedOffers.every((offer) => offer.clubId != arsenalId), isTrue);
    expect(
      dismissedOffers.every((offer) => data.clubById(offer.clubId)!.reputation <= 79),
      isTrue,
    );
    expect(dismissedOffers.every((offer) => data.clubById(offer.clubId)!.reputation >= 63), isTrue);
    expect(dismissedOffers.every((offer) => offer.message.contains('шанс')), isTrue);
    // При той же репутации предложения после увольнения в среднем скромнее.
    final employedOffers = JobOfferEngine.generateOffers(data, state, afterDismissal: false, fromClubId: arsenalId);
    expect(employedOffers, isNotEmpty);
    final dismissedAvg = dismissedOffers.map((o) => data.clubById(o.clubId)!.reputation).reduce((a, b) => a + b) / dismissedOffers.length;
    final employedAvg = employedOffers.map((o) => data.clubById(o.clubId)!.reputation).reduce((a, b) => a + b) / employedOffers.length;
    expect(dismissedAvg, lessThan(employedAvg + 6));
  });

  test('принятие предложения: смена клуба, сброс клубных настроек, новая цель и лидержер', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data, seed: 7);
    // Имитируем увольнение из Арсенала.
    state.clubId = '';
    state.objectiveType = '';
    state.objectiveText = '';
    state.boardConfidence = 0;
    state.ledger.clear();
    state.lineup = ['x'];
    state.bench = ['y'];
    state.transferListed.add('player:x');
    state.trainingFocus = 'attack';
    state.trainingIntensity = 2;
    state.jobOffers.addAll(JobOfferEngine.generateOffers(data, state, afterDismissal: true, fromClubId: arsenalId));
    expect(state.jobOffers, isNotEmpty);
    final offer = state.jobOffers.first;
    final club = data.clubById(offer.clubId)!;

    expect(JobOfferEngine.acceptOffer(data, state, 'job:unknown'), isFalse);
    expect(state.clubId, isEmpty);

    expect(JobOfferEngine.acceptOffer(data, state, offer.id), isTrue);
    expect(state.clubId, club.id);
    expect(state.careerOver, isFalse);
    expect(state.careerOverReason, isEmpty);
    expect(state.jobOffers, isEmpty);
    expect(state.lineup, isEmpty);
    expect(state.bench, isEmpty);
    expect(state.transferListed, isEmpty);
    expect(state.loanListed, isEmpty);
    expect(state.incomingOffers, isEmpty);
    expect(state.trainingFocus, 'balanced');
    expect(state.trainingIntensity, 1);
    expect(state.boardConfidence, 60);
    expect(state.objectiveText, isNotEmpty);
    expect(state.objectiveType, isNotEmpty);
    expect(state.objectiveTarget, greaterThanOrEqualTo(1));
    final expectedObjective = BoardObjectiveRules.objectiveFor(data, club.leagueId, club.id);
    expect(state.objectiveType, expectedObjective.type);
    expect(state.objectiveTarget, expectedObjective.target);
    expect(state.ledger, hasLength(1));
    expect(state.ledger.first.category, 'budget');
    expect(state.ledger.first.description, contains('Бюджет клуба'));
    expect(state.inbox.first.category, 'club');
    expect(state.inbox.first.title, contains(club.name));
    expect(state.inbox.first.body, contains(state.objectiveText.toLowerCase()));

    // В новом клубе можно продолжать карьеру: ближайший матч и симуляция дня работают.
    expect(CareerEngine.nextUserFixture(data, state), isNotNull);
    final summary = CareerEngine.advanceOneDay(data, state);
    expect(summary.date, DateTime(2025, 7, 2));

    // Само предложение больше не принимается повторно.
    expect(JobOfferEngine.acceptOffer(data, state, offer.id), isFalse);
  });

  test('репутация тренера и предложения сохраняются в сейве; старые сейвы читаются', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data, seed: 3);
    state.coachReputation = 73;
    state.jobOffers.addAll(JobOfferEngine.generateOffers(data, state, afterDismissal: false));
    expect(state.jobOffers, isNotEmpty);

    final encoded = SaveCodec.encode(state);
    final loaded = SaveCodec.decode(encoded);
    expect(loaded.coachReputation, 73);
    expect(loaded.jobOffers.length, state.jobOffers.length);
    expect(loaded.jobOffers.first.clubId, state.jobOffers.first.clubId);
    expect(loaded.jobOffers.first.season, state.jobOffers.first.season);
    expect(loaded.jobOffers.first.message, state.jobOffers.first.message);

    // Старый сейв v8 без новых полей: репутация по умолчанию 50, предложений нет.
    final json = (jsonDecode(encoded) as Map).cast<String, dynamic>();
    json['schemaVersion'] = 8;
    json.remove('coachReputation');
    json.remove('jobOffers');
    final legacy = SaveCodec.decodeMap(json);
    expect(legacy.coachReputation, 50);
    expect(legacy.jobOffers, isEmpty);
  });
}
