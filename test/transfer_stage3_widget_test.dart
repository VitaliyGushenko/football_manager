import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/transfers/transfer_offer_dialog.dart';
import 'package:footballmanager/features/transfers/transfers_screen.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _readJson(String path) {
  final file = File('${Directory.current.path}/$path');
  return (jsonDecode(file.readAsStringSync()) as Map).cast<String, dynamic>();
}

GameData _loadDatasetFromFiles() {
  final manifest = _readJson('assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((key, value) {
    playersFiles[key.toString()] = _readJson(value.toString());
  });
  (files['fixtures'] as Map).forEach((key, value) {
    fixturesFiles[key.toString()] = _readJson(value.toString());
  });
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson('assets/data/leagues.json'),
    clubsJson: _readJson('assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(files['freeAgents'] as String),
  );
}

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  test('ручной ввод суммы: пробелы, €, млн и тыс.', () {
    expect(parseMoneyInput('25 000 000'), 25000000);
    expect(parseMoneyInput('25,5 млн'), 25500000);
    expect(parseMoneyInput('900k'), 900000);
    expect(parseMoneyInput('€1 250 000'), 1250000);
    expect(parseMoneyInput('abc'), isNull);
    expect(parseMoneyInput(''), isNull);
  });

  testWidgets('трансферы: желание игрока, ручной ввод и диалог обмена', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = base.cloneForCareer();
    const clubId = 'club:eng_arsenal';
    final career = CareerState.create(
      data: data,
      clubId: clubId,
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 3,
    );
    final clubState = career.clubState(clubId)!;
    clubState.transferBudgetEur = 300000000;
    clubState.wageBudgetEurPerWeek = 5000000;

    final market = data.allPlayers.where((player) {
      final ps = career.playerState(player.id);
      return ps != null && ps.clubId != null && ps.clubId != clubId && ps.loanParentClubId == null;
    }).toList()
      ..sort((a, b) {
        final byOverall = b.overall.compareTo(a.overall);
        if (byOverall != 0) return byOverall;
        return a.shortName.compareTo(b.shortName);
      });
    final target = market.first;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: TransfersScreen(data: data, career: career, onChanged: () async {}),
      ),
    );
    await tester.pumpAndSettle();

    final row = find.byKey(ValueKey('market-row-${target.id}'));
    expect(row, findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('transfer-interest-panel')), findsOneWidget);
    final swapButton = find.byKey(const ValueKey('transfer-swap-button'));
    expect(swapButton, findsOneWidget);
    await tester.ensureVisible(swapButton);
    await tester.tap(swapButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('swap-player-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('swap-cash-input')), findsOneWidget);
    expect(find.byKey(const ValueKey('swap-submit')), findsOneWidget);
    await tester.tap(find.byTooltip('Закрыть'));
    await tester.pumpAndSettle();

    // Ручной ввод суммы и зарплаты в диалоге покупки.
    final buyButton = find.widgetWithText(FilledButton, 'Купить');
    expect(buyButton, findsOneWidget);
    await tester.ensureVisible(buyButton);
    await tester.tap(buyButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('transfer-fee-input')), findsOneWidget);
    expect(find.byKey(const ValueKey('transfer-wage-input')), findsOneWidget);
    expect(find.byKey(const ValueKey('transfer-interest')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('transfer-fee-input')), '90 000 000');
    await tester.enterText(find.byKey(const ValueKey('transfer-wage-input')), '200 000');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('трансферы: торговля по входящему предложению', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = base.cloneForCareer();
    const clubId = 'club:eng_arsenal';
    final career = CareerState.create(
      data: data,
      clubId: clubId,
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 5,
    );
    final squad = data.playersOfClub(clubId).toList()..sort((a, b) => b.overall.compareTo(a.overall));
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
        .firstWhere((id) => id != clubId && TransferEngine.squadSize(career, id) < TransferEngine.maxSquadSize);
    final buyerState = career.clubState(buyerId)!;
    buyerState
      ..transferBudgetEur = 500000000
      ..balanceEur = 500000000
      ..wageBudgetEurPerWeek = 50000000;
    final fee = TransferEngine.askingPrice(data, career, target.id);
    final offer = TransferOffer(
      id: 'offer:ui-negotiate',
      playerId: target.id,
      fromClubId: buyerId,
      toClubId: clubId,
      feeEur: fee,
      wageEur: TransferEngine.wageDemand(data, career, target.id, buyerId),
      years: 3,
      rolePromise: 'rotation',
      isLoan: false,
      loanWageSharePct: 50,
      createdDate: isoDate(career.date),
      expiresDate: isoDate(career.date.add(const Duration(days: 7))),
    );
    career.incomingOffers.add(offer);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: TransfersScreen(data: data, career: career, initialTab: 2, onChanged: () async {}),
      ),
    );
    await tester.pumpAndSettle();

    final negotiate = find.byKey(ValueKey('offer-negotiate-${offer.id}'));
    expect(negotiate, findsOneWidget);
    await tester.ensureVisible(negotiate);
    await tester.tap(negotiate);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('counter-offer-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('counter-fee-input')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('counter-fee-input')), '999 000 000');
    await tester.tap(find.byKey(const ValueKey('counter-offer-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('counter-offer-dialog')), findsOneWidget);
    expect(find.textContaining('готов поднять предложение'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
