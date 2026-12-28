import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/services/cloud/cloud_save_service.dart';
import 'package:footballmanager/services/diagnostics/crash_log_service.dart';
import 'package:footballmanager/services/save/save_repository.dart';
import 'package:footballmanager/services/update/update_models.dart';
import 'package:footballmanager/services/update/update_service.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Directory _projectRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/assets/data/manifest.json').existsSync()) return dir;
    dir = dir.parent;
  }
  throw StateError('Не найден корень проекта');
}

Map<String, dynamic> _readJson(Directory root, String path) =>
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();

GameData _loadData(Directory root) {
  final manifest = _readJson(root, 'assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((key, value) {
    playersFiles[key.toString()] = _readJson(root, value.toString());
  });
  (files['fixtures'] as Map).forEach((key, value) {
    fixturesFiles[key.toString()] = _readJson(root, value.toString());
  });
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storageChannel = MethodChannel('coachcareer/storage');
  const updaterChannel = MethodChannel('coachcareer/updater');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('coach_career_wave0_');
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      if (call.method == 'getFilesDir') return tempDir.path;
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(storageChannel, null);
    messenger.setMockMethodCallHandler(updaterChannel, null);
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('волна 0: атомарный fallback обновлений пропускает beta и находит предыдущий stable', () async {
    messenger.setMockMethodCallHandler(updaterChannel, (call) async {
      if (call.method == 'getVersion') return {'versionName': '0.18.0', 'versionCode': 1800};
      return null;
    });
    Map<String, dynamic> manifest(String version, String channel) => {
          'versionName': version,
          'apkAsset': 'coach-career-$version.apk',
          'sha256': 'a' * 64,
          'sizeBytes': 12000,
          'changelog': 'test',
          'channel': channel,
          'rolloutPercent': 100,
        };
    final client = MockClient((request) async {
      final url = request.url.toString();
      if (url.contains('api.github.com')) return http.Response('rate limited', 500);
      if (url.endsWith('releases.atom')) {
        return http.Response(
          '<feed><entry><link href="https://github.com/VitaliyGushenko/football_manager/releases/tag/game-v0.20.0"/></entry>'
          '<entry><link href="https://github.com/VitaliyGushenko/football_manager/releases/tag/game-v0.19.0"/></entry></feed>',
          200,
        );
      }
      if (url.endsWith('game-v0.20.0/update.json')) {
        return http.Response.bytes(utf8.encode(jsonEncode(manifest('0.20.0', 'beta'))), 200);
      }
      if (url.endsWith('game-v0.19.0/update.json')) {
        return http.Response.bytes(utf8.encode(jsonEncode(manifest('0.19.0', 'stable'))), 200);
      }
      return http.Response('not found', 404);
    });
    final service = UpdateService(client: client);
    final stable = await service.check(force: true);
    expect(stable.status, UpdateCheckStatus.available, reason: stable.message ?? '');
    expect(stable.update?.versionName, '0.19.0');
    expect(stable.update?.isBeta, isFalse);

    final beta = await service.check(force: true, allowBeta: true);
    expect(beta.status, UpdateCheckStatus.available);
    expect(beta.update?.versionName, '0.20.0');
    expect(beta.update?.isBeta, isTrue);
  });

  test('волна 0: example.test не входит в продовый allowlist обновлений', () {
    expect(UpdateInfo.isAllowedApkUrl('https://example.test/app.apk'), isFalse);
    expect(UpdateInfo.isAllowedApkUrl('https://github.com/a/b.apk'), isTrue);
    expect(
      UpdateInfo.isAllowedApkUrl('https://example.test/app.apk', extraHosts: const {'example.test'}),
      isTrue,
    );
  });

  test('волна 0: WebDAV принимает только https', () {
    expect(() => CloudSaveService.validateBaseUrl('http://cloud.test/dav'), throwsA(isA<CloudSaveException>()));
    expect(() => CloudSaveService.validateBaseUrl('ftp://cloud.test/dav'), throwsA(isA<CloudSaveException>()));
    expect(() => CloudSaveService.validateBaseUrl('https://cloud.test/dav'), returnsNormally);
  });

  test('волна 0: журнал ошибок пишет, читает и очищает записи', () async {
    await CrashLogService.record(StateError('boom'), StackTrace.current, context: 'test');
    final log = await CrashLogService.read();
    expect(log, contains('boom'));
    expect(log, contains('test'));
    await CrashLogService.clear();
    expect(await CrashLogService.read(), isEmpty);
  });

  test('волна 0: параллельные сохранение, импорт и удаление не ломают слоты', () async {
    final data = _loadData(_projectRoot());
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    final state = CareerState.create(
      data: data.cloneForCareer(),
      clubId: 'club:eng_arsenal',
      coachName: 'Параллельный',
      coachNationality: 'Россия',
      coachAge: 36,
      careerSeed: 3,
    );
    await repository.save(3, state);
    final code = await repository.exportSlot(3);
    expect(code, isNotNull);
    await Future.wait([
      repository.save(1, state),
      repository.autosave(state),
      repository.importSlot(2, code!),
      repository.delete(2),
      repository.save(1, state),
    ]);
    expect(await repository.load(1), isNotNull);
    expect(await repository.load(0), isNotNull);
    expect(await repository.info(1), isNotNull);
  });
}
