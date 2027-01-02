import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/updates/updates_settings_section.dart';
import 'package:footballmanager/services/update/update_models.dart';
import 'package:footballmanager/services/update/update_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

const _apiHost = 'api.github.com';
const _releaseTag = 'game-v0.38.0';
const _manifestUrl =
    'https://github.com/VitaliyGushenko/football_manager/releases/download/$_releaseTag/update.json';
const _apkUrl =
    'https://github.com/VitaliyGushenko/football_manager/releases/download/$_releaseTag/coach-career-0.38.0-arm64-v8a.apk';

Map<String, dynamic> _manifest({
  String version = '0.38.0',
  int code = 3800,
  String channel = 'stable',
}) =>
    {
      'versionName': version,
      'versionCode': code,
      'apkAsset': 'coach-career-$version-arm64-v8a.apk',
      'apkUrl': _apkUrl,
      'sha256': 'a' * 64,
      'sizeBytes': 12000,
      'channel': channel,
      'rolloutPercent': 100,
      'force': false,
      'minSupportedVersionCode': 100,
      'changelog': 'Обновление $version',
      'variants': {
        'arm64-v8a': {
          'apkAsset': 'coach-career-$version-arm64-v8a.apk',
          'apkUrl': _apkUrl,
          'sha256': 'a' * 64,
          'sizeBytes': 12000,
        },
      },
    };

String _apiReleases() => jsonEncode([
      {
        'tag_name': _releaseTag,
        'draft': false,
        'assets': [
          {'name': 'update.json', 'browser_download_url': _manifestUrl},
          {
            'name': 'coach-career-0.38.0-arm64-v8a.apk',
            'browser_download_url': _apkUrl,
          },
        ],
      },
      {
        'tag_name': 'game-v0.37.1',
        'draft': false,
        'assets': [
          {
            'name': 'update.json',
            'browser_download_url':
                'https://github.com/VitaliyGushenko/football_manager/releases/download/game-v0.37.1/update.json',
          },
          {
            'name': 'coach-career-0.37.1-arm64-v8a.apk',
            'browser_download_url':
                'https://github.com/VitaliyGushenko/football_manager/releases/download/game-v0.37.1/coach-career-0.37.1-arm64-v8a.apk',
          },
        ],
      },
    ]);

String _staleApiReleases() => jsonEncode([
      {
        'tag_name': 'game-v0.37.1',
        'draft': false,
        'assets': [
          {
            'name': 'update.json',
            'browser_download_url':
                'https://github.com/VitaliyGushenko/football_manager/releases/download/game-v0.37.1/update.json',
          },
          {
            'name': 'coach-career-0.37.1-arm64-v8a.apk',
            'browser_download_url':
                'https://github.com/VitaliyGushenko/football_manager/releases/download/game-v0.37.1/coach-career-0.37.1-arm64-v8a.apk',
          },
        ],
      },
    ]);

