import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

import '../app/news_settings_controller.dart';
import '../services/save/save_repository.dart';
import '../services/simulation/season_simulator.dart';

import '../l10n/arb_consts.dart';
/// Причина остановки автоматического прогона дней.
enum AutoAdvanceStopReason {
  /// Пользователь нажал «Остановить».
  manual,

  /// Следующий день — день матча пользователя (или матч уже сегодня).
  matchDay,

  /// Есть непрочитанные входящие, требующие внимания.
  inbox,

  /// В очереди есть кат-сцена (момент истории), которую нужно показать.
  moment,

  /// Все матчи сезона сыграны.
  seasonFinished,

  /// Карьера завершена.
  careerOver,

  /// Ошибка симуляции дня.
  error,
}

/// Управляет состоянием карьеры, симуляцией дней и автосохранением.
class CareerController extends ChangeNotifier {
  CareerController({
    required this.data,
    required CareerState initialState,
    required this.repository,
    this.autoAdvanceDelay = defaultAutoAdvanceDelay,
  }) : _state = initialState {
    _syncNewsPreferences(notify: false);
    NewsSettingsController.instance.addListener(_onNewsSettingsChanged);
  }

  /// Задержка между днями автоматического прогона.
  static const Duration defaultAutoAdvanceDelay = Duration(milliseconds: 1200);

  GameData data;
  final SaveRepository repository;
  final Duration autoAdvanceDelay;

  CareerState _state;
  SeasonSimulationHandle? _seasonHandle;
  bool _simulatingSeason = false;
  int _simulationDone = 0;
  int _simulationTotal = 1;
  String? _saveError;
  bool _saving = false;

  bool get simulatingSeason => _simulatingSeason;
  double get simulationProgress =>
      _simulationTotal <= 0 ? 0 : (_simulationDone / _simulationTotal).clamp(0.0, 1.0);
  int get simulationDaysDone => _simulationDone;
  String? get saveError => _saveError;
  bool get saving => _saving;
  bool _busy = false;
  bool _disposed = false;
  bool _autoRunning = false;
  AutoAdvanceStopReason? _autoStopReason;
  Timer? _autoTimer;
  String? _error;
  MatchReport? _lastMatchReport;
  DateTime? _lastSavedAt;

  CareerState get state => _state;
  bool get busy => _busy;
  String? get error => _error;
  MatchReport? get lastMatchReport => _lastMatchReport;
  DateTime? get lastSavedAt => _lastSavedAt;

  /// Идёт ли сейчас автоматический прогон дней.
  bool get autoRunning => _autoRunning;

  /// Причина последней остановки автопрогона (если он останавливался).
  AutoAdvanceStopReason? get autoStopReason => _autoStopReason;

  Club? get club => data.clubById(_state.clubId);
  League? get league {
    final current = club;
    return current == null ? null : data.leagueById(current.leagueId);
  }

  // Кэш производных от состояния: экраны (хаб, мир, штаб) вызывают эти
  // геттеры по несколько раз за build, а пересчёт таблиц/поиск следующего
  // матча перебирают сотни матчей. Ключ включает всё, от чего зависит
  // результат, и автоматически инвалидируется при изменении состояния.
  String? _nextFixtureKey;
  Fixture? _nextFixtureCache;
  bool _nextFixtureCached = false;
  String? _tableCacheKey;
  List<TableRow> _tableCache = const [];

  Fixture? get nextFixture {
    final key = '${_state.clubId}|${_state.season}|${isoDate(_state.date)}|'
        '${_state.results.length}|${_state.fixtures.length}';
    if (_nextFixtureCached && _nextFixtureKey == key) return _nextFixtureCache;
    _nextFixtureKey = key;
    _nextFixtureCache = CareerEngine.nextUserFixture(data, _state);
    _nextFixtureCached = true;
    return _nextFixtureCache;
  }

  bool get seasonFinished => CareerEngine.isSeasonFinished(data, _state);

  /// Матч пользователя уже сегодня (или дата матча в прошлом) — день нельзя
  /// двигать автопрогоном, матч нужно играть через матчевый поток.
  bool get matchPendingToday {
    final fixture = nextFixture;
    if (fixture == null) return false;
    return fixture.date.compareTo(isoDate(_state.date)) <= 0;
  }

