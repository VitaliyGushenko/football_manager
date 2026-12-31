import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/match/live_match_screen.dart';
import 'package:footballmanager/features/match/match_flow_controller.dart';
import 'package:footballmanager/features/match/player_match_controls.dart';
import 'package:footballmanager/features/match/render3d/pitch3d_view.dart';
import 'package:footballmanager/features/common/league_standings.dart';
import 'package:footballmanager/features/player/player_hub_screen.dart';
import 'package:footballmanager/features/player/player_press_dialog.dart';
import 'package:footballmanager/l10n/arb_consts.dart';
import 'package:footballmanager/features/start/new_game_screen.dart';
import 'package:footballmanager/services/save/save_repository.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _readJson(String path) {
  final file = File('${Directory.current.path}/$path');
  return (jsonDecode(file.readAsStringSync()) as Map).cast<String, dynamic>();
}

GameData _loadDataset() {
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

CareerState _createPlayerCareer(GameData data, {int seed = 17}) => CareerState.createPlayer(
      data: data,
      name: 'Иван Тестов',
      nationality: const Nationality(name: 'Россия', nameRu: 'Россия', iso3: 'RUS'),
      age: 18,
      position: 'ST',
      heightCm: 180,
      weightKg: 74,
      preferredFoot: 'right',
      archetype: 'finisher',
      leagueId: 'league:eng_premier',
      careerSeed: seed,
    );

Fixture _fixture(GameData data, CareerState state) {
  final club = data.clubById(state.clubId)!;
  return data.fixturesOfClub(club.id).firstWhere((f) => f.leagueId == club.leagueId);
}

void main() {
  late GameData baseData;

  setUpAll(() {
    baseData = _loadDataset();
  });

  testWidgets('player career: mode select -> form validation -> random club -> hub', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tempDir = Directory.systemTemp.createTempSync('player_career_widget_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: baseData);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: NewGameScreen(data: baseData, repository: repository),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('new-game-mode-coach')), findsOneWidget);
    expect(find.byKey(const ValueKey('new-game-mode-player')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('new-game-mode-player')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-create-screen')), findsOneWidget);

    // Валидация имени.
    await tester.enterText(find.byKey(const ValueKey('player-create-name')), 'A');
    await tester.tap(find.byKey(const ValueKey('player-create-next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-create-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('player-create-screen')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('player-create-name')), 'Иван Тестов');
    await tester.tap(find.byKey(const ValueKey('player-create-next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('globe-country-ENG')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('globe-country-ENG')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('globe-league-league:eng_premier')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-club-confirm-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('player-club-confirm-club')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('player-club-confirm-start')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-hub-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('player-hub-card')), findsOneWidget);
    // Турнирная таблица на главной игрока — как в режиме тренера.
    expect(find.byType(LeagueStandingsHeader), findsOneWidget);
    expect(find.byKey(const ValueKey('hub-all-competitions')), findsOneWidget);
    expect(find.text(ArbStrings.ui_264), findsWidgets);
    expect(find.text(ArbStrings.ui_265), findsWidgets);
    // Тренерские разделы недоступны в хабе игрока.
    expect(find.byKey(const ValueKey('hub-press-conference')), findsNothing);
    expect(find.byKey(const ValueKey('player-hub-team')), findsOneWidget);

    // Профиль и команда открываются.
    await tester.tap(find.byKey(const ValueKey('player-hub-profile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-profile-screen')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player-profile-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-hub-screen')), findsOneWidget);
    // Раздел «Команда» открывает таблицу лиги с эмблемами; из неё можно
    // перейти в любой клуб, а экран клуба в режиме игрока только для просмотра.
    await tester.tap(find.byKey(const ValueKey('player-hub-team')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('competition-screen-league:eng_premier')), findsOneWidget);
    final clubRows = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('competition-table-row-'),
    );
    expect(clubRows, findsWidgets);
    await tester.tap(clubRows.first);
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('club-screen-'),
      ),
      findsOneWidget,
    );
    // В режиме игрока у клуба только просмотровые вкладки (6), без тактики,
    // тренировок, финансов, совета и штаба тренера.
    expect(find.byKey(const ValueKey('club-tab-5')), findsOneWidget);
    expect(find.byKey(const ValueKey('club-tab-6')), findsNothing);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.pop();
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-hub-screen')), findsOneWidget);

    // Созданный игрок и режим сохраняются и восстанавливаются.
    final saved = await repository.load(SaveRepository.autosaveSlot);
    expect(saved, isNotNull);
    expect(saved!.mode, CareerMode.player);
    final restored = baseData.cloneForCareer();
    SeasonEngine.applyLoadedState(restored, saved);
    expect(restored.playerById(saved.careerPlayerId!), isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('player live match: 2.5D, joystick + three buttons, no speed/skip controls', (tester) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    int? starterSeed;
    for (var seed = 1; seed <= 80 && starterSeed == null; seed++) {
      final careerData = baseData.cloneForCareer();
      final state = _createPlayerCareer(careerData, seed: seed);
      final fixture = _fixture(careerData, state);
      final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture);
      if (plan.decision == PlayerCoachDecision.starter) starterSeed = seed;
    }
    expect(starterSeed, isNotNull);

    final careerData = baseData.cloneForCareer();
    final state = _createPlayerCareer(careerData, seed: starterSeed!);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final controller = MatchFlowController(
      data: careerData,
      career: state,
      fixture: fixture,
      userPlan: plan,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: LiveMatchScreen(
          data: careerData,
          career: state,
          fixture: fixture,
          controller: controller,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 160));

    expect(find.byType(Pitch3DView), findsOneWidget);
    expect(find.byKey(const ValueKey('pitch-3d-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('transport-skip-match')), findsNothing);
    expect(find.text('0.5×'), findsNothing);
    expect(find.text('2×'), findsNothing);
    expect(find.byKey(const ValueKey('player-control-joystick')), findsOneWidget);
    expect(find.byKey(const ValueKey('player-control-pass')), findsOneWidget);
    expect(find.byKey(const ValueKey('player-control-shoot')), findsOneWidget);
    expect(find.byKey(const ValueKey('player-control-call')), findsNothing);
    expect(find.byKey(const ValueKey('player-match-hud')), findsOneWidget);
    expect(find.text(ArbStrings.ui_285), findsNothing);
    expect(find.byKey(const ValueKey('assistant-banner-open')), findsNothing);
    expect(controller.isPlayerMatch, isTrue);
    expect(controller.manualPlayerOnPitch, isTrue);
    expect(controller.paceScale, closeTo(0.6, 1e-9));
    // Матч игрока идёт в 5/3 раза медленнее реального времени.
    final continuous = controller.session as ContinuousMatchSession;
    final simBefore = continuous.simTimeSeconds;
    for (var i = 0; i < 10; i++) {
      controller.debugTick(100);
    }
    expect(continuous.simTimeSeconds - simBefore, closeTo(0.6, 0.051));

    // Джойстик двигает ввод, отпускание сбрасывает оси.
    final joystick = find.byKey(const ValueKey('player-control-joystick'));
    final rect = tester.getRect(joystick);
    final gesture = await tester.startGesture(rect.center);
    await gesture.moveBy(const Offset(36, 0));
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.manualMoveX, greaterThan(0.1));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.manualMoveX, 0.0);

    // Стик вверх отдаёт отрицательный moveY (ось +Y в контракте — вниз экрана).
    final upGesture = await tester.startGesture(rect.center);
    await upGesture.moveBy(const Offset(0, -36));
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.manualMoveY, lessThan(-0.1));
    await upGesture.up();
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.manualMoveY, 0.0);

    // Пауза доступна и сбрасывает ввод.
    await tester.tap(find.byKey(const ValueKey('player-transport-pause')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.isPaused, isTrue);
    expect(controller.manualMoveX, 0.0);
    await tester.tap(find.byKey(const ValueKey('player-transport-pause')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.isPaused, isFalse);

    // Кнопка паса/удара нажимается без исключений.
    await tester.tap(find.byKey(const ValueKey('player-control-shoot')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.takeException(), isNull);
  });

  testWidgets('player shot: first press aims and slows, second hold charges, release shoots', (tester) async {
    int? starterSeed;
    for (var seed = 1; seed <= 80 && starterSeed == null; seed++) {
      final careerData = baseData.cloneForCareer();
      final state = _createPlayerCareer(careerData, seed: seed);
      final fixture = _fixture(careerData, state);
      final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture);
      if (plan.decision == PlayerCoachDecision.starter) starterSeed = seed;
    }
    expect(starterSeed, isNotNull);
    final careerData = baseData.cloneForCareer();
    final state = _createPlayerCareer(careerData, seed: starterSeed!);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final controller = MatchFlowController(
      data: careerData,
      career: state,
      fixture: fixture,
      userPlan: plan,
    );
    addTearDown(controller.dispose);
    final session = controller.session as ContinuousMatchSession;
    // Открытая игра.
    for (var i = 0; i < 120; i++) {
      final frame = session.renderFrame();
      if (frame.ballInPlay && frame.setPieceType.isEmpty) break;
      session.advance(0.1);
    }
    final pid = state.careerPlayerId!;
    final isHome = session.homeClub.id == state.clubId;
    final teamPlayers = isHome
        ? session.snapshot.homePlayers
        : session.snapshot.awayPlayers;
    final oppPlayers = isHome
        ? session.snapshot.awayPlayers
        : session.snapshot.homePlayers;
    for (final p in teamPlayers) {
      if (p.playerId != pid) session.debugPlacePlayer(p.playerId, 15.0, 60.0);
    }
    for (final p in oppPlayers) {
      session.debugPlacePlayer(
        p.playerId,
        p.slot == 'GK' ? 101.0 : 10.0,
        60.0,
      );
    }
    session.debugPlacePlayer(pid, 94.0, 34.0);
    session.debugGiveBallTo(pid);
    session.advance(0.05);
    expect(controller.manualCanShoot, isTrue);

    final shotsBefore = session.snapshot.homeMetrics.shots +
        session.snapshot.awayMetrics.shots;
    // Первое нажатие: прицел, замедление, удара ещё нет.
    controller.setManualInput(
      const PlayerMatchInput(shoot: true, shootHold: true),
    );
    expect(controller.isAimingShot, isTrue);
    expect(controller.manualShotAim, isNotNull);
    expect(controller.playbackTimeScale, MatchFlowController.manualAimTimeScale);
    expect(controller.manualShotAim!.charging, isFalse);
    // Отпускаем первую кнопку — прицел остаётся.
    controller.setManualInput(const PlayerMatchInput());
    expect(controller.isAimingShot, isTrue);

    // Во время прицела симуляция идёт медленнее, стрелка движется.
    final simBefore = session.simTimeSeconds;
    final aimBefore = controller.manualShotAim!.aim;
    for (var i = 0; i < 5; i++) {
      controller.debugTick(100);
    }
    expect(
      session.simTimeSeconds - simBefore,
      closeTo(5 * 0.1 * 0.6 * MatchFlowController.manualAimTimeScale, 0.03),
    );
    expect(controller.manualShotAim!.aim, isNot(closeTo(aimBefore, 1e-6)));
    expect(
      session.snapshot.homeMetrics.shots + session.snapshot.awayMetrics.shots,
      shotsBefore,
    );

    // Второе нажатие: заряд силы, стрелка замирает.
    final frozenAim = controller.manualShotAim!.aim;
    controller.setManualInput(
      const PlayerMatchInput(shoot: true, shootHold: true),
    );
    expect(controller.isChargingShot, isTrue);
    final powerStart = controller.manualShotAim!.power;
    for (var i = 0; i < 3; i++) {
      controller.debugTick(100);
    }
    expect(controller.manualShotAim!.power, greaterThan(powerStart));
    expect(controller.manualShotAim!.aim, closeTo(frozenAim, 1e-6));

    // Отпускание: удар уходит в симуляцию, замедление снимается.
    controller.setManualInput(const PlayerMatchInput());
    expect(controller.manualShotAim, isNull);
    expect(controller.playbackTimeScale, 1.0);
    controller.debugTick(50);
    expect(
      session.snapshot.homeMetrics.shots + session.snapshot.awayMetrics.shots,
      greaterThan(shotsBefore),
    );
  });

  testWidgets('player controls: buttons larger, separated and inside panel on different sizes', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    int? starterSeed;
    for (var seed = 1; seed <= 80 && starterSeed == null; seed++) {
      final careerData = baseData.cloneForCareer();
      final state = _createPlayerCareer(careerData, seed: seed);
      final fixture = _fixture(careerData, state);
      final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture);
      if (plan.decision == PlayerCoachDecision.starter) starterSeed = seed;
    }
    expect(starterSeed, isNotNull);

    final careerData = baseData.cloneForCareer();
    final state = _createPlayerCareer(careerData, seed: starterSeed!);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final controller = MatchFlowController(
      data: careerData,
      career: state,
      fixture: fixture,
      userPlan: plan,
    );
    addTearDown(controller.dispose);

    for (final size in const [
      Size(640, 300),
      Size(800, 360),
      Size(360, 230),
      Size(320, 210),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SizedBox(
              width: size.width,
              height: size.height,
              child: PlayerMatchControls(controller: controller),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(controller.manualPlayerOnPitch, isTrue);

      final pass = tester.getRect(find.byKey(const ValueKey('player-control-pass')));
      final shoot = tester.getRect(find.byKey(const ValueKey('player-control-shoot')));
      final joystick = tester.getRect(find.byKey(const ValueKey('player-control-joystick')));
      expect(find.byKey(const ValueKey('player-control-call')), findsNothing);
      for (final rect in [pass, shoot]) {
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
        expect(rect.overlaps(joystick), isFalse);
      }
      // Кнопки на дуге вокруг нижнего правого угла: пас правее и выше удара,
      // расстояние между центрами = диаметр + зазор по дуге.
      expect(pass.center.dx, greaterThan(shoot.center.dx + 10.0));
      expect(pass.center.dy, lessThan(shoot.center.dy - 30.0));
      final centerDistance = (pass.center - shoot.center).distance;
      final arcGap = centerDistance - pass.width / 2 - shoot.width / 2;
      expect(arcGap, greaterThanOrEqualTo(9.0));
      final minButton = size.width < 360 ? 60.0 : 66.0;
      expect(pass.width, greaterThan(minButton));
      expect(shoot.width, greaterThan(minButton));
      // Стик увеличен, поднят выше и сдвинут правее.
      expect(size.height - joystick.bottom, greaterThanOrEqualTo(17.0));
      expect(
        joystick.left,
        greaterThanOrEqualTo(size.width < 360 ? 13.0 : 19.0),
      );
      expect(
        joystick.width,
        greaterThan(size.width < 360 ? 150.0 : 170.0),
      );
    }
  });

  testWidgets('player hub play reaches live match even with blocking inbox', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tempDir = Directory.systemTemp.createTempSync('player_hub_play_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final careerData = baseData.cloneForCareer();
    final repository = SaveRepository(directoryOverride: tempDir, data: baseData);
    final state = _createPlayerCareer(careerData, seed: 17);
    final fixture = CareerEngine.nextUserFixture(careerData, state)!;
    state.date = DateTime.parse(fixture.date).subtract(const Duration(days: 1));
    state.addInboxMessage(
      category: 'contract',
      title: 'Тренерское письмо',
      body: 'Не должно блокировать путь игрока к матчу.',
      requiresAction: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: PlayerHubScreen(
          data: careerData,
          baseData: baseData,
          initialCareer: state,
          repository: repository,
          autoAdvanceDelay: Duration.zero,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-hub-play')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player-hub-play')));
    for (var i = 0; i < 120 && find.byType(LiveMatchScreen).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(LiveMatchScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('player bench match watches normally and shows skip-to-entry', (tester) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    int? benchSeed;
    for (var seed = 1; seed <= 80 && benchSeed == null; seed++) {
      final careerData = baseData.cloneForCareer();
      final state = _createPlayerCareer(careerData, seed: seed);
      final fixture = _fixture(careerData, state);
      final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture);
      if (plan.decision == PlayerCoachDecision.bench) benchSeed = seed;
    }
    expect(benchSeed, isNotNull);

    final careerData = baseData.cloneForCareer();
    final state = _createPlayerCareer(careerData, seed: benchSeed!);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture);
    expect(plan.decision, PlayerCoachDecision.bench);
    final controller = MatchFlowController(
      data: careerData,
      career: state,
      fixture: fixture,
      userPlan: plan.plan,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: LiveMatchScreen(
          data: careerData,
          career: state,
          fixture: fixture,
          controller: controller,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.manualPlayerOnBench, isTrue);
    expect(controller.manualPlayerOnPitch, isFalse);
    expect(find.byKey(const ValueKey('player-control-joystick')), findsNothing);
    expect(find.byKey(const ValueKey('player-match-skip-to-entry')), findsOneWidget);
    // Матч не проматывается автоматически до выхода игрока.
    await tester.pump(const Duration(milliseconds: 900));
    expect(controller.manualPlayerOnPitch, isFalse);
    expect(controller.manualPlayerOnBench, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('player hub out-of-squad match is simulated, not live', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tempDir = Directory.systemTemp.createTempSync('player_hub_out_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    int? outSeed;
    for (var seed = 1; seed <= 80 && outSeed == null; seed++) {
      final careerData = baseData.cloneForCareer();
      final state = _createPlayerCareer(careerData, seed: seed);
      final fixture = CareerEngine.nextUserFixture(careerData, state)!;
      final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture);
      if (plan.decision == PlayerCoachDecision.outOfSquad) outSeed = seed;
    }
    expect(outSeed, isNotNull);

    final careerData = baseData.cloneForCareer();
    final repository = SaveRepository(directoryOverride: tempDir, data: baseData);
    final state = _createPlayerCareer(careerData, seed: outSeed!);
    final fixture = CareerEngine.nextUserFixture(careerData, state)!;
    state.date = DateTime.parse(fixture.date).subtract(const Duration(days: 1));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: PlayerHubScreen(
          data: careerData,
          baseData: baseData,
          initialCareer: state,
          repository: repository,
          autoAdvanceDelay: Duration.zero,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('player-hub-play')));
    for (var i = 0;
        i < 200 && find.byKey(const ValueKey('report-score')).evaluate().isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(LiveMatchScreen), findsNothing);
    expect(find.byKey(const ValueKey('report-score')), findsOneWidget);
    expect(state.results.containsKey(fixture.id), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('player out-of-squad live match offers finish and skips to end', (tester) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    int? outSeed;
    for (var seed = 1; seed <= 80 && outSeed == null; seed++) {
      final careerData = baseData.cloneForCareer();
      final state = _createPlayerCareer(careerData, seed: seed);
      final fixture = _fixture(careerData, state);
      final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture);
      if (plan.decision == PlayerCoachDecision.outOfSquad) outSeed = seed;
    }
    expect(outSeed, isNotNull);

    final careerData = baseData.cloneForCareer();
    final state = _createPlayerCareer(careerData, seed: outSeed!);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture);
    expect(plan.decision, PlayerCoachDecision.outOfSquad);
    final controller = MatchFlowController(
      data: careerData,
      career: state,
      fixture: fixture,
      userPlan: plan.plan,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: LiveMatchScreen(
          data: careerData,
          career: state,
          fixture: fixture,
          controller: controller,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.manualPlayerOnPitch, isFalse);
    expect(controller.manualPlayerOnBench, isFalse);
    expect(controller.manualPlayerAppeared, isFalse);
    expect(find.byKey(const ValueKey('player-match-skip-to-entry')), findsNothing);
    expect(find.byKey(const ValueKey('player-match-finish')), findsOneWidget);
    expect(find.text(ArbStrings.playerMatchOutOfSquad), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('player-match-finish')));
    for (var i = 0;
        i < 600 &&
            (controller.phase != MatchPhase.finished || controller.isSkipping);
        i++) {
      await tester.pump(const Duration(milliseconds: 5));
    }
    await tester.pump(const Duration(milliseconds: 5));
    expect(controller.phase, MatchPhase.finished);
    expect(controller.session.report, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('player press dialog: answer -> outcome, skip records, no coach fields change', (tester) async {
    tester.view.physicalSize = const Size(900, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final careerData = baseData.cloneForCareer();
    final state = _createPlayerCareer(careerData);
    final pc = state.playerCareer!;
    final boardBefore = state.boardConfidence;
    final question = PlayerPressQuestionBank.build(
      topic: 'goal',
      clubName: careerData.clubById(state.clubId)!.name,
      playerName: 'Иван',
      opponentName: 'Соперник',
      score: '2:0',
      rating: '7.8',
    );
    final conference = PlayerPressConference(
      fixtureId: 'fx:test',
      date: '2025-08-10',
      opponentClubId: 'club:eng_arsenal',
      questions: [question],
    );
    Future<void> openDialog(PlayerPressConference c) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const ValueKey('open-player-press'),
                  onPressed: () => showPlayerPressConferenceDialog(
                    context,
                    data: careerData,
                    career: state,
                    conference: c,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open-player-press')));
      await tester.pumpAndSettle();
    }

    await openDialog(conference);
    expect(find.byKey(const ValueKey('player-press-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('player-press-question')), findsOneWidget);
    // Системный «Назад» не закрывает интервью до итогов.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-press-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player-press-answer-team')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('player-press-next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-press-outcome')), findsOneWidget);
    expect(find.textContaining(r'${'), findsNothing);
    expect(find.textContaining('Доверие тренера: +3'), findsOneWidget);
    expect(find.textContaining('Болельщики: +1'), findsOneWidget);
    expect(find.textContaining('Медиа: +1'), findsOneWidget);
    expect(find.textContaining('Мораль: +1.0'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player-press-finish')));
    await tester.pumpAndSettle();

    expect(pc.coachTrust, greaterThan(50));
    expect(state.boardConfidence, boardBefore);
    expect(state.pressMemory.promises, isEmpty);
    expect(state.jobOffers, isEmpty);
    expect(pc.pressHistory, hasLength(1));
    expect(pc.pressHistory.first.skipped, isFalse);
    expect(
      state.newsFeed.where((a) => a.storyId == 'player-press:fx:test'),
      hasLength(1),
    );

    // Пропуск второго интервью фиксируется и не создаёт новость.
    final newsCount = state.newsFeed.length;
    final conference2 = PlayerPressConference(
      fixtureId: 'fx:test2',
      date: '2025-08-17',
      opponentClubId: 'club:eng_arsenal',
      questions: [question],
    );
    await openDialog(conference2);
    await tester.tap(find.byKey(const ValueKey('player-press-skip')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-press-outcome')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player-press-finish')));
    await tester.pumpAndSettle();
    expect(state.newsFeed.length, newsCount);
    expect(
      pc.pressHistory.where((r) => r.fixtureId == 'fx:test2').single.skipped,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('player press dialog: follow-up uses next label and clamped back', (tester) async {
    tester.view.physicalSize = const Size(900, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final careerData = baseData.cloneForCareer();
    final state = _createPlayerCareer(careerData);
    final pc = state.playerCareer!;
    final question = PlayerPressQuestionBank.build(
      topic: 'goal',
      clubName: careerData.clubById(state.clubId)!.name,
      playerName: 'Иван',
      opponentName: 'Соперник',
      score: '2:0',
      rating: '7.8',
    );
    final conference = PlayerPressConference(
      fixtureId: 'fx:next',
      date: '2025-08-10',
      opponentClubId: 'club:eng_arsenal',
      questions: [question],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                key: const ValueKey('open-player-press-next'),
                onPressed: () => showPlayerPressConferenceDialog(
                  context,
                  data: careerData,
                  career: state,
                  conference: conference,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open-player-press-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('player-press-answer-individual')));
    await tester.pumpAndSettle();
    expect(find.text(ArbStrings.onboardingNext), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player-press-next')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Не слишком ли это громкие слова'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player-press-answer-clarify')));
    await tester.pumpAndSettle();
    expect(find.text(ArbStrings.playerPressFinish), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player-press-next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-press-outcome')), findsOneWidget);
    expect(find.textContaining(r'${'), findsNothing);
    expect(pc.pressHistory, hasLength(1));
    await tester.tap(find.byKey(const ValueKey('player-press-finish')));
    await tester.pumpAndSettle();
    expect(pc.pressHistory, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('player live match: no tactics, subs or assistant at half and full time', (tester) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    int? starterSeed;
    for (var seed = 1; seed <= 80 && starterSeed == null; seed++) {
      final careerData = baseData.cloneForCareer();
      final state = _createPlayerCareer(careerData, seed: seed);
      final fixture = _fixture(careerData, state);
      final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture);
      if (plan.decision == PlayerCoachDecision.starter) starterSeed = seed;
    }
    expect(starterSeed, isNotNull);

    final careerData = baseData.cloneForCareer();
    final state = _createPlayerCareer(careerData, seed: starterSeed!);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final controller = MatchFlowController(
      data: careerData,
      career: state,
      fixture: fixture,
      userPlan: plan,
    );
    addTearDown(controller.dispose);
    final continuous = controller.session as ContinuousMatchSession;
    continuous.advance(
      continuous.firstHalfEndSimulation - continuous.simTimeSeconds - 0.2,
    );
    var guard = 0;
    while (continuous.phase != MatchPhase.halfTime && guard++ < 600) {
      // Автопауза на важном событии (гол, карточка, травма, стандарт) могла
      // сработать в добавленное время — снимаем её, как и во втором тайме.
      if (controller.isPaused && !controller.isWaitingForUser) {
        controller.resume();
      }
      controller.debugTick(16);
    }
    expect(continuous.phase, MatchPhase.halfTime);
    expect(controller.isWaitingForUser, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: LiveMatchScreen(
          data: careerData,
          career: state,
          fixture: fixture,
          controller: controller,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.byKey(const ValueKey('start-second-half')), findsOneWidget);
    expect(find.byKey(const ValueKey('halftime-manual-review')), findsNothing);
    expect(find.text(ArbStrings.ui_280), findsNothing);
    expect(find.text(ArbStrings.ui_281), findsNothing);
    expect(find.byKey(const ValueKey('halftime-apply-0')), findsNothing);
    expect(find.text(ArbStrings.ui_285), findsNothing);

    await tester.tap(find.byKey(const ValueKey('start-second-half')));
    await tester.pump(const Duration(milliseconds: 160));
    continuous.advance(
      continuous.matchEndSimulation - continuous.simTimeSeconds - 0.2,
    );
    guard = 0;
    // Запас по тикам: в компенсированное время может идти стандарт/празднование,
    // и матч завершается только после их окончания.
    while (continuous.phase != MatchPhase.finished && guard++ < 3000) {
      if (controller.isPaused && !controller.isWaitingForUser) {
        controller.resume();
      }
      controller.debugTick(16);
    }
    expect(continuous.phase, MatchPhase.finished);
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.byKey(const ValueKey('save-plan-toggle')), findsNothing);
    expect(find.text(ArbStrings.ui_280), findsNothing);
    expect(find.text(ArbStrings.ui_281), findsNothing);
    expect(find.byKey(const ValueKey('live-continue')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
