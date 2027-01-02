import 'dart:math';

import '../engine/board_engine.dart';
import '../engine/club_strategy_engine.dart';
import '../engine/european_cup_engine.dart';
import '../engine/player_career_engine.dart';
import '../engine/sponsor_engine.dart';
import '../match/match_engine.dart';
import '../press/press_models.dart';
import '../story/player_goals.dart';
import '../story/relations.dart';
import '../story/scenarios.dart';
import '../story/story_engine.dart';
import '../story/story_models.dart';
import '../tactics/player_instructions.dart';
import '../tactics/tactical_plan.dart';
import '../transfer/transfer_calendar.dart';
import '../transfer/transfer_models.dart';
import 'board_objective.dart';
import 'club.dart';
import 'club_event.dart';
import 'club_strategy.dart';
import 'cohesion.dart';
import 'cup_competition.dart';
import 'fixture.dart';
import 'formations.dart';
import 'game_data.dart';
import 'job_offer.dart';
import 'nationality.dart';
import 'news_models.dart';
import 'player.dart';
import 'player_career.dart';
import 'saved_plan.dart';
import 'scouting_models.dart';
import 'season_archive.dart';
import 'statistics.dart';

String isoDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime parseIsoDate(String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return DateTime(2025, 7, 1);
  return DateTime(parsed.year, parsed.month, parsed.day);
}

class FixtureResult {
  const FixtureResult({
    required this.homeScore,
    required this.awayScore,
    this.shootoutHome,
    this.shootoutAway,
  });

  final int homeScore;
  final int awayScore;

  /// Серия пенальти в кубковых матчах (null — победитель определён в основное время).
  final int? shootoutHome;
  final int? shootoutAway;

  bool get decidedOnPenalties => shootoutHome != null && shootoutAway != null;

