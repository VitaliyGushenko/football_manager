import 'dart:math';

import '../analysis/assistant_engine.dart';
import '../analysis/match_review.dart';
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
import 'match_engine.dart';

/// Потоковый детальный матч: каждый такт рассчитывается по текущему состоянию,
/// поэтому изменения тренера влияют только на будущее и не пересчитывают прошлое.
///
/// Один экземпляр ведёт один матч. Методы синхронные и детерминированные: сид
/// карьеры + фикстура + последовательность действий дают одинаковый матч.
class MatchSession {
  MatchSession({
    required this.data,
    required this.state,
    required this.fixture,
    TacticalPlan? userPlan,
    TacticalPlan? opponentPlan,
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
  late final Club homeClub;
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

  bool get userIsHome => _home.isUser;
  Club get userClub => _home.isUser ? homeClub : awayClub;
  Club get opponentClub => _home.isUser ? awayClub : homeClub;
  MatchPhase get phase => _phase;
  int get clockSeconds => _clock;
  int get homeScore => _home.goals;
  int get awayScore => _away.goals;
  MatchReport? get report => _report;
  List<MatchChangeRecord> get changes => List<MatchChangeRecord>.unmodifiable(_changes);
  List<MatchChangeRecord> get opponentChanges => List<MatchChangeRecord>.unmodifiable(_opponentChanges);
  List<MatchEvent> get reportEvents => List<MatchEvent>.unmodifiable(_reportEvents);
  List<AssistantMessage> get assistantMessages => assistant.messages;
  AssistantRecommendation? get activeAssistantAlert => assistant.activeAlert;
  AssistantEvaluationInfo? get pendingAssistantEvaluation => assistant.pendingEvaluation;
  int get assistantUnreadCount => assistant.unreadCount;

  void markAssistantRead() => assistant.markAllRead();

  void dismissAssistantAlert() => assistant.dismissActiveAlert(_currentMinute);

  /// Ставит в очередь действие, выбранное из карточки помощника.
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
  int get firstHalfStoppageSeconds => _firstHalfStoppage;
  int get secondHalfStoppageSeconds => _secondHalfStoppage;

  /// Текущий тактический план пользователя (с учётом всех применённых изменений).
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

  String get displayClock => clockLabelForInternal(_clock);

  /// Подпись времени на такте при прогрессе 0..1.
  ///
  /// У перерыва и второго тайма одно и то же внутреннее время, но разные
  /// подписи: `45+2:10` на свистке и `45:00` на старте второго тайма.
  String clockLabelAt(MatchBeat beat, double progress) {
    final second = beat.secondAt(progress);
    final secondHalf = beat.kind == BeatKind.fulltime ||
        (beat.kind != BeatKind.halftime && beat.startSecond >= _firstHalfEnd);
    return _clockLabel(second, secondHalf: secondHalf);
  }

  /// Ставит изменения тренера в очередь. Они вступят в силу перед следующим тактом.
  void queueOrders(CoachOrders orders) {
    if (orders.isEmpty || _phase == MatchPhase.finished) return;
    _pendingOrders.add(orders);
  }

  /// Текущий снимок для интерфейса.
  MatchSnapshot get snapshot => MatchSnapshot(
        phase: _phase,
        clockSeconds: _clock,
        homeScore: _home.goals,
        awayScore: _away.goals,
        homePlayers: _home.playerInfos(),
        awayPlayers: _away.playerInfos(),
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
        final text = 'Замена: ${sub.outPlayer.shortName} → ${sub.inPlayer.shortName} (${_userTeam.club.shortName})';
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
            final text = 'Замена (${opp.club.shortName}): ${sub.outPlayer.shortName} → ${sub.inPlayer.shortName}';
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
    final text = 'Перерыв: ${homeClub.name} ${_home.goals}–${_away.goals} ${awayClub.name}';
    final minute = 45;
    _reportEvents.add(MatchEvent(minute: minute, type: MatchEventType.halftime, text: "45' $text"));
    return _staticBeat(
      kind: BeatKind.halftime,
      events: [BeatEvent(offset: 0, type: BeatEventType.halftime, text: text, important: true)],
    );
  }

  MatchBeat _finishMatchBeat() {
    _phase = MatchPhase.finished;
    _beatIndex++;
    final text = 'Финальный свисток! ${homeClub.name} ${_home.goals}–${_away.goals} ${awayClub.name}';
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

    final events = <BeatEvent>[..._startupEvents];
    _startupEvents.clear();
    final wasKickoff = _forceKickoff || fromHalfTime;
    if (wasKickoff) {
      events.add(BeatEvent(
        offset: 0.01,
        type: BeatEventType.kickoff,
        text: fromHalfTime ? 'Второй тайм начался!' : 'Свисток! Матч начался.',
        important: true,
      ));
    }

    final pEntry = _clamp(attackRates.finalThirdEntries / max(1.0, attackRates.expectedPossessions), 0.04, 0.85);
    final pShot = min(pEntry, _clamp(attackRates.shots / max(1.0, attackRates.expectedPossessions), 0.01, 0.80));
    final roll = _rng.nextDouble();
    final wantShot = roll < pShot;
    final wantEntry = !wantShot && roll < pEntry;

    final eventsExtra = <BeatEvent>[];
    var outcome = _BeatOutcome.turnover;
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

    void track(String playerId, List<BallKeyframe> intermediates, PitchPoint end) {
      final start = startDisplay[playerId];
      if (start == null) return;
      endOverrides[playerId] = end;
      displayTracks[playerId] = [
        BallKeyframe(0.0, start.x, start.y),
        ...intermediates.where((k) => k.offset > 0.0 && k.offset < 1.0),
        BallKeyframe(1.0, end.x, end.y),
      ];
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

    if (wantShot) {
      primaryKind = BeatKind.shot;
      shotZone = pickZone(attackRates.zoneShots, where: (z) => z.third == PitchThird.finalThird);
      final stats = _homeOrAway(homePossesses);
      stats.finalThirdEntriesByChannel.update(shotZone.channel, (v) => v + 1, ifAbsent: () => 1);
      stats.shotsByChannel.update(shotZone.channel, (v) => v + 1, ifAbsent: () => 1);
      final sampledTargetOwn = jitteredCenter(shotZone, xJitter: 0.035, yJitter: 0.05);
      final sampledTargetDisplay = _toDisplay(ownerHome: homePossesses, point: sampledTargetOwn);
      // Случайные выборы прежнего движка сохраняем ради потока RNG.
      final randomShooter = _pickPlayer(attackTeam, shotZone, _ActionRole.shooter, excludeId: carrier.player.id);
      final randomAssist = _pickPlayer(attackTeam, shotZone, _ActionRole.creator, excludeIds: {randomShooter.player.id});
      final shooter = _selectAttacker(
            attackTeam,
            carrier.player.id,
            sampledTargetDisplay,
            startDisplay,
            exclude: {carrier.player.id},
            attackersOnly: true,
          ) ??
          randomShooter;
      final assist = _selectAttacker(
            attackTeam,
            carrier.player.id,
            sampledTargetDisplay,
            startDisplay,
            exclude: {carrier.player.id, shooter.player.id},
            attackersOnly: true,
          ) ??
          randomAssist;
      final keeper = _pickGoalkeeper(defendTeam);
      final shooterStart = startDisplay[shooter.player.id] ?? sampledTargetDisplay;
      final shooterEnd = _stepToward(shooterStart, sampledTargetDisplay, 0.14);
      final carrierSupportEnd = _stepToward(carrierStart, shooterEnd, 0.035);
      final zoneShots = attackRates.zoneShots[shotZone.id] ?? 0;
      final zoneXg = attackRates.zoneXg[shotZone.id] ?? 0;
      shotXg = zoneShots > 0.01 ? _clamp(zoneXg / zoneShots, 0.02, 0.55) : _clamp(attackRates.xgPerShot, 0.02, 0.55);
      final pGoal = _clamp(zoneXg > 0.001 && zoneShots > 0.01 ? zoneXg / zoneShots : attackRates.xg / max(0.1, attackRates.shots), 0.02, 0.45);
      final pOnTarget = _clamp(attackRates.shotsOnTarget / max(0.1, attackRates.shots), 0.20, 0.80);

      eventsExtra.add(BeatEvent(
        offset: 0.22,
        type: BeatEventType.entry,
        text: '${carrier.player.shortName} (${attackTeam.club.shortName}) находит ${shooter.player.shortName} ${_channelPrepositional(shotZone.channel)} — атака выходит в финальную треть.',
        clubId: attackTeam.club.id,
        playerId: carrier.player.id,
        playerName: carrier.player.shortName,
      ));

      final goalRoll = _rng.nextDouble();
      final onTargetRoll = _rng.nextDouble();
      PitchPoint? goalMouthOwn;
      if (goalRoll < pGoal) {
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
          text: hasAssist
              ? 'ГОЛ! ${shooter.player.shortName} (${attackTeam.club.shortName}) — мяч в сетке! Ассист — ${assist.player.shortName}. Счёт ${_home.goals}:${_away.goals}.'
              : 'ГОЛ! ${shooter.player.shortName} (${attackTeam.club.shortName}) — мяч в сетке! Счёт ${_home.goals}:${_away.goals}.',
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
          text: '${shooter.player.shortName} бьёт ${_zonePhrase(shotZone)} — ${keeper.player.shortName} спасает!',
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
            text: 'Угловой у ворот ${defendTeam.club.shortName}.',
            clubId: attackTeam.club.id,
          ));
        }
      } else if (_rng.nextDouble() < 0.35) {
        outcome = _BeatOutcome.shotBlocked;
        primaryKind = BeatKind.shot;
        goalMouthOwn = PitchPoint(0.95, 0.38 + _rng.nextDouble() * 0.24);
        final randomBlocker = _pickPlayer(defendTeam, shotZone, _ActionRole.defender);
        final impactDisplay = _toDisplay(ownerHome: homePossesses, point: goalMouthOwn);
        final blocker = _nearestOutfieldDisplay(defendTeam, startDisplay, impactDisplay) ?? randomBlocker;
        eventsExtra.add(BeatEvent(
          offset: 0.86,
          type: BeatEventType.block,
          text: '${shooter.player.shortName} бьёт ${_zonePhrase(shotZone)} — ${blocker.player.shortName} успевает накрыть удар!',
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
          text: 'Мяч уходит на угловой к воротам ${defendTeam.club.shortName}.',
          clubId: attackTeam.club.id,
        ));
      } else {
        outcome = _BeatOutcome.shotMissed;
        primaryKind = BeatKind.shot;
        goalMouthOwn = PitchPoint(0.975, _rng.nextBool() ? 0.30 : 0.70);
        eventsExtra.add(BeatEvent(
          offset: 0.86,
          type: BeatEventType.miss,
          text: _rng.nextBool()
              ? '${shooter.player.shortName} бьёт ${_zonePhrase(shotZone)} — мяч проходит выше ворот!'
              : '${shooter.player.shortName} бьёт ${_zonePhrase(shotZone)} — рядом со штангой!',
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

      final pathBend = (_rng.nextDouble() - 0.5) * 0.10;
      nextPossessionHome = _nextHomeForOutcome(homePossesses, outcome);
      forceKickoffNext = outcome == _BeatOutcome.goal;
      final goalMouthDisplay = _toDisplay(ownerHome: homePossesses, point: goalMouthOwn);

      if (outcome == _BeatOutcome.goal) {
        ballPathDisplay = [
          ..._arcKeyframes(carrierStart, shooterEnd, 0.0, 0.42, pathBend * 0.7),
          ..._arcKeyframes(shooterEnd, goalMouthDisplay, 0.42, 1.0, pathBend * 0.3).skip(1),
        ];
        track(shooter.player.id, [BallKeyframe(0.42, shooterEnd.x, shooterEnd.y)], shooterEnd);
        track(carrier.player.id, [BallKeyframe(0.36, carrierSupportEnd.x, carrierSupportEnd.y)], carrierSupportEnd);
        endpointDisplay = goalMouthDisplay;
        nextCarrier = null;
      } else {
        final impactDisplay = _stepToward(goalMouthDisplay, shooterEnd, 0.035);
        final savePath = _arcKeyframes(shooterEnd, impactDisplay, 0.42, 0.80, pathBend * 0.25);
        if (nextPossessionHome == homePossesses) {
          final retainer = _nearestOutfieldDisplay(
                attackTeam,
                startDisplay,
                impactDisplay,
                exclude: {carrier.player.id},
              ) ??
              shooter;
          final retainerStart = startDisplay[retainer.player.id] ?? impactDisplay;
          final retainerEnd = retainer.player.id == shooter.player.id
              ? shooterEnd
              : _stepToward(retainerStart, impactDisplay, 0.09);
          ballPathDisplay = [
            ..._arcKeyframes(carrierStart, shooterEnd, 0.0, 0.42, pathBend * 0.7),
            ...savePath.skip(1),
            ..._arcKeyframes(impactDisplay, retainerEnd, 0.80, 1.0, pathBend * 0.35).skip(1),
          ];
          if (retainer.player.id == shooter.player.id) {
            track(shooter.player.id, [
              BallKeyframe(0.42, shooterEnd.x, shooterEnd.y),
              BallKeyframe(0.80, shooterEnd.x, shooterEnd.y),
            ], retainerEnd);
          } else {
            track(shooter.player.id, [
              BallKeyframe(0.42, shooterEnd.x, shooterEnd.y),
              BallKeyframe(0.88, shooterEnd.x, shooterEnd.y),
            ], shooterEnd);
            track(retainer.player.id, [BallKeyframe(0.84, retainerEnd.x, retainerEnd.y)], retainerEnd);
          }
          track(carrier.player.id, [BallKeyframe(0.36, carrierSupportEnd.x, carrierSupportEnd.y)], carrierSupportEnd);
          endpointDisplay = retainerEnd;
          nextCarrier = retainer;
        } else {
          // После сейва/промаха/блока мяч достаётся ближайшему защитнику
          // (вратарь не становится полевым распасовщиком следующего такта).
          final defender = _nearestOutfieldDisplay(defendTeam, startDisplay, impactDisplay) ?? keeper;
          final defenderStart = startDisplay[defender.player.id] ?? impactDisplay;
          final defenderEnd = _stepToward(defenderStart, impactDisplay, 0.075);
          ballPathDisplay = [
            ..._arcKeyframes(carrierStart, shooterEnd, 0.0, 0.42, pathBend * 0.7),
            ...savePath.skip(1),
            ..._arcKeyframes(impactDisplay, defenderEnd, 0.80, 1.0, pathBend * 0.25).skip(1),
          ];
          track(shooter.player.id, [
            BallKeyframe(0.42, shooterEnd.x, shooterEnd.y),
            BallKeyframe(0.88, shooterEnd.x, shooterEnd.y),
          ], shooterEnd);
          track(defender.player.id, [BallKeyframe(0.88, defenderEnd.x, defenderEnd.y)], defenderEnd);
          track(carrier.player.id, [BallKeyframe(0.36, carrierSupportEnd.x, carrierSupportEnd.y)], carrierSupportEnd);
          endpointDisplay = defenderEnd;
          nextCarrier = defender;
        }
      }
    } else if (wantEntry) {
      primaryKind = BeatKind.entry;
      final zone = pickZone(attackRates.zoneEntries, where: (z) => z.third == PitchThird.finalThird);
      _homeOrAway(homePossesses).finalThirdEntriesByChannel.update(zone.channel, (v) => v + 1, ifAbsent: () => 1);
      final sampledTargetOwn = jitteredCenter(zone, xJitter: 0.045, yJitter: 0.06);
      final sampledTargetDisplay = _toDisplay(ownerHome: homePossesses, point: sampledTargetOwn);
      final randomReceiver = _pickPlayer(attackTeam, zone, _ActionRole.receiver, excludeId: carrier.player.id);
      final randomTackler = _pickPlayer(defendTeam, zone, _ActionRole.defender);
      final receiver = _selectAttacker(
            attackTeam,
            carrier.player.id,
            sampledTargetDisplay,
            startDisplay,
            exclude: {carrier.player.id},
            attackersOnly: true,
          ) ??
          randomReceiver;
      final receiverStart = startDisplay[receiver.player.id] ?? sampledTargetDisplay;
      final receiverEnd = _stepToward(receiverStart, sampledTargetDisplay, 0.12);
      final carrierSupportEnd = _stepToward(carrierStart, receiverEnd, 0.03);
      final passArc = _arcKeyframes(carrierStart, receiverEnd, 0.0, 0.55, 0.03);

      eventsExtra.add(BeatEvent(
        offset: 0.28,
        type: BeatEventType.entry,
        text: '${carrier.player.shortName} (${attackTeam.club.shortName}) выводит ${receiver.player.shortName} ${_channelPrepositional(zone.channel)} в финальную треть.',
        clubId: attackTeam.club.id,
        playerId: carrier.player.id,
        playerName: carrier.player.shortName,
      ));
      final foulChance = _clamp(defendRates.fouls / max(1.0, defendRates.expectedPossessions), 0.0, 0.45);
      if (_rng.nextDouble() < foulChance) {
        outcome = _BeatOutcome.foul;
        final defender = _nearestOutfieldDisplay(defendTeam, startDisplay, receiverEnd) ?? randomTackler;
        _handleFoul(
          beatHomePossession: homePossesses,
          attackTeam: attackTeam,
          defendTeam: defendTeam,
          carrier: receiver,
          tackler: defender,
          zone: zone,
          defendRates: defendRates,
          events: eventsExtra,
        );
        ballPathDisplay = [
          ...passArc,
          BallKeyframe(1.0, receiverEnd.x, receiverEnd.y),
        ];
        track(carrier.player.id, [BallKeyframe(0.36, carrierSupportEnd.x, carrierSupportEnd.y)], carrierSupportEnd);
        track(receiver.player.id, [BallKeyframe(0.55, receiverEnd.x, receiverEnd.y), BallKeyframe(1.0, receiverEnd.x, receiverEnd.y)], receiverEnd);
        endpointDisplay = receiverEnd;
        nextPossessionHome = homePossesses;
        nextCarrier = receiver;
      } else {
        outcome = _BeatOutcome.entryTurnover;
        final tackler = _nearestOutfieldDisplay(defendTeam, startDisplay, receiverEnd) ?? randomTackler;
        final tacklerStart = startDisplay[tackler.player.id] ?? receiverEnd;
        final tacklerEnd = _stepToward(tacklerStart, receiverEnd, 0.09);
        eventsExtra.add(BeatEvent(
          offset: 0.82,
          type: BeatEventType.turnover,
          text: '${tackler.player.shortName} (${defendTeam.club.shortName}) успевает отобрать мяч у ${receiver.player.shortName}.',
          clubId: defendTeam.club.id,
          playerId: tackler.player.id,
          playerName: tackler.player.shortName,
        ));
        _maybeInjure(
          beatHomePossession: homePossesses,
          team: attackTeam,
          opponent: defendTeam,
          victim: receiver,
          events: eventsExtra,
        );
        ballPathDisplay = [
          ...passArc,
          ..._arcKeyframes(receiverEnd, tacklerEnd, 0.55, 0.88, 0.02).skip(1),
          BallKeyframe(1.0, tacklerEnd.x, tacklerEnd.y),
        ];
        track(carrier.player.id, [BallKeyframe(0.36, carrierSupportEnd.x, carrierSupportEnd.y)], carrierSupportEnd);
        track(receiver.player.id, [BallKeyframe(0.55, receiverEnd.x, receiverEnd.y), BallKeyframe(1.0, receiverEnd.x, receiverEnd.y)], receiverEnd);
        track(tackler.player.id, [BallKeyframe(0.88, tacklerEnd.x, tacklerEnd.y)], tacklerEnd);
        endpointDisplay = tacklerEnd;
        nextPossessionHome = !homePossesses;
        nextCarrier = tackler;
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
      final sampledTargetDisplay = _toDisplay(ownerHome: homePossesses, point: sampledTargetOwn);
      final randomTackler = _pickPlayer(defendTeam, zoneForPoint(sampledTargetOwn), _ActionRole.defender);
      final foulChance = _clamp(defendRates.fouls / max(1.0, defendRates.expectedPossessions), 0.0, 0.45);
      if (_rng.nextDouble() < foulChance) {
        outcome = _BeatOutcome.foul;
        final carrierEnd = _stepToward(carrierStart, sampledTargetDisplay, 0.10);
        final defender = _nearestOutfieldDisplay(defendTeam, startDisplay, carrierEnd) ?? randomTackler;
        _handleFoul(
          beatHomePossession: homePossesses,
          attackTeam: attackTeam,
          defendTeam: defendTeam,
          carrier: carrier,
          tackler: defender,
          zone: zoneForPoint(_toDisplay(ownerHome: homePossesses, point: carrierEnd)),
          defendRates: defendRates,
          events: eventsExtra,
        );
        ballPathDisplay = _arcKeyframes(carrierStart, carrierEnd, 0.0, 0.88, 0.025);
        ballPathDisplay.add(BallKeyframe(1.0, carrierEnd.x, carrierEnd.y));
        track(carrier.player.id, [BallKeyframe(0.88, carrierEnd.x, carrierEnd.y)], carrierEnd);
        endpointDisplay = carrierEnd;
        nextPossessionHome = homePossesses;
        nextCarrier = carrier;
      } else {
        outcome = _BeatOutcome.turnover;
        // Прежний выбор получателя сохраняем только для потока RNG.
        _pickPlayer(attackTeam, zoneForPoint(sampledTargetOwn), _ActionRole.receiver, excludeId: carrier.player.id);
        final setup = _stepToward(carrierStart, sampledTargetDisplay, 0.16);
        final support = _selectSupport(
          attackTeam,
          carrier,
          setup,
          startDisplay,
          allowShortFromGoalkeeper: carrier.slot == 'GK',
        );
        if (support != null) {
          final carrierSupportEnd = _stepToward(carrierStart, sampledTargetDisplay, 0.04);
          final receiverEnd = _stepToward(startDisplay[support.player.id]!, sampledTargetDisplay, 0.11);
          final carryEnd = _stepToward(receiverEnd, sampledTargetDisplay, 0.07);
          final tackler = _nearestOutfieldDisplay(defendTeam, startDisplay, carryEnd) ?? randomTackler;
          final tacklerEnd = _stepToward(startDisplay[tackler.player.id] ?? carryEnd, carryEnd, 0.08);
          eventsExtra.add(BeatEvent(
            offset: 0.25,
            type: BeatEventType.commentary,
            text: '${carrier.player.shortName} (${attackTeam.club.shortName}) отдаёт пас на ${support.player.shortName} и открывается под продолжение атаки.',
            clubId: attackTeam.club.id,
            playerId: carrier.player.id,
            playerName: carrier.player.shortName,
          ));
          eventsExtra.add(BeatEvent(
            offset: 0.78,
            type: BeatEventType.turnover,
            text: '${tackler.player.shortName} (${defendTeam.club.shortName}) отбирает мяч у ${support.player.shortName}.',
            clubId: defendTeam.club.id,
            playerId: tackler.player.id,
            playerName: tackler.player.shortName,
          ));
          _maybeInjure(
            beatHomePossession: homePossesses,
            team: attackTeam,
            opponent: defendTeam,
            victim: support,
            events: eventsExtra,
          );
          ballPathDisplay = [
            ..._arcKeyframes(carrierStart, receiverEnd, 0.0, 0.36, 0.028),
            ..._arcKeyframes(receiverEnd, carryEnd, 0.36, 0.72, 0.018).skip(1),
            ..._arcKeyframes(carryEnd, tacklerEnd, 0.72, 0.92, 0.015).skip(1),
            BallKeyframe(1.0, tacklerEnd.x, tacklerEnd.y),
          ];
          track(carrier.player.id, [BallKeyframe(0.30, carrierStart.x, carrierStart.y), BallKeyframe(0.80, carrierSupportEnd.x, carrierSupportEnd.y)], carrierSupportEnd);
          track(support.player.id, [BallKeyframe(0.36, receiverEnd.x, receiverEnd.y), BallKeyframe(0.72, carryEnd.x, carryEnd.y)], carryEnd);
          track(tackler.player.id, [BallKeyframe(0.92, tacklerEnd.x, tacklerEnd.y)], tacklerEnd);
          endpointDisplay = tacklerEnd;
          nextPossessionHome = !homePossesses;
          nextCarrier = tackler;
        } else {
          final carrierEnd = _stepToward(carrierStart, sampledTargetDisplay, 0.11);
          final tackler = _nearestOutfieldDisplay(defendTeam, startDisplay, carrierEnd) ?? randomTackler;
          final tacklerEnd = _stepToward(startDisplay[tackler.player.id] ?? carrierEnd, carrierEnd, 0.08);
          eventsExtra.add(BeatEvent(
            offset: 0.25,
            type: BeatEventType.commentary,
            text: '${carrier.player.shortName} (${attackTeam.club.shortName}) ведёт мяч ${_channelPrepositional(zoneForPoint(sampledTargetOwn).channel)}.',
            clubId: attackTeam.club.id,
            playerId: carrier.player.id,
            playerName: carrier.player.shortName,
          ));
          eventsExtra.add(BeatEvent(
            offset: 0.78,
            type: BeatEventType.turnover,
            text: '${tackler.player.shortName} (${defendTeam.club.shortName}) отбирает мяч у ${carrier.player.shortName}.',
            clubId: defendTeam.club.id,
            playerId: tackler.player.id,
            playerName: tackler.player.shortName,
          ));
          _maybeInjure(
            beatHomePossession: homePossesses,
            team: attackTeam,
            opponent: defendTeam,
            victim: carrier,
            events: eventsExtra,
          );
          ballPathDisplay = [
            ..._arcKeyframes(carrierStart, carrierEnd, 0.0, 0.82, 0.03),
            ..._arcKeyframes(carrierEnd, tacklerEnd, 0.82, 0.95, 0.012).skip(1),
            BallKeyframe(1.0, tacklerEnd.x, tacklerEnd.y),
          ];
          track(carrier.player.id, [BallKeyframe(0.82, carrierEnd.x, carrierEnd.y)], carrierEnd);
          track(tackler.player.id, [BallKeyframe(0.95, tacklerEnd.x, tacklerEnd.y)], tacklerEnd);
          endpointDisplay = tacklerEnd;
          nextPossessionHome = !homePossesses;
          nextCarrier = tackler;
        }
      }
      // Прежний _buildOwnBallPath тратил одну выборку RNG на изгиб — сохраняем поток.
      _rng.nextDouble();
    }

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
    final homeBaseTargets = _computeAnchors(_home, homeBallEndOwn, homePossesses);
    final awayBaseTargets = _computeAnchors(_away, awayBallEndOwn, !homePossesses);

    Map<String, PitchPoint> buildEndOwn(
      _TeamState team,
      Map<String, PitchPoint> startOwn,
      Map<String, PitchPoint> baseTargets,
      bool teamIsHome,
    ) {
      final result = <String, PitchPoint>{};
      for (final p in team.activePlayers) {
        final start = startOwn[p.player.id];
        final override = endOverrides[p.player.id];
        PitchPoint target;
        if (override != null) {
          target = _toDisplay(ownerHome: teamIsHome, point: override);
        } else {
          final base = baseTargets[p.player.id];
          if (base == null) continue;
          final limit = p.slot == 'GK' ? 0.08 : 0.16;
          target = start == null ? base : _stepToward(start, base, limit);
        }
        result[p.player.id] = target;
      }
      return result;
    }

    final homeEndOwn = buildEndOwn(_home, homeStartOwn, homeBaseTargets, true);
    final awayEndOwn = buildEndOwn(_away, awayStartOwn, awayBaseTargets, false);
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
      for (final entry in homeEndOwn.entries) entry.key: _toDisplay(ownerHome: true, point: entry.value),
      for (final entry in awayEndOwn.entries) entry.key: _toDisplay(ownerHome: false, point: entry.value),
    };
    _lastAnchors = endAnchors;

    // Следующее владение.
    _forceKickoff = forceKickoffNext;
    _nextStartPoint = _nextStartAfter(forceKickoffNext, nextPossessionHome, endpointDisplay);
    _nextPossessionHome = nextPossessionHome;
    if (nextCarrier != null && nextCarrier.active && (startDisplay[nextCarrier.player.id] != null)) {
      _visualCarrierId = nextCarrier.player.id;
      _visualCarrierHome = nextPossessionHome;
    } else {
      _visualCarrierId = null;
      _visualCarrierHome = nextPossessionHome;
    }

    // Потери в своей трети — для помощника и разбора.
    if (outcome == _BeatOutcome.turnover) {
      final endpointOwn = _toDisplay(ownerHome: homePossesses, point: endpointDisplay);
      if (zoneForPoint(endpointOwn).third == PitchThird.defensive) {
        _homeOrAway(homePossesses).turnoversOwnThird++;
      }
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

  /// Шаг из точки from в сторону to не длиннее maxStep.
  static PitchPoint _stepToward(PitchPoint from, PitchPoint to, double maxStep) {
    final dx = to.x - from.x;
    final dy = to.y - from.y;
    final length = sqrt(dx * dx + dy * dy);
    if (length <= maxStep || length < 1e-9) return to;
    final k = maxStep / length;
    return PitchPoint(from.x + dx * k, from.y + dy * k);
  }

  /// Дуга из ключевых точек (начало, середина с изгибом, конец) с долями времени.
  static List<BallKeyframe> _arcKeyframes(
    PitchPoint from,
    PitchPoint to,
    double startOffset,
    double endOffset,
    double arcHeight,
  ) {
    final dx = to.x - from.x;
    final dy = to.y - from.y;
    final length = sqrt(dx * dx + dy * dy);
    final nx = length < 1e-9 ? 0.0 : -dy / length;
    final ny = length < 1e-9 ? 0.0 : dx / length;
    final midX = _clamp((from.x + to.x) / 2 + nx * arcHeight, 0.02, 0.995);
    final midY = _clamp((from.y + to.y) / 2 + ny * arcHeight, 0.03, 0.97);
    return [
      BallKeyframe(startOffset, from.x, from.y),
      BallKeyframe((startOffset + endOffset) / 2, midX, midY),
      BallKeyframe(endOffset, to.x, to.y),
    ];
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

  /// Ближайший полевой игрок команды к точке (в координатах показа).
  _TeamPlayer? _nearestOutfieldDisplay(
    _TeamState team,
    Map<String, PitchPoint> startDisplay,
    PitchPoint target, {
    Set<String> exclude = const {},
  }) {
    _TeamPlayer? best;
    var bestDistance = double.infinity;
    for (final p in team.activePlayers) {
      if (p.slot == 'GK' || exclude.contains(p.player.id)) continue;
      final pos = startDisplay[p.player.id];
      if (pos == null) continue;
      final dx = pos.x - target.x;
      final dy = pos.y - target.y;
      final distance = dx * dx + dy * dy;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = p;
      }
    }
    return best;
  }

  /// Партнёр для короткого паса рядом с носителем мяча.
  _TeamPlayer? _selectSupport(
    _TeamState team,
    _TeamPlayer carrier,
    PitchPoint supportPointDisplay,
    Map<String, PitchPoint> startDisplay, {
    bool allowShortFromGoalkeeper = false,
  }) {
    final carrierStart = startDisplay[carrier.player.id];
    if (carrierStart == null) return null;
    _TeamPlayer? best;
    var bestScore = double.infinity;
    for (final p in team.activePlayers) {
      if (p.player.id == carrier.player.id || p.slot == 'GK') continue;
      final pos = startDisplay[p.player.id];
      if (pos == null) continue;
      final cdx = pos.x - carrierStart.x;
      final cdy = pos.y - carrierStart.y;
      final fromCarrier = sqrt(cdx * cdx + cdy * cdy);
      final minDistance = allowShortFromGoalkeeper ? 0.03 : 0.045;
      if (fromCarrier < minDistance || fromCarrier > 0.30) continue;
      final dx = pos.x - supportPointDisplay.x;
      final dy = pos.y - supportPointDisplay.y;
      final score = sqrt(dx * dx + dy * dy) + 0.35 * fromCarrier;
      if (score < bestScore) {
        bestScore = score;
        best = p;
      }
    }
    return best;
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
    return TacticalModel.expected(
      home: _home.toResolved(),
      away: _away.toResolved(),
      context: MatchContext(
        includeHomeAdvantage: true,
        minute: _currentMinute,
        homeScore: _home.goals,
        awayScore: _away.goals,
      ),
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
    final result = <String, PitchPoint>{};
    for (final p in team.activePlayers) {
      result[p.player.id] = stored[p.player.id] ?? fallback[p.player.id] ?? const PitchPoint(0.5, 0.5);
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
      text: 'Фол: ${tackler.player.shortName} (${defendTeam.club.shortName}) останавливает ${carrier.player.shortName} (${attackTeam.club.shortName}) ${_channelPrepositional(zone.channel)}.',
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
      final text = 'Красная карточка! ${tackler.player.shortName} (${defendTeam.club.shortName}) удалён за грубый фол.';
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
        text: isSecond
            ? 'Вторая жёлтая карточка: ${tackler.player.shortName} (${defendTeam.club.shortName})!'
            : 'Жёлтая карточка: ${tackler.player.shortName} (${defendTeam.club.shortName}).',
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
        final redText = 'Красная карточка: ${tackler.player.shortName} (${defendTeam.club.shortName}) покидает поле за две жёлтые.';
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
      text: 'Травма: ${victim.player.shortName} (${team.club.shortName}) не может продолжать матч.',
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
    final incoming = team.bestBenchForSlot(victim.slot);
    _TeamPlayer? sub;
    if (incoming != null && team.subsMade < 5) {
      sub = team.substitute(victim, incoming);
    }
    if (sub != null) {
      final text = 'Замена: ${victim.player.shortName} → ${sub.player.shortName} (${team.club.shortName})';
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
    if (homePossesses) {
      _homeStats.xg += xg;
      _homeXgByPlayer.update(playerId, (v) => v + xg, ifAbsent: () => xg);
    } else {
      _awayStats.xg += xg;
      _awayXgByPlayer.update(playerId, (v) => v + xg, ifAbsent: () => xg);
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
      final rate = 0.78 * drainMultiplier * gkFactor / staminaFactor;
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
  }) {
    final result = <String, PitchPoint>{};
    final formation = team.formation;
    final anchors = anchorsForFormation(formation);
    final ballCorridor = corridorIndexForY(ball.y);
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
        if (const {'LB', 'RB'}.contains(p.slot)) {
          x += 0.035 * _clamp(ball.x - 0.35, 0.0, 0.5);
        } else if (const {'LW', 'RW', 'LM', 'RM'}.contains(p.slot)) {
          x += 0.03 * _clamp(ball.x - 0.45, 0.0, 0.5);
        } else if (const {'ST', 'AM'}.contains(p.slot)) {
          x += 0.025 * near;
        }
      } else {
        // Защитники и опорник опускаются глубже, когда мяч у их ворот.
        if (const {'CB', 'LB', 'RB', 'DM'}.contains(p.slot)) {
          x -= 0.025 * _clamp(0.45 - ball.x, 0.0, 0.4);
        }
      }

      if (p.player.id == carrierId) {
        final target = carrierTarget ?? ball;
        x = target.x;
        y = target.y;
      }

      result[p.player.id] = PitchPoint(_clamp(x, 0.06, 0.95), _clamp(y, 0.04, 0.96));
    }
    return result;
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
    final review = MatchReviewBuilder.build(
      data: data,
      userClubId: state.clubId,
      userIsHome: userIsHome,
      stats: stats,
      userChanges: _changes,
      opponentChanges: _opponentChanges,
      assistantMessages: assistant.messages,
      motmPlayerName: motmName,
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
    );
  }
}

// ---------------------------------------------------------------------------
// Вспомогательные типы движка
// ---------------------------------------------------------------------------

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
        energy: 100.0,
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
      final out = playerById(swap.outPlayerId);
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

double _energyFactor(double energy) => (0.75 + 0.25 * (energy.clamp(0.0, 100.0) / 100.0)).toDouble();

String _channelPrepositional(PitchChannel channel) => switch (channel) {
      PitchChannel.leftFlank => 'на левом фланге',
      PitchChannel.leftHalfSpace => 'в левом полуфланге',
      PitchChannel.center => 'в центре',
      PitchChannel.rightHalfSpace => 'в правом полуфланге',
      PitchChannel.rightFlank => 'на правом фланге',
    };

String _zonePhrase(PitchZone zone) {
  switch (zone.third) {
    case PitchThird.defensive:
      return 'из глубины';
    case PitchThird.middle:
      return 'из средней трети';
    case PitchThird.finalThird:
      return switch (zone.channel) {
        PitchChannel.center => 'из центральной зоны перед штрафной',
        PitchChannel.leftHalfSpace || PitchChannel.rightHalfSpace => 'из полуфланга',
        PitchChannel.leftFlank || PitchChannel.rightFlank => 'с фланга',
      };
  }
}

double _clamp(double value, double low, double high) => value < low ? low : (value > high ? high : value);
