import 'dart:typed_data';

import '../match/match_beat.dart' show MatchPhase;

/// Kind of ball flight in a render frame (visual only, does not affect rules).
enum RenderBallFlight {
  none,
  pass,
  longPass,
  shot,
  clear,
  parry;

  bool get isShot => this == shot || this == parry;
  bool get isPass => this == pass || this == longPass;
  bool get isFlight => this != none;
}

/// Player state for rendering, in pitch meters.
///
/// Pure presentation data: reading it never changes simulation state.
class RenderPlayer {
  const RenderPlayer({
    required this.playerId,
    required this.name,
    required this.shortName,
    required this.squadNumber,
    required this.slot,
    required this.teamId,
    required this.isHome,
    required this.isUser,
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.intent,
    required this.energy,
    required this.yellowCards,
    required this.sentOff,
    required this.injured,
    this.action = '',
    this.actionProgress = 0.0,
    this.actionTargetId,
  });

  final String playerId;
  final String name;
  final String shortName;
  final int? squadNumber;
  final String slot;
  final String teamId;
  final bool isHome;
  final bool isUser;

  /// Position on the pitch in meters: x in [0..105], y in [0..68].
  final double x;
  final double y;

  /// Velocity in m/s.
  final double vx;
  final double vy;

  /// Current player intent from the simulation (shape, press, shoot, ...).
  final String intent;
  final double energy;
  final int yellowCards;
  final bool sentOff;
  final bool injured;

  /// Active presentation-only action from the simulation:
  /// pass, longPass, shot, clear, tackle, save, throwIn, cornerKick, freeKick,
  /// foul, card, injury, substitution (empty when idle).
  final String action;

  /// Progress 0..1 through the current [action], derived from sim time.
  final double actionProgress;

  /// Optional target player id for passes/shots.
  final String? actionTargetId;
}

/// Ball state for rendering, in pitch meters. [z] is height above the grass.
class RenderBall {
  const RenderBall({
    required this.x,
    required this.y,
    required this.z,
    required this.vx,
    required this.vy,
    required this.vz,
    required this.ownerId,
    required this.flightKind,
    required this.targetPlayerId,
    required this.actorId,
    required this.isShot,
  });

  final double x;
  final double y;
  final double z;
  final double vx;
  final double vy;
  final double vz;

  /// Player currently controlling the ball, if any.
  final String? ownerId;

  /// Pass receiver (for passes), shooter (for shots), null otherwise.
  final String? targetPlayerId;

  /// Player who kicked the ball in flight: passer (passes/clear) or shooter
  /// (shots). Null when the ball is not in flight.
  final String? actorId;

  final RenderBallFlight flightKind;
  final bool isShot;
}

/// Presentation-only penalty sequence state (foul, referee, setup, run-up, kick).
class RenderPenalty {
  const RenderPenalty({
    required this.phase,
    required this.progress,
    required this.spotX,
    required this.spotY,
    required this.goalX,
    required this.goalY,
    required this.attackDirection,
    required this.takerId,
    this.keeperId,
    this.victimId,
    this.isShootout = false,
  });

  /// foul | referee | setup | runUp | kick
  final String phase;

  /// Progress 0..1 inside the current phase.
  final double progress;
  final double spotX;
  final double spotY;
  final double goalX;
  final double goalY;
  final double attackDirection;
  final String takerId;
  final String? keeperId;
  final String? victimId;

  /// True during the post-match penalty shootout.
  final bool isShootout;
}

/// Complete render snapshot of the continuous simulation at the current step.
///
/// Coordinates are meters (pitch 105 x 68, z up), ready for a 3D renderer.
class MatchRenderFrame {
  const MatchRenderFrame({
    required this.simTime,
    required this.gameSeconds,
    required this.phase,
    required this.homeScore,
    required this.awayScore,
    required this.homeClubId,
    required this.awayClubId,
    required this.possessionClubId,
    required this.ownerId,
    required this.players,
    required this.ball,
    this.inactivePlayers = const <RenderPlayer>[],
    this.dangerLevel = 0.0,
    this.ballInPlay = true,
    this.setPieceType = '',
    this.homeAttackDirection = 1.0,
    this.offsideFlag = false,
    this.penalty,
  });

