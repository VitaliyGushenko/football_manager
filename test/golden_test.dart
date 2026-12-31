import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/board/board_screen.dart';
import 'package:footballmanager/features/onboarding/onboarding_screen.dart';
import 'package:footballmanager/features/start/main_menu_screen.dart';
import 'package:footballmanager/features/start/start_screen.dart';
import 'package:footballmanager/l10n/l10n.dart';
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

Widget _wrap(Widget home) => MaterialApp(
      theme: buildAppTheme(),
      locale: const Locale('ru'),
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

/// Эталоны сняты на Windows; на Linux-раннере CI другой растеризатор шрифтов,
/// поэтому пиксельное сравнение выполняется только на Windows, а на остальных
/// платформах тест всё равно рендерит экран и проверяет отсутствие исключений.
Future<void> _expectGolden(WidgetTester tester, Finder finder, String golden) async {
  if (Platform.isWindows) {
    await expectLater(finder, matchesGoldenFile(golden));
  } else {
    expect(finder, findsOneWidget);
  }
}

void main() {
  setUp(() {
    AppColors.applyPalette(AppThemes.emerald);
  });

  tearDown(() {
    AppColors.applyPalette(AppThemes.emerald);
  });

  testWidgets('golden: главное меню', (tester) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final data = _loadDatasetFromFiles();
    final tempDir = Directory.systemTemp.createTempSync('coach_career_golden_menu_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    await tester.pumpWidget(_wrap(MainMenuScreen(data: data, repository: repository)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, find.byType(MainMenuScreen), 'goldens/main_menu.png');
  });

  testWidgets('golden: онбординг на телефоне', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_wrap(const OnboardingScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, find.byType(OnboardingScreen), 'goldens/onboarding_phone.png');
  });

  testWidgets('golden: выбор клуба на планшете', (tester) async {
    tester.view.physicalSize = const Size(800, 1280);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final data = _loadDatasetFromFiles();
    final tempDir = Directory.systemTemp.createTempSync('coach_career_golden_start_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    await tester.pumpWidget(_wrap(StartScreen(data: data, repository: repository)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, find.byType(StartScreen), 'goldens/start_tablet.png');
  });

  testWidgets('golden: совет директоров с целями сезона', (tester) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final base = _loadDatasetFromFiles();
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Голден Тренер',
      coachNationality: 'Россия',
      coachAge: 36,
      careerSeed: 61,
    );
    await tester.pumpWidget(_wrap(BoardScreen(data: data, career: state)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, find.byType(BoardScreen), 'goldens/board_screen.png');
  });
}
