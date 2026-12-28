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

/// High-level ball state exposed to renderers (presentation only).
enum RenderBallState { held, pass, shot, loose, dead }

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
    this.actionContactFraction = 0.0,
    this.actionTargetId,
    this.facing = 0.0,
    this.offBalance = false,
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

  /// Normalized fraction of [action] at which the ball contact happens
  /// (0 for actions without windup).
  final double actionContactFraction;

  /// Optional target player id for passes/shots.
  final String? actionTargetId;

  /// Heading in radians in the pitch XY plane (0 = +x, pi/2 = +y).
  final double facing;

  /// Игрок потерял равновесие после резкого разворота/столкновения
  /// (визуальный наклон/пошатывание; на исходы не влияет).
  final bool offBalance;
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
    this.spin = 0.0,
    this.state = RenderBallState.loose,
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

  /// Signed Magnus/curve spin hint (rad/s, presentation only).
  final double spin;

  /// Coarse ball state for renderer decisions and tests.
  final RenderBallState state;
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

/// Presentation-only set-piece sequence state (setup -> ready -> kick).
class RenderSetPiece {
  const RenderSetPiece({
    required this.type,
    required this.phase,
    required this.progress,
    required this.spotX,
    required this.spotY,
    required this.goalX,
    required this.goalY,
    required this.attackDirection,
    required this.takerId,
    this.wallPlayerIds = const <String>[],
    this.mode,
    this.receiverId,
    this.targetX,
    this.targetY,
  });

  /// kickoff | corner | freeKick | throwIn | goalKick
  final String type;

  /// setup | ready | kick
  final String phase;

  /// Progress 0..1 inside the current phase.
  final double progress;
  final double spotX;
  final double spotY;
  final double goalX;
  final double goalY;
  final double attackDirection;
  final String takerId;
  final List<String> wallPlayerIds;

  /// v0.39 presentation hints (optional for old replay tracks).
  final String? mode;
  final String? receiverId;
  final double? targetX;
  final double? targetY;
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
    this.departingPlayers = const <RenderPlayer>[],
    this.dangerLevel = 0.0,
    this.ballInPlay = true,
    this.setPieceType = '',
    this.homeAttackDirection = 1.0,
    this.offsideFlag = false,
    this.penalty,
    this.setPiece,
    this.stadiumName = '',
    this.competitionName = '',
    this.matchDate = '',
    this.matchTime = '',
    this.attendance = 0,
    this.capacity = 0,
    this.weather = 'day',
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

  /// Substituted-off players walking towards the touchline (presentation).
  final List<RenderPlayer> departingPlayers;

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

  /// Active set-piece choreography (null during open play / penalties).
  final RenderSetPiece? setPiece;

  /// Fixture/stadium presentation context (deterministic from the fixture).
  final String stadiumName;
  final String competitionName;
  final String matchDate;
  final String matchTime;
  final int attendance;
  final int capacity;

  /// Derived match-day weather: day | evening | rain.
  final String weather;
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
  // v0.39+: appended only, preserving indices of older replay tracks.
  'runOntoBall',
  'wall',
  'setPieceMark',
  'setPieceCarry',
];

int renderIntentCode(String intent) {
  final index = kRenderIntentNames.indexOf(intent);
  return index < 0 ? 0 : index;
}

String renderIntentName(int code) =>
    code >= 0 && code < kRenderIntentNames.length
    ? kRenderIntentNames[code]
    : 'shape';

/// Known presentation-only player actions, compactly encoded in replay tracks.
const List<String> kRenderActionNames = <String>[
  '',
  'kickoff',
  'pass',
  'longPass',
  'clear',
  'shot',
  'tackle',
  'throwIn',
  'cornerKick',
  'freeKick',
  'save',
  'foul',
  'card',
  'injury',
  'substitution',
  'penaltyFoul',
  'penaltyKick',
  'celebrate',
  'dejected',
  'slide',
  'header',
  'punch',
  'catch',
  'ready',
  'call',
  'applause',
  'handsOnKnees',
  'point',
  // v0.39+: appended only, preserving indices of older replay tracks.
  'cross',
  'firstTouch',
  'chestControl',
  'jumpHeader',
  'wallJump',
  'gkSet',
  'gkDiveLow',
  'gkDiveHigh',
  'gkPunch',
  'volley',
  'jockey',
  'backpedal',
];

int renderActionCode(String action) {
  final index = kRenderActionNames.indexOf(action);
  return index < 0 ? 0 : index;
}

String renderActionName(int code) =>
    code >= 0 && code < kRenderActionNames.length
    ? kRenderActionNames[code]
    : '';

/// Known set-piece hints encoded in replay sample metadata.
const List<String> kRenderSetPieceNames = <String>[
  '',
  'kickoff',
  'corner',
  'freeKick',
  'throwIn',
  'goalKick',
  'penalty',
];

int renderSetPieceCode(String type) {
  final index = kRenderSetPieceNames.indexOf(type);
  return index < 0 ? 0 : index;
}

String renderSetPieceName(int code) =>
    code >= 0 && code < kRenderSetPieceNames.length
    ? kRenderSetPieceNames[code]
    : '';

