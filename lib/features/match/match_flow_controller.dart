import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

import '../../services/audio/audio_service.dart';
import 'match_replay.dart';

import '../../l10n/arb_consts.dart';
/// Строка ленты матча с привязкой ко времени и счёту.
class FeedEntry {
  const FeedEntry({
    required this.clockLabel,
    required this.event,
    required this.homeScore,
    required this.awayScore,
    required this.beatIndex,
  });

  final String clockLabel;
  final BeatEvent event;
  final int homeScore;
  final int awayScore;
  final int beatIndex;
}

/// Причина автоматической или ручной паузы матча.
enum PauseReason { user, redCard, assistantUrgent, assistantImportant, menu, lifecycle, highlight }

extension PauseReasonLabel on PauseReason {
  String get label => switch (this) {
        PauseReason.user => ArbStrings.ui_356,
        PauseReason.redCard => ArbStrings.ui_357,
        PauseReason.assistantUrgent => ArbStrings.ui_358,
        PauseReason.assistantImportant => ArbStrings.ui_359,
        PauseReason.menu => ArbStrings.ui_360,
        PauseReason.lifecycle => ArbStrings.ui_361,
        PauseReason.highlight => ArbStrings.ui_362,
      };
}

/// Управляет проигрыванием потока тактов: часы, скорость, пауза, лента,
/// пропуск и постановка приказов в очередь. Не содержит UI-логики.
class MatchFlowController extends ChangeNotifier implements MatchPlayback {
  MatchFlowController({
    required this.data,
    required this.career,
    required this.fixture,
    TacticalPlan? userPlan,
    TacticalPlan? opponentPlan,
    PreMatchExpectation? expectation,
    this.secondsPerMatchMinute = 4.5,
    this.autoPauseOnRedCard = true,
    this.autoPauseOnImportant = false,
  }) {
    final useContinuous =
        kReleaseMode || const bool.fromEnvironment('CONTINUOUS_MATCH');
    if (useContinuous) {
      final continuous = ContinuousMatchSession(
        data: data,
        state: career,
        fixture: fixture,
        userPlan: userPlan,
        opponentPlan: opponentPlan,
        expectation: expectation,
        secondsPerMatchMinute: secondsPerMatchMinute,
      );
      _continuous = continuous;
      session = continuous;
      _lastTick = DateTime.now();
      _refreshContinuousBeat();
      _timer = Timer.periodic(const Duration(milliseconds: 16), (_) => _onTick());
    } else {
      final legacy = MatchSession(
        data: data,
        state: career,
        fixture: fixture,
        userPlan: userPlan,
        opponentPlan: opponentPlan,
        expectation: expectation,
      );
      _legacy = legacy;
      session = legacy;
      _lastTick = DateTime.now();
      _beginNextBeat(notify: false);
      _timer = Timer.periodic(const Duration(milliseconds: 16), (_) => _onTick());
    }
  }

  final GameData data;
  final CareerState career;
  final Fixture fixture;

  /// Темп 1×: реальных секунд на одну игровую минуту.
  final double secondsPerMatchMinute;

  /// Ставить ли паузу при красной карточке.
  final bool autoPauseOnRedCard;

  /// Ставить ли паузу при важных (не срочных) сигналах помощника.
  bool autoPauseOnImportant;

  late final MatchSessionPort session;
  MatchSession? _legacy;
  ContinuousMatchSession? _continuous;
  bool get _isContinuous => _continuous != null;
  Timer? _timer;
  bool _disposed = false;
  DateTime _lastTick = DateTime.now();

  MatchBeat? _currentBeat;
  double _progress = 0;
  double _beatRealDuration = 1;
  int _revealedCount = 0;
  int _displayHomeScore = 0;
  int _displayAwayScore = 0;
  int _menuDepth = 0;
  bool _paused = false;
  bool _waitingForUser = false;
  double _speed = 1.0;
  String? _lastSeenAssistantAlertId;
  PauseReason? _pauseReason;
  double _continuousNotifyAccum = 0;

  /// Отдельный поток кадрового прогресса: поле перерисовывается каждый кадр,
  /// а боковая панель — только при смене состояния/такта.
  final ValueNotifier<double> _progressNotifier = ValueNotifier<double>(0);
  @override
  ValueListenable<double> get progressListenable => _progressNotifier;

  final List<FeedEntry> _feed = [];
  final List<MatchReplayFrame> _replayFrames = [];

