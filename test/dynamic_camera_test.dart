import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/features/match/render3d/camera_framing.dart';
import 'package:footballmanager/features/match/render3d/match_camera.dart';
import 'package:footballmanager/features/match/render3d/math3d.dart';

void main() {
  const dt = 1.0 / 60.0;

  CameraFramingResult step(
    CameraFramingState state,
    Size size, {
    required Vec3 ball,
    Vec3? feet,
    Vec3? head,
    Vec3 focusVelocity = const Vec3(0, 0, 0),
    Vec3 ballVelocity = const Vec3(0, 0, 0),
    double userZoom = 1.0,
    bool reduceMotion = false,
    bool manualControls = false,
    Pitch3DCameraMode mode = Pitch3DCameraMode.auto,
    bool snap = false,
  }) {
    final base = Pitch3DCamera.distanceScaleForWidth(
      size.width,
      viewportHeight: size.height,
      mode: mode,
    );
    final input = CameraFramingInput(
      viewport: size,
      safeRect: CameraFramingSolver.safeRectFor(
        size,
        manualControls: manualControls,
      ),
      ball: ball,
      ballVelocity: ballVelocity,
      focusFeet: feet,
      focusHead: head,
      focusVelocity: focusVelocity,
      baseScale: base,
      currentMultiplier: state.multiplier,
      mode: mode,
      followFactor: Pitch3DCamera.followFactorForWidth(
        size.width,
        viewportHeight: size.height,
        mode: mode,
      ),
      reduceMotion: reduceMotion,
      userZoom: userZoom,
      dt: dt,
      snapCenter: snap,
    );
    return CameraFramingSolver.step(input, state);
  }

  void expectFocusInside(
    Size size,
    CameraFramingResult result,
    Vec3 feet,
    Vec3 head, {
    double margin = 0.0,
  }) {
    final base = Pitch3DCamera.distanceScaleForWidth(
      size.width,
      viewportHeight: size.height,
    );
    final scale = (base * result.multiplier).clamp(0.5, 1.0).toDouble();
    final camera = Pitch3DCamera.forViewport(
      viewportWidth: size.width,
      viewportHeight: size.height,
      targetX: result.targetX,
      targetY: result.targetY,
      distanceScaleOverride: scale,
    );
    final proj = camera.projection(size.width, size.height);
    final safe = CameraFramingSolver.safeRectFor(
      size,
      manualControls: true,
    ).deflate(margin);
    for (final p in [feet, head]) {
      final q = proj.project(p);
      expect(q, isNotNull);
      expect(q!.x, inInclusiveRange(safe.left - 0.5, safe.right + 0.5));
      expect(q.y, inInclusiveRange(safe.top - 0.5, safe.bottom + 0.5));
    }
  }

  test('focus stays in safe rect on phone portrait sizes', () {
    for (final size in const [Size(360, 640), Size(390, 844)]) {
      for (final extreme in [false, true]) {
        var state = const CameraFramingState();
        final ball = extreme ? const Vec3(100, 60, 0) : const Vec3(52.5, 34, 0);
        for (var i = 0; i < 120; i++) {
          final feet = Vec3(5 + i * 0.02, 5 + i * 0.012, 0);
          final head = Vec3(feet.x, feet.y, 1.9);
          final result = step(
            state,
            size,
            ball: ball,
            feet: feet,
            head: head,
            focusVelocity: const Vec3(8, 4.8, 0),
            manualControls: true,
            snap: i == 0,
          );
          expect(
            (result.multiplier - state.multiplier).abs(),
            lessThanOrEqualTo(0.031),
          );
          state = CameraFramingState(
            targetX: result.targetX,
            targetY: result.targetY,
            multiplier: result.multiplier,
            zoomInHold: result.zoomInHold,
          );
          if (i >= 48) {
            expectFocusInside(size, result, feet, head);
          }
        }
      }
    }
  });

  test('diagonal run across field keeps focus on screen after settling', () {
    const size = Size(390, 844);
    var state = const CameraFramingState();
    var outsideAfterSettle = 0;
    for (var i = 0; i < 600; i++) {
      final t = i * dt;
      final x = (8 + t * 9.0).clamp(8.0, 97.0);
      final y = (10 + t * 4.5).clamp(10.0, 58.0);
      final feet = Vec3(x, y, 0);
      final head = Vec3(x, y, 1.9);
      final ball = Vec3(
        (x + 8).clamp(0.0, 105.0),
        (y + 3).clamp(0.0, 68.0),
        0.11,
      );
      final result = step(
        state,
        size,
        ball: ball,
        feet: feet,
        head: head,
        focusVelocity: const Vec3(9, 4.5, 0),
        ballVelocity: const Vec3(9, 4.5, 0),
        manualControls: true,
        snap: i == 0,
      );
      final delta = (result.multiplier - state.multiplier).abs();
      expect(delta, lessThanOrEqualTo(0.031));
      state = CameraFramingState(
        targetX: result.targetX,
        targetY: result.targetY,
        multiplier: result.multiplier,
        zoomInHold: result.zoomInHold,
      );
      if (i > 50) {
        try {
          expectFocusInside(size, result, feet, head);
        } catch (_) {
          outsideAfterSettle++;
        }
      }
    }
    expect(outsideAfterSettle, lessThanOrEqualTo(2));
  });

  test('landscape 800x360 keeps focus inside and does not oscillate', () {
    const size = Size(800, 360);
    var state = const CameraFramingState();
    final multipliers = <double>[];
    for (var i = 0; i < 600; i++) {
      final result = step(
        state,
        size,
        ball: const Vec3(52.5, 34, 0.11),
        feet: const Vec3(52.5, 34, 0),
        head: const Vec3(52.5, 34, 1.9),
        snap: i == 0,
      );
      state = CameraFramingState(
        targetX: result.targetX,
        targetY: result.targetY,
        multiplier: result.multiplier,
        zoomInHold: result.zoomInHold,
      );
      multipliers.add(result.multiplier);
    }
    final settled = multipliers.skip(180).toList();
    final variation =
        settled.reduce(math.max) - settled.reduce(math.min);
    expect(variation, lessThan(0.02));
    expect(settled.last, greaterThanOrEqualTo(0.879));
    final lastResult = step(
      state,
      size,
      ball: const Vec3(52.5, 34, 0.11),
      feet: const Vec3(52.5, 34, 0),
      head: const Vec3(52.5, 34, 1.9),
    );
    expectFocusInside(
      size,
      lastResult,
      const Vec3(52.5, 34, 0),
      const Vec3(52.5, 34, 1.9),
    );
  });

  test('manual user zoom disables cosmetic zoom-in', () {
    const size = Size(390, 844);
    var state = const CameraFramingState();
    for (var i = 0; i < 180; i++) {
      final result = step(
        state,
        size,
        ball: const Vec3(52.5, 34, 0.11),
        feet: const Vec3(52.5, 34, 0),
        head: const Vec3(52.5, 34, 1.9),
        userZoom: 1.5,
        manualControls: true,
        snap: i == 0,
      );
      state = CameraFramingState(
        targetX: result.targetX,
        targetY: result.targetY,
        multiplier: result.multiplier,
        zoomInHold: result.zoomInHold,
      );
      expect(result.multiplier, closeTo(1.0, 1e-6));
    }
  });

  test('reduceMotion disables zoom-in and remains stable', () {
    const size = Size(390, 844);
    var state = const CameraFramingState();
    for (var i = 0; i < 180; i++) {
      final result = step(
        state,
        size,
        ball: const Vec3(52.5, 34, 0.11),
        feet: const Vec3(52.5, 34, 0),
        head: const Vec3(52.5, 34, 1.9),
        reduceMotion: true,
        manualControls: true,
        snap: i == 0,
      );
      expect(result.multiplier, lessThanOrEqualTo(1.0000001));
      expect(result.multiplier, greaterThanOrEqualTo(0.9999999));
      state = CameraFramingState(
        targetX: result.targetX,
        targetY: result.targetY,
        multiplier: result.multiplier,
        zoomInHold: result.zoomInHold,
      );
    }
  });

  test('focus=null follows ball like the old desiredTargetX', () {
    const size = Size(390, 844);
    var state = const CameraFramingState();
    CameraFramingResult? last;
    for (var i = 0; i < 240; i++) {
      last = step(
        state,
        size,
        ball: const Vec3(30, 22, 0.11),
        ballVelocity: const Vec3(5, 1, 0),
        snap: i == 0,
      );
      state = CameraFramingState(
        targetX: last.targetX,
        targetY: last.targetY,
        multiplier: last.multiplier,
        zoomInHold: last.zoomInHold,
      );
    }
    final expected = Pitch3DCamera.desiredTargetX(
      ballX: 30,
      ballVx: 5,
      leadSeconds: 0.35,
    );
    expect(last!.targetX, closeTo(expected, 0.05));
  });

  test('wide mode stays at full pitch framing', () {
    const size = Size(800, 360);
    var state = const CameraFramingState();
    for (var i = 0; i < 60; i++) {
      final result = step(
        state,
        size,
        ball: const Vec3(40, 20, 0.11),
        feet: const Vec3(40, 20, 0),
        head: const Vec3(40, 20, 1.9),
        mode: Pitch3DCameraMode.wide,
        snap: i == 0,
      );
      expect(result.targetY, 34.0);
      expect(result.multiplier, 1.0);
      state = CameraFramingState(
        targetX: result.targetX,
        targetY: result.targetY,
        multiplier: result.multiplier,
        zoomInHold: result.zoomInHold,
      );
    }
  });
}
