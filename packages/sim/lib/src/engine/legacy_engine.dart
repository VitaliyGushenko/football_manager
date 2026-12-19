import 'dart:math';

import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/season_archive.dart';
import 'league_table.dart';
import 'trophy_engine.dart';

/// Запись трофея в истории тренера.
class CoachTrophyRecord {
  const CoachTrophyRecord({
    required this.competitionId,
    required this.competitionName,
    required this.season,
    required this.clubName,
  });

  final String competitionId;
  final String competitionName;
  final String season;
  final String clubName;
}

/// Достижение/цель тренера в профиле карьеры.
class CoachAchievement {
  const CoachAchievement({
    required this.id,
    required this.title,
    required this.description,
    required this.unlocked,
    this.progress = '',
  });

  final String id;
  final String title;
  final String description;
  final bool unlocked;
  final String progress;
}

/// Сводка карьеры тренера для экрана «Профиль тренера» и зала славы.
class CoachLegacy {
  const CoachLegacy({
    required this.coachName,
    required this.coachNationality,
    required this.coachAge,
    required this.currentClubName,
    required this.clubsManaged,
    required this.completedSeasons,
    required this.currentSeason,
    required this.matches,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.titles,
    required this.leagueTitles,
    required this.cupTitles,
    required this.euroTitles,
    required this.bestFinish,
    required this.reputation,
    required this.boardConfidence,
    required this.hallOfFame,
    required this.legacyScore,
    required this.trophies,
    required this.achievements,
  });

  final String coachName;
  final String coachNationality;
  final int coachAge;
  final String currentClubName;
  final List<String> clubsManaged;
  final int completedSeasons;
  final String currentSeason;
  final int matches;
  final int wins;
  final int draws;
  final int losses;
  final int titles;
  final int leagueTitles;
  final int cupTitles;
  final int euroTitles;
  final int? bestFinish;
  final int reputation;
  final int boardConfidence;
  final bool hallOfFame;
  final int legacyScore;
  final List<CoachTrophyRecord> trophies;
  final List<CoachAchievement> achievements;

  int get seasonsManaged => completedSeasons + 1;

  double get winRate => matches == 0 ? 0 : wins / matches;
}

/// Расчёт наследия тренера: матчи, титулы, клубы, рекорды и достижения.
class CoachLegacyEngine {
  const CoachLegacyEngine._();

