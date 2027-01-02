import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/match_view_settings_controller.dart';
import 'app/news_settings_controller.dart';
import 'app/theme.dart';
import 'app/theme_controller.dart';
import 'app/ui/cutscene/cutscene_settings.dart';
import 'features/start/globe_view.dart' show warmUpGlobeGeometryInIsolate;
import 'services/audio/audio_service.dart';
import 'services/audio/ui_feedback.dart';
import 'services/diagnostics/crash_log_service.dart';
import 'services/meta/almanac_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Глобальный перехват необработанных ошибок: не роняем приложение молча,
  // логируем в консоль и в локальный журнал (доступен в настройках), оставляя
  // последний кадр/экран в рабочем состоянии.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exceptionAsString()}');
    unawaited(CrashLogService.record(
      details.exception,
      details.stack,
      context: 'FlutterError',
    ));
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Unhandled error: $error');
    unawaited(CrashLogService.record(error, stack, context: 'Unhandled'));
    return true;
  };
  await AppThemeController.instance.load(
    brightness: WidgetsBinding.instance.platformDispatcher.platformBrightness,
  );
  await AudioService.instance.load();
  await UiFeedback.instance.load();
  await NewsSettingsController.instance.load();
  await MatchViewSettingsController.instance.load();
  await CutsceneSettingsController.instance.load();
  await AlmanacStore.instance.load();
  await warmUpGlobeGeometryInIsolate();
  SystemChrome.setSystemUIOverlayStyle(buildSystemUiOverlayStyle());
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runZonedGuarded(
    () => runApp(const CoachCareerApp()),
    (error, stack) {
      debugPrint('Zone error: $error');
      unawaited(CrashLogService.record(error, stack, context: 'Zone'));
    },
  );
}
