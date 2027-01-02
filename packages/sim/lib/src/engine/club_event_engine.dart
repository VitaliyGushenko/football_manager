import 'dart:math';

import '../match/match_engine.dart' show MatchReport;
import '../contract/player_talks.dart' show formatEuroShort;
import '../models/career_state.dart';
import '../models/club_event.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player_traits.dart';
import '../press/press_models.dart';
import '../story/story_engine.dart';
import 'board_engine.dart';
import 'club_strategy_engine.dart';
import 'league_table.dart';
import 'youth_engine.dart';

/// Итог выбора в клубном событии: реакция, последствия и применённые эффекты.
class ClubEventOutcome {
  const ClubEventOutcome({
    required this.applied,
    required this.eventId,
    required this.templateId,
    required this.choiceId,
    required this.message,
    this.effects = const [],
  });

  final bool applied;
  final String eventId;
  final String templateId;
  final String choiceId;
  final String message;
  final List<String> effects;
}

class _EventResult {
  const _EventResult({
    required this.fixtureId,
    required this.date,
    required this.opponentId,
    required this.isHome,
    required this.outcome,
    required this.userGoals,
    required this.opponentGoals,
  });

  final String fixtureId;
  final String date;
  final String opponentId;
  final bool isHome;
  final String outcome;
  final int userGoals;
  final int opponentGoals;

  int get margin => userGoals - opponentGoals;
}

/// Контекст генерации клубных событий для клуба пользователя.
class _EventContext {
  _EventContext({
    required this.data,
    required this.state,
    required this.date,
  }) {
    _build();
  }

  final GameData data;
  final CareerState state;
  final DateTime date;

  final Map<String, bool> flags = {};
  final Map<String, String> slots = {};

  String? nextOpponentId;
  String? nextFixtureId;
  String? academyProspectId;
  String? starRestPlayerId;
  String? starTransferPlayerId;
  String? milestonePlayerId;
  String milestoneText = '';
  String? returnedPlayerId;
  int returnedWeeks = 0;
  String weekness = 'концентрация в концовке матча';

  int lossStreak = 0;
  int winlessStreak = 0;
  int unbeatenStreak = 0;
  int winStreak = 0;
  List<_EventResult> recent = const [];

  bool matches(String condition) => flags[condition] ?? condition == 'always';

  List<Fixture> _allFixturesOf(String clubId) {
    final byId = <String, Fixture>{};
    for (final item in data.fixturesOfClub(clubId)) {
      byId[item.id] = item;
    }
    for (final item in state.fixtures) {
      if (item.homeClubId == clubId || item.awayClubId == clubId) {
        byId[item.id] = item;
      }
    }
    return byId.values.toList(growable: false);
  }

