import 'package:material_ui/material_ui.dart';

/// Минимальные размеры и правила доступности интерфейса.
class AppAccessibility {
  const AppAccessibility._();

  /// Минимальный размер видимой области для тач-цели (Material/HIG — 44–48 dp).
  static const double minTapTarget = 44;

  /// Минимальный размер шрифта, который приложение показывает пользователю.
  static const double minFontSize = 11;

  /// Верхний предел системного масштабирования текста, чтобы вёрстка оставалась
  /// читаемой и не разваливалась на плотных экранах.
  static const double maxTextScaleFactor = 1.6;

  /// Оборачивает системный [TextScaler]: поднимает слишком мелкие шрифты до
  /// [minFontSize] и ограничивает максимальное увеличение.
  static TextScaler wrapTextScaler(TextScaler system) => AccessibleTextScaler(inner: system);
}

/// Текстовый масштаб с минимальным размером шрифта и ограничением сверху.
class AccessibleTextScaler extends TextScaler {
  const AccessibleTextScaler({
    required this.inner,
    this.minFontSize = AppAccessibility.minFontSize,
    this.maxScaleFactor = AppAccessibility.maxTextScaleFactor,
  });

  final TextScaler inner;
  final double minFontSize;
  final double maxScaleFactor;

  TextScaler get _bounded => inner.clamp(maxScaleFactor: maxScaleFactor);

  @override
  double scale(double fontSize) {
    final floored = fontSize < minFontSize ? minFontSize : fontSize;
    return _bounded.scale(floored);
  }

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => _bounded.textScaleFactor;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AccessibleTextScaler &&
          other.inner == inner &&
          other.minFontSize == minFontSize &&
          other.maxScaleFactor == maxScaleFactor;

  @override
  int get hashCode => Object.hash(inner, minFontSize, maxScaleFactor);

  @override
  String toString() => 'AccessibleTextScaler($inner, min=$minFontSize, max=$maxScaleFactor)';
}
