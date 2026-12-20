class ClubColors {
  const ClubColors({required this.primary, required this.secondary});

  final String primary;
  final String secondary;

  factory ClubColors.fromJson(Map<String, dynamic> json) => ClubColors(
        primary: json['primary'] as String? ?? '#1B5E20',
        secondary: json['secondary'] as String? ?? '#FFFFFF',
      );

  Map<String, dynamic> toJson() => {'primary': primary, 'secondary': secondary};
}

class Club {
  Club({
    required this.id,
    required this.name,
    required this.shortName,
    required this.country,
    required this.leagueId,
    required this.city,
    required this.stadium,
    required this.capacity,
    required this.colors,
    required this.reputation,
    required this.transferBudgetEur,
    required this.wageBudgetEurPerWeek,
    required this.balanceEur,
    required this.squadValueEur,
    required this.wageBillEur,
    required this.squadOverall,
    required this.badgeAsset,
    required this.preferredFormation,
    required this.preferredStyle,
    required this.rivalClubIds,
  });

  final String id;
  final String name;
  final String shortName;
  final String country;
  String leagueId;
  final String? city;
  final String? stadium;
  final int? capacity;
  final ClubColors colors;

  /// Текущая репутация клуба. Стартует из датасета, но меняется по итогам
  /// сезонов (см. SeasonEngine) и сохраняется в CareerState.clubReputation.
  int reputation;
  final int transferBudgetEur;
  final int wageBudgetEurPerWeek;
  final int balanceEur;
  final int squadValueEur;
  final int wageBillEur;
  final int squadOverall;
  String badgeAsset;
  String preferredFormation;
  String preferredStyle;
  final List<String> rivalClubIds;

  Club copy() => Club(
        id: id,
        name: name,
        shortName: shortName,
        country: country,
        leagueId: leagueId,
        city: city,
        stadium: stadium,
        capacity: capacity,
        colors: colors,
        reputation: reputation,
        transferBudgetEur: transferBudgetEur,
        wageBudgetEurPerWeek: wageBudgetEurPerWeek,
        balanceEur: balanceEur,
        squadValueEur: squadValueEur,
        wageBillEur: wageBillEur,
        squadOverall: squadOverall,
        badgeAsset: badgeAsset,
        preferredFormation: preferredFormation,
        preferredStyle: preferredStyle,
        rivalClubIds: List<String>.of(rivalClubIds),
      );

  factory Club.fromJson(Map<String, dynamic> json) {
    return Club(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      shortName: json['shortName'] as String? ?? json['name'] as String? ?? '',
      country: json['country'] as String? ?? '',
      leagueId: json['leagueId'] as String? ?? '',
      city: json['city'] as String?,
      stadium: json['stadium'] as String?,
      capacity: (json['capacity'] as num?)?.toInt(),
      colors: ClubColors.fromJson(
        (json['colors'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      reputation: (json['reputation'] as num?)?.toInt() ?? 50,
      transferBudgetEur: (json['transferBudgetEur'] as num?)?.toInt() ?? 0,
      wageBudgetEurPerWeek: (json['wageBudgetEurPerWeek'] as num?)?.toInt() ?? 0,
      balanceEur: (json['balanceEur'] as num?)?.toInt() ?? 0,
      squadValueEur: (json['squadValueEur'] as num?)?.toInt() ?? 0,
      wageBillEur: (json['wageBillEur'] as num?)?.toInt() ?? 0,
      squadOverall: (json['squadOverall'] as num?)?.toInt() ?? 0,
      badgeAsset: json['badgeAsset'] as String? ?? '',
      preferredFormation: json['preferredFormation'] as String? ?? '4-3-3',
      preferredStyle: json['preferredStyle'] as String? ?? 'balanced',
      rivalClubIds: ((json['rivalClubIds'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'shortName': shortName,
        'country': country,
        'leagueId': leagueId,
        'city': city,
        'stadium': stadium,
        'capacity': capacity,
        'colors': colors.toJson(),
        'reputation': reputation,
        'transferBudgetEur': transferBudgetEur,
        'wageBudgetEurPerWeek': wageBudgetEurPerWeek,
        'balanceEur': balanceEur,
        'squadValueEur': squadValueEur,
        'wageBillEur': wageBillEur,
        'squadOverall': squadOverall,
        'badgeAsset': badgeAsset,
        'preferredFormation': preferredFormation,
        'preferredStyle': preferredStyle,
        'rivalClubIds': rivalClubIds,
      };
}
