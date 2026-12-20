import 'dart:math';

import '../models/career_state.dart';
import '../models/cup_competition.dart';
import '../models/european_competition.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import 'board_engine.dart';
import 'penalty_shootout.dart';
import 'trophy_engine.dart';

/// Национальные кубки: результаты, серия пенальти, сетка и новости.
class CupEngine {
  const CupEngine._();

  static CupCompetition? competitionForFixture(Fixture fixture) => cupCompetitionById(fixture.leagueId);

  static CupCompetition? cupForClub(GameData data, String clubId) {
    final club = data.clubById(clubId);
    if (club == null) return null;
    return cupCompetitionForLeague(club.leagueId);
  }

  static String? winnerOf(Fixture fixture, FixtureResult result) {
    if (result.homeScore > result.awayScore) return fixture.homeClubId;
    if (result.awayScore > result.homeScore) return fixture.awayClubId;
    final sh = result.shootoutHome;
    final sa = result.shootoutAway;
    if (sh == null || sa == null || sh == sa) return null;
    return sh > sa ? fixture.homeClubId : fixture.awayClubId;
  }

  /// Записывает результат кубкового матча: при ничьей определяет серию пенальти,
  /// добавляет новости и призовые за победу в финале.
  static FixtureResult recordResult(
    GameData data,
    CareerState state,
    Fixture fixture,
    int homeScore,
    int awayScore, {
    int? shootoutHome,
    int? shootoutAway,
  }) {
    final cup = competitionForFixture(fixture);
    if (cup == null) return FixtureResult(homeScore: homeScore, awayScore: awayScore);

    FixtureResult result;
    final hasLiveShootout =
        shootoutHome != null && shootoutAway != null && shootoutHome != shootoutAway;
    if (homeScore != awayScore) {
      result = FixtureResult(homeScore: homeScore, awayScore: awayScore);
    } else if (hasLiveShootout) {
      // Live-движок уже отыграл дополнительное время и серию пенальти:
      // счёт после ET не меняем и не дорисовываем случайные голы.
      result = FixtureResult(
        homeScore: homeScore,
        awayScore: awayScore,
        shootoutHome: shootoutHome,
        shootoutAway: shootoutAway,
      );
    } else {
      // Фоновый матч: сначала дополнительное время, затем серия пенальти.
      final et = PenaltyShootout.extraTimeGoals(
        data: data,
        state: state,
        homeClubId: fixture.homeClubId,
        awayClubId: fixture.awayClubId,
        seedTag: 'cup|${fixture.id}|${state.season}',
      );
      final etHome = homeScore + et.homeGoals;
      final etAway = awayScore + et.awayGoals;
      if (etHome != etAway) {
        result = FixtureResult(homeScore: etHome, awayScore: etAway);
      } else {
        final (simHome, simAway) = PenaltyShootout.simulate(
          data: data,
          state: state,
          homeClubId: fixture.homeClubId,
          awayClubId: fixture.awayClubId,
          seedTag: 'cup|${fixture.id}|${state.season}',
        );
        result = FixtureResult(
          homeScore: etHome,
          awayScore: etAway,
          shootoutHome: simHome,
          shootoutAway: simAway,
        );
      }
    }
    final winnerId = winnerOf(fixture, result);
    if (winnerId == null) return result;

    final homeName = data.clubById(fixture.homeClubId)?.name ?? fixture.homeClubId;
    final awayName = data.clubById(fixture.awayClubId)?.name ?? fixture.awayClubId;
    final winnerName = data.clubById(winnerId)?.name ?? winnerId;
    final penaltyNote = result.decidedOnPenalties
        ? ' По пенальти: ${result.shootoutHome}:${result.shootoutAway}.'
        : '';
    final scoreLine = '$homeName ${result.homeScore}:${result.awayScore} $awayName.$penaltyNote';
    final userInvolved = fixture.homeClubId == state.clubId || fixture.awayClubId == state.clubId;
    final isFinal = fixture.roundLabel == 'Финал';

    if (isFinal) {
      final userWon = winnerId == state.clubId;
      final body = '$scoreLine Обладатель кубка — $winnerName.'
          '${userWon ? ' Клуб получает призовые €2,50 млн.' : ''}';
      TrophyEngine.addFinalWinNews(
        data: data,
        state: state,
        competitionId: cup.id,
        winnerId: winnerId,
        date: parseIsoDate(fixture.date),
        excludeFixtureId: fixture.id,
      );
      state.addArticle(
        category: 'cup',
        headline: '${cup.name}: обладатель кубка — $winnerName',
        body: body,
        date: parseIsoDate(fixture.date),
      );
      final winnerState = state.clubState(winnerId);
      if (winnerState != null) {
        winnerState.balanceEur += 2500000;
        winnerState.transferBudgetEur += 1000000;
      }
      final loserId = winnerId == fixture.homeClubId
          ? fixture.awayClubId
          : fixture.homeClubId;
      final loserState = state.clubState(loserId);
      if (loserState != null) {
        loserState.balanceEur += 1000000;
      }
      if (userWon) {
        state.addLedgerEntry(
          category: 'prize',
          description: 'Победа в ${cup.shortName}',
          amountEur: 2500000,
          date: parseIsoDate(fixture.date),
        );
        BoardEngine.adjustConfidence(
          state,
          6,
          reason: 'Победа в ${cup.shortName}',
          date: parseIsoDate(fixture.date),
        );
        state.coachReputation = (state.coachReputation + 4).clamp(20, 95);
      } else if (userInvolved) {
        state.addLedgerEntry(
          category: 'prize',
          description: 'Финал ${cup.shortName}',
          amountEur: 1000000,
          date: parseIsoDate(fixture.date),
        );
      }
    } else if (userInvolved) {
      final userName = data.clubById(state.clubId)?.name ?? state.clubId;
      final userWon = winnerId == state.clubId;
      state.addArticle(
        category: 'cup',
        headline: userWon
            ? '${cup.shortName}: $userName проходит дальше'
            : '${cup.shortName}: $userName выбывает',
        body: scoreLine,
        date: parseIsoDate(fixture.date),
      );
    }
    return result;
  }

