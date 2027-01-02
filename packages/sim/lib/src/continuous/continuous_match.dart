import 'dart:math' as math;
import 'dart:typed_data';

import '../analysis/assistant_engine.dart';
import '../analysis/match_review.dart';
import '../analysis/pre_match_analysis.dart';
import '../engine/cohesion_engine.dart';
import '../engine/matchday_engine.dart';
import '../engine/penalty_shootout.dart';
import '../engine/player_career_engine.dart';
import '../engine/team_talk_engine.dart';
import '../models/career_state.dart';
import '../models/club.dart';
import '../models/fixture.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';
import '../models/player_career.dart';
import '../models/player_traits.dart';
import '../tactics/opponent_plan.dart';
import '../tactics/pitch_zones.dart';
import '../tactics/player_instructions.dart';
import '../tactics/tactical_model.dart';
import '../tactics/tactical_plan.dart';
import '../tactics/tactical_resolver.dart';
import '../match/match_beat.dart';
import '../match/match_commentary.dart';
import '../match/match_engine.dart';
import '../match/session_port.dart';
import 'match_render_frame.dart';
import 'ball_physics.dart';
import 'decision_engine.dart';
import 'duel_engine.dart';
import 'match_balance.dart';
import 'match_rules.dart';
import 'perception.dart';
import 'player_motion.dart';
import 'team_tactics.dart';
import 'set_piece_planner.dart';
import 'player_match_input.dart';

part 'continuous_match_models.dart';

