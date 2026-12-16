import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

import 'match_replay.dart';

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
        PauseReason.user => 'по команде тренера',
        PauseReason.redCard => 'красная карточка',
        PauseReason.assistantUrgent => 'помощник просит внимание',
        PauseReason.assistantImportant => 'важный сигнал помощника',
        PauseReason.menu => 'открыто меню',
        PauseReason.lifecycle => 'приложение было свёрнуто',
        PauseReason.highlight => 'ключевой момент матча',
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
    session = MatchSession(
      data: data,
      state: career,
      fixture: fixture,
      userPlan: userPlan,
      opponentPlan: opponentPlan,
      expectation: expectation,
    );
    _lastTick = DateTime.now();
    _beginNextBeat(notify: false);
    _timer = Timer.periodic(const Duration(milliseconds: 16), (_) => _onTick());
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

  late final MatchSession session;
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

  /// Отдельный поток кадрового прогресса: поле перерисовывается каждый кадр,
  /// а боковая панель — только при смене состояния/такта.
  final ValueNotifier<double> _progressNotifier = ValueNotifier<double>(0);
  @override
  ValueListenable<double> get progressListenable => _progressNotifier;

  final List<FeedEntry> _feed = [];
  final List<MatchReplayFrame> _replayFrames = [];

  /// Все сыгранные и пропущенные такты матча для повтора.
  List<MatchReplayFrame> get replayFrames => List<MatchReplayFrame>.unmodifiable(_replayFrames);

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
    final snapshotBefore = session.snapshot;
    final beat = session.nextBeat();
    _replayFrames.add(MatchReplayFrame(
      beat: beat,
      snapshotBefore: snapshotBefore,
      phaseAfter: session.phase,
    ));
    return beat;
  }

  void _beginNextBeat({bool notify = true}) {
    if (session.phase == MatchPhase.finished) return;
    final beat = _nextRecordedBeat();
    _beginBeat(beat);
    if (notify) notifyListeners();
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
