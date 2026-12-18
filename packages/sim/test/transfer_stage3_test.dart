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
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
  );
}

void _giveMoney(CareerState state, String clubId) {
  final clubState = state.clubState(clubId);
  if (clubState == null) return;
  clubState.transferBudgetEur = 500000000;
  clubState.wageBudgetEurPerWeek = 10000000;
  clubState.balanceEur = 500000000;
}

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer({String clubId = arsenalId, int seed = 1}) => CareerState.create(
        data: baseData,
        clubId: clubId,
        coachName: 'Тест',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: seed,
      );

  ({CareerState state, Player outPlayer, Player inPlayer, String sellerId, int cash})?
      findSwapScenario({required bool userPays}) {
    const userClubs = [
      'club:eng_west_ham_united',
      'club:eng_everton',
      'club:eng_brighton_and_hove_albion',
      'club:eng_aston_villa',
      arsenalId,
    ];
    for (final userClubId in userClubs) {
      final state = newCareer(clubId: userClubId);
      _giveMoney(state, userClubId);
      final userClub = baseData.clubById(userClubId)!;
      final roster = baseData.playersOfClub(userClubId);
      for (final out in roster) {
        final outPs = state.playerState(out.id);
        if (outPs == null || outPs.loanParentClubId != null) continue;
        if (out.age > 31) continue;
        final outgoingValue = TransferEngine.askingPrice(baseData, state, out.id);
        if (outgoingValue <= 0) continue;
        for (final target in baseData.allPlayers) {
          final targetPs = state.playerState(target.id);
          if (targetPs == null ||
              targetPs.clubId == null ||
              targetPs.clubId == userClubId ||
              targetPs.loanParentClubId != null) {
            continue;
          }
          if (target.positionGroup != out.positionGroup) continue;
          if (target.age > 32) continue;
          final seller = baseData.clubById(targetPs.clubId!);
          if (seller == null) continue;
          if (seller.rivalClubIds.contains(userClubId) ||
              userClub.rivalClubIds.contains(seller.id)) {
            continue;
          }
          final targetAsking = TransferEngine.askingPrice(baseData, state, target.id);
          if (targetAsking <= 0) continue;
          final adjustment = targetAsking - outgoingValue;
          if (userPays) {
            if (adjustment <= 0 || adjustment > 150000000) continue;
          } else {
            if (adjustment >= 0 || -adjustment > 150000000) continue;
          }
          final outInterest = TransferEngine.playerInterest(
            data: baseData,
            state: state,
            playerId: out.id,
            buyingClubId: seller.id,
            rolePromise: 'first_team',
          );
          if (outInterest.refuses) continue;
          final targetInterest = TransferEngine.playerInterest(
            data: baseData,
            state: state,
            playerId: target.id,
            buyingClubId: userClubId,
            rolePromise: 'key_player',
          );
          if (targetInterest.refuses) continue;
          _giveMoney(state, seller.id);
          final result = TransferEngine.proposeSwap(
            data: baseData,
            state: state,
            targetPlayerId: target.id,
            userPlayerId: out.id,
            cashAdjustmentEur: adjustment,
            rolePromise: 'key_player',
          );
          if (result.accepted) {
            return (
              state: state,
              outPlayer: out,
              inPlayer: target,
              sellerId: seller.id,
              cash: adjustment,
            );
          }
        }
      }
    }
    return null;
  }

  test('желание игрока: сильный не хочет в слабый клуб, а игрок не хочет в слабую лигу', () {
    Club? weakClub;
    for (final club in baseData.clubs) {
      if (club.reputation > 68) continue;
      if (TransferEngine.squadSize(newCareer(clubId: club.id), club.id) >= 30) continue;
      weakClub = club;
      break;
    }
    expect(weakClub, isNotNull);
    final weakState = newCareer(clubId: weakClub!.id);
    _giveMoney(weakState, weakClub.id);
    final star = baseData
        .playersOfClub('club:esp_real_madrid')
        .firstWhere((p) => p.age >= 24 && p.age <= 28 && p.overall >= 85);
    final demand = TransferEngine.wageDemand(baseData, weakState, star.id, weakClub.id);
    final strongInterest = TransferEngine.playerInterest(
      data: baseData,
      state: weakState,
      playerId: star.id,
      buyingClubId: weakClub.id,
      offeredWageEur: demand,
      rolePromise: 'rotation',
    );
    expect(strongInterest.refuses, isTrue);
    expect(strongInterest.score, lessThan(45));
    expect(strongInterest.reasons.any((r) => r.contains('репутацией')), isTrue);

    // Игрок из средней команды АПЛ не хочет в заметно более слабую лигу.
    Player? leaguePlayer;
    Club? leagueBuyer;
    for (final player in baseData.allPlayers) {
      final ps = weakState.playerState(player.id);
      if (ps?.clubId == null || ps!.clubId == weakClub.id || ps.clubId == arsenalId) continue;
      if (player.age < 24 || player.age > 30 || player.overall < 76 || player.overall > 79) continue;
      final fromClub = baseData.clubById(ps.clubId!);
      if (fromClub == null) continue;
      final fromStrength = TransferEngine.leagueStrength(baseData, fromClub.leagueId);
      for (final buyer in baseData.clubs) {
        if (buyer.id == fromClub.id || buyer.leagueId == fromClub.leagueId) continue;
        final gap = fromClub.reputation - buyer.reputation;
        if (gap < 0 || gap > 7) continue;
        if (fromStrength - TransferEngine.leagueStrength(baseData, buyer.leagueId) < 8) continue;
        if (buyer.rivalClubIds.contains(fromClub.id) || fromClub.rivalClubIds.contains(buyer.id)) continue;
        if (TransferEngine.squadSize(newCareer(clubId: buyer.id), buyer.id) >= 30) continue;
        leaguePlayer = player;
        leagueBuyer = buyer;
        break;
      }
      if (leaguePlayer != null) break;
    }
    expect(leaguePlayer, isNotNull, reason: 'не найден сценарий смены лиги');
    final leagueInterest = TransferEngine.playerInterest(
      data: baseData,
      state: weakState,
      playerId: leaguePlayer!.id,
      buyingClubId: leagueBuyer!.id,
      rolePromise: 'rotation',
    );
    expect(leagueInterest.reasons.any((r) => r.contains('лигу')), isTrue);
    expect(leagueInterest.wantsMove, isFalse);
    final buyerState = newCareer(clubId: leagueBuyer.id);
    _giveMoney(buyerState, leagueBuyer.id);
    _giveMoney(buyerState, buyerState.playerState(leaguePlayer.id)!.clubId!);
    final asking = TransferEngine.askingPrice(baseData, buyerState, leaguePlayer.id);
    final wage = TransferEngine.wageDemand(baseData, buyerState, leaguePlayer.id, leagueBuyer.id);
    final bid = TransferEngine.bidForPlayer(
      data: baseData,
      state: buyerState,
      playerId: leaguePlayer.id,
      feeEur: asking,
      wageEur: wage,
      years: 4,
      rolePromise: 'rotation',
    );
    expect(bid.accepted, isFalse);
    expect(bid.message, contains('лигу'));
  });

  test('гибкий торг: продавец постепенно снижает требования', () {
    final state = newCareer();
    _giveMoney(state, arsenalId);
    Player? target;
    var asking = 0;
    for (final player in baseData.allPlayers) {
      final ps = state.players[player.id]!;
      if (ps.clubId == null || ps.clubId == arsenalId) continue;
      final club = baseData.clubById(ps.clubId!);
      if (club == null || club.reputation > 80) continue;
      if (player.age < 21 || player.age > 27 || player.overall < 78 || player.overall > 84) continue;
      final price = TransferEngine.askingPrice(baseData, state, player.id);
      if (price <= 0 || price > 60000000) continue;
      target = player;
      asking = price;
      break;
    }
    expect(target, isNotNull);
    final wage = TransferEngine.wageDemand(baseData, state, target!.id, arsenalId);
    _giveMoney(state, state.players[target.id]!.clubId!);
    final mid = TransferEngine.bidForPlayer(
      data: baseData,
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

    final second = TransferEngine.bidForPlayer(
      data: baseData,
      state: state,
      playerId: target.id,
      feeEur: (asking * 0.9).round(),
      wageEur: wage,
      years: 4,
      rolePromise: 'key_player',
      negotiationRound: 1,
    );
    expect(second.accepted, isFalse);
    expect(second.countered, isTrue);
    expect(second.nextFeeEur, isNotNull);
    expect(second.nextFeeEur!, lessThan(asking));
    expect(second.nextFeeEur!, greaterThan((asking * 0.6).round()));

    final deal = TransferEngine.bidForPlayer(
      data: baseData,
      state: state,
      playerId: target.id,
      feeEur: second.nextFeeEur!,
      wageEur: wage,
      years: 4,
      rolePromise: 'key_player',
      negotiationRound: 2,
    );
    expect(deal.accepted, isTrue, reason: deal.message);
    expect(state.players[target.id]!.clubId, arsenalId);
  });

  test('обмен с доплатой пользователя: два перехода, финансы, история и новость', () {
    final scenario = findSwapScenario(userPays: true);
    expect(scenario, isNotNull, reason: 'не удалось подобрать обмен с доплатой пользователя');
    final state = scenario!.state;
    final userClubId = state.clubId;
    expect(state.players[scenario.outPlayer.id]!.clubId, scenario.sellerId);
    expect(state.players[scenario.inPlayer.id]!.clubId, userClubId);
    final swapRecords = state.transferHistory.where((r) => r.isSwap).toList();
    expect(swapRecords, hasLength(2));
    expect(swapRecords[0].dealId, swapRecords[1].dealId);
    expect(swapRecords[0].swapPlayerId, swapRecords[1].playerId);
    expect(swapRecords[1].swapPlayerId, swapRecords[0].playerId);
    expect(swapRecords[0].feeEur, scenario.cash);
    expect(swapRecords[1].feeEur, -scenario.cash);
    expect(state.newsFeed.any((a) => a.category == 'transfer' && a.headline.contains('Обмен')), isTrue);
    expect(
      state.ledger.any(
        (e) => e.category == 'transfer' && e.amountEur == -scenario.cash && e.description.contains('Обмен'),
      ),
      isTrue,
    );
  });

  test('обмен с доплатой со стороны клуба ИИ', () {
    final scenario = findSwapScenario(userPays: false);
    expect(scenario, isNotNull, reason: 'не удалось подобрать обмен с доплатой клуба ИИ');
    final state = scenario!.state;
    final userClubId = state.clubId;
    expect(scenario.cash, lessThan(0));
    expect(state.players[scenario.outPlayer.id]!.clubId, scenario.sellerId);
    expect(state.players[scenario.inPlayer.id]!.clubId, userClubId);
    final records = state.transferHistory.where((r) => r.isSwap).toList();
    expect(records, hasLength(2));
    expect(records.first.feeEur, scenario.cash);
    expect(records.last.feeEur, -scenario.cash);
  });

  test('ИИ делает обмены редко: не больше одного за окно, сделки парные', () {
    var totalSwapDeals = 0;
    for (var seed = 1; seed <= 3; seed++) {
      final state = newCareer(seed: seed);
      for (var i = 0; i < 62; i++) {
        CareerEngine.advanceOneDay(baseData, state);
      }
      final swapRecords = state.transferHistory.where((r) => r.isSwap).toList();
      final dealIds = swapRecords.map((r) => r.dealId ?? r.id).toSet();
      expect(dealIds.length, lessThanOrEqualTo(TransferEngine.maxAISwapsPerWindow));
      totalSwapDeals += dealIds.length;
      for (final dealId in dealIds) {
        final pair = swapRecords.where((r) => (r.dealId ?? r.id) == dealId).toList();
        expect(pair, hasLength(2));
        final a = pair[0];
        final b = pair[1];
        expect(a.playerId, b.swapPlayerId);
        expect(b.playerId, a.swapPlayerId);
        expect(a.fromClubId, b.toClubId);
        expect(b.fromClubId, a.toClubId);
        expect(a.fromClubId, isNot(arsenalId));
        expect(a.toClubId, isNot(arsenalId));
        expect(a.feeEur, -b.feeEur);
      }
    }
    expect(totalSwapDeals, inInclusiveRange(1, 3));
  });
}
