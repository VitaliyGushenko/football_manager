import 'dart:math' as math;
import 'dart:ui' show Color;

import 'math3d.dart';

/// Action pose for the procedural player figure.
enum Pitch3DPose {
  run,
  kick,
  pass,
  tackle,
  slide,
  dive,
  catchBall,
  celebrate,
  dejected,
  header,
  throwIn,
  foul,
  fall,
  injured,
  card,
  ready,
  call,
  handsOnKnees,
  applause,
  point,
  // v0.39+: readable action poses.
  cross,
  longPass,
  firstTouch,
  chestControl,
  jumpHeader,
  volley,
  jockey,
  backpedal,
  sprint,
  gkSet,
  gkDiveLow,
  gkDiveHigh,
  gkPunch,
}

/// Event flash overlay drawn on top of the 3D scene.
enum Pitch3DFlashType { none, goal, save, block, foul, yellowCard, redCard }

/// Deterministic stadium conditions derived from the fixture/stadium.
enum Pitch3DWeather { day, evening, rain }

/// Deterministic appearance seed derived from a player id (no RNG).
int playerAppearanceSeed(String id) {
  var hash = 2166136261;
  for (final unit in id.codeUnits) {
    hash ^= unit;
    hash = (hash * 16777619) & 0x7fffffff;
  }
  return hash & 0x7fffffff;
}

/// World-space cosmetic particle (dust, grass, spark) drawn by the painter.
class Pitch3DParticle {
  const Pitch3DParticle({
    required this.x,
    required this.y,
    required this.z,
    this.vx = 0.0,
    this.vy = 0.0,
    this.vz = 0.0,
    this.age = 0.0,
    this.life = 0.45,
    this.size = 0.35,
    this.color = const Color(0xFFD8D2B8),
  });

  final double x;
  final double y;
  final double z;
  final double vx;
  final double vy;
  final double vz;
  final double age;
  final double life;
  final double size;
  final Color color;
}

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
    this.isControlled = false,
    this.isGoalkeeper = false,
    this.energy = 100.0,
    this.appearanceSeed = 0,
    this.previousPose = Pitch3DPose.run,
    this.previousPosePhase = 0.0,
    this.poseBlend = 1.0,
    this.offBalance = false,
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

  /// Управляемый игрок карьеры (отдельно от выбранного тапом [selected]).
  final bool isControlled;
  final bool isGoalkeeper;

  /// Remaining energy 0..100 (drives fatigue posture and chip indicator).
  final double energy;

  /// Deterministic appearance seed derived from the player id.
  final int appearanceSeed;

  /// Previous pose and blend factor for smooth pose transitions.
  final Pitch3DPose previousPose;
  final double previousPosePhase;
  final double poseBlend;

  /// Пошатывание/потеря равновесия (визуальный наклон, на исходы не влияет).
  final bool offBalance;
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
    this.spin = 0.0,
    this.flightKind = '',
  });

  final double x;
  final double y;
  final double z;
  final double vx;
  final double vy;
  final double vz;

  /// Recent ball positions (world meters, including z) for a motion trail.
  final List<Vec3> trail;

  /// Accumulated spin angle in radians (roll/curve visual).
  final double spin;

  /// Engine flight kind name (pass/longPass/shot/clear/parry/empty).
  final String flightKind;

  double get speed => math.sqrt(vx * vx + vy * vy + vz * vz);
}

/// One suggested pass line with interception risk (0 safe .. 1 risky).
class Pitch3DTacticalLine {
  const Pitch3DTacticalLine({
    required this.fromId,
    required this.toId,
    this.risk = 0.0,
  });

  final String fromId;
  final String toId;
  final double risk;
}

/// Presentation-only tactical hints drawn on pause/replay for the selected
/// player: pass lines, offside line, pressing radius, intent arrow and heatmap.
class Pitch3DTacticalData {
  const Pitch3DTacticalData({
    this.passLines = const <Pitch3DTacticalLine>[],
    this.offsideX,
    this.pressX,
    this.pressY,
    this.pressRadius = 3.5,
    this.intentFromId,
    this.intentX,
    this.intentY,
    this.heat = const <double>[],
  });

  final List<Pitch3DTacticalLine> passLines;
  final double? offsideX;
  final double? pressX;
  final double? pressY;
  final double pressRadius;
  final String? intentFromId;
  final double? intentX;
  final double? intentY;

  /// 8 x 6 row-major heat values 0..1.
  final List<double> heat;
}

/// Run-cycle phase increment (radians) for [distance] metres travelled at
/// [speed] m/s. Tuned to realistic cadence: ~1.3 cycles/s at 4 m/s and
/// ~2.3 cycles/s at 8 m/s.
double runStrideIncrement(double distance, double speed) {
  final sprint = (speed / 8.0).clamp(0.0, 1.0).toDouble();
  return distance * (2.15 - 0.35 * sprint);
}

/// Deterministic referee position following the play diagonally.
(double, double) refereePositionForBall(double ballX, double ballY) {
  final x = (ballX - 6 + math.sin(ballY * 0.13) * 4.0)
      .clamp(8.0, 97.0)
      .toDouble();
  final y = (ballY + 5 + math.cos(ballX * 0.11) * 4.0)
      .clamp(8.0, 60.0)
      .toDouble();
  return (x, y);
}

