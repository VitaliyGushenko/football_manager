import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

import '../../services/audio/audio_service.dart';
import 'frame_clock.dart';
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

/// Публичное состояние прицеливания ручного удара для UI и рендера.
class ManualShotAim {
  const ManualShotAim({
    required this.aim,
    required this.targetY,
    required this.charging,
    required this.power,
  });

  /// Нормализованное направление -1..1 (левая/правая сторона створа).
  final double aim;

  /// Координата Y на линии ворот, куда показывает стрелка.
  final double targetY;

  /// Идёт ли сейчас заряд силы после второго нажатия.
  final bool charging;

  /// Сила удара 0..1.
  final double power;

  /// Попадает ли выбранная точка в створ ворот (между штангами).
  bool get onTarget => targetY >= 30.34 && targetY <= 37.66;
}

/// Причина автоматической или ручной паузы матча.
enum PauseReason { user, redCard, injury, assistantUrgent, assistantImportant, menu, lifecycle, highlight }

extension PauseReasonLabel on PauseReason {
  String get label => switch (this) {
        PauseReason.user => ArbStrings.ui_356,
        PauseReason.redCard => ArbStrings.ui_357,
        PauseReason.injury => ArbStrings.ui_1323,
        PauseReason.assistantUrgent => ArbStrings.ui_358,
        PauseReason.assistantImportant => ArbStrings.ui_359,
        PauseReason.menu => ArbStrings.ui_360,
        PauseReason.lifecycle => ArbStrings.ui_361,
        PauseReason.highlight => ArbStrings.ui_362,
      };
}

/// Управляет проигрыванием потока тактов: часы, скорость, пауза, лента,
/// пропуск и постановка приказов в очередь. Не содержит UI-логики.
class MatchFlowController extends ChangeNotifier implements MatchPlayback, MatchFrameProvider {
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
    _refreshContinuousBeat();
    _clock = MatchFrameClock(_onTick)..start();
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
  ContinuousMatchSession? _continuous;

  /// Полный кадр мира в метрах для 3D-рендера (только непрерывный движок).
  @override
  MatchRenderFrame? get renderFrame => _continuous?.renderFrame();

  @override
  MatchRenderFrame? renderFrameAt(double alpha) =>
      _continuous?.renderFrameInterpolated(alpha);

  @override
  double get renderAlpha => _continuous?.renderAlpha ?? 1.0;

  MatchFrameClock? _clock;
  bool _disposed = false;

  MatchBeat? _currentBeat;
  double _progress = 0;
  double _beatRealDuration = 1;
  int _displayHomeScore = 0;
  int _displayAwayScore = 0;
  int _menuDepth = 0;
  bool _paused = false;
  bool _waitingForUser = false;
  double _speed = 1.0;
  String? _lastSeenAssistantAlertId;
  PauseReason? _pauseReason;
  double _continuousNotifyAccum = 0;
  bool _skipping = false;
  bool _cancelSkip = false;
  double _skipProgress = 0;
  bool _manualWasOnPitch = false;

  bool get isSkipping => _skipping;
  double get skipProgress => _skipProgress;

  /// Отдельный поток кадрового прогресса: поле перерисовывается каждый кадр,
  /// а боковая панель — только при смене состояния/такта.
  final ValueNotifier<double> _progressNotifier = ValueNotifier<double>(0);
  @override
  ValueListenable<double> get progressListenable => _progressNotifier;
  final ValueNotifier<double> _skipNotifier = ValueNotifier<double>(0);
  ValueListenable<double> get skipProgressListenable => _skipNotifier;

  final List<FeedEntry> _feed = [];
  List<MatchReplayFrame>? _continuousReplayCache;
  int _continuousReplayCacheCount = -1;

  /// All played and skipped match chunks for replay. The converted list is
  /// cached until new chunks arrive.
  List<MatchReplayFrame> get replayFrames {
    final src = _continuous!.replayFrames;
    if (_continuousReplayCache == null ||
        _continuousReplayCacheCount != src.length) {
      _continuousReplayCache = List<MatchReplayFrame>.unmodifiable([
        for (final f in src)
          MatchReplayFrame(
            beat: f.beat,
            snapshotBefore: f.snapshotBefore,
            phaseAfter: f.phaseAfter,
            renderTrack: f.renderTrack,
          ),
      ]);
      _continuousReplayCacheCount = src.length;
    }
    return _continuousReplayCache!;
  }

