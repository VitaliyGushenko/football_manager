import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/app/theme_controller.dart';
import 'package:footballmanager/features/saves/save_slots_screen.dart';
import 'package:footballmanager/features/settings/settings_screen.dart';
import 'package:footballmanager/services/audio/audio_service.dart';
import 'package:footballmanager/services/cloud/cloud_save_service.dart';
import 'package:footballmanager/services/save/save_repository.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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
    freeAgentsJson: _readJson(files['freeAgents'] as String),
    honoursJson: _readJson('assets/data/honours.json'),
  );
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('этап 7: ThemeExtension и контраст подписей во всех темах', () {
    addTearDown(() => AppColors.applyPalette(AppThemes.emerald));
    for (final palette in AppThemes.all) {
      AppColors.applyPalette(palette);
      final theme = buildAppTheme();
      final ext = theme.extension<AppPaletteTheme>();
      expect(ext, isNotNull, reason: palette.id);
      expect(ext!.paletteId, palette.id);
      expect(ext.bg, palette.bg);
      expect(ext.accent, palette.accent);
      expect(ext.text, palette.text);
      expect(palette.isLight, palette.bg.computeLuminance() > 0.5, reason: palette.id);
      expect(_contrast(palette.text, palette.surface), greaterThanOrEqualTo(7.0), reason: palette.id);
      expect(_contrast(palette.textMuted, palette.surface), greaterThanOrEqualTo(4.5), reason: palette.id);
      expect(_contrast(palette.textMuted, palette.bg), greaterThanOrEqualTo(4.5), reason: palette.id);
      expect(_contrast(palette.textDim, palette.surface), greaterThanOrEqualTo(4.5), reason: palette.id);
      expect(_contrast(palette.textDim, palette.bg), greaterThanOrEqualTo(4.5), reason: palette.id);
      final copy = ext.copyWith(accent: palette.teal);
      expect(copy.accent, palette.teal);
      final lerped = ext.lerp(ext.copyWith(bg: palette.text), 0.5);
      expect(lerped.bg, isNot(palette.bg));
    }
  });

  test('этап 7: следование системной теме переключает светлую и тёмную палитру', () async {
    addTearDown(() {
      AppThemeController.instance.reset();
      AppColors.applyPalette(AppThemes.emerald);
    });
    await AppThemeController.instance.select('daylight');
    expect(AppThemeController.instance.theme.isLight, isTrue);
    await AppThemeController.instance.setFollowSystem(true, brightness: Brightness.dark);
    expect(AppThemeController.instance.followSystem, isTrue);
    expect(AppThemeController.instance.theme.isLight, isFalse);
    AppThemeController.instance.onBrightnessChanged(Brightness.light);
    expect(AppThemeController.instance.theme.isLight, isTrue);
    await AppThemeController.instance.select('ocean');
    expect(AppThemeController.instance.followSystem, isFalse);
    expect(AppThemeController.instance.theme.id, 'ocean');
  });

  test('этап 7: атмосфера матча — отдельный канал и OGG-ассет', () async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('coachcareer/audio');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      AudioService.instance.stopAmbience();
    });
    final audio = AudioService.instance;
    if (!audio.ambienceEnabled) await audio.setAmbienceEnabled(true);
    await audio.playAmbience('crowd');
    final play = calls.where((call) => call.method == 'playAmbience').toList();
    expect(play, isNotEmpty);
    expect((play.last.arguments as Map)['path'], 'assets/audio/crowd.ogg');
    calls.clear();
    await audio.setAmbienceEnabled(false);
    expect(calls.where((call) => call.method == 'stopAmbience'), isNotEmpty);
    calls.clear();
    await audio.setAmbienceEnabled(true);
    expect(calls.where((call) => call.method == 'playAmbience'), isNotEmpty);
    await audio.stopAmbience();
    expect(audio.currentAmbience, isNull);
    final file = File('${Directory.current.path}/assets/audio/crowd.ogg');
    expect(file.existsSync(), isTrue);
    expect(file.lengthSync(), greaterThan(1000));
  });

  test('этап 7: WebDAV-облако — конфигурация, выгрузка, загрузка и проверка', () async {
    final tempDir = Directory.systemTemp.createTempSync('coach_career_cloud_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    const storageChannel = MethodChannel('coachcareer/storage');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      if (call.method == 'getFilesDir') return tempDir.path;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(storageChannel, null));

    final stored = <String, String>{};
    final client = MockClient((request) async {
      if (request.method == 'OPTIONS') {
        if (request.headers['authorization'] != 'Basic ${base64Encode(utf8.encode('coach:secret'))}') {
          return http.Response('unauthorized', 401);
        }
        return http.Response('', 200);
      }
      final key = request.url.toString();
      if (request.method == 'PUT') {
        stored[key] = request.body;
        return http.Response('', 201);
      }
      if (request.method == 'GET') {
        if (!stored.containsKey(key)) return http.Response('not found', 404);
        return http.Response.bytes(utf8.encode(stored[key]!), 200);
      }
      return http.Response('not found', 404);
    });
    final service = CloudSaveService(client: client);
    final config = const CloudSaveConfig(
      baseUrl: 'https://cloud.test/dav/',
      username: 'coach',
      password: 'secret',
    );
    await service.saveConfig(config);
    final loaded = await service.loadConfig();
    expect(loaded, isNotNull);
    expect(loaded!.normalizedBaseUrl, 'https://cloud.test/dav');
    expect(loaded.username, 'coach');
    expect(await service.testConnection(config), isTrue);
    expect(await service.download(config: config, slot: 1), isNull);
    await service.upload(config: config, slot: 1, code: 'CCSAVE1:test-code');
    expect(await service.download(config: config, slot: 1), 'CCSAVE1:test-code');
    expect(stored.keys.single, 'https://cloud.test/dav/coach-career-slot-1.ccsave');
    await expectLater(
      service.testConnection(const CloudSaveConfig(
        baseUrl: 'https://cloud.test/dav',
        username: 'coach',
        password: 'wrong',
      )),
      throwsA(isA<CloudSaveException>()),
    );
    await service.clearConfig();
    expect(await service.loadConfig(), isNull);
  });

  testWidgets('этап 7: настройки показывают системную тему, атмосферу и облако', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() {
      AppThemeController.instance.reset();
      AppColors.applyPalette(AppThemes.emerald);
    });
    final tempDir = Directory.systemTemp.createTempSync('coach_career_cloud_ui_');
    addTearDown(() {
      try {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } catch (_) {
        // Windows может ещё держать файл некоторое время после записи.
      }
    });
    const storageChannel = MethodChannel('coachcareer/storage');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      if (call.method == 'getFilesDir') return tempDir.path;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(storageChannel, null));

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: const SettingsScreen(),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-follow-system-theme')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-ambience-toggle')), findsOneWidget);
    final cloudUrl = find.byKey(const ValueKey('cloud-url'));
    await tester.scrollUntilVisible(
      cloudUrl,
      160,
      scrollable: find.byType(Scrollable).last,
    );
    expect(cloudUrl, findsOneWidget);
    expect(find.byKey(const ValueKey('cloud-save-config')), findsOneWidget);
    await tester.enterText(cloudUrl, 'https://cloud.test/dav');
    await tester.enterText(find.byKey(const ValueKey('cloud-username')), 'coach');
    await tester.enterText(find.byKey(const ValueKey('cloud-password')), 'secret');
    final saveConfig = find.byKey(const ValueKey('cloud-save-config'));
    await tester.ensureVisible(saveConfig);
    await tester.pumpAndSettle();
    await tester.tap(saveConfig);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cloud-message')), findsOneWidget);
    final saved = await tester.runAsync(() => CloudSaveService().loadConfig());
    expect(saved?.baseUrl, 'https://cloud.test/dav');
    expect(tester.takeException(), isNull);
  });

  testWidgets('этап 7: слоты сохранений выгружаются в облако и загружаются из него', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final base = _loadDatasetFromFiles();
    final tempDir = Directory.systemTemp.createTempSync('coach_career_cloud_slots_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: base);
    final state = CareerState.create(
      data: base.cloneForCareer(),
      clubId: 'club:eng_arsenal',
      coachName: 'Облачный тренер',
      coachNationality: 'Россия',
      coachAge: 36,
      careerSeed: 71,
    );
    await repository.save(1, state);
    final storage = <String, String>{};
    final client = MockClient((request) async {
      final key = request.url.toString();
      if (request.method == 'PUT') {
        storage[key] = request.body;
        return http.Response('', 201);
      }
      if (request.method == 'GET') {
        if (!storage.containsKey(key)) return http.Response('not found', 404);
        return http.Response.bytes(utf8.encode(storage[key]!), 200);
      }
      return http.Response('', 200);
    });
    final service = CloudSaveService(client: client);
    const config = CloudSaveConfig(
      baseUrl: 'https://cloud.test/dav',
      username: 'coach',
      password: 'secret',
    );
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: SaveSlotsScreen(
        repository: repository,
        cloudService: service,
        cloudConfig: config,
      ),
    ));
    await tester.pumpAndSettle();
    final upload = find.byKey(const ValueKey('save-cloud-upload-1'));
    expect(upload, findsOneWidget);
    await tester.tap(upload);
    await tester.pumpAndSettle();
    expect(storage.keys, contains('https://cloud.test/dav/coach-career-slot-1.ccsave'));

    final download = find.byKey(const ValueKey('save-cloud-download-2'));
    expect(download, findsOneWidget);
    // В облаке пока нет слота 2 — показываем сообщение.
    await tester.tap(download);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Подтвердить'));
    await tester.pumpAndSettle();
    expect(find.textContaining('В облаке нет сохранения'), findsOneWidget);

    // Копируем облачный слот 1 в слот 2 и загружаем его.
    storage['https://cloud.test/dav/coach-career-slot-2.ccsave'] =
        storage['https://cloud.test/dav/coach-career-slot-1.ccsave']!;
    await tester.tap(download);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Подтвердить'));
    await tester.pumpAndSettle();
    final restored = await repository.load(2);
    expect(restored?.coachName, 'Облачный тренер');
    expect(tester.takeException(), isNull);
  });
}
