import 'club.dart';
import 'fixture.dart';
import 'league.dart';
import 'player.dart';

/// Загруженный датасет игры: лиги, клубы, игроки и календарь.
class GameData {
  GameData({
    required this.datasetVersion,
    required this.season,
    required this.leagues,
    required List<Club> clubs,
    required Map<String, List<Player>> playersByLeague,
    required Map<String, List<Fixture>> fixturesByLeague,
    List<Player> freeAgents = const [],
    Map<String, Map<String, int>> baselineHonours = const {},
    bool ownershipMutable = false,
  })  : _ownershipMutable = ownershipMutable,
        clubs = List<Club>.of(clubs),
        baselineHonours = {
          for (final entry in baselineHonours.entries)
            entry.key: Map<String, int>.unmodifiable(Map<String, int>.of(entry.value)),
        },
        playersByLeague = {
          for (final entry in playersByLeague.entries) entry.key: List<Player>.of(entry.value),
        },
        fixturesByLeague = {
          for (final entry in fixturesByLeague.entries) entry.key: List<Fixture>.of(entry.value),
        },
        freeAgents = List<Player>.of(freeAgents) {
    for (final league in leagues) {
      _leaguesById[league.id] = league;
    }
    for (final club in clubs) {
      _clubsById[club.id] = club;
    }
    for (final player in this.freeAgents) {
      _playersById[player.id] = player;
      _freeAgentIds.add(player.id);
    }
    for (final entry in playersByLeague.entries) {
      for (final player in entry.value) {
        _playersById[player.id] = player;
        _leagueListedIds.add(player.id);
        final clubId = player.clubId;
        if (clubId != null) {
          _playersByClub.putIfAbsent(clubId, () => <Player>[]).add(player);
        }
      }
    }
    _indexFixtures();
  }

  final String datasetVersion;
  final String season;
  final List<League> leagues;
  final List<Club> clubs;
  final Map<String, List<Player>> playersByLeague;
  final Map<String, List<Fixture>> fixturesByLeague;
  final List<Player> freeAgents;

  /// Реальная история трофеев клубов (clubId → competitionId → количество)
  /// на момент старта датасета; игровые титулы добавляются поверх неё.
  final Map<String, Map<String, int>> baselineHonours;

  /// Глубокая копия датасета для отдельной карьеры: игроки, клубы и лиги
  /// можно изменять (прогресс, переходы, повышение/понижение), не затрагивая базу.
  GameData cloneForCareer() {
    final clonedPlayersByLeague = <String, List<Player>>{
      for (final entry in playersByLeague.entries)
        entry.key: entry.value.map((p) => p.copy()).toList(growable: false),
    };
    final clonedFreeAgents = freeAgents.map((p) => p.copy()).toList(growable: false);
    final clonedLeagues = leagues.map((l) => l.copy()).toList(growable: false);
    final clonedClubs = clubs.map((c) => c.copy()).toList(growable: false);
    final clonedFixtures = <String, List<Fixture>>{
      for (final entry in fixturesByLeague.entries) entry.key: List<Fixture>.of(entry.value),
    };
    return GameData(
      datasetVersion: datasetVersion,
      season: season,
      leagues: clonedLeagues,
      clubs: clonedClubs,
      playersByLeague: clonedPlayersByLeague,
      fixturesByLeague: clonedFixtures,
      freeAgents: clonedFreeAgents,
      baselineHonours: baselineHonours,
      ownershipMutable: true,
    );
  }

  /// Заменяет календарь текущей карьеры (используется для сезонов 2+).
  void replaceFixtures(Map<String, List<Fixture>> newFixtures) {
    fixturesByLeague
      ..clear()
      ..addAll({
        for (final entry in newFixtures.entries) entry.key: List<Fixture>.of(entry.value),
      });
    _indexFixtures();
  }

  /// Заменяет только указанные лиги/кубки, не трогая остальные календари.
  /// Нужно для сохранений сезона 1, где в `CareerState.fixtures` лежат только кубки.
  void mergeFixtures(Map<String, List<Fixture>> newFixtures) {
    for (final entry in newFixtures.entries) {
      fixturesByLeague[entry.key] = List<Fixture>.of(entry.value);
    }
    _indexFixtures();
  }

