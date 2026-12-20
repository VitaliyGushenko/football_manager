/// Предложение спонсорского контракта клубу.
class SponsorOffer {
  const SponsorOffer({
    required this.id,
    required this.name,
    required this.annualEur,
    required this.seasons,
    required this.signingBonusEur,
    this.bonusEur = 0,
    this.bonusTargetPosition = 0,
  });

  final String id;
  final String name;
  final int annualEur;
  final int seasons;
  final int signingBonusEur;

  /// Бонус за успешное выступление в лиге (например, место не ниже N-го).
  final int bonusEur;
  final int bonusTargetPosition;

  factory SponsorOffer.fromJson(Map<String, dynamic> json) => SponsorOffer(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        annualEur: (json['annualEur'] as num?)?.toInt() ?? 0,
        seasons: (json['seasons'] as num?)?.toInt() ?? 1,
        signingBonusEur: (json['signingBonusEur'] as num?)?.toInt() ?? 0,
        bonusEur: (json['bonusEur'] as num?)?.toInt() ?? 0,
        bonusTargetPosition: (json['bonusTargetPosition'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'annualEur': annualEur,
        'seasons': seasons,
        'signingBonusEur': signingBonusEur,
        'bonusEur': bonusEur,
        'bonusTargetPosition': bonusTargetPosition,
      };
}

class SponsorResult {
  const SponsorResult({required this.success, required this.message, this.offer});

  final bool success;
  final String message;
  final SponsorOffer? offer;
}
