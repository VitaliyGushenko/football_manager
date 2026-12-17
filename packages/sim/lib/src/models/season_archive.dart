/// Строка итоговой таблицы, сохранённая в архиве сезона.
class ArchivedStanding {
  const ArchivedStanding({
    required this.clubId,
    required this.position,
    required this.played,
    required this.won,
    required this.drawn,
    required this.lost,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.points,
  });

  final String clubId;
  final int position;
  final int played;
  final int won;
  final int drawn;
  final int lost;
  final int goalsFor;
  final int goalsAgainst;
  final int points;

  int get goalDifference => goalsFor - goalsAgainst;

  Map<String, dynamic> toJson() => {
        'clubId': clubId,
        'position': position,
        'played': played,
        'won': won,
        'drawn': drawn,
        'lost': lost,
        'goalsFor': goalsFor,
        'goalsAgainst': goalsAgainst,
        'points': points,
      };

  factory ArchivedStanding.fromJson(Map<String, dynamic> json) => ArchivedStanding(
        clubId: json['clubId'] as String? ?? '',
        position: (json['position'] as num?)?.toInt() ?? 0,
        played: (json['played'] as num?)?.toInt() ?? 0,
        won: (json['won'] as num?)?.toInt() ?? 0,
        drawn: (json['drawn'] as num?)?.toInt() ?? 0,
        lost: (json['lost'] as num?)?.toInt() ?? 0,
        goalsFor: (json['goalsFor'] as num?)?.toInt() ?? 0,
        goalsAgainst: (json['goalsAgainst'] as num?)?.toInt() ?? 0,
        points: (json['points'] as num?)?.toInt() ?? 0,
      );
}

/// Игрок в списке бомбардиров/ассистентов архива (имя и клуб зафиксированы
/// на момент завершения сезона, чтобы история не зависела от будущих трансферов).
class ArchivedPlayerStat {
  const ArchivedPlayerStat({
    required this.playerId,
    required this.playerName,
    this.clubId,
    this.goals = 0,
    this.assists = 0,
    this.appearances = 0,
    this.averageRating = 0,
  });

  final String playerId;
  final String playerName;
  final String? clubId;
  final int goals;
  final int assists;
  final int appearances;
  final double averageRating;

  Map<String, dynamic> toJson() => {
        'playerId': playerId,
        'playerName': playerName,
        if (clubId != null) 'clubId': clubId,
        if (goals != 0) 'goals': goals,
        if (assists != 0) 'assists': assists,
        if (appearances != 0) 'appearances': appearances,
        if (averageRating != 0) 'averageRating': averageRating,
      };

  factory ArchivedPlayerStat.fromJson(Map<String, dynamic> json) => ArchivedPlayerStat(
        playerId: json['playerId'] as String? ?? '',
        playerName: json['playerName'] as String? ?? '',
        clubId: json['clubId'] as String?,
        goals: (json['goals'] as num?)?.toInt() ?? 0,
        assists: (json['assists'] as num?)?.toInt() ?? 0,
        appearances: (json['appearances'] as num?)?.toInt() ?? 0,
        averageRating: (json['averageRating'] as num?)?.toDouble() ?? 0,
      );
}

/// Итоги одного соревнования в архиве сезона.
class ArchivedCompetition {
  const ArchivedCompetition({
    required this.competitionId,
    required this.name,
    required this.kind,
    this.winnerClubId,
    this.winnerClubName = '',
    this.standings = const [],
    this.topScorers = const [],
    this.topAssists = const [],
  });

  final String competitionId;
  final String name;

  /// 'league' | 'cup' | 'euro'
  final String kind;
  final String? winnerClubId;
  final String winnerClubName;
  final List<ArchivedStanding> standings;
  final List<ArchivedPlayerStat> topScorers;
  final List<ArchivedPlayerStat> topAssists;

  Map<String, dynamic> toJson() => {
        'competitionId': competitionId,
        'name': name,
        'kind': kind,
        if (winnerClubId != null) 'winnerClubId': winnerClubId,
        if (winnerClubName.isNotEmpty) 'winnerClubName': winnerClubName,
        if (standings.isNotEmpty) 'standings': standings.map((row) => row.toJson()).toList(growable: false),
        if (topScorers.isNotEmpty) 'topScorers': topScorers.map((row) => row.toJson()).toList(growable: false),
        if (topAssists.isNotEmpty) 'topAssists': topAssists.map((row) => row.toJson()).toList(growable: false),
      };

  factory ArchivedCompetition.fromJson(Map<String, dynamic> json) => ArchivedCompetition(
        competitionId: json['competitionId'] as String? ?? '',
        name: json['name'] as String? ?? '',
        kind: json['kind'] as String? ?? 'league',
        winnerClubId: json['winnerClubId'] as String?,
        winnerClubName: json['winnerClubName'] as String? ?? '',
        standings: [
          for (final raw in (json['standings'] as List?) ?? const [])
            if (raw is Map) ArchivedStanding.fromJson(raw.cast<String, dynamic>()),
        ],
        topScorers: [
          for (final raw in (json['topScorers'] as List?) ?? const [])
            if (raw is Map) ArchivedPlayerStat.fromJson(raw.cast<String, dynamic>()),
        ],
        topAssists: [
          for (final raw in (json['topAssists'] as List?) ?? const [])
            if (raw is Map) ArchivedPlayerStat.fromJson(raw.cast<String, dynamic>()),
        ],
      );
}

