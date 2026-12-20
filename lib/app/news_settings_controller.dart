import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

/// Глобальные настройки контента газеты (слухи, порог трансферов, матчи
/// сильных клубов). Сохраняются в `news.json` и применяются к ленте новостей
/// и генератору материалов. Изменения применяются сразу.
class NewsSettingsController extends ChangeNotifier {
  NewsSettingsController._();

  static final NewsSettingsController instance = NewsSettingsController._();

  static const MethodChannel _channel = MethodChannel('coachcareer/storage');

  NewsPreferences _preferences = const NewsPreferences();
  bool _loaded = false;

  NewsPreferences get preferences => _preferences;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final file = File(
        '${await _baseDirectory()}${Platform.pathSeparator}news.json',
      );
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return;
      final next = NewsPreferences.fromJson(decoded.cast<String, dynamic>());
      if (next == _preferences) return;
      _preferences = next;
      notifyListeners();
    } catch (_) {
      // Повреждённый файл настроек новостей — используем значения по умолчанию.
    }
  }

  Future<void> update(NewsPreferences next) async {
    if (_preferences == next) return;
    _preferences = next;
    notifyListeners();
    await _persist();
  }

  Future<void> setShowRumors(bool value) =>
      update(_preferences.copyWith(showRumors: value));

  Future<void> setMinTransferFeeEur(int value) =>
      update(_preferences.copyWith(minTransferFeeEur: value));

  Future<void> setStrongClubsOnly(bool value) =>
      update(_preferences.copyWith(strongClubsOnly: value));

  Future<void> _persist() async {
    try {
      final directory = await _baseDirectory();
      final file = File('$directory${Platform.pathSeparator}news.json');
      await file.writeAsString(jsonEncode(_preferences.toJson()), flush: true);
    } catch (_) {
      // Нет доступа к файлу — настройки продолжат работать в памяти.
    }
  }

  void reset() {
    if (_preferences == const NewsPreferences()) return;
    _preferences = const NewsPreferences();
    notifyListeners();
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
