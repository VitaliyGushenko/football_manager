import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/player.dart';
import '../models/statistics.dart';

/// Запись в списке лидеров/статистики игроков.
class PlayerStatEntry {
  const PlayerStatEntry({
    required this.playerId,
    required this.name,
    this.clubId,
    this.appearances = 0,
    this.starts = 0,
    this.minutes = 0,
    this.goals = 0,
    this.assists = 0,
    this.yellowCards = 0,
    this.redCards = 0,
    this.averageRating = 0,
  });

  final String playerId;
  final String name;
  final String? clubId;
  final int appearances;
  final int starts;
  final int minutes;
  final int goals;
  final int assists;
  final int yellowCards;
  final int redCards;
  final double averageRating;
}

/// Запись журнала матчей игрока (из сохранённых сводок матчей).
class PlayerMatchLogEntry {
  const PlayerMatchLogEntry({
    required this.fixtureId,
    required this.date,
    required this.competitionId,
    required this.homeClubId,
    required this.awayClubId,
    required this.homeScore,
    required this.awayScore,
    this.goals = 0,
    this.assists = 0,
    this.yellowCards = 0,
    this.redCards = 0,
    this.shootoutHome,
    this.shootoutAway,
  });

  final String fixtureId;
  final String date;
  final String competitionId;
  final String homeClubId;
  final String awayClubId;
  final int homeScore;
  final int awayScore;
  final int goals;
  final int assists;
  final int yellowCards;
  final int redCards;
  final int? shootoutHome;
  final int? shootoutAway;

  bool get decidedOnPenalties => shootoutHome != null && shootoutAway != null;
}

/// Сводные показатели клуба за сезон (или за соревнование).
class ClubSeasonStats {
  const ClubSeasonStats({
    required this.clubId,
    required this.players,
    required this.appearances,
    required this.goals,
    required this.assists,
    required this.yellowCards,
    required this.redCards,
    required this.averageRating,
  });

  final String clubId;
  final int players;
  final int appearances;
  final int goals;
  final int assists;
  final int yellowCards;
  final int redCards;
  final double averageRating;
}

/// Запросы статистики: бомбардиры и ассистенты по соревнованиям, статистика
/// игроков клуба, журнал матчей игрока и сводные показатели команды.
class StatisticsEngine {
  const StatisticsEngine._();

  static CompStatLine? statLine(CareerState state, String playerId, String competitionId) {
    return state.players[playerId]?.competitionStats[competitionId];
  }

  static List<PlayerStatEntry> topScorers(
    GameData data,
    CareerState state, {
    String? competitionId,
    int limit = 20,
  }) {
    final entries = _collect(data, state, competitionId);
    entries.removeWhere((entry) => entry.goals <= 0);
    entries.sort((a, b) {
      final byGoals = b.goals.compareTo(a.goals);
      if (byGoals != 0) return byGoals;
      final byAssists = b.assists.compareTo(a.assists);
      if (byAssists != 0) return byAssists;
      final byMinutes = a.minutes.compareTo(b.minutes);
      if (byMinutes != 0) return byMinutes;
      final byName = a.name.compareTo(b.name);
      if (byName != 0) return byName;
      return a.playerId.compareTo(b.playerId);
    });
    return List.unmodifiable(entries.take(limit));
  }

  static List<PlayerStatEntry> topAssists(
    GameData data,
    CareerState state, {
    String? competitionId,
    int limit = 20,
  }) {
    final entries = _collect(data, state, competitionId);
    entries.removeWhere((entry) => entry.assists <= 0);
    entries.sort((a, b) {
      final byAssists = b.assists.compareTo(a.assists);
      if (byAssists != 0) return byAssists;
      final byGoals = b.goals.compareTo(a.goals);
      if (byGoals != 0) return byGoals;
      final byMinutes = a.minutes.compareTo(b.minutes);
      if (byMinutes != 0) return byMinutes;
      final byName = a.name.compareTo(b.name);
      if (byName != 0) return byName;
      return a.playerId.compareTo(b.playerId);
    });
    return List.unmodifiable(entries.take(limit));
  }