  /// Lightweight replay access for per-frame consumers (no full list copies).
  int get replayFrameCount => _continuous?.replayFrames.length ?? 0;

  /// Last [count] recorded replay chunks without copying the whole history.
  List<MatchReplayFrame> recentReplayFrames(int count) {
    if (count <= 0) return const <MatchReplayFrame>[];
    final src = _continuous!.replayFrames;
    final start = src.length > count ? src.length - count : 0;
    return [
      for (var i = start; i < src.length; i++)
        MatchReplayFrame(
          beat: src[i].beat,
          snapshotBefore: src[i].snapshotBefore,
          phaseAfter: src[i].phaseAfter,
          renderTrack: src[i].renderTrack,
        ),
    ];
  }

  /// Single replay chunk by index (no list copy).
  MatchReplayFrame? replayFrameAt(int index) {
    final src = _continuous!.replayFrames;
    if (index < 0 || index >= src.length) return null;
    final f = src[index];
    return MatchReplayFrame(
      beat: f.beat,
      snapshotBefore: f.snapshotBefore,
      phaseAfter: f.phaseAfter,
      renderTrack: f.renderTrack,
    );
  }

  int get replayRenderTrackCount => _continuous?.replayFrames.length ?? 0;

  ReplayRenderTrack? replayRenderTrackAt(int index) {
    final frames = _continuous?.replayFrames;
    if (frames == null || index < 0 || index >= frames.length) return null;
    return frames[index].renderTrack;
  }

  static const List<double> availableSpeeds = [0.5, 1.0, 2.0, 4.0];

  /// Во сколько раз медленнее реального времени идёт матч в карьере игрока:
  /// 5/3 (~1.67×, 0.6 от базового темпа; в 1.5 раза быстрее прежних 2.5×).
  static const double playerMatchSlowdown = 5 / 3;

  /// Замедление матча во время прицеливания ручного удара.
  static const double manualAimTimeScale = 0.2;

  /// Минимальная сила удара и время зарядки от минимума до максимума.
  static const double manualShotMinPower = 0.25;
  static const double manualShotChargeSeconds = 0.9;

  bool _manualAiming = false;
  bool _manualCharging = false;
  double _manualAimPhase = 0.0;
  double _manualAimValue = 0.0;
  double _manualShotPower = 0.0;
  double _manualAimSweepSeconds = 1.0;
  final ValueNotifier<ManualShotAim?> _manualShotAimNotifier =
      ValueNotifier<ManualShotAim?>(null);

  /// Текущее состояние прицеливания удара или null, если прицел не активен.
  ManualShotAim? get manualShotAim => _manualShotAimNotifier.value;

  /// Уведомления об изменении прицела/силы для лёгкого обновления кнопки.
  ValueListenable<ManualShotAim?> get manualShotAimListenable =>
      _manualShotAimNotifier;

  bool get isAimingShot => _manualAiming;
  bool get isChargingShot => _manualAiming && _manualCharging;

  /// Множитель темпа симуляции с учётом замедления при прицеливании.
  double get playbackTimeScale => _manualAiming ? manualAimTimeScale : 1.0;

  /// Масштаб хода симуляции относительно реального времени.
  double get paceScale => isPlayerMatch ? 1.0 / playerMatchSlowdown : 1.0;

  @override
  MatchBeat? get currentBeat => _currentBeat;
  @override
  double get progress => _progress;
  double get speed => _speed * paceScale;

  /// Причина текущей паузы (если она есть).
  PauseReason? get pauseReason {
    if (_menuDepth > 0) return PauseReason.menu;
    if (_paused) return _pauseReason ?? PauseReason.user;
    return null;
  }

  String? get pauseReasonLabel => pauseReason?.label;

  HalfTimeSummary? get halfTimeSummary => session.halfTimeSummary;
  List<FeedEntry> get feed => List<FeedEntry>.unmodifiable(_feed);