  /// Матч пользователя — в следующий календарный день.
  bool get matchPendingTomorrow {
    final fixture = nextFixture;
    if (fixture == null) return false;
    final current = _state.date;
    final tomorrow = DateTime(current.year, current.month, current.day).add(const Duration(days: 1));
    return fixture.date == isoDate(tomorrow);
  }

  /// Следующий день автопрогона — день матча пользователя (останавливаемся
  /// перед матчем, не симулируя его молча).
  bool get matchBlocksAutoAdvance => matchPendingToday || matchPendingTomorrow;

  /// Есть ли в очереди кат-сцена для показа.
  bool get hasPendingMoment => !_state.isPlayerCareer && _state.story.cues.isNotEmpty;

  /// Причина, по которой автопрогон нельзя продолжать прямо сейчас, или null.
  AutoAdvanceStopReason? get autoBlockReason {
    if (_state.careerOver) return AutoAdvanceStopReason.careerOver;
    if (seasonFinished) return AutoAdvanceStopReason.seasonFinished;
    // Кат-сцена из очереди моментов останавливает прогон, чтобы UI её показал.
    if (hasPendingMoment) return AutoAdvanceStopReason.moment;
    // Перед матчем приоритет у остановки «день матча»: события и письма
    // останутся доступны в хабе, а следующий автопрогон остановится на них.
    if (matchBlocksAutoAdvance) return AutoAdvanceStopReason.matchDay;
    // Автопрогон останавливают только письма, реально требующие действия;
    // информационные уведомления не должны прерывать симуляцию. В карьере
    // игрока тренерские входящие (контракты, состав, события клуба) не должны
    // блокировать путь к матчу — у игрока нет тренерского экрана входящих.
    if (hasActionableUnreadInbox) {
      return AutoAdvanceStopReason.inbox;
    }
    return null;
  }

  /// Есть ли непрочитанные входящие, требующие действия (они останавливают
  /// автопрогон и открываются по очереди).
  bool get hasActionableUnreadInbox =>
      !_state.isPlayerCareer &&
      _state.inbox.any((message) => !message.isRead && message.requiresAction);

  /// Следующее непрочитанное входящее, требующее действия (по порядку списка).
  InboxMessage? get nextActionableUnreadInbox {
    if (_state.isPlayerCareer) return null;
    for (final message in _state.inbox) {
      if (!message.isRead && message.requiresAction) return message;
    }
    return null;
  }

  List<TableRow> get table {
    final currentLeague = league;
    if (currentLeague == null) return const [];
    final key = '${currentLeague.id}|${_state.season}|${_state.results.length}|${_state.clubId}';
    if (_tableCacheKey == key) return _tableCache;
    final computed = LeagueTable.compute(data, _state, currentLeague.id);
    _tableCacheKey = key;
    _tableCache = computed;
    return computed;
  }

  /// Запускает автоматический переход по дням с задержкой между днями.
  /// Останавливается сам перед матчем, при непрочитанных входящих, в конце
  /// сезона/карьеры или по кнопке «Остановить».
  void startAutoAdvance() {
    if (_disposed || _autoRunning || _busy) return;
    final block = autoBlockReason;
    if (block != null) {
      _autoStopReason = block;
      _notify();
      return;
    }
    _autoStopReason = null;
    _autoRunning = true;
    _notify();
    _scheduleAutoDay(Duration.zero);
  }

  /// Ручная остановка автопрогона (текущий день, если он уже симулируется,
  /// завершается штатно).
  void stopAutoAdvance() {
    if (!_autoRunning) return;
    _cancelAutoTimer();
    _autoRunning = false;
    _autoStopReason = AutoAdvanceStopReason.manual;
    _notify();
  }

  /// Тихая остановка при переходе на другой экран/диалог или сворачивании
  /// приложения — без баннера «остановлено вручную».
  void pauseAutoAdvance() {
    if (!_autoRunning) return;
    _cancelAutoTimer();
    _autoRunning = false;
    _autoStopReason = null;
    _notify();
  }

  void _scheduleAutoDay(Duration delay) {
    _cancelAutoTimer();
    _autoTimer = Timer(delay, _runAutoDay);
  }

  void _cancelAutoTimer() {
    _autoTimer?.cancel();
    _autoTimer = null;
  }

  Future<void> _runAutoDay() async {
    _autoTimer = null;
    if (!_autoRunning || _disposed) return;
    final preBlock = autoBlockReason;
    if (preBlock != null) {
      _finishAuto(preBlock);
      return;
    }
    final summary = await advanceDay();
    if (_disposed) return;
    if (!_autoRunning) return;
    if (summary == null) {
      _finishAuto(AutoAdvanceStopReason.error);
      return;
    }
    final postBlock = autoBlockReason;
    if (postBlock != null) {
      _finishAuto(postBlock);
      return;
    }
    _scheduleAutoDay(autoAdvanceDelay);
  }

