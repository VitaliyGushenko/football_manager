import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/match_view_settings_controller.dart';
import 'app/news_settings_controller.dart';
import 'app/theme.dart';
import 'app/theme_controller.dart';
import 'features/start/globe_view.dart' show warmUpGlobeGeometryInIsolate;
import 'services/audio/audio_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Глобальный перехват необработанных ошибок: не роняем приложение молча,
  // логируем и оставляем последний кадр/экран в рабочем состоянии.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exceptionAsString()}');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Unhandled error: $error');
    return true;
  };
  await AppThemeController.instance.load(
    brightness: WidgetsBinding.instance.platformDispatcher.platformBrightness,
  );
  await AudioService.instance.load();
  await NewsSettingsController.instance.load();
  await MatchViewSettingsController.instance.load();
  await warmUpGlobeGeometryInIsolate();
  SystemChrome.setSystemUIOverlayStyle(buildSystemUiOverlayStyle());
  runApp(const CoachCareerApp());
}