/// Match-day weather names, with 0 meaning day (used in replay metadata).
const List<String> kRenderWeatherNames = <String>['day', 'evening', 'rain'];

int renderWeatherCode(String weather) {
  final index = kRenderWeatherNames.indexOf(weather);
  return index < 0 ? 0 : index;
}

String renderWeatherName(int code) =>
    code >= 0 && code < kRenderWeatherNames.length
    ? kRenderWeatherNames[code]
    : 'day';

/// Penalty presentation phases, with 0 meaning "no active penalty".
const List<String> kRenderPenaltyPhases = <String>[
  '',
  'foul',
  'referee',
  'setup',
  'runUp',
  'kick',
];

int renderPenaltyPhaseCode(String phase) {
  final index = kRenderPenaltyPhases.indexOf(phase);
  return index < 0 ? 0 : index;
}

String renderPenaltyPhaseName(int code) =>
    code >= 0 && code < kRenderPenaltyPhases.length
    ? kRenderPenaltyPhases[code]
    : '';

/// Set-piece presentation phases, with 0 meaning "no active set piece".
const List<String> kRenderSetPiecePhases = <String>[
  '',
  'setup',
  'ready',
  'kick',
];

int renderSetPiecePhaseCode(String phase) {
  final index = kRenderSetPiecePhases.indexOf(phase);
  return index < 0 ? 0 : index;
}