  void _finishAuto(AutoAdvanceStopReason reason) {
    _cancelAutoTimer();
    _autoRunning = false;
    _autoStopReason = reason;
    _notify();
  }

  /// Симулирует один день (используется автопрогоном).
  Future<DaySummary?> advanceDay() async {
    if (_busy) return null;
    _setBusy(true);
    try {
      final summary = CareerEngine.advanceOneDay(data, _state);
      _lastMatchReport = summary.userMatch;
      if (summary.userMatch != null) _state.lastMatchReport = summary.userMatch;
      _error = null;
      await _autosave();
      return summary;
    } catch (error) {
      _error = ArbStrings.ui_902((error));
      return null;
    } finally {
      _setBusy(false);
    }
  }

  Future<AdvanceResult?> finishSeason() async {
    if (_busy) return null;
    pauseAutoAdvance();
    _setBusy(true);
    _simulatingSeason = true;
    _simulationDone = 0;
    _simulationTotal = 1;
    _notify();
    try {
      // Доисследование сезона — в фоновом изоляте: UI-поток не блокируется,
      // прогресс обновляется, операцию можно отменить.
      final handle = runSeasonSimulation(
        data: data,
        state: _state,
        onProgress: (done, total) {
          if (_disposed) return;
          _simulationDone = done;
          _simulationTotal = total;
          _notify();
        },
      );
      _seasonHandle = handle;
      final simulated = await handle.future;
      _seasonHandle = null;
      _simulatingSeason = false;
      if (simulated == null) {
        _error = ArbStrings.simulationCancelled;
        _notify();
        return null;
      }
      data = simulated.data;
      _state = simulated.state;
      _syncNewsPreferences(notify: false);
      _error = null;
      await _autosave();
      return AdvanceResult(
        daysAdvanced: simulated.daysAdvanced,
        userMatch: null,
        seasonFinished: seasonFinished,
        days: const [],
      );
    } catch (error) {
      _error = ArbStrings.ui_903((error));
      return null;
    } finally {
      _seasonHandle = null;
      _simulatingSeason = false;
      _setBusy(false);
    }
  }

  /// Отмена фоновой симуляции сезона.
  void cancelSeasonSimulation() {
    final handle = _seasonHandle;
    if (handle == null) return;
    _seasonHandle = null;
    handle.cancel();
  }