  /// Simulation clock, seconds.
  final double simTime;

  /// Game clock, seconds (0..90+ minutes).
  final double gameSeconds;

  final MatchPhase phase;
  final int homeScore;
  final int awayScore;
  final String homeClubId;
  final String awayClubId;
  final String? possessionClubId;
  final String? ownerId;

  /// Active players on the pitch (normally 22).
  final List<RenderPlayer> players;
  final RenderBall ball;

  /// Sent-off / injured players still worth showing (presentation only).
  final List<RenderPlayer> inactivePlayers;

  /// Broadcast hints (presentation only, never affect simulation outcomes).
  /// Danger of the current attack 0..1.
  final double dangerLevel;

  /// True while the ball is live (false during celebrations/breaks).
  final bool ballInPlay;

  /// kickoff | corner | freeKick | throwIn | goalKick | penalty | ''.
  final String setPieceType;

  /// +1 when the home team attacks +x, -1 otherwise.
  final double homeAttackDirection;

  /// Assistant referee flag state (offside pass in flight).
  final bool offsideFlag;

  /// Active penalty presentation sequence (null outside penalties).
  final RenderPenalty? penalty;
}

/// Known player intents, encoded in compact replay tracks.
const List<String> kRenderIntentNames = <String>[
  'shape',
  'carry',
  'receive',
  'clear',
  'goalkeeperSave',
  'kickoff',
  'tackleWin',
  'blockShotLine',
  'claimBall',
  'dribbleForward',
  'goalkeeperDistribute',
  'goalkeeperPosition',
  'manMark',
  'pressBall',
  'shoot',
  'cornerKick',
  'freeKick',
  'throwIn',
  'celebrate',
  'dejected',
  'penaltyFoul',
  'penaltyRunUp',
  'penaltyKick',
  'penaltyKeeper',
  'penaltyWait',
];

int renderIntentCode(String intent) {
  final index = kRenderIntentNames.indexOf(intent);
  return index < 0 ? 0 : index;
}

String renderIntentName(int code) =>
    code >= 0 && code < kRenderIntentNames.length
    ? kRenderIntentNames[code]
    : 'shape';

/// Static player metadata stored once per replay chunk.
class RenderPlayerInfo {
  const RenderPlayerInfo({
    required this.playerId,
    required this.name,
    required this.shortName,
    required this.squadNumber,
    required this.slot,
    required this.teamId,
    required this.isHome,
    required this.isUser,
  });

  final String playerId;
  final String name;
  final String shortName;
  final int? squadNumber;
  final String slot;
  final String teamId;
  final bool isHome;
  final bool isUser;
}

/// Compact dense render samples for one replay chunk (about 3 sim seconds).
///
/// Layout:
/// - [times]: absolute simulation time per sample;
/// - [playerData]: sample-major, `roster.length * playerStride` floats per
///   sample: x, y, vx, vy, active(0/1), yellowCards, intentCode, energy;
/// - [ballData]: `ballStride` floats per sample: x, y, z, vx, vy, vz,
///   flightKind index, owner roster index (-1), target index, actor index.
///
/// Replay frames are interpolated on demand, so the whole match takes only a
/// few megabytes and seeking is deterministic.
class ReplayRenderTrack {
  ReplayRenderTrack({
    required List<RenderPlayerInfo> roster,
    required this.times,
    required this.playerData,
    required this.ballData,
    required this.sampleCount,
  }) : roster = List<RenderPlayerInfo>.unmodifiable(roster);

  static const int playerStride = 8;
  static const int ballStride = 10;

  final List<RenderPlayerInfo> roster;
  final Float32List times;
  final Float32List playerData;
  final Float32List ballData;
  final int sampleCount;

  double get startTime => sampleCount == 0 ? 0 : times[0];
  double get endTime => sampleCount == 0 ? 0 : times[sampleCount - 1];

  /// Interpolated render frame at [progress] (0..1) through the chunk.
  MatchRenderFrame? frameAtProgress(
    double progress, {
    required String homeClubId,
    required String awayClubId,
    required MatchPhase phase,
    required int homeScore,
    required int awayScore,
  }) {
    final clamped = progress.clamp(0.0, 1.0).toDouble();
    final time = startTime + (endTime - startTime) * clamped;
    return frameAtSimTime(
      time,
      homeClubId: homeClubId,
      awayClubId: awayClubId,
      phase: phase,
      homeScore: homeScore,
      awayScore: awayScore,
    );
  }

