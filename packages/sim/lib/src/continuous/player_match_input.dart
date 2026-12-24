import 'dart:math' as math;

/// Намерение игрока для ручного управления персонажем на фиксированном шаге
/// симуляции. Нажатия кнопок защёлкиваются до ближайшего шага и сбрасываются
/// после обработки; ввод не использует собственный RNG.
class PlayerMatchInput {
  const PlayerMatchInput({
    this.moveX = 0.0,
    this.moveY = 0.0,
    this.pass = false,
    this.shoot = false,
    this.callForPass = false,
    this.tackleHold = false,
  });

  /// Оси джойстика в диапазоне -1..1. +X — в сторону чужих ворот (вправо),
  /// +Y — вниз по экрану.
  final double moveX;
  final double moveY;
  final bool pass;
  final bool shoot;
  final bool callForPass;

  /// Удержание кнопки «Отбор»: автопогоня за соперником с мячом и попытки
  /// отбора, пока кнопка зажата.
  final bool tackleHold;

  double get magnitude => math.min(1.0, math.sqrt(moveX * moveX + moveY * moveY));

  static double clampAxis(double value) {
    if (value.isNaN || value.isInfinite) return 0.0;
    return value.clamp(-1.0, 1.0).toDouble();
  }

  PlayerMatchInput copyWith({
    double? moveX,
    double? moveY,
    bool? pass,
    bool? shoot,
    bool? callForPass,
    bool? tackleHold,
  }) {
    return PlayerMatchInput(
      moveX: moveX ?? this.moveX,
      moveY: moveY ?? this.moveY,
      pass: pass ?? this.pass,
      shoot: shoot ?? this.shoot,
      callForPass: callForPass ?? this.callForPass,
      tackleHold: tackleHold ?? this.tackleHold,
    );
  }
}
