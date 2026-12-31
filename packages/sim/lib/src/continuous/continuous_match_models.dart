part of 'continuous_match.dart';

/// Событие непрерывного матча с точным временем симуляции.
class ContinuousEvent {
  const ContinuousEvent({
    required this.simTime,
    required this.type,
    required this.text,
    this.clubId,
    this.playerId,
    this.playerName,
  });

  final double simTime;
  final BeatEventType type;
  final String text;
  final String? clubId;
  final String? playerId;
  final String? playerName;
}

/// Сохранённый визуальный интервал для непрерывного повтора.
class ContinuousReplayFrame {
  const ContinuousReplayFrame({
    required this.beat,
    required this.snapshotBefore,
    required this.phaseAfter,
    this.renderTrack,
  });

  final MatchBeat beat;
  final MatchSnapshot snapshotBefore;
  final MatchPhase phaseAfter;

  /// Dense render samples for 3D replay of this chunk (may be null).
  final ReplayRenderTrack? renderTrack;
}

class _CPlayer {
  _CPlayer({
    required this.player,
    required this.team,
    required this.slot,
    required this.slotIndex,
    required this.duty,
    required this.instructions,
    this.familiarity = 1.0,
    this.conditionFactor = 1.0,
  });

  final Player player;
  final _CTeam team;
  String slot;
  int slotIndex;
  PlayerDuty duty;
  List<PlayerInstruction> instructions;
  double familiarity;
  final double conditionFactor;
  double x = 52.5;
  double y = 34;
  double vx = 0;
  double vy = 0;
  double tx = 52.5;
  double ty = 34;
  double energy = 100;
  double decisionTimer = 0;
  double tackleCooldown = 0;
  double dribbleTime = 0;
  double wallUntil = -99;
  String intent = 'shape';
  // v0.40: тело/инерция, восприятие и фиксация решения (Часть II).
  double bodyFacing = 0;
  double angularVelocity = 0;
  bool offBalance = false;
  double offBalanceUntil = -99;
  double seenBallX = 52.5;
  double seenBallY = 34;
  double seenBallVx = 0;
  double seenBallVy = 0;
  double perceptionUpdatedAt = -99;
  double perceptionTimer = 0;
  bool seesBall = true;
  final Map<String, PerceivedPlayer> perceivedPlayers =
      <String, PerceivedPlayer>{};
  bool onPitch = true;
  bool sentOff = false;
  bool injured = false;
  int yellowCards = 0;
  int goals = 0;
  int assists = 0;

  // Presentation-only action timeline (never read by simulation logic).
  String action = '';
  double actionStart = -99;
  double actionContact = -99;
  double actionEnd = -99;
  String? actionTargetId;
  double leaveUntil = -99;

  bool get active => onPitch && !sentOff && !injured;
  // Домашнее преимущество — бонус в единоборствах и решениях. При 1.035
  // хозяева владели мячом лишь ~46% и выигрывали ~30% матчей; 1.06
  // откалиброван под реальное преимущество своего поля.
  double get effectiveness => (familiarity *
          conditionFactor *
          (team.isHome ? 1.08 : 1.0))
      .clamp(0.72, 1.16);
  double attr(String key) =>
      ((player.attributes[key] ?? player.overall) / 100.0) * effectiveness;
  String get id => player.id;
}

class _CBench {
  _CBench(this.player, this.slot, {this.conditionFactor = 1.0});

  final Player player;
  final String slot;
  final double conditionFactor;
  bool used = false;
}

class _CTeam {
  _CTeam({
    required this.club,
    required this.isHome,
    required this.isUser,
    required this.plan,
    required this.players,
    required this.bench,
  }) : attackSign = isHome ? 1.0 : -1.0;

  final Club club;
  final bool isHome;
  final bool isUser;
  TacticalPlan plan;

  /// +1 when the team attacks towards x = 105, -1 towards x = 0.
  /// Flips at half-time so teams actually change ends.
  double attackSign;
  final List<_CPlayer> players;

