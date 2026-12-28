import 'dart:math';

import 'value_estimator.dart';

/// Единая рыночная модель зарплат: запрос игрока зависит от его уровня,
/// возраста и репутации клуба, который платит, а не только от текущей
/// зарплаты. Используется трансферами, продлением контракта и ИИ.
class WageModel {
  const WageModel._();

  /// Поправка на уровень клуба: скромные клубы платят меньше, топ-клубы —
  /// заметно больше при том же уровне игрока.
  static double clubFactor(int clubReputation) =>
      (0.80 + max(0, clubReputation - 45) * 0.013).clamp(0.75, 1.45).toDouble();

  /// Рыночная недельная зарплата игрока в клубе с репутацией [clubReputation].
  static int marketWeeklyWage({
    required int overall,
    required int age,
    required int clubReputation,
  }) {
    final base = estimateWeeklyWage(overall, age).toDouble();
    return _round(base * clubFactor(clubReputation));
  }

  /// Запрос зарплаты при переходе в другой клуб. Игрок не идёт на понижение
  /// зарплаты (если он не в списке на трансфер и не демотивирован), а рынок
  /// задаёт цену от уровня игрока и репутации покупателя.
  static int transferDemand({
    required int currentWage,
    required int overall,
    required int age,
    required int buyerReputation,
    double form = 0,
    bool unhappy = false,
  }) {
    final current = max(currentWage, 1000).toDouble();
    final market = marketWeeklyWage(
      overall: overall,
      age: age,
      clubReputation: buyerReputation,
    ).toDouble();
    final formFactor = 1.0 + max(0.0, form) * 0.12;
    final unhappyFactor = unhappy ? 0.90 : 1.0;
    // Даже если рыночная оценка ниже текущей зарплаты (элитные клубы платят
    // больше «средней» формулы), переход обычно подразумевает повышение.
    final raw = max(market, current * 1.05) * formFactor * unhappyFactor;
    final cap = max(current * 3.5, market * 2.0);
    return _round(raw.clamp(1000.0, cap));
  }

  /// Запрос зарплаты при продлении контракта в текущем клубе.
  static int renewalDemand({
    required int currentWage,
    required int overall,
    required int age,
    required int clubReputation,
    double form = 0,
    double morale = 70,
    double leverage = 1.0,
    double ambition = 1.0,
  }) {
    final current = max(currentWage, 1000).toDouble();
    final market = marketWeeklyWage(
      overall: overall,
      age: age,
      clubReputation: clubReputation,
    ).toDouble();
    final base = max(market, current * 1.08);
    final formFactor = 1.0 + max(0.0, form) * 0.12;
    final moraleFactor = morale >= 80 ? 1.04 : (morale < 45 ? 0.94 : 1.0);
    final raw = base * formFactor * moraleFactor * leverage * ambition;
    final cap = max(current * 2.8, market * 2.0);
    return _round(raw.clamp(1000.0, cap));
  }

  /// Зарплата, которую ИИ-клуб предлагает при автоматическом продлении:
  /// рыночный уровень (с учётом репутации клуба) и небольшая надбавка к
  /// текущей зарплате, но без резких скачков.
  static int aiRenewalWage({
    required int currentWage,
    required int overall,
    required int age,
    required int clubReputation,
  }) {
    final current = max(currentWage, 1000).toDouble();
    final market = marketWeeklyWage(
      overall: overall,
      age: age,
      clubReputation: clubReputation,
    ).toDouble();
    final raw = max(market, current) * 1.02;
    final cap = max(current * 2.5, market * 1.8);
    return _round(raw.clamp(1000.0, cap));
  }

  static int _round(num value) => max(1000, (value / 500).round() * 500);
}
