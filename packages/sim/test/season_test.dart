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
  const premierId = 'league:eng_premier';
  const championshipId = 'league:eng_championship';
  const mbappeId = 'player:fc26_231747';

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  CareerState newCareer(GameData data) => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 1,
      );

  test('cloneForCareer изолирует игроков от базового датасета', () {
    final clone = baseData.cloneForCareer();
    final originalAge = baseData.playerById(mbappeId)!.age;
    clone.playerById(mbappeId)!.age = originalAge + 5;
    expect(baseData.playerById(mbappeId)!.age, originalAge);
    expect(clone.playerById(mbappeId)!.age, originalAge + 5);
  });

  test('нельзя начать новый сезон, пока матчи не доиграны', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final result = SeasonEngine.startNextSeason(data, state);
    expect(result.success, isFalse);
    expect(result.message, contains('не завершён'));
    expect(state.season, '2025/26');
  });

  test('переход сезона: повышение/понижение, аренды, контракты, развитие, календарь и загрузка', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final ledgerBefore = state.ledger.length;

    // Арендуем молодого игрока, чтобы проверить возврат из аренды.
    const groupMin = {'GK': 2, 'DEF': 7, 'MID': 7, 'FWD': 3};
    Player? loanTarget;
    for (final player in data.allPlayers) {
      final ps = state.players[player.id]!;
      if (ps.clubId == null || ps.clubId == arsenalId) continue;
      if (player.age > 22 || player.overall < 68 || player.overall > 76) continue;
      final sellerRoster = <Player>[];
      for (final entry in state.players.entries) {
        if (entry.value.clubId == ps.clubId) sellerRoster.add(data.playerById(entry.key)!);
      }
      if (sellerRoster.length <= 21) continue;
      if (sellerRoster.where((p) => p.positionGroup == player.positionGroup).length <= groupMin[player.positionGroup]!) {
        continue;
      }
      loanTarget = player;
      break;
    }
    expect(loanTarget, isNotNull);
    final parentId = state.players[loanTarget!.id]!.clubId!;
    final loan = TransferEngine.loanRequest(data: data, state: state, playerId: loanTarget.id);
    expect(loan.accepted, isTrue, reason: loan.message);
    expect(state.players[loanTarget.id]!.loanParentClubId, parentId);

    // Игрок с истекающим контрактом в клубе пользователя.
    final expiring = data.playersOfClub(arsenalId).firstWhere(
          (p) => state.players[p.id]!.contractUntil.compareTo('2026-06-30') <= 0 && p.id != loanTarget!.id,
          orElse: () => throw StateError('нет игрока с истекающим контрактом'),
        );

    // Молодой перспективный игрок для проверки взросления.
    final young = data.allPlayers.firstWhere((p) => p.age <= 19 && p.potential - p.overall >= 8 && p.clubId != null);
    final youngOverallBefore = young.overall;
    final youngPotentialBefore = young.potential;
    final mbappeAgeBefore = data.playerById(mbappeId)!.age;
    final balanceBefore = state.clubState(arsenalId)!.balanceEur;
    final budgetBefore = state.clubState(arsenalId)!.transferBudgetEur;

    // Доигрываем сезон.
    final finished = CareerEngine.advanceToEndOfSeason(data, state);
    expect(finished.seasonFinished, isTrue);
    final finalPremier = LeagueTable.compute(data, state, premierId);
    final finalChampionship = LeagueTable.compute(data, state, championshipId);
    final promotedIds = finalChampionship.take(3).map((r) => r.clubId).toList();
    final relegatedIds = finalPremier.skip(finalPremier.length - 3).map((r) => r.clubId).toList();

    final transition = SeasonEngine.startNextSeason(data, state);
    expect(transition.success, isTrue, reason: transition.message);
    expect(transition.newSeason, '2026/27');
    // 3 из Чемпионшипа + 3 из Ла Лиги 2, по 3 из пула нижних дивизионов
    // в каждом из 11 чемпионатов (для Англии и Испании — во вторые дивизионы).
    expect(transition.promoted, hasLength(39));
    expect(transition.relegated, hasLength(39));
    expect(state.season, '2026/27');
    expect(isoDate(state.date), '2026-07-01');
    expect(state.results, isEmpty);
    expect(state.transferListed, isEmpty);
    expect(state.loanListed, isEmpty);
    expect(state.incomingOffers, isEmpty);
    // 3 726 матчей лиг (сезоны 2+ — круговой календарь) + 46 стартовых матчей кубков
    // + 432 матча общего этапа еврокубков (3 × 144).
    expect(state.fixtures, hasLength(4672));

    // Выпускники академий добавлены в датасет и карьеру, ветераны 36+ завершили карьеру.
    expect(state.newPlayers, isNotEmpty);
    expect(data.allPlayers.length, greaterThan(baseData.allPlayers.length));
    expect(state.players.length, lessThanOrEqualTo(data.allPlayers.length));
    expect(
      state.players.keys.every((id) => data.playerById(id) != null),
      isTrue,
      reason: 'Все игроки карьеры должны быть в датасете',
    );
    expect(
      baseData.allPlayers.where((p) => p.age >= 36 && state.players.containsKey(p.id)),
      isEmpty,
      reason: 'Ветераны 36+ должны завершать карьеру на смене сезона',
    );
    expect(state.playerDevelopment, isNotEmpty);

    // Повышение/понижение.
    final newPremier = data.leagueById(premierId)!;
    final newChampionship = data.leagueById(championshipId)!;
    for (final id in promotedIds) {
      expect(newPremier.clubIds, contains(id));
      expect(newChampionship.clubIds, isNot(contains(id)));
      expect(data.clubById(id)!.leagueId, premierId);
    }
    for (final id in relegatedIds) {
      expect(newChampionship.clubIds, contains(id));
      expect(newPremier.clubIds, isNot(contains(id)));
      expect(data.clubById(id)!.leagueId, championshipId);
    }
    expect(newPremier.clubIds, hasLength(20));
    expect(newChampionship.clubIds, hasLength(24));

    // Календарь нового сезона.
    final premierFixtures = data.fixturesOfLeague(premierId);
    expect(premierFixtures, hasLength(380));
    expect(premierFixtures.every((f) => f.season == '2026/27'), isTrue);
    expect(premierFixtures.every((f) => f.date.startsWith('2026-') || f.date.startsWith('2027-')), isTrue);
    expect(premierFixtures.first.date.compareTo('2026-08-01'), greaterThanOrEqualTo(0));
    for (final clubId in newPremier.clubIds) {
      expect(
        data.fixturesOfClub(clubId).where((f) => f.leagueId == premierId && f.season == '2026/27').length,
        38,
        reason: clubId,
      );
    }
    expect(data.fixturesOfLeague(championshipId), hasLength(552));
    for (final clubId in newChampionship.clubIds) {
      expect(
        data.fixturesOfClub(clubId).where((f) => f.leagueId == championshipId && f.season == '2026/27').length,
        46,
        reason: clubId,
      );
    }
    // Кубки нового сезона перегенерированы: только стартовые раунды
    // национальных кубков (включая клубы Ла Лиги 2 в Кубке Испании).
    final newCups = state.fixtures.where((f) => f.season == '2026/27' && isCupId(f.leagueId)).toList();
    expect(newCups, hasLength(52));
    expect(newCups.every((f) => f.round == 1), isTrue);
    expect(data.fixturesOfLeague('cup:eng_fa').where((f) => f.season == '2026/27'), hasLength(12));
    expect(CareerEngine.isSeasonFinished(data, state), isFalse);

    // Аренда вернулась.
    final returned = state.players[loanTarget.id]!;
    expect(returned.clubId, parentId);
    expect(returned.loanParentClubId, isNull);
    expect(returned.loanEndDate, isNull);

    // Истёкший контракт пользователя не продлён «Арсеналом»: игрок либо остался
    // свободным агентом, либо сразу подписан другим клубом (ИИ добирает заявку).
    final expiredPs = state.players[expiring.id]!;
    expect(expiredPs.clubId, isNot(arsenalId));
    if (expiredPs.clubId == null) {
      expect(expiredPs.squadNumber, isNull);
    } else {
      expect(expiredPs.squadNumber, isNotNull);
    }

    // Взросление и прогресс.
    expect(data.playerById(mbappeId)!.age, mbappeAgeBefore + 1);
    expect(state.players[mbappeId]!.appearances, 0);
    expect(state.players[mbappeId]!.goals, 0);
    expect(state.players[mbappeId]!.fitness, 100);
    expect(data.playerById(young.id)!.age, 20);
    expect(data.playerById(young.id)!.overall, greaterThanOrEqualTo(youngOverallBefore));
    expect(data.playerById(young.id)!.potential, greaterThanOrEqualTo(data.playerById(young.id)!.overall));
    expect(youngPotentialBefore, greaterThanOrEqualTo(youngOverallBefore));
    final development = state.playerDevelopment[young.id]!;
    expect(development.age, data.playerById(young.id)!.age);
    expect(development.overall, data.playerById(young.id)!.overall);
    expect(development.attributes, data.playerById(young.id)!.attributes);

    // Бюджеты и леджер. После калибровки экономики трансферный бюджет
    // пересчитывается от доходов (правило 0.9× от накопленного бюджета), а
    // баланс пополняется призовыми и спонсорским бонусом.
    expect(state.clubState(arsenalId)!.balanceEur, greaterThan(balanceBefore));
    expect(state.clubState(arsenalId)!.transferBudgetEur, greaterThan(budgetBefore));
    expect(state.ledger.sublist(ledgerBefore).any((e) => e.category == 'prize'), isTrue);
    expect(state.ledger.sublist(ledgerBefore).any((e) => e.category == 'budget'), isTrue);
    expect(state.ledger.sublist(ledgerBefore).any((e) => e.category == 'operations'), isTrue);

    // Заявки и позиционные минимумы после возврата аренд и истечения контрактов.
    for (final club in data.clubs) {
      final roster = <Player>[];
      for (final entry in state.players.entries) {
        if (entry.value.clubId == club.id) roster.add(data.playerById(entry.key)!);
      }
      expect(roster.length, inInclusiveRange(18, 30), reason: '${club.name}: ${roster.length}');
      int count(String group) => roster.where((p) => p.positionGroup == group).length;
      expect(count('GK'), greaterThanOrEqualTo(2), reason: '${club.name} GK');
      expect(count('DEF'), greaterThanOrEqualTo(7), reason: '${club.name} DEF');
      expect(count('MID'), greaterThanOrEqualTo(7), reason: '${club.name} MID');
      expect(count('FWD'), greaterThanOrEqualTo(3), reason: '${club.name} FWD');
    }

    // Сохранение/загрузка после перехода сезона.
    final encoded = SaveCodec.encode(state);
    final loaded = SaveCodec.decode(encoded);
    expect(loaded.season, '2026/27');
    expect(loaded.playerDevelopment.length, state.playerDevelopment.length);
    final freshData = baseData.cloneForCareer();
    SeasonEngine.applyLoadedState(freshData, loaded);
    expect(freshData.leagueById(premierId)!.clubIds, containsAll(promotedIds));
    expect(freshData.leagueById(championshipId)!.clubIds, containsAll(relegatedIds));
    expect(freshData.fixturesOfLeague(premierId), hasLength(380));
    expect(freshData.fixturesOfLeague(premierId).every((f) => f.season == '2026/27'), isTrue);
    expect(freshData.playerById(mbappeId)!.age, mbappeAgeBefore + 1);
    expect(freshData.playerById(mbappeId)!.overall, state.playerDevelopment[mbappeId]!.overall);
    expect(loaded.results, isEmpty);

    // Второй сезон стартует и играется.
    final nextMatch = CareerEngine.advanceToNextUserMatch(freshData, loaded);
    expect(nextMatch.userMatch, isNotNull);
    expect(isoDate(loaded.date).startsWith('2026-'), isTrue);
    expect(loaded.results, isNotEmpty);
  });

  test('ежемесячные финансы пишутся в леджер и меняют баланс', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final balanceBefore = state.clubState(arsenalId)!.balanceEur;
    final ledgerBefore = state.ledger.length;

    // 1 июля -> 1 августа.
    for (var i = 0; i < 31; i++) {
      CareerEngine.advanceOneDay(data, state);
    }
    expect(isoDate(state.date), '2025-08-01');
    final newEntries = state.ledger.sublist(ledgerBefore);
    final revenue = newEntries.where((e) => e.category == 'revenue').fold<int>(0, (s, e) => s + e.amountEur);
    final wages = newEntries.where((e) => e.category == 'wages').fold<int>(0, (s, e) => s + e.amountEur);
    final operations =
        newEntries.where((e) => e.category == 'operations').fold<int>(0, (s, e) => s + e.amountEur);
    expect(revenue, greaterThan(0));
    expect(wages, lessThan(0));
    expect(operations, lessThan(0));
    expect(state.clubState(arsenalId)!.balanceEur, balanceBefore + revenue + wages + operations);
  });
}