  /// Players substituted off and still walking towards the touchline.
  final List<_CPlayer> leaving = <_CPlayer>[];
  final List<_CBench> bench;
  int subsMade = 0;
  int goals = 0;
  double possessionSeconds = 0;
  int possessions = 0;
  int turnoversOwnThird = 0;
  int passes = 0;
  int completedPasses = 0;
  int longPasses = 0;
  int completedLongPasses = 0;
  int dribbles = 0;
  int successfulDribbles = 0;
  int interceptions = 0;
  int shots = 0;
  int shotsOnTarget = 0;
  int corners = 0;
  int fouls = 0;
  int yellow = 0;
  int red = 0;
  int injuries = 0;
  int lastAiSubMinute = -99;
  int lastAiAdaptMinute = -99;
  String phase = 'transition';
  double phaseSince = 0;
  double lastLossAt = -99;
  int progressivePasses = 0;
  int backwardPassesOwnThird = 0;
  int tackles = 0;
  int tacklesWon = 0;
  int tacklesToLoose = 0;
  int looseBallWins = 0;
  int aerialDuels = 0;
  int aerialWon = 0;
  int gkClaims = 0;
  int secondBalls = 0;
  int blocks = 0;
  double xg = 0;
  double momentum = 0;
  final Map<PitchChannel, int> entries = {};
  final Map<PitchChannel, int> shotsByChannel = {};

  double get goalX => attackSign > 0 ? 105.0 : 0.0;
  double get ownGoalX => attackSign > 0 ? 0.0 : 105.0;
  List<_CPlayer> get activePlayers =>
      players.where((p) => p.active).toList(growable: false)
        ..sort((a, b) => a.slotIndex.compareTo(b.slotIndex));
  double get averageOverall {
    final active = activePlayers;
    if (active.isEmpty) return 60;
    return active.fold<double>(0, (sum, p) => sum + p.player.overall) / active.length;
  }
}

class _CFlight {
  _CFlight({
    required this.initial,
    required this.finalState,
    required this.style,
    required this.releaseTime,
    required this.endTime,
    required this.kind,
    required this.startX,
    required this.startY,
    required this.endX,
    required this.endY,
    this.team,
    this.receiver,
    this.passer,
    this.shooter,
    this.outcome = 'none',
    this.defender,
    this.isLong = false,
    this.offside = false,
    this.spin = 0.0,
    this.woodwork = '',
  }) : current = initial,
       startTime = releaseTime,
       lastUpdateSim = releaseTime;

  /// Launch state and integrated current physical state.
  final BallPhysicsState initial;
  BallPhysicsState current;
  final BallPhysicsState finalState;
  final BallKickStyle style;
  final double releaseTime;
  final double endTime;
  double lastUpdateSim;

  final double startX, startY, endX, endY, startTime;
  final String kind; // pass | shot | clear
  final _CTeam? team;
  final _CPlayer? receiver;
  final _CPlayer? passer;
  final _CPlayer? shooter;
  final _CPlayer? defender;
  final String outcome;

  /// True for a lofted/long pass (render-only hint for the ball trail/arc).
  final bool isLong;

  /// Pass was flagged offside at the moment it was played (presentation).
  final bool offside;

  /// Magnus spin and optional woodwork target ('postLeft'|'postRight'|'bar').
  final double spin;
  final String woodwork;

  double get startZ => initial.z;
  double get endZ => finalState.z;
}

/// Presentation-only penalty sequence state (foul -> referee -> setup ->
/// run-up -> kick). The outcome is precomputed at award time so RNG and rules
/// stay identical to the old instant penalty resolution.
class _PendingPenalty {
  _PendingPenalty({
    required this.team,
    required this.opp,
    required this.shooter,
    required this.keeper,
    required this.victim,
    required this.spotX,
    required this.spotY,
    required this.goalX,
    required this.goalY,
    required this.attackDirection,
    required this.scored,
    required this.ballFromX,
    required this.ballFromY,
    required this.awardMinute,
    required this.startSim,
    this.isShootout = false,
    this.kickByHome = true,
    this.foulDuration = 0.7,
    this.refereeDuration = 1.4,
    this.setupDuration = 1.7,
    this.runUpDuration = 0.65,
    this.kickDuration = 0.55,
  });

