import 'dart:math';

import '../models/career_state.dart';
import '../models/club.dart';
import '../models/club_strategy.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/league.dart';
import 'club_strategy_engine.dart';
import 'league_table.dart';
import 'youth_engine.dart';

class _PyramidClubSeed {
  const _PyramidClubSeed(this.name, this.city, this.capacity);

  final String name;
  final String city;
  final int capacity;
}

/// Клубы-представители нижних дивизионов по странам. Это не полные составы
/// лиг, а пул «претендентов»: в каждой стране 3 клуба, которые обмениваются
/// с нижней частью таблицы (третий дивизион для Англии/Испании, второй — для
/// остальных 9 стран). Так чемпионаты перестают быть закрытыми, а мир
/// получает повышения и понижения в каждом из 11 чемпионатов.
class PyramidEngine {
  const PyramidEngine._();

  static const Map<String, List<_PyramidClubSeed>> _seeds = {
    'GER': [
      _PyramidClubSeed('FC Schalke 04', 'Gelsenkirchen', 62271),
      _PyramidClubSeed('Hertha BSC', 'Berlin', 74667),
      _PyramidClubSeed('1. FC Nürnberg', 'Nürnberg', 50000),
    ],
    'FRA': [
      _PyramidClubSeed('AS Saint-Étienne', 'Saint-Étienne', 41965),
      _PyramidClubSeed('FC Girondins de Bordeaux', 'Bordeaux', 42115),
      _PyramidClubSeed('SM Caen', 'Caen', 21215),
    ],
    'ITA': [
      _PyramidClubSeed('UC Sampdoria', 'Genoa', 33205),
      _PyramidClubSeed('Palermo FC', 'Palermo', 36349),
      _PyramidClubSeed('Spezia Calcio', 'La Spezia', 10336),
    ],
    'POR': [
      _PyramidClubSeed('Boavista FC', 'Porto', 28263),
      _PyramidClubSeed('FC Penafiel', 'Penafiel', 5200),
      _PyramidClubSeed('CD Feirense', 'Santa Maria da Feira', 4500),
    ],
    'NED': [
      _PyramidClubSeed('Willem II', 'Tilburg', 14500),
      _PyramidClubSeed('Roda JC Kerkrade', 'Kerkrade', 19979),
      _PyramidClubSeed('FC Dordrecht', 'Dordrecht', 4500),
    ],
    'BEL': [
      _PyramidClubSeed('Beerschot VA', 'Antwerp', 12500),
      _PyramidClubSeed('Lommel SK', 'Lommel', 8000),
      _PyramidClubSeed('RFC Seraing', 'Seraing', 8200),
    ],
    'TUR': [
      _PyramidClubSeed('Bursaspor', 'Bursa', 43361),
      _PyramidClubSeed('MKE Ankaragücü', 'Ankara', 20897),
      _PyramidClubSeed('Altay SK', 'Izmir', 15000),
    ],
    'AUT': [
      _PyramidClubSeed('First Vienna FC', 'Vienna', 6800),
      _PyramidClubSeed('SV Horn', 'Horn', 4500),
      _PyramidClubSeed('Floridsdorfer AC', 'Vienna', 4200),
    ],
    'SCO': [
      _PyramidClubSeed('Dunfermline Athletic', 'Dunfermline', 11480),
      _PyramidClubSeed('Partick Thistle', 'Glasgow', 10200),
      _PyramidClubSeed('Ayr United', 'Ayr', 10185),
    ],
    'ENG': [
      _PyramidClubSeed('Bolton Wanderers', 'Bolton', 28723),
      _PyramidClubSeed('Wigan Athletic', 'Wigan', 25138),
      _PyramidClubSeed('Reading FC', 'Reading', 24161),
    ],
    'ESP': [
      _PyramidClubSeed('Deportivo La Coruña', 'A Coruña', 32660),
      _PyramidClubSeed('Sporting de Gijón', 'Gijón', 29029),
      _PyramidClubSeed('Málaga CF', 'Málaga', 30044),
    ],
  };

  static const Set<String> _poolStyles = {'balanced', 'possession', 'counter'};

  static bool isPoolClub(String clubId) => clubId.startsWith('club:pyramid_');

