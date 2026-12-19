import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/accessibility.dart';
import 'package:footballmanager/app/debounce.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/advisor/advisor_screen.dart';
import 'package:footballmanager/features/board/board_screen.dart';
import 'package:footballmanager/features/common/format.dart';
import 'package:footballmanager/features/common/widgets.dart';
import 'package:footballmanager/features/finance/finance_screen.dart';
import 'package:footballmanager/features/hub/hub_screen.dart';
import 'package:footballmanager/features/start/globe_geometry_data.dart';
import 'package:footballmanager/features/start/globe_view.dart';
import 'package:footballmanager/features/start/main_menu_screen.dart';
import 'package:footballmanager/features/start/new_game_screen.dart';
import 'package:footballmanager/features/start/start_screen.dart';
import 'package:footballmanager/features/training/training_screen.dart';
import 'package:footballmanager/features/world/player_screen.dart';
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
  (files['players'] as Map).forEach((key, value) => playersFiles[key.toString()] = _readJson(value.toString()));
  (files['fixtures'] as Map).forEach((key, value) => fixturesFiles[key.toString()] = _readJson(value.toString()));
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson('assets/data/leagues.json'),
    clubsJson: _readJson('assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: _readJson(files['freeAgents'] as String),
  );
}

const _arsenalId = 'club:eng_arsenal';

CareerState _newCareer(GameData data) {
  final state = CareerState.create(
    data: data,
    clubId: _arsenalId,
    coachName: 'Тест',
    coachNationality: 'Англия',
    coachAge: 35,
    careerSeed: 31,
  );
  for (final message in state.inbox) {
    message.isRead = true;
  }
  return state;
}

