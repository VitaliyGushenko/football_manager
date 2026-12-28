import 'dart:math' as math;

import '../press/player_press_models.dart';

/// Режим карьеры: тренерская (исходная) или карьера игрока.
enum CareerMode { coach, player }

/// Решение AI-тренера по персонажу на конкретный матч.
enum PlayerCoachDecision { starter, bench, outOfSquad }

/// Индивидуальный тренировочный фокус персонажа.
enum PlayerTrainingFocus { balanced, finishing, passing, dribbling, physical, tactical }

/// Тип предложения персонажу.
enum PlayerOfferKind { contract, transfer }

/// AI-тренер клуба игрока.
class PlayerAICoach {
  PlayerAICoach({
    required this.name,
    required this.quality,
    required this.style,
  });

  String name;
  int quality;
  String style;

  factory PlayerAICoach.fromJson(Map<String, dynamic> json) => PlayerAICoach(
        name: json['name'] as String? ?? 'Главный тренер',
        quality: ((json['quality'] as num?)?.toInt() ?? 60).clamp(30, 95),
        style: json['style'] as String? ?? 'balanced',
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'quality': quality,
        'style': style,
      };
}

/// Агент персонажа.
class PlayerAgent {
  PlayerAgent({
    required this.name,
    required this.quality,
  });

  String name;
  int quality;

  factory PlayerAgent.fromJson(Map<String, dynamic> json) => PlayerAgent(
        name: json['name'] as String? ?? 'Агент',
        quality: ((json['quality'] as num?)?.toInt() ?? 50).clamp(0, 100),
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'quality': quality,
      };
}

/// Предложение контракта или трансфера персонажу.
class PlayerCareerOffer {
  PlayerCareerOffer({
    required this.id,
    required this.clubId,
    required this.kind,
    required this.weeklyWageEur,
    required this.contractUntil,
    required this.createdAt,
    this.squadNumber,
    this.expiresOn,
  });

  final String id;
  final String clubId;
  final PlayerOfferKind kind;
  final int weeklyWageEur;
  final String contractUntil;
  final String createdAt;
  final int? squadNumber;

  /// ISO-дата, после которой предложение сгорает (старые сейвы без поля
  /// считаются бессрочными до первого срока).
  final String? expiresOn;

  bool isExpiredOn(DateTime date) {
    final expiry = expiresOn;
    if (expiry == null || expiry.isEmpty) return false;
    final today = '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    return expiry.compareTo(today) < 0;
  }

  factory PlayerCareerOffer.fromJson(Map<String, dynamic> json) => PlayerCareerOffer(
        id: json['id'] as String? ?? '',
        clubId: json['clubId'] as String? ?? '',
        kind: json['kind'] == 'transfer' ? PlayerOfferKind.transfer : PlayerOfferKind.contract,
        weeklyWageEur: (json['weeklyWageEur'] as num?)?.toInt() ?? 0,
        contractUntil: json['contractUntil'] as String? ?? '',
        createdAt: json['createdAt'] as String? ?? '',
        squadNumber: (json['squadNumber'] as num?)?.toInt(),
        expiresOn: json['expiresOn']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'clubId': clubId,
        'kind': kind.name,
        'weeklyWageEur': weeklyWageEur,
        'contractUntil': contractUntil,
        'createdAt': createdAt,
        if (squadNumber != null) 'squadNumber': squadNumber,
        if (expiresOn != null) 'expiresOn': expiresOn,
      };
}

/// Запись личного журнала матчей персонажа.
class PlayerMatchLog {
  PlayerMatchLog({
    required this.fixtureId,
    required this.date,
    required this.season,
    required this.clubId,
    required this.opponentClubId,
    required this.competitionId,
    required this.home,
    required this.minutes,
    required this.started,
    required this.subOnMinute,
    required this.goals,
    required this.assists,
    required this.yellowCards,
    required this.redCards,
    required this.rating,
    required this.motm,
    required this.homeScore,
    required this.awayScore,
  });

  final String fixtureId;
  final String date;
  final String season;
  final String clubId;
  final String opponentClubId;
  final String competitionId;
  final bool home;
  final int minutes;
  final bool started;
  final int? subOnMinute;
  final int goals;
  final int assists;
  final int yellowCards;
  final int redCards;
  final double rating;
  final bool motm;
  final int homeScore;
  final int awayScore;

