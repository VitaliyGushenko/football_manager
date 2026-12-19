import 'dart:math';

import 'fixture.dart';
import 'hash.dart';

/// Национальный кубок: однораундовый плей-офф среди клубов указанных лиг.
class CupCompetition {
  const CupCompetition({
    required this.id,
    required this.name,
    required this.shortName,
    required this.country,
    required this.leagueIds,
  });

  final String id;
  final String name;
  final String shortName;
  final String country;
  final List<String> leagueIds;
}

const List<CupCompetition> cupCompetitions = [
  CupCompetition(
    id: 'cup:eng_fa',
    name: 'Кубок Англии',
    shortName: 'Кубок Англии',
    country: 'Англия',
    leagueIds: ['league:eng_premier', 'league:eng_championship'],
  ),
  CupCompetition(
    id: 'cup:esp_copa',
    name: 'Кубок Испании',
    shortName: 'Кубок Испании',
    country: 'Испания',
    leagueIds: ['league:esp_la_liga', 'league:esp_la_liga_2'],
  ),
  CupCompetition(
    id: 'cup:ger_pokal',
    name: 'Кубок Германии',
    shortName: 'Кубок Германии',
    country: 'Германия',
    leagueIds: ['league:ger_bundesliga'],
  ),
  CupCompetition(
    id: 'cup:fra_coupe',
    name: 'Кубок Франции',
    shortName: 'Кубок Франции',
    country: 'Франция',
    leagueIds: ['league:fra_ligue_1'],
  ),
  CupCompetition(
    id: 'cup:ita_coppa',
    name: 'Кубок Италии',
    shortName: 'Кубок Италии',
    country: 'Италия',
    leagueIds: ['league:ita_serie_a'],
  ),
  CupCompetition(
    id: 'cup:por_taca',
    name: 'Кубок Португалии',
    shortName: 'Кубок Португалии',
    country: 'Португалия',
    leagueIds: ['league:por_primeira'],
  ),
  CupCompetition(
    id: 'cup:ned_knvb',
    name: 'Кубок Нидерландов',
    shortName: 'Кубок Нидерландов',
    country: 'Нидерланды',
    leagueIds: ['league:ned_eredivisie'],
  ),
  CupCompetition(
    id: 'cup:bel_cup',
    name: 'Кубок Бельгии',
    shortName: 'Кубок Бельгии',
    country: 'Бельгия',
    leagueIds: ['league:bel_pro_league'],
  ),
  CupCompetition(
    id: 'cup:tur_cup',
    name: 'Кубок Турции',
    shortName: 'Кубок Турции',
    country: 'Турция',
    leagueIds: ['league:tur_super_lig'],
  ),
  CupCompetition(
    id: 'cup:aut_cup',
    name: 'Кубок Австрии',
    shortName: 'Кубок Австрии',
    country: 'Австрия',
    leagueIds: ['league:aut_bundesliga'],
  ),
  CupCompetition(
    id: 'cup:sco_cup',
    name: 'Кубок Шотландии',
    shortName: 'Кубок Шотландии',
    country: 'Шотландия',
    leagueIds: ['league:sco_premiership'],
  ),
];

CupCompetition? cupCompetitionById(String id) {
  for (final cup in cupCompetitions) {
    if (cup.id == id) return cup;
  }
  return null;
}

CupCompetition? cupCompetitionForLeague(String leagueId) {
  for (final cup in cupCompetitions) {
    if (cup.leagueIds.contains(leagueId)) return cup;
  }
  return null;
}

bool isCupId(String id) => id.startsWith('cup:');

/// Чистая логика сетки национального кубка: даты раундов и генерация пар.
class CupBracket {
  const CupBracket._();

  static bool isPowerOfTwo(int value) => value > 0 && (value & (value - 1)) == 0;

  /// Наибольшая степень двойки, не превышающая [n].
  static int targetBracket(int n) {
    var target = 1;
    while (target * 2 <= n) {
      target *= 2;
    }
    return target;
  }

  /// Число матчей предварительного раунда (n - target).
  static int preliminaryMatches(int n) => n - targetBracket(n);

  static int totalRounds(int n) {
    final target = targetBracket(n);
    var mainRounds = 0;
    var t = target;
    while (t > 1) {
      t ~/= 2;
      mainRounds++;
    }
    return mainRounds + (preliminaryMatches(n) > 0 ? 1 : 0);
  }

  /// Подпись раунда: предварительный раунд, 1/16, 1/8, 1/4, 1/2, финал.
  static String roundLabel(int round, int clubCount) {
    final prelim = preliminaryMatches(clubCount);
    if (prelim > 0 && round == 1) return 'Предварительный раунд';
    final mainIndex = round - (prelim > 0 ? 1 : 0);
    final teams = targetBracket(clubCount) >> (mainIndex - 1);
    switch (teams) {
      case 64:
        return '1/32 финала';
      case 32:
        return '1/16 финала';
      case 16:
        return '1/8 финала';
      case 8:
        return '1/4 финала';
      case 4:
        return '1/2 финала';
      case 2:
        return 'Финал';
      default:
        return 'Раунд $round';
    }
  }

  static int startYearFromSeason(String season) {
    final parsed = int.tryParse(season.split('/').first);
    return parsed ?? 2025;
  }

