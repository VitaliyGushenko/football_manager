import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/features/europe/european_screen.dart';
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
  testWidgets('экран еврокубков: вкладки, таблица и плей-офф без переполнений', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = _loadDatasetFromFiles();
    final careerData = data.cloneForCareer();
    final state = CareerState.create(
      data: careerData,
      clubId: 'club:eng_arsenal',
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 1,
    );
    await tester.pumpWidget(
      MaterialApp(home: EuropeanScreen(data: careerData, career: state)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Еврокубки УЕФА'), findsOneWidget);
    expect(find.text('Лига чемпионов'), findsOneWidget);
    expect(find.text('Лига Европы'), findsOneWidget);
    expect(find.text('Лига конференций'), findsOneWidget);
    expect(find.textContaining('ТАБЛИЦА ОБЩЕГО ЭТАПА'), findsOneWidget);
    expect(find.text('Общий этап'), findsOneWidget);
    expect(find.textContaining('Общий этап · Тур 1'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Плей-офф'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Плей-офф начнётся после завершения общего этапа'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Лига Европы'));
    await tester.pumpAndSettle();
    expect(find.text('Клуб не участвует'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
