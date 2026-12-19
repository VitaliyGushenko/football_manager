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
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
    honoursJson: _readJson(root, 'assets/data/honours.json'),
    manifest: manifest,
  );
}

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer(GameData data, {int seed = 61}) => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тренер',
        coachNationality: 'Россия',
        coachAge: 36,
        careerSeed: seed,
      );

  test('этап 6: рассрочка, подписной бонус и селл-он в трансферной сделке', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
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
      if (price <= 0) continue;
      final demanded = TransferEngine.wageDemand(data, state, player.id, arsenalId);
      if (demanded > 250000) continue;
      target = player;
      asking = price;
      wage = demanded;
      break;
    }
    expect(target, isNotNull);

    final clubState = state.clubState(arsenalId)!;
    clubState.wageBudgetEurPerWeek = 5000000;
    final upfront = TransferEngine.installmentUpfront(asking, 2);
    final bonus = 500000;
    // Сначала бюджета хватает только на первый взнос — сделка отклоняется,
    // потому что проверка учитывает все будущие платежи по рассрочке.
    clubState.transferBudgetEur = upfront + bonus;
    clubState.balanceEur = 900000000;
    final sellerId = state.players[target!.id]!.clubId!;
    final sellerState = state.clubState(sellerId)!;
    final sellerBalanceBefore = sellerState.balanceEur;

    // Без рассрочки всей суммы не хватает бюджету.
    final rejected = TransferEngine.bidForPlayer(
      data: data,
      state: state,
      playerId: target.id,
      feeEur: asking,
      wageEur: wage,
      years: 4,
      rolePromise: 'key_player',
    );
    expect(rejected.accepted, isFalse);
    expect(rejected.message, contains('Недостаточно трансферного бюджета'));

    // После увеличения бюджета на полную сумму рассрочки и бонус сделка проходит.
    clubState.transferBudgetEur = asking + bonus;
    final accepted = TransferEngine.bidForPlayer(
      data: data,
      state: state,
      playerId: target.id,
      feeEur: asking,
      wageEur: wage,
      years: 4,
      rolePromise: 'key_player',
      installmentYears: 2,
      sellOnPercent: 20,
      signingBonusEur: bonus,
    );
    expect(accepted.accepted, isTrue, reason: accepted.message);
    final record = accepted.record!;
    expect(record.installmentYears, 2);
    expect(record.sellOnPercent, 20);
    expect(record.signingBonusEur, bonus);
    expect(state.players[target.id]!.clubId, arsenalId);
    expect(clubState.transferBudgetEur, asking - upfront);
    expect(clubState.balanceEur, 900000000 - upfront - bonus);
    expect(sellerState.balanceEur, sellerBalanceBefore + upfront);
    expect(state.transferInstallments, hasLength(1));
    final installment = state.transferInstallments.single;
    expect(installment.amountEur, asking - upfront);
    expect(installment.buyerClubId, arsenalId);
    expect(installment.sellerClubId, sellerId);
    expect(
      state.ledger.any((e) => e.category == 'transfer' && e.amountEur == -bonus && e.description.contains('Подписной бонус')),
      isTrue,
    );

    // Рассрочка списывается в срок и отражается в леджере.
    final balanceBeforeSettlement = clubState.balanceEur;
    state.date = parseIsoDate(installment.dueDate);
    final sellerBalanceBeforeSettlement = sellerState.balanceEur;
    TransferEngine.settleInstallments(data, state);
    expect(state.transferInstallments, isEmpty);
    expect(clubState.balanceEur, balanceBeforeSettlement - installment.amountEur);
    expect(sellerState.balanceEur, sellerBalanceBeforeSettlement + installment.amountEur);
    expect(
      state.ledger.any((e) => e.category == 'transfer' && e.description.contains('Рассрочка трансфера')),
      isTrue,
    );

    // Серийный JSON сохраняет условия рассрочки и селл-она.
    final restored = CareerState.fromJson(jsonDecode(jsonEncode(state.toJson())) as Map<String, dynamic>);
    expect(restored.transferHistory.last.sellOnPercent, 20);
    expect(restored.transferHistory.last.installmentYears, 2);
    expect(restored.transferInstallments, isEmpty);

    // Следующая продажа игрока приносит бывшему клубу 20% (селл-он).
    final buyerId = data.clubs
        .map((club) => club.id)
        .firstWhere(
          (id) =>
              id != arsenalId &&
              id != sellerId &&
              TransferEngine.squadSize(state, id) < TransferEngine.maxSquadSize,
        );
    final buyerState = state.clubState(buyerId)!;
    buyerState.transferBudgetEur = 500000000;
    buyerState.wageBudgetEurPerWeek = 5000000;
    buyerState.balanceEur = 500000000;
    final saleFee = asking * 3;
    state.incomingOffers.add(TransferOffer(
      id: 'offer:sellon',
      playerId: target.id,
      fromClubId: buyerId,
      toClubId: arsenalId,
      feeEur: saleFee,
      wageEur: 300000,
      years: 4,
      rolePromise: 'key_player',
      isLoan: false,
      loanWageSharePct: 50,
      createdDate: isoDate(state.date),
      expiresDate: isoDate(state.date.add(const Duration(days: 7))),
    ));
    final sellerBalanceBeforeSale = sellerState.balanceEur;
    final userBalanceBeforeSale = clubState.balanceEur;
    final sale = TransferEngine.respondToOffer(data, state, 'offer:sellon', accept: true);
    expect(sale.success, isTrue, reason: sale.message);
    final expectedSellOn = (saleFee * 0.2).round();
    expect(sellerState.balanceEur, sellerBalanceBeforeSale + expectedSellOn);
    expect(clubState.balanceEur, userBalanceBeforeSale + saleFee - expectedSellOn);
    expect(
      state.ledger.any(
        (e) =>
            e.category == 'transfer' &&
            e.description.contains('Продажа') &&
            e.amountEur == saleFee - expectedSellOn,
      ),
      isTrue,
    );
  });

  test('этап 6: молодёжная лига считается детерминированно и растёт по ходу сезона', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final before = YouthLeagueEngine.table(data, state);
    expect(before, hasLength(20));
    expect(before.every((row) => row.played == 0 && row.points == 0), isTrue);

    state.date = DateTime(2026, 2, 15);
    final table = YouthLeagueEngine.table(data, state);
    final again = YouthLeagueEngine.table(data, state);
    expect(table, hasLength(20));
    expect(table.any((row) => row.played > 0), isTrue);
    expect(
      table.map((row) => '${row.clubId}:${row.played}:${row.points}:${row.goalDifference}').toList(),
      again.map((row) => '${row.clubId}:${row.played}:${row.points}:${row.goalDifference}').toList(),
    );
    expect(table.any((row) => row.clubId == arsenalId), isTrue);
    for (var i = 0; i < table.length; i++) {
      final row = table[i];
      expect(row.points, row.won * 3 + row.drawn);
      if (i > 0) {
        final prev = table[i - 1];
        expect(
          prev.points > row.points ||
              (prev.points == row.points && prev.goalDifference >= row.goalDifference),
          isTrue,
        );
      }
    }
    expect(table.map((row) => row.played).toSet().length, 1);
  });

  test('этап 6: призовые за матчи общего этапа и проход стадий еврокубка', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final comp = europeanCompetitionById('euro:ucl')!;
    final clubState = state.clubState(arsenalId)!;
    final fixture = Fixture(
      id: 'fixture:stage6_ucl_league',
      leagueId: comp.id,
      season: state.season,
      round: 1,
      roundLabel: 'Общий этап · Тур 1',
      date: '2025-09-16',
      time: '21:00',
      homeClubId: arsenalId,
      awayClubId: 'club:eng_chelsea',
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
      stage: 'league',
    );

    final beforeWin = clubState.balanceEur;
    EuropeanCupEngine.recordResult(data, state, fixture, 2, 0);
    expect(clubState.balanceEur, beforeWin + comp.leagueWinPrizeEur);
    expect(
      state.ledger.any((e) => e.category == 'prize' && e.description.contains('победу') && e.amountEur == comp.leagueWinPrizeEur),
      isTrue,
    );

    final beforeDraw = clubState.balanceEur;
    EuropeanCupEngine.recordResult(data, state, fixture, 1, 1);
    expect(clubState.balanceEur, beforeDraw + comp.leagueDrawPrizeEur);
    expect(
      state.ledger.any((e) => e.category == 'prize' && e.description.contains('ничью') && e.amountEur == comp.leagueDrawPrizeEur),
      isTrue,
    );

    final beforeLoss = clubState.balanceEur;
    EuropeanCupEngine.recordResult(data, state, fixture, 0, 2);
    expect(clubState.balanceEur, beforeLoss);

    // Проход стадии 1/8 финала: второй матч приносит призовые за 1/4.
    final first = Fixture(
      id: 'fixture:stage6_r16_l1',
      leagueId: comp.id,
      season: state.season,
      round: 11,
      roundLabel: '1/8 финала · 1-й матч',
      date: '2026-03-10',
      time: '21:00',
      homeClubId: 'club:ita_inter',
      awayClubId: arsenalId,
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
      stage: 'r16',
      leg: 1,
    );
    final second = Fixture(
      id: 'fixture:stage6_r16_l2',
      leagueId: comp.id,
      season: state.season,
      round: 12,
      roundLabel: '1/8 финала · 2-й матч',
      date: '2026-03-17',
      time: '21:00',
      homeClubId: arsenalId,
      awayClubId: 'club:ita_inter',
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
      stage: 'r16',
      leg: 2,
    );
    data.appendFixtures(comp.id, [first, second]);
    state.results[first.id] = EuropeanCupEngine.recordResult(data, state, first, 1, 0);
    final beforeSecond = clubState.balanceEur;
    state.results[second.id] = EuropeanCupEngine.recordResult(data, state, second, 2, 0);
    expect(clubState.balanceEur, beforeSecond + comp.qfPrizeEur);
    expect(
      state.ledger.any((e) => e.category == 'prize' && e.description.contains('проход стадии') && e.amountEur == comp.qfPrizeEur),
      isTrue,
    );
  });
}
