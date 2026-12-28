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

  test('controlled marker geometry stays above head and readable', () {
    for (final h in [14.0, 28.0, 60.0, 120.0]) {
      final g = controlledMarkerGeometry(
        groundX: 180,
        groundY: 400,
        figureHeight: h,
        time: 1.7,
        seed: 42,
      );
      expect(g.size, inInclusiveRange(10.0, 16.0));
      expect(g.tip.dx, 180);
      expect(g.tip.dy, lessThan(400 - h));
      expect(g.left.dy, lessThan(g.tip.dy));
      expect(g.right.dy, lessThan(g.tip.dy));
      expect(g.left.dx, lessThan(g.tip.dx));
      expect(g.right.dx, greaterThan(g.tip.dx));
    }
    final a = controlledMarkerGeometry(
      groundX: 180,
      groundY: 400,
      figureHeight: 30,
      time: 0.3,
      seed: 1,
      reduceMotion: true,
    );
    final b = controlledMarkerGeometry(
      groundX: 180,
      groundY: 400,
      figureHeight: 30,
      time: 2.3,
      seed: 1,
      reduceMotion: true,
    );
    expect(a.tip, b.tip);
  });

  test('controlled marker paints separately from tap selection', () {
    final frame = _sampleFrame();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final painter = Pitch3DPainter(
      frame: frame,
      camera: Pitch3DCamera.forViewport(
        viewportWidth: 360,
        viewportHeight: 640,
        targetX: 52.5,
        targetY: 34,
      ),
      selectedId: 'a1',
      controlledId: 'h2',
    );
    painter.paint(canvas, const Size(360, 640));
    recorder.endRecording().dispose();
    final same = Pitch3DPainter(
      frame: frame,
      camera: Pitch3DCamera.forViewport(
        viewportWidth: 360,
        viewportHeight: 640,
        targetX: 52.5,
        targetY: 34,
      ),
      selectedId: 'a1',
      controlledId: 'h2',
    );
    final otherControlled = Pitch3DPainter(
      frame: frame,
      camera: Pitch3DCamera.forViewport(
        viewportWidth: 360,
        viewportHeight: 640,
        targetX: 52.5,
        targetY: 34,
      ),
      selectedId: 'a1',
      controlledId: 'a2',
    );
    expect(painter.shouldRepaint(same), isFalse);
    expect(painter.shouldRepaint(otherControlled), isTrue);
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

  test('Pitch3DPainter paints all v0.39 action poses', () {
    final base = _sampleFrame();
    const poses = <Pitch3DPose>[
      Pitch3DPose.cross,
      Pitch3DPose.longPass,
      Pitch3DPose.firstTouch,
      Pitch3DPose.chestControl,
      Pitch3DPose.jumpHeader,
      Pitch3DPose.volley,
      Pitch3DPose.jockey,
      Pitch3DPose.backpedal,
      Pitch3DPose.sprint,
      Pitch3DPose.gkSet,
      Pitch3DPose.gkDiveLow,
      Pitch3DPose.gkDiveHigh,
      Pitch3DPose.gkPunch,
    ];
    final players = <Pitch3DPlayer>[];
    for (var i = 0; i < poses.length; i++) {
      final p = base.players[i % base.players.length];
      players.add(
        Pitch3DPlayer(
          id: 'pose-$i',
          name: p.name,
          slot: p.slot,
          isHome: p.isHome,
          x: 20.0 + i * 4.0,
          y: 20.0 + (i % 4) * 7.0,
          vx: p.vx,
          vy: p.vy,
          facing: p.facing,
          stride: p.stride,
          shirtColor: p.shirtColor,
          shortsColor: p.shortsColor,
          trimColor: p.trimColor,
          pose: poses[i],
          posePhase: 0.5,
          previousPose: Pitch3DPose.run,
          poseBlend: 1.0,
          appearanceSeed: i + 1,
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
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    Pitch3DPainter(
      frame: frame,
      camera: const Pitch3DCamera(targetX: 52.5),
    ).paint(canvas, const Size(900, 600));
    recorder.endRecording().dispose();
  });

  test('figure and ball scale keep realistic pitch proportions', () {
    expect(Pitch3DPainter.playerVisualHeight, inInclusiveRange(2.0, 2.4));
    expect(Pitch3DPainter.ballVisualRadius, inInclusiveRange(0.25, 0.35));
    // Wide panels use world scale; tiny panels clamp to a readable minimum.
    final wide = Pitch3DPainter.figureHeightPixels(9.0, 0);
    expect(wide, greaterThan(Pitch3DPainter.minFigurePixels));
    expect(
      Pitch3DPainter.figureHeightPixels(3.0, 0),
      Pitch3DPainter.minFigurePixels,
    );
  });

  test('appearance seed is deterministic and distinct per player', () {
    expect(playerAppearanceSeed('player:1'), playerAppearanceSeed('player:1'));
    expect(
      playerAppearanceSeed('player:1'),
      isNot(playerAppearanceSeed('player:2')),
    );
    expect(playerAppearanceSeed('player:1'), greaterThanOrEqualTo(0));
  });

  test('Pitch3DPainter paints varied appearances, blended poses and particles', () {
    final base = _sampleFrame();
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
          pose: i.isEven ? Pitch3DPose.kick : Pitch3DPose.celebrate,
          posePhase: 0.42,
          previousPose: Pitch3DPose.run,
          previousPosePhase: 0.0,
          poseBlend: 0.5,
          energy: 22.0 + i * 17,
          appearanceSeed: playerAppearanceSeed('seed-$i'),
          isOwner: p.isOwner,
          selected: p.selected,
          isGoalkeeper: p.isGoalkeeper,
        ),
      );
    }
    final frame = Pitch3DFrame(
      players: players,
      ball: Pitch3DBall(
        x: base.ball.x,
        y: base.ball.y,
        z: base.ball.z,
        vx: base.ball.vx,
        vy: base.ball.vy,
        vz: base.ball.vz,
        trail: base.ball.trail,
        spin: 1.7,
      ),
      homeColor: base.homeColor,
      awayColor: base.awayColor,
      homeTrim: base.homeTrim,
      awayTrim: base.awayTrim,
      particles: const [
        Pitch3DParticle(x: 52, y: 35, z: 0.4, age: 0.15, life: 0.4),
        Pitch3DParticle(
          x: 55,
          y: 33,
          z: 0.1,
          age: 0.25,
          life: 0.5,
          color: Color(0xFF87B77F),
        ),
      ],
    );
    for (final mode in Pitch3DCameraMode.values) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      Pitch3DPainter(
        frame: frame,
        camera: Pitch3DCamera.forViewport(
          viewportWidth: 800,
          viewportHeight: 450,
          targetX: 52.5,
          targetY: 34,
          mode: mode,
          shakeX: 1.5,
          shakeY: -1.0,
        ),
        selectedId: 'a1',
      ).paint(canvas, const Size(800, 450));
      recorder.endRecording().dispose();
    }
  });

  test('Pitch3DPainter paints weather, low effects and tactical hints', () {
    final base = _sampleFrame();
    for (final weather in Pitch3DWeather.values) {
      final frame = Pitch3DFrame(
        players: base.players,
        ball: base.ball,
        homeColor: base.homeColor,
        awayColor: base.awayColor,
        homeTrim: base.homeTrim,
        awayTrim: base.awayTrim,
        weather: weather,
        time: 1.4,
        ownerId: 'h2',
        passTargetId: 'a1',
      );
      final tactical = Pitch3DTacticalData(
        passLines: const [
          Pitch3DTacticalLine(fromId: 'h2', toId: 'a1', risk: 0.2),
          Pitch3DTacticalLine(fromId: 'h2', toId: 'a2', risk: 0.8),
        ],
        offsideX: 62,
        pressX: 53,
        pressY: 35,
        pressRadius: 4.2,
        intentFromId: 'a1',
        intentX: 65,
        intentY: 38,
        heat: List<double>.generate(48, (i) => (i % 7) / 6.0),
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      Pitch3DPainter(
        frame: frame,
        camera: Pitch3DCamera.forViewport(
          viewportWidth: 600,
          viewportHeight: 340,
          targetX: 52.5,
          targetY: 34,
        ),
        selectedId: 'a1',
        tactical: tactical,
        lowEffects: weather == Pitch3DWeather.rain,
        showZones: true,
      ).paint(canvas, const Size(600, 340));
      recorder.endRecording().dispose();
    }
    final basePainter = Pitch3DPainter(
      frame: base,
      camera: const Pitch3DCamera(targetX: 52.5),
      tactical: const Pitch3DTacticalData(offsideX: 60),
    );
    final withTactical = Pitch3DPainter(
      frame: base,
      camera: const Pitch3DCamera(targetX: 52.5),
      tactical: const Pitch3DTacticalData(offsideX: 62),
    );
    final withLow = Pitch3DPainter(
      frame: base,
      camera: const Pitch3DCamera(targetX: 52.5),
      tactical: const Pitch3DTacticalData(offsideX: 60),
      lowEffects: true,
    );
    expect(basePainter.shouldRepaint(withTactical), isTrue);
    expect(basePainter.shouldRepaint(withLow), isTrue);
  });

  test('Pitch3DPainter paints all action poses, world crowd and broadcast hints', () {
    final base = _sampleFrame();
    final players = <Pitch3DPlayer>[];
    final poses = Pitch3DPose.values;
    for (var i = 0; i < poses.length; i++) {
      final p = base.players[i % base.players.length];
      players.add(
        Pitch3DPlayer(
          id: i == 0 ? '__referee' : 'p$i',
          name: p.name,
          slot: p.slot,
          isHome: p.isHome,
          x: 12.0 + i * 5.5,
          y: 14.0 + (i % 5) * 9.0,
          vx: i.isEven ? 3.5 : -2.0,
          vy: i % 3 == 0 ? 2.0 : -1.0,
          facing: i * 0.7,
          stride: i * 0.9,
          shirtColor: p.shirtColor,
          shortsColor: p.shortsColor,
          trimColor: p.trimColor,
          number: i + 1,
          pose: poses[i],
          posePhase: 0.45,
          previousPose: Pitch3DPose.run,
          poseBlend: 0.6,
          isGoalkeeper: i % 6 == 0,
          yellowCards: i % 4 == 0 ? 1 : 0,
          appearanceSeed: playerAppearanceSeed('pose-$i'),
          energy: 100.0 - i * 3,
        ),
      );
    }
    for (final weather in Pitch3DWeather.values) {
      final frame = Pitch3DFrame(
        players: players,
        ball: Pitch3DBall(
          x: 52,
          y: 36,
          z: 1.8,
          vx: 12,
          vy: -3,
          vz: -2,
          trail: const [Vec3(48, 35, 0.4), Vec3(50, 35.5, 1.2)],
          spin: 2.2,
        ),
        homeColor: base.homeColor,
        awayColor: base.awayColor,
        homeTrim: base.homeTrim,
        awayTrim: base.awayTrim,
        weather: weather,
        time: 3.2,
        dangerLevel: 0.8,
        ballInPlay: false,
        setPieceType: 'corner',
        homeAttackDirection: 1.0,
        offsideFlag: true,
      );
      for (final mode in Pitch3DCameraMode.values) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        Pitch3DPainter(
          frame: frame,
          camera: Pitch3DCamera.forViewport(
            viewportWidth: 900,
            viewportHeight: 500,
            targetX: 52.5,
            targetY: 34,
            mode: mode,
            goalSide: mode == Pitch3DCameraMode.behindGoal ? 1 : 0,
            zoom: mode == Pitch3DCameraMode.behindGoal ? 1.5 : 1.0,
          ),
          showZones: mode == Pitch3DCameraMode.tactical,
          selectedId: 'p1',
          flashType: weather == Pitch3DWeather.evening
              ? Pitch3DFlashType.goal
              : Pitch3DFlashType.none,
          flashIntensity: 0.7,
          flashPhase: 0.4,
          lowEffects: weather == Pitch3DWeather.rain,
        ).paint(canvas, const Size(900, 500));
        recorder.endRecording().dispose();
      }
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
