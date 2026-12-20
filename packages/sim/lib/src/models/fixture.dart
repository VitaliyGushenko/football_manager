class Fixture {
  Fixture({
    required this.id,
    required this.leagueId,
    required this.season,
    required this.round,
    required this.roundLabel,
    required this.date,
    required this.time,
    required this.homeClubId,
    required this.awayClubId,
    required this.status,
    required this.homeScore,
    required this.awayScore,
    this.stage,
    this.leg,
  });

  final String id;
  final String leagueId;
  final String season;
  final int round;
  final String roundLabel;
  final String date;
  final String? time;
  final String homeClubId;
  final String awayClubId;
  String status;
  int? homeScore;
  int? awayScore;

  /// Стадия еврокубка: league, playoff, r16, qf, sf, final (null для лиг и кубков).
  final String? stage;

  /// Номер матча двухклубной серии (1 или 2); null для однораундовых игр.
  final int? leg;

  bool get isPlayed => status == 'played' && homeScore != null && awayScore != null;

  factory Fixture.fromJson(Map<String, dynamic> json) {
    final leagueId = json['leagueId'] as String? ?? '';
    final round = (json['round'] as num?)?.toInt() ?? 0;
    var label = json['roundLabel'] as String? ?? '';
    // В датасете сезона-1 встречаются английские подписи туров — приводим к
    // единому формату «Тур N», чтобы UI не смешивал языки.
    if (leagueId.startsWith('league:') &&
        label.isNotEmpty &&
        !label.startsWith('Тур') &&
        RegExp(r'^(\d+\.\s*)?(Matchday|Round)', caseSensitive: false).hasMatch(label)) {
      label = 'Тур $round';
    }
    return Fixture(
      id: json['id'] as String,
      leagueId: leagueId,
      season: json['season'] as String? ?? '',
      round: round,
      roundLabel: label,
      date: json['date'] as String? ?? '',
      time: json['time'] as String?,
      homeClubId: json['homeClubId'] as String? ?? '',
      awayClubId: json['awayClubId'] as String? ?? '',
      status: json['status'] as String? ?? 'scheduled',
      homeScore: (json['homeScore'] as num?)?.toInt(),
      awayScore: (json['awayScore'] as num?)?.toInt(),
      stage: json['stage'] as String?,
      leg: (json['leg'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'leagueId': leagueId,
        'season': season,
        'round': round,
        'roundLabel': roundLabel,
        'date': date,
        'time': time,
        'homeClubId': homeClubId,
        'awayClubId': awayClubId,
        'status': status,
        'homeScore': homeScore,
        'awayScore': awayScore,
        if (stage != null) 'stage': stage,
        if (leg != null) 'leg': leg,
      };
}
