import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/features/match/render3d/match_3d_frame.dart';
import 'package:footballmanager/features/match/render3d/match_camera.dart';
import 'package:footballmanager/features/match/render3d/math3d.dart';
import 'package:footballmanager/features/match/render3d/pitch3d_painter.dart';
import 'package:material_ui/material_ui.dart';

Pitch3DFrame _frame(Pitch3DWeather weather) {
  const home = Color(0xFFC8102E);
  const away = Color(0xFF1F4FD8);
  final players = <Pitch3DPlayer>[];
  for (var i = 0; i < 11; i++) {
    players.add(
      Pitch3DPlayer(
        id: 'h$i',
        name: 'Home $i',
        slot: i == 0 ? 'GK' : 'MF',
        isHome: true,
        x: i == 0 ? 6 : 18.0 + (i % 5) * 15.0,
        y: 12.0 + (i * 5) % 44,
        vx: i == 7 ? 6.0 : 1.0,
        vy: i == 7 ? 1.5 : 0.2,
        facing: i == 7 ? 0.3 : 0.0,
        stride: i * 0.7,
        shirtColor: home,
        shortsColor: Colors.white,
        trimColor: Colors.white,
        number: i + 1,
        appearanceSeed: playerAppearanceSeed('home-$i'),
        pose: i == 7 ? Pitch3DPose.kick : Pitch3DPose.run,
        posePhase: i == 7 ? 0.4 : 0.0,
        previousPose: Pitch3DPose.run,
        poseBlend: i == 7 ? 0.6 : 1.0,
        energy: i == 7 ? 28 : 82,
        isOwner: i == 7,
        isGoalkeeper: i == 0,
        selected: i == 4,
      ),
    );
  }
  for (var i = 0; i < 11; i++) {
    players.add(
      Pitch3DPlayer(
        id: 'a$i',
        name: 'Away $i',
        slot: i == 0 ? 'GK' : 'DF',
        isHome: false,
        x: i == 0 ? 99 : 35.0 + (i % 5) * 12.0,
        y: 10.0 + (i * 7) % 48,
        vx: -1.0,
        vy: 0.4,
        facing: 3.1,
        stride: i * 0.5,
        shirtColor: away,
        shortsColor: const Color(0xFF12245E),
        trimColor: const Color(0xFF7FB0FF),
        number: i + 1,
        appearanceSeed: playerAppearanceSeed('away-$i'),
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
      Pitch3DParticle(
        x: 63,
        y: 36.5,
        z: 0.2,
        age: 0.2,
        life: 0.4,
        color: Color(0xFF87B77F),
      ),
    ],
    weather: weather,
    time: 2.2,
    ownerId: 'h7',
    passTargetId: 'h8',
  );
}

Future<void> _render(
  String name,
  Size size,
  Pitch3DCameraMode mode,
  Pitch3DWeather weather, {
  bool tactical = false,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const scale = 2.0;
  canvas.scale(scale);
  final logical = Size(size.width / scale, size.height / scale);
  final frame = _frame(weather);
  final camera = Pitch3DCamera.forViewport(
    viewportWidth: logical.width,
    viewportHeight: logical.height,
    targetX: 58,
    targetY: 34,
    mode: mode,
  );
  Pitch3DPainter(
    frame: frame,
    camera: camera,
    selectedId: tactical ? 'h7' : 'h4',
    showZones: false,
    tactical: tactical
        ? Pitch3DTacticalData(
            passLines: const [
              Pitch3DTacticalLine(fromId: 'h7', toId: 'h8', risk: 0.18),
              Pitch3DTacticalLine(fromId: 'h7', toId: 'h3', risk: 0.55),
              Pitch3DTacticalLine(fromId: 'h7', toId: 'h5', risk: 0.86),
            ],
            offsideX: 74,
            pressX: 62,
            pressY: 37,
            pressRadius: 4.4,
            intentFromId: 'h7',
            intentX: 72,
            intentY: 38.5,
            heat: List<double>.generate(
              48,
              (i) => ((i % 8) / 8.0) * ((i ~/ 8) / 6.0),
            ),
          )
        : null,
    flashType: Pitch3DFlashType.none,
  ).paint(canvas, logical);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.round(), size.height.round());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  final dir = Directory('${Directory.current.path}/build/previews');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(
    data!.buffer.asUint8List(),
  );
  image.dispose();
  picture.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render 3D preview frames', () async {
    await _render(
      'match_landscape_evening',
      const Size(1280, 720),
      Pitch3DCameraMode.auto,
      Pitch3DWeather.evening,
    );
    await _render(
      'match_portrait_phone',
      const Size(780, 440),
      Pitch3DCameraMode.auto,
      Pitch3DWeather.day,
      tactical: true,
    );
    await _render(
      'match_behind_goal_rain',
      const Size(1280, 720),
      Pitch3DCameraMode.behindGoal,
      Pitch3DWeather.rain,
    );
    await _render(
      'match_tactical_view',
      const Size(1280, 720),
      Pitch3DCameraMode.tactical,
      Pitch3DWeather.evening,
      tactical: true,
    );
  });
}