  /// Клуб пула, который сейчас не входит ни в одну лигу: он существует только
  /// как кандидат на повышение и не должен участвовать в экономике, трансферах,
  /// академиях и развитии состава, пока не поднимется в дивизион.
  static bool isDormantPoolClub(GameData data, String clubId) {
    if (!isPoolClub(clubId)) return false;
    for (final league in data.leagues) {
      if (league.clubIds.contains(clubId)) return false;
    }
    return true;
  }

  /// Включает обмен с нижним дивизионом для всех лиг: 3 вверх / 3 вниз.
  /// Для вторых дивизионов Англии и Испании появляется вылет в третий.
  static void normalizeLeagues(GameData data) {
    final byCountry = <String, List<League>>{};
    for (final league in data.leagues) {
      byCountry.putIfAbsent(league.country, () => <League>[]).add(league);
    }
    for (final leagues in byCountry.values) {
      leagues.sort((a, b) => a.tier.compareTo(b.tier));
      final top = leagues.first;
      if (top.relegationSpots < 3) top.relegationSpots = 3;
      if (leagues.length >= 2) {
        final lower = leagues[1];
        if (lower.promotionSpots < 3) lower.promotionSpots = 3;
        if (lower.relegationSpots < 3) lower.relegationSpots = 3;
      }
    }
  }

  /// Создаёт клубы нижних дивизионов и их составы при первом межсезонье.
  /// Повторный вызов безопасен: существующие клубы пула не дублируются.
  static void ensurePool(GameData data, CareerState state) {
    if (data.clubs.any((club) => isPoolClub(club.id))) return;
    final seasonCode = state.season.replaceAll('/', '');
    for (final entry in _seeds.entries) {
      final country = entry.key;
      final leagues = data.leagues.where((league) => league.country == country).toList()
        ..sort((a, b) => a.tier.compareTo(b.tier));
      if (leagues.isEmpty) continue;
      final top = leagues.first;
      final targetLeague = leagues.length >= 2 ? leagues[1] : top;
      final rep = _median(targetLeague.clubIds.map((id) => data.clubById(id)?.reputation ?? 50).toList());
      final baseRep = (leagues.length >= 2 ? rep - 4 : rep - 8).clamp(38, 72);
      final overall = _leagueTop11Average(data, targetLeague.id) - (leagues.length >= 2 ? 4 : 7);
      for (var i = 0; i < entry.value.length; i++) {
        final seed = entry.value[i];
        final clubId = 'club:pyramid_${country.toLowerCase()}_${i + 1}';
        final rng = Random(_stableInt('pyramid|$clubId|$seasonCode|${state.careerSeed}'));
        final formation = formationNames[rng.nextInt(formationNames.length)];
        final style = _poolStyles.toList()[rng.nextInt(_poolStyles.length)];
        Club buildClub(int wageBudget) => Club(
              id: clubId,
              name: seed.name,
              shortName: seed.name,
              country: country,
              leagueId: targetLeague.id,
              city: seed.city,
              stadium: '${seed.city} Arena',
              capacity: seed.capacity,
              colors: const ClubColors(primary: '#1B5E20', secondary: '#FFFFFF'),
              reputation: baseRep,
              transferBudgetEur: leagues.length >= 2 ? 1500000 : 800000,
              wageBudgetEurPerWeek: wageBudget,
              balanceEur: 1200000,
              squadValueEur: 0,
              wageBillEur: 0,
              squadOverall: 0,
              badgeAsset: '',
              preferredFormation: formation,
              preferredStyle: style,
              rivalClubIds: const [],
            );
        // Состав генерируем до финальной сборки клуба, чтобы зарплатный бюджет
        // покрывал реальную ведомость новичков дивизиона.
        final provisional = buildClub(100000);
        final squad = YouthEngine.generateSquadForClub(
          club: provisional,
          overall: overall.round().clamp(52, 78),
          season: state.season,
          seed: _stableInt('squad|$clubId|${state.careerSeed}'),
        );
        final wageBill = squad.fold<int>(0, (sum, p) => sum + p.weeklyWageEur);
        final wageBudget = max(100000, (wageBill * 1.2).round());
        final club = buildClub(wageBudget);
        data.registerClub(club);
        state.clubs[club.id] = ClubState(
          transferBudgetEur: club.transferBudgetEur,
          wageBudgetEurPerWeek: club.wageBudgetEurPerWeek,
          balanceEur: club.balanceEur,
        );
        state.clubReputation[club.id] = club.reputation;
        state.clubReputationChange.remove(club.id);
        state.newClubs.add(club);
        for (final player in squad) {
          data.registerPlayer(player, targetLeague.id);
          state.players[player.id] = PlayerState(
            clubId: club.id,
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
            seasonStartOverall: player.overall,
            seasonStartPotential: player.potential,
            seasonStartMarketValueEur: player.marketValueEur,
          );
          state.newPlayers.add(player);
        }
        state.clubStrategies[club.id] = ClubStrategy(
          managerName: '${seed.name.split(' ').first} Тренер',
          managerQuality: (baseRep + rng.nextInt(11) - 5).clamp(38, 85),
          style: style,
          formation: formation,
        );
      }
    }
  }