  /// Все сыгранные и пропущенные такты матча для повтора.
  List<MatchReplayFrame> get replayFrames {
    if (_continuous != null) {
      return [
        for (final f in _continuous!.replayFrames)
          MatchReplayFrame(
            beat: f.beat,
            snapshotBefore: f.snapshotBefore,
            phaseAfter: f.phaseAfter,
          ),
      ];
    }
    return List<MatchReplayFrame>.unmodifiable(_replayFrames);
  }

  static const List<double> availableSpeeds = [0.5, 1.0, 2.0, 4.0];

  @override
  MatchBeat? get currentBeat => _currentBeat;
  @override
  double get progress => _progress;
  double get speed => _speed;

  /// Причина текущей паузы (если она есть).
  PauseReason? get pauseReason {
    if (_menuDepth > 0) return PauseReason.menu;
    if (_paused) return _pauseReason ?? PauseReason.user;
    return null;
  }

  String? get pauseReasonLabel => pauseReason?.label;

  HalfTimeSummary? get halfTimeSummary => session.halfTimeSummary;
  List<FeedEntry> get feed => List<FeedEntry>.unmodifiable(_feed);

  bool get userIsHome => session.userIsHome;
  @override
  Club get userClub => session.userClub;
  Club get opponentClub => session.opponentClub;
  String get homeClubId => session.homeClub.id;
  String get awayClubId => session.awayClub.id;
  int get homeScore => _displayHomeScore;
  int get awayScore => _displayAwayScore;

  @override
  MatchPhase get phase => session.phase;

  /// Пользовательская пауза, пауза из-за открытого меню или ожидания перерыва.
  bool get isPaused => _paused || _waitingForUser || _menuDepth > 0;

  /// Ожидание действия игрока (перерыв или финальный свисток).
  bool get isWaitingForUser => _waitingForUser;

  bool get isFinished => session.phase == MatchPhase.finished;

  /// Можно ли нажимать «Продолжить» (не перерыв и не конец матча).
  bool get canResume => !_waitingForUser && !isFinished;

  int get menuDepth => _menuDepth;

  String get clockLabel {
    if (_isContinuous) return session.displayClock;
    final beat = _currentBeat;
    if (beat == null) return session.displayClock;
    return session.clockLabelAt(beat, _progress);
  }

  @override
  MatchSnapshot get snapshot => session.snapshot;

  // --- Помощник -------------------------------------------------------------

  List<AssistantMessage> get assistantMessages => session.assistantMessages;
  AssistantRecommendation? get activeAssistantAlert => session.activeAssistantAlert;
  AssistantEvaluationInfo? get pendingAssistantEvaluation => session.pendingAssistantEvaluation;
  int get assistantUnreadCount => session.assistantUnreadCount;

  void markAssistantRead() {
    session.markAssistantRead();
    notifyListeners();
  }

  void applyAssistantAction(AssistantRecommendation recommendation, AssistantAction action) {
    session.queueAssistantAction(recommendation, action);
    notifyListeners();
  }

  void dismissAssistantAlert() {
    session.dismissAssistantAlert();
    notifyListeners();
  }

  /// Ручной разбор «Разобрать сейчас» (не создаёт алертов и не ломает оценку).
  AssistantManualReview manualAssistantReview() {
    final result = session.manualAssistantReview();
    notifyListeners();
    return result;
  }

  /// Реальная длительность текущего такта при 1× в секундах.
  double get beatRealDuration => _beatRealDuration;

  double get _realSecondsPerMatchSecond => secondsPerMatchMinute / 60.0;

  // ---------------------------------------------------------------------------
  // Проигрывание
  // ---------------------------------------------------------------------------

  void _onTick() {
    if (_disposed) return;
    final now = DateTime.now();
    final elapsedMs = now.difference(_lastTick).inMicroseconds / 1000.0;
    _lastTick = now;
    if (_continuous != null) {
      _onContinuousTick(elapsedMs);
      return;
    }
    if (_waitingForUser || session.phase == MatchPhase.finished) return;
    if (_paused || _menuDepth > 0) return;
    if (_currentBeat == null) return;
    if (_progress >= 1.0) {
      _advanceAfterComplete();
      return;
    }
    final beat = _currentBeat!;
    // Дельта по фактическому времени между тиками, а не константа 16 мс:
    // при просадке кадров скорость не плавает. В тестовом fake-async время
    // между колбэками может быть нулевым — тогда берём номинальные 16 мс.
    final effectiveMs = elapsedMs < 12.0 ? 16.0 : elapsedMs.clamp(0.0, 120.0);
    final deltaSeconds = effectiveMs / 1000.0 * _speed;
    final realDuration = _beatRealDuration <= 0 ? 1.0 : _beatRealDuration;
    _progress = (_progress + deltaSeconds / realDuration).clamp(0.0, 1.0).toDouble();
    final beforeFeed = _feed.length;
    _revealUpTo(_progress);
    _progressNotifier.value = _progress;
    if (_progress >= 1.0) {
      _finishBeatEffects(beat);
    }
    // Лента и пауза — это изменение состояния; сам прогресс идёт отдельным потоком.
    if (_feed.length != beforeFeed || _progress >= 1.0) notifyListeners();
  }

