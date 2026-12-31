import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../haptics.dart';
import 'audio_service.dart';

/// Единая точка звукового и тактильного отклика интерфейса.
///
/// Использует только локальные OGG из `assets/audio` (без сети) и уважает
/// тумблеры «Звук интерфейса» и «Вибрация» (файл `ui_feedback.json`).
class UiFeedback extends ChangeNotifier {
  UiFeedback._();

  static final UiFeedback instance = UiFeedback._();

  static const MethodChannel _storage = MethodChannel('coachcareer/storage');

  bool _soundEnabled = true;
  bool _loaded = false;

  bool get soundEnabled => _soundEnabled;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    await HapticsService.instance.load();
    try {
      final file = File('${await _baseDirectory()}${Platform.pathSeparator}ui_feedback.json');
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map && decoded['uiSoundEnabled'] is bool) {
        final next = decoded['uiSoundEnabled'] as bool;
        if (next != _soundEnabled) {
          _soundEnabled = next;
          notifyListeners();
        }
      }
    } catch (_) {
      // Повреждённый файл — значения по умолчанию.
    }
  }

  Future<void> setSoundEnabled(bool value) async {
    if (_soundEnabled == value) return;
    _soundEnabled = value;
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
      current['uiSoundEnabled'] = _soundEnabled;
      await file.writeAsString(jsonEncode(current), flush: true);
    } catch (_) {
      // Настройка останется активной до перезапуска.
    }
  }

  /// Короткий клик навигации.
  Future<void> tap() async {
    unawaited(HapticsService.instance.selection());
    await _sound('click', 0.55);
  }

  /// Подтверждение действия.
  Future<void> confirm() async {
    unawaited(HapticsService.instance.light());
    await _sound('save', 0.45);
  }

  /// Свайп карточки/листа.
  Future<void> swipe() async {
    unawaited(HapticsService.instance.selection());
    await _sound('card', 0.5);
  }

  /// Крупное событие: гол, подписание, финал.
  Future<void> impact({bool heavy = false}) async {
    unawaited(heavy ? HapticsService.instance.heavy() : HapticsService.instance.medium());
    await _sound(heavy ? 'goal' : 'card', heavy ? 0.75 : 0.6);
  }

  /// Свисток арбитра.
  Future<void> whistle() async {
    unawaited(HapticsService.instance.medium());
    await _sound('whistle', 0.65);
  }

  /// Аплодисменты трибун.
  Future<void> applause() async {
    await _sound('crowd', 0.5);
  }

  /// «Дзынь» награды.
  Future<void> reward() async {
    unawaited(HapticsService.instance.medium());
    await _sound('save', 0.6);
  }

  Future<void> _sound(String name, double gain) async {
    if (!_soundEnabled) return;
    await AudioService.instance.playSfxScaled(name, gain);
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
