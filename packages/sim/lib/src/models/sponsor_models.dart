/// Предложение спонсорского контракта клубу.
class SponsorOffer {
  const SponsorOffer({
    required this.id,
    required this.name,
    required this.annualEur,
    required this.seasons,
    required this.signingBonusEur,
  });

  final String id;
  final String name;
  final int annualEur;
  final int seasons;
  final int signingBonusEur;

  factory SponsorOffer.fromJson(Map<String, dynamic> json) => SponsorOffer(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        annualEur: (json['annualEur'] as num?)?.toInt() ?? 0,
        seasons: (json['seasons'] as num?)?.toInt() ?? 1,
        signingBonusEur: (json['signingBonusEur'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'annualEur': annualEur,
        'seasons': seasons,
        'signingBonusEur': signingBonusEur,
      };
}

class SponsorResult {
  const SponsorResult({required this.success, required this.message, this.offer});

  final bool success;
  final String message;
  final SponsorOffer? offer;
}
