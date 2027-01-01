import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/hub/hub_screen.dart';
import 'package:footballmanager/features/transfers/transfer_window_recap_dialog.dart';
import 'package:footballmanager/features/world/player_screen.dart';
import 'package:footballmanager/l10n/arb_consts.dart';
import 'package:footballmanager/services/save/save_repository.dart';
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

Future<void> _pump(WidgetTester tester, Widget widget, {Size size = const Size(1200, 800)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: widget));
  await tester.pumpAndSettle();
}

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  CareerState newCareer(GameData data, {DateTime? startDate}) => CareerState.create(
        data: data,
        clubId: 'club:eng_arsenal',
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 38,
        careerSeed: 21,
        startDate: startDate,
      );

  testWidgets('в профиле игрока видны изменения рейтинга и стоимости за сезон', (tester) async {
    final data = base.cloneForCareer();
    final career = newCareer(data);
    final player = data.playersOfClub('club:eng_arsenal').first;
    final ps = career.players[player.id]!;
    player.overall += 2;
    player.potential += 1;
    ps.marketValueEur = (ps.marketValueEur * 1.12).round();

    await _pump(
      tester,
      PlayerScreen(data: data, career: career, playerId: player.id),
    );
    expect(find.byKey(const ValueKey('player-overall-season-delta')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('player-overall-season-delta')),
        matching: find.text('+2'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('player-potential-season-delta')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('player-potential-season-delta')),
        matching: find.text('+1'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('player-value-season-delta')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('player-value-season-delta')),
        matching: find.text('+12%'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('окно итогов показывает топ трансферов и открывает клубы и игрока', (tester) async {
    final data = base.cloneForCareer();
    final career = newCareer(data);
    final players = data.allPlayers.where((p) => p.clubId != null).take(16).toList();
    for (var i = 0; i < players.length; i++) {
      career.transferHistory.add(TransferRecord(
        id: 'transfer:recap-${i + 1}',
        date: '2025-08-${(i + 1).clamp(1, 28).toString().padLeft(2, '0')}',
        playerId: players[i].id,
        fromClubId: 'club:eng_chelsea',
        toClubId: 'club:eng_liverpool',
        feeEur: (i + 1) * 1000000,
        wageEur: 100000,
        years: 4,
        isLoan: false,
      ));
    }
    // 16-я по цене сделка не должна попасть в топ-15.
    career.transferHistory.add(TransferRecord(
      id: 'transfer:recap-lowest',
      date: '2025-08-30',
      playerId: players.first.id,
      fromClubId: 'club:eng_chelsea',
      toClubId: 'club:eng_liverpool',
      feeEur: 500000,
      wageEur: 100000,
      years: 4,
      isLoan: false,
    ));
    final topRecord = career.transferHistory
        .where((r) => r.id.startsWith('transfer:recap-'))
        .reduce((a, b) => a.feeEur >= b.feeEur ? a : b);
    final topPlayer = data.playerById(topRecord.playerId)!;

    await _pump(
      tester,
      TransferWindowRecapDialog(
        data: data,
        career: career,
        windowKey: 'summer-2025/26',
      ),
      size: const Size(360, 640),
    );
    expect(find.byKey(const ValueKey('transfer-window-recap-dialog')), findsOneWidget);
    expect(find.byKey(ValueKey('transfer-recap-row-${topRecord.id}')), findsOneWidget);
    expect(find.byKey(const ValueKey('transfer-recap-row-transfer:recap-lowest')), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(ValueKey('transfer-recap-from-${topRecord.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('club-screen-club:eng_chelsea')), findsOneWidget);
    await tester.tap(find.byTooltip(ArbStrings.back).first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey('transfer-recap-to-${topRecord.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('club-screen-club:eng_liverpool')), findsOneWidget);
    await tester.tap(find.byTooltip(ArbStrings.back).first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey('transfer-recap-player-${topRecord.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('player-screen-${topPlayer.id}')), findsOneWidget);
  });

  testWidgets('в конце трансферного окна в хабе открывается окно итогов', (tester) async {
    final data = base.cloneForCareer();
    final career = newCareer(data, startDate: DateTime(2025, 9, 1));
    for (final message in career.inbox) {
      message.isRead = true;
    }
    career.lastTransferWindowRecapKey = 'summer-2025/26';
    career.pendingTransferWindowRecaps.add('summer-2025/26');
    career.transferHistory.add(TransferRecord(
      id: 'transfer:hub-recap',
      date: '2025-08-31',
      playerId: data.allPlayers.firstWhere((p) => p.clubId != null).id,
      fromClubId: 'club:eng_chelsea',
      toClubId: 'club:eng_liverpool',
      feeEur: 25000000,
      wageEur: 100000,
      years: 4,
      isLoan: false,
    ));
    final tempDir = Directory.systemTemp.createTempSync('coach_career_recap_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: base);
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: HubScreen(
        data: data,
        baseData: base,
        initialCareer: career,
        repository: repository,
        autoAdvanceDelay: const Duration(milliseconds: 50),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('transfer-window-recap-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('transfer-recap-row-transfer:hub-recap')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('transfer-window-recap-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('transfer-window-recap-dialog')), findsNothing);
    expect(career.pendingTransferWindowRecaps, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