  /// Повышает из пула и понижает из нижней части таблицы для всех стран.
  /// Вызывается после обычного обмена между соседними дивизионами.
  static void applyMovement({
    required GameData data,
    required CareerState state,
    required Map<String, List<String>> newLeagueClubs,
    required Map<String, List<TableRow>> tables,
    required Set<String> movedIds,
    required List<String> promotedIds,
    required List<String> relegatedIds,
    required Map<String, List<String>> promotedByLeague,
    required Map<String, List<String>> relegatedByLeague,
    required List<String> departedFromLeagueLines,
  }) {
    final byCountry = <String, List<League>>{};
    for (final league in data.leagues) {
      byCountry.putIfAbsent(league.country, () => <League>[]).add(league);
    }
    final seasonKey = state.season;
    for (final entry in byCountry.entries) {
      final country = entry.key;
      final leagues = entry.value..sort((a, b) => a.tier.compareTo(b.tier));
      if (leagues.isEmpty) continue;
      final top = leagues.first;
      final hasLower = leagues.length >= 2;
      final lower = hasLower ? leagues[1] : null;
      final poolLeague = lower ?? top;

      if (!hasLower) {
        // Один дивизион в датасете: нижняя часть таблицы меняется с пулом.
        final table = tables[top.id];
        if (table == null || table.isEmpty) continue;
        final spots = min(top.relegationSpots, 3);
        if (spots <= 0) continue;
        final relegated = table
            .sublist(max(0, table.length - spots))
            .map((row) => row.clubId)
            .where((id) => !movedIds.contains(id))
            .toList(growable: false);
        final promoted = _pickPromoted(data, state, country, spots, seasonKey, movedIds);
        if (promoted.isEmpty || relegated.isEmpty) continue;
        _swapInLeague(
          data: data,
          newLeagueClubs: newLeagueClubs,
          leagueId: top.id,
          relegated: relegated,
          promoted: promoted,
          poolLeagueId: poolLeague.id,
          movedIds: movedIds,
          promotedIds: promotedIds,
          relegatedIds: relegatedIds,
          promotedByLeague: promotedByLeague,
          relegatedByLeague: relegatedByLeague,
          departedFromLeagueLines: departedFromLeagueLines,
        );
      } else {
        // Второй дивизион: нижняя часть таблицы вылетает в пул третьего.
        final table = tables[lower!.id];
        if (table == null || table.isEmpty) continue;
        final spots = min(lower.relegationSpots, 3);
        if (spots <= 0) continue;
        final relegated = table
            .sublist(max(0, table.length - spots))
            .map((row) => row.clubId)
            .where((id) => !movedIds.contains(id))
            .toList(growable: false);
        final promoted = _pickPromoted(data, state, country, spots, seasonKey, movedIds);
        if (promoted.isEmpty || relegated.isEmpty) continue;
        _swapInLeague(
          data: data,
          newLeagueClubs: newLeagueClubs,
          leagueId: lower.id,
          relegated: relegated,
          promoted: promoted,
          poolLeagueId: poolLeague.id,
          movedIds: movedIds,
          promotedIds: promotedIds,
          relegatedIds: relegatedIds,
          promotedByLeague: promotedByLeague,
          relegatedByLeague: relegatedByLeague,
          departedFromLeagueLines: departedFromLeagueLines,
        );
      }
    }
    // Все клубы пула, не попавшие в лиги, числятся за нижним дивизионом своей
    // страны (для прогноза доходов и трансферных нужд).
    for (final club in data.clubs) {
      if (!isPoolClub(club.id)) continue;
      final inLeague = newLeagueClubs.values.any((ids) => ids.contains(club.id));
      if (inLeague) continue;
      final leagues = data.leagues.where((league) => league.country == club.country).toList()
        ..sort((a, b) => a.tier.compareTo(b.tier));
      if (leagues.isNotEmpty) {
        club.leagueId = (leagues.length >= 2 ? leagues[1] : leagues.first).id;
      }
    }
    for (final entry in newLeagueClubs.entries) {
      entry.value.sort((a, b) => _clubName(data, a).compareTo(_clubName(data, b)));
    }
    ClubStrategyEngine.ensure(data, state);
  }

