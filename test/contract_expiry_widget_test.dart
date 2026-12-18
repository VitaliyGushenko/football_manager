import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/squad/squad_screen.dart';
import 'package:footballmanager/features/start/coach_profile.dart';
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

  testWidgets('состав показывает истекающие контракты и фильтр «Истекают»', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = base.cloneForCareer();
    const clubId = 'club:eng_arsenal';
    final state = CareerState.create(
      data: data,
      clubId: clubId,
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 5,
    );
    final roster = [...data.playersOfClub(clubId)]..sort((a, b) => b.overall.compareTo(a.overall));
    final top = roster.first;
    for (final player in roster) {
      state.playerState(player.id)!.contractUntil = '2028-06-30';
    }
    state.playerState(top.id)!.contractUntil = '2026-06-30';

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: SquadScreen(
          data: data,
          club: data.clubById(clubId)!,
          coach: const CoachProfile(
            name: 'Тренер',
            nationalityName: 'Россия',
            nationalityIso3: 'RUS',
            age: 35,
          ),
          career: state,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final chip = find.byKey(const ValueKey('squad-filter-expiring'));
    expect(chip, findsOneWidget);
    expect(find.textContaining('Истекают: 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('squad-contract-warning')), findsOneWidget);
    expect(find.textContaining('Контракт истекает через 11 мес.'), findsWidgets);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.text(top.shortName), findsWidgets);
    expect(find.textContaining('Нет игроков по фильтру'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
