import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/hub/hub_screen.dart';
import 'package:footballmanager/features/transfers/transfers_screen.dart';
import 'package:footballmanager/l10n/arb_consts.dart';
import 'package:footballmanager/services/data/dataset_loader.dart';
import 'package:footballmanager/services/save/save_repository.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('письмо о предложении открывает вкладку «Предложения»', (tester) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final base = await tester.runAsync(() => DatasetLoader.load());
    expect(base, isNotNull);
    final data = base!.cloneForCareer();
    const clubId = 'club:eng_arsenal';
    final state = CareerState.create(
      data: data,
      clubId: clubId,
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 43,
    );
    final target = data.playersOfClub(clubId).first;
    final buyerId = data.clubs
        .map((club) => club.id)
        .firstWhere((id) => id != clubId && TransferEngine.squadSize(state, id) < TransferEngine.maxSquadSize);
    final fee = TransferEngine.askingPrice(data, state, target.id);
    final offer = TransferOffer(
      id: 'offer:inbox-test',
      playerId: target.id,
      fromClubId: buyerId,
      toClubId: clubId,
      feeEur: fee,
      wageEur: TransferEngine.wageDemand(data, state, target.id, buyerId),
      years: 3,
      rolePromise: 'rotation',
      isLoan: false,
      loanWageSharePct: 50,
      createdDate: isoDate(state.date),
      expiresDate: isoDate(state.date.add(const Duration(days: 7))),
    );
    state.incomingOffers.add(offer);
    final message = state.addInboxMessage(
      category: 'transfer',
      title: 'Предложение по игроку: ${target.shortName}',
      body: 'Тестовое предложение.',
      requiresAction: true,
      actionType: transferOfferInboxAction,
      targetId: offer.id,
      relatedIds: [target.id, buyerId],
    );

    final tempDir = Directory.systemTemp.createTempSync('coach_career_offer_inbox_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: base);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: HubScreen(data: data, baseData: base, initialCareer: state, repository: repository),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(ArbStrings.ui_229));
    await tester.pumpAndSettle();
    final action = find.byKey(ValueKey('inbox-action-${message.id}'));
    expect(action, findsOneWidget);
    await tester.tap(action);
    await tester.pumpAndSettle();

    expect(find.byType(TransfersScreen), findsOneWidget);
    expect(find.textContaining('ПРЕДЛОЖЕНИЯ ПО ВАШИМ ИГРОКАМ'), findsOneWidget);
    expect(find.byKey(ValueKey('offer-negotiate-${offer.id}')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