  MatchBeat _nextRecordedBeat() {
    final legacy = _legacy!;
    final snapshotBefore = legacy.snapshot;
    final beat = legacy.nextBeat();
    _replayFrames.add(MatchReplayFrame(
      beat: beat,
      snapshotBefore: snapshotBefore,
      phaseAfter: legacy.phase,
    ));
    return beat;
  }

  void _onContinuousTick(double elapsedMs) {
    final c = _continuous!;
    if (_waitingForUser ||
        c.phase == MatchPhase.finished ||
        c.phase == MatchPhase.halfTime) {
      return;
    }
    if (_paused || _menuDepth > 0) return;
    final effectiveMs = elapsedMs < 12.0 ? 16.0 : elapsedMs.clamp(0.0, 120.0);
    final simDelta = effectiveMs / 1000.0 * _speed;
    final wasWaiting = _waitingForUser;
    final wasPaused = _paused;
    final prevAlertId = session.activeAssistantAlert?.id;
    final prevHome = _displayHomeScore;
    final prevAway = _displayAwayScore;
    c.advance(simDelta);
    final events = _drainContinuousEvents();
    _progress = (_progress + 0.07) % 1.0;
    _progressNotifier.value = _progress;
    final snap = session.snapshot;
    _displayHomeScore = snap.homeScore;
    _displayAwayScore = snap.awayScore;
    if (autoPauseOnRedCard &&
        events.any((e) => e.type == BeatEventType.redCard)) {
      _paused = true;
      _pauseReason = PauseReason.redCard;
    }
    final alert = session.activeAssistantAlert;
    if (alert != null && alert.id != _lastSeenAssistantAlertId) {
      _lastSeenAssistantAlertId = alert.id;
      if (alert.severity == AssistantSeverity.urgent) {
        _paused = true;
        _pauseReason = PauseReason.assistantUrgent;
      } else if (alert.severity == AssistantSeverity.important &&
          autoPauseOnImportant) {
        _paused = true;
        _pauseReason = PauseReason.assistantImportant;
      }
    }
    if (c.phase == MatchPhase.halfTime || c.phase == MatchPhase.finished) {
      _waitingForUser = true;
      _paused = false;
      _pauseReason = null;
    }
    // Поле обновляется на каждом значимом событии, но не чаще ~30 кадров/с
    // в реальном времени: полная перестройка экрана на каждый 16-мс тик
    // избыточна и съедает батарею.
    _continuousNotifyAccum += simDelta;
    final changed = events.isNotEmpty ||
        _displayHomeScore != prevHome ||
        _displayAwayScore != prevAway ||
        _waitingForUser != wasWaiting ||
        _paused != wasPaused ||
        alert?.id != prevAlertId;
    if (changed || _continuousNotifyAccum >= 0.03) {
      _continuousNotifyAccum = 0;
      _refreshContinuousBeat();
      notifyListeners();
    }
  }

  void _refreshContinuousBeat() {
    final c = _continuous;
    if (c == null) return;
    _currentBeat = c.renderBeat();
    _beatRealDuration = 1.0;
  }

  List<ContinuousEvent> _drainContinuousEvents() {
    final c = _continuous;
    if (c == null) return const [];
    final events = c.drainEvents();
    if (events.isEmpty) return events;
    final snap = session.snapshot;
    for (final e in events) {
      _playSfxForEvent(e.type);
      _feed.add(FeedEntry(
        clockLabel: c.clockLabelForSimTime(e.simTime),
        event: BeatEvent(
          offset: 0.5,
          type: e.type,
          text: e.text,
          clubId: e.clubId,
          playerId: e.playerId,
          playerName: e.playerName,
        ),
        homeScore: snap.homeScore,
        awayScore: snap.awayScore,
        beatIndex: _currentBeat?.index ?? 0,
      ));
    }
    if (_feed.length > 500) {
      _feed.removeRange(0, _feed.length - 450);
    }
    _displayHomeScore = snap.homeScore;
    _displayAwayScore = snap.awayScore;
    return events;
  }