  void _build() {
    flags['always'] = true;
    final clubId = state.clubId;
    final club = data.clubById(clubId);
    slots['club'] = club?.name ?? 'клуб';
    slots['fanMood'] = '${state.fanMood}/100';
    slots['boardConfidence'] = '${state.boardConfidence}%';
    slots['boardMood'] = state.boardConfidence >= 70
        ? 'поддерживает курс тренера'
        : (state.boardConfidence <= 40
            ? 'выражает обеспокоенность результатами'
            : 'оценивает ситуацию спокойно');
    final clubState = state.clubState(clubId);

    // Последние результаты пользователя.
    final results = <_EventResult>[];
    for (final item in _allFixturesOf(clubId)) {
      final result = state.results[item.id];
      if (result == null) continue;
      final isHome = item.homeClubId == clubId;
      final userGoals = isHome ? result.homeScore : result.awayScore;
      final opponentGoals = isHome ? result.awayScore : result.homeScore;
      final soUser = isHome ? result.shootoutHome : result.shootoutAway;
      final soOpp = isHome ? result.shootoutAway : result.shootoutHome;
      final hasShootout = soUser != null && soOpp != null;
      String outcome;
      if (userGoals > opponentGoals) {
        outcome = 'W';
      } else if (userGoals < opponentGoals) {
        outcome = 'L';
      } else if (hasShootout && soUser != soOpp) {
        outcome = soUser > soOpp ? 'W' : 'L';
      } else {
        outcome = 'D';
      }
      results.add(_EventResult(
        fixtureId: item.id,
        date: item.date,
        opponentId: isHome ? item.awayClubId : item.homeClubId,
        isHome: isHome,
        outcome: outcome,
        userGoals: userGoals,
        opponentGoals: opponentGoals,
      ));
    }
    results.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      if (byDate != 0) return byDate;
      return b.fixtureId.compareTo(a.fixtureId);
    });
    recent = results;
    for (final item in recent) {
      if (item.outcome == 'W') {
        winStreak++;
      } else {
        break;
      }
    }
    for (final item in recent) {
      if (item.outcome == 'L') {
        lossStreak++;
      } else {
        break;
      }
    }
    for (final item in recent) {
      if (item.outcome != 'L') {
        unbeatenStreak++;
      } else {
        break;
      }
    }
    for (final item in recent) {
      if (item.outcome != 'W') {
        winlessStreak++;
      } else {
        break;
      }
    }
    final streakParts = <String>[];
    if (winlessStreak >= 2) {
      streakParts.add('$winlessStreak матчей без побед');
    } else if (winStreak >= 2) {
      streakParts.add('$winStreak побед подряд');
    } else if (recent.isNotEmpty) {
      final last = recent.first;
      streakParts.add(last.outcome == 'W'
          ? 'победа ${last.userGoals}:${last.opponentGoals}'
          : (last.outcome == 'D'
              ? 'ничья ${last.userGoals}:${last.opponentGoals}'
              : 'поражение ${last.userGoals}:${last.opponentGoals}'));
    } else {
      streakParts.add('старт сезона');
    }
    final streakText = streakParts.join(', ');
    slots['streakText'] = streakText;

    // Последний матч: домашнее поражение аутсайдеру.
    var homeLossToOutsider = false;
    if (recent.isNotEmpty) {
      final last = recent.first;
      if (last.outcome == 'L' && last.isHome) {
        final ownRep = state.clubReputation[clubId] ?? club?.reputation ?? 60;
        final oppRep = state.clubReputation[last.opponentId] ??
            data.clubById(last.opponentId)?.reputation ??
            60;
        if (ownRep - oppRep >= 6) homeLossToOutsider = true;
      }
    }

    // Следующий матч и дерби.
    final fixtures = _allFixturesOf(clubId)
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        return a.id.compareTo(b.id);
      });
    Fixture? next;
    for (final item in fixtures) {
      if (state.results.containsKey(item.id)) continue;
      if (item.date.compareTo(isoDate(date)) < 0) continue;
      next = item;
      break;
    }
    var derbyWeek = false;
    if (next != null) {
      nextFixtureId = next.id;
      final opponentId =
          next.homeClubId == clubId ? next.awayClubId : next.homeClubId;
      nextOpponentId = opponentId;
      final opponent = data.clubById(opponentId);
      slots['opponent'] = opponent?.name ?? 'соперник';
      if (opponent != null) {
        derbyWeek = (club?.rivalClubIds.contains(opponent.id) ?? false) ||
            opponent.rivalClubIds.contains(clubId);
      }
    }

    // Кадровые факты.
    final squad = <PlayerState>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != clubId) continue;
      if (!ps.isYouth) squad.add(ps);
    }
    final keyPlayer = squad.isEmpty
        ? null
        : (squad.toList()
              ..sort((a, b) {
                final pa = data.playerById(state.players.entries
                    .firstWhere((e) => identical(e.value, a))
                    .key);
                final pb = data.playerById(state.players.entries
                    .firstWhere((e) => identical(e.value, b))
                    .key);
                return (pb?.overall ?? 0).compareTo(pa?.overall ?? 0);
              }))
            .first;
    String? keyPlayerId;
    if (keyPlayer != null) {
      keyPlayerId = state.players.entries
          .firstWhere((e) => identical(e.value, keyPlayer))
          .key;
    }

    // Лидер раздевалки для события с разговором.
    String? leaderId;
    var leaderOverall = -1;
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != clubId || ps.isYouth) continue;
      final player = data.playerById(entry.key);
      if (player == null) continue;
      if (!PlayerTraits.has(player, PlayerTrait.leader)) continue;
      if (player.overall > leaderOverall) {
        leaderOverall = player.overall;
        leaderId = entry.key;
      }
    }
    slots['leader'] = _playerName(leaderId, keyPlayerId, 'капитан команды');

    // Молодой талант академии 17–19 лет.
    var bestProspectScore = -999.0;
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != clubId || !ps.isYouth) continue;
      final player = data.playerById(entry.key);
      if (player == null || player.age < 17 || player.age > 19) continue;
      if (ps.appearances > 2) continue;
      final potentialGap = player.potential - player.overall;
      if (potentialGap < 4 && player.potential < 72) continue;
      final score = player.potential + potentialGap * 1.5;
      if (score > bestProspectScore) {
        bestProspectScore = score;
        academyProspectId = entry.key;
      }
    }
    slots['player'] = _playerName(academyProspectId, keyPlayerId, 'молодой игрок');
    final prospect = academyProspectId == null ? null : data.playerById(academyProspectId!);
    slots['age'] = '${prospect?.age ?? 18}';
    slots['potential'] = '${prospect?.potential ?? 70}';

    // Уставший ключевой игрок: 3 старта за 7 дней (или 3 старта в сезоне) и свежесть < 60.
    final ref = DateTime(date.year, date.month, date.day);
    final weekStart = ref.subtract(const Duration(days: 6));
    var matchesInWeek = 0;
    for (final item in recent) {
      final parsed = DateTime.tryParse(item.date);
      if (parsed == null) continue;
      final day = DateTime(parsed.year, parsed.month, parsed.day);
      if (!day.isBefore(weekStart) && !day.isAfter(ref)) matchesInWeek++;
    }
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != clubId || ps.isYouth || !ps.isAvailable) continue;
      if (ps.fitness >= 60) continue;
      if (matchesInWeek < 3 && ps.starts < 3) continue;
      final player = data.playerById(entry.key);
      if (player == null) continue;
      if (starRestPlayerId == null || player.overall >=
          (data.playerById(starRestPlayerId!)?.overall ?? 0)) {
        starRestPlayerId = entry.key;
      }
    }
    final starRest = starRestPlayerId == null ? null : state.players[starRestPlayerId];
    if (starRest != null) {
      final player = data.playerById(starRestPlayerId!);
      slots['restPlayer'] = player?.shortName ?? 'игрок';
      slots['fitness'] = '${starRest.fitness.round()}';
    }

    // Звезда и трансферный факт.
    final userPlayerIds = {
      for (final entry in state.players.entries)
        if (entry.value.clubId == clubId) entry.key,
    };
    final cutoff = ref.subtract(const Duration(days: 21));
    final rumorPlayers = <String>{};
    for (final article in state.newsFeed) {
      if (!article.isRumor) continue;
      final parsed = DateTime.tryParse(article.date);
      if (parsed != null && parsed.isBefore(cutoff)) continue;
      for (final id in article.relatedPlayerIds) {
        if (userPlayerIds.contains(id)) rumorPlayers.add(id);
      }
    }
    final offerPlayers = <String>{
      for (final offer in state.incomingOffers) offer.playerId,
      for (final attempt in state.transferOfferAttempts)
        if (attempt.date.isNotEmpty &&
            (DateTime.tryParse(attempt.date)?.isBefore(cutoff) ?? false) == false)
          attempt.playerId,
    };
    final sortedSquad = squad.toList()
      ..sort((a, b) {
        final ida = state.players.entries.firstWhere((e) => identical(e.value, a)).key;
        final idb = state.players.entries.firstWhere((e) => identical(e.value, b)).key;
        return (data.playerById(idb)?.overall ?? 0)
            .compareTo(data.playerById(ida)?.overall ?? 0);
      });
    for (var i = 0; i < sortedSquad.length && i < 6; i++) {
      final ps = sortedSquad[i];
      final id = state.players.entries.firstWhere((e) => identical(e.value, ps)).key;
      final player = data.playerById(id);
      if (player == null) continue;
      final until = DateTime.tryParse(ps.contractUntil);
      final expiring = until != null && until.difference(ref).inDays <= 180;
      final wanted = offerPlayers.contains(id) || rumorPlayers.contains(id);
      if (wanted || expiring) {
        starTransferPlayerId = id;
        break;
      }
    }
    if (starTransferPlayerId == null && keyPlayerId != null) {
      final ps = state.players[keyPlayerId];
      final until = ps == null ? null : DateTime.tryParse(ps.contractUntil);
      if (ps != null &&
          until != null &&
          until.difference(ref).inDays <= 180) {
        starTransferPlayerId = keyPlayerId;
      }
    }
    slots['transferPlayer'] = _playerName(starTransferPlayerId, keyPlayerId, 'ключевой игрок');

    // Юбилей игрока.
    final sortedIds = userPlayerIds.toList()..sort();
    for (final id in sortedIds) {
      final ps = state.players[id];
      if (ps == null || ps.isYouth || !ps.isAvailable) continue;
      final nextApps = ps.appearances + 1;
      if (nextApps == 50) {
        milestonePlayerId = id;
        milestoneText = '50 матчей за клуб';
        break;
      }
      if (nextApps == 100) {
        milestonePlayerId = id;
        milestoneText = '100 матчей за клуб';
        break;
      }
      final nextGoals = ps.goals + 1;
      if (nextGoals == 10 || nextGoals == 20 || nextGoals == 50) {
        milestonePlayerId = id;
        milestoneText = '$nextGoals ${nextGoals % 10 == 1 && nextGoals % 100 != 11 ? 'гол' : (nextGoals % 10 >= 2 && nextGoals % 10 <= 4 && (nextGoals % 100 < 12 || nextGoals % 100 > 14) ? 'гола' : 'голов')} за клуб';
        break;
      }
    }
    slots['milestonePlayer'] = _playerName(milestonePlayerId, null, 'игрок команды');
    slots['milestone'] = milestoneText.isEmpty ? 'круглую дату' : milestoneText;

    // Вернувшийся после травмы.
    DateTime? latestReturn;
    for (final id in userPlayerIds) {
      final ps = state.players[id];
      if (ps == null || !ps.isAvailable) continue;
      final raw = ps.injuryReturnDate;
      if (raw == null || raw.isEmpty) continue;
      final parsed = DateTime.tryParse(raw);
      if (parsed == null) continue;
      final diff = ref.difference(DateTime(parsed.year, parsed.month, parsed.day)).inDays;
      if (diff < 0 || diff > 14) continue;
      if (latestReturn == null || parsed.isAfter(latestReturn)) {
        latestReturn = parsed;
        returnedPlayerId = id;
        returnedWeeks = ps.injuryTotalWeeks >= 2 ? ps.injuryTotalWeeks : 2;
      }
    }
    slots['returnedPlayer'] = _playerName(returnedPlayerId, null, 'игрок команды');
    slots['weeks'] = '$returnedWeeks';

    // Слабая зона для "утечки" анализа.
    final weaknessOptions = [
      'игра в обороне при стандартах',
      'концентрация в концовке матча',
      'переходы из обороны в атаку',
      'игра под прессингом соперника',
    ];
    if (recent.isNotEmpty) {
      final last = recent.first;
      if (last.opponentGoals >= 3) {
        weekness = weaknessOptions[0];
      } else if (last.opponentGoals >= 1) {
        weekness = weaknessOptions[1];
      } else {
        weekness = weaknessOptions[2];
      }
    } else {
      weekness = weaknessOptions[3];
    }
    slots['weakness'] = weekness;

    // Спонсор и молодой игрок для сборной.
    slots['sponsor'] = (clubState?.sponsorName ?? '').isNotEmpty
        ? clubState!.sponsorName
        : 'клубный партнёр';
    String? callupPlayerId;
    for (final id in sortedIds) {
      final ps = state.players[id];
      if (ps == null || ps.isYouth || ps.isAvailable == false) continue;
      final player = data.playerById(id);
      if (player == null) continue;
      if (player.age <= 24 && player.overall >= 70 && ps.appearances >= 2) {
        callupPlayerId = id;
        break;
      }
    }
    slots['callupPlayer'] = _playerName(callupPlayerId, keyPlayerId, 'молодой игрок');

    // Два неудачных матча подряд (поражение/ничья без побед).
    var twoBad = false;
    if (recent.length >= 2) {
      final a = recent[0].outcome;
      final b = recent[1].outcome;
      twoBad = a != 'W' && b != 'W' && (a == 'L' || b == 'L' || lossStreak >= 2);
      if (lossStreak >= 2) twoBad = true;
    }

    flags['dressing_room_meeting'] = lossStreak >= 2 || winlessStreak >= 4;
    flags['fan_protest'] =
        winlessStreak >= 4 || homeLossToOutsider || state.fanMood <= 35;
    flags['academy_graduate_impresses'] = academyProspectId != null;
    flags['star_requests_rest'] = starRestPlayerId != null;
    flags['derby_week'] = derbyWeek;
    flags['board_statement'] =
        state.boardConfidence >= 75 || state.boardConfidence <= 40 || twoBad;
    flags['star_transfer_rumor'] = starTransferPlayerId != null;
    flags['milestone_player'] = milestonePlayerId != null;
    var analysisWeakness = false;
    if (recent.isNotEmpty && recent.first.outcome == 'L' && recent.first.margin <= -2) {
      analysisWeakness = true;
    }
    final lastReport = state.lastMatchReport;
    if (!analysisWeakness && lastReport != null && recent.isNotEmpty && recent.first.outcome == 'L') {
      final isHome = lastReport.homeClubId == state.clubId;
      final userXg = isHome ? lastReport.stats.homeXg : lastReport.stats.awayXg;
      final oppXg = isHome ? lastReport.stats.awayXg : lastReport.stats.homeXg;
      final userOnTarget = isHome
          ? lastReport.stats.homeShotsOnTarget
          : lastReport.stats.awayShotsOnTarget;
      if (oppXg - userXg >= 0.8 || userOnTarget <= 2) analysisWeakness = true;
    }
    flags['tactical_leak'] = lossStreak >= 2 || analysisWeakness;
    flags['injury_return'] = returnedPlayerId != null;
    flags['sponsor_community_day'] =
        (clubState?.sponsorName.isNotEmpty ?? false) &&
        clubState!.matchesPlayed >= 5 &&
        state.fanMood >= 35;
    flags['international_callup'] = callupPlayerId != null;
    if (callupPlayerId != null) slots['callupPlayer'] = _playerName(callupPlayerId, null, 'молодой игрок');

    // Сохраняем id целевых игроков в слотах-ключах для инстанса.
    _targetIds['academy'] = academyProspectId;
    _targetIds['starRest'] = starRestPlayerId;
    _targetIds['starTransfer'] = starTransferPlayerId;
    _targetIds['milestone'] = milestonePlayerId;
    _targetIds['returned'] = returnedPlayerId;
    _targetIds['callup'] = callupPlayerId;
  }

  final Map<String, String?> _targetIds = {};

  String? targetFor(String templateId) {
    switch (templateId) {
      case 'academy_graduate_impresses':
        return _targetIds['academy'];
      case 'star_requests_rest':
        return _targetIds['starRest'];
      case 'star_transfer_rumor':
        return _targetIds['starTransfer'];
      case 'milestone_player':
        return _targetIds['milestone'];
      case 'injury_return':
        return _targetIds['returned'];
      case 'international_callup':
        return _targetIds['callup'];
      default:
        return null;
    }
  }

  String _playerName(String? first, String? fallbackId, String fallback) {
    for (final id in [first, fallbackId]) {
      if (id == null) continue;
      final player = data.playerById(id);
      if (player != null) {
        final short = player.shortName.trim();
        if (short.isNotEmpty) return short;
        if (player.name.isNotEmpty) return player.name;
      }
    }
    return fallback;
  }
}

