import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Хранит выбранную тему оформления, применяет её к [AppColors] и сохраняет
/// выбор в файл `theme.json` рядом с сохранениями игры.
class AppThemeController extends ChangeNotifier {
  AppThemeController._();

  static final AppThemeController instance = AppThemeController._();

  static const MethodChannel _channel = MethodChannel('coachcareer/storage');

  int _index = 0;
  bool _loadStarted = false;

  int get index => _index;

  AppPalette get theme => AppThemes.all[_index];

  Future<void> load() async {
    if (_loadStarted) return;
    _loadStarted = true;
    try {
      final file = File('${await _baseDirectory()}${Platform.pathSeparator}theme.json');
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      final rawId = decoded is Map ? decoded['themeId']?.toString() : decoded.toString();
      final id = AppThemes.normalizeId(rawId ?? '');
      final savedIndex = AppThemes.all.indexWhere((item) => item.id == id);
      if (savedIndex >= 0 && savedIndex != _index) {
        _index = savedIndex;
        AppColors.applyPalette(AppThemes.all[_index]);
        notifyListeners();
      }
    } catch (_) {
      // Повреждённый или недоступный файл темы — используем тему по умолчанию.
    }
  }

  Future<void> select(String id) async {
    final normalized = AppThemes.normalizeId(id);
    final nextIndex = AppThemes.all.indexWhere((item) => item.id == normalized);
    if (nextIndex < 0 || nextIndex == _index) return;
    _index = nextIndex;
    AppColors.applyPalette(AppThemes.all[_index]);
    notifyListeners();
    try {
      final directory = await _baseDirectory();
      final file = File('$directory${Platform.pathSeparator}theme.json');
      await file.writeAsString(
        jsonEncode({'themeId': normalized, 'isLight': AppColors.isLight}),
        flush: true,
      );
    } catch (_) {
      // Если записать настройку не удалось, тема всё равно остаётся выбранной до перезапуска.
    }
  }

  /// Сброс к теме по умолчанию (используется в тестах и при некорректном id).
  void reset() {
    final defaultIndex = AppThemes.all.indexOf(AppThemes.defaultTheme);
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
