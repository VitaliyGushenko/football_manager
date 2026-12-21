import '../models/career_state.dart';
import '../models/game_data.dart';
import '../press/press_models.dart';
import 'board_engine.dart';
import 'league_table.dart';
import 'trophy_engine.dart';

/// Оценка обещаний тренера, данных на пресс-конференциях.
///
/// Обещание живёт ограниченный срок (deadline). По его истечении оно получает
/// статус `fulfilled` или `broken`, что влияет на мораль команды, доверие
/// совета директоров, медийное давление и ленту новостей.
class PressPromiseEngine {
  const PressPromiseEngine._();

  static int evaluate(GameData data, CareerState state, DateTime date) {
    if (state.clubId.isEmpty) return 0;
    var resolved = 0;
    for (final promise in state.pressMemory.promises) {
      if (!promise.isExpired(date)) continue;
      final fulfilled = _isFulfilled(data, state, promise.key);
      promise.status = fulfilled ? PressPromise.fulfilled : PressPromise.broken;
      resolved++;
      final label = PressPromises.label(promise.key);
      final players = state.players.values.where((ps) => ps.clubId == state.clubId);
      if (fulfilled) {
        for (final ps in players) {
          ps.addMorale(1.5);
        }
        BoardEngine.adjustConfidence(
          state,
          1,
          reason: 'Обещание выполнено: $label',
          date: date,
        );
        state.mediaMemory.pressure = (state.mediaMemory.pressure - 3).clamp(0, 100);
        state.addArticle(
          category: 'media',
          headline: 'Обещание тренера выполнено: $label',
          body: 'Пресса отмечает, что слова тренера не разошлись с делом. '
              'Команда выполнила обещание «$label», и давление вокруг клуба спало.',
          date: date,
          outletId: 'football_herald',
          tone: 'positive',
          threadId: 'thread:promise:${promise.key}',
          sourceConferenceId:
              promise.conferenceId.isEmpty ? null : promise.conferenceId,
          sourceQuestionId: promise.questionId.isEmpty ? null : promise.questionId,
          sourceAnswerId: promise.answerId.isEmpty ? null : promise.answerId,
          relatedClubIds: [state.clubId],
        );
      } else {
        for (final ps in players) {
          ps.addMorale(-2.0);
        }
        BoardEngine.adjustConfidence(
          state,
          -3,
          reason: 'Обещание не выполнено: $label',
          date: date,
        );
        state.mediaMemory.pressure = (state.mediaMemory.pressure + 8).clamp(0, 100);
        state.addArticle(
          category: 'media',
          headline: 'Пресса напомнила о невыполненном обещании',
          body: 'Обещание тренера «$label» осталось невыполненным. '
              'Журналисты и болельщики требуют объяснений, а совет директоров недоволен.',
          date: date,
          outletId: 'sport_arbiter',
          tone: 'negative',
          importance: 2,
          threadId: 'thread:promise:${promise.key}',
          sourceConferenceId:
              promise.conferenceId.isEmpty ? null : promise.conferenceId,
          sourceQuestionId: promise.questionId.isEmpty ? null : promise.questionId,
          sourceAnswerId: promise.answerId.isEmpty ? null : promise.answerId,
          relatedClubIds: [state.clubId],
        );
        state.addInboxMessage(
          category: 'media',
          title: 'Невыполненное обещание: $label',
          body: 'Пресса и совет директоров обратили внимание, что обещание «$label» не выполнено. '
              'Мораль команды и доверие совета снизились.',
          actionType: 'board',
          date: date,
        );
      }
    }
    return resolved;
  }

  static bool _isFulfilled(GameData data, CareerState state, String key) {
    switch (key) {
      case PressPromises.attackingFootball:
        final recent = _recentMatches(data, state, 5);
        if (recent.isEmpty) return false;
        final goals = recent.fold<int>(0, (sum, item) => sum + item.goalsFor);
        return goals / recent.length >= 1.4;
      case PressPromises.topFinish:
        final club = data.clubById(state.clubId);
        if (club == null) return false;
        final table = LeagueTable.compute(data, state, club.leagueId);
        if (table.isEmpty) return false;
        final position = table.indexWhere((row) => row.clubId == state.clubId) + 1;
        if (position <= 0) return false;
        final target = state.objectiveTarget > 0 ? state.objectiveTarget : 10;
        final allowed = target > 6 ? 6 : (table.length ~/ 2 < target ? table.length ~/ 2 : target);
        return position <= allowed.clamp(1, table.length);
      case PressPromises.trophy:
        return TrophyEngine.currentSeasonHonours(data, state, state.clubId).isNotEmpty;
      case PressPromises.rotationTrust:
        final roster = state.players.entries
            .where((e) => e.value.clubId == state.clubId)
            .toList(growable: false);
        if (roster.isEmpty) return false;
        final used = roster.where((e) => e.value.appearances > 0).length;
        final required = roster.length < 16 ? roster.length : 16;
        return used >= required;
      case PressPromises.youthChance:
        for (final entry in state.players.entries) {
          final ps = entry.value;
          if (ps.clubId != state.clubId) continue;
          if (ps.appearances <= 0 || ps.minutesPlayed < 30) continue;
          final player = data.playerById(entry.key);
          if (player != null && player.age <= 21) return true;
        }
        return false;
      case PressPromises.cleanSheets:
        final recent = _recentMatches(data, state, 5);
        if (recent.isEmpty) return false;
        return recent.where((item) => item.goalsAgainst == 0).length >= 2;
      case PressPromises.neverGiveUp:
        final recent = _recentMatches(data, state, 5);
        if (recent.isEmpty) return false;
        var points = 0;
        var losses = 0;
        for (final item in recent) {
          if (item.goalsFor > item.goalsAgainst) {
            points += 3;
          } else if (item.goalsFor == item.goalsAgainst) {
            points += 1;
          } else {
            losses++;
          }
        }
        return points >= 7 || losses <= 1;
      default:
        // Неизвестный ключ обещания нельзя считать автоматически выполненным.
        return false;
    }
  }

  static List<({int goalsFor, int goalsAgainst})> _recentMatches(
    GameData data,
    CareerState state,
    int limit,
  ) {
    final fixtures = [...data.fixturesOfClub(state.clubId)]..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        if (byDate != 0) return byDate;
        return b.id.compareTo(a.id);
      });
    final result = <({int goalsFor, int goalsAgainst})>[];
    for (final fixture in fixtures) {
      final match = state.results[fixture.id];
      if (match == null) continue;
      final isHome = fixture.homeClubId == state.clubId;
      result.add((
        goalsFor: isHome ? match.homeScore : match.awayScore,
        goalsAgainst: isHome ? match.awayScore : match.homeScore,
      ));
      if (result.length >= limit) break;
    }
    return result;
  }
}