  final _CTeam team;
  final _CTeam opp;
  final _CPlayer shooter;
  final _CPlayer? keeper;
  final _CPlayer? victim;
  final double spotX;
  final double spotY;
  final double goalX;
  final double goalY;
  final double attackDirection;
  final bool scored;
  final double ballFromX;
  final double ballFromY;
  final int awardMinute;
  final double startSim;
  final bool isShootout;
  final bool kickByHome;
  final double foulDuration;
  final double refereeDuration;
  final double setupDuration;
  final double runUpDuration;
  final double kickDuration;
  double get totalDuration =>
      foulDuration +
      refereeDuration +
      setupDuration +
      runUpDuration +
      kickDuration;
  final Map<String, ({double x, double y})> waitTargets =
      <String, ({double x, double y})>{};
  bool setupPrepared = false;
  bool runUpPrepared = false;
  bool kickStarted = false;
  double runUpFromX = 0;
  double runUpFromY = 0;
  double kickStartSim = 0;
  double kickEndX = 0;
  double kickEndY = 0;
}

/// Запись о розыгрыше стандарта (для тестов инвариантов и калибровки).
/// Не влияет на симуляцию.
class SetPiecePassRecord {
  const SetPiecePassRecord({
    required this.kind,
    required this.mode,
    required this.teamId,
    required this.takerId,
    required this.receiverId,
    required this.spotX,
    required this.spotY,
    required this.targetX,
    required this.targetY,
    required this.progress,
    required this.startSim,
    this.attacksRight = true,
  });

  final String kind;
  final String mode;
  final String teamId;
  final String takerId;
  final String? receiverId;
  final double spotX;
  final double spotY;
  final double targetX;
  final double targetY;

  /// Прогресс цели в атакующей системе команды (метры к чужим воротам).
  final double progress;
  final double startSim;

  /// Направление атаки команды в момент розыгрыша (с учётом смены полей).
  final bool attacksRight;
}

/// Активный офсайд: пас уже сделан, но свисток откладывается до касания
/// мяча игроком, находившимся в офсайде (или до касания соперником).
class _PendingOffside {
  _PendingOffside({
    required this.team,
    required this.playerId,
    required this.playerName,
    required this.spotX,
    required this.spotY,
    required this.createdSim,
  });

  final _CTeam team;
  final String playerId;
  final String playerName;
  final double spotX;
  final double spotY;
  final double createdSim;
}

/// Presentation-only set-piece sequence (setup -> ready -> kick). The same
/// outcome logic runs after release; only the visible build-up is stretched so
/// players can run to their positions and the wall can form before the kick.
class _PendingSetPiece {
  _PendingSetPiece({
    required this.type,
    required this.plan,
    required this.team,
    required this.taker,
    required this.spotX,
    required this.spotY,
    required this.goalX,
    required this.goalY,
    required this.attackDirection,
    required this.ballFromX,
    required this.ballFromY,
    required this.startSim,
    required this.setupDuration,
    required this.readyDuration,
    required this.kickDuration,
    this.wallPlayerIds = const <String>[],
    this.directShot = false,
    this.directGoalDist = 0.0,
    this.directLaneClear = 0.0,
    this.directNearestOpp = 0.0,
  });

  final String type;
  final SetPiecePlan plan;
  final _CTeam team;
  final _CPlayer taker;
  final double spotX;
  final double spotY;
  final double goalX;
  final double goalY;
  final double attackDirection;
  final double ballFromX;
  final double ballFromY;
  final double startSim;
  final double setupDuration;
  final double readyDuration;
  final double kickDuration;
  final List<String> wallPlayerIds;
  final bool directShot;
  final double directGoalDist;
  final double directLaneClear;
  final double directNearestOpp;

  double get totalDuration => setupDuration + readyDuration + kickDuration;

  final Map<String, ({double x, double y})> waitTargets =
      <String, ({double x, double y})>{};
  bool kickPrepared = false;
  bool readyPrepared = false;
}

/// Live penalty shootout: best-of-five followed by sudden death. Each kick
/// reuses the visible penalty presentation sequence.
class _ShootoutState {
  _ShootoutState({
    required this.homeTakers,
    required this.awayTakers,
    required this.homeKeeper,
    required this.awayKeeper,
  });

  final List<_CPlayer> homeTakers;
  final List<_CPlayer> awayTakers;
  final _CPlayer? homeKeeper;
  final _CPlayer? awayKeeper;
  int homeScore = 0;
  int awayScore = 0;
  int homeKicks = 0;
  int awayKicks = 0;
  int nextTeam = 0;
  double gapRemaining = 0.35;
}
