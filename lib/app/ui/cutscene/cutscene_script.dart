import 'package:flutter/widgets.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

/// Контекст кадра внутри кат-сцены: запрос sim-ядра + прогресс шота.
class CutsceneFrame {
  const CutsceneFrame({
    required this.cue,
    required this.local,
    required this.shotIndex,
    required this.shotCount,
  });

  final CutsceneCue cue;

  /// Прогресс текущего шота 0..1.
  final double local;
  final int shotIndex;
  final int shotCount;

  /// Параметр сцены из sim-ядра (с запасным значением).
  String param(String key, [String fallback = '']) {
    final value = cue.params[key];
    if (value == null || value.isEmpty) return fallback;
    return value;
  }

  int intParam(String key, [int fallback = 0]) => int.tryParse(param(key)) ?? fallback;
}

/// Один шот кат-сцены: длительность, построитель кадра, звук и хаптика.
class CutsceneShot {
  const CutsceneShot({
    required this.duration,
    required this.builder,
    this.sfx,
    this.haptic,
    this.caption = '',
  });

  final Duration duration;
  final Widget Function(BuildContext context, CutsceneFrame frame) builder;

  /// Имя звука для `AudioService.playSfx` (например, `whistle`, `card`).
  final String? sfx;

  /// `selection` | `light` | `medium` | `heavy`.
  final String? haptic;

  /// Семантическое описание шота для доступности.
  final String caption;
}

/// Сценарий кат-сцены, который UI собирает по `sceneId` из запроса sim-ядра.
class CutsceneScript {
  const CutsceneScript({
    required this.sceneId,
    required this.title,
    required this.shots,
    this.skippable = true,
  });

  final String sceneId;
  final String title;
  final List<CutsceneShot> shots;
  final bool skippable;

  Duration get totalDuration =>
      shots.fold(Duration.zero, (sum, shot) => sum + shot.duration);

  /// Стартовое время шота в миллисекундах от начала сцены.
  int startMsOf(int index) {
    var total = 0;
    for (var i = 0; i < index && i < shots.length; i++) {
      total += shots[i].duration.inMilliseconds;
    }
    return total;
  }
}
