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

String _slotOf(Player p) {
  switch (p.primaryPosition) {
    case 'GK':
      return 'GK';
    case 'CB':
      return 'CB';
    case 'LB':
      return 'LB';
    case 'RB':
      return 'RB';
    case 'DM':
      return 'DM';
    case 'CM':
      return 'CM';
    case 'AM':
      return 'AM';
    case 'LW':
    case 'RW':
      return 'W';
    default:
      return 'ST';
  }
}

void main() {
  late Directory root;
  late GameData data;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    root = _projectRoot();
    data = _loadData(root);
  });

  CareerState newCareer({String clubId = arsenalId}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 1,
      );

  test('трансферные окна определяются по датам сезона', () {
    expect(TransferCalendar.windowFor(DateTime(2025, 7, 1)), TransferWindow.summer);
    expect(TransferCalendar.windowFor(DateTime(2025, 8, 31)), TransferWindow.summer);
    expect(TransferCalendar.windowFor(DateTime(2025, 9, 1)), TransferWindow.closed);
    expect(TransferCalendar.windowFor(DateTime(2025, 12, 31)), TransferWindow.closed);
    expect(TransferCalendar.windowFor(DateTime(2026, 1, 1)), TransferWindow.winter);
    expect(TransferCalendar.windowFor(DateTime(2026, 2, 1)), TransferWindow.winter);
    expect(TransferCalendar.windowFor(DateTime(2026, 2, 2)), TransferWindow.closed);
    expect(TransferCalendar.isOpen(DateTime(2025, 7, 15)), isTrue);
    expect(TransferCalendar.isOpen(DateTime(2025, 10, 15)), isFalse);
  });

  test('в новой карьере есть реальные свободные агенты', () {
    final state = newCareer();
    final freeIds = state.players.entries.where((e) => e.value.clubId == null).map((e) => e.key).toSet();
    expect(freeIds.length, data.freeAgents.length);
    expect(freeIds.length, greaterThan(50));
    expect(data.freeAgents.map((p) => p.name).any((name) => name.contains('Depay')), isTrue);
    expect(state.lineup, isEmpty);
  });

  test('цена и зарплатные требования зависят от статуса и репутации клуба', () {
    final state = newCareer();
    final rice = data.playersOfClub(arsenalId).firstWhere((p) => p.name == 'Declan Rice');
    final before = TransferEngine.askingPrice(data, state, rice.id);
    final listed = TransferEngine.toggleTransferListed(state, rice.id);
    expect(listed.success, isTrue);
    expect(state.transferListed, contains(rice.id));
    final after = TransferEngine.askingPrice(data, state, rice.id);
    expect(after, lessThan(before));
    TransferEngine.toggleTransferListed(state, rice.id);

    // Игрок среднего клуба: в слабый клуб зарплата выше, чем в топ-клуб.
    final midPlayer = data.playersOfClub('club:eng_west_ham_united').firstWhere((p) => p.overall >= 79 && p.age <= 28);
    final toWeak = TransferEngine.wageDemand(data, state, midPlayer.id, 'club:eng_burnley');
    final toTop = TransferEngine.wageDemand(data, state, midPlayer.id, 'club:eng_liverpool');
    expect(toWeak, greaterThanOrEqualTo(toTop));
  });

  test('покупка игрока: отказ, контрпредложение и успешная сделка', () {
    final state = newCareer();
    final budgetBefore = state.clubState(arsenalId)!.transferBudgetEur;
    final balanceBefore = state.clubState(arsenalId)!.balanceEur;
    final squadBefore = TransferEngine.squadSize(state, arsenalId);
    expect(squadBefore, lessThan(30));

    Player? target;
    var asking = 0;
    var wage = 0;
    for (final player in data.allPlayers) {
      final ps = state.players[player.id]!;
      if (ps.clubId == null || ps.clubId == arsenalId) continue;
      final club = data.clubById(ps.clubId!);
      if (club == null || club.reputation > 80) continue;
      if (player.age < 21 || player.age > 27 || player.overall < 78 || player.overall > 84) continue;
      final price = TransferEngine.askingPrice(data, state, player.id);
      if (price <= 0 || price > budgetBefore ~/ 3) continue;
      final demandedWage = TransferEngine.wageDemand(data, state, player.id, arsenalId);
      if (demandedWage > 250000) continue;
      target = player;
      asking = price;
      wage = demandedWage;
      break;
    }
    expect(target, isNotNull, reason: 'не найден доступный трансферный таргет для Арсенала');
    final sellerId = state.players[target!.id]!.clubId!;
    final sellerBudgetBefore = state.clubState(sellerId)!.transferBudgetEur;
    final sellerBalanceBefore = state.clubState(sellerId)!.balanceEur;

    final low = TransferEngine.bidForPlayer(
      data: data,
      state: state,
      playerId: target.id,
      feeEur: (asking * 0.5).round(),
      wageEur: wage,
      years: 4,
      rolePromise: 'key_player',
    );
    expect(low.accepted, isFalse);
    expect(low.nextFeeEur, asking);
    expect(low.message, contains('требует'));

    final mid = TransferEngine.bidForPlayer(
      data: data,
      state: state,
      playerId: target.id,
      feeEur: (asking * 0.9).round(),
      wageEur: wage,
      years: 4,
      rolePromise: 'key_player',
    );
    expect(mid.accepted, isFalse);
    expect(mid.countered, isTrue);
    expect(mid.nextFeeEur, asking);

    final ok = TransferEngine.bidForPlayer(
      data: data,
      state: state,
      playerId: target.id,
      feeEur: asking,
      wageEur: wage,
      years: 4,
      rolePromise: 'key_player',
    );
    expect(ok.accepted, isTrue, reason: ok.message);
    expect(ok.record, isNotNull);
    expect(state.players[target.id]!.clubId, arsenalId);
    expect(state.players[target.id]!.weeklyWageEur, wage);
    expect(state.players[target.id]!.contractUntil, '${state.date.year + 4}-06-30');
    expect(state.clubState(arsenalId)!.transferBudgetEur, budgetBefore - asking);
    expect(state.clubState(arsenalId)!.balanceEur, balanceBefore - asking);
    expect(state.clubState(sellerId)!.transferBudgetEur, sellerBudgetBefore + (asking * 0.7).round());
    expect(state.clubState(sellerId)!.balanceEur, sellerBalanceBefore + asking);
    expect(TransferEngine.squadSize(state, arsenalId), squadBefore + 1);
    expect(state.transferHistory.last.fromClubId, sellerId);
    expect(state.transferHistory.last.toClubId, arsenalId);
    expect(state.newsFeed.first.category, 'transfer');
    expect(state.inbox.any((message) => message.category == 'transfer'), isFalse);
    expect(
      state.ledger.any((e) => e.category == 'transfer' && e.amountEur == -asking && e.description.contains('Покупка')),
      isTrue,
    );
    final numbers = data
        .playersOfClub(arsenalId)
        .map((p) => state.players[p.id]!)
        .where((ps) => ps.clubId == arsenalId)
        .map((ps) => ps.squadNumber)
        .toList();
    expect(numbers.whereType<int>().toSet().length, numbers.whereType<int>().length);
  });

  test('репутационный барьер: звезда в расцвете не идёт в слабый клуб без исключения', () {
    // Слабый клуб с местом в заявке.
    Club? weakClub;
    for (final club in data.clubs) {
      if (club.reputation > 68) continue;
      if (TransferEngine.squadSize(newCareer(clubId: club.id), club.id) >= 30) continue;
      weakClub = club;
      break;
    }
    expect(weakClub, isNotNull);
    final state = newCareer(clubId: weakClub!.id);
    final clubState = state.clubState(weakClub.id)!;
    // Тестовые бюджеты, чтобы проверять именно решение игрока, а не лимит средств.
    clubState.transferBudgetEur = 600000000;
    clubState.wageBudgetEurPerWeek = 8000000;
    clubState.balanceEur = 600000000;

    Player? star;
    var asking = 0;
    var demand = 0;
    for (final player in data.playersOfClub('club:esp_real_madrid')) {
      if (player.age < 24 || player.age > 28 || player.overall < 85) continue;
      final price = TransferEngine.askingPrice(data, state, player.id);
      if (price <= 0) continue;
      star = player;
      asking = price;
      demand = TransferEngine.wageDemand(data, state, player.id, weakClub.id);
      break;
    }
    expect(star, isNotNull);

    final withoutException = TransferEngine.bidForPlayer(
      data: data,
      state: state,
      playerId: star!.id,
      feeEur: asking,
      wageEur: demand,
      years: 4,
      rolePromise: 'rotation',
    );
    expect(withoutException.accepted, isFalse);
    expect(withoutException.message, contains('репутацией'));
    expect(withoutException.nextWageEur, (demand * 1.4).round());

    final withException = TransferEngine.bidForPlayer(
      data: data,
      state: state,
      playerId: star.id,
      feeEur: asking,
      wageEur: withoutException.nextWageEur!,
      years: 4,
      rolePromise: 'key_player',
    );
    expect(withException.accepted, isTrue, reason: withException.message);
    expect(state.players[star.id]!.clubId, weakClub.id);
  });

  test('вне окна трансферы недоступны, но свободного агента подписать можно', () {
    final state = newCareer();
    state.date = DateTime(2025, 9, 15);
    final foreign = data.playersOfClub('club:eng_chelsea').firstWhere((p) => p.overall >= 78 && p.overall <= 84);
    final rejected = TransferEngine.bidForPlayer(
      data: data,
      state: state,
      playerId: foreign.id,
      feeEur: 90000000,
      wageEur: 200000,
      years: 3,
      rolePromise: 'rotation',
    );
    expect(rejected.accepted, isFalse);
    expect(rejected.message, contains('окно закрыто'));

    final loanRejected = TransferEngine.loanRequest(data: data, state: state, playerId: foreign.id);
    expect(loanRejected.accepted, isFalse);
    expect(loanRejected.message, contains('окно закрыто'));

    final freeAgent = data.freeAgents.firstWhere((p) => p.overall >= 76 && p.age <= 31);
    final demand = TransferEngine.wageDemand(data, state, freeAgent.id, arsenalId);
    final signed = TransferEngine.bidForPlayer(
      data: data,
      state: state,
      playerId: freeAgent.id,
      feeEur: 0,
      wageEur: demand,
      years: 2,
      rolePromise: 'key_player',
    );
    expect(signed.accepted, isTrue, reason: signed.message);
    expect(state.players[freeAgent.id]!.clubId, arsenalId);
    expect(signed.record!.fromClubId, isNull);
    expect(signed.record!.feeEur, 0);
    expect(state.newsFeed.first.headline, contains('Свободный агент'));
    expect(state.inbox.any((message) => message.category == 'transfer'), isFalse);
  });

  test('аренда игрока: переход, доля зарплаты и запрет покупки арендованного', () {
    final state = newCareer();
    expect(TransferEngine.squadSize(state, arsenalId), lessThan(30));
    final wageBefore = TransferEngine.wageBill(state, arsenalId);

    const groupMin = {'GK': 2, 'DEF': 7, 'MID': 7, 'FWD': 3};
    Player? target;
    for (final player in data.allPlayers) {
      final ps = state.players[player.id]!;
      if (ps.clubId == null || ps.clubId == arsenalId) continue;
      if (player.age > 22 || player.overall < 68 || player.overall > 76) continue;
      final sellerRoster = data.playersOfClub(ps.clubId!);
      if (sellerRoster.length <= 21) continue;
      final groupCount = sellerRoster.where((p) => p.positionGroup == player.positionGroup).length;
      if (groupCount <= groupMin[player.positionGroup]!) continue;
      target = player;
      break;
    }
    expect(target, isNotNull);
    final sellerId = state.players[target!.id]!.clubId!;
    final sellerSquadBefore = TransferEngine.squadSize(state, sellerId);

    final loan = TransferEngine.loanRequest(
      data: data,
      state: state,
      playerId: target.id,
      loanWageSharePct: 50,
      rolePromise: 'first_team',
    );
    expect(loan.accepted, isTrue, reason: loan.message);
    final ps = state.players[target.id]!;
    expect(ps.clubId, arsenalId);
    expect(ps.loanParentClubId, sellerId);
    expect(ps.loanWageSharePct, 50);
    expect(ps.loanEndDate, '2026-06-30');
    expect(loan.record!.isLoan, isTrue);
    expect(loan.record!.feeEur, 0);
    expect(TransferEngine.squadSize(state, arsenalId), lessThanOrEqualTo(30));
    expect(TransferEngine.squadSize(state, sellerId), sellerSquadBefore - 1);
    expect(TransferEngine.wageBill(state, arsenalId), wageBefore + (ps.weeklyWageEur * 0.5).round());

    final buyLoaned = TransferEngine.bidForPlayer(
      data: data,
      state: state,
      playerId: target.id,
      feeEur: TransferEngine.askingPrice(data, state, target.id),
      wageEur: TransferEngine.wageDemand(data, state, target.id, arsenalId),
      years: 3,
      rolePromise: 'rotation',
    );
    expect(buyLoaned.accepted, isFalse);
    expect(buyLoaned.message, contains('аренде'));
  });

  test('входящие предложения по выставленному игроку и продажа', () {
    final state = newCareer();
    final squad = data.playersOfClub(arsenalId).toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    const groupMin = {'GK': 2, 'DEF': 7, 'MID': 7, 'FWD': 3};
    final groupCounts = <String, int>{};
    for (final player in squad) {
      groupCounts[player.positionGroup] = (groupCounts[player.positionGroup] ?? 0) + 1;
    }
    // Игрок не из топ-3, достаточно сильный для интереса, и на его позиции есть запас.
    final candidate = squad.skip(3).firstWhere(
          (p) =>
              p.overall >= 78 &&
              p.age <= 28 &&
              (groupCounts[p.positionGroup] ?? 0) > groupMin[p.positionGroup]!,
        );
    final listed = TransferEngine.toggleTransferListed(state, candidate.id);
    expect(listed.success, isTrue);

    for (var i = 0; i < 35 && state.incomingOffers.isEmpty; i++) {
      CareerEngine.advanceOneDay(data, state);
    }
    expect(state.incomingOffers, isNotEmpty, reason: 'за 35 дней окна не пришло ни одного предложения');
    final offer = state.incomingOffers.firstWhere(
      (o) => o.playerId == candidate.id && !o.isSwap,
      orElse: () => state.incomingOffers.where((o) => !o.isSwap).first,
    );
    final offerPlayerId = offer.playerId;
    final buyerId = offer.fromClubId;
    final userBudgetBefore = state.clubState(arsenalId)!.transferBudgetEur;
    final userBalanceBefore = state.clubState(arsenalId)!.balanceEur;
    final squadBefore = TransferEngine.squadSize(state, arsenalId);

    final result = TransferEngine.respondToOffer(data, state, offer.id, accept: true);
    expect(result.success, isTrue, reason: result.message);
    expect(state.players[offerPlayerId]!.clubId, buyerId);
    expect(state.incomingOffers.any((o) => o.id == offer.id), isFalse);
    expect(state.transferListed, isNot(contains(offerPlayerId)));
    if (!offer.isLoan) {
      expect(state.clubState(arsenalId)!.transferBudgetEur, userBudgetBefore + (offer.feeEur * 0.7).round());
      expect(state.clubState(arsenalId)!.balanceEur, userBalanceBefore + offer.feeEur);
    }
    expect(TransferEngine.squadSize(state, arsenalId), squadBefore - 1);
    expect(state.transferHistory.last.fromClubId, arsenalId);
    expect(state.transferHistory.last.toClubId, buyerId);
    expect(state.newsFeed.first.category, 'transfer');
    final offerInbox = state.inbox.where((message) => message.targetId == offer.id).toList();
    expect(offerInbox, isNotEmpty);
    expect(offerInbox.every((message) => message.category == 'transfer'), isTrue);
    expect(offerInbox.every((message) => message.isRead), isTrue);
    if (!offer.isLoan) {
      expect(
        state.ledger.any((e) => e.category == 'transfer' && e.amountEur == offer.feeEur && e.description.contains('Продажа')),
        isTrue,
      );
    }
  });

  test('ИИ-трансферы за летнее окно реалистичны', () {
    final state = newCareer();
    for (var i = 0; i < 62; i++) {
      CareerEngine.advanceOneDay(data, state);
    }
    expect(TransferCalendar.windowFor(state.date), TransferWindow.closed);

    final aiRecords = state.transferHistory.where((r) => r.fromClubId != null || r.toClubId != arsenalId).toList();
    expect(aiRecords.length, greaterThan(20), reason: 'ИИ должен проводить трансферы');
    expect(aiRecords.any((r) => r.toClubId != arsenalId), isTrue);
    // ИИ не покупает игроков пользователя напрямую (только через предложения).
    expect(aiRecords.every((r) => r.fromClubId != arsenalId), isTrue);

    final bySlot = <String, int>{};
    final byClub = <String, int>{};
    for (final record in aiRecords) {
      final player = data.playerById(record.playerId)!;
      final buyer = data.clubById(record.toClubId)!;
      expect(record.fromClubId, isNot(record.toClubId));
      if (record.fromClubId != null) {
        final seller = data.clubById(record.fromClubId!)!;
        final gap = seller.reputation - buyer.reputation;
        if (player.age >= 23 && player.age <= 29 && player.overall >= 80) {
          expect(gap, lessThanOrEqualTo(12), reason: '${player.name}: ${seller.name} → ${buyer.name}');
        }
        if (player.overall >= 75) {
          expect(gap, lessThanOrEqualTo(18), reason: '${player.name}: ${seller.name} → ${buyer.name}');
        }
      }
      final key = '${record.toClubId}|${_slotOf(player)}';
      bySlot[key] = (bySlot[key] ?? 0) + 1;
      byClub[record.toClubId] = (byClub[record.toClubId] ?? 0) + 1;
      expect(buyer.reputation, greaterThan(0));
    }
    expect(
      bySlot.values.every((count) => count <= TransferEngine.maxPerSlotPerWindow),
      isTrue,
      reason: 'больше ${TransferEngine.maxPerSlotPerWindow} подписаний на позицию за окно',
    );
    expect(
      byClub.values.every((count) => count <= TransferEngine.maxSigningsPerWindowAI),
      isTrue,
      reason: 'больше ${TransferEngine.maxSigningsPerWindowAI} подписаний клубом за окно',
    );
    expect(byClub.length, greaterThan(20), reason: 'слишком мало клубов усилилось');

    // После окна: размеры заявок и позиционные минимумы в порядке, бюджеты не отрицательны.
    for (final club in data.clubs) {
      final size = TransferEngine.squadSize(state, club.id);
      expect(size, inInclusiveRange(18, 30), reason: '${club.name}: $size игроков');
      final clubState = state.clubState(club.id)!;
      expect(clubState.transferBudgetEur, greaterThanOrEqualTo(0), reason: club.name);
      expect(TransferEngine.wageBill(state, club.id), lessThanOrEqualTo(clubState.wageBudgetEurPerWeek), reason: '${club.name}: зарплаты');
      final roster = <Player>[];
      for (final entry in state.players.entries) {
        if (entry.value.clubId == club.id) roster.add(data.playerById(entry.key)!);
      }
      int count(String group) => roster.where((p) => p.positionGroup == group).length;
      expect(count('GK'), greaterThanOrEqualTo(2), reason: '${club.name} GK');
      expect(count('DEF'), greaterThanOrEqualTo(7), reason: '${club.name} DEF');
      expect(count('MID'), greaterThanOrEqualTo(7), reason: '${club.name} MID');
      expect(count('FWD'), greaterThanOrEqualTo(3), reason: '${club.name} FWD');
    }
  });

  test('минимальный срок в клубе: новичка ИИ нельзя выкупить или арендовать раньше двух лет', () {
    final gameData = data.cloneForCareer();
    final state = CareerState.create(
      data: gameData,
      clubId: arsenalId,
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 901,
    );
    state.clubState(arsenalId)!
      ..transferBudgetEur = 500000000
      ..balanceEur = 500000000
      ..wageBudgetEurPerWeek = 10000000;
    Player? target;
    for (final player in gameData.allPlayers) {
      final ps = state.players[player.id]!;
      if (ps.clubId == null || ps.clubId == arsenalId) continue;
      final club = gameData.clubById(ps.clubId!);
      if (club == null || club.reputation > 80) continue;
      if (player.age < 21 || player.age > 27 || player.overall < 78 || player.overall > 84) continue;
      final roster = <Player>[];
      for (final entry in state.players.entries) {
        if (entry.value.clubId != ps.clubId) continue;
        final p = gameData.playerById(entry.key);
        if (p != null) roster.add(p);
      }
      final groupCount = roster.where((p) => p.positionGroup == player.positionGroup).length;
      if (groupCount <= (TransferEngine.groupMin[player.positionGroup] ?? 0)) continue;
      target = player;
      break;
    }
    expect(target, isNotNull);
    final sellerId = state.players[target!.id]!.clubId!;
    state.transferHistory.add(TransferRecord(
      id: 'transfer:recent-test',
      date: isoDate(DateTime(state.date.year, 1, 15)),
      playerId: target.id,
      fromClubId: null,
      toClubId: sellerId,
      feeEur: 1000000,
      wageEur: state.players[target.id]!.weeklyWageEur,
      years: 3,
      isLoan: false,
    ));
    expect(TransferEngine.hasCompletedMinimumStay(state, target.id), isFalse);

    final fee = TransferEngine.askingPrice(gameData, state, target.id);
    final wage = TransferEngine.wageDemand(gameData, state, target.id, arsenalId);
    final rejected = TransferEngine.bidForPlayer(
      data: gameData,
      state: state,
      playerId: target.id,
      feeEur: fee,
      wageEur: wage,
      years: 3,
      rolePromise: 'key_player',
    );
    expect(rejected.accepted, isFalse);
    expect(rejected.message, contains('менее двух лет'));

    final loanRejected = TransferEngine.loanRequest(
      data: gameData,
      state: state,
      playerId: target.id,
      loanWageSharePct: 50,
      rolePromise: 'first_team',
    );
    expect(loanRejected.accepted, isFalse);
    expect(loanRejected.message, contains('менее двух лет'));

    state.date = DateTime(2027, 7, 1);
    expect(TransferEngine.hasCompletedMinimumStay(state, target.id), isTrue);
    final newFee = TransferEngine.askingPrice(gameData, state, target.id);
    final newWage = TransferEngine.wageDemand(gameData, state, target.id, arsenalId);
    final accepted = TransferEngine.bidForPlayer(
      data: gameData,
      state: state,
      playerId: target.id,
      feeEur: newFee,
      wageEur: newWage,
      years: 3,
      rolePromise: 'key_player',
    );
    expect(accepted.accepted, isTrue, reason: accepted.message);
    expect(state.players[target.id]!.clubId, arsenalId);
  });

  test('пользователь может выкупить топ-вратаря из клуба с тремя вратарями', () {
    final gameData = data.cloneForCareer();
    final state = CareerState.create(
      data: gameData,
      clubId: 'club:fra_paris_saint_germain',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 38,
      careerSeed: 555,
    );
    state.clubState(state.clubId)!
      ..transferBudgetEur = 500000000
      ..balanceEur = 500000000
      ..wageBudgetEurPerWeek = 10000000;

    Player? target;
    for (final player in gameData.allPlayers) {
      if (player.positionGroup != 'GK' || player.overall < 85 || player.age > 32) continue;
      final ps = state.players[player.id];
      if (ps == null || ps.clubId == null || ps.clubId == state.clubId) continue;
      var gkCount = 0;
      for (final entry in state.players.entries) {
        if (entry.value.clubId != ps.clubId) continue;
        final other = gameData.playerById(entry.key);
        if (other != null && other.positionGroup == 'GK') gkCount++;
      }
      if (gkCount == 3) {
        target = player;
        break;
      }
    }
    expect(target, isNotNull);
    final fee = TransferEngine.askingPrice(gameData, state, target!.id);
    final wage = TransferEngine.wageDemand(gameData, state, target.id, state.clubId);
    final result = TransferEngine.bidForPlayer(
      data: gameData,
      state: state,
      playerId: target.id,
      feeEur: fee,
      wageEur: wage,
      years: 4,
      rolePromise: 'key_player',
    );
    expect(result.accepted, isTrue, reason: result.message);
    expect(state.players[target.id]!.clubId, state.clubId);
  });

  test('клуб ИИ с двумя вратарями подписывает третьего даже при полной заявке', () {
    final gameData = data.cloneForCareer();
    const targetClub = 'club:ita_lazio';
    final state = CareerState.create(
      data: gameData,
      clubId: 'club:eng_wrexham',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 777,
    );
    final clubState = state.clubState(targetClub)!;
    clubState
      ..transferBudgetEur = 300000000
      ..balanceEur = 300000000
      ..wageBudgetEurPerWeek = 5000000;

    int gkCount() {
      var count = 0;
      for (final entry in state.players.entries) {
        if (entry.value.clubId != targetClub) continue;
        final p = gameData.playerById(entry.key);
        if (p != null && p.positionGroup == 'GK') count++;
      }
      return count;
    }

    expect(gkCount(), 2);
    expect(TransferEngine.squadSize(state, targetClub), 30);
    for (var day = 0; day < 62; day++) {
      state.date = DateTime(2025, 7, 1).add(Duration(days: day));
      TransferEngine.processDailyAI(gameData, state);
    }
    expect(gkCount(), greaterThanOrEqualTo(3));
    expect(TransferEngine.squadSize(state, targetClub), lessThanOrEqualTo(30));
  });
}
