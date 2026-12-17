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
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';
  const premierId = 'league:eng_premier';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer(GameData data) => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 3,
      );

  test('статистика по соревнованиям и сводки матчей согласованы с итогами и переживают сохранение', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final targetDate = DateTime(2025, 9, 15);
    var guard = 0;
    while (state.date.isBefore(targetDate) && guard < 120) {
      CareerEngine.advanceOneDay(data, state);
      guard++;
    }
    expect(state.matchSummaries, isNotEmpty);
    expect(state.matchSummaries.length, state.results.length);

    // Каждая сводка соответствует счёту матча.
    for (final summary in state.matchSummaries.values) {
      final homeGoals = summary.goals.where((goal) => goal.clubId == summary.homeClubId).length;
      final awayGoals = summary.goals.where((goal) => goal.clubId == summary.awayClubId).length;
      expect(homeGoals, summary.homeScore, reason: summary.fixtureId);
      expect(awayGoals, summary.awayScore, reason: summary.fixtureId);
      expect(summary.competitionId, isNotEmpty);
    }

    // Суммы по соревнованиям совпадают с суммарной статистикой игрока.
    var checkedPlayers = 0;
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.appearances == 0 && ps.goals == 0 && ps.assists == 0 && ps.ratingCount == 0) continue;
      var apps = 0;
      var starts = 0;
      var minutes = 0;
      var goals = 0;
      var assists = 0;
      var reds = 0;
      var yellows = 0;
      var ratingCount = 0;
      var ratingSum = 0.0;
      for (final line in ps.competitionStats.values) {
        apps += line.appearances;
        starts += line.starts;
        minutes += line.minutes;
        goals += line.goals;
        assists += line.assists;
        reds += line.redCards;
        yellows += line.yellowCards;
        ratingCount += line.ratingCount;
        ratingSum += line.ratingSum;
      }
      expect(apps, ps.appearances, reason: '${entry.key} appearances');
      expect(starts, ps.starts, reason: '${entry.key} starts');
      expect(minutes, ps.minutesPlayed, reason: '${entry.key} minutes');
      expect(goals, ps.goals, reason: '${entry.key} goals');
      expect(assists, ps.assists, reason: '${entry.key} assists');
      expect(reds, ps.redCards, reason: '${entry.key} red cards');
      expect(ratingCount, ps.ratingCount, reason: '${entry.key} ratingCount');
      expect((ratingSum - ps.ratingSum).abs() < 1e-6, isTrue, reason: '${entry.key} ratingSum');
      // Жёлтые в суммарной статистике обнуляются при дисквалификации (каждые 5).
      expect(yellows >= ps.yellowCards && (yellows - ps.yellowCards) % 5 == 0, isTrue, reason: '${entry.key} yellow');
      checkedPlayers++;
    }
    expect(checkedPlayers, greaterThan(100));

    // Бомбардиры лиги: сортировка и совпадение с разбивкой по соревнованию.
    final premierScorers = StatisticsEngine.topScorers(data, state, competitionId: premierId, limit: 10);
    expect(premierScorers, isNotEmpty);
    for (var i = 1; i < premierScorers.length; i++) {
      expect(premierScorers[i - 1].goals >= premierScorers[i].goals, isTrue);
    }
    final top = premierScorers.first;
    final topLine = StatisticsEngine.statLine(state, top.playerId, premierId)!;
    expect(top.goals, topLine.goals);
    expect(top.assists, topLine.assists);
    final log = StatisticsEngine.playerMatchLog(data, state, top.playerId, competitionId: premierId);
    expect(log.fold<int>(0, (sum, entry) => sum + entry.goals), topLine.goals);
    final logAssists = log.fold<int>(0, (sum, entry) => sum + entry.assists);
    expect(logAssists, topLine.assists);

    final premierAssists = StatisticsEngine.topAssists(data, state, competitionId: premierId, limit: 10);
    expect(premierAssists, isNotEmpty);
    for (var i = 1; i < premierAssists.length; i++) {
      expect(premierAssists[i - 1].assists >= premierAssists[i].assists, isTrue);
    }

    // Статистика клуба.
    final clubStats = StatisticsEngine.clubSeasonStats(data, state, arsenalId);
    final clubPlayers = StatisticsEngine.clubPlayerStats(data, state, arsenalId);
    expect(clubPlayers, isNotEmpty);
    expect(clubStats.players, greaterThanOrEqualTo(11));
    expect(clubStats.goals, greaterThan(0));
    expect(clubStats.appearances, greaterThan(0));

    // Сохранение/загрузка.
    final encoded = SaveCodec.encode(state);
    final restored = SaveCodec.decode(encoded);
    expect(restored.matchSummaries.length, state.matchSummaries.length);
    final sampleSummary = state.matchSummaries.values.first;
    final restoredSummary = restored.matchSummaries[sampleSummary.fixtureId]!;
    expect(restoredSummary.homeScore, sampleSummary.homeScore);
    expect(restoredSummary.awayScore, sampleSummary.awayScore);
    expect(restoredSummary.goals.length, sampleSummary.goals.length);
    expect(restoredSummary.cards.length, sampleSummary.cards.length);
    expect(restoredSummary.competitionId, sampleSummary.competitionId);
    final restoredTopLine = StatisticsEngine.statLine(restored, top.playerId, premierId)!;
    expect(restoredTopLine.goals, topLine.goals);
    expect(restoredTopLine.assists, topLine.assists);
    expect(restoredTopLine.appearances, topLine.appearances);
    expect(restoredTopLine.minutes, topLine.minutes);
    expect((restoredTopLine.ratingSum - topLine.ratingSum).abs() < 1e-6, isTrue);

    // Старый сейв v15 без новых полей читается с пустыми значениями.
    final raw = (jsonDecode(encoded) as Map).cast<String, dynamic>();
    raw['schemaVersion'] = 15;
    raw.remove('matchSummaries');
    raw.remove('seasonHistory');
    raw.remove('boardConfidenceLog');
    for (final player in (raw['players'] as Map).values) {
      if (player is Map) player.remove('competitionStats');
    }
    final legacy = SaveCodec.decodeMap(raw);
    expect(legacy.matchSummaries, isEmpty);
    expect(legacy.seasonHistory, isEmpty);
    expect(legacy.boardConfidenceLog, isEmpty);
    expect(legacy.players.values.every((ps) => ps.competitionStats.isEmpty), isTrue);
  });

  test('архив сезона сохраняет итоги, статистика обнуляется и архив переживает сохранение', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final finished = CareerEngine.advanceToEndOfSeason(data, state);
    expect(finished.seasonFinished, isTrue);

    final topBefore = StatisticsEngine.topScorers(data, state, competitionId: premierId, limit: 1).first;
    final summariesBefore = state.matchSummaries.length;
    expect(summariesBefore, greaterThan(3000));
    expect(state.players.values.where((ps) => ps.competitionStats.isNotEmpty).length, greaterThan(100));

    final transition = SeasonEngine.startNextSeason(data, state);
    expect(transition.success, isTrue, reason: transition.message);
    expect(state.seasonHistory, hasLength(1));
    final archive = state.seasonHistory.single;
    expect(archive.season, '2025/26');
    expect(archive.competitions, hasLength(12 + 11 + 3));

    final premier = archive.competition(premierId)!;
    expect(premier.kind, 'league');
    expect(premier.standings, hasLength(20));
    expect(premier.winnerClubId, isNotNull);
    expect(premier.winnerClubId, premier.standings.first.clubId);
    expect(premier.topScorers, isNotEmpty);
    expect(premier.topScorers.first.playerId, topBefore.playerId);
    expect(premier.topScorers.first.goals, topBefore.goals);
    expect(premier.topScorers.length, lessThanOrEqualTo(ArchiveEngine.topListSize));
    expect(premier.topAssists, isNotEmpty);

    final cup = archive.competition('cup:eng_fa')!;
    expect(cup.kind, 'cup');
    expect(cup.winnerClubId, isNotNull);
    final euro = archive.competition('euro:ucl')!;
    expect(euro.kind, 'euro');
    expect(euro.winnerClubId, isNotNull);
    expect(euro.standings, isNotEmpty);
    expect(euro.topScorers, isNotEmpty);

    expect(archive.awards.topScorerId, isNotNull);
    expect(archive.awards.playerOfSeasonId, isNotNull);
    expect(archive.userClubId, arsenalId);
    expect(archive.userFinalPosition, inInclusiveRange(1, 20));

    // После старта нового сезона статистика и сводки обнулены.
    expect(state.matchSummaries, isEmpty);
    expect(state.results, isEmpty);
    expect(state.players.values.every((ps) => ps.competitionStats.isEmpty), isTrue);
    expect(state.players.values.every((ps) => ps.goals == 0 && ps.assists == 0 && ps.appearances == 0), isTrue);

    // Архив переживает сохранение/загрузку.
    final restored = SaveCodec.decode(SaveCodec.encode(state));
    expect(restored.seasonHistory, hasLength(1));
    final restoredArchive = restored.seasonHistory.single;
    expect(restoredArchive.season, '2025/26');
    expect(restoredArchive.competition(premierId)!.topScorers.first.playerId, topBefore.playerId);
    expect(restoredArchive.competition(premierId)!.winnerClubId, premier.winnerClubId);
    expect(restoredArchive.competition('cup:eng_fa')!.winnerClubId, cup.winnerClubId);
    expect(restoredArchive.awards.topScorerId, archive.awards.topScorerId);
    expect(restoredArchive.awards.playerOfSeasonId, archive.awards.playerOfSeasonId);
    expect(restoredArchive.userFinalPosition, archive.userFinalPosition);
  });

  test('журнал доверия совета фиксирует изменения с причинами и сохраняется', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final before = state.boardConfidence;
    BoardEngine.adjustConfidence(state, 5, reason: 'Тестовое повышение', date: DateTime(2025, 8, 1));
    expect(state.boardConfidence, before + 5);
    expect(state.boardConfidenceLog, hasLength(1));
    final first = state.boardConfidenceLog.single;
    expect(first.delta, 5);
    expect(first.confidenceAfter, before + 5);
    expect(first.reason, 'Тестовое повышение');
    expect(first.date, '2025-08-01');

    BoardEngine.adjustConfidence(state, 500, reason: 'Ограничение');
    expect(state.boardConfidence, 100);
    expect(state.boardConfidenceLog.last.delta, 100 - (before + 5));
    BoardEngine.adjustConfidence(state, 0, reason: 'Ничего');
    expect(state.boardConfidenceLog, hasLength(2));

    for (var i = 0; i < 60; i++) {
      BoardEngine.adjustConfidence(state, -1, reason: 'Шаг $i');
    }
    expect(state.boardConfidenceLog.length, lessThanOrEqualTo(CareerState.maxBoardConfidenceLog));

    final restored = SaveCodec.decode(SaveCodec.encode(state));
    expect(restored.boardConfidenceLog.length, state.boardConfidenceLog.length);
    expect(restored.boardConfidenceLog.first.reason, state.boardConfidenceLog.first.reason);
    expect(restored.boardConfidenceLog.last.delta, state.boardConfidenceLog.last.delta);
    expect(restored.boardConfidence, state.boardConfidence);
  });
}
