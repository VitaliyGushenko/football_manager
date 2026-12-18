import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Фоновая музыка и звуковые эффекты. Работает через нативный канал
/// `coachcareer/audio`; при отсутствии плагина (тесты/десктоп) вызовы
/// безопасно игнорируются. Настройки хранятся в `audio.json`.
class AudioService extends ChangeNotifier {
  AudioService._();

  static final AudioService instance = AudioService._();

  static const MethodChannel _audio = MethodChannel('coachcareer/audio');
  static const MethodChannel _storage = MethodChannel('coachcareer/storage');

  bool _musicEnabled = true;
  bool _sfxEnabled = true;
  double _musicVolume = 0.55;
  double _sfxVolume = 0.8;
  String? _currentTrack;
  bool _musicPaused = false;
  Timer? _saveTimer;
  bool _loaded = false;

  bool get musicEnabled => _musicEnabled;
  bool get sfxEnabled => _sfxEnabled;
  double get musicVolume => _musicVolume;
  double get sfxVolume => _sfxVolume;
  String? get currentTrack => _currentTrack;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final file = File('${await _baseDirectory()}${Platform.pathSeparator}audio.json');
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        _musicEnabled = decoded['musicEnabled'] as bool? ?? _musicEnabled;
        _sfxEnabled = decoded['sfxEnabled'] as bool? ?? _sfxEnabled;
        _musicVolume = ((decoded['musicVolume'] as num?)?.toDouble() ?? _musicVolume).clamp(0.0, 1.0).toDouble();
        _sfxVolume = ((decoded['sfxVolume'] as num?)?.toDouble() ?? _sfxVolume).clamp(0.0, 1.0).toDouble();
        notifyListeners();
      }
    } catch (_) {
      // Повреждённый файл настроек звука — используем значения по умолчанию.
    }
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), () {
      unawaited(_save());
    });
  }

  Future<void> _save() async {
    try {
      final directory = await _baseDirectory();
      final file = File('$directory${Platform.pathSeparator}audio.json');
      await file.writeAsString(
        jsonEncode({
          'musicEnabled': _musicEnabled,
          'sfxEnabled': _sfxEnabled,
          'musicVolume': _musicVolume,
          'sfxVolume': _sfxVolume,
        }),
        flush: true,
      );
    } catch (_) {
      // Если записать не удалось, настройки останутся активны до перезапуска.
    }
  }

  Future<void> _invoke(String method, [dynamic arguments]) async {
    try {
      await _audio.invokeMethod(method, arguments);
    } catch (_) {
      // Платформенный канал недоступен (например, в тестах).
    }
  }

  Future<void> playMusic(String track) async {
    _currentTrack = track;
    _musicPaused = false;
    if (!_musicEnabled) return;
    await _invoke('playMusic', {
      'path': 'assets/audio/music_$track.wav',
      'volume': _musicVolume,
    });
  }

  Future<void> stopMusic() async {
    _currentTrack = null;
    _musicPaused = false;
    await _invoke('stopMusic');
  }

  Future<void> pauseMusic() async {
    if (!_musicEnabled || _currentTrack == null) return;
    _musicPaused = true;
    await _invoke('pauseMusic');
  }

  Future<void> resumeMusic() async {
    if (!_musicEnabled || _currentTrack == null || !_musicPaused) return;
    _musicPaused = false;
    await _invoke('resumeMusic');
  }

  Future<void> setMusicEnabled(bool value) async {
    if (_musicEnabled == value) return;
    _musicEnabled = value;
    notifyListeners();
    _scheduleSave();
    if (!value) {
      await _invoke('stopMusic');
    } else if (_currentTrack != null) {
      await _invoke('playMusic', {
        'path': 'assets/audio/music_$_currentTrack.wav',
        'volume': _musicVolume,
      });
    }
  }

  Future<void> setSfxEnabled(bool value) async {
    if (_sfxEnabled == value) return;
    _sfxEnabled = value;
    notifyListeners();
    _scheduleSave();
  }

  void setMusicVolume(double value) {
    final next = value.clamp(0.0, 1.0).toDouble();
    if ((_musicVolume - next).abs() < 0.001) return;
    _musicVolume = next;
    notifyListeners();
    _scheduleSave();
    unawaited(_invoke('setMusicVolume', {'volume': _musicVolume}));
  }

  void setSfxVolume(double value) {
    final next = value.clamp(0.0, 1.0).toDouble();
    if ((_sfxVolume - next).abs() < 0.001) return;
    _sfxVolume = next;
    notifyListeners();
    _scheduleSave();
  }

  Future<void> playSfx(String name) async {
    if (!_sfxEnabled || _sfxVolume <= 0.001) return;
    await _invoke('playSound', {
      'path': 'assets/audio/$name.wav',
      'volume': _sfxVolume,
    });
  }

  Future<void> playClick() => playSfx('click');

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
