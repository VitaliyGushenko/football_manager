import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/features/match/render3d/match_3d_frame.dart';
import 'package:footballmanager/features/match/render3d/match_camera.dart';
import 'package:footballmanager/features/match/render3d/math3d.dart';
import 'package:footballmanager/features/match/render3d/pitch3d_painter.dart';
import 'package:material_ui/material_ui.dart';

Pitch3DFrame _sampleFrame() {
  const home = Color(0xFFC8102E);
  const away = Color(0xFF1F4FD8);
  const skin = Color(0xFFE7B88C);
  return Pitch3DFrame(
    players: [
      const Pitch3DPlayer(
        id: 'h1',
        name: 'Keeper',
        slot: 'GK',
        isHome: true,
        x: 6,
        y: 34,
        vx: 0,
        vy: 0,
        facing: 0,
        stride: 0,
        shirtColor: Color(0xFFF2A900),
        shortsColor: Color(0xFF1C1C1C),
        trimColor: Color(0xFF1C1C1C),
        isGoalkeeper: true,
      ),
      const Pitch3DPlayer(
        id: 'h2',
        name: 'Runner',
        slot: 'FW',
        isHome: true,
        x: 52.5,
        y: 34,
        vx: 6,
        vy: 1.5,
        facing: 0.2,
        stride: 1.4,
        shirtColor: home,
        shortsColor: Colors.white,
        trimColor: Colors.white,
        number: 10,
        yellowCards: 1,
        isOwner: true,
      ),
      const Pitch3DPlayer(
        id: 'a1',
        name: 'Marker',
        slot: 'DF',
        isHome: false,
        x: 58,
        y: 37,
        vx: -2,
        vy: 0,
        facing: 3.1,
        stride: 3.1,
        shirtColor: away,
        shortsColor: Color(0xFF12245E),
        trimColor: Color(0xFF7FB0FF),
        number: 4,
        selected: true,
      ),
      const Pitch3DPlayer(
        id: 'a2',
        name: 'Far',
        slot: 'MF',
        isHome: false,
        x: 95,
        y: 64,
        vx: 0,
        vy: 0,
        facing: 3.1,
        stride: 0,
        shirtColor: away,
        shortsColor: Color(0xFF12245E),
        trimColor: Color(0xFF7FB0FF),
      ),
      // Unused constant kept to document the expected skin tone palette.
      Pitch3DPlayer(
        id: 'h3',
        name: 'Sub',
        slot: 'MF',
        isHome: true,
        x: 30,
        y: 20,
        vx: -1,
        vy: 2,
        facing: 2.0,
        stride: 0.7,
        shirtColor: home,
        shortsColor: Colors.white,
        trimColor: skin,
      ),
    ],
    ball: Pitch3DBall(
      x: 53,
      y: 35,
      z: 2.2,
      vx: 14,
      vy: 2,
      vz: -3,
      trail: const [Vec3(48, 34, 0.4), Vec3(50, 34.5, 1.5)],
    ),
    homeColor: home,
    awayColor: away,
    homeTrim: Colors.white,
    awayTrim: const Color(0xFF7FB0FF),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Pitch3DPainter paints a full scene without throwing', () {
    final frame = _sampleFrame();
    final painter = Pitch3DPainter(
      frame: frame,
      camera: const Pitch3DCamera(targetX: 52.5),
      showZones: true,
      selectedId: 'a1',
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    painter.paint(canvas, const Size(1100, 650));
    final picture = recorder.endRecording();
    expect(picture, isNotNull);
    picture.dispose();

    // Zoomed portrait framing with vertical follow must paint too.
    final zoomRecorder = ui.PictureRecorder();
    final zoomCanvas = Canvas(zoomRecorder);
    Pitch3DPainter(
      frame: frame,
      camera: Pitch3DCamera.forViewport(
        viewportWidth: 390,
        viewportHeight: 220,
        targetX: 52.5,
        targetY: 34,
      ),
      showZones: false,
      selectedId: 'h2',
    ).paint(zoomCanvas, const Size(390, 220));
    zoomRecorder.endRecording().dispose();

    // Empty/small canvas and empty frame must not throw either.
    final empty = Pitch3DPainter(
      frame: const Pitch3DFrame(
        players: [],
        ball: Pitch3DBall(x: 0, y: 0),
        homeColor: Colors.red,
        awayColor: Colors.blue,
        homeTrim: Colors.white,
        awayTrim: Colors.white,
      ),
      camera: const Pitch3DCamera(targetX: 52.5),
    );
    final r2 = ui.PictureRecorder();
    final c2 = Canvas(r2);
    empty.paint(c2, const Size(10, 8));
    r2.endRecording().dispose();
  });

  test('shouldRepaint reacts to frame/camera/selection/zones changes', () {
    final frame = _sampleFrame();
    final base = Pitch3DPainter(
      frame: frame,
      camera: const Pitch3DCamera(targetX: 52.5),
      selectedId: 'a1',
    );
    final same = Pitch3DPainter(
      frame: frame,
      camera: const Pitch3DCamera(targetX: 52.5),
      selectedId: 'a1',
    );
    final moved = Pitch3DPainter(
      frame: frame,
      camera: const Pitch3DCamera(targetX: 60),
      selectedId: 'a1',
    );
    final otherSelection = Pitch3DPainter(
      frame: frame,
      camera: const Pitch3DCamera(targetX: 52.5),
      selectedId: 'h2',
    );
    final withZones = Pitch3DPainter(
      frame: frame,
      camera: const Pitch3DCamera(targetX: 52.5),
      selectedId: 'a1',
      showZones: true,
    );
    final movedY = Pitch3DPainter(
      frame: frame,
      camera: const Pitch3DCamera(targetX: 52.5, targetY: 40),
      selectedId: 'a1',
    );
    final zoomed = Pitch3DPainter(
      frame: frame,
      camera: const Pitch3DCamera(targetX: 52.5, distanceScale: 0.62),
      selectedId: 'a1',
    );
    final newFrame = Pitch3DPainter(
      frame: _sampleFrame(),
      camera: const Pitch3DCamera(targetX: 52.5),
      selectedId: 'a1',
    );
    final withFlash = Pitch3DPainter(
      frame: frame,
      camera: const Pitch3DCamera(targetX: 52.5),
      selectedId: 'a1',
      flashType: Pitch3DFlashType.goal,
      flashIntensity: 0.5,
    );
    expect(base.shouldRepaint(same), isFalse);
    expect(base.shouldRepaint(moved), isTrue);
    expect(base.shouldRepaint(otherSelection), isTrue);
    expect(base.shouldRepaint(withZones), isTrue);
    expect(base.shouldRepaint(movedY), isTrue);
    expect(base.shouldRepaint(zoomed), isTrue);
    expect(base.shouldRepaint(newFrame), isTrue);
    expect(base.shouldRepaint(withFlash), isTrue);
  });

  test('Pitch3DPainter paints action poses and all flash overlays', () {
    final base = _sampleFrame();
    const poses = <Pitch3DPose>[
      Pitch3DPose.run,
      Pitch3DPose.kick,
      Pitch3DPose.tackle,
      Pitch3DPose.dive,
      Pitch3DPose.celebrate,
    ];
    final players = <Pitch3DPlayer>[];
    for (var i = 0; i < base.players.length; i++) {
      final p = base.players[i];
      players.add(
        Pitch3DPlayer(
          id: p.id,
          name: p.name,
          slot: p.slot,
          isHome: p.isHome,
          x: p.x,
          y: p.y,
          vx: p.vx,
          vy: p.vy,
          facing: p.facing,
          stride: p.stride,
          shirtColor: p.shirtColor,
          shortsColor: p.shortsColor,
          trimColor: p.trimColor,
          number: p.number,
          yellowCards: p.yellowCards,
          pose: poses[i % poses.length],
          posePhase: 0.5,
          isOwner: p.isOwner,
          selected: p.selected,
          isGoalkeeper: p.isGoalkeeper,
        ),
      );
    }
    final frame = Pitch3DFrame(
      players: players,
      ball: base.ball,
      homeColor: base.homeColor,
      awayColor: base.awayColor,
      homeTrim: base.homeTrim,
      awayTrim: base.awayTrim,
    );
    final camera = Pitch3DCamera.forViewport(
      viewportWidth: 390,
      viewportHeight: 220,
      targetX: 52.5,
      targetY: 34,
    );
    for (final type in Pitch3DFlashType.values) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      Pitch3DPainter(
        frame: frame,
        camera: camera,
        flashType: type,
        flashIntensity: 0.8,
        flashPhase: 0.4,
      ).paint(canvas, const Size(390, 220));
      recorder.endRecording().dispose();
    }
  });

  test('3D renderer sources do not use Random or Cyrillic string literals', () {
    final dir = Directory(
      '${Directory.current.path}/lib/features/match/render3d',
    );
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);
    final cyrillic = RegExp("'[^'\\n]*[\u0400-\u04FF][^'\\n]*'");
    for (final file in files) {
      final text = file
          .readAsStringSync()
          .replaceAll(RegExp(r'//[^\n]*'), '')
          .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
      expect(
        text.contains('Random'),
        isFalse,
        reason: '${file.path} must not use Random',
      );
      expect(
        text.contains('nextDouble'),
        isFalse,
        reason: '${file.path} must not use RNG',
      );
      expect(
        text.contains('nextInt'),
        isFalse,
        reason: '${file.path} must not use RNG',
      );
      expect(
        cyrillic.hasMatch(text),
        isFalse,
        reason: '${file.path} has hardcoded Cyrillic strings',
      );
    }
  });
}