  static CoachLegacy build(GameData data, CareerState state) {
    final club = data.clubById(state.clubId);
    final clubs = <String, String>{};
    var matches = 0;
    var wins = 0;
    var draws = 0;
    var losses = 0;
    int? bestFinish;
    var leagueTitles = 0;
    var cupTitles = 0;
    var euroTitles = 0;
    final trophies = <CoachTrophyRecord>[];

    for (final archive in state.seasonHistory) {
      final userClubId = archive.userClubId;
      if (userClubId != null && userClubId.isNotEmpty) {
        clubs[userClubId] = archive.userClubName.isNotEmpty
            ? archive.userClubName
            : (data.clubById(userClubId)?.name ?? userClubId);
      }
      if (archive.userFinalPosition != null) {
        final pos = archive.userFinalPosition!;
        if (bestFinish == null || pos < bestFinish) bestFinish = pos;
      }
      final leagueId = archive.userLeagueId;
      if (leagueId != null && userClubId != null) {
        final standings = archive.competition(leagueId)?.standings ?? const <ArchivedStanding>[];
        for (final row in standings) {
          if (row.clubId != userClubId) continue;
          matches += row.played;
          wins += row.won;
          draws += row.drawn;
          losses += row.lost;
          break;
        }
      }
      for (final comp in archive.competitions.values) {
        if (comp.winnerClubId == null || comp.winnerClubId != userClubId) continue;
        final record = CoachTrophyRecord(
          competitionId: comp.competitionId,
          competitionName: comp.name.isNotEmpty
              ? comp.name
              : TrophyEngine.competitionName(data, comp.competitionId),
          season: archive.season,
          clubName: clubs[userClubId] ?? userClubId ?? '',
        );
        trophies.add(record);
        switch (comp.kind) {
          case 'league':
            leagueTitles++;
          case 'cup':
            cupTitles++;
          case 'euro':
            euroTitles++;
        }
      }
    }

    if (club != null && state.clubId.isNotEmpty) {
      clubs[state.clubId] = club.name;
      final table = LeagueTable.compute(data, state, club.leagueId);
      final index = table.indexWhere((row) => row.clubId == state.clubId);
      if (index >= 0) {
        final row = table[index];
        matches += row.played;
        wins += row.won;
        draws += row.drawn;
        losses += row.lost;
        if (row.played > 0) {
          final pos = index + 1;
          if (bestFinish == null || pos < bestFinish) bestFinish = pos;
        }
      }
      final current = TrophyEngine.currentSeasonWinners(data, state);
      for (final comp in TrophyEngine.catalog(data)) {
        if (current[comp.id] != state.clubId) continue;
        final record = CoachTrophyRecord(
          competitionId: comp.id,
          competitionName: comp.name,
          season: state.season,
          clubName: club.name,
        );
        trophies.add(record);
        switch (comp.kind) {
          case 'league':
            leagueTitles++;
          case 'cup':
            cupTitles++;
          case 'euro':
            euroTitles++;
        }
      }
    }

    final titles = trophies.length;
    final reputation = state.coachReputation;
    final completedSeasons = state.seasonHistory.length;
    final legacyScore = (titles * 12 +
            (bestFinish != null ? max(0, 21 - bestFinish) * 2 : 0) +
            min(60, wins) +
            completedSeasons * 4 +
            max(0, reputation - 40))
        .clamp(0, 999)
        .toInt();
    final hallOfFame = (completedSeasons >= 5 && titles >= 3 && reputation >= 65) ||
        (titles >= 8 && reputation >= 75);

    final achievements = <CoachAchievement>[
      CoachAchievement(
        id: 'first_match',
        title: 'Первый матч',
        description: 'Провести первый официальный матч в карьере.',
        unlocked: matches >= 1,
        progress: '$matches/1',
      ),
      CoachAchievement(
        id: 'first_win',
        title: 'Первая победа',
        description: 'Одержать первую победу.',
        unlocked: wins >= 1,
        progress: '$wins/1',
      ),
      CoachAchievement(
        id: 'ten_wins',
        title: 'Десять побед',
        description: 'Одержать 10 побед в карьере.',
        unlocked: wins >= 10,
        progress: '$wins/10',
      ),
      CoachAchievement(
        id: 'fifty_matches',
        title: 'Полсотни матчей',
        description: 'Провести 50 официальных матчей.',
        unlocked: matches >= 50,
        progress: '$matches/50',
      ),
      CoachAchievement(
        id: 'first_trophy',
        title: 'Первый трофей',
        description: 'Выиграть первый титул.',
        unlocked: titles >= 1,
        progress: '$titles/1',
      ),
      CoachAchievement(
        id: 'league_champion',
        title: 'Чемпион',
        description: 'Выиграть чемпионат страны.',
        unlocked: leagueTitles >= 1,
        progress: '$leagueTitles/1',
      ),
      CoachAchievement(
        id: 'cup_winner',
        title: 'Обладатель кубка',
        description: 'Выиграть национальный кубок.',
        unlocked: cupTitles >= 1,
        progress: '$cupTitles/1',
      ),
      CoachAchievement(
        id: 'european_winner',
        title: 'Покоритель Европы',
        description: 'Выиграть еврокубок.',
        unlocked: euroTitles >= 1,
        progress: '$euroTitles/1',
      ),
      CoachAchievement(
        id: 'top4',
        title: 'Топ-4',
        description: 'Финишировать в четвёрке сильнейших.',
        unlocked: bestFinish != null && bestFinish <= 4,
        progress: bestFinish == null ? '—' : '$bestFinish-е место',
      ),
      CoachAchievement(
        id: 'five_trophies',
        title: 'Коллекция трофеев',
        description: 'Выиграть 5 титулов за карьеру.',
        unlocked: titles >= 5,
        progress: '$titles/5',
      ),
    ];

    return CoachLegacy(
      coachName: state.coachName,
      coachNationality: state.coachNationality,
      coachAge: state.coachAge,
      currentClubName: club?.name ?? '',
      clubsManaged: List.unmodifiable(clubs.values),
      completedSeasons: completedSeasons,
      currentSeason: state.season,
      matches: matches,
      wins: wins,
      draws: draws,
      losses: losses,
      titles: titles,
      leagueTitles: leagueTitles,
      cupTitles: cupTitles,
      euroTitles: euroTitles,
      bestFinish: bestFinish,
      reputation: reputation,
      boardConfidence: state.boardConfidence,
      hallOfFame: hallOfFame,
      legacyScore: legacyScore,
      trophies: List.unmodifiable(trophies),
      achievements: List.unmodifiable(achievements),
    );
  }
}

