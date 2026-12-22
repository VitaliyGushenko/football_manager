import 'dart:math' as math;
import 'dart:ui' show Color;

import 'math3d.dart';

/// Action pose for the procedural player figure.
enum Pitch3DPose { run, kick, tackle, dive, celebrate }

/// Event flash overlay drawn on top of the 3D scene.
enum Pitch3DFlashType { none, goal, save, block, foul, yellowCard, redCard }

/// One player in a 3D render frame. Positions are in pitch meters.
class Pitch3DPlayer {
  const Pitch3DPlayer({
    required this.id,
    required this.name,
    required this.slot,
    required this.isHome,
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.facing,
    required this.stride,
    required this.shirtColor,
    required this.shortsColor,
    required this.trimColor,
    this.intent = 'shape',
    this.number,
    this.yellowCards = 0,
    this.pose = Pitch3DPose.run,
    this.posePhase = 0.0,
    this.isOwner = false,
    this.selected = false,
    this.isGoalkeeper = false,
  });

  final String id;
  final String name;
  final String slot;
  final bool isHome;
  final int? number;

  /// World position in meters.
  final double x;
  final double y;

  /// Velocity in m/s (used for animation and facing).
  final double vx;
  final double vy;

  /// Heading in radians in the world XY plane.
  final double facing;

  /// Run cycle phase in radians.
  final double stride;

  final Color shirtColor;
  final Color shortsColor;
  final Color trimColor;

  /// Simulation intent (shape, press, shoot, ...), for future pose tweaks.
  final String intent;
  final int yellowCards;

  /// Current action pose (kick, tackle, dive, celebrate) and its progress 0..1.
  final Pitch3DPose pose;
  final double posePhase;
  final bool isOwner;
  final bool selected;
  final bool isGoalkeeper;
}

/// Ball state in a 3D render frame. Coordinates are pitch meters, z is height.
class Pitch3DBall {
  const Pitch3DBall({
    required this.x,
    required this.y,
    this.z = 0.0,
    this.vx = 0.0,
    this.vy = 0.0,
    this.vz = 0.0,
    this.trail = const <Vec3>[],
  });

  final double x;
  final double y;
  final double z;
  final double vx;
  final double vy;
  final double vz;

  /// Recent ball positions (world meters, including z) for a motion trail.
  final List<Vec3> trail;

  double get speed => math.sqrt(vx * vx + vy * vy + vz * vz);
}

/// Complete scene snapshot consumed by [Pitch3DPainter].
class Pitch3DFrame {
  const Pitch3DFrame({
    required this.players,
    required this.ball,
    required this.homeColor,
    required this.awayColor,
    required this.homeTrim,
    required this.awayTrim,
  });

  final List<Pitch3DPlayer> players;
  final Pitch3DBall ball;
  final Color homeColor;
  final Color awayColor;
  final Color homeTrim;
  final Color awayTrim;
}
