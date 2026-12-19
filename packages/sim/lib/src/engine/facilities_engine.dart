import '../models/career_state.dart';
import '../models/game_data.dart';

/// Типы клубной инфраструктуры, которые можно развивать.
enum FacilityType { stadium, training, academy, medical }

extension FacilityTypeInfo on FacilityType {
  String get key => name;

  String get label => switch (this) {
        FacilityType.stadium => 'Стадион',
        FacilityType.training => 'Тренировочная база',
        FacilityType.academy => 'Академия',
        FacilityType.medical => 'Медицинский центр',
      };

  String get description => switch (this) {
        FacilityType.stadium => 'Увеличивает заполняемость и доходы матчевого дня.',
        FacilityType.training => 'Ускоряет развитие игроков на тренировках.',
        FacilityType.academy => 'Повышает качество выпускников академии.',
        FacilityType.medical => 'Сокращает сроки восстановления после травм.',
      };
}

class FacilityUpgradeResult {
  const FacilityUpgradeResult({required this.success, required this.message, this.costEur = 0});

  final bool success;
  final String message;
  final int costEur;
}

class FacilityInfo {
  const FacilityInfo({
    required this.type,
    required this.level,
    required this.maxLevel,
    required this.nextCostEur,
    required this.effectSummary,
  });

  final FacilityType type;
  final int level;
  final int maxLevel;
  final int nextCostEur;
  final String effectSummary;

  bool get canUpgrade => level < maxLevel;
}

/// Модернизация клубной инфраструктуры: стадион, база, академия, медцентр.
class FacilitiesEngine {
  const FacilitiesEngine._();

  static const int maxLevel = 5;

  static int levelOf(ClubState? clubState, FacilityType type) {
    if (clubState == null) return 1;
    return switch (type) {
      FacilityType.stadium => clubState.stadiumLevel,
      FacilityType.training => clubState.trainingLevel,
      FacilityType.academy => clubState.academyLevel,
      FacilityType.medical => clubState.medicalLevel,
    };
  }

  static int costFor(FacilityType type, int currentLevel) {
    final base = switch (type) {
      FacilityType.stadium => 5500000,
      FacilityType.training => 2500000,
      FacilityType.academy => 2500000,
      FacilityType.medical => 1500000,
    };
    return base * currentLevel;
  }

  static String effectSummary(FacilityType type, int level) {
    final extra = level - 1;
    return switch (type) {
      FacilityType.stadium =>
        '+2500 мест и доход матчевого дня +${extra * 12}% (окупаемость 1–3 сезона)',
      FacilityType.training => 'Развитие на тренировках +${extra * 8}%',
      FacilityType.academy => 'Качество выпускников +${extra * 2} к потенциалу',
      FacilityType.medical => 'Сроки травм −${extra * 7}%',
    };
  }

  static FacilityInfo info(CareerState state, FacilityType type) {
    final level = levelOf(state.clubState(state.clubId), type);
    return FacilityInfo(
      type: type,
      level: level,
      maxLevel: maxLevel,
      nextCostEur: level >= maxLevel ? 0 : costFor(type, level),
      effectSummary: effectSummary(type, level),
    );
  }

  static FacilityUpgradeResult upgrade({
    required GameData data,
    required CareerState state,
    required FacilityType type,
  }) {
    final clubState = state.clubState(state.clubId);
    if (clubState == null) {
      return const FacilityUpgradeResult(success: false, message: 'Клуб не найден.');
    }
    final level = levelOf(clubState, type);
    if (level >= maxLevel) {
      return FacilityUpgradeResult(
        success: false,
        message: '${type.label}: достигнут максимальный уровень.',
      );
    }
    final cost = costFor(type, level);
    if (clubState.balanceEur < cost) {
      return FacilityUpgradeResult(
        success: false,
        message: 'Недостаточно средств на модернизацию: нужно ${(cost / 1000000).toStringAsFixed(1)} млн.',
        costEur: cost,
      );
    }
    clubState.balanceEur -= cost;
    switch (type) {
      case FacilityType.stadium:
        clubState.stadiumLevel = level + 1;
      case FacilityType.training:
        clubState.trainingLevel = level + 1;
      case FacilityType.academy:
        clubState.academyLevel = level + 1;
      case FacilityType.medical:
        clubState.medicalLevel = level + 1;
    }
    state.addLedgerEntry(
      category: 'infrastructure',
      description: 'Модернизация: ${type.label} (ур. ${level + 1})',
      amountEur: -cost,
      date: state.date,
    );
    return FacilityUpgradeResult(
      success: true,
      message: '${type.label} улучшен до уровня ${level + 1}. ${effectSummary(type, level + 1)}.',
      costEur: cost,
    );
  }
}
