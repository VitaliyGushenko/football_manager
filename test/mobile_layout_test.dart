import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/controllers/career_controller.dart';
import 'package:footballmanager/features/advisor/advisor_screen.dart';
import 'package:footballmanager/features/board/board_screen.dart';
import 'package:footballmanager/features/coach/coach_profile_screen.dart';
import 'package:footballmanager/features/cup/cup_screen.dart';
import 'package:footballmanager/features/europe/european_screen.dart';
import 'package:footballmanager/features/finance/finance_screen.dart';
import 'package:footballmanager/features/help/help_screen.dart';
import 'package:footballmanager/features/hub/hub_screen.dart';
import 'package:footballmanager/features/match/live_match_screen.dart';
import 'package:footballmanager/features/match/match_report_dialog.dart';
import 'package:footballmanager/features/match/team_talk_dialog.dart';
import 'package:footballmanager/features/news/news_screen.dart';
import 'package:footballmanager/features/onboarding/onboarding_screen.dart';
import 'package:footballmanager/features/pre_match/pre_match_analysis_screen.dart';
import 'package:footballmanager/features/press/press_dialog.dart';
import 'package:footballmanager/features/saves/save_slots_screen.dart';
import 'package:footballmanager/features/settings/settings_screen.dart';
import 'package:footballmanager/features/squad/player_actions_dialog.dart';
import 'package:footballmanager/features/squad/squad_screen.dart';
import 'package:footballmanager/features/start/coach_profile.dart';
import 'package:footballmanager/features/start/main_menu_screen.dart';
import 'package:footballmanager/features/start/new_game_screen.dart';
import 'package:footballmanager/features/start/start_screen.dart';
import 'package:footballmanager/features/tactics/tactical_board.dart';
import 'package:footballmanager/features/tactics/tactics_screen.dart';
import 'package:footballmanager/features/training/training_screen.dart';
import 'package:footballmanager/features/transfers/transfer_offer_dialog.dart';
import 'package:footballmanager/features/transfers/transfers_screen.dart';
import 'package:footballmanager/features/trophy/trophy_room_screen.dart';
import 'package:footballmanager/features/world/club_screen.dart';
import 'package:footballmanager/features/world/competition_screen.dart';
import 'package:footballmanager/features/world/match_centre_dialog.dart';
import 'package:footballmanager/features/world/player_screen.dart';
import 'package:footballmanager/features/world/world_screen.dart';
import 'package:footballmanager/l10n/arb_consts.dart';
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
const _premierId = 'league:eng_premier';

CareerState _newCareer(GameData data) {
  final state = CareerState.create(
    data: data,
    clubId: _arsenalId,
    coachName: 'Тестовый тренер',
    coachNationality: 'Россия',
    coachAge: 40,
    careerSeed: 23,
  );
  for (final message in state.inbox) {
    message.isRead = true;
  }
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

Fixture _nextFixture(GameData data, CareerState state) {
  final today = isoDate(state.date);
  final fixtures = data
      .fixturesOfClub(state.clubId)
      .where((f) => !state.results.containsKey(f.id) && f.date.compareTo(today) >= 0)
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  return fixtures.first;
}

Future<void> _pumpPhone(
  WidgetTester tester,
  Widget screen, {
  Size logicalSize = const Size(390, 844),
  double textScale = 1.2,
}) async {
  tester.view.physicalSize = logicalSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final previousOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    // ignore: avoid_print
    print('LAYOUT ERROR:\n${details.toString()}');
    previousOnError?.call(details);
  };
  addTearDown(() => FlutterError.onError = previousOnError);
  await tester.pumpWidget(MaterialApp(
    key: UniqueKey(),
    theme: buildAppTheme(),
    builder: (context, child) {
      final media = MediaQuery.of(context);
      return MediaQuery(
        data: media.copyWith(textScaler: TextScaler.linear(textScale)),
        child: child ?? const SizedBox.shrink(),
      );
    },
    home: screen,
  ));
  await tester.pumpAndSettle();
}