String _atomFeed(String version) => '''
<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <entry>
    <link rel="alternate" type="text/html"
      href="https://github.com/VitaliyGushenko/football_manager/releases/tag/game-v$version"/>
  </entry>
</feed>
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const updaterChannel = MethodChannel('coachcareer/updater');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    messenger.setMockMethodCallHandler(updaterChannel, (call) async {
      switch (call.method) {
        case 'getVersion':
          return {'versionName': '0.37.1', 'versionCode': 3701};
        case 'getLastUpdateCheck':
          return 0;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(updaterChannel, null);
  });

  test('ошибка нового манифеста не откатывает проверку на старый stable', () async {
    final requests = <String>[];
    final client = MockClient((request) async {
      final url = request.url.toString();
      requests.add(url);
      if (request.url.host == _apiHost) {
        return http.Response(_apiReleases(), 200);
      }
      if (url.startsWith(_manifestUrl)) {
        return http.Response('server error', 503);
      }
      if (url.contains('releases.atom')) {
        return http.Response('not found', 404);
      }
      // Старый манифест не должен запрашиваться вместо упавшего нового.
      return http.Response.bytes(
        utf8.encode(jsonEncode(_manifest(version: '0.37.1', code: 3701))),
        200,
      );
    });
    final service = UpdateService(client: client, retryDelay: Duration.zero);
    addTearDown(service.dispose);

    final result = await service.check(force: true);
    expect(result.status, UpdateCheckStatus.error);
    expect(result.update, isNull);
    expect(
      requests.where((url) => url.contains('0.37.1/update.json')),
      isEmpty,
    );
  });

  test('проверка обновлений повторяет 429 с cache-buster и no-cache заголовками', () async {
    var apiRequests = 0;
    String? retryUrl;
    Map<String, String>? retryHeaders;
    final client = MockClient((request) async {
      if (request.url.host == _apiHost) {
        apiRequests++;
        if (apiRequests == 1) {
          return http.Response('rate limited', 429);
        }
        retryUrl = request.url.toString();
        retryHeaders = request.headers;
        return http.Response(_apiReleases(), 200);
      }
      if (request.url.toString().startsWith(_manifestUrl)) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(_manifest())),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final service = UpdateService(client: client, retryDelay: Duration.zero);
    addTearDown(service.dispose);

    final result = await service.check(force: true);
    expect(result.status, UpdateCheckStatus.available);
    expect(result.update?.versionName, '0.38.0');
    expect(apiRequests, 2);
    expect(retryUrl, contains('t='));
    expect(
      retryHeaders!.entries.any(
        (e) => e.key.toLowerCase() == 'cache-control' && e.value == 'no-cache',
      ),
      isTrue,
    );
  });

  test('закэшированный старый список API не мешает найти релиз через Atom', () async {
    final apiRequests = <String>[];
    var atomRequested = false;
    final client = MockClient((request) async {
      final url = request.url.toString();
      if (request.url.host == _apiHost) {
        apiRequests.add(url);
        return http.Response(_staleApiReleases(), 200);
      }
      if (url.contains('releases.atom')) {
        atomRequested = true;
        return http.Response(_atomFeed('0.38.0'), 200);
      }
      if (url.contains('game-v0.37.1/update.json')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(_manifest(version: '0.37.1', code: 3701))),
          200,
        );
      }
      if (url.startsWith(_manifestUrl)) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(_manifest())),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final service = UpdateService(client: client, retryDelay: Duration.zero);
    addTearDown(service.dispose);

    final result = await service.check(force: true);
    expect(atomRequested, isTrue);
    expect(apiRequests, hasLength(1));
    expect(apiRequests.single, contains('t='));
    expect(
      result.status,
      UpdateCheckStatus.available,
      reason: result.message ?? '',
    );
    expect(result.update?.versionName, '0.38.0');
  });

  test('тег без опубликованного релиза в Atom пропускается, а не ломает проверку', () async {
    final manifestRequests = <String>[];
    final client = MockClient((request) async {
      final url = request.url.toString();
      if (request.url.host == _apiHost) {
        return http.Response(_staleApiReleases(), 200);
      }
      if (url.contains('releases.atom')) {
        return http.Response(
          '<feed>'
          '<entry><link href="https://github.com/VitaliyGushenko/football_manager/releases/tag/game-v0.47.1"/></entry>'
          '<entry><link href="https://github.com/VitaliyGushenko/football_manager/releases/tag/game-v0.38.0"/></entry>'
          '</feed>',
          200,
        );
      }
      if (url.contains('/update.json')) {
        manifestRequests.add(url);
      }
      if (url.contains('game-v0.47.1/update.json')) {
        return http.Response('Not Found', 404);
      }
      if (url.contains('game-v0.38.0/update.json')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(_manifest())),
          200,
        );
      }
      if (url.contains('game-v0.37.1/update.json')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(_manifest(version: '0.37.1', code: 3701))),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final service = UpdateService(client: client, retryDelay: Duration.zero);
    addTearDown(service.dispose);

    final result = await service.check(force: true);
    expect(
      result.status,
      UpdateCheckStatus.available,
      reason: result.message ?? '',
    );
    expect(result.update?.versionName, '0.38.0');
    expect(
      manifestRequests.any((url) => url.contains('game-v0.47.1/update.json')),
      isTrue,
    );
  });

  test('если API вернул старый список и Atom недоступен, это не ошибка', () async {
    var atomRequested = false;
    final client = MockClient((request) async {
      final url = request.url.toString();
      if (request.url.host == _apiHost) {
        return http.Response(_staleApiReleases(), 200);
      }
      if (url.contains('releases.atom')) {
        atomRequested = true;
        return http.Response('unavailable', 404);
      }
      if (url.contains('game-v0.37.1/update.json')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(_manifest(version: '0.37.1', code: 3701))),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final service = UpdateService(client: client, retryDelay: Duration.zero);
    addTearDown(service.dispose);

    final result = await service.check(force: true);
    expect(atomRequested, isTrue);
    expect(result.status, UpdateCheckStatus.upToDate);
  });

  test('split-per-abi versionCode установленного APK не мешает увидеть новую версию', () {
    // Реальный APK 0.56.0 arm64 имеет versionCode 7600 (база 5600 + ABI-офсет
    // 2000 от Flutter --split-per-abi), а в update.json — базовый код 5600.
    const current = AppVersion(name: '0.56.0', code: 7600);
    final next = UpdateInfo.fromManifest(
      _manifest(version: '0.57.0', code: 5700),
      fallbackApkUrl: _apkUrl,
    );
    expect(next.isNewerThan(current), isTrue);
    expect(next.isForcedFor(current), isFalse);

    final same = UpdateInfo.fromManifest(
      _manifest(version: '0.56.0', code: 9600),
      fallbackApkUrl: _apkUrl,
    );
    expect(same.isNewerThan(current), isFalse);

    final forced = UpdateInfo.fromManifest(
      {
        ..._manifest(version: '0.57.0', code: 5700),
        'minSupportedVersionCode': 5700,
      },
      fallbackApkUrl: _apkUrl,
    );
    expect(forced.isForcedFor(current), isTrue);
  });

  test('проверка через GitHub API видит обновление при ABI-смещении versionCode', () async {
    messenger.setMockMethodCallHandler(updaterChannel, (call) async {
      switch (call.method) {
        case 'getVersion':
          return {'versionName': '0.56.0', 'versionCode': 7600};
        case 'getLastUpdateCheck':
          return 0;
        default:
          return null;
      }
    });
    const nextManifestUrl =
        'https://github.com/VitaliyGushenko/football_manager/releases/download/game-v0.57.0/update.json';
    const nextApkUrl =
        'https://github.com/VitaliyGushenko/football_manager/releases/download/game-v0.57.0/coach-career-0.57.0-arm64-v8a.apk';
    final client = MockClient((request) async {
      final url = request.url.toString();
      if (request.url.host == _apiHost) {
        return http.Response(
          jsonEncode([
            {
              'tag_name': 'game-v0.57.0',
              'draft': false,
              'assets': [
                {'name': 'update.json', 'browser_download_url': nextManifestUrl},
                {'name': 'coach-career-0.57.0-arm64-v8a.apk', 'browser_download_url': nextApkUrl},
              ],
            },
          ]),
          200,
        );
      }
      if (url.startsWith(nextManifestUrl)) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(_manifest(version: '0.57.0', code: 5700))),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final service = UpdateService(client: client, retryDelay: Duration.zero);
    addTearDown(service.dispose);

    final result = await service.check(force: true);
    expect(result.status, UpdateCheckStatus.available, reason: result.message ?? '');
    expect(result.update?.versionName, '0.57.0');
  });

  test('Atom-фолбэк видит обновление при ABI-смещении versionCode', () async {
    messenger.setMockMethodCallHandler(updaterChannel, (call) async {
      switch (call.method) {
        case 'getVersion':
          return {'versionName': '0.56.0', 'versionCode': 7600};
        case 'getLastUpdateCheck':
          return 0;
        default:
          return null;
      }
    });
    final client = MockClient((request) async {
      final url = request.url.toString();
      if (request.url.host == _apiHost) {
        return http.Response(_staleApiReleases(), 200);
      }
      if (url.contains('releases.atom')) {
        return http.Response(_atomFeed('0.57.0'), 200);
      }
      if (url.contains('game-v0.57.0/update.json')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(_manifest(version: '0.57.0', code: 5700))),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final service = UpdateService(client: client, retryDelay: Duration.zero);
    addTearDown(service.dispose);

    final result = await service.check(force: true);
    expect(result.status, UpdateCheckStatus.available, reason: result.message ?? '');
    expect(result.update?.versionName, '0.57.0');
  });

  testWidgets('открытие раздела обновлений сразу показывает доступный релиз',
      (tester) async {
    final client = MockClient((request) async {
      if (request.url.host == _apiHost) {
        return http.Response(_apiReleases(), 200);
      }
      if (request.url.toString().startsWith(_manifestUrl)) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(_manifest())),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final service = UpdateService(client: client, retryDelay: Duration.zero);
    addTearDown(service.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: UpdatesSettingsSection(
              datasetVersion: 'test',
              season: '2025/26',
              service: service,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('settings-download-update')),
      findsOneWidget,
    );
    expect(find.textContaining('0.38.0'), findsWidgets);
    expect(
      find.byKey(const ValueKey('settings-check-updates')),
      findsNothing,
    );
  });
}