  bool get played => minutes > 0;

  factory PlayerMatchLog.fromJson(Map<String, dynamic> json) => PlayerMatchLog(
        fixtureId: json['fixtureId'] as String? ?? '',
        date: json['date'] as String? ?? '',
        season: json['season'] as String? ?? '',
        clubId: json['clubId'] as String? ?? '',
        opponentClubId: json['opponentClubId'] as String? ?? '',
        competitionId: json['competitionId'] as String? ?? '',
        home: json['home'] == true,
        minutes: (json['minutes'] as num?)?.toInt() ?? 0,
        started: json['started'] == true,
        subOnMinute: (json['subOnMinute'] as num?)?.toInt(),
        goals: (json['goals'] as num?)?.toInt() ?? 0,
        assists: (json['assists'] as num?)?.toInt() ?? 0,
        yellowCards: (json['yellowCards'] as num?)?.toInt() ?? 0,
        redCards: (json['redCards'] as num?)?.toInt() ?? 0,
        rating: (json['rating'] as num?)?.toDouble() ?? 0,
        motm: json['motm'] == true,
        homeScore: (json['homeScore'] as num?)?.toInt() ?? 0,
        awayScore: (json['awayScore'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'fixtureId': fixtureId,
        'date': date,
        'season': season,
        'clubId': clubId,
        'opponentClubId': opponentClubId,
        'competitionId': competitionId,
        'home': home,
        'minutes': minutes,
        'started': started,
        if (subOnMinute != null) 'subOnMinute': subOnMinute,
        'goals': goals,
        'assists': assists,
        'yellowCards': yellowCards,
        'redCards': redCards,
        'rating': rating,
        'motm': motm,
        'homeScore': homeScore,
        'awayScore': awayScore,
      };
}

/// Персональное состояние карьеры игрока.
class PlayerCareerState {
  PlayerCareerState({
    required this.playerId,
    required this.aiCoach,
    required this.agent,
    this.coachTrust = 50,
    this.fanAffinity = 50,
    this.mediaReputation = 40,
    this.trainingFocus = 'balanced',
    List<String>? achievements,
    List<PlayerCareerOffer>? offers,
    List<PlayerMatchLog>? matchLog,
    this.lastDecisionFixtureId = '',
    this.lastDecisionStatus = 'bench',
    this.lastDecisionReason = '',
    this.careerEnded = false,
    this.careerEndReason = '',
    this.transferRequested = false,
    this.lastOfferDate = '',
    List<PlayerPressRecord>? pressHistory,
    PlayerPressMemory? pressMemory,
  })  : achievements = achievements ?? <String>[],
        offers = offers ?? <PlayerCareerOffer>[],
        matchLog = matchLog ?? <PlayerMatchLog>[],
        pressHistory = pressHistory ?? <PlayerPressRecord>[],
        pressMemory = pressMemory ?? PlayerPressMemory();

  final String playerId;
  PlayerAICoach aiCoach;
  PlayerAgent agent;

  /// Доверие тренера, 0–100.
  int coachTrust;

  /// Отношение болельщиков, 0–100.
  int fanAffinity;

  /// Медийная репутация, 0–100.
  int mediaReputation;

  /// Ключ из [PlayerTrainingFocus].
  String trainingFocus;

  final List<String> achievements;
  final List<PlayerCareerOffer> offers;
  final List<PlayerMatchLog> matchLog;

  /// Решение AI-тренера на ближайший/последний матч.
  String lastDecisionFixtureId;
  String lastDecisionStatus;
  String lastDecisionReason;

  bool careerEnded;
  String careerEndReason;

  /// Игрок запросил трансфер: клуб и болельщики недовольны, интерес клубов выше.
  bool transferRequested;

  /// ISO-дата последнего месячного предложения (защита от повторов).
  String lastOfferDate;

  /// История личных пресс-конференций (новые в конце).
  final List<PlayerPressRecord> pressHistory;

  /// Память прессы: повторы тем, последние ответы, отношения изданий.
  final PlayerPressMemory pressMemory;

  bool hasPressRecord(String fixtureId) =>
      pressHistory.any((record) => record.fixtureId == fixtureId);

  int get maxTrust => math.max(0, math.min(100, coachTrust));

  PlayerCoachDecision decisionFor(String fixtureId) {
    if (lastDecisionFixtureId != fixtureId) return PlayerCoachDecision.bench;
    return switch (lastDecisionStatus) {
      'starter' => PlayerCoachDecision.starter,
      'out' => PlayerCoachDecision.outOfSquad,
      _ => PlayerCoachDecision.bench,
    };
  }

  PlayerMatchLog? get lastMatch {
    if (matchLog.isEmpty) return null;
    return matchLog.last;
  }

  void addCoachTrust(int delta) {
    coachTrust = (coachTrust + delta).clamp(0, 100).toInt();
  }

  void addFanAffinity(int delta) {
    fanAffinity = (fanAffinity + delta).clamp(0, 100).toInt();
  }

  void addMediaReputation(int delta) {
    mediaReputation = (mediaReputation + delta).clamp(0, 100).toInt();
  }

  factory PlayerCareerState.fromJson(Map<String, dynamic> json) {
    return PlayerCareerState(
      playerId: json['playerId'] as String? ?? '',
      aiCoach: PlayerAICoach.fromJson(
        (json['aiCoach'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      agent: PlayerAgent.fromJson(
        (json['agent'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      coachTrust: ((json['coachTrust'] as num?)?.toInt() ?? 50).clamp(0, 100),
      fanAffinity: ((json['fanAffinity'] as num?)?.toInt() ?? 50).clamp(0, 100),
      mediaReputation: ((json['mediaReputation'] as num?)?.toInt() ?? 40).clamp(0, 100),
      trainingFocus: json['trainingFocus'] as String? ?? 'balanced',
      achievements: ((json['achievements'] as List?) ?? const []).map((e) => e.toString()).toList(),
      offers: [
        for (final raw in (json['offers'] as List?) ?? const [])
          if (raw is Map) PlayerCareerOffer.fromJson(raw.cast<String, dynamic>()),
      ],
      matchLog: [
        for (final raw in (json['matchLog'] as List?) ?? const [])
          if (raw is Map) PlayerMatchLog.fromJson(raw.cast<String, dynamic>()),
      ],
      lastDecisionFixtureId: json['lastDecisionFixtureId'] as String? ?? '',
      lastDecisionStatus: json['lastDecisionStatus'] as String? ?? 'bench',
      lastDecisionReason: json['lastDecisionReason'] as String? ?? '',
      careerEnded: json['careerEnded'] == true,
      careerEndReason: json['careerEndReason'] as String? ?? '',
      transferRequested: json['transferRequested'] == true,
      lastOfferDate: json['lastOfferDate'] as String? ?? '',
      pressHistory: [
        for (final raw in (json['pressHistory'] as List?) ?? const [])
          if (raw is Map) PlayerPressRecord.fromJson(raw.cast<String, dynamic>()),
      ],
      pressMemory: json['pressMemory'] is Map
          ? PlayerPressMemory.fromJson((json['pressMemory'] as Map).cast<String, dynamic>())
          : PlayerPressMemory(),
    );
  }

  Map<String, dynamic> toJson() => {
        'playerId': playerId,
        'aiCoach': aiCoach.toJson(),
        'agent': agent.toJson(),
        'coachTrust': coachTrust,
        'fanAffinity': fanAffinity,
        'mediaReputation': mediaReputation,
        'trainingFocus': trainingFocus,
        'achievements': achievements,
        'offers': offers.map((offer) => offer.toJson()).toList(growable: false),
        'matchLog': matchLog.map((log) => log.toJson()).toList(growable: false),
        'lastDecisionFixtureId': lastDecisionFixtureId,
        'lastDecisionStatus': lastDecisionStatus,
        'lastDecisionReason': lastDecisionReason,
        'careerEnded': careerEnded,
        'careerEndReason': careerEndReason,
        'transferRequested': transferRequested,
        'lastOfferDate': lastOfferDate,
        'pressHistory': pressHistory.map((r) => r.toJson()).toList(growable: false),
        'pressMemory': pressMemory.toJson(),
      };
}
