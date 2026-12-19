import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/coach/coach_profile_screen.dart';
import 'package:footballmanager/features/hub/hub_screen.dart';
import 'package:footballmanager/features/trophy/trophy_room_screen.dart';
import 'package:footballmanager/services/audio/audio_service.dart';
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
    honoursJson: _readJson('assets/data/honours.json'),
  );
}

const _arsenalId = 'club:eng_arsenal';

CareerState _newCareer(GameData data) {
  final state = CareerState.create(
    data: data,
    clubId: _arsenalId,
    coachName: 'Арсен',
    coachNationality: 'Россия',
    coachAge: 36,
    careerSeed: 51,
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

  testWidgets('этап 4: карточка трофея открывает годы побед и финалы', (tester) async {
    _setLandscape(tester);
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: TrophyRoomScreen(data: data, career: career),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('trophy-card-cup:eng_fa')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trophy-detail-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('trophy-detail-win-years')), findsOneWidget);
    expect(find.byKey(const ValueKey('trophy-detail-finals')), findsOneWidget);
    expect(find.textContaining('Титулов'), findsWidgets);
    final yearsText = tester.widget<Text>(find.byKey(const ValueKey('trophy-detail-win-years'))).data ?? '';
    expect(yearsText.split(' · '), hasLength(14));
    await tester.tap(find.byKey(const ValueKey('trophy-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trophy-detail-dialog')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('этап 4: окно рекордов клуба открывается из трофейной комнаты', (tester) async {
    _setLandscape(tester);
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    career.matchSummaries['fixture:stage4_win'] = const MatchSummary(
      fixtureId: 'fixture:stage4_win',
      competitionId: 'league:eng_premier',
      date: '2025-08-17',
      homeClubId: _arsenalId,
      awayClubId: 'club:eng_chelsea',
      homeScore: 4,
      awayScore: 0,
    );
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: TrophyRoomScreen(data: data, career: career),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('trophy-club-records')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('club-records-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('club-record-titles')), findsOneWidget);
    expect(find.byKey(const ValueKey('club-record-biggest-win')), findsOneWidget);
    expect(find.textContaining('4:0'), findsWidgets);
    expect(find.textContaining('27'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('club-records-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('club-records-dialog')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('этап 4: профиль тренера открывается из хаба и показывает наследие', (tester) async {
    _setLandscape(tester);
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    final tempDir = Directory.systemTemp.createTempSync('coach_career_profile_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: HubScreen(data: data, baseData: base, initialCareer: career, repository: repository),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('hub-open-profile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('coach-profile-screen')), findsOneWidget);
    expect(find.text('Арсен'), findsWidgets);
    expect(find.byKey(const ValueKey('coach-legacy-score')), findsOneWidget);
    expect(find.byKey(const ValueKey('coach-achievement-first_match')), findsOneWidget);
    expect(find.byKey(const ValueKey('coach-achievement-first_trophy')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('этап 4: профиль тренера с титулами, достижениями и залом славы', (tester) async {
    _setLandscape(tester);
    final data = base.cloneForCareer();
    final career = _newCareer(data);
    career.coachReputation = 70;
    for (var i = 0; i < 5; i++) {
      career.seasonHistory.add(SeasonArchive(
        season: '${2020 + i}/${21 + i}',
        userClubId: _arsenalId,
        userClubName: 'Arsenal',
        userLeagueId: 'league:eng_premier',
        userFinalPosition: 1,
        competitions: {
          'league:eng_premier': ArchivedCompetition(
            competitionId: 'league:eng_premier',
            name: 'Английская Премьер-лига',
            kind: 'league',
            winnerClubId: i < 3 ? _arsenalId : 'club:eng_liverpool',
            winnerClubName: i < 3 ? 'Arsenal' : 'Liverpool',
            standings: const [],
          ),
        },
      ));
    }
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: CoachProfileScreen(data: data, career: career),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('coach-hall-of-fame')), findsOneWidget);
    expect(find.textContaining('Зал славы Coach Career'), findsOneWidget);
    expect(find.byKey(const ValueKey('coach-achievement-league_champion')), findsOneWidget);
    expect(find.byKey(const ValueKey('coach-trophy-league:eng_premier-2020/21')), findsOneWidget);
    expect(find.textContaining('Чемпионства'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('этап 4: аудио не перезапускает тот же трек и дебаунсит громкость', () async {
    final calls = <MethodCall>[];
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('coachcareer/audio');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });
    final audio = AudioService.instance;
    if (!audio.musicEnabled) await audio.setMusicEnabled(true);
    await audio.playMusic('menu');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    calls.clear();
    // Повторный вызов того же трека не должен перезапускать музыку.
    await audio.playMusic('menu');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls.where((call) => call.method == 'playMusic'), isEmpty);

    // Пауза и повторный вызов того же трека возобновляют воспроизведение.
    await audio.pauseMusic();
    calls.clear();
    await audio.playMusic('menu');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls.where((call) => call.method == 'resumeMusic'), hasLength(1));
    expect(calls.where((call) => call.method == 'playMusic'), isEmpty);

    // Три быстрых изменения громкости дают один вызов в платформу.
    calls.clear();
    audio.setMusicVolume(0.25);
    audio.setMusicVolume(0.35);
    audio.setMusicVolume(0.45);
    await Future<void>.delayed(const Duration(milliseconds: 140));
    final volumeCalls = calls.where((call) => call.method == 'setMusicVolume').toList();
    expect(volumeCalls, hasLength(1));
    expect((volumeCalls.first.arguments as Map)['volume'], closeTo(0.45, 0.0001));
  });
}
