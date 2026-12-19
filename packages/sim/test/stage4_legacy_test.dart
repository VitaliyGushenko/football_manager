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

GameData _loadData(Directory root) {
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
    honoursJson: _readJson(root, 'assets/data/honours.json'),
  );
}

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer(GameData data, {String clubId = arsenalId, int seed = 41}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Арсен',
        coachNationality: 'Россия',
        coachAge: 36,
        careerSeed: seed,
      );

  test('этап 4: honours.json покрывает все 214 клубов и проходит валидацию', () {
    final honoursJson = _readJson(_projectRoot(), 'assets/data/honours.json');
    expect(honoursJson['sources'], isA<Map>());
    expect(baseData.baselineHonours.length, baseData.clubs.length);
    expect(baseData.clubs.length, 236);
    final catalogIds = TrophyEngine.catalog(baseData).map((comp) => comp.id).toSet();
    for (final club in baseData.clubs) {
      final honours = baseData.baselineHonours[club.id];
      expect(honours, isNotNull, reason: club.id);
      expect(honours!.isNotEmpty, isTrue, reason: club.id);
      for (final entry in honours.entries) {
        expect(catalogIds, contains(entry.key), reason: '${club.id}: ${entry.key}');
        expect(entry.value, greaterThan(0), reason: '${club.id}: ${entry.key}');
      }
    }
    expect(baseData.baselineHonours[arsenalId]!['league:eng_premier'], 13);
    expect(baseData.baselineHonours[arsenalId]!['cup:eng_fa'], 14);
    expect(baseData.baselineHonours['club:eng_liverpool']!['league:eng_premier'], 20);
  });

  test('этап 4: детализация трофея — годы побед, финалы и пополнение из архива', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final history = TrophyEngine.history(data, state, arsenalId, 'cup:eng_fa');
    expect(history.wins, 14);
    expect(history.winYears, hasLength(14));
    expect(history.winYears.toSet().length, 14);
    expect(history.finalYears.length, history.finals);
    expect(history.finalYears.length, greaterThanOrEqualTo(history.wins));
    for (var i = 1; i < history.winYears.length; i++) {
      expect(history.winYears[i], greaterThanOrEqualTo(history.winYears[i - 1]));
    }
    expect(history.winYears.every((year) => year >= 1800 && year <= 2026), isTrue);

    // Добавляем архив сезона с победой в Кубке Англии.
    state.seasonHistory.add(SeasonArchive(
      season: '2025/26',
      userClubId: arsenalId,
      userClubName: 'Arsenal',
      userLeagueId: 'league:eng_premier',
      userFinalPosition: 2,
      competitions: {
        'cup:eng_fa': const ArchivedCompetition(
          competitionId: 'cup:eng_fa',
          name: 'Кубок Англии',
          kind: 'cup',
          winnerClubId: arsenalId,
          winnerClubName: 'Arsenal',
        ),
      },
    ));
    final updated = TrophyEngine.history(data, state, arsenalId, 'cup:eng_fa');
    expect(updated.wins, 15);
    expect(updated.winYears, contains(2026));
    expect(updated.finals, greaterThanOrEqualTo(15));
  });

  test('этап 4: наследие тренера — карьера, титулы, зал славы и достижения', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final empty = CoachLegacyEngine.build(data, state);
    expect(empty.coachName, 'Арсен');
    expect(empty.clubsManaged, contains('Arsenal'));
    expect(empty.titles, 0);
    expect(empty.hallOfFame, isFalse);
    expect(empty.achievements.firstWhere((a) => a.id == 'first_match').unlocked, isFalse);

    state.seasonHistory.add(SeasonArchive(
      season: '2025/26',
      userClubId: arsenalId,
      userClubName: 'Arsenal',
      userLeagueId: 'league:eng_premier',
      userFinalPosition: 1,
      competitions: {
        'league:eng_premier': const ArchivedCompetition(
          competitionId: 'league:eng_premier',
          name: 'Английская Премьер-лига',
          kind: 'league',
          winnerClubId: arsenalId,
          winnerClubName: 'Arsenal',
          standings: [
            ArchivedStanding(
              clubId: arsenalId,
              position: 1,
              played: 38,
              won: 26,
              drawn: 8,
              lost: 4,
              goalsFor: 80,
              goalsAgainst: 30,
              points: 86,
            ),
          ],
        ),
        'cup:eng_fa': const ArchivedCompetition(
          competitionId: 'cup:eng_fa',
          name: 'Кубок Англии',
          kind: 'cup',
          winnerClubId: arsenalId,
          winnerClubName: 'Arsenal',
        ),
      },
    ));
    state.seasonHistory.add(const SeasonArchive(
      season: '2024/25',
      userClubId: 'club:eng_liverpool',
      userClubName: 'Liverpool',
      userLeagueId: 'league:eng_premier',
      userFinalPosition: 2,
      competitions: {
        'league:eng_premier': ArchivedCompetition(
          competitionId: 'league:eng_premier',
          name: 'Английская Премьер-лига',
          kind: 'league',
          winnerClubId: 'club:eng_liverpool',
          winnerClubName: 'Liverpool',
          standings: [
            ArchivedStanding(
              clubId: 'club:eng_liverpool',
              position: 2,
              played: 38,
              won: 24,
              drawn: 10,
              lost: 4,
              goalsFor: 78,
              goalsAgainst: 32,
              points: 82,
            ),
          ],
        ),
      },
    ));
    state.coachReputation = 70;
    final legacy = CoachLegacyEngine.build(data, state);
    expect(legacy.completedSeasons, 2);
    expect(legacy.seasonsManaged, 3);
    expect(legacy.clubsManaged, containsAll(['Arsenal', 'Liverpool']));
    expect(legacy.matches, 76);
    expect(legacy.wins, 50);
    expect(legacy.draws, 18);
    expect(legacy.losses, 8);
    expect(legacy.titles, 3);
    expect(legacy.leagueTitles, 2);
    expect(legacy.cupTitles, 1);
    expect(legacy.bestFinish, 1);
    expect(legacy.trophies, hasLength(3));
    expect(legacy.achievements.firstWhere((a) => a.id == 'first_match').unlocked, isTrue);
    expect(legacy.achievements.firstWhere((a) => a.id == 'league_champion').unlocked, isTrue);
    expect(legacy.achievements.firstWhere((a) => a.id == 'fifty_matches').unlocked, isTrue);
    expect(legacy.achievements.firstWhere((a) => a.id == 'top4').unlocked, isTrue);
    expect(legacy.legacyScore, greaterThan(0));
    expect(legacy.hallOfFame, isFalse);
    // Зал славы: 5 завершённых сезонов, 3+ титула и репутация 65+.
    for (var i = 0; i < 3; i++) {
      state.seasonHistory.add(SeasonArchive(
        season: '${2021 + i}/${22 + i}',
        competitions: const {},
        userClubId: arsenalId,
        userClubName: 'Arsenal',
        userLeagueId: 'league:eng_premier',
        userFinalPosition: 3,
      ));
    }
    final hof = CoachLegacyEngine.build(data, state);
    expect(hof.hallOfFame, isTrue);
  });

  test('этап 4: рекорды клуба — лучшая победа, поражение, бомбардир и место', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    state.matchSummaries['fixture:rec1'] = const MatchSummary(
      fixtureId: 'fixture:rec1',
      competitionId: 'league:eng_premier',
      date: '2025-08-17',
      homeClubId: arsenalId,
      awayClubId: 'club:eng_chelsea',
      homeScore: 5,
      awayScore: 0,
    );
    state.matchSummaries['fixture:rec2'] = const MatchSummary(
      fixtureId: 'fixture:rec2',
      competitionId: 'league:eng_premier',
      date: '2025-08-24',
      homeClubId: 'club:eng_liverpool',
      awayClubId: arsenalId,
      homeScore: 3,
      awayScore: 0,
    );
    final scorer = data.playersOfClub(arsenalId).first;
    state.players[scorer.id]!.goals = 9;
    state.seasonHistory.add(SeasonArchive(
      season: '2024/25',
      userClubId: arsenalId,
      userClubName: 'Arsenal',
      userLeagueId: 'league:eng_premier',
      userFinalPosition: 3,
      competitions: {
        'league:eng_premier': const ArchivedCompetition(
          competitionId: 'league:eng_premier',
          name: 'Английская Премьер-лига',
          kind: 'league',
          standings: [
            ArchivedStanding(
              clubId: arsenalId,
              position: 3,
              played: 38,
              won: 22,
              drawn: 8,
              lost: 8,
              goalsFor: 70,
              goalsAgainst: 40,
              points: 74,
            ),
          ],
        ),
      },
    ));
    final records = ClubRecordsEngine.build(data, state, arsenalId);
    expect(records.titles, 27);
    expect(records.bestFinish, 3);
    expect(records.bestFinishSeason, '2024/25');
    expect(records.biggestWin, isNotNull);
    expect(records.biggestWin!.scoreline, '5:0');
    expect(records.biggestWin!.opponentName, 'Chelsea');
    expect(records.biggestDefeat, isNotNull);
    expect(records.biggestDefeat!.scoreline, '0:3');
    expect(records.topScorerName, scorer.shortName);
    expect(records.topScorerGoals, 9);
  });
}