/// События клубной жизни: лёгкий интерактивный слой поверх существующих
/// эффектов (мораль, форма, свежесть, совет, пресса, болельщики).
class ClubEventEngine {
  const ClubEventEngine._();

  static const int _minChoiceGapDays = 7;
  static const int _activeExpiryDays = 5;
  static const int _maxChoiceEventsPerMonth = 1;
  static const int _firstChoiceGraceDays = 10;
  static const int _maxNewsEventsPerDay = 2;

  static const List<ClubEventTemplate> templates = [
    ClubEventTemplate(
      id: 'dressing_room_meeting',
      category: 'squad',
      requires: 'dressing_room_meeting',
      cooldownDays: 14,
      weight: 1.5,
      delivery: ClubEventDelivery.inboxChoice,
      title: 'Разговор в раздевалке',
      body: 'После серии неудач ({streakText}) капитан и лидеры во главе с {leader} просят разговора с тренером. Как поступите?',
      choices: [
        ClubEventChoice(
          id: 'support',
          label: 'Поддержать команду',
          description: 'Спокойно поговорить и снять напряжение.',
          reaction: 'Игроки почувствовали поддержку тренера и стали увереннее.',
        ),
        ClubEventChoice(
          id: 'demand',
          label: 'Потребовать большего',
          description: 'Жёстко указать на ошибки и потребовать реакции.',
          reaction: 'Команда услышала жёсткие требования: форма выросла, но настроение просело.',
        ),
        ClubEventChoice(
          id: 'self',
          label: 'Дать игрокам собраться самим',
          description: 'Лидеры проведут разговор без тренера.',
          reaction: 'Игроки взяли ответственность на себя и сплотились.',
        ),
      ],
    ),
    ClubEventTemplate(
      id: 'fan_protest',
      category: 'club',
      requires: 'fan_protest',
      cooldownDays: 21,
      weight: 1.4,
      delivery: ClubEventDelivery.inboxChoice,
      title: 'Недовольство болельщиков',
      body: 'Болельщики недовольны результатами (настроение трибун: {fanMood}). Они требуют реакции клуба.',
      choices: [
        ClubEventChoice(
          id: 'meet_fans',
          label: 'Встретиться с болельщиками',
          description: 'Обсудить ситуацию с представителями трибун.',
          reaction: 'Болельщики оценили открытый диалог с тренером.',
        ),
        ClubEventChoice(
          id: 'open_training',
          label: 'Провести открытую тренировку',
          description: 'Показать команду болельщикам и прессе.',
          reaction: 'Открытая тренировка вернула часть доверия трибун.',
        ),
        ClubEventChoice(
          id: 'harsh_response',
          label: 'Ответить резко через прессу',
          description: 'Публично раскритиковать давление трибун.',
          reaction: 'Резкий ответ добавил шума вокруг клуба и оттолкнул часть болельщиков.',
        ),
      ],
    ),
    ClubEventTemplate(
      id: 'academy_graduate_impresses',
      category: 'squad',
      requires: 'academy_graduate_impresses',
      cooldownDays: 21,
      weight: 1.2,
      delivery: ClubEventDelivery.inboxChoice,
      title: 'Прогресс молодого игрока',
      body: '{player} ({age} лет, потенциал {potential}) впечатляет в академии, но почти не играл за основу. Какое решение примете?',
      choices: [
        ClubEventChoice(
          id: 'promote',
          label: 'Перевести в основу',
          description: 'Дать молодому игроку шанс в первой команде.',
          reaction: '{player} переведён в основной состав и воодушевлён доверием.',
        ),
        ClubEventChoice(
          id: 'keep',
          label: 'Оставить в академии',
          description: 'Пусть наберётся опыта и окрепнет физически.',
          reaction: '{player} спокойно воспринял решение и продолжит работу в академии.',
        ),
        ClubEventChoice(
          id: 'individual',
          label: 'Индивидуальная работа',
          description: 'Персональная программа развития под тренерским штабом.',
          reaction: '{player} начал индивидуальную программу и заметно прибавил на тренировках.',
        ),
      ],
    ),
    ClubEventTemplate(
      id: 'star_requests_rest',
      category: 'squad',
      requires: 'star_requests_rest',
      cooldownDays: 14,
      weight: 1.2,
      delivery: ClubEventDelivery.inboxChoice,
      title: '{restPlayer} просит отдых',
      body: 'Ключевой игрок {restPlayer} провёл три матча за неделю и просит дополнительный отдых (свежесть {fitness}%).',
      choices: [
        ClubEventChoice(
          id: 'rest',
          label: 'Дать дополнительный отдых',
          description: 'Освободить от части нагрузок и вернуть свежесть.',
          reaction: '{restPlayer} получил дополнительный отдых и восстановился.',
        ),
        ClubEventChoice(
          id: 'individual',
          label: 'Индивидуальная работа',
          description: 'Персональная восстановительная программа.',
          reaction: '{restPlayer} начал индивидуальную восстановительную программу.',
        ),
        ClubEventChoice(
          id: 'group',
          label: 'Общая группа',
          description: 'Снизить нагрузки всей команде на неделю.',
          reaction: 'Тренерский штаб снизил общую нагрузку — свежесть состава выросла.',
        ),
      ],
    ),
    ClubEventTemplate(
      id: 'derby_week',
      category: 'club',
      requires: 'derby_week',
      cooldownDays: 21,
      weight: 1.5,
      delivery: ClubEventDelivery.inboxChoice,
      title: 'Неделя дерби',
      body: 'Впереди дерби с {opponent}. Болельщики готовят инициативы перед матчем, пресса подогревает интерес.',
      choices: [
        ClubEventChoice(
          id: 'support_fans',
          label: 'Поддержать инициативу болельщиков',
          description: 'Выйти к трибунам и зарядить клуб перед дерби.',
          reaction: 'Болельщики и команда объединились перед дерби.',
        ),
        ClubEventChoice(
          id: 'closed_prep',
          label: 'Закрытая подготовка',
          description: 'Сосредоточиться на плане и снизить внешний шум.',
          reaction: 'Команда спокойно готовится к дерби в закрытом режиме.',
        ),
        ClubEventChoice(
          id: 'heat_up',
          label: 'Публично подогреть интерес',
          description: 'Сделать матч ещё более громким в прессе.',
          reaction: 'Слова тренера добавили дерби напряжения и внимания прессы.',
        ),
      ],
    ),
    ClubEventTemplate(
      id: 'board_statement',
      category: 'board',
      requires: 'board_statement',
      cooldownDays: 21,
      weight: 1.3,
      delivery: ClubEventDelivery.inboxChoice,
      newsPreview: true,
      title: 'Заявление совета директоров',
      body: 'Совет директоров {boardMood}. Доверие к тренеру — {boardConfidence}. Как ответите?',
      choices: [
        ClubEventChoice(
          id: 'thank_board',
          label: 'Публично поблагодарить совет',
          description: 'Подчеркнуть общий курс клуба.',
          reaction: 'Совет директоров отметил лояльность тренера.',
        ),
        ClubEventChoice(
          id: 'ask_meeting',
          label: 'Попросить встречу с советом',
          description: 'Обсудить планы и ожидания лично.',
          reaction: 'Тренер договорился о личной встрече с советом директоров.',
        ),
        ClubEventChoice(
          id: 'respond_press',
          label: 'Ответить в прессе',
          description: 'Публично пообещать болельщикам борьбу до конца.',
          reaction: 'Тренер публично пообещал бороться до финального свистка.',
        ),
      ],
    ),
    ClubEventTemplate(
      id: 'star_transfer_rumor',
      category: 'transfer',
      requires: 'star_transfer_rumor',
      cooldownDays: 14,
      weight: 1.3,
      delivery: ClubEventDelivery.inboxChoice,
      title: 'Трансферный слух: {transferPlayer}',
      body: 'Пресса сообщает об интересе к {transferPlayer}. Его контракт и будущее обсуждают в клубе. Не продажа, но слух уже влияет на атмосферу. Что скажете?',
      choices: [
        ClubEventChoice(
          id: 'rule_out',
          label: 'Публично исключить продажу',
          description: 'Заявить, что игрок не продаётся.',
          reaction: 'Болельщики и игрок услышали твёрдую позицию клуба.',
        ),
        ClubEventChoice(
          id: 'talk_player',
          label: 'Обсудить ситуацию с игроком',
          description: 'Поговорить с футболистом и успокоить его.',
          reaction: 'Игрок оценил личный разговор с тренером.',
        ),
        ClubEventChoice(
          id: 'silent',
          label: 'Промолчать',
          description: 'Не давать прессе новых поводов.',
          reaction: 'Слухи вокруг игрока продолжили расти.',
        ),
      ],
    ),
    ClubEventTemplate(
      id: 'milestone_player',
      category: 'club',
      requires: 'milestone_player',
      cooldownDays: 21,
      weight: 1.1,
      delivery: ClubEventDelivery.inboxChoice,
      newsPreview: true,
      title: 'Юбилей: {milestonePlayer}',
      body: '{milestonePlayer} подходит к отметке «{milestone}». Клуб и болельщики ждут события. Как отметите?',
      choices: [
        ClubEventChoice(
          id: 'public_celebrate',
          label: 'Публично поздравить',
          description: 'Отметить достижение игрока в прессе и перед болельщиками.',
          reaction: '{milestonePlayer} был польщён публичным поздравлением.',
        ),
        ClubEventChoice(
          id: 'dressing_room',
          label: 'Отметить в раздевалке',
          description: 'Поздравить игрока внутри команды.',
          reaction: 'Раздевалка тепло поздравила {milestonePlayer}.',
        ),
        ClubEventChoice(
          id: 'motivate',
          label: 'Использовать как мотивацию',
          description: 'Напомнить команде о примере юбиляра.',
          reaction: 'Команда зарядилась примером {milestonePlayer}.',
        ),
      ],
    ),
    ClubEventTemplate(
      id: 'tactical_leak',
      category: 'media',
      requires: 'tactical_leak',
      cooldownDays: 14,
      weight: 1.0,
      delivery: ClubEventDelivery.news,
      outletId: 'tactical_board',
      title: 'Пресса указывает на слабое место {club}',
      body: 'После серии неудач ({streakText}) разборы указывают на проблемную зону: {weakness}. Тренерскому штабу стоит уделить этому внимание.',
    ),
    ClubEventTemplate(
      id: 'injury_return',
      category: 'club',
      requires: 'injury_return',
      cooldownDays: 14,
      weight: 1.2,
      delivery: ClubEventDelivery.news,
      title: '{returnedPlayer} вернулся в строй',
      body: 'После {weeks} недель без футбола {returnedPlayer} вернулся к тренировкам. Команда может рассчитывать на него в ближайших матчах.',
    ),
    ClubEventTemplate(
      id: 'sponsor_community_day',
      category: 'club',
      requires: 'sponsor_community_day',
      cooldownDays: 21,
      weight: 0.8,
      delivery: ClubEventDelivery.inboxChoice,
      newsPreview: true,
      title: 'День с болельщиками',
      body: 'Спонсор {sponsor} предлагает провести мероприятие для болельщиков (настроение трибун: {fanMood}). Какой формат выбрать?',
      choices: [
        ClubEventChoice(
          id: 'open_day',
          label: 'День открытых дверей',
          description: 'Открыть тренировочную базу для болельщиков.',
          reaction: 'Болельщики остались в восторге от дня открытых дверей.',
        ),
        ClubEventChoice(
          id: 'commercial',
          label: 'Коммерческое мероприятие',
          description: 'Сделать акцент на партнёрах и доходах клуба.',
          reaction: 'Совет директоров оценил коммерческий подход.',
        ),
        ClubEventChoice(
          id: 'closed_training',
          label: 'Закрытая тренировка',
          description: 'Отказаться от шума и сосредоточиться на футболе.',
          reaction: 'Команда спокойно готовится к матчу без лишнего внимания.',
        ),
      ],
    ),
    ClubEventTemplate(
      id: 'international_callup',
      category: 'club',
      requires: 'international_callup',
      cooldownDays: 21,
      weight: 0.9,
      delivery: ClubEventDelivery.news,
      title: '{callupPlayer} вызван в сборную',
      body: 'Молодой игрок {callupPlayer} получил первый вызов в национальную сборную. Клуб гордится своим воспитанником.',
    ),
  ];

