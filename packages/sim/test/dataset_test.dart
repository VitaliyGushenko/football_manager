import 'dart:convert';
import 'dart:io';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

const _expectedLeagueSizes = <String, int>{
  'league:eng_premier': 20,
  'league:eng_championship': 24,
  'league:esp_la_liga': 20,
  'league:esp_la_liga_2': 22,
  'league:ger_bundesliga': 18,
  'league:fra_ligue_1': 18,
  'league:ita_serie_a': 20,
  'league:por_primeira': 18,
  'league:ned_eredivisie': 18,
  'league:bel_pro_league': 16,
  'league:tur_super_lig': 18,
  'league:aut_bundesliga': 12,
  'league:sco_premiership': 12,
};

const _expectedFixtureCounts = <String, int>{
  'league:eng_premier': 380,
  'league:eng_championship': 552,
  'league:esp_la_liga': 380,
  'league:esp_la_liga_2': 462,
  'league:ger_bundesliga': 306,
  'league:fra_ligue_1': 306,
  'league:ita_serie_a': 380,
  'league:por_primeira': 306,
  'league:ned_eredivisie': 306,
  'league:bel_pro_league': 240,
  'league:tur_super_lig': 306,
  'league:aut_bundesliga': 132,
  'league:sco_premiership': 198,
};

Directory _projectRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/assets/data/manifest.json').existsSync()) {
      return dir;
    }
    dir = dir.parent;
  }
  throw StateError('Не найден корень проекта с assets/data/manifest.json');
}

Map<String, dynamic> _readJson(Directory root, String path) {
  final file = File('${root.path}/$path');
  return (jsonDecode(file.readAsStringSync()) as Map).cast<String, dynamic>();
}

