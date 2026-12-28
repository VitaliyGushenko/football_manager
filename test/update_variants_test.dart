import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/services/update/update_models.dart';
import 'package:footballmanager/services/update/update_service.dart';
import 'package:http/http.dart' as http;

class _RecordingClient extends http.BaseClient {
  _RecordingClient(this.bytes);

  final List<int> bytes;
  final List<Uri> urls = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    urls.add(request.url);
    return http.StreamedResponse(
      Stream<List<int>>.fromIterable([bytes]),
      200,
      contentLength: bytes.length,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storageChannel = MethodChannel('coachcareer/storage');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('coach_career_variants_');
    messenger.setMockMethodCallHandler(storageChannel, (call) async {
      if (call.method == 'getFilesDir') return tempDir.path;
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(storageChannel, null);
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Map<String, dynamic> manifest({
    required String arm64Sha,
    required String armV7Sha,
  }) =>
      {
        'versionName': '0.38.0',
        'versionCode': 3800,
        'apkAsset': 'coach-career-0.38.0-arm64-v8a.apk',
        'apkUrl': 'https://github.com/VitaliyGushenko/football_manager/releases/download/game-v0.38.0/coach-career-0.38.0-arm64-v8a.apk',
        'sha256': arm64Sha,
        'sizeBytes': 12000,
        'channel': 'stable',
        'variants': {
          'arm64-v8a': {
            'apkAsset': 'coach-career-0.38.0-arm64-v8a.apk',
            'apkUrl': 'https://github.com/VitaliyGushenko/football_manager/releases/download/game-v0.38.0/coach-career-0.38.0-arm64-v8a.apk',
            'sha256': arm64Sha,
            'sizeBytes': 12000,
          },
          'armeabi-v7a': {
            'apkAsset': 'coach-career-0.38.0-armeabi-v7a.apk',
            'apkUrl': 'https://github.com/VitaliyGushenko/football_manager/releases/download/game-v0.38.0/coach-career-0.38.0-armeabi-v7a.apk',
            'sha256': armV7Sha,
            'sizeBytes': 11000,
          },
          // Недоверенный домен должен игнорироваться.
          'x86_64': {
            'apkAsset': 'evil.apk',
            'apkUrl': 'https://evil.example/evil.apk',
            'sha256': arm64Sha,
            'sizeBytes': 10000,
          },
        },
      };

  test('варианты APK: выбор по ABI, алиасы и fallback на основной APK', () {
    final arm64Sha = 'a' * 64;
    final armV7Sha = 'b' * 64;
    final info = UpdateInfo.fromManifest(
      manifest(arm64Sha: arm64Sha, armV7Sha: armV7Sha),
      fallbackApkUrl: 'https://github.com/fallback.apk',
    );
    expect(info.variants.keys, containsAll(['arm64-v8a', 'armeabi-v7a']));
    expect(info.variants.containsKey('x86_64'), isFalse);

    final v7 = info.forAbi('armeabi-v7a');
    expect(v7.assetName, 'coach-career-0.38.0-armeabi-v7a.apk');
    expect(v7.sha256, armV7Sha);
    expect(v7.sizeBytes, 11000);
    expect(v7.apkUrl, endsWith('armeabi-v7a.apk'));

    expect(info.forAbi('arm').assetName, 'coach-career-0.38.0-armeabi-v7a.apk');
    expect(info.forAbi('arm64').assetName, 'coach-career-0.38.0-arm64-v8a.apk');
    expect(info.forAbi('x64').assetName, info.assetName, reason: 'недоверенный вариант пропущен — основной APK');
    expect(info.forAbi(null).assetName, info.assetName);

    // Сериализация вариантов.
    final roundTrip = UpdateInfo.fromManifest(
      manifest(arm64Sha: arm64Sha, armV7Sha: armV7Sha),
      fallbackApkUrl: 'https://github.com/fallback.apk',
    );
    expect(jsonEncode(roundTrip.variants.keys.toList()), jsonEncode(info.variants.keys.toList()));
  });

  test('обновление скачивает APK под архитектуру устройства и проверяет его SHA-256', () async {
    final bytes = List<int>.generate(11000, (index) => index % 251);
    final armV7Sha = sha256.convert(bytes).toString();
    final info = UpdateInfo.fromManifest(
      manifest(arm64Sha: 'a' * 64, armV7Sha: armV7Sha),
      fallbackApkUrl: 'https://github.com/fallback.apk',
    );
    final client = _RecordingClient(bytes);
    final service = UpdateService(client: client, abiOverride: 'armeabi-v7a');
    final file = await service.download(info);
    expect(client.urls.single.path, endsWith('coach-career-0.38.0-armeabi-v7a.apk'));
    expect(await file.exists(), isTrue);
    expect(file.path, endsWith('coach-career-0.38.0-armeabi-v7a.apk'));
    expect(await file.length(), bytes.length);

    // Для другой архитектуры — другой URL и другой (неподходящий) хэш → ошибка.
    final wrongClient = _RecordingClient(bytes);
    final wrongService = UpdateService(client: wrongClient, abiOverride: 'arm64-v8a');
    await expectLater(wrongService.download(info), throwsA(isA<UpdateException>()));
    expect(wrongClient.urls.single.path, endsWith('arm64-v8a.apk'));
  });
}
