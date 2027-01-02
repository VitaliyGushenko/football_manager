import 'dart:math';

import '../contract/player_talks.dart' show formatEuroShort;
import '../engine/league_table.dart';
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/player.dart';
import '../models/player_career.dart' show CareerMode;
import '../models/player_traits.dart';
import '../transfer/transfer_calendar.dart';
import 'player_goals.dart';
import 'player_persona.dart';
import 'relations.dart';

class _ResultFact {
  const _ResultFact({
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

/// Контекст дня для Режиссёра историй и движка событий: флаги, слоты текста
/// и актёры (игроки, пары, соперник).
class StoryContext {
  StoryContext({required this.data, required this.state, required this.date}) {
    _build();
  }

  final GameData data;
  final CareerState state;
  final DateTime date;

  final Map<String, bool> flags = {};
  final Map<String, String> slots = {};
  final Map<String, String?> _actors = {};

  String? nextFixtureId;
  String? nextOpponentId;
  int? leaguePosition;
  int matchesPlayed = 0;
  int winStreak = 0;
  int lossStreak = 0;
  int winlessStreak = 0;
  int unbeatenStreak = 0;
  List<_ResultFact> recent = const [];

  String get today => isoDate(date);

  bool eval(String? condition) {
    if (condition == null) return true;
    for (final raw in condition.split('&')) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      var negate = false;
      var key = part;
      if (key.startsWith('!')) {
        negate = true;
        key = key.substring(1).trim();
      }
      final value = _flag(key);
      if (negate ? value : !value) return false;
    }
    return true;
  }

  bool _flag(String key) {
    final stored = flags[key];
    if (stored != null) return stored;
    return key == 'always';
  }

  String? actor(String? key) => key == null ? null : _actors[key];

  void setActor(String key, String? playerId) => _actors[key] = playerId;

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

  String _name(String? playerId, String fallback) {
    if (playerId == null) return fallback;
    final player = data.playerById(playerId);
    if (player == null) return fallback;
    final short = player.shortName.trim();
    if (short.isNotEmpty) return short;
    return player.name.isNotEmpty ? player.name : fallback;
  }

  void _build() {
    flags['always'] = true;
    final clubId = state.clubId;
    final club = data.clubById(clubId);
    final clubState = state.clubState(clubId);
    final league = club == null ? null : data.leagueById(club.leagueId);

    slots['club'] = club?.name ?? 'клуб';
    slots['coach'] = state.coachName;
    slots['league'] = league?.name ?? 'чемпионат';
    slots['season'] = state.season;
    slots['fanMood'] = '${state.fanMood}/100';
    slots['boardConfidence'] = '${state.boardConfidence}%';
    matchesPlayed = clubState?.matchesPlayed ?? 0;

    if (clubId.isEmpty || club == null) {
      _buildEmpty();
      return;
    }

    // Результаты пользователя.
    final results = <_ResultFact>[];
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
      results.add(_ResultFact(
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
    slots['streakText'] = streakParts.join(', ');

    // Следующий матч.
    final fixtures = _allFixturesOf(clubId)
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        return a.id.compareTo(b.id);
      });
    Fixture? next;
    for (final item in fixtures) {
      if (state.results.containsKey(item.id)) continue;
      if (item.date.compareTo(today) < 0) continue;
      next = item;
      break;
    }
    var derbyNext = false;
    int? daysToNext;
    if (next != null) {
      nextFixtureId = next.id;
      final opponentId = next.homeClubId == clubId ? next.awayClubId : next.homeClubId;
      nextOpponentId = opponentId;
      final opponent = data.clubById(opponentId);
      slots['opponent'] = opponent?.name ?? 'соперник';
      slots['opponentCoach'] = state.clubStrategies[opponentId]?.managerName ?? 'тренер соперника';
      if (opponent != null) {
        derbyNext = club.rivalClubIds.contains(opponent.id) || opponent.rivalClubIds.contains(clubId);
      }
      final parsed = DateTime.tryParse(next.date);
      if (parsed != null) {
        daysToNext = DateTime(parsed.year, parsed.month, parsed.day)
            .difference(DateTime(date.year, date.month, date.day))
            .inDays;
      }
    }

    // Таблица и позиция.
    final table = LeagueTable.compute(data, state, club.leagueId);
    final index = table.indexWhere((row) => row.clubId == clubId);
    leaguePosition = index < 0 ? null : index + 1;
    final tableSize = table.length;
    slots['position'] = leaguePosition == null ? '—' : '$leaguePosition';
    slots['tableSize'] = '$tableSize';

    // Состав.
    final squadIds = RelationsEngine.squadIds(data, state);
    final squadPlayers = <String, Player>{};
    for (final id in squadIds) {
      final p = data.playerById(id);
      if (p != null) squadPlayers[id] = p;
    }
    final youthIds = <String>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != clubId || !ps.isYouth) continue;
      if (data.playerById(entry.key) != null) youthIds.add(entry.key);
    }

    var moraleSum = 0.0;
    var moraleCount = 0;
    var injured = 0;
    for (final id in squadIds) {
      final ps = state.players[id]!;
      moraleSum += ps.morale;
      moraleCount++;
      if (ps.injuryWeeks > 0) injured++;
    }
    final avgMorale = moraleCount == 0 ? 60.0 : moraleSum / moraleCount;

    // Архетипы состава.
    final byArchetype = <PersonaArchetype, List<String>>{};
    for (final id in squadIds) {
      final player = squadPlayers[id]!;
      final type = PlayerPersonaEngine.archetypeOf(player);
      byArchetype.putIfAbsent(type, () => <String>[]).add(id);
    }
    String? firstOf(PersonaArchetype type) {
      final list = byArchetype[type];
      if (list == null || list.isEmpty) return null;
      for (final id in list) {
        if (state.players[id]?.isAvailable ?? false) return id;
      }
      return list.first;
    }

    // Лидер / капитан.
    String? leaderId = state.captainId;
    if (leaderId == null || !squadPlayers.containsKey(leaderId)) {
      leaderId = firstOf(PersonaArchetype.leader);
    }
    if (leaderId == null) {
      var best = -1;
      for (final id in squadIds) {
        final p = squadPlayers[id]!;
        if (!PlayerTraits.has(p, PlayerTrait.leader)) continue;
        if (p.overall > best) {
          best = p.overall;
          leaderId = id;
        }
      }
    }

    // Звезда / ключевой игрок.
    String? starId;
    var starOverall = -1;
    for (final id in squadIds) {
      final p = squadPlayers[id]!;
      if (!(state.players[id]?.isAvailable ?? false)) continue;
      if (p.overall > starOverall) {
        starOverall = p.overall;
        starId = id;
      }
    }
    starId ??= squadIds.isEmpty ? null : squadIds.first;

    // Молодой игрок основы.
    String? youngId;
    var youngAge = 99;
    for (final id in squadIds) {
      final p = squadPlayers[id]!;
      final ps = state.players[id]!;
      if (p.age > 24 || ps.appearances == 0) continue;
      if (p.age < youngAge) {
        youngAge = p.age;
        youngId = id;
      }
    }

    // Молодёжь (выпускники академии).
    String? prospectId;
    var prospectScore = -999.0;
    for (final id in youthIds) {
      final p = data.playerById(id);
      final ps = state.players[id];
      if (p == null || ps == null) continue;
      if (p.age < 16 || p.age > 21) continue;
      if (ps.appearances > 2) continue;
      final score = p.potential + (p.potential - p.overall) * 1.5;
      if (score > prospectScore) {
        prospectScore = score;
        prospectId = id;
      }
    }

    // Ветеран.
    String? veteranId;
    var veteranAge = -1;
    for (final id in squadIds) {
      final p = squadPlayers[id]!;
      if (p.age > veteranAge) {
        veteranAge = p.age;
        veteranId = id;
      }
    }

    // Бомбардир / форвард.
    String? strikerId;
    var strikerScore = -1.0;
    for (final id in squadIds) {
      final p = squadPlayers[id]!;
      final ps = state.players[id]!;
      if (p.positionGroup != 'FWD') continue;
      final score = ps.goals * 3.0 + ps.appearances * 0.5 + p.overall * 0.2;
      if (score > strikerScore) {
        strikerScore = score;
        strikerId = id;
      }
    }
    strikerId ??= starId;

    // Контракт истекает.
    String? contractId;
    var contractDays = 1 << 30;
    final ref = DateTime(date.year, date.month, date.day);
    for (final id in squadIds) {
      final ps = state.players[id]!;
      final until = DateTime.tryParse(ps.contractUntil);
      if (until == null) continue;
      final days = until.difference(ref).inDays;
      if (days > 365 || days < -30) continue;
      if (days < contractDays) {
        contractDays = days;
        contractId = id;
      }
    }

    // Недовольный игрок.
    String? unhappyId;
    var unhappyScore = 1e9;
    for (final id in squadIds) {
      final ps = state.players[id]!;
      final trust = RelationsEngine.trustOf(data, state, id);
      if (ps.morale >= 50 && trust >= 42) continue;
      final score = ps.morale + trust;
      if (score < unhappyScore) {
        unhappyScore = score;
        unhappyId = id;
      }
    }

    // Травмированный игрок основы (для арок возвращения).
    String? injuredId;
    var injuredScore = -1;
    for (final id in squadIds) {
      final ps = state.players[id]!;
      if (ps.injuryWeeks <= 0) continue;
      final p = squadPlayers[id]!;
      final score = ps.injuryTotalWeeks * 10 + p.overall;
      if (score > injuredScore) {
        injuredScore = score;
        injuredId = id;
      }
    }

    // Уставший ключевой игрок.
    final weekStart = ref.subtract(const Duration(days: 6));
    var matchesInWeek = 0;
    for (final item in recent) {
      final parsed = DateTime.tryParse(item.date);
      if (parsed == null) continue;
      final day = DateTime(parsed.year, parsed.month, parsed.day);
      if (!day.isBefore(weekStart) && !day.isAfter(ref)) matchesInWeek++;
    }
    String? tiredId;
    var tiredOverall = -1;
    for (final id in squadIds) {
      final ps = state.players[id]!;
      if (!ps.isAvailable || ps.fitness >= 60) continue;
      if (matchesInWeek < 3 && ps.starts < 3) continue;
      final p = squadPlayers[id]!;
      if (p.overall > tiredOverall) {
        tiredOverall = p.overall;
        tiredId = id;
      }
    }

    // Слух/предложение/истекающий контракт у звезды.
    final userPlayerIds = squadIds.toSet();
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
            !(DateTime.tryParse(attempt.date)?.isBefore(cutoff) ?? false))
          attempt.playerId,
    };
    String? starTransferId;
    for (var i = 0; i < squadIds.length && i < 6; i++) {
      final id = squadIds[i];
      final ps = state.players[id]!;
      final until = DateTime.tryParse(ps.contractUntil);
      final expiring = until != null && until.difference(ref).inDays <= 180;
      if (offerPlayers.contains(id) || rumorPlayers.contains(id) || expiring) {
        starTransferId = id;
        break;
      }
    }

    // Юбилей.
    String? milestoneId;
    var milestoneText = '';
    for (final id in squadIds) {
      final ps = state.players[id]!;
      if (!ps.isAvailable) continue;
      final nextApps = ps.appearances + 1;
      if (nextApps == 50 || nextApps == 100 || nextApps == 200) {
        milestoneId = id;
        milestoneText = '$nextApps матчей за клуб';
        break;
      }
      final nextGoals = ps.goals + 1;
      if (nextGoals == 10 || nextGoals == 25 || nextGoals == 50 || nextGoals == 100) {
        milestoneId = id;
        milestoneText = '$nextGoals ${_goalsWord(nextGoals)} за клуб';
        break;
      }
    }

    // Вернувшийся после травмы.
    String? returnedId;
    DateTime? latestReturn;
    for (final id in squadIds) {
      final ps = state.players[id]!;
      if (!ps.isAvailable) continue;
      final raw = ps.injuryReturnDate;
      if (raw == null || raw.isEmpty) continue;
      final parsed = DateTime.tryParse(raw);
      if (parsed == null) continue;
      final diff = ref.difference(DateTime(parsed.year, parsed.month, parsed.day)).inDays;
      if (diff < 0 || diff > 14) continue;
      if (latestReturn == null || parsed.isAfter(latestReturn)) {
        latestReturn = parsed;
        returnedId = id;
      }
    }

    // Лучшая пара друзей и худший конфликт.
    final friendPair = RelationsEngine.bestFriendPair(data, state);
    final conflictPair = RelationsEngine.worstConflictPair(data, state);

    // Игрок с активной целью.
    String? goalPlayerId;
    for (final id in squadIds) {
      if (state.playerGoals[id]?.isActive ?? false) {
        goalPlayerId = id;
        break;
      }
    }

    // Заполняем актёров.
    _actors['star'] = starId;
    _actors['key'] = starId;
    _actors['leader'] = leaderId;
    _actors['captain'] = state.captainId;
    _actors['young'] = youngId;
    _actors['youngster'] = youngId ?? prospectId;
    _actors['prospect'] = prospectId;
    _actors['veteran'] = veteranId;
    _actors['striker'] = strikerId;
    _actors['contract'] = contractId;
    _actors['unhappy'] = unhappyId;
    _actors['injured'] = injuredId;
    _actors['tired'] = tiredId;
    _actors['starTransfer'] = starTransferId;
    _actors['milestone'] = milestoneId;
    _actors['returned'] = returnedId;
    _actors['friendA'] = friendPair?[0];
    _actors['friendB'] = friendPair?[1];
    _actors['conflictA'] = conflictPair?[0];
    _actors['conflictB'] = conflictPair?[1];
    _actors['goalPlayer'] = goalPlayerId ?? unhappyId ?? starId;
    for (final type in PersonaArchetype.values) {
      _actors['persona_${type.name}'] = firstOf(type);
    }
    _actors['rebel'] = firstOf(PersonaArchetype.rebel);
    _actors['showman'] = firstOf(PersonaArchetype.showman);
    _actors['professional'] = firstOf(PersonaArchetype.professional);
    _actors['mentor'] = firstOf(PersonaArchetype.mentor);
    _actors['patriot'] = firstOf(PersonaArchetype.patriot);
    _actors['mercenary'] = firstOf(PersonaArchetype.mercenary);
    _actors['joker'] = firstOf(PersonaArchetype.joker);
    _actors['leaderArchetype'] = firstOf(PersonaArchetype.leader);
    String? goalkeeperId;
    for (final id in squadIds) {
      if (squadPlayers[id]!.primaryPosition == 'GK') {
        goalkeeperId = id;
        break;
      }
    }
    _actors['goalkeeper'] = goalkeeperId;
    _actors['careerPlayer'] = state.playerCareer?.playerId;

    // Слоты игроков.
    slots['player'] = _name(starId, 'игрок команды');
    slots['captain'] = _name(leaderId, 'капитан');
    slots['youngster'] = _name(youngId, 'молодой игрок');
    slots['veteran'] = _name(veteranId, 'ветеран');
    slots['striker'] = _name(strikerId, 'форвард');
    slots['prospect'] = _name(prospectId, 'воспитанник академии');
    slots['milestonePlayer'] = _name(milestoneId, 'игрок команды');
    slots['milestone'] = milestoneText;
    slots['returnedPlayer'] = _name(returnedId, 'игрок команды');
    slots['transferPlayer'] = _name(starTransferId, 'ключевой игрок');
    slots['contractPlayer'] = _name(contractId, 'игрок команды');
    slots['amount'] = formatEuroShort(max(500000, (starId == null ? 5 : (squadPlayers[starId]?.overall ?? 70)) * 350000));
    if (prospectId != null) {
      slots['age'] = '${data.playerById(prospectId)?.age ?? 18}';
      slots['potential'] = '${data.playerById(prospectId)?.potential ?? 70}';
    } else {
      slots['age'] = '18';
      slots['potential'] = '70';
    }
    if (starTransferId != null) {
      final p = squadPlayers[starTransferId];
      if (p != null) {
        slots['askPrice'] = formatEuroShort(max(1000000, p.overall * 600000));
      }
    } else {
      slots['askPrice'] = formatEuroShort(5000000);
    }

    // ФЛАГИ.
    final month = date.month;
    final day = date.day;
    flags['season_start'] = month == 7 && day <= 10;
    flags['preseason'] = month == 7;
    flags['preseason_start'] = month == 7 && day <= 20;
    flags['player_mode'] = state.mode == CareerMode.player;
    flags['window_open'] = TransferCalendar.isOpen(date);
    flags['window_closed'] = !TransferCalendar.isOpen(date);
    flags['deadline_week'] = (month == 8 && day >= 24) || (month == 1 && day >= 25);
    flags['match_today'] = daysToNext != null && daysToNext == 0;
    flags['match_soon'] = daysToNext != null && daysToNext >= 0 && daysToNext <= 3;
    flags['derby_week'] = derbyNext && daysToNext != null && daysToNext >= 0 && daysToNext <= 7;
    flags['derby_next'] = derbyNext;
    flags['next_home'] = next != null && next.homeClubId == clubId;
    flags['end_of_season'] = month == 5 && day >= 15;
    flags['season_end_approaching'] = month == 5;
    flags['cup_month'] = const {9, 10, 11, 2, 3, 4}.contains(month);
    flags['autumn_or_spring'] = const {9, 10, 11, 2, 3, 4}.contains(month);

    flags['matches_1'] = matchesPlayed >= 1;
    flags['matches_5'] = matchesPlayed >= 5;
    flags['matches_10'] = matchesPlayed >= 10;
    flags['matches_15'] = matchesPlayed >= 15;
    flags['matches_20'] = matchesPlayed >= 20;

    flags['win_streak_2'] = winStreak >= 2;
    flags['win_streak_3'] = winStreak >= 3;
    flags['loss_streak_2'] = lossStreak >= 2;
    flags['loss_streak_3'] = lossStreak >= 3;
    flags['winless_4'] = winlessStreak >= 4;
    flags['unbeaten_3'] = unbeatenStreak >= 3;
    flags['unbeaten_5'] = unbeatenStreak >= 5;
    if (recent.isNotEmpty) {
      final last = recent.first;
      flags['big_win_last'] = last.outcome == 'W' && last.margin >= 3;
      flags['heavy_loss_last'] = last.outcome == 'L' && last.margin <= -3;
      flags['last_win'] = last.outcome == 'W';
      flags['last_loss'] = last.outcome == 'L';
    }

    if (leaguePosition != null && tableSize > 0) {
      final pos = leaguePosition!;
      flags['top_3'] = pos <= 3;
      flags['top_half'] = pos <= (tableSize + 1) ~/ 2;
      flags['bottom_3'] = pos > tableSize - 3;
      flags['relegation_zone'] = pos > tableSize - 3;
      flags['title_contender'] = pos <= 3 && matchesPlayed >= 15;
      flags['promotion_zone'] = (league?.tier ?? 1) >= 2 && pos <= 4;
      flags['relegation_battle'] = pos > tableSize - 6 && matchesPlayed >= 15 && (league?.tier ?? 1) == 1;
    }
    flags['tier2'] = (league?.tier ?? 1) >= 2;

    flags['board_low'] = state.boardConfidence <= 40;
    flags['board_high'] = state.boardConfidence >= 70;
    flags['board_critical'] = state.boardConfidence <= 30;
    flags['fans_low'] = state.fanMood <= 40;
    flags['fans_high'] = state.fanMood >= 70;
    flags['media_pressure_high'] = state.mediaMemory.pressure >= 50;

    flags['low_morale_squad'] = moraleCount > 0 && avgMorale < 50;
    flags['high_morale_squad'] = moraleCount > 0 && avgMorale > 68;
    flags['injury_crisis'] = injured >= 3;
    flags['injuries_any'] = injured >= 1;
    flags['many_youth'] = youthIds.length >= 2;
    flags['has_star'] = starId != null && (squadPlayers[starId]?.overall ?? 0) >= 82;
    flags['has_veteran'] = veteranId != null && veteranAge >= 33;
    flags['has_youngster'] = youngId != null;
    flags['has_captain'] = state.captainId != null && squadPlayers.containsKey(state.captainId);
    flags['no_captain'] = !flags['has_captain']!;
    flags['has_conflict_pair'] = conflictPair != null;
    flags['has_friend_pair'] = friendPair != null;
    flags['has_unhappy_player'] = unhappyId != null;
    flags['has_tired_star'] = tiredId != null;
    flags['has_contract_expiring'] = contractId != null;
    flags['has_milestone'] = milestoneId != null;
    flags['has_injury_return'] = returnedId != null;
    flags['has_transfer_rumor'] = starTransferId != null;
    flags['has_academy_prospect'] = prospectId != null;
    flags['has_transfer_interest'] = offerPlayers.isNotEmpty || rumorPlayers.isNotEmpty;

    final clubStateNow = clubState;
    final budget = clubStateNow?.transferBudgetEur ?? 0;
    flags['budget_low'] = budget < 2000000;
    flags['budget_high'] = budget > 30000000;
    flags['has_installments'] = state.transferInstallments.isNotEmpty;

    flags['goal_minutes'] = state.playerGoals.values.any((g) => g.isActive && g.type == PlayerGoalType.minutes);
    flags['goal_contract'] = state.playerGoals.values.any((g) => g.isActive && g.type == PlayerGoalType.contract);
    flags['goal_captaincy'] = state.playerGoals.values.any((g) => g.isActive && g.type == PlayerGoalType.captaincy);
    flags['goal_goals'] = state.playerGoals.values.any((g) => g.isActive && g.type == PlayerGoalType.goals);
    flags['goal_recovery'] = state.playerGoals.values.any((g) => g.isActive && g.type == PlayerGoalType.recovery);
    flags['goal_mentor'] = state.playerGoals.values.any((g) => g.isActive && g.type == PlayerGoalType.mentor);
    flags['goal_trophy'] = state.playerGoals.values.any((g) => g.isActive && g.type == PlayerGoalType.trophy);
    flags['goals_active'] = state.playerGoals.values.any((g) => g.isActive);

    // Совместимость со старыми условиями (на случай ссылок из новых шаблонов).
    flags['dressing_room_meeting'] = lossStreak >= 2 || winlessStreak >= 4;
    flags['fan_protest'] = winlessStreak >= 4 || state.fanMood <= 35;
    flags['academy_graduate_impresses'] = prospectId != null;
    flags['star_requests_rest'] = tiredId != null;
    flags['star_transfer_rumor'] = starTransferId != null;
    flags['milestone_player'] = milestoneId != null;
    flags['injury_return'] = returnedId != null;
  }

  void _buildEmpty() {
    flags['has_captain'] = false;
    flags['no_captain'] = false;
    for (final key in const ['star', 'young', 'veteran', 'striker', 'prospect', 'unhappy', 'tired']) {
      _actors[key] = null;
    }
  }

  static String _goalsWord(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'гол';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'гола';
    return 'голов';
  }
}
