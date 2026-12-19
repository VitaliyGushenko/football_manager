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

  /// Шифрует пароль для локального файла настроек (не хранит его открытым).
  String get passwordCipher => CloudSaveService.encodeSecret(password);

  factory CloudSaveConfig.fromJson(Map<String, dynamic> json) {
    final cipher = json['passwordCipher']?.toString();
    return CloudSaveConfig(
      baseUrl: json['baseUrl']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      password: cipher != null && cipher.isNotEmpty
          ? CloudSaveService.decodeSecret(cipher)
          : (json['password']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
        'baseUrl': baseUrl,
        'username': username,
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

  /// Обратимое шифрование пароля для локального хранения: в файле нет
  /// открытого текста пароля и он не попадает в системный бэкап.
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

  static void validateBaseUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !(uri.scheme == 'https' || uri.scheme == 'http') ||
        uri.host.isEmpty) {
      throw const CloudSaveException(ArbStrings.cloudInvalidUrl);
    }
  }

  Future<CloudSaveConfig?> loadConfig() async {
    try {
      final file = File('${await _baseDirectory()}${Platform.pathSeparator}$_configFileName');
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return null;
      final config = CloudSaveConfig.fromJson(decoded.cast<String, dynamic>());
      return config.isConfigured ? config : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveConfig(CloudSaveConfig config) async {
    if (config.isConfigured) validateBaseUrl(config.normalizedBaseUrl);
    final directory = await _baseDirectory();
    final file = File('$directory${Platform.pathSeparator}$_configFileName');
    file.writeAsStringSync(jsonEncode(config.toJson()), flush: true);
  }

  Future<void> clearConfig() async {
    try {
      final file = File('${await _baseDirectory()}${Platform.pathSeparator}$_configFileName');
      if (file.existsSync()) file.deleteSync();
    } catch (_) {
      // Нечего удалять.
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
