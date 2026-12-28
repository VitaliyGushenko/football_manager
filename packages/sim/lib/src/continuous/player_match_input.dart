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
    this.shootHold = false,
    this.shootAim,
    this.shootPower,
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

  /// Кнопка удара сейчас удерживается (нужно для зарядки силы во втором этапе).
  final bool shootHold;

  /// Направление ручного удара: -1 — левая штанга/край, 0 — центр,
  /// +1 — правая штанга/край. null — старый немедленный удар по центру.
  final double? shootAim;

  /// Сила ручного удара 0..1. null — сила по умолчанию.
  final double? shootPower;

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
    bool? shootHold,
    double? shootAim,
    double? shootPower,
  }) {
    return PlayerMatchInput(
      moveX: moveX ?? this.moveX,
      moveY: moveY ?? this.moveY,
      pass: pass ?? this.pass,
      shoot: shoot ?? this.shoot,
      callForPass: callForPass ?? this.callForPass,
      tackleHold: tackleHold ?? this.tackleHold,
      shootHold: shootHold ?? this.shootHold,
      shootAim: shootAim ?? this.shootAim,
      shootPower: shootPower ?? this.shootPower,
    );
  }
}
