import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/features/match/render3d/match_3d_frame.dart';
import 'package:footballmanager/features/match/render3d/match_camera.dart';
import 'package:footballmanager/features/match/render3d/math3d.dart';
import 'package:footballmanager/features/match/render3d/pitch3d_painter.dart';
import 'package:material_ui/material_ui.dart';

Pitch3DFrame _scene(Pitch3DWeather weather, {bool goalFlash = false}) {
  const home = Color(0xFFC8102E);
  const away = Color(0xFF1F4FD8);
  final players = <Pitch3DPlayer>[];
  const poses = <Pitch3DPose>[
    Pitch3DPose.run,
    Pitch3DPose.pass,
    Pitch3DPose.kick,
    Pitch3DPose.header,
    Pitch3DPose.throwIn,
    Pitch3DPose.tackle,
    Pitch3DPose.slide,
    Pitch3DPose.celebrate,
    Pitch3DPose.dejected,
  ];
  for (var i = 0; i < 11; i++) {
    final pose = poses[i % poses.length];
    players.add(
      Pitch3DPlayer(
        id: 'h$i',
        name: 'Home $i',
        slot: i == 0 ? 'GK' : 'MF',
        isHome: true,
        x: i == 0 ? 6 : 16.0 + (i % 5) * 16.0,
        y: 10.0 + (i * 5) % 46,
        vx: i == 7 ? 6.0 : 1.2,
        vy: i == 7 ? 1.5 : 0.3,
        facing: i == 7 ? 0.5 : (i % 3 - 1) * 1.2,
        stride: i * 0.7,
        shirtColor: home,
        shortsColor: Colors.white,
        trimColor: Colors.white,
        number: i + 1,
        appearanceSeed: playerAppearanceSeed('home-$i'),
        pose: pose,
        posePhase: 0.45,
        previousPose: Pitch3DPose.run,
        poseBlend: 0.7,
        energy: i == 7 ? 28 : 82,
        isOwner: i == 7,
        isGoalkeeper: i == 0,
        selected: i == 4,
      ),
    );
  }
  for (var i = 0; i < 11; i++) {
    final pose = poses[(i + 3) % poses.length];
    players.add(
      Pitch3DPlayer(
        id: 'a$i',
        name: 'Away $i',
        slot: i == 0 ? 'GK' : 'DF',
        isHome: false,
        x: i == 0 ? 99 : 34.0 + (i % 5) * 13.0,
        y: 8.0 + (i * 7) % 50,
        vx: -1.2,
        vy: 0.4,
        facing: 3.1 - (i % 3) * 0.8,
        stride: i * 0.5,
        shirtColor: away,
        shortsColor: const Color(0xFF12245E),
        trimColor: const Color(0xFF7FB0FF),
        number: i + 1,
        appearanceSeed: playerAppearanceSeed('away-$i'),
        pose: pose,
        posePhase: 0.4,
        previousPose: Pitch3DPose.run,
        poseBlend: 0.6,
        energy: 70,
        isGoalkeeper: i == 0,
      ),
    );
  }
  return Pitch3DFrame(
    players: players,
    ball: Pitch3DBall(
      x: 62,
      y: 37,
      z: 2.4,
      vx: 15,
      vy: 2,
      vz: -3,
      spin: 2.1,
      trail: const [Vec3(48, 35, 0.3), Vec3(53, 35.8, 1.1), Vec3(58, 36.5, 1.9)],
    ),
    homeColor: home,
    awayColor: away,
    homeTrim: Colors.white,
    awayTrim: const Color(0xFF7FB0FF),
    particles: const [
      Pitch3DParticle(x: 62, y: 37, z: 0.3, age: 0.1, life: 0.45),
    ],
    weather: weather,
    time: 2.2,
    ownerId: 'h7',
    passTargetId: 'h8',
    dangerLevel: 0.7,
    setPieceType: '',
    offsideFlag: true,
  );
}

Widget _pitch({
  required Size size,
  required Pitch3DCameraMode mode,
  required Pitch3DWeather weather,
  bool goalFlash = false,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: RepaintBoundary(
            key: const ValueKey('golden-pitch'),
            child: CustomPaint(
              size: size,
              painter: Pitch3DPainter(
                frame: _scene(weather, goalFlash: goalFlash),
                camera: Pitch3DCamera.forViewport(
                  viewportWidth: size.width,
                  viewportHeight: size.height,
                  targetX: 58,
                  targetY: 34,
                  mode: mode,
                  goalSide: mode == Pitch3DCameraMode.behindGoal ? 1 : 0,
                  zoom: mode == Pitch3DCameraMode.behindGoal ? 1.5 : 1.0,
                ),
                selectedId: 'h4',
                flashType: goalFlash ? Pitch3DFlashType.goal : Pitch3DFlashType.none,
                flashIntensity: goalFlash ? 0.6 : 0.0,
                flashPhase: goalFlash ? 0.4 : 0.0,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _expectGolden(
  WidgetTester tester,
  Size size,
  String name,
) async {
  await tester.pumpWidget(
    _pitch(
      size: size,
      mode: name == 'behind' ? Pitch3DCameraMode.behindGoal : Pitch3DCameraMode.auto,
      weather: name == 'portrait' || name == 'behind'
          ? Pitch3DWeather.evening
          : Pitch3DWeather.day,
    ),
  );
  await tester.pump();
  expect(tester.takeException(), isNull);
  final finder = find.byKey(const ValueKey('golden-pitch'));
  if (Platform.isWindows) {
    await expectLater(finder, matchesGoldenFile('goldens/3d_$name.png'));
  } else {
    expect(finder, findsOneWidget);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('golden: 3D match landscape broadcast', (tester) async {
    tester.view.physicalSize = const Size(920, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _expectGolden(tester, const Size(900, 506), 'landscape');
  });

  testWidgets('golden: 3D match phone portrait', (tester) async {
    tester.view.physicalSize = const Size(420, 250);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _expectGolden(tester, const Size(390, 220), 'portrait');
  });

  testWidgets('golden: 3D match behind goal', (tester) async {
    tester.view.physicalSize = const Size(920, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _expectGolden(tester, const Size(900, 506), 'behind');
  });

  testWidgets('golden: 3D goal flash', (tester) async {
    tester.view.physicalSize = const Size(920, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _pitch(
        size: const Size(900, 506),
        mode: Pitch3DCameraMode.auto,
        weather: Pitch3DWeather.day,
        goalFlash: true,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final finder = find.byKey(const ValueKey('golden-pitch'));
    if (Platform.isWindows) {
      await expectLater(finder, matchesGoldenFile('goldens/3d_goal.png'));
    } else {
      expect(finder, findsOneWidget);
    }
  });
}