  /// Готовит день матча, если до него остался ровно один день: симулирует
  /// остальные матчи этого дня и ставит дату на день матча, не симулируя
  /// матч пользователя. Если матч уже сегодня — ничего не делает.
  /// Прыжков через несколько дней нет: к матчу ведёт автопрогон по дням.
  Future<AdvanceResult?> prepareMatchDay() async {
    if (_busy) return null;
    final fixture = nextFixture;
    if (fixture == null) return null;
    final today = isoDate(_state.date);
    if (fixture.date.compareTo(today) <= 0) {
      return AdvanceResult(
        daysAdvanced: 0,
        userMatch: null,
        seasonFinished: seasonFinished,
        days: const [],
      );
    }
    final current = _state.date;
    final tomorrow = isoDate(DateTime(current.year, current.month, current.day).add(const Duration(days: 1)));
    if (fixture.date != tomorrow) {
      _error = ArbStrings.ui_20;
      _notify();
      return null;
    }
    _setBusy(true);
    try {
      final result = CareerEngine.advanceToKickoff(data, _state);
      _lastMatchReport = null;
      _error = null;
      await _autosave();
      return result;
    } catch (error) {
      _error = ArbStrings.ui_904((error));
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// В карьере игрока: быстро доводит календарь до дня ближайшего матча
  /// (остальные матчи дня симулируются, матч клуба игрока остаётся для
  /// live-экрана). В отличие от [prepareMatchDay] работает и за несколько дней.
  Future<AdvanceResult?> advanceToPlayerMatchDay() async {
    if (_busy) return null;
    final fixture = nextFixture;
    if (fixture == null) return null;
    final today = isoDate(_state.date);
    if (fixture.date.compareTo(today) <= 0) {
      return AdvanceResult(
        daysAdvanced: 0,
        userMatch: null,
        seasonFinished: seasonFinished,
        days: const [],
      );
    }
    _setBusy(true);
    try {
      final result = CareerEngine.advanceToKickoff(data, _state);
      _lastMatchReport = null;
      _error = null;
      await _autosave();
      return result;
    } catch (error) {
      _error = ArbStrings.ui_904((error));
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Применяет результат живого матча и завершает день.
  ///
  /// [savePlan] — итоговая тактика матча, если игрок выбрал «Сделать основной».
  Future<MatchReport?> completeLiveMatch(MatchReport report, {TacticalPlan? savePlan}) async {
    if (_busy) return null;
    _setBusy(true);
    try {
      final applied = CareerEngine.completePendingUserMatch(data, _state, report);
      if (applied == null) {
        _error = ArbStrings.ui_21;
        return null;
      }
      if (savePlan != null) {
        _state.applyTacticalPlan(savePlan);
      }
      _lastMatchReport = applied;
      _state.lastMatchReport = applied;
      _error = null;
      if (_autoStopReason == AutoAdvanceStopReason.matchDay) {
        _autoStopReason = null;
      }
      await _autosave();
      return applied;
    } catch (error) {
      _error = ArbStrings.ui_905((error));
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Быстро симулирует ближайший матч пользователя без живого экрана:
  /// при необходимости прогоняет дни до его даты, применяет результат,
  /// статистику, финансы и новости. Пресс-конференции и установки не запускает.
  Future<MatchReport?> simulateNextMatch() async {
    if (_busy) return null;
    pauseAutoAdvance();
    final fixture = nextFixture;
    if (fixture == null) {
      _error = ArbStrings.ui_207;
      _notify();
      return null;
    }
    if (!_state.isPlayerCareer) {
      final lineupCheck = ResolvedTacticalPlan.validateUserLineup(
        data: data,
        state: _state,
        plan: _state.tacticalPlan,
      );
      if (!lineupCheck.isValid) {
        _error = lineupCheck.hasUnavailable ? ArbStrings.ui_619 : ArbStrings.ui_616;
        _notify();
        return null;
      }
    }
    _setBusy(true);
    try {
      MatchReport? report;
      final today = isoDate(_state.date);
      if (fixture.date.compareTo(today) <= 0) {
        final simulated = MatchEngine.simulate(
          data: data,
          state: _state,
          fixture: fixture,
          detailed: true,
        );
        report = CareerEngine.completePendingUserMatch(data, _state, simulated);
      } else {
        for (var day = 0; day < 400; day++) {
          if (_disposed) return null;
          // Даём кадру отрисоваться между днями, чтобы оверлей не замирал.
          await Future<void>.delayed(Duration.zero);
          if (_disposed) return null;
          final summary = CareerEngine.advanceOneDay(data, _state);
          if (summary.userMatch != null) {
            report = summary.userMatch;
            break;
          }
          if (seasonFinished || _state.careerOver || nextFixture == null) break;
        }
      }
      if (report == null) {
        _error = ArbStrings.ui_21;
        _notify();
        return null;
      }
      _state.recordMatchLessons(report.review?.lessons ?? const []);
      _state.lastMatchWatermark = _state.results.length;
      _lastMatchReport = report;
      _state.lastMatchReport = report;
      _autoStopReason = null;
      _error = null;
      await _autosave();
      return report;
    } catch (error) {
      _error = ArbStrings.ui_905((error));
      _notify();
      return null;
    } finally {
      _setBusy(false);
    }
  }

  Future<SeasonTransitionResult?> startNextSeason() async {
    if (_busy) return null;
    pauseAutoAdvance();
    _setBusy(true);
    try {
      final result = SeasonEngine.startNextSeason(data, _state);
      if (result.success || result.dismissed) {
        _lastMatchReport = null;
        _state.lastMatchReport = null;
        _autoStopReason = null;
        _error = null;
        await _autosave();
      } else {
        _error = result.message;
      }
      return result;
    } catch (error) {
      _error = ArbStrings.ui_906((error));
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Принимает предложение клуба и продолжает карьеру на новом месте.
  Future<bool> acceptJobOffer(String offerId) async {
    if (_busy) return false;
    pauseAutoAdvance();
    _setBusy(true);
    try {
      final ok = JobOfferEngine.acceptOffer(data, _state, offerId);
      if (!ok) {
        _error = ArbStrings.ui_22;
        return false;
      }
      _lastMatchReport = null;
      _state.lastMatchReport = null;
      _autoStopReason = null;
      _error = null;
      await _autosave();
      return true;
    } catch (error) {
      _error = ArbStrings.ui_907((error));
      return false;
    } finally {
      _setBusy(false);
    }
  }

  /// Отклоняет предложение клуба (остаёмся на текущем месте).
  Future<void> declineJobOffer(String offerId) async {
    pauseAutoAdvance();
    final before = _state.jobOffers.length;
    _state.jobOffers.removeWhere((offer) => offer.id == offerId);
    if (_state.jobOffers.length == before) return;
    await _autosave();
    _notify();
  }

  /// Завершает карьеру (например, после увольнения, если тренер не принял
  /// ни одно предложение).
  Future<void> endCareer() async {
    pauseAutoAdvance();
    _state.careerOver = true;
    if (_state.careerOverReason.isEmpty) {
      _state.careerOverReason = ArbStrings.ui_23;
    }
    _state.jobOffers.clear();
    await _autosave();
    _notify();
  }

  Future<bool> saveToSlot(int slot) async {
    try {
      await repository.save(slot, _state);
      _lastSavedAt = DateTime.now();
      _error = null;
      return true;
    } catch (error) {
      _error = ArbStrings.ui_908((error));
      return false;
    }
  }

  Future<bool> loadFromSlot(int slot) async {
    try {
      final loaded = await repository.load(slot);
      if (loaded == null) {
        _error = repository.lastError ?? ArbStrings.ui_24;
        _notify();
        return false;
      }
      replaceState(loaded);
      return true;
    } catch (error) {
      _error = ArbStrings.ui_908('$error');
      _notify();
      return false;
    }
  }

  Future<bool> deleteSlot(int slot) async {
    try {
      await repository.delete(slot);
      return true;
    } catch (error) {
      _error = ArbStrings.ui_908('$error');
      _notify();
      return false;
    }
  }

  /// Автосохранение и уведомление после изменений, сделанных во вложенных экранах
  /// (тактика, разговоры с игроками, пресса).
  Future<void> commitExternalChange() async {
    await _autosave();
    _notify();
  }

  void replaceState(CareerState state) {
    _cancelAutoTimer();
    _autoRunning = false;
    _autoStopReason = null;
    state.newsPreferences = NewsSettingsController.instance.preferences;
    _state = state;
    _lastMatchReport = state.lastMatchReport;
    _error = null;
    _notify();
  }

  void _onNewsSettingsChanged() => _syncNewsPreferences(notify: true);

  void _syncNewsPreferences({required bool notify}) {
    final next = NewsSettingsController.instance.preferences;
    if (_state.newsPreferences == next) return;
    _state.newsPreferences = next;
    if (notify) _notify();
  }

  void markAllNewsRead() {
    var changed = false;
    for (final article in _state.newsFeed) {
      if (!article.isRead) {
        article.isRead = true;
        changed = true;
      }
    }
    if (changed) _notify();
  }

  void markAllInboxRead() {
    var changed = false;
    for (final message in _state.inbox) {
      if (!message.isRead) {
        message.isRead = true;
        changed = true;
      }
    }
    if (_autoStopReason == AutoAdvanceStopReason.inbox && !hasActionableUnreadInbox) {
      _autoStopReason = null;
      changed = true;
    }
    if (changed) _notify();
  }

  void markArticleRead(String articleId) {
    if (_state.markArticleRead(articleId)) _notify();
  }

  void markInboxMessageRead(String messageId) {
    var changed = _state.markInboxMessageRead(messageId);
    if (_autoStopReason == AutoAdvanceStopReason.inbox && !hasActionableUnreadInbox) {
      _autoStopReason = null;
      changed = true;
    }
    if (changed) _notify();
  }

  Future<bool> _autosave() async {
    _saving = true;
    _notify();
    try {
      await repository.autosave(_state);
      _lastSavedAt = DateTime.now();
      _saveError = null;
      return true;
    } catch (error) {
      _saveError = ArbStrings.ui_909((error));
      _error = _saveError;
      // Ошибку автосохранения показываем пользователю, а не глотаем молча.
      _notify();
      return false;
    } finally {
      _saving = false;
      _notify();
    }
  }

  void _setBusy(bool value) {
    _busy = value;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    NewsSettingsController.instance.removeListener(_onNewsSettingsChanged);
    _cancelAutoTimer();
    _autoRunning = false;
    super.dispose();
  }
}