String renderSetPiecePhaseName(int code) =>
    code >= 0 && code < kRenderSetPiecePhases.length
    ? kRenderSetPiecePhases[code]
    : '';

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
///   sample: x, y, vx, vy, active(0/1), yellowCards, intentCode, energy,
///   actionCode, actionProgress, actionTarget roster index (-1), flags
///   (bit 0 sentOff, bit 1 injured), facing (radians);
/// - [ballData]: `ballStride` floats per sample: x, y, z, vx, vy, vz,
///   flightKind index, owner roster index (-1), target index, actor index,
///   spin, ball state index;
/// - [metaData]: `metaStride` floats per sample: dangerLevel, ballInPlay
///   (0/1), setPiece code, offsideFlag (0/1), homeAttackDirection (+1/-1),
///   weather code; optional for old tracks;
/// - [penaltyData]: `penaltyStride` floats per sample: phase code,
///   progress, spotX, spotY, goalX, goalY, attackDirection, taker index,
///   keeper index, victim index, isShootout (0/1); optional.
/// - [setPieceData]: `setPieceStride` floats per sample: phase code,
///   progress, spotX, spotY, goalX, goalY, attackDirection, taker index,
///   wall count, up to four wall indices, set-piece type code; optional.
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
    this.metaData,
    this.penaltyData,
    this.setPieceData,
    this.contactData,
    this.version = 1,
  }) : roster = List<RenderPlayerInfo>.unmodifiable(roster);

  /// Версия формата плотного трека: 1 — базовый (0.33+), 2 — добавлены
  /// опциональные поля (`contactData`, флаг `offBalance` в flags).
  /// Старые записи без версии считаются версией 1 и читаются как раньше.
  static const int currentVersion = 2;
  final int version;

  static const int playerStride = 13;
  static const int ballStride = 12;
  static const int metaStride = 6;
  static const int penaltyStride = 11;
  static const int setPieceStride = 14;

  final List<RenderPlayerInfo> roster;
  final Float32List times;
  final Float32List playerData;
  final Float32List ballData;
  final int sampleCount;
  final Float32List? metaData;
  final Float32List? penaltyData;
  final Float32List? setPieceData;

  /// v0.40 optional: sample-major, one `actionContactFraction` per roster
  /// player per sample. Old tracks don't have it and stay readable.
  final Float32List? contactData;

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
    String? rosterId(int idx) =>
        idx >= 0 && idx < r ? roster[idx].playerId : null;
    final players = <RenderPlayer>[];
    final inactive = <RenderPlayer>[];
    for (var i = 0; i < r; i++) {
      final offRef = baseRef + i * playerStride;
      final activeRef = playerData[offRef + 4] >= 0.5;
      final flags = playerData[offRef + 11].round();
      final sentOff = (flags & 1) != 0;
      final injured = (flags & 2) != 0;
      if (!activeRef && !sentOff && !injured) continue;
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
      final actionCode = playerData[offRef + 8].round();
      final actionName = renderActionName(actionCode);
      final actionTargetRaw = playerData[offRef + 10];
      final actionTargetIdx = actionTargetRaw < -0.5
          ? -1
          : actionTargetRaw.round();
      var actionProgress = playerData[offRef + 9].clamp(0.0, 1.0).toDouble();
      if (actionName.isNotEmpty &&
          playerData[offL + 8].round() == actionCode &&
          playerData[offR + 8].round() == actionCode) {
        final pL = playerData[offL + 9];
        final pR = playerData[offR + 9];
        actionProgress = (pL + (pR - pL) * alpha).clamp(0.0, 1.0).toDouble();
      }
      var contactFraction = 0.0;
      final contactTrack = contactData;
      if (contactTrack != null &&
          contactTrack.length >= sampleCount * r &&
          actionName.isNotEmpty) {
        final cL = contactTrack[left * r + i];
        final cR = contactTrack[right * r + i];
        contactFraction = playerData[offL + 8].round() ==
                    playerData[offR + 8].round()
            ? (cL + (cR - cL) * alpha).clamp(0.0, 1.0).toDouble()
            : contactTrack[ref * r + i].clamp(0.0, 1.0).toDouble();
      }
      final rp = RenderPlayer(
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
        sentOff: sentOff,
        injured: injured,
        action: actionName,
        actionProgress: actionName.isEmpty ? 0.0 : actionProgress,
        actionContactFraction: actionName.isEmpty ? 0.0 : contactFraction,
        actionTargetId: actionName.isEmpty
            ? null
            : rosterId(actionTargetIdx),
        facing: coord(12),
        offBalance: (flags & 4) != 0,
      );
      if (activeRef) {
        players.add(rp);
      } else {
        inactive.add(rp);
      }
    }

    var dangerLevel = 0.0;
    var ballInPlay = true;
    var setPieceType = '';
    var offsideFlag = false;
    var homeAttackDirection = 1.0;
    var weather = 'day';
    final meta = metaData;
    if (meta != null && meta.length >= sampleCount * metaStride) {
      final m = ref * metaStride;
      dangerLevel = meta[m].clamp(0.0, 1.0).toDouble();
      ballInPlay = meta[m + 1] >= 0.5;
      setPieceType = renderSetPieceName(meta[m + 2].round());
      offsideFlag = meta[m + 3] >= 0.5;
      homeAttackDirection = meta[m + 4] < 0 ? -1.0 : 1.0;
      weather = renderWeatherName(meta[m + 5].round());
    }

    RenderPenalty? penalty;
    final penaltyTrack = penaltyData;
    if (penaltyTrack != null &&
        penaltyTrack.length >= sampleCount * penaltyStride) {
      final p = ref * penaltyStride;
      final phaseName = renderPenaltyPhaseName(penaltyTrack[p].round());
      if (phaseName.isNotEmpty) {
        final takerId = rosterId(penaltyTrack[p + 7].round()) ?? '';
        final keeperIdx = penaltyTrack[p + 8].round();
        final victimIdx = penaltyTrack[p + 9].round();
        penalty = RenderPenalty(
          phase: phaseName,
          progress: penaltyTrack[p + 1].clamp(0.0, 1.0).toDouble(),
          spotX: penaltyTrack[p + 2],
          spotY: penaltyTrack[p + 3],
          goalX: penaltyTrack[p + 4],
          goalY: penaltyTrack[p + 5],
          attackDirection: penaltyTrack[p + 6] < 0 ? -1.0 : 1.0,
          takerId: takerId,
          keeperId: keeperIdx < 0 ? null : rosterId(keeperIdx),
          victimId: victimIdx < 0 ? null : rosterId(victimIdx),
          isShootout: penaltyTrack[p + 10] >= 0.5,
        );
      }
    }

    RenderSetPiece? setPiece;
    final setPieceTrack = setPieceData;
    if (setPieceTrack != null &&
        setPieceTrack.length >= sampleCount * setPieceStride) {
      final p = ref * setPieceStride;
      final phaseName = renderSetPiecePhaseName(setPieceTrack[p].round());
      if (phaseName.isNotEmpty) {
        final wallCount = setPieceTrack[p + 8].round().clamp(0, 4);
        final walls = <String>[];
        for (var i = 0; i < wallCount; i++) {
          final wallId = rosterId(setPieceTrack[p + 9 + i].round());
          if (wallId != null) walls.add(wallId);
        }
        var typeName = renderSetPieceName(setPieceTrack[p + 13].round());
        if (typeName.isEmpty) typeName = setPieceType;
        setPiece = RenderSetPiece(
          type: typeName,
          phase: phaseName,
          progress: setPieceTrack[p + 1].clamp(0.0, 1.0).toDouble(),
          spotX: setPieceTrack[p + 2],
          spotY: setPieceTrack[p + 3],
          goalX: setPieceTrack[p + 4],
          goalY: setPieceTrack[p + 5],
          attackDirection: setPieceTrack[p + 6] < 0 ? -1.0 : 1.0,
          takerId: rosterId(setPieceTrack[p + 7].round()) ?? '',
          wallPlayerIds: List<String>.unmodifiable(walls),
        );
      }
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

    final stateIndex = ballData[bRef + 11].round().clamp(
      0,
      RenderBallState.values.length - 1,
    );
    final ballState = RenderBallState.values[stateIndex];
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
      inactivePlayers: List<RenderPlayer>.unmodifiable(inactive),
      dangerLevel: dangerLevel,
      ballInPlay: ballInPlay,
      setPieceType: setPieceType,
      homeAttackDirection: homeAttackDirection,
      offsideFlag: offsideFlag,
      penalty: penalty,
      setPiece: setPiece,
      weather: weather,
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
        spin: ballLerp(10),
        state: ballState,
      ),
    );
  }
}
