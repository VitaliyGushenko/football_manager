import 'dart:math';

import '../contract/player_talks.dart' show formatEuroShort;
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../engine/league_table.dart';
import '../transfer/transfer_engine.dart';

/// Прогноз клубного бюджета на ближайшие месяцы и финансовые предупреждения.
class BoardBudgetForecast {
  const BoardBudgetForecast({
    required this.monthlyRevenueEur,
    required this.monthlyWagesEur,
    required this.monthlyNetEur,
    required this.balanceNowEur,
    required this.balanceAfter3MonthsEur,
    required this.wageBillEur,
    required this.wageBudgetEurPerWeek,
    required this.warnings,
  });

  final int monthlyRevenueEur;
  final int monthlyWagesEur;
  final int monthlyNetEur;
  final int balanceNowEur;
  final int balanceAfter3MonthsEur;
  final int wageBillEur;
  final int wageBudgetEurPerWeek;
  final List<String> warnings;
}

/// Помощник по финансам и совету директоров: считает прогноз бюджета по тем же
/// формулам, что и ежемесячное начисление в CareerEngine, и объясняет риски.
class BoardAdvisor {
  const BoardAdvisor._();

  static BoardBudgetForecast forecast(GameData data, CareerState state) {
    final club = data.clubById(state.clubId);
    final clubState = state.clubState(state.clubId);
    final wageBill = TransferEngine.wageBill(state, state.clubId);
    final wageBudget = clubState?.wageBudgetEurPerWeek ?? 0;
    final balance = clubState?.balanceEur ?? 0;
    final league = club == null ? null : data.leagueById(club.leagueId);
    final reputation = club?.reputation ?? 60;
    final wages = (wageBill * 52 / 12).round();
    final tv = ((league?.tvRevenueEurPerSeason ?? 0) / 12).round();
    // Коммерческие доходы зависят от места в таблице: от 0.9 (низ таблицы) до 1.1 (лидеры).
    final table = club == null ? const <TableRow>[] : LeagueTable.compute(data, state, club.id);
    final positionIndex = table.indexWhere((row) => row.clubId == club?.id);
    var performanceFactor = 1.0;
    if (positionIndex >= 0 && table.length > 1 && table[positionIndex].played > 0) {
      final n = table.length;
      performanceFactor = 0.9 + 0.2 * ((n - (positionIndex + 1)) / (n - 1));
    }
    final commercial = (reputation * reputation * 300 * performanceFactor).round();
    final matchday = reputation * 3500;
    final calculated = tv + commercial + matchday;
    // Защита от софтлока: даже при больших зарплатах базовые доходы покрывают не менее 3% сверх ведомости.
    final revenue = max(calculated, (wages * 1.03).round());
    final net = revenue - wages;
    final balanceAfter3 = balance + net * 3;

    final warnings = <String>[];
    if (wageBudget > 0 && wageBill > wageBudget) {
      warnings.add('Зарплатная ведомость превышает бюджет на ${formatEuroShort(wageBill - wageBudget)}/нед — совет снижает доверие.');
    }
    if (balance < 0) {
      warnings.add('Баланс клуба отрицательный (${formatEuroShort(balance)}) — совет недоволен.');
    }
    if (balanceAfter3 < 0) {
      warnings.add('Через 3 месяца баланс уйдёт в минус (${formatEuroShort(balanceAfter3)}) — сократите расходы или продайте игроков.');
    }
    if (warnings.isEmpty) {
      warnings.add('Финансовых рисков на горизонте 3 месяцев нет: бюджет соблюдается, баланс растёт.');
    }
    return BoardBudgetForecast(
      monthlyRevenueEur: revenue,
      monthlyWagesEur: wages,
      monthlyNetEur: net,
      balanceNowEur: balance,
      balanceAfter3MonthsEur: balanceAfter3,
      wageBillEur: wageBill,
      wageBudgetEurPerWeek: wageBudget,
      warnings: List.unmodifiable(warnings),
    );
  }
}