  /// Добавляет матчи в существующий турнир (например, следующий раунд кубка).
  void appendFixtures(String leagueId, List<Fixture> fixtures) {
    if (fixtures.isEmpty) return;
    final list = fixturesByLeague.putIfAbsent(leagueId, () => <Fixture>[]);
    list.addAll(fixtures);
    list.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      return a.id.compareTo(b.id);
    });
    _indexFixtures();
  }

  void _indexFixtures() {
    _fixturesByLeagueId.clear();
    _fixturesByClub.clear();
    for (final entry in fixturesByLeague.entries) {
      for (final fixture in entry.value) {
        _fixturesByLeagueId.putIfAbsent(fixture.leagueId, () => <Fixture>[]).add(fixture);
        _fixturesByClub.putIfAbsent(fixture.homeClubId, () => <Fixture>[]).add(fixture);
        _fixturesByClub.putIfAbsent(fixture.awayClubId, () => <Fixture>[]).add(fixture);
      }
    }
  }

  /// Все игроки: участники лиг + свободные агенты.
  List<Player> get allPlayers => [
        for (final list in playersByLeague.values) ...list,
        ...freeAgents,
      ];

  /// Регистрирует новый клуб (например, из нижнего дивизиона), появившийся
  /// по ходу карьеры. При [leagueId] == null клуб не входит в составы лиг.
  void registerClub(Club club, {String? leagueId}) {
    if (_clubsById.containsKey(club.id)) return;
    _clubsById[club.id] = club;
    clubs.add(club);
    if (leagueId != null) {
      club.leagueId = leagueId;
      final league = _leaguesById[leagueId];
      if (league != null && !league.clubIds.contains(club.id)) {
        league.clubIds.add(club.id);
      }
    }
  }

  /// Регистрирует нового игрока (выпускника академии или игрока нижнего
  /// дивизиона), появившегося по ходу карьеры. При [leagueId] == null игрок
  /// попадает в свободные агенты.
  void registerPlayer(Player player, String? leagueId) {
    _playersById[player.id] = player;
    final clubId = player.clubId;
    if (clubId != null) {
      _playersByClub.putIfAbsent(clubId, () => <Player>[]).add(player);
    }
    if (leagueId == null) {
      freeAgents.add(player);
      _freeAgentIds.add(player.id);
    } else {
      playersByLeague.putIfAbsent(leagueId, () => <Player>[]).add(player);
      _leagueListedIds.add(player.id);
    }
  }

  /// Переносит игрока в другой клуб (или в свободные агенты при `null`)
  /// во всех индексах датасета: `clubId`, состав клуба и список свободных
  /// агентов остаются согласованными после трансферов, аренд и освобождений.
  void reassignPlayer(String playerId, String? clubId) {
    // Базовый (не клонированный для карьеры) датасет — общий и неизменяемый:
    // тесты и превью могут переиспользовать его между карьерами. Синхронизация
    // клубной принадлежности выполняется только для клона карьеры.
    if (!_ownershipMutable) return;
    final player = _playersById[playerId];
    if (player == null) return;
    final previous = player.clubId;
    if (previous == clubId) return;
    if (previous != null) {
      final list = _playersByClub[previous];
      if (list != null) {
        list.removeWhere((p) => p.id == playerId);
        if (list.isEmpty) _playersByClub.remove(previous);
      }
    }
    final wasFreeAgent = _freeAgentIds.remove(playerId);
    if (wasFreeAgent) freeAgents.removeWhere((p) => p.id == playerId);
    player.clubId = clubId;
    if (clubId != null) {
      _playersByClub.putIfAbsent(clubId, () => <Player>[]).add(player);
      if (wasFreeAgent) {
        // Игрок из пула свободных агентов должен остаться в allPlayers:
        // переносим его в список лиги клуба (или оставляем в пуле, если клуб
        // ещё не привязан к лиге).
        final leagueId = _clubsById[clubId]?.leagueId;
        if (leagueId != null) {
          final leaguePlayers = playersByLeague.putIfAbsent(leagueId, () => <Player>[]);
          if (_leagueListedIds.add(playerId)) leaguePlayers.add(player);
        } else {
          freeAgents.add(player);
          _freeAgentIds.add(playerId);
        }
      }
    } else {
      // Игрок из лиги остаётся в списке своей лиги (allPlayers его видит);
      // если его там нет — возвращаем в пул свободных агентов.
      if (!_leagueListedIds.contains(playerId) && _freeAgentIds.add(playerId)) {
        freeAgents.add(player);
      }
    }
  }

  /// Удаляет завершившего карьеру игрока из всех индексов датасета.
  void removePlayer(String playerId) {
    final player = _playersById.remove(playerId);
    if (player == null) return;
    final clubId = player.clubId;
    if (clubId != null) {
      final list = _playersByClub[clubId];
      if (list != null) {
        list.removeWhere((p) => p.id == playerId);
        if (list.isEmpty) _playersByClub.remove(clubId);
      }
    }
    freeAgents.removeWhere((p) => p.id == playerId);
    _freeAgentIds.remove(playerId);
    _leagueListedIds.remove(playerId);
    for (final list in playersByLeague.values) {
      list.removeWhere((p) => p.id == playerId);
    }
  }

  final bool _ownershipMutable;
  final Set<String> _freeAgentIds = {};
  final Set<String> _leagueListedIds = {};
  final Map<String, League> _leaguesById = {};
  final Map<String, Club> _clubsById = {};
  final Map<String, Player> _playersById = {};
  final Map<String, List<Player>> _playersByClub = {};
  final Map<String, List<Fixture>> _fixturesByLeagueId = {};
  final Map<String, List<Fixture>> _fixturesByClub = {};

  static GameData fromJson({
    required Map<String, dynamic> manifest,
    required Map<String, dynamic> leaguesJson,
    required Map<String, dynamic> clubsJson,
    required Map<String, Map<String, dynamic>> playersJsonByFile,
    required Map<String, Map<String, dynamic>> fixturesJsonByFile,
    Map<String, dynamic>? freeAgentsJson,
    Map<String, dynamic>? honoursJson,
  }) {
    final leagues = ((leaguesJson['leagues'] as List?) ?? const [])
        .map((e) => League.fromJson((e as Map).cast<String, dynamic>()))
        .toList(growable: false);
    final clubs = ((clubsJson['clubs'] as List?) ?? const [])
        .map((e) => Club.fromJson((e as Map).cast<String, dynamic>()))
        .toList(growable: false);

    final playersByLeague = <String, List<Player>>{};
    for (final entry in playersJsonByFile.entries) {
      final leagueId = entry.value['leagueId'] as String? ?? entry.key;
      final players = ((entry.value['players'] as List?) ?? const [])
          .map((e) => Player.fromJson((e as Map).cast<String, dynamic>()))
          .toList(growable: false);
      playersByLeague[leagueId] = players;
    }

    final fixturesByLeague = <String, List<Fixture>>{};
    for (final entry in fixturesJsonByFile.entries) {
      final leagueId = entry.value['leagueId'] as String? ?? entry.key;
      final fixtures = ((entry.value['fixtures'] as List?) ?? const [])
          .map((e) => Fixture.fromJson((e as Map).cast<String, dynamic>()))
          .toList(growable: false);
      fixturesByLeague[leagueId] = fixtures;
    }

    final baselineHonours = <String, Map<String, int>>{};
    final clubsHonours = honoursJson?['clubs'];
    if (clubsHonours is Map) {
      for (final clubEntry in clubsHonours.entries) {
        final rawCompetitions = clubEntry.value;
        if (rawCompetitions is! Map) continue;
        final counts = <String, int>{};
        for (final compEntry in rawCompetitions.entries) {
          final value = compEntry.value;
          if (value is num && value > 0) {
            counts[compEntry.key.toString()] = value.toInt();
          }
        }
        if (counts.isNotEmpty) {
          baselineHonours[clubEntry.key.toString()] = counts;
        }
      }
    }

    final freeAgents = ((freeAgentsJson?['players'] as List?) ?? const [])
        .map((e) => Player.fromJson((e as Map).cast<String, dynamic>()))
        .toList(growable: false);

    return GameData(
      datasetVersion: manifest['datasetVersion'] as String? ?? 'unknown',
      season: manifest['season'] as String? ?? '',
      leagues: leagues,
      clubs: clubs,
      playersByLeague: playersByLeague,
      fixturesByLeague: fixturesByLeague,
      freeAgents: freeAgents,
      baselineHonours: baselineHonours,
    );
  }

  League? leagueById(String id) => _leaguesById[id];
  Club? clubById(String id) => _clubsById[id];
  Player? playerById(String id) => _playersById[id];

  List<Club> clubsOfLeague(String leagueId) {
    final league = _leaguesById[leagueId];
    if (league == null) return const [];
    return [
      for (final id in league.clubIds)
        if (_clubsById[id] != null) _clubsById[id]!,
    ];
  }

  List<Player> playersOfClub(String clubId) =>
      List.unmodifiable(_playersByClub[clubId] ?? const <Player>[]);

  List<Player> playersOfLeague(String leagueId) =>
      List.unmodifiable(playersByLeague[leagueId] ?? const <Player>[]);

  List<Fixture> fixturesOfLeague(String leagueId) =>
      List.unmodifiable(_fixturesByLeagueId[leagueId] ?? const <Fixture>[]);

  List<Fixture> fixturesOfClub(String clubId) =>
      List.unmodifiable(_fixturesByClub[clubId] ?? const <Fixture>[]);

  /// Ближайший матч клуба начиная с даты [from] (включительно).
  Fixture? nextFixture(String clubId, DateTime from) {
    final date = _dateOnly(from);
    Fixture? best;
    for (final fixture in _fixturesByClub[clubId] ?? const <Fixture>[]) {
      if (fixture.isPlayed) continue;
      final fixtureDate = DateTime.tryParse(fixture.date);
      if (fixtureDate == null || fixtureDate.isBefore(date)) continue;
      if (best == null || fixtureDate.isBefore(DateTime.parse(best.date))) {
        best = fixture;
      }
    }
    return best;
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}
