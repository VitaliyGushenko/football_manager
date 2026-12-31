import 'package:material_ui/material_ui.dart';

import 'match_view_settings_controller.dart';

/// Обёртка над настройкой «уменьшить анимации» из
/// [MatchViewSettingsController]: единый флаг для матча и всего интерфейса.
class MotionController extends ChangeNotifier {
  MotionController._() {
    MatchViewSettingsController.instance.addListener(_relay);
  }

  static final MotionController instance = MotionController._();

  void _relay() => notifyListeners();

  bool get reduceMotion => MatchViewSettingsController.instance.reduceMotion;

  /// Настройка уже загружается вместе с [MatchViewSettingsController].
  Future<void> load() async {}

  Future<void> setReduceMotion(bool value) =>
      MatchViewSettingsController.instance.setReduceMotion(value);

  /// Сброс для тестов и сброса настроек.
  void reset() {
    MatchViewSettingsController.instance.setReduceMotion(false);
  }
}

/// Оборачивает поддерево флагом «уменьшить анимации» и предоставляет
/// [MotionScope.reduceMotion] компонентам интерфейса.
class MotionScope extends InheritedNotifier<MotionController> {
  const MotionScope({super.key, required MotionController controller, required super.child})
      : super(notifier: controller);

  static bool reduceMotionOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MotionScope>();
    final system = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return system || (scope?.notifier?.reduceMotion ?? false);
  }

  static MotionController? controllerOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MotionScope>()?.notifier;
}