  /// Lightweight feed access for per-frame consumers (no list copying).
  int get feedCount => _feed.length;
  FeedEntry feedAt(int index) => _feed[index];

  bool get userIsHome => session.userIsHome;
  @override
  Club get userClub => session.userClub;
  Club get opponentClub => session.opponentClub;

  // --- Ручное управление персонажем -----------------------------------------
  bool get isPlayerMatch => career.mode == CareerMode.player;
  bool get manualPlayerOnPitch => _continuous?.manualPlayerOnPitch ?? false;
  bool get manualPlayerOnBench => _continuous?.manualPlayerOnBench ?? false;
  bool get manualPlayerAppeared => _continuous?.manualPlayerAppeared ?? false;
  String get manualPlayerExitReason => _continuous?.manualPlayerExitReason ?? '';
  bool get manualPlayerIsOwner => _continuous?.manualPlayerIsOwner ?? false;
  double get manualMoveX => _continuous?.manualMoveX ?? 0.0;
  double get manualMoveY => _continuous?.manualMoveY ?? 0.0;
  double get manualCallCooldownRemaining =>
      _continuous?.manualCallCooldownRemaining ?? 0.0;
  double get manualCallWindowRemaining =>
      _continuous?.manualCallWindowRemaining ?? 0.0;
  bool get manualCanShoot => _continuous?.manualCanShoot ?? false;

  void setManualInput(PlayerMatchInput input) {
    if (!isPlayerMatch || _continuous == null) return;
    final c = _continuous!;
    if (_manualAiming) {
      if (input.pass || input.callForPass) {
        _cancelManualAim();
        c.setManualInput(input);
        return;
      }
      if (!c.manualCanShoot ||
          _paused ||
          _waitingForUser ||
          c.phase == MatchPhase.halfTime ||
          c.phase == MatchPhase.finished) {
        _cancelManualAim();
        c.setManualInput(input);
        return;
      }
      if (!_manualCharging) {
        if (input.shoot) {
          _manualCharging = true;
          _manualShotPower = manualShotMinPower;
          _publishManualAim();
          notifyListeners();
        }
      } else if (!input.shoot && !input.shootHold) {
        final aim = _manualAimValue;
        final power = _manualShotPower;
        _cancelManualAim(notify: false);
        c.setManualInput(
          PlayerMatchInput(
            moveX: input.moveX,
            moveY: input.moveY,
            shoot: true,
            shootAim: aim,
            shootPower: power,
          ),
        );
        notifyListeners();
        return;
      }
      // Движение продолжаем, но удар/отбор в симуляцию не отправляем.
      c.setManualInput(
        PlayerMatchInput(moveX: input.moveX, moveY: input.moveY),
      );
      return;
    }
    if (input.shoot && c.manualCanShoot && !_paused && !_waitingForUser) {
      _beginManualAim();
      c.setManualInput(
        PlayerMatchInput(moveX: input.moveX, moveY: input.moveY),
      );
      return;
    }
    c.setManualInput(input);
  }

  void clearManualInput() {
    _cancelManualAim();
    _continuous?.clearManualInput();
  }

  void _publishManualAim() {
    if (!_manualAiming) {
      if (_manualShotAimNotifier.value != null) {
        _manualShotAimNotifier.value = null;
      }
      return;
    }
    _manualShotAimNotifier.value = ManualShotAim(
      aim: _manualAimValue,
      targetY: 34.0 + _manualAimValue * ContinuousMatchSession.manualAimHalfRange,
      charging: _manualCharging,
      power: _manualShotPower,
    );
  }

  void _beginManualAim() {
    if (_manualAiming) return;
    _manualAiming = true;
    _manualCharging = false;
    _manualAimPhase = 0.0;
    _manualAimValue = 0.0;
    _manualShotPower = manualShotMinPower;
    _manualAimSweepSeconds = _continuous?.manualAimSweepSeconds ?? 1.0;
    _publishManualAim();
    notifyListeners();
  }

  void _cancelManualAim({bool notify = true}) {
    if (!_manualAiming && _manualShotAimNotifier.value == null) return;
    _manualAiming = false;
    _manualCharging = false;
    _manualAimPhase = 0.0;
    _manualAimValue = 0.0;
    _manualShotPower = 0.0;
    _publishManualAim();
    if (notify) notifyListeners();
  }

