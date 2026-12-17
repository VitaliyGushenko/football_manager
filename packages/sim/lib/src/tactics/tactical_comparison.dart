import '../advisor/tactics_advisor.dart';
import '../engine/cohesion_engine.dart';
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../tactics/tactical_plan.dart';

/// Сравнение двух тактических планов одной команды по тактической модели.
class TacticalComparison {
  const TacticalComparison({
    required this.basePlan,
    required this.candidatePlan,
    required this.baseLabel,
    required this.candidateLabel,
    required this.baseXg,
    required this.candidateXg,
    required this.baseOpponentXg,
    required this.candidateOpponentXg,
    required this.basePossession,
    required this.candidatePossession,
    required this.baseWinProbability,
    required this.candidateWinProbability,
    required this.baseFamiliarity,
    required this.candidateFamiliarity,
    required this.warnings,
    required this.strengths,
    required this.weaknesses,
  });

  final TacticalPlan basePlan;
  final TacticalPlan candidatePlan;
  final String baseLabel;
  final String candidateLabel;
  final double baseXg;
  final double candidateXg;
  final double baseOpponentXg;
  final double candidateOpponentXg;
  final double basePossession;
  final double candidatePossession;
  final double baseWinProbability;
  final double candidateWinProbability;
  final double baseFamiliarity;
  final double candidateFamiliarity;
  final List<String> warnings;
  final List<String> strengths;
  final List<String> weaknesses;

  double get deltaXgDiff => (candidateXg - candidateOpponentXg) - (baseXg - baseOpponentXg);
  double get deltaXg => candidateXg - baseXg;
  double get deltaOpponentXg => candidateOpponentXg - baseOpponentXg;
  double get deltaPossession => candidatePossession - basePossession;
  double get deltaWinProbability => candidateWinProbability - baseWinProbability;
  double get deltaFamiliarity => candidateFamiliarity - baseFamiliarity;

  bool get improves => deltaXgDiff > 0.02;
  bool get worsens => deltaXgDiff < -0.02;

  /// Сравнивает базовый и предлагаемый план через тактическую модель.
  static TacticalComparison compare(
    GameData data,
    CareerState state, {
    required TacticalPlan base,
    required TacticalPlan candidate,
  }) {
    final baseReport = TacticsAdvisor.report(data, state, plan: base);
    final candidateReport = TacticsAdvisor.report(data, state, plan: candidate);
    return TacticalComparison(
      basePlan: base,
      candidatePlan: candidate,
      baseLabel: baseReport.planLabel,
      candidateLabel: candidateReport.planLabel,
      baseXg: baseReport.userXg,
      candidateXg: candidateReport.userXg,
      baseOpponentXg: baseReport.opponentXg,
      candidateOpponentXg: candidateReport.opponentXg,
      basePossession: baseReport.possession,
      candidatePossession: candidateReport.possession,
      baseWinProbability: baseReport.winProbability,
      candidateWinProbability: candidateReport.winProbability,
      baseFamiliarity: CohesionEngine.tacticFamiliarity(state, base),
      candidateFamiliarity: CohesionEngine.tacticFamiliarity(state, candidate),
      warnings: List.unmodifiable(candidateReport.fitWarnings),
      strengths: List.unmodifiable(candidateReport.strengths),
      weaknesses: List.unmodifiable(candidateReport.weaknesses),
    );
  }
}
