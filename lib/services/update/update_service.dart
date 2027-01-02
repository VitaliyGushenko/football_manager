import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'update_models.dart';

import '../../l10n/arb_consts.dart';
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UpdateCancelled implements Exception {
  const UpdateCancelled();
}

class _HttpStatusUpdateException extends UpdateException {
  const _HttpStatusUpdateException(this.statusCode, super.message);

  final int statusCode;
}

/// Проверка и загрузка обновлений через GitHub Releases.
///
/// Механизм повторяет `geopolitic`: GitHub API, резервная лента releases.atom,
/// кэш APK, системный установщик, обязательная проверка SHA-256 и отдельный
/// `update.json` в ассетах релиза.
class UpdateService {
  UpdateService({
    http.Client? client,
    this.rolloutSeed,
    this.extraAllowedHosts = const {},
    this.abiOverride,
    this.retryDelay = const Duration(milliseconds: 400),
  }) : _client = client ?? http.Client();

  /// Необязательный идентификатор устройства/установки для rollout-гейта.
  final String? rolloutSeed;

  /// Пауза перед повтором запроса при временной ошибке сети/сервера.
  final Duration retryDelay;

  /// Принудительный выбор ABI (для тестов); по умолчанию — `Abi.current()`.
  final String? abiOverride;

  /// ABI устройства в именах вариантов APK (`arm64-v8a`, `armeabi-v7a`, ...).
  String? _deviceAbi() {
    if (abiOverride != null) return abiOverride;
    if (!Platform.isAndroid) return null;
    final abi = Abi.current();
    if (abi == Abi.androidArm64) return 'arm64-v8a';
    if (abi == Abi.androidArm) return 'armeabi-v7a';
    if (abi == Abi.androidX64) return 'x86_64';
    if (abi == Abi.androidIA32) return 'x86';
    if (abi == Abi.androidRiscv64) return 'riscv64';
    return null;
  }

  /// Дополнительные домены для тестов; в проде пусто, поэтому `example.test`
  /// и подобные хосты не принимаются.
  final Set<String> extraAllowedHosts;

  static const String owner = 'VitaliyGushenko';
  static const String repo = 'football_manager';
  static const String tagPrefix = 'game-v';
  static const String assetPrefix = 'coach-career';
  static const Duration checkInterval = Duration(hours: 24);
  static const String _channelName = 'coachcareer/updater';
  static const MethodChannel _channel = MethodChannel(_channelName);

  final http.Client _client;

  String get releasesPage => 'https://github.com/$owner/$repo/releases';

  Future<AppVersion> currentVersion() async {
    try {
      final value = await _channel.invokeMethod<dynamic>('getVersion');
      return AppVersion.fromChannel(value);
    } on PlatformException {
      return const AppVersion(name: '0.0.0', code: 0);
    } on MissingPluginException {
      return const AppVersion(name: '0.0.0', code: 0);
    }
  }