  static List<PlayerStatEntry> clubPlayerStats(
    GameData data,
    CareerState state,
    String clubId, {
    String? competitionId,
  }) {
    final entries = <PlayerStatEntry>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != clubId) continue;
      final player = data.playerById(entry.key);
      final line = competitionId == null ? null : ps.competitionStats[competitionId];
      if (competitionId != null && line == null) continue;
      entries.add(_entryFromPlayer(player, entry.key, ps, line));
    }
    entries.sort((a, b) {
      final byRating = b.averageRating.compareTo(a.averageRating);
      if (byRating != 0) return byRating;
      final byApps = b.appearances.compareTo(a.appearances);
      if (byApps != 0) return byApps;
      final byGoals = b.goals.compareTo(a.goals);
      if (byGoals != 0) return byGoals;
      final byName = a.name.compareTo(b.name);
      if (byName != 0) return byName;
      return a.playerId.compareTo(b.playerId);
    });
    return List.unmodifiable(entries);
  }

  static ClubSeasonStats clubSeasonStats(
    GameData data,
    CareerState state,
    String clubId, {
    String? competitionId,
  }) {
    var players = 0;
    var appearances = 0;
    var goals = 0;
    var assists = 0;
    var yellowCards = 0;
    var redCards = 0;
    var ratingSum = 0.0;
    var ratingCount = 0;
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != clubId) continue;
      final line = competitionId == null ? null : ps.competitionStats[competitionId];
      if (competitionId != null && line == null) continue;
      final apps = line?.appearances ?? ps.appearances;
      if (apps <= 0) continue;
      players++;
      appearances += apps;
      goals += line?.goals ?? ps.goals;
      assists += line?.assists ?? ps.assists;
      yellowCards += line?.yellowCards ?? ps.yellowCards;
      redCards += line?.redCards ?? ps.redCards;
      final rSum = line?.ratingSum ?? ps.ratingSum;
      final rCount = line?.ratingCount ?? ps.ratingCount;
      if (rCount > 0) {
        ratingSum += rSum;
        ratingCount += rCount;
      }
    }
    return ClubSeasonStats(
      clubId: clubId,
      players: players,
      appearances: appearances,
      goals: goals,
      assists: assists,
      yellowCards: yellowCards,
      redCards: redCards,
      averageRating: ratingCount > 0 ? ratingSum / ratingCount : 0,
    );
  }

  static List<PlayerMatchLogEntry> playerMatchLog(
    GameData data,
    CareerState state,
    String playerId, {
    String? competitionId,
    int limit = 50,
  }) {
    final result = <PlayerMatchLogEntry>[];
    for (final summary in state.matchSummaries.values) {
      if (competitionId != null && summary.competitionId != competitionId) continue;
      var goals = 0;
      var assists = 0;
      var yellow = 0;
      var red = 0;
      var involved = summary.homeLineup.contains(playerId) || summary.awayLineup.contains(playerId);
      for (final goal in summary.goals) {
        if (goal.playerId == playerId) {
          goals++;
          involved = true;
        }
        if (goal.assistPlayerId == playerId) {
          assists++;
          involved = true;
        }
      }
      for (final card in summary.cards) {
        if (card.playerId != playerId) continue;
        if (card.red) {
          red++;
        } else {
          yellow++;
        }
        involved = true;
      }
      if (!involved) continue;
      result.add(PlayerMatchLogEntry(
        fixtureId: summary.fixtureId,
        date: summary.date,
        competitionId: summary.competitionId,
        homeClubId: summary.homeClubId,
        awayClubId: summary.awayClubId,
        homeScore: summary.homeScore,
        awayScore: summary.awayScore,
        goals: goals,
        assists: assists,
        yellowCards: yellow,
        redCards: red,
        shootoutHome: summary.shootoutHome,
        shootoutAway: summary.shootoutAway,
      ));
    }
    result.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      if (byDate != 0) return byDate;
      return a.fixtureId.compareTo(b.fixtureId);
    });
    return List.unmodifiable(result.take(limit));
  }

  static List<PlayerStatEntry> _collect(GameData data, CareerState state, String? competitionId) {
    final entries = <PlayerStatEntry>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      final player = data.playerById(entry.key);
      if (competitionId != null) {
        final line = ps.competitionStats[competitionId];
        if (line == null) continue;
        if (line.appearances == 0 && line.goals == 0 && line.assists == 0) continue;
        entries.add(_entryFromLine(player, entry.key, ps.clubId, line));
      } else {
        if (ps.appearances == 0 && ps.goals == 0 && ps.assists == 0) continue;
        entries.add(_entryFromPlayer(player, entry.key, ps, null));
      }
    }
    return entries;
  }

  static PlayerStatEntry _entryFromPlayer(Player? player, String playerId, PlayerState ps, CompStatLine? line) {
    if (line != null) return _entryFromLine(player, playerId, ps.clubId, line);
    return PlayerStatEntry(
      playerId: playerId,
      name: player?.shortName ?? playerId,
      clubId: ps.clubId,
      appearances: ps.appearances,
      starts: ps.starts,
      minutes: ps.minutesPlayed,
      goals: ps.goals,
      assists: ps.assists,
      yellowCards: ps.yellowCards,
      redCards: ps.redCards,
      averageRating: ps.averageRating,
    );
  }

  static PlayerStatEntry _entryFromLine(Player? player, String playerId, String? clubId, CompStatLine line) {
    return PlayerStatEntry(
      playerId: playerId,
      name: player?.shortName ?? playerId,
      clubId: clubId,
      appearances: line.appearances,
      starts: line.starts,
      minutes: line.minutes,
      goals: line.goals,
      assists: line.assists,
      yellowCards: line.yellowCards,
      redCards: line.redCards,
      averageRating: line.averageRating,
    );
  }
}
