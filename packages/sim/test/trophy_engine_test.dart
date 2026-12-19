import 'dart:convert';
import 'dart:io';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

Directory _projectRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/assets/data/manifest.json').existsSync()) return dir;
    dir = dir.parent;
  }
  throw StateError('Не найден корень проекта');
}

Map<String, dynamic> _readJson(Directory root, String path) =>
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();

GameData _loadData(Directory root, {bool withHonours = true}) {
  final manifest = _readJson(root, 'assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((key, value) => playersFiles[key.toString()] = _readJson(root, value.toString()));
  (files['fixtures'] as Map).forEach((key, value) => fixturesFiles[key.toString()] = _readJson(root, value.toString()));
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
    honoursJson: withHonours ? _readJson(root, 'assets/data/honours.json') : null,
  );
}

Fixture _cupFinalFixture(CupCompetition cup, String season, String home, String away, String date) => Fixture(
      id: 'final:${cup.id}:$season',
      leagueId: cup.id,
      season: season,
      round: 99,
      roundLabel: 'Финал',
      date: date,
      time: '20:00',
      homeClubId: home,
      awayClubId: away,
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );

void main() {
  late GameData baseData;

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  test('реальная база трофеев загружается и содержит известные клубы', () {
    expect(baseData.baselineHonours, isNotEmpty);
    expect(baseData.baselineHonours['club:eng_liverpool']?['league:eng_premier'], 20);
    expect(baseData.baselineHonours['club:esp_real_madrid']?['euro:ucl'], 15);
    expect(baseData.baselineHonours['club:ger_fc_bayern_munchen']?['league:ger_bundesliga'], 33);
    expect(baseData.baselineHonours['club:ita_juventus']?['league:ita_serie_a'], 36);
    expect(baseData.baselineHonours['club:eng_arsenal']?['cup:eng_fa'], 14);
    final catalog = TrophyEngine.catalog(baseData);
    expect(catalog.length, 27);
    for (final comp in catalog) {
      expect(TrophyEngine.trophyAssetPath(comp.id), startsWith('assets/trophies/'));
    }
    // История титулов заполнена для всех 214 клубов.
    expect(baseData.baselineHonours.length, baseData.clubs.length);
    for (final club in baseData.clubs) {
      final honours = baseData.baselineHonours[club.id];
      expect(honours, isNotNull, reason: club.id);
      expect(honours!.isNotEmpty, isTrue, reason: club.id);
      expect(honours.values.every((value) => value > 0), isTrue, reason: club.id);
    }
  });

  test('каталог клуба содержит только его трофеи, включая национальные кубки', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 11,
    );
    final catalogIds = TrophyEngine.catalog(data).map((comp) => comp.id).toSet();
    for (final honours in data.baselineHonours.values) {
      for (final competitionId in honours.keys) {
        expect(catalogIds, contains(competitionId));
      }
    }
    expect(
      TrophyEngine.clubCatalog(data, state, 'club:eng_arsenal').map((comp) => comp.id).toList(),
      ['league:eng_premier', 'cup:eng_fa'],
    );
    expect(
      TrophyEngine.clubCatalog(data, state, 'club:eng_crystal_palace').map((comp) => comp.id).toList(),
      ['cup:eng_fa'],
    );
    expect(TrophyEngine.clubCatalog(data, state, ''), isEmpty);
  });

  test('победа в национальном кубке появляется в каталоге клуба без базовой истории', () {
    final data = baseData.cloneForCareer();
    final club = data.clubs.first;
    final opponent = data.clubs.firstWhere((item) => item.id != club.id);
    // Имитируем клуб без базовой истории: запись отсутствует в honours.
    data.baselineHonours.remove(club.id);
    final state = CareerState.create(
      data: data,
      clubId: club.id,
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 12,
    );
    final cup = cupCompetitionById('cup:eng_fa')!;
    final fixture = _cupFinalFixture(cup, state.season, club.id, opponent.id, '2026-05-20');
    data.appendFixtures(cup.id, [fixture]);
    state.results[fixture.id] = CupEngine.recordResult(data, state, fixture, 1, 0);

    expect(
      TrophyEngine.clubCatalog(data, state, club.id).map((comp) => comp.id),
      contains('cup:eng_fa'),
    );
  });

  test('победа в кубке добавляет трофей и новость с порядковым номером', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 5,
    );
    expect(TrophyEngine.clubHonours(data, state, 'club:eng_arsenal')['cup:eng_fa'], 14);
    final cup = cupCompetitionById('cup:eng_fa')!;
    final fixture = _cupFinalFixture(cup, state.season, 'club:eng_arsenal', 'club:eng_chelsea', '2026-05-20');
    data.appendFixtures(cup.id, [fixture]);
    final result = CupEngine.recordResult(data, state, fixture, 2, 1);
    state.results[fixture.id] = result;

    final honours = TrophyEngine.clubHonours(data, state, 'club:eng_arsenal');
    expect(honours['cup:eng_fa'], 15);
    expect(TrophyEngine.currentSeasonHonours(data, state, 'club:eng_arsenal'), contains('cup:eng_fa'));
    final trophyArticle = state.newsFeed.firstWhere((a) => a.category == 'trophy');
    expect(trophyArticle.headline, contains('15-й трофей'));
    expect(trophyArticle.body, contains('Трофейная комната пополнилась'));
    expect(TrophyEngine.ordinalRu(15), '15-й');
    expect(TrophyEngine.ordinalRu(2), '2-й');
  });

  test('чемпионство в лиге и архив сезона пополняют трофейную комнату', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 6,
    );
    CareerEngine.advanceToEndOfSeason(data, state);
    final transition = SeasonEngine.startNextSeason(data, state);
    expect(transition.success, isTrue, reason: transition.message);
    expect(state.seasonHistory, isNotEmpty);
    final archive = state.seasonHistory.last;
    final championId = archive.competitions['league:eng_premier']?.winnerClubId;
    expect(championId, isNotNull);
    final honoursAfter = TrophyEngine.clubHonours(data, state, championId!);
    expect(honoursAfter['league:eng_premier'], greaterThanOrEqualTo(1));
    expect(state.newsFeed.any((a) => a.category == 'trophy'), isTrue);
    expect(
      state.newsFeed.where((a) => a.category == 'trophy').any((a) => a.headline.contains('титул чемпиона')),
      isTrue,
    );
    expect(TrophyEngine.coachHonours(data, state), greaterThanOrEqualTo(0));
  });
}
