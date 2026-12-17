import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/advisor/advisor_screen.dart';
import 'package:footballmanager/features/board/board_screen.dart';
import 'package:footballmanager/features/tactics/tactics_screen.dart';
import 'package:footballmanager/features/training/training_screen.dart';
import 'package:footballmanager/features/transfers/transfers_screen.dart';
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
    careerSeed: 17,
  );
  for (final message in state.inbox) {
    message.isRead = true;
  }
  return state;
}

void _setLandscape(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pump(WidgetTester tester, Widget screen) async {
  _setLandscape(tester);
  await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: screen));
  await tester.pumpAndSettle();
}

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  testWidgets('Штаб помощников показывает объяснения и применяет советы', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data)..tempo = 2;
    final report = TacticsAdvisor.report(data, career);
    await _pump(tester, AdvisorScreen(data: data, career: career, onChanged: () async {}));

    expect(find.byKey(const ValueKey('advisor-screen')), findsOneWidget);
    expect(find.text('Состав и потребности'), findsOneWidget);
    expect(find.text('Кого продать или отдать в аренду'), findsOneWidget);
    expect(find.text('Тренировки'), findsOneWidget);
    expect(find.text('Совет директоров и финансы'), findsOneWidget);
    expect(find.textContaining('Тактика:'), findsOneWidget);
    expect(find.text('Последние матчи и уроки'), findsOneWidget);
    expect(find.textContaining('xG'), findsWidgets);

    // Совет по тренировкам применяется в один клик.
    final trainingButton = find.byKey(const ValueKey('advisor-apply-training'));
    expect(trainingButton, findsOneWidget);
    await tester.ensureVisible(trainingButton);
    await tester.tap(trainingButton);
    await tester.pumpAndSettle();
    expect(TacticsAdvisor.trainingAdvice(data, career).focusKey, isNot('balanced'));
    expect(career.trainingFocus, TacticsAdvisor.trainingAdvice(data, career).focusKey);

    // Тактическая рекомендация применяется к карьере.
    if (report.suggestions.isNotEmpty) {
      final apply = find.byKey(const ValueKey('advisor-apply-suggestion-0'));
      expect(apply, findsOneWidget);
      await tester.ensureVisible(apply);
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(find.textContaining('Тактика обновлена'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('в карточке трансфера показывается вердикт штаба', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final strikers = data.playersOfClub(_arsenalId).where((p) => ScoutingEngine.slotOf(p) == 'ST').toList();
    for (var i = 1; i < strikers.length; i++) {
      career.playerState(strikers[i].id)!.clubId = null;
    }
    final recommendations = ScoutingEngine.recommendations(data, career);
    expect(recommendations, isNotEmpty);
    final first = recommendations.first;

    await _pump(tester, TransfersScreen(data: data, career: career, onChanged: () async {}));
    await tester.tap(find.text('Рекомендации'));
    await tester.pumpAndSettle();
    final row = find.byKey(ValueKey('scout-rec-${first.playerId}'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('transfer-verdict')), findsOneWidget);
    expect(find.textContaining('Штаб:'), findsOneWidget);
    expect(find.textContaining('Позиция «'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('во вкладке «Штаб» на экране тактики есть разбор и применение варианта', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final report = TacticsAdvisor.report(data, career);
    await _pump(tester, TacticsScreen(data: data, career: career));

    await tester.tap(find.text('Штаб'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Разбор штаба:'), findsOneWidget);
    if (report.suggestions.isNotEmpty) {
      final apply = find.byKey(const ValueKey('tactics-apply-suggestion-0'));
      expect(apply, findsOneWidget);
      await tester.ensureVisible(apply);
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(find.textContaining('Применён вариант штаба'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('совет директоров показывает прогноз бюджета и журнал доверия', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    career.recordBoardConfidenceEvent(delta: 4, confidenceAfter: career.boardConfidence + 4, reason: 'Тестовое событие совета');
    career.boardConfidence = (career.boardConfidence + 4).clamp(0, 100);
    await _pump(tester, BoardScreen(data: data, career: career));

    expect(find.text('ПРОГНОЗ БЮДЖЕТА'), findsOneWidget);
    expect(find.text('ПОСЛЕДНИЕ ИЗМЕНЕНИЯ ДОВЕРИЯ'), findsOneWidget);
    expect(find.textContaining('Тестовое событие совета'), findsOneWidget);
    expect(find.textContaining('Баланс через 3 месяца'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('на экране тренировок есть совет штаба с кнопкой выбора фокуса', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data)..tempo = 2;
    await _pump(tester, TrainingScreen(data: data, career: career));

    expect(find.text('Совет штаба'), findsOneWidget);
    final apply = find.byKey(const ValueKey('training-apply-advice'));
    expect(apply, findsOneWidget);
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(find.textContaining('Физподготовка'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