  static const ClubEventChoice _neutralChoice = ClubEventChoice(
    id: 'ignore',
    label: 'Оставить без ответа',
    description: 'Не вмешиваться — событие останется без последствий.',
    reaction: 'Вы решили не вмешиваться. Ситуация осталась без ответа.',
  );

  static ClubEventTemplate? templateById(String id) {
    for (final template in templates) {
      if (template.id == id) return template;
    }
    return null;
  }

  /// Генерирует события на день для клуба пользователя. Возвращает созданные
  /// события (новостные и активное с выбором).
  static List<ClubEvent> processDaily(GameData data, CareerState state, DateTime date) {
    if (state.clubId.isEmpty || state.careerOver) return const [];
    ClubStrategyEngine.ensure(data, state);
    final created = <ClubEvent>[];
    final today = isoDate(date);
    final ctx = _EventContext(data: data, state: state, date: date);

    // Просрочиваем активное событие, чтобы тренер не застрял в нём навсегда.
    final active = state.clubEvents.activeEvent;
    if (active != null) {
      final parsed = DateTime.tryParse(active.date);
      if (parsed != null) {
        final age = DateTime(date.year, date.month, date.day)
            .difference(DateTime(parsed.year, parsed.month, parsed.day))
            .inDays;
        final limit = StoryEngine.isStoryTemplate(active.templateId)
            ? (StoryEngine.priorityOfTemplate(active.templateId) >= 3 ? 99999 : 7)
            : _activeExpiryDays;
        if (age >= limit) {
          _expireActive(state, active);
        }
      }
    }
    _expirePendingDecisions(state, date);

    if (date.weekday == DateTime.monday) {
      _updateFanMoodWeekly(data, state, date);
    }

    // Новостные события — не более 2 в день, не останавливают автопрогон.
    var newsToday = state.clubEvents.history
        .where((record) =>
            record.date == today && record.delivery == ClubEventDelivery.news)
        .length;
    if (newsToday < _maxNewsEventsPerDay) {
      final eligibleNews = <ClubEventTemplate>[];
      for (final template in templates) {
        if (template.delivery != ClubEventDelivery.news) continue;
        if (!ctx.matches(template.requires)) continue;
        if (state.clubEvents.cooldownActive(template.id, today, template.cooldownDays)) {
          continue;
        }
        eligibleNews.add(template);
      }
      eligibleNews.sort((a, b) => b.weight.compareTo(a.weight));
      for (final template in eligibleNews) {
        if (newsToday >= _maxNewsEventsPerDay) break;
        final event = _createNewsEvent(ctx, template, date);
        created.add(event);
        newsToday++;
      }
    }

    // Событие с выбором: не чаще 1 раза в 7 дней, не более одного активного.
    // В первые дни сезона не беспокоим тренера выбором, чтобы старт карьеры
    // не прерывался сразу после первого дня.
    final seasonStartYear = int.tryParse(state.season.split('/').first) ?? date.year;
    final daysSinceSeasonStart =
        DateTime(date.year, date.month, date.day).difference(DateTime(seasonStartYear, 7, 1)).inDays;
    if (state.clubEvents.activeEvent == null && daysSinceSeasonStart >= _firstChoiceGraceDays) {
      final lastChoice = _lastChoiceCreationDate(state);
      var gapOk = true;
      if (lastChoice != null) {
        final parsed = DateTime.tryParse(lastChoice);
        if (parsed != null) {
          final days = DateTime(date.year, date.month, date.day)
              .difference(DateTime(parsed.year, parsed.month, parsed.day))
              .inDays;
          gapOk = days >= _minChoiceGapDays;
        }
      }
      final monthPrefix = '${date.year}-${date.month.toString().padLeft(2, '0')}';
      // Считаем только «старые» шаблоны этого движка: новые события ведёт
      // StoryEngine со своим общим бюджетом внимания.
      final choiceThisMonth = state.clubEvents.history
          .where((record) =>
              record.delivery == ClubEventDelivery.inboxChoice &&
              record.date.startsWith(monthPrefix) &&
              templateById(record.templateId) != null)
          .length;
      if (gapOk && choiceThisMonth < _maxChoiceEventsPerMonth) {
        final eligibleChoice = <ClubEventTemplate>[];
        for (final template in templates) {
          if (template.delivery != ClubEventDelivery.inboxChoice) continue;
          if (!ctx.matches(template.requires)) continue;
          if (state.clubEvents.cooldownActive(template.id, today, template.cooldownDays)) {
            continue;
          }
          eligibleChoice.add(template);
        }
        if (eligibleChoice.isNotEmpty) {
          final rng = Random(stableHash(
            'club_event_choice|${state.careerSeed}|$today|${state.clubEvents.nextEventId}',
          ));
          final total = eligibleChoice.fold<double>(0, (sum, t) => sum + t.weight);
          var roll = rng.nextDouble() * total;
          var picked = eligibleChoice.last;
          for (final template in eligibleChoice) {
            roll -= template.weight;
            if (roll <= 0) {
              picked = template;
              break;
            }
          }
          final event = _createChoiceEvent(ctx, picked, date);
          created.add(event);
        }
      }
    }
    return created;
  }