  static double _triangleAim(double phase) {
    final p = phase % 1.0;
    if (p < 0.25) return p / 0.25;
    if (p < 0.75) return 1.0 - (p - 0.25) / 0.25;
    return -1.0 + (p - 0.75) / 0.25;
  }

  void _advanceManualAim(double realSeconds) {
    if (!_manualAiming || realSeconds <= 0) return;
    if (_manualCharging) {
      _manualShotPower = (_manualShotPower +
              realSeconds *
                  (1.0 - manualShotMinPower) /
                  manualShotChargeSeconds)
          .clamp(manualShotMinPower, 1.0)
          .toDouble();
    } else {
      _manualAimPhase =
          (_manualAimPhase + realSeconds / math.max(0.1, _manualAimSweepSeconds)) %
              1.0;
      _manualAimValue = _triangleAim(_manualAimPhase);
    }
    _publishManualAim();
  }

  /// Ускоренно прогоняет матч игрока до выхода персонажа на поле (или до
  /// конца матча, если выход не состоялся). Используется только в режиме игрока.
  Future<void> fastForwardToPlayerEntry() async {
    if (!isPlayerMatch || _disposed || _continuous == null) return;
    final c = _continuous!;
    if (c.manualPlayerOnPitch && c.manualPlayerAppeared) return;
    if (c.phase == MatchPhase.finished || c.phase == MatchPhase.halfTime) return;
    if (_skipping) return;
    _beginSkip();
    try {
      await _skipContinuousChunks(
        (ctrl) => c.phase == MatchPhase.finished || c.manualPlayerOnPitch,
        (ctrl) => c.matchEndSimulation,
      );
      _refreshContinuousBeat();
      _syncScoresFromSession();
      if (!_cancelSkip) {
        _waitingForUser = c.phase == MatchPhase.finished || c.phase == MatchPhase.halfTime;
        _paused = false;
        _pauseReason = null;
        _manualWasOnPitch = c.manualPlayerOnPitch;
      }
    } finally {
      _endSkip();
      if (!_disposed) notifyListeners();
    }
  }
  String get homeClubId => session.homeClub.id;
  String get awayClubId => session.awayClub.id;
  int get homeScore => _displayHomeScore;
  int get awayScore => _displayAwayScore;

  bool get inShootout =>
      _continuous?.inShootout ??
      (session.report?.decidedOnPenalties == true);

  int? get shootoutHome =>
      _continuous?.shootoutHome ?? session.report?.shootoutHome;

  int? get shootoutAway =>
      _continuous?.shootoutAway ?? session.report?.shootoutAway;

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

  String get clockLabel => session.displayClock;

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

  // ---------------------------------------------------------------------------
  // Проигрывание
  // ---------------------------------------------------------------------------

  void _onTick(double elapsedMs) {
    if (_disposed) return;
    _onContinuousTick(elapsedMs);
  }

  /// Для тестов: один тик реального времени [elapsedMs] миллисекунд.
  @visibleForTesting
  void debugTick(double elapsedMs) => _onContinuousTick(elapsedMs);

