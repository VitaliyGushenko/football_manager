import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/controllers/career_controller.dart';
import 'package:footballmanager/features/common/format.dart';
import 'package:footballmanager/features/common/widgets.dart';
import 'package:footballmanager/features/hub/hub_screen.dart';
import 'package:footballmanager/features/news/news_screen.dart';
import 'package:footballmanager/features/squad/squad_screen.dart';
import 'package:footballmanager/features/start/coach_profile.dart';
import 'package:footballmanager/features/transfers/transfers_screen.dart';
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

const _arsenalId = 'club:eng_arsenal';

CareerState _newCareer(GameData data) {
  final state = CareerState.create(
    data: data,
    clubId: _arsenalId,
    coachName: 'Тестовый тренер',
    coachNationality: 'Россия',
    coachAge: 40,
    careerSeed: 7,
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

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  testWidgets('шапка состава показывает динамические бюджет, зарплаты и силу состава из карьеры', (tester) async {
    _setLandscape(tester);
    final data = base.cloneForCareer();
    final state = _newCareer(data);
    final club = data.clubById(_arsenalId)!;
    final clubState = state.clubState(_arsenalId)!;
    clubState.transferBudgetEur = 222000000;
    clubState.wageBudgetEurPerWeek = 4500000;
    for (final player in data.playersOfClub(_arsenalId)) {
      player.overall = 77;
    }
    final wageBill = TransferEngine.wageBill(state, _arsenalId);

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: SquadScreen(
        data: data,
        club: club,
        coach: const CoachProfile(name: 'Тестовый тренер', nationalityName: 'Россия', nationalityIso3: 'RUS', age: 40),
        career: state,
      ),
    ));
    await tester.pumpAndSettle();

    final squadPill = find.byWidgetPredicate((widget) => widget is MetricPill && widget.label == 'Состав');
    expect(squadPill, findsOneWidget);
    expect(find.descendant(of: squadPill, matching: find.text('77')), findsOneWidget);
    expect(find.text('€222M'), findsOneWidget);
    expect(find.text('${formatEuro(wageBill)}/${formatEuro(4500000)}'), findsOneWidget);
    // Статический бюджет датасета в шапке больше не показывается.
    if (club.transferBudgetEur != 222000000) {
      expect(find.text(formatEuro(club.transferBudgetEur)), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('в статье новостей клуб и игрок кликабельны и открывают краткую карточку', (tester) async {
    _setLandscape(tester);
    final data = base.cloneForCareer();
    final state = _newCareer(data);
    final club = data.clubById(_arsenalId)!;
    final player = data.playersOfClub(_arsenalId).first;
    final article = state.addArticle(
      category: 'match',
      headline: 'Тестовая новость о матче',
      body: 'Первый абзац.\n\nВторой абзац.',
      relatedClubIds: [_arsenalId],
      relatedPlayerIds: [player.id],
    );
    final tempDir = Directory.systemTemp.createTempSync('coach_career_stage0_');
    final repository = SaveRepository(directoryOverride: tempDir, data: base);
    final controller = CareerController(data: data, initialState: state, repository: repository);
    addTearDown(() {
      controller.dispose();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: NewsScreen(controller: controller, initialArticleId: article.id),
    ));
    await tester.pumpAndSettle();

    expect(find.text('УПОМЯНУТЫ В МАТЕРИАЛЕ'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('news-club-${club.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('club-screen-${club.id}')), findsOneWidget);
    expect(find.text('Состав'), findsOneWidget);
    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('club-screen-${club.id}')), findsNothing);

    await tester.tap(find.byKey(ValueKey('news-player-${player.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('player-screen-${player.id}')), findsOneWidget);
    expect(find.textContaining('СТАТИСТИКА ПО ТУРНИРАМ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('в трансферах вкладка рекомендаций открывает игрока на рынке', (tester) async {
    _setLandscape(tester);
    final data = base.cloneForCareer();
    final state = _newCareer(data);
    // Оставляем в атаке одного игрока, чтобы у скаутов точно были цели.
    final strikers = data.playersOfClub(_arsenalId).where((p) => ScoutingEngine.slotOf(p) == 'ST').toList();
    for (var i = 1; i < strikers.length; i++) {
      state.playerState(strikers[i].id)!.clubId = null;
    }
    final recommendations = ScoutingEngine.recommendations(data, state);
    expect(recommendations, isNotEmpty);
    final first = recommendations.first;

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: TransfersScreen(data: data, career: state, onChanged: () async {}),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Рекомендации'));
    await tester.pumpAndSettle();
    expect(find.textContaining('РЕКОМЕНДАЦИИ ШТАФА'), findsOneWidget);
    final row = find.byKey(ValueKey('scout-rec-${first.playerId}'));
    expect(row, findsOneWidget);
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    final player = data.playerById(first.playerId)!;
    expect(find.text(player.shortName), findsWidgets);
    expect(
      find.text('Купить').evaluate().isNotEmpty || find.text('Подписать').evaluate().isNotEmpty,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('последний матч сохраняется в карьере и открывается из хаба после перезагрузки', (tester) async {
    _setLandscape(tester);
    final data = base.cloneForCareer();
    final state = _newCareer(data);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final report = MatchEngine.simulate(data: data, state: state, fixture: fixture, detailed: true);
    state.lastMatchReport = report;
    final tempDir = Directory.systemTemp.createTempSync('coach_career_stage0_');
    final repository = SaveRepository(directoryOverride: tempDir, data: base);
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    // Имитируем перезапуск: сохраняем и загружаем карьеру из слота.
    await repository.save(0, state);
    final restored = await repository.load(0);
    expect(restored, isNotNull);
    expect(restored!.lastMatchReport, isNotNull);
    expect(restored.lastMatchReport!.fixtureId, fixture.id);

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: HubScreen(
        data: data,
        baseData: base,
        initialCareer: restored,
        repository: repository,
      ),
    ));
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('last-match-card'));
    expect(card, findsOneWidget);
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.textContaining('Матч завершён'), findsOneWidget);
    expect(find.text('Закрыть'), findsOneWidget);
    await tester.tap(find.text('Закрыть'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