/// Матч-рекорд клуба (крупная победа/поражение).
class ClubRecordMatch {
  const ClubRecordMatch({
    required this.scoreline,
    required this.opponentName,
    required this.competitionName,
    required this.date,
    required this.margin,
  });

  final String scoreline;
  final String opponentName;
  final String competitionName;
  final String date;
  final int margin;
}

/// Исторические рекорды клуба для трофейной комнаты и новостей.
class ClubRecords {
  const ClubRecords({
    required this.clubId,
    required this.titles,
    required this.bestFinish,
    required this.bestFinishSeason,
    required this.biggestWin,
    required this.biggestDefeat,
    required this.topScorerName,
    required this.topScorerGoals,
    required this.topScorerSeason,
  });

  final String clubId;
  final int titles;
  final int? bestFinish;
  final String? bestFinishSeason;
  final ClubRecordMatch? biggestWin;
  final ClubRecordMatch? biggestDefeat;
  final String? topScorerName;
  final int topScorerGoals;
  final String? topScorerSeason;
}

class ClubRecordsEngine {
  const ClubRecordsEngine._();

  static ClubRecords build(GameData data, CareerState state, String clubId) {
    if (clubId.isEmpty) {
      return const ClubRecords(
        clubId: '',
        titles: 0,
        bestFinish: null,
        bestFinishSeason: null,
        biggestWin: null,
        biggestDefeat: null,
        topScorerName: null,
        topScorerGoals: 0,
        topScorerSeason: null,
      );
    }
    int? bestFinish;
    String? bestFinishSeason;
    final club = data.clubById(clubId);
    for (final archive in state.seasonHistory) {
      final leagueId = club?.leagueId;
      if (leagueId == null) break;
      final standings = archive.competition(leagueId)?.standings ?? const <ArchivedStanding>[];
      for (final row in standings) {
        if (row.clubId != clubId) continue;
        if (bestFinish == null || row.position < bestFinish) {
          bestFinish = row.position;
          bestFinishSeason = archive.season;
        }
        break;
      }
    }
    if (club != null) {
      final table = LeagueTable.compute(data, state, club.leagueId);
      final index = table.indexWhere((row) => row.clubId == clubId);
      if (index >= 0 && table[index].played > 0) {
        final pos = index + 1;
        if (bestFinish == null || pos < bestFinish) {
          bestFinish = pos;
          bestFinishSeason = state.season;
        }
      }
    }

    ClubRecordMatch? biggestWin;
    ClubRecordMatch? biggestDefeat;
    for (final summary in state.matchSummaries.values) {
      final isHome = summary.homeClubId == clubId;
      final isAway = summary.awayClubId == clubId;
      if (!isHome && !isAway) continue;
      final scored = isHome ? summary.homeScore : summary.awayScore;
      final conceded = isHome ? summary.awayScore : summary.homeScore;
      if (scored == conceded) continue;
      final opponentId = isHome ? summary.awayClubId : summary.homeClubId;
      final record = ClubRecordMatch(
        scoreline: '$scored:$conceded',
        opponentName: data.clubById(opponentId)?.name ?? opponentId,
        competitionName: TrophyEngine.competitionName(data, summary.competitionId),
        date: summary.date,
        margin: (scored - conceded).abs(),
      );
      if (scored > conceded) {
        if (biggestWin == null || record.margin > biggestWin.margin) biggestWin = record;
      } else {
        if (biggestDefeat == null || record.margin > biggestDefeat.margin) biggestDefeat = record;
      }
    }

    String? topScorerName;
    var topScorerGoals = 0;
    String? topScorerSeason;
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      if (entry.value.goals > topScorerGoals) {
        topScorerGoals = entry.value.goals;
        topScorerName = data.playerById(entry.key)?.shortName ?? entry.key;
        topScorerSeason = state.season;
      }
    }
    for (final archive in state.seasonHistory) {
      for (final comp in archive.competitions.values) {
        for (final row in comp.topScorers) {
          if (row.clubId != clubId) continue;
          if (row.goals > topScorerGoals) {
            topScorerGoals = row.goals;
            topScorerName = row.playerName;
            topScorerSeason = archive.season;
          }
        }
      }
    }

    return ClubRecords(
      clubId: clubId,
      titles: TrophyEngine.clubTotalHonours(data, state, clubId),
      bestFinish: bestFinish,
      bestFinishSeason: bestFinishSeason,
      biggestWin: biggestWin,
      biggestDefeat: biggestDefeat,
      topScorerName: topScorerName,
      topScorerGoals: topScorerGoals,
      topScorerSeason: topScorerSeason,
    );
  }
}
