import '../models/club.dart';
import '../models/formations.dart';
import 'tactical_plan.dart';

/// Собирает тактический план для клуба ИИ из его предпочитаемой формации и стиля.
///
/// Это отправная точка для фоновых матчей и предматчевого анализа. Состав
/// подбирается резолвером с учётом свежести, формы и пригодности.
class OpponentPlanBuilder {
  const OpponentPlanBuilder._();

  static TacticalPlan forClub(Club club) {
    final formation = formationSlots.containsKey(club.preferredFormation) ? club.preferredFormation : '4-3-3';
    switch (club.preferredStyle) {
      case 'possession':
        return TacticalPlan(
          formation: formation,
          mentality: 'positive',
          pressing: 2,
          tempo: 1,
          width: 1,
          passingStyle: 0,
          defensiveLine: 2,
          attackFocus: 'balanced',
        );
      case 'counter':
        return TacticalPlan(
          formation: formation,
          mentality: 'cautious',
          pressing: 0,
          tempo: 2,
          width: 1,
          passingStyle: 2,
          defensiveLine: 0,
          attackFocus: 'balanced',
        );
      default:
        return TacticalPlan(formation: formation, mentality: 'balanced');
    }
  }
}