  void _beginNextBeat({bool notify = true}) {
    if (session.phase == MatchPhase.finished) return;
    final beat = _nextRecordedBeat();
    _beginBeat(beat);
    if (notify) notifyListeners();
  }

  void _advanceContinuousTo(double targetSim, {bool waitIfBoundary = true}) {
    final c = _continuous!;
    final delta = targetSim - c.simTimeSeconds;
    if (delta > 0) c.advance(delta + 0.02);
    _drainContinuousEvents();
    _refreshContinuousBeat();
    _progress = 0.0;
    _progressNotifier.value = 0.0;
    final snap = session.snapshot;
    _displayHomeScore = snap.homeScore;
    _displayAwayScore = snap.awayScore;
    if (waitIfBoundary &&
        (c.phase == MatchPhase.halfTime || c.phase == MatchPhase.finished)) {
      _waitingForUser = true;
      _paused = false;
      _pauseReason = null;
    }
    notifyListeners();
  }

  void _skipContinuousHalf() {
    final c = _continuous!;
    if (c.phase == MatchPhase.firstHalf) {
      _advanceContinuousTo(c.firstHalfEndSimulation);
    } else if (c.phase == MatchPhase.secondHalf) {
      _advanceContinuousTo(c.matchEndSimulation);
    }
  }

  void _skipContinuousToEnd() {
    final c = _continuous!;
    var guard = 0;
    while (c.phase != MatchPhase.finished && guard++ < 20) {
      if (c.phase == MatchPhase.halfTime) {
        _waitingForUser = false;
        c.startSecondHalf();
        _drainContinuousEvents();
        continue;
      }
      final target = c.phase == MatchPhase.firstHalf
          ? c.firstHalfEndSimulation
          : c.matchEndSimulation;
      _advanceContinuousTo(target, waitIfBoundary: false);
    }
    _waitingForUser = c.phase == MatchPhase.finished;
    _paused = false;
    _pauseReason = null;
    _refreshContinuousBeat();
    notifyListeners();
  }

  void _beginBeat(MatchBeat beat) {
    _currentBeat = beat;
    _progress = 0;
    _progressNotifier.value = 0;
    _revealedCount = 0;
    if (beat.kind == BeatKind.halftime || beat.kind == BeatKind.fulltime) {
      _beatRealDuration = 0;
    } else {
      final raw = beat.durationSeconds * _realSecondsPerMatchSecond;
      _beatRealDuration = raw < 0.9 ? 0.9 : raw;
    }
    _revealUpTo(0.0);
  }

  void _revealUpTo(double upTo) {
    final beat = _currentBeat;
    if (beat == null) return;
    while (_revealedCount < beat.events.length && beat.events[_revealedCount].offset <= upTo + 1e-9) {
      final event = beat.events[_revealedCount++];
      _playSfxForEvent(event.type);
      if (event.type == BeatEventType.goal) {
        if (event.clubId == homeClubId) {
          _displayHomeScore++;
        } else if (event.clubId == awayClubId) {
          _displayAwayScore++;
        }
      }
      _feed.add(FeedEntry(
        clockLabel: session.clockLabelAt(beat, event.offset),
        event: event,
        homeScore: _displayHomeScore,
        awayScore: _displayAwayScore,
        beatIndex: beat.index,
      ));
    }
    if (_feed.length > 500) {
      _feed.removeRange(0, _feed.length - 450);
    }
  }

  void _playSfxForEvent(BeatEventType type) {
    switch (type) {
      case BeatEventType.goal:
        AudioService.instance.playSfx('goal');
        unawaited(HapticFeedback.mediumImpact());
        break;
      case BeatEventType.miss:
        AudioService.instance.playSfx('miss');
        break;
      case BeatEventType.save:
        AudioService.instance.playSfx('save');
        unawaited(HapticFeedback.selectionClick());
        break;
      case BeatEventType.kickoff:
      case BeatEventType.halftime:
      case BeatEventType.fulltime:
        AudioService.instance.playSfx('whistle');
        break;
      case BeatEventType.yellowCard:
        AudioService.instance.playSfx('card');
        unawaited(HapticFeedback.lightImpact());
        break;
      case BeatEventType.redCard:
        AudioService.instance.playSfx('card');
        unawaited(HapticFeedback.heavyImpact());
        break;
      default:
        break;
    }
  }

