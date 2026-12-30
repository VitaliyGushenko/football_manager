import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/features/match/render3d/match_3d_frame.dart';
import 'package:footballmanager/features/match/render3d/match_camera.dart';
import 'package:footballmanager/features/match/render3d/math3d.dart';

void main() {
  group('run cycle cadence', () {
    test('jog and sprint stay within realistic step frequency', () {
      // Full cycles per second = stride radians / (2 * pi).
      final jogCycles = runStrideIncrement(4.0, 4.0) / (2 * math.pi);
      expect(jogCycles, inInclusiveRange(1.0, 1.5));
      final sprintCycles = runStrideIncrement(8.0, 8.0) / (2 * math.pi);
      expect(sprintCycles, inInclusiveRange(2.0, 2.5));
    });

    test('fan-out grows with distance and does not depend on frame rate', () {
      final oneStep = runStrideIncrement(4.0, 6.0);
      final twoSteps = runStrideIncrement(2.0, 6.0) * 2;
      expect(oneStep, closeTo(twoSteps, 1e-9));
      expect(runStrideIncrement(0.0, 8.0), 0.0);
    });
  });

  group('official motion', () {
    test('referee speed is capped and cannot teleport with a fast ball', () {
      var x = 10.0;
      var y = 20.0;
      var vx = 0.0;
      var vy = 0.0;
      // The target is 80 m away; the referee must cover it at maxSpeed only.
      const dt = 1 / 60;
      const maxSpeed = 4.6;
      var maxSeen = 0.0;
      for (var i = 0; i < 120; i++) {
        final p = stepOfficialMotion(
          x: x,
          y: y,
          vx: vx,
          vy: vy,
          targetX: 90,
          targetY: 20,
          dt: dt,
          maxSpeed: maxSpeed,
        );
        final stepSpeed = math.sqrt((p.x - x) * (p.x - x) + (p.y - y) * (p.y - y)) / dt;
        if (stepSpeed > maxSeen) maxSeen = stepSpeed;
        x = p.x;
        y = p.y;
        vx = p.vx;
        vy = p.vy;
      }
      expect(maxSeen, lessThanOrEqualTo(maxSpeed + 0.01));
      // At ~4.6 m/s for two seconds he covers ~9 m, nowhere near 80 m.
      expect(x, lessThan(24.0));
      expect(x, greaterThan(12.0));
      // A paused frame (dt = 0) freezes the official in place.
      final frozen = stepOfficialMotion(
        x: x,
        y: y,
        vx: vx,
        vy: vy,
        targetX: 90,
        targetY: 20,
        dt: 0,
        maxSpeed: maxSpeed,
      );
      expect(frozen.x, x);
      expect(frozen.y, y);
    });
  });

  group('Vec3', () {
    test('basic arithmetic', () {
      const a = Vec3(1, 2, 3);
      const b = Vec3(4, 5, 6);
      expect((a + b).x, 5);
      expect((b - a).y, 3);
      expect((a * 2).z, 6);
      expect(a.dot(b), 32);
      expect(a.cross(b).x, -3);
      expect(a.cross(b).y, 6);
      expect(a.cross(b).z, -3);
      expect(const Vec3(3, 4, 0).length, 5);
      final n = const Vec3(0, 3, 4).normalized();
      expect(n.length, closeTo(1, 1e-9));
      expect(const Vec3(0, 0, 0).normalized().length, 0);
    });
  });

  group('CameraProjection', () {
    const camera = Pitch3DCamera(targetX: 52.5);

    test('look-at target maps to viewport center', () {
      final proj = camera.projection(1100, 650);
      final q = proj.project(camera.target)!;
      expect(q.x, closeTo(550, 1e-6));
      expect(q.y, closeTo(325, 1e-6));
    });

    test('+x is screen right, far touchline is above near touchline', () {
      final proj = camera.projection(1100, 650);
      final right = proj.project(const Vec3(70, 34, 0))!;
      final center = proj.project(const Vec3(52.5, 34, 0))!;
      expect(right.x, greaterThan(center.x));
      final far = proj.project(const Vec3(52.5, 68, 0))!;
      final near = proj.project(const Vec3(52.5, 0, 0))!;
      expect(far.y, lessThan(near.y));
    });

    test('whole pitch depth and far corners fit a landscape panel', () {
      final proj = camera.projection(1100, 650);
      final far = proj.project(const Vec3(52.5, 68, 0))!;
      final near = proj.project(const Vec3(52.5, 0, 0))!;
      expect(far.y, greaterThan(0));
      expect(near.y, lessThan(650));
      final farLeft = proj.project(const Vec3(0, 68, 0))!;
      final farRight = proj.project(const Vec3(105, 68, 0))!;
      expect(farLeft.x, greaterThanOrEqualTo(0));
      expect(farRight.x, lessThanOrEqualTo(1100));
      // Goal posts go up from the ground.
      final ground = proj.project(const Vec3(105, 34 - 3.66, 0))!;
      final postTop = proj.project(const Vec3(105, 34 - 3.66, 2.44))!;
      expect(postTop.y, lessThan(ground.y));
    });

    test(
      'portrait panel uses zoomed follow camera and keeps ball area visible',
      () {
        final wide = camera.projection(380, 222);
        final zoomed = Pitch3DCamera.forViewport(
          viewportWidth: 380,
          viewportHeight: 222,
          targetX: 52.5,
          targetY: 34,
        ).projection(380, 222);
        final center = zoomed.project(
          const Vec3(52.5, 34, Pitch3DCamera.targetHeight),
        )!;
        expect(center.x, closeTo(190, 1e-6));
        expect(center.y, closeTo(111, 1e-6));
        for (final y in [24.0, 34.0, 44.0]) {
          final q = zoomed.project(Vec3(52.5, y, 0))!;
          expect(q.y, inInclusiveRange(0, 222));
        }
        final wideScale = wide.project(const Vec3(52.5, 34, 0))!.pixelsPerMeter;
        final zoomScale = zoomed
            .project(const Vec3(52.5, 34, 0))!
            .pixelsPerMeter;
        expect(zoomScale / wideScale, greaterThan(1.4));
      },
    );

    test('point behind the camera returns null', () {
      final proj = camera.projection(1100, 650);
      expect(proj.project(const Vec3(52.5, -150, 45.8)), isNull);
    });
  });

  group('Pitch3DCamera follow', () {
    test('desired target is clamped to pitch bounds', () {
      expect(Pitch3DCamera.desiredTargetX(ballX: 0), Pitch3DCamera.minTargetX);
      expect(
        Pitch3DCamera.desiredTargetX(ballX: 105),
        Pitch3DCamera.maxTargetX,
      );
      expect(Pitch3DCamera.desiredTargetX(ballX: 52.5), closeTo(52.5, 1e-9));
    });

    test('lead prefers the direction of ball movement and is capped', () {
      final right = Pitch3DCamera.desiredTargetX(ballX: 52.5, ballVx: 20);
      final left = Pitch3DCamera.desiredTargetX(ballX: 52.5, ballVx: -20);
      expect(right, greaterThan(52.5));
      expect(left, lessThan(52.5));
      expect(
        right - 52.5,
        lessThanOrEqualTo(25 * Pitch3DCamera.leadSeconds + 1e-9),
      );
    });

    test('smoothing converges without overshoot', () {
      var current = 52.5;
      for (var i = 0; i < 120; i++) {
        current = Pitch3DCamera.smoothTargetX(current, 80, 1 / 60);
        expect(current, lessThanOrEqualTo(80 + 1e-9));
        expect(current, greaterThanOrEqualTo(52.5 - 1e-9));
      }
      expect(current, closeTo(80, 0.1));
      expect(Pitch3DCamera.smoothTargetX(52.5, 80, 0), 52.5);
    });
  });

  group('Pitch3DCamera adaptive framing', () {
    test('distance scale blends between zoomed phone and wide panels', () {
      expect(
        Pitch3DCamera.distanceScaleForWidth(380),
        Pitch3DCamera.zoomMinScale,
      );
      expect(Pitch3DCamera.distanceScaleForWidth(1100), 1.0);
      final mid = Pitch3DCamera.distanceScaleForWidth(575);
      expect(mid, greaterThan(Pitch3DCamera.zoomMinScale));
      expect(mid, lessThan(1.0));
      expect(
        Pitch3DCamera.distanceScaleForWidth(300),
        Pitch3DCamera.zoomMinScale,
      );
      expect(Pitch3DCamera.distanceScaleForWidth(2000), 1.0);
    });

    test('follow factor is full on phones and zero on wide panels', () {
      expect(Pitch3DCamera.followFactorForWidth(380), 1.0);
      expect(Pitch3DCamera.followFactorForWidth(1100), 0.0);
    });

    test('landscape phone uses short side for zoomed follow framing', () {
      // 844x390 и 800x360 — телефон в ландшафте: короткая сторона <430,
      // поэтому камера должна быть приближенной, а не широкой.
      for (final size in const [(844.0, 390.0), (800.0, 360.0)]) {
        expect(
          Pitch3DCamera.distanceScaleForWidth(
            size.$1,
            viewportHeight: size.$2,
          ),
          Pitch3DCamera.zoomMinScale,
        );
        expect(
          Pitch3DCamera.followFactorForWidth(
            size.$1,
            viewportHeight: size.$2,
          ),
          1.0,
        );
      }
      // Большой планшет/десктоп по-прежнему получает широкий план.
      expect(
        Pitch3DCamera.distanceScaleForWidth(1366, viewportHeight: 768),
        1.0,
      );
      expect(
        Pitch3DCamera.followFactorForWidth(1366, viewportHeight: 768),
        0.0,
      );
    });

    test(
      'desiredTargetY follows ball on phones and stays fixed on wide panels',
      () {
        expect(
          Pitch3DCamera.desiredTargetY(viewportWidth: 1100, ballY: 5),
          Pitch3DCamera.halfwayY,
        );
        final low = Pitch3DCamera.desiredTargetY(viewportWidth: 380, ballY: 5);
        final high = Pitch3DCamera.desiredTargetY(
          viewportWidth: 380,
          ballY: 63,
        );
        final mid = Pitch3DCamera.desiredTargetY(viewportWidth: 380, ballY: 34);
        expect(low, Pitch3DCamera.minTargetY);
        expect(high, Pitch3DCamera.maxTargetY);
        expect(mid, closeTo(34, 1e-9));
        expect(low, lessThan(mid));
        expect(high, greaterThan(mid));
        final lead = Pitch3DCamera.desiredTargetY(
          viewportWidth: 380,
          ballY: 34,
          ballVy: 10,
        );
        expect(lead, greaterThan(34));
      },
    );

    test('camera mode overrides auto framing', () {
      expect(
        Pitch3DCamera.distanceScaleForWidth(1100, mode: Pitch3DCameraMode.wide),
        1.0,
      );
      expect(
        Pitch3DCamera.followFactorForWidth(1100, mode: Pitch3DCameraMode.wide),
        0.0,
      );
      expect(
        Pitch3DCamera.distanceScaleForWidth(
          1100,
          mode: Pitch3DCameraMode.follow,
        ),
        Pitch3DCamera.zoomMinScale,
      );
      expect(
        Pitch3DCamera.followFactorForWidth(
          1100,
          mode: Pitch3DCameraMode.follow,
        ),
        1.0,
      );
      expect(
        Pitch3DCamera.distanceScaleForWidth(380, mode: Pitch3DCameraMode.wide),
        1.0,
      );
      expect(
        Pitch3DCamera.followFactorForWidth(380, mode: Pitch3DCameraMode.wide),
        0.0,
      );
      expect(
        Pitch3DCamera.desiredTargetY(
          viewportWidth: 380,
          ballY: 5,
          mode: Pitch3DCameraMode.wide,
        ),
        Pitch3DCamera.halfwayY,
      );
      expect(
        Pitch3DCamera.desiredTargetY(
          viewportWidth: 1100,
          ballY: 5,
          mode: Pitch3DCameraMode.follow,
        ),
        Pitch3DCamera.minTargetY,
      );
      final followWide = Pitch3DCamera.forViewport(
        viewportWidth: 1100,
        viewportHeight: 650,
        targetX: 52.5,
        targetY: 34,
        mode: Pitch3DCameraMode.follow,
      );
      expect(followWide.distanceScale, Pitch3DCamera.zoomMinScale);
      final widePhone = Pitch3DCamera.forViewport(
        viewportWidth: 380,
        viewportHeight: 222,
        targetX: 52.5,
        targetY: 34,
        mode: Pitch3DCameraMode.wide,
      );
      expect(widePhone.distanceScale, 1.0);
    });

    test('behind-goal and tactical presets alter camera geometry', () {
      final behind = Pitch3DCamera.forViewport(
        viewportWidth: 1100,
        viewportHeight: 650,
        targetX: 52.5,
        targetY: 34,
        mode: Pitch3DCameraMode.behindGoal,
      );
      expect(behind.viewMode, Pitch3DCameraMode.behindGoal);
      expect(behind.position.x, lessThan(0));
      expect(behind.position.z, lessThan(8));
      expect(
        Pitch3DCamera.followFactorForWidth(
          1100,
          mode: Pitch3DCameraMode.behindGoal,
        ),
        1.0,
      );
      final behindProj = behind.projection(1100, 650);
      final behindCenter = behindProj.project(behind.target)!;
      expect(behindCenter.x, closeTo(550, 1e-6));
      expect(behindCenter.y, closeTo(325, 1e-6));

      final tactical = Pitch3DCamera.forViewport(
        viewportWidth: 1100,
        viewportHeight: 650,
        targetX: 52.5,
        targetY: 34,
        mode: Pitch3DCameraMode.tactical,
      );
      final broadcast = Pitch3DCamera.forViewport(
        viewportWidth: 1100,
        viewportHeight: 650,
        targetX: 52.5,
        targetY: 34,
        mode: Pitch3DCameraMode.wide,
      );
      expect(tactical.viewMode, Pitch3DCameraMode.tactical);
      expect(tactical.position.z, greaterThan(broadcast.position.z));
      expect(
        tactical.position.y.abs(),
        lessThan(broadcast.position.y.abs()),
      );
      expect(
        Pitch3DCamera.distanceScaleForWidth(
          1100,
          mode: Pitch3DCameraMode.tactical,
        ),
        lessThan(1.0),
      );
      final tacticalProj = tactical.projection(1100, 650);
      final tacticalCenter = tacticalProj.project(tactical.target)!;
      expect(tacticalCenter.x, closeTo(550, 1e-6));
      expect(tacticalCenter.y, closeTo(325, 1e-6));
    });

    test('zoomed camera stays outside the near touchline', () {
      final low = Pitch3DCamera.forViewport(
        viewportWidth: 380,
        viewportHeight: 222,
        targetX: 52.5,
        targetY: Pitch3DCamera.minTargetY,
      );
      final high = Pitch3DCamera.forViewport(
        viewportWidth: 380,
        viewportHeight: 222,
        targetX: 52.5,
        targetY: Pitch3DCamera.maxTargetY,
      );
      expect(low.position.y, lessThan(0));
      expect(high.position.y, lessThan(1.0));
      expect(high.position.z, greaterThan(10));
    });

    test('adaptive smoothing catches up faster and camera blend stays between poses', () {
      final slow = Pitch3DCamera.smoothTarget(52.5, 90, 1 / 60);
      final fast = Pitch3DCamera.smoothTargetFast(52.5, 90, 1 / 60);
      expect(fast, greaterThan(slow));
      expect(fast, lessThan(90));
      expect(Pitch3DCamera.smoothTargetFast(52.5, 90, 0), 52.5);

      final wide = Pitch3DCamera.forViewport(
        viewportWidth: 1100,
        viewportHeight: 650,
        targetX: 52.5,
        targetY: 34,
        mode: Pitch3DCameraMode.wide,
      );
      final tactical = Pitch3DCamera.forViewport(
        viewportWidth: 1100,
        viewportHeight: 650,
        targetX: 52.5,
        targetY: 34,
        mode: Pitch3DCameraMode.tactical,
      );
      final mid = Pitch3DCamera.blend(wide, tactical, 0.5);
      expect(mid.position.z, closeTo((wide.position.z + tactical.position.z) / 2, 1e-6));
      expect(mid.position.y, closeTo((wide.position.y + tactical.position.y) / 2, 1e-6));
      expect(mid.target.x, closeTo(52.5, 1e-6));
    });

    test('behind-goal camera supports both sides and telephoto zoom', () {
      final left = Pitch3DCamera.forViewport(
        viewportWidth: 1100,
        viewportHeight: 650,
        targetX: 52.5,
        targetY: 34,
        mode: Pitch3DCameraMode.behindGoal,
        goalSide: 0,
        zoom: 1.5,
      );
      final right = Pitch3DCamera.forViewport(
        viewportWidth: 1100,
        viewportHeight: 650,
        targetX: 52.5,
        targetY: 34,
        mode: Pitch3DCameraMode.behindGoal,
        goalSide: 1,
        zoom: 1.5,
      );
      expect(left.position.x, lessThan(0));
      expect(right.position.x, greaterThan(Pitch3DCamera.fieldLength));
      expect(left.effectiveFovY, lessThan(Pitch3DCamera.fovYDegrees));
      final leftProjection = left.projection(1100, 650);
      expect(leftProjection.project(right.target), isNotNull);
      final rightProjection = right.projection(1100, 650);
      expect(rightProjection.project(left.target), isNotNull);
    });

    test('user telephoto zoom magnifies figures and enables vertical follow', () {
      final normal = Pitch3DCamera.forViewport(
        viewportWidth: 1100,
        viewportHeight: 650,
        targetX: 52.5,
        targetY: 34,
        mode: Pitch3DCameraMode.wide,
      );
      final zoomed = Pitch3DCamera.forViewport(
        viewportWidth: 1100,
        viewportHeight: 650,
        targetX: 52.5,
        targetY: 34,
        mode: Pitch3DCameraMode.wide,
        zoom: 2.0,
      );
      final normalScale = normal
          .projection(1100, 650)
          .project(const Vec3(52.5, 34, 0))!
          .pixelsPerMeter;
      final zoomedScale = zoomed
          .projection(1100, 650)
          .project(const Vec3(52.5, 34, 0))!
          .pixelsPerMeter;
      expect(zoomedScale / normalScale, closeTo(2.08, 0.05));
      expect(zoomed.effectiveFovY, closeTo(Pitch3DCamera.fovYDegrees / 2.0, 1e-6));
      expect(
        Pitch3DCamera.desiredTargetY(
          viewportWidth: 1100,
          ballY: 60,
          mode: Pitch3DCameraMode.wide,
        ),
        Pitch3DCamera.halfwayY,
      );
      expect(
        Pitch3DCamera.desiredTargetY(
          viewportWidth: 1100,
          ballY: 60,
          mode: Pitch3DCameraMode.wide,
          followOverride: 1.0,
        ),
        Pitch3DCamera.maxTargetY,
      );
    });
  });

  group('Pitch3DCamera manual aim view', () {
    test('sits behind the shooter and above the pitch', () {
      final right = Pitch3DCamera.forManualAim(
        playerX: 70,
        playerY: 34,
        attackDirection: 1,
        aimTargetY: 34,
      );
      expect(
        right.position.x,
        closeTo(70 - Pitch3DCamera.aimBackOffset, 1e-9),
      );
      expect(right.position.y, 34);
      expect(right.position.z, Pitch3DCamera.aimHeight);
      expect(right.position.z, greaterThan(1.9));

      final left = Pitch3DCamera.forManualAim(
        playerX: 35,
        playerY: 34,
        attackDirection: -1,
        aimTargetY: 34,
      );
      expect(
        left.position.x,
        closeTo(35 + Pitch3DCamera.aimBackOffset, 1e-9),
      );
      expect(left.target.x, lessThan(35));
      expect(right.target.x, greaterThan(70));
    });

    test('keeps the shooter, goal mouth and arrow endpoint in frame', () {
      const viewports = <(double, double)>[(900, 506), (390, 220)];
      const cases = <(double, double, double, double)>[
        (70, 34, 1, 34),
        (70, 12, 1, 39.8),
        (35, 34, -1, 34),
        (35, 56, -1, 28.2),
      ];
      for (final viewport in viewports) {
        for (final c in cases) {
          final camera = Pitch3DCamera.forManualAim(
            playerX: c.$1,
            playerY: c.$2,
            attackDirection: c.$3,
            aimTargetY: c.$4,
          );
          final proj = camera.projection(viewport.$1, viewport.$2);
          final goalX = c.$3 > 0 ? Pitch3DCamera.fieldLength : 0.0;
          final points = <Vec3>[
            Vec3(c.$1, c.$2, 0),
            Vec3(c.$1, c.$2, 1.9),
            Vec3(goalX, c.$4, Pitch3DCamera.aimLookHeight),
            Vec3(goalX, 30.34, Pitch3DCamera.aimLookHeight),
            Vec3(goalX, 37.66, Pitch3DCamera.aimLookHeight),
          ];
          for (final p in points) {
            final q = proj.project(p);
            expect(
              q,
              isNotNull,
              reason: 'case $c point $p viewport $viewport',
            );
            expect(q!.x, inInclusiveRange(0, viewport.$1), reason: 'x $c $p');
            expect(
              q.y,
              inInclusiveRange(0, viewport.$2),
              reason: 'y $c $p',
            );
          }
        }
      }
    });
  });
}
