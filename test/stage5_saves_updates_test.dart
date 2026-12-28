import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/board/board_screen.dart';
import 'package:footballmanager/services/save/save_repository.dart';
import 'package:footballmanager/services/update/update_models.dart';
import 'package:footballmanager/services/update/update_service.dart';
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

class _StreamingClient extends http.BaseClient {
  _StreamingClient(this.bytes);

  final List<int> bytes;
  int requests = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests++;
    return http.StreamedResponse(
      Stream<List<int>>.fromIterable([bytes]),
      200,
      contentLength: bytes.length,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GameData data;

  setUpAll(() {
    data = _loadDatasetFromFiles();
  });

  test('этап 5: сохранение — метаданные, экспорт и импорт слота', () async {
    final tempDir = Directory.systemTemp.createTempSync('coach_career_stage5_save_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    final state = CareerState.create(
      data: data.cloneForCareer(),
      clubId: 'club:eng_arsenal',
      coachName: 'Экспортёр',
      coachNationality: 'Россия',
      coachAge: 37,
      careerSeed: 61,
    );
    await repository.save(1, state);
    expect(await File('${tempDir.path}${Platform.pathSeparator}slot_1.json.gz.meta.json').exists(), isTrue);
    final info = await repository.info(1);
    expect(info, isNotNull);
    expect(info!.coachName, 'Экспортёр');
    expect(info.clubId, 'club:eng_arsenal');
    expect(info.clubName, 'Arsenal');

    final exported = await repository.exportSlot(1);
    expect(exported, isNotNull);
    expect(exported!, startsWith(SaveRepository.transferPrefix));
    expect(exported.length, greaterThan(100));
    expect(await repository.exportSlot(3), isNull);

    expect(await repository.importSlot(2, exported), isTrue);
    final imported = await repository.load(2);
    expect(imported, isNotNull);
    expect(imported!.coachName, 'Экспортёр');
    expect(imported.clubId, 'club:eng_arsenal');
    expect((await repository.info(2))?.coachName, 'Экспортёр');

    expect(await repository.importSlot(3, 'не-код'), isFalse);
    expect(repository.lastError, contains('импортировать'));

    await repository.delete(1);
    expect(await File('${tempDir.path}${Platform.pathSeparator}slot_1.json.gz.meta.json').exists(), isFalse);
    expect(await repository.info(1), isNull);
  });

  test('этап 5: обновления — rollout, forced/min-version и обязательный SHA-256', () async {
    const channel = MethodChannel('coachcareer/updater');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final tempDir = Directory.systemTemp.createTempSync('coach_career_updates_');
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'getVersion':
          return {'versionName': '0.18.0', 'versionCode': 1800};
        case 'getCacheDir':
          return tempDir.path;
        default:
          return null;
      }
    });

    Map<String, dynamic> manifest({int rollout = 100, bool force = false, int minSupported = 0}) => {
          'versionName': '0.19.0',
          'versionCode': 1900,
          'apkUrl': 'https://example.test/app.apk',
          'apkAsset': 'coach-career-0.19.0.apk',
          'sha256': 'a' * 64,
          'sizeBytes': 12000,
          'minSupportedVersionCode': minSupported,
          'changelog': 'Тестовое обновление',
          'channel': 'stable',
          'force': force,
          'rolloutPercent': rollout,
        };

    UpdateService serviceFor(Map<String, dynamic> info) {
      final client = MockClient((request) async {
        final url = request.url.toString();
        if (url.contains('api.github.com')) {
          return http.Response(
            jsonEncode([
              {
                'tag_name': 'game-v0.19.0',
                'draft': false,
                'assets': [
                  {
                    'name': 'update.json',
                    'browser_download_url': 'https://example.test/update.json',
                  },
                  {
                    'name': 'coach-career-0.19.0.apk',
                    'browser_download_url': 'https://example.test/app.apk',
                  },
                ],
              },
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (url.startsWith('https://example.test/update.json')) {
          return http.Response.bytes(
            utf8.encode(jsonEncode(info)),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('not found', 404);
      });
      return UpdateService(
        client: client,
        rolloutSeed: 'device-1',
        extraAllowedHosts: const {'example.test'},
      );
    }

    final available = await serviceFor(manifest()).check(force: true);
    expect(available.status, UpdateCheckStatus.available, reason: available.message ?? '');
    expect(available.update?.versionName, '0.19.0');
    expect(available.update!.isForcedFor(const AppVersion(name: '0.18.0', code: 1800)), isFalse);

    final rolloutZero = await serviceFor(manifest(rollout: 0)).check(force: true);
    expect(rolloutZero.status, UpdateCheckStatus.upToDate);
    expect(rolloutZero.message, contains('поэтапно'));

    final forced = await serviceFor(manifest(rollout: 0, force: true)).check(force: true);
    expect(forced.status, UpdateCheckStatus.available);
    expect(forced.update!.isForcedFor(const AppVersion(name: '0.18.0', code: 1800)), isTrue);

    final minVersion = await serviceFor(manifest(rollout: 0, minSupported: 1850)).check(force: true);
    expect(minVersion.status, UpdateCheckStatus.available);
    expect(minVersion.update!.isForcedFor(const AppVersion(name: '0.18.0', code: 1800)), isTrue);

    const noHash = UpdateInfo(
      versionName: '0.19.0',
      versionCode: 1900,
      apkUrl: 'https://example.test/app.apk',
      assetName: 'app.apk',
      sha256: '',
      sizeBytes: 12000,
      minSupportedVersionCode: 0,
      changelog: '',
      channel: 'stable',
      force: false,
      rolloutPercent: 100,
    );
    final client = _StreamingClient(List<int>.filled(12000, 7));
    final downloader = UpdateService(client: client, extraAllowedHosts: const {'example.test'});
    await expectLater(downloader.download(noHash), throwsA(isA<UpdateException>()));
    expect(client.requests, 0);

    final bytes = List<int>.generate(12000, (index) => index % 251);
    final digest = sha256.convert(bytes).toString();
    final valid = UpdateInfo(
      versionName: '0.19.0',
      versionCode: 1900,
      apkUrl: 'https://example.test/app.apk',
      assetName: 'coach-career-0.19.0.apk',
      sha256: digest,
      sizeBytes: bytes.length,
      minSupportedVersionCode: 0,
      changelog: '',
      channel: 'stable',
      force: false,
      rolloutPercent: 100,
    );
    final cancelClient = _StreamingClient(bytes);
    final cancelling = UpdateService(client: cancelClient, extraAllowedHosts: const {'example.test'});
    await expectLater(
      cancelling.download(valid, isCancelled: () => true),
      throwsA(isA<UpdateCancelled>()),
    );

    final goodClient = _StreamingClient(bytes);
    final goodDownloader = UpdateService(client: goodClient, extraAllowedHosts: const {'example.test'});
    final file = await goodDownloader.download(valid);
    expect(await file.exists(), isTrue);
    expect(await file.length(), bytes.length);
    expect(goodClient.requests, 1);
  });

  testWidgets('этап 5: совет директоров показывает цели по кубку и еврокубку', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final career = CareerState.create(
      data: data.cloneForCareer(),
      clubId: 'club:eng_arsenal',
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 36,
      careerSeed: 72,
    );
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: BoardScreen(data: data.cloneForCareer(), career: career),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('board-cup-objective')), findsOneWidget);
    expect(find.byKey(const ValueKey('board-euro-objective')), findsOneWidget);
    expect(find.textContaining('Кубок Англии'), findsWidgets);
    expect(find.textContaining('Лига чемпионов'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
