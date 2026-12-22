import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/transfers/transfers_screen.dart';
import 'package:footballmanager/features/world/club_screen.dart';
import 'package:footballmanager/l10n/arb_consts.dart';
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
    freeAgentsJson: _readJson('assets/data/free_agents.json'),
  );
}

const _arsenalId = 'club:eng_arsenal';

Future<CareerState> _newCareer(GameData data, {int seed = 11}) async {
  return CareerState.create(
    data: data,
    clubId: _arsenalId,
    coachName: 'Тестовый тренер',
    coachNationality: 'Россия',
    coachAge: 38,
    careerSeed: seed,
  );
}

Future<void> _pumpScreen(
  WidgetTester tester,
  Widget screen, {
  Size size = const Size(1200, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: screen));
  await tester.pumpAndSettle();
}

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  testWidgets('рынок: фильтры по возрасту и рейтингу, сброс и сочетание с поиском', (tester) async {
    final data = base.cloneForCareer();
    final career = await _newCareer(data);
    final marketPlayers = data.allPlayers.where((player) {
      final ps = career.playerState(player.id);
      return ps != null && ps.clubId != null && ps.clubId != _arsenalId && ps.loanParentClubId == null;
    }).toList();
    final visible = marketPlayers.where((p) => p.age <= 20 && p.overall >= 80).toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    final hidden = marketPlayers.where((p) => p.age >= 29 && p.overall >= 80).toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    expect(visible, isNotEmpty);
    expect(hidden, isNotEmpty);
    final youngElite = visible.first;
    final oldStar = hidden.first;

    await _pumpScreen(
      tester,
      TransfersScreen(data: data, career: career, onChanged: () async {}),
    );
    expect(find.byKey(ValueKey('market-row-${youngElite.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('market-row-${oldStar.id}')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('market-filters-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('market-filter-dialog')), findsOneWidget);

    var ageSlider = tester.widget<RangeSlider>(find.byKey(const ValueKey('market-filter-age-slider')));
    ageSlider.onChanged!(const RangeValues(15, 20));
    await tester.pumpAndSettle();
    var overallSlider = tester.widget<RangeSlider>(find.byKey(const ValueKey('market-filter-overall-slider')));
    overallSlider.onChanged!(const RangeValues(80, 99));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('market-filter-apply')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('market-filter-dialog')), findsNothing);
    expect(find.byKey(const ValueKey('market-filter-age-chip')), findsOneWidget);
    expect(find.byKey(const ValueKey('market-filter-overall-chip')), findsOneWidget);
    expect(find.byKey(ValueKey('market-row-${youngElite.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('market-row-${oldStar.id}')), findsNothing);
    expect(find.textContaining('${ArbStrings.ui_1332} · 2'), findsOneWidget);

    // Сброс активных фильтров возвращает старую звезду в список.
    await tester.tap(find.byKey(const ValueKey('market-filters-clear')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('market-filter-age-chip')), findsNothing);
    expect(find.byKey(ValueKey('market-row-${oldStar.id}')), findsOneWidget);

    // Кнопка «Сбросить» внутри диалога тоже очищает фильтры.
    await tester.tap(find.byKey(const ValueKey('market-filters-button')));
    await tester.pumpAndSettle();
    ageSlider = tester.widget<RangeSlider>(find.byKey(const ValueKey('market-filter-age-slider')));
    ageSlider.onChanged!(const RangeValues(15, 21));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('market-filter-reset')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('market-filter-age-chip')), findsNothing);

    // Поиск работает вместе с фильтром.
    await tester.tap(find.byKey(const ValueKey('market-filters-button')));
    await tester.pumpAndSettle();
    ageSlider = tester.widget<RangeSlider>(find.byKey(const ValueKey('market-filter-age-slider')));
    ageSlider.onChanged!(const RangeValues(15, 20));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('market-filter-apply')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, youngElite.shortName);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('market-row-${youngElite.id}')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('история трансферов: окна, «Пришли/Ушли», логотип клуба и переходы', (tester) async {
    final data = base.cloneForCareer();
    final career = await _newCareer(data);
    final players = data.allPlayers.where((p) {
      final ps = career.playerState(p.id);
      return ps != null && ps.clubId != null;
    }).toList();
    final incomingSummer = players[0];
    final outgoingSummer = players[1];
    final outgoingWinter = players[2];
    final incomingNextSummer = players[3];
    career.transferHistory.addAll([
      TransferRecord(
        id: 'transfer:test-summer-in',
        date: '2025-07-15',
        playerId: incomingSummer.id,
        fromClubId: 'club:eng_chelsea',
        toClubId: _arsenalId,
        feeEur: 25000000,
        wageEur: 120000,
        years: 4,
        isLoan: false,
      ),
      TransferRecord(
        id: 'transfer:test-summer-out',
        date: '2025-08-20',
        playerId: outgoingSummer.id,
        fromClubId: _arsenalId,
        toClubId: 'club:eng_liverpool',
        feeEur: 15000000,
        wageEur: 100000,
        years: 3,
        isLoan: false,
      ),
      TransferRecord(
        id: 'transfer:test-winter-out',
        date: '2026-01-10',
        playerId: outgoingWinter.id,
        fromClubId: _arsenalId,
        toClubId: 'club:ger_fc_bayern_munchen',
        feeEur: 0,
        wageEur: 80000,
        years: 1,
        isLoan: true,
        loanWageSharePct: 50,
      ),
      TransferRecord(
        id: 'transfer:test-next-summer-in',
        date: '2026-07-05',
        playerId: incomingNextSummer.id,
        fromClubId: 'club:esp_real_madrid',
        toClubId: _arsenalId,
        feeEur: 40000000,
        wageEur: 160000,
        years: 5,
        isLoan: false,
      ),
    ]);

    await _pumpScreen(
      tester,
      TransfersScreen(data: data, career: career, onChanged: () async {}),
    );
    await tester.tap(find.widgetWithText(ChoiceChip, ArbStrings.ui_689));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('transfer-window-summer-2026/27')), findsOneWidget);
    expect(find.byKey(const ValueKey('transfer-window-summer-2025/26')), findsOneWidget);
    expect(find.byKey(const ValueKey('transfer-window-winter-2025/26')), findsOneWidget);
    expect(find.text('${ArbStrings.ui_1329} 2026/27'), findsOneWidget);
    expect(find.text(incomingNextSummer.shortName), findsOneWidget);
    // Старые окна свёрнуты по умолчанию.
    expect(find.text(incomingSummer.shortName), findsNothing);

    await tester.tap(find.text('${ArbStrings.ui_1329} 2025/26'));
    await tester.pumpAndSettle();
    expect(find.text(incomingSummer.shortName), findsOneWidget);
    expect(find.text(outgoingSummer.shortName), findsOneWidget);
    expect(
      find.byKey(const ValueKey('transfer-group-in-summer-2025/26')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('transfer-group-out-summer-2025/26')),
      findsOneWidget,
    );
    expect(find.text('${ArbStrings.ui_1327} (1)'), findsWidgets);
    expect(find.text('${ArbStrings.ui_1328} (1)'), findsWidgets);

    await tester.tap(find.text('${ArbStrings.ui_1330} 2025/26'));
    await tester.pumpAndSettle();
    expect(find.text(outgoingWinter.shortName), findsOneWidget);
    expect(find.text('${ArbStrings.ui_1327} (0)'), findsWidgets);
    expect(find.text('${ArbStrings.ui_1328} (1)'), findsWidgets);

    // Логотип клуба-контрагента открывает карточку клуба.
    final clubButton = find.byKey(const ValueKey('transfer-history-club-transfer:test-summer-in'));
    await tester.ensureVisible(clubButton);
    await tester.tap(clubButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('club-screen-club:eng_chelsea')), findsOneWidget);
    await tester.tap(find.byTooltip(ArbStrings.back).first);
    await tester.pumpAndSettle();

    // Остальная строка открывает профиль игрока.
    final row = find.byKey(const ValueKey('transfer-history-transfer:test-summer-in'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('player-screen-${incomingSummer.id}')), findsOneWidget);
  });

  testWidgets('история трансферов в карточке чужого клуба тоже сгруппирована по окнам', (tester) async {
    final data = base.cloneForCareer();
    final career = await _newCareer(data);
    final player = data.allPlayers.firstWhere((p) {
      final ps = career.playerState(p.id);
      return ps != null && ps.clubId == 'club:eng_chelsea';
    });
    career.transferHistory.add(TransferRecord(
      id: 'transfer:test-chelsea-out',
      date: '2025-07-15',
      playerId: player.id,
      fromClubId: 'club:eng_chelsea',
      toClubId: _arsenalId,
      feeEur: 25000000,
      wageEur: 120000,
      years: 4,
      isLoan: false,
    ));

    await _pumpScreen(
      tester,
      ClubScreen(data: data, career: career, clubId: 'club:eng_chelsea'),
    );
    await tester.tap(find.text(ArbStrings.ui_201).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('transfer-window-summer-2025/26')), findsOneWidget);
    expect(find.text('${ArbStrings.ui_1329} 2025/26'), findsOneWidget);
    expect(find.text('${ArbStrings.ui_1327} (0)'), findsOneWidget);
    expect(find.text('${ArbStrings.ui_1328} (1)'), findsOneWidget);
    expect(find.text(player.shortName), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('фильтры рынка и диалог не переполняют узкий телефон', (tester) async {
    final data = base.cloneForCareer();
    final career = await _newCareer(data);
    await _pumpScreen(
      tester,
      TransfersScreen(data: data, career: career, onChanged: () async {}),
      size: const Size(360, 640),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('market-filters-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('market-filter-dialog')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