Future<void> _pumpAppScreen(
  WidgetTester tester,
  Widget screen, {
  Size logicalSize = const Size(640, 360),
  double textScale = 1.0,
  double dpr = 2.0,
}) async {
  tester.view.physicalSize = Size(logicalSize.width * dpr, logicalSize.height * dpr);
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    theme: buildAppTheme(),
    builder: (context, child) {
      final media = MediaQuery.of(context);
      return MediaQuery(
        data: media.copyWith(textScaler: AppAccessibility.wrapTextScaler(TextScaler.linear(textScale))),
        child: child ?? const SizedBox.shrink(),
      );
    },
    home: screen,
  ));
  await tester.pumpAndSettle();
}

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  test('доступность: минимальный шрифт, верхний предел масштаба и плюрализация', () {
    final normal = AppAccessibility.wrapTextScaler(TextScaler.noScaling);
    expect(normal.scale(8), AppAccessibility.minFontSize);
    expect(normal.scale(14), 14);
    final large = AppAccessibility.wrapTextScaler(const TextScaler.linear(2.0));
    expect(large.scale(14), 14 * AppAccessibility.maxTextScaleFactor);
    expect(large.scale(8), AppAccessibility.minFontSize * AppAccessibility.maxTextScaleFactor);
    expect(formatCountRu(1, 'матч', 'матча', 'матчей'), '1 матч');
    expect(formatCountRu(2, 'матч', 'матча', 'матчей'), '2 матча');
    expect(formatCountRu(5, 'матч', 'матча', 'матчей'), '5 матчей');
    expect(formatCountRu(11, 'матч', 'матча', 'матчей'), '11 матчей');
    expect(formatCountRu(22, 'матч', 'матча', 'матчей'), '22 матча');
    expect(ageText(21), '21 год');
    expect(ageText(24), '24 года');
    expect(ageText(25), '25 лет');
  });

  testWidgets('дебаунсер откладывает действие и отменяется', (tester) async {
    var calls = 0;
    final debouncer = Debouncer(const Duration(milliseconds: 220));
    debouncer.run(() => calls++);
    expect(debouncer.isPending, isTrue);
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls, 0);
    await tester.pump(const Duration(milliseconds: 150));
    expect(calls, 1);
    expect(debouncer.isPending, isFalse);
    debouncer.run(() => calls++);
    debouncer.cancel();
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls, 1);
  });

  testWidgets('продолжить: последнее сохранение загружается с главного меню', (tester) async {
    final data = base.cloneForCareer();
    final tempDir = Directory.systemTemp.createTempSync('coach_career_stage3_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    final state = _newCareer(data);
    await repository.autosave(state);

    await _pumpAppScreen(
      tester,
      MainMenuScreen(data: data, repository: repository),
      logicalSize: const Size(640, 360),
      textScale: 1.1,
    );
    expect(find.byKey(const ValueKey('main-menu-continue')), findsOneWidget);
    expect(find.textContaining('Arsenal'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('main-menu-continue')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hub-staff-card')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('семантика общих виджетов: метрики, рейтинг, кнопки и заголовки', (tester) async {
    final handle = tester.ensureSemantics();
    await _pumpAppScreen(
      tester,
      Scaffold(
        body: Column(
          children: [
            const SectionTitle('Состав'),
            const MetricPill(label: 'Голы', value: '5'),
            const RatingBadge(value: 85),
            EntityChip(label: 'Арсенал', onTap: () {}),
          ],
        ),
      ),
      logicalSize: const Size(640, 360),
    );
    expect(find.bySemanticsLabel('Голы: 5'), findsOneWidget);
    expect(find.bySemanticsLabel('Рейтинг 85'), findsOneWidget);
    expect(find.bySemanticsLabel('Арсенал'), findsOneWidget);
    final header = tester.getSemantics(find.text('СОСТАВ'));
    expect(header.flagsCollection.isHeader, isTrue);
    handle.dispose();
  });

  testWidgets('узкий портрет и увеличенный шрифт: основные экраны без переполнений', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final tempDir = Directory.systemTemp.createTempSync('coach_career_narrow_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    const narrow = Size(400, 700);

    Future<void> check(String name, Widget screen) async {
      await _pumpAppScreen(tester, screen, logicalSize: narrow, textScale: 1.3);
      expect(tester.takeException(), isNull, reason: 'overflow in $name');
      final adaptive = find.byType(AdaptiveRow).evaluate().isNotEmpty ||
          find.byType(AdaptiveSplit).evaluate().isNotEmpty;
      expect(adaptive, isTrue, reason: 'no adaptive layout in $name');
    }

    await check('main-menu', MainMenuScreen(data: data, repository: repository));
    await check('new-game', NewGameScreen(data: data, repository: repository));
    await check('start', StartScreen(data: data, repository: repository));
    await check(
      'hub',
      HubScreen(
        data: base.cloneForCareer(),
        baseData: base,
        initialCareer: _newCareer(base.cloneForCareer()),
        repository: SaveRepository(directoryOverride: tempDir, data: base),
        autoAdvanceDelay: const Duration(hours: 1),
      ),
    );
    final financeData = base.cloneForCareer();
    final financeCareer = _newCareer(financeData);
    await check('finance', Scaffold(body: FinanceScreen(data: financeData, career: financeCareer, embedded: true)));
    final boardData = base.cloneForCareer();
    final boardCareer = _newCareer(boardData);
    await check('board', Scaffold(body: BoardScreen(data: boardData, career: boardCareer, embedded: true)));
    final advisorData = base.cloneForCareer();
    final advisorCareer = _newCareer(advisorData);
    await check('advisor', Scaffold(body: AdvisorScreen(data: advisorData, career: advisorCareer, embedded: true)));
    final trainingData = base.cloneForCareer();
    final trainingCareer = _newCareer(trainingData);
    await check('training', Scaffold(body: TrainingScreen(data: trainingData, career: trainingCareer, embedded: true)));
    final playerData = base.cloneForCareer();
    final playerCareer = _newCareer(playerData);
    await check(
      'player',
      PlayerScreen(
        data: playerData,
        career: playerCareer,
        playerId: playerData.playersOfClub(_arsenalId).first.id,
      ),
    );
    expect(career.players, isNotEmpty);
  });

  testWidgets('адаптивная раскладка: на узком экране панели идут столбцом', (tester) async {
    await _pumpAppScreen(
      tester,
      Scaffold(
        body: AdaptiveRow(
          breakpoint: 760,
          children: [
            Expanded(flex: 2, child: Container(key: const ValueKey('left-pane'))),
            const SizedBox(width: 10),
            Expanded(flex: 3, child: Container(key: const ValueKey('right-pane'))),
          ],
        ),
      ),
      logicalSize: const Size(400, 700),
      textScale: 1.2,
    );
    final left = tester.getRect(find.byKey(const ValueKey('left-pane')));
    final right = tester.getRect(find.byKey(const ValueKey('right-pane')));
    expect(right.top, greaterThanOrEqualTo(left.bottom));
    await _pumpAppScreen(
      tester,
      Scaffold(
        body: AdaptiveRow(
          breakpoint: 760,
          children: [
            Expanded(flex: 2, child: Container(key: const ValueKey('left-pane'))),
            const SizedBox(width: 10),
            Expanded(flex: 3, child: Container(key: const ValueKey('right-pane'))),
          ],
        ),
      ),
      logicalSize: const Size(800, 400),
      textScale: 1.2,
    );
    final leftWide = tester.getRect(find.byKey(const ValueKey('left-pane')));
    final rightWide = tester.getRect(find.byKey(const ValueKey('right-pane')));
    expect(rightWide.left, greaterThanOrEqualTo(leftWide.right));
  });

  test('тёмный сплэш Android и разбор геометрии глобуса', () {
    final styles = File('${Directory.current.path}/android/app/src/main/res/values/styles.xml').readAsStringSync();
    final launch = File('${Directory.current.path}/android/app/src/main/res/drawable/launch_background.xml').readAsStringSync();
    expect(styles, contains('Theme.Black.NoTitleBar'));
    expect(styles, isNot(contains('Theme.Light')));
    expect(launch, isNot(contains('color/white')));
    expect(launch, contains('launch_background'));
    final decoded = decodeGlobeGeometryJson(globeGeometryJson);
    expect(decoded['land'], isA<List>());
    expect((decoded['countries'] as Map), isNotEmpty);
  });
}
