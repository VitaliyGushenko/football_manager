import '../advisor/tactics_advisor.dart';
import '../engine/cohesion_engine.dart';
import '../match/match_beat.dart';
import '../models/career_state.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../tactics/player_instructions.dart';
import '../tactics/tactical_model.dart';
import '../tactics/tactical_plan.dart';
import '../tactics/tactical_resolver.dart';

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

  /// Сравнение вариантов тактики по живому состоянию матча:
  /// учитывает счёт, минуту, энергию игроков на поле, сыгранность и соперника.
  static TacticalComparison compareLive(
    GameData data,
    CareerState state, {
    required MatchSnapshot snapshot,
    required bool userIsHome,
    required TacticalPlan base,
    required TacticalPlan candidate,
  }) {
    final oppMetrics = userIsHome ? snapshot.awayMetrics : snapshot.homeMetrics;
    final userPlayers = userIsHome ? snapshot.homePlayers : snapshot.awayPlayers;
    final oppPlayers = userIsHome ? snapshot.awayPlayers : snapshot.homePlayers;
    final oppFormation = userIsHome ? snapshot.awayFormation : snapshot.homeFormation;
    final oppPlan = TacticalPlan(
      formation: formationSlots.containsKey(oppFormation) ? oppFormation : '4-3-3',
      lineup: [for (final p in oppPlayers) p.playerId],
      playerDuties: {for (final p in oppPlayers) p.playerId: p.duty},
    );

    double conditionFor(String playerId) {
      final ps = state.players[playerId];
      if (ps == null) return 1.0;
      final fitness = ps.fitness.clamp(0.0, 100.0) / 100.0;
      final morale = ((ps.morale - 65.0) / 35.0).clamp(-1.0, 1.0);
      return (0.88 + 0.12 * fitness + 0.035 * morale + 0.02 * ps.form)
          .clamp(0.80, 1.07)
          .toDouble();
    }

    ResolvedTacticalPlan resolvedFrom(
      List<MatchPlayerInfo> players,
      TacticalPlan plan,
      String clubId, {
      bool usePlanInstructions = true,
    }) {
      final slots = <ResolvedSlot>[];
      for (final p in players) {
        final player = data.playerById(p.playerId);
        if (player == null) continue;
        slots.add(ResolvedSlot(
          index: p.slotIndex,
          slot: p.slot,
          player: player,
          duty: usePlanInstructions ? plan.dutyFor(p.playerId, p.slot) : p.duty,
          instructions: usePlanInstructions
              ? List<PlayerInstruction>.of(plan.effectiveInstructions(p.playerId, p.slot))
              : const [],
          familiarity: slotFamiliarity(
            positions: player.positions,
            primaryPosition: player.primaryPosition,
            slot: p.slot,
          ),
          conditionFactor: conditionFor(p.playerId),
          energyFactor: (0.70 + 0.30 * (p.energy / 100.0)).clamp(0.70, 1.0).toDouble(),
        ));
      }
      return ResolvedTacticalPlan(
        plan: plan.copyWith(formation: plan.formation, lineup: [for (final s in slots) s.player.id]),
        clubId: clubId,
        slots: List.unmodifiable(slots),
        bench: const [],
      );
    }

    final opponentResolved = resolvedFrom(
      oppPlayers,
      oppPlan,
      oppMetrics.clubId,
      usePlanInstructions: false,
    );
    final oppCohesion = CohesionEngine.teamCohesion(
      state,
      opponentResolved.slots.map((s) => s.player.id),
    );
    final context = MatchContext(
      includeHomeAdvantage: true,
      minute: snapshot.clockSeconds ~/ 60,
      homeScore: snapshot.homeScore,
      awayScore: snapshot.awayScore,
    );

    ExpectedMatch expectedFor(TacticalPlan plan) {
      final userResolved = resolvedFrom(userPlayers, plan, state.clubId);
      final userCohesion = CohesionEngine.teamCohesion(
        state,
        userResolved.slots.map((s) => s.player.id),
      );
      return TacticalModel.expected(
        home: userIsHome ? userResolved : opponentResolved,
        away: userIsHome ? opponentResolved : userResolved,
        context: context,
        homeCohesion: userIsHome ? userCohesion : oppCohesion,
        awayCohesion: userIsHome ? oppCohesion : userCohesion,
      );
    }

    final baseExpected = expectedFor(base);
    final candidateExpected = expectedFor(candidate);
    double userXg(ExpectedMatch e) => userIsHome ? e.home.xg : e.away.xg;
    double oppXg(ExpectedMatch e) => userIsHome ? e.away.xg : e.home.xg;
    double possess(ExpectedMatch e) => userIsHome ? e.home.possession : e.away.possession;
    double winProb(ExpectedMatch e) => userIsHome ? e.homeWinProbability : e.awayWinProbability;

    final candidateReport = TacticsAdvisor.report(data, state, plan: candidate);
    String label(TacticalPlan plan) {
      final mentality = mentalityLabelsRu[plan.mentality] ?? plan.mentality;
      return '${plan.formation} · $mentality · прессинг: ${pressingLabelsRu[plan.pressing.clamp(0, 2)]}';
    }

    return TacticalComparison(
      basePlan: base,
      candidatePlan: candidate,
      baseLabel: label(base),
      candidateLabel: label(candidate),
      baseXg: userXg(baseExpected),
      candidateXg: userXg(candidateExpected),
      baseOpponentXg: oppXg(baseExpected),
      candidateOpponentXg: oppXg(candidateExpected),
      basePossession: possess(baseExpected),
      candidatePossession: possess(candidateExpected),
      baseWinProbability: winProb(baseExpected),
      candidateWinProbability: winProb(candidateExpected),
      baseFamiliarity: CohesionEngine.tacticFamiliarity(state, base),
      candidateFamiliarity: CohesionEngine.tacticFamiliarity(state, candidate),
      warnings: List.unmodifiable(candidateReport.fitWarnings),
      strengths: List.unmodifiable(candidateReport.strengths),
      weaknesses: List.unmodifiable(candidateReport.weaknesses),
    );
  }
}
