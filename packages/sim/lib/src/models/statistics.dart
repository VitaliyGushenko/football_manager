/// Статистика игрока в одном соревновании за текущий сезон.
class CompStatLine {
  CompStatLine({
    this.appearances = 0,
    this.starts = 0,
    this.minutes = 0,
    this.goals = 0,
    this.assists = 0,
    this.yellowCards = 0,
    this.redCards = 0,
    this.ratingSum = 0,
    this.ratingCount = 0,
  });

  int appearances;
  int starts;
  int minutes;
  int goals;
  int assists;
  int yellowCards;
  int redCards;
  double ratingSum;
  int ratingCount;

  double get averageRating => ratingCount > 0 ? ratingSum / ratingCount : 0.0;

  Map<String, dynamic> toJson() => {
        'ap': appearances,
        'st': starts,
        'mi': minutes,
        'go': goals,
        'as': assists,
        'yc': yellowCards,
        'rc': redCards,
        if (ratingSum != 0) 'rs': ratingSum,
        if (ratingCount != 0) 'rn': ratingCount,
      };

  factory CompStatLine.fromJson(Map<String, dynamic> json) => CompStatLine(
        appearances: (json['ap'] as num?)?.toInt() ?? (json['appearances'] as num?)?.toInt() ?? 0,
        starts: (json['st'] as num?)?.toInt() ?? (json['starts'] as num?)?.toInt() ?? 0,
        minutes: (json['mi'] as num?)?.toInt() ?? (json['minutes'] as num?)?.toInt() ?? 0,
        goals: (json['go'] as num?)?.toInt() ?? (json['goals'] as num?)?.toInt() ?? 0,
        assists: (json['as'] as num?)?.toInt() ?? (json['assists'] as num?)?.toInt() ?? 0,
        yellowCards: (json['yc'] as num?)?.toInt() ?? (json['yellowCards'] as num?)?.toInt() ?? 0,
        redCards: (json['rc'] as num?)?.toInt() ?? (json['redCards'] as num?)?.toInt() ?? 0,
        ratingSum: (json['rs'] as num?)?.toDouble() ?? (json['ratingSum'] as num?)?.toDouble() ?? 0,
        ratingCount: (json['rn'] as num?)?.toInt() ?? (json['ratingCount'] as num?)?.toInt() ?? 0,
      );
}

/// Гол в сохранённой сводке матча.
class MatchGoal {
  const MatchGoal({
    required this.minute,
    required this.clubId,
    this.playerId,
    this.assistPlayerId,
  });

  final int minute;
  final String clubId;
  final String? playerId;
  final String? assistPlayerId;
}

/// Карточка в сохранённой сводке матча.
class MatchCard {
  const MatchCard({
    required this.minute,
    required this.clubId,
    this.playerId,
    this.red = false,
  });

  final int minute;
  final String clubId;
  final String? playerId;
  final bool red;
}

/// Компактная сводка сыгранного матча для истории, журнала игрока и матч-центра.
class MatchSummary {
  const MatchSummary({
    required this.fixtureId,
    required this.competitionId,
    required this.date,
    required this.homeClubId,
    required this.awayClubId,
    required this.homeScore,
    required this.awayScore,
    this.shootoutHome,
    this.shootoutAway,
    this.attendance = 0,
    this.goals = const [],
    this.cards = const [],
    this.homeLineup = const [],
    this.awayLineup = const [],
  });

  final String fixtureId;
  final String competitionId;
  final String date;
  final String homeClubId;
  final String awayClubId;
  final int homeScore;
  final int awayScore;
  final int? shootoutHome;
  final int? shootoutAway;

  /// Посещаемость матча (0 — если данные отсутствуют).
  final int attendance;
  final List<MatchGoal> goals;
  final List<MatchCard> cards;

  /// Составы сохраняются для матчей пользователя (подробных отчётов).
  final List<String> homeLineup;
  final List<String> awayLineup;

  bool get decidedOnPenalties => shootoutHome != null && shootoutAway != null;

  Map<String, dynamic> toJson() => {
        'f': fixtureId,
        'c': competitionId,
        if (date.isNotEmpty) 'd': date,
        'h': homeClubId,
        'a': awayClubId,
        'hs': homeScore,
        'as': awayScore,
        if (shootoutHome != null) 'sh': shootoutHome,
        if (shootoutAway != null) 'sa': shootoutAway,
        if (attendance > 0) 'att': attendance,
        if (goals.isNotEmpty)
          'g': [
            for (final goal in goals) [goal.minute, goal.clubId, goal.playerId, goal.assistPlayerId],
          ],
        if (cards.isNotEmpty)
          'k': [
            for (final card in cards) [card.minute, card.clubId, card.playerId, card.red ? 1 : 0],
          ],
        if (homeLineup.isNotEmpty) 'lh': homeLineup,
        if (awayLineup.isNotEmpty) 'la': awayLineup,
      };

  factory MatchSummary.fromJson(Map<String, dynamic> json) {
    final goals = <MatchGoal>[];
    for (final raw in (json['g'] as List?) ?? const []) {
      if (raw is! List || raw.length < 2) continue;
      goals.add(MatchGoal(
        minute: (raw[0] as num?)?.toInt() ?? 0,
        clubId: raw[1] as String? ?? '',
        playerId: raw.length > 2 ? raw[2] as String? : null,
        assistPlayerId: raw.length > 3 ? raw[3] as String? : null,
      ));
    }
    final cards = <MatchCard>[];
    for (final raw in (json['k'] as List?) ?? const []) {
      if (raw is! List || raw.length < 2) continue;
      final flag = raw.length > 3 ? raw[3] : 0;
      cards.add(MatchCard(
        minute: (raw[0] as num?)?.toInt() ?? 0,
        clubId: raw[1] as String? ?? '',
        playerId: raw.length > 2 ? raw[2] as String? : null,
        red: flag == 1 || flag == true,
      ));
    }
    return MatchSummary(
      fixtureId: json['f'] as String? ?? '',
      competitionId: json['c'] as String? ?? '',
      date: json['d'] as String? ?? '',
      homeClubId: json['h'] as String? ?? '',
      awayClubId: json['a'] as String? ?? '',
      homeScore: (json['hs'] as num?)?.toInt() ?? 0,
      awayScore: (json['as'] as num?)?.toInt() ?? 0,
      shootoutHome: (json['sh'] as num?)?.toInt(),
      shootoutAway: (json['sa'] as num?)?.toInt(),
      attendance: (json['att'] as num?)?.toInt() ?? 0,
      goals: List.unmodifiable(goals),
      cards: List.unmodifiable(cards),
      homeLineup: List.unmodifiable(((json['lh'] as List?) ?? const []).map((e) => e.toString())),
      awayLineup: List.unmodifiable(((json['la'] as List?) ?? const []).map((e) => e.toString())),
    );
  }
}
