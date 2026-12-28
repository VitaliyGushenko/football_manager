import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../l10n/arb_consts.dart';
class CloudSaveException implements Exception {
  const CloudSaveException(this.message);

  final String message;

  @override
  String toString() => message;
}

class CloudSaveConfig {
  const CloudSaveConfig({
    required this.baseUrl,
    required this.username,
    required this.password,
  });

  final String baseUrl;
  final String username;
  final String password;

  bool get isConfigured => baseUrl.trim().isNotEmpty && username.trim().isNotEmpty;

  String get normalizedBaseUrl => baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');

  /// Устаревшее обфусцированное представление пароля. Используется только как
  /// fallback на платформах без Android Keystore (тесты/desktop) и для чтения
  /// старых конфигов; на Android пароль хранится в Keystore (см.
  /// [CloudSaveService]).
  String get passwordCipher => CloudSaveService.encodeSecret(password);

  factory CloudSaveConfig.fromJson(Map<String, dynamic> json, {String? passwordOverride}) {
    final cipher = json['passwordCipher']?.toString();
    final fallback = cipher != null && cipher.isNotEmpty
        ? CloudSaveService.decodeSecret(cipher)
        : (json['password']?.toString() ?? '');
    return CloudSaveConfig(
      baseUrl: json['baseUrl']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      password: passwordOverride ?? fallback,
    );
  }

  /// JSON без пароля: на Android секрет пишется в Keystore-хранилище
  /// (`CloudSaveService._writeSecret`), в файле остаются только адрес и логин.
  Map<String, dynamic> toJson() => {
        'baseUrl': baseUrl,
        'username': username,
      };

  Map<String, dynamic> toLegacyFallbackJson() => {
        ...toJson(),
        'passwordCipher': passwordCipher,
      };
}

/// Опциональное облачное резервное копирование сохранений по WebDAV
/// (Nextcloud, Яндекс.Диск, собственный сервер и т.п.). Слот выгружается
/// переносимым кодом `CCSAVE1:<gzip+base64>` в файл
/// `<baseUrl>/coach-career-slot-<slot>.ccsave`.
class CloudSaveService {
  CloudSaveService({http.Client? client}) : _client = client ?? http.Client();

  static const MethodChannel _channel = MethodChannel('coachcareer/storage');
  static const String _configFileName = 'cloud_save.json';
  static const Duration _timeout = Duration(seconds: 20);

  final http.Client _client;

  static const String _cipherPrefix = 'enc1:';
  static const String _cipherKey = 'coach-career-webdav-secret-v1';
  static const String _passwordSecretKey = 'webdav_password';
  static const int maxDownloadBytes = 16 * 1024 * 1024;

  /// Обфускация пароля для fallback-хранилища (платформы без Android Keystore:
  /// тесты, desktop). Не является шифрованием; на Android пароль хранится
  /// в Keystore через `putSecret`/`getSecret`.
  static String encodeSecret(String value) {
    if (value.isEmpty) return '';
    final key = utf8.encode(_cipherKey);
    final data = utf8.encode(value);
    final out = List<int>.generate(
      data.length,
      (i) => data[i] ^ key[i % key.length],
    );
    return '$_cipherPrefix${base64Encode(out)}';
  }

  static String decodeSecret(String value) {
    if (!value.startsWith(_cipherPrefix)) return value;
    try {
      final data = base64Decode(value.substring(_cipherPrefix.length));
      final key = utf8.encode(_cipherKey);
      final out = List<int>.generate(
        data.length,
        (i) => data[i] ^ key[i % key.length],
      );
      return utf8.decode(out);
    } catch (_) {
      return '';
    }
  }