  void _finishBeatEffects(MatchBeat beat) {
    if (beat.kind == BeatKind.halftime || beat.kind == BeatKind.fulltime) {
      _waitingForUser = true;
      _paused = false;
      _pauseReason = null;
      return;
    }
    if (autoPauseOnRedCard && beat.events.any((e) => e.type == BeatEventType.redCard)) {
      _paused = true;
      _pauseReason = PauseReason.redCard;
    }
    // Срочные сигналы помощника останавливают игру в конце такта, чтобы тренер
    // успел прочитать карточку и принять решение. Важные — по настройке.
    final alert = session.activeAssistantAlert;
    if (alert != null && alert.id != _lastSeenAssistantAlertId) {
      _lastSeenAssistantAlertId = alert.id;
      if (alert.severity == AssistantSeverity.urgent) {
        _paused = true;
        _pauseReason = PauseReason.assistantUrgent;
      } else if (alert.severity == AssistantSeverity.important && autoPauseOnImportant) {
        _paused = true;
        _pauseReason = PauseReason.assistantImportant;
      }
    }
  }

  void _advanceAfterComplete() {
    if (_waitingForUser || session.phase == MatchPhase.finished) return;
    if (_paused || _menuDepth > 0) return;
    _beginNextBeat();
    notifyListeners();
  }

  /// Автопауза при сворачивании приложения: при возврате матч ждёт кнопки
  /// «Продолжить».
  void pauseFromLifecycle() {
    if (_waitingForUser || session.phase == MatchPhase.finished) return;
    if (!_paused) {
      _paused = true;
      _pauseReason = PauseReason.lifecycle;
      notifyListeners();
    }
  }

  /// Пауза / продолжение. В перерыве и после матча не работает.
  void togglePause() {
    if (_waitingForUser || session.phase == MatchPhase.finished) return;
    _paused = !_paused;
    _pauseReason = _paused ? PauseReason.user : null;
    if (!_paused && _progress >= 1.0 && _menuDepth == 0) {
      _advanceAfterComplete();
    }
    notifyListeners();
  }

  void resume() {
    if (!_paused && _menuDepth == 0) return;
    if (_waitingForUser || session.phase == MatchPhase.finished) return;
    _paused = false;
    _pauseReason = null;
    if (_progress >= 1.0 && _menuDepth == 0) {
      _advanceAfterComplete();
    }
    notifyListeners();
  }

  void setAutoPauseOnImportant(bool value) {
    if (autoPauseOnImportant == value) return;
    autoPauseOnImportant = value;
    notifyListeners();
  }

  void setSpeed(double value) {
    if (!availableSpeeds.contains(value)) return;
    _speed = value;
    notifyListeners();
  }

  void cycleSpeed() {
    final index = availableSpeeds.indexOf(_speed);
    setSpeed(availableSpeeds[(index + 1) % availableSpeeds.length]);
  }

  /// Открытие/закрытие оверлея (тактика, замена, подтверждение выхода).
  void pushMenuPause() {
    _menuDepth++;
    notifyListeners();
  }

  void popMenuPause() {
    if (_menuDepth > 0) _menuDepth--;
    notifyListeners();
  }

  /// Постановка приказов в очередь. Применятся перед следующим тактом.
  void applyOrders(CoachOrders orders) {
    session.queueOrders(orders);
    notifyListeners();
  }

