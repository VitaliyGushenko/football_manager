import '../models/career_state.dart';
import '../models/european_competition.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';

/// Еврокубковый коэффициент клуба: накапливается за результаты в еврокубках,
/// используется для сеяния при жеребьёвках и оценки силы клуба на континенте.
class EuropeanCoefficientEngine {
  const EuropeanCoefficientEngine._();

  static double baseCoefficient(GameData data, String clubId) {
    final reputation = data.clubById(clubId)?.reputation ?? 50;
    return reputation * 0.45;
  }

  static double coefficient(GameData data, CareerState state, String clubId) {
    final earned = state.europeanCoefficients[clubId] ?? 0;
    return baseCoefficient(data, clubId) + earned;
  }

  static double _tierWeight(EuropeanCompetition comp) => switch (comp.tier) {
        1 => 1.0,
        2 => 0.65,
        _ => 0.45,
      };

  static double _stageBonus(String? stage, {required bool isWinner}) {
    return switch (stage) {
      'league' => 0,
      'playoff' => 0.5,
      'r16' => 1.0,
      'qf' => 1.5,
      'sf' => 2.0,
      'final' => isWinner ? 4.0 : 2.0,
      _ => 0,
    };
  }

  /// Начисляет очки коэффициента за матч. Вызывается из EuropeanCupEngine.
  static void recordMatch({
    required GameData data,
    required CareerState state,
    required Fixture fixture,
    required int homeScore,
    required int awayScore,
    String? winnerClubId,
  }) {
    final comp = europeanCompetitionById(fixture.leagueId);
    if (comp == null) return;
    final weight = _tierWeight(comp);
    final isKnockout = fixture.stage != null && fixture.stage != 'league';
    double pointsFor(int scored, int conceded) {
      final base = scored > conceded ? (isKnockout ? 2.5 : 2.0) : (scored == conceded ? 1.0 : 0.5);
      return base * weight;
    }

    final homePoints = pointsFor(homeScore, awayScore);
    final awayPoints = pointsFor(awayScore, homeScore);
    final homeBonus = fixture.leg == 2 || fixture.stage == 'final'
        ? _stageBonus(fixture.stage, isWinner: winnerClubId == fixture.homeClubId)
        : 0.0;
    final awayBonus = fixture.leg == 2 || fixture.stage == 'final'
        ? _stageBonus(fixture.stage, isWinner: winnerClubId == fixture.awayClubId)
        : 0.0;
    _add(state, fixture.homeClubId, (homePoints + homeBonus) * weight);
    _add(state, fixture.awayClubId, (awayPoints + awayBonus) * weight);
  }

  static void _add(CareerState state, String clubId, double delta) {
    if (delta <= 0) return;
    final current = state.europeanCoefficients[clubId] ?? 0;
    state.europeanCoefficients[clubId] = double.parse((current + delta).toStringAsFixed(2));
  }

  /// Старение коэффициентов перед новым сезоном: вклад прошлых розыгрышей
  /// плавно затухает (окно последних сезонов), чтобы старые заслуги не
  /// гарантировали сеяние и квоты навсегда.
  static void decayForNewSeason(CareerState state, {double factor = 0.75}) {
    final updated = <String, double>{};
    for (final entry in state.europeanCoefficients.entries) {
      final next = double.parse((entry.value * factor).toStringAsFixed(2));
      if (next >= 0.05) updated[entry.key] = next;
    }
    state.europeanCoefficients
      ..clear()
      ..addAll(updated);
  }

  /// Сортировка клубов по коэффициенту (сильнейшие первыми).
  static List<String> seedOrder(GameData data, CareerState state, Iterable<String> clubIds) {
    final ids = List<String>.of(clubIds);
    ids.sort((a, b) {
      final byCoeff = coefficient(data, state, b).compareTo(coefficient(data, state, a));
      if (byCoeff != 0) return byCoeff;
      return a.compareTo(b);
    });
    return ids;
  }
}