  /// WebDAV работает только по HTTPS: Basic Auth по открытому HTTP передаёт
  /// логин и пароль в открытом виде.
  static void validateBaseUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const CloudSaveException(ArbStrings.cloudInvalidUrl);
    }
  }

  Future<CloudSaveConfig?> loadConfig() async {
    try {
      final file = File('${await _baseDirectory()}${Platform.pathSeparator}$_configFileName');
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return null;
      final secure = await _readSecret();
      final config = CloudSaveConfig.fromJson(
        decoded.cast<String, dynamic>(),
        passwordOverride: secure,
      );
      return config.isConfigured ? config : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveConfig(CloudSaveConfig config) async {
    if (config.isConfigured) validateBaseUrl(config.normalizedBaseUrl);
    final directory = await _baseDirectory();
    final file = File('$directory${Platform.pathSeparator}$_configFileName');
    final storedSecurely = await _writeSecret(config.password);
    _writeAtomically(
      file,
      jsonEncode(storedSecurely ? config.toJson() : config.toLegacyFallbackJson()),
    );
  }

  Future<void> clearConfig() async {
    try {
      final file = File('${await _baseDirectory()}${Platform.pathSeparator}$_configFileName');
      if (file.existsSync()) file.deleteSync();
    } catch (_) {
      // Нечего удалять.
    }
    await _deleteSecret();
  }

  /// Атомарная запись через временный файл и rename (синхронно, как и
  /// остальные локальные настройки: файл крошечный, а sync-I/O гарантирует
  /// завершение внутри widget-тестов и не зависит от планировщика).
  void _writeAtomically(File file, String content) {
    final temp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    temp.writeAsStringSync(content, flush: true);
    try {
      temp.renameSync(file.path);
    } catch (_) {
      if (file.existsSync()) file.deleteSync();
      temp.renameSync(file.path);
    }
  }

  /// Пишет пароль в защищённое хранилище. На Android это Keystore (AES/GCM),
  /// канал возвращает `true`; если канал недоступен (тесты/desktop), пароль
  /// сохраняется обфусцированным в самом файле настроек.
  Future<bool> _writeSecret(String value) async {
    if (value.isEmpty) {
      await _deleteSecret();
      return true;
    }
    try {
      final ok = await _channel.invokeMethod<bool>('putSecret', {
        'key': _passwordSecretKey,
        'value': value,
      });
      return ok == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<String?> _readSecret() async {
    try {
      final value = await _channel.invokeMethod<String>('getSecret', {
        'key': _passwordSecretKey,
      });
      return value;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> _deleteSecret() async {
    try {
      await _channel.invokeMethod<void>('deleteSecret', {'key': _passwordSecretKey});
    } on PlatformException {
      // Не критично.
    } on MissingPluginException {
      // Не критично.
    }
  }

  Uri slotUri(CloudSaveConfig config, int slot) {
    validateBaseUrl(config.normalizedBaseUrl);
    return Uri.parse('${config.normalizedBaseUrl}/coach-career-slot-$slot.ccsave');
  }

  Map<String, String> _headers(CloudSaveConfig config) {
    final token = base64Encode(utf8.encode('${config.username}:${config.password}'));
    return {
      'Authorization': 'Basic $token',
      'Content-Type': 'text/plain; charset=utf-8',
    };
  }

  Future<void> upload({
    required CloudSaveConfig config,
    required int slot,
    required String code,
  }) async {
    if (!config.isConfigured) {
      throw const CloudSaveException(ArbStrings.ui_888);
    }
    final response = await _client
        .put(slotUri(config, slot), headers: _headers(config), body: code)
        .timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CloudSaveException(ArbStrings.ui_1205((response.statusCode)));
    }
  }

  Future<String?> download({
    required CloudSaveConfig config,
    required int slot,
  }) async {
    if (!config.isConfigured) {
      throw const CloudSaveException(ArbStrings.ui_888);
    }
    final response =
        await _client.get(slotUri(config, slot), headers: _headers(config)).timeout(_timeout);
    if (response.statusCode == 404) return null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CloudSaveException(ArbStrings.ui_1205((response.statusCode)));
    }
    if (response.bodyBytes.length > maxDownloadBytes) {
      throw const CloudSaveException(ArbStrings.ui_891);
    }
    return utf8.decode(response.bodyBytes);
  }

  /// Проверяет доступность WebDAV-папки (OPTIONS/PROPFIND без изменения файлов).
  Future<bool> testConnection(CloudSaveConfig config) async {
    if (!config.isConfigured) {
      throw const CloudSaveException(ArbStrings.ui_888);
    }
    validateBaseUrl(config.normalizedBaseUrl);
    final base = Uri.parse('${config.normalizedBaseUrl}/');
    final request = http.Request('OPTIONS', base);
    request.headers.addAll(_headers(config));
    final response = await _client.send(request).timeout(_timeout);
    await response.stream.drain<void>();
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw CloudSaveException(ArbStrings.ui_1206((response.statusCode)));
    }
    if (response.statusCode >= 500) {
      throw CloudSaveException(ArbStrings.ui_1207((response.statusCode)));
    }
    return true;
  }

  Future<String> _baseDirectory() async {
    String? files;
    try {
      files = await _channel.invokeMethod<String>('getFilesDir');
    } on PlatformException {
      files = null;
    } on MissingPluginException {
      files = null;
    }
    if (files != null && files.isNotEmpty) return files;
    final directory = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}coach_career');
    directory.createSync(recursive: true);
    return directory.path;
  }
}