/// Награды сезона.
class SeasonAwards {
  const SeasonAwards({
    this.playerOfSeasonId,
    this.playerOfSeasonName = '',
    this.playerOfSeasonClubId,
    this.playerOfSeasonRating = 0,
    this.topScorerId,
    this.topScorerName = '',
    this.topScorerClubId,
    this.topScorerGoals = 0,
    this.youngPlayerId,
    this.youngPlayerName = '',
    this.youngPlayerClubId,
    this.youngPlayerRating = 0,
  });

  final String? playerOfSeasonId;
  final String playerOfSeasonName;
  final String? playerOfSeasonClubId;
  final double playerOfSeasonRating;
  final String? topScorerId;
  final String topScorerName;
  final String? topScorerClubId;
  final int topScorerGoals;
  final String? youngPlayerId;
  final String youngPlayerName;
  final String? youngPlayerClubId;
  final double youngPlayerRating;

  Map<String, dynamic> toJson() => {
        if (playerOfSeasonId != null) 'playerOfSeasonId': playerOfSeasonId,
        if (playerOfSeasonName.isNotEmpty) 'playerOfSeasonName': playerOfSeasonName,
        if (playerOfSeasonClubId != null) 'playerOfSeasonClubId': playerOfSeasonClubId,
        if (playerOfSeasonRating != 0) 'playerOfSeasonRating': playerOfSeasonRating,
        if (topScorerId != null) 'topScorerId': topScorerId,
        if (topScorerName.isNotEmpty) 'topScorerName': topScorerName,
        if (topScorerClubId != null) 'topScorerClubId': topScorerClubId,
        if (topScorerGoals != 0) 'topScorerGoals': topScorerGoals,
        if (youngPlayerId != null) 'youngPlayerId': youngPlayerId,
        if (youngPlayerName.isNotEmpty) 'youngPlayerName': youngPlayerName,
        if (youngPlayerClubId != null) 'youngPlayerClubId': youngPlayerClubId,
        if (youngPlayerRating != 0) 'youngPlayerRating': youngPlayerRating,
      };

  factory SeasonAwards.fromJson(Map<String, dynamic> json) => SeasonAwards(
        playerOfSeasonId: json['playerOfSeasonId'] as String?,
        playerOfSeasonName: json['playerOfSeasonName'] as String? ?? '',
        playerOfSeasonClubId: json['playerOfSeasonClubId'] as String?,
        playerOfSeasonRating: (json['playerOfSeasonRating'] as num?)?.toDouble() ?? 0,
        topScorerId: json['topScorerId'] as String?,
        topScorerName: json['topScorerName'] as String? ?? '',
        topScorerClubId: json['topScorerClubId'] as String?,
        topScorerGoals: (json['topScorerGoals'] as num?)?.toInt() ?? 0,
        youngPlayerId: json['youngPlayerId'] as String?,
        youngPlayerName: json['youngPlayerName'] as String? ?? '',
        youngPlayerClubId: json['youngPlayerClubId'] as String?,
        youngPlayerRating: (json['youngPlayerRating'] as num?)?.toDouble() ?? 0,
      );
}

/// Архив завершённого сезона: итоговые таблицы, победители, бомбардиры и награды.
class SeasonArchive {
  const SeasonArchive({
    required this.season,
    required this.competitions,
    this.awards = const SeasonAwards(),
    this.userClubId,
    this.userClubName = '',
    this.userLeagueId,
    this.userFinalPosition,
  });

  final String season;
  final Map<String, ArchivedCompetition> competitions;
  final SeasonAwards awards;
  final String? userClubId;
  final String userClubName;
  final String? userLeagueId;
  final int? userFinalPosition;

  ArchivedCompetition? competition(String competitionId) => competitions[competitionId];

  Map<String, dynamic> toJson() => {
        'season': season,
        'competitions': {
          for (final entry in competitions.entries) entry.key: entry.value.toJson(),
        },
        'awards': awards.toJson(),
        if (userClubId != null) 'userClubId': userClubId,
        if (userClubName.isNotEmpty) 'userClubName': userClubName,
        if (userLeagueId != null) 'userLeagueId': userLeagueId,
        if (userFinalPosition != null) 'userFinalPosition': userFinalPosition,
      };

  factory SeasonArchive.fromJson(Map<String, dynamic> json) => SeasonArchive(
        season: json['season'] as String? ?? '',
        competitions: {
          for (final entry in ((json['competitions'] as Map?) ?? const {}).entries)
            if (entry.value is Map)
              entry.key.toString(): ArchivedCompetition.fromJson((entry.value as Map).cast<String, dynamic>()),
        },
        awards: json['awards'] is Map
            ? SeasonAwards.fromJson((json['awards'] as Map).cast<String, dynamic>())
            : const SeasonAwards(),
        userClubId: json['userClubId'] as String?,
        userClubName: json['userClubName'] as String? ?? '',
        userLeagueId: json['userLeagueId'] as String?,
        userFinalPosition: (json['userFinalPosition'] as num?)?.toInt(),
      );
}