  static String? _lastChoiceCreationDate(CareerState state) {
    String? latest;
    for (final record in state.clubEvents.history) {
      if (record.delivery != ClubEventDelivery.inboxChoice) continue;
      if (record.date.isEmpty) continue;
      if (templateById(record.templateId) == null) continue;
      if (latest == null || record.date.compareTo(latest) > 0) latest = record.date;
    }
    return latest;
  }

  static void _expireActive(CareerState state, ClubEvent active) {
    state.clubEvents.takeEvent(active.id);
    for (final message in state.inbox) {
      if (message.actionType == 'event' && message.targetId == active.id) {
        message.isRead = true;
      }
    }
    state.clubEvents.updateRecord(ClubEventRecord(
      eventId: active.id,
      templateId: active.templateId,
      date: active.date,
      delivery: active.delivery,
      choiceId: 'expired',
      headline: active.title,
      outcome: 'Время принятия решения истекло',
    ));
  }

  /// Просроченные решения из очереди: обычные живут 7 дней, ключевые — вечно.
  static void _expirePendingDecisions(CareerState state, DateTime date) {
    if (state.clubEvents.pending.isEmpty) return;
    final today = DateTime(date.year, date.month, date.day);
    final expired = <ClubEvent>[];
    for (final event in state.clubEvents.pending) {
      final parsed = DateTime.tryParse(event.date);
      if (parsed == null) continue;
      final age = today.difference(DateTime(parsed.year, parsed.month, parsed.day)).inDays;
      final limit = StoryEngine.isStoryTemplate(event.templateId) &&
              StoryEngine.priorityOfTemplate(event.templateId) >= 3
          ? 99999
          : 7;
      if (age >= limit) expired.add(event);
    }
    for (final event in expired) {
      state.clubEvents.pending.remove(event);
      for (final message in state.inbox) {
        if (message.actionType == 'event' && message.targetId == event.id) {
          message.isRead = true;
        }
      }
      state.clubEvents.updateRecord(ClubEventRecord(
        eventId: event.id,
        templateId: event.templateId,
        date: event.date,
        delivery: event.delivery,
        choiceId: 'expired',
        headline: event.title,
        outcome: 'Время принятия решения истекло',
      ));
    }
  }

