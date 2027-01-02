import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/match/live_match_screen.dart';
import 'package:footballmanager/features/match/match_flow_controller.dart';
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

CareerState _newCareer(GameData data, {int seed = 3}) {
  final state = CareerState.create(
    data: data,
    clubId: 'club:eng_arsenal',
    coachName: 'Тестовый тренер',
    coachNationality: 'Россия',
    coachAge: 35,
    careerSeed: seed,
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

  testWidgets('continuous live-матч обновляет поле каждый тик, а не 4 раза в секунду', (tester) async {
    final state = _newCareer(data);
    final fixture = _nextFixture(data);
    final controller = MatchFlowController(
      data: data,
      career: state,
      fixture: fixture,
    );
    addTearDown(controller.dispose);
    final beforeBeat = controller.currentBeat;
    var progressUpdates = 0;
    controller.progressListenable.addListener(() => progressUpdates++);
    await tester.pump(const Duration(milliseconds: 64));
    expect(progressUpdates, greaterThanOrEqualTo(3));
    expect(identical(controller.currentBeat, beforeBeat), isFalse);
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

    expect(find.textContaining('Подготовка к матчу'), findsOneWidget);
    expect(find.text('ПРОГНОЗ НА МАТЧ'), findsOneWidget);
    expect(find.text('СВОЯ ТАКТИКА'), findsOneWidget);
    expect(find.text('ЧТО ПРЕДЛАГАЕМ ИЗМЕНИТЬ'), findsOneWidget);
    expect(find.textContaining('xG — ожидаемые голы'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('prematch-tab-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('СИЛЬНАЯ СТОРОНА'), findsWidgets);
    expect(find.text('КЛЮЧЕВЫЕ ДУЭЛИ'), findsOneWidget);
    expect(find.text('vs'), findsWidgets);
    expect(find.text('СХЕМА ПРОТИВ СХЕМЫ'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('prematch-tab-2')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Вероятный состав, возможна ротация'), findsWidgets);
    expect(find.text('ВЕРОЯТНЫЙ СОСТАВ'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('prematch-tab-0')));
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
    expect(find.textContaining('План на матч изменён'), findsOneWidget);
    expect(find.byKey(const ValueKey('reset-prematch-plan')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byKey(const ValueKey('save-prematch-tactics')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-prematch-tactics')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Тактика сохранена в карьеру'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('Выйти в хаб?'), findsOneWidget);
    await tester.tap(find.text('Выйти в хаб'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.matchPlan, isNotNull);
    expect(result!.careerChanged, isTrue);
    expect(result!.startMatch, isFalse);
    expect(result!.matchPlan!.lineup, hasLength(11));
  });

  testWidgets('живой матч: модалки ленты/анализа/помощника, перерыв и результат', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = _newCareer(data, seed: 7);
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
    expect(find.byKey(const ValueKey('match-fullscreen')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Лента событий открывается модальным окном.
    await tester.tap(find.byKey(const ValueKey('open-feed-button')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byKey(const ValueKey('match-panel-dialog')), findsOneWidget);
    expect(find.textContaining('КОММЕНТАРИЙ'), findsWidgets);

    // Вкладка «Анализ» берёт цифры из движка (TeamLiveMetrics снимка).
    await tester.tap(find.byKey(const ValueKey('match-panel-tab-1')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.textContaining('ДАННЫЕ ДВИЖКА'), findsOneWidget);
    expect(find.byKey(const ValueKey('analysis-row-xg')), findsOneWidget);
    expect(find.byKey(const ValueKey('analysis-row-entries_center')), findsOneWidget);
    expect(find.textContaining('ПО ВИДИМЫМ СОБЫТИЯМ'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('match-panel-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('match-panel-dialog')), findsNothing);

    // Первый тайм пропускаем, второй начинаем из модального окна перерыва.
    await tester.tap(find.byKey(const ValueKey('skip-half-button')));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('match-halftime-dialog')), findsOneWidget);
    expect(find.textContaining('Входы соперника по коридорам'), findsOneWidget);
    expect(find.byKey(const ValueKey('halftime-manual-review')), findsOneWidget);

    // Ручной разбор на перерыве не ломает матч.
    await tester.tap(find.byKey(const ValueKey('halftime-manual-review')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Разбор на 45-й минуте'), findsOneWidget);
    await tester.tap(find.text('Понятно'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('start-second-half')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Помощник сообщает о проблеме — открываем его модалку по индикатору.
    for (var i = 0;
        i < 420 &&
            find.byKey(const ValueKey('match-fullscreen-assistant')).evaluate().isEmpty;
        i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byKey(const ValueKey('match-fullscreen-assistant')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('match-fullscreen-assistant')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('assistant-apply-primary')), findsOneWidget);
    expect(find.byKey(const ValueKey('assistant-apply-alternative')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // «Показать в анализе» переключает модалку на вкладку анализа с подсветкой.
    await tester.ensureVisible(find.byKey(const ValueKey('assistant-show-in-analysis')));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byKey(const ValueKey('assistant-show-in-analysis')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.textContaining('ДАННЫЕ ДВИЖКА'), findsOneWidget);
    expect(find.byKey(const ValueKey('analysis-row-entries_right')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('match-panel-tab-3')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byKey(const ValueKey('assistant-apply-primary')), findsOneWidget);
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

    // Закрываем модалку, чтобы матч продолжился и применил изменение.
    await tester.tap(find.byKey(const ValueKey('match-panel-close')));
    await tester.pumpAndSettle();
    var foundPending = false;
    for (var i = 0; i < 12 && !foundPending; i++) {
      await tester.pump(const Duration(seconds: 1));
      final button = find.byKey(const ValueKey('open-assistant-button'));
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 120));
      foundPending = find.textContaining('ПРОВЕРЯЕМ ЭФФЕКТ').evaluate().isNotEmpty;
      await tester.tap(find.byKey(const ValueKey('match-panel-close')));
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(foundPending, isTrue, reason: 'после применения должна появиться плашка проверки эффекта');

    // Пропускаем матч до конца: сразу открывается окно с результатом.
    await tester.tap(find.byKey(const ValueKey('transport-skip-match')));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-score')), findsOneWidget);
    expect(find.byKey(const ValueKey('fulltime-replay')), findsOneWidget);

    // Повтор матча: пауза, шаг по тактам и возврат к результату.
    await tester.tap(find.byKey(const ValueKey('fulltime-replay')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('replay-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('replay-play-pause')), findsOneWidget);
    expect(find.byKey(const ValueKey('replay-timeline')), findsOneWidget);
    expect(find.byKey(const ValueKey('replay-progress')), findsOneWidget);
    expect(find.byKey(const ValueKey('replay-step-next')), findsOneWidget);
    expect(find.byKey(const ValueKey('replay-step-prev')), findsOneWidget);
    expect(find.byKey(const ValueKey('replay-event-next')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('replay-step-next')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Такт 2/'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('replay-play-pause')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('replay-play-pause')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('replay-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-score')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('live-continue')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.report, isNotNull);
    expect(result!.reportShown, isTrue);
  });

  test('вкладка «Анализ»: строки-метрики совпадают с TeamLiveMetrics снимка', () {
    final state = _newCareer(data);
    final fixture = _nextFixture(data);
    final session = MatchSession(data: data, state: state, fixture: fixture);
    for (var i = 0; i < 45; i++) {
      if (session.phase == MatchPhase.finished) break;
      session.nextBeat();
    }
    final snap = session.snapshot;
    final rows = {for (final row in liveAnalysisRows(snap)) row.key: row};
    final home = snap.homeMetrics;
    final away = snap.awayMetrics;
    expect(rows['goals']!.home, '${home.goals}');
    expect(rows['xg']!.home, formatMetricNumber(home.xg));
    expect(rows['xg']!.away, formatMetricNumber(away.xg));
    expect(rows['shots']!.home, '${home.shots}');
    expect(rows['shots']!.away, '${away.shots}');
    expect(rows['on_target']!.home, '${home.shotsOnTarget}');
    expect(rows['entries_left']!.home, '${home.corridorEntries(0)}');
    expect(rows['entries_center']!.away, '${away.corridorEntries(1)}');
    expect(rows['entries_right']!.away, '${away.corridorEntries(2)}');
    expect(rows['turnovers']!.home, '${home.turnoversOwnThird}');
    expect(rows['fouls']!.away, '${away.fouls}');
    expect(rows['yellow']!.home, '${home.yellowCards}');
    expect(rows['red']!.away, '${away.redCards}');
    expect(rows['corners']!.home, '${home.corners}');
    final totalPoss = home.possessionSeconds + away.possessionSeconds;
    if (totalPoss > 0) {
      final homePoss = int.parse(rows['possession']!.home.replaceAll('%', ''));
      final awayPoss = int.parse(rows['possession']!.away.replaceAll('%', ''));
      expect(homePoss + awayPoss, 100);
    }
  });

  testWidgets('подготовка: ручное изменение тактики пересчитывает прогноз, тактика по умолчанию только на матч', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = _newCareer(data);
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
              child: const Text('open-prep'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open-prep'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('prematch-edit-tactics')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('prematch-edit-tactics')));
    await tester.pumpAndSettle();
    expect(find.text('Тактика'), findsOneWidget);
    await tester.tap(find.text('Установки'));
    await tester.pumpAndSettle();
    final formationChip = find.text('4-4-2');
    await tester.ensureVisible(formationChip);
    await tester.pumpAndSettle();
    await tester.tap(formationChip);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-tactics')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Подготовка к матчу'), findsOneWidget);
    expect(find.textContaining('Тактика изменена'), findsOneWidget);
    expect(find.textContaining('4-4-2 vs'), findsOneWidget);
    expect(find.byKey(const ValueKey('reset-prematch-plan')), findsOneWidget);
    // Тактика карьеры не изменилась, пока не выбрано «Сохранить в карьеру».
    expect(state.formation, '4-3-3');
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('start-match')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.startMatch, isTrue);
    expect(result!.planModified, isTrue);
    expect(result!.matchPlan!.formation, '4-4-2');
    expect(result!.careerChanged, isFalse);
  });

  testWidgets('подготовка: при ошибке анализа показывается сообщение и можно начать матч без анализа', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = _newCareer(data);
    Fixture? wrongFixture;
    for (final club in data.clubs) {
      if (club.id == 'club:eng_arsenal') continue;
      for (final f in data.fixturesOfClub(club.id)) {
        if (f.homeClubId != 'club:eng_arsenal' && f.awayClubId != 'club:eng_arsenal') {
          wrongFixture = f;
          break;
        }
      }
      if (wrongFixture != null) break;
    }
    expect(wrongFixture, isNotNull);
    PreMatchAnalysisResult? result;
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showPreMatchAnalysisScreen(context, data: data, career: state, fixture: wrongFixture!);
              },
              child: const Text('open-broken-prep'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open-broken-prep'));
    await tester.pumpAndSettle();
    expect(find.text('Не удалось построить анализ матча'), findsOneWidget);
    expect(find.byKey(const ValueKey('start-match-without-analysis')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('start-match-without-analysis')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.startMatch, isTrue);
    expect(tester.takeException(), isNull);
  });
}
