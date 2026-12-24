import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/finance/finance_screen.dart';
import 'package:footballmanager/features/match/match_flow_controller.dart';
import 'package:footballmanager/l10n/arb_consts.dart';
import 'package:footballmanager/services/audio/audio_service.dart';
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
    freeAgentsJson: files['freeAgents'] == null
        ? null
        : _readJson(files['freeAgents'] as String),
    honoursJson: _readJson('assets/data/honours.json'),
  );
}

CareerState _newCareer(GameData data) => CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 31,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('звук трибун: кратковременное усиление и плавное возвращение без изменения настроек', () async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('coachcareer/audio');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    final audio = AudioService.instance;
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await audio.stopAmbience();
    });
    if (!audio.ambienceEnabled) await audio.setAmbienceEnabled(true);
    await audio.playAmbience('crowd');
    final base = audio.ambienceVolume;
    calls.clear();

    audio.pulseCrowd(boost: 0.25, holdMs: 30, fadeSteps: 2, fadeStepMs: 20);
    expect(audio.crowdPulseActive, isTrue);
    final first = calls.where((c) => c.method == 'setAmbienceVolume').toList();
    expect(first, isNotEmpty);
    expect((first.first.arguments as Map)['volume'], closeTo((base + 0.25).clamp(0.0, 1.0), 0.001));
    expect(audio.ambienceVolume, base, reason: 'пользовательская настройка не меняется');

    await Future<void>.delayed(const Duration(milliseconds: 180));
    expect(audio.crowdPulseActive, isFalse);
    final restores = calls.where((c) => c.method == 'setAmbienceVolume').toList();
    expect(restores.length, greaterThanOrEqualTo(3));
    expect((restores.last.arguments as Map)['volume'], closeTo(base, 0.001));

    calls.clear();
    await audio.setAmbienceEnabled(false);
    calls.clear();
    audio.pulseCrowd(boost: 0.25, holdMs: 10, fadeSteps: 1, fadeStepMs: 10);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(calls.where((c) => c.method == 'setAmbienceVolume'), isEmpty);
    await audio.setAmbienceEnabled(true);
  });

  test('матчевый движок: всегда continuous', () {
    final base = _loadDatasetFromFiles();
    final data = base.cloneForCareer();
    final state = _newCareer(data);
    final fixture = data
        .fixturesOfClub(state.clubId)
        .firstWhere((f) => f.leagueId == data.clubById(state.clubId)!.leagueId);
    final continuous = MatchFlowController(data: data, career: state, fixture: fixture);
    addTearDown(continuous.dispose);
    expect(continuous.session, isA<ContinuousMatchSession>());
    expect(continuous.paceScale, 1.0);
    final session = continuous.session as ContinuousMatchSession;
    final simBefore = session.simTimeSeconds;
    for (var i = 0; i < 10; i++) {
      continuous.debugTick(100);
    }
    expect(session.simTimeSeconds - simBefore, closeTo(1.0, 0.051));
  });

  testWidgets('финансы: источник события в леджере и расшифровка прогноза', (tester) async {
    final base = _loadDatasetFromFiles();
    final data = base.cloneForCareer();
    final state = _newCareer(data);
    final clubState = state.clubState(state.clubId)!;
    clubState.sponsorName = 'Тест-Спонсор';
    clubState.sponsorAnnualEur = 4000000;
    state.addLedgerEntry(
      category: 'sponsor',
      description: 'День с болельщиками: коммерческий доход',
      amountEur: 160000,
      date: state.date,
      source: 'Событие клуба: День с болельщиками',
    );
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: FinanceScreen(data: data, career: state)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Событие клуба: День с болельщиками'), findsOneWidget);
    expect(find.byKey(const ValueKey('finance-forecast-breakdown')), findsOneWidget);
    expect(find.byKey(const ValueKey('finance-forecast-balance')), findsOneWidget);
    expect(find.byKey(const ValueKey('finance-forecast-warning')), findsOneWidget);
    expect(find.textContaining(ArbStrings.financeForecastBalance('', '').split(':').first), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