  static void _swapInLeague({
    required GameData data,
    required Map<String, List<String>> newLeagueClubs,
    required String leagueId,
    required List<String> relegated,
    required List<String> promoted,
    required String poolLeagueId,
    required Set<String> movedIds,
    required List<String> promotedIds,
    required List<String> relegatedIds,
    required Map<String, List<String>> promotedByLeague,
    required Map<String, List<String>> relegatedByLeague,
    required List<String> departedFromLeagueLines,
  }) {
    final current = newLeagueClubs[leagueId] ?? <String>[];
    final updated = [
      ...current.where((id) => !relegated.contains(id)),
      ...promoted,
    ];
    newLeagueClubs[leagueId] = updated;
    movedIds.addAll(relegated);
    movedIds.addAll(promoted);
    promotedIds.addAll(promoted);
    relegatedIds.addAll(relegated);
    promotedByLeague.putIfAbsent(leagueId, () => <String>[]).addAll(promoted);
    relegatedByLeague.putIfAbsent('out:$leagueId', () => <String>[]).addAll(relegated);
    for (final id in relegated) {
      final club = data.clubById(id);
      if (club != null) club.leagueId = poolLeagueId;
    }
    final leagueName = data.leagueById(leagueId)?.name ?? leagueId;
    departedFromLeagueLines.add(
      '$leagueName покинули: ${relegated.map((id) => _clubName(data, id)).join(', ')}.',
    );
  }

  /// Выбирает сильнейших клубов пула страны, ещё не входящих в лиги.
  static List<String> _pickPromoted(
    GameData data,
    CareerState state,
    String country,
    int count,
    String season,
    Set<String> movedIds,
  ) {
    final inLeague = <String>{
      for (final league in data.leagues) ...league.clubIds,
    };
    final pool = data.clubs
        .where((club) =>
            isPoolClub(club.id) &&
            club.country == country &&
            !inLeague.contains(club.id) &&
            !movedIds.contains(club.id))
        .toList();
    pool.sort((a, b) {
      final strengthA = _clubStrength(data, state, a.id);
      final strengthB = _clubStrength(data, state, b.id);
      final byStrength = strengthB.compareTo(strengthA);
      if (byStrength != 0) return byStrength;
      final tieA = _stableInt('pool_tie|${a.id}|$season|${state.careerSeed}');
      final tieB = _stableInt('pool_tie|${b.id}|$season|${state.careerSeed}');
      return tieA.compareTo(tieB);
    });
    return pool.take(count).map((club) => club.id).toList(growable: false);
  }

  static double _clubStrength(GameData data, CareerState state, String clubId) {
    final overalls = <int>[];
    for (final p in data.playersOfClub(clubId)) {
      final ps = state.players[p.id];
      if (ps == null || ps.clubId != clubId) continue;
      overalls.add(p.overall);
    }
    overalls.sort((a, b) => b.compareTo(a));
    final top = overalls.take(11).toList(growable: false);
    if (top.isEmpty) return 50;
    return top.fold<int>(0, (sum, value) => sum + value) / top.length;
  }

  static double _leagueTop11Average(GameData data, String leagueId) {
    final league = data.leagueById(leagueId);
    if (league == null) return 70;
    final values = <double>[];
    for (final clubId in league.clubIds) {
      final players = data.playersOfClub(clubId).map((p) => p.overall).toList()
        ..sort((a, b) => b.compareTo(a));
      final top = players.take(11).toList(growable: false);
      if (top.isNotEmpty) {
        values.add(top.fold<int>(0, (sum, v) => sum + v) / top.length);
      }
    }
    if (values.isEmpty) return 70;
    return values.reduce((a, b) => a + b) / values.length;
  }

  static int _median(List<int> values) {
    if (values.isEmpty) return 60;
    final sorted = List<int>.of(values)..sort();
    return sorted[sorted.length ~/ 2];
  }

  static String _clubName(GameData data, String id) => data.clubById(id)?.name ?? id;

  static int _stableInt(String input) {
    var hash = 0x811c9dc5;
    for (final code in input.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }
}
