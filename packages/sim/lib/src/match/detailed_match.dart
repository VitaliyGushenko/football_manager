import 'dart:math';

import '../analysis/assistant_engine.dart';
import '../analysis/match_review.dart';
import '../analysis/pre_match_analysis.dart';
import '../engine/cohesion_engine.dart';
import '../engine/matchday_engine.dart';
import '../engine/team_talk_engine.dart';
import '../models/career_state.dart';
import '../models/club.dart';
import '../models/fixture.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';
import '../tactics/opponent_plan.dart';
import '../tactics/pitch_zones.dart';
import '../tactics/player_instructions.dart';
import '../tactics/player_ratings.dart';
import '../tactics/tactical_model.dart';
import '../tactics/tactical_plan.dart';
import '../tactics/tactical_resolver.dart';
import 'match_beat.dart';
import 'match_commentary.dart';
import 'match_engine.dart';
import 'session_port.dart';

/// Потоковый детальный матч: каждый такт рассчитывается по текущему состоянию,
/// поэтому изменения тренера влияют только на будущее и не пересчитывают прошлое.
///
/// Один экземпляр ведёт один матч. Методы синхронные и детерминированные: сид
/// карьеры + фикстура + последовательность действий дают одинаковый матч.
class MatchSession implements MatchSessionPort {
  MatchSession({
    required this.data,
    required this.state,
    required this.fixture,
    TacticalPlan? userPlan,
    TacticalPlan? opponentPlan,
    this.expectation,
  }) {
    final home = data.clubById(fixture.homeClubId);
    final away = data.clubById(fixture.awayClubId);
    if (home == null || away == null) {
      throw ArgumentError('Клуб из матча ${fixture.id} не найден в датасете');
    }
    homeClub = home;
    awayClub = away;
    if (state.clubId != home.id && state.clubId != away.id) {
      throw ArgumentError('В матче ${fixture.id} нет клуба пользователя ${state.clubId}');
    }
    _rng = Random(stableHash('live2|${fixture.id}|${state.season}|${state.careerSeed}'));
    _ratingRng = Random(stableHash('live2_ratings|${fixture.id}|${state.season}|${state.careerSeed}'));

    final homeIsUser = home.id == state.clubId;
    final userTeam = homeIsUser ? home : away;
    final oppTeam = homeIsUser ? away : home;
    final resolvedUser = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: userTeam.id,
      plan: userPlan ?? state.tacticalPlan,
      useUserSelection: true,
    );
    final resolvedOpponent = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: oppTeam.id,
      plan: opponentPlan ?? OpponentPlanBuilder.forClub(oppTeam),
      useUserSelection: false,
    );
    _homeStarters = [for (final slot in (homeIsUser ? resolvedUser : resolvedOpponent).slots) slot.player.id];
    _awayStarters = [for (final slot in (homeIsUser ? resolvedOpponent : resolvedUser).slots) slot.player.id];
    _home = _TeamState.fromResolved(
      club: home,
      isUser: homeIsUser,
      resolved: homeIsUser ? resolvedUser : resolvedOpponent,
      state: state,
    );
    _away = _TeamState.fromResolved(
      club: away,
      isUser: !homeIsUser,
      resolved: homeIsUser ? resolvedOpponent : resolvedUser,
      state: state,
    );
    assistant = AssistantEngine(data: data, state: state, fixture: fixture);

    _firstHalfStoppage = 60 + _rng.nextInt(91); // 1:00–2:30
    _secondHalfStoppage = 90 + _rng.nextInt(121); // 1:30–3:30
    _firstHalfEnd = 45 * 60 + _firstHalfStoppage;
    _secondHalfEnd = _firstHalfEnd + 45 * 60 + _secondHalfStoppage;
    _initialKickoffHome = _rng.nextBool();
    _nextOpponentAdaptMinute = 15 + _rng.nextInt(4);
    _nextPossessionHome = _initialKickoffHome;
    _forceKickoff = true;
  }

  final GameData data;
  final CareerState state;
  final Fixture fixture;

  /// Предматчевый прогноз экрана подготовки (если матч запущен из него).
  @override
  final PreMatchExpectation? expectation;
  @override
  late final Club homeClub;
  @override
  late final Club awayClub;
  late final Random _rng;
  late final Random _ratingRng;

  late final _TeamState _home;
  late final _TeamState _away;
  late final List<String> _homeStarters;
  late final List<String> _awayStarters;

  /// Помощник тренера: наблюдает за матчем и проверяет эффект изменений.
  late final AssistantEngine assistant;

  late final int _firstHalfStoppage;
  late final int _secondHalfStoppage;
  late final int _firstHalfEnd;
  late final int _secondHalfEnd;
  late final bool _initialKickoffHome;

  MatchPhase _phase = MatchPhase.firstHalf;
  int _clock = 0;
  int _beatIndex = 0;
  int _commentarySeq = 0;
  bool _introEmitted = false;
  int _nextOpponentAdaptMinute = 15;
  bool _nextPossessionHome = true;
  bool _forceKickoff = true;
  PitchPoint? _nextStartPoint; // в атакующих координатах следующей владеющей команды
  final List<CoachOrders> _pendingOrders = [];
  AssistantAction? _pendingAssistantAction;
  String? _pendingAssistantProblemKey;
  final List<MatchChangeRecord> _changes = [];
  final List<MatchChangeRecord> _opponentChanges = [];
  final List<BeatEvent> _startupEvents = [];
  Map<String, PitchPoint> _lastAnchors = const {};
  // Непрерывные позиции игроков в атакующих координатах своей команды:
  // сохраняются между тактами, поэтому в начале следующего такта никто не «прыгает».
  final Map<String, PitchPoint> _homeOwnPositions = {};
  final Map<String, PitchPoint> _awayOwnPositions = {};
  // Визуальный владелец мяча в конце предыдущего такта: с него начинается
  // следующий эпизод, поэтому мяч не отрывается от игрока.
  String? _visualCarrierId;
  bool _visualCarrierHome = true;
  final List<MatchEvent> _reportEvents = [];
  final _StatsAccumulator _homeStats = _StatsAccumulator();
  final _StatsAccumulator _awayStats = _StatsAccumulator();
  final Map<String, double> _homeXgByPlayer = {};
  final Map<String, double> _awayXgByPlayer = {};
  MatchReport? _report;
  HalfTimeSummary? _halfTimeSummary;

  @override
  bool get userIsHome => _home.isUser;
  @override
  Club get userClub => _home.isUser ? homeClub : awayClub;
  @override
  Club get opponentClub => _home.isUser ? awayClub : homeClub;
  @override
  MatchPhase get phase => _phase;
  int get clockSeconds => _clock;
  int get homeScore => _home.goals;
  int get awayScore => _away.goals;
  @override
  MatchReport? get report => _report;
  @override
  HalfTimeSummary? get halfTimeSummary => _halfTimeSummary;

  /// Ручной разбор «Разобрать сейчас» по текущим метрикам.
  @override
  AssistantManualReview manualAssistantReview() {
    final ctx = _buildAssistantContext();
    if (_phase == MatchPhase.halfTime) {
      return assistant.manualReview(ctx.copyWith(minute: 45));
    }
    return assistant.manualReview(ctx);
  }

  @override
  List<MatchChangeRecord> get changes => List<MatchChangeRecord>.unmodifiable(_changes);
  List<MatchChangeRecord> get opponentChanges => List<MatchChangeRecord>.unmodifiable(_opponentChanges);
  List<MatchEvent> get reportEvents => List<MatchEvent>.unmodifiable(_reportEvents);
  @override
  List<AssistantMessage> get assistantMessages => assistant.messages;
  @override
  AssistantRecommendation? get activeAssistantAlert => assistant.activeAlert;
  @override
  AssistantEvaluationInfo? get pendingAssistantEvaluation => assistant.pendingEvaluation;
  @override
  int get assistantUnreadCount => assistant.unreadCount;

  @override
  void markAssistantRead() => assistant.markAllRead();

  @override
  void dismissAssistantAlert() => assistant.dismissActiveAlert(_currentMinute);

  /// Ставит в очередь действие, выбранное из карточки помощника.
  @override
  void queueAssistantAction(AssistantRecommendation recommendation, AssistantAction action) {
    if (_phase == MatchPhase.finished) return;
    _pendingAssistantAction = action;
    _pendingAssistantProblemKey = recommendation.problemKey;
    _pendingOrders.add(action.orders);
    assistant.clearActiveAlertForQueuedAction();
  }

  /// Текущий контекст для помощника (используется также в тестах сценариев).
  AssistantContext get assistantContext => _buildAssistantContext();
  bool get hasPendingOrders => _pendingOrders.isNotEmpty;
  @override
  int get firstHalfStoppageSeconds => _firstHalfStoppage;
  int get secondHalfStoppageSeconds => _secondHalfStoppage;

  /// Текущий тактический план пользователя (с учётом всех применённых изменений).
  @override
  TacticalPlan get userCurrentPlan => _userTeam.toPlan();

  _TeamState get _userTeam => _home.isUser ? _home : _away;

  String _clockLabel(int second, {required bool secondHalf}) {
    String two(int value) => value.toString().padLeft(2, '0');
    String reg(int total) => '${two(total ~/ 60)}:${two(total % 60)}';
    if (!secondHalf) {
      if (second <= 45 * 60) return reg(second);
      final extra = second - 45 * 60;
      return '45+${two(extra ~/ 60)}:${two(extra % 60)}';
    }
    final halfElapsed = second - _firstHalfEnd;
    if (halfElapsed <= 45 * 60) return reg(45 * 60 + halfElapsed);
    final extra = halfElapsed - 45 * 60;
    return '90+${two(extra ~/ 60)}:${two(extra % 60)}';
  }

  /// Подпись игрового времени для внутреннего elapsed-времени (с учётом фазы).
  String clockLabelForInternal(int second) => _clockLabel(
        second,
        secondHalf: _phase == MatchPhase.secondHalf || _phase == MatchPhase.finished,
      );

  @override
  String get displayClock => clockLabelForInternal(_clock);

  /// Подпись времени на такте при прогрессе 0..1.
  ///
  /// У перерыва и второго тайма одно и то же внутреннее время, но разные
  /// подписи: `45+2:10` на свистке и `45:00` на старте второго тайма.
  @override
  String clockLabelAt(MatchBeat beat, double progress) {
    final second = beat.secondAt(progress);
    final secondHalf = beat.kind == BeatKind.fulltime ||
        (beat.kind != BeatKind.halftime && beat.startSecond >= _firstHalfEnd);
    return _clockLabel(second, secondHalf: secondHalf);
  }

  /// Ставит изменения тренера в очередь. Они вступят в силу перед следующим тактом.
  @override
  void queueOrders(CoachOrders orders) {
    if (orders.isEmpty || _phase == MatchPhase.finished) return;
    _pendingOrders.add(orders);
  }

  /// Текущий снимок для интерфейса.
  @override
  MatchSnapshot get snapshot => MatchSnapshot(
        phase: _phase,
        clockSeconds: _clock,
        homeScore: _home.goals,
        awayScore: _away.goals,
        homePlayers: _home.playerInfos(),
        awayPlayers: _away.playerInfos(),
        homeInactive: _home.inactiveInfos(),
        awayInactive: _away.inactiveInfos(),
        homeBench: _home.benchInfos(),
        awayBench: _away.benchInfos(),
        homeMetrics: _homeStats.toMetrics(homeClub.id, _home.goals),
        awayMetrics: _awayStats.toMetrics(awayClub.id, _away.goals),
        homeFormation: _home.formation,
        awayFormation: _away.formation,
        userFormation: _userTeam.formation,
        homeSubsMade: _home.subsMade,
        awaySubsMade: _away.subsMade,
        userSubsRemaining: max(0, 5 - _userTeam.subsMade),
        userMentality: _userTeam.mentality,
        userPressing: _userTeam.pressing,
        userTempo: _userTeam.tempo,
        userWidth: _userTeam.width,
        userPassingStyle: _userTeam.passingStyle,
        userDefensiveLine: _userTeam.defensiveLine,
        userAttackFocus: _userTeam.attackFocus,
      );

  /// Следующий такт матча. Полностью детерминирован при той же истории заказов.
  MatchBeat nextBeat() {
    if (_phase == MatchPhase.finished) {
      throw StateError('Матч уже завершён');
    }

    // Перерыв: после паузы начинаем второй тайм.
    if (_phase == MatchPhase.halfTime) {
      _phase = MatchPhase.secondHalf;
      _clock = _firstHalfEnd;
      _nextPossessionHome = !_initialKickoffHome;
      _forceKickoff = true;
      _nextStartPoint = null;
      for (final player in [..._home.players, ..._away.players]) {
        if (player.active) player.energy = (player.energy + 10).clamp(0.0, 100.0);
      }
      _applyPendingOrders();
      _adaptOpponent();
      return _simulatePossessionBeat(fromHalfTime: true);
    }

    if (_phase == MatchPhase.firstHalf && _clock >= _firstHalfEnd) {
      return _finishHalfBeat();
    }
    if (_phase == MatchPhase.secondHalf && _clock >= _secondHalfEnd) {
      return _finishMatchBeat();
    }

    _applyPendingOrders();
    _adaptOpponent();
    return _simulatePossessionBeat(fromHalfTime: false);
  }

  /// Доигрывает матч до конца без анимации (текущие установки сохраняются).
  MatchReport simulateToEnd() {
    var guard = 0;
    while (_phase != MatchPhase.finished) {
      nextBeat();
      if (++guard > 2000) throw StateError('Слишком много тактов матча');
    }
    return _report!;
  }

  // -------------------------------------------------------------------------
  // Очередь изменений
  // -------------------------------------------------------------------------

  void _applyPendingOrders() {
    _startupEvents.clear();
    if (_pendingOrders.isEmpty) return;
    final orders = List<CoachOrders>.of(_pendingOrders);
    _pendingOrders.clear();
    var appliedManual = false;
    AssistantAction? appliedAssistantAction;
    String? appliedAssistantProblemKey;
    for (final order in orders) {
      if (order.isEmpty) continue;
      final isAssistant = identical(order, _pendingAssistantAction?.orders);
      final result = _userTeam.applyOrders(order);
      if (result.isEmpty) {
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
      final minute = _currentMinute;
      _changes.add(MatchChangeRecord(
        minute: minute,
        clubId: _userTeam.club.id,
        changes: List<String>.unmodifiable(result.changes),
        substitutions: List<MatchSubstitution>.unmodifiable(result.substitutions.map((s) => s.publicSwap)),
        note: assistantActionTitle != null ? 'assistant:$assistantActionTitle' : order.note,
      ));
      if (result.changes.isNotEmpty) {
        _startupEvents.add(BeatEvent(
          offset: 0,
          type: BeatEventType.tactical,
          text: 'Тренерский штаб (${_userTeam.club.shortName}): ${result.changes.join('; ')}.',
          clubId: _userTeam.club.id,
          important: true,
        ));
      }
      for (final sub in result.substitutions) {
        final text = MatchCommentaryBank.substitution(_commentaryCtx(
          playerName: sub.outPlayer.shortName,
          playerInName: sub.inPlayer.shortName,
          clubName: _userTeam.club.shortName,
          playerId: sub.outPlayer.id,
          isHomeTeam: _isHomeTeamState(_userTeam),
        ));
        _startupEvents.add(BeatEvent(
          offset: 0,
          type: BeatEventType.substitution,
          text: text,
          clubId: _userTeam.club.id,
          playerId: sub.outPlayer.id,
          playerName: sub.outPlayer.shortName,
          playerInId: sub.inPlayer.id,
          playerInName: sub.inPlayer.shortName,
          important: true,
        ));
        _reportEvents.add(MatchEvent(
          minute: minute,
          type: MatchEventType.substitution,
          clubId: _userTeam.club.id,
          playerId: sub.outPlayer.id,
          playerName: sub.outPlayer.shortName,
          playerInId: sub.inPlayer.id,
          playerInName: sub.inPlayer.shortName,
          text: "$minute' $text",
        ));
      }
    }
    if (appliedAssistantAction != null && appliedAssistantProblemKey != null) {
      assistant.onActionApplied(appliedAssistantAction, _buildAssistantContext(), appliedAssistantProblemKey);
    } else if (appliedManual) {
      assistant.onExternalChange(_buildAssistantContext());
    }
  }

  // -------------------------------------------------------------------------
  // Адаптация соперника (ИИ)
  // -------------------------------------------------------------------------

  _TeamState get _opponentTeam => _home.isUser ? _away : _home;

  _StatsAccumulator get _userStats => _home.isUser ? _homeStats : _awayStats;

  void _adaptOpponent() {
    if (_phase == MatchPhase.finished) return;
    final minute = _currentMinute;
    if (minute < _nextOpponentAdaptMinute) return;
    _nextOpponentAdaptMinute = minute + 8 + _rng.nextInt(4);

    final opp = _opponentTeam;
    final user = _userTeam;
    final oppPlan = opp.toPlan();
    CoachOrders? tactical;

    // 1. Счёт и время: отыгрываемся или удерживаем преимущество.
    if (opp.goals < user.goals && minute >= 50) {
      tactical = CoachOrders(
        mentality: minute >= 72 ? 'attacking' : 'positive',
        tempo: 2,
        pressing: 2,
        defensiveLine: 1,
        width: 2,
        attackFocus: 'balanced',
      );
    } else if (opp.goals == user.goals && minute >= 68) {
      tactical = CoachOrders(mentality: 'positive', tempo: 2, pressing: 2, width: 2, attackFocus: 'balanced');
    } else if (opp.goals > user.goals && minute >= 66) {
      tactical = CoachOrders(mentality: 'cautious', tempo: 0, defensiveLine: 0, width: 0);
    } else if (minute >= 18) {
      // 2. Реакция на устойчивые проблемы в обороне по фактическим метрикам.
      final expected = _computeExpected();
      final userHome = _home.isUser;
      final userExpected = userHome ? expected.home : expected.away;
      final userProfile = userHome ? expected.homeProfile : expected.awayProfile;
      final stats = _userStats;
      final possessions = max(1, stats.possessions);
      final totalEntries = stats.finalThirdEntriesByChannel.values.fold<int>(0, (a, b) => a + b);
      final centers = (stats.finalThirdEntriesByChannel[PitchChannel.center] ?? 0);
      final expectedCenterRate =
          (userExpected.finalThirdEntries / max(1.0, userExpected.expectedPossessions)) * userProfile.corridorShares[1];
      final centerRate = centers / possessions;
      final centerDanger = stats.possessions >= 16 &&
          centers >= 4 &&
          centerRate > max(expectedCenterRate * 1.35, expectedCenterRate + 0.03);
      if (centerDanger) {
        if (oppPlan.defensiveLine > 0 || oppPlan.pressing > 1 || oppPlan.width > 0) {
          tactical = CoachOrders(
            defensiveLine: 0,
            pressing: min(oppPlan.pressing, 1),
            width: 0,
            mentality: oppPlan.mentality == 'attacking' ? 'positive' : null,
          );
        } else if (oppPlan.formation != '4-2-3-1' && opp.activePlayers.length == 11) {
          tactical = CoachOrders(formation: '4-2-3-1', defensiveLine: 0, pressing: 1);
        }
      } else if (totalEntries >= 5) {
        final left = stats.corridorEntries(0);
        final right = stats.corridorEntries(2);
        final flankOverload = left / totalEntries > 0.42 || right / totalEntries > 0.42;
        if (flankOverload && (oppPlan.width > 0 || oppPlan.defensiveLine > 0)) {
          tactical = CoachOrders(width: 0, defensiveLine: max(0, oppPlan.defensiveLine - 1));
        }
      }
    }

    final changes = <String>[];
    final appliedSubs = <MatchSubstitution>[];
    final subEvents = <BeatEvent>[];
    final subReportEvents = <MatchEvent>[];

    if (tactical != null && !tactical.isEmpty) {
      final result = opp.applyOrders(tactical);
      changes.addAll(result.changes);
    }

    // 3. Точечная замена уставшего игрока во второй половине.
    if (minute >= 58 && opp.subsMade < 5) {
      final tired = opp.activePlayers.where((p) => p.slot != 'GK' && p.energy < 42).toList()
        ..sort((a, b) => a.energy.compareTo(b.energy));
      if (tired.isNotEmpty) {
        final incoming = opp.bestBenchForSlot(tired.first.slot);
        if (incoming != null) {
          final result = opp.applyOrders(CoachOrders(substitutions: [
            MatchSubstitution(outPlayerId: tired.first.player.id, inPlayerId: incoming.player.id),
          ]));
          for (var i = 0; i < result.substitutions.length; i++) {
            final sub = result.substitutions[i];
            final publicSwap = sub.publicSwap;
            appliedSubs.add(publicSwap);
            final text = MatchCommentaryBank.substitution(_commentaryCtx(
              playerName: sub.outPlayer.shortName,
              playerInName: sub.inPlayer.shortName,
              clubName: opp.club.shortName,
              playerId: sub.outPlayer.id,
              isHomeTeam: _isHomeTeamState(opp),
            ));
            subEvents.add(BeatEvent(
              offset: 0,
              type: BeatEventType.substitution,
              text: text,
              clubId: opp.club.id,
              playerId: sub.outPlayer.id,
              playerName: sub.outPlayer.shortName,
              playerInId: sub.inPlayer.id,
              playerInName: sub.inPlayer.shortName,
              important: true,
            ));
            subReportEvents.add(MatchEvent(
              minute: minute,
              type: MatchEventType.substitution,
              clubId: opp.club.id,
              playerId: sub.outPlayer.id,
              playerName: sub.outPlayer.shortName,
              playerInId: sub.inPlayer.id,
              playerInName: sub.inPlayer.shortName,
              text: "$minute' $text",
            ));
          }
        }
      }
    }

    if (changes.isEmpty && appliedSubs.isEmpty) return;
    _opponentChanges.add(MatchChangeRecord(
      minute: minute,
      clubId: opp.club.id,
      changes: List<String>.unmodifiable(changes),
      substitutions: List<MatchSubstitution>.unmodifiable(appliedSubs),
      note: 'ai_adaptation',
    ));
    final summaries = <String>[];
    if (changes.isNotEmpty) {
      final text = 'Соперник перестраивается (${opp.club.shortName}): ${changes.join('; ')}.';
      _startupEvents.add(BeatEvent(
        offset: 0,
        type: BeatEventType.tactical,
        text: text,
        clubId: opp.club.id,
        important: true,
      ));
      summaries.add(changes.join('; '));
    }
    if (subEvents.isNotEmpty) {
      _startupEvents.addAll(subEvents);
      _reportEvents.addAll(subReportEvents);
      for (final sub in appliedSubs) {
        final outName = data.playerById(sub.outPlayerId)?.shortName ?? sub.outPlayerId;
        final inName = data.playerById(sub.inPlayerId)?.shortName ?? sub.inPlayerId;
        summaries.add('замена: $outName → $inName');
      }
    }
    assistant.onOpponentChanged(_buildAssistantContext(), '${opp.club.shortName}: ${summaries.join('; ')}.');
  }

  // -------------------------------------------------------------------------
  // Специальные такты
  // -------------------------------------------------------------------------

  MatchBeat _finishHalfBeat() {
    _phase = MatchPhase.halfTime;
    _beatIndex++;
    final text = MatchCommentaryBank.halftime(_commentaryCtx(minute: 45));
    final minute = 45;
    _reportEvents.add(MatchEvent(minute: minute, type: MatchEventType.halftime, text: "45' $text"));
    final ctx = _buildAssistantContext().copyWith(minute: minute);
    final summary = assistant.buildHalfTimeSummary(ctx, expectation: expectation);
    _halfTimeSummary = summary;
    assistant.addHalfTimeMessage(ctx, summary);
    return _staticBeat(
      kind: BeatKind.halftime,
      events: [BeatEvent(offset: 0, type: BeatEventType.halftime, text: text, important: true)],
    );
  }

  MatchBeat _finishMatchBeat() {
    _phase = MatchPhase.finished;
    _beatIndex++;
    final text = MatchCommentaryBank.fulltime(_commentaryCtx(minute: 90));
    _reportEvents.add(MatchEvent(minute: 90, type: MatchEventType.fulltime, text: "90' $text"));
    final beat = _staticBeat(
      kind: BeatKind.fulltime,
      events: [BeatEvent(offset: 0, type: BeatEventType.fulltime, text: text, important: true)],
    );
    _report = _buildReport();
    return beat;
  }

  MatchBeat _staticBeat({required BeatKind kind, required List<BeatEvent> events}) {
    return MatchBeat(
      index: _beatIndex,
      startSecond: _clock,
      endSecond: _clock,
      kind: kind,
      homePossession: _lastPossessionHome,
      possessionClubId: _lastPossessionHome ? homeClub.id : awayClub.id,
      ballPath: const [],
      startAnchors: Map<String, PitchPoint>.unmodifiable(_lastAnchors),
      endAnchors: Map<String, PitchPoint>.unmodifiable(_lastAnchors),
      events: List<BeatEvent>.unmodifiable(events),
      homeScore: _home.goals,
      awayScore: _away.goals,
    );
  }

  bool _lastPossessionHome = true;

  // -------------------------------------------------------------------------
  // Симуляция одного владения
  // -------------------------------------------------------------------------

  MatchBeat _simulatePossessionBeat({required bool fromHalfTime}) {
    final halfEnd = _phase == MatchPhase.firstHalf ? _firstHalfEnd : _secondHalfEnd;
    final homePossesses = _nextPossessionHome;
    _lastPossessionHome = homePossesses;
    final attackTeam = homePossesses ? _home : _away;
    final defendTeam = homePossesses ? _away : _home;
    _homeOrAway(homePossesses).possessions++;
    final attackExpected = _computeExpected();
    final attackRates = homePossesses ? attackExpected.home : attackExpected.away;
    final defendRates = homePossesses ? attackExpected.away : attackExpected.home;
    final attackProfile = homePossesses ? attackExpected.homeProfile : attackExpected.awayProfile;
    final defendProfile = homePossesses ? attackExpected.awayProfile : attackExpected.homeProfile;

    // 1. Стартовые позиции: мяч всегда начинает эпизод у игрока, который вёл его
    // в предыдущем такте (или у ближайшего полевого после возобновления).
    final fallbackStart = _pickStartPoint(attackTeam);
    _TeamPlayer? carrier;
    PitchPoint? carrierStoredOwn;
    if (_visualCarrierId != null && _visualCarrierHome == homePossesses) {
      final candidate = attackTeam.playerById(_visualCarrierId!);
      if (candidate != null) {
        final stored = (homePossesses ? _homeOwnPositions : _awayOwnPositions)[candidate.player.id];
        if (stored != null) {
          carrier = candidate;
          carrierStoredOwn = stored;
        }
      }
    }
    var startPoint = carrier != null ? carrierStoredOwn! : fallbackStart;
    final homeOwnStartBall = homePossesses ? startPoint : PitchPoint(1.0 - startPoint.x, 1.0 - startPoint.y);
    final awayOwnStartBall = homePossesses ? PitchPoint(1.0 - startPoint.x, 1.0 - startPoint.y) : startPoint;
    final homeStartOwn = _startOwnPositions(_home, homeOwnStartBall, homePossesses);
    final awayStartOwn = _startOwnPositions(_away, awayOwnStartBall, !homePossesses);
    final attackStartOwn = homePossesses ? homeStartOwn : awayStartOwn;
    if (carrier == null) {
      carrier = _nearestPlayer(attackTeam, attackStartOwn, startPoint) ?? attackTeam.activePlayers.first;
      startPoint = attackStartOwn[carrier.player.id] ?? startPoint;
    }
    final startDisplay = <String, PitchPoint>{
      for (final entry in homeStartOwn.entries) entry.key: _toDisplay(ownerHome: true, point: entry.value),
      for (final entry in awayStartOwn.entries) entry.key: _toDisplay(ownerHome: false, point: entry.value),
    };
    final carrierStart = startDisplay[carrier.player.id]!;
    // Сохраняем поток случайности прежнего выбора пасующего.
    _pickPlayer(attackTeam, zoneForPoint(startPoint), _ActionRole.carrier);

    final events = <BeatEvent>[
      if (!_introEmitted)
        BeatEvent(
          offset: 0,
          type: BeatEventType.commentary,
          text: MatchCommentaryBank.intro(data: data, state: state, fixture: fixture),
        ),
      ..._startupEvents,
    ];
    _introEmitted = true;
    _startupEvents.clear();
    final wasKickoff = _forceKickoff || fromHalfTime;
    if (wasKickoff) {
      events.add(BeatEvent(
        offset: 0.01,
        type: BeatEventType.kickoff,
        text: MatchCommentaryBank.kickoff(_commentaryCtx(
          extra: fromHalfTime ? 'second' : (_beatIndex == 0 ? 'first' : 'after_goal'),
        )),
        important: true,
      ));
    }

    final pEntry = _clamp(attackRates.finalThirdEntries / max(1.0, attackRates.expectedPossessions), 0.04, 0.85);
    final pShot = min(pEntry, _clamp(attackRates.shots / max(1.0, attackRates.expectedPossessions), 0.01, 0.80));
    final roll = _rng.nextDouble();
    final modelPlannedShot = roll < pShot;
    var wantShot = modelPlannedShot;
    var wantEntry = !wantShot && roll < pEntry;

    final eventsExtra = <BeatEvent>[];
    var outcome = _BeatOutcome.turnover;
    PitchZone? turnoverZoneOwn;
    var primaryKind = BeatKind.buildUp;
    var shotXg = 0.0;
    var shotZone = const PitchZone(PitchThird.finalThird, PitchChannel.center);
    final displayTracks = <String, List<BallKeyframe>>{};
    final endOverrides = <String, PitchPoint>{};
    late List<BallKeyframe> ballPathDisplay;
    PitchPoint endpointDisplay = carrierStart;
    _TeamPlayer? nextCarrier;
    var nextPossessionHome = homePossesses;
    var forceKickoffNext = false;

    // -----------------------------------------------------------------------
    // Визуальная хореография такта. Все решения ниже детерминированы и не
    // тратят случайность, чтобы статистика и исходы матча не менялись.
    // -----------------------------------------------------------------------
    final attackSign = attackTeam.isUser ? 1.0 : -1.0;
    final posNow = <String, PitchPoint>{...startDisplay};
    final trackMap = <String, List<BallKeyframe>>{};
    final travel = <String, double>{};
    final touched = <String>{carrier.player.id};
    final ballKeys = <BallKeyframe>[BallKeyframe(0.0, carrierStart.x, carrierStart.y)];
    var current = carrier;
    var cursor = 0.0;
    var passCount = 0;
    var longPassCount = 0;
    var lastPasser = carrier;
    var lastReceiver = carrier;
    _TeamPlayer? lossTackler;
    _TeamPlayer? lossVictim;
    var lossIntercepted = false;
    var lastActionWasCarry = false;
    var earlyLoss = false;
    var shotTriggered = false;
    var riskRollIndex = 0;
    var riskFailureEnabled = false;

    double dist(PitchPoint a, PitchPoint b) {
      final dx = a.x - b.x;
      final dy = a.y - b.y;
      return sqrt(dx * dx + dy * dy);
    }

    double stableNoise(String salt) {
      var h = (_beatIndex * 131 + salt.length * 17) & 0x7fffffff;
      for (final unit in salt.codeUnits) {
        h = (h * 33 + unit) & 0x7fffffff;
      }
      return (h % 1000) / 1000.0;
    }

    void putTrack(String id, double t, PitchPoint p) {
      final keys = trackMap.putIfAbsent(id, () {
        final s = startDisplay[id]!;
        return <BallKeyframe>[BallKeyframe(0.0, s.x, s.y)];
      });
      final clamped = t.clamp(0.0, 1.0).toDouble();
      if (clamped <= keys.last.offset + 1e-6) {
        keys[keys.length - 1] = BallKeyframe(keys.last.offset, p.x, p.y);
      } else {
        keys.add(BallKeyframe(clamped, p.x, p.y));
      }
      posNow[id] = p;
    }

    void addBall(double t, PitchPoint p) {
      final clamped = t.clamp(0.0, 1.0).toDouble();
      if (clamped <= ballKeys.last.offset + 1e-6) {
        if ((clamped - ballKeys.last.offset).abs() <= 1e-6 && ballKeys.length > 1) {
          ballKeys[ballKeys.length - 1] = BallKeyframe(ballKeys.last.offset, p.x, p.y);
        }
        return;
      }
      ballKeys.add(BallKeyframe(clamped, p.x, p.y));
    }

    PitchPoint defPos(String id) => posNow[id] ?? startDisplay[id]!;

    double offsideLineDisplayFor(PitchPoint ballDisplay) {
      final opponentProgress = <double>[];
      for (final dp in defendTeam.activePlayers) {
        final pos = defPos(dp.player.id);
        opponentProgress.add(attackSign == 1 ? pos.x : 1.0 - pos.x);
      }
      final ballProgress = attackSign == 1 ? ballDisplay.x : 1.0 - ballDisplay.x;
      final lineProgress = MatchVisualRules.offsideLine(
        ballX: ballProgress,
        opponentXs: opponentProgress,
      );
      return attackSign == 1 ? lineProgress : 1.0 - lineProgress;
    }

    PitchPoint clampOffsideDisplay(
      PitchPoint point,
      PitchPoint ballDisplay, {
      PitchPoint? preserveFrom,
    }) {
      final lineX = offsideLineDisplayFor(ballDisplay);
      var x = point.x;
      if (attackSign == 1) {
        if (x > lineX) x = lineX;
      } else {
        if (x < lineX) x = lineX;
      }
      if (preserveFrom != null && attackSign * (x - preserveFrom.x) < 0.0) {
        // Не откатываем игрока назад из-за линии оффсайда в том же такте.
        x = preserveFrom.x;
      }
      return x == point.x ? point : PitchPoint(x, point.y);
    }

    double travelLeft(_TeamPlayer p) {
      final cap = p.slot == 'GK' ? 0.075 : 0.225;
      return cap - (travel[p.player.id] ?? 0.0);
    }

    PitchPoint moveActor(
      _TeamPlayer p,
      double startT,
      double endT,
      PitchPoint desired,
      double maxStep, {
      double speedFactor = 1.0,
    }) {
      final id = p.player.id;
      final cur = posNow[id] ?? startDisplay[id]!;
      final sT = startT.clamp(0.0, 0.98).toDouble();
      final eT = endT.clamp(sT + 0.001, 1.0).toDouble();
      putTrack(id, sT, cur);
      final left = travelLeft(p);
      PitchPoint moved;
      if (left <= 1e-4) {
        moved = cur;
      } else {
        // Скорость пропорциональна длительности отрезка такта: за 0.1 такта
        // нельзя пробежать столько же, сколько за весь такт.
        final dt = eT - sT;
        final speedCap = _visualSpeed(p) * speedFactor * dt;
        final stepLimit = min(min(maxStep, speedCap), left);
        moved = _stepToward(cur, desired, stepLimit);
        travel[id] = (travel[id] ?? 0.0) + dist(cur, moved);
      }
      putTrack(id, eT, moved);
      return moved;
    }

    _TeamPlayer? nearestDefenderTo(PitchPoint point, {bool includeGk = false}) {
      _TeamPlayer? best;
      var bestD = double.infinity;
      for (final p in defendTeam.activePlayers) {
        if (!includeGk && p.slot == 'GK') continue;
        final d = dist(defPos(p.player.id), point);
        if (d < bestD) {
          bestD = d;
          best = p;
        }
      }
      return best;
    }

    double pointSegmentDist(PitchPoint p, PitchPoint a, PitchPoint b) {
      final abx = b.x - a.x;
      final aby = b.y - a.y;
      final len2 = abx * abx + aby * aby;
      if (len2 < 1e-12) return dist(p, a);
      final t = (((p.x - a.x) * abx + (p.y - a.y) * aby) / len2).clamp(0.0, 1.0).toDouble();
      return dist(p, PitchPoint(a.x + abx * t, a.y + aby * t));
    }

    _TeamPlayer? nearestDefenderToSegment(PitchPoint a, PitchPoint b) {
      _TeamPlayer? best;
      var bestD = double.infinity;
      for (final p in defendTeam.activePlayers) {
        if (p.slot == 'GK') continue;
        final d = pointSegmentDist(defPos(p.player.id), a, b);
        if (d < bestD) {
          bestD = d;
          best = p;
        }
      }
      return best;
    }

    _TeamPlayer? nearestAttackerTo(PitchPoint point, Set<String> exclude) {
      _TeamPlayer? best;
      var bestD = double.infinity;
      for (final p in attackTeam.activePlayers) {
        if (p.slot == 'GK' || exclude.contains(p.player.id)) continue;
        final d = dist(posNow[p.player.id] ?? startDisplay[p.player.id]!, point);
        if (d < bestD) {
          bestD = d;
          best = p;
        }
      }
      return best;
    }

    double dribbleAbility(_TeamPlayer p) {
      final attr = p.player.attributeValue('dribbling') ?? p.player.overall;
      var value = attr / 100.0;
      for (final instruction in _effectiveInstructions(p)) {
        if (instruction.type == IndividualInstruction.dribbleMore) value += 0.10;
        if (instruction.type == IndividualInstruction.cutInside) value += 0.02;
        if (instruction.type == IndividualInstruction.holdPosition) value -= 0.05;
      }
      return value.clamp(0.0, 1.0).toDouble();
    }

    List<_TeamPlayer> blockersOnPath(PitchPoint origin, PitchPoint target, {double laneWidth = 0.055, double maxDist = 0.30}) {
      final blockers = <_TeamPlayer>[];
      var dx = target.x - origin.x;
      var dy = target.y - origin.y;
      final len = sqrt(dx * dx + dy * dy);
      if (len < 1e-6) {
        dx = attackSign;
        dy = 0;
      } else {
        dx /= len;
        dy /= len;
      }
      final reach = min(len, maxDist);
      final endPoint = PitchPoint(origin.x + dx * reach, origin.y + dy * reach);
      for (final p in defendTeam.activePlayers) {
        if (p.slot == 'GK') continue;
        final dp = defPos(p.player.id);
        final rel = (dp.x - origin.x) * dx + (dp.y - origin.y) * dy;
        if (rel < 0.005 || rel > reach + 0.03) continue;
        if (pointSegmentDist(dp, origin, endPoint) < laneWidth) blockers.add(p);
      }
      blockers.sort((a, b) {
        final ad = dist(defPos(a.player.id), origin);
        final bd = dist(defPos(b.player.id), origin);
        return ad.compareTo(bd);
      });
      return blockers;
    }

    /// Можно ли пройти с мячом вперёд: свободно, либо обыграть ровно
    /// одного соперника на пути, если дриблинг достаточно хороший.
    bool canDribblePast(_TeamPlayer p, PitchPoint origin, PitchPoint target) {
      final blockers = blockersOnPath(origin, target);
      final skill = dribbleAbility(p);
      final roll = stableNoise('dribble:${p.player.id}:${_beatIndex % 17}');
      final defenderAbility = blockers.isEmpty
          ? 0.5
          : ((blockers.first.player.attributeValue('tackling') ?? blockers.first.player.overall) / 100.0)
              .clamp(0.0, 1.0)
              .toDouble();
      return MatchVisualRules.canBeatOneDefender(
        dribbleAbility: skill,
        blockersOnPath: blockers.length,
        roll: roll,
        defenderAbility: defenderAbility,
      );
    }



    PitchPoint aimTarget(PitchPoint fromP, PitchPoint desired) {
      final ahead = attackSign * (desired.x - fromP.x);
      if (ahead < 0.06) {
        return PitchPoint(
          _clamp(fromP.x + attackSign * 0.22, 0.03, 0.97),
          _clamp((fromP.y + desired.y) / 2, 0.12, 0.88),
        );
      }
      return desired;
    }

    int passingStyleFor(_TeamPlayer p) {
      if (p.slot == 'GK') {
        for (final instruction in _effectiveInstructions(p)) {
          if (instruction.type == IndividualInstruction.gkDistribution) {
            if (instruction.value == 'long') return 2;
            if (instruction.value == 'short') return 0;
          }
        }
      }
      return attackTeam.passingStyle;
    }

    /// Выбор открытого адресата по общим правилам команды и установкам тренера:
    /// вперёд важнее, короткий открытый пас важнее дальнего, назад — только
    /// когда все варианты впереди перекрыты, и только коротко.
    _PassCandidate? choosePass({
      required _TeamPlayer from,
      required PitchPoint target,
      required bool allowLong,
      Set<String> exclude = const {},
      _PassBand band = _PassBand.any,
    }) {
      final fromP = posNow[from.player.id] ?? startDisplay[from.player.id]!;
      final aim = aimTarget(fromP, target);
      final fromOwn = _toDisplay(ownerHome: homePossesses, point: fromP);
      final fromProgress = fromOwn.x;
      final style = passingStyleFor(from);
      final tempo = attackTeam.tempo;
      final maxReach = allowLong || style == 2 || band == _PassBand.longForward ? 0.74 : 0.30;
      final fromInstructions = _effectiveInstructions(from);
      final throughBalls = fromInstructions.any((i) => i.type == IndividualInstruction.throughBalls);
      final crossMore = fromInstructions.any((i) => i.type == IndividualInstruction.crossMore);
      final runsBehind = fromInstructions.any((i) => i.type == IndividualInstruction.runsBehind);
      final passTolerance = throughBalls ? 0.010 : 0.0;
      final passerAbility =
          ((from.player.attributeValue('passing') ?? from.player.overall) / 100.0).clamp(0.0, 1.0).toDouble();
      final candidates = <_PassCandidate>[];
      for (final p in attackTeam.activePlayers) {
        final id = p.player.id;
        if (id == from.player.id || p.slot == 'GK' || touched.contains(id) || exclude.contains(id)) continue;
        final rP = posNow[id] ?? startDisplay[id]!;
        final d = dist(fromP, rP);
        if (d < 0.045 || d > maxReach) continue;
        final longPass = d > 0.25;
        final forward = attackSign * (rP.x - fromP.x);
        final receiverOwn = _toDisplay(ownerHome: homePossesses, point: rP);
        final backward = forward < -0.012;
        // Короткий стиль паса не ищет длинные передачи (кроме явного
        // длинного bands-запроса); смешанный и длинный — рассматривают.
        if (style == 0 && longPass && band != _PassBand.longForward) continue;
        if (!allowLong && style != 2 && band != _PassBand.longForward && longPass) continue;
        // Откат — только короткий, а не через полполя.
        const maxBack = 0.16;
        if (backward && d > maxBack) continue;
        if (band == _PassBand.shortForwardOrSide && (backward || longPass)) continue;
        if (band == _PassBand.longForward && (backward || !longPass)) continue;
        if (band == _PassBand.resetBack && !backward) continue;
        var lane = double.infinity;
        var openness = double.infinity;
        for (final dp in defendTeam.activePlayers) {
          if (dp.slot == 'GK') continue;
          final dpos = defPos(dp.player.id);
          final ld = pointSegmentDist(dpos, fromP, rP);
          if (ld < lane) lane = ld;
          final od = dist(dpos, rP);
          if (od < openness) openness = od;
        }
        final open = MatchVisualRules.isPassOpen(
          laneClearance: lane,
          receiverOpenness: openness,
          longPass: longPass,
          tolerance: passTolerance,
        );
        final risk = MatchVisualRules.passRisk(
          laneClearance: lane,
          receiverOpenness: openness,
          longPass: longPass,
          distance: d,
          passerAbility: passerAbility,
          tolerance: passTolerance,
        );
        var cost = 0.0;
        if (backward) {
          // Небольшой откат — крайний вариант, когда впереди всё перекрыто.
          cost += 0.32 + d * 1.55 + (-forward) * 0.55;
          if (fromProgress > 0.55) cost += 0.12;
          if (fromProgress > 0.67) cost += 0.10;
        } else if (longPass) {
          cost += 0.22 + d * 0.45;
          if (forward > 0.0) {
            cost -= min(forward, 0.45) * 0.65;
            if (throughBalls) cost -= min(forward, 0.25) * 0.18;
          }
          cost += dist(rP, aim) * 0.15;
        } else {
          // Короткий пас: ближайший открытый партнёр важнее дальнего.
          cost += d * 1.15;
          if (forward > 0.0) {
            cost -= min(forward, 0.25) * 0.90;
            if (throughBalls) cost -= min(forward, 0.25) * 0.16;
          } else {
            cost += 0.02;
          }
          cost += dist(rP, aim) * 0.20;
        }
        // Плотная опека, узкая линия паса и риск перехвата делают вариант хуже.
        cost += (0.075 - lane).clamp(0.0, 0.20).toDouble() * 1.4;
        cost += (0.080 - openness).clamp(0.0, 0.20).toDouble() * 1.1;
        cost += risk * 0.14;
        if (!backward && const {'ST', 'LW', 'RW', 'AM'}.contains(p.slot)) cost -= 0.025;
        if (backward && const {'CB', 'LB', 'RB'}.contains(p.slot)) cost += 0.08;
        // Установки тренера: стиль паса, темп, акцент атаки и указания.
        if (style == 0) {
          if (longPass) {
            cost += 0.25;
          } else {
            cost -= 0.04;
          }
        } else if (style == 2) {
          if (longPass) {
            cost -= 0.22;
            if (forward > 0.05) cost -= 0.06;
          } else {
            cost += 0.07;
          }
        }
        if (!backward && forward > 0) {
          if (tempo >= 2) cost -= min(forward, 0.30) * 0.14;
          if (tempo == 0) cost += min(forward, 0.30) * 0.03;
        }
        if (longPass && !backward && tempo >= 2) cost -= 0.03;
        switch (attackTeam.attackFocus) {
          case 'left':
            if (receiverOwn.y < 0.38) {
              cost -= 0.05;
            } else if (receiverOwn.y > 0.62) {
              cost += 0.025;
            }
            break;
          case 'right':
            if (receiverOwn.y > 0.62) {
              cost -= 0.05;
            } else if (receiverOwn.y < 0.38) {
              cost += 0.025;
            }
            break;
          case 'center':
            if (receiverOwn.y >= 0.34 && receiverOwn.y <= 0.66) {
              cost -= 0.045;
            } else {
              cost += 0.015;
            }
            break;
          default:
            break;
        }
        if (crossMore && !backward && forward > 0.04 &&
            (receiverOwn.x > 0.66 || receiverOwn.y < 0.20 || receiverOwn.y > 0.80)) {
          cost -= 0.04;
        }
        final receiverRunsBehind =
            _effectiveInstructions(p).any((i) => i.type == IndividualInstruction.runsBehind);
        if ((receiverRunsBehind || runsBehind) && !backward && forward > 0.04) {
          cost -= 0.03;
        }
        cost -= min(openness, 0.18) * 0.25;
        cost += stableNoise('recv:$id:$passCount') * 0.10 - 0.05;
        candidates.add(_PassCandidate(
          player: p,
          cost: cost,
          backward: backward,
          longPass: longPass,
          open: open,
          risk: risk,
        ));
      }
      final openCandidates = candidates.where((c) => c.open).toList();
      if (openCandidates.isEmpty) return null;
      if (band != _PassBand.any) {
        // Внутри выбранной категории берём лучший по стоимости.
        _PassCandidate? best;
        var bestCost = double.infinity;
        for (final c in openCandidates) {
          if (c.cost < bestCost) {
            bestCost = c.cost;
            best = c;
          }
        }
        return best;
      }
      final nonBack = openCandidates.where((c) => !c.backward).toList();
      List<_PassCandidate> pool;
      if (nonBack.isNotEmpty) {
        // Назад отдаём только тогда, когда впереди/поперёк нет открытого
        // партнёра. Длинный пас выбираем первым только при длинном стиле
        // (или когда коротких открытых вариантов нет).
        final shortNonBack = nonBack.where((c) => !c.longPass).toList();
        final longNonBack = nonBack.where((c) => c.longPass).toList();
        if (style == 2) {
          pool = longNonBack.isNotEmpty ? longNonBack : shortNonBack;
        } else if (style == 1) {
          // Смешанный стиль сравнивает короткие и длинные открытые варианты
          // по стоимости: длинный выбирается, когда он реально выгоднее.
          pool = nonBack;
        } else {
          pool = shortNonBack.isNotEmpty ? shortNonBack : longNonBack;
        }
        if (pool.isEmpty) pool = nonBack;
      } else {
        pool = openCandidates.where((c) => c.backward).toList();
        if (pool.isEmpty) pool = openCandidates;
      }
      _PassCandidate? best;
      var bestCost = double.infinity;
      for (final c in pool) {
        if (c.cost < bestCost) {
          bestCost = c.cost;
          best = c;
        }
      }
      return best;
    }

    _TeamPlayer? chooseReceiver({
      required _TeamPlayer from,
      required PitchPoint target,
      required bool allowLong,
      Set<String> exclude = const {},
    }) {
      return choosePass(from: from, target: target, allowLong: allowLong, exclude: exclude)?.player;
    }

    /// Смещение к цели с обходом ближайших соперников: игрок не идёт
    /// напрямую в соперника, а меняет траекторию (в сторону/вперёд), и
    /// никогда не откатывается назад от чужих ворот.
    PitchPoint steerTarget(PitchPoint fromP, PitchPoint desired, {double radius = 0.16, double lateral = 0.07}) {
      var target = desired;
      final rawForward = attackSign * (target.x - fromP.x);
      if (rawForward < 0.01) {
        target = PitchPoint(
          _clamp(fromP.x + attackSign * 0.06, 0.03, 0.97),
          target.y,
        );
      }
      final blockers = blockersOnPath(fromP, target, laneWidth: 0.065, maxDist: 0.26);
      if (blockers.isNotEmpty) {
        final dx = target.x - fromP.x;
        final dy = target.y - fromP.y;
        final len = sqrt(dx * dx + dy * dy);
        final ux = len > 1e-6 ? dx / len : attackSign;
        final uy = len > 1e-6 ? dy / len : 0.0;
        final step = _clamp(len, 0.04, 0.10);
        PitchPoint curved(double side) => PitchPoint(
              _clamp(fromP.x + ux * step - uy * side * lateral, 0.03, 0.97),
              _clamp(fromP.y + uy * step + ux * side * lateral, 0.04, 0.96),
            );
        double clearance(PitchPoint pt) {
          var best = 1.0;
          for (final dp in defendTeam.activePlayers) {
            if (dp.slot == 'GK') continue;
            final d = pointSegmentDist(defPos(dp.player.id), fromP, pt);
            if (d < best) best = d;
          }
          return best;
        }

        final left = curved(1);
        final right = curved(-1);
        final cl = clearance(left);
        final cr = clearance(right);
        if (cl != cr) {
          target = cl > cr ? left : right;
        } else {
          final side = stableNoise(
            'steer:${fromP.x.toStringAsFixed(3)}:${fromP.y.toStringAsFixed(3)}:${_beatIndex % 13}',
          ) > 0.5 ? 1.0 : -1.0;
          target = side > 0 ? left : right;
        }
      }
      // Даже если путь формально свободен, при близком сопернике уходим
      // в сторону от него, а не бежим вплотную.
      _TeamPlayer? near;
      var nearD = radius;
      for (final dp in defendTeam.activePlayers) {
        if (dp.slot == 'GK') continue;
        final d = dist(defPos(dp.player.id), target);
        if (d < nearD) {
          nearD = d;
          near = dp;
        }
      }
      if (near != null) {
        final dp = defPos(near.player.id);
        final dy = target.y - dp.y;
        final sideY = dy.abs() > 1e-4
            ? (dy > 0 ? 1.0 : -1.0)
            : (stableNoise('evade:${near.player.id}:${_beatIndex % 11}') > 0.5 ? 1.0 : -1.0);
        final push = (radius - nearD) / radius * lateral;
        target = PitchPoint(
          _clamp(target.x + attackSign * push * 0.25, 0.03, 0.97),
          _clamp(target.y + sideY * push, 0.04, 0.96),
        );
      }
      if (attackSign * (target.x - fromP.x) < 0.0) {
        target = PitchPoint(fromP.x, target.y);
      }
      return target;
    }

    /// Движение принимающего под передачу: только вперёд/в свободную зону,
    /// с уходом от опекающего соперника.
    PitchPoint receiveRunTarget(PitchPoint rStart, PitchPoint aim, {double maxStep = 0.085}) {
      PitchPoint base;
      if (attackSign * (aim.x - rStart.x) > 0.012) {
        base = _stepToward(rStart, aim, maxStep);
      } else {
        base = PitchPoint(
          _clamp(rStart.x + attackSign * maxStep, 0.03, 0.97),
          rStart.y,
        );
      }
      final safe = steerTarget(rStart, base, radius: 0.13, lateral: 0.055);
      var end = _stepToward(rStart, safe, maxStep);
      if (attackSign * (end.x - rStart.x) < 0.0) {
        end = PitchPoint(rStart.x, end.y);
      }
      return end;
    }

    PitchPoint supportTargetFor(PitchPoint fromP, PitchPoint target) {
      var ux = target.x - fromP.x;
      var uy = target.y - fromP.y;
      final len = sqrt(ux * ux + uy * uy);
      if (len < 1e-6) {
        ux = attackSign;
        uy = 0;
      } else {
        ux /= len;
        uy /= len;
      }
      if (attackSign * ux < 0.25) {
        // Поддержка атаки: после передачи смещаемся вперёд/вбок, а не назад.
        ux = attackSign * 0.45;
        final nl = sqrt(ux * ux + uy * uy);
        if (nl > 1e-6) {
          ux /= nl;
          uy /= nl;
        }
      }
      final near = nearestDefenderTo(fromP);
      if (near != null) {
        final dp = defPos(near.player.id);
        final dx = fromP.x - dp.x;
        final dy = fromP.y - dp.y;
        final dl = sqrt(dx * dx + dy * dy);
        if (dl > 1e-6 && dl < 0.18) {
          uy += (dy >= 0 ? 1.0 : -1.0) * 0.35;
          final nl = sqrt(ux * ux + uy * uy);
          if (nl > 1e-6) {
            ux /= nl;
            uy /= nl;
          }
        }
      }
      var tx = fromP.x + ux * 0.05;
      final ty = fromP.y + uy * 0.05;
      if (attackSign * (tx - fromP.x) < 0.012) {
        tx = fromP.x + attackSign * 0.03;
      }
      return PitchPoint(
        _clamp(tx, 0.03, 0.97),
        _clamp(ty, 0.03, 0.97),
      );
    }

    _TeamPlayer? doPass({
      _TeamPlayer? receiver,
      required PitchPoint target,
      bool allowLong = false,
      double recvStep = 0.06,
      PitchPoint? forcedReception,
      double? forcedDuration,
      Set<String> exclude = const {},
    }) {
      final from = current;
      final fromId = from.player.id;
      final fromP = posNow[fromId] ?? startDisplay[fromId]!;
      var to = receiver;
      if (to == null) {
        to = chooseReceiver(from: from, target: target, allowLong: allowLong, exclude: exclude);
        to ??= chooseReceiver(from: from, target: target, allowLong: true, exclude: exclude);
      }
      if (to == null) return null;
      final toId = to.player.id;
      final rStart = posNow[toId] ?? startDisplay[toId]!;
      final d = dist(fromP, rStart);
      final aim = aimTarget(fromP, target);
      final desiredRecv = clampOffsideDisplay(
        forcedReception ?? receiveRunTarget(rStart, aim),
        fromP,
        preserveFrom: rStart,
      );
      final duration = forcedDuration ?? (d > 0.25 ? 0.20 : 0.16);
      final tStart = cursor;
      final tEnd = min(0.90, tStart + duration);
      if (tEnd <= tStart + 0.025) return null;
      putTrack(fromId, tStart, fromP);
      addBall(tStart, fromP);
      final recvEnd = moveActor(to, tStart, tEnd, desiredRecv, recvStep, speedFactor: 1.02);
      addBall(tEnd, recvEnd);
      final supportStart = min(0.92, tEnd + 0.015);
      final supportEnd = min(0.95, supportStart + 0.10);
      if (supportEnd > supportStart + 0.01) {
        final supportTarget = clampOffsideDisplay(
          supportTargetFor(fromP, target),
          posNow[toId] ?? rStart,
          preserveFrom: fromP,
        );
        moveActor(from, supportStart, supportEnd, supportTarget, 0.042);
      }
      touched.add(toId);
      lastPasser = from;
      lastReceiver = to;
      passCount++;
      final longPass = d > 0.25;
      if (longPass) longPassCount++;
      final passingStats = _homeOrAway(homePossesses);
      passingStats.passes++;
      passingStats.completedPasses++;
      if (longPass) {
        passingStats.longPasses++;
        passingStats.completedLongPasses++;
      }
      lastActionWasCarry = false;
      current = to;
      cursor = tEnd + 0.02;
      return to;
    }

    void doDribble(PitchPoint target, {double duration = 0.11, double maxStep = 0.075}) {
      final p = current;
      final id = p.player.id;
      final fromP = posNow[id] ?? startDisplay[id]!;
      var desired = target;
      if (attackSign * (desired.x - fromP.x) < 0.012) {
        // Ведение только вперёд: даже если точка сценария позади, игрок
        // продвигает мяч к чужим воротам.
        desired = PitchPoint(
          _clamp(fromP.x + attackSign * 0.10, 0.03, 0.97),
          desired.y,
        );
      }
      final blockers = blockersOnPath(fromP, desired, laneWidth: 0.06, maxDist: 0.28);
      final canBeat = blockers.length == 1 && canDribblePast(p, fromP, desired);
      if (canBeat) {
        // Обыгрываем ровно одного защитника по дуге в свободную сторону.
        final dp = defPos(blockers.first.player.id);
        final tx = desired.x - fromP.x;
        final ty = desired.y - fromP.y;
        final tl = sqrt(tx * tx + ty * ty);
        final ddx = dp.x - fromP.x;
        final ddy = dp.y - fromP.y;
        if (tl > 1e-6) {
          final ux = tx / tl;
          final uy = ty / tl;
          final cross = ux * ddy - uy * ddx;
          final noiseSide = stableNoise('beat:${p.player.id}:${_beatIndex % 13}') > 0.5 ? 1.0 : -1.0;
          final side = cross.abs() < 1e-4 ? noiseSide : (cross >= 0 ? 1.0 : -1.0);
          final forwardStep = min(0.085, max(0.045, dist(fromP, dp) + 0.02));
          desired = PitchPoint(
            _clamp(fromP.x + ux * forwardStep - uy * side * 0.075, 0.03, 0.97),
            _clamp(fromP.y + uy * forwardStep + ux * side * 0.075, 0.03, 0.97),
          );
        }
      } else {
        // Стена из соперников или близкий защитник: меняем траекторию —
        // уходим в свободный коридор/в сторону, не упираясь в соперника.
        desired = steerTarget(fromP, desired, radius: 0.16, lateral: 0.075);
      }
      if (attackSign * (desired.x - fromP.x) < 0.0) {
        desired = PitchPoint(fromP.x, desired.y);
      }
      final tStart = cursor;
      final tEnd = min(0.90, tStart + duration);
      if (tEnd <= tStart + 0.02) return;
      putTrack(id, tStart, fromP);
      addBall(tStart, fromP);
      final moved = moveActor(p, tStart, tEnd, desired, maxStep);
      addBall(tEnd, moved);
      if (dist(fromP, moved) > 1e-4) {
        final dribbleStats = _homeOrAway(homePossesses);
        dribbleStats.dribbles++;
        dribbleStats.successfulDribbles++;
      }
      lastActionWasCarry = true;
      cursor = tEnd + 0.01;
    }

    void stageDuel(_TeamPlayer tackler) {
      final c = current;
      final cP = posNow[c.player.id] ?? startDisplay[c.player.id]!;
      final tP = defPos(tackler.player.id);
      final gap = dist(tP, cP);
      final speed = max(0.08, max(_visualSpeed(c), _visualSpeed(tackler)));
      final maxDur = max(0.05, 0.88 - cursor);
      final dur = min(maxDur, max(0.10, gap / (1.7 * speed)));
      final tContact = min(0.88, cursor + dur);
      final contact = PitchPoint((cP.x + tP.x) / 2, (cP.y + tP.y) / 2);
      addBall(cursor, cP);
      putTrack(c.player.id, cursor, cP);
      // Оба игрока сближаются с обычной скоростью: без рывка «сверхзвукового» защитника.
      final cEnd = moveActor(c, cursor, tContact, contact, 0.2, speedFactor: 0.95);
      final tEnd = moveActor(tackler, cursor, tContact, contact, 0.2, speedFactor: 1.02);
      final midT = cursor + (tContact - cursor) * 0.45;
      if (midT > cursor + 0.005 && midT < tContact - 0.005) {
        addBall(midT, PitchPoint((cP.x + cEnd.x) / 2, (cP.y + cEnd.y) / 2));
      }
      addBall(tContact, tEnd);
      putTrack(c.player.id, tContact, cEnd);
      lossTackler = tackler;
      lossVictim = c;
      lossIntercepted = false;
      endpointDisplay = tEnd;
      nextCarrier = tackler;
      nextPossessionHome = !homePossesses;
      current = tackler;
      cursor = tContact;
    }

    /// Перехват именно той передачи, которую отдавал владеющий игрок:
    /// мяч идёт по линии к реальному адресату, защитник сближается с точкой
    /// на этой линии. Длинные пасы тоже могут быть перехвачены.
    void stagePassInterception(_TeamPlayer receiver) {
      final c = current;
      final cP = posNow[c.player.id] ?? startDisplay[c.player.id]!;
      final rId = receiver.player.id;
      final rP = posNow[rId] ?? startDisplay[rId]!;
      final dx = rP.x - cP.x;
      final dy = rP.y - cP.y;
      final len2 = dx * dx + dy * dy;
      final passDist = sqrt(len2);
      _TeamPlayer? bestDefender;
      var bestScore = double.infinity;
      var bestT = 0.55;
      for (final dp in defendTeam.activePlayers) {
        if (dp.slot == 'GK') continue;
        final dpos = defPos(dp.player.id);
        final reach = pointSegmentDist(dpos, cP, rP);
        final tRaw = len2 < 1e-9 ? 0.5 : (((dpos.x - cP.x) * dx + (dpos.y - cP.y) * dy) / len2);
        final t = (tRaw + (stableNoise('intpos:${dp.player.id}:$rId') - 0.5) * 0.08)
            .clamp(0.28, 0.76)
            .toDouble();
        final lanePoint = PitchPoint(cP.x + dx * t, cP.y + dy * t);
        var cost = reach + dist(dpos, lanePoint) * 0.35;
        if (passDist > 0.30) cost -= 0.015;
        if (const {'CB', 'LB', 'RB', 'DM'}.contains(dp.slot)) cost -= 0.01;
        cost += stableNoise('intd:${dp.player.id}:$rId') * 0.02;
        if (cost < bestScore) {
          bestScore = cost;
          bestDefender = dp;
          bestT = t;
        }
      }
      if (bestDefender == null) {
        stageDuel(nearestDefenderTo(cP) ?? defendTeam.activePlayers.first);
        return;
      }
      final dp = bestDefender;
      final lanePoint = PitchPoint(cP.x + dx * bestT, cP.y + dy * bestT);
      final intended = _stepToward(rP, lanePoint, 0.03);
      final defGap = dist(defPos(dp.player.id), lanePoint);
      final defSpeed = max(0.08, _visualSpeed(dp));
      final maxDur = max(0.06, 0.88 - cursor);
      final tInt = min(0.88, cursor + min(maxDur, max(0.14, 0.10 + defGap / (1.25 * defSpeed))));
      if (tInt <= cursor + 0.02) {
        stageDuel(dp);
        return;
      }
      addBall(cursor, cP);
      putTrack(c.player.id, cursor, cP);
      moveActor(receiver, cursor, tInt, intended, 0.06, speedFactor: 1.02);
      final defEnd = moveActor(dp, cursor, tInt, lanePoint, 0.2, speedFactor: 1.02);
      addBall(tInt, defEnd);
      final attackingStats = _homeOrAway(homePossesses);
      attackingStats.passes++;
      if (passDist > 0.25) attackingStats.longPasses++;
      _homeOrAway(!homePossesses).interceptions++;
      lossTackler = dp;
      lossVictim = c;
      lossIntercepted = true;
      endpointDisplay = defEnd;
      nextCarrier = dp;
      nextPossessionHome = !homePossesses;
      current = dp;
      cursor = tInt;
    }

    bool isSafeProgressivePass(_PassCandidate? pick, PitchPoint fromP) {
      if (pick == null) return false;
      final rId = pick.player.player.id;
      final rP = posNow[rId] ?? startDisplay[rId]!;
      final forward = attackSign * (rP.x - fromP.x);
      return forward >= -0.01 && pick.risk <= 0.52;
    }

    _TeamPlayer? fallbackLossReceiver(_TeamPlayer c, PitchPoint cP) {
      _TeamPlayer? best;
      var bestScore = double.infinity;
      for (final r in attackTeam.activePlayers) {
        final rid = r.player.id;
        if (rid == c.player.id || r.slot == 'GK' || touched.contains(rid)) continue;
        final rP = posNow[rid] ?? startDisplay[rid]!;
        final d = dist(cP, rP);
        if (d < 0.05 || d > 0.74) continue;
        if (attackSign * (rP.x - cP.x) < -0.12) continue;
        final backwardPenalty = attackSign * (rP.x - cP.x) < -0.02 ? 0.08 : 0.0;
        final score = d + backwardPenalty;
        if (score < bestScore) {
          bestScore = score;
          best = r;
        }
      }
      return best;
    }

    void loseBall({required bool allowInterception, bool preferInterception = false}) {
      final c = current;
      final cP = posNow[c.player.id] ?? startDisplay[c.player.id]!;
      final near = nearestDefenderTo(cP);
      final nearDist = near == null ? double.infinity : dist(defPos(near.player.id), cP);
      if (allowInterception && preferInterception && nearDist > 0.10) {
        final target = aimTarget(
          cP,
          PitchPoint(
            _clamp(cP.x + attackSign * 0.22, 0.03, 0.97),
            _clamp(cP.y, 0.12, 0.88),
          ),
        );
        final style = passingStyleFor(c);
        final pick = choosePass(
          from: c,
          target: target,
          allowLong: style > 0,
          exclude: {c.player.id},
        );
        final receiver = pick?.player ?? fallbackLossReceiver(c, cP);
        if (receiver != null) {
          stagePassInterception(receiver);
          return;
        }
      }
      final tackler = near ?? defendTeam.activePlayers.first;
      stageDuel(tackler);
    }

    /// Проверка срыва конкретной передачи по её риск-оценке. Случайность
    /// детерминированная (stableNoise), поток RNG матча не расходуется.
    bool passExecutionFails(_PassCandidate pick) {
      if (!riskFailureEnabled) return false;
      final chance = MatchVisualRules.passFailureChance(pick.risk);
      if (chance <= 0) return false;
      final roll = stableNoise(
        'exec:${pick.player.player.id}:${pick.risk.toStringAsFixed(2)}:${riskRollIndex++}:${_beatIndex % 23}',
      );
      return roll < chance;
    }

    /// Выполняет выбранную передачу; при срыве перехват привязывается к этой же
    /// линии и адресату, после чего такт завершается потерей.
    bool runPassAttempt({
      required _PassCandidate pick,
      required PitchPoint target,
      required bool allowLong,
      required double recvStep,
    }) {
      if (passExecutionFails(pick)) {
        stagePassInterception(pick.player);
        earlyLoss = true;
        return false;
      }
      return doPass(
            receiver: pick.player,
            target: target,
            allowLong: allowLong,
            recvStep: recvStep,
          ) !=
          null;
    }

    void carryWithBall(_TeamPlayer p, {required double dirSign, double until = 0.95}) {
      final id = p.player.id;
      final p0 = posNow[id] ?? startDisplay[id]!;
      final tStart = min(0.90, cursor + 0.015);
      final tEnd = min(1.0, until);
      if (tEnd <= tStart + 0.05 || travelLeft(p) < 0.02) return;
      final target = PitchPoint(
        _clamp(p0.x + dirSign * 0.10, 0.04, 0.96),
        _clamp(p0.y + (stableNoise('carry:$id') - 0.5) * 0.05, 0.05, 0.95),
      );
      putTrack(id, tStart, p0);
      addBall(tStart, p0);
      final moved = moveActor(p, tStart, tEnd, target, 0.12);
      addBall(tEnd, moved);
      endpointDisplay = moved;
      nextCarrier = p;
      current = p;
      cursor = tEnd;
    }

    PitchZone pickZone(Map<String, double> weights, {required bool Function(PitchZone) where}) {
      var total = 0.0;
      final candidates = <MapEntry<PitchZone, double>>[];
      for (final entry in weights.entries) {
        final zone = pitchZoneById(entry.key);
        if (zone == null || !where(zone) || entry.value <= 0) continue;
        candidates.add(MapEntry(zone, entry.value));
        total += entry.value;
      }
      if (candidates.isEmpty) {
        return const PitchZone(PitchThird.middle, PitchChannel.center);
      }
      var target = _rng.nextDouble() * total;
      for (final candidate in candidates) {
        target -= candidate.value;
        if (target <= 0) return candidate.key;
      }
      return candidates.last.key;
    }

    PitchPoint jitteredCenter(PitchZone zone, {double xJitter = 0.05, double yJitter = 0.07}) {
      return PitchPoint(
        _clamp(zone.center.x + (_rng.nextDouble() - 0.5) * 2 * xJitter, 0.08, 0.93),
        _clamp(zone.center.y + (_rng.nextDouble() - 0.5) * 2 * yJitter, 0.08, 0.92),
      );
    }

    ({_TeamPlayer player, double clearance})? nearestOutfieldDefenderToGoalLine(PitchPoint from) {
      final goalCenter = _toDisplay(ownerHome: homePossesses, point: const PitchPoint(1.0, 0.5));
      final dx = goalCenter.x - from.x;
      final dy = goalCenter.y - from.y;
      final len2 = dx * dx + dy * dy;
      _TeamPlayer? best;
      var bestClearance = double.infinity;
      for (final dp in defendTeam.activePlayers) {
        if (dp.slot == 'GK') continue;
        final pos = defPos(dp.player.id);
        final along = len2 < 1e-9 ? 0.0 : (((pos.x - from.x) * dx + (pos.y - from.y) * dy) / len2);
        if (along < 0.02 || along > 1.05) continue;
        final clearance = pointSegmentDist(pos, from, goalCenter);
        if (clearance < bestClearance) {
          bestClearance = clearance;
          best = dp;
        }
      }
      if (best == null) return null;
      return (player: best, clearance: bestClearance);
    }

    double shotLaneClearanceFor(PitchPoint from) =>
        nearestOutfieldDefenderToGoalLine(from)?.clearance ?? 1.0;

    bool shouldShootNowFor(_TeamPlayer p) {
      if (p.slot == 'GK') return false;
      final pos = posNow[p.player.id] ?? startDisplay[p.player.id]!;
      final own = _toDisplay(ownerHome: homePossesses, point: pos);
      final lane = shotLaneClearanceFor(pos);
      final nearDef = nearestDefenderTo(pos);
      final nearDist = nearDef == null ? 1.0 : dist(defPos(nearDef.player.id), pos);
      final finishing =
          ((p.player.attributeValue('finishing') ?? p.player.overall) / 100.0).clamp(0.0, 1.0).toDouble();
      final longShots =
          ((p.player.attributeValue('longShots') ?? p.player.overall) / 100.0).clamp(0.0, 1.0).toDouble();
      final shootMore =
          _effectiveInstructions(p).any((instruction) => instruction.type == IndividualInstruction.shootMore);
      return MatchVisualRules.shouldShootNow(
        attackingProgress: own.x,
        y: own.y,
        laneClearance: lane,
        nearestDefenderDistance: nearDist,
        finishing: finishing,
        longShots: longShots,
        shootMore: shootMore,
      );
    }

    bool triggerShotIfAvailable() {
      if (earlyLoss || shotTriggered) return shotTriggered;
      if (shouldShootNowFor(current)) {
        shotTriggered = true;
        return true;
      }
      return false;
    }

    if (!wantShot && shouldShootNowFor(current)) {
      // Позиционный триггер: игрок уже в зоне удара с открытым створом.
      wantShot = true;
      wantEntry = false;
    }

    void runShotSequence() {
      final shotCarrier = current;
      final shotCarrierStart = posNow[shotCarrier.player.id] ?? carrierStart;
      final shotCarrierPos = shotCarrierStart;
      final positionalShot = !modelPlannedShot;
      final shotCarrierShouldShootNow = shotCarrier.slot != 'GK' && shouldShootNowFor(shotCarrier);
      final shotCarrierOwn = _toDisplay(ownerHome: homePossesses, point: shotCarrierPos);
      final lateShot = cursor > 0.01;
      primaryKind = BeatKind.shot;
      shotZone = pickZone(attackRates.zoneShots, where: (z) => z.third == PitchThird.finalThird);
      final stats = _homeOrAway(homePossesses);
      stats.finalThirdEntriesByChannel.update(shotZone.channel, (v) => v + 1, ifAbsent: () => 1);
      stats.shotsByChannel.update(shotZone.channel, (v) => v + 1, ifAbsent: () => 1);
      final sampledTargetOwn = jitteredCenter(shotZone, xJitter: 0.035, yJitter: 0.05);
      final sampledTargetDisplay = _toDisplay(ownerHome: homePossesses, point: sampledTargetOwn);
      // Случайные выборы прежнего движка сохраняем ради потока RNG.
      final randomShooter = _pickPlayer(attackTeam, shotZone, _ActionRole.shooter, excludeId: shotCarrier.player.id);
      final randomAssist = _pickPlayer(attackTeam, shotZone, _ActionRole.creator, excludeIds: {randomShooter.player.id});
      final pickedShooter = _selectAttacker(
            attackTeam,
            shotCarrier.player.id,
            sampledTargetDisplay,
            startDisplay,
            exclude: {shotCarrier.player.id},
            attackersOnly: true,
          ) ??
          randomShooter;
      final assist = _selectAttacker(
            attackTeam,
            shotCarrier.player.id,
            sampledTargetDisplay,
            startDisplay,
            exclude: {shotCarrier.player.id, pickedShooter.player.id},
            attackersOnly: true,
          ) ??
          randomAssist;
      final keeper = _pickGoalkeeper(defendTeam);
      final pickedShooterStart = startDisplay[pickedShooter.player.id] ?? sampledTargetDisplay;
      // Бьющий всегда впереди владельца мяча: иначе владелец сам идёт к
      // воротам и бьёт (вратарь отдаёт передачу партнёру).
      final shooterBehind =
          attackSign * (pickedShooterStart.x - shotCarrierStart.x) < 0.035;
      final shooterBehindNow = shotCarrierShouldShootNow;
      final shooter = (shooterBehind || shooterBehindNow) && shotCarrier.slot != 'GK'
          ? shotCarrier
          : pickedShooter;
      final shooterStart = shooter.player.id == shotCarrier.player.id
          ? shotCarrierStart
          : (startDisplay[shooter.player.id] ?? shotCarrierStart);
      final shotSpotOwn = PitchPoint(
        _clamp(
          shotCarrierShouldShootNow ? shotCarrierOwn.x : max(sampledTargetOwn.x, 0.68),
          0.66,
          0.93,
        ),
        _clamp(
          shotCarrierShouldShootNow ? shotCarrierOwn.y : sampledTargetOwn.y,
          0.16,
          0.84,
        ),
      );
      final shotSpotDisplay = _toDisplay(ownerHome: homePossesses, point: shotSpotOwn);
      final shooterDesired = shotCarrierShouldShootNow
          ? shotCarrierPos
          : clampOffsideDisplay(
              receiveRunTarget(
                shooterStart,
                aimTarget(shooterStart, shotSpotDisplay),
                maxStep: 0.11,
              ),
              shotCarrierPos,
              preserveFrom: shooterStart,
            );
      final goalCenterDisplay = _toDisplay(ownerHome: homePossesses, point: const PitchPoint(1.0, 0.5));
      final shotOriginDisplay = shotCarrierShouldShootNow ? shotCarrierPos : shooterDesired;
      final laneDefender = nearestOutfieldDefenderToGoalLine(shotOriginDisplay);
      final laneClearance = laneDefender?.clearance ?? 1.0;
      final laneAbility = laneDefender == null
          ? 0.5
          : ((laneDefender.player.player.attributeValue('anticipation') ??
                      laneDefender.player.player.overall) /
                  100.0)
              .clamp(0.0, 1.0)
              .toDouble();
      final shotOriginOwn = _toDisplay(ownerHome: homePossesses, point: shotOriginDisplay);
      final blockChance = laneDefender == null
          ? 0.0
          : MatchVisualRules.shotBlockChance(
              laneClearance: laneClearance,
              defenderAbility: laneAbility,
              shooterDistance: 1.0 - shotOriginOwn.x,
            );
      final probableBlocker = laneDefender?.player ??
          nearestDefenderToSegment(shooterDesired, goalCenterDisplay) ??
          keeper;
      final zoneShots = attackRates.zoneShots[shotZone.id] ?? 0;
      final zoneXg = attackRates.zoneXg[shotZone.id] ?? 0;
      shotXg = zoneShots > 0.01 ? _clamp(zoneXg / zoneShots, 0.02, 0.55) : _clamp(attackRates.xgPerShot, 0.02, 0.55);
      var pGoal = _clamp(zoneXg > 0.001 && zoneShots > 0.01 ? zoneXg / zoneShots : attackRates.xg / max(0.1, attackRates.shots), 0.02, 0.45);
      final pOnTarget = _clamp(attackRates.shotsOnTarget / max(0.1, attackRates.shots), 0.20, 0.80);
      if (positionalShot) {
        // Дополнительный позиционный удар не должен раздувать баланс модели:
        // учитываем его как более рискованный/контестный шанс.
        shotXg *= 0.45;
        pGoal *= 0.30;
      }

      eventsExtra.add(BeatEvent(
        offset: 0.22,
        type: BeatEventType.entry,
        text: shotCarrier.player.id == shooter.player.id
            ? '${shotCarrier.player.shortName} (${attackTeam.club.shortName}) врывается ${_channelPrepositional(shotZone.channel)} в финальную треть и готовится бить.'
            : '${shotCarrier.player.shortName} (${attackTeam.club.shortName}) находит ${shooter.player.shortName} ${_channelPrepositional(shotZone.channel)} — атака выходит в финальную треть.',
        clubId: attackTeam.club.id,
        playerId: shotCarrier.player.id,
        playerName: shotCarrier.player.shortName,
      ));

      final goalRoll = _rng.nextDouble();
      final onTargetRoll = _rng.nextDouble();
      final blockRoll = _rng.nextDouble();
      PitchPoint? goalMouthOwn;
      if (blockChance > 0.0 && blockRoll < blockChance) {
        outcome = _BeatOutcome.shotBlocked;
        primaryKind = BeatKind.shot;
        goalMouthOwn = PitchPoint(0.95, 0.38 + _rng.nextDouble() * 0.24);
        final blocker = probableBlocker;
        eventsExtra.add(BeatEvent(
          offset: 0.86,
          type: BeatEventType.block,
          text: MatchCommentaryBank.block(_commentaryCtx(
            playerName: shooter.player.shortName,
            clubName: attackTeam.club.shortName,
            blockerName: blocker.player.shortName,
            playerId: shooter.player.id,
            isHomeTeam: homePossesses,
            playerGoals: shooter.goals,
          )),
          clubId: attackTeam.club.id,
          playerId: shooter.player.id,
          playerName: shooter.player.shortName,
          important: true,
        ));
        _addXg(homePossesses, shooter.player.id, shotXg);
        _homeOrAway(homePossesses).corners++;
        eventsExtra.add(BeatEvent(
          offset: 0.93,
          type: BeatEventType.info,
          text: MatchCommentaryBank.corner(_commentaryCtx(
            clubName: attackTeam.club.shortName,
            isHomeTeam: homePossesses,
          )),
          clubId: attackTeam.club.id,
        ));
      } else if (goalRoll < pGoal) {
        outcome = _BeatOutcome.goal;
        primaryKind = BeatKind.goal;
        goalMouthOwn = PitchPoint(0.99, 0.42 + _rng.nextDouble() * 0.16);
        attackTeam.goals++;
        shooter.goals++;
        final hasAssist = _rng.nextDouble() < 0.72;
        if (hasAssist) assist.assists++;
        eventsExtra.add(BeatEvent(
          offset: 0.86,
          type: BeatEventType.goal,
          text: MatchCommentaryBank.goal(_commentaryCtx(
            playerName: shooter.player.shortName,
            clubName: attackTeam.club.shortName,
            assistName: hasAssist ? assist.player.shortName : '',
            playerId: shooter.player.id,
            isHomeTeam: homePossesses,
            homeScore: _home.goals,
            awayScore: _away.goals,
            playerGoals: shooter.goals,
          )),
          clubId: attackTeam.club.id,
          playerId: shooter.player.id,
          playerName: shooter.player.shortName,
          assistPlayerId: hasAssist ? assist.player.id : null,
          assistPlayerName: hasAssist ? assist.player.shortName : null,
          important: true,
        ));
        _addReportEvent(
          beatMinute: _currentMinute,
          type: MatchEventType.goal,
          clubId: attackTeam.club.id,
          playerId: shooter.player.id,
          playerName: shooter.player.shortName,
          assistPlayerId: hasAssist ? assist.player.id : null,
          assistName: hasAssist ? assist.player.shortName : null,
          text: hasAssist
              ? 'ГОЛ! ${shooter.player.shortName} (${attackTeam.club.shortName}), ассист — ${assist.player.shortName}'
              : 'ГОЛ! ${shooter.player.shortName} (${attackTeam.club.shortName})',
        );
        _addXg(homePossesses, shooter.player.id, shotXg);
      } else if (onTargetRoll < pOnTarget) {
        outcome = _BeatOutcome.shotSaved;
        primaryKind = BeatKind.shot;
        goalMouthOwn = PitchPoint(0.985, 0.42 + _rng.nextDouble() * 0.16);
        eventsExtra.add(BeatEvent(
          offset: 0.86,
          type: BeatEventType.save,
          text: MatchCommentaryBank.save(_commentaryCtx(
            playerName: shooter.player.shortName,
            clubName: attackTeam.club.shortName,
            keeperName: keeper.player.shortName,
            playerId: shooter.player.id,
            isHomeTeam: homePossesses,
            playerGoals: shooter.goals,
          )),
          clubId: attackTeam.club.id,
          playerId: shooter.player.id,
          playerName: shooter.player.shortName,
          important: true,
        ));
        _addXg(homePossesses, shooter.player.id, shotXg);
        if (_rng.nextDouble() < 0.30) {
          _homeOrAway(homePossesses).corners++;
          eventsExtra.add(BeatEvent(
            offset: 0.93,
            type: BeatEventType.info,
            text: MatchCommentaryBank.corner(_commentaryCtx(
              clubName: attackTeam.club.shortName,
              isHomeTeam: homePossesses,
            )),
            clubId: attackTeam.club.id,
          ));
        }
      } else {
        outcome = _BeatOutcome.shotMissed;
        primaryKind = BeatKind.shot;
        final highMiss = _rng.nextBool();
        goalMouthOwn = PitchPoint(0.975, highMiss ? 0.30 : 0.70);
        final frame = _rng.nextBool();
        eventsExtra.add(BeatEvent(
          offset: 0.86,
          type: BeatEventType.miss,
          text: MatchCommentaryBank.woodwork(_commentaryCtx(
            playerName: shooter.player.shortName,
            clubName: attackTeam.club.shortName,
            playerId: shooter.player.id,
            isHomeTeam: homePossesses,
            frame: frame ? 'bar' : 'post',
            playerGoals: shooter.goals,
          )),
          clubId: attackTeam.club.id,
          playerId: shooter.player.id,
          playerName: shooter.player.shortName,
        ));
        _addXg(homePossesses, shooter.player.id, shotXg);
      }
      _homeOrAway(homePossesses).shots++;
      if (outcome == _BeatOutcome.goal || outcome == _BeatOutcome.shotSaved) {
        _homeOrAway(homePossesses).shotsOnTarget++;
      }

      final goalMouthDisplay = _toDisplay(ownerHome: homePossesses, point: goalMouthOwn);
      // Прежний расчёт изгиба тратил одну выборку RNG — сохраняем поток.
      _rng.nextDouble();
      nextPossessionHome = _nextHomeForOutcome(homePossesses, outcome);
      forceKickoffNext = outcome == _BeatOutcome.goal;

      // Визуальная последовательность до удара: пас/проход и передача бьющему.
      var strikePos = shooterStart;
      if (shotCarrier.player.id == shooter.player.id) {
        final cP0 = posNow[shotCarrier.player.id] ?? shotCarrierStart;
        final ahead = attackSign * (shotSpotDisplay.x - cP0.x);
        if (shotCarrier.slot != 'GK' &&
            !lateShot &&
            travelLeft(shotCarrier) > 0.03 &&
            ahead > 0.03 &&
            shotSpotOwn.x < 0.92) {
          doDribble(aimTarget(cP0, shotSpotDisplay), duration: 0.11, maxStep: 0.09);
        } else {
          putTrack(shotCarrier.player.id, lateShot ? cursor : 0.0, shotCarrierStart);
        }
        strikePos = posNow[shooter.player.id] ?? shotCarrierStart;
      } else {
        final cP = posNow[current.player.id]!;
        final shooterP = posNow[shooter.player.id] ?? shooterStart;
        final canDribble = current.slot != 'GK' && travelLeft(current) > 0.035;
        final gapToShooter = dist(cP, shooterP);
        // Готовим удар проходом к позиции бьющего, только если бьющий
        // впереди (назад владелец мяча не откатывается).
        if (!lateShot &&
            canDribble &&
            gapToShooter > 0.07 &&
            attackSign * (shooterP.x - cP.x) > 0.02) {
          final setupTarget = _stepToward(cP, shooterP, min(0.05, gapToShooter - 0.03));
          if (canDribblePast(current, cP, setupTarget)) {
            doDribble(setupTarget, duration: 0.10, maxStep: 0.07);
          }
        }
        if (current.player.id == shooter.player.id) {
          strikePos = posNow[shooter.player.id]!;
        } else {
          final fromP = posNow[current.player.id]!;
          final shooterPos = posNow[shooter.player.id] ?? shooterStart;
          final dPass = dist(fromP, shooterPos);
          final passDur = _clamp(0.14 + dPass * 0.08, 0.15, 0.21);
          final arrived = min(0.90, cursor + passDur);
          final actualDur = max(0.06, arrived - cursor);
          if (actualDur > 0.08) {
            doPass(
              receiver: shooter,
              target: aimTarget(fromP, shotSpotDisplay),
              allowLong: true,
              recvStep: 0.11,
              forcedReception: shooterDesired,
              forcedDuration: actualDur,
            );
          }
          strikePos = posNow[shooter.player.id] ?? shooterDesired;
        }
      }
      final tShot = _clamp(max(cursor + 0.06, 0.58), 0.58, 0.86);
      final touchStart = min(cursor, tShot - 0.04);
      if (tShot - 0.03 > touchStart + 0.03) {
        final touchTarget = _stepToward(strikePos, goalMouthDisplay, 0.035);
        putTrack(shooter.player.id, touchStart, strikePos);
        addBall(touchStart, strikePos);
        final touchedPos = moveActor(shooter, touchStart, tShot - 0.03, touchTarget, 0.035);
        addBall(tShot - 0.03, touchedPos);
        strikePos = touchedPos;
      }
      putTrack(shooter.player.id, tShot, strikePos);
      addBall(tShot, strikePos);

      if (outcome == _BeatOutcome.goal) {
        final keeperStart = posNow[keeper.player.id] ?? startDisplay[keeper.player.id]!;
        final keeperReaction = _stepToward(keeperStart, goalMouthDisplay, 0.04);
        moveActor(keeper, tShot, 0.86, keeperReaction, 0.04);
        addBall(0.86, goalMouthDisplay);
        addBall(1.0, goalMouthDisplay);
        putTrack(shooter.player.id, 0.86, strikePos);
        endpointDisplay = goalMouthDisplay;
        nextCarrier = null;
      } else if (outcome == _BeatOutcome.shotSaved) {
        const saveT = 0.86;
        final keeperStart = posNow[keeper.player.id] ?? startDisplay[keeper.player.id]!;
        final keeperDesired = _stepToward(keeperStart, goalMouthDisplay, 0.09);
        final keeperEnd = moveActor(keeper, tShot, saveT, keeperDesired, 0.09);
        addBall(saveT, keeperEnd);
        if (nextPossessionHome == homePossesses) {
          final retainer = nearestAttackerTo(keeperEnd, {shooter.player.id, shotCarrier.player.id}) ?? shooter;
          final rStart = posNow[retainer.player.id] ?? startDisplay[retainer.player.id]!;
          final tReb = 0.96;
          final rEnd = moveActor(retainer, saveT, tReb, _stepToward(rStart, keeperEnd, 0.075), 0.075);
          addBall(tReb, rEnd);
          endpointDisplay = rEnd;
          nextCarrier = retainer;
        } else {
          addBall(1.0, keeperEnd);
          endpointDisplay = keeperEnd;
          nextCarrier = keeper;
        }
      } else if (outcome == _BeatOutcome.shotBlocked) {
        const blockT = 0.84;
        final blocker = probableBlocker;
        final linePoint = PitchPoint(
          strikePos.x + (goalMouthDisplay.x - strikePos.x) * 0.42,
          strikePos.y + (goalMouthDisplay.y - strikePos.y) * 0.42,
        );
        final bEnd = moveActor(blocker, tShot, blockT, linePoint, 0.075);
        addBall(blockT, bEnd);
        if (nextPossessionHome == homePossesses) {
          final retainer = nearestAttackerTo(bEnd, {shooter.player.id, shotCarrier.player.id}) ?? assist;
          final rStart = posNow[retainer.player.id] ?? startDisplay[retainer.player.id]!;
          final tReb = 0.96;
          final rEnd = moveActor(retainer, blockT, tReb, _stepToward(rStart, bEnd, 0.07), 0.07);
          addBall(tReb, rEnd);
          endpointDisplay = rEnd;
          nextCarrier = retainer;
        } else {
          endpointDisplay = bEnd;
          nextCarrier = blocker;
          cursor = blockT;
          carryWithBall(blocker, dirSign: -attackSign, until: 0.97);
        }
      } else {
        // Промах: мяч попадает в штангу/перекладину и отскакивает.
        const postT = 0.84;
        final postOwn = PitchPoint(goalMouthOwn.x, goalMouthOwn.y < 0.5 ? 0.405 : 0.595);
        final postDisplay = _toDisplay(ownerHome: homePossesses, point: postOwn);
        addBall(postT, postDisplay);
        if (nextPossessionHome == homePossesses) {
          final retainer = nearestAttackerTo(postDisplay, {shooter.player.id, shotCarrier.player.id}) ?? shooter;
          final rStart = posNow[retainer.player.id] ?? startDisplay[retainer.player.id]!;
          final tReb = 0.96;
          final rEnd = moveActor(retainer, postT, tReb, _stepToward(rStart, postDisplay, 0.075), 0.075);
          addBall(tReb, rEnd);
          endpointDisplay = rEnd;
          nextCarrier = retainer;
        } else {
          final kStart = posNow[keeper.player.id] ?? startDisplay[keeper.player.id]!;
          final tCollect = 0.96;
          final kEnd = moveActor(keeper, postT, tCollect, _stepToward(kStart, postDisplay, 0.085), 0.085);
          addBall(tCollect, kEnd);
          addBall(1.0, kEnd);
          endpointDisplay = kEnd;
          nextCarrier = keeper;
        }
      }
    }

    if (wantShot) {
      runShotSequence();
    } else if (wantEntry) {
      primaryKind = BeatKind.entry;
      final zone = pickZone(attackRates.zoneEntries, where: (z) => z.third == PitchThird.finalThird);
      _homeOrAway(homePossesses).finalThirdEntriesByChannel.update(zone.channel, (v) => v + 1, ifAbsent: () => 1);
      final sampledTargetOwn = jitteredCenter(zone, xJitter: 0.045, yJitter: 0.06);
      final sampledTargetDisplay = _toDisplay(ownerHome: homePossesses, point: sampledTargetOwn);
      // Случайный выбор прежнего движка сохраняем ради потока RNG.
      _pickPlayer(attackTeam, zone, _ActionRole.receiver, excludeId: carrier.player.id);
      final randomTackler = _pickPlayer(defendTeam, zone, _ActionRole.defender);
      final foulChance = _clamp(defendRates.fouls / max(1.0, defendRates.expectedPossessions), 0.0, 0.45);
      final isFoul = _rng.nextDouble() < foulChance;
      riskFailureEnabled = !isFoul;

      // Хореография выхода в финальную треть по общим правилам команды:
      // свободно — ведём мяч вперёд, при сопернике рядом — короткий пас
      // открытому партнёру, иначе длинный пас вперёд или короткий откат.
      void advanceToward(
        PitchPoint targetDisplay, {
        double carryDuration = 0.11,
        double carryStep = 0.075,
        double passRecvStep = 0.05,
      }) {
        if (earlyLoss || shotTriggered) return;
        if (triggerShotIfAvailable()) return;
        final from = current;
        final cp = posNow[from.player.id]!;
        final target = aimTarget(cp, targetDisplay);
        final canCarry = from.slot != 'GK' && travelLeft(from) > 0.03;
        final space = canDribblePast(from, cp, target);
        final nearDef = nearestDefenderTo(cp);
        final nearDist = nearDef == null ? 1.0 : dist(defPos(nearDef.player.id), cp);
        final style = passingStyleFor(from);
        final shortOption = choosePass(
          from: from,
          target: target,
          allowLong: false,
          band: _PassBand.shortForwardOrSide,
        );
        final longOption = style > 0
            ? choosePass(
                from: from,
                target: target,
                allowLong: true,
                band: _PassBand.longForward,
              )
            : null;
        final resetOption = choosePass(
          from: from,
          target: target,
          allowLong: false,
          band: _PassBand.resetBack,
        );
        final action = MatchVisualRules.decideBallAction(
          canCarry: canCarry,
          pathBlocked: !space,
          underPressure: nearDist < 0.14,
          hasShortOpenPass: shortOption != null,
          hasLongOpenPass: longOption != null,
          hasResetOption: resetOption != null,
          passingStyle: style,
          dribbleMore: _effectiveInstructions(from)
              .any((i) => i.type == IndividualInstruction.dribbleMore),
          preferPass: isSafeProgressivePass(shortOption, cp) ||
              isSafeProgressivePass(longOption, cp),
        );
        switch (action) {
          case BallAction.carry:
            if (canCarry) {
              doDribble(target, duration: carryDuration, maxStep: carryStep);
            } else {
              final fallback = shortOption ??
                  longOption ??
                  resetOption ??
                  choosePass(from: from, target: target, allowLong: false);
              if (fallback != null &&
                  runPassAttempt(
                    pick: fallback,
                    target: target,
                    allowLong: fallback.longPass,
                    recvStep: passRecvStep,
                  )) {
                break;
              }
            }
            break;
          case BallAction.shortPass:
            final pick = shortOption ??
                choosePass(from: from, target: target, allowLong: false);
            if (pick != null) {
              final ok = runPassAttempt(
                pick: pick,
                target: target,
                allowLong: false,
                recvStep: passRecvStep,
              );
              if (earlyLoss) return;
              if (!ok && canCarry) {
                doDribble(target, duration: carryDuration, maxStep: carryStep);
              }
            } else if (canCarry) {
              doDribble(target, duration: carryDuration, maxStep: carryStep);
            }
            break;
          case BallAction.longPass:
            final pick = longOption ??
                choosePass(from: from, target: target, allowLong: true);
            if (pick != null) {
              final ok = runPassAttempt(
                pick: pick,
                target: target,
                allowLong: true,
                recvStep: passRecvStep,
              );
              if (earlyLoss) return;
              if (!ok && canCarry) {
                doDribble(target, duration: carryDuration, maxStep: carryStep);
              }
            } else if (canCarry) {
              doDribble(target, duration: carryDuration, maxStep: carryStep);
            }
            break;
          case BallAction.resetBack:
            final pick = resetOption ??
                choosePass(
                  from: from,
                  target: target,
                  allowLong: false,
                  band: _PassBand.resetBack,
                );
            if (pick != null) {
              final ok = runPassAttempt(
                pick: pick,
                target: target,
                allowLong: false,
                recvStep: passRecvStep,
              );
              if (earlyLoss) return;
              if (!ok && canCarry) {
                doDribble(target, duration: carryDuration, maxStep: carryStep);
              }
            } else if (canCarry) {
              doDribble(target, duration: carryDuration, maxStep: carryStep);
            }
            break;
        }
        if (!earlyLoss) triggerShotIfAvailable();
      }

      final entryStart = posNow[current.player.id] ?? carrierStart;
      advanceToward(
        aimTarget(entryStart, sampledTargetDisplay),
        carryDuration: 0.12,
        carryStep: 0.09,
      );
      if (!earlyLoss &&
          !shotTriggered &&
          cursor < 0.52 &&
          current.slot != 'GK' &&
          travelLeft(current) > 0.025) {
        final cP = posNow[current.player.id]!;
        final currentOwn = _toDisplay(ownerHome: homePossesses, point: cP);
        if (currentOwn.x < 0.94) {
          final boxOwnX = _clamp(
            max(max(0.80, sampledTargetOwn.x + 0.04), currentOwn.x + 0.06),
            0.80,
            0.96,
          );
          final boxTargetOwn = PitchPoint(
            boxOwnX,
            _clamp(sampledTargetOwn.y, 0.18, 0.82),
          );
          final boxTargetDisplay = _toDisplay(ownerHome: homePossesses, point: boxTargetOwn);
          advanceToward(
            aimTarget(cP, boxTargetDisplay),
            carryDuration: 0.11,
            carryStep: 0.08,
            passRecvStep: 0.045,
          );
        }
      }
      triggerShotIfAvailable();
      final entryPasser = passCount > 0 ? lastPasser : carrier;
      final entryReceiver = passCount > 0 ? lastReceiver : current;
      if (!earlyLoss && !shotTriggered) {
        eventsExtra.add(BeatEvent(
          offset: 0.28,
          type: BeatEventType.entry,
          text: entryPasser.player.id == entryReceiver.player.id
              ? '${entryReceiver.player.shortName} (${attackTeam.club.shortName}) врывается ${_channelPrepositional(zone.channel)} в финальную треть.'
              : '${entryPasser.player.shortName} (${attackTeam.club.shortName}) выводит ${entryReceiver.player.shortName} ${_channelPrepositional(zone.channel)} в финальную треть.',
          clubId: attackTeam.club.id,
          playerId: entryPasser.player.id,
          playerName: entryPasser.player.shortName,
        ));
      }

      if (shotTriggered) {
        runShotSequence();
      } else {
        final victim = current;
        final victimP = posNow[victim.player.id]!;
        if (isFoul && !earlyLoss) {
        outcome = _BeatOutcome.foul;
        addBall(cursor, victimP);
        putTrack(victim.player.id, cursor, victimP);
        final fouler = nearestDefenderTo(victimP) ?? randomTackler;
        final fStart = defPos(fouler.player.id);
        final fGap = dist(fStart, victimP);
        final fSpeed = max(0.08, _visualSpeed(fouler));
        final tFoul = min(0.88, max(cursor + 0.08, cursor + (fGap + 0.04) / fSpeed));
        // Получив мяч, игрок продолжает идти вперёд с мячом, а не замирает.
        final victimTarget = PitchPoint(
          _clamp(victimP.x + attackSign * 0.035, 0.04, 0.96),
          _clamp(victimP.y + (stableNoise('foul:${victim.player.id}') - 0.5) * 0.035, 0.05, 0.95),
        );
        final victimEnd = moveActor(victim, cursor, tFoul, victimTarget, 0.06, speedFactor: 0.9);
        moveActor(fouler, cursor + 0.01, tFoul, victimEnd, 0.2, speedFactor: 1.01);
        addBall(tFoul, victimEnd);
        _handleFoul(
          beatHomePossession: homePossesses,
          attackTeam: attackTeam,
          defendTeam: defendTeam,
          carrier: victim,
          tackler: fouler,
          zone: zoneForPoint(_toDisplay(ownerHome: homePossesses, point: victimEnd)),
          defendRates: defendRates,
          events: eventsExtra,
        );
        endpointDisplay = victimEnd;
        nextPossessionHome = homePossesses;
        nextCarrier = victim;
      } else {
        outcome = _BeatOutcome.entryTurnover;
        if (!earlyLoss) {
          loseBall(
            allowInterception: true,
            preferInterception: !lastActionWasCarry,
          );
        }
        final tLoss = cursor;
        final tackler = lossTackler!;
        final lostVictim = lossVictim!;
        eventsExtra.add(BeatEvent(
          offset: tLoss.clamp(0.0, 0.99).toDouble(),
          type: BeatEventType.turnover,
          text: lossIntercepted
              ? '${tackler.player.shortName} (${defendTeam.club.shortName}) перехватывает передачу ${lostVictim.player.shortName} (${attackTeam.club.shortName}).'
              : '${tackler.player.shortName} (${defendTeam.club.shortName}) успевает отобрать мяч у ${lostVictim.player.shortName}.',
          clubId: defendTeam.club.id,
          playerId: tackler.player.id,
          playerName: tackler.player.shortName,
        ));
        _maybeInjure(
          beatHomePossession: homePossesses,
          team: attackTeam,
          opponent: defendTeam,
          victim: lostVictim,
          events: eventsExtra,
        );
        carryWithBall(tackler, dirSign: -attackSign, until: 0.95);
        }
      }
      // Прежний _buildOwnBallPath тратил одну выборку RNG на изгиб — сохраняем поток.
      _rng.nextDouble();
    } else {
      primaryKind = BeatKind.buildUp;
      final zone = pickZone(attackRates.zoneEntries, where: (z) => z.third != PitchThird.finalThird);
      final capped = PitchPoint(
        _clamp(min(zone.center.x, startPoint.x + 0.26), 0.08, 0.63),
        _clamp(zone.center.y, 0.08, 0.92),
      );
      final sampledTargetOwn = PitchPoint(
        _clamp(capped.x + (_rng.nextDouble() - 0.5) * 0.06, 0.08, 0.64),
        _clamp(capped.y + (_rng.nextDouble() - 0.5) * 0.10, 0.08, 0.92),
      );
      turnoverZoneOwn = zoneForPoint(sampledTargetOwn);
      final randomTackler = _pickPlayer(defendTeam, zoneForPoint(sampledTargetOwn), _ActionRole.defender);
      final foulChance = _clamp(defendRates.fouls / max(1.0, defendRates.expectedPossessions), 0.0, 0.45);
      final isFoul = _rng.nextDouble() < foulChance;
      riskFailureEnabled = !isFoul;
      if (!isFoul) {
        // Прежний выбор получателя сохраняем только для потока RNG.
        _pickPlayer(attackTeam, zoneForPoint(sampledTargetOwn), _ActionRole.receiver, excludeId: carrier.player.id);
      }

      final startOwn = _toDisplay(ownerHome: homePossesses, point: carrierStart);
      final targetOwn = PitchPoint(
        _clamp(max(max(zone.center.x + 0.10, startOwn.x + 0.16), startOwn.x + 0.08), 0.20, 0.96),
        _clamp(zone.center.y * 0.5 + startOwn.y * 0.5, 0.12, 0.88),
      );
      PitchPoint progressionFor(PitchPoint fromDisplay) {
        final own = _toDisplay(ownerHome: homePossesses, point: fromDisplay);
        final tx = _clamp(max(targetOwn.x, _clamp(own.x + 0.12, 0.08, 0.97)), 0.10, 0.97);
        return _toDisplay(ownerHome: homePossesses, point: PitchPoint(tx, targetOwn.y));
      }

      var steps = 0;
      var passesInSequence = 0;
      buildLoop:
      while (steps < 8 && cursor < 0.68) {
        if (earlyLoss) break;
        if (shotTriggered) break buildLoop;
        if (triggerShotIfAvailable()) break buildLoop;
        final cP = posNow[current.player.id]!;
        final currentOwnX = _toDisplay(ownerHome: homePossesses, point: cP).x;
        if (currentOwnX > 0.86 && passesInSequence >= 2 && steps >= 2) break;
        final progressionTarget = progressionFor(cP);
        final canCarry = current.slot != 'GK' && travelLeft(current) > 0.035;
        final space = canDribblePast(current, cP, progressionTarget);
        final nearDef = nearestDefenderTo(cP);
        final nearDist = nearDef == null ? 1.0 : dist(defPos(nearDef.player.id), cP);
        final underPressure = nearDist < 0.14;
        final style = passingStyleFor(current);
        final shortOption = choosePass(
          from: current,
          target: progressionTarget,
          allowLong: false,
          band: _PassBand.shortForwardOrSide,
        );
        final longOption = style > 0
            ? choosePass(
                from: current,
                target: progressionTarget,
                allowLong: true,
                band: _PassBand.longForward,
              )
            : null;
        final resetOption = choosePass(
          from: current,
          target: progressionTarget,
          allowLong: false,
          band: _PassBand.resetBack,
        );
        final dribbleMore = _effectiveInstructions(current)
            .any((i) => i.type == IndividualInstruction.dribbleMore);
        final action = MatchVisualRules.decideBallAction(
          canCarry: canCarry,
          pathBlocked: !space,
          underPressure: underPressure,
          hasShortOpenPass: shortOption != null,
          hasLongOpenPass: longOption != null,
          hasResetOption: resetOption != null,
          passingStyle: style,
          dribbleMore: dribbleMore,
          preferPass: isSafeProgressivePass(shortOption, cP) ||
              isSafeProgressivePass(longOption, cP),
        );
        var didPass = false;
        switch (action) {
          case BallAction.carry:
            if (canCarry) {
              doDribble(progressionTarget, duration: 0.10, maxStep: 0.075);
            } else {
              final fallback = shortOption ??
                  longOption ??
                  resetOption ??
                  choosePass(from: current, target: progressionTarget, allowLong: false);
              if (fallback == null) break buildLoop;
              final ok = runPassAttempt(
                pick: fallback,
                target: progressionTarget,
                allowLong: fallback.longPass,
                recvStep: 0.055,
              );
              if (earlyLoss) break buildLoop;
              if (!ok) break buildLoop;
              didPass = true;
            }
            break;
          case BallAction.shortPass:
            final pick = shortOption ??
                choosePass(from: current, target: progressionTarget, allowLong: false);
            if (pick != null) {
              final ok = runPassAttempt(
                pick: pick,
                target: progressionTarget,
                allowLong: false,
                recvStep: 0.055,
              );
              if (earlyLoss) break buildLoop;
              if (ok) {
                didPass = true;
              } else if (canCarry) {
                doDribble(progressionTarget, duration: 0.10, maxStep: 0.075);
              } else {
                break buildLoop;
              }
            } else if (canCarry) {
              doDribble(progressionTarget, duration: 0.10, maxStep: 0.075);
            } else {
              break buildLoop;
            }
            break;
          case BallAction.longPass:
            final pick = longOption ??
                choosePass(from: current, target: progressionTarget, allowLong: true);
            if (pick != null) {
              final ok = runPassAttempt(
                pick: pick,
                target: progressionTarget,
                allowLong: true,
                recvStep: 0.055,
              );
              if (earlyLoss) break buildLoop;
              if (ok) {
                didPass = true;
              } else if (canCarry) {
                doDribble(progressionTarget, duration: 0.10, maxStep: 0.075);
              } else {
                break buildLoop;
              }
            } else if (canCarry) {
              doDribble(progressionTarget, duration: 0.10, maxStep: 0.075);
            } else {
              break buildLoop;
            }
            break;
          case BallAction.resetBack:
            final pick = resetOption ??
                choosePass(
                  from: current,
                  target: progressionTarget,
                  allowLong: false,
                  band: _PassBand.resetBack,
                );
            if (pick != null) {
              final ok = runPassAttempt(
                pick: pick,
                target: progressionTarget,
                allowLong: false,
                recvStep: 0.055,
              );
              if (earlyLoss) break buildLoop;
              if (ok) {
                didPass = true;
              } else if (canCarry) {
                doDribble(progressionTarget, duration: 0.10, maxStep: 0.075);
              } else {
                break buildLoop;
              }
            } else if (canCarry) {
              doDribble(progressionTarget, duration: 0.10, maxStep: 0.075);
            } else {
              break buildLoop;
            }
            break;
        }
        if (triggerShotIfAvailable()) break buildLoop;
        if (didPass) passesInSequence++;
        steps++;
      }
      triggerShotIfAvailable();
      if (shotTriggered) {
        runShotSequence();
      } else {
      if (!isFoul) {
        eventsExtra.add(BeatEvent(
          offset: 0.18,
          type: BeatEventType.commentary,
          text: passCount >= 2
              ? (longPassCount > 0
                  ? '${carrier.player.shortName} (${attackTeam.club.shortName}) комбинирует короткими и длинными передачами, продвигая атаку.'
                  : '${carrier.player.shortName} (${attackTeam.club.shortName}) разыгрывает мяч короткими передачами и продвигается вперёд.')
              : '${carrier.player.shortName} (${attackTeam.club.shortName}) ведёт мяч вперёд.',
          clubId: attackTeam.club.id,
          playerId: carrier.player.id,
          playerName: carrier.player.shortName,
        ));
      }
      final victim = current;
      final victimP = posNow[victim.player.id]!;
      if (isFoul && !earlyLoss) {
        outcome = _BeatOutcome.foul;
        addBall(cursor, victimP);
        putTrack(victim.player.id, cursor, victimP);
        final fouler = nearestDefenderTo(victimP) ?? randomTackler;
        final fStart = defPos(fouler.player.id);
        final fGap = dist(fStart, victimP);
        final fSpeed = max(0.08, _visualSpeed(fouler));
        final tFoul = min(0.88, max(cursor + 0.08, cursor + (fGap + 0.04) / fSpeed));
        // Получив мяч, игрок продолжает идти вперёд с мячом, а не замирает.
        final victimTarget = PitchPoint(
          _clamp(victimP.x + attackSign * 0.035, 0.04, 0.96),
          _clamp(victimP.y + (stableNoise('foul:${victim.player.id}') - 0.5) * 0.035, 0.05, 0.95),
        );
        final victimEnd = moveActor(victim, cursor, tFoul, victimTarget, 0.06, speedFactor: 0.9);
        moveActor(fouler, cursor + 0.01, tFoul, victimEnd, 0.2, speedFactor: 1.01);
        addBall(tFoul, victimEnd);
        _handleFoul(
          beatHomePossession: homePossesses,
          attackTeam: attackTeam,
          defendTeam: defendTeam,
          carrier: victim,
          tackler: fouler,
          zone: zoneForPoint(_toDisplay(ownerHome: homePossesses, point: victimEnd)),
          defendRates: defendRates,
          events: eventsExtra,
        );
        endpointDisplay = victimEnd;
        nextPossessionHome = homePossesses;
        nextCarrier = victim;
      } else {
        outcome = _BeatOutcome.turnover;
        if (!earlyLoss) {
          loseBall(
            allowInterception: true,
            preferInterception: !lastActionWasCarry,
          );
        }
        final tLoss = cursor;
        final tackler = lossTackler!;
        final lostVictim = lossVictim!;
        eventsExtra.add(BeatEvent(
          offset: tLoss.clamp(0.0, 0.99).toDouble(),
          type: BeatEventType.turnover,
          text: lossIntercepted
              ? '${tackler.player.shortName} (${defendTeam.club.shortName}) перехватывает передачу ${lostVictim.player.shortName} (${attackTeam.club.shortName}).'
              : '${tackler.player.shortName} (${defendTeam.club.shortName}) отбирает мяч у ${lostVictim.player.shortName}.',
          clubId: defendTeam.club.id,
          playerId: tackler.player.id,
          playerName: tackler.player.shortName,
        ));
        _maybeInjure(
          beatHomePossession: homePossesses,
          team: attackTeam,
          opponent: defendTeam,
          victim: lostVictim,
          events: eventsExtra,
        );
        carryWithBall(tackler, dirSign: -attackSign, until: 0.95);
      }
      }
      // Прежний _buildOwnBallPath тратил одну выборку RNG на изгиб — сохраняем поток.
      _rng.nextDouble();
    }

    // Финализация траекторий: у актёров дорожки заканчиваются ровно там, где
    // оказался мяч; у остальных игроков конечные позиции считаются ниже.
    if (nextCarrier != null) {
      final id = nextCarrier!.player.id;
      if (!trackMap.containsKey(id)) {
        final s = startDisplay[id]!;
        trackMap[id] = [
          BallKeyframe(0.0, s.x, s.y),
          BallKeyframe(1.0, endpointDisplay.x, endpointDisplay.y),
        ];
        posNow[id] = endpointDisplay;
      } else {
        putTrack(id, 1.0, endpointDisplay);
      }
    }
    for (final entry in trackMap.entries) {
      final id = entry.key;
      final keys = entry.value;
      if (keys.isEmpty) {
        final s = startDisplay[id]!;
        keys.add(BallKeyframe(0.0, s.x, s.y));
      }
      if (keys.first.offset > 1e-6) {
        final s = startDisplay[id]!;
        keys.insert(0, BallKeyframe(0.0, s.x, s.y));
      }
      final endPos = posNow[id] ?? endpointDisplay;
      if (keys.last.offset < 0.999) {
        keys.add(BallKeyframe(1.0, endPos.x, endPos.y));
      } else {
        keys[keys.length - 1] = BallKeyframe(1.0, endPos.x, endPos.y);
      }
      endOverrides[id] = endPos;
      displayTracks[id] = keys;
    }
    if (ballKeys.last.offset < 0.999) {
      final last = ballKeys.last;
      ballKeys.add(BallKeyframe(1.0, last.x, last.y));
    } else {
      final last = ballKeys.last;
      ballKeys[ballKeys.length - 1] = BallKeyframe(1.0, last.x, last.y);
    }
    ballPathDisplay = ballKeys;

    // Длительность такта в игровых секундах.
    final remaining = max(1, halfEnd - _clock);
    var duration = 24 + _rng.nextInt(13);
    if (wasKickoff) duration += 2;
    if (remaining <= duration + 6) duration = remaining;
    duration = max(1, min(duration, remaining));
    final startSecond = _clock;
    final endSecond = startSecond + duration;
    _clock = endSecond;

    eventsExtra.sort((a, b) => a.offset.compareTo(b.offset));
    events.addAll(eventsExtra);

    // Запас сил и владение.
    _drainEnergy(attackTeam, duration, attackProfile.staminaDrain);
    _drainEnergy(defendTeam, duration, defendProfile.staminaDrain);
    _homeOrAway(homePossesses).possessionSeconds += duration;

    // Конечные позиции: цели ролей + индивидуальные траектории актёров.
    final lastBallDisplay = ballPathDisplay.last;
    final homeBallEndOwn = _toDisplay(ownerHome: true, point: PitchPoint(lastBallDisplay.x, lastBallDisplay.y));
    final awayBallEndOwn = _toDisplay(ownerHome: false, point: PitchPoint(lastBallDisplay.x, lastBallDisplay.y));

    Map<String, PitchPoint> buildEndOwn(
      _TeamState team,
      Map<String, PitchPoint> startOwn,
      Map<String, PitchPoint> baseTargets,
      bool teamIsHome,
      bool inPossession, {
      double? offsideCap,
    }) {
      final result = <String, PitchPoint>{};
      for (final p in team.activePlayers) {
        final start = startOwn[p.player.id];
        final override = endOverrides[p.player.id];
        PitchPoint target;
        if (override != null) {
          // Дорожка актёра заканчивается ровно там, где мяч: не смещаем её.
          target = _toDisplay(ownerHome: teamIsHome, point: override);
        } else {
          final base = baseTargets[p.player.id];
          if (base == null) continue;
          // Разная роль — разная скорость бега, но в пределах общего темпа такта.
          final limit = p.slot == 'GK' ? 0.06 : _visualSpeed(p);
          target = start == null ? base : _stepToward(start, base, limit);
          // Команда с мячом не откатывается назад от чужих ворот: игрок либо
          // продвигается вперёд, либо сохраняет позицию/смещается в сторону.
          // Исключение — возврат за линию оффсайда, когда она опустилась ниже игрока.
          final correctingOffside = offsideCap != null &&
              p.slot != 'GK' &&
              start != null &&
              start.x > offsideCap &&
              base.x <= offsideCap;
          if (inPossession && start != null && target.x < start.x && !correctingOffside) {
            target = PitchPoint(start.x, target.y);
          }
          if (offsideCap != null &&
              p.slot != 'GK' &&
              start != null &&
              start.x <= offsideCap &&
              target.x > offsideCap) {
            target = PitchPoint(offsideCap, target.y);
          }
        }
        result[p.player.id] = target;
      }
      return result;
    }

    // Владение в конце такта определяет, кто атакует, а кто обороняется:
    // после потери/перехвата фазы команд меняются местами.
    final finalHomePossesses = nextPossessionHome;
    final finalAttackTeam = finalHomePossesses ? _home : _away;
    final finalDefendTeam = finalHomePossesses ? _away : _home;
    final finalAttackIsHome = finalHomePossesses;
    final finalDefendIsHome = !finalHomePossesses;
    final finalAttackStart = finalAttackIsHome ? homeStartOwn : awayStartOwn;
    final finalDefendStart = finalDefendIsHome ? homeStartOwn : awayStartOwn;
    final finalAttackBallOwn = finalAttackIsHome ? homeBallEndOwn : awayBallEndOwn;
    final finalDefendBallOwn = finalDefendIsHome ? homeBallEndOwn : awayBallEndOwn;

    // Сначала конечные позиции обороняющейся команды, затем атакующая
    // открывается в свободные зоны с учётом этих позиций.
    final defendBaseTargets =
        _computeAnchors(finalDefendTeam, finalDefendBallOwn, false);
    final defendEndOwn = buildEndOwn(
      finalDefendTeam,
      finalDefendStart,
      defendBaseTargets,
      finalDefendIsHome,
      false,
    );
    final defendOwnForAttack = <String, PitchPoint>{};
    for (final p in finalDefendTeam.activePlayers) {
      final own = defendEndOwn[p.player.id];
      if (own == null) continue;
      final displayPoint = _toDisplay(ownerHome: finalDefendIsHome, point: own);
      defendOwnForAttack[p.player.id] =
          _toDisplay(ownerHome: finalAttackIsHome, point: displayPoint);
    }
    final attackBaseTargets = _computeAnchors(
      finalAttackTeam,
      finalAttackBallOwn,
      true,
      opponents: defendOwnForAttack,
    );
    final attackOffsideCap = defendOwnForAttack.isEmpty
        ? null
        : MatchVisualRules.offsideLine(
            ballX: finalAttackBallOwn.x,
            opponentXs: defendOwnForAttack.values.map((point) => point.x),
          );
    final attackEndOwn = buildEndOwn(
      finalAttackTeam,
      finalAttackStart,
      attackBaseTargets,
      finalAttackIsHome,
      true,
      offsideCap: attackOffsideCap,
    );
    final homeEndOwn = finalAttackIsHome ? attackEndOwn : defendEndOwn;
    final awayEndOwn = finalAttackIsHome ? defendEndOwn : attackEndOwn;
    _homeOwnPositions
      ..clear()
      ..addAll(homeEndOwn);
    _awayOwnPositions
      ..clear()
      ..addAll(awayEndOwn);

    final startAnchors = <String, PitchPoint>{
      for (final id in homeEndOwn.keys)
        if (startDisplay[id] != null) id: startDisplay[id]!,
      for (final id in awayEndOwn.keys)
        if (startDisplay[id] != null) id: startDisplay[id]!,
    };
    final endAnchors = <String, PitchPoint>{
      for (final entry in homeEndOwn.entries)
        if (startDisplay.containsKey(entry.key)) entry.key: _toDisplay(ownerHome: true, point: entry.value),
      for (final entry in awayEndOwn.entries)
        if (startDisplay.containsKey(entry.key)) entry.key: _toDisplay(ownerHome: false, point: entry.value),
    };
    _lastAnchors = endAnchors;

    // Следующее владение.
    _forceKickoff = forceKickoffNext;
    _nextStartPoint = _nextStartAfter(forceKickoffNext, nextPossessionHome, endpointDisplay);
    _nextPossessionHome = nextPossessionHome;
    final nextCarrierFinal = nextCarrier;
    if (nextCarrierFinal != null &&
        nextCarrierFinal.active &&
        (startDisplay[nextCarrierFinal.player.id] != null)) {
      _visualCarrierId = nextCarrierFinal.player.id;
      _visualCarrierHome = nextPossessionHome;
    } else {
      _visualCarrierId = null;
      _visualCarrierHome = nextPossessionHome;
    }

    // Потери в своей трети — для помощника и разбора. Берём зону сценария,
    // а не визуальную конечную точку, чтобы хореография не меняла метрики.
    if (outcome == _BeatOutcome.turnover && turnoverZoneOwn?.third == PitchThird.defensive) {
      _homeOrAway(homePossesses).turnoversOwnThird++;
    }

    _beatIndex++;
    final beat = MatchBeat(
      index: _beatIndex,
      startSecond: startSecond,
      endSecond: endSecond,
      kind: primaryKind,
      homePossession: homePossesses,
      possessionClubId: attackTeam.club.id,
      ballPath: List<BallKeyframe>.unmodifiable(ballPathDisplay),
      startAnchors: Map<String, PitchPoint>.unmodifiable(startAnchors),
      endAnchors: Map<String, PitchPoint>.unmodifiable(endAnchors),
      events: List<BeatEvent>.unmodifiable(events),
      homeScore: _home.goals,
      awayScore: _away.goals,
      playerTracks: Map<String, List<BallKeyframe>>.unmodifiable(displayTracks),
    );
    assistant.observe(_buildAssistantContext());
    return beat;
  }

  PitchPoint? _nextStartAfter(bool forceKickoff, bool nextHome, PitchPoint endpointDisplay) {
    if (forceKickoff) return null;
    final point = _toDisplay(ownerHome: nextHome, point: endpointDisplay);
    return PitchPoint(_clamp(point.x, 0.04, 0.95), _clamp(point.y, 0.05, 0.95));
  }

  /// Кто получит мяч в следующем такте. Для ударов сохраняет одну выборку RNG
  /// (как прежний _scheduleNextPossession), чтобы поток случайности матча не менялся.
  bool _nextHomeForOutcome(bool homePossesses, _BeatOutcome outcome) {
    switch (outcome) {
      case _BeatOutcome.goal:
        return !homePossesses;
      case _BeatOutcome.foul:
        return homePossesses;
      case _BeatOutcome.shotSaved:
      case _BeatOutcome.shotBlocked:
      case _BeatOutcome.shotMissed:
        final same = _rng.nextDouble() < 0.14;
        return same ? homePossesses : !homePossesses;
      case _BeatOutcome.entryTurnover:
      case _BeatOutcome.turnover:
        return !homePossesses;
    }
  }

  /// Единая визуальная скорость игрока за полный такт (доля поля).
  /// Все игроки бегут сопоставимо; роли и указания дают небольшую разницу,
  /// но никто не «телепортируется» рывком за долю такта.
  static double _visualSpeed(_TeamPlayer p) {
    double base;
    switch (p.slot) {
      case 'GK':
        base = 0.075;
        break;
      case 'CB':
        base = 0.155;
        break;
      case 'LB':
      case 'RB':
        base = 0.185;
        break;
      case 'DM':
        base = 0.165;
        break;
      case 'CM':
      case 'LM':
      case 'RM':
        base = 0.195;
        break;
      case 'AM':
      case 'LW':
      case 'RW':
        base = 0.215;
        break;
      case 'ST':
        base = 0.225;
        break;
      default:
        base = 0.19;
    }
    for (final instruction in _effectiveInstructions(p)) {
      switch (instruction.type) {
        case IndividualInstruction.runsBehind:
          base += 0.015;
          break;
        case IndividualInstruction.pressAggressive:
          base += 0.012;
          break;
        case IndividualInstruction.holdPosition:
          base -= 0.03;
          break;
        case IndividualInstruction.easeOffTackle:
          base -= 0.02;
          break;
        case IndividualInstruction.stayWide:
          base += 0.005;
          break;
        case IndividualInstruction.cutInside:
          base += 0.003;
          break;
        default:
          break;
      }
    }
    return base.clamp(0.055, 0.225).toDouble();
  }

  /// Шаг из точки from в сторону to не длиннее maxStep.
  static PitchPoint _stepToward(PitchPoint from, PitchPoint to, double maxStep) {
    final dx = to.x - from.x;
    final dy = to.y - from.y;
    final length = sqrt(dx * dx + dy * dy);
    if (length <= maxStep || length < 1e-9) return to;
    final k = maxStep / length;
    return PitchPoint(from.x + dx * k, from.y + dy * k);
  }

  /// Выбор полевого игрока атаки под передачу/удар: ближе к целевой точке и с
  /// бонусом для атакующих позиций.
  _TeamPlayer? _selectAttacker(
    _TeamState team,
    String carrierId,
    PitchPoint targetDisplay,
    Map<String, PitchPoint> startDisplay, {
    Set<String> exclude = const {},
    bool attackersOnly = false,
  }) {
    _TeamPlayer? pick(bool skipDefenders) {
      _TeamPlayer? best;
      var bestScore = double.infinity;
      for (final p in team.activePlayers) {
        if (p.player.id == carrierId || p.slot == 'GK' || exclude.contains(p.player.id)) continue;
        if (skipDefenders && const {'CB', 'LB', 'RB', 'DM'}.contains(p.slot)) continue;
        final pos = startDisplay[p.player.id];
        if (pos == null) continue;
        final dx = pos.x - targetDisplay.x;
        final dy = pos.y - targetDisplay.y;
        final roleBonus = switch (p.slot) {
          'ST' => -0.07,
          'LW' || 'RW' || 'AM' => -0.055,
          'CM' || 'LM' || 'RM' => -0.025,
          'LB' || 'RB' => 0.0,
          'DM' => 0.025,
          'CB' => 0.045,
          _ => 0.03,
        };
        final score = sqrt(dx * dx + dy * dy) + roleBonus;
        if (score < bestScore) {
          bestScore = score;
          best = p;
        }
      }
      return best;
    }

    if (attackersOnly) {
      final attacker = pick(true);
      if (attacker != null) return attacker;
    }
    return pick(false);
  }

  AssistantContext _buildAssistantContext() {
    final expected = _computeExpected();
    final userTeam = _userTeam;
    final oppTeam = _home.isUser ? _away : _home;
    final userIsHomeTeam = identical(userTeam, _home);
    List<AssistantPlayer> playersOf(_TeamState team) => [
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
              instructions: List<PlayerInstruction>.unmodifiable(_effectiveInstructions(p)),
            ),
        ];
    final userMetrics = (userIsHomeTeam ? _homeStats : _awayStats).toMetrics(userTeam.club.id, userTeam.goals);
    final oppMetrics = (userIsHomeTeam ? _awayStats : _homeStats).toMetrics(oppTeam.club.id, oppTeam.goals);
    return AssistantContext(
      minute: _currentMinute,
      userIsHome: userIsHomeTeam,
      userScore: userTeam.goals,
      opponentScore: oppTeam.goals,
      userMetrics: userMetrics,
      opponentMetrics: oppMetrics,
      expected: expected,
      userResolved: userTeam.toResolved(),
      opponentResolved: oppTeam.toResolved(),
      userPlan: userTeam.toPlan(),
      userPlayers: playersOf(userTeam),
      opponentPlayers: playersOf(oppTeam),
      userBench: [for (final b in userTeam.bench) if (!b.used) b.player],
      userSubsRemaining: max(0, 5 - userTeam.subsMade),
      opponentPlanSignature: _planSignature(oppTeam),
      talkNote: TeamTalkEngine.preMatchTalkSummary(state, fixture.id),
    );
  }

  String _planSignature(_TeamState team) {
    final p = team.toPlan();
    return '${p.formation}|${p.mentality}|${p.pressing}|${p.tempo}|${p.width}|${p.passingStyle}|'
        '${p.defensiveLine}|${p.attackFocus}|${p.lineup.join(',')}';
  }

  // -------------------------------------------------------------------------
  // Вспомогательные расчёты такта
  // -------------------------------------------------------------------------

  ExpectedMatch _computeExpected() {
    final homeResolved = _home.toResolved();
    final awayResolved = _away.toResolved();
    final homeCohesion = CohesionEngine.teamCohesion(
      state,
      homeResolved.slots.map((slot) => slot.player.id),
    );
    final awayCohesion = CohesionEngine.teamCohesion(
      state,
      awayResolved.slots.map((slot) => slot.player.id),
    );
    return TacticalModel.expected(
      home: homeResolved,
      away: awayResolved,
      context: MatchContext(
        includeHomeAdvantage: true,
        minute: _currentMinute,
        homeScore: _home.goals,
        awayScore: _away.goals,
      ),
      homeCohesion: homeCohesion,
      awayCohesion: awayCohesion,
    );
  }

  bool _isHomeTeamState(_TeamState team) => identical(team, _home);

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
    String frame = 'post',
    String extra = '',
  }) {
    return MatchCommentaryBank.contextForMatch(
      data: data,
      state: state,
      fixture: fixture,
      minute: minute ?? _currentMinute,
      homeScore: homeScore ?? _home.goals,
      awayScore: awayScore ?? _away.goals,
      isHomeTeam: isHomeTeam,
      isSecondHalf: _phase == MatchPhase.secondHalf || _phase == MatchPhase.finished,
      playerName: playerName,
      clubName: clubName,
      assistName: assistName,
      keeperName: keeperName,
      blockerName: blockerName,
      playerInName: playerInName,
      playerGoals: playerGoals,
      playerSeasonGoals: playerId.isEmpty ? 0 : (state.players[playerId]?.goals ?? 0),
      weeks: weeks,
      frame: frame,
      extra: extra,
      seed: 'detailed|${fixture.id}|$_beatIndex|${_commentarySeq++}|$playerId|$playerName',
    );
  }

  PitchPoint _pickStartPoint(_TeamState team) {
    // Сохраняем две выборки случайности, чтобы поток RNG матча не менялся.
    final jitterX = _rng.nextDouble();
    final jitterY = _rng.nextDouble();
    if (_forceKickoff || _nextStartPoint == null) {
      return PitchPoint(0.47 + jitterX * 0.06, 0.44 + jitterY * 0.12);
    }
    final p = _nextStartPoint!;
    return PitchPoint(_clamp(p.x, 0.02, 0.97), _clamp(p.y, 0.04, 0.96));
  }

  /// Стартовые позиции команды в её атакующих координатах: из предыдущего такта
  /// либо (для первого такта и новых игроков) из расстановки вокруг мяча.
  Map<String, PitchPoint> _startOwnPositions(_TeamState team, PitchPoint ball, bool inPossession) {
    final fallback = _computeAnchors(team, ball, inPossession);
    final stored = identical(team, _home) ? _homeOwnPositions : _awayOwnPositions;
    if (stored.isEmpty) {
      stored.addAll(fallback);
      return Map<String, PitchPoint>.of(fallback);
    }
    final activeIds = {for (final p in team.activePlayers) p.player.id};
    // Вышедший на замену игрок занимает позицию заменённого (тот же слот),
    // чтобы мяч и расстановка не прыгали в момент замены.
    final vacantBySlot = <String, List<PitchPoint>>{};
    for (final p in team.players) {
      if (activeIds.contains(p.player.id)) continue;
      final pos = stored[p.player.id];
      if (pos != null) {
        vacantBySlot.putIfAbsent(p.slot, () => <PitchPoint>[]).add(pos);
      }
    }
    final result = <String, PitchPoint>{};
    for (final p in team.activePlayers) {
      final old = stored[p.player.id];
      if (old != null) {
        result[p.player.id] = old;
        continue;
      }
      final vacant = vacantBySlot[p.slot];
      if (vacant != null && vacant.isNotEmpty) {
        result[p.player.id] = vacant.removeLast();
      } else {
        result[p.player.id] = fallback[p.player.id] ?? const PitchPoint(0.5, 0.5);
      }
    }
    return result;
  }

  _TeamPlayer? _nearestPlayer(_TeamState team, Map<String, PitchPoint> positions, PitchPoint point) {
    _TeamPlayer? best;
    var bestDistance = double.infinity;
    _TeamPlayer? fallback;
    var fallbackDistance = double.infinity;
    for (final p in team.activePlayers) {
      final pos = positions[p.player.id];
      if (pos == null) continue;
      final dx = pos.x - point.x;
      final dy = pos.y - point.y;
      final distance = dx * dx + dy * dy;
      if (distance < fallbackDistance) {
        fallbackDistance = distance;
        fallback = p;
      }
      // Вратарь не должен вести мяч через полкоманды: выбираем ближайшего
      // полевого игрока, а вратаря — только если полевых на поле не осталось.
      if (p.slot == 'GK') continue;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = p;
      }
    }
    return best ?? fallback;
  }

  void _handleFoul({
    required bool beatHomePossession,
    required _TeamState attackTeam,
    required _TeamState defendTeam,
    required _TeamPlayer carrier,
    required _TeamPlayer tackler,
    required PitchZone zone,
    required ExpectedTeamMetrics defendRates,
    required List<BeatEvent> events,
  }) {
    final defendingStats = _homeOrAway(!beatHomePossession);
    defendingStats.fouls++;
    events.add(BeatEvent(
      offset: 0.70,
      type: BeatEventType.foul,
      text: MatchCommentaryBank.foul(_commentaryCtx(
        playerName: tackler.player.shortName,
        clubName: defendTeam.club.shortName,
        playerId: tackler.player.id,
        isHomeTeam: !beatHomePossession,
      )),
      clubId: defendTeam.club.id,
      playerId: tackler.player.id,
      playerName: tackler.player.shortName,
    ));
    final minute = _currentMinute;

    final straightRed = _rng.nextDouble() < 0.005;
    final yellowChance = _clamp(defendRates.yellowCards / max(0.1, defendRates.fouls), 0.02, 0.65);
    final isYellow = !straightRed && _rng.nextDouble() < yellowChance;
    if (straightRed) {
      tackler.redCards++;
      tackler.sentOff = true;
      tackler.onPitch = false;
      defendingStats.red++;
      final text = MatchCommentaryBank.redCard(_commentaryCtx(
        playerName: tackler.player.shortName,
        clubName: defendTeam.club.shortName,
        playerId: tackler.player.id,
        isHomeTeam: !beatHomePossession,
      ));
      events.add(BeatEvent(
        offset: 0.82,
        type: BeatEventType.redCard,
        text: text,
        clubId: defendTeam.club.id,
        playerId: tackler.player.id,
        playerName: tackler.player.shortName,
        important: true,
      ));
      _addReportEvent(
        beatMinute: minute,
        type: MatchEventType.redCard,
        clubId: defendTeam.club.id,
        playerId: tackler.player.id,
        playerName: tackler.player.shortName,
        text: 'Красная карточка: ${tackler.player.shortName} (${defendTeam.club.name})',
      );
    } else if (isYellow) {
      tackler.yellowCards++;
      defendingStats.yellow++;
      final isSecond = tackler.yellowCards >= 2;
      events.add(BeatEvent(
        offset: 0.80,
        type: BeatEventType.yellowCard,
        text: MatchCommentaryBank.yellowCard(_commentaryCtx(
          playerName: tackler.player.shortName,
          clubName: defendTeam.club.shortName,
          playerId: tackler.player.id,
          isHomeTeam: !beatHomePossession,
          extra: isSecond ? 'second' : '',
        )),
        clubId: defendTeam.club.id,
        playerId: tackler.player.id,
        playerName: tackler.player.shortName,
        important: true,
      ));
      _addReportEvent(
        beatMinute: minute,
        type: MatchEventType.yellowCard,
        clubId: defendTeam.club.id,
        playerId: tackler.player.id,
        playerName: tackler.player.shortName,
        text: 'Жёлтая карточка: ${tackler.player.shortName} (${defendTeam.club.name})',
      );
      if (isSecond) {
        tackler.redCards++;
        tackler.sentOff = true;
        tackler.onPitch = false;
        defendingStats.red++;
        final redText = MatchCommentaryBank.redCard(_commentaryCtx(
          playerName: tackler.player.shortName,
          clubName: defendTeam.club.shortName,
          playerId: tackler.player.id,
          isHomeTeam: !beatHomePossession,
          extra: 'second',
        ));
        events.add(BeatEvent(
          offset: 0.88,
          type: BeatEventType.redCard,
          text: redText,
          clubId: defendTeam.club.id,
          playerId: tackler.player.id,
          playerName: tackler.player.shortName,
          important: true,
        ));
        _addReportEvent(
          beatMinute: minute,
          type: MatchEventType.redCard,
          clubId: defendTeam.club.id,
          playerId: tackler.player.id,
          playerName: tackler.player.shortName,
          text: 'Красная карточка: ${tackler.player.shortName} (${defendTeam.club.name}) — вторая жёлтая',
        );
      }
    }
  }

  void _maybeInjure({
    required bool beatHomePossession,
    required _TeamState team,
    required _TeamState opponent,
    required _TeamPlayer victim,
    required List<BeatEvent> events,
  }) {
    final p = 0.0011 * (1.0 + (100.0 - victim.energy) / 100.0);
    if (_rng.nextDouble() >= p) return;
    final minute = _currentMinute;
    victim.injured = true;
    _homeOrAway(beatHomePossession).injuries++;
    events.add(BeatEvent(
      offset: 0.86,
      type: BeatEventType.injury,
      text: MatchCommentaryBank.injury(_commentaryCtx(
        playerName: victim.player.shortName,
        clubName: team.club.shortName,
        playerId: victim.player.id,
        isHomeTeam: _isHomeTeamState(team),
      )),
      clubId: team.club.id,
      playerId: victim.player.id,
      playerName: victim.player.shortName,
      important: true,
    ));
    _addReportEvent(
      beatMinute: minute,
      type: MatchEventType.injury,
      clubId: team.club.id,
      playerId: victim.player.id,
      playerName: victim.player.shortName,
      text: 'Травма: ${victim.player.shortName} (${team.club.name})',
    );
    if (team.isUser) {
      // Пользователь заменяет травмированного игрока вручную.
      return;
    }
    final incoming = team.bestBenchForSlot(victim.slot);
    _TeamPlayer? sub;
    if (incoming != null && team.subsMade < 5) {
      sub = team.substitute(victim, incoming);
    }
    if (sub != null) {
      final text = MatchCommentaryBank.substitution(_commentaryCtx(
        playerName: victim.player.shortName,
        playerInName: sub.player.shortName,
        clubName: team.club.shortName,
        playerId: victim.player.id,
        isHomeTeam: _isHomeTeamState(team),
        extra: 'forced',
      ));
      events.add(BeatEvent(
        offset: 0.93,
        type: BeatEventType.substitution,
        text: text,
        clubId: team.club.id,
        playerId: victim.player.id,
        playerName: victim.player.shortName,
        playerInId: sub.player.id,
        playerInName: sub.player.shortName,
        important: true,
      ));
      _addReportEvent(
        beatMinute: minute,
        type: MatchEventType.substitution,
        clubId: team.club.id,
        playerId: victim.player.id,
        playerName: victim.player.shortName,
        playerInId: sub.player.id,
        playerInName: sub.player.shortName,
        text: text,
      );
    } else {
      // Замены нет — команда остаётся в меньшинстве.
      victim.onPitch = false;
    }
  }

  _TeamPlayer _pickPlayer(
    _TeamState team,
    PitchZone zone,
    _ActionRole role, {
    String? excludeId,
    Set<String>? excludeIds,
  }) {
    final excluded = <String>{?excludeId, ...?excludeIds};
    final active = team.activePlayers.where((p) => !excluded.contains(p.player.id)).toList();
    if (active.isEmpty) return team.activePlayers.first;
    final corridor = corridorIndexForChannel(zone.channel);
    final isDefensiveThird = zone.third == PitchThird.defensive;
    final isFinalThird = zone.third == PitchThird.finalThird;
    double weightOf(_TeamPlayer p) {
      final playerCorridor = corridorForSlot(team.formation, p.slotIndex) ?? 1;
      final dist = (playerCorridor - corridor).abs();
      final proximity = dist == 0 ? 1.0 : (dist == 1 ? 0.55 : 0.26);
      final roleWeight = _roleWeight(p.slot, role, isDefensiveThird: isDefensiveThird, isFinalThird: isFinalThird);
      return proximity * roleWeight * (0.55 + p.player.overall / 100.0) * (0.75 + p.energy / 200.0);
    }

    var total = 0.0;
    final weights = <double>[];
    for (final p in active) {
      final w = max(0.0001, weightOf(p));
      weights.add(w);
      total += w;
    }
    var roll = _rng.nextDouble() * total;
    for (var i = 0; i < active.length; i++) {
      roll -= weights[i];
      if (roll <= 0) return active[i];
    }
    return active.last;
  }

  _TeamPlayer _pickGoalkeeper(_TeamState team) {
    final keepers = team.activePlayers.where((p) => p.slot == 'GK').toList();
    if (keepers.isNotEmpty) return keepers.first;
    return team.activePlayers.first;
  }

  double _roleWeight(String slot, _ActionRole role, {required bool isDefensiveThird, required bool isFinalThird}) {
    switch (role) {
      case _ActionRole.carrier:
        if (isDefensiveThird) {
          return switch (slot) {
            'GK' => 0.05,
            'CB' => 1.0,
            'LB' || 'RB' => 0.95,
            'DM' => 0.85,
            'CM' => 0.75,
            'AM' => 0.45,
            'LM' || 'RM' => 0.55,
            'LW' || 'RW' => 0.45,
            'ST' => 0.30,
            _ => 0.5,
          };
        }
        if (!isFinalThird) {
          return switch (slot) {
            'CB' => 0.55,
            'LB' || 'RB' => 0.75,
            'DM' => 0.90,
            'CM' => 1.0,
            'AM' => 0.90,
            'LM' || 'RM' => 0.85,
            'LW' || 'RW' => 0.85,
            'ST' => 0.65,
            _ => 0.5,
          };
        }
        return switch (slot) {
          'CB' => 0.10,
          'LB' || 'RB' => 0.50,
          'DM' => 0.35,
          'CM' => 0.65,
          'AM' => 0.95,
          'LM' || 'RM' => 0.85,
          'LW' || 'RW' => 1.0,
          'ST' => 1.05,
          _ => 0.5,
        };
      case _ActionRole.receiver:
        return _roleWeight(slot, _ActionRole.carrier, isDefensiveThird: isDefensiveThird, isFinalThird: isFinalThird);
      case _ActionRole.shooter:
        return switch (slot) {
          'ST' => 4.0,
          'LW' || 'RW' => 2.6,
          'AM' => 2.3,
          'CM' => 1.1,
          'LM' || 'RM' => 1.2,
          'LB' || 'RB' => 0.45,
          'DM' => 0.30,
          'CB' => 0.14,
          _ => 0.2,
        };
      case _ActionRole.creator:
        return switch (slot) {
          'AM' => 3.0,
          'CM' => 2.4,
          'LM' || 'RM' => 2.4,
          'LW' || 'RW' => 2.2,
          'ST' => 1.3,
          'LB' || 'RB' => 0.8,
          'DM' => 0.8,
          'CB' => 0.2,
          _ => 0.5,
        };
      case _ActionRole.defender:
        return switch (slot) {
          'CB' => 2.4,
          'DM' => 2.0,
          'LB' || 'RB' => 1.7,
          'CM' => 1.2,
          'LM' || 'RM' => 0.8,
          'LW' || 'RW' => 0.55,
          'AM' => 0.45,
          'ST' => 0.25,
          _ => 0.5,
        };
    }
  }

  /// Сырой xG удара: сохраняем для отчёта и будущего разбора.
  void _addXg(bool homePossesses, String playerId, double xg) {
    // Небольшая поправка на инфляцию ожидаемых голов относительно модели.
    final scaled = xg * 0.97;
    if (homePossesses) {
      _homeStats.xg += scaled;
      _homeXgByPlayer.update(playerId, (v) => v + scaled, ifAbsent: () => scaled);
    } else {
      _awayStats.xg += scaled;
      _awayXgByPlayer.update(playerId, (v) => v + scaled, ifAbsent: () => scaled);
    }
  }

  void _addReportEvent({
    required int beatMinute,
    required MatchEventType type,
    required String? clubId,
    String? playerId,
    String? playerName,
    String? assistPlayerId,
    String? assistName,
    String? playerInId,
    String? playerInName,
    String text = '',
  }) {
    _reportEvents.add(MatchEvent(
      minute: beatMinute,
      type: type,
      clubId: clubId,
      playerId: playerId,
      playerName: playerName,
      assistPlayerId: assistPlayerId,
      assistName: assistName,
      playerInId: playerInId,
      playerInName: playerInName,
      text: "$beatMinute' $text",
    ));
  }

  void _drainEnergy(_TeamState team, int durationSeconds, double drainMultiplier) {
    for (final p in team.players) {
      if (!p.active) continue;
      final stamina = staminaRating(p.player);
      final staminaFactor = _clamp(0.55 + 0.45 * stamina / 75.0, 0.65, 1.25);
      final gkFactor = p.slot == 'GK' ? 0.45 : 1.0;
      final rate = 0.60 * drainMultiplier * gkFactor / staminaFactor;
      p.energy = _clamp(p.energy - rate * durationSeconds / 60.0, 5.0, 100.0);
    }
  }

  /// Целевые позиции команды в её атакующих координатах.
  ///
  /// Игрок в коридоре мяча двигается к мячу заметнее, дальние фланги сохраняют
  /// ширину и растягивают игру; игрок с мячом (carrierId) идёт к точке мяча.
  /// Так команда двигается не одним блоком, а отдельными ролями.
  Map<String, PitchPoint> _computeAnchors(
    _TeamState team,
    PitchPoint ball,
    bool inPossession, {
    String? carrierId,
    PitchPoint? carrierTarget,
    Map<String, PitchPoint>? opponents,
  }) {
    final result = <String, PitchPoint>{};
    final formation = team.formation;
    final anchors = anchorsForFormation(formation);
    final ballCorridor = corridorIndexForY(ball.y);
    final offsideCap = inPossession && opponents != null && opponents.isNotEmpty
        ? MatchVisualRules.offsideLine(
            ballX: ball.x,
            opponentXs: opponents.values.map((point) => point.x),
          )
        : null;
    for (final p in team.activePlayers) {
      final base = p.slotIndex < anchors.length ? anchors[p.slotIndex] : const PitchPoint(0.5, 0.5);
      var x = base.x;
      var y = base.y;

      final slotCorridor = corridorForSlot(formation, p.slotIndex) ?? 1;
      final corridorDistance = (slotCorridor - ballCorridor).abs();
      final near = corridorDistance == 0 ? 1.0 : (corridorDistance == 1 ? 0.55 : 0.20);

      // Фаза владения.
      x += inPossession ? 0.045 : -0.04;
      // Роль.
      switch (p.duty) {
        case PlayerDuty.attack:
          x += 0.035;
          break;
        case PlayerDuty.defend:
          x -= 0.03;
          break;
        case PlayerDuty.support:
          break;
      }
      // Индивидуальные указания.
      for (final instruction in _effectiveInstructions(p)) {
        switch (instruction.type) {
          case IndividualInstruction.stayWide:
            y += y < 0.5 ? -0.055 : 0.055;
            break;
          case IndividualInstruction.cutInside:
            y += y < 0.5 ? 0.05 : -0.05;
            break;
          case IndividualInstruction.runsBehind:
            x += 0.035;
            break;
          case IndividualInstruction.dropDeep:
            x -= 0.045;
            break;
          case IndividualInstruction.holdPosition:
            x -= 0.025;
            break;
          case IndividualInstruction.pressAggressive:
            if (!inPossession) {
              x += (ball.x - x) * (0.05 + 0.06 * near);
              y += (ball.y - y) * (0.05 + 0.06 * near);
            }
            break;
          case IndividualInstruction.manMark:
          case IndividualInstruction.shootMore:
          case IndividualInstruction.crossMore:
          case IndividualInstruction.throughBalls:
          case IndividualInstruction.dribbleMore:
          case IndividualInstruction.easeOffTackle:
          case IndividualInstruction.gkDistribution:
            break;
        }
      }

      if (p.slot == 'GK') {
        final toward = _clamp(ball.x * 0.12, 0.03, 0.14);
        x = 0.045 + toward;
        y = 0.5 + (ball.y - 0.5) * 0.10;
        result[p.player.id] = PitchPoint(_clamp(x, 0.03, 0.22), _clamp(y, 0.20, 0.80));
        continue;
      }

      // Локальное влияние мяча: зависит от близости коридора игрока к мячу.
      final phase = inPossession ? 1.0 : 1.15;
      x += (ball.x - 0.5) * (0.05 + 0.11 * near) * phase;
      y += (ball.y - base.y) * (0.12 + 0.22 * near) * phase;

      if (inPossession) {
        // Подключения вперёд по мере продвижения мяча.
        final push = _clamp((ball.x - 0.38) * 0.22, 0.0, 0.08);
        x += push;
        if (const {'LB', 'RB'}.contains(p.slot)) {
          x += 0.035 * _clamp(ball.x - 0.35, 0.0, 0.5);
        } else if (const {'LW', 'RW', 'LM', 'RM'}.contains(p.slot)) {
          x += 0.03 * _clamp(ball.x - 0.45, 0.0, 0.5);
        } else if (const {'ST', 'AM'}.contains(p.slot)) {
          x += 0.025 * near;
        }
        final n1 = _stablePlayerNoise(p.player.id, 1);
        final n2 = _stablePlayerNoise(p.player.id, 2);
        if (const {'ST', 'LW', 'RW', 'AM'}.contains(p.slot)) {
          // Форварды открываются в свободные зоны: кто-то идёт в глубину, кто-то шире.
          x += (n1 - 0.5) * 0.05 + _clamp(ball.x - 0.55, 0.0, 0.35) * 0.10;
          if (p.slot == 'LW' || p.slot == 'RW') {
            final side = base.y < 0.5 ? -1.0 : 1.0;
            y += side * 0.02 + (n2 - 0.5) * 0.03;
          } else {
            y += (ball.y - 0.5) * 0.05 + (n2 - 0.5) * 0.04;
          }
        } else if (const {'CM', 'LM', 'RM', 'DM'}.contains(p.slot)) {
          // Полузащита предлагает себя в коридоре мяча, но не одним блоком.
          x += (ball.x - 0.5) * 0.07 + (n1 - 0.5) * 0.035;
          y += (ball.y - y) * (0.18 + 0.10 * near) + (n2 - 0.5) * 0.02;
        } else {
          y += (ball.y - y) * 0.05;
        }

        // Забегания в свободные зоны: перед мячом всегда есть адресаты для паса.
        final runNoise = _stablePlayerNoise('${p.player.id}:${_beatIndex % 11}', 7);
        if (p.slot == 'ST') {
          if (ball.x > 0.30) {
            final channel = runNoise > 0.5 ? 1.0 : -1.0;
            x += 0.045 + runNoise * 0.055;
            y += channel * (0.04 + runNoise * 0.04);
          }
        } else if (p.slot == 'LW' || p.slot == 'RW') {
          if (ball.x > 0.28) {
            final side = base.y < 0.5 ? -1.0 : 1.0;
            x += 0.04 + runNoise * 0.05;
            y += side * 0.015 + (runNoise - 0.5) * 0.05;
          }
        } else if (p.slot == 'AM') {
          if (ball.x > 0.26) {
            x += 0.035 + runNoise * 0.055;
            y += (ball.y - 0.5) * 0.12 + (runNoise - 0.5) * 0.09;
          }
        } else if (const {'CM', 'LM', 'RM'}.contains(p.slot)) {
          // Один из центральных полузащитников поддерживает атаку вторым темпом.
          if (runNoise > 0.52 && ball.x > 0.25) {
            x += 0.025 + runNoise * 0.04;
            y += (ball.y - base.y) * 0.16 + (runNoise - 0.5) * 0.08;
          }
        } else if (const {'LB', 'RB'}.contains(p.slot)) {
          final myCorridor = p.slot == 'LB' ? 0 : 2;
          if (ballCorridor == myCorridor && ball.x > 0.32 && runNoise > 0.35) {
            x += 0.03 + runNoise * 0.045;
            y += (ball.y - base.y) * 0.12;
          }
        } else if (p.slot == 'DM') {
          x += (ball.x - 0.5) * 0.05 + (runNoise - 0.5) * 0.025;
        }
      } else {
        final danger = _clamp((0.58 - ball.x) / 0.48, 0.0, 1.0);
        if (danger > 0.0) {
          // Компактный блок у своих ворот: линии сжимаются к мячу.
          final lineShift = switch (p.slot) {
            'ST' || 'LW' || 'RW' || 'AM' => 0.30,
            'CM' || 'LM' || 'RM' || 'DM' => 0.38,
            _ => 0.42,
          };
          final drop = 1.0 - lineShift * danger;
          final roleGap = const {'CB', 'LB', 'RB'}.contains(p.slot)
              ? 0.03
              : (const {'DM', 'CM', 'LM', 'RM'}.contains(p.slot) ? 0.12 : 0.26);
          x = min(x * drop, max(0.06, ball.x + roleGap * (1.0 - danger * 0.4)));
          y += (ball.y - y) * (0.18 * danger + 0.05);
          // Ближайшие к мячу игроки выдвигаются на мяч, остальные держат блок.
          final dxb = x - ball.x;
          final dyb = y - ball.y;
          final dToBall = sqrt(dxb * dxb + dyb * dyb);
          if (dToBall < 0.16) {
            final approach = (0.16 - dToBall) / 0.16 * 0.06;
            x += (ball.x - x).clamp(-approach, approach).toDouble();
            y += (ball.y - y).clamp(-approach, approach).toDouble();
          }
        }
        // Защитники и опорник опускаются глубже, когда мяч у их ворот.
        if (const {'CB', 'LB', 'RB', 'DM'}.contains(p.slot)) {
          x -= 0.025 * _clamp(0.45 - ball.x, 0.0, 0.4);
        }
        final n = _stablePlayerNoise(p.player.id, 4);
        y += (n - 0.5) * 0.025;
        // Защитники и опорник перекрывают створ: смещаются на линию
        // между мячом и своими воротами (x = 0, y = 0.5).
        if (const {'CB', 'DM'}.contains(p.slot)) {
          final laneX = _clamp(ball.x * 0.52, 0.055, 0.55);
          final laneY = 0.5 + (ball.y - 0.5) * 0.55;
          final side = p.slot == 'DM' ? 0.0 : (base.y < 0.5 ? -1.0 : 1.0);
          x = _clamp(x * 0.35 + laneX * 0.65, 0.055, 0.90);
          y = _clamp(y * 0.35 + laneY * 0.65 + side * 0.03, 0.08, 0.92);
        }
      }

      // Открывание под пас: в фазе владения игрок уходит от опекающего
      // соперника в сторону/вперёд, оставаясь адресатом для передачи.
      if (inPossession && opponents != null && opponents.isNotEmpty) {
        var nearDist = 0.14;
        PitchPoint? near;
        for (final op in opponents.values) {
          final dx = x - op.x;
          final dy = y - op.y;
          final d = sqrt(dx * dx + dy * dy);
          if (d < nearDist) {
            nearDist = d;
            near = op;
          }
        }
        if (near != null) {
          final dy = y - near.y;
          final side = dy.abs() > 1e-4
              ? (dy > 0 ? 1.0 : -1.0)
              : (_stablePlayerNoise('${p.player.id}:ev', 3) > 0.5 ? 1.0 : -1.0);
          final push = (0.14 - nearDist) * 0.85;
          x += push * 0.30;
          y += side * push;
        }
      }

      if (p.player.id == carrierId) {
        final target = carrierTarget ?? ball;
        x = target.x;
        y = target.y;
      } else if (p.slot != 'GK' && offsideCap != null && x > offsideCap) {
        // Атакующий полевой игрок не заходит за линию оффсайда.
        x = offsideCap;
      }

      result[p.player.id] = PitchPoint(
        _clamp(x, 0.06, p.player.id == carrierId ? 0.94 : 0.95),
        _clamp(y, 0.04, 0.96),
      );
    }
    return result;
  }

  static double _stablePlayerNoise(String playerId, int salt) {
    var h = (playerId.length * 131 + salt * 977) & 0x7fffffff;
    for (final unit in playerId.codeUnits) {
      h = (h * 33 + unit + salt * 17) & 0x7fffffff;
    }
    return (h % 1000) / 1000.0;
  }

  /// Перевод точки из атакующих координат команды в координаты показа
  /// (пользователь всегда атакует слева направо).
  PitchPoint _toDisplay({required bool ownerHome, required PitchPoint point}) {
    final ownerIsUser = ownerHome == userIsHome;
    if (ownerIsUser) return point;
    return PitchPoint(1.0 - point.x, 1.0 - point.y);
  }

  int get _currentMinute {
    if (_phase == MatchPhase.firstHalf) {
      return (min(_clock, 45 * 60) ~/ 60).clamp(0, 44) + 1;
    }
    final elapsed = (_clock - _firstHalfEnd).clamp(0, 45 * 60);
    return 45 + (elapsed ~/ 60).clamp(0, 44) + 1;
  }

  _StatsAccumulator _homeOrAway(bool home) => home ? _homeStats : _awayStats;

  // -------------------------------------------------------------------------
  // Итоговый отчёт
  // -------------------------------------------------------------------------

  MatchReport _buildReport() {
    final homePossessionSeconds = _homeStats.possessionSeconds;
    final awayPossessionSeconds = _awayStats.possessionSeconds;
    final total = homePossessionSeconds + awayPossessionSeconds;
    final rawHomeShare = total <= 0 ? 0.5 : homePossessionSeconds / total;
    final homePossessionPct = (rawHomeShare * 100).round().clamp(30, 70);
    final awayPossessionPct = 100 - homePossessionPct;

    MatchStats stats = MatchStats(
      homePossession: homePossessionPct,
      awayPossession: awayPossessionPct,
      homeShots: _homeStats.shots,
      awayShots: _awayStats.shots,
      homeShotsOnTarget: _homeStats.shotsOnTarget,
      awayShotsOnTarget: _awayStats.shotsOnTarget,
      homeCorners: _homeStats.corners,
      awayCorners: _awayStats.corners,
      homeFouls: _homeStats.fouls,
      awayFouls: _awayStats.fouls,
      homeYellowCards: _homeStats.yellow,
      awayYellowCards: _awayStats.yellow,
      homeRedCards: _homeStats.red,
      awayRedCards: _awayStats.red,
      homeInjuries: _homeStats.injuries,
      awayInjuries: _awayStats.injuries,
      homeXg: double.parse(_homeStats.xg.toStringAsFixed(2)),
      awayXg: double.parse(_awayStats.xg.toStringAsFixed(2)),
      homePasses: _homeStats.passes,
      awayPasses: _awayStats.passes,
      homeCompletedPasses: _homeStats.completedPasses,
      awayCompletedPasses: _awayStats.completedPasses,
      homeLongPasses: _homeStats.longPasses,
      awayLongPasses: _awayStats.longPasses,
      homeCompletedLongPasses: _homeStats.completedLongPasses,
      awayCompletedLongPasses: _awayStats.completedLongPasses,
      homeDribbles: _homeStats.dribbles,
      awayDribbles: _awayStats.dribbles,
      homeSuccessfulDribbles: _homeStats.successfulDribbles,
      awaySuccessfulDribbles: _awayStats.successfulDribbles,
      homeInterceptions: _homeStats.interceptions,
      awayInterceptions: _awayStats.interceptions,
    );

    final ratings = <String, double>{};
    String? motmId;
    var best = -1.0;

    void rateTeam(_TeamState team, int goalsFor, int goalsAgainst) {
      final resultBonus = goalsFor > goalsAgainst ? 0.4 : (goalsFor == goalsAgainst ? 0.0 : -0.35);
      for (final p in team.players) {
        var value = 6.2 + resultBonus;
        value += p.goals * 1.1;
        value += p.assists * 0.55;
        value -= p.yellowCards * 0.2;
        value -= p.redCards * 1.2;
        if (p.slot == 'GK') {
          if (goalsAgainst == 0) value += 0.5;
          value -= goalsAgainst * 0.15;
        } else if (p.slot == 'CB' || p.slot == 'LB' || p.slot == 'RB') {
          if (goalsAgainst == 0) value += 0.3;
          value -= goalsAgainst * 0.08;
        }
        value += _ratingRng.nextDouble() * 0.8 - 0.35;
        final rating = (value.clamp(4.5, 9.9) * 10).round() / 10.0;
        ratings[p.player.id] = rating;
        if (rating > best) {
          best = rating;
          motmId = p.player.id;
        }
      }
    }

    rateTeam(_home, _home.goals, _away.goals);
    rateTeam(_away, _away.goals, _home.goals);

    final sortedEvents = List<MatchEvent>.of(_reportEvents)
      ..sort((a, b) {
        final byMinute = a.minute.compareTo(b.minute);
        if (byMinute != 0) return byMinute;
        return a.type.index.compareTo(b.type.index);
      });

    final motmName = motmId == null ? null : data.playerById(motmId!)?.shortName;
    final userOutfield = _userTeam.players.where((p) => p.active && p.slot != 'GK').toList();
    final userEndEnergy = userOutfield.isEmpty
        ? null
        : userOutfield.fold<double>(0, (sum, p) => sum + p.energy) / userOutfield.length;
    final review = MatchReviewBuilder.build(
      data: data,
      userClubId: state.clubId,
      userIsHome: userIsHome,
      stats: stats,
      userChanges: _changes,
      opponentChanges: _opponentChanges,
      assistantMessages: assistant.messages,
      motmPlayerName: motmName,
      homeMetrics: _homeStats.toMetrics(homeClub.id, _home.goals),
      awayMetrics: _awayStats.toMetrics(awayClub.id, _away.goals),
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
      events: List<MatchEvent>.unmodifiable(sortedEvents),
      stats: stats,
      ratings: Map<String, double>.unmodifiable(ratings),
      homeLineup: List<String>.unmodifiable(_homeStarters),
      awayLineup: List<String>.unmodifiable(_awayStarters),
      motmPlayerId: motmId,
      motmPlayerName: motmName,
      detailed: true,
      review: review,
      expectation: expectation,
      attendance: MatchdayEngine.attendanceFor(
        data: data,
        state: state,
        homeClubId: homeClub.id,
        fixtureId: fixture.id,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Вспомогательные типы движка
// ---------------------------------------------------------------------------

/// Общее действие команды с мячом: пронести, короткий пас, длинный пас
/// или короткий откат назад под давлением.
enum BallAction { carry, shortPass, longPass, resetBack }

/// Чистые правила визуальной хореографии матча (доступны для тестов).
class MatchVisualRules {
  const MatchVisualRules._();

  /// Свободный путь — можно идти вперёд. Если на пути ровно один защитник,
  /// обыграть его можно только при достаточно хорошем дриблинге; двух и
  /// более соперников на пути не обыгрываем.
  static bool canBeatOneDefender({
    required double dribbleAbility,
    required int blockersOnPath,
    required double roll,
    double defenderAbility = 0.5,
  }) {
    if (blockersOnPath <= 0) return true;
    if (blockersOnPath != 1) return false;
    final defenderBonus = (defenderAbility.clamp(0.0, 1.0) - 0.5) * 0.25;
    return dribbleAbility >= 0.55 + roll.clamp(0.0, 1.0) * 0.12 + defenderBonus;
  }

  // Пороги открытости паса. Для длинной передачи требования строже:
  // линия должна быть свободнее, а адресат — один и без опеки.
  static const double shortLaneMin = 0.034;
  static const double shortReceiverMin = 0.040;
  static const double longLaneMin = 0.055;
  static const double longReceiverMin = 0.078;

  /// Пас разрешён, только если адресат открыт (опекающий не рядом) и линия
  /// передачи не перекрыта соперником. Для длинного паса пороги строже,
  /// допуск чуть шире только для разрезающих передач по указанию тренера.
  static bool isPassOpen({
    required double laneClearance,
    required double receiverOpenness,
    required bool longPass,
    double tolerance = 0.0,
  }) {
    final laneMin = (longPass ? longLaneMin : shortLaneMin) - tolerance;
    final openMin = (longPass ? longReceiverMin : shortReceiverMin) - tolerance;
    return laneClearance >= laneMin && receiverOpenness >= openMin;
  }

  /// Оценка риска перехвата передачи (0 — свободно, 1 — максимальный риск).
  /// Учитывает запас по линии, дистанцию до опекающего адресата, длину
  /// полёта мяча и точность пасующего.
  static double passRisk({
    required double laneClearance,
    required double receiverOpenness,
    required bool longPass,
    required double distance,
    required double passerAbility,
    double tolerance = 0.0,
  }) {
    final laneMin = (longPass ? longLaneMin : shortLaneMin) - tolerance;
    final openMin = (longPass ? longReceiverMin : shortReceiverMin) - tolerance;
    final laneRatio = (laneClearance / max(0.001, laneMin)).clamp(0.0, 1.9).toDouble();
    final openRatio = (receiverOpenness / max(0.001, openMin)).clamp(0.0, 1.9).toDouble();
    final laneRisk = (1.0 - laneRatio / 1.4).clamp(0.0, 1.0).toDouble();
    final openRisk = (1.0 - openRatio / 1.4).clamp(0.0, 1.0).toDouble();
    final travel = (distance / (longPass ? 0.72 : 0.42)).clamp(0.0, 1.0).toDouble();
    final skill = passerAbility.clamp(0.0, 1.0) - 0.5;
    final raw = 0.50 * laneRisk + 0.38 * openRisk + 0.20 * travel - 0.22 * skill;
    return raw.clamp(0.0, 1.0).toDouble();
  }

  /// Шанс, что выполненная передача сорвётся и её перехватят. Растёт
  /// квадратично от риска: безопасные передачи почти не теряются.
  static double passFailureChance(double risk) {
    final r = risk.clamp(0.0, 1.0).toDouble();
    return (r * r * 0.20).clamp(0.0, 0.25).toDouble();
  }

  /// Пас назад — только крайний вариант: если есть открытый партнёр впереди,
  /// мяч назад не отдаём (в любой трети поля).
  static bool backwardPassAllowed({
    required double attackingProgress,
    required bool hasViableForward,
    required bool backward,
  }) {
    if (!backward) return true;
    return !hasViableForward;
  }

  /// Единое правило команды: цель — забить и продвинуть мяч к чужим воротам.
  ///
  /// 1. Если впереди свободно и соперник не мешает — вести мяч самому.
  /// 2. Если путь перекрыт или соперник близко — короткий пас ближайшему
  ///    открытому партнёру (при длинном стиле паса — длинная передача вперёд).
  /// 3. Если короткого открытого паса нет — длинный пас вперёд, если он
  ///    доступен и разрешён стилем.
  /// 4. Если впереди всё перекрыто — короткий откат назад/поперёк, а не
  ///    пас через полполя.
  static BallAction decideBallAction({
    required bool canCarry,
    required bool pathBlocked,
    required bool underPressure,
    required bool hasShortOpenPass,
    required bool hasLongOpenPass,
    required bool hasResetOption,
    required int passingStyle,
    bool dribbleMore = false,
    bool preferPass = false,
  }) {
    if (!canCarry) {
      if (passingStyle >= 2 && hasLongOpenPass) return BallAction.longPass;
      if (hasShortOpenPass) return BallAction.shortPass;
      if (hasLongOpenPass) return BallAction.longPass;
      if (hasResetOption) return BallAction.resetBack;
      return BallAction.carry;
    }
    if (!pathBlocked && !underPressure) {
      // Свободное пространство впереди — ведём мяч. Но если есть открытый
      // прогрессивный партнёр и пас безопасен, точная передача быстрее
      // продвигает атаку; указание dribbleMore оставляет приоритет ведению.
      if (dribbleMore || !preferPass) return BallAction.carry;
    }
    // Указание «чаще идти в обыгрыш»: если соперник рядом, но путь не
    // перекрыт, игрок может продолжить проход с изменением траектории.
    if (dribbleMore && !pathBlocked) return BallAction.carry;
    if (passingStyle >= 2 && hasLongOpenPass) return BallAction.longPass;
    if (hasShortOpenPass) return BallAction.shortPass;
    if (hasLongOpenPass) return BallAction.longPass;
    if (hasResetOption) return BallAction.resetBack;
    // Все передачи перекрыты — не врезаемся в соперника, а меняем траекторию.
    return BallAction.carry;
  }

  /// Линия оффсайда в атакующих координатах команды (чужие ворота — x = 1).
  /// Учитываются центральная линия, линия мяча и предпоследний соперник
  /// (включая вратаря): атакующий не должен заходить за эту линию.
  static double offsideLine({
    required double ballX,
    required Iterable<double> opponentXs,
    double margin = 0.012,
  }) {
    final sorted = opponentXs.toList()..sort((a, b) => b.compareTo(a));
    final secondLast = sorted.length >= 2
        ? sorted[1]
        : (sorted.isNotEmpty ? sorted.first : 0.5);
    final raw = max(max(0.5, ballX), secondLast);
    return max(0.5, raw - margin).clamp(0.0, 0.95).toDouble();
  }

  /// Позиционная вероятность удара: зона, угол, свободность линии до ворот,
  /// завершение и дальние удары. Возвращает 0..1.
  static double shotChance({
    required double attackingProgress,
    required double y,
    required double laneClearance,
    required double finishing,
    required double longShots,
    bool shootMore = false,
  }) {
    if (attackingProgress < 0.72) return 0.0;
    final range = ((attackingProgress - 0.72) / 0.18).clamp(0.0, 1.0).toDouble();
    final central = (1.0 - ((y - 0.5).abs() / 0.36)).clamp(0.0, 1.0).toDouble();
    final lane = ((laneClearance - 0.015) / 0.055).clamp(0.0, 1.0).toDouble();
    final skill = (((finishing + longShots) / 2.0) / 100.0).clamp(0.0, 1.0).toDouble();
    var value = range * (0.42 + 0.58 * central) * (0.33 + 0.67 * lane) * (0.75 + 0.35 * skill);
    if (shootMore) value *= 1.25;
    return value.clamp(0.0, 1.0).toDouble();
  }

  /// Решение бить сейчас: один на один / свободный створ в штрафной или
  /// достаточно высокий позиционный шанс удара без близкого защитника.
  static bool shouldShootNow({
    required double attackingProgress,
    required double y,
    required double laneClearance,
    required double nearestDefenderDistance,
    required double finishing,
    required double longShots,
    bool shootMore = false,
  }) {
    final central = y >= 0.18 && y <= 0.82;
    if (attackingProgress >= 0.86 && central) {
      if (laneClearance >= 0.10 && nearestDefenderDistance >= 0.09) return true;
      if (laneClearance >= 0.16 && nearestDefenderDistance >= 0.04) return true;
    }
    final chance = shotChance(
      attackingProgress: attackingProgress,
      y: y,
      laneClearance: laneClearance,
      finishing: finishing,
      longShots: longShots,
      shootMore: shootMore,
    );
    if (chance >= 0.62 && nearestDefenderDistance >= 0.09) return true;
    return attackingProgress >= 0.80 &&
        y >= 0.20 &&
        y <= 0.80 &&
        laneClearance >= 0.10 &&
        nearestDefenderDistance >= 0.09;
  }

  /// Вероятность того, что защитник накрывает удар на линии.
  static double shotBlockChance({
    required double laneClearance,
    required double defenderAbility,
    required double shooterDistance,
  }) {
    final proximity = (1.0 - laneClearance / 0.15).clamp(0.0, 1.0).toDouble();
    if (proximity <= 0.0) return 0.0;
    final range = (0.70 + 0.30 * ((shooterDistance - 0.10) / 0.25).clamp(0.0, 1.0)).toDouble();
    final skill = 0.75 + 0.45 * defenderAbility.clamp(0.0, 1.0);
    final cover = pow(proximity, 1.5).toDouble();
    return (cover * 0.72 * range * skill).clamp(0.0, 0.82).toDouble();
  }
}

enum _PassBand { any, shortForwardOrSide, longForward, resetBack }

class _PassCandidate {
  const _PassCandidate({
    required this.player,
    required this.cost,
    required this.backward,
    required this.longPass,
    required this.open,
    this.risk = 0.0,
  });

  final _TeamPlayer player;
  final double cost;
  final bool backward;
  final bool longPass;
  final bool open;
  final double risk;
}

enum _BeatOutcome { goal, shotSaved, shotBlocked, shotMissed, entryTurnover, turnover, foul }

enum _ActionRole { carrier, receiver, shooter, creator, defender }

class _StatsAccumulator {
  double possessionSeconds = 0;
  int possessions = 0;
  int turnoversOwnThird = 0;
  int shots = 0;
  int shotsOnTarget = 0;
  int corners = 0;
  int fouls = 0;
  int yellow = 0;
  int red = 0;
  int injuries = 0;
  double xg = 0;
  int passes = 0;
  int completedPasses = 0;
  int longPasses = 0;
  int completedLongPasses = 0;
  int dribbles = 0;
  int successfulDribbles = 0;
  int interceptions = 0;
  final Map<PitchChannel, int> finalThirdEntriesByChannel = {};
  final Map<PitchChannel, int> shotsByChannel = {};

  int corridorEntries(int corridor) {
    switch (corridor) {
      case 0:
        return (finalThirdEntriesByChannel[PitchChannel.leftFlank] ?? 0) +
            (finalThirdEntriesByChannel[PitchChannel.leftHalfSpace] ?? 0);
      case 2:
        return (finalThirdEntriesByChannel[PitchChannel.rightFlank] ?? 0) +
            (finalThirdEntriesByChannel[PitchChannel.rightHalfSpace] ?? 0);
      default:
        return finalThirdEntriesByChannel[PitchChannel.center] ?? 0;
    }
  }

  TeamLiveMetrics toMetrics(String clubId, int goals) => TeamLiveMetrics(
        clubId: clubId,
        possessionSeconds: possessionSeconds,
        possessions: possessions,
        turnoversOwnThird: turnoversOwnThird,
        finalThirdEntriesByChannel: Map<PitchChannel, int>.unmodifiable(finalThirdEntriesByChannel),
        shotsByChannel: Map<PitchChannel, int>.unmodifiable(shotsByChannel),
        shots: shots,
        shotsOnTarget: shotsOnTarget,
        goals: goals,
        corners: corners,
        fouls: fouls,
        yellowCards: yellow,
        redCards: red,
        injuries: injuries,
        xg: xg,
        passes: passes,
        completedPasses: completedPasses,
        longPasses: longPasses,
        completedLongPasses: completedLongPasses,
        dribbles: dribbles,
        successfulDribbles: successfulDribbles,
        interceptions: interceptions,
      );
}

class _AppliedSub {
  _AppliedSub({required this.outPlayer, required this.inPlayer, required this.slot});

  final Player outPlayer;
  final Player inPlayer;
  final String slot;

  MatchSubstitution get publicSwap => MatchSubstitution(outPlayerId: outPlayer.id, inPlayerId: inPlayer.id);
}

class _OrderResult {
  _OrderResult({required this.changes, required this.substitutions});

  final List<String> changes;
  final List<_AppliedSub> substitutions;

  bool get isEmpty => changes.isEmpty && substitutions.isEmpty;
}

class _TeamPlayer {
  _TeamPlayer({
    required this.player,
    required this.slotIndex,
    required this.slot,
    required this.duty,
    required this.instructions,
    required this.familiarity,
    required this.conditionFactor,
    required this.energy,
    required this.started,
  });

  final Player player;
  int slotIndex;
  String slot;
  PlayerDuty duty;
  List<PlayerInstruction> instructions;
  double familiarity;
  final double conditionFactor;
  double energy;
  final bool started;
  bool onPitch = true;
  bool sentOff = false;
  bool injured = false;
  int yellowCards = 0;
  int redCards = 0;
  int goals = 0;
  int assists = 0;

  bool get active => onPitch && !sentOff && !injured;
}

class _BenchPlayer {
  _BenchPlayer({required this.player, required this.conditionFactor});

  final Player player;
  final double conditionFactor;
  bool used = false;
}

class _TeamState {
  _TeamState({
    required this.club,
    required this.isUser,
    required this.formation,
    required this.mentality,
    required this.pressing,
    required this.tempo,
    required this.width,
    required this.passingStyle,
    required this.defensiveLine,
    required this.attackFocus,
    required this.players,
    required this.bench,
  });

  final Club club;
  final bool isUser;
  String formation;
  String mentality;
  int pressing;
  int tempo;
  int width;
  int passingStyle;
  int defensiveLine;
  String attackFocus;
  final List<_TeamPlayer> players;
  final List<_BenchPlayer> bench;
  int subsMade = 0;
  int goals = 0;

  static _TeamState fromResolved({
    required Club club,
    required bool isUser,
    required ResolvedTacticalPlan resolved,
    required CareerState state,
  }) {
    final players = <_TeamPlayer>[];
    for (final slot in resolved.slots) {
      players.add(_TeamPlayer(
        player: slot.player,
        slotIndex: slot.index,
        slot: slot.slot,
        duty: slot.duty,
        instructions: List<PlayerInstruction>.of(slot.instructions),
        familiarity: slot.familiarity,
        conditionFactor: slot.conditionFactor,
        energy: _startEnergy(state, slot.player.id),
        started: true,
      ));
    }
    final bench = <_BenchPlayer>[
      for (final p in resolved.bench)
        _BenchPlayer(player: p, conditionFactor: _careerCondition(state.players[p.id])),
    ];
    final plan = resolved.plan;
    return _TeamState(
      club: club,
      isUser: isUser,
      formation: resolved.formation,
      mentality: plan.mentality,
      pressing: plan.pressing,
      tempo: plan.tempo,
      width: plan.width,
      passingStyle: plan.passingStyle,
      defensiveLine: plan.defensiveLine,
      attackFocus: plan.attackFocus,
      players: players,
      bench: bench,
    );
  }

  List<_TeamPlayer> get activePlayers {
    final list = players.where((p) => p.active).toList()
      ..sort((a, b) => a.slotIndex.compareTo(b.slotIndex));
    return list;
  }

  _TeamPlayer? playerById(String id) {
    for (final p in players) {
      if (p.player.id == id && p.active) return p;
    }
    return null;
  }

  _BenchPlayer? bestBenchForSlot(String slot) {
    _BenchPlayer? best;
    var bestScore = double.negativeInfinity;
    for (final b in bench) {
      if (b.used) continue;
      final familiarity = slotFamiliarity(positions: b.player.positions, primaryPosition: b.player.primaryPosition, slot: slot);
      final score = familiarity * 50.0 + ratingForSlot(b.player, slot) * 0.4 + b.player.overall * 0.2;
      if (score > bestScore) {
        bestScore = score;
        best = b;
      }
    }
    return best;
  }

  _TeamPlayer? substitute(_TeamPlayer out, _BenchPlayer inBench) {
    if (subsMade >= 5 || inBench.used || out.sentOff || (!out.onPitch && !out.injured)) return null;
    inBench.used = true;
    subsMade++;
    final incoming = _TeamPlayer(
      player: inBench.player,
      slotIndex: out.slotIndex,
      slot: out.slot,
      duty: defaultDutyForSlot(out.slot),
      instructions: const [],
      familiarity: slotFamiliarity(positions: inBench.player.positions, primaryPosition: inBench.player.primaryPosition, slot: out.slot),
      conditionFactor: inBench.conditionFactor,
      energy: 100.0,
      started: false,
    );
    out.onPitch = false;
    players.add(incoming);
    return incoming;
  }

  _TeamPlayer? substitutionPlayerById(String id) {
    for (final p in players) {
      if (p.player.id != id) continue;
      if (p.active || (p.injured && p.onPitch && !p.sentOff)) return p;
    }
    return null;
  }

  _OrderResult applyOrders(CoachOrders orders) {
    final changes = <String>[];
    final appliedSubs = <_AppliedSub>[];

    // 1. Схема.
    if (orders.formation != null && formationSlots.containsKey(orders.formation) && orders.formation != formation) {
      _remapFormation(orders.formation!);
      formation = orders.formation!;
      changes.add('схема: $formation');
    }

    // 2. Командные установки.
    if (orders.mentality != null && mentalityKeys.contains(orders.mentality) && orders.mentality != mentality) {
      mentality = orders.mentality!;
      changes.add('ментальность: ${mentalityLabelsRu[mentality] ?? mentality}');
    }
    if (orders.pressing != null && orders.pressing != pressing) {
      pressing = orders.pressing!.clamp(0, 2);
      changes.add('прессинг: ${pressingLabelsRu[pressing]}');
    }
    if (orders.tempo != null && orders.tempo != tempo) {
      tempo = orders.tempo!.clamp(0, 2);
      changes.add('темп: ${tempoLabelsRu[tempo]}');
    }
    if (orders.width != null && orders.width != width) {
      width = orders.width!.clamp(0, 2);
      changes.add('ширина: ${widthLabelsRu[width]}');
    }
    if (orders.passingStyle != null && orders.passingStyle != passingStyle) {
      passingStyle = orders.passingStyle!.clamp(0, 2);
      changes.add('стиль паса: ${passingStyleLabelsRu[passingStyle]}');
    }
    if (orders.defensiveLine != null && orders.defensiveLine != defensiveLine) {
      defensiveLine = orders.defensiveLine!.clamp(0, 2);
      changes.add('линия обороны: ${defensiveLineLabelsRu[defensiveLine]}');
    }
    if (orders.attackFocus != null && attackFocusKeys.contains(orders.attackFocus) && orders.attackFocus != attackFocus) {
      attackFocus = orders.attackFocus!;
      changes.add('акцент атаки: ${attackFocusLabelsRu[attackFocus]}');
    }

    // 3. Замены.
    for (final swap in orders.substitutions) {
      if (subsMade >= 5) break;
      final out = substitutionPlayerById(swap.outPlayerId);
      if (out == null) continue;
      _BenchPlayer? inBench;
      for (final b in bench) {
        if (!b.used && b.player.id == swap.inPlayerId) {
          inBench = b;
          break;
        }
      }
      if (inBench == null) continue;
      final incoming = substitute(out, inBench);
      if (incoming == null) continue;
      appliedSubs.add(_AppliedSub(outPlayer: out.player, inPlayer: incoming.player, slot: incoming.slot));
    }

    // 4. Роли и индивидуальные указания (в том числе для вышедших на замену).
    if (orders.playerDuties != null) {
      for (final entry in orders.playerDuties!.entries) {
        final p = playerById(entry.key);
        if (p == null || p.duty == entry.value) continue;
        p.duty = entry.value;
        changes.add('роль ${p.player.shortName}: ${entry.value.label.toLowerCase()}');
      }
    }
    if (orders.playerInstructions != null) {
      for (final entry in orders.playerInstructions!.entries) {
        final p = playerById(entry.key);
        if (p == null) continue;
        final limit = instructionLimitForSlot(p.slot);
        final cleaned = <PlayerInstruction>[];
        final seen = <String>{};
        for (final item in entry.value) {
          if (cleaned.length >= limit) break;
          if (!item.isValid || !item.type.isAllowedForSlot(p.slot)) continue;
          if (item.type == IndividualInstruction.manMark && item.targetPlayerId == p.player.id) continue;
          final signature = '${item.type.key}|${item.targetPlayerId ?? ''}|${item.value ?? ''}';
          if (seen.add(signature)) cleaned.add(item);
        }
        p.instructions = cleaned;
        changes.add(
          cleaned.isEmpty
              ? 'указания ${p.player.shortName}: сняты'
              : 'указания ${p.player.shortName}: ${cleaned.map((e) => e.displayLabel).join(', ')}',
        );
      }
    }

    return _OrderResult(changes: changes, substitutions: appliedSubs);
  }

  void _remapFormation(String newFormation) {
    final newSlots = formationSlots[newFormation]!;
    final active = activePlayers;
    final used = <String>{};
    for (var i = 0; i < newSlots.length; i++) {
      final slot = newSlots[i];
      _TeamPlayer? best;
      var bestScore = double.negativeInfinity;
      for (final p in active) {
        if (used.contains(p.player.id)) continue;
        final familiarity = slotFamiliarity(positions: p.player.positions, primaryPosition: p.player.primaryPosition, slot: slot);
        final score = familiarity * 100.0 + ratingForSlot(p.player, slot) * 0.35;
        if (score > bestScore) {
          bestScore = score;
          best = p;
        }
      }
      if (best == null) break;
      used.add(best.player.id);
      best.slotIndex = i;
      best.slot = slot;
      best.familiarity = slotFamiliarity(positions: best.player.positions, primaryPosition: best.player.primaryPosition, slot: slot);
    }
  }

  ResolvedTacticalPlan toResolved() {
    final active = activePlayers;
    return ResolvedTacticalPlan(
      plan: toPlan(),
      clubId: club.id,
      slots: List<ResolvedSlot>.unmodifiable([
        for (final p in active)
          ResolvedSlot(
            index: p.slotIndex,
            slot: p.slot,
            player: p.player,
            duty: p.duty,
            instructions: List<PlayerInstruction>.unmodifiable(_effectiveInstructions(p)),
            familiarity: p.familiarity,
            conditionFactor: p.conditionFactor,
            energyFactor: _energyFactor(p.energy),
          ),
      ]),
      bench: const [],
      autoFilled: false,
    );
  }

  TacticalPlan toPlan() => TacticalPlan(
        formation: formation,
        lineup: activePlayers.map((p) => p.player.id).toList(growable: false),
        bench: [for (final b in bench) if (!b.used) b.player.id],
        mentality: mentality,
        pressing: pressing,
        tempo: tempo,
        width: width,
        passingStyle: passingStyle,
        defensiveLine: defensiveLine,
        attackFocus: attackFocus,
        playerDuties: {for (final p in activePlayers) p.player.id: p.duty},
        playerInstructions: {
          for (final p in activePlayers)
            if (_effectiveInstructions(p).isNotEmpty) p.player.id: _effectiveInstructions(p),
        },
      );

  List<MatchPlayerInfo> playerInfos() => [
        for (final p in activePlayers)
          MatchPlayerInfo(
            playerId: p.player.id,
            name: p.player.name,
            shortName: p.player.shortName,
            squadNumber: p.player.squadNumber,
            positionGroup: p.player.positionGroup,
            slot: p.slot,
            slotIndex: p.slotIndex,
            energy: p.energy,
            yellowCards: p.yellowCards,
            sentOff: p.sentOff,
            injured: p.injured,
            duty: p.duty,
          ),
      ];

  List<MatchPlayerInfo> inactiveInfos() => [
        for (final p in players)
          if (p.injured && p.onPitch && !p.sentOff && !p.active)
            MatchPlayerInfo(
              playerId: p.player.id,
              name: p.player.name,
              shortName: p.player.shortName,
              squadNumber: p.player.squadNumber,
              positionGroup: p.player.positionGroup,
              slot: p.slot,
              slotIndex: p.slotIndex,
              energy: p.energy,
              yellowCards: p.yellowCards,
              sentOff: p.sentOff,
              injured: p.injured,
              duty: p.duty,
            ),
      ];

  List<MatchBenchInfo> benchInfos() => [
        for (final b in bench)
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
}

List<PlayerInstruction> _effectiveInstructions(_TeamPlayer p) {
  final limit = instructionLimitForSlot(p.slot);
  final result = <PlayerInstruction>[];
  for (final item in p.instructions) {
    if (result.length >= limit) break;
    if (!item.isValid || !item.type.isAllowedForSlot(p.slot)) continue;
    result.add(item);
  }
  return result;
}

double _careerCondition(PlayerState? ps) {
  if (ps == null) return 1.0;
  final fitness = ps.fitness.clamp(0.0, 100.0) / 100.0;
  final morale = ((ps.morale - 65.0) / 35.0).clamp(-1.0, 1.0);
  final form = ps.form.clamp(-1.0, 1.0);
  return (0.88 + 0.12 * fitness + 0.035 * morale + 0.02 * form).clamp(0.80, 1.07).toDouble();
}

double _startEnergy(CareerState state, String playerId) {
  final ps = state.players[playerId];
  if (ps == null) return 100;
  final fitness = ps.fitness.clamp(0.0, 100.0);
  return (62.0 + 0.38 * fitness).clamp(62.0, 100.0).toDouble();
}

double _energyFactor(double energy) => (0.75 + 0.25 * (energy.clamp(0.0, 100.0) / 100.0)).toDouble();

String _channelPrepositional(PitchChannel channel) => switch (channel) {
      PitchChannel.leftFlank => 'на левом фланге',
      PitchChannel.leftHalfSpace => 'в левом полуфланге',
      PitchChannel.center => 'в центре',
      PitchChannel.rightHalfSpace => 'в правом полуфланге',
      PitchChannel.rightFlank => 'на правом фланге',
    };

double _clamp(double value, double low, double high) => value < low ? low : (value > high ? high : value);
