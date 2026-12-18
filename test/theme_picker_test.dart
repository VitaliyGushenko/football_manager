import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/app.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/app/theme_controller.dart';
import 'package:footballmanager/services/audio/audio_service.dart';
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
  test('каталог тем: тёмные, светлые и необычные уникальные палитры', () {
    expect(AppThemes.all.length, greaterThanOrEqualTo(8));
    expect(AppThemes.all.map((theme) => theme.id).toSet().length, AppThemes.all.length);
    expect(
      AppThemes.all.map((theme) => theme.mood).toSet(),
      containsAll(AppThemeMood.values),
    );
    expect(AppThemes.byMood(AppThemeMood.dark).length, greaterThanOrEqualTo(3));
    expect(AppThemes.byMood(AppThemeMood.light).length, greaterThanOrEqualTo(3));
    expect(AppThemes.byMood(AppThemeMood.unusual).length, greaterThanOrEqualTo(2));
    for (final theme in AppThemes.all) {
      expect(theme.name, isNotEmpty);
      expect(theme.description, isNotEmpty);
      expect(theme.accent, isNot(theme.bg));
      expect(theme.bg.computeLuminance() > 0.5, theme.isLight, reason: 'светлая тема ${theme.id}');
      expect(theme.onAccent, isNot(theme.accent));
    }
    // Миграция старых id тем.
    expect(AppThemes.byId('dark_green').id, 'emerald');
    expect(AppThemes.byId('light_blue').id, 'daylight');
    expect(AppThemes.byId('sunset').id, 'paper');
  });

  test('светлые и тёмные темы меняют яркость MaterialApp', () {
    addTearDown(() => AppColors.applyPalette(AppThemes.emerald));
    AppColors.applyPalette(AppThemes.daylight);
    expect(AppColors.isLight, isTrue);
    expect(AppColors.brightness, Brightness.light);
    expect(buildAppTheme().brightness, Brightness.light);
    expect(buildAppTheme().colorScheme.onPrimary, AppThemes.daylight.onAccent);

    AppColors.applyPalette(AppThemes.emerald);
    expect(AppColors.isLight, isFalse);
    expect(buildAppTheme().brightness, Brightness.dark);
    expect(buildAppTheme().colorScheme.onPrimary, AppThemes.emerald.onAccent);
  });

  testWidgets('настройки: тема и звук применяются сразу', (tester) async {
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

    await tester.tap(find.byKey(const ValueKey('main-menu-settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-screen')), findsOneWidget);
    expect(find.text('ТЕМА ОФОРМЛЕНИЯ'), findsOneWidget);

    for (final theme in AppThemes.all) {
      final option = find.byKey(ValueKey('theme-option-${theme.id}'));
      await tester.scrollUntilVisible(
        option,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(option, findsOneWidget);
    }

    // Настройки звука доступны на экране настроек.
    expect(find.byKey(const ValueKey('settings-music-toggle')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-sfx-toggle')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-music-volume')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-sfx-volume')), findsOneWidget);
    // Проверка обновлений перенесена в настройки.
    expect(find.byKey(const ValueKey('settings-check-updates')), findsOneWidget);
    final musicBefore = AudioService.instance.musicEnabled;
    final musicToggle = find.byKey(const ValueKey('settings-music-toggle'));
    await tester.ensureVisible(musicToggle);
    await tester.pumpAndSettle();
    await tester.tap(musicToggle);
    await tester.pumpAndSettle();
    expect(AudioService.instance.musicEnabled, isNot(musicBefore));
    await tester.ensureVisible(musicToggle);
    await tester.tap(musicToggle);
    await tester.pumpAndSettle();
    expect(AudioService.instance.musicEnabled, musicBefore);

    final accentBefore = AppColors.accent;
    final lightOption = find.byKey(const ValueKey('theme-option-daylight'));
    await tester.ensureVisible(lightOption);
    await tester.pumpAndSettle();
    await tester.tap(lightOption);
    await tester.pumpAndSettle();
    expect(AppThemeController.instance.theme.id, 'daylight');
    expect(AppThemeController.instance.theme.isLight, isTrue);
    expect(AppColors.accent, AppThemes.daylight.accent);
    expect(AppColors.accent, isNot(accentBefore));
    expect(AppColors.bg, AppThemes.daylight.bg);
    expect(buildAppTheme().brightness, Brightness.light);

    final darkOption = find.byKey(const ValueKey('theme-option-ocean'));
    await tester.ensureVisible(darkOption);
    await tester.pumpAndSettle();
    await tester.tap(darkOption);
    await tester.pumpAndSettle();
    expect(AppThemeController.instance.theme.id, 'ocean');
    expect(buildAppTheme().brightness, Brightness.dark);

    await tester.tap(find.byKey(const ValueKey('settings-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('main-menu-screen')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
