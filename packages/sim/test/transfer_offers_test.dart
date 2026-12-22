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

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer(GameData data) => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 31,
      );

  test('клубы сами присылают предложения по игрокам пользователя', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final seenOffers = <String>{};
    var sawActiveOffer = false;
    for (var day = 0; day < 45; day++) {
      state.date = DateTime(2025, 7, 1).add(Duration(days: day));
      TransferEngine.processDailyAI(data, state);
      expect(
        state.incomingOffers.length,
        lessThanOrEqualTo(TransferEngine.maxActiveIncomingOffers),
      );
      for (final offer in state.incomingOffers) {
        if (seenOffers.add(offer.id)) sawActiveOffer = true;
      }
    }
    expect(sawActiveOffer, isTrue, reason: 'клубы должны сами предлагать трансферы');
    expect(seenOffers, isNotEmpty);
    expect(state.transferOfferAttempts, isNotEmpty);
    expect(seenOffers.length, lessThanOrEqualTo(45 * TransferEngine.maxIncomingOffersPerDay));

    // Попытки сохраняются вместе с карьерой.
    final restored = SaveCodec.decode(SaveCodec.encode(state));
    expect(restored.transferOfferAttempts.length, state.transferOfferAttempts.length);
    expect(
      restored.transferOfferAttempts.first.feeEur,
      state.transferOfferAttempts.first.feeEur,
    );
  });

  test('один клуб не спамит одинаковыми предложениями, а после паузы повышает сумму (максимум 3 раза)', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    for (var day = 0; day < 62; day++) {
      state.date = DateTime(2025, 7, 1).add(Duration(days: day));
      TransferEngine.processDailyAI(data, state);
      // Отклоняем все предложения, чтобы проверить поведение клуба при отказе.
      for (final offer in List<TransferOffer>.of(state.incomingOffers)) {
        final before = state.incomingOffers.length;
        final result = TransferEngine.respondToOffer(data, state, offer.id, accept: false);
        expect(result.success, isTrue);
        expect(state.incomingOffers.length, before - 1);
      }
    }
    final attempts = state.transferOfferAttempts;
    expect(attempts, isNotEmpty);
    final groups = <String, List<TransferOfferAttempt>>{};
    for (final attempt in attempts) {
      groups.putIfAbsent('${attempt.playerId}|${attempt.clubId}', () => []).add(attempt);
    }
    var hasRepeat = false;
    for (final group in groups.values) {
      group.sort((a, b) => a.date.compareTo(b.date));
      expect(group.length, lessThanOrEqualTo(TransferEngine.maxOfferAttemptsPerClubPlayer));
      for (var i = 1; i < group.length; i++) {
        final previous = group[i - 1];
        final next = group[i];
        hasRepeat = true;
        final gapDays = parseIsoDate(next.date).difference(parseIsoDate(previous.date)).inDays;
        expect(
          gapDays,
          greaterThanOrEqualTo(TransferEngine.offerRetryCooldownDays),
          reason: '${next.clubId} → ${next.playerId} повторил предложение слишком рано',
        );
        expect(previous.isSwap, isFalse, reason: 'обмен не должен повторяться тем же клубом');
        if (previous.isLoan) {
          expect(next.isLoan, isTrue);
          expect(next.loanWageSharePct, greaterThan(previous.loanWageSharePct));
        } else {
          expect(next.isLoan, isFalse);
          expect(next.feeEur, greaterThan(previous.feeEur));
        }
      }
    }
    expect(hasRepeat, isTrue, reason: 'за окно должен найтись хотя бы один повтор после паузы с улучшением');
  });

  test('входящее предложение приходит во входящие и закрывается после ответа', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    TransferOffer? created;
    for (var day = 0; day < 45 && created == null; day++) {
      state.date = DateTime(2025, 7, 1).add(Duration(days: day));
      TransferEngine.processDailyAI(data, state);
      if (state.incomingOffers.isNotEmpty) created = state.incomingOffers.first;
    }
    expect(created, isNotNull, reason: 'за окно должно прийти хотя бы одно предложение');
    final offer = created!;
    final messages = state.inbox
        .where((message) => message.actionType == transferOfferInboxAction && message.targetId == offer.id)
        .toList();
    expect(messages, hasLength(1));
    expect(messages.first.category, 'transfer');
    expect(messages.first.requiresAction, isTrue);
    expect(messages.first.isRead, isFalse);
    final result = TransferEngine.respondToOffer(data, state, offer.id, accept: false);
    expect(result.success, isTrue);
    final message = state.inbox.firstWhere((item) => item.id == messages.first.id);
    expect(message.isRead, isTrue);
  });

  test('торговля по входящему предложению: контрпредложение, повышение и сделка', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final squad = data.playersOfClub(arsenalId).toList()..sort((a, b) => b.overall.compareTo(a.overall));
    const groupMin = {'GK': 2, 'DEF': 7, 'MID': 7, 'FWD': 3};
    final groupCounts = <String, int>{};
    for (final player in squad) {
      groupCounts[player.positionGroup] = (groupCounts[player.positionGroup] ?? 0) + 1;
    }
    final target = squad.skip(3).firstWhere(
          (p) =>
              p.overall >= 78 &&
              p.age <= 28 &&
              (groupCounts[p.positionGroup] ?? 0) > groupMin[p.positionGroup]!,
        );
    final buyerId = data.clubs
        .map((club) => club.id)
        .firstWhere((id) => id != arsenalId && TransferEngine.squadSize(state, id) < TransferEngine.maxSquadSize);
    final buyerState = state.clubState(buyerId)!;
    buyerState
      ..transferBudgetEur = 500000000
      ..balanceEur = 500000000
      ..wageBudgetEurPerWeek = 50000000;
    final asking = TransferEngine.askingPrice(data, state, target.id);
    final today = isoDate(state.date);
    final offer = TransferOffer(
      id: 'offer:negotiate',
      playerId: target.id,
      fromClubId: buyerId,
      toClubId: arsenalId,
      feeEur: asking,
      wageEur: TransferEngine.wageDemand(data, state, target.id, buyerId),
      years: 3,
      rolePromise: 'rotation',
      isLoan: false,
      loanWageSharePct: 50,
      createdDate: today,
      expiresDate: isoDate(state.date.add(const Duration(days: 7))),
    );
    state.incomingOffers.add(offer);
    state.addInboxMessage(
      category: 'transfer',
      title: 'Предложение по игроку: ${target.shortName}',
      body: 'old',
      requiresAction: true,
      actionType: transferOfferInboxAction,
      targetId: offer.id,
      relatedIds: [target.id, buyerId],
    );

    final counter = TransferEngine.counterIncomingOffer(
      data: data,
      state: state,
      offerId: offer.id,
      feeEur: (asking * 2).round(),
    );
    expect(counter.accepted, isFalse);
    expect(counter.countered, isTrue);
    expect(counter.nextFeeEur, isNotNull);
    expect(counter.nextFeeEur!, greaterThan(asking));
    final updated = state.incomingOffers.firstWhere((item) => item.id == offer.id);
    expect(updated.feeEur, counter.nextFeeEur);
    final updateMessages = state.inbox
        .where((message) => message.actionType == transferOfferInboxAction && message.targetId == offer.id)
        .toList();
    expect(updateMessages, hasLength(1));
    expect(updateMessages.first.body, contains(formatEuroShort(counter.nextFeeEur!)));
    expect(updateMessages.first.isRead, isFalse);

    final accepted = TransferEngine.counterIncomingOffer(
      data: data,
      state: state,
      offerId: offer.id,
      feeEur: counter.nextFeeEur!,
    );
    expect(accepted.accepted, isTrue, reason: accepted.message);
    expect(state.players[target.id]!.clubId, buyerId);
    expect(state.incomingOffers.any((item) => item.id == offer.id), isFalse);
    expect(state.transferHistory.last.feeEur, counter.nextFeeEur);
    expect(
      state.inbox
          .where((message) => message.actionType == transferOfferInboxAction && message.targetId == offer.id)
          .every((message) => message.isRead),
      isTrue,
    );
  });

  test('торговля по аренде: доля зарплаты растёт в рамках бюджета покупателя', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final squad = data.playersOfClub(arsenalId).toList()..sort((a, b) => b.overall.compareTo(a.overall));
    const groupMin = {'GK': 2, 'DEF': 7, 'MID': 7, 'FWD': 3};
    final groupCounts = <String, int>{};
    for (final player in squad) {
      groupCounts[player.positionGroup] = (groupCounts[player.positionGroup] ?? 0) + 1;
    }
    final target = squad.skip(3).firstWhere(
          (p) =>
              p.age <= 25 &&
              (groupCounts[p.positionGroup] ?? 0) > groupMin[p.positionGroup]!,
        );
    final buyerId = data.clubs
        .map((club) => club.id)
        .firstWhere((id) => id != arsenalId && TransferEngine.squadSize(state, id) < TransferEngine.maxSquadSize);
    final buyerState = state.clubState(buyerId)!;
    final ps = state.playerState(target.id)!;
    buyerState
      ..transferBudgetEur = 500000000
      ..balanceEur = 500000000
      ..wageBudgetEurPerWeek =
          TransferEngine.wageBill(state, buyerId) + (ps.weeklyWageEur * 60 / 100).round();
    final today = isoDate(state.date);
    final offer = TransferOffer(
      id: 'offer:loan-negotiate',
      playerId: target.id,
      fromClubId: buyerId,
      toClubId: arsenalId,
      feeEur: 0,
      wageEur: ps.weeklyWageEur,
      years: 0,
      rolePromise: 'first_team',
      isLoan: true,
      loanWageSharePct: 50,
      createdDate: today,
      expiresDate: isoDate(state.date.add(const Duration(days: 7))),
    );
    state.incomingOffers.add(offer);
    final counter = TransferEngine.counterIncomingOffer(
      data: data,
      state: state,
      offerId: offer.id,
      loanWageSharePct: 100,
    );
    expect(counter.countered, isTrue);
    expect(counter.nextLoanWageSharePct, inInclusiveRange(50, 60));
    final accepted = TransferEngine.counterIncomingOffer(
      data: data,
      state: state,
      offerId: offer.id,
      loanWageSharePct: counter.nextLoanWageSharePct!,
    );
    expect(accepted.accepted, isTrue, reason: accepted.message);
    expect(state.players[target.id]!.clubId, buyerId);
    expect(state.players[target.id]!.loanParentClubId, arsenalId);
    expect(state.players[target.id]!.loanWageSharePct, counter.nextLoanWageSharePct);
  });

  test('торговля по обмену: встречная доплата согласуется', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final userState = state.clubState(arsenalId)!;
    userState
      ..transferBudgetEur = 500000000
      ..balanceEur = 500000000
      ..wageBudgetEurPerWeek = 50000000;
    final buyerId = data.clubs
        .map((club) => club.id)
        .firstWhere((id) => id != arsenalId && TransferEngine.squadSize(state, id) < TransferEngine.maxSquadSize);
    final buyerState = state.clubState(buyerId)!;
    buyerState
      ..transferBudgetEur = 500000000
      ..balanceEur = 500000000
      ..wageBudgetEurPerWeek = 50000000;
    final userPlayers = data.playersOfClub(arsenalId).toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    final buyerPlayers = data.playersOfClub(buyerId).toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    Player? userPlayer;
    Player? incomingPlayer;
    var userValue = 0;
    var incomingValue = 0;
    for (final candidate in userPlayers.skip(3)) {
      final candidateValue = TransferEngine.askingPrice(data, state, candidate.id);
      for (final incoming in buyerPlayers) {
        if (incoming.positionGroup != candidate.positionGroup) continue;
        if (incoming.age < 20 || incoming.age > 31) continue;
        final incomingValueCandidate = TransferEngine.askingPrice(data, state, incoming.id);
        if (incomingValueCandidate < candidateValue) {
          userPlayer = candidate;
          incomingPlayer = incoming;
          userValue = candidateValue;
          incomingValue = incomingValueCandidate;
          break;
        }
      }
      if (userPlayer != null) break;
    }
    expect(userPlayer, isNotNull);
    expect(incomingPlayer, isNotNull);
    final today = isoDate(state.date);
    final offer = TransferOffer(
      id: 'offer:swap-negotiate',
      playerId: userPlayer!.id,
      fromClubId: buyerId,
      toClubId: arsenalId,
      feeEur: 0,
      wageEur: TransferEngine.wageDemand(data, state, incomingPlayer!.id, arsenalId),
      years: PlayerTalks.preferredContractYears(data, incomingPlayer.id),
      rolePromise: 'first_team',
      isLoan: false,
      loanWageSharePct: 50,
      createdDate: today,
      expiresDate: isoDate(state.date.add(const Duration(days: 7))),
      incomingPlayerId: incomingPlayer.id,
      cashAdjustmentEur: 0,
    );
    state.incomingOffers.add(offer);
    state.addInboxMessage(
      category: 'transfer',
      title: 'Предложение обмена: ${userPlayer.shortName}',
      body: 'old',
      requiresAction: true,
      actionType: transferOfferInboxAction,
      targetId: offer.id,
      relatedIds: [userPlayer.id, buyerId],
    );
    final maxWilling = (userValue * 1.15).round() - incomingValue;
    expect(maxWilling, greaterThan(0));
    final countered = TransferEngine.counterIncomingOffer(
      data: data,
      state: state,
      offerId: offer.id,
      cashAdjustmentEur: maxWilling + 1000000,
    );
    expect(countered.countered, isTrue);
    expect(countered.nextCashAdjustmentEur, greaterThan(0));
    final updated = state.incomingOffers.firstWhere((item) => item.id == offer.id);
    expect(updated.cashAdjustmentEur, countered.nextCashAdjustmentEur);
    final accepted = TransferEngine.counterIncomingOffer(
      data: data,
      state: state,
      offerId: offer.id,
      cashAdjustmentEur: countered.nextCashAdjustmentEur,
    );
    expect(accepted.accepted, isTrue, reason: accepted.message);
    expect(state.players[incomingPlayer.id]!.clubId, arsenalId);
    expect(state.players[userPlayer.id]!.clubId, buyerId);
    expect(state.incomingOffers.any((item) => item.id == offer.id), isFalse);
    expect(
      state.inbox
          .where((message) => message.actionType == transferOfferInboxAction && message.targetId == offer.id)
          .every((message) => message.isRead),
      isTrue,
    );
  });
}
