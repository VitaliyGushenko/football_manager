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
  bool _ambienceEnabled = true;
  double _musicVolume = 0.55;
  double _sfxVolume = 0.8;
  double _ambienceVolume = 0.3;
  String? _currentTrack;
  String? _currentAmbience;
  bool _musicPaused = false;
  Timer? _saveTimer;
  Timer? _volumeTimer;
  double? _pendingMusicVolume;
  Timer? _crowdTimer;
  Timer? _crowdFadeTimer;
  bool _loaded = false;

  bool get musicEnabled => _musicEnabled;
  bool get sfxEnabled => _sfxEnabled;
  bool get ambienceEnabled => _ambienceEnabled;
  double get musicVolume => _musicVolume;
  double get sfxVolume => _sfxVolume;
  String? get currentTrack => _currentTrack;
  String? get currentAmbience => _currentAmbience;
  double get ambienceVolume => _ambienceVolume;

  /// Идёт ли сейчас кратковременное усиление трибун на опасном моменте.
  bool get crowdPulseActive => _crowdTimer != null || _crowdFadeTimer != null;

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
        _ambienceEnabled = decoded['ambienceEnabled'] as bool? ?? _ambienceEnabled;
        _musicVolume = ((decoded['musicVolume'] as num?)?.toDouble() ?? _musicVolume).clamp(0.0, 1.0).toDouble();
        _sfxVolume = ((decoded['sfxVolume'] as num?)?.toDouble() ?? _sfxVolume).clamp(0.0, 1.0).toDouble();
        _ambienceVolume = ((decoded['ambienceVolume'] as num?)?.toDouble() ?? _ambienceVolume).clamp(0.0, 1.0).toDouble();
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
          'ambienceEnabled': _ambienceEnabled,
          'musicVolume': _musicVolume,
          'sfxVolume': _sfxVolume,
          'ambienceVolume': _ambienceVolume,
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
    final wasPaused = _musicPaused;
    final sameTrack = _currentTrack == track;
    _currentTrack = track;
    _musicPaused = false;
    if (!_musicEnabled) return;
    if (sameTrack) {
      if (wasPaused) await _invoke('resumeMusic');
      return;
    }
    await _invoke('playMusic', {
      'path': 'assets/audio/music_$track.ogg',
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
        'path': 'assets/audio/music_$_currentTrack.ogg',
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

  Future<void> setAmbienceEnabled(bool value) async {
    if (_ambienceEnabled == value) return;
    _ambienceEnabled = value;
    if (!value) _cancelCrowdPulse();
    notifyListeners();
    _scheduleSave();
    if (!value) {
      await _invoke('stopAmbience');
    } else if (_currentAmbience != null) {
      await _invoke('playAmbience', {
        'path': 'assets/audio/$_currentAmbience.ogg',
        'volume': _ambienceVolume,
      });
    }
  }

  /// Запускает фоновую атмосферу матча (например, шум трибун) поверх музыки.
  Future<void> playAmbience(String name) async {
    _cancelCrowdPulse();
    _currentAmbience = name;
    if (!_ambienceEnabled || _ambienceVolume <= 0.001) return;
    await _invoke('playAmbience', {
      'path': 'assets/audio/$name.ogg',
      'volume': _ambienceVolume,
    });
  }

  /// Кратковременно поднимает громкость трибун на опасном моменте и плавно
  /// возвращает её к пользовательскому уровню. Настройка [ambienceVolume]
  /// не изменяется и не сохраняется.
  void pulseCrowd({
    double boost = 0.22,
    int holdMs = 900,
    int fadeSteps = 4,
    int fadeStepMs = 110,
  }) {
    if (!_ambienceEnabled || _currentAmbience == null || _ambienceVolume <= 0.001) {
      return;
    }
    _crowdTimer?.cancel();
    _crowdFadeTimer?.cancel();
    final base = _ambienceVolume;
    final peak = (base + boost).clamp(0.0, 1.0).toDouble();
    if (peak <= base + 0.001) return;
    unawaited(_invoke('setAmbienceVolume', {'volume': peak}));
    _crowdTimer = Timer(Duration(milliseconds: holdMs), () {
      _crowdTimer = null;
      final steps = fadeSteps < 1 ? 1 : fadeSteps;
      final stepMs = fadeStepMs < 1 ? 1 : fadeStepMs;
      var step = 0;
      void fade() {
        if (!_ambienceEnabled || _currentAmbience == null) {
          _cancelCrowdPulse();
          return;
        }
        step++;
        final t = (step / steps).clamp(0.0, 1.0);
        final volume = peak + (base - peak) * t;
        unawaited(_invoke('setAmbienceVolume', {'volume': volume}));
        if (step >= steps) {
          _crowdFadeTimer = null;
        } else {
          _crowdFadeTimer = Timer(Duration(milliseconds: stepMs), fade);
        }
      }

      fade();
    });
  }

  void _cancelCrowdPulse() {
    _crowdTimer?.cancel();
    _crowdTimer = null;
    _crowdFadeTimer?.cancel();
    _crowdFadeTimer = null;
  }

  void setAmbienceVolume(double value) {
    final next = value.clamp(0.0, 1.0).toDouble();
    if ((_ambienceVolume - next).abs() < 0.001) return;
    _cancelCrowdPulse();
    _ambienceVolume = next;
    notifyListeners();
    _scheduleSave();
    _pendingMusicVolume = null;
    _volumeTimer?.cancel();
    _volumeTimer = Timer(const Duration(milliseconds: 60), () {
      _volumeTimer = null;
      if (_currentAmbience != null && _ambienceEnabled) {
        unawaited(_invoke('setAmbienceVolume', {'volume': _ambienceVolume}));
      }
    });
  }

  Future<void> stopAmbience() async {
    _cancelCrowdPulse();
    _currentAmbience = null;
    await _invoke('stopAmbience');
  }

  void setMusicVolume(double value) {
    final next = value.clamp(0.0, 1.0).toDouble();
    if ((_musicVolume - next).abs() < 0.001) return;
    _musicVolume = next;
    notifyListeners();
    _scheduleSave();
    // Дебаунс: при перетаскивании слайдера не шлём десятки вызовов в платформу.
    _pendingMusicVolume = _musicVolume;
    _volumeTimer?.cancel();
    _volumeTimer = Timer(const Duration(milliseconds: 60), () {
      _volumeTimer = null;
      final pending = _pendingMusicVolume;
      _pendingMusicVolume = null;
      if (pending != null) unawaited(_invoke('setMusicVolume', {'volume': pending}));
    });
  }

  void setSfxVolume(double value) {
    final next = value.clamp(0.0, 1.0).toDouble();
    if ((_sfxVolume - next).abs() < 0.001) return;
    _sfxVolume = next;
    notifyListeners();
    _scheduleSave();
  }

  Future<void> playSfx(String name) => playSfxScaled(name, 1.0);

  /// Match bus helper: same SFX switch/volume but with a per-cue gain so
  /// quiet touch sounds do not compete with stadium ambience.
  Future<void> playSfxScaled(String name, double gain) async {
    if (!_sfxEnabled || _sfxVolume <= 0.001) return;
    final volume = (_sfxVolume * gain).clamp(0.0, 1.0).toDouble();
    if (volume <= 0.001) return;
    await _invoke('playSound', {
      'path': 'assets/audio/$name.ogg',
      'volume': volume,
    });
  }

  Future<void> playClick() => playSfx('click');

  Future<void> playSave() => playSfx('save');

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
