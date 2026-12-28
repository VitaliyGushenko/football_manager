import 'match_balance.dart';

/// Фаза игры в автомате правил.
enum RulePhase { openPlay, advantagePending }

/// Решение автомата правил, которое движок применяет к матчу.
enum RuleEvent { none, advantageStarted, advantagePlayed, advantageLostAwardFreeKick }

/// Чистый автомат правил для преимущества/отложенного штрафного.
///
/// Не знает о геометрии поля и игроках: движок сообщает, владеет ли
/// пострадавшая команда мячом, а автомат решает, когда свистеть. Это
/// позволяет тестировать логику отдельно от матча.
class MatchRulesEngine {
  MatchRulesEngine({double advantageChance = MatchBalance.advantageChance})
    : _advantageChance = advantageChance;

  final double _advantageChance;
  RulePhase _phase = RulePhase.openPlay;
  bool _fouledTeamHasBall = false;
  double _advantageUntil = 0;

  RulePhase get phase => _phase;
  bool get advantagePending => _phase == RulePhase.advantagePending;
  double get advantageRemaining =>
      _phase == RulePhase.advantagePending ? (_advantageUntil) : 0;

  /// Регистрирует фол. [chanceRoll] — детерминированное число [0,1).
  /// Возвращает [RuleEvent.advantageStarted], если судья даёт играть дальше,
  /// иначе [RuleEvent.none] — движок сразу назначает стандарт.
  RuleEvent onFoul({
    required double simTime,
    required double chanceRoll,
    required bool fouledTeamHasBall,
  }) {
    _fouledTeamHasBall = fouledTeamHasBall;
    if (fouledTeamHasBall && chanceRoll < _advantageChance) {
      _phase = RulePhase.advantagePending;
      _advantageUntil = simTime + MatchBalance.advantageWindow;
      return RuleEvent.advantageStarted;
    }
    _phase = RulePhase.openPlay;
    return RuleEvent.none;
  }

  /// Тик автомата. [fouledTeamHasBall] — сохраняет ли пострадавшая команда
  /// мяч прямо сейчас (владение или пас в пользу своей команды).
  RuleEvent tick({
    required double simTime,
    required bool fouledTeamHasBall,
  }) {
    if (_phase != RulePhase.advantagePending) return RuleEvent.none;
    _fouledTeamHasBall = fouledTeamHasBall;
    if (!fouledTeamHasBall) {
      _phase = RulePhase.openPlay;
      return RuleEvent.advantageLostAwardFreeKick;
    }
    if (simTime >= _advantageUntil) {
      _phase = RulePhase.openPlay;
      return RuleEvent.advantagePlayed;
    }
    return RuleEvent.none;
  }

  /// Сброс при стандарте/перерыве/голе.
  void reset() {
    _phase = RulePhase.openPlay;
    _fouledTeamHasBall = false;
    _advantageUntil = 0;
  }

  /// Последнее известное состояние владения пострадавшей команды (для
  /// отладки/тестов).
  bool get fouledTeamHasBall => _fouledTeamHasBall;
}
