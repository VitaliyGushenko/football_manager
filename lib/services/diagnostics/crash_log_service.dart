import 'dart:io';

import 'package:flutter/services.dart';

/// Локальный журнал ошибок: пишет необработанные исключения и сбои
/// Flutter в `diagnostics/crash.log` во внутренней директории приложения.
/// Нужен, чтобы диагностировать проблемы в release-сборке (debugPrint там
/// недоступен), не добавляя сетевых зависимостей и сторонних SDK.
class CrashLogService {
  const CrashLogService._();

  static const MethodChannel _channel = MethodChannel('coachcareer/storage');
  static const String _dirName = 'diagnostics';
  static const String _fileName = 'crash.log';
  static const int maxBytes = 200 * 1024;
  static const int _maxRecordLength = 8000;

  static Future<File?> _logFile() async {
    String? base;
    try {
      base = await _channel.invokeMethod<String>('getFilesDir');
    } on PlatformException {
      base = null;
    } on MissingPluginException {
      base = null;
    }
    final root = (base == null || base.isEmpty) ? Directory.systemTemp.path : base;
    final dir = Directory('$root${Platform.pathSeparator}$_dirName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}${Platform.pathSeparator}$_fileName');
  }

  /// Записывает ошибку с меткой времени и контекстом. Никогда не бросает
  /// исключений: логирование не должно ронять приложение.
  static Future<void> record(Object error, StackTrace? stack, {String context = ''}) async {
    try {
      final file = await _logFile();
      if (file == null) return;
      final now = DateTime.now().toUtc().toIso8601String();
      final buffer = StringBuffer()
        ..writeln('[$now]${context.isEmpty ? '' : ' ($context)'} $error');
      if (stack != null) buffer.writeln(stack.toString().trimRight());
      var text = buffer.toString();
      if (text.length > _maxRecordLength) {
        text = '${text.substring(0, _maxRecordLength)}…\n';
      }
      var existing = '';
      try {
        if (await file.exists()) existing = await file.readAsString();
      } catch (_) {
        existing = '';
      }
      var combined = '$existing$text';
      if (combined.length > maxBytes) {
        combined = combined.substring(combined.length - maxBytes);
      }
      final temp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
      await temp.writeAsString(combined, flush: true);
      try {
        await temp.rename(file.path);
      } catch (_) {
        if (await file.exists()) await file.delete();
        await temp.rename(file.path);
      }
    } catch (_) {
      // Журнал ошибок не должен приводить к новым ошибкам.
    }
  }

  static Future<String> read() async {
    try {
      final file = await _logFile();
      if (file == null || !await file.exists()) return '';
      return await file.readAsString();
    } catch (_) {
      return '';
    }
  }

  static Future<void> clear() async {
    try {
      final file = await _logFile();
      if (file != null && await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Нечего очищать.
    }
  }
}