/// Deterministic assistant referee position along the far touchline.
(double, double) linesmanPositionForBall(double ballX, double ballY) {
  final x = ballX.clamp(5.0, 100.0).toDouble();
  return (x, 70.5);
}

/// Speed-limited, accelerating movement for match officials. Keeps the
/// referee and assistant referee from teleporting along with a fast ball.
({double x, double y, double vx, double vy}) stepOfficialMotion({
  required double x,
  required double y,
  required double vx,
  required double vy,
  required double targetX,
  required double targetY,
  required double dt,
  required double maxSpeed,
}) {
  if (dt <= 0) return (x: x, y: y, vx: vx, vy: vy);
  final dx = targetX - x;
  final dy = targetY - y;
  final dist = math.sqrt(dx * dx + dy * dy);
  var desiredVx = 0.0;
  var desiredVy = 0.0;
  if (dist > 0.7) {
    final speed = math.min(maxSpeed, dist * 1.5);
    desiredVx = dx / dist * speed;
    desiredVy = dy / dist * speed;
  }
  final k = 1.0 - math.exp(-4.5 * dt);
  vx += (desiredVx - vx) * k;
  vy += (desiredVy - vy) * k;
  final speed = math.sqrt(vx * vx + vy * vy);
  if (speed > maxSpeed) {
    vx = vx / speed * maxSpeed;
    vy = vy / speed * maxSpeed;
  }
  if (speed < 0.05) {
    vx = 0.0;
    vy = 0.0;
  }
  x = (x + vx * dt).clamp(0.5, 104.5);
  y = (y + vy * dt).clamp(0.5, 67.5);
  return (x: x, y: y, vx: vx, vy: vy);
}

/// Presentation-only aiming arrow for the manual player shot.
class Pitch3DShotAim {
  const Pitch3DShotAim({
    required this.targetY,
    required this.power,
    required this.charging,
  });

  /// Цель на линии ворот по оси Y (в метрах поля).
  final double targetY;

  /// Сила удара 0..1.
  final double power;

  /// Идёт ли заряд силы.
  final bool charging;

  /// Попадает ли цель в створ ворот (штанги на 34 ± 3.66).
  bool get onTarget => targetY >= 30.34 && targetY <= 37.66;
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
    this.particles = const <Pitch3DParticle>[],
    this.weather = Pitch3DWeather.evening,
    this.time = 0.0,
    this.ownerId,
    this.passTargetId,
    this.referee,
    this.linesman,
    this.inactivePlayers = const <Pitch3DPlayer>[],
    this.dangerLevel = 0.0,
    this.ballInPlay = true,
    this.setPieceType = '',
    this.homeAttackDirection = 1.0,
    this.offsideFlag = false,
    this.homeScore = 0,
    this.awayScore = 0,
    this.setPiecePhase = '',
    this.setPieceProgress = 0.0,
    this.setPieceSpotX = 0.0,
    this.setPieceSpotY = 0.0,
    this.setPieceAttackDirection = 1.0,
    this.setPieceTakerId,
    this.penaltyActive = false,
    this.penaltyGoalX = 0.0,
    this.crowdFill = 1.0,
    this.stadiumTier = 1,
    this.stadiumName = '',
    this.competitionName = '',
    this.shotAim,
  });

  final List<Pitch3DPlayer> players;
  final Pitch3DBall ball;

  /// Animated officials supplied by the view (stride/velocity/facing).
  final Pitch3DPlayer? referee;
  final Pitch3DPlayer? linesman;
  final Color homeColor;
  final Color awayColor;
  final Color homeTrim;
  final Color awayTrim;

  /// Short-lived world-space effects (dust, grass clippings, etc).
  final List<Pitch3DParticle> particles;

  /// Stadium weather/time-of-day preset and presentation clock (seconds).
  final Pitch3DWeather weather;
  final double time;

  /// Current ball owner and pass receiver/shooter (for tactical hints).
  final String? ownerId;
  final String? passTargetId;

  /// Injured/sent-off players still on the bench or sidelines (presentation).
  final List<Pitch3DPlayer> inactivePlayers;

  /// Broadcast hints from the engine (presentation only).
  final double dangerLevel;
  final bool ballInPlay;
  final String setPieceType;
  final double homeAttackDirection;
  final bool offsideFlag;

  /// Current score shown on the stadium video board.
  final int homeScore;
  final int awayScore;

  /// Presentation-only set-piece choreography (setup / ready / kick).
  final String setPiecePhase;
  final double setPieceProgress;
  final double setPieceSpotX;
  final double setPieceSpotY;
  final double setPieceAttackDirection;
  final String? setPieceTakerId;

  /// True while a non-shootout penalty sequence is on screen.
  final bool penaltyActive;
  final double penaltyGoalX;

  /// Fixture context: 0..1 attendance fill and 0/1/2 stadium tier.
  final double crowdFill;
  final int stadiumTier;
  final String stadiumName;
  final String competitionName;

  /// Ручной прицел удара (только в матче игрока во время прицеливания).
  final Pitch3DShotAim? shotAim;
}