  /// Начать второй тайм (после перерыва).
  void startSecondHalf() {
    if (session.phase != MatchPhase.halfTime) return;
    _waitingForUser = false;
    _paused = false;
    _pauseReason = null;
    if (_continuous != null) {
      _continuous!.startSecondHalf();
      _drainContinuousEvents();
      _refreshContinuousBeat();
      _progress = 0.0;
      _progressNotifier.value = 0.0;
      notifyListeners();
      return;
    }
    _beginNextBeat();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Пропуск отрезков
  // ---------------------------------------------------------------------------

  void _consumeBeatSilently(MatchBeat beat) {
    _currentBeat = beat;
    _progress = 1.0;
    _progressNotifier.value = 1.0;
    _revealedCount = 0;
    _beatRealDuration = 0;
    _revealUpTo(1.0);
  }

  /// Домотать текущий такт до конца (если он ещё идёт).
  void _completeCurrentSilently() {
    final beat = _currentBeat;
    if (beat == null) return;
    if (_progress < 1.0 || _revealedCount < beat.events.length) {
      _progress = 1.0;
      _progressNotifier.value = 1.0;
      _revealUpTo(1.0);
    }
  }

  /// Пропустить текущий тайм до перерыва или финального свистка.
  void skipCurrentHalf() {
    if (session.phase == MatchPhase.finished || session.phase == MatchPhase.halfTime) return;
    if (_continuous != null) {
      _skipContinuousHalf();
      return;
    }
    _completeCurrentSilently();
    final wasFirstHalf = session.phase == MatchPhase.firstHalf;
    var guard = 0;
    while (session.phase != MatchPhase.finished) {
      final beat = _nextRecordedBeat();
      _consumeBeatSilently(beat);
      if (wasFirstHalf && beat.kind == BeatKind.halftime) break;
      if (!wasFirstHalf && beat.kind == BeatKind.fulltime) break;
      if (wasFirstHalf && session.phase == MatchPhase.halfTime) break;
      if (++guard > 2000) break;
    }
    final current = _currentBeat;
    if (current != null && (current.kind == BeatKind.halftime || current.kind == BeatKind.fulltime)) {
      _waitingForUser = true;
      _paused = false;
      _pauseReason = null;
    } else if (session.phase == MatchPhase.finished) {
      _waitingForUser = true;
      _paused = false;
      _pauseReason = null;
    }
    notifyListeners();
  }

  /// Пропустить матч целиком (включая перерыв).
  void skipToEnd() {
    if (session.phase == MatchPhase.finished) return;
    if (_continuous != null) {
      _skipContinuousToEnd();
      return;
    }
    _completeCurrentSilently();
    var guard = 0;
    while (session.phase != MatchPhase.finished) {
      final beat = _nextRecordedBeat();
      _consumeBeatSilently(beat);
      if (++guard > 2000) break;
    }
    _waitingForUser = true;
    _paused = false;
    _pauseReason = null;
    notifyListeners();
  }

  bool _isHighlight(MatchBeat beat) {
    if (beat.kind == BeatKind.goal || beat.kind == BeatKind.halftime || beat.kind == BeatKind.fulltime) {
      return true;
    }
    return beat.events.any((e) =>
        e.type == BeatEventType.goal || e.type == BeatEventType.redCard || e.type == BeatEventType.save);
  }

  /// Промотать до следующего ключевого события (гол, красная, сейв, перерыв,
  /// конец матча) и остановиться на нём с паузой.
  void skipToNextHighlight() {
    if (session.phase == MatchPhase.finished || session.phase == MatchPhase.halfTime) return;
    if (_continuous != null) {
      final c = _continuous!;
      _paused = false;
      _pauseReason = null;
      var guard = 0;
      while (guard++ < 4000 &&
          c.phase != MatchPhase.halfTime &&
          c.phase != MatchPhase.finished) {
        c.advance(0.4);
        final events = _drainContinuousEvents();
        _refreshContinuousBeat();
        if (events.any((e) =>
            e.type == BeatEventType.goal ||
            e.type == BeatEventType.save ||
            e.type == BeatEventType.block ||
            e.type == BeatEventType.redCard)) {
          break;
        }
      }
      if (c.phase == MatchPhase.halfTime || c.phase == MatchPhase.finished) {
        _waitingForUser = true;
        _paused = false;
        _pauseReason = null;
      } else {
        _paused = true;
        _pauseReason = PauseReason.highlight;
      }
      _progress = 0.0;
      _progressNotifier.value = 0.0;
      final snap = session.snapshot;
      _displayHomeScore = snap.homeScore;
      _displayAwayScore = snap.awayScore;
      notifyListeners();
      return;
    }
    _completeCurrentSilently();
    var guard = 0;
    while (session.phase != MatchPhase.finished && session.phase != MatchPhase.halfTime) {
      final beat = _nextRecordedBeat();
      _consumeBeatSilently(beat);
      if (_isHighlight(beat)) {
        if (beat.kind == BeatKind.halftime || beat.kind == BeatKind.fulltime || session.phase == MatchPhase.finished) {
          _waitingForUser = true;
          _paused = false;
          _pauseReason = null;
        } else {
          _paused = true;
          _pauseReason = PauseReason.highlight;
        }
        notifyListeners();
        return;
      }
      if (++guard > 2000) break;
    }
    if (session.phase == MatchPhase.halfTime || session.phase == MatchPhase.finished) {
      _waitingForUser = true;
      _paused = false;
      _pauseReason = null;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _progressNotifier.dispose();
    super.dispose();
  }
}
