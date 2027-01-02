import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/match/live_match_screen.dart';
import 'package:footballmanager/features/tactics/tactical_board.dart';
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
    careerSeed: 23,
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

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  testWidgets('тактический экран показывает вертикальную доску, стрелки, связи и сравнение', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    _setLandscape(tester);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: TacticsScreen(data: data, career: career)));
    await tester.pumpAndSettle();

    expect(find.textContaining('АТАКА ↑'), findsWidgets);
    expect(find.text('Стрелки'), findsOneWidget);
    expect(find.text('Связи'), findsOneWidget);
    expect(find.textContaining('Сыгранность'), findsOneWidget);
    expect(find.byKey(const ValueKey('board-node-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('board-node-10')), findsOneWidget);

    await tester.tap(find.text('Связи'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сравнение'));
    await tester.pumpAndSettle();
    expect(find.textContaining('СРАВНЕНИЕ ТАКТИК'), findsOneWidget);
    expect(find.text('xG за матч'), findsOneWidget);
    expect(find.text('Шанс победы, %'), findsOneWidget);
    expect(find.byKey(const ValueKey('reset-draft-to-current')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('сохранение, сравнение, загрузка и удаление варианта тактики', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    _setLandscape(tester);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: TacticsScreen(data: data, career: career)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Сравнение'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-plan-variant')));
    await tester.pumpAndSettle();
    expect(find.text('Сохранить вариант тактики'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Мой план');
    await tester.tap(find.byKey(const ValueKey('confirm-save-plan-variant')));
    await tester.pumpAndSettle();
    expect(career.savedPlans, hasLength(1));
    expect(career.savedPlans.first.name, 'Мой план');
    expect(find.text('Мой план'), findsWidgets);

    final loadButton = find.byKey(const ValueKey('load-saved-plan-plan:1'));
    expect(loadButton, findsOneWidget);
    await tester.ensureVisible(loadButton);
    await tester.tap(loadButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('Загружен вариант «Мой план»'), findsOneWidget);

    await tester.tap(find.text('Мой план').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('СРАВНЕНИЕ ТАКТИК: «МОЙ ПЛАН»'), findsOneWidget);

    final deleteButton = find.byKey(const ValueKey('delete-saved-plan-plan:1'));
    await tester.ensureVisible(deleteButton);
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    // Удаление варианта тактики подтверждается в диалоге.
    expect(find.byKey(const ValueKey('tactics-delete-plan-confirm')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tactics-delete-plan-confirm')));
    await tester.pumpAndSettle();
    expect(career.savedPlans, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('тактическая доска на маленьком экране не переполняет вёрстку', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: TacticsScreen(data: data, career: career)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('board-node-0')), findsOneWidget);
    final pitchRect = tester.getRect(find.byType(TacticalBoardPitch));
    final benchRect = tester.getRect(find.textContaining('СКАМЕЙКА'));
    expect(pitchRect.height, greaterThan(250));
    expect(benchRect.left, greaterThan(pitchRect.right));
    expect(tester.takeException(), isNull);
  });

  testWidgets('смена тактики во время матча показывает вертикальную доску и сравнение', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final fixture = data.fixturesOfClub(_arsenalId).firstWhere((f) => f.leagueId == 'league:eng_premier');
    final userClub = data.clubById(_arsenalId)!;
    final resolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: career,
      clubId: _arsenalId,
      plan: career.tacticalPlan,
      useUserSelection: true,
    );
    final players = <MatchPlayerInfo>[
      for (final slot in resolved.slots)
        MatchPlayerInfo(
          playerId: slot.player.id,
          name: slot.player.name,
          shortName: slot.player.shortName,
          squadNumber: slot.player.squadNumber,
          positionGroup: slot.player.positionGroup,
          slot: slot.slot,
          slotIndex: slot.index,
          energy: 82,
          yellowCards: 0,
          sentOff: false,
          injured: false,
          duty: slot.duty,
        ),
    ];
    const emptyMetrics = TeamLiveMetrics(
      clubId: '',
      possessionSeconds: 0,
      possessions: 0,
      turnoversOwnThird: 0,
      finalThirdEntriesByChannel: {},
      shotsByChannel: {},
      shots: 0,
      shotsOnTarget: 0,
      goals: 0,
      corners: 0,
      fouls: 0,
      yellowCards: 0,
      redCards: 0,
      injuries: 0,
      xg: 0,
    );
    final snapshot = MatchSnapshot(
      phase: MatchPhase.firstHalf,
      clockSeconds: 900,
      homeScore: 0,
      awayScore: 0,
      homePlayers: players,
      awayPlayers: const [],
      homeBench: const [],
      awayBench: const [],
      homeMetrics: emptyMetrics.copyWith(clubId: _arsenalId),
      awayMetrics: emptyMetrics.copyWith(clubId: fixture.awayClubId),
      homeFormation: '4-3-3',
      awayFormation: '4-3-3',
      userFormation: resolved.formation,
      homeSubsMade: 0,
      awaySubsMade: 0,
      userSubsRemaining: 5,
      userMentality: 'balanced',
      userPressing: 1,
      userTempo: 1,
      userWidth: 1,
      userPassingStyle: 1,
      userDefensiveLine: 1,
      userAttackFocus: 'balanced',
    );
    CoachOrders? result;
    _setLandscape(tester);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showDialog<CoachOrders>(
                  context: context,
                  builder: (_) => InMatchTacticsDialog(
                    initial: snapshot,
                    club: userClub,
                    data: data,
                    career: career,
                    userIsHome: true,
                  ),
                );
              },
              child: const Text('open-tactics'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open-tactics'));
    await tester.pumpAndSettle();

    expect(find.text('Тактика на матч'), findsOneWidget);
    expect(find.byKey(const ValueKey('board-node-0')), findsOneWidget);
    expect(find.textContaining('Модель:'), findsOneWidget);
    expect(find.textContaining('Сыгранность'), findsOneWidget);

    final attacking = find.text('Атакующая');
    await tester.ensureVisible(attacking);
    await tester.pumpAndSettle();
    await tester.tap(attacking);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('apply-tactics')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.mentality, 'attacking');
    expect(tester.takeException(), isNull);
  });

  testWidgets('тактика: можно запланировать замену на ближайший матч', (tester) async {
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    _setLandscape(tester);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: TacticsScreen(data: data, career: career)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Установки'));
    await tester.pumpAndSettle();
    final add = find.byKey(const ValueKey('planned-sub-add'));
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('planned-sub-minute')), findsOneWidget);
    expect(find.byKey(const ValueKey('planned-sub-out')), findsOneWidget);
    expect(find.byKey(const ValueKey('planned-sub-in')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('planned-sub-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('planned-sub-item-0')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('save-tactics')));
    await tester.pumpAndSettle();
    expect(career.plannedSubstitutions, hasLength(1));
    final sub = career.plannedSubstitutions.first;
    expect(career.lineup, contains(sub.outPlayerId));
    expect(career.bench, contains(sub.inPlayerId));
    expect(tester.takeException(), isNull);
  });
}