  /// Даты раундов равномерно распределены с 20 сентября по 10 мая.
  static DateTime roundDate(int startYear, int round, int totalRounds) {
    final start = DateTime(startYear, 9, 20);
    final end = DateTime(startYear + 1, 5, 10);
    if (totalRounds <= 1) return start;
    final spanDays = end.difference(start).inDays;
    final offset = (spanDays * (round - 1) / (totalRounds - 1)).round();
    return start.add(Duration(days: offset));
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _seasonCode(String season) => season.replaceAll('/', '');

  static List<String> participatingClubs({
    required CupCompetition cup,
    required Map<String, List<String>> leagueClubs,
    required Map<String, int> reputation,
  }) {
    final seen = <String>{};
    final result = <String>[];
    for (final leagueId in cup.leagueIds) {
      for (final clubId in leagueClubs[leagueId] ?? const <String>[]) {
        if (seen.add(clubId)) result.add(clubId);
      }
    }
    return result;
  }

  /// Пары первого раунда: в предварительном раунде играют самые слабые клубы.
  static List<Fixture> initialFixtures({
    required CupCompetition cup,
    required Map<String, List<String>> leagueClubs,
    required Map<String, int> reputation,
    required String season,
    Set<String> blockedDates = const {},
    int seed = 0,
  }) {
    final clubs = participatingClubs(cup: cup, leagueClubs: leagueClubs, reputation: reputation);
    final n = clubs.length;
    if (n < 4) return const [];
    final startYear = startYearFromSeason(season);
    final totalRounds = totalRoundsFor(n);
    final prelim = preliminaryMatches(n);
    final rng = Random(stableHash('cup_init|${cup.id}|$season|$seed'));

    final List<String> participants;
    if (prelim > 0) {
      final ordered = List<String>.of(clubs)
        ..sort((a, b) {
          final byRep = (reputation[a] ?? 50).compareTo(reputation[b] ?? 50);
          if (byRep != 0) return byRep;
          return a.compareTo(b);
        });
      participants = ordered.take(prelim * 2).toList();
    } else {
      participants = List<String>.of(clubs);
    }
    participants.shuffle(rng);
    return _pairFixtures(
      cup: cup,
      participants: participants,
      round: 1,
      clubCount: n,
      totalRounds: totalRounds,
      startYear: startYear,
      season: season,
      reputation: reputation,
      blockedDates: blockedDates,
    );
  }

  /// Пары следующего раунда по списку участников (победители + прошедшие по сетке).
  static List<Fixture> nextRoundFixtures({
    required CupCompetition cup,
    required List<String> participants,
    required int round,
    required int clubCount,
    required String season,
    required Map<String, int> reputation,
    Set<String> blockedDates = const {},
    int seed = 0,
  }) {
    if (participants.length < 2) return const [];
    final startYear = startYearFromSeason(season);
    final totalRounds = totalRoundsFor(clubCount);
    final ordered = List<String>.of(participants)
      ..sort((a, b) => stableHash('cup_draw|${cup.id}|$season|$round|$seed|$a')
          .compareTo(stableHash('cup_draw|${cup.id}|$season|$round|$seed|$b')));
    return _pairFixtures(
      cup: cup,
      participants: ordered,
      round: round,
      clubCount: clubCount,
      totalRounds: totalRounds,
      startYear: startYear,
      season: season,
      reputation: reputation,
      blockedDates: blockedDates,
    );
  }

  static int totalRoundsFor(int clubCount) => totalRounds(clubCount);

  static List<Fixture> _pairFixtures({
    required CupCompetition cup,
    required List<String> participants,
    required int round,
    required int clubCount,
    required int totalRounds,
    required int startYear,
    required String season,
    required Map<String, int> reputation,
    required Set<String> blockedDates,
  }) {
    // Кубковые матчи не ставим на день, когда у клубов уже есть матчи лиги.
    var dateTime = roundDate(startYear, round, totalRounds);
    for (var shift = 0; shift < 60 && blockedDates.contains(_iso(dateTime)); shift++) {
      dateTime = dateTime.add(const Duration(days: 1));
    }
    final date = _iso(dateTime);
    final label = roundLabel(round, clubCount);
    final fixtures = <Fixture>[];
    var index = 1;
    for (var i = 0; i + 1 < participants.length; i += 2) {
      final a = participants[i];
      final b = participants[i + 1];
      final repA = reputation[a] ?? 50;
      final repB = reputation[b] ?? 50;
      // Хозяин — клуб с меньшей репутацией (кубковая специфика), при равенстве — первый в паре.
      final home = repA < repB ? a : (repB < repA ? b : a);
      final away = home == a ? b : a;
      fixtures.add(Fixture(
        id: 'fixture:${cup.id.replaceFirst('cup:', 'cup_')}_${_seasonCode(season)}_r${round}_${index.toString().padLeft(3, '0')}',
        leagueId: cup.id,
        season: season,
        round: round,
        roundLabel: label,
        date: date,
        time: '20:00',
        homeClubId: home,
        awayClubId: away,
        status: 'scheduled',
        homeScore: null,
        awayScore: null,
      ));
      index++;
    }
    return fixtures;
  }
}
