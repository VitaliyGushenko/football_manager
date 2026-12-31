import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Сервис тактильной обратной связи. Уважает пользовательский тумблер
/// «Вибрация» (хранится в `ui_feedback.json`) и молча игнорирует отсутствие
/// платформенного канала (тесты/десктоп).
class HapticsService extends ChangeNotifier {
  HapticsService._();

  static final HapticsService instance = HapticsService._();

  static const MethodChannel _storage = MethodChannel('coachcareer/storage');

  bool _enabled = true;
  bool _loaded = false;

  bool get enabled => _enabled;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final file = File('${await _baseDirectory()}${Platform.pathSeparator}ui_feedback.json');
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map && decoded['hapticsEnabled'] is bool) {
        final next = decoded['hapticsEnabled'] as bool;
        if (next != _enabled) {
          _enabled = next;
          notifyListeners();
        }
      }
    } catch (_) {
      // Повреждённый файл настроек — оставляем значения по умолчанию.
    }
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    try {
      final directory = await _baseDirectory();
      final file = File('$directory${Platform.pathSeparator}ui_feedback.json');
      Map<String, dynamic> current = const {};
      if (await file.exists()) {
        try {
          final decoded = jsonDecode(await file.readAsString());
          if (decoded is Map) current = decoded.cast<String, dynamic>();
        } catch (_) {
          current = const {};
        }
      }
      current['hapticsEnabled'] = _enabled;
      await file.writeAsString(jsonEncode(current), flush: true);
    } catch (_) {
      // Настройка останется активной до перезапуска.
    }
  }

  Future<void> selection() => _fire(HapticFeedback.selectionClick);
  Future<void> light() => _fire(HapticFeedback.lightImpact);
  Future<void> medium() => _fire(HapticFeedback.mediumImpact);
  Future<void> heavy() => _fire(HapticFeedback.heavyImpact);

  Future<void> _fire(Future<void> Function() action) async {
    if (!_enabled) return;
    try {
      await action();
    } catch (_) {
      // Платформенный канал недоступен.
    }
  }

  Future<String> _baseDirectory() async {
    String? files;
    try {
      files = await _storage.invokeMethod<String>('getFilesDir');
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
