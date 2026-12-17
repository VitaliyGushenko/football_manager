import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/app.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/app/theme_controller.dart';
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
  );
}

void main() {
  test('каталог тем: 5–7 уникальных тем с полной палитрой', () {
    expect(AppThemes.all.length, inInclusiveRange(5, 7));
    expect(AppThemes.all.map((theme) => theme.id).toSet().length, AppThemes.all.length);
    for (final theme in AppThemes.all) {
      expect(theme.name, isNotEmpty);
      expect(theme.description, isNotEmpty);
      expect(theme.accent, isNot(theme.bg));
    }
  });

  testWidgets('выбор темы доступен на старте, применяется сразу и закрывает диалог', (tester) async {
    addTearDown(AppThemeController.instance.reset);
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = _loadDatasetFromFiles();
    final tempDir = Directory.systemTemp.createTempSync('coach_career_theme_test_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    await tester.pumpWidget(CoachCareerApp(loader: () async => data, repository: repository));
    await tester.pumpAndSettle();

    final accentBefore = AppColors.accent;
    await tester.tap(find.byKey(const ValueKey('start-theme-button')));
    await tester.pumpAndSettle();

    expect(find.text('Тема оформления'), findsOneWidget);
    for (final theme in AppThemes.all) {
      expect(find.byKey(ValueKey('theme-option-${theme.id}')), findsOneWidget);
    }

    await tester.tap(find.byKey(const ValueKey('theme-option-ocean')));
    await tester.pumpAndSettle();
    expect(AppThemeController.instance.theme.id, 'ocean');
    expect(AppColors.accent, AppThemes.ocean.accent);
    expect(AppColors.accent, isNot(accentBefore));
    expect(AppColors.bg, AppThemes.ocean.bg);

    await tester.tap(find.byKey(const ValueKey('theme-picker-close')));
    await tester.pumpAndSettle();
    expect(find.text('Тема оформления'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