void main() {
  late Directory root;
  late GameData data;
  late Map<String, dynamic> manifest;
  late List<Player> allPlayers;
  late List<Fixture> allFixtures;

  setUpAll(() {
    root = _projectRoot();
    manifest = _readJson(root, 'assets/data/manifest.json');
    final files = (manifest['files'] as Map).cast<String, dynamic>();
    final playersFiles = <String, Map<String, dynamic>>{};
    final fixturesFiles = <String, Map<String, dynamic>>{};
    (files['players'] as Map).forEach((key, value) {
      playersFiles[key.toString()] = _readJson(root, value.toString());
    });
    (files['fixtures'] as Map).forEach((key, value) {
      fixturesFiles[key.toString()] = _readJson(root, value.toString());
    });
    data = GameData.fromJson(
      manifest: manifest,
      leaguesJson: _readJson(root, 'assets/data/leagues.json'),
      clubsJson: _readJson(root, 'assets/data/clubs.json'),
      playersJsonByFile: playersFiles,
      fixturesJsonByFile: fixturesFiles,
      freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
    );
    allPlayers = data.playersByLeague.values.expand((list) => list).toList();
    allFixtures = data.fixturesByLeague.values.expand((list) => list).toList();
  });

  test('датасет содержит 13 лиг, 236 клубов и 4254 матча', () {
    expect(data.leagues.length, 13);
    expect(data.clubs.length, 236);
    expect(allFixtures.length, 4254);
    expect(allPlayers.length, (manifest['counts'] as Map)['players']);
    expect(data.datasetVersion, isNotEmpty);
    expect(data.season, '2025/26');
  });

  test('размеры лиг и количество матчей совпадают с сезоном 2025/26', () {
    for (final entry in _expectedLeagueSizes.entries) {
      final league = data.leagueById(entry.key);
      expect(league, isNotNull, reason: entry.key);
      expect(league!.clubIds.length, entry.value, reason: entry.key);
      expect(data.clubsOfLeague(entry.key).length, entry.value, reason: entry.key);
      expect(
        data.fixturesOfLeague(entry.key).length,
        _expectedFixtureCounts[entry.key],
        reason: entry.key,
      );
    }
  });

  test('в каждом клубе 25–30 игроков и покрыты все позиции', () {
    for (final club in data.clubs) {
      final squad = data.playersOfClub(club.id);
      expect(squad.length, inInclusiveRange(25, 30), reason: club.id);
      final groups = <String, int>{};
      for (final player in squad) {
        groups[player.positionGroup] = (groups[player.positionGroup] ?? 0) + 1;
      }
      expect(groups['GK'] ?? 0, greaterThanOrEqualTo(2), reason: '${club.id} GK');
      expect(groups['DEF'] ?? 0, greaterThanOrEqualTo(7), reason: '${club.id} DEF');
      expect(groups['MID'] ?? 0, greaterThanOrEqualTo(7), reason: '${club.id} MID');
      expect(groups['FWD'] ?? 0, greaterThanOrEqualTo(3), reason: '${club.id} FWD');
      expect(squad.map((p) => p.squadNumber).toSet().length, squad.length, reason: '${club.id} numbers');
    }
  });

  test('у игроков корректные атрибуты, рейтинги, стоимость и контракт', () {
    final ids = <String>{};
    for (final player in allPlayers) {
      expect(ids.add(player.id), isTrue, reason: 'дубль ${player.id}');
      expect(player.overall, inInclusiveRange(40, 99), reason: player.id);
      expect(player.potential, greaterThanOrEqualTo(player.overall), reason: player.id);
      expect(player.marketValueEur, greaterThan(0), reason: player.id);
      expect(player.weeklyWageEur, greaterThan(0), reason: player.id);
      expect(RegExp(r'^\d{4}-06-30$').hasMatch(player.contractUntil), isTrue, reason: player.id);
      for (final def in outfieldAttributeDefs) {
        final value = player.attributes[def.key];
        expect(value, isNotNull, reason: '${player.id}: ${def.key}');
        expect(value!, inInclusiveRange(1, 99), reason: '${player.id}: ${def.key}');
      }
      if (player.isGoalkeeper) {
        for (final def in goalkeeperAttributeDefs) {
          final value = player.goalkeeping[def.key];
          expect(value, isNotNull, reason: '${player.id}: ${def.key}');
          expect(value!, inInclusiveRange(1, 99), reason: '${player.id}: ${def.key}');
        }
      }
    }
  });

  test('календарь согласован: каждый клуб играет 2*(N-1) матчей', () {
    for (final league in data.leagues) {
      final fixtures = data.fixturesOfLeague(league.id);
      final n = league.clubIds.length;
      final played = <String, int>{};
      final rounds = <int, int>{};
      for (final fixture in fixtures) {
        expect(league.clubIds, contains(fixture.homeClubId), reason: fixture.id);
        expect(league.clubIds, contains(fixture.awayClubId), reason: fixture.id);
        expect(fixture.homeClubId, isNot(fixture.awayClubId), reason: fixture.id);
        expect(fixture.status, 'scheduled', reason: fixture.id);
        expect(fixture.homeScore, isNull, reason: fixture.id);
        played[fixture.homeClubId] = (played[fixture.homeClubId] ?? 0) + 1;
        played[fixture.awayClubId] = (played[fixture.awayClubId] ?? 0) + 1;
        rounds[fixture.round] = (rounds[fixture.round] ?? 0) + 1;
      }
      final gamesPerClub = league.id == 'league:sco_premiership' ? 33 : 2 * (n - 1);
      for (final clubId in league.clubIds) {
        expect(played[clubId], gamesPerClub, reason: '${league.id} $clubId');
      }
      for (final entry in rounds.entries) {
        expect(entry.value, n ~/ 2, reason: '${league.id} тур ${entry.key}');
      }
    }
  });

  test('ближайший матч ищется по календарю', () {
    final next = data.nextFixture('club:eng_arsenal', DateTime(2025, 7, 1));
    expect(next, isNotNull);
    expect(next!.date.compareTo('2025-08-01'), greaterThanOrEqualTo(0));
    final afterSeason = data.nextFixture('club:eng_arsenal', DateTime(2027, 1, 1));
    expect(afterSeason, isNull);
  });

  test('у клубов заданы эмблемы (или монограмма), у всех игроков — флаги или код страны', () {
    for (final club in data.clubs) {
      expect(club.badgeAsset, startsWith('assets/badges/'), reason: club.id);
      final file = File('${root.path}/${club.badgeAsset}');
      if (file.existsSync()) {
        expect(file.lengthSync(), greaterThan(0), reason: club.id);
      }
    }
    var flagsChecked = 0;
    for (final player in allPlayers) {
      final iso3 = player.nationality.iso3;
      expect(iso3, isNotEmpty, reason: player.id);
      expect(File('${root.path}/assets/flags/$iso3.png').existsSync(), isTrue, reason: '${player.id}: $iso3');
      flagsChecked++;
    }
    expect(flagsChecked, allPlayers.length);
  });

  test('реальные звёзды и клубы на месте', () {
    final mbappe = data.playerById('player:fc26_231747');
    expect(mbappe, isNotNull);
    expect(mbappe!.name, contains('Mbapp'));
    expect(mbappe.overall, greaterThanOrEqualTo(88));
    final arsenal = data.clubById('club:eng_arsenal');
    expect(arsenal, isNotNull);
    expect(arsenal!.squadOverall, greaterThan(75));
    expect(data.playersOfClub(arsenal.id).map((p) => p.name), contains('Declan Rice'));
  });
}
