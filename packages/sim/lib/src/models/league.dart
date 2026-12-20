class League {
  League({
    required this.id,
    required this.name,
    required this.shortName,
    required this.country,
    required this.tier,
    required this.season,
    required this.clubIds,
    required this.promotionSpots,
    required this.relegationSpots,
    required this.tvRevenueEurPerSeason,
  });

  final String id;
  final String name;
  final String shortName;
  final String country;
  final int tier;
  final String season;
  final List<String> clubIds;

  /// Число мест повышения/понижения. Может уточняться в карьере: для лиг без
  /// явного нижнего дивизиона в датасете включается обмен с пулом нижнего
  /// дивизиона (3 вверх / 3 вниз).
  int promotionSpots;
  int relegationSpots;
  final int tvRevenueEurPerSeason;

  League copy() => League(
        id: id,
        name: name,
        shortName: shortName,
        country: country,
        tier: tier,
        season: season,
        clubIds: List<String>.of(clubIds),
        promotionSpots: promotionSpots,
        relegationSpots: relegationSpots,
        tvRevenueEurPerSeason: tvRevenueEurPerSeason,
      );

  factory League.fromJson(Map<String, dynamic> json) {
    return League(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      shortName: json['shortName'] as String? ?? json['name'] as String? ?? '',
      country: json['country'] as String? ?? '',
      tier: (json['tier'] as num?)?.toInt() ?? 1,
      season: json['season'] as String? ?? '',
      clubIds: ((json['clubIds'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      promotionSpots: (json['promotionSpots'] as num?)?.toInt() ?? 0,
      relegationSpots: (json['relegationSpots'] as num?)?.toInt() ?? 0,
      tvRevenueEurPerSeason: (json['tvRevenueEurPerSeason'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'shortName': shortName,
        'country': country,
        'tier': tier,
        'season': season,
        'clubIds': clubIds,
        'promotionSpots': promotionSpots,
        'relegationSpots': relegationSpots,
        'tvRevenueEurPerSeason': tvRevenueEurPerSeason,
      };
}