  Future<UpdateCheckResult> check({bool force = false, bool allowBeta = false}) async {
    final current = await currentVersion();

    if (!force) {
      final last = await _lastCheck();
      if (last != null && DateTime.now().difference(last) < checkInterval) {
        return UpdateCheckResult(status: UpdateCheckStatus.skipped, current: current);
      }
    }

    try {
      final update = await _fetchLatest(
        allowBeta: allowBeta,
        current: current,
      );
      await _markChecked();
      if (update == null) {
        return UpdateCheckResult(status: UpdateCheckStatus.upToDate, current: current);
      }
      if (update.isBeta && !allowBeta) {
        return UpdateCheckResult(status: UpdateCheckStatus.upToDate, current: current);
      }
      if (update.isNewerThan(current)) {
        final forced = update.isForcedFor(current);
        final included = forced ||
            update.isIncludedInRollout(
              rolloutSeed ?? '${current.name}:${current.baseVersionCode}',
            );
        if (!included) {
          return UpdateCheckResult(
            status: UpdateCheckStatus.upToDate,
            current: current,
            message: ArbStrings.ui_1212((update.versionName)),
          );
        }
        return UpdateCheckResult(status: UpdateCheckStatus.available, current: current, update: update);
      }
      return UpdateCheckResult(status: UpdateCheckStatus.upToDate, current: current);
    } catch (error) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        current: current,
        message: _humanError(error),
      );
    }
  }

  Future<UpdateInfo?> _fetchLatest({
    required bool allowBeta,
    required AppVersion current,
  }) async {
    Object? apiError;
    UpdateInfo? fromApi;
    try {
      fromApi = await _fetchFromApi(allowBeta: allowBeta);
    } catch (error) {
      apiError = error;
    }
    if (fromApi != null && fromApi.isNewerThan(current)) {
      return fromApi;
    }
    // API мог вернуть закэшированный старый список (у GitHub API
    // cache-control: max-age=60). Если в нём нет версии новее установленной,
    // дополнительно проверяем Atom-ленту, которая не отдаёт старый список.
    try {
      final fromAtom = await _fetchFromAtom(
        allowBeta: allowBeta,
        current: current,
      );
      if (fromAtom == null) return fromApi;
      if (fromApi == null ||
          fromAtom.versionCode > fromApi.versionCode ||
          (fromAtom.versionCode == fromApi.versionCode &&
              compareVersions(fromAtom.versionName, fromApi.versionName) > 0)) {
        return fromAtom;
      }
      return fromApi;
    } catch (error) {
      if (fromApi != null) return fromApi;
      if (apiError != null) {
        throw UpdateException('${_humanError(apiError)}; ${_humanError(error)}');
      }
      rethrow;
    }
  }

  Future<UpdateInfo?> _fetchFromApi({required bool allowBeta}) async {
    final baseUri = Uri.parse(
      'https://api.github.com/repos/$owner/$repo/releases?per_page=20',
    );
    // Уникальный URL с первой попытки: обходит кэш GitHub API и прокси.
    final uri = Uri.parse(_withCacheBuster(baseUri.toString()));
    final response = await _getWithRetry(uri, headers: _jsonHeaders);
    if (response.statusCode != 200) {
      if (response.statusCode == 403 || response.statusCode == 429) {
        throw const UpdateException(ArbStrings.ui_892);
      }
      throw UpdateException(ArbStrings.ui_1213((response.statusCode)));
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) {
      throw const UpdateException(ArbStrings.ui_893);
    }
    final candidates = <_ReleaseCandidate>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      if (item['draft'] == true) continue;
      final tag = item['tag_name']?.toString() ?? '';
      if (!tag.startsWith(tagPrefix)) continue;
      final version = tag.substring(tagPrefix.length);
      if (version.isEmpty) continue;
      String? manifestUrl;
      String? apkUrl;
      final assets = item['assets'];
      if (assets is List) {
        for (final asset in assets) {
          if (asset is! Map) continue;
          final name = asset['name']?.toString() ?? '';
          final url = asset['browser_download_url']?.toString();
          if (url == null || url.isEmpty) continue;
          if (name == 'update.json') manifestUrl = url;
          if (name.toLowerCase().endsWith('.apk')) apkUrl = url;
        }
      }
      if (apkUrl != null) {
        candidates.add(_ReleaseCandidate(version: version, manifestUrl: manifestUrl, apkUrl: apkUrl));
      }
    }
    candidates.sort((a, b) => compareVersions(b.version, a.version));
    for (final candidate in candidates) {
      final manifestUrl = candidate.manifestUrl;
      if (manifestUrl == null) continue;
      if (!UpdateInfo.isAllowedApkUrl(manifestUrl, extraHosts: extraAllowedHosts)) continue;
      final manifest = await _getText(manifestUrl);
      final info = UpdateInfo.tryParse(
        manifest,
        fallbackApkUrl: candidate.apkUrl,
        fallbackVersion: candidate.version,
        extraHosts: extraAllowedHosts,
      );
      if (info == null || info.versionName.isEmpty) {
        throw const UpdateException(ArbStrings.ui_893);
      }
      // Пропускаем только явно помеченный beta-релиз; ошибки загрузки
      // нового манифеста не должны молча откатывать на старый stable.
      if (info.isBeta && !allowBeta) continue;
      return info;
    }
    return null;
  }

  Future<UpdateInfo?> _fetchFromAtom({
    required bool allowBeta,
    required AppVersion current,
  }) async {
    final response = await _getWithRetry(
      Uri.parse('https://github.com/$owner/$repo/releases.atom'),
      headers: _defaultHeaders,
    );
    if (response.statusCode != 200) {
      throw UpdateException(ArbStrings.ui_1214((response.statusCode)));
    }
    final matches = RegExp(r'releases/tag/game-v([0-9][0-9.]*)')
        .allMatches(response.body)
        .map((match) => match.group(1)!)
        .toSet()
        .toList();
    if (matches.isEmpty) {
      throw const UpdateException(ArbStrings.ui_894);
    }
    matches.sort((a, b) => compareVersions(b, a));
    // Перебираем релизы от новых к старым: если последний релиз — beta,
    // стабильный пользователь должен получить предыдущий stable, а не
    // «обновлений нет».
    for (final version in matches) {
      // Лента GitHub отдаёт и теги, для которых релиз ещё не опубликован
      // (например, workflow сборки упал или ещё идёт). Такие записи не новее
      // установленной версии и без update.json — их нужно пропускать.
      // Сравниваем именно versionName: versionCode установленного APK из
      // --split-per-abi смещён на ABI-офсет и не сопоставим с базовым кодом.
      if (compareVersions(version, current.name) <= 0) continue;
      final tag = '$tagPrefix$version';
      final base = 'https://github.com/$owner/$repo/releases/download/$tag';
      final String manifest;
      try {
        manifest = await _getText('$base/update.json');
      } on _HttpStatusUpdateException catch (error) {
        // 404 у тега — обычная ситуация для тега без опубликованных
        // ассетов; пробуем следующий, более старый релиз.
        if (error.statusCode == 404) continue;
        rethrow;
      }
      final info = UpdateInfo.tryParse(
        manifest,
        fallbackApkUrl: '$base/$assetPrefix-$version.apk',
        fallbackVersion: version,
        extraHosts: extraAllowedHosts,
      );
      if (info == null || info.versionName.isEmpty) {
        throw const UpdateException(ArbStrings.ui_893);
      }
      if (info.isBeta && !allowBeta) continue;
      return info;
    }
    return null;
  }

  Future<String> _getText(String url) async {
    final response = await _getWithRetry(
      Uri.parse(url),
      headers: _defaultHeaders,
    );
    if (response.statusCode != 200) {
      throw _HttpStatusUpdateException(
        response.statusCode,
        ArbStrings.ui_1215((response.statusCode), (url)),
      );
    }
    return utf8.decode(response.bodyBytes);
  }

  Future<http.Response> _getWithRetry(
    Uri uri, {
    required Map<String, String> headers,
    int maxAttempts = 2,
  }) async {
    Object? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      final requestUri = attempt == 1
          ? uri
          : Uri.parse(_withCacheBuster(uri.toString()));
      try {
        final response = await _client
            .get(requestUri, headers: headers)
            .timeout(const Duration(seconds: 15));
        final retryable = response.statusCode == 404 ||
            response.statusCode == 429 ||
            response.statusCode >= 500;
        if (retryable && attempt < maxAttempts) {
          await Future<void>.delayed(retryDelay);
          continue;
        }
        return response;
      } on TimeoutException catch (error) {
        lastError = error;
      } on http.ClientException catch (error) {
        lastError = error;
      } on IOException catch (error) {
        lastError = error;
      }
      if (attempt < maxAttempts) {
        await Future<void>.delayed(retryDelay);
        continue;
      }
      throw lastError;
    }
    throw const UpdateException(ArbStrings.ui_801);
  }

  String _withCacheBuster(String url) {
    final uri = Uri.parse(url);
    return uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        't': DateTime.now().millisecondsSinceEpoch.toString(),
      },
    ).toString();
  }

  /// Скачивает APK в cacheDir/updates и проверяет размер и SHA-256.
  Future<File> download(
    UpdateInfo update, {
    void Function(double progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    // Split-per-abi: под устройство выбирается APK нужной архитектуры;
    // старые манифесты без variants используют основной APK.
    final target = update.forAbi(_deviceAbi());
    final expectedSha = target.sha256.trim().toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedSha)) {
      throw const UpdateException(ArbStrings.ui_896);
    }
    // APK скачивается только с доверенных HTTPS-доменов GitHub.
    if (!UpdateInfo.isAllowedApkUrl(target.apkUrl, extraHosts: extraAllowedHosts)) {
      throw const UpdateException(ArbStrings.ui_896);
    }
    if (!RegExp(r'^[A-Za-z0-9._-]+\.apk$').hasMatch(target.assetName)) {
      throw const UpdateException(ArbStrings.ui_896);
    }
    final directory = await _updatesDirectory();
    await for (final entity in directory.list()) {
      if (entity is File) {
        await entity.delete();
      }
    }
    final file = File('${directory.path}${Platform.pathSeparator}${target.assetName}');
    final response = await _sendDownload(Uri.parse(target.apkUrl));
    if (response.statusCode != 200) {
      throw UpdateException(ArbStrings.ui_1216((response.statusCode)));
    }
    final total = response.contentLength ?? target.sizeBytes;
    var received = 0;
    final sink = file.openWrite();
    try {
      await for (final chunk in response.stream) {
        if (isCancelled?.call() == true) {
          throw const UpdateCancelled();
        }
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress?.call((received / total).clamp(0.0, 1.0));
        }
      }
    } catch (_) {
      await sink.flush();
      await sink.close();
      if (await file.exists()) await file.delete();
      rethrow;
    }
    await sink.flush();
    await sink.close();

    if (received < 10000) {
      await file.delete();
      throw const UpdateException(ArbStrings.ui_897);
    }
    if (target.sizeBytes > 0 && received != target.sizeBytes) {
      await file.delete();
      throw UpdateException(ArbStrings.ui_1217((target.sizeBytes), (received)));
    }
    final actual = (await sha256.bind(file.openRead()).first).toString();
    if (actual.toLowerCase() != expectedSha) {
      await file.delete();
      throw const UpdateException(ArbStrings.ui_898);
    }
    return file;
  }

  /// Скачивание APK с ручной обработкой редиректов: каждый следующий хоп
  /// (включая итоговый CDN-адрес) проверяется по тому же allowlist, что и
  /// исходный URL, чтобы релиз-ссылка не могла увести загрузку на чужой хост.
  Future<http.StreamedResponse> _sendDownload(Uri start) async {
    var uri = start;
    for (var hop = 0; hop < 6; hop++) {
      if (!UpdateInfo.isAllowedApkUrl(uri.toString(), extraHosts: extraAllowedHosts)) {
        throw const UpdateException(ArbStrings.ui_896);
      }
      final request = http.Request('GET', uri)
        ..headers['User-Agent'] = 'coach-career-android'
        ..followRedirects = false;
      final response = await _client.send(request).timeout(const Duration(seconds: 30));
      const redirectCodes = {301, 302, 303, 307, 308};
      if (!redirectCodes.contains(response.statusCode)) {
        return response;
      }
      final location = response.headers['location'];
      await response.stream.drain<void>();
      if (location == null || location.isEmpty) {
        throw UpdateException(ArbStrings.ui_1216((response.statusCode)));
      }
      uri = uri.resolve(location);
    }
    throw const UpdateException(ArbStrings.ui_896);
  }

  Future<void> install(File file) async {
    if (!await canInstall()) {
      await openInstallPermission();
      throw const UpdateException(
        ArbStrings.ui_899,
      );
    }
    await _channel.invokeMethod<void>('installApk', {'path': file.path});
  }

  Future<bool> canInstall() async {
    try {
      return await _channel.invokeMethod<bool>('canInstall') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> openInstallPermission() async {
    try {
      await _channel.invokeMethod<void>('openInstallPermission');
    } on PlatformException {
      // Пользователь вернётся в приложение и повторит установку.
    } on MissingPluginException {
      // Не на Android — ничего не делаем.
    }
  }

  Future<void> openReleasesPage() async {
    try {
      await _channel.invokeMethod<void>('openUrl', {'url': releasesPage});
    } on PlatformException {
      // Ничего не делаем.
    } on MissingPluginException {
      // Не на Android — ничего не делаем.
    }
  }

  Future<Directory> _updatesDirectory() async {
    String? cache;
    try {
      cache = await _channel.invokeMethod<String>('getCacheDir');
    } on PlatformException {
      cache = null;
    } on MissingPluginException {
      cache = null;
    }
    final base = cache ?? Directory.systemTemp.path;
    final directory = Directory('$base${Platform.pathSeparator}updates');
    await directory.create(recursive: true);
    return directory;
  }

  Future<DateTime?> _lastCheck() async {
    try {
      final millis = await _channel.invokeMethod<int>('getLastUpdateCheck') ?? 0;
      if (millis <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(millis);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> _markChecked() async {
    try {
      await _channel.invokeMethod<void>('setLastUpdateCheck', {
        'millis': DateTime.now().millisecondsSinceEpoch,
      });
    } on PlatformException {
      // Не критично.
    } on MissingPluginException {
      // Не критично.
    }
  }

  static const Map<String, String> _jsonHeaders = {
    'Accept': 'application/vnd.github+json',
    'User-Agent': 'coach-career-android',
    'Cache-Control': 'no-cache',
    'Pragma': 'no-cache',
  };

  static const Map<String, String> _defaultHeaders = {
    'User-Agent': 'coach-career-android',
    'Cache-Control': 'no-cache',
    'Pragma': 'no-cache',
  };

  static String _humanError(Object error) {
    if (error is UpdateException) return error.message;
    if (error is TimeoutException) return ArbStrings.ui_900;
    if (error is SocketException) return ArbStrings.ui_901;
    return error.toString();
  }

  void dispose() {
    _client.close();
  }
}

class _ReleaseCandidate {
  const _ReleaseCandidate({required this.version, required this.manifestUrl, required this.apkUrl});

  final String version;
  final String? manifestUrl;
  final String apkUrl;
}