  static ClubEvent _createNewsEvent(
    _EventContext ctx,
    ClubEventTemplate template,
    DateTime date,
  ) {
    final state = ctx.state;
    final today = isoDate(date);
    final eventId = 'club_event:${state.clubEvents.nextEventId++}';
    final title = _fill(template.title, ctx.slots);
    final body = _fill(template.body, ctx.slots);
    final event = ClubEvent(
      id: eventId,
      templateId: template.id,
      date: today,
      category: template.category,
      delivery: template.delivery,
      title: title,
      body: body,
      targetPlayerId: ctx.targetFor(template.id),
      opponentClubId: ctx.nextOpponentId,
      fixtureId: ctx.nextFixtureId,
      requiresAction: false,
    );
    state.clubEvents.markSeen(template.id, today);
    state.clubEvents.addRecord(ClubEventRecord(
      eventId: eventId,
      templateId: template.id,
      date: today,
      delivery: ClubEventDelivery.news,
      headline: title,
      outcome: body,
    ));
    state.addArticle(
      category: template.category,
      headline: title,
      body: '$body Настроение трибун: ${state.fanMood}/100.',
      outletId: template.outletId,
      threadId: _eventThreadId(event),
      relatedClubIds: [state.clubId],
      relatedPlayerIds: [
        if (event.targetPlayerId != null) event.targetPlayerId!,
      ],
      date: date,
      importance: 1,
    );
    _applyNewsEffects(ctx, event);
    return event;
  }

  static ClubEvent _createChoiceEvent(
    _EventContext ctx,
    ClubEventTemplate template,
    DateTime date,
  ) {
    final state = ctx.state;
    final today = isoDate(date);
    final eventId = 'club_event:${state.clubEvents.nextEventId++}';
    final title = _fill(template.title, ctx.slots);
    final body = _fill(template.body, ctx.slots);
    final choices = <ClubEventChoice>[
      for (final choice in template.choices)
        ClubEventChoice(
          id: choice.id,
          label: _fill(choice.label, ctx.slots),
          description: _fill(choice.description, ctx.slots),
          reaction: _fill(choice.reaction, ctx.slots),
        ),
      if (!template.choices.any((choice) => choice.id == _neutralChoice.id))
        _neutralChoice,
    ];
    final event = ClubEvent(
      id: eventId,
      templateId: template.id,
      date: today,
      category: template.category,
      delivery: template.delivery,
      title: title,
      body: body,
      choices: List<ClubEventChoice>.unmodifiable(choices),
      targetPlayerId: ctx.targetFor(template.id),
      opponentClubId: ctx.nextOpponentId,
      fixtureId: ctx.nextFixtureId,
      requiresAction: true,
    );
    state.clubEvents.enqueueDecision(event);
    state.clubEvents.markSeen(template.id, today);
    state.clubEvents.addRecord(ClubEventRecord(
      eventId: eventId,
      templateId: template.id,
      date: today,
      delivery: ClubEventDelivery.inboxChoice,
      headline: title,
    ));
    state.addInboxMessage(
      category: template.category,
      title: title,
      body: body,
      requiresAction: true,
      actionType: 'event',
      targetId: eventId,
      date: date,
    );
    if (template.newsPreview) {
      state.addArticle(
        category: template.category,
        headline: title,
        body: body,
        outletId: template.outletId,
        threadId: _eventThreadId(event),
        relatedClubIds: [state.clubId],
        relatedPlayerIds: [
          if (event.targetPlayerId != null) event.targetPlayerId!,
        ],
        date: date,
        importance: 2,
      );
    }
    return event;
  }

  /// Разрешает событие с выбором (активное или из очереди) выбором тренера.
  /// Эффект применяется один раз. Поддерживает и старые шаблоны, и события
  /// нового поколения из [StoryEngine].
  static ClubEventOutcome resolve(
    GameData data,
    CareerState state,
    String eventId,
    String choiceId, {
    DateTime? date,
  }) {
    final event = state.clubEvents.eventById(eventId);
    if (event == null) {
      return ClubEventOutcome(
        applied: false,
        eventId: eventId,
        templateId: '',
        choiceId: choiceId,
        message: 'Событие уже завершено или не найдено.',
      );
    }
    final choice = event.choiceById(choiceId) ??
        event.choiceById(_neutralChoice.id) ??
        event.choices.first;
    final now = date ?? state.date;
    final effects = <String>[];
    final legacyTemplate = templateById(event.templateId);
    if (choice.id != _neutralChoice.id) {
      if (legacyTemplate != null) {
        _applyChoiceEffects(data, state, event, choice, now, effects);
      } else {
        final labels = StoryEngine.applyChoice(data, state, event, choice.id, now);
        if (labels != null) effects.addAll(labels);
      }
    }
    for (final message in state.inbox) {
      if (message.actionType == 'event' && message.targetId == event.id) {
        message.isRead = true;
      }
    }
    state.clubEvents.takeEvent(event.id);
    state.clubEvents.updateRecord(ClubEventRecord(
      eventId: event.id,
      templateId: event.templateId,
      date: event.date,
      delivery: event.delivery,
      choiceId: choice.id,
      headline: event.title,
      outcome: choice.reaction,
    ));
    if (choice.id != _neutralChoice.id) {
      state.addArticle(
        category: legacyTemplate?.category ?? event.category,
        headline: _resolutionHeadline(event, choice),
        body: '${choice.reaction} Решение тренера: ${choice.label}. Настроение трибун: ${state.fanMood}/100.',
        outletId: legacyTemplate?.outletId ?? 'club',
        threadId: _eventThreadId(event),
        relatedClubIds: [state.clubId],
        relatedPlayerIds: [
          if (event.targetPlayerId != null) event.targetPlayerId!,
        ],
        date: now,
        importance: 2,
      );
    }
    StoryEngine.onDecisionResolved(data, state, event, choice.id, now);
    return ClubEventOutcome(
      applied: true,
      eventId: event.id,
      templateId: event.templateId,
      choiceId: choice.id,
      message: choice.reaction,
      effects: List<String>.unmodifiable(effects),
    );
  }

  static String _eventThreadId(ClubEvent event) {
    if (event.templateId == 'injury_return' && event.targetPlayerId != null) {
      return 'thread:injury:${event.targetPlayerId}';
    }
    if (event.templateId == 'star_transfer_rumor' && event.targetPlayerId != null) {
      return 'thread:transfer:${event.targetPlayerId}';
    }
    if (event.templateId == 'milestone_player' && event.targetPlayerId != null) {
      return 'thread:milestone:${event.targetPlayerId}';
    }
    return 'thread:event:${event.templateId}';
  }

  static String _resolutionHeadline(ClubEvent event, ClubEventChoice choice) {
    switch (event.templateId) {
      case 'dressing_room_meeting':
        return 'Тренер выбрал тон разговора с командой';
      case 'fan_protest':
        return 'Клуб ответил на недовольство болельщиков';
      case 'academy_graduate_impresses':
        return 'Решение по молодому таланту академии';
      case 'star_requests_rest':
        return 'Тренер решил вопрос с отдыхом ключевого игрока';
      case 'derby_week':
        return 'Клуб настроился на неделю дерби';
      case 'board_statement':
        return 'Тренер ответил на заявление совета директоров';
      case 'star_transfer_rumor':
        return 'Клуб отреагировал на трансферный слух';
      case 'milestone_player':
        return 'Клуб отметил юбилей игрока';
      case 'sponsor_community_day':
        return 'Клуб провёл мероприятие для болельщиков';
      default:
        return '${event.title}: ${choice.label}';
    }
  }

