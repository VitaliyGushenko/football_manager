import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Активная палитра оформления. Выбор применяется ко всему интерфейсу,
/// сохраняется в `theme.json` и может следовать системной яркости
/// (тёмная/светлая тема устройства).
class AppThemeController extends ChangeNotifier {
  AppThemeController._();

  static final AppThemeController instance = AppThemeController._();

  static const MethodChannel _channel = MethodChannel('coachcareer/storage');

  int _index = 0;
  bool _followSystem = false;
  bool _loadStarted = false;

  int get index => _index;
  bool get followSystem => _followSystem;

  AppPalette get theme => AppThemes.all[_index];

  Future<void> load({Brightness? brightness}) async {
    if (_loadStarted) return;
    _loadStarted = true;
    try {
      final file = File('${await _baseDirectory()}${Platform.pathSeparator}theme.json');
      if (!await file.exists()) {
        if (_followSystem) _applyBrightness(brightness ?? Brightness.dark, notify: false);
        return;
      }
      final decoded = jsonDecode(await file.readAsString());
      final map = decoded is Map ? decoded : const <String, dynamic>{};
      _followSystem = map['followSystem'] == true;
      if (_followSystem) {
        _applyBrightness(brightness ?? Brightness.dark, notify: false);
        return;
      }
      final rawId = map['themeId']?.toString();
      final id = AppThemes.normalizeId(rawId ?? '');
      final savedIndex = AppThemes.all.indexWhere((item) => item.id == id);
      if (savedIndex >= 0 && savedIndex != _index) {
        _index = savedIndex;
        AppColors.applyPalette(AppThemes.all[_index]);
        notifyListeners();
      }
    } catch (_) {
      // Повреждённый файл темы — стартуем с темы по умолчанию.
    }
  }

  Future<void> select(String id) async {
    final normalized = AppThemes.normalizeId(id);
    final nextIndex = AppThemes.all.indexWhere((item) => item.id == normalized);
    if (nextIndex < 0) return;
    final changed = nextIndex != _index || _followSystem;
    if (!changed) return;
    _followSystem = false;
    _index = nextIndex;
    AppColors.applyPalette(AppThemes.all[_index]);
    notifyListeners();
    await _persist();
  }

  /// Включает/выключает следование системной яркости. При включении сразу
  /// подбирает подходящую светлую или тёмную палитру.
  Future<void> setFollowSystem(bool value, {Brightness? brightness}) async {
    final changed = _followSystem != value;
    _followSystem = value;
    if (value) {
      _applyBrightness(brightness ?? Brightness.dark, notify: changed);
    } else if (changed) {
      notifyListeners();
    } else {
      return;
    }
    await _persist();
  }

  /// Реакция на смену системной темы во время работы приложения.
  void onBrightnessChanged(Brightness brightness) {
    if (!_followSystem) return;
    _applyBrightness(brightness);
  }

  void _applyBrightness(Brightness brightness, {bool notify = true}) {
    final wantLight = brightness == Brightness.light;
    final current = AppThemes.all[_index];
    if (current.isLight == wantLight) return;
    final target = wantLight ? AppThemes.daylight : AppThemes.emerald;
    final nextIndex = AppThemes.all.indexOf(target);
    if (nextIndex < 0 || nextIndex == _index) return;
    _index = nextIndex;
    AppColors.applyPalette(AppThemes.all[_index]);
    if (notify) notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final directory = await _baseDirectory();
      final file = File('$directory${Platform.pathSeparator}theme.json');
      await file.writeAsString(
        jsonEncode({
          'themeId': theme.id,
          'isLight': AppColors.isLight,
          'followSystem': _followSystem,
        }),
        flush: true,
      );
    } catch (_) {
      // Нет доступа к файлу — тема продолжит работать в памяти.
    }
  }

  /// Сброс к теме по умолчанию (используется в тестах и при сбросе настроек).
  void reset() {
    final defaultIndex = AppThemes.all.indexOf(AppThemes.defaultTheme);
    _followSystem = false;
    if (_index == defaultIndex) return;
    _index = defaultIndex;
    AppColors.applyPalette(AppThemes.defaultTheme);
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
    final directory = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}coach_career');
    directory.createSync(recursive: true);
    return directory.path;
  }
}
