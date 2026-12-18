import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/theme.dart';
import 'app/theme_controller.dart';
import 'services/audio/audio_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await AppThemeController.instance.load();
  await AudioService.instance.load();
  SystemChrome.setSystemUIOverlayStyle(buildSystemUiOverlayStyle());
  runApp(const CoachCareerApp());
}