void _expectNoOverflow(WidgetTester tester, String name) {
  final error = tester.takeException();
  expect(error, isNull, reason: '$name: $error');
}

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  testWidgets('телефон: вкладки клуба без переполнений', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(tester, ClubScreen(data: data, career: career, clubId: _arsenalId));
    _expectNoOverflow(tester, 'club tab 0');
    for (var index = 1; index < 11; index++) {
      final tab = find.byKey(ValueKey('club-tab-$index'));
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'club tab $index');
    }
  });

  testWidgets('телефон: тактика — поле крупное, вкладки без переполнений', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(tester, TacticsScreen(data: data, career: career));
    _expectNoOverflow(tester, 'tactics pitch');
    final pitch = tester.getRect(find.byType(TacticalBoardPitch));
    expect(pitch.width, greaterThan(220));
    expect(pitch.height, greaterThan(340));
    for (final tab in [-1, 0, 1, 2, 3]) {
      final nav = find.byKey(ValueKey('tactics-mobile-tab-$tab'));
      await tester.tap(nav);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'tactics mobile tab $tab');
    }
  });

  testWidgets('телефон: состав — список на весь экран и карточка игрока', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final club = data.clubById(_arsenalId)!;
    await _pumpPhone(
      tester,
      Scaffold(
        body: SafeArea(
          child: SquadScreen(
            data: data,
            career: career,
            club: club,
            coach: const CoachProfileStub(),
            embedded: true,
            onCareerChanged: () async {},
          ),
        ),
      ),
    );
    _expectNoOverflow(tester, 'squad list');
    final roster = data.playersOfClub(club.id).toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    await tester.tap(find.text(roster.first.shortName).first);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'squad detail');
    expect(find.byKey(const ValueKey('squad-phone-back')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('squad-phone-back')));
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'squad back');
  });

  testWidgets('телефон: остальные экраны без переполнений', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final fixture = _nextFixture(data, career);
    final player = data.playersOfClub(_arsenalId).first;

    await _pumpPhone(tester, WorldScreen(data: data, career: career));
    _expectNoOverflow(tester, 'world');

    await _pumpPhone(
      tester,
      CompetitionScreen(data: data, career: career, competitionId: _premierId),
    );
    _expectNoOverflow(tester, 'competition');

    await _pumpPhone(
      tester,
      PlayerScreen(data: data, career: career, playerId: player.id),
    );
    _expectNoOverflow(tester, 'player');

    await _pumpPhone(tester, TransfersScreen(data: data, career: career, onChanged: () async {}));
    _expectNoOverflow(tester, 'transfers');

    Widget embedded(Widget child) => Scaffold(body: SafeArea(child: Padding(padding: const EdgeInsets.all(8), child: child)));

    await _pumpPhone(tester, embedded(TrainingScreen(data: data, career: career, embedded: true)));
    _expectNoOverflow(tester, 'training');
    for (final label in [ArbStrings.ui_669, ArbStrings.ui_670, ArbStrings.ui_35]) {
      final chip = find.widgetWithText(ChoiceChip, label).first;
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'training tab $label');
    }

    await _pumpPhone(tester, embedded(FinanceScreen(data: data, career: career, embedded: true)));
    _expectNoOverflow(tester, 'finance');

    await _pumpPhone(tester, embedded(BoardScreen(data: data, career: career, embedded: true)));
    _expectNoOverflow(tester, 'board');

    await _pumpPhone(tester, embedded(AdvisorScreen(data: data, career: career, embedded: true)));
    _expectNoOverflow(tester, 'advisor');

    await _pumpPhone(tester, TrophyRoomScreen(data: data, career: career));
    _expectNoOverflow(tester, 'trophy');

    await _pumpPhone(tester, CoachProfileScreen(data: data, career: career));
    _expectNoOverflow(tester, 'coach profile');

    await _pumpPhone(tester, EuropeanScreen(data: data, career: career));
    _expectNoOverflow(tester, 'european');

    await _pumpPhone(tester, CupScreen(data: data, career: career));
    _expectNoOverflow(tester, 'cup');

    await _pumpPhone(tester, PreMatchAnalysisScreen(data: data, career: career, fixture: fixture));
    _expectNoOverflow(tester, 'pre-match');
    for (final index in [1, 2, 0]) {
      await tester.tap(find.byKey(ValueKey('prematch-tab-$index')));
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'pre-match tab $index');
    }
    final applyButton = find.byWidgetPredicate(
      (widget) => widget.key is ValueKey<String> && (widget.key! as ValueKey<String>).value.startsWith('apply-'),
    );
    if (applyButton.evaluate().isNotEmpty) {
      await tester.ensureVisible(applyButton.first);
      await tester.pumpAndSettle();
      await tester.tap(applyButton.first);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'pre-match plan changed');
      expect(find.byKey(const ValueKey('reset-prematch-plan')), findsOneWidget);
    }

    await _pumpPhone(tester, EuropeanScreen(data: data, career: career));
    final bracketToggle = find.text(ArbStrings.ui_174);
    if (bracketToggle.evaluate().isNotEmpty) {
      await tester.ensureVisible(bracketToggle.first);
      await tester.pumpAndSettle();
      await tester.tap(bracketToggle.first);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'european bracket');
    }
  });

  testWidgets('телефон: живой матч без переполнений', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final fixture = _nextFixture(data, career);
    await _pumpPhone(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () {
                showLiveMatchScreen(context, data: data, career: career, fixture: fixture);
              },
              child: const Text('open-live'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open-live'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    _expectNoOverflow(tester, 'live match');
    await tester.tap(find.text('Пропустить матч'));
    await tester.pump();
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'live match fulltime');
    await tester.tap(find.byKey(const ValueKey('live-continue')));
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'live match exit');
  });

  testWidgets('узкий телефон 360x640: тактика и состав без переполнений', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(
      tester,
      TacticsScreen(data: data, career: career),
      logicalSize: const Size(360, 640),
    );
    _expectNoOverflow(tester, 'tactics 360x640');
    final pitch = tester.getRect(find.byType(TacticalBoardPitch));
    expect(pitch.width, greaterThan(170));
    expect(pitch.height, greaterThan(260));
    for (final tab in [0, 1, 2, 3, -1]) {
      await tester.tap(find.byKey(ValueKey('tactics-mobile-tab-$tab')));
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'tactics 360x640 tab $tab');
    }
  });

  testWidgets('телефон: выбор игрока из списка тактики и карточка игрока', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(tester, TacticsScreen(data: data, career: career));
    await tester.tap(find.byKey(const ValueKey('board-node-0')));
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'player instructions dialog');
    expect(find.byKey(const ValueKey('done-player-edits')), findsOneWidget);
    await tester.tap(find.text(ArbStrings.cancel).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tactics-mobile-tab-0')));
    await tester.pumpAndSettle();
    final player = find.byWidgetPredicate(
      (widget) => widget.key is ValueKey<String> && (widget.key! as ValueKey<String>).value.startsWith('squad-player-'),
    );
    expect(player, findsWidgets);
    await tester.tap(player.first);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'tactics pick player');
    final pitch = tester.getRect(find.byType(TacticalBoardPitch));
    expect(pitch.width, greaterThan(220));
  });

  testWidgets('телефон: трансферы — список, карточка игрока и все вкладки', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(tester, TransfersScreen(data: data, career: career, onChanged: () async {}));
    _expectNoOverflow(tester, 'transfers market');
    final row = find.byWidgetPredicate(
      (widget) => widget.key is ValueKey<String> && (widget.key! as ValueKey<String>).value.startsWith('market-row-'),
    );
    expect(row, findsWidgets);
    await tester.tap(row.first);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'transfers market detail');
    expect(find.byKey(const ValueKey('transfer-phone-back')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('transfer-phone-back')));
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'transfers market back');
    for (final label in [
      ArbStrings.ui_34,
      ArbStrings.ui_687,
      ArbStrings.ui_688,
      ArbStrings.ui_689,
      ArbStrings.ui_30,
    ]) {
      final chip = find.widgetWithText(ChoiceChip, label).first;
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'transfers tab $label');
    }
  });

  testWidgets('телефон: вкладки турнира и чужой клуб без переполнений', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(
      tester,
      CompetitionScreen(data: data, career: career, competitionId: _premierId),
    );
    for (var index = 0; index < 4; index++) {
      final tab = find.byKey(ValueKey('competition-tab-$index'));
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'competition tab $index');
    }
    final otherClubId = data.clubs.firstWhere((club) => club.id != _arsenalId).id;
    await _pumpPhone(
      tester,
      ClubScreen(data: data, career: career, clubId: otherClubId),
      logicalSize: const Size(360, 640),
    );
    _expectNoOverflow(tester, 'other club tab 0');
    for (var index = 1; index < 6; index++) {
      final tab = find.byKey(ValueKey('club-tab-$index'));
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'other club tab $index');
    }
  });

  testWidgets('телефон: живой матч — вкладки, тактика на матч и замены', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final fixture = _nextFixture(data, career);
    await _pumpPhone(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () {
                showLiveMatchScreen(context, data: data, career: career, fixture: fixture);
              },
              child: const Text('open-live'),
            ),
          ),
        ),
      ),
      textScale: 1.25,
    );
    await tester.tap(find.text('open-live'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    _expectNoOverflow(tester, 'live match');
    for (final key in [
      'open-analysis-button',
      'open-squad-button',
      'open-assistant-button',
      'open-feed-button',
    ]) {
      final button = find.byKey(ValueKey(key));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 120));
      _expectNoOverflow(tester, 'live panel $key');
      await tester.tap(find.byKey(const ValueKey('match-panel-close')));
      await tester.pumpAndSettle();
    }
    final tacticsButton = find.byKey(const ValueKey('open-tactics-button'));
    await tester.ensureVisible(tacticsButton);
    await tester.pumpAndSettle();
    await tester.tap(tacticsButton);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'in-match tactics dialog');
    final dialogPitch = tester.getRect(find.byType(TacticalBoardPitch));
    expect(dialogPitch.width, greaterThan(250));
    expect(dialogPitch.height, greaterThan(360));
    await tester.tap(find.byKey(const ValueKey('inmatch-mobile-tab-1')));
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'in-match settings tab');
    await tester.tap(find.text(ArbStrings.cancel).last);
    await tester.pump(const Duration(milliseconds: 250));
    _expectNoOverflow(tester, 'in-match tactics closed');
    final subsButton = find.byKey(const ValueKey('open-subs-button'));
    await tester.ensureVisible(subsButton);
    await tester.pumpAndSettle();
    await tester.tap(subsButton);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'in-match substitutions dialog');
    await tester.tap(find.text(ArbStrings.cancel).last);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byKey(const ValueKey('transport-skip-match')));
    await tester.pump();
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'live match fulltime');
    final replay = find.byKey(const ValueKey('fulltime-replay'));
    await tester.ensureVisible(replay);
    await tester.pumpAndSettle();
    await tester.tap(replay);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'match replay');
    await tester.tap(find.byKey(const ValueKey('replay-back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('live-continue')));
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'live match exit');
  });

  testWidgets('телефон: настройки, помощь, сохранения, новости, онбординг и хаб', (tester) async {
    final data = base.cloneForCareer();
    final tempDir = Directory.systemTemp.createTempSync('coach_career_mobile_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);

    await _pumpPhone(tester, const SettingsScreen(datasetVersion: 'test', season: '2025/26'));
    _expectNoOverflow(tester, 'settings');

    await _pumpPhone(tester, const HelpScreen());
    _expectNoOverflow(tester, 'help');

    await _pumpPhone(tester, SaveSlotsScreen(repository: repository));
    _expectNoOverflow(tester, 'save slots');

    await _pumpPhone(tester, const OnboardingScreen());
    for (var page = 0; page < 4; page++) {
      _expectNoOverflow(tester, 'onboarding page $page');
      await tester.drag(find.byType(PageView), const Offset(-380, 0));
      await tester.pumpAndSettle();
    }
    _expectNoOverflow(tester, 'onboarding last page');

    final hubData = base.cloneForCareer();
    await _pumpPhone(
      tester,
      HubScreen(
        data: hubData,
        baseData: base,
        initialCareer: _newCareer(hubData),
        repository: SaveRepository(directoryOverride: tempDir, data: hubData),
        autoAdvanceDelay: const Duration(hours: 1),
      ),
    );
    _expectNoOverflow(tester, 'hub');
    await tester.tap(find.byTooltip(ArbStrings.ui_229).first);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'hub inbox dialog');

    final newsData = base.cloneForCareer();
    final newsRepository = SaveRepository(directoryOverride: tempDir, data: newsData);
    final controller = CareerController(
      data: newsData,
      initialState: _newCareer(newsData),
      repository: newsRepository,
    );
    addTearDown(controller.dispose);
    await _pumpPhone(tester, NewsScreen(controller: controller));
    _expectNoOverflow(tester, 'news');
    final firstHeadline = controller.state.newsFeed.first.headline;
    final headline = find.text(firstHeadline);
    if (headline.evaluate().isNotEmpty) {
      await tester.ensureVisible(headline.first);
      await tester.pumpAndSettle();
      await tester.tap(headline.first);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'news article');
    }
  });

  testWidgets('телефон: диалоги прессы, установки, отчёта, матч-центра, игрока и трансферов', (tester) async {
    Future<void> open(WidgetTester tester, void Function(BuildContext) opener, String name) async {
      await _pumpPhone(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                key: const ValueKey('open-dialog'),
                onPressed: () => opener(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open-dialog')));
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, name);
    }

    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final fixture = _nextFixture(data, career);
    final player = data.playersOfClub(_arsenalId).first;
    final otherClub = data.clubs.firstWhere((club) => club.id != _arsenalId && club.id != fixture.awayClubId);
    final target = data.playersOfClub(otherClub.id).first;
    final report = MatchEngine.simulate(data: data, state: career, fixture: fixture, detailed: true);
    career.results[fixture.id] = CareerEngine.recordResult(data, career, fixture, 1, 0);

    await open(
      tester,
      (context) => showPressConferenceDialog(
        context,
        career: career,
        conference: PressConference.beforeMatch(data, career, fixture),
      ),
      'press dialog',
    );

    await open(
      tester,
      (context) => showTeamTalkDialog(
        context,
        talk: TeamTalkEngine.preMatch(data, career, fixture),
        onOptionSelected: (optionId) =>
            TeamTalkEngine.applyPreMatchDetailed(data, career, fixture, optionId),
      ),
      'team talk dialog',
    );
    final talkOption = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('team-talk-'),
    );
    if (talkOption.evaluate().isNotEmpty) {
      await tester.tap(talkOption.first);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'team talk reaction');
    }

    await open(
      tester,
      (context) => showMatchReportDialog(
        context,
        data: data,
        report: report,
        userClubId: career.clubId,
      ),
      'match report dialog',
    );
    if (find.byKey(const ValueKey('report-tab-review')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('report-tab-review')));
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'match report review tab');
    }

    await open(
      tester,
      (context) => showMatchCentreDialog(
        context,
        data: data,
        career: career,
        fixtureId: fixture.id,
      ),
      'match centre dialog',
    );

    await open(
      tester,
      (context) => showPlayerActionsDialog(
        context,
        data: data,
        career: career,
        playerId: player.id,
      ),
      'player actions dialog',
    );

    await open(
      tester,
      (context) => showBuyPlayerDialog(
        context,
        data: data,
        career: career,
        playerId: target.id,
        onChanged: () async {},
      ),
      'buy player dialog',
    );

    await open(
      tester,
      (context) => showLoanPlayerDialog(
        context,
        data: data,
        career: career,
        playerId: target.id,
        onChanged: () async {},
      ),
      'loan player dialog',
    );

    await open(
      tester,
      (context) => showSwapPlayerDialog(
        context,
        data: data,
        career: career,
        targetPlayerId: target.id,
        onChanged: () async {},
      ),
      'swap player dialog',
    );
  });

  testWidgets('узкий телефон 360x640: клуб, тактика и вкладки без переполнений', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(
      tester,
      ClubScreen(data: data, career: career, clubId: _arsenalId),
      logicalSize: const Size(360, 640),
      textScale: 1.1,
    );
    _expectNoOverflow(tester, 'club 360x640');
    for (final index in [1, 0, 2, 5]) {
      final tab = find.byKey(ValueKey('club-tab-$index'));
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'club 360x640 tab $index');
    }
  });

  testWidgets('узкий телефон 360x640: меню, новая игра, старт и хаб', (tester) async {
    final tempDir = Directory.systemTemp.createTempSync('coach_career_mobile_menu_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final data = base.cloneForCareer();
    final repository = SaveRepository(directoryOverride: tempDir, data: data);

    await _pumpPhone(
      tester,
      MainMenuScreen(data: data, repository: repository),
      logicalSize: const Size(360, 640),
      textScale: 1.1,
    );
    _expectNoOverflow(tester, 'main menu 360x640');

    await _pumpPhone(
      tester,
      NewGameScreen(data: data, repository: repository),
      logicalSize: const Size(360, 640),
      textScale: 1.1,
    );
    _expectNoOverflow(tester, 'new game 360x640');

    await _pumpPhone(
      tester,
      StartScreen(data: data, repository: repository),
      logicalSize: const Size(360, 640),
      textScale: 1.1,
    );
    _expectNoOverflow(tester, 'start 360x640');

    final hubData = base.cloneForCareer();
    await _pumpPhone(
      tester,
      HubScreen(
        data: hubData,
        baseData: base,
        initialCareer: _newCareer(hubData),
        repository: SaveRepository(directoryOverride: tempDir, data: hubData),
        autoAdvanceDelay: const Duration(hours: 1),
      ),
      logicalSize: const Size(360, 640),
      textScale: 1.1,
    );
    _expectNoOverflow(tester, 'hub 360x640');
  });

  testWidgets('телефон с крупным шрифтом 1.3: тактика и ключевые вкладки клуба', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(tester, TacticsScreen(data: data, career: career), textScale: 1.3);
    _expectNoOverflow(tester, 'tactics large font');
    for (final tab in [0, 1, 2, 3, -1]) {
      await tester.tap(find.byKey(ValueKey('tactics-mobile-tab-$tab')));
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'tactics large font tab $tab');
    }
    await _pumpPhone(
      tester,
      ClubScreen(data: data, career: career, clubId: _arsenalId),
      textScale: 1.3,
    );
    _expectNoOverflow(tester, 'club large font');
    for (final index in [1, 0, 5, 7]) {
      final tab = find.byKey(ValueKey('club-tab-$index'));
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'club large font tab $index');
    }
  });

  testWidgets('телефон: список тактики прокручивается, а drag-and-drop не мешает скроллу', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(tester, TacticsScreen(data: data, career: career));
    await tester.tap(find.byKey(const ValueKey('tactics-mobile-tab-0')));
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'tactics squad list');
    expect(find.byWidgetPredicate((w) => w is LongPressDraggable<String>), findsWidgets);
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    expect(vertical, findsWidgets);
    final scrollable = tester.state<ScrollableState>(vertical.first);
    final row = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> && (widget.key! as ValueKey<String>).value.startsWith('squad-player-'),
    );
    expect(row, findsWidgets);
    await tester.drag(row.first, const Offset(0, -260));
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, greaterThan(0));
    _expectNoOverflow(tester, 'tactics squad scrolled');
  });

  testWidgets('ландшафтный телефон 784x384: хаб — новости видны, пресса и симуляция матча по кнопкам', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final tempDir = Directory.systemTemp.createTempSync('coach_career_hub_landscape_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    await _pumpPhone(
      tester,
      HubScreen(
        data: data,
        baseData: base,
        initialCareer: career,
        repository: SaveRepository(directoryOverride: tempDir, data: data),
        autoAdvanceDelay: const Duration(hours: 1),
      ),
      logicalSize: const Size(784, 384),
      textScale: 1.0,
    );
    _expectNoOverflow(tester, 'hub landscape with news');
    final mainArticle = NewsEngine.frontPageArticle(career.newsFeed);
    expect(mainArticle, isNotNull);
    final headline = find.text(mainArticle!.headline);
    expect(headline, findsWidgets);
    expect(tester.getRect(headline.first).bottom, lessThanOrEqualTo(352));
    // Далеко до матча (01.07 vs 16.08) кнопок прессы и симуляции нет.
    expect(find.byKey(const ValueKey('hub-press-conference')), findsNothing);
    expect(find.byKey(const ValueKey('hub-simulate-match')), findsNothing);

    // Перед самым матчем (день матча) появляются иконки в одну строку с «К матчу».
    CareerEngine.advanceToKickoff(data, career);
    await _pumpPhone(
      tester,
      HubScreen(
        data: data,
        baseData: base,
        initialCareer: career,
        repository: SaveRepository(directoryOverride: tempDir, data: data),
        autoAdvanceDelay: const Duration(hours: 1),
      ),
      logicalSize: const Size(784, 384),
      textScale: 1.0,
    );
    _expectNoOverflow(tester, 'hub landscape near match');
    final primary = find.byKey(const ValueKey('go-match'));
    final pressIcon = find.byKey(const ValueKey('hub-press-conference'));
    final simIcon = find.byKey(const ValueKey('hub-simulate-match'));
    expect(primary, findsOneWidget);
    expect(pressIcon, findsOneWidget);
    expect(simIcon, findsOneWidget);
    final primaryRect = tester.getRect(primary);
    final pressRect = tester.getRect(pressIcon);
    final simRect = tester.getRect(simIcon);
    expect((primaryRect.center.dy - pressRect.center.dy).abs(), lessThan(4));
    expect((primaryRect.center.dy - simRect.center.dy).abs(), lessThan(4));
    // Кнопка прессы подписана, симуляция — иконка с поясняющей подсказкой.
    expect(find.text(ArbStrings.hubPressPreButton), findsOneWidget);
    expect(find.text(ArbStrings.hubSimulateMatch), findsNothing);
    expect(find.byTooltip(ArbStrings.hubSimulateHint), findsOneWidget);
    // Строка шагов матчевого дня видна в карточке следующего матча.
    for (final id in ['press', 'talk', 'prep', 'match', 'review', 'post_press']) {
      expect(find.byKey(ValueKey('match-step-$id')), findsOneWidget);
    }

    // Пресс-конференция перед матчем — только по иконке-кнопке.
    await tester.tap(pressIcon);
    await tester.pumpAndSettle();
    expect(find.textContaining('Пресс-конференция перед матчем'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('press-skip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('press-close')));
    await tester.pumpAndSettle();
    expect(career.pressHistory.any((record) => record.preMatch), isTrue);
    expect(find.byKey(const ValueKey('hub-press-conference')), findsNothing);

    // Симуляция ближайшего матча: результат применяется, отчёт показывается,
    // а послематчевая пресс-конференция сама не открывается.
    final fixture = _nextFixture(data, career);
    await tester.tap(simIcon);
    await tester.pumpAndSettle();
    expect(career.results.containsKey(fixture.id), isTrue);
    expect(isoDate(career.date), fixture.date);
    _expectNoOverflow(tester, 'hub simulate report');
    expect(find.textContaining('Послематчевая пресс-конференция'), findsNothing);
    await tester.tap(find.text('Продолжить').last);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'hub after simulation');
    expect(find.textContaining('Послематчевая пресс-конференция'), findsNothing);

    // После матча пресс-конференция тоже открывается подписанной кнопкой,
    // а ожидание прессы после матча показано отдельно от шагов следующего матча.
    expect(find.byKey(const ValueKey('hub-press-conference')), findsOneWidget);
    expect(find.byKey(const ValueKey('hub-simulate-match')), findsNothing);
    expect(find.text(ArbStrings.hubPressPostButton), findsOneWidget);
    expect(find.byKey(const ValueKey('hub-post-press-pending')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('hub-press-conference')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Послематчевая пресс-конференция'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('press-skip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('press-close')));
    await tester.pumpAndSettle();
    expect(
      career.pressHistory.any((record) => !record.preMatch && record.fixtureId == fixture.id),
      isTrue,
    );
  });

  testWidgets('ландшафтный телефон 784x384: клуб, крупное горизонтальное поле, состав и трансферы', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(
      tester,
      ClubScreen(data: data, career: career, clubId: _arsenalId),
      logicalSize: const Size(784, 384),
      textScale: 1.0,
    );
    _expectNoOverflow(tester, 'club landscape 784');

    var tab = find.byKey(const ValueKey('club-tab-1'));
    await tester.ensureVisible(tab);
    await tester.pumpAndSettle();
    await tester.tap(tab);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'tactics landscape 784');
    final pitch = tester.getRect(find.byType(TacticalBoardPitch));
    expect(pitch.width, greaterThan(280));
    expect(pitch.height, greaterThan(170));
    expect(pitch.width, greaterThan(pitch.height));
    for (final label in [ArbStrings.ui_625, ArbStrings.ui_624, ArbStrings.ui_623, ArbStrings.ui_284]) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'tactics landscape tab $label');
    }

    tab = find.byKey(const ValueKey('club-tab-0'));
    await tester.ensureVisible(tab);
    await tester.pumpAndSettle();
    await tester.tap(tab);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'squad landscape 784');
    final roster = data.playersOfClub(_arsenalId).toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    await tester.tap(find.text(roster.first.shortName).first);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'squad detail landscape 784');
    expect(find.byKey(const ValueKey('squad-phone-back')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('squad-phone-back')));
    await tester.pumpAndSettle();

    tab = find.byKey(const ValueKey('club-tab-5'));
    await tester.ensureVisible(tab);
    await tester.pumpAndSettle();
    await tester.tap(tab);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'transfers landscape 784');
    final marketRow = find.byWidgetPredicate(
      (widget) => widget.key is ValueKey<String> && (widget.key! as ValueKey<String>).value.startsWith('market-row-'),
    );
    expect(marketRow, findsWidgets);
    expect(tester.getRect(marketRow.first).width, greaterThan(500));
    await tester.tap(marketRow.first);
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'transfers detail landscape 784');
    expect(find.byKey(const ValueKey('transfer-phone-back')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('transfer-phone-back')));
    await tester.pumpAndSettle();

    for (final index in [6, 7, 8, 9, 10]) {
      tab = find.byKey(ValueKey('club-tab-$index'));
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'club landscape 784 tab $index');
    }
  });

  testWidgets('ландшафтный телефон 784x384: живой матч, тактика на матч и замены', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final fixture = _nextFixture(data, career);
    await _pumpPhone(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () {
                showLiveMatchScreen(context, data: data, career: career, fixture: fixture);
              },
              child: const Text('open-live'),
            ),
          ),
        ),
      ),
      logicalSize: const Size(784, 384),
      textScale: 1.0,
    );
    await tester.tap(find.text('open-live'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    _expectNoOverflow(tester, 'live landscape 784');

    await tester.tap(find.byKey(const ValueKey('open-tactics-button')));
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'in-match tactics landscape 784');
    final dialogPitch = tester.getRect(find.byType(TacticalBoardPitch));
    expect(dialogPitch.width, greaterThan(280));
    expect(dialogPitch.height, greaterThan(180));
    await tester.tap(find.text(ArbStrings.cancel).last);
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.byKey(const ValueKey('open-subs-button')));
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'in-match substitutions landscape 784');
    await tester.tap(find.text(ArbStrings.cancel).last);
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.byKey(const ValueKey('transport-skip-match')));
    await tester.pump();
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'live landscape fulltime');
    await tester.tap(find.byKey(const ValueKey('live-continue')));
    await tester.pumpAndSettle();
    _expectNoOverflow(tester, 'live landscape exit');
  });

  testWidgets('ландшафтный телефон 784x384: остальные экраны без переполнений', (tester) async {
    const landscape = Size(784, 384);
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final fixture = _nextFixture(data, career);
    final player = data.playersOfClub(_arsenalId).first;
    final tempDir = Directory.systemTemp.createTempSync('coach_career_landscape_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);

    Future<void> check(String name, Widget screen, {double textScale = 1.0}) async {
      await _pumpPhone(tester, screen, logicalSize: landscape, textScale: textScale);
      _expectNoOverflow(tester, name);
    }

    Widget embedded(Widget child) => Scaffold(body: SafeArea(child: Padding(padding: const EdgeInsets.all(6), child: child)));

    await check(
      'hub landscape',
      HubScreen(
        data: data,
        baseData: base,
        initialCareer: career,
        repository: repository,
        autoAdvanceDelay: const Duration(hours: 1),
      ),
    );
    await check('world landscape', WorldScreen(data: data, career: career));
    await check(
      'competition landscape',
      CompetitionScreen(data: data, career: career, competitionId: _premierId),
    );
    await check('player landscape', PlayerScreen(data: data, career: career, playerId: player.id));
    await check('transfers landscape', TransfersScreen(data: data, career: career, onChanged: () async {}));
    await check('training landscape', embedded(TrainingScreen(data: data, career: career, embedded: true)));
    await check('finance landscape', embedded(FinanceScreen(data: data, career: career, embedded: true)));
    await check('board landscape', embedded(BoardScreen(data: data, career: career, embedded: true)));
    await check('advisor landscape', embedded(AdvisorScreen(data: data, career: career, embedded: true)));
    await check('trophy landscape', TrophyRoomScreen(data: data, career: career));
    await check('coach profile landscape', CoachProfileScreen(data: data, career: career));
    await check('european landscape', EuropeanScreen(data: data, career: career));
    await check('cup landscape', CupScreen(data: data, career: career));
    await check(
      'pre-match landscape',
      PreMatchAnalysisScreen(data: data, career: career, fixture: fixture),
    );
    await check('settings landscape', const SettingsScreen(datasetVersion: 'test', season: '2025/26'));
    await check('help landscape', const HelpScreen());
    await check('save slots landscape', SaveSlotsScreen(repository: repository));
    await check('onboarding landscape', const OnboardingScreen());
    await check('main menu landscape', MainMenuScreen(data: data, repository: repository));
    await check('new game landscape', NewGameScreen(data: data, repository: repository));
    await check('start landscape', StartScreen(data: data, repository: repository));
  });

  testWidgets('узкий ландшафт 720x360: боковая навигация тактики без переполнений', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(
      tester,
      TacticsScreen(data: data, career: career),
      logicalSize: const Size(720, 360),
      textScale: 1.0,
    );
    _expectNoOverflow(tester, 'tactics 720x360');
    final pitch = tester.getRect(find.byType(TacticalBoardPitch));
    expect(pitch.height, greaterThan(250));
    for (final tab in [0, 1, 2, 3, -1]) {
      await tester.tap(find.byKey(ValueKey('tactics-landscape-tab-$tab')));
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'tactics 720x360 side tab $tab');
    }
  });

  testWidgets('телефон в ландшафте 844x390: основные экраны без переполнений', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await _pumpPhone(
      tester,
      ClubScreen(data: data, career: career, clubId: _arsenalId),
      logicalSize: const Size(844, 390),
      textScale: 1.0,
    );
    _expectNoOverflow(tester, 'club landscape');
    for (final index in [1, 0, 2, 5, 7]) {
      final tab = find.byKey(ValueKey('club-tab-$index'));
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      _expectNoOverflow(tester, 'club landscape tab $index');
    }

    await _pumpPhone(
      tester,
      TacticsScreen(data: data, career: career),
      logicalSize: const Size(844, 390),
      textScale: 1.0,
    );
    _expectNoOverflow(tester, 'tactics landscape');

    final fixture = _nextFixture(data, career);
    await _pumpPhone(
      tester,
      PreMatchAnalysisScreen(data: data, career: career, fixture: fixture),
      logicalSize: const Size(844, 390),
      textScale: 1.0,
    );
    _expectNoOverflow(tester, 'pre-match landscape');
  });
}

class CoachProfileStub extends CoachProfile {
  const CoachProfileStub()
      : super(name: 'Тест', nationalityName: 'Россия', nationalityIso3: 'RUS', age: 40);
}
