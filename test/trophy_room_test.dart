import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/hub/hub_screen.dart';
import 'package:footballmanager/features/trophy/trophy_room_screen.dart';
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
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(files['freeAgents'] as String),
    honoursJson: _readJson('assets/data/honours.json'),
  );
}

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  testWidgets('трофейная комната показывает изображения кубков и реальные титулы клуба', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = base.cloneForCareer();
    final career = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 1,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: TrophyRoomScreen(data: data, career: career),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('trophy-room-screen')), findsOneWidget);
    expect(find.text('Трофейная комната'), findsOneWidget);
    expect(find.byKey(const ValueKey('trophy-card-league:eng_premier')), findsOneWidget);
    expect(find.byKey(const ValueKey('trophy-card-cup:eng_fa')), findsOneWidget);
    expect(find.byKey(const ValueKey('trophy-card-euro:ucl')), findsNothing);
    expect(find.byKey(const ValueKey('trophy-card-league:esp_la_liga')), findsNothing);
    expect(find.textContaining('Пока без титулов'), findsNothing);
    expect(find.text('13 титулов'), findsWidgets);
    expect(find.text('14 титулов'), findsWidgets);
    expect(find.textContaining('Images by Woopicx.com'), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('клуб с национальным кубком показывает только этот кубок', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = base.cloneForCareer();
    final career = CareerState.create(
      data: data,
      clubId: 'club:eng_crystal_palace',
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 3,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: TrophyRoomScreen(data: data, career: career),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('trophy-card-cup:eng_fa')), findsOneWidget);
    expect(find.byKey(const ValueKey('trophy-card-league:eng_premier')), findsNothing);
    expect(find.text('1 титул'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('клуб без трофеев показывает пустое состояние', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = base.cloneForCareer();
    final club = data.clubs.first;
    // Имитируем клуб без трофеев, удалив его базовую историю из клона датасета.
    data.baselineHonours.remove(club.id);
    final career = CareerState.create(
      data: data,
      clubId: club.id,
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 4,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: TrophyRoomScreen(data: data, career: career),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('trophy-empty-state')), findsOneWidget);
    expect(find.text('У клуба пока нет трофеев'), findsOneWidget);
    expect(find.byKey(const ValueKey('trophy-card-league:eng_premier')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('карточка трофейной комнаты в хабе открывает витрину кубков', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = base.cloneForCareer();
    final career = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 2,
    );
    final tempDir = Directory.systemTemp.createTempSync('coach_career_trophy_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: base);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: HubScreen(
          data: data,
          baseData: base,
          initialCareer: career,
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('hub-trophy-room-card'));
    expect(card, findsOneWidget);
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trophy-room-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('trophy-card-league:eng_premier')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