  factory FixtureResult.fromJson(Map<String, dynamic> json) => FixtureResult(
        homeScore: (json['home'] as num?)?.toInt() ?? 0,
        awayScore: (json['away'] as num?)?.toInt() ?? 0,
        shootoutHome: (json['shootoutHome'] as num?)?.toInt(),
        shootoutAway: (json['shootoutAway'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'home': homeScore,
        'away': awayScore,
        if (shootoutHome != null) 'shootoutHome': shootoutHome,
        if (shootoutAway != null) 'shootoutAway': shootoutAway,
      };
}

/// Динамическое состояние игрока в карьере (оверлей над статическим датасетом).
class PlayerState {
  PlayerState({
    required this.clubId,
    required this.squadNumber,
    required this.morale,
    required this.fitness,
    required this.form,
    required this.injuryWeeks,
    required this.suspensionMatches,
    required this.contractUntil,
    required this.weeklyWageEur,
    required this.marketValueEur,
    required this.yellowCards,
    required this.goals,
    required this.assists,
    required this.appearances,
    this.starts = 0,
    this.retrainPosition,
    this.retrainDaysLeft = 0,
    this.retrainTotalDays = 0,
    this.retrainStartDate,
    this.promisedRole,
    this.unfulfilledPromiseMatches = 0,
    this.lastTalkDate,
    this.loanParentClubId,
    this.loanWageSharePct = 50,
    this.loanEndDate,
    this.injuryTotalWeeks = 0,
    this.injuryReturnDate,
    this.trainingProgress = 0,
    this.trainingAttributeGains = 0,
    this.minutesPlayed = 0,
    this.ratingSum = 0,
    this.ratingCount = 0,
    this.redCards = 0,
    this.declineProgress = 0,
    this.declineAttributeLosses = 0,
    this.potentialMomentum = 0,
    this.isYouth = false,
    this.seasonStartOverall,
    this.seasonStartPotential,
    this.seasonStartMarketValueEur,
    Map<String, CompStatLine>? competitionStats,
  }) : competitionStats = competitionStats ?? <String, CompStatLine>{};

  String? clubId;
  int? squadNumber;
  double morale;
  double fitness;
  double form;
  int injuryWeeks;
  int suspensionMatches;
  String contractUntil;
  int weeklyWageEur;
  int marketValueEur;
  int yellowCards;
  int goals;
  int assists;
  int appearances;
  int starts;
  String? promisedRole;
  int unfulfilledPromiseMatches;
  String? lastTalkDate;
  String? loanParentClubId;
  int loanWageSharePct;
  String? loanEndDate;

  /// Полная длительность текущей травмы в неделях и дата возвращения после
  /// травмы длительностью 2+ недели (факт для прессы и событий).
  int injuryTotalWeeks;
  String? injuryReturnDate;

  /// Накопленный прогресс тренировок (0..10): при заполнении улучшается атрибут.
  double trainingProgress;

  /// Сколько приростов атрибутов накоплено с последнего повышения overall.
  int trainingAttributeGains;

  /// Сезонная статистика: сыгранные минуты, сумма оценок и число матчей с оценкой, красные карточки.
  int minutesPlayed;
  double ratingSum;
  int ratingCount;
  int redCards;

  /// Накопленный прогресс возрастного спада (0..10) и счётчик потерь атрибутов до снижения overall.
  double declineProgress;
  int declineAttributeLosses;

  /// Динамический потенциал: накопленный баланс проявлений игрока (-10..10).
  /// Положительный при хорошей игре и достаточном времени, отрицательный —
  /// при играх без результата или отсутствии практики.
  double potentialMomentum;

  /// Рейтинг, потенциал и стоимость на старте текущего сезона — для дельты в профиле.
  int? seasonStartOverall;
  int? seasonStartPotential;
  int? seasonStartMarketValueEur;

  int overallSeasonDelta(int currentOverall) =>
      currentOverall - (seasonStartOverall ?? currentOverall);

  int potentialSeasonDelta(int currentPotential) =>
      currentPotential - (seasonStartPotential ?? currentPotential);

  double? get marketValueSeasonGrowthPct {
    final start = seasonStartMarketValueEur;
    if (start == null || start <= 0) return null;
    return (marketValueEur - start) * 100 / start;
  }

  /// Игрок молодёжной команды: выпускник академии, ещё не переведённый в основу.
  bool isYouth;

  /// Активное переобучение на новую позицию: цель, оставшиеся дни, общая
  /// длительность и дата старта. Пусто — переобучения нет.
  String? retrainPosition;
  int retrainDaysLeft;
  int retrainTotalDays;
  String? retrainStartDate;

  bool get isRetraining => retrainPosition != null && retrainDaysLeft > 0;

  double get retrainProgress {
    if (retrainTotalDays <= 0 || retrainDaysLeft <= 0) return 0;
    return (1.0 - retrainDaysLeft / retrainTotalDays).clamp(0.0, 1.0).toDouble();
  }

  /// Статистика по соревнованиям текущего сезона (ключ — id лиги, кубка или еврокубка).
  final Map<String, CompStatLine> competitionStats;

  /// Средний оценочный рейтинг за сезон (0 — матчей не было).
  double get averageRating => ratingCount > 0 ? ratingSum / ratingCount : 0.0;

  bool get isAvailable => injuryWeeks <= 0 && suspensionMatches <= 0;

  bool get isOnLoan => loanParentClubId != null;

  void addMorale(double delta) {
    morale = (morale + delta).clamp(15.0, 98.0).toDouble();
  }

  void addFitness(double delta) {
    fitness = (fitness + delta).clamp(10.0, 100.0).toDouble();
  }

  void addForm(double delta) {
    form = (form + delta).clamp(-1.0, 1.0).toDouble();
  }

  factory PlayerState.fromJson(Map<String, dynamic> json) => PlayerState(
        clubId: json['clubId'] as String?,
        squadNumber: (json['squadNumber'] as num?)?.toInt(),
        morale: (json['morale'] as num?)?.toDouble() ?? 65,
        fitness: (json['fitness'] as num?)?.toDouble() ?? 100,
        form: (json['form'] as num?)?.toDouble() ?? 0,
        injuryWeeks: (json['injuryWeeks'] as num?)?.toInt() ?? 0,
        suspensionMatches: (json['suspensionMatches'] as num?)?.toInt() ?? 0,
        contractUntil: json['contractUntil'] as String? ?? '2027-06-30',
        weeklyWageEur: (json['weeklyWageEur'] as num?)?.toInt() ?? 0,
        marketValueEur: (json['marketValueEur'] as num?)?.toInt() ?? 0,
        yellowCards: (json['yellowCards'] as num?)?.toInt() ?? 0,
        goals: (json['goals'] as num?)?.toInt() ?? 0,
        assists: (json['assists'] as num?)?.toInt() ?? 0,
        appearances: (json['appearances'] as num?)?.toInt() ?? 0,
        starts: (json['starts'] as num?)?.toInt() ?? 0,
        retrainPosition: json['retrainPosition'] as String?,
        retrainDaysLeft: (json['retrainDaysLeft'] as num?)?.toInt() ?? 0,
        retrainTotalDays: (json['retrainTotalDays'] as num?)?.toInt() ?? 0,
        retrainStartDate: json['retrainStartDate'] as String?,
        promisedRole: json['promisedRole'] as String?,
        unfulfilledPromiseMatches: (json['unfulfilledPromiseMatches'] as num?)?.toInt() ?? 0,
        lastTalkDate: json['lastTalkDate'] as String?,
        loanParentClubId: json['loanParentClubId'] as String?,
        loanWageSharePct: (json['loanWageSharePct'] as num?)?.toInt() ?? 50,
        loanEndDate: json['loanEndDate'] as String?,
        injuryTotalWeeks: (json['injuryTotalWeeks'] as num?)?.toInt() ?? 0,
        injuryReturnDate: json['injuryReturnDate'] as String?,
        trainingProgress: (json['trainingProgress'] as num?)?.toDouble() ?? 0,
        trainingAttributeGains: (json['trainingAttributeGains'] as num?)?.toInt() ?? 0,
        minutesPlayed: (json['minutesPlayed'] as num?)?.toInt() ?? 0,
        ratingSum: (json['ratingSum'] as num?)?.toDouble() ?? 0,
        ratingCount: (json['ratingCount'] as num?)?.toInt() ?? 0,
        redCards: (json['redCards'] as num?)?.toInt() ?? 0,
        declineProgress: (json['declineProgress'] as num?)?.toDouble() ?? 0,
        declineAttributeLosses: (json['declineAttributeLosses'] as num?)?.toInt() ?? 0,
        potentialMomentum: (json['potentialMomentum'] as num?)?.toDouble() ?? 0,
        isYouth: json['isYouth'] as bool? ?? false,
        seasonStartOverall: (json['seasonStartOverall'] as num?)?.toInt(),
        seasonStartPotential: (json['seasonStartPotential'] as num?)?.toInt(),
        seasonStartMarketValueEur: (json['seasonStartMarketValueEur'] as num?)?.toInt(),
        competitionStats: {
          for (final entry in ((json['competitionStats'] as Map?) ?? const {}).entries)
            if (entry.value is Map)
              entry.key.toString(): CompStatLine.fromJson((entry.value as Map).cast<String, dynamic>()),
        },
      );

  Map<String, dynamic> toJson() => {
        'clubId': clubId,
        'squadNumber': squadNumber,
        'morale': morale,
        'fitness': fitness,
        'form': form,
        'injuryWeeks': injuryWeeks,
        'suspensionMatches': suspensionMatches,
        'contractUntil': contractUntil,
        'weeklyWageEur': weeklyWageEur,
        'marketValueEur': marketValueEur,
        'yellowCards': yellowCards,
        'goals': goals,
        'assists': assists,
        'appearances': appearances,
        'starts': starts,
        if (retrainPosition != null) 'retrainPosition': retrainPosition,
        if (retrainDaysLeft != 0) 'retrainDaysLeft': retrainDaysLeft,
        if (retrainTotalDays != 0) 'retrainTotalDays': retrainTotalDays,
        if (retrainStartDate != null) 'retrainStartDate': retrainStartDate,
        'promisedRole': promisedRole,
        'unfulfilledPromiseMatches': unfulfilledPromiseMatches,
        'lastTalkDate': lastTalkDate,
        'loanParentClubId': loanParentClubId,
        'loanWageSharePct': loanWageSharePct,
        'loanEndDate': loanEndDate,
        if (injuryTotalWeeks != 0) 'injuryTotalWeeks': injuryTotalWeeks,
        if (injuryReturnDate != null) 'injuryReturnDate': injuryReturnDate,
        'trainingProgress': trainingProgress,
        'trainingAttributeGains': trainingAttributeGains,
        'minutesPlayed': minutesPlayed,
        'ratingSum': ratingSum,
        'ratingCount': ratingCount,
        'redCards': redCards,
        'declineProgress': declineProgress,
        'declineAttributeLosses': declineAttributeLosses,
        if (potentialMomentum != 0) 'potentialMomentum': potentialMomentum,
        if (seasonStartOverall != null) 'seasonStartOverall': seasonStartOverall,
        if (seasonStartPotential != null) 'seasonStartPotential': seasonStartPotential,
        if (seasonStartMarketValueEur != null)
          'seasonStartMarketValueEur': seasonStartMarketValueEur,
        if (isYouth) 'isYouth': true,
        if (competitionStats.isNotEmpty)
          'competitionStats': {
            for (final entry in competitionStats.entries) entry.key: entry.value.toJson(),
          },
      };
}

/// Запись о проведённой командной установке (последние хранятся в сейве).
class TeamTalkRecord {
  const TeamTalkRecord({
    required this.date,
    required this.fixtureId,
    required this.preMatch,
    required this.scenario,
    required this.optionId,
    required this.tone,
    required this.result,
    this.moraleDelta = 0,
    this.formDelta = 0,
    this.affected = 0,
  });

  final String date;
  final String fixtureId;
  final bool preMatch;
  final String scenario;
  final String optionId;
  final String tone;

  /// Исход матча для послематчевого разговора: win / draw / loss (пусто до матча).
  final String result;
  final double moraleDelta;
  final double formDelta;
  final int affected;

  factory TeamTalkRecord.fromJson(Map<String, dynamic> json) => TeamTalkRecord(
        date: json['date'] as String? ?? '',
        fixtureId: json['fixtureId'] as String? ?? '',
        preMatch: json['preMatch'] as bool? ?? false,
        scenario: json['scenario'] as String? ?? 'neutral',
        optionId: json['optionId'] as String? ?? '',
        tone: json['tone'] as String? ?? 'neutral',
        result: json['result'] as String? ?? '',
        moraleDelta: (json['moraleDelta'] as num?)?.toDouble() ?? 0,
        formDelta: (json['formDelta'] as num?)?.toDouble() ?? 0,
        affected: (json['affected'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'date': date,
        'fixtureId': fixtureId,
        'preMatch': preMatch,
        'scenario': scenario,
        'optionId': optionId,
        'tone': tone,
        'result': result,
        if (moraleDelta != 0) 'moraleDelta': moraleDelta,
        if (formDelta != 0) 'formDelta': formDelta,
        if (affected != 0) 'affected': affected,
      };
}

class ClubState {
  ClubState({
    required this.transferBudgetEur,
    required this.wageBudgetEurPerWeek,
    required this.balanceEur,
    this.matchesPlayed = 0,
    this.stadiumLevel = 1,
    this.trainingLevel = 1,
    this.academyLevel = 1,
    this.medicalLevel = 1,
    this.sponsorName = '',
    this.sponsorAnnualEur = 0,
    this.sponsorSeasonsLeft = 0,
    this.sponsorBonusEur = 0,
    this.sponsorBonusTarget = 0,
  });

  int transferBudgetEur;
  int wageBudgetEurPerWeek;
  int balanceEur;

  /// Число сыгранных матчей клуба в сезоне (для оценки игрового времени).
  int matchesPlayed;

  /// Уровни клубной инфраструктуры (1–5).
  int stadiumLevel;
  int trainingLevel;
  int academyLevel;
  int medicalLevel;

  /// Действующий спонсорский контракт клуба.
  String sponsorName;
  int sponsorAnnualEur;
  int sponsorSeasonsLeft;

  /// Бонус за место в таблице: сумма и максимально допустимое место.
  int sponsorBonusEur;
  int sponsorBonusTarget;

  factory ClubState.fromJson(Map<String, dynamic> json) => ClubState(
        transferBudgetEur: (json['transferBudgetEur'] as num?)?.toInt() ?? 0,
        wageBudgetEurPerWeek: (json['wageBudgetEurPerWeek'] as num?)?.toInt() ?? 0,
        balanceEur: (json['balanceEur'] as num?)?.toInt() ?? 0,
        matchesPlayed: (json['matchesPlayed'] as num?)?.toInt() ?? 0,
        stadiumLevel: ((json['stadiumLevel'] as num?)?.toInt() ?? 1).clamp(1, 5),
        trainingLevel: ((json['trainingLevel'] as num?)?.toInt() ?? 1).clamp(1, 5),
        academyLevel: ((json['academyLevel'] as num?)?.toInt() ?? 1).clamp(1, 5),
        medicalLevel: ((json['medicalLevel'] as num?)?.toInt() ?? 1).clamp(1, 5),
        sponsorName: json['sponsorName'] as String? ?? '',
        sponsorAnnualEur: (json['sponsorAnnualEur'] as num?)?.toInt() ?? 0,
        sponsorSeasonsLeft: (json['sponsorSeasonsLeft'] as num?)?.toInt() ?? 0,
        sponsorBonusEur: (json['sponsorBonusEur'] as num?)?.toInt() ?? 0,
        sponsorBonusTarget: (json['sponsorBonusTarget'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'transferBudgetEur': transferBudgetEur,
        'wageBudgetEurPerWeek': wageBudgetEurPerWeek,
        'balanceEur': balanceEur,
        'matchesPlayed': matchesPlayed,
        if (stadiumLevel != 1) 'stadiumLevel': stadiumLevel,
        if (trainingLevel != 1) 'trainingLevel': trainingLevel,
        if (academyLevel != 1) 'academyLevel': academyLevel,
        if (medicalLevel != 1) 'medicalLevel': medicalLevel,
        if (sponsorName.isNotEmpty) 'sponsorName': sponsorName,
        if (sponsorAnnualEur != 0) 'sponsorAnnualEur': sponsorAnnualEur,
        if (sponsorSeasonsLeft != 0) 'sponsorSeasonsLeft': sponsorSeasonsLeft,
        if (sponsorBonusEur != 0) 'sponsorBonusEur': sponsorBonusEur,
        if (sponsorBonusTarget != 0) 'sponsorBonusTarget': sponsorBonusTarget,
      };
}

class FinanceEntry {
  const FinanceEntry({
    required this.id,
    required this.date,
    required this.category,
    required this.description,
    required this.amountEur,
    this.source = '',
  });

  final String id;
  final String date;
  final String category;
  final String description;
  final int amountEur;

  /// Источник события (например, название события клуба), если он известен.
  final String source;

  factory FinanceEntry.fromJson(Map<String, dynamic> json) => FinanceEntry(
        id: json['id'] as String? ?? 'finance:0',
        date: json['date'] as String? ?? '',
        category: json['category'] as String? ?? 'other',
        description: json['description'] as String? ?? '',
        amountEur: (json['amountEur'] as num?)?.toInt() ?? 0,
        source: json['source'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'category': category,
        'description': description,
        'amountEur': amountEur,
        if (source.isNotEmpty) 'source': source,
      };
}

/// Сохранённый прогресс игрока после переходов сезонов (возраст, рейтинги, атрибуты).
class PlayerDevelopment {
  const PlayerDevelopment({
    required this.age,
    required this.overall,
    required this.potential,
    required this.attributes,
    required this.goalkeeping,
    this.positions,
    this.primaryPosition,
  });

  final int age;
  final int overall;
  final int potential;
  final Map<String, int> attributes;
  final Map<String, int> goalkeeping;
  final List<String>? positions;
  final String? primaryPosition;

  factory PlayerDevelopment.fromJson(Map<String, dynamic> json) {
    Map<String, int> intMap(dynamic raw) {
      if (raw is! Map) return <String, int>{};
      final result = <String, int>{};
      raw.forEach((key, value) {
        if (value is num) result[key.toString()] = value.toInt();
      });
      return result;
    }

    final rawPositions = json['positions'];
    return PlayerDevelopment(
      age: (json['age'] as num?)?.toInt() ?? 0,
      overall: (json['overall'] as num?)?.toInt() ?? 0,
      potential: (json['potential'] as num?)?.toInt() ?? 0,
      attributes: intMap(json['attributes']),
      goalkeeping: intMap(json['goalkeeping']),
      positions: rawPositions is List ? rawPositions.map((e) => e.toString()).toList(growable: false) : null,
      primaryPosition: json['primaryPosition'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'age': age,
        'overall': overall,
        'potential': potential,
        'attributes': attributes,
        'goalkeeping': goalkeeping,
        if (positions != null) 'positions': positions,
        if (primaryPosition != null) 'primaryPosition': primaryPosition,
      };
}

/// Полное сохраняемое состояние карьеры.
class CareerState {
  CareerState({
    required this.coachName,
    required this.coachNationality,
    required this.coachAge,
    required this.clubId,
    required this.season,
    required this.date,
    required this.results,
    required this.players,
    required this.clubs,
    required this.inbox,
    required this.nextInboxId,
    List<NewsArticle>? newsFeed,
    this.nextNewsId = 1,
    NewsPreferences? newsPreferences,
    MediaMemory? mediaMemory,
    List<PressConferenceRecord>? pressHistory,
    PressMemory? pressMemory,
    this.nextPressId = 1,
    this.formation = '4-3-3',
    this.mentality = 'balanced',
    this.pressing = 1,
    this.tempo = 1,
    this.width = 1,
    this.passingStyle = 1,
    this.defensiveLine = 1,
    this.attackFocus = 'balanced',
    Map<String, PlayerDuty>? playerDuties,
    Map<String, List<PlayerInstruction>>? playerInstructions,
    List<String>? lineup,
    List<String>? bench,
    List<PlannedSubstitution>? plannedSubstitutions,
    List<String>? transferListed,
    List<String>? loanListed,
    List<TransferOffer>? incomingOffers,
    List<TransferOfferAttempt>? transferOfferAttempts,
    List<TransferRecord>? transferHistory,
    List<TransferInstallment>? transferInstallments,
    this.nextTransferId = 1,
    List<String>? pendingTransferWindowRecaps,
    this.lastTransferWindowRecapKey = '',
    Map<String, List<String>>? leagueClubs,
    List<Fixture>? fixtures,
    Map<String, PlayerDevelopment>? playerDevelopment,
    List<FinanceEntry>? ledger,
    this.nextFinanceId = 1,
    this.trainingFocus = 'balanced',
    this.trainingIntensity = 1,
    this.boardConfidence = 65,
    this.objectiveType = 'topHalf',
    this.objectiveText = '',
    this.objectiveTarget = 10,
    this.boardObjectiveMisses = 0,
    this.cupObjectiveText = '',
    this.cupObjectiveTargetRound = 0,
    this.euroObjectiveText = '',
    this.euroObjectiveTargetStage = '',
    this.careerOver = false,
    this.careerOverReason = '',
    this.careerSeed = 0,
    this.coachReputation = 50,
    List<JobOffer>? jobOffers,
    List<Player>? newPlayers,
    Map<String, String>? individualPrograms,
    List<String>? matchLessons,
    this.lastPreMatchExpectedXg,
    this.lastPreMatchOpponentXg,
    this.lastPreMatchPossession,
    this.lastPreMatchFormation = '',
    this.lastPreMatchPlanModified = false,
    this.lastMatchWatermark = 0,
    this.lastMatchReport,
    Map<String, MatchSummary>? matchSummaries,
    List<SeasonArchive>? seasonHistory,
    List<BoardConfidenceEvent>? boardConfidenceLog,
    Map<String, PairCohesion>? pairCohesion,
    Map<String, int>? tacticUsage,
    List<SavedTacticalPlan>? savedPlans,
    this.nextPlanId = 1,
    List<String>? watchlist,
    List<String>? talkHistory,
    List<TeamTalkRecord>? talkMemory,
    List<ScoutingMission>? scoutingMissions,
    Map<String, double>? europeanCoefficients,
    this.nextScoutingMissionId = 1,
    Map<String, int>? clubReputation,
    Map<String, int>? clubReputationChange,
    Map<String, ClubStrategy>? clubStrategies,
    List<Club>? newClubs,
    ClubEventState? clubEvents,
    this.fanMood = 60,
    Map<String, double>? playerTrust,
    Map<String, int>? squadBonds,
    Map<String, int>? legendScores,
    Map<String, PlayerGoal>? playerGoals,
    this.captainId,
    this.viceCaptainId,
    StoryDirectorState? story,
    List<ChronicleEntry>? chronicle,
    this.eventDensity = 'standard',
    this.scenarioId = 'classic',
    this.challenge,
    this.mode = CareerMode.coach,
    this.playerCareer,
  })  : playerTrust = playerTrust ?? <String, double>{},
        squadBonds = squadBonds ?? <String, int>{},
        legendScores = legendScores ?? <String, int>{},
        playerGoals = playerGoals ?? <String, PlayerGoal>{},
        story = story ?? StoryDirectorState(),
        chronicle = chronicle ?? <ChronicleEntry>[],
        newsFeed = newsFeed ?? <NewsArticle>[],
        newsPreferences = newsPreferences ?? const NewsPreferences(),
        mediaMemory = mediaMemory ?? MediaMemory(),
        pressHistory = pressHistory ?? <PressConferenceRecord>[],
        pressMemory = pressMemory ?? PressMemory(),
        matchLessons = matchLessons ?? <String>[],
        lineup = lineup ?? <String>[],
        playerDuties = Map<String, PlayerDuty>.of(playerDuties ?? const <String, PlayerDuty>{}),
        playerInstructions = {
          for (final entry in (playerInstructions ?? const <String, List<PlayerInstruction>>{}).entries)
            entry.key: List<PlayerInstruction>.of(entry.value),
        },
        jobOffers = jobOffers ?? <JobOffer>[],
        newPlayers = newPlayers ?? <Player>[],
        individualPrograms = individualPrograms ?? <String, String>{},
        bench = bench ?? <String>[],
        plannedSubstitutions = plannedSubstitutions ?? <PlannedSubstitution>[],
        transferListed = transferListed ?? <String>[],
        loanListed = loanListed ?? <String>[],
        incomingOffers = incomingOffers ?? <TransferOffer>[],
        transferOfferAttempts = transferOfferAttempts ?? <TransferOfferAttempt>[],
        transferHistory = transferHistory ?? <TransferRecord>[],
        transferInstallments = transferInstallments ?? <TransferInstallment>[],
        pendingTransferWindowRecaps =
            pendingTransferWindowRecaps ?? <String>[],
        leagueClubs = leagueClubs ?? <String, List<String>>{},
        fixtures = fixtures ?? <Fixture>[],
        playerDevelopment = playerDevelopment ?? <String, PlayerDevelopment>{},
        ledger = ledger ?? <FinanceEntry>[],
        matchSummaries = matchSummaries ?? <String, MatchSummary>{},
        seasonHistory = seasonHistory ?? <SeasonArchive>[],
        boardConfidenceLog = boardConfidenceLog ?? <BoardConfidenceEvent>[],
        pairCohesion = pairCohesion ?? <String, PairCohesion>{},
        tacticUsage = tacticUsage ?? <String, int>{},
        savedPlans = savedPlans ?? <SavedTacticalPlan>[],
        watchlist = watchlist ?? <String>[],
        talkHistory = talkHistory ?? <String>[],
        talkMemory = talkMemory ?? <TeamTalkRecord>[],
        scoutingMissions = scoutingMissions ?? <ScoutingMission>[],
        europeanCoefficients = europeanCoefficients ?? <String, double>{},
        clubReputation = clubReputation ?? <String, int>{},
        clubReputationChange = clubReputationChange ?? <String, int>{},
        clubStrategies = clubStrategies ?? <String, ClubStrategy>{},
        newClubs = newClubs ?? <Club>[],
        clubEvents = clubEvents ?? ClubEventState();

  static const int schemaVersion = 28;
  static const int maxPressHistory = 20;
  static const int maxSeasonHistory = 30;
  static const int maxBoardConfidenceLog = 50;
  static const int maxSavedPlans = 10;
  static const int maxTalkHistory = 120;
  static const int maxTalkMemory = 5;

  /// Режим карьеры: тренер или игрок. Старые сохранения — тренерская карьера.
  CareerMode mode;

  /// Персональное состояние карьеры игрока (только при mode == player).
  PlayerCareerState? playerCareer;

  bool get isPlayerCareer => mode == CareerMode.player;
  String? get careerPlayerId => playerCareer?.playerId;

  /// Индивидуальный сид карьеры: от него зависят исходы матчей, жеребьёвки,
  /// трансферы и развитие игроков. Разные карьеры дают разные результаты.
  final int careerSeed;

  /// Новый случайный сид для только что начатой карьеры.
  static int generateCareerSeed() => Random.secure().nextInt(0x7fffffff);

  String coachName;
  String coachNationality;
  int coachAge;
  String clubId;
  String season;
  DateTime date;
  final Map<String, FixtureResult> results;
  final Map<String, PlayerState> players;
  final Map<String, ClubState> clubs;
  /// Входящие: только важное и требующее внимания тренера.
  final List<InboxMessage> inbox;
  int nextInboxId;

  /// Публичная лента новостей (издания, инсайдеры, клубная пресса).
  final List<NewsArticle> newsFeed;
  int nextNewsId;

  /// Настройки контента газеты (слухи, порог трансферов, сильные клубы).
  /// Синхронизируются с настройками приложения перед генерацией новостей.
  NewsPreferences newsPreferences;

  /// Лента новостей с учётом настроек контента (для экранов и счётчиков).
  List<NewsArticle> visibleNews(GameData data) {
    if (newsPreferences.isDefault) return newsFeed;
    return [
      for (final article in newsFeed)
        if (newsPreferences.allowsArticle(
          article,
          userClubId: clubId,
          reputationOf: (id) => data.clubById(id)?.reputation ?? 0,
        ))
          article,
    ];
  }

  int visibleUnreadNewsCount(GameData data) => visibleNews(data)
      .where((article) => !article.isRead)
      .length;

  /// Сохраняемая память медиамира (антиповторы, кулдауны, давление).
  final MediaMemory mediaMemory;

  /// Последние пресс-конференции тренера (новые в начале).
  final List<PressConferenceRecord> pressHistory;

  /// Память прессы: вопросы, темы, ответы и обещания тренера.
  final PressMemory pressMemory;
  int nextPressId;

  // Тактические настройки и выбранные составы (пустой lineup = автоподбор).
  String formation;
  String mentality;
  int pressing;
  int tempo;
  int width;
  int passingStyle;
  int defensiveLine;
  String attackFocus;
  List<String> lineup;
  List<String> bench;

  /// Запланированные замены на ближайший матч (выполняет помощник).
  List<PlannedSubstitution> plannedSubstitutions;

  /// Переопределения роли игрока (ключ — id игрока). Если игрока нет в map,
  /// действует роль слота по умолчанию.
  final Map<String, PlayerDuty> playerDuties;

  /// Индивидуальные указания игроков (ключ — id игрока).
  final Map<String, List<PlayerInstruction>> playerInstructions;

  /// Снимок текущей тактики карьеры в виде самостоятельного плана.
  TacticalPlan get tacticalPlan => TacticalPlan(
        formation: formation,
        lineup: lineup,
        bench: bench,
        mentality: mentality,
        pressing: pressing,
        tempo: tempo,
        width: width,
        passingStyle: passingStyle,
        defensiveLine: defensiveLine,
        attackFocus: attackFocus,
        playerDuties: playerDuties,
        playerInstructions: playerInstructions,
        plannedSubstitutions: plannedSubstitutions,
      );

  /// Применяет тактический план к карьере (используется конструктором тактики,
  /// предматчевым анализом и кнопкой «Сделать основной» после матча).
  void applyTacticalPlan(TacticalPlan plan) {
    formation = plan.formation;
    mentality = plan.mentality;
    pressing = plan.pressing.clamp(0, 2);
    tempo = plan.tempo.clamp(0, 2);
    width = plan.width.clamp(0, 2);
    passingStyle = plan.passingStyle.clamp(0, 2);
    defensiveLine = plan.defensiveLine.clamp(0, 2);
    attackFocus = attackFocusKeys.contains(plan.attackFocus) ? plan.attackFocus : 'balanced';
    lineup = List<String>.of(plan.lineup);
    bench = List<String>.of(plan.bench);
    plannedSubstitutions = List<PlannedSubstitution>.of(plan.plannedSubstitutions);
    playerDuties
      ..clear()
      ..addAll(plan.playerDuties);
    playerInstructions
      ..clear()
      ..addAll({
        for (final entry in plan.playerInstructions.entries) entry.key: List<PlayerInstruction>.of(entry.value),
      });
  }

  /// Короткие уроки последних матчей (что сработало / что проверить) — для
  /// подсказки на экране подготовки, без влияния на симуляцию.
  final List<String> matchLessons;

  /// Ожидания последнего экрана подготовки для подсказки/сравнения.
  double? lastPreMatchExpectedXg;
  double? lastPreMatchOpponentXg;
  double? lastPreMatchPossession;
  String lastPreMatchFormation;
  bool lastPreMatchPlanModified;
  int lastMatchWatermark;

  /// Последний матч пользователя (отчёт, статистика и разбор) — хранится в сейве,
  /// чтобы разбор был доступен до следующего матча и после перезапуска.
  MatchReport? lastMatchReport;

  /// Сводки всех сыгранных матчей текущего сезона (ключ — id фикстура).
  final Map<String, MatchSummary> matchSummaries;

  /// Архив завершённых сезонов: таблицы, победители, бомбардиры и награды.
  final List<SeasonArchive> seasonHistory;

  /// Журнал изменений доверия совета директоров (последние записи).
  final List<BoardConfidenceEvent> boardConfidenceLog;

  /// Сыгранность пар игроков: ключ `idA|idB` (отсортированные id).
  final Map<String, PairCohesion> pairCohesion;

  /// Сколько матчей команда провела в каждой тактике (подпись → число матчей).
  final Map<String, int> tacticUsage;

  /// Сохранённые пользователем варианты тактики.
  final List<SavedTacticalPlan> savedPlans;
  int nextPlanId;

  SavedTacticalPlan addSavedPlan(String name, TacticalPlan plan) {
    final trimmed = name.trim();
    final item = SavedTacticalPlan(
      id: 'plan:${nextPlanId++}',
      name: trimmed.isEmpty ? 'Вариант ${savedPlans.length + 1}' : trimmed,
      plan: plan,
    );
    savedPlans.add(item);
    if (savedPlans.length > maxSavedPlans) {
      savedPlans.removeRange(0, savedPlans.length - maxSavedPlans);
    }
    return item;
  }

  void removeSavedPlan(String id) {
    savedPlans.removeWhere((item) => item.id == id);
  }

  /// Список наблюдения: игроки, за которыми следит тренер (для рынка и скаутов).
  final List<String> watchlist;

  /// Ключи уже проведённых командных установок (защита от повторного применения).
  final List<String> talkHistory;

  /// Последние проведённые установки (новые в начале): сценарий, тон, эффект.
  final List<TeamTalkRecord> talkMemory;

  /// Запоминает установку, храня последние [maxTalkMemory] записей.
  void recordTeamTalk(TeamTalkRecord record) {
    talkMemory.insert(0, record);
    if (talkMemory.length > maxTalkMemory) {
      talkMemory.removeRange(maxTalkMemory, talkMemory.length);
    }
  }

  /// Скаутинговые миссии и их готовые отчёты.
  final List<ScoutingMission> scoutingMissions;
  int nextScoutingMissionId;

  /// Накопленные еврокубковые очки коэффициента по клубам.
  final Map<String, double> europeanCoefficients;

  /// Динамическая репутация клубов (id → 20..99). Пустая карта в старых
  /// сохранениях заполняется значениями датасета при загрузке.
  final Map<String, int> clubReputation;

  /// Изменение репутации клубов по итогам последнего завершённого сезона
  /// (id → дельта), для отображения в карточке клуба и новостях.
  final Map<String, int> clubReputationChange;

  /// Тренеры и игровые стили клубов (id → стратегия).
  final Map<String, ClubStrategy> clubStrategies;

  /// Клубы нижних дивизионов, появившиеся по ходу карьеры (нет в датасете).
  final List<Club> newClubs;

  /// События клубной жизни: активное событие с выбором, история и кулдауны.
  final ClubEventState clubEvents;

  /// Настроение болельщиков пользовательского клуба (0–100, старт 60).
  int fanMood;

  /// Живые игроки: доверие к тренеру, отклонения связей в раздевалке,
  /// легендарность, личные цели и капитан (только клуб пользователя).
  final Map<String, double> playerTrust;
  final Map<String, int> squadBonds;
  final Map<String, int> legendScores;
  final Map<String, PlayerGoal> playerGoals;
  String? captainId;
  String? viceCaptainId;

  /// Режиссёр историй: арки, цепочки, очередь кат-сцен, лента мира.
  final StoryDirectorState story;

  /// Хроника карьеры (дневник, газета сезона, фильм карьеры).
  final List<ChronicleEntry> chronicle;

  /// Плотность событий: `calm` | `standard` | `dramatic`.
  String eventDensity;

  /// Сценарий мира новой карьеры (`classic`, `crisis`, `golden_generation`…).
  String scenarioId;

  /// Активный челлендж «Сценарий недели» (если карьера создана из челленджа).
  ChallengeState? challenge;

  static const int maxChronicle = 300;

  static String normalizeDensity(String? value) =>
      const {'calm', 'standard', 'dramatic'}.contains(value) ? value! : 'standard';

  /// Добавляет запись в хронику (новые — в конце, старые вытесняются).
  ChronicleEntry addChronicle({
    required String kind,
    required String title,
    required String text,
    int weight = 1,
    String? clubId,
    String? playerId,
    String? opponentClubId,
    String? competitionId,
    String? fixtureId,
    String? arcId,
    DateTime? date,
    String? season,
  }) {
    final entry = ChronicleEntry(
      id: 'chron:${story.nextChronicleId++}',
      date: isoDate(date ?? this.date),
      season: season ?? this.season,
      kind: kind,
      title: title,
      text: text,
      weight: weight.clamp(1, 3),
      clubId: clubId ?? (this.clubId.isEmpty ? null : this.clubId),
      playerId: playerId,
      opponentClubId: opponentClubId,
      competitionId: competitionId,
      fixtureId: fixtureId,
      arcId: arcId,
    );
    chronicle.add(entry);
    if (chronicle.length > maxChronicle) {
      chronicle.removeRange(0, chronicle.length - maxChronicle);
    }
    return entry;
  }

  void adjustFanMood(int delta) {
    fanMood = (fanMood + delta).clamp(0, 100).toInt();
  }

  int getReputation(String clubId) => clubReputation[clubId] ?? 50;

  bool isWatched(String playerId) => watchlist.contains(playerId);

  void toggleWatchlist(String playerId) {
    if (!watchlist.remove(playerId)) {
      watchlist.add(playerId);
      if (watchlist.length > 50) watchlist.removeAt(0);
    }
  }

  /// Запоминает попытку клуба ИИ подписать игрока пользователя (для
  /// антиспама и повышения суммы при повторных предложениях).
  void recordTransferOfferAttempt(TransferOfferAttempt attempt) {
    transferOfferAttempts.add(attempt);
    if (transferOfferAttempts.length > 200) {
      transferOfferAttempts.removeRange(0, transferOfferAttempts.length - 200);
    }
  }

  void recordBoardConfidenceEvent({
    required int delta,
    required int confidenceAfter,
    required String reason,
    DateTime? date,
  }) {
    if (delta == 0) return;
    final entry = BoardConfidenceEvent(
      date: isoDate(date ?? this.date),
      delta: delta,
      confidenceAfter: confidenceAfter,
      reason: reason,
    );
    boardConfidenceLog.add(entry);
    if (boardConfidenceLog.length > maxBoardConfidenceLog) {
      boardConfidenceLog.removeRange(0, boardConfidenceLog.length - maxBoardConfidenceLog);
    }
  }

  void recordMatchLessons(List<String> lessons) {
    for (final lesson in lessons.reversed) {
      final text = lesson.trim();
      if (text.isEmpty) continue;
      matchLessons.remove(text);
      matchLessons.insert(0, text);
    }
    if (matchLessons.length > 5) matchLessons.removeRange(5, matchLessons.length);
  }

  /// Удаляет тактические данные игрока, покинувшего клуб.
  void forgetPlayerTactics(String playerId) {
    playerDuties.remove(playerId);
    playerInstructions.remove(playerId);
    lineup = lineup.where((id) => id != playerId).toList();
    bench = bench.where((id) => id != playerId).toList();
  }

  // Трансферы: списки пользователя, входящие предложения и история сделок.
  final List<String> transferListed;
  final List<String> loanListed;
  final List<TransferOffer> incomingOffers;
  final List<TransferOfferAttempt> transferOfferAttempts;
  final List<TransferRecord> transferHistory;
  final List<TransferInstallment> transferInstallments;
  int nextTransferId;

  /// Закрытые окна, итоги которых ещё не показаны пользователю.
  final List<String> pendingTransferWindowRecaps;

  /// Ключ последнего учтённого закрытого окна (защита от повторного показа).
  String lastTransferWindowRecapKey;

  /// Учитывает переход даты в закрытое трансферное окно: ставит итоги окна
  /// в очередь на показ один раз.
  void syncTransferWindowRecap() {
    final key = TransferCalendar.closedWindowKey(date);
    if (key == null || key == lastTransferWindowRecapKey) return;
    lastTransferWindowRecapKey = key;
    if (!pendingTransferWindowRecaps.contains(key)) {
      pendingTransferWindowRecaps.add(key);
    }
  }

  // Сезоны 2+: составы лиг, сгенерированный календарь и прогресс игроков.
  final Map<String, List<String>> leagueClubs;
  final List<Fixture> fixtures;
  final Map<String, PlayerDevelopment> playerDevelopment;

  // Финансовый леджер пользовательского клуба.
  final List<FinanceEntry> ledger;
  int nextFinanceId;

  // Тренировки: выбранный фокус и интенсивность.
  String trainingFocus;
  int trainingIntensity;

  // Совет директоров: доверие, цель сезона и статус карьеры.
  int boardConfidence;
  String objectiveType;
  String objectiveText;
  int objectiveTarget;

  /// Сколько сезонов подряд главная цель совета не выполнена.
  int boardObjectiveMisses;

  /// Дополнительные цели совета: национальный кубок и еврокубок.
  String cupObjectiveText;
  int cupObjectiveTargetRound;
  String euroObjectiveText;
  String euroObjectiveTargetStage;
  bool careerOver;
  String careerOverReason;

  /// Выпускники академий, появившиеся по ходу карьеры (нет в базовом датасете).
  final List<Player> newPlayers;

  /// Репутация тренера (0–100): влияет на предложения от клубов.
  int coachReputation;

  /// Актуальные предложения возглавить другие клубы.
  final List<JobOffer> jobOffers;

  /// Индивидуальные тренировочные программы игроков: playerId → ключ фокуса.
  final Map<String, String> individualPrograms;

  /// Создаёт новую карьеру игрока на 1 июля 2025 года.
  /// Обёртка над [PlayerCareerEngine.createPlayerCareer].
  static CareerState createPlayer({
    required GameData data,
    required String name,
    required Nationality nationality,
    required int age,
    required String position,
    required int heightCm,
    required int weightKg,
    required String preferredFoot,
    required String archetype,
    required String leagueId,
    int? careerSeed,
    DateTime? startDate,
    int? preferredNumber,
  }) {
    return PlayerCareerEngine.createPlayerCareer(
      data: data,
      name: name,
      nationality: nationality,
      age: age,
      position: position,
      heightCm: heightCm,
      weightKg: weightKg,
      preferredFoot: preferredFoot,
      archetype: archetype,
      leagueId: leagueId,
      careerSeed: careerSeed,
      startDate: startDate,
      preferredNumber: preferredNumber,
    );
  }

  /// Создаёт новую карьеру тренера на 1 июля 2025 года.
  factory CareerState.createCoach({
    required GameData data,
    required String clubId,
    required String coachName,
    required String coachNationality,
    required int coachAge,
    DateTime? startDate,
    int? careerSeed,
  }) {
    return CareerState.create(
      data: data,
      clubId: clubId,
      coachName: coachName,
      coachNationality: coachNationality,
      coachAge: coachAge,
      startDate: startDate,
      careerSeed: careerSeed,
    );
  }

  /// Создаёт новую карьеру на 1 июля 2025 года.
  factory CareerState.create({
    required GameData data,
    required String clubId,
    required String coachName,
    required String coachNationality,
    required int coachAge,
    DateTime? startDate,
    int? careerSeed,
    String scenarioId = ScenarioLibrary.classicId,
  }) {
    final seed = careerSeed ?? generateCareerSeed();
    final club = data.clubById(clubId);
    if (club == null) {
      throw ArgumentError.value(clubId, 'clubId', 'Клуб не найден в датасете');
    }
    final players = <String, PlayerState>{};
    for (final player in data.allPlayers) {
      players[player.id] = PlayerState(
        clubId: player.clubId,
        squadNumber: player.squadNumber,
        morale: player.morale,
        fitness: player.fitness,
        form: player.form,
        injuryWeeks: 0,
        suspensionMatches: 0,
        contractUntil: player.contractUntil,
        weeklyWageEur: player.weeklyWageEur,
        marketValueEur: player.marketValueEur,
        yellowCards: 0,
        goals: 0,
        assists: 0,
        appearances: 0,
        // Молодые игроки из заявок клубов начинают в академии и могут быть
        // переведены в основу через YouthEngine.promote.
        isYouth: player.clubId != null && player.age <= 19,
        seasonStartOverall: player.overall,
        seasonStartPotential: player.potential,
        seasonStartMarketValueEur: player.marketValueEur,
      );
    }
    final clubs = <String, ClubState>{
      for (final c in data.clubs)
        c.id: ClubState(
          transferBudgetEur: c.transferBudgetEur,
          wageBudgetEurPerWeek: c.wageBudgetEurPerWeek,
          balanceEur: c.balanceEur,
        ),
    };
    final start = startDate ?? DateTime(2025, 7, 1);
    final state = CareerState(
      coachName: coachName,
      coachNationality: coachNationality,
      coachAge: coachAge,
      clubId: clubId,
      season: '2025/26',
      date: DateTime(start.year, start.month, start.day),
      results: <String, FixtureResult>{},
      players: players,
      clubs: clubs,
      inbox: <InboxMessage>[],
      nextInboxId: 1,
      newsFeed: <NewsArticle>[],
      nextNewsId: 1,
      formation: formationSlots.containsKey(club.preferredFormation) ? club.preferredFormation : '4-3-3',
      mentality: 'balanced',
      pressing: 1,
      tempo: 1,
      width: 1,
      passingStyle: 1,
      lineup: <String>[],
      bench: <String>[],
      transferListed: <String>[],
      loanListed: <String>[],
      incomingOffers: <TransferOffer>[],
      transferOfferAttempts: <TransferOfferAttempt>[],
      transferHistory: <TransferRecord>[],
      transferInstallments: <TransferInstallment>[],
      nextTransferId: 1,
      leagueClubs: {
        for (final league in data.leagues) league.id: List<String>.of(league.clubIds),
      },
      fixtures: <Fixture>[],
      playerDevelopment: <String, PlayerDevelopment>{},
      ledger: <FinanceEntry>[],
      nextFinanceId: 1,
      careerSeed: seed,
      clubReputation: {
        for (final c in data.clubs) c.id: c.reputation,
      },
      clubStrategies: <String, ClubStrategy>{},
    );
    state.addLedgerEntry(
      category: 'budget',
      description: 'Бюджет клуба на сезон',
      amountEur: clubs[clubId]?.balanceEur ?? club.balanceEur,
    );

    // Спонсоры ИИ-клубов доступны уже с первого сезона.
    SponsorEngine.ensureInitialAIContracts(data, state);
    // Тренеры и игровые стили клубов ИИ.
    ClubStrategyEngine.ensure(data, state);
    // Живые игроки: доверие, связи, капитан и первые личные цели.
    RelationsEngine.ensure(data, state);
    PlayerGoalsEngine.refresh(data, state, state.date, force: true);

    // Цель совета директоров на первый сезон.
    final objective = BoardObjectiveRules.objectiveFor(data, club.leagueId, club.id);
    state.objectiveType = objective.type;
    state.objectiveText = objective.text;
    state.objectiveTarget = objective.target;
    state.addInboxMessage(
      category: 'board',
      title: 'Совет директоров: цель на сезон',
      body: 'Цель сезона 2025/26 — ${objective.text.toLowerCase()}. '
          'Итоговое место должно быть не ниже ${objective.target}-го. '
          'Доверие совета директоров: ${state.boardConfidence}%.',
      requiresAction: true,
      actionType: 'board',
    );
    // Приветствие — первая публикация в ленте новостей, а не во входящих.
    state.addArticle(
      category: 'club',
      headline: 'Добро пожаловать в ${club.name}!',
      body: 'Вы назначены главным тренером ${club.name}. '
          'Сезон 2025/26 начинается 1 июля. Удачи на тренерском мостике!',
    );

    // Национальные кубки: стартовые раунды сезона 2025/26.
    final cupFixtures = generateCupSeasonFixtures(data, state.season, seed: state.careerSeed);
    state.fixtures
      ..clear()
      ..addAll(cupFixtures);
    if (cupFixtures.isNotEmpty) {
      final grouped = <String, List<Fixture>>{};
      for (final fixture in cupFixtures) {
        grouped.putIfAbsent(fixture.leagueId, () => <Fixture>[]).add(fixture);
      }
      data.mergeFixtures(grouped);
    }

    // Еврокубки: стартовый сезон — по репутации клубов, общий этап 36 команд.
    final euroFixtures = EuropeanCupEngine.generateSeasonFixtures(
      data,
      state.season,
      qualifiers: EuropeanCupEngine.qualifiersFromReputation(data),
      existingFixtures: data.fixturesByLeague,
      seed: state.careerSeed,
    );
    final euroFlat = <Fixture>[
      for (final list in euroFixtures.values) ...list,
    ];
    if (euroFlat.isNotEmpty) {
      state.fixtures.addAll(euroFlat);
      data.mergeFixtures(euroFixtures);
    }
    // Дополнительные цели совета рассчитываются после генерации календаря кубков
    // и еврокубков, чтобы знать участников турниров.
    BoardEngine.assignObjective(data, state);
    // Сценарий мира (стартовые условия карьеры) до первых событий.
    ScenarioEngine.apply(data, state, scenarioId);
    // Режиссёр историй: стартовая кат-сцена сезона и первая запись хроники.
    StoryEngine.onCareerStart(data, state, state.date);
    return state;
  }

  /// Стартовые раунды всех национальных кубков для указанного сезона.
  /// [leagueFixtures] — календарь лиг этого сезона (для выбора дат без накладок);
  /// по умолчанию берётся текущий календарь датасета.
  static List<Fixture> generateCupSeasonFixtures(
    GameData data,
    String season, {
    Map<String, List<Fixture>>? leagueFixtures,
    int seed = 0,
  }) {
    final source = leagueFixtures ?? data.fixturesByLeague;
    final leagueClubs = <String, List<String>>{
      for (final league in data.leagues) league.id: List<String>.of(league.clubIds),
    };
    final reputation = <String, int>{
      for (final club in data.clubs) club.id: club.reputation,
    };
    final result = <Fixture>[];
    for (final cup in cupCompetitions) {
      final blocked = <String>{};
      for (final leagueId in cup.leagueIds) {
        for (final fixture in source[leagueId] ?? const <Fixture>[]) {
          if (fixture.season == season) blocked.add(fixture.date);
        }
      }
      result.addAll(CupBracket.initialFixtures(
        cup: cup,
        leagueClubs: leagueClubs,
        reputation: reputation,
        season: season,
        blockedDates: blocked,
        seed: seed,
      ));
    }
    return result;
  }

  FinanceEntry addLedgerEntry({
    required String category,
    required String description,
    required int amountEur,
    DateTime? date,
    String source = '',
  }) {
    final entry = FinanceEntry(
      id: 'finance:${nextFinanceId++}',
      date: isoDate(date ?? this.date),
      category: category,
      description: description,
      amountEur: amountEur,
      source: source,
    );
    ledger.add(entry);
    if (ledger.length > 200) {
      ledger.removeRange(0, ledger.length - 200);
    }
    return entry;
  }

  /// Применяет сохранённые составы лиг, календарь и прогресс игроков
  /// к клонированному датасету карьеры.
  void applyToData(GameData data) {
    // Клубы нижних дивизионов из сохранения регистрируем до применения
    // составов лиг, чтобы повысившиеся клубы сразу находились в датасете.
    for (final club in newClubs) {
      data.registerClub(club);
    }
    // Динамическая репутация клубов: применяем сохранённые значения к клону
    // датасета. Старые сохранения без карты получают стартовые значения.
    if (clubReputation.isEmpty) {
      for (final club in data.clubs) {
        clubReputation[club.id] = club.reputation;
      }
    } else {
      for (final entry in clubReputation.entries) {
        final club = data.clubById(entry.key);
        if (club != null) club.reputation = entry.value.clamp(20, 99);
      }
    }
    for (final entry in leagueClubs.entries) {
      final league = data.leagueById(entry.key);
      if (league == null) continue;
      league.clubIds
        ..clear()
        ..addAll(entry.value);
      for (final clubId in entry.value) {
        final club = data.clubById(clubId);
        if (club != null) club.leagueId = entry.key;
      }
    }
    // Тренерские стили и схемы клубов ИИ из сохранения.
    ClubStrategyEngine.applyToData(data, this);
    // Выпускники академий из сохранения: возвращаем в датасет по их текущему клубу.
    for (final player in newPlayers) {
      final ps = players[player.id];
      if (ps == null) continue; // завершил карьеру
      player.clubId = ps.clubId;
      final clubId = ps.clubId;
      final leagueId = clubId == null ? null : data.clubById(clubId)?.leagueId;
      if (data.playerById(player.id) == null) {
        data.registerPlayer(player, leagueId);
      }
    }
    // В состоянии нет завершивших карьеру и отчисленных игроков — убираем их
    // и из восстановленного датасета, чтобы не плодить «призраков».
    final staleIds = <String>[
      for (final player in data.allPlayers)
        if (!players.containsKey(player.id)) player.id,
    ];
    for (final id in staleIds) {
      data.removePlayer(id);
    }
    // Синхронизируем клубную принадлежность всех игроков датасета с
    // состоянием карьеры: трансферы, аренды и освобождения проходят только
    // через `state.players`, а индексы `GameData` должны видеть тот же клуб.
    for (final player in data.allPlayers) {
      final ps = players[player.id];
      if (ps != null && ps.clubId != player.clubId) {
        data.reassignPlayer(player.id, ps.clubId);
      }
    }
    if (fixtures.isNotEmpty) {
      final grouped = <String, List<Fixture>>{};
      for (final fixture in fixtures) {
        grouped.putIfAbsent(fixture.leagueId, () => <Fixture>[]).add(fixture);
      }
      // В сезоне 1 в fixtures лежат только кубки — лиги из датасета не трогаем;
      // в сезонах 2+ там весь календарь (лиги + кубки) и он заменяется целиком.
      data.mergeFixtures(grouped);
    }
    // Синхронизируем статус и счёт матчей с результатами карьеры (в том числе
    // после загрузки сохранения).
    for (final fixtures in data.fixturesByLeague.values) {
      for (final fixture in fixtures) {
        final result = results[fixture.id];
        if (result == null) continue;
        fixture.status = 'played';
        fixture.homeScore = result.homeScore;
        fixture.awayScore = result.awayScore;
      }
    }
    for (final entry in playerDevelopment.entries) {
      final player = data.playerById(entry.key);
      if (player == null) continue;
      final development = entry.value;
      player.age = development.age;
      player.overall = development.overall;
      player.potential = development.potential;
      player.attributes = Map<String, int>.of(development.attributes);
      player.goalkeeping = Map<String, int>.of(development.goalkeeping);
      if (development.positions != null && development.positions!.isNotEmpty) {
        player.positions = List<String>.of(development.positions!);
      }
      if (development.primaryPosition != null) {
        player.primaryPosition = development.primaryPosition!;
      }
    }
  }

  String get isoDateValue => isoDate(date);

  FixtureResult? resultFor(String fixtureId) => results[fixtureId];

  PlayerState? playerState(String playerId) => players[playerId];

  ClubState? clubState(String clubId) => clubs[clubId];

  /// Добавляет публикацию в ленту новостей. Публичные события (матчи,
  /// трансферы, пресса, турниры) не должны попадать во входящие.
  NewsArticle addArticle({
    required String category,
    required String headline,
    required String body,
    String lead = '',
    String outletId = 'club',
    String authorName = '',
    String storyId = '',
    String tone = 'neutral',
    int importance = 1,
    bool isRumor = false,
    double? confidence,
    List<String> relatedClubIds = const [],
    List<String> relatedPlayerIds = const [],
    List<NewsOpinion> opinions = const [],
    int? transferFeeEur,
    String? competitionId,
    String? fixtureId,
    String threadId = '',
    String? sourceConferenceId,
    String? sourceQuestionId,
    String? sourceAnswerId,
    DateTime? date,
  }) {
    var resolvedThread = threadId;
    if (resolvedThread.isEmpty && relatedPlayerIds.length == 1) {
      final playerId = relatedPlayerIds.first;
      if (category == 'transfer' ||
          storyId.startsWith('story:rumor:') ||
          storyId.startsWith('story:transfer:') ||
          storyId.startsWith('story:debut:')) {
        resolvedThread = 'thread:transfer:$playerId';
      } else if (storyId.startsWith('story:injury:')) {
        resolvedThread = 'thread:injury:$playerId';
      }
    }
    final item = NewsArticle(
      id: 'news:${nextNewsId++}',
      date: isoDate(date ?? this.date),
      category: category,
      outletId: outletId,
      authorName: authorName,
      storyId: storyId,
      headline: headline,
      lead: lead,
      body: body,
      tone: tone,
      importance: importance.clamp(1, 3),
      isRumor: isRumor,
      confidence: confidence,
      relatedClubIds: List<String>.unmodifiable(relatedClubIds),
      relatedPlayerIds: List<String>.unmodifiable(relatedPlayerIds),
      opinions: List<NewsOpinion>.unmodifiable(opinions),
      transferFeeEur: transferFeeEur,
      competitionId: competitionId,
      fixtureId: fixtureId,
      threadId: resolvedThread,
      sourceConferenceId: sourceConferenceId,
      sourceQuestionId: sourceQuestionId,
      sourceAnswerId: sourceAnswerId,
    );
    newsFeed.insert(0, item);
    if (newsFeed.length > 400) {
      newsFeed.removeRange(400, newsFeed.length);
    }
    if (resolvedThread.isNotEmpty) {
      mediaMemory.rememberThreadArticle(
        threadId: resolvedThread,
        articleId: item.id,
        headline: headline,
        date: item.date,
        outletId: outletId,
        category: category,
      );
    }
    return item;
  }

  /// Добавляет важное сообщение во входящие.
  InboxMessage addInboxMessage({
    required String category,
    required String title,
    required String body,
    bool requiresAction = false,
    String? actionType,
    String? targetId,
    List<String> relatedIds = const [],
    DateTime? date,
  }) {
    final item = InboxMessage(
      id: 'inbox:${nextInboxId++}',
      date: isoDate(date ?? this.date),
      category: category,
      title: title,
      body: body,
      requiresAction: requiresAction,
      actionType: actionType,
      targetId: targetId,
      relatedIds: List<String>.unmodifiable(relatedIds),
    );
    inbox.insert(0, item);
    if (inbox.length > 100) {
      inbox.removeRange(100, inbox.length);
    }
    return item;
  }

  int get unreadInboxCount => inbox.where((item) => !item.isRead).length;
  int get unreadNewsCount => newsFeed.where((item) => !item.isRead).length;

  /// Помечает статью прочитанной. Возвращает true, если состояние изменилось.
  bool markArticleRead(String articleId) {
    for (final article in newsFeed) {
      if (article.id == articleId && !article.isRead) {
        article.isRead = true;
        return true;
      }
    }
    return false;
  }

  bool markInboxMessageRead(String messageId) {
    for (final message in inbox) {
      if (message.id == messageId && !message.isRead) {
        message.isRead = true;
        return true;
      }
    }
    return false;
  }

  /// Помечает письмо о предложении [offerId] прочитанным.
  void resolveTransferOfferInbox(String offerId) {
    for (final message in inbox) {
      if (message.actionType == transferOfferInboxAction &&
          message.targetId == offerId &&
          !message.isRead) {
        message.isRead = true;
      }
    }
  }

  /// Закрывает письма о предложениях, которых больше нет в активных.
  void syncTransferOfferInbox() {
    final activeIds = incomingOffers.map((offer) => offer.id).toSet();
    for (final message in inbox) {
      if (message.actionType != transferOfferInboxAction || message.isRead) continue;
      final target = message.targetId;
      if (target == null || !activeIds.contains(target)) {
        message.isRead = true;
      }
    }
  }

  factory CareerState.fromJson(Map<String, dynamic> json) {
    final coach = (json['coach'] as Map?)?.cast<String, dynamic>() ?? const {};
    final results = <String, FixtureResult>{};
    (json['results'] as Map?)?.forEach((key, value) {
      if (value is Map) {
        results[key.toString()] = FixtureResult.fromJson(value.cast<String, dynamic>());
      }
    });
    final players = <String, PlayerState>{};
    (json['players'] as Map?)?.forEach((key, value) {
      if (value is Map) {
        players[key.toString()] = PlayerState.fromJson(value.cast<String, dynamic>());
      }
    });
    final clubs = <String, ClubState>{};
    (json['clubs'] as Map?)?.forEach((key, value) {
      if (value is Map) {
        clubs[key.toString()] = ClubState.fromJson(value.cast<String, dynamic>());
      }
    });
    final feeds = _decodeNewsFeeds(json);
    final loadedSchemaVersion = (json['schemaVersion'] as num?)?.toInt() ?? 0;
    final pressHistory = [
      for (final raw in (json['pressHistory'] as List?) ?? const [])
        if (raw is Map) PressConferenceRecord.fromJson(raw.cast<String, dynamic>()),
    ].take(CareerState.maxPressHistory).toList();
    if (loadedSchemaVersion < 14) {
      // Старые сейвы v13 и раньше не знали об освещении прессы: не публикуем
      // их записи задним числом после обновления.
      for (final record in pressHistory) {
        record.coveredDate ??= record.date;
      }
    }
    var nextPressId = (json['nextPressId'] as num?)?.toInt() ?? 1;
    for (final record in pressHistory) {
      final numeric = int.tryParse(record.id.split(':').last);
      if (numeric != null && numeric >= nextPressId) nextPressId = numeric + 1;
    }
    nextPressId = max(nextPressId, pressHistory.length + 1);
    return CareerState(
      coachName: coach['name'] as String? ?? 'Тренер',
      coachNationality: coach['nationality'] as String? ?? 'Россия',
      coachAge: (coach['age'] as num?)?.toInt() ?? 35,
      clubId: json['clubId'] as String? ?? '',
      season: json['season'] as String? ?? '2025/26',
      date: parseIsoDate(json['date'] as String? ?? '2025-07-01'),
      results: results,
      players: players,
      clubs: clubs,
      inbox: feeds.inbox,
      nextInboxId: feeds.nextInboxId,
      newsFeed: feeds.newsFeed,
      nextNewsId: feeds.nextNewsId,
      newsPreferences: json['newsPreferences'] is Map
          ? NewsPreferences.fromJson(
              (json['newsPreferences'] as Map).cast<String, dynamic>(),
            )
          : const NewsPreferences(),
      mediaMemory: json['mediaMemory'] is Map
          ? MediaMemory.fromJson((json['mediaMemory'] as Map).cast<String, dynamic>())
          : MediaMemory(),
      pressHistory: pressHistory,
      pressMemory: json['pressMemory'] is Map
          ? PressMemory.fromJson((json['pressMemory'] as Map).cast<String, dynamic>())
          : PressMemory(),
      nextPressId: nextPressId,
      formation: formationSlots.containsKey(json['formation']) ? json['formation'] as String : '4-3-3',
      mentality: mentalityKeys.contains(json['mentality']) ? json['mentality'] as String : 'balanced',
      pressing: ((json['pressing'] as num?)?.toInt() ?? 1).clamp(0, 2),
      tempo: ((json['tempo'] as num?)?.toInt() ?? 1).clamp(0, 2),
      width: ((json['width'] as num?)?.toInt() ?? 1).clamp(0, 2),
      passingStyle: ((json['passingStyle'] as num?)?.toInt() ?? 1).clamp(0, 2),
      defensiveLine: ((json['defensiveLine'] as num?)?.toInt() ?? 1).clamp(0, 2),
      attackFocus: attackFocusKeys.contains(json['attackFocus']) ? json['attackFocus'] as String : 'balanced',
      playerDuties: _parsePlayerDuties(json['playerDuties']),
      playerInstructions: _parsePlayerInstructions(json['playerInstructions']),
      lineup: ((json['lineup'] as List?) ?? const []).map((e) => e.toString()).toList(),
      bench: ((json['bench'] as List?) ?? const []).map((e) => e.toString()).toList(),
      plannedSubstitutions: [
        for (final item in (json['plannedSubstitutions'] as List?) ?? const [])
          if (item is Map)
            PlannedSubstitution.fromJson(item.cast<String, dynamic>())
          else if (item is PlannedSubstitution)
            item,
      ],
      transferListed: ((json['transferListed'] as List?) ?? const []).map((e) => e.toString()).toList(),
      loanListed: ((json['loanListed'] as List?) ?? const []).map((e) => e.toString()).toList(),
      incomingOffers: [
        for (final item in (json['incomingOffers'] as List?) ?? const [])
          if (item is Map) TransferOffer.fromJson(item.cast<String, dynamic>()),
      ],
      transferOfferAttempts: [
        for (final item in (json['transferOfferAttempts'] as List?) ?? const [])
          if (item is Map) TransferOfferAttempt.fromJson(item.cast<String, dynamic>()),
      ],
      transferHistory: [
        for (final item in (json['transferHistory'] as List?) ?? const [])
          if (item is Map) TransferRecord.fromJson(item.cast<String, dynamic>()),
      ],
      transferInstallments: [
        for (final item in (json['transferInstallments'] as List?) ?? const [])
          if (item is Map) TransferInstallment.fromJson(item.cast<String, dynamic>()),
      ],
      nextTransferId: (json['nextTransferId'] as num?)?.toInt() ?? 1,
      pendingTransferWindowRecaps: ((json['pendingTransferWindowRecaps'] as List?) ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
      lastTransferWindowRecapKey: json['lastTransferWindowRecapKey'] as String? ?? '',
      leagueClubs: {
        for (final entry in ((json['leagueClubs'] as Map?) ?? const {}).entries)
          entry.key.toString(): ((entry.value as List?) ?? const []).map((e) => e.toString()).toList(),
      },
      fixtures: [
        for (final item in (json['fixtures'] as List?) ?? const [])
          if (item is Map) Fixture.fromJson(item.cast<String, dynamic>()),
      ],
      playerDevelopment: {
        for (final entry in ((json['playerDevelopment'] as Map?) ?? const {}).entries)
          if (entry.value is Map)
            entry.key.toString(): PlayerDevelopment.fromJson((entry.value as Map).cast<String, dynamic>()),
      },
      ledger: [
        for (final item in (json['ledger'] as List?) ?? const [])
          if (item is Map) FinanceEntry.fromJson(item.cast<String, dynamic>()),
      ],
      nextFinanceId: (json['nextFinanceId'] as num?)?.toInt() ?? 1,
      trainingFocus: json['trainingFocus'] is String ? json['trainingFocus'] as String : 'balanced',
      trainingIntensity: ((json['trainingIntensity'] as num?)?.toInt() ?? 1).clamp(0, 2),
      boardConfidence: ((json['boardConfidence'] as num?)?.toInt() ?? 65).clamp(0, 100),
      objectiveType: json['objectiveType'] as String? ?? 'topHalf',
      objectiveText: json['objectiveText'] as String? ?? '',
      objectiveTarget: (json['objectiveTarget'] as num?)?.toInt() ?? 10,
      boardObjectiveMisses: (json['boardObjectiveMisses'] as num?)?.toInt() ?? 0,
      cupObjectiveText: json['cupObjectiveText'] as String? ?? '',
      cupObjectiveTargetRound: (json['cupObjectiveTargetRound'] as num?)?.toInt() ?? 0,
      euroObjectiveText: json['euroObjectiveText'] as String? ?? '',
      euroObjectiveTargetStage: json['euroObjectiveTargetStage'] as String? ?? '',
      careerOver: json['careerOver'] == true,
      careerOverReason: json['careerOverReason'] as String? ?? '',
      careerSeed: (json['careerSeed'] as num?)?.toInt() ?? 0,
      coachReputation: ((json['coachReputation'] as num?)?.toInt() ?? 50).clamp(20, 95),
      jobOffers: [
        for (final item in (json['jobOffers'] as List?) ?? const [])
          if (item is Map) JobOffer.fromJson(item.cast<String, dynamic>()),
      ],
      individualPrograms: {
        for (final entry in ((json['individualPrograms'] as Map?) ?? const {}).entries)
          if (entry.value is String) entry.key.toString(): entry.value as String,
      },
      newPlayers: [
        for (final item in (json['newPlayers'] as List?) ?? const [])
          if (item is Map) Player.fromJson(item.cast<String, dynamic>()),
      ],
      matchLessons: ((json['matchLessons'] as List?) ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
      lastPreMatchExpectedXg: (json['lastPreMatchExpectedXg'] as num?)?.toDouble(),
      lastPreMatchOpponentXg: (json['lastPreMatchOpponentXg'] as num?)?.toDouble(),
      lastPreMatchPossession: (json['lastPreMatchPossession'] as num?)?.toDouble(),
      lastPreMatchFormation: json['lastPreMatchFormation'] as String? ?? '',
      lastPreMatchPlanModified: json['lastPreMatchPlanModified'] == true,
      lastMatchWatermark: (json['lastMatchWatermark'] as num?)?.toInt() ?? 0,
      lastMatchReport: json['lastMatchReport'] is Map
          ? MatchReport.fromJson((json['lastMatchReport'] as Map).cast<String, dynamic>())
          : null,
      matchSummaries: {
        for (final entry in ((json['matchSummaries'] as Map?) ?? const {}).entries)
          if (entry.value is Map)
            entry.key.toString(): MatchSummary.fromJson((entry.value as Map).cast<String, dynamic>()),
      },
      seasonHistory: [
        for (final raw in (json['seasonHistory'] as List?) ?? const [])
          if (raw is Map) SeasonArchive.fromJson(raw.cast<String, dynamic>()),
      ],
      boardConfidenceLog: [
        for (final raw in (json['boardConfidenceLog'] as List?) ?? const [])
          if (raw is Map) BoardConfidenceEvent.fromJson(raw.cast<String, dynamic>()),
      ],
      pairCohesion: {
        for (final entry in ((json['pairCohesion'] as Map?) ?? const {}).entries)
          if (entry.value is Map)
            entry.key.toString(): PairCohesion.fromJson((entry.value as Map).cast<String, dynamic>()),
      },
      tacticUsage: {
        for (final entry in ((json['tacticUsage'] as Map?) ?? const {}).entries)
          if (entry.value is num) entry.key.toString(): (entry.value as num).toInt(),
      },
      savedPlans: [
        for (final raw in (json['savedPlans'] as List?) ?? const [])
          if (raw is Map) SavedTacticalPlan.fromJson(raw.cast<String, dynamic>()),
      ],
      nextPlanId: (json['nextPlanId'] as num?)?.toInt() ?? 1,
      watchlist: ((json['watchlist'] as List?) ?? const []).map((e) => e.toString()).toList(),
      talkHistory: ((json['talkHistory'] as List?) ?? const []).map((e) => e.toString()).toList(),
      talkMemory: [
        for (final raw in (json['talkMemory'] as List?) ?? const [])
          if (raw is Map) TeamTalkRecord.fromJson(raw.cast<String, dynamic>()),
      ].take(CareerState.maxTalkMemory).toList(),
      scoutingMissions: [
        for (final raw in (json['scoutingMissions'] as List?) ?? const [])
          if (raw is Map) ScoutingMission.fromJson(raw.cast<String, dynamic>()),
      ],
      nextScoutingMissionId: (json['nextScoutingMissionId'] as num?)?.toInt() ?? 1,
      europeanCoefficients: {
        for (final entry in ((json['europeanCoefficients'] as Map?) ?? const {}).entries)
          if (entry.value is num) entry.key.toString(): (entry.value as num).toDouble(),
      },
      clubReputation: {
        for (final entry in ((json['clubReputation'] as Map?) ?? const {}).entries)
          if (entry.value is num) entry.key.toString(): (entry.value as num).toInt(),
      },
      clubReputationChange: {
        for (final entry in ((json['clubReputationChange'] as Map?) ?? const {}).entries)
          if (entry.value is num) entry.key.toString(): (entry.value as num).toInt(),
      },
      clubStrategies: {
        for (final entry in ((json['clubStrategies'] as Map?) ?? const {}).entries)
          if (entry.value is Map)
            entry.key.toString(): ClubStrategy.fromJson((entry.value as Map).cast<String, dynamic>()),
      },
      newClubs: [
        for (final item in (json['newClubs'] as List?) ?? const [])
          if (item is Map) Club.fromJson(item.cast<String, dynamic>()),
      ],
      clubEvents: json['clubEvents'] is Map
          ? ClubEventState.fromJson((json['clubEvents'] as Map).cast<String, dynamic>())
          : ClubEventState(),
      fanMood: ((json['fanMood'] as num?)?.toInt() ?? 60).clamp(0, 100),
      playerTrust: {
        for (final entry in ((json['playerTrust'] as Map?) ?? const {}).entries)
          if (entry.value is num) entry.key.toString(): (entry.value as num).toDouble().clamp(0.0, 100.0).toDouble(),
      },
      squadBonds: {
        for (final entry in ((json['squadBonds'] as Map?) ?? const {}).entries)
          if (entry.value is num) entry.key.toString(): (entry.value as num).toInt().clamp(-100, 100),
      },
      legendScores: {
        for (final entry in ((json['legendScores'] as Map?) ?? const {}).entries)
          if (entry.value is num) entry.key.toString(): (entry.value as num).toInt().clamp(0, 1000),
      },
      playerGoals: {
        for (final entry in ((json['playerGoals'] as Map?) ?? const {}).entries)
          if (entry.value is Map)
            entry.key.toString(): PlayerGoal.fromJson((entry.value as Map).cast<String, dynamic>()),
      },
      captainId: json['captainId'] as String?,
      viceCaptainId: json['viceCaptainId'] as String?,
      story: json['story'] is Map
          ? StoryDirectorState.fromJson((json['story'] as Map).cast<String, dynamic>())
          : StoryDirectorState(),
      chronicle: [
        for (final raw in (json['chronicle'] as List?) ?? const [])
          if (raw is Map) ChronicleEntry.fromJson(raw.cast<String, dynamic>()),
      ].take(CareerState.maxChronicle).toList(),
      eventDensity: CareerState.normalizeDensity(json['eventDensity'] as String?),
      scenarioId: json['scenarioId'] as String? ?? ScenarioLibrary.classicId,
      challenge: json['challenge'] is Map
          ? ChallengeState.fromJson((json['challenge'] as Map).cast<String, dynamic>())
          : null,
      mode: json['mode'] == 'player' ? CareerMode.player : CareerMode.coach,
      playerCareer: json['playerCareer'] is Map
          ? PlayerCareerState.fromJson(
              (json['playerCareer'] as Map).cast<String, dynamic>(),
            )
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'mode': mode.name,
        if (playerCareer != null) 'playerCareer': playerCareer!.toJson(),
        'coach': {
          'name': coachName,
          'nationality': coachNationality,
          'age': coachAge,
        },
        'clubId': clubId,
        'season': season,
        'date': isoDate(date),
        'results': {
          for (final entry in results.entries) entry.key: entry.value.toJson(),
        },
        'players': {
          for (final entry in players.entries) entry.key: entry.value.toJson(),
        },
        'clubs': {
          for (final entry in clubs.entries) entry.key: entry.value.toJson(),
        },
        'inbox': inbox.map((item) => item.toJson()).toList(growable: false),
        'nextInboxId': nextInboxId,
        'newsFeed': newsFeed.map((item) => item.toJson()).toList(growable: false),
        'nextNewsId': nextNewsId,
        'newsPreferences': newsPreferences.toJson(),
        'mediaMemory': mediaMemory.toJson(),
        'pressHistory': pressHistory.map((item) => item.toJson()).toList(growable: false),
        'pressMemory': pressMemory.toJson(),
        'nextPressId': nextPressId,
        'formation': formation,
        'mentality': mentality,
        'pressing': pressing,
        'tempo': tempo,
        'width': width,
        'passingStyle': passingStyle,
        'defensiveLine': defensiveLine,
        'attackFocus': attackFocus,
        'playerDuties': {
          for (final entry in playerDuties.entries) entry.key: entry.value.key,
        },
        'playerInstructions': {
          for (final entry in playerInstructions.entries)
            if (entry.value.isNotEmpty) entry.key: entry.value.map((item) => item.toJson()).toList(growable: false),
        },
        'lineup': lineup,
        'bench': bench,
        if (plannedSubstitutions.isNotEmpty)
          'plannedSubstitutions': plannedSubstitutions.map((item) => item.toJson()).toList(growable: false),
        'transferListed': transferListed,
        'loanListed': loanListed,
        'incomingOffers': incomingOffers.map((offer) => offer.toJson()).toList(growable: false),
        if (transferOfferAttempts.isNotEmpty)
          'transferOfferAttempts':
              transferOfferAttempts.map((attempt) => attempt.toJson()).toList(growable: false),
        'transferHistory': transferHistory.map((record) => record.toJson()).toList(growable: false),
        if (transferInstallments.isNotEmpty)
          'transferInstallments':
              transferInstallments.map((item) => item.toJson()).toList(growable: false),
        'nextTransferId': nextTransferId,
        if (pendingTransferWindowRecaps.isNotEmpty)
          'pendingTransferWindowRecaps': pendingTransferWindowRecaps,
        if (lastTransferWindowRecapKey.isNotEmpty)
          'lastTransferWindowRecapKey': lastTransferWindowRecapKey,
        'leagueClubs': {
          for (final entry in leagueClubs.entries) entry.key: entry.value,
        },
        'fixtures': fixtures.map((fixture) => fixture.toJson()).toList(growable: false),
        'playerDevelopment': {
          for (final entry in playerDevelopment.entries) entry.key: entry.value.toJson(),
        },
        'ledger': ledger.map((entry) => entry.toJson()).toList(growable: false),
        'nextFinanceId': nextFinanceId,
        'trainingFocus': trainingFocus,
        'trainingIntensity': trainingIntensity,
        'boardConfidence': boardConfidence,
        'objectiveType': objectiveType,
        'objectiveText': objectiveText,
        'objectiveTarget': objectiveTarget,
        if (boardObjectiveMisses != 0) 'boardObjectiveMisses': boardObjectiveMisses,
        if (cupObjectiveText.isNotEmpty) 'cupObjectiveText': cupObjectiveText,
        if (cupObjectiveTargetRound != 0) 'cupObjectiveTargetRound': cupObjectiveTargetRound,
        if (euroObjectiveText.isNotEmpty) 'euroObjectiveText': euroObjectiveText,
        if (euroObjectiveTargetStage.isNotEmpty) 'euroObjectiveTargetStage': euroObjectiveTargetStage,
        'careerOver': careerOver,
        'careerOverReason': careerOverReason,
        'careerSeed': careerSeed,
        'coachReputation': coachReputation,
        'jobOffers': jobOffers.map((offer) => offer.toJson()).toList(growable: false),
        'individualPrograms': individualPrograms,
        'newPlayers': newPlayers.map((player) => player.toJson()).toList(growable: false),
        'matchLessons': matchLessons,
        if (lastPreMatchExpectedXg != null) 'lastPreMatchExpectedXg': lastPreMatchExpectedXg,
        if (lastPreMatchOpponentXg != null) 'lastPreMatchOpponentXg': lastPreMatchOpponentXg,
        if (lastPreMatchPossession != null) 'lastPreMatchPossession': lastPreMatchPossession,
        if (lastPreMatchFormation.isNotEmpty) 'lastPreMatchFormation': lastPreMatchFormation,
        if (lastPreMatchPlanModified) 'lastPreMatchPlanModified': true,
        if (lastMatchWatermark > 0) 'lastMatchWatermark': lastMatchWatermark,
        if (lastMatchReport != null) 'lastMatchReport': lastMatchReport!.toJson(),
        if (matchSummaries.isNotEmpty)
          'matchSummaries': {
            for (final entry in matchSummaries.entries) entry.key: entry.value.toJson(),
          },
        if (seasonHistory.isNotEmpty)
          'seasonHistory': seasonHistory.map((archive) => archive.toJson()).toList(growable: false),
        if (boardConfidenceLog.isNotEmpty)
          'boardConfidenceLog': boardConfidenceLog.map((event) => event.toJson()).toList(growable: false),
        if (pairCohesion.isNotEmpty)
          'pairCohesion': {
            for (final entry in pairCohesion.entries) entry.key: entry.value.toJson(),
          },
        if (tacticUsage.isNotEmpty) 'tacticUsage': tacticUsage,
        if (savedPlans.isNotEmpty || nextPlanId > 1) ...{
          'savedPlans': savedPlans.map((item) => item.toJson()).toList(growable: false),
          'nextPlanId': nextPlanId,
        },
        if (watchlist.isNotEmpty) 'watchlist': watchlist,
        if (talkHistory.isNotEmpty) 'talkHistory': talkHistory,
        if (talkMemory.isNotEmpty)
          'talkMemory': talkMemory.map((item) => item.toJson()).toList(growable: false),
        if (scoutingMissions.isNotEmpty)
          'scoutingMissions': scoutingMissions.map((m) => m.toJson()).toList(growable: false),
        if (scoutingMissions.isNotEmpty || nextScoutingMissionId != 1)
          'nextScoutingMissionId': nextScoutingMissionId,
        if (europeanCoefficients.isNotEmpty) 'europeanCoefficients': europeanCoefficients,
        if (clubReputation.isNotEmpty) 'clubReputation': clubReputation,
        if (clubReputationChange.isNotEmpty) 'clubReputationChange': clubReputationChange,
        if (clubStrategies.isNotEmpty)
          'clubStrategies': {
            for (final entry in clubStrategies.entries) entry.key: entry.value.toJson(),
          },
        if (newClubs.isNotEmpty)
          'newClubs': newClubs.map((club) => club.toJson()).toList(growable: false),
        if (fanMood != 60) 'fanMood': fanMood,
        if (clubEvents.isNotEmpty) 'clubEvents': clubEvents.toJson(),
        if (playerTrust.isNotEmpty) 'playerTrust': playerTrust,
        if (squadBonds.isNotEmpty) 'squadBonds': squadBonds,
        if (legendScores.isNotEmpty) 'legendScores': legendScores,
        if (playerGoals.isNotEmpty)
          'playerGoals': {for (final entry in playerGoals.entries) entry.key: entry.value.toJson()},
        if (captainId != null) 'captainId': captainId,
        if (viceCaptainId != null) 'viceCaptainId': viceCaptainId,
        if (story.isNotEmpty) 'story': story.toJson(),
        if (chronicle.isNotEmpty) 'chronicle': chronicle.map((entry) => entry.toJson()).toList(growable: false),
        if (eventDensity != 'standard') 'eventDensity': eventDensity,
        if (scenarioId != ScenarioLibrary.classicId) 'scenarioId': scenarioId,
        if (challenge != null) 'challenge': challenge!.toJson(),
      };
}

class _DecodedNewsFeeds {
  const _DecodedNewsFeeds({
    required this.inbox,
    required this.nextInboxId,
    required this.newsFeed,
    required this.nextNewsId,
  });

  final List<InboxMessage> inbox;
  final int nextInboxId;
  final List<NewsArticle> newsFeed;
  final int nextNewsId;
}

const Set<String> _legacyInboxCategories = {'board', 'club', 'squad', 'injury', 'contract'};

/// Читает ленты входящих и новостей. Сейвы v11 и старше хранили один общий
/// список `inbox` со всеми уведомлениями: важное переносится во входящие,
/// остальное (матчи, трансферы, пресса, турниры) — в архив новостей.
_DecodedNewsFeeds _decodeNewsFeeds(Map<String, dynamic> json) {
  final inbox = <InboxMessage>[];
  final newsFeed = <NewsArticle>[];
  var nextInboxId = (json['nextInboxId'] as num?)?.toInt() ?? 1;
  var nextNewsId = (json['nextNewsId'] as num?)?.toInt() ?? 1;
  final hasSplitFeed = json.containsKey('newsFeed');

  if (hasSplitFeed) {
    for (final raw in (json['newsFeed'] as List?) ?? const []) {
      if (raw is Map) newsFeed.add(NewsArticle.fromJson(raw.cast<String, dynamic>()));
    }
    for (final raw in (json['inbox'] as List?) ?? const []) {
      if (raw is Map) inbox.add(InboxMessage.fromJson(raw.cast<String, dynamic>()));
    }
    nextInboxId = max(nextInboxId, inbox.length + 1);
    nextNewsId = max(nextNewsId, newsFeed.length + 1);
    return _DecodedNewsFeeds(
      inbox: inbox,
      nextInboxId: nextInboxId,
      newsFeed: newsFeed,
      nextNewsId: nextNewsId,
    );
  }

  for (final raw in (json['inbox'] as List?) ?? const []) {
    if (raw is! Map) continue;
    final item = raw.cast<String, dynamic>();
    final oldId = item['id'] as String? ?? '';
    final date = item['date'] as String? ?? '2025-07-01';
    final category = item['category'] as String? ?? 'news';
    final title = item['title'] as String? ?? item['headline'] as String? ?? '';
    final body = item['body'] as String? ?? '';
    final isRead = item['isRead'] as bool? ?? false;
    if (_legacyInboxCategories.contains(category)) {
      inbox.add(InboxMessage(
        id: 'inbox:${nextInboxId++}',
        date: date,
        category: category,
        title: title,
        body: body,
        isRead: isRead,
        requiresAction: category != 'club',
      ));
    } else {
      final articleId = oldId.startsWith('news:') && oldId.length > 5 ? oldId : 'news:${nextNewsId++}';
      newsFeed.add(NewsArticle(
        id: articleId,
        date: date,
        category: category,
        outletId: 'archive',
        headline: title,
        body: body,
        isRead: isRead,
      ));
    }
  }
  for (final article in newsFeed) {
    final numeric = int.tryParse(article.id.split(':').last);
    if (numeric != null && numeric >= nextNewsId) nextNewsId = numeric + 1;
  }
  nextInboxId = max(nextInboxId, inbox.length + 1);
  return _DecodedNewsFeeds(
    inbox: inbox,
    nextInboxId: nextInboxId,
    newsFeed: newsFeed,
    nextNewsId: nextNewsId,
  );
}

Map<String, PlayerDuty> _parsePlayerDuties(dynamic raw) {
  final result = <String, PlayerDuty>{};
  if (raw is! Map) return result;
  raw.forEach((key, value) {
    final duty = PlayerDuty.tryParse(value?.toString());
    if (duty != null) result[key.toString()] = duty;
  });
  return result;
}

Map<String, List<PlayerInstruction>> _parsePlayerInstructions(dynamic raw) {
  final result = <String, List<PlayerInstruction>>{};
  if (raw is! Map) return result;
  raw.forEach((key, value) {
    if (value is! List) return;
    final playerId = key.toString();
    final parsed = <PlayerInstruction>[];
    final seen = <String>{};
    for (final item in value) {
      if (parsed.length >= 2) break;
      final instruction = PlayerInstruction.tryFromJson(item);
      if (instruction == null) continue;
      if (instruction.type == IndividualInstruction.manMark && instruction.targetPlayerId == playerId) continue;
      final signature = '${instruction.type.key}|${instruction.targetPlayerId ?? ''}|${instruction.value ?? ''}';
      if (!seen.add(signature)) continue;
      parsed.add(instruction);
    }
    if (parsed.isNotEmpty) result[playerId] = parsed;
  });
  return result;
}
