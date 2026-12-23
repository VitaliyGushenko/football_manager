import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../features/match/render3d/match_camera.dart';

/// 3D visual effect quality: automatic by FPS, always high or always low.
enum MatchEffectQuality { auto, high, low }

/// Persistent match presentation preferences: 2D/3D live match view, the
/// 3D camera mode and effect quality. Stored in `match_view.json` in the app
/// files directory.
class MatchViewSettingsController extends ChangeNotifier {
  MatchViewSettingsController._();

  static final MatchViewSettingsController instance =
      MatchViewSettingsController._();

  static const MethodChannel _channel = MethodChannel('coachcareer/storage');

  // 3D is the default live match view since 0.30.0; 2D stays one tap away and
  // can be persisted as the user's choice in settings.
  bool _use3D = true;
  Pitch3DCameraMode _cameraMode = Pitch3DCameraMode.auto;
  MatchEffectQuality _effectQuality = MatchEffectQuality.auto;
  bool _autoReplay = false;
  double _zoom = 1.0;
  bool _reduceMotion = false;
  bool _loaded = false;

  /// Allowed user zoom range for the 3D match camera.
  static const double minZoom = 1.0;
  static const double maxZoom = 2.5;

  /// Whether the live match opens in the 3D view (2D stays the fallback).
  bool get use3D => _use3D;

  /// Camera framing preference for the 3D view.
  Pitch3DCameraMode get cameraMode => _cameraMode;

  /// Visual effects quality preference for the 3D view.
  MatchEffectQuality get effectQuality => _effectQuality;

  /// Show a short automatic mini-replay after every goal.
  bool get autoReplay => _autoReplay;

  /// User telephoto zoom for the 3D match camera (1.0 = default framing).
  double get zoom => _zoom;

  /// Accessibility: softer camera moves, no shake and no director cuts.
  bool get reduceMotion => _reduceMotion;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final file = File(
        '${await _baseDirectory()}${Platform.pathSeparator}match_view.json',
      );
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return;
      final map = decoded.cast<String, dynamic>();
      final next3D = map['use3D'] == true;
      final rawMode = map['cameraMode']?.toString();
      final nextMode = Pitch3DCameraMode.values.firstWhere(
        (mode) => mode.name == rawMode,
        orElse: () => Pitch3DCameraMode.auto,
      );
      final rawEffects = map['effects']?.toString();
      final nextEffects = MatchEffectQuality.values.firstWhere(
        (quality) => quality.name == rawEffects,
        orElse: () => MatchEffectQuality.auto,
      );
      final nextAutoReplay = map['autoReplay'] != false;
      final nextReduceMotion = map['reduceMotion'] == true;
      final rawZoom = map['zoom'];
      final nextZoom = rawZoom is num
          ? rawZoom.toDouble().clamp(minZoom, maxZoom).toDouble()
          : 1.0;
      if (next3D == _use3D &&
          nextMode == _cameraMode &&
          nextEffects == _effectQuality &&
          nextAutoReplay == _autoReplay &&
          nextReduceMotion == _reduceMotion &&
          (nextZoom - _zoom).abs() < 1e-6) {
        return;
      }
      _use3D = next3D;
      _cameraMode = nextMode;
      _effectQuality = nextEffects;
      _autoReplay = nextAutoReplay;
      _reduceMotion = nextReduceMotion;
      _zoom = nextZoom;
      notifyListeners();
    } catch (_) {
      // Broken or missing file: keep defaults.
    }
  }

  Future<void> setUse3D(bool value) async {
    if (_use3D == value) return;
    _use3D = value;
    notifyListeners();
    await _persist();
  }

  Future<void> setCameraMode(Pitch3DCameraMode mode) async {
    if (_cameraMode == mode) return;
    _cameraMode = mode;
    notifyListeners();
    await _persist();
  }

  Future<void> setEffectQuality(MatchEffectQuality quality) async {
    if (_effectQuality == quality) return;
    _effectQuality = quality;
    notifyListeners();
    await _persist();
  }

  Future<void> setAutoReplay(bool value) async {
    if (_autoReplay == value) return;
    _autoReplay = value;
    notifyListeners();
    await _persist();
  }

  Future<void> setReduceMotion(bool value) async {
    if (_reduceMotion == value) return;
    _reduceMotion = value;
    notifyListeners();
    await _persist();
  }

  Future<void> setZoom(double value) async {
    final next = ((value.clamp(minZoom, maxZoom) * 100).round() / 100)
        .toDouble();
    if ((_zoom - next).abs() < 1e-6) return;
    _zoom = next;
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final directory = await _baseDirectory();
      final file = File('$directory${Platform.pathSeparator}match_view.json');
      await file.writeAsString(
        jsonEncode({
          'use3D': _use3D,
          'cameraMode': _cameraMode.name,
          'effects': _effectQuality.name,
          'autoReplay': _autoReplay,
          'reduceMotion': _reduceMotion,
          'zoom': _zoom,
        }),
        flush: true,
      );
    } catch (_) {
      // Persist failure must not break the live match UI.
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