  /// После сыгранного раунда создаёт следующий раунд кубка (если он нужен).
  static void ensureNextRounds(GameData data, CareerState state) {
    final leagueClubs = <String, List<String>>{
      for (final league in data.leagues) league.id: List<String>.of(league.clubIds),
    };
    final reputation = <String, int>{
      for (final club in data.clubs) club.id: club.reputation,
    };

    for (final cup in cupCompetitions) {
      final seasonFixtures = data
          .fixturesOfLeague(cup.id)
          .where((fixture) => fixture.season == state.season)
          .toList(growable: false);
      if (seasonFixtures.isEmpty) continue;
      final maxRound = seasonFixtures.map((fixture) => fixture.round).reduce(max);
      final current = seasonFixtures.where((fixture) => fixture.round == maxRound).toList()
        ..sort((a, b) => a.id.compareTo(b.id));
      if (current.any((fixture) => !state.results.containsKey(fixture.id))) continue;
      if (current.length <= 1) continue; // финал уже сыгран

      final winners = <String>[];
      for (final fixture in current) {
        final winner = winnerOf(fixture, state.results[fixture.id]!);
        if (winner != null) winners.add(winner);
      }
      final clubs = CupBracket.participatingClubs(
        cup: cup,
        leagueClubs: leagueClubs,
        reputation: reputation,
      );
      final participants = <String>[];
      final wasPreliminary = current.first.roundLabel == 'Предварительный раунд';
      if (wasPreliminary) {
        final played = <String>{};
        for (final fixture in current) {
          played.add(fixture.homeClubId);
          played.add(fixture.awayClubId);
        }
        final byes = clubs.where((id) => !played.contains(id)).toList();
        participants
          ..addAll(winners)
          ..addAll(byes);
      } else {
        participants.addAll(winners);
      }

      final blocked = <String>{};
      for (final leagueId in cup.leagueIds) {
        for (final fixture in data.fixturesOfLeague(leagueId)) {
          if (fixture.season == state.season) blocked.add(fixture.date);
        }
      }
      // Национальный кубок не ставим на дни еврокубковых матчей.
      for (final comp in europeanCompetitions) {
        for (final fixture in data.fixturesOfLeague(comp.id)) {
          if (fixture.season == state.season) blocked.add(fixture.date);
        }
      }
      final next = CupBracket.nextRoundFixtures(
        cup: cup,
        participants: participants,
        round: maxRound + 1,
        clubCount: clubs.length,
        season: state.season,
        reputation: reputation,
        blockedDates: blocked,
        seed: state.careerSeed,
      );
      if (next.isEmpty) continue;
      state.fixtures.addAll(next);
      data.appendFixtures(cup.id, next);
      if (state.clubId.isNotEmpty) {
        for (final fixture in next) {
          if (fixture.homeClubId != state.clubId && fixture.awayClubId != state.clubId) continue;
          final opponentId = fixture.homeClubId == state.clubId ? fixture.awayClubId : fixture.homeClubId;
          final opponentName = data.clubById(opponentId)?.name ?? opponentId;
          final isHome = fixture.homeClubId == state.clubId;
          state.addArticle(
            category: 'cup',
            outletId: 'club',
            headline: '${cup.shortName}: жеребьёвка — ${isHome ? 'дома' : 'в гостях'} с $opponentName',
            lead: 'Соперник по следующему раунду — $opponentName.',
            body: '${cup.name}: в следующем раунде ваша команда сыграет ${isHome ? 'дома' : 'на выезде'} '
                'против $opponentName. Матч запланирован на ${fixture.date} (${fixture.roundLabel}).',
            importance: 1,
            relatedClubIds: [state.clubId, opponentId],
            fixtureId: fixture.id,
            date: state.date,
          );
          break;
        }
      }
    }
  }
}
