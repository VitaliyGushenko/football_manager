import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/tactics/tactics_screen.dart';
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

const _arsenalId = 'club:eng_arsenal';

CareerState _newCareer(GameData data) {
  final state = CareerState.create(
    data: data,
    clubId: _arsenalId,
    coachName: 'Тестовый тренер',
    coachNationality: 'Россия',
    coachAge: 40,
    careerSeed: 29,
  );
  final resolved = ResolvedTacticalPlan.resolve(
    data: data,
    state: state,
    clubId: _arsenalId,
    plan: state.tacticalPlan,
    useUserSelection: true,
  );
  state.applyTacticalPlan(resolved.plan);
  return state;
}

void _setLandscape(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _setPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  testWidgets('сравнение игрока с поля со вторым игроком показывает разбор помощника', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    _setLandscape(tester);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: TacticsScreen(data: data, career: career)));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('board-node-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-retrain-action')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player-compare-action')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('cancel-player-compare')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('board-node-9')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-comparison-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('comparison-verdict')), findsOneWidget);
    expect(find.textContaining('предпочтительнее').evaluate().isNotEmpty ||
        find.textContaining('варианты близки').evaluate().isNotEmpty, isTrue);

    await tester.tap(find.byKey(const ValueKey('comparison-position-ST')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('close-player-comparison')));
    await tester.pumpAndSettle();
  });

  testWidgets('игрок скамейки/резерва: появляются кнопки сравнения и переобучения', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    _setLandscape(tester);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: TacticsScreen(data: data, career: career)));
    await tester.pumpAndSettle();

    final benchOrReserve = find.byWidgetPredicate(
      (widget) => widget.key is ValueKey<String> && (widget.key! as ValueKey<String>).value.startsWith('squad-player-'),
    );
    expect(benchOrReserve, findsWidgets);
    await tester.tap(benchOrReserve.first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('compare-selected-player')), findsOneWidget);
    expect(find.byKey(const ValueKey('retrain-selected-player')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('compare-selected-player')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('board-node-9')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-comparison-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('close-player-comparison')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('переобучение из тактики запускается и сопровождается анализом помощника', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    _setLandscape(tester);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: TacticsScreen(data: data, career: career)));
    await tester.pumpAndSettle();

    final starterId = career.tacticalPlan.lineup.first;
    expect(starterId, isNotEmpty);
    await tester.tap(find.byKey(const ValueKey('board-node-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('player-retrain-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-retrain-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('retrain-assessment')), findsOneWidget);

    // Вратарь не может выбрать полевую позицию для старта.
    await tester.tap(find.byKey(const ValueKey('retrain-target-ST')));
    await tester.pumpAndSettle();
    final startButton = tester.widget<FilledButton>(find.byKey(const ValueKey('start-retrain')));
    expect(startButton.onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('close-player-retrain')));
    await tester.pumpAndSettle();

    // Полевой игрок с подходящей позицией запускает обучение.
    await tester.tap(find.byKey(const ValueKey('board-node-9')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('player-retrain-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-retrain-dialog')), findsOneWidget);
    final start = find.byKey(const ValueKey('start-retrain'));
    await tester.ensureVisible(start);
    await tester.tap(start);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-retrain-dialog')), findsNothing);
    final starter = data.playerById(starterId);
    expect(starter, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('телефон: диалоги сравнения и переобучения без переполнений', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    _setPhone(tester);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: TacticsScreen(data: data, career: career)));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('board-node-0')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('player-retrain-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-retrain-dialog')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('close-player-retrain')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('board-node-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('player-compare-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('board-node-9')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-comparison-dialog')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
