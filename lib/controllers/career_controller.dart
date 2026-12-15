import 'package:flutter/foundation.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

import '../services/save/save_repository.dart';

/// Управляет состоянием карьеры, симуляцией дней и автосохранением.
class CareerController extends ChangeNotifier {
  CareerController({
    required this.data,
    required CareerState initialState,
    required this.repository,
  }) : _state = initialState;

  final GameData data;
  final SaveRepository repository;

  CareerState _state;
  bool _busy = false;
  String? _error;
  MatchReport? _lastMatchReport;
  DateTime? _lastSavedAt;

  CareerState get state => _state;
  bool get busy => _busy;
  String? get error => _error;
  MatchReport? get lastMatchReport => _lastMatchReport;
  DateTime? get lastSavedAt => _lastSavedAt;

  Club? get club => data.clubById(_state.clubId);
  League? get league {
    final current = club;
    return current == null ? null : data.leagueById(current.leagueId);
  }

  Fixture? get nextFixture => CareerEngine.nextUserFixture(data, _state);
  bool get seasonFinished => CareerEngine.isSeasonFinished(data, _state);

  List<TableRow> get table {
    final currentLeague = league;
    if (currentLeague == null) return const [];
    return LeagueTable.compute(data, _state, currentLeague.id);
  }

  Future<DaySummary?> advanceDay() async {
    if (_busy) return null;
    _setBusy(true);
    try {
      final summary = CareerEngine.advanceOneDay(data, _state);
      _lastMatchReport = summary.userMatch;
      _error = null;
      await _autosave();
      return summary;
    } catch (error) {
      _error = 'Ошибка симуляции дня: $error';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  Future<AdvanceResult?> advanceToNextMatch() async {
    if (_busy) return null;
    _setBusy(true);
    try {
      final result = CareerEngine.advanceToNextUserMatch(data, _state);
      _lastMatchReport = result.userMatch;
      _error = null;
      await _autosave();
      return result;
    } catch (error) {
      _error = 'Ошибка симуляции матча: $error';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  Future<AdvanceResult?> finishSeason() async {
    if (_busy) return null;
    _setBusy(true);
    try {
      final result = CareerEngine.advanceToEndOfSeason(data, _state);
      _error = null;
      await _autosave();
      return result;
    } catch (error) {
      _error = 'Ошибка симуляции сезона: $error';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Продвигает дни до дня матча пользователя, не симулируя его матч
  /// (для живого текстового матча с перерывом).
  Future<AdvanceResult?> advanceToKickoff() async {
    if (_busy) return null;
    _setBusy(true);
    try {
      final result = CareerEngine.advanceToKickoff(data, _state);
      _lastMatchReport = null;
      _error = null;
      await _autosave();
      return result;
    } catch (error) {
      _error = 'Ошибка продвижения к матчу: $error';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Применяет результат живого матча, тактические изменения из перерыва и завершает день.
  Future<MatchReport?> completeLiveMatch(MatchReport report, {HalfTimeChanges? halfTime}) async {
    if (_busy) return null;
    _setBusy(true);
    try {
      final applied = CareerEngine.completePendingUserMatch(data, _state, report);
      if (applied == null) {
        _error = 'Матч уже завершён или не найден.';
        return null;
      }
      if (halfTime != null && halfTime.hasTacticalChanges) {
        if (halfTime.mentality != null) _state.mentality = halfTime.mentality!;
        if (halfTime.pressing != null) _state.pressing = halfTime.pressing!.clamp(0, 2);
        if (halfTime.tempo != null) _state.tempo = halfTime.tempo!.clamp(0, 2);
        if (halfTime.width != null) _state.width = halfTime.width!.clamp(0, 2);
        if (halfTime.passingStyle != null) _state.passingStyle = halfTime.passingStyle!.clamp(0, 2);
      }
      _lastMatchReport = applied;
      _error = null;
      await _autosave();
      return applied;
    } catch (error) {
      _error = 'Ошибка завершения матча: $error';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  Future<SeasonTransitionResult?> startNextSeason() async {
    if (_busy) return null;
    _setBusy(true);
    try {
      final result = SeasonEngine.startNextSeason(data, _state);
      if (result.success || result.dismissed) {
        _lastMatchReport = null;
        _error = null;
        await _autosave();
      } else {
        _error = result.message;
      }
      return result;
    } catch (error) {
      _error = 'Ошибка перехода сезона: $error';
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Принимает предложение клуба и продолжает карьеру на новом месте.
  Future<bool> acceptJobOffer(String offerId) async {
    if (_busy) return false;
    _setBusy(true);
    try {
      final ok = JobOfferEngine.acceptOffer(data, _state, offerId);
      if (!ok) {
        _error = 'Предложение больше не действительно.';
        return false;
      }
      _lastMatchReport = null;
      _error = null;
      await _autosave();
      return true;
    } catch (error) {
      _error = 'Не удалось принять предложение: $error';
      return false;
    } finally {
      _setBusy(false);
    }
  }

  /// Отклоняет предложение клуба (остаёмся на текущем месте).
  Future<void> declineJobOffer(String offerId) async {
    final before = _state.jobOffers.length;
    _state.jobOffers.removeWhere((offer) => offer.id == offerId);
    if (_state.jobOffers.length == before) return;
    await _autosave();
    notifyListeners();
  }

  /// Завершает карьеру (например, после увольнения, если тренер не принял
  /// ни одно предложение).
  Future<void> endCareer() async {
    _state.careerOver = true;
    if (_state.careerOverReason.isEmpty) {
      _state.careerOverReason = 'Вы решили завершить карьеру.';
    }
    _state.jobOffers.clear();
    await _autosave();
    notifyListeners();
  }

  Future<bool> saveToSlot(int slot) async {
    try {
      await repository.save(slot, _state);
      _lastSavedAt = DateTime.now();
      _error = null;
      return true;
    } catch (error) {
      _error = 'Не удалось сохранить: $error';
      return false;
    }
  }

  Future<bool> loadFromSlot(int slot) async {
    final loaded = await repository.load(slot);
    if (loaded == null) {
      _error = repository.lastError ?? 'Слот пуст';
      notifyListeners();
      return false;
    }
    replaceState(loaded);
    return true;
  }

  Future<void> deleteSlot(int slot) => repository.delete(slot);

  /// Автосохранение и уведомление после изменений, сделанных во вложенных экранах
  /// (тактика, разговоры с игроками, пресса).
  Future<void> commitExternalChange() async {
    await _autosave();
    notifyListeners();
  }

  void replaceState(CareerState state) {
    _state = state;
    _lastMatchReport = null;
    _error = null;
    notifyListeners();
  }

  void markAllNewsRead() {
    var changed = false;
    for (final item in _state.inbox) {
      if (!item.isRead) {
        item.isRead = true;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  Future<void> _autosave() async {
    try {
      await repository.autosave(_state);
      _lastSavedAt = DateTime.now();
    } catch (error) {
      _error = 'Автосохранение не удалось: $error';
    }
  }

  void _setBusy(bool value) {
    _busy = value;
    notifyListeners();
  }
}
