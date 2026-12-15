import 'dart:math';

/// Оценка рыночной стоимости и зарплаты игрока по overall, потенциалу и возрасту.
int estimateMarketValue(int overall, int potential, int age) {
  final base = 200000 * pow(2, (overall - 50) / 4.5);
  final potentialFactor = 1 + max(0, potential - overall) * 0.03;
  final double ageFactor;
  if (age <= 21) {
    ageFactor = 1.25;
  } else if (age <= 24) {
    ageFactor = 1.15;
  } else if (age <= 28) {
    ageFactor = 1.0;
  } else if (age <= 30) {
    ageFactor = 0.78;
  } else if (age <= 32) {
    ageFactor = 0.55;
  } else if (age <= 34) {
    ageFactor = 0.32;
  } else {
    ageFactor = 0.12;
  }
  final value = base * potentialFactor * ageFactor;
  final step = value >= 10000000 ? 100000 : (value >= 1000000 ? 10000 : 5000);
  final rounded = (value / step).round() * step;
  return max(50000, min(250000000, rounded));
}

int estimateWeeklyWage(int overall, int age) {
  var base = pow(max(overall - 40, 1), 2) * 30;
  if (age <= 21) {
    base *= 0.65;
  } else if (age <= 24) {
    base *= 0.85;
  } else if (age >= 33) {
    base *= 0.75;
  }
  return max(1000, min(350000, (base / 500).round() * 500));
}