/// Полная непрерывная симуляция матча.
///
/// Мир живёт в реальных секундах симуляции (`dt = 0.05` с), а игровые часы
/// сжимаются тем же коэффициентом, что и в живом матче: 90 игровых минут
/// занимают ~7 реальных минут при 1×.
class ContinuousMatchSession implements MatchSessionPort {
  ContinuousMatchSession({
    required this.data,
    required this.state,
    required this.fixture,
    TacticalPlan? userPlan,
    TacticalPlan? opponentPlan,
    this.expectation,
    this.secondsPerMatchMinute = 4.5,
  }) {
    final home = data.clubById(fixture.homeClubId);
    final away = data.clubById(fixture.awayClubId);
    if (home == null || away == null) {
      throw ArgumentError('Клуб из матча ${fixture.id} не найден в датасете');
    }
    homeClub = home;
    awayClub = away;
    final homeIsUser = home.id == state.clubId;
    final userTeam = homeIsUser ? home : away;
    final oppTeam = homeIsUser ? away : home;
    final resolvedUser = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: userTeam.id,
      plan: userPlan ??
          (state.mode == CareerMode.player
              ? PlayerCareerEngine.coachPlan(data, state, fixture).plan
              : state.tacticalPlan),
      useUserSelection: true,
    );
    final resolvedOpponent = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: oppTeam.id,
      plan: opponentPlan ?? OpponentPlanBuilder.forClub(oppTeam),
      useUserSelection: false,
    );
    _rng = math.Random(
      stableHash(
        'continuous|${fixture.id}|${state.season}|${state.careerSeed}',
      ),
    );
    _homeStarters = [
      for (final slot in (homeIsUser ? resolvedUser : resolvedOpponent).slots)
        slot.player.id,
    ];
    _awayStarters = [
      for (final slot in (homeIsUser ? resolvedOpponent : resolvedUser).slots)
        slot.player.id,
    ];
    _home = _buildTeam(
      club: home,
      isHome: true,
      isUser: homeIsUser,
      resolved: homeIsUser ? resolvedUser : resolvedOpponent,
    );
    _away = _buildTeam(
      club: away,
      isHome: false,
      isUser: !homeIsUser,
      resolved: homeIsUser ? resolvedOpponent : resolvedUser,
    );
    _plannedUserSubs = List<PlannedSubstitution>.unmodifiable(
      resolvedUser.plan.plannedSubstitutions,
    );
    // В первом тайме пользовательская команда атакует вправо (+x), а
    // соперник — влево. Для матчей без пользователя (ИИ против ИИ) хозяева
    // начинают с атаки влево, гости — вправо, чтобы направления были
    // противоположными. В перерыве знаки меняются.
    _home.attackSign = homeIsUser ? 1.0 : -1.0;
    _away.attackSign = homeIsUser ? -1.0 : 1.0;
    final careerPid = state.mode == CareerMode.player ? state.playerCareer?.playerId : null;
    if (careerPid != null) {
      _careerPlayerId = careerPid;
      _manualCoachSubMinute = 55 + (stableHash('coach_sub|${fixture.id}|$careerPid|${state.careerSeed}') % 16);
      enableManualControl(careerPid);
    }
    assistant = AssistantEngine(data: data, state: state, fixture: fixture);
    _stadiumCapacity = MatchdayEngine.effectiveCapacity(data, state, home.id);
    _attendance = MatchdayEngine.attendanceFor(
      data: data,
      state: state,
      homeClubId: home.id,
      fixtureId: fixture.id,
    );
    _stadiumName = home.stadium ?? home.city ?? home.name;
    _competitionName = data.leagueById(fixture.leagueId)?.name ?? fixture.leagueId;
    _matchWeather = _deriveMatchWeather();
    _firstHalfStoppage = 60 + _rng.nextInt(121);
    _secondHalfStoppage = 90 + _rng.nextInt(151);
    _firstHalfEndSim =
        (45 * 60 + _firstHalfStoppage) * secondsPerMatchMinute / 60.0;
    _totalSimEnd =
        (90 * 60 + _firstHalfStoppage + _secondHalfStoppage) *
        secondsPerMatchMinute /
        60.0;
    _placeFormation(_home);
    _placeFormation(_away);
    _firstKickoffTeam = _rng.nextBool() ? _home : _away;
    _setKickoff(_firstKickoffTeam, hardReset: true);
    _emit(
      BeatEventType.commentary,
      MatchCommentaryBank.intro(data: data, state: state, fixture: fixture),
      important: true,
    );
    _snapshotDirty = true;
  }

  final GameData data;
  final CareerState state;
  final Fixture fixture;
  @override
  final PreMatchExpectation? expectation;
  final double secondsPerMatchMinute;

  @override
  late final Club homeClub;
  @override
  late final Club awayClub;
  late final math.Random _rng;
  late final List<String> _homeStarters;
  late final List<String> _awayStarters;
  late final _CTeam _home;
  late final _CTeam _away;
  late final int _firstHalfStoppage;
  late final int _secondHalfStoppage;
  late final double _firstHalfEndSim;
  late double _totalSimEnd;
  late final _CTeam _firstKickoffTeam;
  late final AssistantEngine assistant;
  late final int _stadiumCapacity;
  late final int _attendance;
  late final String _stadiumName;
  late final String _competitionName;
  late final String _matchWeather;
  bool _extraTime = false;
  double _extraTimeEndSim = 0;
  int? _shootoutHome;
  int? _shootoutAway;
  String? _lastPasserId;
  String? _lastPassTeamId;
  double _lastPassSim = -99;
  HalfTimeSummary? _halfTimeSummary;
  int _commentarySeq = 0;
  AssistantAction? _pendingAssistantAction;
  String? _pendingAssistantProblemKey;
  int _lastAssistantMinute = 0;
  double _goalCelebrationRemaining = 0;
  _CTeam? _celebrationTeam;
  _CTeam? _pendingKickoffTeam;

  static const double _dt = 0.05;
  static const double _goalCelebrationDuration = 2.6;
  static const double _penaltyFoulDuration = 0.7;
  static const double _penaltyRefereeDuration = 1.4;
  static const double _penaltySetupDuration = 1.7;
  static const double _penaltyRunUpDuration = 0.65;
  static const double _penaltyKickDuration = 0.55;
  static const double _penaltyTotalDuration =
      _penaltyFoulDuration +
      _penaltyRefereeDuration +
      _penaltySetupDuration +
      _penaltyRunUpDuration +
      _penaltyKickDuration;
  _PendingPenalty? _pendingPenalty;
  _PendingSetPiece? _pendingSetPiece;
  _PendingOffside? _pendingOffside;
  List<PlannedSubstitution> _plannedUserSubs = const <PlannedSubstitution>[];
  final Set<int> _executedPlannedSubs = <int>{};
  final List<SetPiecePassRecord> _setPieceHistory = <SetPiecePassRecord>[];
  _CTeam? _lastTouchTeam;
  _ShootoutState? _shootout;

  // v0.40: автомат правил (преимущество/отложенные решения) и второй темп.
  final MatchRulesEngine _rules = MatchRulesEngine();
  _CTeam? _advantageTeam;

  double _advantageSpotX = 52.5;
  double _advantageSpotY = 34;
  void Function()? _pendingAdvantageCard;
  double _loosePickupCooldownUntil = -99;

  /// Отладочное состояние автомата правил.
  String get debugRulePhase => _rules.phase.name;
  bool get debugAdvantagePending => _rules.advantagePending;

  /// Метрики «живости» матча (раздел 16 плана) для отчёта калибровки.
  Map<String, num> get debugLivelinessMetrics {
    int sum(int Function(_CTeam t) f) => f(_home) + f(_away);
    return {
      'passes': sum((t) => t.passes),
      'completedPasses': sum((t) => t.completedPasses),
      'progressivePasses': sum((t) => t.progressivePasses),
      'backwardPassesOwnThird': sum((t) => t.backwardPassesOwnThird),
      'dribbles': sum((t) => t.dribbles),
      'successfulDribbles': sum((t) => t.successfulDribbles),
      'interceptions': sum((t) => t.interceptions),
      'tackles': sum((t) => t.tackles),
      'tacklesWon': sum((t) => t.tacklesWon),
      'tacklesToLoose': sum((t) => t.tacklesToLoose),
      'looseBallWins': sum((t) => t.looseBallWins),
      'secondBalls': sum((t) => t.secondBalls),
      'aerialDuels': sum((t) => t.aerialDuels),
      'aerialWon': sum((t) => t.aerialWon),
      'gkClaims': sum((t) => t.gkClaims),
      'blocks': sum((t) => t.blocks),
      'turnoversOwnThird': sum((t) => t.turnoversOwnThird),
    };
  }

  // Ручное управление персонажем в карьере игрока.
  static const double _manualDeadZone = 0.15;

  /// Полуширина сектора прицела ручного удара в метрах по оси Y.
  /// Больше полуширины ворот (3.66 м), чтобы при поздней остановке стрелки
  /// можно было пробить мимо створа.
  static const double manualAimHalfRange = 5.8;
  String? _manualPlayerId;
  String? _careerPlayerId;
  int? _manualCoachSubMinute;
  bool _manualEnabled = false;
  double _manualMoveX = 0;
  double _manualMoveY = 0;
  bool _manualPassQueued = false;
  bool _manualShootQueued = false;
  double? _manualShootAim;
  double? _manualShootPower;
  bool _manualCallQueued = false;
  bool _manualTackleHold = false;
  double _manualCallUntil = -99;
  double _manualCallCooldownUntil = -99;
  bool _manualPlayerAppeared = false;
  String _manualPlayerExitReason = '';
  bool _manualSubbedIn = false;

  double _simTime = 0;
  double _acc = 0;
  MatchRenderFrame? _prevRenderFrame;
  bool _renderHistoryEnabled = false;
  MatchPhase _phase = MatchPhase.firstHalf;
  String? _ownerId;
  _CTeam? _ownerTeam;
  double _ballX = 52.5;
  double _ballY = 34;
  double _looseVx = 0;
  double _looseVy = 0;
  double _looseZ = 0;
  double _looseVz = 0;
  _CFlight? _flight;
  _CTeam? _lastPossessionTeam;
  final List<ContinuousEvent> _events = [];
  final List<ContinuousEvent> _pendingUiEvents = [];
  final List<MatchEvent> _reportEvents = [];
  final List<MatchChangeRecord> _changes = [];
  final List<CoachOrders> _pendingOrders = [];
  MatchReport? _report;
  bool _snapshotDirty = true;
  MatchSnapshot? _cachedSnapshot;
  double _snapshotTimer = 0;
  double _lastReplaySim = 0;
  Map<String, PitchPoint> _lastReplayPositions = {};
  double _lastReplayBallX = 52.5;
  double _lastReplayBallY = 34;
  MatchSnapshot? _replaySnapshot;
  final List<ContinuousEvent> _replayEvents = [];
  final List<ContinuousReplayFrame> replayFrames = [];

  /// Render frames accumulated for the replay chunk currently being recorded.
  final List<MatchRenderFrame> _replayRenderSamples = <MatchRenderFrame>[];

  _CTeam get _userTeam => _home.isUser ? _home : _away;
  _CTeam get _oppTeam => _home.isUser ? _away : _home;
  _CTeam _opponentOf(_CTeam team) => identical(team, _home) ? _away : _home;

  /// История розыгрышей стандартов (только чтение, для тестов/калибровки).
  List<SetPiecePassRecord> get setPieceHistory =>
      List<SetPiecePassRecord>.unmodifiable(_setPieceHistory);

  // Система координат команды: свои ворота x = 0, чужие x = 105.
  // В первом тайме пользователь атакует вправо (+x), соперник — влево;
  // в перерыве команды меняются половинами (attackSign меняет знак).
  double _ownX(_CTeam team, double x) =>
      team.attackSign > 0 ? x : 105.0 - x;
  double _ownY(_CTeam team, double y) =>
      team.attackSign > 0 ? y : 68.0 - y;
  double _absX(_CTeam team, double ownX) =>
      team.attackSign > 0 ? ownX : 105.0 - ownX;
  double _absY(_CTeam team, double ownY) =>
      team.attackSign > 0 ? ownY : 68.0 - ownY;

  /// Линия оффсайда в системе координат команды с учётом мяча и предпоследнего
  /// соперника (включая вратаря).
  double _offsideLineOwn(_CTeam team, {double? ballOwnX}) {
    final opp = _opponentOf(team);
    final oppXs = [for (final op in opp.activePlayers) _ownX(team, op.x)]
      ..sort((a, b) => b.compareTo(a));
    final secondLast = oppXs.length >= 2
        ? oppXs[1]
        : (oppXs.isNotEmpty ? oppXs.first : 52.5);
    final ball = ballOwnX ?? _ownX(team, _ballX);
    return math.max(math.max(52.5, ball), secondLast);
  }

  /// Deterministic match-day weather from calendar date/time and venue,
  /// never from a random hash: winter -> rain/evening, late kick-offs ->
  /// evening, summer afternoons -> mostly day.
  String _deriveMatchWeather() {
    final date = fixture.date;
    final month = date.length >= 7
        ? int.tryParse(date.substring(5, 7)) ?? 0
        : 0;
    final time = fixture.time ?? '';
    final hour = time.contains(':')
        ? int.tryParse(time.split(':').first) ?? 0
        : 0;
    final seed = stableHash(
      'weather|${fixture.id}|$date|$time|${homeClub.id}',
    );
    final roll = seed % 100;
    if (month == 12 || (month >= 1 && month <= 2)) {
      return roll < 42 ? 'rain' : 'evening';
    }
    if (time.isNotEmpty && (hour >= 18 || hour < 6)) return 'evening';
    if (roll < 15) return 'rain';
    if (roll < 38) return 'evening';
    return 'day';
  }

  _CPlayer? _closestPlayerTo(
    _CTeam team,
    double x,
    double y, {
    bool includeGk = false,
  }) {
    _CPlayer? best;
    var bestD = double.infinity;
    for (final p in team.activePlayers) {
      if (!includeGk && p.slot == 'GK') continue;
      final d = _dist(p.x, p.y, x, y);
      if (d < bestD ||
          (d == bestD && (best == null || p.id.compareTo(best.id) < 0))) {
        bestD = d;
        best = p;
      }
    }
    return best;
  }

  @override
  bool get userIsHome => _home.isUser;
  @override
  Club get userClub => _userTeam.club;
  @override
  Club get opponentClub => _oppTeam.club;
  @override
  MatchPhase get phase => _phase;
  @override
  int get firstHalfStoppageSeconds => _firstHalfStoppage;

  @override
  List<MatchChangeRecord> get changes => List.unmodifiable(_changes);
  @override
  TacticalPlan get userCurrentPlan => _userTeam.plan;

  // ---------------------------------------------------------------------------
  // Ручное управление персонажем
  // ---------------------------------------------------------------------------

  void enableManualControl(String playerId) {
    _manualPlayerId = playerId;
    _manualEnabled = true;
    _manualMoveX = 0;
    _manualMoveY = 0;
    _manualPassQueued = false;
    _manualShootQueued = false;
    _manualShootAim = null;
    _manualShootPower = null;
    _manualCallQueued = false;
    _manualTackleHold = false;
  }

  void disableManualControl() {
    _manualEnabled = false;
    clearManualInput();
  }

  void setManualInput(PlayerMatchInput input) {
    if (!_manualEnabled) return;
    _manualMoveX = PlayerMatchInput.clampAxis(input.moveX);
    _manualMoveY = PlayerMatchInput.clampAxis(input.moveY);
    final mag = math.sqrt(_manualMoveX * _manualMoveX + _manualMoveY * _manualMoveY);
    if (mag > 1.0) {
      _manualMoveX /= mag;
      _manualMoveY /= mag;
    }
    if (input.pass) _manualPassQueued = true;
    if (input.shoot) {
      _manualShootQueued = true;
      _manualShootAim = input.shootAim?.clamp(-1.0, 1.0).toDouble();
      _manualShootPower = input.shootPower?.clamp(0.0, 1.0).toDouble();
    }
    if (input.callForPass) _manualCallQueued = true;
    _manualTackleHold = input.tackleHold;
  }

  void clearManualInput() {
    _manualMoveX = 0;
    _manualMoveY = 0;
    _manualPassQueued = false;
    _manualShootQueued = false;
    _manualShootAim = null;
    _manualShootPower = null;
    _manualCallQueued = false;
    _manualTackleHold = false;
  }

  String? get manualPlayerId => _manualPlayerId;
  bool get manualControlEnabled => _manualEnabled;
  double get manualMoveX => _manualMoveX;
  double get manualMoveY => _manualMoveY;

  /// Экранная ось +Y направлена вниз, а в координатах поля +y — вверх
  /// (к дальней бровке). Перевод осей держим в одной точке входа в симуляцию.
  double get _manualPitchY => -_manualMoveY;

  bool get manualPlayerAppeared => _manualPlayerAppeared;
  String get manualPlayerExitReason => _manualPlayerExitReason;
  bool get manualPlayerIsOwner =>
      _manualPlayerId != null && _ownerId == _manualPlayerId && _ownerTeam == _userTeam;
  bool get manualPlayerOnPitch {
    final id = _manualPlayerId;
    if (id == null) return false;
    for (final p in _userTeam.players) {
      if (p.id == id) return p.active;
    }
    return false;
  }

  bool get manualPlayerOnBench {
    final id = _manualPlayerId;
    if (id == null) return false;
    return _userTeam.bench.any((b) => !b.used && b.player.id == id);
  }

  double get manualCallCooldownRemaining =>
      math.max(0.0, _manualCallCooldownUntil - _simTime);
  double get manualCallWindowRemaining =>
      math.max(0.0, _manualCallUntil - _simTime);

  double get _manualMagnitude =>
      math.sqrt(_manualMoveX * _manualMoveX + _manualMoveY * _manualMoveY);

  /// Интенсивность бега по стику 0..1 с единственной мёртвой зоной.
  double get _manualIntensity =>
      ((_manualMagnitude - _manualDeadZone) / (1 - _manualDeadZone))
          .clamp(0.0, 1.0)
          .toDouble();
  bool get manualCanShoot {
    final id = _manualPlayerId;
    if (id == null || _ownerId != id || _ownerTeam != _userTeam) return false;
    final p = _findPlayer(id);
    if (p == null) return false;
    final ownX = _ownX(p.team, p.x);
    final dist = _dist(p.x, p.y, p.team.goalX, 34.0);
    return ownX >= 50.0 && dist <= 35.0;
  }

  /// Период полного цикла стрелки прицела (секунды реального времени).
  /// Чем лучше навыки завершения/техники/хладнокровия, тем медленнее
  /// движется стрелка и тем проще остановить её в нужный момент.
  double get manualAimSweepSeconds {
    final p = _manualPlayer();
    if (p == null) return 1.0;
    final skill =
        (0.50 * p.attr('finishing') +
                0.30 * p.attr('technique') +
                0.20 * p.attr('composure'))
            .clamp(0.0, 1.0)
            .toDouble();
    return 0.55 + 1.05 * skill;
  }

  _CPlayer? _manualPlayer() {
    final id = _manualPlayerId;
    if (id == null) return null;
    for (final p in _userTeam.players) {
      if (p.id == id && p.active) return p;
    }
    return null;
  }

  void _processManualInput(double dt) {
    if (!_manualEnabled || _manualPlayerId == null) return;
    final p = _manualPlayer();
    final passQueued = _manualPassQueued;
    final shootQueued = _manualShootQueued;
    final shootAim = _manualShootAim;
    final shootPower = _manualShootPower;
    final callQueued = _manualCallQueued;
    _manualPassQueued = false;
    _manualShootQueued = false;
    _manualShootAim = null;
    _manualShootPower = null;
    _manualCallQueued = false;
    if (p == null) return;
    _manualPlayerAppeared = true;
    if (_phase != MatchPhase.firstHalf && _phase != MatchPhase.secondHalf) return;
    if (_ownerId == p.id) _manualPlayerExitReason = _manualPlayerExitReason;
    final team = _userTeam;
    final opp = _oppTeam;
    final owner = _ownerId == null ? null : _findPlayer(_ownerId!);

    if (callQueued &&
        !(owner != null && owner.id == p.id) &&
        _simTime >= _manualCallCooldownUntil) {
      _manualCallUntil = _simTime + 1.5;
      _manualCallCooldownUntil = _simTime + 2.5;
      _startAction(p, 'call', 0.45);
    }

    if (owner != null && owner.id == p.id) {
      if (passQueued) {
        final target = _manualPassTarget(p, team, opp);
        if (target != null) {
          final dist = _dist(p.x, p.y, target.x, target.y);
          _pass(p, team, target, dist > 25.0);
        }
      }
      if (shootQueued && manualCanShoot) {
        final goalDist = _dist(p.x, p.y, team.goalX, 34.0);
        final defenders = opp.activePlayers.where((q) => q.slot != 'GK').toList();
        var nearestOpp = double.infinity;
        for (final d in defenders) {
          final dd = _dist(p.x, p.y, d.x, d.y);
          if (dd < nearestOpp) nearestOpp = dd;
        }
        final laneClear = defenders.isEmpty
            ? 99.0
            : defenders
                .map((d) => _pointSegmentDistance(d.x, d.y, p.x, p.y, team.goalX, 34.0))
                .reduce(math.min);
        _shoot(
          p,
          team,
          opp,
          goalDist,
          laneClear,
          nearestOpp,
          aim: shootAim,
          power: shootPower,
        );
      }
    } else if (owner != null &&
        owner.team == opp &&
        p.tackleCooldown <= 0 &&
        (shootQueued || _manualTackleHold)) {
      _manualTackle(p, team, owner);
    }
  }

  void _manualMove(_CPlayer p, _CTeam team, _CTeam opp, _CPlayer? owner) {
    if (_manualTackleHold && owner != null && owner.team == opp) {
      // Удержание «Отбор»: автопогоня за владельцем мяча с небольшим упреждением.
      p.tx = (owner.x + owner.vx * 0.12).clamp(2.0, 103.0).toDouble();
      p.ty = (owner.y + owner.vy * 0.12).clamp(2.0, 66.0).toDouble();
      p.intent = 'manualPress';
      return;
    }
    final intensity = _manualIntensity;
    if (intensity <= 0) {
      p.tx = p.x;
      p.ty = p.y;
    } else {
      // Цель — всегда на 12 м по направлению стика; скорость задаёт интенсивность.
      final inv = 1.0 / _manualMagnitude;
      p.tx = (p.x + _manualMoveX * inv * 12.0).clamp(2.0, 103.0).toDouble();
      p.ty = (p.y + _manualPitchY * inv * 12.0).clamp(2.0, 66.0).toDouble();
    }
    p.intent = owner != null && owner.id == p.id ? 'manualCarry' : 'manualRun';
  }

  _CPlayer? _manualPassTarget(_CPlayer from, _CTeam team, _CTeam opp) {
    final mag = math.sqrt(_manualMoveX * _manualMoveX + _manualMoveY * _manualMoveY);
    final hasDir = mag > 0.25;
    final dirX = hasDir ? _manualMoveX / mag : 0.0;
    final dirY = hasDir ? _manualPitchY / mag : 0.0;
    final offsideLine = _offsideLineOwn(team, ballOwnX: _ownX(team, from.x));
    final opponents = _opponentForPassSafety(team);
    _CPlayer? best;
    var bestScore = double.negativeInfinity;
    for (final r in team.activePlayers) {
      if (r.id == from.id || r.slot == 'GK') continue;
      final dx = r.x - from.x;
      final dy = r.y - from.y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < 4.0 || d > 48.0) continue;
      if (_ownX(team, r.x) > offsideLine + 0.8) continue;
      var alignment = 0.0;
      if (hasDir) {
        alignment = (dx * dirX + dy * dirY) / d;
        if (alignment < 0.15) continue;
      }
      var lane = 99.0;
      var open = 99.0;
      for (final o in opponents) {
        lane = math.min(lane, _pointSegmentDistance(o.x, o.y, from.x, from.y, r.x, r.y));
        open = math.min(open, _dist(o.x, o.y, r.x, r.y));
      }
      final safe = lane >= 1.1 && open >= 1.4;
      final forward = team.attackSign * (r.x - from.x);
      final toOwnX = _ownX(team, r.x);
      var score = alignment * 6.0 +
          forward * 0.12 +
          math.min(open, 8.0) * 0.20 +
          math.min(lane, 8.0) * 0.15 -
          d * 0.05;
      if (forward > 0) score += (from.attr('vision') - 0.6) * 1.5;
      if (toOwnX > 70) score += 0.8;
      if (toOwnX > 78) score += 1.2;
      if (!safe) {
        score -= (1.1 - math.min(lane, 1.1)) * 2.5 + (1.4 - math.min(open, 1.4)) * 2.5;
      } else if (!hasDir) {
        score += 1.0;
      }
      if (score > bestScore) {
        bestScore = score;
        best = r;
      }
    }
    return best;
  }

  void _manualTackle(_CPlayer p, _CTeam team, _CPlayer carrier) {
    final dist = _dist(p.x, p.y, carrier.x, carrier.y);
    if (dist > 2.4) return;
    p.tackleCooldown = 0.7;
    final qualityEdge = ((team.averageOverall - carrier.team.averageOverall) / 35.0)
        .clamp(-0.30, 0.30);
    final carrierSpeed = math.sqrt(
      carrier.vx * carrier.vx + carrier.vy * carrier.vy,
    );
    final roll = _stableNoise('manualTackle:${p.id}:${carrier.id}', _simTime);
    final resolution = resolveTackle(
      TackleInput(
        distance: dist,
        tackling: p.attr('tackling'),
        tacklerStrength: p.attr('strength'),
        tacklerAggression: p.attr('aggression'),
        dribbling: carrier.attr('dribbling'),
        carrierBalance: carrier.attr('balance'),
        carrierSpeed: carrierSpeed,
        qualityEdge: qualityEdge,
        pressAggressive: false,
        easeOffTackle: false,
        slide: false,
        successRoll: roll,
        foulRoll: roll,
        cleanRoll: _stableNoise(
          'manualTackleClean:${p.id}:${carrier.id}',
          _simTime,
        ),
      ),
    );
    if (resolution.outcome == TackleOutcome.foul) {
      // Ручной отбор не свистит фолом: просто неудачная попытка.
      _startAction(p, 'tackle', 0.42);
      return;
    }
    _startAction(p, 'tackle', 0.42);
    team.tackles++;
    if (resolution.outcome == TackleOutcome.cleanWin) {
      team.tacklesWon++;
      team.interceptions++;
      _turnover(p, team, carrier);
      _emit(
        BeatEventType.turnover,
        '${p.player.shortName} (${team.club.shortName}) отбирает мяч у ${carrier.player.shortName} (${carrier.team.club.shortName}).',
        clubId: team.club.id,
        playerId: p.id,
        playerName: p.player.shortName,
      );
    } else if (resolution.outcome == TackleOutcome.looseBall) {
      team.tacklesToLoose++;
      _lastPasserId = null;
      _lastPassTeamId = null;
      _ownerId = null;
      _ownerTeam = null;
      _lastTouchTeam = team;
      _lastPossessionTeam = null;
      _ballX = carrier.x;
      _ballY = carrier.y;
      _looseVx = resolution.looseVx;
      _looseVy = resolution.looseVy;
      _looseZ = 0.11 + resolution.looseVz.clamp(0.0, 0.5);
      _looseVz = resolution.looseVz;
      _loosePickupCooldownUntil = _simTime + 0.12;
      _emit(
        BeatEventType.turnover,
        '${p.player.shortName} (${team.club.shortName}) выбивает мяч у ${carrier.player.shortName} — борьба за подбор.',
        clubId: team.club.id,
        playerId: p.id,
        playerName: p.player.shortName,
      );
      _snapshotDirty = true;
    }
  }
  @override
  MatchReport? get report => _report;

  @override
  HalfTimeSummary? get halfTimeSummary => _halfTimeSummary;
  @override
  List<AssistantMessage> get assistantMessages => assistant.messages;
  @override
  AssistantRecommendation? get activeAssistantAlert => assistant.activeAlert;
  @override
  AssistantEvaluationInfo? get pendingAssistantEvaluation =>
      assistant.pendingEvaluation;
  @override
  int get assistantUnreadCount => assistant.unreadCount;
  @override
  void markAssistantRead() => assistant.markAllRead();
  @override
  void queueAssistantAction(
    AssistantRecommendation recommendation,
    AssistantAction action,
  ) {
    if (_phase == MatchPhase.finished) return;
    _pendingAssistantAction = action;
    _pendingAssistantProblemKey = recommendation.problemKey;
    _pendingOrders.add(action.orders);
    assistant.clearActiveAlertForQueuedAction();
  }

  @override
  void dismissAssistantAlert() =>
      assistant.dismissActiveAlert(_assistantMinute);

  @override
  AssistantManualReview manualAssistantReview() {
    final ctx = _buildAssistantContext();
    if (_phase == MatchPhase.halfTime) {
      return assistant.manualReview(ctx.copyWith(minute: 45));
    }
    return assistant.manualReview(ctx);
  }

  /// Текущий контекст помощника (используется также в тестах и отладке).
  AssistantContext get assistantContext => _buildAssistantContext();

  int get _assistantMinute {
    final second = gameSeconds.round();
    if (_phase == MatchPhase.firstHalf || _phase == MatchPhase.halfTime) {
      return (second / 60).floor().clamp(1, 45);
    }
    final firstEnd = 45 * 60 + _firstHalfStoppage;
    final halfElapsed = second - firstEnd;
    return ((45 * 60 + halfElapsed) / 60).floor().clamp(1, _extraTime ? 120 : 90);
  }

  @override
  void queueOrders(CoachOrders orders) {
    if (orders.isEmpty) return;
    _pendingOrders.add(orders);
  }

  @override
  String get displayClock => _clockLabel(
    gameSeconds.round(),
    secondHalf:
        _phase == MatchPhase.secondHalf || _phase == MatchPhase.finished,
  );

  @override
  String clockLabelAt(MatchBeat beat, double progress) {
    final second =
        (beat.startSecond + (beat.endSecond - beat.startSecond) * progress)
            .round();
    final secondHalf =
        beat.kind == BeatKind.fulltime ||
        (beat.kind != BeatKind.halftime &&
            beat.startSecond >= _firstHalfEndSim * 60 / secondsPerMatchMinute);
    return _clockLabel(second, secondHalf: secondHalf);
  }

  double get gameSeconds => _simTime * 60.0 / secondsPerMatchMinute;
  double get simTimeSeconds => _simTime;
  double get firstHalfEndSimulation => _firstHalfEndSim;
  double get matchEndSimulation => _totalSimEnd;

  String clockLabelForSimTime(double simTime) {
    final game = simTime * 60.0 / secondsPerMatchMinute;
    final secondHalf = simTime >= _firstHalfEndSim;
    return _clockLabel(game.round(), secondHalf: secondHalf);
  }

  String _clockLabel(int second, {required bool secondHalf}) {
    String two(int value) => value.toString().padLeft(2, '0');
    String reg(int total) => '${two(total ~/ 60)}:${two(total % 60)}';
    if (!secondHalf) {
      if (second <= 45 * 60) return reg(second);
      final extra = second - 45 * 60;
      return '45+${two(extra ~/ 60)}:${two(extra % 60)}';
    }
    final firstEnd = 45 * 60 + _firstHalfStoppage;
    final halfElapsed = second - firstEnd;
    if (halfElapsed <= 45 * 60) return reg(45 * 60 + halfElapsed);
    final extra = halfElapsed - 45 * 60;
    return '90+${two(extra ~/ 60)}:${two(extra % 60)}';
  }

  int get _minute => (gameSeconds / 60).floor().clamp(1, _extraTime ? 120 : 90);

  List<ContinuousEvent> drainEvents() {
    final out = List<ContinuousEvent>.of(_pendingUiEvents);
    _pendingUiEvents.clear();
    return out;
  }

  List<ContinuousEvent> get allEvents => List.unmodifiable(_events);

  /// True while the post-match penalty shootout is being taken.
  bool get inShootout => _shootout != null || (_pendingPenalty?.isShootout ?? false);

  /// Current/live shootout score (null before the shootout starts).
  int? get shootoutHome => _shootout?.homeScore ?? _shootoutHome;

  int? get shootoutAway => _shootout?.awayScore ?? _shootoutAway;

  void startSecondHalf() {
    if (_phase != MatchPhase.halfTime) return;
    _clearGoalCelebration();
    _phase = MatchPhase.secondHalf;
    _simTime = _firstHalfEndSim + 0.01;
    // Смена полей: вторая половина начинается с разворотом команд на 180°.
    _home.attackSign = -_home.attackSign;
    _away.attackSign = -_away.attackSign;
    // Восстановление сил в перерыве.
    for (final team in [_home, _away]) {
      for (final p in team.activePlayers) {
        p.energy = (p.energy + 6.0).clamp(0.0, 100.0);
      }
    }
    _placeFormation(_home);
    _placeFormation(_away);
    // Второй тайм начинает команда, не начинавшая первый.
    _setKickoff(_firstKickoffTeam == _home ? _away : _home, hardReset: true);
    _emit(
      BeatEventType.kickoff,
      MatchCommentaryBank.kickoff(_commentaryCtx(extra: 'second')),
      important: true,
    );
    _captureReplayIfDue(force: true);
    _snapshotDirty = true;
  }

  /// Продвинуть симуляцию на [simSeconds] секунд симуляционного времени.
  void advance(double simSeconds) {
    if (_phase == MatchPhase.finished || _phase == MatchPhase.halfTime) return;
    _acc += simSeconds;
    var guard = 0;
    while (_acc >= _dt &&
        _phase != MatchPhase.halfTime &&
        _phase != MatchPhase.finished &&
        guard++ < 50000) {
      _acc -= _dt;
      _step(_dt);
    }
  }

  MatchBeat renderBeat() {
    final anchors = renderAnchors();
    final ball = renderBall();
    return MatchBeat(
      index: (_simTime / 3).floor(),
      startSecond: gameSeconds.round(),
      endSecond: (gameSeconds + 0.1).round(),
      kind: _phase == MatchPhase.halfTime
          ? BeatKind.halftime
          : _phase == MatchPhase.finished
          ? BeatKind.fulltime
          : BeatKind.buildUp,
      homePossession: (_ownerTeam ?? _home).isHome,
      possessionClubId: (_ownerTeam ?? _home).club.id,
      ballPath: [
        BallKeyframe(0, ball.x, ball.y),
        BallKeyframe(1, ball.x, ball.y),
      ],
      startAnchors: anchors,
      endAnchors: anchors,
      events: const [],
      homeScore: _home.goals,
      awayScore: _away.goals,
    );
  }

  Map<String, PitchPoint> renderAnchors() {
    final result = <String, PitchPoint>{};
    for (final team in [_home, _away]) {
      for (final p in team.players) {
        if (!p.active) continue;
        result[p.id] = PitchPoint(
          (p.x / 105.0).clamp(0.0, 1.0),
          (p.y / 68.0).clamp(0.0, 1.0),
        );
      }
    }
    return result;
  }

  PitchPoint renderBall() => PitchPoint(
    (_ballX / 105.0).clamp(0.0, 1.0),
    (_ballY / 68.0).clamp(0.0, 1.0),
  );

  // ---------------------------------------------------------------------------
  // Full render contract (meters, velocities, ball height) for the 3D view.
  // Reading a render frame never mutates simulation state and never uses RNG.
  // ---------------------------------------------------------------------------

  BallKickStyle _passStyleForDistance(double dist, {bool long = false}) {
    if (long && dist >= 35.0) return BallKickStyle.longDriven;
    if (long) return BallKickStyle.throughBall;
    if (dist <= 15.0) return BallKickStyle.shortGround;
    return BallKickStyle.mediumGround;
  }

  double _playerFacing(_CTeam team, _CPlayer p) {
    final sp = _pendingSetPiece;
    if (sp != null && sp.taker.id == p.id) {
      return math.atan2(sp.spotY - p.y, sp.spotX - p.x).toDouble();
    }
    // Keepers always face the ball; defenders backpedal/sidestep while
    // watching the ball instead of turning their back to it.
    if (p.slot == 'GK') {
      return math.atan2(_ballY - p.y, _ballX - p.x).toDouble();
    }
    final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
    if (speed > 0.35) {
      final defending = team != _ownerTeam;
      final tracking = p.intent == 'markOpponent' ||
          p.intent == 'pressBall' ||
          p.intent == 'shape' ||
          p.intent == 'blockShotLine';
      if (!defending || !tracking) {
        return math.atan2(p.vy, p.vx).toDouble();
      }
      if ((_ballX - p.x).abs() + (_ballY - p.y).abs() > 0.05) {
        return math.atan2(_ballY - p.y, _ballX - p.x).toDouble();
      }
    }
    if (_ownerId == p.id) {
      return math.atan2(34.0 - p.y, team.goalX - p.x).toDouble();
    }
    final dx = p.tx - p.x;
    final dy = p.ty - p.y;
    if (dx * dx + dy * dy > 0.09) return math.atan2(dy, dx).toDouble();
    return team.attackSign > 0 ? 0.0 : math.pi;
  }

  ({double x, double y}) _ownerBallSpot(_CPlayer p) {
    final facing = _playerFacing(p.team, p);
    final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
    final speed01 = (speed / 8.0).clamp(0.0, 1.0).toDouble();
    // На спринте мяч выталкивается вперёд до ~0.92 м, на остановке
    // подтягивается к ноге (~0.42 м); касания идут по фазе шага.
    final seed = (p.slotIndex * 0.37 + (stableHash(p.id) & 7) * 0.11)
        .toDouble();
    final phase = p.dribbleTime * (4.0 + speed * 0.9) + seed;
    final lateral = math.sin(phase * 0.5) * 0.10 * speed01;
    final forwardBob = math.sin(phase) * 0.08 * speed01;
    final reach =
        (0.42 + 0.50 * speed01 + 0.08 * forwardBob).clamp(0.24, 1.05);
    final cos = math.cos(facing);
    final sin = math.sin(facing);
    return (
      x: (p.x + cos * reach - sin * lateral).clamp(0.0, 105.0).toDouble(),
      y: (p.y + sin * reach + cos * lateral).clamp(0.0, 68.0).toDouble(),
    );
  }

  RenderPlayer _renderPlayer(_CTeam team, _CPlayer p) {
    final activeAction = _simTime <= p.actionEnd ? p.action : '';
    final span = p.actionEnd - p.actionStart;
    final progress = activeAction.isEmpty || span <= 1e-6
        ? 0.0
        : ((_simTime - p.actionStart) / span).clamp(0.0, 1.0).toDouble();
    final contactFraction = activeAction.isEmpty || span <= 1e-6
        ? 0.0
        : ((p.actionContact - p.actionStart) / span)
              .clamp(0.0, 1.0)
              .toDouble();
    return RenderPlayer(
      playerId: p.id,
      name: p.player.name,
      shortName: p.player.shortName,
      squadNumber: p.player.squadNumber,
      slot: p.slot,
      teamId: team.club.id,
      isHome: team.isHome,
      isUser: team.isUser,
      x: p.x,
      y: p.y,
      vx: p.vx,
      vy: p.vy,
      intent: p.intent,
      energy: p.energy,
      yellowCards: p.yellowCards,
      sentOff: p.sentOff,
      injured: p.injured,
      action: activeAction,
      actionProgress: progress,
      actionContactFraction: contactFraction,
      actionTargetId: activeAction.isEmpty ? null : p.actionTargetId,
      facing: _playerFacing(team, p),
      offBalance: p.offBalance,
    );
  }

  /// Complete world snapshot in meters for 3D/2D rendering.
  MatchRenderFrame renderFrame() {
    final pendingFlight = _flight;
    final flight = pendingFlight != null &&
            _simTime >= pendingFlight.releaseTime
        ? pendingFlight
        : null;
    var flightKind = RenderBallFlight.none;
    String? targetPlayerId;
    String? actorId;
    var ballZ = 0.0;
    var ballVz = _looseVz;
    var ballVx = 0.0;
    var ballVy = 0.0;
    var ballX = _ballX;
    var ballY = _ballY;
    var ballSpin = 0.0;
    if (flight != null) {
      if (flight.kind == 'shot') {
        flightKind = flight.outcome == 'parry'
            ? RenderBallFlight.parry
            : RenderBallFlight.shot;
        targetPlayerId = flight.shooter?.id;
        actorId = flight.shooter?.id;
      } else if (flight.kind == 'clear') {
        flightKind = RenderBallFlight.clear;
        actorId = flight.passer?.id;
      } else {
        flightKind = flight.isLong
            ? RenderBallFlight.longPass
            : RenderBallFlight.pass;
        targetPlayerId = flight.receiver?.id;
        actorId = flight.passer?.id;
      }
      final state = flight.current;
      ballX = state.x;
      ballY = state.y;
      ballZ = state.z;
      ballVx = state.vx;
      ballVy = state.vy;
      ballVz = state.vz;
      ballSpin = flight.spin + state.vx * 0.35 + state.vy * 0.35;
    } else if (_ownerId != null) {
      final owner = _findPlayer(_ownerId!);
      if (owner != null) {
        ballVx = owner.vx;
        ballVy = owner.vy;
        ballSpin = (owner.vx.abs() + owner.vy.abs()) * 0.5;
      }
      ballVz = 0.0;
    } else if (_looseVx != 0 ||
        _looseVy != 0 ||
        _looseZ > 0.001 ||
        _looseVz != 0) {
      ballVx = _looseVx;
      ballVy = _looseVy;
      ballZ = _looseZ;
      ballVz = _looseVz;
    }

    final players = <RenderPlayer>[];
    final inactive = <RenderPlayer>[];
    final departing = <RenderPlayer>[];
    for (final team in [_home, _away]) {
      for (final p in team.activePlayers) {
        players.add(_renderPlayer(team, p));
      }
      for (final p in team.leaving) {
        if (_simTime <= p.leaveUntil) departing.add(_renderPlayer(team, p));
      }
      for (final p in team.players) {
        if (!p.active && (p.injured || p.sentOff)) {
          inactive.add(_renderPlayer(team, p));
        }
      }
    }

    // Broadcast hints (presentation only).
    final distToGoal = math.min(_ballX, 105.0 - _ballX);
    var danger = ((28.0 - distToGoal) / 28.0).clamp(0.0, 1.0);
    final central = (1.0 - ((_ballY - 34.0).abs() / 40.0)).clamp(0.0, 1.0);
    danger = danger * (0.55 + 0.45 * central);
    if (flight != null && flight.kind == 'shot') {
      danger = math.max(danger, 0.85);
    }
    if (_goalCelebrationRemaining > 0 || _phase == MatchPhase.finished) {
      danger = 0.0;
    }
    var setPiece = '';
    var inPlay =
        _goalCelebrationRemaining <= 0 &&
        (_phase == MatchPhase.firstHalf || _phase == MatchPhase.secondHalf);
    final penaltyInfo = _renderPenalty();
    final setPieceInfo = penaltyInfo == null ? _renderSetPiece() : null;
    if (penaltyInfo != null) {
      setPiece = 'penalty';
      inPlay = false;
      danger = penaltyInfo.phase == 'kick' ? 1.0 : 0.72;
    } else if (setPieceInfo != null) {
      setPiece = setPieceInfo.type;
      inPlay = false;
      danger = setPieceInfo.phase == 'kick'
          ? 0.82
          : (setPieceInfo.type == 'corner' ||
                    (setPieceInfo.type == 'freeKick' &&
                        math.min(_ballX, 105.0 - _ballX) < 35.0)
                ? 0.66
                : 0.25);
    } else if (_goalCelebrationRemaining <= 0) {
      final owner = _ownerId == null ? null : _findPlayer(_ownerId!);
      switch (owner?.intent ?? '') {
        case 'kickoff':
          setPiece = 'kickoff';
        case 'cornerKick':
          setPiece = 'corner';
        case 'freeKick':
          setPiece = 'freeKick';
        case 'throwIn':
          setPiece = 'throwIn';
        case 'goalkeeperDistribute':
          setPiece = 'goalKick';
      }
    }

    final ballState = flight != null
        ? (flight.kind == 'shot'
              ? RenderBallState.shot
              : RenderBallState.pass)
        : (_ownerId != null
              ? RenderBallState.held
              : ((penaltyInfo != null ||
                        setPieceInfo != null ||
                        _goalCelebrationRemaining > 0 ||
                        _phase == MatchPhase.halfTime ||
                        _phase == MatchPhase.finished)
                    ? RenderBallState.dead
                    : RenderBallState.loose));
    return MatchRenderFrame(
      simTime: _simTime,
      gameSeconds: gameSeconds,
      phase: _phase,
      homeScore: _home.goals,
      awayScore: _away.goals,
      homeClubId: _home.club.id,
      awayClubId: _away.club.id,
      possessionClubId: _ownerTeam?.club.id,
      ownerId: _ownerId,
      players: List<RenderPlayer>.unmodifiable(players),
      ball: RenderBall(
        x: ballX,
        y: ballY,
        z: ballZ,
        vx: ballVx,
        vy: ballVy,
        vz: ballVz,
        ownerId: _ownerId,
        flightKind: flightKind,
        targetPlayerId: targetPlayerId,
        actorId: actorId,
        isShot: flightKind.isShot,
        spin: ballSpin,
        state: ballState,
      ),
      inactivePlayers: List<RenderPlayer>.unmodifiable(inactive),
      departingPlayers: List<RenderPlayer>.unmodifiable(departing),
      dangerLevel: danger.toDouble(),
      ballInPlay: inPlay,
      setPieceType: setPiece,
      homeAttackDirection: _home.attackSign,
      offsideFlag: flight?.offside ?? false,
      penalty: penaltyInfo,
      setPiece: setPieceInfo,
      stadiumName: _stadiumName,
      competitionName: _competitionName,
      matchDate: fixture.date,
      matchTime: fixture.time ?? '',
      attendance: _attendance,
      capacity: _stadiumCapacity,
      weather: _matchWeather,
    );
  }

  /// Fraction of the fixed step elapsed since the last simulation step.
  double get renderAlpha {
    if (_dt <= 0) return 1.0;
    return (_acc / _dt).clamp(0.0, 1.0).toDouble();
  }

  double _lerpAngle(double a, double b, double t) {
    var delta = (b - a) % (math.pi * 2);
    if (delta > math.pi) delta -= math.pi * 2;
    if (delta < -math.pi) delta += math.pi * 2;
    return a + delta * t;
  }

  RenderPlayer _lerpPlayer(RenderPlayer a, RenderPlayer b, double t) {
    final sameAction = a.action == b.action;
    return RenderPlayer(
      playerId: b.playerId,
      name: b.name,
      shortName: b.shortName,
      squadNumber: b.squadNumber,
      slot: b.slot,
      teamId: b.teamId,
      isHome: b.isHome,
      isUser: b.isUser,
      x: a.x + (b.x - a.x) * t,
      y: a.y + (b.y - a.y) * t,
      vx: a.vx + (b.vx - a.vx) * t,
      vy: a.vy + (b.vy - a.vy) * t,
      intent: b.intent,
      energy: a.energy + (b.energy - a.energy) * t,
      yellowCards: b.yellowCards,
      sentOff: b.sentOff,
      injured: b.injured,
      action: b.action,
      actionProgress: sameAction
          ? a.actionProgress + (b.actionProgress - a.actionProgress) * t
          : b.actionProgress,
      actionContactFraction: b.actionContactFraction,
      actionTargetId: b.actionTargetId,
      facing: _lerpAngle(a.facing, b.facing, t),
      offBalance: b.offBalance,
    );
  }

  RenderBall _lerpBall(RenderBall a, RenderBall b, double t) {
    return RenderBall(
      x: a.x + (b.x - a.x) * t,
      y: a.y + (b.y - a.y) * t,
      z: a.z + (b.z - a.z) * t,
      vx: a.vx + (b.vx - a.vx) * t,
      vy: a.vy + (b.vy - a.vy) * t,
      vz: a.vz + (b.vz - a.vz) * t,
      ownerId: b.ownerId,
      flightKind: b.flightKind,
      targetPlayerId: b.targetPlayerId,
      actorId: b.actorId,
      isShot: b.isShot,
      spin: a.spin + (b.spin - a.spin) * t,
      state: b.state,
    );
  }

  /// Smooth render frame between the previous and current fixed steps.
  ///
  /// [alpha] in 0..1 comes from [renderAlpha]. Never mutates simulation state.
  /// Falls back to the exact current frame on phase changes, missing players
  /// or teleports (kickoffs, set pieces).
  MatchRenderFrame renderFrameInterpolated(double alpha) {
    _renderHistoryEnabled = true;
    final current = renderFrame();
    final prev = _prevRenderFrame;
    final t = alpha.clamp(0.0, 1.0).toDouble();
    if (prev == null || prev.phase != current.phase) return current;
    if (t >= 0.999) return current;
    final prevById = <String, RenderPlayer>{
      for (final p in prev.players) p.playerId: p,
    };
    final players = <RenderPlayer>[];
    for (final p in current.players) {
      final q = prevById[p.playerId];
      if (q == null || (q.x - p.x).abs() > 6.0 || (q.y - p.y).abs() > 6.0) {
        players.add(p);
      } else {
        players.add(_lerpPlayer(q, p, t));
      }
    }
    final ballSnap =
        (prev.ball.x - current.ball.x).abs() > 12.0 ||
        (prev.ball.y - current.ball.y).abs() > 12.0;
    final prevDeparting = <String, RenderPlayer>{
      for (final p in prev.departingPlayers) p.playerId: p,
    };
    final departingPlayers = <RenderPlayer>[];
    for (final p in current.departingPlayers) {
      final q = prevDeparting[p.playerId];
      if (q == null || (q.x - p.x).abs() + (q.y - p.y).abs() > 4.0) {
        departingPlayers.add(p);
      } else {
        departingPlayers.add(_lerpPlayer(q, p, t));
      }
    }
    return MatchRenderFrame(
      simTime: prev.simTime + (current.simTime - prev.simTime) * t,
      gameSeconds:
          prev.gameSeconds + (current.gameSeconds - prev.gameSeconds) * t,
      phase: current.phase,
      homeScore: current.homeScore,
      awayScore: current.awayScore,
      homeClubId: current.homeClubId,
      awayClubId: current.awayClubId,
      possessionClubId: current.possessionClubId,
      ownerId: current.ownerId,
      players: List<RenderPlayer>.unmodifiable(players),
      ball: ballSnap ? current.ball : _lerpBall(prev.ball, current.ball, t),
      inactivePlayers: current.inactivePlayers,
      departingPlayers: List<RenderPlayer>.unmodifiable(departingPlayers),
      dangerLevel: current.dangerLevel,
      ballInPlay: current.ballInPlay,
      setPieceType: current.setPieceType,
      homeAttackDirection: current.homeAttackDirection,
      offsideFlag: current.offsideFlag,
      penalty: current.penalty,
      setPiece: current.setPiece,
      stadiumName: current.stadiumName,
      competitionName: current.competitionName,
      matchDate: current.matchDate,
      matchTime: current.matchTime,
      attendance: current.attendance,
      capacity: current.capacity,
      weather: current.weather,
    );
  }

  Map<String, PitchPoint> get debugPositionsMeters => {
    for (final team in [_home, _away])
      for (final p in team.players)
        if (p.active) p.id: PitchPoint(p.x, p.y),
  };

  Map<String, double> get debugBallMeters => {'x': _ballX, 'y': _ballY};

  /// Переставить игрока на поле (инспектор решений / сценарные тесты).
  void debugPlacePlayer(String playerId, double x, double y) {
    for (final team in [_home, _away]) {
      for (final p in team.players) {
        if (p.id == playerId && p.active) {
          p.x = x.clamp(0.8, 104.2);
          p.y = y.clamp(0.8, 67.2);
          p.tx = p.x;
          p.ty = p.y;
          p.vx = 0;
          p.vy = 0;
          _invalidatePerception();
          _snapshotDirty = true;
          return;
        }
      }
    }
  }

  /// Отдать мяч игроку (инспектор решений / сценарные тесты).
  void debugGiveBallTo(String playerId) {
    final p = _findPlayer(playerId);
    if (p == null) return;
    _pendingSetPiece = null;
    _flight = null;
    _invalidatePerception();
    _ownerId = p.id;
    _ownerTeam = p.team;
    _lastPossessionTeam = p.team;
    _lastTouchTeam = p.team;
    _looseVx = 0;
    _looseVy = 0;
    _looseZ = 0;
    _looseVz = 0;
    _ballX = p.x + p.team.attackSign * 0.55;
    _ballY = p.y;
    _snapshotDirty = true;
  }

  /// Принудительный пас для сценарных тестов (включает активный офсайд,
  /// восприятие и обычную физику полёта).
  void debugPassTo(String fromId, String toId, {bool long = false}) {
    final from = _findPlayer(fromId);
    final receiver = _findPlayer(toId);
    if (from == null || receiver == null) return;
    _pendingSetPiece = null;
    _pendingOffside = null;
    _pendingPenalty = null;
    _flight = null;
    _ownerId = from.id;
    _ownerTeam = from.team;
    _lastTouchTeam = from.team;
    _ballX = from.x;
    _ballY = from.y;
    _invalidatePerception();
    _pass(from, from.team, receiver, long);
  }

  List<Map<String, dynamic>> get debugPlayerStates => [
    for (final team in [_home, _away])
      for (final p in team.players)
        if (p.active)
          {
            'id': p.id,
            'name': p.player.shortName,
            'intent': p.intent,
            'x': double.parse(p.x.toStringAsFixed(2)),
            'y': double.parse(p.y.toStringAsFixed(2)),
            'targetX': double.parse(p.tx.toStringAsFixed(2)),
            'targetY': double.parse(p.ty.toStringAsFixed(2)),
            'energy': double.parse(p.energy.toStringAsFixed(1)),
          },
  ];

  @override
  MatchSnapshot get snapshot {
    if (!_snapshotDirty && _cachedSnapshot != null) return _cachedSnapshot!;
    _cachedSnapshot = _buildSnapshot();
    _snapshotDirty = false;
    return _cachedSnapshot!;
  }

  // ---------------------------------------------------------------------------
  // Инициализация команд
  // ---------------------------------------------------------------------------

  double _careerConditionFactor(String playerId) {
    final ps = state.players[playerId];
    if (ps == null) return 1.0;
    final fitness = ps.fitness.clamp(0.0, 100.0) / 100.0;
    final morale = ((ps.morale - 65.0) / 35.0).clamp(-1.0, 1.0);
    final form = ps.form.clamp(-1.0, 1.0);
    return (0.88 + 0.12 * fitness + 0.035 * morale + 0.02 * form)
        .clamp(0.80, 1.07)
        .toDouble();
  }

  /// Стартовый запас сил зависит от свежести игрока до матча.
  double _startEnergy(String playerId) {
    final ps = state.players[playerId];
    if (ps == null) return 100;
    final fitness = ps.fitness.clamp(0.0, 100.0);
    return (62.0 + 0.38 * fitness).clamp(62.0, 100.0).toDouble();
  }

  _CTeam _buildTeam({
    required Club club,
    required bool isHome,
    required bool isUser,
    required ResolvedTacticalPlan resolved,
  }) {
    final players = <_CPlayer>[];
    final team = _CTeam(
      club: club,
      isHome: isHome,
      isUser: isUser,
      plan: resolved.plan,
      players: players,
      bench: [
        for (final p in resolved.bench)
          _CBench(
            p,
            p.primaryPosition,
            conditionFactor: _careerConditionFactor(p.id),
          ),
      ],
    );
    for (final slot in resolved.slots) {
      final p = _CPlayer(
        player: slot.player,
        team: team,
        slot: slot.slot,
        slotIndex: slot.index,
        duty: slot.duty,
        instructions: List<PlayerInstruction>.of(slot.instructions),
        familiarity: slot.familiarity,
        conditionFactor: slot.conditionFactor,
      );
      p.energy = _startEnergy(p.id);
      players.add(p);
    }
    return team;
  }

  bool _hasInstr(_CPlayer p, IndividualInstruction type) =>
      p.instructions.any((i) => i.type == type);

  PlayerInstruction? _instrOf(_CPlayer p, IndividualInstruction type) {
    for (final i in p.instructions) {
      if (i.type == type) return i;
    }
    return null;
  }

  double _mentalityShift(String mentality) => switch (mentality) {
        'defensive' => -5.5,
        'cautious' => -2.5,
        'positive' => 2.5,
        'attacking' => 5.5,
        _ => 0.0,
      };

  bool _inAttackChannel(_CTeam team, String attackFocus, double absY) {
    if (attackFocus == 'balanced') return true;
    final ownY = _ownY(team, absY);
    return switch (attackFocus) {
      'left' => ownY < 34.0,
      'right' => ownY > 34.0,
      'center' => (ownY - 34.0).abs() <= 13.0,
      _ => true,
    };
  }

  Map<String, PitchPoint> _formationDisplay(
    _CTeam team, {
    required bool inPossession,
    _CPlayer? carrier,
  }) {
    final anchors = anchorsForFormation(team.plan.formation);
    final result = <String, PitchPoint>{};
    final ballOwnX = _ownX(team, _ballX);
    final ballOwnY = _ownY(team, _ballY);
    final widthFactor = switch (team.plan.width) {
      0 => 0.84,
      1 => 1.0,
      _ => 1.16,
    };
    final lineShift = switch (team.plan.defensiveLine) {
      0 => -5.0,
      1 => 0.0,
      _ => 5.0,
    };
    final mentalityShift = _mentalityShift(team.plan.mentality);
    final offside = _offsideLineOwn(team, ballOwnX: ballOwnX) - 1.2;
    final active = team.activePlayers;
    for (final p in active) {
      final base = p.slotIndex < anchors.length
          ? anchors[p.slotIndex]
          : const PitchPoint(0.5, 0.5);
      var ownX = base.x * 105.0;
      var ownY = 34.0 + (base.y * 68.0 - 34.0) * widthFactor;
      if (p.slot == 'GK') {
        // Вратарь всегда в своих воротах: чуть выходит при мяче вдали.
        ownX = 4.0 + (ballOwnX / 105.0).clamp(0.0, 1.0) * 8.0;
        ownY = (34.0 + (ballOwnY - 34.0) * 0.22).clamp(26.0, 42.0);
      } else if (inPossession) {
        // Роль duty реально меняет позицию: атака выше, защита глубже.
        final dutyPush = switch (p.duty) {
          PlayerDuty.attack => 4.5,
          PlayerDuty.defend => -4.5,
          PlayerDuty.support => 0.0,
        };
        ownX += dutyPush;
        if (p.duty == PlayerDuty.attack) {
          ownX += 1.5;
        }
        final phasePush = switch (p.slot) {
          'ST' => 6.0,
          'LW' || 'RW' || 'AM' => 4.0,
          'CM' || 'LM' || 'RM' || 'DM' => 8.0,
          'LB' || 'RB' => 4.0,
          _ => 0.0,
        };
        ownX += lineShift * 0.35 + (ballOwnX - 52.5) * 0.30 + phasePush;
        ownX += mentalityShift * 0.95;
        if (team.phase == 'finalThird' &&
            const {'ST', 'LW', 'RW', 'AM'}.contains(p.slot)) {
          ownX += 1.5;
        }
        if (_hasInstr(p, IndividualInstruction.runsBehind)) {
          ownX += 3.5;
        }
        if (_hasInstr(p, IndividualInstruction.holdPosition)) {
          ownX -= phasePush * 0.75;
        }
        if (_hasInstr(p, IndividualInstruction.dropDeep)) {
          ownX -= 5.5;
        }
        // Не отрываем форвардов далеко от мяча: они предлагают короткий вариант
        // и идут в штрафную по мере продвижения атаки.
        ownX = math.min(
          ownX,
          ballOwnX + (p.slot == 'ST' ? 20.0 : 18.0) + mentalityShift * 0.75,
        );
        if (ballOwnX > 68 && const {'ST', 'LW', 'RW', 'AM'}.contains(p.slot)) {
          ownX = math.max(ownX, 84.0 + (p.slot == 'ST' ? 4.0 : 0.0));
        }
        if (p != carrier) ownX = math.min(ownX, offside);
      } else {
        final danger = ((52.5 - ballOwnX) / 52.5).clamp(0.0, 1.0);
        ownX =
            ownX * (1.0 - 0.22 * danger) + lineShift + (ballOwnX - 52.5) * 0.18;
        ownX += mentalityShift * 0.55;
        if (team.phase == 'highPress') ownX += 2.0;
        if (team.phase == 'defensiveBlock') ownX -= 1.5;
        // В обороне роль тоже влияет: атакующие остаются выше, защитники глубже.
        ownX += switch (p.duty) {
          PlayerDuty.attack => 2.5,
          PlayerDuty.defend => -2.5,
          PlayerDuty.support => 0.0,
        };
        if (_hasInstr(p, IndividualInstruction.holdPosition)) {
          ownX -= 2.5;
        }
        if (_hasInstr(p, IndividualInstruction.dropDeep)) {
          ownX -= 4.0;
        }
        // Компактный блок: атакующие игроки отрабатывают назад к мячу.
        final ahead = switch (p.slot) {
          'ST' => 10.0,
          'AM' || 'LW' || 'RW' => 14.0,
          'CM' || 'LM' || 'RM' || 'DM' => 18.0,
          _ => 24.0,
        };
        ownX = math.min(
          ownX,
          ballOwnX + ahead + mentalityShift * 0.55,
        );
        ownY += (ballOwnY - ownY) * (0.08 + 0.12 * danger);
      }
      // Контекст счёта/времени: отстающие в концовке поднимают линию,
      // ведущие — садятся компактнее и сушат игру.
      if (p.slot != 'GK') {
        final context = MatchContextModifiers.fromState(
          minute: _minute.toDouble(),
          scoreDiff: team.goals - _opponentOf(team).goals,
        );
        if (context.trailingLate) ownX += 2.5;
        if (context.leadingLate) ownX -= 2.0;
      }
      // Акцент атаки и индивидуальные указания по ширине/смещению.
      if (p.slot != 'GK') {
        final focus = team.plan.attackFocus;
        if (focus == 'left') {
          ownY -= 5.0;
        } else if (focus == 'right') {
          ownY += 5.0;
        } else if (focus == 'center') {
          ownY = 34.0 + (ownY - 34.0) * 0.78;
        }
        if (_hasInstr(p, IndividualInstruction.stayWide)) {
          ownY = 34.0 + (ownY - 34.0) * 1.28;
        }
        if (_hasInstr(p, IndividualInstruction.cutInside)) {
          ownY = 34.0 + (ownY - 34.0) * 0.30;
        }
      }
      if (p.slot != 'GK') {
        ownX = ownX.clamp(6.0, 101.0);
        ownY = ownY.clamp(4.0, 64.0);
      } else {
        ownX = ownX.clamp(3.0, 14.0);
        ownY = ownY.clamp(25.0, 43.0);
      }
      result[p.id] = PitchPoint(_absX(team, ownX), _absY(team, ownY));
    }
    return result;
  }

  void _positionGoalkeeper(
    _CPlayer p,
    _CTeam team, {
    double? targetX,
    double? targetY,
  }) {
    final ballAbsX = targetX ?? _ballX;
    final ballAbsY = targetY ?? _ballY;
    final ballOwnX = _ownX(team, ballAbsX);
    final ballOwnY = _ownY(team, ballAbsY);
    // 1v1: мяч у соперника перед штрафной и нет защитника goal-side.
    var oneOnOne = false;
    if (_ownerId != null &&
        _ownerTeam != null &&
        _ownerTeam != team &&
        ballOwnX < 30.0) {
      var cover = false;
      for (final q in team.activePlayers) {
        if (q.slot == 'GK' || q.id == p.id) continue;
        final qOwnX = _ownX(team, q.x);
        final qOwnY = _ownY(team, q.y);
        if (qOwnX <= ballOwnX + 0.5 && (qOwnY - ballOwnY).abs() <= 9.0) {
          cover = true;
          break;
        }
      }
      oneOnOne = !cover;
    }
    final pos = TeamTactics.goalkeeperPosition(
      ballOwnX: ballOwnX,
      ballOwnY: ballOwnY,
      oneOnOne: oneOnOne,
    );
    p.tx = _absX(team, pos.depth);
    p.ty = _absY(team, pos.ownY);
    p.intent = 'goalkeeperPosition';
  }

  /// Compact own-half shape for kick-offs: all 11 players start on their own
  /// half, with a readable spread of defenders, midfielders and forwards.
  Map<String, PitchPoint> _kickoffOwnHalfTargets(_CTeam team) {
    final anchors = anchorsForFormation(team.plan.formation);
    final slots =
        formationSlots[team.plan.formation] ?? const <String>[];
    final widthFactor = switch (team.plan.width) {
      0 => 0.84,
      1 => 1.0,
      _ => 1.16,
    };
    var maxAnchorX = 0.0;
    for (var i = 0; i < anchors.length; i++) {
      final slot = i < slots.length ? slots[i] : '';
      if (slot == 'GK') continue;
      if (anchors[i].x > maxAnchorX) maxAnchorX = anchors[i].x;
    }
    if (maxAnchorX <= 0.0) maxAnchorX = 1.0;
    final result = <String, PitchPoint>{};
    for (final p in team.activePlayers) {
      final base = p.slotIndex < anchors.length
          ? anchors[p.slotIndex]
          : const PitchPoint(0.5, 0.5);
      var ownX = 50.4;
      if (p.slot == 'GK') {
        ownX = 5.0;
      } else {
        final normalized = (base.x / maxAnchorX).clamp(0.0, 1.0);
        ownX = (50.4 * math.pow(normalized, 0.60)).toDouble();
        final lineShift = switch (team.plan.defensiveLine) {
          0 => -2.5,
          1 => 0.0,
          _ => 2.5,
        };
        ownX += _mentalityShift(team.plan.mentality) * 0.85 + lineShift;
        ownX += switch (p.duty) {
          PlayerDuty.attack => 1.8,
          PlayerDuty.defend => -1.8,
          PlayerDuty.support => 0.0,
        };
        if (_hasInstr(p, IndividualInstruction.runsBehind)) ownX += 1.4;
        if (_hasInstr(p, IndividualInstruction.holdPosition)) ownX -= 1.4;
        if (_hasInstr(p, IndividualInstruction.dropDeep)) ownX -= 3.0;
      }
      var ownY = 34.0 + (base.y * 68.0 - 34.0) * widthFactor;
      final attackFocus = team.plan.attackFocus;
      if (p.slot != 'GK') {
        if (_hasInstr(p, IndividualInstruction.stayWide)) {
          ownY = 34.0 + (ownY - 34.0) * 1.25;
        }
        if (_hasInstr(p, IndividualInstruction.cutInside)) {
          ownY = 34.0 + (ownY - 34.0) * 0.42;
        }
        if (attackFocus == 'left') {
          ownY -= 4.0;
        } else if (attackFocus == 'right') {
          ownY += 4.0;
        } else if (attackFocus == 'center') {
          ownY = 34.0 + (ownY - 34.0) * 0.80;
        }
        ownX = ownX.clamp(4.0, 50.4).toDouble();
      }
      ownY = p.slot == 'GK'
          ? (34.0 + (base.y * 68.0 - 34.0) * 0.2).clamp(28.0, 40.0).toDouble()
          : ownY.clamp(4.0, 64.0).toDouble();
      result[p.id] = PitchPoint(_absX(team, ownX), _absY(team, ownY));
    }
    return result;
  }

  void _placeFormation(_CTeam team, {bool ownHalfOnly = false}) {
    final poss = (_ownerTeam == team);
    final targets = ownHalfOnly
        ? _kickoffOwnHalfTargets(team)
        : _formationDisplay(team, inPossession: poss);
    for (final p in team.activePlayers) {
      final t = targets[p.id];
      if (t == null) continue;
      p.x = t.x;
      p.y = t.y;
      p.tx = t.x;
      p.ty = t.y;
      p.vx = 0;
      p.vy = 0;
      p.intent = 'shape';
    }
    _invalidatePerception();
  }

  /// Smooth tactical rebuild: only retargets players, keeping their current
  /// position and velocity so formation/order changes never teleport them.
  void _retargetFormation(_CTeam team) {
    final poss = (_ownerTeam == team);
    final targets = _formationDisplay(team, inPossession: poss);
    for (final p in team.activePlayers) {
      final t = targets[p.id];
      if (t == null) continue;
      p.tx = t.x;
      p.ty = t.y;
      p.intent = 'shape';
    }
  }

  String _setPieceIntent(String type) => switch (type) {
    'kickoff' => 'kickoff',
    'corner' => 'cornerKick',
    'freeKick' => 'freeKick',
    'throwIn' => 'throwIn',
    'goalKick' => 'goalkeeperDistribute',
    _ => 'shape',
  };

  String _setPieceAction(String type) => switch (type) {
    'kickoff' => 'kickoff',
    'corner' => 'cornerKick',
    'freeKick' => 'freeKick',
    'throwIn' => 'throwIn',
    'goalKick' => 'kickoff',
    _ => '',
  };

  String _setPieceKickAction(_PendingSetPiece sp) => switch (sp.plan.mode) {
    SetPieceMode.cornerCross || SetPieceMode.freeKickCross => 'cross',
    SetPieceMode.cornerShort ||
    SetPieceMode.freeKickShort ||
    SetPieceMode.goalKickShort => 'pass',
    SetPieceMode.goalKickLong => 'longPass',
    SetPieceMode.freeKickForward => 'longPass',
    SetPieceMode.freeKickShot => 'freeKick',
    SetPieceMode.throwInShort || SetPieceMode.throwInLong => 'throwIn',
    SetPieceMode.kickoffPass => 'kickoff',
    _ => _setPieceAction(sp.type),
  };

  static const List<String> _plannerAttrKeys = <String>[
    'heading',
    'strength',
    'offTheBall',
    'finishing',
    'longShots',
    'composure',
    'passing',
    'vision',
    'tackling',
    'positioning',
    'anticipation',
    'pace',
    'agility',
    'dribbling',
    'technique',
    'balance',
    'stamina',
  ];

  Map<String, double> _plannerAttrs(_CPlayer p) => <String, double>{
    for (final key in _plannerAttrKeys) key: p.attr(key),
  };

  SetPieceTeam _plannerTeam(
    _CTeam team, {
    required bool inPossession,
    Map<String, PitchPoint>? formationOverride,
  }) {
    final formation =
        formationOverride ?? _formationDisplay(team, inPossession: inPossession);
    final gk = team.activePlayers.where((p) => p.slot == 'GK').firstOrNull;
    final gkDist = gk == null
        ? 'normal'
        : (_instrOf(gk, IndividualInstruction.gkDistribution)?.value ?? 'normal');
    return SetPieceTeam(
      id: team.club.id,
      attacksRight: team.attackSign > 0,
      pressing: team.plan.pressing,
      gkDistribution: gkDist,
      formationTargets: formation,
      players: [
        for (final p in team.activePlayers)
          SetPiecePlayer(
            id: p.id,
            slot: p.slot,
            slotIndex: p.slotIndex,
            x: p.x,
            y: p.y,
            attributes: _plannerAttrs(p),
          ),
      ],
    );
  }

  _CPlayer? _activeInTeam(_CTeam team, String? id) {
    if (id == null) return null;
    for (final p in team.activePlayers) {
      if (p.id == id) return p;
    }
    return null;
  }

  String _setPieceRoleIntent(
    String role, {
    required bool isTaker,
    required String type,
    required bool isReceiver,
  }) {
    if (isTaker) return _setPieceIntent(type);
    if (isReceiver || role == 'runOntoBall' || role == 'throwTarget') {
      return 'runOntoBall';
    }
    if (role == 'wall') return 'wall';
    if (role == 'goalkeeper') return 'goalkeeperPosition';
    if (role.startsWith('post') ||
        role.startsWith('mark:') ||
        role.startsWith('shortGuard') ||
        role == 'edgeGuard' ||
        role == 'cover') {
      return 'setPieceMark';
    }
    return 'shape';
  }

  /// Starts a presentation-only set piece from a precomputed [SetPiecePlan].
  /// Every one of the 22 players receives a target and role before setup.
  _PendingSetPiece _startSetPiece({
    required SetPiecePlan plan,
    required _CTeam team,
    required _CTeam opp,
    required _CPlayer taker,
    required double ballFromX,
    required double ballFromY,
    double readyDuration = 0.45,
    double kickDuration = 0.25,
  }) {
    // Отложенная карточка не теряется, если за время преимущества мяч
    // покинул поле и начался стандарт.
    final pendingCard = _pendingAdvantageCard;
    _pendingAdvantageCard = null;
    _pendingOffside = null;
    _rules.reset();
    _advantageTeam = null;
    pendingCard?.call();
    final type = plan.kind;
    final spotX = plan.spotX;
    final spotY = plan.spotY;
    final goalX = plan.goalX;
    final goalY = plan.goalY;
    final attackDirection = plan.attackDirection;
    final takerTarget =
        plan.targets[taker.id] ??
        SetPieceTarget(
          x: spotX,
          y: spotY,
          ownX: _ownX(team, spotX),
          ownY: _ownY(team, spotY),
          role: 'taker',
        );
    var maxDist = _dist(taker.x, taker.y, takerTarget.x, takerTarget.y);
    for (final p in team.activePlayers) {
      final t = plan.targets[p.id];
      if (t == null) continue;
      final d = _dist(p.x, p.y, t.x, t.y);
      if (d > maxDist) maxDist = d;
    }
    for (final p in opp.activePlayers) {
      final t = plan.targets[p.id];
      if (t == null) continue;
      final d = _dist(p.x, p.y, t.x, t.y);
      if (d > maxDist) maxDist = d;
    }
    final ballDist = _dist(_ballX, _ballY, spotX, spotY);
    final effectiveSetup = math
        .max(
          1.15,
          math.max(maxDist / 5.2 + 0.30, math.max(ballDist / 18.0, 0.0)),
        )
        .clamp(1.15, 6.0)
        .toDouble();
    // Игроки удерживают роли до контакта с мячом, затем реагируют на подбор.
    final holdUntil = _simTime +
        effectiveSetup +
        readyDuration +
        kickDuration * 0.5 +
        0.10;

    for (final p in team.activePlayers) {
      final t = plan.targets[p.id];
      if (t == null) continue;
      p.tx = t.x.clamp(2.0, 103.0).toDouble();
      p.ty = t.y.clamp(2.0, 66.0).toDouble();
      p.intent = _setPieceRoleIntent(
        t.role,
        isTaker: p.id == taker.id,
        type: type,
        isReceiver: p.id == plan.receiverId,
      );
      p.wallUntil = holdUntil;
    }
    for (final p in opp.activePlayers) {
      final t = plan.targets[p.id];
      if (t == null) continue;
      p.tx = t.x.clamp(2.0, 103.0).toDouble();
      p.ty = t.y.clamp(2.0, 66.0).toDouble();
      p.intent = _setPieceRoleIntent(
        t.role,
        isTaker: false,
        type: type,
        isReceiver: false,
      );
      p.wallUntil = holdUntil;
    }
    taker.tx = takerTarget.x.clamp(2.0, 103.0).toDouble();
    taker.ty = takerTarget.y.clamp(2.0, 66.0).toDouble();
    taker.intent = _setPieceIntent(type);
    final sp = _PendingSetPiece(
      type: type,
      plan: plan,
      team: team,
      taker: taker,
      spotX: spotX,
      spotY: spotY,
      goalX: goalX,
      goalY: goalY,
      attackDirection: attackDirection,
      ballFromX: ballFromX,
      ballFromY: ballFromY,
      startSim: _simTime,
      setupDuration: effectiveSetup,
      readyDuration: readyDuration,
      kickDuration: kickDuration,
      wallPlayerIds: plan.wallIds,
      directShot: plan.directShot,
      directGoalDist: plan.directGoalDist,
      directLaneClear: plan.directLaneClear,
      directNearestOpp: plan.directNearestOpp,
    );
    _pendingSetPiece = sp;
    _flight = null;
    _ownerId = null;
    _looseZ = 0;
    _looseVz = 0;
    _ownerTeam = team;
    _lastPossessionTeam = team;
    _lastTouchTeam = team;
    _snapshotDirty = true;
    return sp;
  }

  _PendingSetPiece _startSetPieceFromPlan(
    SetPiecePlan plan,
    _CTeam team,
    _CTeam opp,
    _CPlayer taker, {
    double? readyDuration,
    double? kickDuration,
  }) {
    return _startSetPiece(
      plan: plan,
      team: team,
      opp: opp,
      taker: taker,
      ballFromX: _ballX,
      ballFromY: _ballY,
      readyDuration: readyDuration ?? 0.45,
      kickDuration: kickDuration ?? 0.25,
    );
  }

  void _setKickoff(_CTeam team, {bool hardReset = false}) {
    final pendingCard = _pendingAdvantageCard;
    _pendingAdvantageCard = null;
    _pendingOffside = null;
    _rules.reset();
    _advantageTeam = null;
    pendingCard?.call();
    final ballFromX = _ballX;
    final ballFromY = _ballY;
    _pendingSetPiece = null;
    _ownerTeam = team;
    _ownerId = null;
    _flight = null;
    _lastPasserId = null;
    _lastPassTeamId = null;
    _lastEntryTeam = null;
    _lastTouchTeam = team;
    if (hardReset) {
      _placeFormation(_home, ownHalfOnly: true);
      _placeFormation(_away, ownHalfOnly: true);
    } else {
      _retargetFormation(_home);
      _retargetFormation(_away);
    }
    _CPlayer? kicker;
    var best = double.infinity;
    for (final p in team.activePlayers) {
      if (p.slot == 'GK') continue;
      if (_manualEnabled && p.id == _manualPlayerId) continue;
      final d = _dist(p.x, p.y, 52.5, 34);
      if (d < best) {
        best = d;
        kicker = p;
      }
    }
    if (kicker == null) {
      for (final p in team.activePlayers) {
        if (p.slot == 'GK') continue;
        final d = _dist(p.x, p.y, 52.5, 34);
        if (d < best) {
          best = d;
          kicker = p;
        }
      }
    }
    if (kicker == null) {
      _ballX = 52.5;
      _ballY = 34;
      _snapshotDirty = true;
      return;
    }
    final opp = _opponentOf(team);
    final teamPlan = _plannerTeam(
      team,
      inPossession: true,
      formationOverride: _kickoffOwnHalfTargets(team),
    );
    final oppPlan = _plannerTeam(
      opp,
      inPossession: false,
      formationOverride: _kickoffOwnHalfTargets(opp),
    );
    final plan = SetPiecePlanner.planKickoff(
      team: teamPlan,
      opp: oppPlan,
      takerId: kicker.id,
      simTime: _simTime,
    );
    final prevLastPossession = _lastPossessionTeam;
    _startSetPiece(
      plan: plan,
      team: team,
      opp: opp,
      taker: kicker,
      ballFromX: ballFromX,
      ballFromY: ballFromY,
    );
    _lastPossessionTeam = prevLastPossession;
  }

  void _advanceLeavingPlayers(double dt) {
    for (final team in [_home, _away]) {
      team.leaving.removeWhere((p) => _simTime > p.leaveUntil);
      for (final p in team.leaving) {
        final dx = p.tx - p.x;
        final dy = p.ty - p.y;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d < 0.05) {
          p.vx = 0;
          p.vy = 0;
          continue;
        }
        final step = math.min(d, 4.8 * dt * (0.75 + 0.25 * p.energy / 100.0));
        p.vx = dx / d * (step / math.max(dt, 0.001));
        p.vy = dy / d * (step / math.max(dt, 0.001));
        p.x += dx / d * step;
        p.y += dy / d * step;
      }
    }
  }

  void _drainEnergy(double dt) {
    // Усталость: зависит от объёма бега и интенсивности тактики.
    for (final team in [_home, _away]) {
      final intensity =
          1.0 + (team.plan.tempo - 1) * 0.24 + (team.plan.pressing - 1) * 0.08;
      for (final p in team.activePlayers) {
        final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
        final speedFrac = (speed / 8.0).clamp(0.0, 1.0);
        final instructionFactor = _hasInstr(p, IndividualInstruction.pressAggressive)
            ? 1.07
            : (_hasInstr(p, IndividualInstruction.easeOffTackle) ? 0.94 : 1.0);
        final drain =
            (0.027 + speedFrac * 0.080) * intensity * instructionFactor * dt;
        p.energy = (p.energy - drain).clamp(8.0, 100.0);
      }
    }
  }

  void _stepSetPiece(double dt) {
    final sp = _pendingSetPiece!;
    final elapsed = _simTime - sp.startSim;
    final readyStart = sp.setupDuration;
    final kickStart = sp.setupDuration + sp.readyDuration;
    final contactDelay = (sp.kickDuration * 0.5).clamp(0.08, 0.16).toDouble();
    if (elapsed >= kickStart + contactDelay) {
      _releaseSetPiece(sp);
      return;
    }
    if (elapsed >= readyStart && !sp.readyPrepared) {
      sp.readyPrepared = true;
      if (sp.type == 'kickoff') {
        sp.taker.tx = sp.spotX - sp.attackDirection * 0.65;
        sp.taker.ty = sp.spotY;
      }
      sp.taker.vx = 0;
      sp.taker.vy = 0;
      final runTargets = sp.plan.runTargets;
      if (runTargets.isNotEmpty) {
        for (final p in sp.team.activePlayers) {
          final t = runTargets[p.id];
          if (t == null) continue;
          p.tx = t.x.clamp(2.0, 103.0).toDouble();
          p.ty = t.y.clamp(2.0, 66.0).toDouble();
          p.intent = 'runOntoBall';
        }
      }
      _startAction(sp.taker, 'ready', sp.readyDuration + 0.08);
    }
    if (elapsed >= kickStart && !sp.kickPrepared) {
      sp.kickPrepared = true;
      sp.taker.intent = _setPieceIntent(sp.type);
      _startAction(
        sp.taker,
        _setPieceKickAction(sp),
        sp.kickDuration + 0.18,
        windup: contactDelay,
      );
    }
    // Place the ball at a bounded speed (never a per-step teleport).
    final dx = sp.spotX - _ballX;
    final dy = sp.spotY - _ballY;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist > 1e-6) {
      final step = math.min(dist, 18.0 * dt);
      _ballX += dx / dist * step;
      _ballY += dy / dist * step;
    }
    _ownerId = null;
    _ownerTeam = sp.team;
    // Ручной игрок сохраняет управление и во время стандартов: активный
    // стик перекрывает роль стандарта, без ввода он возвращается к роли.
    if (_manualEnabled) {
      _manualPassQueued = false;
      _manualShootQueued = false;
      _manualCallQueued = false;
      _applyManualSetPieceTarget(sp);
    }
    for (final team in [_home, _away]) {
      for (final p in team.activePlayers) {
        _movePlayer(p, dt);
      }
    }
    _advanceLeavingPlayers(dt);
    _drainEnergy(dt);
    _snapshotDirty = true;
  }

  /// A kick-off is always a pass to a team-mate from the centre; the taker
  /// never dribbles or shoots straight from the restart.
  /// Управление ручным игроком во время стандарта. Если стик активен,
  /// направление задаёт игрок; если отпущен — возвращаем плановую цель роли.
  void _applyManualSetPieceTarget(_PendingSetPiece sp) {
    if (!_manualEnabled || _manualPlayerId == null) return;
    final p = _manualPlayer();
    if (p == null || p.id == sp.taker.id) return;
    if (_manualIntensity > 0.01) {
      _manualMove(p, p.team, _opponentOf(p.team), null);
      return;
    }
    if (sp.readyPrepared) {
      final run = sp.plan.runTargets[p.id];
      if (run != null) {
        p.tx = run.x.clamp(2.0, 103.0).toDouble();
        p.ty = run.y.clamp(2.0, 66.0).toDouble();
        p.intent = 'runOntoBall';
        return;
      }
    }
    final t = sp.plan.targets[p.id];
    if (t == null) return;
    p.tx = t.x.clamp(2.0, 103.0).toDouble();
    p.ty = t.y.clamp(2.0, 66.0).toDouble();
    p.intent = _setPieceRoleIntent(
      t.role,
      isTaker: false,
      type: sp.type,
      isReceiver: p.id == sp.plan.receiverId,
    );
  }

  void _passKickoff(_PendingSetPiece sp) {
    final team = sp.team;
    final from = sp.taker;
    final fromOwnX = _ownX(team, from.x);
    final focus = team.plan.attackFocus;
    _CPlayer? receiver;
    var bestScore = double.negativeInfinity;
    for (final p in team.activePlayers) {
      if (p.id == from.id || p.slot == 'GK') continue;
      final d = _dist(from.x, from.y, p.x, p.y);
      if (d < 3.0) continue;
      final ownX = _ownX(team, p.x);
      final ownY = _ownY(team, p.y);
      if (ownX > 51.0) continue;
      var score = (fromOwnX - ownX) * 0.55 -
          (ownX - 38.0).abs() * 0.16 -
          (d - 12.0).abs() * 0.28;
      if (d > 26.0) score -= 5.0;
      if (const {'CM', 'DM', 'LM', 'RM'}.contains(p.slot)) {
        score += 1.8;
      } else if (const {'ST', 'LW', 'RW', 'AM'}.contains(p.slot)) {
        score -= 1.2;
      }
      if (focus == 'left') {
        score += ownY < 34.0 ? 0.35 : -0.15;
      } else if (focus == 'right') {
        score += ownY > 34.0 ? 0.35 : -0.15;
      } else if (focus == 'center') {
        score += (ownY - 34.0).abs() <= 12.0 ? 0.25 : 0.0;
      }
      if (score > bestScore) {
        bestScore = score;
        receiver = p;
      }
    }
    if (receiver == null) {
      var bestDist = double.infinity;
      for (final p in team.activePlayers) {
        if (p.id == from.id || p.slot == 'GK') continue;
        if (_ownX(team, p.x) > 51.0) continue;
        final d = _dist(from.x, from.y, p.x, p.y);
        if (d < 1.2) continue;
        if (d < bestDist) {
          bestDist = d;
          receiver = p;
        }
      }
    }
    if (receiver == null) return;
    final endX = receiver.x.clamp(2.0, 103.0).toDouble();
    final endY = receiver.y.clamp(2.0, 66.0).toDouble();
    final dist = _dist(sp.spotX, sp.spotY, endX, endY);
    final long = dist > 25.0;
    final passSpin =
        ((_stableNoise('passSpin:${from.id}', _simTime) - 0.5) * 1.2)
            .toDouble();
    final style = _passStyleForDistance(dist, long: long);
    final spec = BallKickSpec(
      style: style,
      startX: sp.spotX,
      startY: sp.spotY,
      targetX: endX,
      targetY: endY,
      spin: passSpin,
      skill: 0.5 * from.attr('passing') +
          0.3 * from.attr('vision') +
          0.2 * from.attr('composure'),
    );
    team.passes++;
    if (long) team.longPasses++;
    _launchBall(
      team: team,
      spec: spec,
      kind: 'pass',
      outcome: 'receive',
      kicker: from,
      receiver: receiver,
      isLong: long,
    );
    receiver.tx = endX;
    receiver.ty = endY;
    receiver.intent = 'runOntoBall';
    _emit(
      BeatEventType.commentary,
      '${from.player.shortName} (${team.club.shortName}) разыгрывает мяч с центра.',
      clubId: team.club.id,
      playerId: from.id,
      playerName: from.player.shortName,
    );
    _snapshotDirty = true;
  }

  void _releaseSetPiece(_PendingSetPiece sp) {
    _pendingSetPiece = null;
    _flight = null;
    _ballX = sp.spotX;
    _ballY = sp.spotY;
    _ownerId = sp.taker.id;
    _ownerTeam = sp.team;
    _lastPossessionTeam = sp.team;
    _lastTouchTeam = sp.team;
    sp.taker.tx = sp.spotX;
    sp.taker.ty = sp.spotY;
    sp.taker.vx = 0;
    sp.taker.vy = 0;
    sp.taker.intent = _setPieceIntent(sp.type);
    if (sp.type == 'kickoff') {
      _passKickoff(sp);
      return;
    }
    if (sp.type == 'freeKick' && sp.plan.directShot) {
      for (final id in sp.plan.wallIds) {
        final man = _findPlayer(id);
        if (man != null && man.active) {
          _startAction(man, 'wallJump', 0.38, windup: 0.04);
          man.vx = 0;
          man.vy = 0;
        }
      }
      _ownerId = null;
      _shoot(
        sp.taker,
        sp.team,
        _opponentOf(sp.team),
        sp.plan.directGoalDist,
        sp.plan.directLaneClear,
        sp.plan.directNearestOpp,
        windup: 0.0,
        applyAction: false,
      );
      _snapshotDirty = true;
      return;
    }
    _takeSetPiece(sp);
  }

  void _takeSetPiece(_PendingSetPiece sp) {
    final team = sp.team;
    final from = sp.taker;
    final type = sp.type;
    final plan = sp.plan;
    final receiver = _activeInTeam(team, plan.receiverId);
    final mode = plan.mode;
    if (receiver == null ||
        mode == SetPieceMode.freeKickCarry) {
      _ownerId = from.id;
      _ownerTeam = team;
      _lastTouchTeam = team;
      from.intent = 'setPieceCarry';
      _snapshotDirty = true;
      return;
    }

    final startX = sp.spotX;
    final startY = sp.spotY;
    final receiverIsManual = _manualEnabled && receiver.id == _manualPlayerId;
    final endX = (receiverIsManual ? receiver.x : (plan.targetX ?? receiver.x))
        .clamp(2.0, 103.0)
        .toDouble();
    final endY = (receiverIsManual ? receiver.y : (plan.targetY ?? receiver.y))
        .clamp(2.0, 66.0)
        .toDouble();
    final dist = _dist(startX, startY, endX, endY);
    final spin =
        ((_stableNoise('setSpin:${from.id}', _simTime) - 0.5) * 1.4)
            .toDouble();
    final skill = 0.5 * from.attr('passing') +
        0.3 * from.attr('vision') +
        0.2 * from.attr('composure');
    final BallKickStyle style;
    var startZ = 0.11;
    var targetZ = plan.targetZ > 0 ? plan.targetZ : 0.11;
    var isLong = false;
    switch (mode) {
      case SetPieceMode.cornerCross:
      case SetPieceMode.freeKickCross:
        style = BallKickStyle.loftedCross;
        targetZ = 1.95;
        isLong = true;
      case SetPieceMode.goalKickLong:
        style = BallKickStyle.goalKickLong;
        targetZ = plan.targetZ > 0 ? plan.targetZ : 2.0;
        isLong = true;
      case SetPieceMode.throwInShort:
      case SetPieceMode.throwInLong:
        style = BallKickStyle.throwIn;
        startZ = 1.95;
        targetZ = plan.targetZ > 0 ? plan.targetZ : 1.25;
      case SetPieceMode.cornerShort:
      case SetPieceMode.freeKickShort:
        style = dist <= 15.0
            ? BallKickStyle.shortGround
            : BallKickStyle.mediumGround;
        targetZ = 0.11;
      case SetPieceMode.goalKickShort:
        style = _passStyleForDistance(dist);
        targetZ = 0.11;
      case SetPieceMode.freeKickForward:
        style = _passStyleForDistance(dist, long: dist > 25.0);
        targetZ = 0.11;
        isLong = dist >= 35.0;
      case SetPieceMode.freeKickShot:
      case SetPieceMode.freeKickCarry:
      case SetPieceMode.kickoffPass:
        style = BallKickStyle.shortGround;
        targetZ = 0.11;
    }
    team.passes++;
    if (isLong) team.longPasses++;
    _setPieceHistory.add(
      SetPiecePassRecord(
        kind: type,
        mode: mode.name,
        teamId: team.club.id,
        takerId: from.id,
        receiverId: receiver.id,
        spotX: startX,
        spotY: startY,
        targetX: endX,
        targetY: endY,
        progress: _ownX(team, endX) - _ownX(team, startX),
        startSim: _simTime,
        attacksRight: team.attackSign > 0,
      ),
    );
    _launchBall(
      team: team,
      spec: BallKickSpec(
        style: style,
        startX: startX,
        startY: startY,
        startZ: startZ,
        targetX: endX,
        targetY: endY,
        targetZ: targetZ,
        spin: spin,
        skill: skill,
      ),
      kind: 'pass',
      outcome: 'receive',
      kicker: from,
      receiver: receiver,
      isLong: isLong,
    );
    receiver.tx = endX;
    receiver.ty = endY;
    receiver.intent = 'runOntoBall';
    _lastPassTeamId = null;
    _lastPasserId = null;
    _snapshotDirty = true;
  }

  RenderSetPiece? _renderSetPiece() {
    final sp = _pendingSetPiece;
    if (sp == null) return null;
    final elapsed = (_simTime - sp.startSim).clamp(
      0.0,
      math.max(0.0, sp.totalDuration - 0.0001),
    );
    String phase;
    double progress;
    if (elapsed < sp.setupDuration) {
      phase = 'setup';
      progress = sp.setupDuration <= 1e-6 ? 1.0 : elapsed / sp.setupDuration;
    } else if (elapsed < sp.setupDuration + sp.readyDuration) {
      phase = 'ready';
      final denom = sp.readyDuration <= 1e-6 ? 1.0 : sp.readyDuration;
      progress = (elapsed - sp.setupDuration) / denom;
    } else {
      phase = 'kick';
      final denom = sp.kickDuration <= 1e-6 ? 1.0 : sp.kickDuration;
      progress =
          (elapsed - sp.setupDuration - sp.readyDuration) / denom;
    }
    return RenderSetPiece(
      type: sp.type,
      phase: phase,
      progress: progress.clamp(0.0, 1.0).toDouble(),
      spotX: sp.spotX,
      spotY: sp.spotY,
      goalX: sp.goalX,
      goalY: sp.goalY,
      attackDirection: sp.attackDirection,
      takerId: sp.taker.id,
      wallPlayerIds: sp.wallPlayerIds,
      mode: sp.plan.mode.name,
      receiverId: sp.plan.receiverId,
      targetX: sp.plan.targetX,
      targetY: sp.plan.targetY,
    );
  }

  /// Starts a short presentation pause after a goal: players run to celebrate
  /// instead of instantly restarting from the centre circle.
  void _beginGoalCelebration(_CTeam team, _CPlayer scorer) {
    _goalCelebrationRemaining = _goalCelebrationDuration;
    _celebrationTeam = team;
    _pendingKickoffTeam = _opponentOf(team);
    _ownerId = null;
    _ownerTeam = team;
    _flight = null;
    _lastPasserId = null;
    _lastPassTeamId = null;
    _lastEntryTeam = null;
    final netDir = team.goalX == 105.0 ? 1.0 : -1.0;
    _ballX = team.goalX + netDir * 0.9;
    final goalX = team.goalX;
    final targetX = goalX == 105.0 ? 86.0 : 19.0;
    final targetY = (_ballY >= 34.0 ? 46.0 : 22.0).clamp(10.0, 58.0);
    for (final p in team.activePlayers) {
      _startAction(
        p,
        'celebrate',
        _goalCelebrationDuration,
        targetId: scorer.id,
      );
      if (p.id == scorer.id) {
        p.tx = targetX;
        p.ty = targetY;
        p.intent = 'celebrate';
      } else if (p.slot == 'GK') {
        p.tx = p.x;
        p.ty = p.y;
        p.intent = 'shape';
      } else {
        final angle = p.slotIndex * 0.9 + scorer.slotIndex * 0.37;
        final radius = 4.2 + (p.slotIndex % 3) * 1.1;
        p.tx = (targetX + math.cos(angle) * radius).clamp(2.0, 103.0);
        p.ty = (targetY + math.sin(angle) * radius).clamp(2.0, 66.0);
        p.intent = 'celebrate';
      }
    }
    for (final p in _opponentOf(team).activePlayers) {
      _startAction(p, 'dejected', _goalCelebrationDuration);
      p.tx = p.x;
      p.ty = p.y;
      p.intent = 'dejected';
    }
    _snapshotDirty = true;
  }

  void _clearGoalCelebration() {
    _goalCelebrationRemaining = 0;
    _celebrationTeam = null;
    _pendingKickoffTeam = null;
    for (final team in [_home, _away]) {
      for (final p in team.players) {
        if (p.action == 'celebrate' || p.action == 'dejected') {
          p.action = '';
          p.actionStart = -99;
          p.actionEnd = -99;
          p.actionTargetId = null;
        }
      }
    }
  }

  void _stepGoalCelebration(double dt) {
    _goalCelebrationRemaining -= dt;
    final celebrating = _celebrationTeam;
    for (final team in [_home, _away]) {
      for (final p in team.activePlayers) {
        if (team == celebrating) {
          _movePlayer(p, dt);
        } else {
          // Losing side slows down and stands still.
          final damp = math.max(0.0, 1.0 - dt * 6.0);
          p.vx *= damp;
          p.vy *= damp;
          p.x = (p.x + p.vx * dt).clamp(0.8, 104.2);
          p.y = (p.y + p.vy * dt).clamp(0.8, 67.2);
        }
      }
    }
    _snapshotDirty = true;
    if (_goalCelebrationRemaining <= 0) {
      final kickoffTeam = _pendingKickoffTeam ?? _home;
      _clearGoalCelebration();
      _setKickoff(kickoffTeam);
    }
    _captureReplayIfDue();
  }

  // ---------------------------------------------------------------------------
  // Дополнительное время, серия пенальти, травмы и ИИ-замены
  // ---------------------------------------------------------------------------

  bool _isKnockoutFixture() {
    if (fixture.leagueId.startsWith('cup:')) return true;
    if (fixture.leagueId.startsWith('euro:')) {
      return fixture.stage == 'final' || fixture.leg == 2;
    }
    return false;
  }

  bool _tiedOnAggregate() {
    if (!_isKnockoutFixture()) return false;
    if (fixture.leagueId.startsWith('euro:') && fixture.leg == 2) {
      Fixture? firstLeg;
      for (final candidate in data.fixturesOfLeague(fixture.leagueId)) {
        if (candidate.season != fixture.season ||
            candidate.stage != fixture.stage ||
            candidate.leg != 1 ||
            candidate.round != fixture.round - 1) {
          continue;
        }
        if (candidate.homeClubId == fixture.awayClubId &&
            candidate.awayClubId == fixture.homeClubId) {
          firstLeg = candidate;
          break;
        }
      }
      final firstResult = firstLeg == null ? null : state.results[firstLeg.id];
      if (firstResult == null) return _home.goals == _away.goals;
      final firstWasHome = firstLeg!.homeClubId == fixture.homeClubId;
      final currentHomeAgg = firstWasHome
          ? firstResult.homeScore + _home.goals
          : firstResult.awayScore + _home.goals;
      final currentAwayAgg = firstWasHome
          ? firstResult.awayScore + _away.goals
          : firstResult.homeScore + _away.goals;
      return currentHomeAgg == currentAwayAgg;
    }
    return _home.goals == _away.goals;
  }

  bool _shouldEnterExtraTime() => _tiedOnAggregate();

  void _enterExtraTime() {
    _clearGoalCelebration();
    _extraTime = true;
    final extraSim = 30 * 60 * secondsPerMatchMinute / 60.0;
    _extraTimeEndSim = _totalSimEnd + extraSim;
    _totalSimEnd = _extraTimeEndSim;
    _emit(
      BeatEventType.info,
      MatchCommentaryBank.kickoff(_commentaryCtx(extra: 'extra_time')),
      important: true,
    );
    _setKickoff(_firstKickoffTeam == _home ? _away : _home, hardReset: true);
    _snapshotDirty = true;
  }

  List<_CPlayer> _shootoutTakers(_CTeam team) {
    final takers = team.activePlayers.where((p) => p.slot != 'GK').toList()
      ..sort((a, b) {
        final aSkill = a.attr('finishing') * 0.65 + a.attr('composure') * 0.35;
        final bSkill = b.attr('finishing') * 0.65 + b.attr('composure') * 0.35;
        final cmp = bSkill.compareTo(aSkill);
        if (cmp != 0) return cmp;
        return a.id.compareTo(b.id);
      });
    if (takers.isEmpty) takers.addAll(team.activePlayers);
    return takers;
  }

  _CPlayer? _shootoutKeeper(_CTeam team) =>
      team.activePlayers.where((p) => p.slot == 'GK').firstOrNull ??
      team.activePlayers.firstOrNull;

  void _runShootout() {
    _flight = null;
    _ownerId = null;
    _ownerTeam = null;
    _shootoutHome = null;
    _shootoutAway = null;
    _shootout = _ShootoutState(
      homeTakers: _shootoutTakers(_home),
      awayTakers: _shootoutTakers(_away),
      homeKeeper: _shootoutKeeper(_home),
      awayKeeper: _shootoutKeeper(_away),
    );
    _ballX = 93.7;
    _ballY = 34;
    _snapshotDirty = true;
  }

  void _stepShootout(double dt) {
    final shootout = _shootout;
    if (shootout == null) return;
    if (shootout.gapRemaining > 0) {
      shootout.gapRemaining = math.max(0.0, shootout.gapRemaining - dt);
      _snapshotDirty = true;
      if (shootout.gapRemaining > 0) return;
    }
    _startShootoutKick(shootout);
  }

  void _startShootoutKick(_ShootoutState shootout) {
    final byHome = shootout.nextTeam == 0;
    final team = byHome ? _home : _away;
    final opp = byHome ? _away : _home;
    final takers = byHome ? shootout.homeTakers : shootout.awayTakers;
    if (takers.isEmpty) {
      if (byHome) {
        shootout.awayScore += 1;
      } else {
        shootout.homeScore += 1;
      }
      _shootoutHome = shootout.homeScore;
      _shootoutAway = shootout.awayScore;
      _finishShootoutWithoutKick();
      return;
    }
    final kickIndex = byHome ? shootout.homeKicks : shootout.awayKicks;
    final shooter = takers[kickIndex % takers.length];
    final keeper = byHome ? shootout.awayKeeper : shootout.homeKeeper;
    final skill =
        shooter.attr('finishing') * 0.65 + shooter.attr('composure') * 0.35;
    final keeperSkill = keeper == null
        ? 0.5
        : keeper.attr('reflexes') * 0.58 + keeper.attr('positioning') * 0.42;
    final chance =
        (0.76 + (skill - keeperSkill) * 0.42).clamp(0.50, 0.93).toDouble();
    final scored = _rng.nextDouble() < chance;
    const goalX = 105.0;
    const spotX = 93.7;
    const spotY = 34.0;
    final side = shooter.slotIndex % 2 == 0 ? 1.0 : -1.0;
    final goalY = (34.0 + side * (1.5 + (kickIndex % 3) * 0.35))
        .clamp(24.0, 44.0)
        .toDouble();
    final pp = _PendingPenalty(
      team: team,
      opp: opp,
      shooter: shooter,
      keeper: keeper,
      victim: null,
      spotX: spotX,
      spotY: spotY,
      goalX: goalX,
      goalY: goalY,
      attackDirection: 1.0,
      scored: scored,
      ballFromX: spotX,
      ballFromY: spotY,
      awardMinute: 120,
      startSim: _simTime,
      isShootout: true,
      kickByHome: byHome,
      foulDuration: 0,
      refereeDuration: 0,
      setupDuration: 0.4,
      runUpDuration: 0.35,
      kickDuration: 0.42,
    );
    _buildPenaltyTargets(pp);
    shooter.x = spotX - 4.2;
    shooter.y = spotY;
    shooter.vx = 0;
    shooter.vy = 0;
    shooter.intent = 'penaltyRunUp';
    if (keeper != null && keeper.active) {
      keeper.x = goalX - 0.35;
      keeper.y = 34;
      keeper.vx = 0;
      keeper.vy = 0;
      keeper.intent = 'penaltyKeeper';
    }
    _ballX = spotX;
    _ballY = spotY;
    _ownerId = null;
    _ownerTeam = null;
    _pendingPenalty = pp;
    _snapshotDirty = true;
  }

  void _applyShootoutKick(_PendingPenalty pp) {
    final shootout = _shootout;
    if (shootout == null) return;
    final byHome = pp.kickByHome;
    final shooter = pp.shooter;
    final team = byHome ? _home : _away;
    if (pp.scored) {
      if (byHome) {
        shootout.homeScore++;
      } else {
        shootout.awayScore++;
      }
    }
    if (byHome) {
      shootout.homeKicks++;
    } else {
      shootout.awayKicks++;
    }
    _emit(
      BeatEventType.info,
      'Серия пенальти: ${shooter.player.shortName} '
      '(${team.club.shortName}) ${pp.scored ? 'забивает' : 'не забивает'} — '
      '${shootout.homeScore}:${shootout.awayScore}.',
      clubId: team.club.id,
      playerId: shooter.id,
      playerName: shooter.player.shortName,
      important: true,
    );
    final decided = PenaltyShootout.isDecided(
      homeScore: shootout.homeScore,
      awayScore: shootout.awayScore,
      homeKicks: shootout.homeKicks,
      awayKicks: shootout.awayKicks,
    );
    if (decided) {
      _shootoutHome = shootout.homeScore;
      _shootoutAway = shootout.awayScore;
      _finishShootoutWithoutKick();
      return;
    }
    for (final side in [_home, _away]) {
      for (final p in side.activePlayers) {
        p.intent = 'shape';
        p.vx = 0;
        p.vy = 0;
        p.tx = p.x;
        p.ty = p.y;
      }
    }
    shootout.nextTeam = byHome ? 1 : 0;
    shootout.gapRemaining = 0.25;
    _ballX = pp.spotX;
    _ballY = pp.spotY;
    _ownerId = null;
    _ownerTeam = null;
    _snapshotDirty = true;
  }

  void _finishShootoutWithoutKick() {
    final homeGoals = _shootoutHome;
    final awayGoals = _shootoutAway;
    _shootout = null;
    _pendingPenalty = null;
    _flight = null;
    _ownerId = null;
    _ownerTeam = null;
    _ballX = 52.5;
    _ballY = 34;
    if (homeGoals == null || awayGoals == null) return;
    for (final team in [_home, _away]) {
      for (final p in team.activePlayers) {
        p.intent = 'shape';
        p.vx = 0;
        p.vy = 0;
        p.tx = p.x;
        p.ty = p.y;
      }
    }
    _emit(
      BeatEventType.info,
      MatchCommentaryBank.shootout(_commentaryCtx(
        minute: 120,
        extra: '$homeGoals–$awayGoals',
      )),
      important: true,
    );
    _finishMatch(120);
  }

  void _finishMatch(int minute) {
    _clearGoalCelebration();
    _phase = MatchPhase.finished;
    for (final team in [_home, _away]) {
      final lost = team.goals < _opponentOf(team).goals;
      for (final p in team.activePlayers) {
        _startAction(p, lost ? 'dejected' : 'applause', 6.0);
        p.vx = 0;
        p.vy = 0;
      }
    }
    final shootoutNote = _shootoutHome == null
        ? ''
        : ' (пен. $_shootoutHome:$_shootoutAway).';
    _emit(
      BeatEventType.fulltime,
      MatchCommentaryBank.fulltime(_commentaryCtx(
        minute: minute,
        extra: shootoutNote.trim(),
      )),
      important: true,
    );
    _reportEvents.add(
      MatchEvent(
        minute: minute,
        type: MatchEventType.fulltime,
        text: "$minute' Финальный свисток",
      ),
    );
    _report = _buildReport();
    _captureReplayIfDue(force: true);
    _snapshotDirty = true;
  }

  bool _makeSubstitution(
    _CTeam team,
    _CPlayer out,
    _CBench incoming, {
    bool forced = false,
  }) {
    if (team.subsMade >= 5 ||
        incoming.used ||
        out.sentOff ||
        !out.onPitch) {
      return false;
    }
    final incomingIsGk = incoming.player.primaryPosition == 'GK' ||
        incoming.player.positionGroup == 'GK';
    // Нельзя убрать вратаря с поля, если на замену выходит не вратарь.
    if (out.slot == 'GK' && !incomingIsGk) return false;
    if (out.slot != 'GK' && incomingIsGk && team.activePlayers.where((p) => p.slot == 'GK').length <= 1) {
      // Вратарь не может выйти вместо полевого, если это оставит команду без голкипера.
      return false;
    }
    incoming.used = true;
    team.subsMade++;
    final newPlayer = _CPlayer(
      player: incoming.player,
      team: team,
      slot: out.slot,
      slotIndex: out.slotIndex,
      duty: out.duty,
      instructions: out.instructions,
      familiarity: slotFamiliarity(
        positions: incoming.player.positions,
        primaryPosition: incoming.player.primaryPosition,
        slot: out.slot,
      ),
      conditionFactor: incoming.conditionFactor,
    );
    final nextLineup = List<String>.of(team.plan.lineup);
    final lineupIndex = nextLineup.indexOf(out.id);
    if (lineupIndex >= 0) {
      nextLineup[lineupIndex] = newPlayer.id;
    } else if (nextLineup.isEmpty) {
      nextLineup.addAll(team.activePlayers.map((p) => p.id));
    } else {
      nextLineup.add(newPlayer.id);
    }
    final nextDuties = Map<String, PlayerDuty>.of(team.plan.playerDuties);
    if (nextDuties.containsKey(out.id)) {
      nextDuties[newPlayer.id] = nextDuties.remove(out.id)!;
    }
    final nextInstructions = Map<String, List<PlayerInstruction>>.of(team.plan.playerInstructions);
    if (nextInstructions.containsKey(out.id)) {
      nextInstructions[newPlayer.id] = nextInstructions.remove(out.id)!;
    }
    team.plan = team.plan.copyWith(
      lineup: nextLineup,
      playerDuties: nextDuties,
      playerInstructions: nextInstructions,
    );
    // Новый игрок выходит с бровки и добегает до своей позиции, а не
    // возникает мгновенно в точке ушедшего партнёра.
    newPlayer.x = out.x.clamp(4.0, 101.0).toDouble();
    newPlayer.y = out.y <= 34.0 ? 0.9 : 67.1;
    newPlayer.tx = out.x;
    newPlayer.ty = out.y.clamp(2.0, 66.0).toDouble();
    newPlayer.vx = 0;
    newPlayer.vy = 0;
    newPlayer.intent = 'shape';
    newPlayer.energy = _startEnergy(newPlayer.id);
    out.onPitch = false;
    if (out.id == _manualPlayerId) {
      _manualPlayerExitReason = out.injured ? 'injured' : 'substituted';
      clearManualInput();
    }
    if (newPlayer.id == _manualPlayerId) {
      _manualSubbedIn = true;
      _manualPlayerExitReason = '';
    }
    // The outgoing player walks to the nearest touchline before disappearing;
    // the incoming player starts on that touchline and runs to the slot.
    out.tx = out.x.clamp(4.0, 101.0).toDouble();
    out.ty = out.y <= 34.0 ? -1.8 : 69.8;
    out.vx = 0;
    out.vy = 0;
    out.leaveUntil = _simTime + 1.8;
    _startAction(out, 'substitution', 1.6);
    team.leaving.removeWhere((p) => p.id == out.id);
    team.leaving.add(out);
    team.players.add(newPlayer);
    _startAction(newPlayer, 'substitution', 1.2);
    _emit(
      BeatEventType.substitution,
      MatchCommentaryBank.substitution(_commentaryCtx(
        playerName: out.player.shortName,
        playerInName: newPlayer.player.shortName,
        clubName: team.club.shortName,
        playerId: out.id,
        isHomeTeam: team.isHome,
        extra: forced ? 'forced' : '',
      )),
      clubId: team.club.id,
      playerId: out.id,
      playerName: out.player.shortName,
      playerInId: newPlayer.id,
      playerInName: newPlayer.player.shortName,
      important: forced,
    );
    _reportEvents.add(
      MatchEvent(
        minute: _minute,
        type: MatchEventType.substitution,
        clubId: team.club.id,
        playerId: out.id,
        playerName: out.player.shortName,
        playerInId: newPlayer.id,
        playerInName: newPlayer.player.shortName,
        text: "$_minute' ${forced ? 'Вынужденная замена' : 'Замена'}: ${out.player.shortName} → ${newPlayer.player.shortName}",
      ),
    );
    _snapshotDirty = true;
    return true;
  }

  _CBench? _bestBenchFor(_CTeam team, _CPlayer out) {
    final available = team.bench.where((b) => !b.used).toList(growable: false);
    if (available.isEmpty) return null;
    final outIsGk = out.slot == 'GK';
    final pool = outIsGk
        ? available
            .where((b) =>
                b.player.primaryPosition == 'GK' || b.player.positionGroup == 'GK')
            .toList(growable: false)
        : available
            .where((b) =>
                b.player.primaryPosition != 'GK' && b.player.positionGroup != 'GK')
            .toList(growable: false);
    if (pool.isEmpty) return null;
    pool.sort((a, b) {
      final famA = slotFamiliarity(
        positions: a.player.positions,
        primaryPosition: a.player.primaryPosition,
        slot: out.slot,
      );
      final famB = slotFamiliarity(
        positions: b.player.positions,
        primaryPosition: b.player.primaryPosition,
        slot: out.slot,
      );
      final byFam = famB.compareTo(famA);
      if (byFam != 0) return byFam;
      return b.player.overall.compareTo(a.player.overall);
    });
    return pool.first;
  }

  void _forceSubstitute(_CTeam team, _CPlayer out) {
    final incoming = _bestBenchFor(team, out);
    if (incoming == null) return;
    _makeSubstitution(team, out, incoming, forced: true);
  }

  void _maybeInjury(_CTeam team, int minute) {
    if (minute <= 0 || minute > 120) return;
    final active = team.activePlayers;
    if (active.length < 7) return;
    final hasProne = active.any((p) => PlayerTraits.has(p.player, PlayerTrait.injuryProne));
    final intensity = 1.0 +
        (team.plan.pressing - 1) * 0.14 +
        (team.plan.tempo - 1) * 0.10;
    // Базовая вероятность ~0.15 на команду за матч (как в фоновом движке),
    // растёт от интенсивности и «травматичности» состава.
    final chance = (0.0017 * intensity * (hasProne ? 1.35 : 1.0)).clamp(0.0004, 0.006);
    if (_rng.nextDouble() >= chance) return;
    final victim = active[_rng.nextInt(active.length)];
    _injurePlayer(team, victim);
  }

  void _injurePlayer(_CTeam team, _CPlayer victim) {
    if (!victim.active) return;
    victim.injured = true;
    if (victim.id == _manualPlayerId) {
      _manualPlayerExitReason = 'injured';
      clearManualInput();
    }
    team.injuries++;
    final prone = PlayerTraits.has(victim.player, PlayerTrait.injuryProne);
    var weeks = 1 + _rng.nextInt(4);
    if (prone) weeks = (weeks + 1).clamp(1, 6);
    _emit(
      BeatEventType.injury,
      MatchCommentaryBank.injury(_commentaryCtx(
        playerName: victim.player.shortName,
        clubName: team.club.shortName,
        playerId: victim.id,
        isHomeTeam: team.isHome,
        weeks: weeks,
      )),
      clubId: team.club.id,
      playerId: victim.id,
      playerName: victim.player.shortName,
      important: true,
    );
    _reportEvents.add(
      MatchEvent(
        minute: _minute,
        type: MatchEventType.injury,
        clubId: team.club.id,
        playerId: victim.id,
        playerName: victim.player.shortName,
        weeks: weeks,
        text: "$_minute' Травма: ${victim.player.shortName} (${team.club.name}) — $weeks нед.",
      ),
    );
    // Травмированный игрок не может продолжать матч: и ИИ, и штаб
    // пользовательской команды сразу делают вынужденную замену (вратаря —
    // только на запасного вратаря). Если замен не осталось, игрок остаётся
    // на поле неактивным, а матч ставится на паузу для ручного решения.
    _forceSubstitute(team, victim);
    if (_ownerId == victim.id) {
      _ownerId = null;
      _ownerTeam = null;
    }
    _snapshotDirty = true;
  }

  /// Принудительная травма для сценарных тестов (замена/пауза при травме).
  void debugInjurePlayer(String playerId) {
    for (final team in [_home, _away]) {
      for (final p in team.players) {
        if (p.id == playerId && p.active) {
          _injurePlayer(team, p);
          return;
        }
      }
    }
  }

  void _sendOff(_CPlayer p, _CTeam team, {required bool secondYellow}) {
    if (p.sentOff) return;
    p.sentOff = true;
    if (p.id == _manualPlayerId) {
      _manualPlayerExitReason = 'red';
      clearManualInput();
    }
    team.red++;
    _emit(
      BeatEventType.redCard,
      MatchCommentaryBank.redCard(_commentaryCtx(
        playerName: p.player.shortName,
        clubName: team.club.shortName,
        playerId: p.id,
        isHomeTeam: team.isHome,
        extra: secondYellow ? 'second' : '',
      )),
      clubId: team.club.id,
      playerId: p.id,
      playerName: p.player.shortName,
      important: true,
    );
    _reportEvents.add(
      MatchEvent(
        minute: _minute,
        type: MatchEventType.redCard,
        clubId: team.club.id,
        playerId: p.id,
        playerName: p.player.shortName,
        text: "$_minute' ${secondYellow ? 'Вторая жёлтая' : 'Красная карточка'}: ${p.player.shortName} (${team.club.name})",
      ),
    );
    if (_ownerId == p.id) {
      _ownerId = null;
      _ownerTeam = null;
    }
    // Если удалён вратарь — пытаемся выпустить запасного голкипера.
    if (p.slot == 'GK') {
      _forceSubstitute(team, p);
    }
    _snapshotDirty = true;
  }

  void _maybeAiSubstitute(_CTeam team, int minute) {
    if (minute < 55 || team.subsMade >= 5) return;
    if (minute - team.lastAiSubMinute < 5) return;
    final candidates = team.activePlayers
        .where((p) => p.slot != 'GK')
        .toList(growable: false);
    if (candidates.isEmpty) return;
    candidates.sort((a, b) => a.energy.compareTo(b.energy));
    final tired = candidates.first;
    final scoreDiff = team.goals - _opponentOf(team).goals;
    final threshold = scoreDiff < 0 ? 72.0 : (scoreDiff > 0 ? 55.0 : 62.0);
    if (tired.energy > threshold) return;
    final incoming = _bestBenchFor(team, tired);
    if (incoming == null) return;
    if (_makeSubstitution(team, tired, incoming)) {
      team.lastAiSubMinute = minute;
    }
  }

  void _maybeAdaptOpponent(_CTeam team, int minute) {
    if (minute < 55 || minute - team.lastAiAdaptMinute < 10) return;
    final opp = _opponentOf(team);
    final diff = team.goals - opp.goals;
    var nextPlan = team.plan;
    final changes = <String>[];
    if (diff < 0 && minute >= 60 && team.plan.mentality != 'attacking') {
      nextPlan = nextPlan.copyWith(mentality: 'attacking', pressing: 2, tempo: 2);
      changes.add('ментальность: атакующая');
      changes.add('прессинг: высокий');
      changes.add('темп: высокий');
    } else if (diff > 0 && minute >= 65 &&
        team.plan.mentality != 'defensive' &&
        team.plan.mentality != 'cautious') {
      nextPlan = nextPlan.copyWith(
        mentality: 'cautious',
        pressing: math.max(0, team.plan.pressing - 1),
        tempo: math.max(0, team.plan.tempo - 1),
      );
      changes.add('ментальность: осторожная');
      changes.add('прессинг: ниже');
      changes.add('темп: ниже');
    } else if (diff == 0 && minute >= 72 && team.plan.mentality != 'positive' && team.plan.mentality != 'attacking') {
      nextPlan = nextPlan.copyWith(mentality: 'positive', tempo: 2);
      changes.add('ментальность: позитивная');
      changes.add('темп: высокий');
    }
    if (changes.isEmpty) return;
    team.lastAiAdaptMinute = minute;
    team.plan = nextPlan;
    _retargetFormation(team);
    _emit(
      BeatEventType.tactical,
      'Соперник перестроился (${team.club.shortName}): ${changes.join('; ')}.',
      clubId: team.club.id,
      important: true,
    );
    _changes.add(
      MatchChangeRecord(
        minute: minute,
        clubId: team.club.id,
        changes: List.unmodifiable(changes),
        substitutions: const [],
        note: 'ai_adaptation',
      ),
    );
    _snapshotDirty = true;
  }

  void _maybeCoachPlayerSub(int minute) {
    final pid = _careerPlayerId;
    if (pid == null) return;
    final team = _userTeam;
    if (team.subsMade >= 5) return;
    final benchIdx = team.bench.indexWhere((b) => !b.used && b.player.id == pid);
    if (benchIdx >= 0 && minute >= (_manualCoachSubMinute ?? 62)) {
      final incoming = team.bench[benchIdx];
      final candidates = team.activePlayers
          .where((p) => p.slot != 'GK' && !p.sentOff && !p.injured)
          .toList(growable: false);
      if (candidates.isEmpty) return;
      candidates.sort((a, b) => a.energy.compareTo(b.energy));
      if (_makeSubstitution(team, candidates.first, incoming)) {
        _manualSubbedIn = true;
        _snapshotDirty = true;
      }
      return;
    }
    _CPlayer? onPitch;
    for (final p in team.players) {
      if (p.id == pid && p.active) {
        onPitch = p;
        break;
      }
    }
    if (onPitch == null || minute < 72 || onPitch.slot == 'GK') return;
    final threshold = _manualSubbedIn ? 38.0 : 50.0;
    if (onPitch.energy > threshold) return;
    final incoming = _bestBenchFor(team, onPitch);
    if (incoming == null || incoming.player.id == pid) return;
    if (_makeSubstitution(team, onPitch, incoming)) {
      team.lastAiSubMinute = minute;
    }
  }

  /// Заранее запланированные тренером замены на ближайший матч. Помощник
  /// выполняет их автоматически в нужную минуту: если указанный игрок уже
  /// недоступен, подбирает замену на ту же позицию (самого уставшего).
  void _maybePlannedUserSubstitute(int minute) {
    if (_plannedUserSubs.isEmpty) return;
    final team = _userTeam;
    for (var i = 0; i < _plannedUserSubs.length; i++) {
      if (_executedPlannedSubs.contains(i)) continue;
      final planned = _plannedUserSubs[i];
      if (planned.minute > minute) continue;
      if (team.subsMade >= 5) return;
      final incoming = team.bench
          .where((b) => !b.used && b.player.id == planned.inPlayerId)
          .firstOrNull;
      if (incoming == null) {
        _executedPlannedSubs.add(i);
        continue;
      }
      var out = team.players
          .where(
            (p) =>
                p.id == planned.outPlayerId &&
                p.onPitch &&
                !p.sentOff &&
                !p.injured,
          )
          .firstOrNull;
      if (out == null) {
        // Указанный игрок уже покинул поле (травма/замена/удаление):
        // помощник ищет на поле игрока той же позиции, начиная с самого
        // уставшего, чтобы замена не потерялась.
        final plannedOut = team.players
            .where((p) => p.id == planned.outPlayerId)
            .firstOrNull;
        final incomingIsGk = incoming.player.primaryPosition == 'GK' ||
            incoming.player.positionGroup == 'GK';
        final candidates = team.activePlayers
            .where(
              (p) =>
                  !p.sentOff &&
                  !p.injured &&
                  (incomingIsGk ? p.slot == 'GK' : p.slot != 'GK'),
            )
            .toList();
        if (plannedOut != null) {
          final sameSlot = candidates
              .where((p) => p.slot == plannedOut.slot)
              .toList();
          if (sameSlot.isNotEmpty) {
            sameSlot.sort((a, b) => a.energy.compareTo(b.energy));
            out = sameSlot.first;
          }
        }
        if (out == null && candidates.isNotEmpty) {
          candidates.sort((a, b) => a.energy.compareTo(b.energy));
          out = candidates.first;
        }
      }
      if (out == null || !_makeSubstitution(team, out, incoming)) {
        _executedPlannedSubs.add(i);
        continue;
      }
      _executedPlannedSubs.add(i);
      _changes.add(
        MatchChangeRecord(
          minute: minute,
          clubId: team.club.id,
          changes: const [],
          substitutions: [
            MatchSubstitution(
              outPlayerId: out.id,
              inPlayerId: incoming.player.id,
            ),
          ],
          note: 'planned_sub',
        ),
      );
      _snapshotDirty = true;
    }
  }

  void _processMinute(int minute) {
    _maybeInjury(_home, minute);
    _maybeInjury(_away, minute);
    final opp = _oppTeam;
    _maybeAdaptOpponent(opp, minute);
    _maybeAiSubstitute(opp, minute);
    if (_careerPlayerId != null) {
      _maybeCoachPlayerSub(minute);
    } else {
      _maybePlannedUserSubstitute(minute);
    }
  }

  // ---------------------------------------------------------------------------
  // Шаг непрерывной симуляции
  // ---------------------------------------------------------------------------

  /// Presentation-only helper: remember a short visual action on a player so
  /// renderers can animate it without guessing from intents or event feeds.
  void _startAction(
    _CPlayer? p,
    String kind,
    double duration, {
    String? targetId,
    double windup = 0.0,
  }) {
    if (p == null) return;
    p.action = kind;
    p.actionStart = _simTime;
    p.actionContact = _simTime + windup.clamp(0.0, duration).toDouble();
    p.actionEnd = _simTime + duration;
    p.actionTargetId = targetId;
  }

  /// Launches a deterministic physical ball flight. With [windup] > 0 the
  /// kicker keeps the ball until the contact moment, and the flight starts at
  /// [releaseTime] (exactly when the action reaches contact).
  _CFlight _launchBall({
    required _CTeam team,
    required BallKickSpec spec,
    required String kind,
    required String outcome,
    _CPlayer? kicker,
    _CPlayer? receiver,
    _CPlayer? defender,
    bool isLong = false,
    bool offside = false,
    String woodwork = '',
    double windup = 0.0,
    String? action,
    double actionDuration = 0.45,
    String? actionTargetId,
  }) {
    final result = BallPhysicsSolver.solveKick(spec);
    final releaseTime = _simTime + windup;
    final flight = _CFlight(
      initial: result.initial,
      finalState: result.finalState,
      style: spec.style,
      releaseTime: releaseTime,
      endTime: releaseTime + result.duration,
      kind: kind,
      startX: result.initial.x,
      startY: result.initial.y,
      endX: result.finalState.x,
      endY: result.finalState.y,
      team: team,
      receiver: receiver,
      passer: kicker,
      shooter: kicker,
      outcome: outcome,
      defender: defender,
      isLong: isLong,
      offside: offside,
      spin: spec.spin,
      woodwork: woodwork,
    );
    _flight = flight;
    // Прерывание по событию: ближайшие игроки переоценивают ситуацию с
    // задержкой реакции (0.06–0.28 с в зависимости от предчувствия).
    for (final side in [_home, _away]) {
      for (final p in side.activePlayers) {
        if (kicker != null && p.id == kicker.id) continue;
        if (receiver != null && p.id == receiver.id) continue;
        if (_manualEnabled && p.id == _manualPlayerId) continue;
        final d = _dist(p.x, p.y, spec.targetX, spec.targetY);
        if (d > 32.0) continue;
        p.decisionTimer = PerceptionSystem.reactionDelay(
          anticipation: p.attr('anticipation'),
          energy: p.energy,
          distance: d,
        );
      }
    }
    if (kicker != null) {
      if (action != null) {
        _startAction(
          kicker,
          action,
          actionDuration,
          targetId: actionTargetId,
          windup: windup,
        );
      }
      // Keep possession/ball at the kicker's foot until release.
      _ownerId = windup > 1e-9 ? kicker.id : null;
      _ownerTeam = team;
    }
    _lastTouchTeam = team;
    _snapshotDirty = true;
    return flight;
  }

  void _startReceptionAction(_CPlayer p, double height, {bool keeper = false}) {
    if (keeper && height > 0.7) {
      _startAction(p, 'catch', 0.52, windup: 0.05);
    } else if (height <= 0.35) {
      _startAction(p, 'firstTouch', 0.22, windup: 0.03);
    } else if (height <= 1.6) {
      _startAction(p, 'chestControl', 0.28, windup: 0.04);
    } else {
      _startAction(p, 'jumpHeader', 0.46, windup: 0.10);
    }
  }

  void _step(double dt) {
    // Keep the previous snapshot only when a renderer asked for interpolation
    // (live 3D view); pure simulation runs pay no allocation cost.
    if (_renderHistoryEnabled) {
      _prevRenderFrame = renderFrame();
    }
    _simTime += dt;
    if (_ownerId != null ||
        _flight != null ||
        _pendingPenalty != null ||
        _pendingSetPiece != null ||
        _goalCelebrationRemaining > 0) {
      _looseVx = 0;
      _looseVy = 0;
      _looseZ = 0;
      _looseVz = 0;
    }
    _snapshotTimer += dt;
    if (_snapshotTimer >= 0.5) {
      _snapshotTimer = 0;
      _snapshotDirty = true;
    }
    if (_pendingPenalty != null) {
      _stepPenaltySequence(dt);
      _captureReplayIfDue();
      return;
    }
    if (_shootout != null) {
      _stepShootout(dt);
      _captureReplayIfDue();
      return;
    }
    // Coach orders are applied even while players are still setting up for a
    // restart, so the user's instruction is never delayed by choreography.
    if (_pendingOrders.isNotEmpty) _applyOrders();
    if (_pendingSetPiece != null) {
      _stepSetPiece(dt);
      _captureReplayIfDue();
      return;
    }

    if (_phase == MatchPhase.firstHalf && _simTime >= _firstHalfEndSim) {
      _phase = MatchPhase.halfTime;
      _emit(
        BeatEventType.halftime,
        MatchCommentaryBank.halftime(_commentaryCtx(minute: 45)),
        important: true,
      );
      _reportEvents.add(
        MatchEvent(
          minute: 45,
          type: MatchEventType.halftime,
          text: "45' Перерыв",
        ),
      );
      final halfCtx = _buildAssistantContext().copyWith(minute: 45);
      final summary = assistant.buildHalfTimeSummary(
        halfCtx,
        expectation: expectation,
      );
      _halfTimeSummary = summary;
      assistant.addHalfTimeMessage(halfCtx, summary);
      _lastAssistantMinute = 45;
      _captureReplayIfDue(force: true);
      _snapshotDirty = true;
      return;
    }
    if (_phase == MatchPhase.secondHalf &&
        _simTime >= (_extraTime ? _extraTimeEndSim : _totalSimEnd)) {
      if (!_extraTime && _shouldEnterExtraTime()) {
        _enterExtraTime();
        return;
      }
      if (_extraTime && _isKnockoutFixture() && _tiedOnAggregate()) {
        _runShootout();
        return;
      }
      _finishMatch(_extraTime ? 120 : 90);
      return;
    }

    // Раз в игровую минуту: травмы, ИИ-замены/адаптация и наблюдение помощника.
    final assistantMinute = _assistantMinute;
    if (assistantMinute != _lastAssistantMinute) {
      _lastAssistantMinute = assistantMinute;
      _processMinute(assistantMinute);
      assistant.observe(_buildAssistantContext());
    }

    _drainEnergy(dt);
    _processManualInput(dt);

    if (_goalCelebrationRemaining > 0) {
      _stepGoalCelebration(dt);
      return;
    }

    // Полёт мяча.
    if (_flight != null) {
      _updateFlight();
    }
    if (_goalCelebrationRemaining > 0 ||
        _pendingSetPiece != null ||
        _pendingPenalty != null) {
      _captureReplayIfDue();
      return;
    }

    // Автомат правил: преимущество/отложенный штрафной.
    if (_rules.advantagePending) {
      final ruleEvent = _rules.tick(
        simTime: _simTime,
        fouledTeamHasBall: _fouledTeamHasBallNow(),
      );
      if (ruleEvent == RuleEvent.advantageLostAwardFreeKick &&
          _advantageTeam != null) {
        final card = _pendingAdvantageCard;
        _pendingAdvantageCard = null;
        final fouledTeam = _advantageTeam!;
        final spotX = _advantageSpotX;
        final spotY = _advantageSpotY;
        _advantageTeam = null;
            card?.call();
        _lastPossessionTeam = null;
        _rules.reset();
        _emit(
          BeatEventType.info,
          'Преимущество не реализовано — штрафной в пользу ${fouledTeam.club.shortName}.',
          clubId: fouledTeam.club.id,
        );
        _awardFreeKick(fouledTeam, spotX, spotY);
        _captureReplayIfDue();
        return;
      } else if (ruleEvent == RuleEvent.advantagePlayed) {
        final card = _pendingAdvantageCard;
        _pendingAdvantageCard = null;
        _advantageTeam = null;
            card?.call();
      }
    }

    // Решения игроков.
    for (final team in [_home, _away]) {
      for (final p in team.activePlayers) {
        p.tackleCooldown = math.max(0, p.tackleCooldown - dt);
        _updatePlayerPerception(p, team, dt);
        final manual = _manualEnabled && p.id == _manualPlayerId;
        if (!manual) {
          p.decisionTimer -= dt;
          if (p.decisionTimer > 0) continue;
          p.decisionTimer =
              0.11 +
              (1.0 - p.attr('anticipation').clamp(0.4, 1.0)) * 0.42 +
              _stableNoise(p.id, _simTime) * 0.12;
        }
        _decide(p, team, team == _home ? _away : _home);
        if (_pendingPenalty != null || _pendingSetPiece != null) break;
      }
      if (_goalCelebrationRemaining > 0 ||
          _pendingPenalty != null ||
          _pendingSetPiece != null) {
        break;
      }
    }
    if (_goalCelebrationRemaining > 0 ||
        _pendingPenalty != null ||
        _pendingSetPiece != null) {
      _captureReplayIfDue();
      return;
    }

    // Движение.
    for (final team in [_home, _away]) {
      for (final p in team.activePlayers) {
        _movePlayer(p, dt);
      }
    }
    _advanceLeavingPlayers(dt);

    // Мяч у владельца (следует за взглядом/стопой и плавно догоняет игрока).
    if (_ownerId != null) {
      final p = _findPlayer(_ownerId!);
      if (p != null && p.active) {
        _ownerTeam = p.team;
        _lastTouchTeam = p.team;
        final spot = _ownerBallSpot(p);
        final dx = spot.x - _ballX;
        final dy = spot.y - _ballY;
        final dist = math.sqrt(dx * dx + dy * dy);
        final speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
        final maxStep = (math.max(12.0, speed + 6.0) * dt)
            .clamp(0.0, 0.9)
            .toDouble();
        if (dist <= maxStep || dist < 1e-6) {
          _ballX = spot.x;
          _ballY = spot.y;
        } else {
          _ballX += dx / dist * maxStep;
          _ballY += dy / dist * maxStep;
        }
      } else {
        _ownerId = null;
        _ownerTeam = null;
      }
    } else if (_flight == null) {
      _advanceLooseBall(dt);
      if (_pendingSetPiece == null) _tryLooseBallPickup();
    }

    // Владение: время фактического контроля мяча игроком (пас в полёте и
    // вынос не считаются владением до приёма мяча).
    if (_ownerId != null && _ownerTeam != null) {
      if (_lastPossessionTeam != _ownerTeam) {
        _ownerTeam!.possessions++;
        _lastPossessionTeam = _ownerTeam;
        _lastEntryTeam = null;
      }
      _updateTeamPhases(dt);
      _ownerTeam!.possessionSeconds += dt * 60 / secondsPerMatchMinute;
      // Вход в финальную треть считается и после дриблинга, и после паса:
      // при выходе мяча из зоны или смене владения флаг сбрасывается.
      final ownerOwnX = _ownX(_ownerTeam!, _ballX);
      if (ownerOwnX >= 70) {
        if (_lastEntryTeam != _ownerTeam) {
          _lastEntryTeam = _ownerTeam;
          final channel = channelForY(_ballY / 68.0);
          _ownerTeam!.entries.update(channel, (v) => v + 1, ifAbsent: () => 1);
        }
      } else if (_lastEntryTeam == _ownerTeam) {
        _lastEntryTeam = null;
      }
    } else if (_flight == null) {
      _lastPossessionTeam = null;
      _lastEntryTeam = null;
      _updateTeamPhases(dt);
    }

    _captureReplayIfDue();
  }

  bool _fouledTeamHasBallNow() {
    final t = _advantageTeam;
    if (t == null) return false;
    if (_ownerTeam == t && _ownerId != null) return true;
    final f = _flight;
    if (f != null && _simTime >= f.releaseTime && f.team == t) {
      if (f.kind == 'shot') return true;
      if (f.kind == 'pass' && f.outcome == 'receive') return true;
    }
    return false;
  }

  void _updatePlayerPerception(_CPlayer p, _CTeam team, double dt) {
    p.perceptionTimer -= dt;
    if (p.perceptionTimer > 0) return;
    p.perceptionTimer = PerceptionSystem.refreshInterval(
      anticipation: p.attr('anticipation'),
      energy: p.energy,
    );
    double ballVx = 0;
    double ballVy = 0;
    if (_flight != null && _simTime >= _flight!.releaseTime) {
      ballVx = _flight!.current.vx;
      ballVy = _flight!.current.vy;
    } else if (_ownerId != null) {
      final owner = _findPlayer(_ownerId!);
      if (owner != null) {
        ballVx = owner.vx;
        ballVy = owner.vy;
      }
    } else {
      ballVx = _looseVx;
      ballVy = _looseVy;
    }
    final previous = PerceptionSnapshot(
      playerId: p.id,
      ballX: p.seenBallX,
      ballY: p.seenBallY,
      ballVx: p.seenBallVx,
      ballVy: p.seenBallVy,
      updatedAt: p.perceptionUpdatedAt,
      visible: p.seesBall,
    );
    final forceVisible =
        p.slot == 'GK' || (_ownerId != null && _ownerId == p.id);
    final snap = PerceptionSystem.updateBallSnapshot(
      previous: previous,
      observerX: p.x,
      observerY: p.y,
      facing: _playerFacing(team, p),
      ballX: _ballX,
      ballY: _ballY,
      ballVx: ballVx,
      ballVy: ballVy,
      simTime: _simTime,
      forceVisible: forceVisible,
    );
    p.seenBallX = snap.ballX;
    p.seenBallY = snap.ballY;
    p.seenBallVx = snap.ballVx;
    p.seenBallVy = snap.ballVy;
    p.perceptionUpdatedAt = snap.updatedAt;
    // Память о мяче живёт не дольше 1.5 с: потом игрок «теряет» мяч из виду
    // и вынужден пересканировать пространство.
    p.seesBall = snap.visible ||
        (snap.updatedAt >= 0 && _simTime - snap.updatedAt < 1.5);
    // Снимок других игроков: своих видим шире (в пределах дальней
    // дистанции, вне конуса — с большей ошибкой), соперников — только в
    // конусе/вблизи; невидимые остаются в памяти до устаревания.
    final facing = _playerFacing(team, p);
    final vision = p.attr('vision');
    final anticipation = p.attr('anticipation');
    for (final side in [_home, _away]) {
      for (final q in side.activePlayers) {
        if (q.id == p.id) continue;
        final dx = q.x - p.x;
        final dy = q.y - p.y;
        final dist = math.sqrt(dx * dx + dy * dy);
        final inCone = PerceptionSystem.canSee(
          observerX: p.x,
          observerY: p.y,
          facing: facing,
          targetX: q.x,
          targetY: q.y,
        );
        final sameTeam = q.team == team;
        if (sameTeam) {
          if (dist > MatchBalance.visionFarRadius * 1.15) continue;
        } else if (!inCone && dist > MatchBalance.visionNearRadius) {
          continue;
        }
        final noisy = PerceptionSystem.noisyPosition(
          observerId: p.id,
          targetId: q.id,
          trueX: q.x,
          trueY: q.y,
          distance: dist,
          vision: vision,
          anticipation: anticipation,
          inCone: inCone || (sameTeam && dist <= MatchBalance.visionNearRadius),
          simTime: _simTime,
          errorScale: MatchBalance.perceptionErrorScale,
        );
        p.perceivedPlayers[q.id] = PerceivedPlayer(
          id: q.id,
          x: noisy.x,
          y: noisy.y,
          vx: q.vx,
          vy: q.vy,
          observedAt: _simTime,
          accuracy: noisy.accuracy,
        );
      }
    }
  }

  void _invalidatePerception() {
    for (final team in [_home, _away]) {
      for (final p in team.players) {
        p.perceivedPlayers.clear();
        p.perceptionTimer = 0;
        p.perceptionUpdatedAt = -99;
        p.seesBall = true;
      }
    }
  }

  void _updateTeamPhases([double dt = 0.0]) {
    final ballInPlay =
        _phase == MatchPhase.firstHalf || _phase == MatchPhase.secondHalf;
    for (final team in [_home, _away]) {
      final ownBallX = _ownX(team, _ballX);
      final desired = TeamTactics.desiredPhase(
        hasBall: _ownerTeam == team,
        ballInPlay: ballInPlay,
        ownBallX: ownBallX,
        pressing: team.plan.pressing,
      );
      final next = TeamTactics.nextPhase(
        current: team.phase,
        timeInPhase: team.phaseSince,
        desired: desired,
      );
      if (next != team.phase) {
        team.phase = next;
        team.phaseSince = 0;
      } else {
        team.phaseSince += dt;
      }
    }
  }

  _CPlayer? _findPlayer(String id) {
    for (final team in [_home, _away]) {
      for (final p in team.players) {
        if (p.id == id && p.active) return p;
      }
    }
    return null;
  }

  List<_CPlayer> _allActive() => [
    ..._home.activePlayers,
    ..._away.activePlayers,
  ];

  double _dist(double x1, double y1, double x2, double y2) {
    final dx = x1 - x2;
    final dy = y1 - y2;
    return math.sqrt(dx * dx + dy * dy);
  }

  double _stableNoise(String id, double salt) {
    final h = stableHash('$id:${(salt * 100).round()}:${state.careerSeed}');
    return (h & 0x7fffffff) / 0x7fffffff;
  }

  double _pointSegmentDistance(
    double px,
    double py,
    double ax,
    double ay,
    double bx,
    double by,
  ) {
    final abx = bx - ax;
    final aby = by - ay;
    final len2 = abx * abx + aby * aby;
    if (len2 < 1e-9) return _dist(px, py, ax, ay);
    final t = (((px - ax) * abx + (py - ay) * aby) / len2).clamp(0.0, 1.0);
    return _dist(px, py, ax + abx * t, ay + aby * t);
  }

  void _movePlayer(_CPlayer p, double dt) {
    final ownGoalX = p.team.ownGoalX;
    if (p.slot == 'GK') {
      if (ownGoalX == 0) {
        p.tx = p.tx.clamp(2.0, 16.0);
      } else {
        p.tx = p.tx.clamp(89.0, 103.0);
      }
      p.ty = p.ty.clamp(21.0, 47.0);
    } else {
      p.tx = p.tx.clamp(2.0, 103.0);
      p.ty = p.ty.clamp(2.0, 66.0);
    }
    var tx = p.tx;
    var ty = p.ty;
    // Inertia after a sliding tackle: the player coasts in the slide direction
    // and cannot instantly steer or stop.
    if (p.action == 'slide' && _simTime <= p.actionEnd) {
      final damp = math.max(0.0, 1.0 - dt * 1.45);
      p.vx *= damp;
      p.vy *= damp;
      p.x = (p.x + p.vx * dt * 1.35).clamp(0.8, 104.2);
      p.y = (p.y + p.vy * dt * 1.35).clamp(0.8, 67.2);
      p.dribbleTime = 0;
      return;
    }
    // Разведение партнёров: не даём двум игрокам слиться в одну точку.
    // На стандартах радиус меньше, иначе стенка (шаг ~0.92 м) не строится.
    if (p.slot != 'GK') {
      final separationRadius = _pendingSetPiece != null ? 0.65 : 3.4;
      for (final q in p.team.activePlayers) {
        if (q == p) continue;
        final ddx = tx - q.x;
        final ddy = ty - q.y;
        final d = math.sqrt(ddx * ddx + ddy * ddy);
        if (d >= separationRadius) continue;
        if (d > 0.05) {
          final push = (separationRadius - d) * 0.55;
          tx += ddx / d * push;
          ty += ddy / d * push;
        } else {
          final angle =
              _stableNoise('sep:${p.id}:${q.id}', _simTime) * math.pi * 2;
          tx += math.cos(angle) * 1.4;
          ty += math.sin(angle) * 1.4;
        }
      }
      tx = tx.clamp(2.0, 103.0);
      ty = ty.clamp(2.0, 66.0);
    }
    final dx = tx - p.x;
    final dy = ty - p.y;
    final d = math.sqrt(dx * dx + dy * dy);
    final isManual = _manualEnabled && p.id == _manualPlayerId;
    final energyFactor = 0.70 + 0.30 * (p.energy / 100.0);
    final maxSpeed =
        (p.slot == 'GK' ? 6.0 : 5.0 + p.attr('pace') * 4.2) * energyFactor;
    final windingUp =
        _simTime < p.actionContact &&
        const {
          'pass',
          'longPass',
          'cross',
          'shot',
          'clear',
          'cornerKick',
          'freeKick',
          'kickoff',
          'throwIn',
          'penaltyKick',
        }.contains(p.action);
    final chasingManualTackle =
        isManual &&
        _manualTackleHold &&
        _ownerId != null &&
        _ownerTeam != null &&
        _ownerTeam != p.team;
    final agility = p.attr('agility').clamp(0.3, 1.2).toDouble();
    final facing = _playerFacing(p.team, p);
    var movingBackward = false;
    var strafing = false;
    // AI бежит спиной/боком медленнее (защитники, следящие за мячом).
    if (!isManual && p.slot != 'GK' && d > 0.35 && !windingUp) {
      final fx = math.cos(facing);
      final fy = math.sin(facing);
      final forwardDot = (dx / d) * fx + (dy / d) * fy;
      final lateral = ((dx / d) * fy - (dy / d) * fx).abs();
      if (forwardDot < -0.25) {
        movingBackward = true;
      } else if (lateral > 0.65 && forwardDot < 0.55) {
        strafing = true;
      }
    }
    final step = stepPlayerMotion(
      currentX: p.x,
      currentY: p.y,
      vx: p.vx,
      vy: p.vy,
      facing: isManual ? p.bodyFacing : facing,
      targetX: windingUp ? p.x : tx,
      targetY: windingUp ? p.y : ty,
      dt: dt,
      params: PlayerMotionParams(
        maxSpeed: maxSpeed,
        agility: agility,
        energyFactor: energyFactor,
        manual: isManual,
        chasing: chasingManualTackle,
        intensity: _manualIntensity,
        movingBackward: movingBackward,
        strafing: strafing,
      ),
    );
    p.vx = step.vx;
    p.vy = step.vy;
    p.angularVelocity = step.angularVelocity;
    p.bodyFacing = facing + step.angularVelocity * dt;
    if (step.offBalance || step.sharpTurn) {
      p.offBalanceUntil = _simTime + MatchBalance.offBalanceDuration;
    }
    p.offBalance = _simTime < p.offBalanceUntil;
    p.x = (p.x + p.vx * dt).clamp(0.8, 104.2);
    p.y = (p.y + p.vy * dt).clamp(0.8, 67.2);
    // Soft shoulder-to-shoulder contact: opponents nudge each other apart
    // instead of occupying the same spot (mass-aware impulse).
    if (p.slot != 'GK') {
      for (final q in _opponentOf(p.team).activePlayers) {
        if (q.slot == 'GK') continue;
        final contact = resolvePlayerContact(
          ax: p.x,
          ay: p.y,
          bx: q.x,
          by: q.y,
          strengthA: p.attr('strength'),
          strengthB: q.attr('strength'),
        );
        if (contact.ax == 0 &&
            contact.ay == 0 &&
            contact.bx == 0 &&
            contact.by == 0) {
          continue;
        }
        p.x = (p.x + contact.ax).clamp(0.8, 104.2);
        p.y = (p.y + contact.ay).clamp(0.8, 67.2);
        q.x = (q.x + contact.bx).clamp(0.8, 104.2);
        q.y = (q.y + contact.by).clamp(0.8, 67.2);
        // Столкновение на высокой скорости слегка выбивает из равновесия.
        final rel = math.sqrt(
          (p.vx - q.vx) * (p.vx - q.vx) + (p.vy - q.vy) * (p.vy - q.vy),
        );
        if (rel > 5.5) {
          p.offBalanceUntil = _simTime + 0.18;
          p.offBalance = true;
        }
      }
    }
    if (p.team == _ownerTeam && _ownerId == p.id) {
      p.dribbleTime += dt;
    } else {
      p.dribbleTime = 0;
    }
  }

  // ---------------------------------------------------------------------------
  // Решения игроков
  // ---------------------------------------------------------------------------

  void _decide(_CPlayer p, _CTeam team, _CTeam opp) {
    final pending = _flight;
    if (pending != null &&
        _simTime < pending.releaseTime &&
        (p.id == pending.passer?.id || p.id == pending.shooter?.id)) {
      // The kicker is still in the windup animation; the ball leaves at contact.
      return;
    }
    final owner = _ownerId == null ? null : _findPlayer(_ownerId!);

    if (_manualEnabled && p.id == _manualPlayerId) {
      _manualMove(p, team, opp, owner);
      return;
    }

    if (owner == null) {
      if (_flight != null) {
        _decideDuringFlight(p, team, opp);
      } else {
        _decideLooseBall(p, team, opp);
      }
      return;
    }

    if (p.id == owner.id) {
      _decideCarrier(p, team, opp);
      return;
    }

    if (p.team == owner.team) {
      _offBallAttack(p, team, owner.x, owner.y, carrier: owner);
    } else {
      _decideDefender(p, team, opp, owner);
    }
  }

  void _decideDuringFlight(_CPlayer p, _CTeam team, _CTeam opp) {
    final f = _flight!;
    if (p.slot == 'GK' && f.receiver != p) {
      final defending = f.team != null && f.team != team;
      final intoBox =
          defending &&
          f.kind == 'pass' &&
          f.outcome == 'receive' &&
          (f.isLong || _dist(f.startX, f.startY, f.endX, f.endY) > 25.0) &&
          _dist(f.endX, f.endY, team.ownGoalX, 34.0) <= 16.5 &&
          (f.endY - 34.0).abs() <= 20.0;
      if (intoBox) {
        // Вратарь читает траекторию: выходит на точку приземления, если
        // успевает добраться за оставшееся время полёта.
        final timeLeft = math.max(0.0, f.endTime - _simTime);
        final distToClaim = _dist(p.x, p.y, f.endX, f.endY);
        final canReach = distToClaim <= MatchBalance.gkClaimRadius +
            timeLeft * (4.8 + p.attr('pace') * 1.2);
        if (canReach && f.finalState.z <= MatchBalance.gkClaimHeight) {
          p.tx = f.endX.clamp(5.0, 100.0).toDouble();
          p.ty = f.endY.clamp(18.0, 50.0).toDouble();
          p.intent = 'claimBall';
        } else {
          _positionGoalkeeper(p, team);
        }
      } else {
        _positionGoalkeeper(p, team);
      }
      return;
    }
    if (f.receiver == p) {
      p.tx = f.endX;
      p.ty = f.endY;
      p.intent = p.team == f.team ? 'receive' : 'intercept';
      if (p.action.isEmpty && p.team == f.team) {
        final d = _dist(p.x, p.y, f.endX, f.endY);
        if (d > 3.5) _startAction(p, 'call', 0.38);
      }
      return;
    }
    if (f.kind == 'pass') {
      if (p.team == f.team) {
        final intoFinalThird = _ownX(team, f.endX) > 75.0;
        _offBallAttack(
          p,
          team,
          f.endX,
          f.endY,
          crashBox: f.isLong && intoFinalThird,
        );
      } else {
        // На перехват шагает только один ближайший защитник, который реально
        // видит мяч/находится рядом; остальные держат строй.
        final closest = _closestPlayerTo(team, f.endX, f.endY);
        final nearBall = _dist(p.x, p.y, f.endX, f.endY) < 7.0;
        if (closest == p && (p.seesBall || nearBall)) {
          p.tx = f.endX;
          p.ty = f.endY;
          p.intent = 'pressBall';
        } else {
          // Навес/прострел в штрафную: защитники держат подопечных goal-side,
          // а не просто возвращаются в линию.
          final crossesIntoBox = f.isLong &&
              f.outcome == 'receive' &&
              _ownX(team, f.endX) <= 16.5 &&
              (f.endY - 34.0).abs() <= 20.0;
          _CPlayer? mark;
          if (crossesIntoBox && team.plan.pressing >= 2) {
            var markDist = 6.0;
            for (final a in f.team!.activePlayers) {
              if (a.slot == 'GK') continue;
              if (_ownX(team, a.x) > 18.0) continue;
              final d = _dist(p.x, p.y, a.x, a.y);
              if (d < markDist) {
                markDist = d;
                mark = a;
              }
            }
          }
          if (mark != null) {
            final mp = TeamTactics.markPoint(
              targetX: mark.x,
              targetY: mark.y,
              ownGoalX: team.ownGoalX,
              distance: 1.2,
            );
            p.tx = mp.x.clamp(2.0, 103.0);
            p.ty = mp.y.clamp(2.0, 66.0);
            p.intent = 'setPieceMark';
          } else {
            _defensiveShape(p, team, opp);
          }
        }
      }
      return;
    }
    if (f.kind == 'shot') {
      if (p.team == f.team) {
        _offBallAttack(p, team, f.endX, f.endY, crashBox: true);
      } else {
        _defensiveShape(p, team, opp);
      }
      return;
    }
    // Вынос/отскок: на подбор идёт один ближайший, остальные сохраняют позиции.
    if (p.team == f.team) {
      final closest = _closestPlayerTo(team, _ballX, _ballY);
      if (closest == p) {
        p.tx = _ballX;
        p.ty = _ballY;
        p.intent = 'pressBall';
      } else {
        _offBallAttack(p, team, _ballX, _ballY);
      }
    } else {
      _defensiveShape(p, team, opp);
    }
  }

  void _decideLooseBall(_CPlayer p, _CTeam team, _CTeam opp) {
    if (p.slot == 'GK') {
      final ballInOwnBox =
          (_ownX(team, _ballX) < 16.5) &&
          (_ownY(team, _ballY) - 34.0).abs() < 20.0;
      if (ballInOwnBox && _dist(p.x, p.y, _ballX, _ballY) < 10.0) {
        p.tx = _ballX;
        p.ty = _ballY;
        p.intent = 'claimBall';
      } else {
        _positionGoalkeeper(p, team);
      }
      return;
    }
    final closest = _closestPlayerTo(team, _ballX, _ballY);
    if (closest == p) {
      p.tx = _ballX;
      p.ty = _ballY;
      p.intent = 'pressBall';
    } else {
      _defensiveShape(p, team, opp);
    }
  }

  void _defensiveShape(
    _CPlayer p,
    _CTeam team,
    _CTeam opp, {
    _CPlayer? carrier,
  }) {
    if (p.slot == 'GK') {
      _positionGoalkeeper(p, team);
      return;
    }
    final targets = _formationDisplay(team, inPossession: false);
    final base = targets[p.id];
    var tx = base?.x ?? p.x;
    var ty = base?.y ?? p.y;
    // Персональная опека: держим конкретного соперника со стороны своих ворот.
    final manMarkInstr = _instrOf(p, IndividualInstruction.manMark);
    if (manMarkInstr?.targetPlayerId != null) {
      _CPlayer? target;
      for (final op in opp.activePlayers) {
        if (op.id == manMarkInstr!.targetPlayerId) {
          target = op;
          break;
        }
      }
      if (target != null) {
        final goalX = team.ownGoalX;
        final gx = target.x - goalX;
        final gy = target.y - 34.0;
        final len = math.max(0.001, math.sqrt(gx * gx + gy * gy));
        final markX = target.x - gx / len * 1.5;
        final markY = target.y - gy / len * 1.5;
        p.tx = (tx * 0.25 + markX * 0.75).clamp(3.0, 102.0);
        p.ty = (ty * 0.25 + markY * 0.75).clamp(3.0, 65.0);
        p.intent = 'manMark';
        return;
      }
    }
    // Опека ближайшего соперника в своей зоне, со стороны своих ворот.
    _CPlayer? mark;
    var markDist = _hasInstr(p, IndividualInstruction.pressAggressive) ? 11.0 : 8.0;
    for (final op in opp.activePlayers) {
      if (op.slot == 'GK' || op == carrier) continue;
      final d = _dist(p.x, p.y, op.x, op.y);
      if (d < markDist) {
        markDist = d;
        mark = op;
      }
    }
    if (mark != null) {
      final goalX = team.ownGoalX;
      final gx = mark.x - goalX;
      final gy = mark.y - 34.0;
      final len = math.max(0.001, math.sqrt(gx * gx + gy * gy));
      final markX = mark.x - gx / len * 1.8;
      final markY = mark.y - gy / len * 1.8;
      tx = tx * 0.62 + markX * 0.38;
      ty = ty * 0.62 + markY * 0.38;
    }
    p.tx = tx.clamp(3.0, 102.0);
    p.ty = ty.clamp(3.0, 65.0);
    p.intent = mark != null ? 'markOpponent' : 'shape';
  }

  void _offBallAttack(
    _CPlayer p,
    _CTeam team,
    double ballX,
    double ballY, {
    _CPlayer? carrier,
    bool crashBox = false,
  }) {
    if (p.slot == 'GK') {
      _positionGoalkeeper(p, team);
      return;
    }
    if (_simTime < p.wallUntil) {
      p.intent = 'shape';
      return;
    }
    final targets = _formationDisplay(
      team,
      inPossession: true,
      carrier: carrier,
    );
    final base = targets[p.id];
    var tx = base?.x ?? p.x;
    var ty = base?.y ?? p.y;
    final opp = _opponentOf(team);
    _CPlayer? marker;
    var markerDist = 8.0;
    for (final op in opp.activePlayers) {
      if (op.slot == 'GK') continue;
      final d = _dist(tx, ty, op.x, op.y);
      if (d < markerDist) {
        markerDist = d;
        marker = op;
      }
    }
    if (marker != null && markerDist < 8.0) {
      // Открываемся от опекуна в свободную сторону, а не бежим к мячу.
      final offBallSkill =
          p.attr('offBall') * 0.55 +
          p.attr('anticipation') * 0.25 +
          p.attr('pace') * 0.20;
      final separation = ((offBallSkill - 0.40) * 11.0).clamp(1.2, 6.8);
      final dx = tx - marker.x;
      final dy = ty - marker.y;
      final d = math.max(0.001, math.sqrt(dx * dx + dy * dy));
      tx += dx / d * separation;
      ty += dy / d * separation;
    }
    // Короткий рывок в свободный коридор под пас, когда владелец под
    // давлением: партнёр предлагает линию вперёд/в сторону.
    if (carrier != null && markerDist >= 6.5) {
      var carrierPressure = 99.0;
      for (final o in opp.activePlayers) {
        if (o.slot == 'GK') continue;
        final d = _dist(o.x, o.y, carrier.x, carrier.y);
        if (d < carrierPressure) carrierPressure = d;
      }
      final carrierDist = _dist(p.x, p.y, carrier.x, carrier.y);
      if (carrierPressure < 3.2 && carrierDist >= 4.5 && carrierDist <= 16.0) {
        final line = _offsideLineOwn(team) - 1.2;
        final option = TeamTactics.supportRun(
          playerX: p.x,
          playerY: p.y,
          carrierX: carrier.x,
          carrierY: carrier.y,
          attackSign: team.attackSign,
          carrierPressure: carrierPressure,
          distanceToCarrier: carrierDist,
          lineOwnX: line,
          ownXOfTarget: _ownX(team, tx),
          widthY: (p.y - 34.0).abs(),
          pressing: team.plan.pressing,
        );
        tx = tx * 0.55 + option.x * 0.45;
        ty = ty * 0.55 + option.y * 0.45;
      }
    }
    final isForward = const {'ST', 'LW', 'RW', 'AM'}.contains(p.slot);
    final runs =
        p.instructions.any((i) => i.type == IndividualInstruction.runsBehind) ||
        isForward ||
        p.duty == PlayerDuty.attack;
    final line = _offsideLineOwn(team) - 1.2;
    final ballOwnX = _ownX(team, ballX);
    if (runs && ballOwnX > 55) {
      final ownX = _ownX(team, tx);
      if (ownX < line - 0.5) {
        final run = p.slot == 'ST' ? 4.0 : 3.0;
        tx = _absX(team, math.min(line, ownX + run));
      }
    }
    if (crashBox && isForward) {
      // Распределяем нападающих по зонам штрафной (ближняя/дальняя/центр),
      // чтобы не собирать всех в одной точке.
      final side = _ownY(team, p.y) >= 34.0 ? 1.0 : -1.0;
      final targetOwnX = p.slot == 'ST'
          ? 93.0
          : (p.slot == 'LW' || p.slot == 'RW' ? 91.0 : 90.0);
      final targetOwnY = p.slot == 'ST'
          ? 34.0
          : (p.slot == 'LW' || p.slot == 'RW'
                ? 34.0 + side * 7.0
                : 34.0 + (side * 3.5));
      tx = _absX(team, math.min(line, targetOwnX));
      ty = _absY(team, targetOwnY);
    }
    final finalOwnX = _ownX(team, tx);
    if (finalOwnX > line) tx = _absX(team, line);
    p.tx = tx.clamp(4.0, 101.0);
    p.ty = ty.clamp(4.0, 64.0);
    p.intent = marker != null && markerDist < 6.5
        ? 'openForPass'
        : 'supportCarrier';
  }

  List<_CPlayer> _opponentForPassSafety(_CTeam team) => _opponentOf(team).activePlayers
      .where((q) => q.slot != 'GK')
      .toList(growable: false);

  void _decideDefender(_CPlayer p, _CTeam team, _CTeam opp, _CPlayer carrier) {
    if (p.slot == 'GK') {
      _positionGoalkeeper(p, team);
      return;
    }
    if (_simTime < p.wallUntil) {
      // Hold the free-kick wall briefly instead of immediately breaking shape.
      p.intent = 'shape';
      return;
    }
    final distBall = _dist(p.x, p.y, carrier.x, carrier.y);
    final closest = _closestPlayerTo(team, carrier.x, carrier.y);
    final carrierIsDeepGk =
        carrier.slot == 'GK' && _ownX(carrier.team, carrier.x) < 16.5;
    // Кто прессингует — решает utility (расстояние, goal-side угол, скорость
    // и навыки), а не только ближайший по дистанции.
    final defensiveList = <TacticalPlayer>[
      for (final q in team.activePlayers)
        if (q.slot != 'GK')
          TacticalPlayer(
            id: q.id,
            x: q.x,
            y: q.y,
            vx: q.vx,
            vy: q.vy,
            slot: q.slot,
            pace: q.attr('pace'),
            tackling: q.attr('tackling'),
            positioning: q.attr('positioning'),
            anticipation: q.attr('anticipation'),
            strength: q.attr('strength'),
            aggression: q.attr('aggression'),
          ),
    ];
    final counterPressing =
        _simTime - team.lastLossAt < MatchBalance.counterPressWindow;
    final effectivePressing = team.plan.pressing + (counterPressing ? 1 : 0);
    final pressChoice = TeamTactics.selectPresser(
      defenders: defensiveList,
      ballX: carrier.x,
      ballY: carrier.y,
      ownGoalX: team.ownGoalX,
      pressing: effectivePressing,
    );
    final presses = p.id == pressChoice.id && (!carrierIsDeepGk || distBall < 10.0);
    final coversPass = !presses &&
        p.id == pressChoice.coverId &&
        effectivePressing >= 2 &&
        distBall < 20.0;
    if (presses) {
      // Один прессингующий, подходит со стороны своих ворот.
      final goalX = team.ownGoalX;
      final dx = goalX - carrier.x;
      final dy = 34.0 - carrier.y;
      final len = math.max(0.001, math.sqrt(dx * dx + dy * dy));
      p.tx = (carrier.x + dx / len * 1.4).clamp(3.0, 102.0);
      p.ty = (carrier.y + dy / len * 1.4).clamp(3.0, 65.0);
      p.intent = 'pressBall';
    } else if (coversPass) {
      // Второй прессингующий страхует и перекрывает линию паса.
      final goalX = team.ownGoalX;
      final gx = goalX - carrier.x;
      final gy = 34.0 - carrier.y;
      final len = math.max(0.001, math.sqrt(gx * gx + gy * gy));
      p.tx = (carrier.x + gx / len * 4.5).clamp(3.0, 102.0);
      p.ty = (carrier.y + gy / len * 4.5).clamp(3.0, 65.0);
      p.intent = 'coverPass';
      return;
    } else {
      _defensiveShape(p, team, opp, carrier: carrier);
      // Коллективная опека по зонам: одному защитнику — один опасный
      // соперник goal-side, без дублирования (дальние соперники остаются
      // в зональной структуре).
      final opponentList = <TacticalPlayer>[
        for (final q in opp.activePlayers)
          if (q.slot != 'GK')
            TacticalPlayer(
              id: q.id,
              x: q.x,
              y: q.y,
              vx: q.vx,
              vy: q.vy,
              slot: q.slot,
              pace: q.attr('pace'),
              tackling: q.attr('tackling'),
              positioning: q.attr('positioning'),
              anticipation: q.attr('anticipation'),
              strength: q.attr('strength'),
              aggression: q.attr('aggression'),
            ),
      ];
      final carrierOwnX = _ownX(team, carrier.x);
      final assignments = carrierOwnX > 35.0
          ? TeamTactics.assignGoalSideMarks(
              defenders: defensiveList,
              opponents: opponentList,
              ownGoalX: team.ownGoalX,
              excludeOpponentId: carrier.id,
              maxDistance: 12.0,
              maxMarks: 3,
            )
          : const <MarkAssignment>[];
      MarkAssignment? myMark;
      for (final a in assignments) {
        if (a.defenderId == p.id) {
          myMark = a;
          break;
        }
      }
      if (myMark != null) {
        p.tx = (p.tx * 0.45 + myMark.x * 0.55).clamp(3.0, 102.0);
        p.ty = (p.ty * 0.45 + myMark.y * 0.55).clamp(3.0, 65.0);
        p.intent = 'markOpponent';
      }
      // Перекрытие удара: только один ближайший к линии защитник.
      final carrierAttackOwnX = _ownX(carrier.team, carrier.x);
      if (carrierAttackOwnX > 76 && carrierAttackOwnX < 104) {
        final gx = carrier.team.goalX;
        _CPlayer? laneDef;
        var laneBest = 8.0;
        for (final d in team.activePlayers) {
          if (d.slot == 'GK' || d == closest) continue;
          if (_dist(d.x, d.y, carrier.x, carrier.y) > 16.0) continue;
          final lane = _pointSegmentDistance(
            d.x,
            d.y,
            carrier.x,
            carrier.y,
            gx,
            34.0,
          );
          if (lane < laneBest) {
            laneBest = lane;
            laneDef = d;
          }
        }
        if (laneDef == p) {
          p.tx = (carrier.x + (gx - carrier.x) * 0.55).clamp(3.0, 102.0);
          p.ty = (carrier.y + (34.0 - carrier.y) * 0.55).clamp(3.0, 65.0);
          p.intent = 'blockShotLine';
        }
      }
    }
    // Отбор: только прессингующий вблизи владельца. Исходы — через pure
    // DuelEngine: чистый выигрыш, выбивание в свободную борьбу, фол или мимо.
    if (presses && distBall <= MatchBalance.tackleRange && p.tackleCooldown <= 0) {
      p.tackleCooldown = 0.7 + _stableNoise(p.id, _simTime) * 0.5;
      final pressAggressive = _hasInstr(p, IndividualInstruction.pressAggressive);
      final easeOffTackle = _hasInstr(p, IndividualInstruction.easeOffTackle);
      final qualityEdge = ((team.averageOverall - carrier.team.averageOverall) / 35.0)
          .clamp(-0.30, 0.30);
      final carrierSpeed = math.sqrt(
        carrier.vx * carrier.vx + carrier.vy * carrier.vy,
      );
      final successRoll = _stableNoise('tackle:${p.id}:${carrier.id}', _simTime);
      final cleanRoll = _stableNoise('tackleClean:${p.id}:${carrier.id}', _simTime);
      final inOwnBox = _ownX(team, carrier.x) <= 16.5 &&
          (carrier.y - 34.0).abs() <= 20.0;
      final slideTackle = !inOwnBox &&
          (pressAggressive ||
              (const {'CB', 'LB', 'RB', 'DM'}.contains(p.slot) &&
                  _stableNoise('slide:${p.id}', _simTime) < 0.45));
      final resolution = resolveTackle(
        TackleInput(
          distance: distBall,
          tackling: p.attr('tackling'),
          tacklerStrength: p.attr('strength'),
          tacklerAggression: p.attr('aggression'),
          dribbling: carrier.attr('dribbling'),
          carrierBalance: carrier.attr('balance'),
          carrierSpeed: carrierSpeed,
          qualityEdge: qualityEdge,
          pressAggressive: pressAggressive,
          easeOffTackle: easeOffTackle,
          slide: slideTackle,
          successRoll: successRoll,
          // Тот же бросок, что и раньше: порог фола откалиброван под
          // 13–16 фолов за матч, отдельный бросок увеличил бы фолы.
          foulRoll: successRoll,
          cleanRoll: cleanRoll,
          inOwnBox: inOwnBox,
        ),
      );
      team.tackles++;
      switch (resolution.outcome) {
        case TackleOutcome.cleanWin:
          team.tacklesWon++;
          _startAction(
            p,
            slideTackle ? 'slide' : 'tackle',
            slideTackle ? 0.50 : 0.42,
          );
          if (slideTackle) {
            final sdx = carrier.x - p.x;
            final sdy = carrier.y - p.y;
            final sd = math.max(0.001, math.sqrt(sdx * sdx + sdy * sdy));
            p.vx = sdx / sd * 7.6;
            p.vy = sdy / sd * 7.6;
          }
          _turnover(p, team, carrier);
          _emit(
            BeatEventType.turnover,
            '${p.player.shortName} (${team.club.shortName}) отбирает мяч у ${carrier.player.shortName} (${carrier.team.club.shortName}).',
            clubId: team.club.id,
            playerId: p.id,
            playerName: p.player.shortName,
          );
          _ownerId = p.id;
          _ownerTeam = team;
          _lastTouchTeam = team;
          _snapshotDirty = true;
          break;
        case TackleOutcome.looseBall:
          _startAction(
            p,
            slideTackle ? 'slide' : 'tackle',
            slideTackle ? 0.50 : 0.42,
          );
          team.tacklesToLoose++;
          _lastPasserId = null;
          _lastPassTeamId = null;
          _ownerId = null;
          _ownerTeam = null;
          _lastTouchTeam = team;
          _lastPossessionTeam = null;
          _ballX = carrier.x;
          _ballY = carrier.y;
          _looseVx = resolution.looseVx;
          _looseVy = resolution.looseVy;
          _looseZ = 0.11 + resolution.looseVz.clamp(0.0, 0.5);
          _looseVz = resolution.looseVz;
          _loosePickupCooldownUntil = _simTime + 0.12;
          _emit(
            BeatEventType.turnover,
            '${p.player.shortName} (${team.club.shortName}) выбивает мяч у ${carrier.player.shortName} (${carrier.team.club.shortName}) — борьба за подбор.',
            clubId: team.club.id,
            playerId: p.id,
            playerName: p.player.shortName,
          );
          _snapshotDirty = true;
          break;
        case TackleOutcome.foul:
          _handleFoul(
            p: p,
            team: team,
            carrier: carrier,
            pressAggressive: pressAggressive,
            easeOffTackle: easeOffTackle,
          );
          break;
        case TackleOutcome.miss:
          break;
      }
    }
  }

  /// Фол, карточка и преимущество/стандарт. Вынесено, чтобы одинаково
  /// обрабатывать обычный отбор и (в будущем) другие нарушения.
  void _handleFoul({
    required _CPlayer p,
    required _CTeam team,
    required _CPlayer carrier,
    required bool pressAggressive,
    required bool easeOffTackle,
  }) {
    team.fouls++;
    final alreadyBooked = p.yellowCards > 0;
    final yellowChance = (0.085 + (team.plan.pressing * 0.035) +
            (pressAggressive ? 0.025 : 0.0)) *
        (easeOffTackle ? 0.55 : 1.0) *
        (alreadyBooked ? 0.40 : 1.0);
    final directRedChance = (0.001 +
            (pressAggressive ? 0.002 : 0.0) +
            (team.plan.pressing * 0.0005)) *
        (easeOffTackle ? 0.45 : 1.0);
    final directRed = _rng.nextDouble() < directRedChance;
    var yellow = false;
    if (!directRed) {
      yellow = _rng.nextDouble() < yellowChance;
    }
    void applyCard() {
      if (!p.active) return;
      if (directRed) {
        _sendOff(p, team, secondYellow: false);
        return;
      }
      if (yellow) {
        p.yellowCards++;
        team.yellow++;
        _emit(
          BeatEventType.yellowCard,
          MatchCommentaryBank.yellowCard(_commentaryCtx(
            playerName: p.player.shortName,
            clubName: team.club.shortName,
            playerId: p.id,
            isHomeTeam: team.isHome,
            extra: p.yellowCards >= 2 ? 'second' : '',
          )),
          clubId: team.club.id,
          playerId: p.id,
          playerName: p.player.shortName,
        );
        _reportEvents.add(
          MatchEvent(
            minute: _minute,
            type: MatchEventType.yellowCard,
            clubId: team.club.id,
            playerId: p.id,
            playerName: p.player.shortName,
            text: "$_minute' Жёлтая карточка: ${p.player.shortName}",
          ),
        );
        if (p.yellowCards >= 2) {
          _sendOff(p, team, secondYellow: true);
        }
      }
    }

    _emit(
      BeatEventType.foul,
      MatchCommentaryBank.foul(_commentaryCtx(
        playerName: p.player.shortName,
        clubName: team.club.shortName,
        playerId: p.id,
        isHomeTeam: team.isHome,
      )),
      clubId: team.club.id,
      playerId: p.id,
      playerName: p.player.shortName,
    );
    final foulGoalX = team.ownGoalX;
    final inBox = (carrier.x - foulGoalX).abs() <= 16.5 &&
        (carrier.y - 34.0).abs() <= 20.0;
    if (inBox) {
      applyCard();
      _awardPenalty(carrier.team, team, victim: carrier, fouler: p);
      return;
    }
    final hasBall = _ownerId == carrier.id && _ownerTeam == carrier.team;
    final ruleEvent = _rules.onFoul(
      simTime: _simTime,
      chanceRoll: _stableNoise('advantage:${p.id}:${carrier.id}', _simTime),
      fouledTeamHasBall: hasBall,
    );
    if (ruleEvent == RuleEvent.advantageStarted) {
      _advantageTeam = carrier.team;
      _advantageSpotX = carrier.x;
      _advantageSpotY = carrier.y;
      _pendingAdvantageCard = (directRed || yellow) ? applyCard : null;
      _emit(
        BeatEventType.info,
        'Преимущество: ${carrier.team.club.shortName} продолжает атаку.',
        clubId: carrier.team.club.id,
        playerId: carrier.id,
        playerName: carrier.player.shortName,
      );
      return;
    }
    applyCard();
    _lastPossessionTeam = null;
    _awardFreeKick(carrier.team, carrier.x, carrier.y);
  }

  // ---------------------------------------------------------------------------
  // Стандартные положения
  // ---------------------------------------------------------------------------

  _CPlayer? _nearestActive(
    _CTeam team,
    double x,
    double y, {
    bool includeGk = true,
    String? excludeId,
  }) {
    _CPlayer? best;
    var bestD = double.infinity;
    for (final p in team.activePlayers) {
      if (!includeGk && p.slot == 'GK') continue;
      if (excludeId != null && p.id == excludeId) continue;
      final d = _dist(p.x, p.y, x, y);
      if (d < bestD) {
        bestD = d;
        best = p;
      }
    }
    return best;
  }

  /// Управляемый вручную игрок не назначается исполнителем стандарта,
  /// пока есть альтернатива — так он остаётся полностью управляемым.
  String? get _manualExcludeId =>
      _manualEnabled && _manualPlayerId != null ? _manualPlayerId : null;

  void _awardCorner(_CTeam team) {
    team.corners++;
    final opp = _opponentOf(team);
    final goalX = team.goalX;
    final fromRight = _stableNoise('corner:${team.club.id}', _simTime) < 0.5;
    final cornerX = goalX == 105.0 ? 103.6 : 1.4;
    final cornerY = fromRight ? 1.6 : 66.4;
    final taker =
        _nearestActive(
          team,
          cornerX,
          cornerY,
          includeGk: false,
          excludeId: _manualExcludeId,
        ) ??
        _nearestActive(
          team,
          cornerX,
          cornerY,
          includeGk: false,
        ) ??
        _nearestActive(team, cornerX, cornerY);
    if (taker == null) return;
    final plan = SetPiecePlanner.planCorner(
      team: _plannerTeam(team, inPossession: true),
      opp: _plannerTeam(opp, inPossession: false),
      takerId: taker.id,
      spotX: cornerX,
      spotY: cornerY,
      seed: state.careerSeed,
      simTime: _simTime,
    );
    _startSetPieceFromPlan(plan, team, opp, taker);
    team.possessions++;
    _emit(
      BeatEventType.info,
      MatchCommentaryBank.corner(_commentaryCtx(
        clubName: team.club.shortName,
        playerName: taker.player.shortName,
        playerId: taker.id,
        isHomeTeam: team.isHome,
      )),
      clubId: team.club.id,
      playerId: taker.id,
      playerName: taker.player.shortName,
    );
    _snapshotDirty = true;
  }

  void _awardFreeKick(_CTeam team, double spotX, double spotY) {
    final opp = _opponentOf(team);
    final goalX = team.goalX;
    final spot = PitchPoint(
      spotX.clamp(4.0, 101.0).toDouble(),
      spotY.clamp(3.0, 65.0).toDouble(),
    );
    final goalDist = _dist(spot.x, spot.y, goalX, 34.0);
    _CPlayer? taker;
    var bestScore = -1.0;
    for (final p in team.activePlayers) {
      if (p.slot == 'GK') continue;
      if (_manualEnabled && p.id == _manualPlayerId) continue;
      final score = p.attr('finishing') * 0.45 +
          p.attr('longShots') * 0.45 +
          p.attr('composure') * 0.10;
      if (score > bestScore) {
        bestScore = score;
        taker = p;
      }
    }
    if (taker == null) {
      // Запасной путь, если кроме управляемого игрока бить некому.
      for (final p in team.activePlayers) {
        if (p.slot == 'GK') continue;
        final score = p.attr('finishing') * 0.45 +
            p.attr('longShots') * 0.45 +
            p.attr('composure') * 0.10;
        if (score > bestScore) {
          bestScore = score;
          taker = p;
        }
      }
    }
    if (taker == null) return;
    // Сохраняем порядок вызова основного RNG (исходы матча), но решение о
    // прямом ударе принимает отдельный детерминированный планировщик.
    if (goalDist <= 30.0 && (spot.y - 34.0).abs() <= 15.0) {
      _rng.nextDouble();
    }
    final plan = SetPiecePlanner.planFreeKick(
      team: _plannerTeam(team, inPossession: true),
      opp: _plannerTeam(opp, inPossession: false),
      takerId: taker.id,
      spotX: spot.x,
      spotY: spot.y,
      seed: state.careerSeed,
      simTime: _simTime,
    );
    _startSetPieceFromPlan(plan, team, opp, taker);
    team.possessions++;
    _emit(
      BeatEventType.info,
      MatchCommentaryBank.freeKick(_commentaryCtx(
        clubName: team.club.shortName,
        playerName: taker.player.shortName,
        playerId: taker.id,
        isHomeTeam: team.isHome,
        extra: plan.directShot ? '' : 'restart',
      )),
      clubId: team.club.id,
      playerId: taker.id,
      playerName: taker.player.shortName,
    );
    _snapshotDirty = true;
  }

  void _awardPenalty(
    _CTeam team,
    _CTeam opp, {
    _CPlayer? victim,
    _CPlayer? fouler,
  }) {
    final pendingCard = _pendingAdvantageCard;
    _pendingAdvantageCard = null;
    _pendingOffside = null;
    _rules.reset();
    _advantageTeam = null;
    pendingCard?.call();
    final goalX = team.goalX;
    final spotX = goalX == 105.0 ? 93.7 : 11.3;
    const spotY = 34.0;
    _CPlayer? shooter;
    var bestScore = -1.0;
    for (final p in team.activePlayers) {
      if (p.slot == 'GK') continue;
      final score = p.attr('finishing') * 0.65 + p.attr('composure') * 0.35;
      if (score > bestScore) {
        bestScore = score;
        shooter = p;
      }
    }
    if (shooter == null) return;
    final gk = opp.activePlayers.where((p) => p.slot == 'GK').firstOrNull ??
        opp.activePlayers.firstOrNull;
    final dir = goalX == 105.0 ? 1.0 : -1.0;
    final ballFromX = _ballX;
    final ballFromY = _ballY;
    _flight = null;
    _ownerId = null;
    _ownerTeam = null;
    _lastPasserId = null;
    // Пенальти — это удар и момент: учитываем в ударах, ударах в створ и xG.
    team.possessions++;
    team.shots++;
    team.shotsOnTarget++;
    team.xg += 0.76;
    team.shotsByChannel.update(
      PitchChannel.center,
      (v) => v + 1,
      ifAbsent: () => 1,
    );
    _emit(
      BeatEventType.foul,
      MatchCommentaryBank.penalty(_commentaryCtx(
        playerName: shooter.player.shortName,
        clubName: team.club.shortName,
        playerId: shooter.id,
        isHomeTeam: team.isHome,
        keeperName: gk?.player.shortName ?? '',
      )),
      clubId: team.club.id,
      playerId: shooter.id,
      playerName: shooter.player.shortName,
      important: true,
    );
    // The throwaway foul action was intended for the fouler, not the taker.
    if (shooter.action == 'foul') {
      shooter.action = '';
      shooter.actionStart = -99;
      shooter.actionEnd = -99;
    }
    final keeperSkill = gk == null
        ? 0.5
        : (gk.attr('reflexes') * 0.55 + gk.attr('positioning') * 0.45);
    final chance = (0.76 + (shooter.attr('finishing') - keeperSkill) * 0.55)
        .clamp(0.55, 0.90)
        .toDouble();
    // Keep the single RNG draw at the same point as before the presentation
    // sequence existed, so deterministic outcomes and balance are unchanged.
    final scored = _rng.nextDouble() < chance;
    final side = shooter.slotIndex % 2 == 0 ? 1.0 : -1.0;
    final goalY = (34.0 + side * (1.5 + (shooter.slotIndex % 3) * 0.35))
        .clamp(24.0, 44.0)
        .toDouble();
    final pp = _PendingPenalty(
      team: team,
      opp: opp,
      shooter: shooter,
      keeper: gk,
      victim: victim,
      spotX: spotX,
      spotY: spotY,
      goalX: goalX,
      goalY: goalY,
      attackDirection: dir,
      scored: scored,
      ballFromX: ballFromX,
      ballFromY: ballFromY,
      awardMinute: _minute,
      startSim: _simTime,
    );
    _buildPenaltyTargets(pp);
    _pendingPenalty = pp;
    _lastPossessionTeam = team;
    if (victim != null && victim.active) {
      victim.intent = 'penaltyFoul';
      victim.vx = 0;
      victim.vy = 0;
      victim.tx = victim.x;
      victim.ty = victim.y;
      _startAction(victim, 'penaltyFoul', _penaltyTotalDuration + 0.15);
    }
    shooter.intent = 'penaltyRunUp';
    shooter.tx = spotX - dir * 4.2;
    shooter.ty = spotY;
    if (gk != null && gk.active) {
      gk.intent = 'penaltyKeeper';
    }
    _snapshotDirty = true;
  }

  void _buildPenaltyTargets(_PendingPenalty pp) {
    final dir = pp.attackDirection;
    final outsideX = pp.goalX - dir * 18.0;
    var attackIdx = 0;
    var defendIdx = 0;
    for (final team in [_home, _away]) {
      final attacking = identical(team, pp.team);
      for (final p in team.activePlayers) {
        if (p == pp.shooter ||
            p == pp.keeper ||
            p == pp.victim ||
            p.slot == 'GK') {
          continue;
        }
        final idx = attacking ? attackIdx++ : defendIdx++;
        final y = 14.0 + ((idx * 9 + p.slotIndex * 5 + (attacking ? 3 : 7)) % 40);
        final x = outsideX -
            dir * (0.4 + (idx % 3) * 1.3 + (attacking ? 0.8 : 0.0));
        final tx = x.clamp(3.0, 102.0).toDouble();
        final ty = y.clamp(6.0, 62.0).toDouble();
        pp.waitTargets[p.id] = (x: tx, y: ty);
        p.tx = tx;
        p.ty = ty;
        p.intent = 'penaltyWait';
      }
    }
  }

  ({String phase, double progress}) _penaltyPhaseFor(
    _PendingPenalty pp,
    double elapsed,
  ) {
    var t = elapsed;
    if (pp.foulDuration > 0) {
      if (t < pp.foulDuration) {
        return (
          phase: 'foul',
          progress: (t / pp.foulDuration).clamp(0.0, 1.0).toDouble(),
        );
      }
      t -= pp.foulDuration;
    }
    if (pp.refereeDuration > 0) {
      if (t < pp.refereeDuration) {
        return (
          phase: 'referee',
          progress: (t / pp.refereeDuration).clamp(0.0, 1.0).toDouble(),
        );
      }
      t -= pp.refereeDuration;
    }
    if (t < pp.setupDuration) {
      return (
        phase: 'setup',
        progress: (t / pp.setupDuration).clamp(0.0, 1.0).toDouble(),
      );
    }
    t -= pp.setupDuration;
    if (t < pp.runUpDuration) {
      return (
        phase: 'runUp',
        progress: (t / pp.runUpDuration).clamp(0.0, 1.0).toDouble(),
      );
    }
    t -= pp.runUpDuration;
    return (
      phase: 'kick',
      progress: (t / pp.kickDuration).clamp(0.0, 1.0).toDouble(),
    );
  }

  RenderPenalty? _renderPenalty() {
    final pp = _pendingPenalty;
    if (pp == null) return null;
    final elapsed = (_simTime - pp.startSim).clamp(
      0.0,
      pp.totalDuration - 0.0001,
    );
    final info = _penaltyPhaseFor(pp, elapsed.toDouble());
    return RenderPenalty(
      phase: info.phase,
      progress: info.progress,
      spotX: pp.spotX,
      spotY: pp.spotY,
      goalX: pp.goalX,
      goalY: pp.goalY,
      attackDirection: pp.attackDirection,
      takerId: pp.shooter.id,
      keeperId: pp.keeper?.id,
      victimId: pp.victim?.id,
      isShootout: pp.isShootout,
    );
  }

  void _movePenaltyActor(
    _CPlayer p,
    double tx,
    double ty,
    double speed,
    double dt,
  ) {
    final dx = tx - p.x;
    final dy = ty - p.y;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist > 0.12 && dt > 0) {
      final step = math.min(dist, speed * dt);
      final ux = dx / dist;
      final uy = dy / dist;
      p.x = (p.x + ux * step).clamp(0.8, 104.2);
      p.y = (p.y + uy * step).clamp(0.8, 67.2);
      p.vx = ux * speed;
      p.vy = uy * speed;
    } else {
      p.vx = 0;
      p.vy = 0;
    }
  }

  void _stepPenaltySequence(double dt) {
    final pp = _pendingPenalty!;
    final elapsed = _simTime - pp.startSim;
    if (elapsed >= pp.totalDuration) {
      _finishPenalty(pp);
      return;
    }
    final phaseInfo = _penaltyPhaseFor(pp, elapsed);
    final phase = phaseInfo.phase;
    final dir = pp.attackDirection;
    // Вариативность разбега пенальти (3 детерминированных варианта по
    // индексу исполнителя): дистанция и угол подхода.
    final runUpVariant = pp.shooter.slotIndex % 3;
    final runUpDistance = switch (runUpVariant) {
      0 => 3.4,
      1 => 4.2,
      _ => 5.0,
    };
    final runUpX = pp.spotX - dir * runUpDistance;
    final runUpY = switch (runUpVariant) {
      0 => 35.2,
      1 => 34.0,
      _ => 32.6,
    };
    final gkX = pp.goalX - dir * 0.35;
    const gkY = 34.0;
    final setupStart = pp.foulDuration + pp.refereeDuration;
    final runUpStart = setupStart + pp.setupDuration;
    final kickStart = runUpStart + pp.runUpDuration;

    if (phase == 'setup' && !pp.setupPrepared) {
      pp.setupPrepared = true;
      final gk = pp.keeper;
      if (gk != null && gk.active) {
        gk.x = gkX;
        gk.y = gkY;
        gk.vx = 0;
        gk.vy = 0;
      }
    }
    if (phase == 'runUp' && !pp.runUpPrepared) {
      pp.runUpPrepared = true;
      if ((pp.shooter.x - runUpX).abs() + (pp.shooter.y - runUpY).abs() > 1.0) {
        pp.shooter.x = runUpX;
        pp.shooter.y = runUpY;
      }
      pp.runUpFromX = pp.shooter.x;
      pp.runUpFromY = pp.shooter.y;
    }
    if (phase == 'kick' && !pp.kickStarted) {
      pp.kickStarted = true;
      pp.kickStartSim = pp.startSim + kickStart;
      pp.kickEndX = pp.scored ? pp.goalX : gkX;
      pp.kickEndY = pp.scored
          ? pp.goalY
          : 34.0 + (pp.goalY - 34.0) * 0.55;
      final penaltyResult = BallPhysicsSolver.solveKick(
        BallKickSpec(
          style: BallKickStyle.shot,
          startX: pp.spotX,
          startY: pp.spotY,
          targetX: pp.kickEndX,
          targetY: pp.kickEndY,
          targetZ: pp.scored ? 1.1 : 1.0,
          skill: 0.7,
          speed: 26.0,
        ),
      );
      _flight = _CFlight(
        initial: penaltyResult.initial,
        finalState: penaltyResult.finalState,
        style: BallKickStyle.shot,
        releaseTime: pp.kickStartSim,
        endTime: pp.kickStartSim + pp.kickDuration,
        startX: pp.spotX,
        startY: pp.spotY,
        endX: pp.kickEndX,
        endY: pp.kickEndY,
        kind: 'shot',
        team: pp.team,
        shooter: pp.shooter,
        defender: pp.keeper,
        outcome: pp.scored ? 'goal' : 'save',
      );
      pp.shooter.intent = 'penaltyKick';
      _startAction(pp.shooter, 'penaltyKick', 0.65);
      final gk = pp.keeper;
      if (gk != null && gk.active) {
        gk.intent = 'goalkeeperSave';
        _startAction(gk, 'save', 0.65);
      }
    }

    if (_manualEnabled) {
      _manualPassQueued = false;
      _manualShootQueued = false;
      _manualCallQueued = false;
    }
    for (final team in [_home, _away]) {
      for (final p in team.activePlayers) {
        if (p == pp.shooter || p == pp.keeper) continue;
        if (p == pp.victim) {
          p.vx = 0;
          p.vy = 0;
          continue;
        }
        if (_manualEnabled && p.id == _manualPlayerId) {
          // Управляемый игрок не привязан к точке ожидания пенальти.
          if (_manualIntensity > 0.01) {
            _manualMove(p, p.team, _opponentOf(p.team), null);
            _movePlayer(p, dt);
          } else {
            final target = pp.waitTargets[p.id];
            if (target != null) {
              _movePenaltyActor(p, target.x, target.y, 4.6, dt);
            }
          }
          continue;
        }
        final target = pp.waitTargets[p.id];
        if (target != null) {
          _movePenaltyActor(p, target.x, target.y, 4.6, dt);
        }
      }
    }

    final gk = pp.keeper;
    if (gk != null && gk.active) {
      if (phase == 'foul' || phase == 'referee' || phase == 'setup') {
        _movePenaltyActor(gk, gkX, gkY, 4.6, dt);
      } else {
        gk.x = gkX;
        gk.y = gkY;
        gk.vx = 0;
        gk.vy = 0;
      }
    }

    final shooter = pp.shooter;
    if (phase == 'foul' || phase == 'referee' || phase == 'setup') {
      _movePenaltyActor(shooter, runUpX, runUpY, 4.8, dt);
      shooter.intent = 'penaltyRunUp';
    } else if (phase == 'runUp') {
      final t = ((elapsed - runUpStart) / pp.runUpDuration)
          .clamp(0.0, 1.0)
          .toDouble();
      final targetX = pp.spotX - dir * 0.62;
      final nextX = pp.runUpFromX + (targetX - pp.runUpFromX) * t;
      final nextY = pp.runUpFromY + (pp.spotY - pp.runUpFromY) * t;
      final invDt = dt > 1e-4 ? 1.0 / dt : 0.0;
      shooter.vx = (nextX - shooter.x) * invDt;
      shooter.vy = (nextY - shooter.y) * invDt;
      shooter.x = nextX;
      shooter.y = nextY;
      shooter.intent = 'penaltyRunUp';
    } else {
      shooter.x = pp.spotX - dir * 0.62;
      shooter.y = pp.spotY;
      shooter.vx = 0;
      shooter.vy = 0;
      shooter.intent = 'penaltyKick';
    }

    if (phase == 'foul' || phase == 'referee') {
      _ballX = pp.ballFromX;
      _ballY = pp.ballFromY;
    } else if (phase == 'setup') {
      final moveDuration = math.min(0.45, pp.setupDuration * 0.9);
      final t = ((elapsed - setupStart) / moveDuration)
          .clamp(0.0, 1.0)
          .toDouble();
      final smooth = t * t * (3.0 - 2.0 * t);
      _ballX = pp.ballFromX + (pp.spotX - pp.ballFromX) * smooth;
      _ballY = pp.ballFromY + (pp.spotY - pp.ballFromY) * smooth;
    } else if (phase == 'runUp') {
      _ballX = pp.spotX;
      _ballY = pp.spotY;
    } else {
      final flight = _flight;
      if (flight != null) {
        var state = flight.current;
        var remaining = _simTime - flight.lastUpdateSim;
        if (remaining > 0) {
          while (remaining > 1e-9) {
            final stepDt = math.min(BallPhysicsSolver.fixedStep, remaining);
            state = BallPhysicsSolver.stepForStyle(state, stepDt, flight.style);
            remaining -= stepDt;
          }
          flight.current = state;
          flight.lastUpdateSim = _simTime;
        }
        _ballX = state.x;
        _ballY = state.y;
      } else {
        final t = ((_simTime - pp.kickStartSim) / pp.kickDuration)
            .clamp(0.0, 1.0)
            .toDouble();
        _ballX = pp.spotX + (pp.kickEndX - pp.spotX) * t;
        _ballY = pp.spotY + (pp.kickEndY - pp.spotY) * t;
      }
    }
    _ownerId = null;
    _ownerTeam = null;
    _snapshotDirty = true;
  }

  void _finishPenalty(_PendingPenalty pp) {
    _pendingPenalty = null;
    _flight = null;
    if (pp.isShootout) {
      _applyShootoutKick(pp);
      return;
    }
    final victim = pp.victim;
    if (victim != null && victim.action == 'penaltyFoul') {
      victim.action = '';
      victim.actionStart = -99;
      victim.actionEnd = -99;
    }
    for (final team in [_home, _away]) {
      for (final p in team.activePlayers) {
        p.intent = 'shape';
        p.vx = 0;
        p.vy = 0;
        p.tx = p.x;
        p.ty = p.y;
      }
    }
    final shooter = pp.shooter;
    final gk = pp.keeper;
    if (pp.scored) {
      pp.team.goals++;
      if (pp.team.isHome) {
        _home.goals = pp.team.goals;
      } else {
        _away.goals = pp.team.goals;
      }
      shooter.goals++;
      _emit(
        BeatEventType.goal,
        MatchCommentaryBank.penaltyGoal(_commentaryCtx(
          playerName: shooter.player.shortName,
          clubName: pp.team.club.shortName,
          playerId: shooter.id,
          isHomeTeam: pp.team.isHome,
          keeperName: gk?.player.shortName ?? '',
          homeScore: _home.goals,
          awayScore: _away.goals,
          playerGoals: shooter.goals,
        )),
        clubId: pp.team.club.id,
        playerId: shooter.id,
        playerName: shooter.player.shortName,
        important: true,
      );
      _reportEvents.add(
        MatchEvent(
          minute: pp.awardMinute,
          type: MatchEventType.goal,
          clubId: pp.team.club.id,
          playerId: shooter.id,
          playerName: shooter.player.shortName,
          text:
              "${pp.awardMinute}' Гол с пенальти: ${shooter.player.shortName} (${pp.team.club.name})",
        ),
      );
      _snapshotDirty = true;
      _beginGoalCelebration(pp.team, shooter);
    } else {
      _emit(
        BeatEventType.save,
        MatchCommentaryBank.penaltyMiss(_commentaryCtx(
          playerName: shooter.player.shortName,
          clubName: pp.team.club.shortName,
          playerId: shooter.id,
          isHomeTeam: pp.team.isHome,
          keeperName: gk?.player.shortName ?? '',
          playerGoals: shooter.goals,
        )),
        clubId: pp.team.club.id,
        playerId: shooter.id,
        playerName: shooter.player.shortName,
      );
      _reportEvents.add(
        MatchEvent(
          minute: pp.awardMinute,
          type: MatchEventType.penaltyMissed,
          clubId: pp.team.club.id,
          playerId: shooter.id,
          playerName: shooter.player.shortName,
          text:
              "${pp.awardMinute}' Незабитый пенальти: ${shooter.player.shortName} (${pp.team.club.name})",
        ),
      );
      if (gk != null && gk.active) {
        _ownerId = gk.id;
        _ownerTeam = pp.opp;
        _lastPossessionTeam = pp.opp;
        _lastTouchTeam = pp.opp;
      } else {
        _ownerId = null;
        _ownerTeam = null;
      }
      _snapshotDirty = true;
    }
  }

  void _awardThrowIn(_CTeam team, double x, double y) {
    final opp = _opponentOf(team);
    final spotX = x.clamp(3.0, 102.0).toDouble();
    final spotY = y <= 34.0 ? 2.4 : 65.6;
    final thrower =
        _nearestActive(
          team,
          spotX,
          spotY,
          includeGk: false,
          excludeId: _manualExcludeId,
        ) ??
        _nearestActive(team, spotX, spotY, includeGk: false) ??
        _nearestActive(team, spotX, spotY);
    if (thrower == null) return;
    final plan = SetPiecePlanner.planThrowIn(
      team: _plannerTeam(team, inPossession: true),
      opp: _plannerTeam(opp, inPossession: false),
      takerId: thrower.id,
      spotX: spotX,
      spotY: spotY,
      seed: state.careerSeed,
      simTime: _simTime,
    );
    _startSetPieceFromPlan(
      plan,
      team,
      opp,
      thrower,
      readyDuration: 0.35,
      kickDuration: 0.20,
    );
    team.possessions++;
    _emit(
      BeatEventType.info,
      'Вбрасывание: ${team.club.shortName} вводит мяч в игру.',
      clubId: team.club.id,
      playerId: thrower.id,
      playerName: thrower.player.shortName,
    );
    _snapshotDirty = true;
  }

  void _awardGoalKick(_CTeam team) {
    final opp = _opponentOf(team);
    final taker = team.activePlayers
            .where((p) => p.slot == 'GK')
            .firstOrNull ??
        _nearestActive(team, team.ownGoalX, 34.0);
    if (taker == null) return;
    final plan = SetPiecePlanner.planGoalKick(
      team: _plannerTeam(team, inPossession: true),
      opp: _plannerTeam(opp, inPossession: false),
      takerId: taker.id,
      seed: state.careerSeed,
      simTime: _simTime,
    );
    _startSetPieceFromPlan(plan, team, opp, taker);
    team.possessions++;
    _emit(
      BeatEventType.info,
      'Удар от ворот: ${team.club.shortName} вводит мяч в игру.',
      clubId: team.club.id,
      playerId: taker.id,
      playerName: taker.player.shortName,
    );
    _snapshotDirty = true;
  }

  void _turnover(
    _CPlayer tackler,
    _CTeam team,
    _CPlayer victim,
  ) {
    final lostTeam = victim.team;
    final victimOwnX = _ownX(lostTeam, victim.x);
    if (victimOwnX < 35) lostTeam.turnoversOwnThird++;
    lostTeam.lastLossAt = _simTime;
    _lastPasserId = null;
    _lastPassTeamId = null;
    _ownerId = tackler.id;
    _ownerTeam = team;
    _lastTouchTeam = team;
    _snapshotDirty = true;
  }

  /// Открытый адресат запроса «Попросить пас»: персонаж впереди владельца,
  /// в пределах адекватной дистанции, с чистым коридором и без офсайда.
  _CPlayer? _manualCalledPassTarget(_CPlayer carrier, _CTeam team) {
    if (!_manualEnabled || _simTime > _manualCallUntil) return null;
    final caller = _manualPlayer();
    if (caller == null || caller.id == carrier.id) return null;
    final d = _dist(carrier.x, carrier.y, caller.x, caller.y);
    if (d < 4.0 || d > 36.0) return null;
    if (team.attackSign * (caller.x - carrier.x) <= 0.0) return null;
    var lane = 99.0;
    var open = 99.0;
    for (final o in _opponentForPassSafety(team)) {
      lane = math.min(
        lane,
        _pointSegmentDistance(o.x, o.y, carrier.x, carrier.y, caller.x, caller.y),
      );
      open = math.min(open, _dist(o.x, o.y, caller.x, caller.y));
    }
    if (lane < 1.1 || open < 1.4) return null;
    final offsideLine = _offsideLineOwn(team, ballOwnX: _ownX(team, carrier.x));
    if (_ownX(team, caller.x) > offsideLine + 0.8) return null;
    return caller;
  }

  void _decideCarrier(_CPlayer p, _CTeam team, _CTeam opp) {
    final goalX = team.goalX;
    final ownProg = _ownX(team, p.x);
    final goalDist = _dist(p.x, p.y, goalX, 34);
    final defenders = opp.activePlayers.where((q) => q.slot != 'GK').toList();
    // Оценка давления и коридора удара — по снимку восприятия владельца
    // (запомненные с шумом позиции), а не по идеальному обзору. Если памяти
    // ещё нет (например, сразу после сценарной расстановки) — фолбэк на реал.
    final perceivedDefs = <({double x, double y})>[];
    for (final d in defenders) {
      final mem = p.perceivedPlayers[d.id];
      if (mem == null) continue;
      final pred = mem.predicted(_simTime, maxLead: 0.5);
      perceivedDefs.add((x: pred.x, y: pred.y));
    }
    final defPositions = perceivedDefs.isNotEmpty
        ? perceivedDefs
        : [for (final d in defenders) (x: d.x, y: d.y)];
    var nearestOpp = double.infinity;
    for (final d in defPositions) {
      final dd = _dist(p.x, p.y, d.x, d.y);
      if (dd < nearestOpp) nearestOpp = dd;
    }
    final laneClear = defPositions.isEmpty
        ? 99.0
        : defPositions
              .map((d) => _pointSegmentDistance(d.x, d.y, p.x, p.y, goalX, 34))
              .reduce(math.min);

    final called = _manualCalledPassTarget(p, team);
    if (called != null) {
      final callDist = _dist(p.x, p.y, called.x, called.y);
      _pass(p, team, called, callDist > 25.0);
      return;
    }

    if (p.slot == 'GK') {
      p.intent = 'goalkeeperDistribute';
      final gkInstr = _instrOf(p, IndividualInstruction.gkDistribution);
      final preferLong = gkInstr?.value == 'long';
      if (preferLong) {
        final best = _bestPass(p, team, opp, safeOnly: false, longOnly: true);
        if (best != null) {
          _pass(p, team, best.receiver, true);
          return;
        }
        _clearBall(p, team);
        return;
      }
      final shortest = gkInstr?.value == 'short';
      final target = _bestPass(
        p,
        team,
        opp,
        safeOnly: true,
        shortOnly: shortest,
      );
      if (target != null) {
        _pass(p, team, target.receiver, target.long);
        return;
      }
      _clearBall(p, team);
      return;
    }

    // Владелец впереди: удар из зоны/штрафной; при открытом створе бьём чаще.
    final shootMore = p.instructions.any(
      (i) => i.type == IndividualInstruction.shootMore,
    );
    final shotChance = ((ownProg - 56) / 40.0).clamp(0.0, 1.0);
    final context = MatchContextModifiers.fromState(
      minute: _minute.toDouble(),
      scoreDiff: team.goals - opp.goals,
    );
    // Utility-решение об ударе (геометрия + навык + контекст счёта/времени).
    if (shouldAttemptShot(
      ownProg: ownProg,
      goalDist: goalDist,
      centralAngleAbs: (p.y - 34).abs(),
      laneClear: laneClear,
      nearestOpp: nearestOpp,
      roll: _stableNoise('shot:${p.id}', _simTime),
      shotChance: shotChance,
      shootMore: shootMore,
      attackDuty: p.duty == PlayerDuty.attack,
      trailingLate: context.trailingLate,
    )) {
      _shoot(p, team, opp, goalDist, laneClear, nearestOpp);
      return;
    }

    // Оценка свободного пространства впереди.
    var spaceAhead = true;
    for (final d in defenders) {
      final dx = (d.x - p.x) * team.attackSign;
      final dy = (d.y - p.y).abs();
      if (dx > 0 && dx < 13 && dy < 4.5) {
        spaceAhead = false;
        break;
      }
    }

    final dribbleMore = _hasInstr(p, IndividualInstruction.dribbleMore);
    final pressure = nearestOpp < (dribbleMore ? 1.8 : 2.8);
    if (spaceAhead && !pressure) {
      // Ведение в свободную зону (с указанием «чаще идти в обыгрыш» —
      // охотнее берём мяч под контроль и идём вперёд даже под лёгким давлением).
      p.intent = 'dribbleForward';
      p.tx = (p.x + team.attackSign * (dribbleMore ? 10.0 : 8.0)).clamp(3.0, 102.0);
      p.ty = (p.y + (34 - p.y) * 0.08).clamp(4.0, 64.0);
      if (p.dribbleTime > 0.5 &&
          _stableNoise('drib:${p.id}', _simTime) < (dribbleMore ? 0.16 : 0.08)) {
        team.dribbles++;
        if (_stableNoise('dribOk:${p.id}', _simTime) < 0.72 + p.attr('dribbling') * 0.2) {
          team.successfulDribbles++;
        }
      }
      return;
    }

    final bestPass = _bestPass(p, team, opp, safeOnly: false);
    final safePass = _bestPass(p, team, opp, safeOnly: true);
    final pass =
        safePass != null &&
            (bestPass == null ||
                !bestPass.safe && safePass.score >= bestPass.score - 1.5)
        ? safePass
        : bestPass;
    if (pressure && ownProg < 35 && (pass == null || !pass.safe)) {
      _clearBall(p, team);
      return;
    }
    if (pass != null) {
      _pass(p, team, pass.receiver, pass.long);
      return;
    }
    // Нет паса — укрываем мяч/уходим в сторону.
    p.intent = 'dribbleForward';
    p.tx = (p.x + team.attackSign * 5.0).clamp(3.0, 102.0);
    p.ty = (p.y + (_stableNoise('evade:${p.id}', _simTime) - 0.5) * 7.0).clamp(
      4.0,
      64.0,
    );
  }

  ({_CPlayer receiver, bool long, bool safe, double score})? _bestPass(
    _CPlayer from,
    _CTeam team,
    _CTeam opp, {
    required bool safeOnly,
    bool longOnly = false,
    bool shortOnly = false,
  }) {
    _CPlayer? best;
    double bestScore = double.negativeInfinity;
    var bestLong = false;
    var bestSafe = false;
    final opponents = _opponentForPassSafety(team);
    for (final r in team.activePlayers) {
      if (r == from || r.slot == 'GK') continue;
      // Решение опирается на снимок восприятия владельца: запомненное
      // (с шумом/задержкой) положение партнёра и соперников, а не идеальный
      // всевидящий обзор.
      final memR = from.perceivedPlayers[r.id];
      final predR = memR?.predicted(_simTime, maxLead: 0.9);
      final rx = predR?.x ?? r.x;
      final ry = predR?.y ?? r.y;
      final d = _dist(from.x, from.y, rx, ry);
      if (d < 4.0 || d > 48.0) continue;
      if (longOnly && d <= 25.0) continue;
      if (shortOnly && d > 25.0) continue;
      if (r.team.attackSign * (rx - from.x) < -16.0) continue;
      var lane = 99.0;
      var open = 99.0;
      for (final o in opponents) {
        final memO = from.perceivedPlayers[o.id];
        // Соперник, которого владелец вообще не видел (вне обзора/памяти),
        // не участвует в оценке коридора — отсюда реальные «слепые» пасы.
        if (memO == null) continue;
        final predO = memO.predicted(_simTime, maxLead: 0.6);
        lane = math.min(
          lane,
          _pointSegmentDistance(predO.x, predO.y, from.x, from.y, rx, ry),
        );
        open = math.min(open, _dist(predO.x, predO.y, rx, ry));
      }
      final forward = team.attackSign * (rx - from.x);
      final safe = lane >= 1.1 && open >= 1.4;
      if (safeOnly && !safe) continue;
      final longPass = d > 25.0;
      final vision = from.attr('vision');
      final offsideLine = _offsideLineOwn(
        team,
        ballOwnX: _ownX(team, from.x),
      );
      final isForward = const {'ST', 'LW', 'RW', 'AM'}.contains(r.slot);
      final context = MatchContextModifiers.fromState(
        minute: _minute.toDouble(),
        scoreDiff: team.goals - opp.goals,
      );
      var score = scorePassCandidate(
        PassScoreInput(
          distance: d,
          forward: forward,
          open: open,
          lane: lane,
          safe: safe,
          fromOwnX: _ownX(team, from.x),
          toOwnX: _ownX(team, rx),
          fromGoalDist: _dist(from.x, from.y, team.goalX, 34.0),
          toGoalDist: _dist(rx, ry, team.goalX, 34.0),
          fromY: from.y,
          toY: ry,
          vision: vision,
          passingStyle: team.plan.passingStyle,
          mentality: team.plan.mentality,
          attackFocus: team.plan.attackFocus,
          inAttackChannel: _inAttackChannel(team, team.plan.attackFocus, ry),
          tempo: team.plan.tempo,
          crossMore: _hasInstr(from, IndividualInstruction.crossMore),
          throughBalls: _hasInstr(from, IndividualInstruction.throughBalls),
          runsBehind: _hasInstr(r, IndividualInstruction.runsBehind),
          fromAttackDuty: from.duty == PlayerDuty.attack,
          fromDefendDuty: from.duty == PlayerDuty.defend,
          cohesion: CohesionEngine.pairLevel(state, from.id, r.id),
          receiverIsCaller:
              r.id == _manualPlayerId && _simTime <= _manualCallUntil,
          callerOpen: lane >= 1.1 && open >= 1.4,
          callerInOffside: _ownX(team, r.x) > offsideLine + 0.8,
        ),
        receiverIsForward: isForward,
      );
      // Контекст счёта/времени: при отставании в концовке чаще ищем
      // обострение и навесы, при ведении — безопасный контроль мяча.
      if (context.crossBias > 0 && longPass && isForward) {
        score += context.crossBias;
      }
      if (context.trailingLate && !safe && forward > 0) {
        score += context.riskBias * 0.5;
      }
      if (context.leadingLate && safe) score += 0.15;
      if (score > bestScore) {
        bestScore = score;
        best = r;
        bestLong = longPass;
        bestSafe = safe;
      }
    }
    if (best == null) return null;
    return (receiver: best, long: bestLong, safe: bestSafe, score: bestScore);
  }

  void _pass(_CPlayer from, _CTeam team, _CPlayer receiver, bool long) {
    _CPlayer? interceptor;
    var bestT = double.infinity;
    var intX = receiver.x;
    var intY = receiver.y;
    final passSkill =
        0.50 * from.attr('passing') +
        0.30 * from.attr('vision') +
        0.20 * from.attr('composure');
    final passSpin =
        (((_stableNoise('passSpin:${from.id}', _simTime) - 0.5) *
                    1.6 *
                    (long ? 1.8 : 0.7))
                .clamp(-2.2, 2.2))
            .toDouble();
    final baseDist = _dist(from.x, from.y, receiver.x, receiver.y);
    final style = _passStyleForDistance(baseDist, long: long);
    final startX = from.x;
    final startY = from.y;
    var targetX = receiver.x.clamp(2.0, 103.0).toDouble();
    var targetY = receiver.y.clamp(2.0, 66.0).toDouble();
    BallKickSpec buildSpec(double tx, double ty) => BallKickSpec(
      style: style,
      startX: startX,
      startY: startY,
      targetX: tx,
      targetY: ty,
      spin: passSpin,
      skill: passSkill,
    );
    BallKickResult solved = BallPhysicsSolver.solveKick(
      buildSpec(targetX, targetY),
    );
    var passTime = solved.duration;
    // Упреждение движущегося приёмника: 3 итерации счёта времени полёта по
    // физическому решателю, ограничение упреждения скоростью бега.
    final leadFactor = (0.55 + 0.30 * from.attr('passing'))
        .clamp(0.55, 0.85)
        .toDouble();
    for (var i = 0; i < 3; i++) {
      final receiverSpeed = math.sqrt(
        receiver.vx * receiver.vx + receiver.vy * receiver.vy,
      );
      final maxLead = receiverSpeed < 0.25
          ? 0.0
          : math.min(24.0, passTime * receiverSpeed * 0.9);
      var leadX = receiver.vx * passTime * leadFactor;
      var leadY = receiver.vy * passTime * leadFactor;
      final leadLength = math.sqrt(leadX * leadX + leadY * leadY);
      if (leadLength > maxLead && leadLength > 1e-9) {
        final scale = maxLead / leadLength;
        leadX *= scale;
        leadY *= scale;
      }
      targetX = (receiver.x + leadX).clamp(2.0, 103.0).toDouble();
      targetY = (receiver.y + leadY).clamp(2.0, 66.0).toDouble();
      solved = BallPhysicsSolver.solveKick(buildSpec(targetX, targetY));
      passTime = solved.duration;
    }
    final pairCohesion = CohesionEngine.pairLevel(state, from.id, receiver.id);
    final passerFactor =
        ((2.6 - 2.6 * passSkill) * (1.0 - 0.10 * pairCohesion))
            .clamp(0.35, 1.55);
    final opponents = _opponentOf(team).activePlayers;
    var pressureDist = 99.0;
    for (final o in opponents) {
      if (o.slot == 'GK') continue;
      final d = _dist(o.x, o.y, from.x, from.y);
      if (d < pressureDist) pressureDist = d;
    }
    final laneTargetX = targetX;
    final laneTargetY = targetY;
    for (final o in opponents) {
      if (o == receiver || o.slot == 'GK') continue;
      final laneDist = _pointSegmentDistance(
        o.x,
        o.y,
        from.x,
        from.y,
        laneTargetX,
        laneTargetY,
      );
      final laneLimit = long ? 1.3 : 1.0;
      if (laneDist > laneLimit) continue;
      final abx = laneTargetX - from.x;
      final aby = laneTargetY - from.y;
      final len2 = abx * abx + aby * aby;
      if (len2 < 1e-6) continue;
      final t = (((o.x - from.x) * abx + (o.y - from.y) * aby) / len2)
          .clamp(0.15, 0.9)
          .toDouble();
      final px = from.x + abx * t;
      final py = from.y + aby * t;
      final dToPoint = _dist(o.x, o.y, px, py);
      final speed = 6.2 + o.attr('pace') * 1.8;
      final timeToPoint = dToPoint / speed + t * 0.05;
      if (timeToPoint >= passTime * 0.55 || timeToPoint >= bestT) continue;
      // Для паса на ход перехват возможен, только если защитник успевает
      // к точке не позже прилёта мяча; длительность полёта — по мячу.
      final ballArrival = t * passTime;
      // Defenders can only intercept if they reach the point before the ball
      // (physics flight time), for both AI and manual passes.
      if (timeToPoint > ballArrival) continue;
      final defenderSkill =
          0.14 +
          o.attr('tackling') * 0.22 +
          o.attr('positioning') * 0.10 +
          o.attr('anticipation') * 0.10 +
          (laneLimit - laneDist) * 0.22;
      final qualityEdge = ((o.team.averageOverall - team.averageOverall) / 40.0)
          .clamp(-0.35, 0.35);
      final interceptChance =
          (defenderSkill * passerFactor * 0.73 * (1 + qualityEdge)).clamp(
            0.02,
            0.62,
          );
      if (_rng.nextDouble() > interceptChance) continue;
      bestT = timeToPoint;
      interceptor = o;
      intX = px;
      intY = py;
    }

    // Оффсайд в момент паса.
    final offsideLine = _offsideLineOwn(team, ballOwnX: _ownX(team, from.x));
    final offside = _ownX(team, receiver.x) > offsideLine + 0.8;
    final passForward = team.attackSign * (targetX - from.x);
    if (passForward > 10.0) team.progressivePasses++;
    if (passForward < 0 && _ownX(team, from.x) < 35.0) {
      team.backwardPassesOwnThird++;
    }
    _lastTouchTeam = team;
    team.passes++;
    if (long) team.longPasses++;
    var misplaced = false;
    if (interceptor == null) {
      final pressureMod = pressureDist < 3.0
          ? 1.0 + (3.0 - pressureDist) / 3.0
          : 1.0;
      // Дождь влияет на игру: мокрый мяч и газон повышают процент брака.
      final weatherMod = _matchWeather == 'rain' ? 1.10 : 1.0;
      // Точность паса сильнее зависит от навыка пасующего (0.74 — уровень
      // уверенного паса): у сильных команд брак падает, у слабых — растёт,
      // что даёт реалистичный разрыв в точности между уровнями составов.
      // Плюс риск из-за восприятия: давно не виденный/плохо разгляденный
      // партнёр повышает шанс брака.
      final memory = from.perceivedPlayers[receiver.id];
      var perceptionRisk = 0.0;
      if (memory == null) {
        perceptionRisk = 0.035;
      } else {
        final age = memory.age(_simTime);
        if (age > MatchBalance.perceptionStaleAge) {
          perceptionRisk +=
              ((age - MatchBalance.perceptionStaleAge) * 0.12)
                  .clamp(0.0, 0.10)
                  .toDouble();
        }
        if (memory.accuracy < 0.50) {
          perceptionRisk += (0.50 - memory.accuracy) * 0.08;
        }
      }
      final misplacedChance =
          (((0.74 - passSkill) * 1.6 * (1.0 - 0.22 * pairCohesion)) +
                  perceptionRisk) *
              pressureMod *
              weatherMod;
      misplaced = _rng.nextDouble() < misplacedChance.clamp(0.0, 0.46);
    }
    final windup = long ? 0.16 : 0.10;
    final action = long ? 'longPass' : 'pass';
    final actionDuration = long ? 0.44 : 0.34;
    if (interceptor != null) {
      final interceptSpec = buildSpec(
        intX.clamp(2.0, 103.0).toDouble(),
        intY.clamp(2.0, 66.0).toDouble(),
      );
      _launchBall(
        team: team,
        spec: interceptSpec,
        kind: 'pass',
        outcome: 'intercept',
        kicker: from,
        receiver: interceptor,
        defender: interceptor,
        isLong: long,
        windup: windup,
        action: action,
        actionDuration: actionDuration,
        actionTargetId: receiver.id,
      );
    } else if (misplaced) {
      final scatterAngle = _rng.nextDouble() * math.pi * 2;
      final scatter = 4.0 + _rng.nextDouble() * 6.0;
      final endX = (targetX + math.cos(scatterAngle) * scatter).clamp(
        2.0,
        103.0,
      );
      final rawEndY = targetY + math.sin(scatterAngle) * scatter;
      final nearTouchline = rawEndY < 10.0 || rawEndY > 58.0;
      final throwIn = rawEndY < 1.5 ||
          rawEndY > 66.5 ||
          (nearTouchline && _rng.nextDouble() < 0.35);
      final endY = throwIn
          ? (rawEndY < 34.0 ? 1.0 : 67.0)
          : rawEndY.clamp(2.0, 66.0);
      _launchBall(
        team: team,
        spec: buildSpec(endX, endY.toDouble()),
        kind: 'pass',
        outcome: throwIn ? 'throwin' : 'loose',
        kicker: from,
        isLong: long,
        windup: windup,
        action: action,
        actionDuration: actionDuration,
        actionTargetId: receiver.id,
      );
    } else {
      // Активный офсайд: флаг поднимается при пасе, а свисток — только если
      // игрок в офсайде реально коснётся мяча/вмешается в эпизод.
      _launchBall(
        team: team,
        spec: buildSpec(targetX, targetY),
        kind: 'pass',
        outcome: 'receive',
        kicker: from,
        receiver: receiver,
        isLong: long,
        offside: offside,
        windup: windup,
        action: action,
        actionDuration: actionDuration,
        actionTargetId: receiver.id,
      );
      receiver.tx = targetX;
      receiver.ty = targetY;
      receiver.intent = 'runOntoBall';
    }
    _emit(
      BeatEventType.commentary,
      long
          ? '${from.player.shortName} (${team.club.shortName}) отдаёт длинную передачу вперёд.'
          : '${from.player.shortName} (${team.club.shortName}) отдаёт короткий пас.',
      clubId: team.club.id,
      playerId: from.id,
      playerName: from.player.shortName,
    );
    _snapshotDirty = true;
  }

  void _clearBall(_CPlayer from, _CTeam team) {
    final targetX = (from.x + team.attackSign * 38.0).clamp(5.0, 100.0);
    final targetY =
        (34 + (_stableNoise('clear:${from.id}', _simTime) - 0.5) * 35.0).clamp(
          8.0,
          60.0,
        );
    final startX = from.x;
    final startY = from.y;
    _lastPasserId = null;
    _lastPassTeamId = null;
    _lastTouchTeam = team;
    _ownerId = null;
    _ownerTeam = team;
    final spin = (_stableNoise('clearSpin:${from.id}', _simTime) - 0.5) * 1.4;
    _launchBall(
      team: team,
      spec: BallKickSpec(
        style: BallKickStyle.clear,
        startX: startX,
        startY: startY,
        targetX: targetX,
        targetY: targetY,
        targetZ: 0.11,
        spin: spin,
        skill: 0.6,
      ),
      kind: 'clear',
      outcome: 'loose',
      kicker: from,
      windup: 0.14,
      action: 'clear',
      actionDuration: 0.40,
    );
    from.intent = 'clear';
    _emit(
      BeatEventType.commentary,
      '${from.player.shortName} (${team.club.shortName}) выносит мяч вперёд.',
      clubId: team.club.id,
      playerId: from.id,
      playerName: from.player.shortName,
    );
  }

  void _shoot(
    _CPlayer shooter,
    _CTeam team,
    _CTeam opp,
    double goalDist,
    double laneClear,
    double nearestOpp, {
    double? aim,
    double? power,
    double windup = 0.16,
    bool applyAction = true,
  }) {
    final goalX = team.goalX;
    final finishing =
        0.65 * shooter.attr('finishing') + 0.35 * shooter.attr('composure');
    final gk = opp.activePlayers.firstWhere(
      (p) => p.slot == 'GK',
      orElse: () => opp.activePlayers.first,
    );
    final gkLineDist = (gk.x - goalX).abs();
    final gkToGoal = _dist(gk.x, gk.y, goalX, 34.0);
    final gkInPosition = gkLineDist <= 10.0 && gkToGoal <= 15.0;
    final gkCoverage = gkInPosition
        ? ((1.0 - (gkToGoal / 15.0)) * (1.0 - ((gk.y - 34.0).abs() / 16.0)))
              .clamp(0.15, 1.0)
        : 0.0;
    final qualityEdge = ((team.averageOverall - opp.averageOverall) / 65.0)
        .clamp(-0.32, 0.32);
    final manualAim = aim?.clamp(-1.0, 1.0).toDouble();
    final manualPower = power?.clamp(0.0, 1.0).toDouble();
    final isManual = manualAim != null;
    final power01 = manualPower ?? 0.75;
    final aimedY =
        manualAim == null ? null : 34.0 + manualAim * manualAimHalfRange;
    final manualWide = aimedY != null && (aimedY - 34.0).abs() > 3.66;
    final goalY = aimedY != null
        ? aimedY.clamp(20.0, 48.0).toDouble()
        : (34 + (_stableNoise('shotY:${shooter.id}', _simTime) - 0.5) * 9.0)
            .clamp(27.5, 40.5);
    final shotSpeed = isManual
        ? (20.0 + 14.0 * power01).toDouble()
        : (24.0 + math.max(6.0, goalDist) * 0.25)
              .clamp(24.0, 32.0)
              .toDouble();
    final targetGoalDist = _dist(shooter.x, shooter.y, goalX, goalY);
    final central = isManual ? (shooter.y - goalY).abs() : (shooter.y - 34.0).abs();
    final angleFactor = (1.0 - (central / 34.0)).clamp(0.2, 1.0);
    final distanceFactor = (1.0 - ((isManual ? targetGoalDist : goalDist) / 40.0))
        .clamp(0.0, 1.0);
    // Для ручного удара вратарь закрывает створ относительно выбранной точки
    // прицела, а не центра ворот: дальний от него угол сложнее спасти.
    final keeperSkill = (0.55 * gk.attr('reflexes') +
            0.45 * gk.attr('positioning'))
        .clamp(0.0, 1.0)
        .toDouble();
    final manualDiveReach = ((1.15 + 1.30 * keeperSkill) *
            (1.10 - 0.25 * power01))
        .clamp(0.6, 2.8)
        .toDouble();
    final gkAimCoverage = isManual && aimedY != null && gkInPosition
        ? (1.0 - ((aimedY - gk.y).abs() / (manualDiveReach + 0.75)))
              .clamp(0.05, 1.0)
              .toDouble()
        : 0.0;
    final effectiveGkCoverage = isManual ? gkAimCoverage : gkCoverage;
    var aimLaneClear = 99.0;
    if (isManual) {
      for (final d in opp.activePlayers) {
        if (d.slot == 'GK') continue;
        aimLaneClear = math.min(
          aimLaneClear,
          _pointSegmentDistance(d.x, d.y, shooter.x, shooter.y, goalX, goalY),
        );
      }
    }
    final effectiveLaneClear = isManual ? aimLaneClear : laneClear;
    final powerFactor = isManual ? 0.82 + 0.32 * power01 : 1.0;
    final aimOpenBonus = isManual
        ? 1.0 +
              (1.0 - gkAimCoverage) * (0.20 + 0.80 * distanceFactor)
        : 1.0;
    final manualBoost = isManual
        ? 1.10 + 0.90 * distanceFactor * distanceFactor
        : 1.0;
    final distanceShape = isManual
        ? math.pow(distanceFactor, 2.2).toDouble()
        : distanceFactor;
    final xg = (((0.04 +
                        0.24 *
                            angleFactor *
                            distanceShape *
                            (0.30 + finishing * 1.10) *
                            (effectiveLaneClear >= 2.5 ? 1.0 : 0.72)) *
                    aimOpenBonus *
                    manualBoost *
                    (1 + qualityEdge)) *
                powerFactor)
        .clamp(0.015, 0.60);
    team.shots++;
    team.xg += xg;
    final channel = channelForY(shooter.y / 68.0);
    team.shotsByChannel.update(channel, (v) => v + 1, ifAbsent: () => 1);
    // Геометрия блока/сейва.
    _CPlayer? blocker;
    var bestBlock = 99.0;
    final blockRadius = isManual ? 1.45 : 2.4;
    for (final d in opp.activePlayers) {
      if (d.slot == 'GK') continue;
      final clearance = _pointSegmentDistance(
        d.x,
        d.y,
        shooter.x,
        shooter.y,
        goalX,
        goalY,
      );
      final along =
          ((d.x - shooter.x) * (goalX - shooter.x) +
              (d.y - shooter.y) * (goalY - shooter.y)) /
          math.max(
            1.0,
            (goalX - shooter.x) * (goalX - shooter.x) +
                (goalY - shooter.y) * (goalY - shooter.y),
          );
      if (along < 0.08 || along > 0.94) continue;
      final timeToBlock = clearance / (6.0 + d.attr('pace') * 2.0);
      final ballTime = isManual
          ? targetGoalDist / shotSpeed * along
          : goalDist / 26.0 * along;
      if (clearance < blockRadius &&
          timeToBlock < ballTime &&
          clearance < bestBlock) {
        bestBlock = clearance;
        blocker = d;
      }
    }
    final shotEventText = MatchCommentaryBank.text(
      MatchCommentaryType.shot,
      _commentaryCtx(
        playerName: shooter.player.shortName,
        clubName: team.club.shortName,
        playerId: shooter.id,
        isHomeTeam: team.isHome,
        playerGoals: shooter.goals,
        extra: xg.toStringAsFixed(2),
      ),
    );
    _emit(
      BeatEventType.commentary,
      shotEventText,
      clubId: team.club.id,
      playerId: shooter.id,
      playerName: shooter.player.shortName,
    );
    _lastTouchTeam = team;
    shooter.intent = 'shoot';
    final shotSpin =
        (((_stableNoise('shotSpin:${shooter.id}', _simTime) - 0.5) * 5.0)
                .clamp(-2.5, 2.5) *
            (shooter.attr('technique') > 0.45 ? 1.0 : 0.65) *
            (isManual ? 0.35 : 1.0))
            .toDouble();
    final shotSkill = 0.5 * shooter.attr('finishing') +
        0.3 * shooter.attr('technique') +
        0.2 * shooter.attr('composure');
    void launchShot({
      required double endX,
      required double endY,
      required double targetZ,
      required String outcome,
      required String woodwork,
      required double spinScale,
      _CPlayer? defender,
    }) {
      _launchBall(
        team: team,
        spec: BallKickSpec(
          style: BallKickStyle.shot,
          startX: shooter.x,
          startY: shooter.y,
          targetX: endX,
          targetY: endY,
          targetZ: targetZ,
          spin: shotSpin * spinScale,
          skill: shotSkill,
          speed: shotSpeed,
        ),
        kind: 'shot',
        outcome: outcome,
        kicker: shooter,
        defender: defender,
        windup: applyAction ? windup : 0.0,
        action: applyAction ? 'shot' : null,
        actionDuration: 0.48,
        woodwork: woodwork,
      );
    }

    final blockChance = isManual && blocker != null
        ? (0.88 - 0.38 * (bestBlock / blockRadius).clamp(0.0, 1.0))
            .clamp(0.25, 0.85)
        : 0.72;
    if (blocker != null && _rng.nextDouble() < blockChance) {
      launchShot(
        endX: blocker.x,
        endY: blocker.y,
        targetZ: 0.85,
        outcome: 'block',
        woodwork: '',
        spinScale: 0.4,
        defender: blocker,
      );
    } else {
      String outcome;
      var woodwork = '';
      var endX = goalX;
      var endY = goalY;
      var targetZ = 1.1;
      _CPlayer? flightDefender = blocker;
      final pOnTarget = isManual
          ? (0.72 + finishing * 0.22 + power01 * 0.05 - goalDist * 0.004)
              .clamp(0.55, 0.97)
          : (0.29 - goalDist * 0.003 + finishing * 0.33).clamp(0.19, 0.78);
      final roll = _rng.nextDouble();
      if (!manualWide && roll < pOnTarget) {
        team.shotsOnTarget++;
        if (!gkInPosition) {
          // Вратарь вне створа — удар в пустые ворота.
          outcome = 'goal';
        } else {
          final saveAbility =
              (0.18 +
                      gk.attr('reflexes') * 0.44 +
                      gk.attr('positioning') * 0.34)
                  .clamp(0.25, 0.94);
          final effectiveSave = isManual
              ? (saveAbility * effectiveGkCoverage).clamp(0.02, 0.93)
              : (saveAbility * (0.58 + 0.42 * gkCoverage))
                    .clamp(0.2, 0.93);
          final keeperFactor = isManual
              ? (1.45 - 1.35 * effectiveSave).clamp(0.35, 1.40)
              : (1.55 - 0.82 * effectiveSave).clamp(0.78, 1.22);
          final pGoal = ((xg / pOnTarget) * keeperFactor)
              .clamp(0.04, isManual ? 0.88 : 0.84);
          if (_rng.nextDouble() < pGoal) {
            outcome = 'goal';
          } else {
            final catchProb = (0.42 + effectiveSave * 0.22).clamp(0.3, 0.72);
            outcome = _rng.nextDouble() < catchProb ? 'save' : 'parry';
          }
        }
      } else {
        outcome = !manualWide &&
                blocker != null &&
                _rng.nextDouble() < 0.35
            ? 'block'
            : 'miss';
      }
      if (outcome == 'block') {
        if (flightDefender != null) {
          endX = flightDefender.x;
          endY = flightDefender.y;
          targetZ = 0.85;
        } else {
          outcome = 'miss';
        }
      }
      if (outcome == 'save') {
        if (isManual && aimedY != null) {
          // Мяч идёт по линии прицела в пределах броска вратаря, а не
          // телепортируется в его текущие координаты.
          final reach = (aimedY - gk.y).clamp(-manualDiveReach, manualDiveReach);
          endX = gk.x;
          endY = (gk.y + reach).clamp(20.0, 48.0).toDouble();
        } else {
          endX = gk.x;
          endY = gk.y;
        }
        targetZ = 1.1;
      } else if (outcome == 'parry') {
        if (isManual && aimedY != null) {
          final reach = manualDiveReach * 1.15;
          final offset = ((aimedY - gk.y).clamp(-reach, reach) +
                  (_stableNoise('parry:${shooter.id}', _simTime) - 0.5) * 1.4)
              .toDouble();
          endX = goalX == 105.0 ? goalX - 5.0 : goalX + 5.0;
          endY = (gk.y + offset).clamp(20.0, 48.0).toDouble();
        } else {
          endX = goalX == 105.0 ? goalX - 5.5 : goalX + 5.5;
          endY =
              (34.0 +
                      (_stableNoise('parry:${shooter.id}', _simTime) - 0.5) *
                          12.0)
                  .clamp(24.0, 44.0);
        }
        targetZ = 0.9;
      } else if (outcome == 'miss') {
        if (isManual) {
          final off = goalY - 34.0;
          if (manualWide && off.abs() <= 4.25) {
            woodwork = off < 0 ? 'postLeft' : 'postRight';
            endX = goalX;
            endY = 34.0 + (off < 0 ? -3.66 : 3.66);
            targetZ = 0.55;
          } else if (manualWide) {
            endX = goalX == 105.0 ? 104.7 : 0.3;
            endY = goalY.clamp(20.0, 48.0).toDouble();
            targetZ = 0.75;
          } else {
            endX = goalX == 105.0 ? 104.7 : 0.3;
            endY = 34.0 + (off >= 0 ? 5.2 : -5.2);
            targetZ = 2.8;
          }
        } else {
          final rollWoodwork = _stableNoise(
            'woodwork:${shooter.id}',
            _simTime + goalDist * 0.01,
          );
          if (rollWoodwork < 0.24) {
            final side =
                _stableNoise('woodworkSide:${shooter.id}', _simTime) < 0.5
                ? -1.0
                : 1.0;
            final isBar =
                _stableNoise('woodworkBar:${shooter.id}', _simTime) < 0.34;
            endX = goalX;
            if (isBar) {
              woodwork = 'bar';
              endY = goalY.clamp(31.4, 36.6).toDouble();
              targetZ = 2.44;
            } else {
              woodwork = side < 0 ? 'postLeft' : 'postRight';
              endY = 34.0 + side * 3.66;
              targetZ = 0.55;
            }
          } else {
            endX = goalX == 105.0 ? 104.7 : 0.3;
            endY = goalY >= 34.0 ? 43.0 : 25.0;
            targetZ = 2.8;
          }
        }
      }
      launchShot(
        endX: endX,
        endY: endY,
        targetZ: targetZ,
        outcome: outcome,
        woodwork: woodwork,
        spinScale: 1.0,
        defender: flightDefender,
      );
    }
    _snapshotDirty = true;
  }

  void _updateFlight() {
    final f = _flight!;
    if (_simTime < f.releaseTime) {
      // Windup: ball stays at the kicker's foot until the contact moment.
      return;
    }
    if (_ownerId == f.passer?.id || _ownerId == f.shooter?.id) {
      _ownerId = null;
      if (f.kind == 'pass' &&
          f.outcome != 'receive' &&
          f.outcome != 'offside') {
        _ownerTeam = null;
      } else {
        _ownerTeam = f.team;
      }
    }
    if (f.lastUpdateSim < f.releaseTime - 1e-6) {
      f.lastUpdateSim = f.releaseTime;
    }
    var remaining = _simTime - f.lastUpdateSim;
    var state = f.current;
    while (remaining > 1e-9) {
      final stepDt = math.min(BallPhysicsSolver.fixedStep, remaining);
      state = BallPhysicsSolver.stepForStyle(state, stepDt, f.style);
      remaining -= stepDt;
    }
    f.current = state;
    f.lastUpdateSim = _simTime;
    _ballX = state.x;
    _ballY = state.y;
    if (_simTime >= f.endTime - 1e-6) {
      f.current = f.finalState;
      _ballX = f.finalState.x;
      _ballY = f.finalState.y;
      _resolveFlight(f);
    }
  }

  void _resolveFlight(_CFlight f) {
    _flight = null;
    // Passes/clearances are solved with simplified physics and can overshoot
    // the solver target. Never leave the ball outside the pitch with no
    // restart: resolve it as a throw-in, corner or goal kick right away.
    if (f.kind != 'shot' &&
        (f.finalState.x < 0.0 ||
            f.finalState.x > 105.0 ||
            f.finalState.y < 0.0 ||
            f.finalState.y > 68.0)) {
      final lastTeam = f.team ?? _lastTouchTeam ?? _lastPossessionTeam ?? _home;
      _awardOutOfBoundsRestart(f.finalState.x, f.finalState.y, lastTeam);
      return;
    }
    _ballX = f.finalState.x;
    _ballY = f.finalState.y;
    final flightVx = f.finalState.vx;
    final flightVy = f.finalState.vy;
    final flightVz = f.finalState.vz;
    _looseVx = 0;
    _looseVy = 0;
    _looseZ = 0;
    _looseVz = 0;
    if (f.kind == 'pass') {
      if (f.outcome == 'intercept' && f.receiver != null) {
        final team = f.receiver!.team;
        // Длинный пас/навес в штрафную, перехваченный защитником в своей
        // штрафной, нередко срезается за лицевую — угловой у атакующих.
        if (f.isLong &&
            f.team != null &&
            _ownX(team, f.endX) < 16.5 &&
            (f.endY - 34.0).abs() <= 20.0 &&
            _rng.nextDouble() < 0.97) {
          _awardCorner(f.team!);
          return;
        }
        team.interceptions++;
        if (f.team != null) f.team!.lastLossAt = _simTime;
        if (f.team != null && _ownX(f.team!, f.endX) < 35) {
          f.team!.turnoversOwnThird++;
        }
        _lastPasserId = null;
        _ownerId = f.receiver!.id;
        _ownerTeam = team;
        _lastTouchTeam = team;
        _startReceptionAction(f.receiver!, f.finalState.z);
        _emit(
          BeatEventType.turnover,
          '${f.receiver!.player.shortName} (${team.club.shortName}) перехватывает передачу.',
          clubId: team.club.id,
          playerId: f.receiver!.id,
          playerName: f.receiver!.player.shortName,
        );
        _snapshotDirty = true;
        return;
      }
      if (f.team != null) {
        if (f.outcome == 'throwin') {
          final opp = _opponentOf(f.team!);
          _awardThrowIn(opp, f.endX, f.endY);
          return;
        }
        if (f.outcome == 'offside') {
          final opp = _opponentOf(f.team!);
          _emit(
            BeatEventType.info,
            MatchCommentaryBank.offside(_commentaryCtx(
              playerName: f.receiver?.player.shortName ?? '',
              clubName: f.team!.club.shortName,
              playerId: f.receiver?.id ?? '',
              isHomeTeam: f.team!.isHome,
            )),
            clubId: opp.club.id,
          );
          _ownerId = null;
          _ownerTeam = null;
          _ballX = f.endX.clamp(4.0, 101.0).toDouble();
          _ballY = f.endY.clamp(3.0, 65.0).toDouble();
          _awardFreeKick(opp, _ballX, _ballY);
          _snapshotDirty = true;
          return;
        }
        if (f.outcome == 'loose') {
          f.team!.lastLossAt = _simTime;
          if (_ownX(f.team!, f.startX) < 35) f.team!.turnoversOwnThird++;
          _lastPasserId = null;
          _ownerId = null;
          _ownerTeam = null;
          _ballX = f.endX;
          _ballY = f.endY;
          _looseVx = flightVx * 0.45;
          _looseVy = flightVy * 0.45;
          _looseZ = f.finalState.z.clamp(0.11, 3.0).toDouble();
          _looseVz = flightVz * 0.35;
          _emit(
            BeatEventType.commentary,
            '${f.team!.club.shortName}: неточная передача, мяч свободен.',
            clubId: f.team!.club.id,
          );
          _snapshotDirty = true;
          return;
        }
        // Goalkeeper claims a long/through pass into his penalty area.
        if (f.receiver != null &&
            f.receiver!.active &&
            (f.isLong ||
                _dist(f.startX, f.startY, f.endX, f.endY) > 25.0)) {
          final opp = _opponentOf(f.team!);
          final gk = opp.activePlayers
              .where((p) => p.slot == 'GK')
              .firstOrNull;
          if (gk != null &&
              _dist(f.endX, f.endY, opp.ownGoalX, 34.0) <= 16.5 &&
              (f.endY - 34.0).abs() <= 20.0 &&
              f.finalState.z <= MatchBalance.gkClaimHeight &&
              _dist(gk.x, gk.y, f.endX, f.endY) <= MatchBalance.gkClaimRadius) {
            _ownerId = gk.id;
            _ownerTeam = opp;
            _lastPasserId = null;
            _lastTouchTeam = opp;
            gk.intent = 'claimBall';
            opp.gkClaims++;
            var contested = false;
            for (final a in f.team!.activePlayers) {
              if (_dist(a.x, a.y, f.endX, f.endY) <= 2.0) {
                contested = true;
                break;
              }
            }
            _startAction(
              gk,
              contested && f.finalState.z > 1.2 ? 'gkPunch' : 'catch',
              0.52,
              windup: 0.05,
            );
            _emit(
              BeatEventType.commentary,
              '${gk.player.shortName} (${opp.club.shortName}) выходит из ворот и забирает мяч.',
              clubId: opp.club.id,
              playerId: gk.id,
              playerName: gk.player.shortName,
            );
            _snapshotDirty = true;
            return;
          }
        }
        if (f.receiver != null && f.receiver!.active) {
          final receiver = f.receiver!;
          final receiverDistance = _dist(
            receiver.x,
            receiver.y,
            f.endX,
            f.endY,
          );
          if (receiverDistance > 2.5) {
            // Receiver did not reach the meeting point: the ball stays live
            // instead of snapping to the player.
            if (f.offside && f.team != null) {
              _pendingOffside = _PendingOffside(
                team: f.team!,
                playerId: receiver.id,
                playerName: receiver.player.shortName,
                spotX: f.endX,
                spotY: f.endY,
                createdSim: _simTime,
              );
            }
            _ownerId = null;
            _ownerTeam = f.team;
            _lastPasserId = null;
            _ballX = f.endX;
            _ballY = f.endY;
            _looseVx = flightVx * 0.55;
            _looseVy = flightVy * 0.55;
            _looseZ = f.finalState.z;
            _looseVz = flightVz;
            _lastTouchTeam = f.team;
            _snapshotDirty = true;
            return;
          }
          // Верховая дуэль: на мяче выше 1.6 м ближайший соперник может
          // выиграть прыжок/игру головой (heading/strength/jumping + тайминг).
          if (f.finalState.z > 1.6 && f.kind == 'pass') {
            _CPlayer? challenger;
            var challengeDist = 3.2;
            for (final o in _opponentOf(f.team!).activePlayers) {
              if (o.slot == 'GK') continue;
              final d = _dist(o.x, o.y, f.endX, f.endY);
              if (d < challengeDist) {
                challengeDist = d;
                challenger = o;
              }
            }
            if (challenger != null) {
              final recTiming = (1.0 - receiverDistance / 3.5)
                  .clamp(0.0, 1.0)
                  .toDouble();
              final challTiming = (1.0 - challengeDist / 3.5)
                  .clamp(0.0, 1.0)
                  .toDouble();
              final duel = resolveAerialDuel(
                headingA: receiver.attr('heading'),
                strengthA: receiver.attr('strength'),
                jumpingA: receiver.attr('jumping'),
                timingA: recTiming,
                headingB: challenger.attr('heading'),
                strengthB: challenger.attr('strength'),
                jumpingB: challenger.attr('jumping'),
                timingB: challTiming,
                ballVx: flightVx,
                ballVy: flightVy,
                roll: _stableNoise(
                  'aerial:${receiver.id}:${challenger.id}',
                  _simTime,
                ),
              );
              receiver.team.aerialDuels++;
              challenger.team.aerialDuels++;
              if (duel.winner == 1) {
                receiver.team.aerialWon++;
              } else {
                if (duel.winner == -1) {
                  challenger.team.aerialWon++;
                }
                // Защитник выиграл верховую борьбу в своей штрафной и
                // выбил мяч за лицевую — угловой у атакующих.
                final defTeam = challenger.team;
                final inOwnBox = duel.winner == -1 &&
                    _ownX(defTeam, f.endX) < 16.5 &&
                    (f.endY - 34.0).abs() <= 20.0;
                if (inOwnBox &&
                    _stableNoise(
                          'aerialCorner:${challenger.id}',
                          _simTime,
                        ) <
                        0.58) {
                  _emit(
                    BeatEventType.commentary,
                    '${challenger.player.shortName} (${defTeam.club.shortName}) выбивает мяч за лицевую — угловой.',
                    clubId: defTeam.club.id,
                    playerId: challenger.id,
                    playerName: challenger.player.shortName,
                  );
                  _awardCorner(f.team!);
                  return;
                }
                _ownerId = null;
                _ownerTeam = null;
                _lastPasserId = null;
                _lastTouchTeam =
                    duel.winner == -1 ? challenger.team : f.team;
                _ballX = f.endX;
                _ballY = f.endY;
                _looseVx = duel.flickVx;
                _looseVy = duel.flickVy;
                _looseZ = 1.5;
                _looseVz = duel.flickVz;
                _loosePickupCooldownUntil = _simTime + 0.18;
                _startAction(receiver, 'jumpHeader', 0.46, windup: 0.10);
                _startAction(challenger, 'jumpHeader', 0.46, windup: 0.10);
                receiver.team.secondBalls++;
                _emit(
                  BeatEventType.commentary,
                  duel.winner == -1
                      ? '${challenger.player.shortName} (${challenger.team.club.shortName}) выигрывает верховую борьбу в штрафной.'
                      : '${receiver.player.shortName} и ${challenger.player.shortName} сталкиваются в воздухе — мяч свободен.',
                  clubId: (duel.winner == -1 ? challenger.team : receiver.team).club.id,
                  playerId: challenger.id,
                  playerName: challenger.player.shortName,
                );
                _snapshotDirty = true;
                return;
              }
            }
          }
          // Активный офсайд: игрок в офсайде добрался до мяча/выиграл
          // верховую дуэль — только теперь фиксируем нарушение.
          if (f.offside && f.team != null) {
            _callOffside(
              f.team!,
              receiver.id,
              receiver.player.shortName,
              f.endX,
              f.endY,
            );
            return;
          }
          _CPlayer? marker;
          // Тип приёма зависит от высоты мяча: низом — первое касание,
          // на высоте груди — chestControl, выше — прыжок и игра головой.
          _startReceptionAction(receiver, f.finalState.z);
          var bestD = 2.6;
          for (final o in _opponentOf(f.team!).activePlayers) {
            if (o.slot == 'GK') continue;
            final d = _dist(o.x, o.y, receiver.x, receiver.y);
            if (d < bestD) {
              bestD = d;
              marker = o;
            }
          }
          if (marker != null) {
            final control =
                0.55 * receiver.attr('dribbling') +
                0.25 * receiver.attr('strength') +
                0.20 * receiver.attr('composure');
            final pressure =
                0.55 * marker.attr('tackling') +
                0.25 * marker.attr('strength') +
                0.20 * marker.attr('positioning');
            final lossChance = ((pressure - control) * 1.6 + 0.02).clamp(
              0.01,
              0.55,
            );
            if (_rng.nextDouble() < lossChance) {
              if (f.isLong &&
                  _ownX(receiver.team, receiver.x) < 16.5 &&
                  _stableNoise('crossCorner:${receiver.id}', _simTime) < 0.78) {
                _awardCorner(f.team!);
                return;
              }
              if (_ownX(receiver.team, receiver.x) < 35) {
                receiver.team.turnoversOwnThird++;
              }
              receiver.team.lastLossAt = _simTime;
              _lastPasserId = null;
              _ownerId = marker.id;
              _ownerTeam = marker.team;
              _lastTouchTeam = marker.team;
              marker.intent = 'tackleWin';
              final slideIntercept =
                  _stableNoise('slideInt:${marker.id}', _simTime) < 0.30;
              _startAction(
                marker,
                slideIntercept ? 'slide' : 'tackle',
                slideIntercept ? 0.46 : 0.42,
              );
              _emit(
                BeatEventType.turnover,
                '${marker.player.shortName} (${marker.team.club.shortName}) отбирает мяч у ${receiver.player.shortName} (${receiver.team.club.shortName}) после передачи.',
                clubId: marker.team.club.id,
                playerId: marker.id,
                playerName: marker.player.shortName,
              );
              _snapshotDirty = true;
              return;
            }
          }
        }
        f.team!.completedPasses++;
        if (f.endX - f.startX != 0 && f.team!.completedLongPasses >= 0) {
          if (_dist(f.startX, f.startY, f.endX, f.endY) > 25) {
            f.team!.completedLongPasses++;
          }
        }
        if (f.receiver != null && f.receiver!.active) {
          _ownerId = f.receiver!.id;
          _ownerTeam = f.team;
          _lastTouchTeam = f.team;
          f.receiver!.intent = 'receive';
          _lastPasserId = f.passer?.id;
          _lastPassTeamId = f.team?.club.id;
          _lastPassSim = _simTime;
          _snapshotDirty = true;
        }
        return;
      }
      return;
    }
    if (f.kind == 'clear') {
      _ownerId = null;
      _ownerTeam = f.team;
      _ballX = f.endX;
      _ballY = f.endY;
      _looseVx = flightVx * 0.72;
      _looseVy = flightVy * 0.72;
      _looseZ = f.finalState.z;
      _looseVz = flightVz;
      _lastTouchTeam = f.team;
      _snapshotDirty = true;
      return;
    }
    // Удар.
    final team = f.team!;
    final shooter = f.shooter!;
    if (f.outcome == 'goal') {
      team.goals++;
      if (team.isHome) {
        _home.goals = team.goals;
      } else {
        _away.goals = team.goals;
      }
      shooter.goals++;
      // Ассист — автор последнего успешного паса партнёру, а не ближайший игрок.
      final lastPasser = (_lastPasserId != null &&
              _lastPassTeamId == team.club.id &&
              _simTime - _lastPassSim <= 14.0)
          ? _findPlayer(_lastPasserId!)
          : null;
      final assist = (lastPasser != null && lastPasser.id != shooter.id)
          ? lastPasser
          : null;
      if (assist != null) assist.assists++;
      _emit(
        BeatEventType.goal,
        MatchCommentaryBank.goal(_commentaryCtx(
          playerName: shooter.player.shortName,
          clubName: team.club.shortName,
          assistName: assist?.player.shortName ?? '',
          playerId: shooter.id,
          isHomeTeam: team.isHome,
          homeScore: _home.goals,
          awayScore: _away.goals,
          playerGoals: shooter.goals,
        )),
        clubId: team.club.id,
        playerId: shooter.id,
        playerName: shooter.player.shortName,
        important: true,
      );
      _reportEvents.add(
        MatchEvent(
          minute: _minute,
          type: MatchEventType.goal,
          clubId: team.club.id,
          playerId: shooter.id,
          playerName: shooter.player.shortName,
          assistPlayerId: assist?.id,
          assistName: assist?.player.shortName,
          text:
              "$_minute' ГОЛ! ${shooter.player.shortName} (${team.club.name})",
        ),
      );
      _beginGoalCelebration(team, shooter);
      return;
    }
    if (f.outcome == 'save') {
      final opp = _opponentOf(team);
      final gk = opp.activePlayers.firstWhere(
        (p) => p.slot == 'GK',
        orElse: () => opp.activePlayers.first,
      );
      _emit(
        BeatEventType.save,
        MatchCommentaryBank.save(_commentaryCtx(
          playerName: shooter.player.shortName,
          clubName: team.club.shortName,
          keeperName: gk.player.shortName,
          playerId: shooter.id,
          isHomeTeam: team.isHome,
          playerGoals: shooter.goals,
        )),
        clubId: team.club.id,
        playerId: shooter.id,
        playerName: shooter.player.shortName,
      );
      _ownerId = gk.id;
      _ownerTeam = opp;
      _lastTouchTeam = opp;
      gk.intent = 'goalkeeperSave';
      _startAction(
        gk,
        f.finalState.z > 1.3 ? 'gkDiveHigh' : 'gkDiveLow',
        0.62,
        windup: 0.05,
      );
      _snapshotDirty = true;
      return;
    }
    if (f.outcome == 'parry') {
      final opp = _opponentOf(team);
      final gk = opp.activePlayers.firstWhere(
        (p) => p.slot == 'GK',
        orElse: () => opp.activePlayers.first,
      );
      _emit(
        BeatEventType.save,
        MatchCommentaryBank.save(_commentaryCtx(
          playerName: shooter.player.shortName,
          clubName: team.club.shortName,
          keeperName: gk.player.shortName,
          playerId: shooter.id,
          isHomeTeam: team.isHome,
          playerGoals: shooter.goals,
          extra: 'parry',
        )),
        clubId: team.club.id,
        playerId: shooter.id,
        playerName: shooter.player.shortName,
      );
      _startAction(gk, 'gkPunch', 0.55, windup: 0.05);
      _lastTouchTeam = opp;
      // Чаще отбиваем мяч на угловой: вместе с ростом числа ударов это
      // выводит угловые к реалистичным 8–11 за матч.
      if (_rng.nextDouble() < 0.99) {
        _awardCorner(team);
        return;
      }
      _ownerId = null;
      _ownerTeam = null;
      _ballX = f.endX;
      _ballY = f.endY;
      // Parried ball drops back into play away from the goal.
      final awayDir = team.goalX == 105.0 ? -1.0 : 1.0;
      final bounceSpeed = (flightVx.abs() * 0.30)
          .clamp(2.4, 7.0)
          .toDouble();
      _looseVx = awayDir * bounceSpeed;
      _looseVy = (_stableNoise('parry:${f.shooter?.id ?? ''}', _simTime) - 0.5) * 6.0;
      _looseZ = 0.8;
      _looseVz = 1.6;
      _snapshotDirty = true;
      return;
    }
    if (f.outcome == 'block') {
      final blocker = f.defender;
      _lastTouchTeam = blocker?.team ?? _opponentOf(team);
      if (blocker != null &&
          blocker.active &&
          _stableNoise('handball:${blocker.id}', _simTime) < 0.003) {
        // Handball in the penalty area is a penalty, elsewhere a free kick.
        final defTeam = blocker.team;
        defTeam.fouls++;
        _emit(
          BeatEventType.foul,
          '${blocker.player.shortName} (${defTeam.club.shortName}) сыграл рукой.',
          clubId: defTeam.club.id,
          playerId: blocker.id,
          playerName: blocker.player.shortName,
        );
        final handGoalX = defTeam.ownGoalX;
        final inBox = (blocker.x - handGoalX).abs() <= 16.5 &&
            (blocker.y - 34.0).abs() <= 20.0;
        if (inBox) {
          _awardPenalty(team, defTeam, fouler: blocker);
        } else {
          _lastPossessionTeam = null;
          _awardFreeKick(team, blocker.x, blocker.y);
        }
        _snapshotDirty = true;
        return;
      }
      if (blocker != null && blocker.active) {
        blocker.team.blocks++;
        _emit(
          BeatEventType.block,
          MatchCommentaryBank.block(_commentaryCtx(
            playerName: shooter.player.shortName,
            clubName: team.club.shortName,
            blockerName: blocker.player.shortName,
            playerId: shooter.id,
            isHomeTeam: team.isHome,
            playerGoals: shooter.goals,
          )),
          clubId: team.club.id,
          playerId: shooter.id,
          playerName: shooter.player.shortName,
        );
        // Часть заблокированных ударов остаётся в игре рикошетом (живой
        // мяч/второй темп), остальные уходят на угловой (баланс стандартов).
        final looseBlock =
            _stableNoise('blockLoose:${blocker.id}', _simTime) <
                MatchBalance.blockLooseShare;
        if (looseBlock) {
          final inward = team.goalX == 105.0 ? -1.0 : 1.0;
          final speed = (flightVx.abs() * 0.35 + 2.2)
              .clamp(2.5, 7.5)
              .toDouble();
          _ownerId = null;
          _ownerTeam = null;
          _lastPasserId = null;
          _lastTouchTeam = blocker.team;
          _ballX = f.endX;
          _ballY = f.endY;
          _looseVx = inward * speed;
          _looseVy =
              (_stableNoise('blockVy:${blocker.id}', _simTime) - 0.5) * 7.0;
          _looseZ = 0.8;
          _looseVz = 1.8;
          _loosePickupCooldownUntil = _simTime + 0.12;
          blocker.team.secondBalls++;
          _emit(
            BeatEventType.commentary,
            'Мяч после блока отскакивает в борьбу — второй темп.',
            clubId: blocker.team.club.id,
            playerId: blocker.id,
            playerName: blocker.player.shortName,
          );
          _snapshotDirty = true;
          return;
        }
        _awardCorner(team);
      }
      _snapshotDirty = true;
      return;
    }
    // Каркас ворот: удар в штангу/перекладину с рикошетом обратно в поле.
    if (f.woodwork.isNotEmpty) {
      final inward = team.goalX == 105.0 ? -1.0 : 1.0;
      final sideSign = f.woodwork == 'postLeft' ? -1.0 : 1.0;
      final arrival = f.finalState;
      final bounced = f.woodwork == 'bar'
          ? BallPhysicsSolver.bounceOffSurface(
              arrival,
              nx: inward * 0.55,
              ny: 0.0,
              nz: -1.0,
            )
          : BallPhysicsSolver.bounceOffSurface(
              arrival,
              nx: inward,
              ny: sideSign * 0.45,
              nz: 0.0,
            );
      _ownerId = null;
      _ownerTeam = team;
      _lastTouchTeam = team;
      _looseVx = bounced.vx.clamp(-11.0, 11.0).toDouble();
      _looseVy = bounced.vy.clamp(-11.0, 11.0).toDouble();
      _looseZ = bounced.z;
      _looseVz = bounced.vz.clamp(-4.0, 6.0).toDouble();
      if (_looseVx * inward < 1.2) _looseVx = inward * 1.8;
      final frameName = f.woodwork == 'bar' ? 'перекладина' : 'штанга';
      final woodworkText =
          '${shooter.player.shortName} (${team.club.shortName}) бьёт — мяч попадает в $frameName!';
      _emit(
        BeatEventType.woodwork,
        woodworkText,
        clubId: team.club.id,
        playerId: shooter.id,
        playerName: shooter.player.shortName,
      );
      _snapshotDirty = true;
      return;
    }
    // Мимо ворот.
    _emit(
      BeatEventType.miss,
      MatchCommentaryBank.miss(_commentaryCtx(
        playerName: shooter.player.shortName,
        clubName: team.club.shortName,
        playerId: shooter.id,
        isHomeTeam: team.isHome,
        playerGoals: shooter.goals,
      )),
      clubId: team.club.id,
      playerId: shooter.id,
      playerName: shooter.player.shortName,
    );
    final goalKickTeam = _opponentOf(team);
    _lastTouchTeam = team;
    _awardGoalKick(goalKickTeam);
  }

  double leagueClamp(double v, double minV, double maxV) => v.clamp(minV, maxV);

  /// Фиксирует активный офсайд в момент касания мяча игроком в офсайде.
  void _callOffside(
    _CTeam attackingTeam,
    String playerId,
    String playerName,
    double spotX,
    double spotY,
  ) {
    _pendingOffside = null;
    final opp = _opponentOf(attackingTeam);
    _emit(
      BeatEventType.info,
      MatchCommentaryBank.offside(_commentaryCtx(
        playerName: playerName,
        clubName: attackingTeam.club.shortName,
        playerId: playerId,
        isHomeTeam: attackingTeam.isHome,
      )),
      clubId: opp.club.id,
    );
    _ownerId = null;
    _ownerTeam = null;
    _lastPasserId = null;
    _lastPassTeamId = null;
    _ballX = spotX.clamp(4.0, 101.0).toDouble();
    _ballY = spotY.clamp(3.0, 65.0).toDouble();
    _lastPossessionTeam = null;
    _awardFreeKick(opp, _ballX, _ballY);
    _snapshotDirty = true;
  }

  _CTeam? _lastEntryTeam;

  /// Team that defends the goal at [goalX] (0 or 105), respecting the
  /// current side of the pitch after the half-time swap.
  _CTeam _defendingTeamAtGoal(double goalX) {
    final isLeftGoal = goalX <= 52.5;
    return _home.ownGoalX <= 52.5 == isLeftGoal ? _home : _away;
  }

  /// Resolves a ball that left the pitch: throw-in, corner or goal kick.
  void _awardOutOfBoundsRestart(double x, double y, _CTeam lastTeam) {
    _flight = null;
    _ownerId = null;
    _ownerTeam = null;
    _looseVx = 0;
    _looseVy = 0;
    _looseZ = 0;
    _looseVz = 0;
    final clampedY = y.clamp(0.0, 68.0).toDouble();
    if (y < 0.0 || y > 68.0) {
      _ballX = x.clamp(0.0, 105.0).toDouble();
      _ballY = y < 0.0 ? 0.0 : 68.0;
      _awardThrowIn(_opponentOf(lastTeam), _ballX, clampedY);
      return;
    }
    final clampedX = x.clamp(0.0, 105.0).toDouble();
    _ballX = x < 0.0 ? 0.0 : 105.0;
    _ballY = clampedY;
    final defendingTeam = _defendingTeamAtGoal(clampedX);
    if (lastTeam == defendingTeam) {
      _awardCorner(_opponentOf(defendingTeam));
    } else {
      _awardGoalKick(defendingTeam);
    }
  }

  void _advanceLooseBall(double dt) {
    // Even a stationary ball must not stay outside the pitch: always resolve
    // the restart before the "ball stopped" early return.
    if (_ballX < 0.0 ||
        _ballX > 105.0 ||
        _ballY < 0.0 ||
        _ballY > 68.0) {
      final lastTeam = _lastTouchTeam ?? _lastPossessionTeam ?? _ownerTeam ?? _home;
      _awardOutOfBoundsRestart(_ballX, _ballY, lastTeam);
      return;
    }
    final speed = math.sqrt(_looseVx * _looseVx + _looseVy * _looseVy);
    if (speed < 0.05 && _looseZ <= 0.2 && _looseVz.abs() < 0.05) {
      _looseVx = 0;
      _looseVy = 0;
      _looseZ = 0;
      _looseVz = 0;
      return;
    }
    // Мокрый газон: мяч дольше катится (дождь). Не влияет на исходы пасов,
    // только на свободный мяч и второй темп.
    final physicsNext = BallPhysicsSolver.step(
      BallPhysicsState(
        x: _ballX,
        y: _ballY,
        z: _looseZ,
        vx: _looseVx,
        vy: _looseVy,
        vz: _looseVz,
      ),
      dt,
      rollingDecelerationScale: _matchWeather == 'rain' ? 0.88 : 1.0,
    );
    final next = physicsNext;
    if (next.y < 0.0 || next.y > 68.0 || next.x < 0.0 || next.x > 105.0) {
      final lastTeam = _lastTouchTeam ?? _lastPossessionTeam ?? _ownerTeam ?? _home;
      _awardOutOfBoundsRestart(next.x, next.y, lastTeam);
      return;
    }
    _ballX = next.x;
    _ballY = next.y;
    _looseZ = next.z;
    _looseVx = next.vx;
    _looseVy = next.vy;
    _looseVz = next.vz;
  }

  void _tryLooseBallPickup() {
    if (_simTime < _loosePickupCooldownUntil) return;
    _CPlayer? best;
    var bestD = MatchBalance.pickupRange;
    for (final p in _allActive()) {
      if (p.slot == 'GK' && _flight != null) continue;
      // Height-aware control: outfielders can use feet/thigh/chest/head,
      // goalkeeper can claim up to gkClaimHeight.
      if (!canControlHeight(
        ballZ: _looseZ,
        goalkeeper: p.slot == 'GK',
      )) {
        continue;
      }
      final range = p.slot == 'GK'
          ? MatchBalance.pickupRangeGk
          : MatchBalance.pickupRange;
      final d = _dist(p.x, p.y, _ballX, _ballY);
      if (d < range && d < bestD) {
        bestD = d;
        best = p;
      }
    }
    if (best == null) return;
    final ballSpeed = math.sqrt(
      _looseVx * _looseVx + _looseVy * _looseVy + _looseVz * _looseVz,
    );
    var nearestOpp = 99.0;
    for (final o in _opponentOf(best.team).activePlayers) {
      if (o.slot == 'GK') continue;
      final d = _dist(o.x, o.y, best.x, best.y);
      if (d < nearestOpp) nearestOpp = d;
    }
    final pressure = nearestOpp < 4.0
        ? (1.0 - nearestOpp / 4.0).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final control = best.slot == 'GK'
        ? best.attr('positioning') * 0.5 + best.attr('reflexes') * 0.5
        : best.attr('dribbling') * 0.55 +
              best.attr('technique') * 0.25 +
              best.attr('composure') * 0.20;
    final result = resolveLooseBallControl(
      LooseBallInput(
        distance: bestD,
        ballZ: _looseZ,
        ballSpeed: ballSpeed,
        control: control,
        composure: best.attr('composure'),
        pressure: pressure,
        goalkeeper: best.slot == 'GK',
        roll: _stableNoise('looseCtrl:${best.id}', _simTime),
        ricochetRoll: _stableNoise('looseRic:${best.id}', _simTime),
      ),
    );
    if (result.controlled) {
      final pendingOffside = _pendingOffside;
      if (pendingOffside != null) {
        if (best.id == pendingOffside.playerId) {
          _callOffside(
            pendingOffside.team,
            pendingOffside.playerId,
            pendingOffside.playerName,
            _ballX,
            _ballY,
          );
          return;
        }
        // Соперник (или другой игрок) сыграл мяч первым — офсайда нет.
        _pendingOffside = null;
      }
      _ownerId = best.id;
      _ownerTeam = best.team;
      _lastTouchTeam = best.team;
      best.intent = 'carry';
      best.team.looseBallWins++;
      if (best.slot == 'GK' && _looseZ > 0.8) {
        best.team.gkClaims++;
        _startAction(best, 'catch', 0.5, windup: 0.05);
      } else if (_looseZ > 0.35) {
        _startReceptionAction(best, _looseZ);
      }
      _looseVx = 0;
      _looseVy = 0;
      _looseZ = 0;
      _looseVz = 0;
      _snapshotDirty = true;
      return;
    }
    // Первое касание не удалось — мяч отскакивает в свободную зону.
    _lastTouchTeam = best.team;
    _looseVx = result.ricochetVx;
    _looseVy = result.ricochetVy;
    _looseZ = math.max(_looseZ, 0.11);
    _looseVz = result.ricochetVz;
    _loosePickupCooldownUntil = _simTime + 0.22;
    best.team.secondBalls++;
    _snapshotDirty = true;
  }

  // ---------------------------------------------------------------------------
  // Приказы тренера
  // ---------------------------------------------------------------------------

  void _applyOrders() {
    final orders = List<CoachOrders>.of(_pendingOrders);
    _pendingOrders.clear();
    var appliedManual = false;
    AssistantAction? appliedAssistantAction;
    String? appliedAssistantProblemKey;
    for (final order in orders) {
      if (order.isEmpty) continue;
      final isAssistant = identical(order, _pendingAssistantAction?.orders);
      final team = _userTeam;
      final changes = <String>[];
      final appliedSubs = <MatchSubstitution>[];
      if (order.formation != null &&
          formationSlots.containsKey(order.formation) &&
          order.formation != team.plan.formation) {
        // Подбираем игроков под слоты новой схемы по знакомству с позицией,
        // а не по старому индексу слота.
        final newSlots = formationSlots[order.formation]!;
        final pool = List<_CPlayer>.of(team.activePlayers);
        final assigned = <int, _CPlayer>{};
        for (var i = 0; i < newSlots.length; i++) {
          final slot = newSlots[i];
          if (slot != 'GK' || pool.isEmpty) continue;
          var best = pool.first;
          var bestScore = double.negativeInfinity;
          for (final p in pool) {
            final score = slotFamiliarity(
                  positions: p.player.positions,
                  primaryPosition: p.player.primaryPosition,
                  slot: slot,
                ) *
                100 +
                (p.slot == 'GK' ? 50 : 0);
            if (score > bestScore) {
              bestScore = score;
              best = p;
            }
          }
          assigned[i] = best;
          pool.remove(best);
        }
        for (var i = 0; i < newSlots.length; i++) {
          if (assigned.containsKey(i) || pool.isEmpty) continue;
          final slot = newSlots[i];
          var best = pool.first;
          var bestScore = double.negativeInfinity;
          for (final p in pool) {
            if (p.slot == 'GK' && slot != 'GK') continue;
            final score = slotFamiliarity(
                  positions: p.player.positions,
                  primaryPosition: p.player.primaryPosition,
                  slot: slot,
                ) *
                100 +
                (p.slot == slot ? 12 : 0) +
                p.player.overall * 0.05;
            if (score > bestScore) {
              bestScore = score;
              best = p;
            }
          }
          assigned[i] = best;
          pool.remove(best);
        }
        for (final entry in assigned.entries) {
          final p = entry.value;
          final slot = newSlots[entry.key];
          p.slot = slot;
          p.slotIndex = entry.key;
          p.familiarity = slotFamiliarity(
            positions: p.player.positions,
            primaryPosition: p.player.primaryPosition,
            slot: slot,
          );
        }
        team.plan = team.plan.copyWith(formation: order.formation);
        changes.add('схема: ${order.formation}');
      }
      if (order.mentality != null && order.mentality != team.plan.mentality) {
        team.plan = team.plan.copyWith(mentality: order.mentality);
        changes.add(
          'ментальность: ${mentalityLabelsRu[order.mentality] ?? order.mentality}',
        );
      }
      if (order.pressing != null &&
          order.pressing!.clamp(0, 2) != team.plan.pressing) {
        team.plan = team.plan.copyWith(pressing: order.pressing!.clamp(0, 2));
        changes.add('прессинг: ${pressingLabelsRu[team.plan.pressing]}');
      }
      if (order.tempo != null && order.tempo!.clamp(0, 2) != team.plan.tempo) {
        team.plan = team.plan.copyWith(tempo: order.tempo!.clamp(0, 2));
        changes.add('темп: ${tempoLabelsRu[team.plan.tempo]}');
      }
      if (order.width != null && order.width!.clamp(0, 2) != team.plan.width) {
        team.plan = team.plan.copyWith(width: order.width!.clamp(0, 2));
        changes.add('ширина: ${widthLabelsRu[team.plan.width]}');
      }
      if (order.passingStyle != null &&
          order.passingStyle!.clamp(0, 2) != team.plan.passingStyle) {
        team.plan = team.plan.copyWith(
          passingStyle: order.passingStyle!.clamp(0, 2),
        );
        changes.add(
          'стиль паса: ${passingStyleLabelsRu[team.plan.passingStyle]}',
        );
      }
      if (order.defensiveLine != null &&
          order.defensiveLine!.clamp(0, 2) != team.plan.defensiveLine) {
        team.plan = team.plan.copyWith(
          defensiveLine: order.defensiveLine!.clamp(0, 2),
        );
        const lineLabelsRu = ['низкая', 'средняя', 'высокая'];
        changes.add('линия обороны: ${lineLabelsRu[team.plan.defensiveLine]}');
      }
      if (order.attackFocus != null &&
          order.attackFocus != team.plan.attackFocus) {
        team.plan = team.plan.copyWith(attackFocus: order.attackFocus);
        changes.add(
          'акцент атаки: ${attackFocusLabelsRu[order.attackFocus] ?? order.attackFocus}',
        );
      }
      if (order.playerInstructions != null) {
        final instr = Map<String, List<PlayerInstruction>>.of(
          team.plan.playerInstructions,
        );
        instr.addAll(order.playerInstructions!);
        team.plan = team.plan.copyWith(playerInstructions: instr);
        // Движок и помощник читают указания из игроков на поле, поэтому
        // синхронизируем их с тактическим планом, а не только план.
        for (final entry in order.playerInstructions!.entries) {
          final player = team.players
              .where((p) => p.id == entry.key && p.active)
              .firstOrNull;
          if (player == null) continue;
          // Применяем только допустимые для слота указания и не больше лимита.
          final limit = instructionLimitForSlot(player.slot);
          final next = List<PlayerInstruction>.unmodifiable(
            entry.value.where((i) => i.type.isAllowedForSlot(player.slot)).take(limit),
          );
          if (_sameInstructions(player.instructions, next)) continue;
          player.instructions = next;
          final labels = next.isEmpty
              ? 'без указаний'
              : next.map(_instructionLabel).join(', ');
          changes.add('указания ${player.player.shortName}: $labels');
        }
      }
      if (order.playerDuties != null) {
        final duties = Map<String, PlayerDuty>.of(team.plan.playerDuties);
        duties.addAll(order.playerDuties!);
        team.plan = team.plan.copyWith(playerDuties: duties);
        for (final entry in order.playerDuties!.entries) {
          final player = team.players
              .where((p) => p.id == entry.key && p.active)
              .firstOrNull;
          if (player == null || player.duty == entry.value) continue;
          player.duty = entry.value;
          changes.add('роль ${player.player.shortName}: ${entry.value.label}');
        }
      }
      for (final sub in order.substitutions) {
        if (team.subsMade >= 5) break;
        final out = team.players
            .where(
              (p) =>
                  p.id == sub.outPlayerId && p.onPitch && !p.sentOff,
            )
            .firstOrNull;
        if (out == null) continue;
        final benchIndex = team.bench.indexWhere(
          (b) => b.player.id == sub.inPlayerId && !b.used,
        );
        if (benchIndex < 0) continue;
        final incoming = team.bench[benchIndex];
        if (!_makeSubstitution(team, out, incoming, forced: false)) {
          continue;
        }
        appliedSubs.add(
          MatchSubstitution(outPlayerId: out.id, inPlayerId: incoming.player.id),
        );
      }
      if (changes.isEmpty && appliedSubs.isEmpty) {
        if (isAssistant) {
          _pendingAssistantAction = null;
          _pendingAssistantProblemKey = null;
        }
        continue;
      }
      String? assistantActionTitle;
      if (!isAssistant) {
        appliedManual = true;
      } else {
        appliedAssistantAction = _pendingAssistantAction;
        appliedAssistantProblemKey = _pendingAssistantProblemKey;
        assistantActionTitle = _pendingAssistantAction?.title;
        _pendingAssistantAction = null;
        _pendingAssistantProblemKey = null;
      }
      if (changes.isNotEmpty) {
        _emit(
          BeatEventType.tactical,
          'Тренерский штаб (${team.club.shortName}): ${changes.join('; ')}.',
          clubId: team.club.id,
          important: true,
        );
      }
      _changes.add(
        MatchChangeRecord(
          minute: _minute,
          clubId: team.club.id,
          changes: List.unmodifiable(changes),
          substitutions: List.unmodifiable(appliedSubs),
          note: assistantActionTitle != null
              ? 'assistant:$assistantActionTitle'
              : order.note,
        ),
      );
      if (changes.isNotEmpty || appliedSubs.isNotEmpty) {
        if (_pendingSetPiece == null || _pendingSetPiece!.team != team) {
          _retargetFormation(team);
        }
      }
    }
    if (appliedAssistantAction != null && appliedAssistantProblemKey != null) {
      assistant.onActionApplied(
        appliedAssistantAction,
        _buildAssistantContext(),
        appliedAssistantProblemKey,
      );
    } else if (appliedManual) {
      assistant.onExternalChange(_buildAssistantContext());
    }
  }

  // ---------------------------------------------------------------------------
  // События, снимки, отчёт
  // ---------------------------------------------------------------------------

  void _emit(
    BeatEventType type,
    String text, {
    String? clubId,
    String? playerId,
    String? playerName,
    String? playerInId,
    String? playerInName,
    bool important = false,
  }) {
    final event = ContinuousEvent(
      simTime: _simTime,
      type: type,
      text: text,
      clubId: clubId,
      playerId: playerId,
      playerName: playerName,
    );
    _events.add(event);
    _pendingUiEvents.add(event);
    _replayEvents.add(event);
    _snapshotDirty = true;
    if (playerId != null) {
      final p = _findPlayer(playerId);
      if (p != null) {
        switch (type) {
          case BeatEventType.foul:
            _startAction(p, 'foul', 0.45);
          case BeatEventType.yellowCard:
          case BeatEventType.redCard:
            _startAction(p, 'card', 1.0);
          case BeatEventType.injury:
            _startAction(p, 'injury', 1.2);
          case BeatEventType.substitution:
            _startAction(p, 'substitution', 1.0);
          default:
            break;
        }
      }
    }
  }

  ResolvedTacticalPlan _resolvedOf(_CTeam team) {
    final slots = <ResolvedSlot>[];
    for (final p in team.activePlayers) {
      slots.add(
        ResolvedSlot(
          index: p.slotIndex,
          slot: p.slot,
          player: p.player,
          duty: p.duty,
          instructions: List<PlayerInstruction>.unmodifiable(p.instructions),
          familiarity: p.familiarity,
          conditionFactor: p.conditionFactor,
          energyFactor: 0.70 + 0.30 * (p.energy / 100.0),
        ),
      );
    }
    return ResolvedTacticalPlan(
      plan: team.plan,
      clubId: team.club.id,
      slots: List.unmodifiable(slots),
      bench: List.unmodifiable([
        for (final b in team.bench)
          if (!b.used) b.player,
      ]),
    );
  }

  String _planSignature(_CTeam team) {
    final p = team.plan;
    final players = team.activePlayers
        .map(
          (x) =>
              '${x.id}:${x.duty.key}:${x.instructions.map((i) => '${i.type.key}:${i.targetPlayerId ?? ''}:${i.value ?? ''}').join('+')}',
        )
        .join(',');
    return '${p.formation}|${p.mentality}|${p.pressing}|${p.tempo}|${p.width}|'
        '${p.passingStyle}|${p.defensiveLine}|${p.attackFocus}|$players';
  }

  bool _sameInstructions(
    List<PlayerInstruction> a,
    List<PlayerInstruction> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].type != b[i].type ||
          a[i].targetPlayerId != b[i].targetPlayerId ||
          a[i].value != b[i].value) {
        return false;
      }
    }
    return true;
  }

  String _instructionLabel(PlayerInstruction instruction) {
    if (instruction.type == IndividualInstruction.manMark) {
      final name = data.playerById(instruction.targetPlayerId ?? '')?.shortName ??
          instruction.targetPlayerId ??
          '?';
      return 'опека $name';
    }
    if (instruction.type == IndividualInstruction.gkDistribution) {
      return 'ввод мяча ${instruction.value == 'long' ? 'длинный' : 'короткий'}';
    }
    return instruction.type.label.toLowerCase();
  }

  AssistantContext _buildAssistantContext() {
    final user = _userTeam;
    final opp = _oppTeam;
    final minute = _assistantMinute;
    final expected = TacticalModel.expected(
      home: _resolvedOf(_home),
      away: _resolvedOf(_away),
      context: MatchContext(
        includeHomeAdvantage: true,
        minute: minute,
        homeScore: _home.goals,
        awayScore: _away.goals,
      ),
    );
    List<AssistantPlayer> playersOf(_CTeam team) => [
      for (final p in team.activePlayers)
        AssistantPlayer(
          playerId: p.player.id,
          name: p.player.name,
          shortName: p.player.shortName,
          slot: p.slot,
          slotIndex: p.slotIndex,
          energy: p.energy,
          yellowCards: p.yellowCards,
          duty: p.duty,
          instructions: List<PlayerInstruction>.unmodifiable(p.instructions),
        ),
    ];
    return AssistantContext(
      minute: minute,
      userIsHome: _home.isUser,
      userScore: user.goals,
      opponentScore: opp.goals,
      userMetrics: _metricsOf(user, user.goals),
      opponentMetrics: _metricsOf(opp, opp.goals),
      expected: expected,
      userResolved: _resolvedOf(user),
      opponentResolved: _resolvedOf(opp),
      userPlan: user.plan,
      userPlayers: playersOf(user),
      opponentPlayers: playersOf(opp),
      userBench: [
        for (final b in user.bench)
          if (!b.used) b.player,
      ],
      userSubsRemaining: math.max(0, 5 - user.subsMade),
      opponentPlanSignature: _planSignature(opp),
      talkNote: TeamTalkEngine.preMatchTalkSummary(state, fixture.id),
    );
  }

  MatchCommentaryContext _commentaryCtx({
    String playerName = '',
    String clubName = '',
    String assistName = '',
    String keeperName = '',
    String blockerName = '',
    String playerInName = '',
    String playerId = '',
    bool isHomeTeam = true,
    int? minute,
    int? homeScore,
    int? awayScore,
    int playerGoals = 0,
    int weeks = 0,
    String extra = '',
  }) {
    return MatchCommentaryBank.contextForMatch(
      data: data,
      state: state,
      fixture: fixture,
      minute: minute ?? _minute,
      homeScore: homeScore ?? _home.goals,
      awayScore: awayScore ?? _away.goals,
      isHomeTeam: isHomeTeam,
      isSecondHalf: _phase == MatchPhase.secondHalf || _phase == MatchPhase.finished,
      isExtraTime: _extraTime,
      playerName: playerName,
      clubName: clubName,
      assistName: assistName,
      keeperName: keeperName,
      blockerName: blockerName,
      playerInName: playerInName,
      playerGoals: playerGoals,
      playerSeasonGoals: playerId.isEmpty ? 0 : (state.players[playerId]?.goals ?? 0),
      weeks: weeks,
      extra: extra,
      seed: 'continuous|${fixture.id}|${_events.length}|${_commentarySeq++}|$playerId|$playerName',
    );
  }

  TeamLiveMetrics _metricsOf(_CTeam team, int goals) => TeamLiveMetrics(
    clubId: team.club.id,
    possessionSeconds: team.possessionSeconds,
    possessions: math.max(1, team.possessions),
    turnoversOwnThird: team.turnoversOwnThird,
    finalThirdEntriesByChannel: Map.unmodifiable(team.entries),
    shotsByChannel: Map.unmodifiable(team.shotsByChannel),
    shots: team.shots,
    shotsOnTarget: team.shotsOnTarget,
    goals: goals,
    corners: team.corners,
    fouls: team.fouls,
    yellowCards: team.yellow,
    redCards: team.red,
    injuries: team.injuries,
    xg: double.parse(team.xg.toStringAsFixed(2)),
    passes: team.passes,
    completedPasses: team.completedPasses,
    longPasses: team.longPasses,
    completedLongPasses: team.completedLongPasses,
    dribbles: team.dribbles,
    successfulDribbles: team.successfulDribbles,
    interceptions: team.interceptions,
  );

  MatchSnapshot _buildSnapshot() {
    List<MatchPlayerInfo> infos(_CTeam team) => [
      for (final p in team.activePlayers)
        MatchPlayerInfo(
          playerId: p.id,
          name: p.player.name,
          shortName: p.player.shortName,
          squadNumber: p.player.squadNumber,
          positionGroup: slotGroup(p.slot),
          slot: p.slot,
          slotIndex: p.slotIndex,
          energy: p.energy,
          yellowCards: p.yellowCards,
          sentOff: p.sentOff,
          injured: p.injured,
          duty: p.duty,
        ),
    ];
    List<MatchPlayerInfo> inactiveInfos(_CTeam team) => [
      for (final p in team.players)
        if (p.injured && !p.sentOff && p.onPitch && !p.active)
          MatchPlayerInfo(
            playerId: p.id,
            name: p.player.name,
            shortName: p.player.shortName,
            squadNumber: p.player.squadNumber,
            positionGroup: slotGroup(p.slot),
            slot: p.slot,
            slotIndex: p.slotIndex,
            energy: p.energy,
            yellowCards: p.yellowCards,
            sentOff: p.sentOff,
            injured: p.injured,
            duty: p.duty,
          ),
    ];
    List<MatchBenchInfo> benches(_CTeam team) => [
      for (final b in team.bench)
        if (!b.used)
          MatchBenchInfo(
            playerId: b.player.id,
            name: b.player.name,
            shortName: b.player.shortName,
            squadNumber: b.player.squadNumber,
            positionGroup: b.player.positionGroup,
            primaryPosition: b.player.primaryPosition,
          ),
    ];
    final user = _userTeam;
    return MatchSnapshot(
      phase: _phase,
      clockSeconds: gameSeconds.round(),
      homeScore: _home.goals,
      awayScore: _away.goals,
      homePlayers: infos(_home),
      awayPlayers: infos(_away),
      homeInactive: inactiveInfos(_home),
      awayInactive: inactiveInfos(_away),
      homeBench: benches(_home),
      awayBench: benches(_away),
      homeMetrics: _metricsOf(_home, _home.goals),
      awayMetrics: _metricsOf(_away, _away.goals),
      homeFormation: _home.plan.formation,
      awayFormation: _away.plan.formation,
      userFormation: user.plan.formation,
      homeSubsMade: _home.subsMade,
      awaySubsMade: _away.subsMade,
      userSubsRemaining: math.max(0, 5 - user.subsMade),
      userMentality: user.plan.mentality,
      userPressing: user.plan.pressing,
      userTempo: user.plan.tempo,
      userWidth: user.plan.width,
      userPassingStyle: user.plan.passingStyle,
      userDefensiveLine: user.plan.defensiveLine,
      userAttackFocus: user.plan.attackFocus,
    );
  }

  MatchReport _buildReport() {
    final totalPoss = _home.possessionSeconds + _away.possessionSeconds;
    final homePct = totalPoss <= 0
        ? 50
        : ((_home.possessionSeconds / totalPoss) * 100).round().clamp(0, 100);
    final awayPct = 100 - homePct;
    final stats = MatchStats(
      homePossession: homePct,
      awayPossession: awayPct,
      homeShots: _home.shots,
      awayShots: _away.shots,
      homeShotsOnTarget: _home.shotsOnTarget,
      awayShotsOnTarget: _away.shotsOnTarget,
      homeCorners: _home.corners,
      awayCorners: _away.corners,
      homeFouls: _home.fouls,
      awayFouls: _away.fouls,
      homeYellowCards: _home.yellow,
      awayYellowCards: _away.yellow,
      homeRedCards: _home.red,
      awayRedCards: _away.red,
      homeInjuries: _home.injuries,
      awayInjuries: _away.injuries,
      homeXg: double.parse(_home.xg.toStringAsFixed(2)),
      awayXg: double.parse(_away.xg.toStringAsFixed(2)),
      homePasses: _home.passes,
      awayPasses: _away.passes,
      homeCompletedPasses: _home.completedPasses,
      awayCompletedPasses: _away.completedPasses,
      homeLongPasses: _home.longPasses,
      awayLongPasses: _away.longPasses,
      homeCompletedLongPasses: _home.completedLongPasses,
      awayCompletedLongPasses: _away.completedLongPasses,
      homeDribbles: _home.dribbles,
      awayDribbles: _away.dribbles,
      homeSuccessfulDribbles: _home.successfulDribbles,
      awaySuccessfulDribbles: _away.successfulDribbles,
      homeInterceptions: _home.interceptions,
      awayInterceptions: _away.interceptions,
    );
    final ratings = <String, double>{};
    String? motmId;
    var bestRating = -1.0;
    void rate(_CTeam team, int gf, int ga) {
      final bonus = gf > ga ? 0.4 : (gf == ga ? 0.0 : -0.35);
      for (final p in team.players) {
        if (p.slot == 'GK') continue;
        var v =
            6.2 +
            bonus +
            p.goals * 1.1 +
            p.assists * 0.55 -
            p.yellowCards * 0.2;
        if (p.slot == 'GK') continue;
        final rating = (v.clamp(4.5, 9.9) * 10).round() / 10.0;
        ratings[p.id] = rating;
        if (rating > bestRating) {
          bestRating = rating;
          motmId = p.id;
        }
      }
      for (final p in team.players.where((p) => p.slot == 'GK')) {
        var v = 6.2 + bonus;
        if (ga == 0) v += 0.5;
        v -= ga * 0.15;
        final rating = (v.clamp(4.5, 9.9) * 10).round() / 10.0;
        ratings[p.id] = rating;
        if (rating > bestRating) {
          bestRating = rating;
          motmId = p.id;
        }
      }
    }

    rate(_home, _home.goals, _away.goals);
    rate(_away, _away.goals, _home.goals);
    final sortedEvents = List<MatchEvent>.of(_reportEvents)
      ..sort((a, b) => a.minute.compareTo(b.minute));
    final motmName = motmId == null
        ? null
        : data.playerById(motmId!)?.shortName;
    final userOutfield = _userTeam.players
        .where((p) => p.active && p.slot != 'GK')
        .toList();
    final userEndEnergy = userOutfield.isEmpty
        ? null
        : userOutfield.fold<double>(0, (sum, p) => sum + p.energy) /
              userOutfield.length;
    final userChanges = _changes
        .where((c) => c.clubId == state.clubId)
        .toList(growable: false);
    final opponentChanges = _changes
        .where((c) => c.clubId != state.clubId)
        .toList(growable: false);
    final review = MatchReviewBuilder.build(
      data: data,
      userClubId: state.clubId,
      userIsHome: userIsHome,
      stats: stats,
      userChanges: userChanges,
      opponentChanges: opponentChanges,
      assistantMessages: assistant.messages,
      motmPlayerName: motmName,
      homeMetrics: _metricsOf(_home, _home.goals),
      awayMetrics: _metricsOf(_away, _away.goals),
      expectation: expectation,
      reportEvents: sortedEvents,
      userEndEnergy: userEndEnergy,
    );
    return MatchReport(
      fixtureId: fixture.id,
      homeClubId: homeClub.id,
      awayClubId: awayClub.id,
      homeClubName: homeClub.name,
      awayClubName: awayClub.name,
      homeScore: _home.goals,
      awayScore: _away.goals,
      events: List.unmodifiable(sortedEvents),
      stats: stats,
      ratings: Map.unmodifiable(ratings),
      homeLineup: List.unmodifiable(_homeStarters),
      awayLineup: List.unmodifiable(_awayStarters),
      motmPlayerId: motmId,
      motmPlayerName: motmName,
      detailed: true,
      review: review,
      expectation: expectation,
      shootoutHome: _shootoutHome,
      shootoutAway: _shootoutAway,
      attendance: MatchdayEngine.attendanceFor(
        data: data,
        state: state,
        homeClubId: homeClub.id,
        fixtureId: fixture.id,
      ),
    );
  }

  void _ensureReplayRenderSample() {
    if (_replayRenderSamples.isNotEmpty &&
        (_replayRenderSamples.last.simTime - _simTime).abs() <= 1e-6) {
      return;
    }
    _replayRenderSamples.add(renderFrame());
  }

  /// Packs the dense frames of one replay chunk into compact typed arrays.
  ReplayRenderTrack _buildReplayRenderTrack(List<MatchRenderFrame> frames) {
    final roster = <RenderPlayerInfo>[];
    final index = <String, int>{};
    void register(RenderPlayer p) {
      if (index.containsKey(p.playerId)) return;
      index[p.playerId] = roster.length;
      roster.add(
        RenderPlayerInfo(
          playerId: p.playerId,
          name: p.name,
          shortName: p.shortName,
          squadNumber: p.squadNumber,
          slot: p.slot,
          teamId: p.teamId,
          isHome: p.isHome,
          isUser: p.isUser,
        ),
      );
    }

    for (final frame in frames) {
      for (final p in frame.players) {
        register(p);
      }
      for (final p in frame.inactivePlayers) {
        register(p);
      }
    }
    final sampleCount = frames.length;
    final rosterCount = roster.length;
    final times = Float32List(sampleCount);
    final playerStride = ReplayRenderTrack.playerStride;
    final ballStride = ReplayRenderTrack.ballStride;
    final metaStride = ReplayRenderTrack.metaStride;
    final penaltyStride = ReplayRenderTrack.penaltyStride;
    final setPieceStride = ReplayRenderTrack.setPieceStride;
    final playerData = Float32List(sampleCount * rosterCount * playerStride);
    final ballData = Float32List(sampleCount * ballStride);
    final metaData = Float32List(sampleCount * metaStride);
    final hasPenalty = frames.any((f) => f.penalty != null);
    final penaltyData = hasPenalty
        ? Float32List(sampleCount * penaltyStride)
        : null;
    final hasSetPiece = frames.any((f) => f.setPiece != null);
    final setPieceData = hasSetPiece
        ? Float32List(sampleCount * setPieceStride)
        : null;
    final hasActionContact = frames.any(
      (f) => f.players.any((p) => p.action.isNotEmpty),
    );
    final contactData = hasActionContact
        ? Float32List(sampleCount * rosterCount)
        : null;
    int targetIndex(String? id) =>
        id == null ? -1 : (index[id] ?? -1);
    void writePlayer(int off, RenderPlayer p, double active) {
      playerData[off] = p.x;
      playerData[off + 1] = p.y;
      playerData[off + 2] = p.vx;
      playerData[off + 3] = p.vy;
      playerData[off + 4] = active;
      playerData[off + 5] = p.yellowCards.toDouble();
      playerData[off + 6] = renderIntentCode(p.intent).toDouble();
      playerData[off + 7] = p.energy;
      playerData[off + 8] = renderActionCode(p.action).toDouble();
      playerData[off + 9] = p.actionProgress;
      playerData[off + 10] = targetIndex(p.actionTargetId).toDouble();
      playerData[off + 11] =
          ((p.sentOff ? 1 : 0) |
                  (p.injured ? 2 : 0) |
                  (p.offBalance ? 4 : 0))
              .toDouble();
      playerData[off + 12] = p.facing;
    }

    for (var s = 0; s < sampleCount; s++) {
      final frame = frames[s];
      times[s] = frame.simTime;
      final base = s * rosterCount * playerStride;
      for (final p in frame.players) {
        final ri = index[p.playerId];
        if (ri == null) continue;
        writePlayer(base + ri * playerStride, p, 1.0);
        if (contactData != null) {
          contactData[s * rosterCount + ri] = p.actionContactFraction;
        }
      }
      for (final p in frame.inactivePlayers) {
        final ri = index[p.playerId];
        if (ri == null) continue;
        writePlayer(base + ri * playerStride, p, 0.0);
        if (contactData != null) {
          contactData[s * rosterCount + ri] = p.actionContactFraction;
        }
      }
      final bo = s * ballStride;
      final ball = frame.ball;
      ballData[bo] = ball.x;
      ballData[bo + 1] = ball.y;
      ballData[bo + 2] = ball.z;
      ballData[bo + 3] = ball.vx;
      ballData[bo + 4] = ball.vy;
      ballData[bo + 5] = ball.vz;
      ballData[bo + 6] = ball.flightKind.index.toDouble();
      ballData[bo + 7] = targetIndex(ball.ownerId).toDouble();
      ballData[bo + 8] = targetIndex(ball.targetPlayerId).toDouble();
      ballData[bo + 9] = targetIndex(ball.actorId).toDouble();
      ballData[bo + 10] = ball.spin;
      ballData[bo + 11] = ball.state.index.toDouble();
      final mo = s * metaStride;
      metaData[mo] = frame.dangerLevel;
      metaData[mo + 1] = frame.ballInPlay ? 1.0 : 0.0;
      metaData[mo + 2] = renderSetPieceCode(frame.setPieceType).toDouble();
      metaData[mo + 3] = frame.offsideFlag ? 1.0 : 0.0;
      metaData[mo + 4] = frame.homeAttackDirection < 0 ? -1.0 : 1.0;
      metaData[mo + 5] = renderWeatherCode(frame.weather).toDouble();
      if (penaltyData != null) {
        final po = s * penaltyStride;
        final pen = frame.penalty;
        if (pen != null) {
          penaltyData[po] = renderPenaltyPhaseCode(pen.phase).toDouble();
          penaltyData[po + 1] = pen.progress;
          penaltyData[po + 2] = pen.spotX;
          penaltyData[po + 3] = pen.spotY;
          penaltyData[po + 4] = pen.goalX;
          penaltyData[po + 5] = pen.goalY;
          penaltyData[po + 6] = pen.attackDirection;
          penaltyData[po + 7] = targetIndex(pen.takerId).toDouble();
          penaltyData[po + 8] = targetIndex(pen.keeperId).toDouble();
          penaltyData[po + 9] = targetIndex(pen.victimId).toDouble();
          penaltyData[po + 10] = pen.isShootout ? 1.0 : 0.0;
        }
      }
      if (setPieceData != null) {
        final so = s * setPieceStride;
        final sp = frame.setPiece;
        if (sp != null) {
          setPieceData[so] =
              renderSetPiecePhaseCode(sp.phase).toDouble();
          setPieceData[so + 1] = sp.progress;
          setPieceData[so + 2] = sp.spotX;
          setPieceData[so + 3] = sp.spotY;
          setPieceData[so + 4] = sp.goalX;
          setPieceData[so + 5] = sp.goalY;
          setPieceData[so + 6] = sp.attackDirection;
          setPieceData[so + 7] = targetIndex(sp.takerId).toDouble();
          final wallCount = sp.wallPlayerIds.length.clamp(0, 4);
          setPieceData[so + 8] = wallCount.toDouble();
          for (var i = 0; i < wallCount; i++) {
            setPieceData[so + 9 + i] =
                targetIndex(sp.wallPlayerIds[i]).toDouble();
          }
          setPieceData[so + 13] =
              renderSetPieceCode(sp.type).toDouble();
        }
      }
    }
    return ReplayRenderTrack(
      roster: roster,
      times: times,
      playerData: playerData,
      ballData: ballData,
      sampleCount: sampleCount,
      metaData: metaData,
      penaltyData: penaltyData,
      setPieceData: setPieceData,
      contactData: contactData,
      version: ReplayRenderTrack.currentVersion,
    );
  }

  void _captureReplayIfDue({bool force = false}) {
    _ensureReplayRenderSample();
    if (!force && _simTime - _lastReplaySim < 3.0) return;
    final positions = renderAnchors();
    final ball = renderBall();
    if (_replaySnapshot == null) {
      _replaySnapshot = _buildSnapshot();
      _lastReplaySim = _simTime;
      _lastReplayPositions = positions;
      _lastReplayBallX = ball.x;
      _lastReplayBallY = ball.y;
      _replayEvents.clear();
      final currentSample = _replayRenderSamples.last;
      _replayRenderSamples
        ..clear()
        ..add(currentSample);
      return;
    }
    final durationSim = math.max(0.1, _simTime - _lastReplaySim);
    final durationGame = math.max(
      1,
      (durationSim * 60 / secondsPerMatchMinute).round(),
    );
    final startGame = _lastReplaySim * 60 / secondsPerMatchMinute;
    final endGame = startGame + durationGame;
    final events = <BeatEvent>[];
    for (final e in _replayEvents) {
      final offset = ((e.simTime - _lastReplaySim) / durationSim).clamp(
        0.0,
        1.0,
      );
      events.add(
        BeatEvent(
          offset: offset,
          type: e.type,
          text: e.text,
          clubId: e.clubId,
          playerId: e.playerId,
          playerName: e.playerName,
        ),
      );
    }
    final tracks = <String, List<BallKeyframe>>{};
    for (final entry in positions.entries) {
      final s = _lastReplayPositions[entry.key] ?? entry.value;
      tracks[entry.key] = [
        BallKeyframe(0, s.x, s.y),
        BallKeyframe(1, entry.value.x, entry.value.y),
      ];
    }
    final beat = MatchBeat(
      index: replayFrames.length + 1,
      startSecond: startGame.round(),
      endSecond: endGame.round(),
      kind: events.any((e) => e.type == BeatEventType.goal)
          ? BeatKind.goal
          : _phase == MatchPhase.halfTime
          ? BeatKind.halftime
          : _phase == MatchPhase.finished
          ? BeatKind.fulltime
          : BeatKind.buildUp,
      homePossession: (_ownerTeam ?? _home).isHome,
      possessionClubId: (_ownerTeam ?? _home).club.id,
      ballPath: [
        BallKeyframe(0, _lastReplayBallX, _lastReplayBallY),
        BallKeyframe(1, ball.x, ball.y),
      ],
      startAnchors: Map.unmodifiable(_lastReplayPositions),
      endAnchors: Map.unmodifiable(positions),
      events: List.unmodifiable(events),
      homeScore: _home.goals,
      awayScore: _away.goals,
      playerTracks: Map.unmodifiable(tracks),
    );
    final renderTrack = _buildReplayRenderTrack(_replayRenderSamples);
    replayFrames.add(
      ContinuousReplayFrame(
        beat: beat,
        snapshotBefore: _replaySnapshot!,
        phaseAfter: _phase,
        renderTrack: renderTrack,
      ),
    );
    _lastReplayPositions = positions;
    _lastReplayBallX = ball.x;
    _lastReplayBallY = ball.y;
    _lastReplaySim = _simTime;
    _replayEvents.clear();
    _replaySnapshot = _phase == MatchPhase.finished ? null : _buildSnapshot();
    _replayRenderSamples
      ..clear()
      ..add(renderFrame());
  }
}
