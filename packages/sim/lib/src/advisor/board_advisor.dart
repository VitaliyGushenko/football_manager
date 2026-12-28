import 'dart:math';

import '../contract/player_talks.dart' show formatEuroShort;
import '../models/career_state.dart';
import '../models/club.dart';
import '../models/game_data.dart';
import '../engine/league_table.dart';
import '../transfer/transfer_engine.dart';

/// Прогноз клубного бюджета на ближайшие месяцы и финансовые предупреждения.
class BoardBudgetForecast {
  const BoardBudgetForecast({
    required this.monthlyRevenueEur,
    required this.monthlyWagesEur,
    this.monthlyOperatingCostsEur = 0,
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
  final int monthlyOperatingCostsEur;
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

  // --- Калибровка клубной экономики -------------------------------------
  // Доходы лиги привязаны к фактическим ведомостям датасета, а не к
  // абстрактной репутации: 60% спортивного дохода распределяется по
  // репутации (рыночные деньги), 40% — собственный якорь клуба от его
  // базовой ведомости. Спонсор идёт сверху. Это даёт ~треть клубов с
  // дефицитом на старте, медианную маржу ~8–12% и отсутствие взрывного
  // роста бюджетов после первого межсезонья.
  static const double _leaguePoolShare = 1.55;
  static const double _pooledShare = 0.60;
  static const double _selfShare = 0.95;
  static const double _reputationExponent = 4.5;
  static const double _minShareFloor = 0.25;
  static const double _operatingWageShare = 0.08;
  static const double _stadiumUpkeepPerSeat = 0.8;
  static const double _fixedOperatingCosts = 50000;

  static double _baselineWeeklyWages(GameData data, CareerState state, Club club) {
    if (club.wageBillEur > 0) return club.wageBillEur.toDouble();
    return TransferEngine.wageBill(state, club.id).toDouble();
  }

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
    // Коммерческие доходы зависят от места в таблице: от 0.9 (низ таблицы) до 1.1 (лидеры).
    final tableRows = table ?? (club == null ? const <TableRow>[] : LeagueTable.compute(data, state, club.leagueId));
    final positionIndex = tableRows.indexWhere((row) => row.clubId == club?.id);
    var performanceFactor = 1.0;
    if (positionIndex >= 0 && tableRows.length > 1 && tableRows[positionIndex].played > 0) {
      final n = tableRows.length;
      performanceFactor = 0.9 + 0.2 * ((n - (positionIndex + 1)) / (n - 1));
    }
    // Сырые компоненты дохода нужны для пропорциональной разбивки
    // (ТВ / коммерция / матчдей) в прогнозе и на экране финансов.
    final rep = reputation.toDouble();
    final rawTv = (league?.tvRevenueEurPerSeason ?? 0) / 12.0;
    final rawCommercial = rep * rep * rep * 10.5 * performanceFactor;
    final stadiumLevel = clubState?.stadiumLevel ?? 1;
    final capacity = club?.capacity ?? 20000;
    final effectiveCapacity = (capacity + (stadiumLevel - 1) * 2500).clamp(1000, 95000);
    final fillRate = (0.55 + reputation / 250.0).clamp(0.55, 0.98).toDouble();
    final expectedAttendance = (effectiveCapacity * fillRate).round();
    final rawMatchday = expectedAttendance *
        40.0 *
        1.9 *
        (1 + 0.12 * (stadiumLevel - 1));
    final rawSports = rawTv + rawCommercial + rawMatchday;

    // Спортивный доход: 60% из лигового пула (взвешенного по репутации и
    // месту в таблице) + 40% собственного якоря от базовой ведомости клуба.
    var sportsRevenue = rawSports;
    if (league != null && club != null) {
      final members = league.clubIds.map(data.clubById).whereType<Club>().toList(growable: false);
      if (members.isNotEmpty) {
        var pool = 0.0;
        var weightSum = 0.0;
        for (final member in members) {
          pool += _baselineWeeklyWages(data, state, member) * 52 / 12;
          weightSum += pow(member.reputation, _reputationExponent);
        }
        pool /= _leaguePoolShare;
        final weight = pow(reputation, _reputationExponent).toDouble();
        final n = members.length;
        final share = (1 - _minShareFloor) * (weightSum <= 0 ? 1 / n : weight / weightSum) +
            _minShareFloor / n;
        final pooled = _pooledShare * pool * share * performanceFactor;
        final own = (1 - _pooledShare) *
            _baselineWeeklyWages(data, state, club) *
            52 /
            12 /
            _selfShare;
        sportsRevenue = pooled + own;
      }
    }
    final sponsorMonthly = clubState == null ? 0 : (clubState.sponsorAnnualEur / 12).round();
    final sportsRounded = sportsRevenue.round();
    final revenue = sportsRounded + sponsorMonthly;
    final split = rawSports <= 0 ? 0.0 : sportsRevenue / rawSports;
    final tvShare = (rawTv * split).round();
    final matchdayShare = (rawMatchday * split).round();
    // Остаток от округления относим к коммерции, чтобы сумма сходилась.
    final commercial = sportsRounded - tvShare - matchdayShare;
    // Операционные расходы (содержание стадиона, штат, база и апгрейды
    // инфраструктуры) — помимо зарплат.
    final facilityLevels = clubState == null
        ? 4
        : clubState.stadiumLevel +
            clubState.trainingLevel +
            clubState.academyLevel +
            clubState.medicalLevel;
    final facilityUpkeep = max(0, facilityLevels - 4) * 12000;
    final operatingCosts = (wages * _operatingWageShare +
            capacity * _stadiumUpkeepPerSeat +
            _fixedOperatingCosts +
            facilityUpkeep)
        .round();
    // Неудачные контракты и вылет могут привести к убыткам и вынужденным
    // продажам: финансовые трудности — часть живого мира.
    final net = revenue - wages - operatingCosts;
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
      monthlyOperatingCostsEur: operatingCosts,
      monthlyNetEur: net,
      balanceNowEur: balance,
      balanceAfter3MonthsEur: balanceAfter3,
      wageBillEur: wageBill,
      wageBudgetEurPerWeek: wageBudget,
      warnings: List.unmodifiable(warnings),
      stadiumCapacity: effectiveCapacity,
      expectedAttendance: expectedAttendance,
      matchdayRevenueEur: matchdayShare,
      sponsorMonthlyEur: sponsorMonthly,
      tvRevenueEur: tvShare,
      commercialRevenueEur: commercial,
    );
  }
}
