import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/match_view_settings_controller.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/match/render3d/match_camera.dart';
import 'package:footballmanager/features/settings/settings_screen.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _resetDefaults() async {
  await MatchViewSettingsController.instance.setCameraMode(
    Pitch3DCameraMode.auto,
  );
  await MatchViewSettingsController.instance.setEffectQuality(
    MatchEffectQuality.auto,
  );
  await MatchViewSettingsController.instance.setAutoReplay(false);
  await MatchViewSettingsController.instance.setReduceMotion(false);
  await MatchViewSettingsController.instance.setZoom(1.0);
}

void main() {
  test('match view settings: defaults, setters and notifications', () async {
    await _resetDefaults();
    final controller = MatchViewSettingsController.instance;
    expect(controller.cameraMode, Pitch3DCameraMode.auto);
    expect(controller.effectQuality, MatchEffectQuality.auto);

    var notifications = 0;
    void listener() => notifications++;
    controller.addListener(listener);
    addTearDown(() => controller.removeListener(listener));

    await controller.setCameraMode(Pitch3DCameraMode.follow);
    expect(controller.cameraMode, Pitch3DCameraMode.follow);
    expect(notifications, 1);

    await controller.setCameraMode(Pitch3DCameraMode.wide);
    expect(controller.cameraMode, Pitch3DCameraMode.wide);
    expect(notifications, 2);

    await controller.setCameraMode(Pitch3DCameraMode.behindGoal);
    expect(controller.cameraMode, Pitch3DCameraMode.behindGoal);
    await controller.setCameraMode(Pitch3DCameraMode.tactical);
    expect(controller.cameraMode, Pitch3DCameraMode.tactical);
    await controller.setEffectQuality(MatchEffectQuality.low);
    expect(controller.effectQuality, MatchEffectQuality.low);
    await controller.setEffectQuality(MatchEffectQuality.high);
    expect(controller.effectQuality, MatchEffectQuality.high);
    expect(controller.autoReplay, isFalse);
    await controller.setAutoReplay(true);
    expect(controller.autoReplay, isTrue);
    await controller.setAutoReplay(false);
    expect(controller.reduceMotion, isFalse);
    await controller.setReduceMotion(true);
    expect(controller.reduceMotion, isTrue);
    await controller.setReduceMotion(false);

    expect(controller.zoom, 1.0);
    await controller.setZoom(1.6);
    expect(controller.zoom, 1.6);
    await controller.setZoom(9.0);
    expect(controller.zoom, MatchViewSettingsController.maxZoom);
    await controller.setZoom(0.1);
    expect(controller.zoom, MatchViewSettingsController.minZoom);

    await _resetDefaults();
    expect(controller.cameraMode, Pitch3DCameraMode.auto);
    expect(controller.effectQuality, MatchEffectQuality.auto);
    expect(controller.autoReplay, isFalse);
    expect(controller.reduceMotion, isFalse);
    expect(controller.zoom, 1.0);
  });

  testWidgets('settings screen: camera mode chips without 2D/3D toggle', (
    tester,
  ) async {
    await _resetDefaults();
    addTearDown(_resetDefaults);
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const SettingsScreen(datasetVersion: 'test', season: '2025/26'),
      ),
    );
    await tester.pumpAndSettle();

    final toggle3D = find.byKey(const ValueKey('settings-match-3d-toggle'));
    final autoChip = find.byKey(const ValueKey('settings-match-camera-auto'));
    final followChip = find.byKey(
      const ValueKey('settings-match-camera-follow'),
    );
    final wideChip = find.byKey(const ValueKey('settings-match-camera-wide'));
    expect(toggle3D, findsNothing);
    expect(autoChip, findsOneWidget);
    expect(followChip, findsOneWidget);
    expect(wideChip, findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-match-camera-behind')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-match-camera-tactical')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-match-effects-auto')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-match-effects-high')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-match-effects-low')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-match-auto-replay-toggle')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-match-reduce-motion-toggle')),
      findsOneWidget,
    );
    final zoom16Chip = find.byKey(const ValueKey('settings-match-zoom-16'));
    expect(zoom16Chip, findsOneWidget);
    expect(find.byKey(const ValueKey('settings-match-zoom-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-match-zoom-2')), findsOneWidget);

    await tester.ensureVisible(zoom16Chip);
    await tester.pumpAndSettle();
    await tester.tap(zoom16Chip);
    await tester.pumpAndSettle();
    expect(MatchViewSettingsController.instance.zoom, 1.6);

    await tester.ensureVisible(followChip);
    await tester.pumpAndSettle();
    await tester.tap(followChip);
    await tester.pumpAndSettle();
    expect(
      MatchViewSettingsController.instance.cameraMode,
      Pitch3DCameraMode.follow,
    );

    await tester.tap(wideChip);
    await tester.pumpAndSettle();
    expect(
      MatchViewSettingsController.instance.cameraMode,
      Pitch3DCameraMode.wide,
    );

    await tester.tap(autoChip);
    await tester.pumpAndSettle();
    expect(
      MatchViewSettingsController.instance.cameraMode,
      Pitch3DCameraMode.auto,
    );

    expect(tester.takeException(), isNull);
  });

  test('old match_view.json with use3D loads without errors and is ignored', () async {
    final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}coach_career');
    dir.createSync(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}match_view.json');
    await file.writeAsString(
      jsonEncode({
        'use3D': false,
        'cameraMode': 'wide',
        'effects': 'low',
        'autoReplay': true,
        'reduceMotion': true,
        'zoom': 1.6,
      }),
      flush: true,
    );
    addTearDown(() async {
      await _resetDefaults();
      if (await file.exists()) await file.delete();
    });
    final controller = MatchViewSettingsController.instance;
    await controller.load();
    expect(controller.cameraMode, Pitch3DCameraMode.wide);
    expect(controller.effectQuality, MatchEffectQuality.low);
    expect(controller.autoReplay, isTrue);
    expect(controller.reduceMotion, isTrue);
    expect(controller.zoom, 1.6);
  });
}
