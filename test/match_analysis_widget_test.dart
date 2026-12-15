import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/match/live_match_screen.dart';
import 'package:footballmanager/features/pre_match/pre_match_analysis_screen.dart';
import 'package:footballmanager/features/tactics/tactics_screen.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _readJson(String path) =>
    (jsonDecode(File('${Directory.current.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();

GameData _loadData() {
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
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(files['freeAgents'] as String),
  );
}

CareerState _newCareer(GameData data) {
  final state = CareerState.create(
    data: data,
    clubId: 'club:eng_arsenal',
    coachName: 'Тестовый тренер',
    coachNationality: 'Россия',
    coachAge: 35,
    careerSeed: 3,
  );
  state.formation = '4-3-3';
  return state;
}

Fixture _nextFixture(GameData data) =>
    data.fixturesOfClub('club:eng_arsenal').firstWhere((f) => f.leagueId == 'league:eng_premier');

void main() {
  late GameData data;

  setUpAll(() {
    data = _loadData();
  });

  testWidgets('конструктор тактики на поле: карточка игрока, указание, смена схемы и сохранение', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = _newCareer(data);
    final resolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: state.clubId,
      plan: state.tacticalPlan,
      useUserSelection: true,
    );
    state.applyTacticalPlan(resolved.plan);
    final striker = resolved.slots.firstWhere((s) => s.slot == 'ST').player;
    final strikerLabel = striker.shortName.split(RegExp(r'\s+')).last;

    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: TacticsScreen(data: data, career: state)));
    await tester.pumpAndSettle();

    expect(find.textContaining('СТАРТОВЫЙ СОСТАВ'), findsOneWidget);
    expect(find.textContaining('СКАМЕЙКА'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Открываем карточку форварда на поле и даём ему указание.
    await tester.tap(find.text(strikerLabel).first);
    await tester.pumpAndSettle();
    expect(find.text('РОЛЬ В СХЕМЕ'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('instruction-runsBehind')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('done-player-edits')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Меняем схему через установки и сохраняем.
    await tester.tap(find.text('Установки'));
    await tester.pumpAndSettle();
    expect(find.text('МЕНТАЛЬНОСТЬ'), findsOneWidget);
    expect(find.text('ПРЕССИНГ'), findsOneWidget);
    expect(find.text('ЛИНИЯ ОБОРОНЫ'), findsOneWidget);
    expect(find.text('АКЦЕНТ АТАКИ'), findsOneWidget);
    final formationChip = find.text('4-4-2');
    await tester.ensureVisible(formationChip);
    await tester.pumpAndSettle();
    await tester.tap(formationChip);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('save-tactics')));
    await tester.pumpAndSettle();

    expect(state.formation, '4-4-2');
    expect(state.tacticalPlan.lineup, hasLength(11));
    expect(state.tacticalPlan.lineup.toSet(), hasLength(11));
    final plan = state.tacticalPlan;
    final stIds = <String>[];
    for (var i = 0; i < plan.lineup.length; i++) {
      if (plan.slots[i] == 'ST') stIds.add(plan.lineup[i]);
    }
    expect(stIds.any((id) => plan.instructionsFor(id).any((i) => i.type == IndividualInstruction.runsBehind)), isTrue);
  });

  testWidgets('предматчевый анализ: вкладки, применение рекомендации, сохранение и возврат плана', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = _newCareer(data);
    // Заведомо осторожный план, чтобы модель предложила изменения.
    state.mentality = 'defensive';
    state.pressing = 0;
    state.tempo = 0;
    state.width = 0;
    state.passingStyle = 0;
    state.defensiveLine = 0;
    state.attackFocus = 'right';
    final fixture = _nextFixture(data);

    PreMatchAnalysisResult? result;
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showPreMatchAnalysisScreen(context, data: data, career: state, fixture: fixture);
              },
              child: const Text('open-analysis'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open-analysis'));
    await tester.pumpAndSettle();

    expect(find.text('Анализ соперника'), findsOneWidget);
    expect(find.text('ОЖИДАЕМАЯ КАРТИНА'), findsOneWidget);
    expect(find.text('СХЕМА ПРОТИВ СХЕМЫ'), findsOneWidget);
    expect(find.textContaining('СИЛЬНАЯ СТОРОНА'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('prematch-tab-1')));
    await tester.pumpAndSettle();
    expect(find.text('vs'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('prematch-tab-2')));
    await tester.pumpAndSettle();
    final applyFinder = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('apply-'),
    );
    expect(applyFinder, findsWidgets);
    await tester.ensureVisible(applyFinder.first);
    await tester.pumpAndSettle();
    await tester.tap(applyFinder.first);
    await tester.pumpAndSettle();
    expect(find.textContaining('План обновлён'), findsOneWidget);
    expect(find.textContaining('ПЛАН НА МАТЧ ИЗМЕНЁН'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('save-prematch-tactics')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Тактика сохранена в карьеру'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.matchPlan, isNotNull);
    expect(result!.careerChanged, isTrue);
    expect(result!.matchPlan!.lineup, hasLength(11));
  });

  testWidgets('живой матч: вкладка помощника, применение рекомендации и запуск проверки эффекта', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = _newCareer(data);
    final fixture = _nextFixture(data);
    LiveMatchResult? result;
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showLiveMatchScreen(context, data: data, career: state, fixture: fixture);
              },
              child: const Text('open-live'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open-live'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('КОММЕНТАРИЙ'), findsOneWidget);
    expect(find.text('Помощник'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Первый тайм пропускаем, второй начинаем.
    await tester.tap(find.text('Пропустить тайм'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('ПЕРЕРЫВ'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('start-second-half')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    // Открываем вкладку помощника: в этом матче к перерыву уже есть проблема.
    await tester.tap(find.text('Помощник'));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byKey(const ValueKey('assistant-apply-primary')), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-apply-alternative')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Применяем основной вариант через подтверждение.
    final applyPrimary = find.byKey(const ValueKey('assistant-apply-primary'));
    await tester.ensureVisible(applyPrimary);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(applyPrimary);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('confirm-assistant-action')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm-assistant-action')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const ValueKey('assistant-apply-primary')), findsNothing);
    expect(tester.takeException(), isNull);

    // Даём матчу доиграть текущий такт: изменение применяется, запускается проверка эффекта.
    var foundPending = false;
    for (var i = 0; i < 6 && !foundPending; i++) {
      await tester.pump(const Duration(seconds: 1));
      foundPending = find.textContaining('ПРОВЕРЯЕМ ЭФФЕКТ').evaluate().isNotEmpty;
    }
    expect(foundPending, isTrue, reason: 'после применения должна появиться плашка проверки эффекта');

    // Пропускаем матч до конца, чтобы контроллер и таймеры корректно закрылись.
    await tester.tap(find.text('Пропустить матч'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Матч завершён'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('live-continue')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.report, isNotNull);
  });
}