  void _onContinuousTick(double elapsedMs) {
    if (_skipping) return;
    final c = _continuous!;
    if (_waitingForUser ||
        c.phase == MatchPhase.finished ||
        c.phase == MatchPhase.halfTime) {
      return;
    }
    if (_paused || _menuDepth > 0) return;
    final effectiveMs = elapsedMs < 12.0 ? 16.0 : elapsedMs.clamp(0.0, 120.0);
    final realSeconds = effectiveMs / 1000.0;
    if (_manualAiming) {
      final live = c.phase == MatchPhase.firstHalf ||
          c.phase == MatchPhase.secondHalf;
      if (!live || !c.manualCanShoot || !c.manualPlayerOnPitch) {
        _cancelManualAim();
      } else {
        _advanceManualAim(realSeconds);
      }
    }
    final simDelta = realSeconds * _speed * paceScale * playbackTimeScale;
    final wasWaiting = _waitingForUser;
    final wasPaused = _paused;
    final prevAlertId = session.activeAssistantAlert?.id;
    final prevHome = _displayHomeScore;
    final prevAway = _displayAwayScore;
    c.advance(simDelta);
    if (_manualAiming &&
        (c.phase == MatchPhase.halfTime || c.phase == MatchPhase.finished)) {
      _cancelManualAim();
    }
    final events = _drainContinuousEvents();
    // Положения игроков и мяча должны обновляться каждый тик таймера (~60 Гц):
    // иначе поле движется рывками. Боковую панель обновляем реже, через
    // notifyListeners ниже.
    _refreshContinuousBeat();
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
    if (isPlayerMatch) {
      final onPitch = c.manualPlayerOnPitch;
      if (_manualWasOnPitch &&
          !onPitch &&
          c.phase != MatchPhase.halfTime &&
          c.phase != MatchPhase.finished) {
        _paused = true;
        _pauseReason = PauseReason.user;
        c.clearManualInput();
      }
      _manualWasOnPitch = onPitch;
    }
    if (events.any(
      (e) =>
          e.type == BeatEventType.injury && e.clubId == session.userClub.id,
    )) {
      // Если вынужденная замена уже состоялась, травмированного на поле нет
      // и пауза не нужна. Пауза остаётся только когда замены невозможны
      // (не осталось слотов/запасных) и игрок физически остался на поле.
      final snapAfterInjury = session.snapshot;
      final injuredStillOnPitch =
          (session.userIsHome ? snapAfterInjury.homeInactive : snapAfterInjury.awayInactive)
              .any((p) => p.injured);
      if (injuredStillOnPitch) {
        _paused = true;
        _pauseReason = PauseReason.injury;
      }
    }
    final alert = session.activeAssistantAlert;
    if (!isPlayerMatch && alert != null && alert.id != _lastSeenAssistantAlertId) {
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
    // Полная перестройка экрана — только по значимым событиям/смене состояния
    // или ~4 раза в секунду для обновления снимка; поле получает кадры через
    // отдельный progressListenable.
    _continuousNotifyAccum += simDelta;
    final changed = events.isNotEmpty ||
        _displayHomeScore != prevHome ||
        _displayAwayScore != prevAway ||
        _waitingForUser != wasWaiting ||
        _paused != wasPaused ||
        alert?.id != prevAlertId;
    if (changed || _continuousNotifyAccum >= 0.25) {
      _continuousNotifyAccum = 0;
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
      // В ленту попадают значимые события, а не сотни коротких пасов.
      final isRoutinePass = e.type == BeatEventType.commentary &&
          (e.text.contains(ArbStrings.routinePassShort) ||
              e.text.contains(ArbStrings.routinePassLong) ||
              e.text.contains(ArbStrings.routineClear) ||
              e.text.contains(ArbStrings.routineMisplaced));
      if (isRoutinePass) continue;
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

  void _syncScoresFromSession() {
    final snap = session.snapshot;
    _displayHomeScore = snap.homeScore;
    _displayAwayScore = snap.awayScore;
  }

  void _beginSkip() {
    _skipping = true;
    _cancelSkip = false;
    _skipProgress = 0;
    _skipNotifier.value = 0;
    _paused = false;
    _pauseReason = null;
  }

  void _endSkip() {
    _skipping = false;
    _cancelSkip = false;
    _skipProgress = 0;
    _skipNotifier.value = 0;
  }

  void cancelSkip() {
    if (_skipping) _cancelSkip = true;
  }

  /// Продвинуть live-симуляцию небольшими порциями, уступая кадр UI-потоку.
  Future<void> _skipContinuousChunks(
    bool Function(MatchFlowController c) done,
    double Function(MatchFlowController c) totalSim,
  ) async {
    final c = _continuous!;
    while (!_cancelSkip && !done(this) && !_disposed) {
      if (c.phase == MatchPhase.halfTime) {
        _waitingForUser = false;
        c.startSecondHalf();
        _drainContinuousEvents();
      }
      final ctrl = this;
      final total = totalSim(ctrl);
      final current = c.simTimeSeconds;
      final step = total > current ? (total - current).clamp(0.5, 2.0) : 2.0;
      c.advance(step.toDouble());
      _drainContinuousEvents();
      final elapsed = (c.simTimeSeconds / (total <= 0 ? 1 : total)).clamp(0.0, 1.0).toDouble();
      _skipProgress = elapsed;
      _skipNotifier.value = elapsed;
      _progress = 0.0;
      _progressNotifier.value = 0.0;
      _syncScoresFromSession();
      notifyListeners();
      // Даём Flutter отрисовать прогресс и обработать отмену.
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    _refreshContinuousBeat();
    _progress = 0.0;
    _progressNotifier.value = 0.0;
    _syncScoresFromSession();
  }

  void _playSfxForEvent(BeatEventType type) {
    switch (type) {
      case BeatEventType.goal:
        AudioService.instance.playSfx('goal');
        AudioService.instance.pulseCrowd(boost: 0.28, holdMs: 1100);
        unawaited(HapticFeedback.mediumImpact());
        break;
      case BeatEventType.miss:
      case BeatEventType.woodwork:
        AudioService.instance.playSfx('miss');
        AudioService.instance.pulseCrowd(boost: 0.16, holdMs: 700);
        break;
      case BeatEventType.block:
        AudioService.instance.pulseCrowd(boost: 0.12, holdMs: 550);
        break;
      case BeatEventType.entry:
        AudioService.instance.pulseCrowd(boost: 0.10, holdMs: 550);
        break;
      case BeatEventType.save:
        AudioService.instance.playSfx('save');
        AudioService.instance.pulseCrowd(boost: 0.18, holdMs: 750);
        unawaited(HapticFeedback.selectionClick());
        break;
      case BeatEventType.kickoff:
      case BeatEventType.halftime:
      case BeatEventType.fulltime:
        AudioService.instance.playSfx('whistle');
        break;
      case BeatEventType.foul:
        AudioService.instance.playSfx('whistle');
        unawaited(HapticFeedback.selectionClick());
        break;
      case BeatEventType.substitution:
        AudioService.instance.pulseCrowd(boost: 0.06, holdMs: 500);
        break;
      case BeatEventType.yellowCard:
        AudioService.instance.playSfx('card');
        unawaited(HapticFeedback.lightImpact());
        break;
      case BeatEventType.redCard:
        AudioService.instance.playSfx('card');
        AudioService.instance.pulseCrowd(boost: 0.20, holdMs: 800);
        unawaited(HapticFeedback.heavyImpact());
        break;
      default:
        break;
    }
  }

  /// Автопауза при сворачивании приложения: при возврате матч ждёт кнопки
  /// «Продолжить».
  void pauseFromLifecycle() {
    if (_waitingForUser || session.phase == MatchPhase.finished) return;
    if (!_paused) {
      _paused = true;
      _pauseReason = PauseReason.lifecycle;
      clearManualInput();
      notifyListeners();
    }
  }

  /// Пауза / продолжение. В перерыве и после матча не работает.
  void togglePause() {
    if (_waitingForUser || session.phase == MatchPhase.finished) return;
    _paused = !_paused;
    _pauseReason = _paused ? PauseReason.user : null;
    if (_paused) clearManualInput();
    notifyListeners();
  }

  void resume() {
    if (!_paused && _menuDepth == 0) return;
    if (_waitingForUser || session.phase == MatchPhase.finished) return;
    _paused = false;
    _pauseReason = null;
    notifyListeners();
  }

  void setAutoPauseOnImportant(bool value) {
    if (autoPauseOnImportant == value) return;
    autoPauseOnImportant = value;
    notifyListeners();
  }

  void setSpeed(double value) {
    if (!availableSpeeds.contains(value)) return;
    // В матче игрока, пока персонаж на поле, скорость не меняется.
    if (isPlayerMatch && manualPlayerOnPitch) return;
    _speed = value;
    notifyListeners();
  }

  void cycleSpeed() {
    final index = availableSpeeds.indexOf(_speed);
    setSpeed(availableSpeeds[(index + 1) % availableSpeeds.length]);
  }

  /// После `dispose()` контроллер мог ещё получить отложенный ответ диалога
  /// или таймера: уведомления слушателей в этом состоянии недопустимы.
  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  /// Открытие/закрытие оверлея (тактика, замена, подтверждение выхода).
  void pushMenuPause() {
    _menuDepth++;
    clearManualInput();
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
    _continuous!.startSecondHalf();
    _drainContinuousEvents();
    _refreshContinuousBeat();
    _progress = 0.0;
    _progressNotifier.value = 0.0;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Пропуск отрезков
  // ---------------------------------------------------------------------------

  /// Пропустить текущий тайм до перерыва или финального свистка.
  /// Не блокирует UI-поток: live-матч продвигается порциями с отменой.
  Future<void> skipCurrentHalf() async {
    if (_skipping || _disposed) return;
    if (isPlayerMatch && manualPlayerOnPitch) return;
    if (session.phase == MatchPhase.finished || session.phase == MatchPhase.halfTime) return;
    _beginSkip();
    try {
      final c = _continuous!;
      final firstHalf = c.phase == MatchPhase.firstHalf;
      await _skipContinuousChunks(
        (ctrl) => firstHalf ? c.phase != MatchPhase.firstHalf : c.phase == MatchPhase.finished,
        (ctrl) => firstHalf ? c.firstHalfEndSimulation : c.matchEndSimulation,
      );
      if (_cancelSkip) {
        _refreshContinuousBeat();
        _syncScoresFromSession();
        return;
      }
      _refreshContinuousBeat();
      _syncScoresFromSession();
      _waitingForUser = c.phase == MatchPhase.halfTime || c.phase == MatchPhase.finished;
      _paused = false;
      _pauseReason = null;
    } finally {
      _endSkip();
      if (!_disposed) notifyListeners();
    }
  }

  /// Пропустить матч целиком (включая перерыв).
  Future<void> skipToEnd() async {
    if (_skipping || _disposed) return;
    if (isPlayerMatch && manualPlayerOnPitch) return;
    if (session.phase == MatchPhase.finished) return;
    _beginSkip();
    try {
      final c = _continuous!;
      await _skipContinuousChunks(
        (ctrl) => c.phase == MatchPhase.finished,
        (ctrl) => c.matchEndSimulation,
      );
      _refreshContinuousBeat();
      _syncScoresFromSession();
      if (!_cancelSkip) {
        _waitingForUser = c.phase == MatchPhase.finished;
        _paused = false;
        _pauseReason = null;
      }
    } finally {
      _endSkip();
      if (!_disposed) notifyListeners();
    }
  }

  /// Промотать до следующего ключевого события (гол, красная, сейв, перерыв,
  /// конец матча) и остановиться на нём с паузой.
  Future<void> skipToNextHighlight() async {
    if (_skipping || _disposed) return;
    if (isPlayerMatch && manualPlayerOnPitch) return;
    if (session.phase == MatchPhase.finished || session.phase == MatchPhase.halfTime) return;
    _beginSkip();
    try {
      final c = _continuous!;
      _paused = false;
      _pauseReason = null;
      var guard = 0;
      while (!_cancelSkip &&
          guard++ < 4000 &&
          c.phase != MatchPhase.halfTime &&
          c.phase != MatchPhase.finished) {
        c.advance(0.4);
        final events = _drainContinuousEvents();
        _refreshContinuousBeat();
        _syncScoresFromSession();
        if (events.any((e) =>
            e.type == BeatEventType.goal ||
            e.type == BeatEventType.save ||
            e.type == BeatEventType.block ||
            e.type == BeatEventType.redCard)) {
          break;
        }
        if (guard % 4 == 0) {
          _skipNotifier.value = (guard / 4000).clamp(0.0, 1.0);
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
      }
      if (c.phase == MatchPhase.halfTime || c.phase == MatchPhase.finished) {
        _waitingForUser = true;
        _paused = false;
        _pauseReason = null;
      } else if (!_cancelSkip) {
        _paused = true;
        _pauseReason = PauseReason.highlight;
      }
      _progress = 0.0;
      _progressNotifier.value = 0.0;
      _syncScoresFromSession();
    } finally {
      _endSkip();
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _clock?.dispose();
    _clock = null;
    _skipping = false;
    _cancelSkip = true;
    _progressNotifier.dispose();
    _skipNotifier.dispose();
    _manualShotAimNotifier.dispose();
    super.dispose();
  }
}
