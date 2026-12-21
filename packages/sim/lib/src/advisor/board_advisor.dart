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
    this.stadiumCapacity = 0,
    this.expectedAttendance = 0,
    this.matchdayRevenueEur = 0,
    this.sponsorMonthlyEur = 0,
    this.tvRevenueEur = 0,
    this.commercialRevenueEur = 0,
  });

  final int monthlyRevenueEur;
  final int monthlyWagesEur;
  final int monthlyNetEur;
  final int balanceNowEur;
  final int balanceAfter3MonthsEur;
  final int wageBillEur;
  final int wageBudgetEurPerWeek;
  final List<String> warnings;
  final int stadiumCapacity;
  final int expectedAttendance;
  final int matchdayRevenueEur;
  final int sponsorMonthlyEur;
  final int tvRevenueEur;
  final int commercialRevenueEur;
}

/// Помощник по финансам и совету директоров: считает прогноз бюджета по тем же
/// формулам, что и ежемесячное начисление в CareerEngine, и объясняет риски.
class BoardAdvisor {
  const BoardAdvisor._();

  static BoardBudgetForecast forecast(GameData data, CareerState state) =>
      forecastForClub(data, state, state.clubId);

  /// Прогноз для любого клуба: используется и помощником пользователя,
  /// и ежемесячным P&L всех клубов лиги.
  static BoardBudgetForecast forecastForClub(
    GameData data,
    CareerState state,
    String clubId, {
    List<TableRow>? table,
  }) {
    final club = data.clubById(clubId);
    final clubState = state.clubState(clubId);
    final wageBill = TransferEngine.wageBill(state, clubId);
    final wageBudget = clubState?.wageBudgetEurPerWeek ?? 0;
    final balance = clubState?.balanceEur ?? 0;
    final league = club == null ? null : data.leagueById(club.leagueId);
    final reputation = club?.reputation ?? 60;
    final wages = (wageBill * 52 / 12).round();
    final tv = ((league?.tvRevenueEurPerSeason ?? 0) / 12).round();
    // Коммерческие доходы зависят от места в таблице: от 0.9 (низ таблицы) до 1.1 (лидеры).
    final tableRows = table ?? (club == null ? const <TableRow>[] : LeagueTable.compute(data, state, club.leagueId));
    final positionIndex = tableRows.indexWhere((row) => row.clubId == club?.id);
    var performanceFactor = 1.0;
    if (positionIndex >= 0 && tableRows.length > 1 && tableRows[positionIndex].played > 0) {
      final n = tableRows.length;
      performanceFactor = 0.9 + 0.2 * ((n - (positionIndex + 1)) / (n - 1));
    }
    // Прогрессивная коммерческая модель: большие клубы зарабатывают
    // существенно больше, но операционный убыток возможен для пользователя.
    final rep = reputation.toDouble();
    // Кубическая зависимость вместо четвёртой степени: раньше клуб с
    // репутацией 91 получал ~800 млн евро коммерческих доходов в год и
    // бесконечно накапливал баланс. Теперь топ-клуб зарабатывает заметно
    // больше середняка, но не в десятки раз.
    final commercial = (rep * rep * rep * 10.5 * performanceFactor).round();
    final stadiumLevel = clubState?.stadiumLevel ?? 1;
    final capacity = club?.capacity ?? 20000;
    final effectiveCapacity = (capacity + (stadiumLevel - 1) * 2500).clamp(1000, 95000);
    final fillRate = (0.55 + reputation / 250.0).clamp(0.55, 0.98).toDouble();
    final expectedAttendance = (effectiveCapacity * fillRate).round();
    // Доход матчевого дня зависит от вместимости, посещаемости и уровня стадиона:
    // билеты, средний чек и количество домашних матчей в месяц (~1.9).
    final matchday = (expectedAttendance *
            40.0 *
            1.9 *
            (1 + 0.12 * (stadiumLevel - 1)))
        .round();
    final sponsorMonthly = clubState == null ? 0 : (clubState.sponsorAnnualEur / 12).round();
    final revenue = tv + commercial + matchday + sponsorMonthly;
    // Клубы ИИ больше не получают безусловную подушку до 103% ведомости:
    // неудачные контракты и вылет могут привести к убыткам и вынужденным
    // продажам. Финансовые трудности — часть живого мира, а не ошибка.
    final net = revenue - wages;
    final balanceAfter3 = balance + net * 3;

    final warnings = <String>[];
    if (wageBudget > 0 && wageBill > wageBudget) {
      warnings.add('Зарплатная ведомость превышает бюджет на ${formatEuroShort(wageBill - wageBudget)}/нед — совет снижает доверие.');
    }
    if (balance < 0) {
      warnings.add('Баланс клуба отрицательный (${formatEuroShort(balance)}) — совет недоволен.');
    }
    if (net < 0) {
      warnings.add('Расходы на зарплаты превышают доходы на ${formatEuroShort(-net)} в месяц — клуб теряет деньги.');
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
      stadiumCapacity: effectiveCapacity,
      expectedAttendance: expectedAttendance,
      matchdayRevenueEur: matchday,
      sponsorMonthlyEur: sponsorMonthly,
      tvRevenueEur: tv,
      commercialRevenueEur: commercial,
    );
  }
}