  static String _fill(String template, Map<String, String> slots) {
    return template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
      final key = match.group(1)!;
      return slots[key] ?? match.group(0)!;
    });
  }

  // ---------------------------------------------------------------------------
  // Эффекты событий
  // ---------------------------------------------------------------------------

  static List<PlayerState> _teamPlayers(CareerState state, {bool availableOnly = false}) => [
        for (final entry in state.players.entries)
          if (entry.value.clubId == state.clubId &&
              !entry.value.isYouth &&
              (!availableOnly || entry.value.isAvailable))
            entry.value,
      ];

  static void _applyTeam(
    CareerState state, {
    double morale = 0,
    double form = 0,
    double fitness = 0,
    bool availableOnlyForFitness = true,
  }) {
    final all = _teamPlayers(state);
    for (final ps in all) {
      if (morale != 0) ps.addMorale(morale);
      if (form != 0) ps.addForm(form);
    }
    if (fitness != 0) {
      for (final ps in _teamPlayers(state, availableOnly: availableOnlyForFitness)) {
        ps.addFitness(fitness);
      }
    }
  }

  static void _applyTarget(
    CareerState state,
    String? playerId, {
    double morale = 0,
    double form = 0,
    double fitness = 0,
  }) {
    if (playerId == null) return;
    final ps = state.players[playerId];
    if (ps == null) return;
    if (morale != 0) ps.addMorale(morale);
    if (form != 0) ps.addForm(form);
    if (fitness != 0) ps.addFitness(fitness);
  }

  static void _applyBoard(
    CareerState state,
    DateTime date,
    int delta, {
    required String reason,
  }) {
    if (delta == 0) return;
    BoardEngine.adjustConfidence(state, delta, reason: reason, date: date);
  }

  static void _applyMediaPressure(CareerState state, int delta) {
    if (delta == 0) return;
    state.mediaMemory.pressure =
        (state.mediaMemory.pressure + delta).clamp(0, 100).toInt();
  }

  static void _applyGradeLines(
    List<String> effects, {
    double teamMorale = 0,
    double teamForm = 0,
    double teamFitness = 0,
    double playerMorale = 0,
    double playerForm = 0,
    double playerFitness = 0,
    int board = 0,
    int media = 0,
    int fanMood = 0,
    String? promiseLabel,
  }) {
    if (teamMorale != 0) effects.add('Команда: мораль ${_signed(teamMorale)}');
    if (teamForm != 0) effects.add('Команда: форма ${_signed(teamForm, digits: 2)}');
    if (teamFitness != 0) effects.add('Команда: свежесть ${_signed(teamFitness)}');
    if (playerMorale != 0) effects.add('Игрок: мораль ${_signed(playerMorale)}');
    if (playerForm != 0) effects.add('Игрок: форма ${_signed(playerForm, digits: 2)}');
    if (playerFitness != 0) effects.add('Игрок: свежесть ${_signed(playerFitness)}');
    if (board != 0) effects.add('Доверие совета: ${_signedInt(board)}');
    if (media != 0) effects.add('Давление СМИ: ${_signedInt(media)}');
    if (fanMood != 0) effects.add('Настроение болельщиков: ${_signedInt(fanMood)}');
    if (promiseLabel != null && promiseLabel.isNotEmpty) {
      effects.add('Обещание: $promiseLabel');
    }
  }

  static String _signed(double value, {int digits = 1}) {
    final rounded = double.parse(value.toStringAsFixed(digits));
    if (rounded == 0) return '0';
    final text = rounded.abs().toStringAsFixed(digits);
    final trimmed = digits > 0 && text.endsWith('.0')
        ? text.substring(0, text.length - 2)
        : text;
    return rounded > 0 ? '+$trimmed' : '−$trimmed';
  }

  static String _signedInt(int value) => value > 0 ? '+$value' : '$value';

  static void _applyNewsEffects(_EventContext ctx, ClubEvent event) {
    final state = ctx.state;
    final date = ctx.date;
    switch (event.templateId) {
      case 'tactical_leak':
        _applyMediaPressure(state, 3);
        state.recordMatchLessons([
          'Пресса указывает на слабую зону: ${ctx.weekness}. Уделите внимание на подготовке.',
        ]);
        break;
      case 'injury_return':
        _applyTarget(
          state,
          event.targetPlayerId,
          morale: 2,
          form: 0.04,
        );
        _applyTeam(state, morale: 0.5);
        break;
      case 'international_callup':
        _applyTarget(state, event.targetPlayerId, morale: 3, form: 0.03);
        state.adjustFanMood(2);
        break;
    }
    // date не используется для новостных эффектов, но оставлен для единообразия.
    assert(date.year > 0);
  }

  static void _applyChoiceEffects(
    GameData data,
    CareerState state,
    ClubEvent event,
    ClubEventChoice choice,
    DateTime date,
    List<String> effects,
  ) {
    final target = event.targetPlayerId;
    String? promiseLabel;
    switch (event.templateId) {
      case 'dressing_room_meeting':
        switch (choice.id) {
          case 'support':
            _applyTeam(state, morale: 3, form: 0.03);
            _applyGradeLines(effects, teamMorale: 3, teamForm: 0.03);
            break;
          case 'demand':
            _applyTeam(state, morale: -2, form: 0.04);
            _applyGradeLines(effects, teamMorale: -2, teamForm: 0.04);
            break;
          case 'self':
            _applyTeam(state, morale: 1.5, form: 0.02);
            _applyGradeLines(effects, teamMorale: 1.5, teamForm: 0.02);
            break;
        }
        break;
      case 'fan_protest':
        switch (choice.id) {
          case 'meet_fans':
            state.adjustFanMood(8);
            _applyMediaPressure(state, -1);
            _applyBoard(state, date, 1, reason: 'Встреча тренера с болельщиками');
            _applyGradeLines(effects, fanMood: 8, media: -1, board: 1);
            break;
          case 'open_training':
            state.adjustFanMood(5);
            _applyMediaPressure(state, 2);
            _applyTeam(state, morale: 1);
            _applyGradeLines(effects, fanMood: 5, media: 2, teamMorale: 1);
            break;
          case 'harsh_response':
            state.adjustFanMood(-4);
            _applyMediaPressure(state, 4);
            _applyBoard(state, date, -1, reason: 'Резкий ответ болельщикам через прессу');
            _applyTeam(state, morale: 1);
            _applyGradeLines(effects, fanMood: -4, media: 4, board: -1, teamMorale: 1);
            break;
        }
        break;
      case 'academy_graduate_impresses':
        if (target == null) break;
        switch (choice.id) {
          case 'promote':
            final promoted = YouthEngine.promote(state, target);
            state.adjustFanMood(2);
            _applyBoard(state, date, 1, reason: 'Перевод воспитанника в основу');
            if (promoted) {
              _applyGradeLines(effects, playerMorale: 6, fanMood: 2, board: 1);
            }
            break;
          case 'keep':
            _applyTarget(state, target, morale: 1, form: 0.02);
            _applyGradeLines(effects, playerMorale: 1, playerForm: 0.02);
            break;
          case 'individual':
            final player = data.playerById(target);
            final focus = player == null
                ? 'balanced'
                : switch (player.positionGroup) {
                    'FWD' => 'attack',
                    'MID' => 'possession',
                    'DEF' => 'defense',
                    _ => 'goalkeeping',
                  };
            state.individualPrograms[target] = focus;
            _applyTarget(state, target, morale: 2, form: 0.04);
            _applyGradeLines(effects, playerMorale: 2, playerForm: 0.04);
            break;
        }
        break;
      case 'star_requests_rest':
        if (target == null) break;
        switch (choice.id) {
          case 'rest':
            _applyTarget(state, target, fitness: 12, form: 0.02, morale: 2);
            _applyGradeLines(effects, playerFitness: 12, playerForm: 0.02, playerMorale: 2);
            break;
          case 'individual':
            state.individualPrograms[target] = 'recovery';
            _applyTarget(state, target, fitness: 6, form: 0.04, morale: 1);
            _applyGradeLines(effects, playerFitness: 6, playerForm: 0.04, playerMorale: 1);
            break;
          case 'group':
            _applyTeam(state, fitness: 4, form: 0.01);
            _applyGradeLines(effects, teamFitness: 4, teamForm: 0.01);
            break;
        }
        break;
      case 'derby_week':
        switch (choice.id) {
          case 'support_fans':
            _applyTeam(state, morale: 2.5);
            state.adjustFanMood(6);
            _applyGradeLines(effects, teamMorale: 2.5, fanMood: 6);
            break;
          case 'closed_prep':
            _applyTeam(state, morale: 1.5, form: 0.02);
            _applyMediaPressure(state, -1);
            _applyGradeLines(effects, teamMorale: 1.5, teamForm: 0.02, media: -1);
            break;
          case 'heat_up':
            _applyMediaPressure(state, 4);
            state.adjustFanMood(3);
            _applyTeam(state, morale: 1);
            _applyGradeLines(effects, media: 4, fanMood: 3, teamMorale: 1);
            break;
        }
        break;
      case 'board_statement':
        switch (choice.id) {
          case 'thank_board':
            _applyBoard(state, date, 2, reason: 'Публичная благодарность совету директоров');
            _applyMediaPressure(state, -1);
            state.adjustFanMood(1);
            _applyGradeLines(effects, board: 2, media: -1, fanMood: 1);
            break;
          case 'ask_meeting':
            _applyBoard(state, date, 1, reason: 'Встреча тренера с советом директоров');
            _applyGradeLines(effects, board: 1);
            break;
          case 'respond_press':
            _applyMediaPressure(state, 2);
            _applyBoard(state, date, 1, reason: 'Публичное обещание тренера совету и болельщикам');
            promiseLabel = PressPromises.label(PressPromises.neverGiveUp);
            state.pressMemory.rememberPromise(PressPromise(
              date: isoDate(date),
              key: PressPromises.neverGiveUp,
              answerText: choice.reaction,
              deadline: isoDate(date.add(const Duration(days: 28))),
              status: PressPromise.active,
            ));
            _applyGradeLines(
              effects,
              media: 2,
              board: 1,
              promiseLabel: promiseLabel,
            );
            break;
        }
        break;
      case 'star_transfer_rumor':
        if (target == null) break;
        switch (choice.id) {
          case 'rule_out':
            _applyTarget(state, target, morale: 3);
            state.adjustFanMood(3);
            _applyMediaPressure(state, 1);
            _applyBoard(state, date, 1, reason: 'Клуб публично сохранил ключевого игрока');
            _applyGradeLines(effects, playerMorale: 3, fanMood: 3, media: 1, board: 1);
            break;
          case 'talk_player':
            _applyTarget(state, target, morale: 2);
            _applyTeam(state, morale: 1);
            _applyGradeLines(effects, playerMorale: 2, teamMorale: 1);
            break;
          case 'silent':
            _applyMediaPressure(state, 1);
            _applyTarget(state, target, morale: -1);
            _applyBoard(state, date, -1, reason: 'Совет недоволен неопределённостью вокруг игрока');
            _applyGradeLines(effects, media: 1, playerMorale: -1, board: -1);
            break;
        }
        break;
      case 'milestone_player':
        if (target == null) break;
        switch (choice.id) {
          case 'public_celebrate':
            _applyTarget(state, target, morale: 4);
            state.adjustFanMood(4);
            _applyMediaPressure(state, 1);
            _applyGradeLines(effects, playerMorale: 4, fanMood: 4, media: 1);
            break;
          case 'dressing_room':
            _applyTarget(state, target, morale: 3);
            _applyTeam(state, morale: 1.5);
            state.adjustFanMood(1);
            _applyGradeLines(effects, playerMorale: 3, teamMorale: 1.5, fanMood: 1);
            break;
          case 'motivate':
            _applyTarget(state, target, morale: 2);
            _applyTeam(state, morale: 2, form: 0.02);
            _applyGradeLines(effects, playerMorale: 2, teamMorale: 2, teamForm: 0.02);
            break;
        }
        break;
      case 'sponsor_community_day':
        switch (choice.id) {
          case 'open_day':
            state.adjustFanMood(7);
            _applyMediaPressure(state, 1);
            _applyTeam(state, morale: 1);
            _applyGradeLines(effects, fanMood: 7, media: 1, teamMorale: 1);
            break;
          case 'commercial':
            state.adjustFanMood(3);
            _applyBoard(state, date, 1, reason: 'Коммерческое мероприятие для болельщиков');
            _applyMediaPressure(state, 1);
            final clubState = state.clubState(state.clubId);
            if (clubState != null) {
              final bonus = (clubState.sponsorAnnualEur * 0.04).clamp(150000, 5000000).round();
              clubState.balanceEur += bonus;
              state.addLedgerEntry(
                category: 'sponsor',
                description: 'День с болельщиками: коммерческий доход',
                amountEur: bonus,
                date: date,
                source: 'Событие клуба: День с болельщиками',
              );
              effects.add('Доход клуба: +${formatEuroShort(bonus)}');
            }
            _applyGradeLines(effects, fanMood: 3, board: 1, media: 1);
            break;
          case 'closed_training':
            _applyTeam(state, form: 0.02);
            _applyMediaPressure(state, -1);
            state.adjustFanMood(-1);
            _applyGradeLines(effects, teamForm: 0.02, media: -1, fanMood: -1);
            break;
        }
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // Настроение болельщиков
  // ---------------------------------------------------------------------------

  /// Обновляет настроение болельщиков после матча пользователя.
  static void onUserMatch(GameData data, CareerState state, MatchReport report) {
    if (state.careerOver || state.clubId.isEmpty) return;
    final isHome = report.homeClubId == state.clubId;
    final userGoals = isHome ? report.homeScore : report.awayScore;
    final opponentGoals = isHome ? report.awayScore : report.homeScore;
    final opponentId = isHome ? report.awayClubId : report.homeClubId;
    final ownRep = state.clubReputation[state.clubId] ??
        data.clubById(state.clubId)?.reputation ??
        60;
    final oppRep = state.clubReputation[opponentId] ??
        data.clubById(opponentId)?.reputation ??
        60;
    final margin = userGoals - opponentGoals;
    final derby = (data.clubById(state.clubId)?.rivalClubIds.contains(opponentId) ?? false) ||
        (data.clubById(opponentId)?.rivalClubIds.contains(state.clubId) ?? false);
    var delta = 0;
    if (margin > 0) {
      delta = 4;
      if (margin >= 3) delta += 2;
      if (oppRep > ownRep + 5) delta += 2;
      if (derby) delta += 2;
    } else if (margin == 0) {
      delta = 1;
      if (oppRep > ownRep + 8) delta += 1;
      if (oppRep < ownRep - 8) delta -= 1;
      if (derby) delta += 1;
    } else {
      delta = -4;
      if (margin <= -3) delta -= 3;
      if (oppRep < ownRep - 8) delta -= 2;
      if (derby) delta -= 2;
    }
    // Настроение трибун слегка связано с доверием совета.
    if (state.boardConfidence <= 40) delta -= 1;
    if (state.boardConfidence >= 75 && delta > 0) delta += 1;
    state.adjustFanMood(delta);
  }

  static void _updateFanMoodWeekly(GameData data, CareerState state, DateTime date) {
    if (state.clubId.isEmpty || state.careerOver) return;
    final club = data.clubById(state.clubId);
    if (club == null) return;
    final table = LeagueTable.compute(data, state, club.leagueId);
    final index = table.indexWhere((row) => row.clubId == state.clubId);
    var delta = 0;
    if (index >= 0 && table[index].played >= 3) {
      final position = index + 1;
      final target = state.objectiveTarget;
      if (position <= target - 3) {
        delta += 2;
      } else if (position <= target) {
        delta += 1;
      } else if (position > target + 5) {
        delta -= 2;
      } else if (position > target) {
        delta -= 1;
      }
    }
    if (state.boardConfidence >= 75) delta += 1;
    if (state.boardConfidence <= 40) delta -= 1;
    if (state.fanMood > 85) delta -= 1;
    if (state.fanMood < 20) delta += 1;
    if (delta != 0) {
      state.adjustFanMood(delta);
    }
  }
}