  /// Interpolated render frame at absolute simulation time [simTime].
  MatchRenderFrame? frameAtSimTime(
    double simTime, {
    required String homeClubId,
    required String awayClubId,
    required MatchPhase phase,
    required int homeScore,
    required int awayScore,
  }) {
    if (sampleCount <= 0 || roster.isEmpty) return null;
    final t = simTime.clamp(startTime, endTime).toDouble();
    var right = 1;
    while (right < sampleCount && times[right] < t) {
      right++;
    }
    var left = right - 1;
    if (left < 0) left = 0;
    if (left >= sampleCount) left = sampleCount - 1;
    if (right >= sampleCount) right = sampleCount - 1;

    final t0 = times[left];
    final t1 = times[right];
    final span = t1 - t0;
    final alpha = span > 1e-6
        ? ((t - t0) / span).clamp(0.0, 1.0).toDouble()
        : 0.0;

    final r = roster.length;
    final baseL = left * r * playerStride;
    final baseR = right * r * playerStride;
    final ref = alpha < 0.5 ? left : right;
    final baseRef = ref * r * playerStride;
    final players = <RenderPlayer>[];
    for (var i = 0; i < r; i++) {
      final offRef = baseRef + i * playerStride;
      if (playerData[offRef + 4] < 0.5) continue;
      final offL = baseL + i * playerStride;
      final offR = baseR + i * playerStride;
      final activeL = playerData[offL + 4] >= 0.5;
      final activeR = playerData[offR + 4] >= 0.5;
      double coord(int offset) {
        if (!activeL) return playerData[offR + offset];
        if (!activeR) return playerData[offL + offset];
        return playerData[offL + offset] +
            (playerData[offR + offset] - playerData[offL + offset]) * alpha;
      }

      final info = roster[i];
      players.add(
        RenderPlayer(
          playerId: info.playerId,
          name: info.name,
          shortName: info.shortName,
          squadNumber: info.squadNumber,
          slot: info.slot,
          teamId: info.teamId,
          isHome: info.isHome,
          isUser: info.isUser,
          x: coord(0),
          y: coord(1),
          vx: coord(2),
          vy: coord(3),
          intent: renderIntentName(playerData[offRef + 6].round()),
          energy: playerData[offRef + 7].clamp(0.0, 100.0).toDouble(),
          yellowCards: playerData[offRef + 5].round(),
          sentOff: false,
          injured: false,
        ),
      );
    }

    final bL = left * ballStride;
    final bR = right * ballStride;
    final bRef = ref * ballStride;
    double ballLerp(int offset) =>
        ballData[bL + offset] +
        (ballData[bR + offset] - ballData[bL + offset]) * alpha;
    final kindIndex = ballData[bRef + 6].round().clamp(
      0,
      RenderBallFlight.values.length - 1,
    );
    final flightKind = RenderBallFlight.values[kindIndex];
    String? playerIdFrom(int offset) {
      final raw = ballData[bRef + offset];
      if (raw < -0.5) return null;
      final idx = raw.round();
      if (idx < 0 || idx >= r) return null;
      return roster[idx].playerId;
    }

    final owner = playerIdFrom(7);
    final target = playerIdFrom(8);
    final actor = playerIdFrom(9);
    return MatchRenderFrame(
      simTime: t,
      gameSeconds: 0,
      phase: phase,
      homeScore: homeScore,
      awayScore: awayScore,
      homeClubId: homeClubId,
      awayClubId: awayClubId,
      possessionClubId: null,
      ownerId: owner,
      players: List<RenderPlayer>.unmodifiable(players),
      ball: RenderBall(
        x: ballLerp(0),
        y: ballLerp(1),
        z: ballLerp(2),
        vx: ballLerp(3),
        vy: ballLerp(4),
        vz: ballLerp(5),
        ownerId: owner,
        flightKind: flightKind,
        targetPlayerId: target,
        actorId: actor,
        isShot: flightKind.isShot,
      ),
    );
  }
}
