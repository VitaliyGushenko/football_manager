import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

/// Режим показа кат-сцен.
enum CutsceneMode {
  /// Только ключевые сцены (приоритет 2–3): подписания, титулы, награды,
  /// ультиматумы, прощания, дебюты.
  key,

  /// Все сцены, включая старт сезона, тоннель, возвращение после травмы.
  all,

  /// Кат-сцены выключены (остаются только решения и новости).
  off,
}

/// Настройка «Кат-сцены: Все / Ключевые / Выключить». Хранится в `cutscenes.json`
/// рядом с остальными настройками приложения.
class CutsceneSettingsController extends ChangeNotifier {
  CutsceneSettingsController._();

  static final CutsceneSettingsController instance = CutsceneSettingsController._();

  static const MethodChannel _channel = MethodChannel('coachcareer/storage');

  CutsceneMode _mode = CutsceneMode.key;
  bool _loaded = false;

  CutsceneMode get mode => _mode;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final file = File('${await _baseDirectory()}${Platform.pathSeparator}cutscenes.json');
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return;
      final next = modeFromString(decoded['mode'] as String?);
      if (next == _mode) return;
      _mode = next;
      notifyListeners();
    } catch (_) {
      // Повреждённый файл — используем режим по умолчанию.
    }
  }

  Future<void> setMode(CutsceneMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    try {
      final directory = await _baseDirectory();
      final file = File('$directory${Platform.pathSeparator}cutscenes.json');
      await file.writeAsString(jsonEncode({'mode': mode.name}), flush: true);
    } catch (_) {
      // Настройка продолжит работать в памяти.
    }
  }

  /// Показывать ли сцену с данным приоритетом в текущем режиме.
  bool allowsPriority(int priority) {
    switch (_mode) {
      case CutsceneMode.off:
        return false;
      case CutsceneMode.all:
        return true;
      case CutsceneMode.key:
        return priority >= 2;
    }
  }

  bool allows(CutsceneCue cue) => allowsPriority(cue.priority);

  void reset() {
    if (_mode == CutsceneMode.key) return;
    _mode = CutsceneMode.key;
    notifyListeners();
  }

  static CutsceneMode modeFromString(String? value) {
    switch (value) {
      case 'all':
        return CutsceneMode.all;
      case 'off':
        return CutsceneMode.off;
      default:
        return CutsceneMode.key;
    }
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
    final directory = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}coach_career',
    );
    directory.createSync(recursive: true);
    return directory.path;
  }
}
