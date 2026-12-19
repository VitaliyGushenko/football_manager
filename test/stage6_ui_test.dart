import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/finance/finance_screen.dart';
import 'package:footballmanager/features/training/training_screen.dart';
import 'package:footballmanager/features/transfers/transfer_offer_dialog.dart';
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
    freeAgentsJson: _readJson(files['freeAgents'] as String),
    honoursJson: _readJson('assets/data/honours.json'),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('этап 6: SaveRepository в isolate — сохранение, загрузка, экспорт и импорт', () async {
    final data = _loadDatasetFromFiles();
    final tempDir = Directory.systemTemp.createTempSync('coach_career_isolate_save_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data, useIsolate: true);
    final state = CareerState.create(
      data: data.cloneForCareer(),
      clubId: 'club:eng_arsenal',
      coachName: 'Изолят',
      coachNationality: 'Россия',
      coachAge: 36,
      careerSeed: 61,
    );
    await repository.save(1, state);
    expect(File('${tempDir.path}${Platform.pathSeparator}slot_1.json.gz').existsSync(), isTrue);
    expect(File('${tempDir.path}${Platform.pathSeparator}slot_1.json.gz.meta.json').existsSync(), isTrue);
    final info = await repository.info(1);
    expect(info?.coachName, 'Изолят');
    expect(info?.clubName, 'Arsenal');
    final loaded = await repository.load(1);
    expect(loaded?.coachName, 'Изолят');
    expect(loaded?.clubId, 'club:eng_arsenal');
    final code = await repository.exportSlot(1);
    expect(code, isNotNull);
    expect(await repository.importSlot(2, code!), isTrue);
    final imported = await repository.load(2);
    expect(imported?.coachName, 'Изолят');
    expect(await repository.importSlot(3, 'плохой код'), isFalse);
    expect(repository.lastError, contains('импортировать'));
    await repository.delete(1);
    expect(await repository.info(1), isNull);
    expect(File('${tempDir.path}${Platform.pathSeparator}slot_1.json.gz.meta.json').existsSync(), isFalse);
  });

  testWidgets('этап 6: в диалоге покупки доступны рассрочка, селл-он и подписной бонус', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final base = _loadDatasetFromFiles();
    final data = base.cloneForCareer();
    final career = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 61,
    );
    final clubState = career.clubState('club:eng_arsenal')!;
    clubState.transferBudgetEur = 500000000;
    clubState.wageBudgetEurPerWeek = 6000000;
    final target = data.playersOfClub('club:eng_chelsea').firstWhere((p) => p.overall >= 78 && p.overall <= 84);

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showBuyPlayerDialog(
                context,
                data: data,
                career: career,
                playerId: target.id,
              ),
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('transfer-installments')), findsOneWidget);
    expect(find.byKey(const ValueKey('transfer-sell-on')), findsOneWidget);
    expect(find.byKey(const ValueKey('transfer-signing-bonus')), findsOneWidget);

    final installments = find.byKey(const ValueKey('transfer-installments'));
    await tester.ensureVisible(installments);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: installments, matching: find.byType(DropdownButton<int>)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Рассрочка: 2 платежа').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('transfer-upfront-hint')), findsOneWidget);
    expect(find.textContaining('в рассрочку'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('этап 6: в академии показывается таблица молодёжной лиги', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final base = _loadDatasetFromFiles();
    final data = base.cloneForCareer();
    final career = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 61,
      startDate: DateTime(2026, 2, 15),
    );
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: TrainingScreen(data: data, career: career),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Академия'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('youth-league-table')), findsOneWidget);
    expect(find.textContaining('Молодёжная лига'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('этап 6: финансы показывают активные рассрочки', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final base = _loadDatasetFromFiles();
    final data = base.cloneForCareer();
    final career = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 61,
    );
    career.transferInstallments.add(const TransferInstallment(
      id: 'transfer:1:installment:1',
      playerId: 'player:test',
      buyerClubId: 'club:eng_arsenal',
      sellerClubId: 'club:eng_chelsea',
      amountEur: 2500000,
      dueDate: '2027-07-01',
    ));
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: FinanceScreen(data: data, career: career),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('РАССРОЧКИ ТРАНСФЕРОВ'), findsOneWidget);
    expect(find.byKey(const ValueKey('finance-installment-transfer:1:installment:1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('этап 6: аудиофайлы сжаты в OGG', () {
    final audioDir = Directory('${Directory.current.path}/assets/audio');
    const expected = [
      'card.ogg',
      'click.ogg',
      'goal.ogg',
      'miss.ogg',
      'music_match.ogg',
      'music_menu.ogg',
      'save.ogg',
      'whistle.ogg',
    ];
    expect(audioDir.listSync().whereType<File>().where((f) => f.path.endsWith('.wav')), isEmpty);
    for (final name in expected) {
      final file = File('${audioDir.path}/$name');
      expect(file.existsSync(), isTrue, reason: name);
      expect(file.lengthSync(), greaterThan(0), reason: name);
    }
    final totalBytes = audioDir
        .listSync()
        .whereType<File>()
        .fold<int>(0, (sum, file) => sum + file.lengthSync());
    expect(totalBytes, lessThan(400000));
  });
}
