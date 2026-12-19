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
  (files['players'] as Map).forEach((key, value) {
    playersFiles[key.toString()] = _readJson(root, value.toString());
  });
  (files['fixtures'] as Map).forEach((key, value) {
    fixturesFiles[key.toString()] = _readJson(root, value.toString());
  });
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  late Directory root;
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';
  const premierId = 'league:eng_premier';

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  CareerState newCareer(GameData data, {String clubId = arsenalId}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 1,
      );

  int attributeSum(Player player) => player.attributes.values.fold<int>(0, (sum, value) => sum + value);

  Player findProspect(GameData data, {required bool Function(Club club) clubFilter, int maxAge = 21, int minGap = 5}) {
    for (final club in data.clubs) {
      if (!clubFilter(club)) continue;
      for (final player in data.playersOfClub(club.id)) {
        if (player.age <= maxAge && player.potential - player.overall >= minGap) return player;
      }
    }
    throw StateError('Не найден подходящий игрок');
  }

  void seedStats(CareerState state, Player player, {required int matches, double rating = 7.8, int goals = 12, int assists = 4}) {
    final ps = state.players[player.id]!;
    ps.appearances = matches;
    ps.starts = matches;
    ps.minutesPlayed = matches * 90;
    ps.goals = goals;
    ps.assists = assists;
    ps.ratingSum = rating * matches;
    ps.ratingCount = matches;
    state.clubState(ps.clubId!)!.matchesPlayed = matches;
  }

  test('статистика всех игроков учитывается в матчах ИИ и пользователя', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);

    final result = CareerEngine.advanceToNextUserMatch(data, state);
    final report = result.userMatch!;
    expect(report.homeClubId == arsenalId || report.awayClubId == arsenalId, isTrue);

    final starters = report.homeClubId == arsenalId ? report.homeLineup : report.awayLineup;
    var squadMinutes = 0;
    for (final id in starters) {
      final ps = state.players[id]!;
      expect(ps.appearances, 1);
      expect(ps.starts, 1);
      expect(ps.minutesPlayed, inInclusiveRange(1, 90));
      expect(ps.ratingCount, 1);
      expect(ps.averageRating, inInclusiveRange(4.5, 9.9));
      squadMinutes += ps.minutesPlayed;
    }
    expect(squadMinutes, inInclusiveRange(700, 990));
    expect(state.clubState(arsenalId)!.matchesPlayed, 1);

    // Матчи ИИ на предыдущих днях тоже учтены в статистике обоих клубов.
    Fixture? aiFixture;
    for (final fixtures in data.fixturesByLeague.values) {
      for (final fixture in fixtures) {
        if (!state.results.containsKey(fixture.id)) continue;
        if (fixture.homeClubId == state.clubId || fixture.awayClubId == state.clubId) continue;
        aiFixture = fixture;
        break;
      }
      if (aiFixture != null) break;
    }
    expect(aiFixture, isNotNull);
    for (final clubId in [aiFixture!.homeClubId, aiFixture.awayClubId]) {
      final players = data.playersOfClub(clubId);
      final appeared = players.where((p) => state.players[p.id]!.appearances > 0).toList();
      expect(appeared.length, greaterThanOrEqualTo(11), reason: clubId);
      for (final player in appeared) {
        final ps = state.players[player.id]!;
        expect(
          ps.minutesPlayed,
          inInclusiveRange(1, 90 * ps.appearances),
          reason: player.id,
        );
        expect(ps.ratingCount, ps.appearances, reason: player.id);
        expect(ps.averageRating, inInclusiveRange(4.5, 9.9), reason: player.id);
      }
      expect(state.clubState(clubId)!.matchesPlayed, greaterThanOrEqualTo(1), reason: clubId);
    }

    // Голы в статистике игроков совпадают с голами в протоколах матчей.
    var matchGoals = 0;
    for (final res in state.results.values) {
      matchGoals += res.homeScore + res.awayScore;
    }
    var playerGoals = 0;
    var assists = 0;
    for (final ps in state.players.values) {
      playerGoals += ps.goals;
      assists += ps.assists;
    }
    expect(playerGoals, matchGoals);
    expect(assists, lessThanOrEqualTo(playerGoals));
  });

  test('развитие ИИ: своя лига оценивается каждую неделю, остальные — раз в месяц', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);

    final plPlayer = findProspect(
      data,
      clubFilter: (club) => club.leagueId == premierId && club.id != arsenalId,
    );
    final laLigaPlayer = findProspect(data, clubFilter: (club) => club.leagueId == 'league:esp_la_liga');
    seedStats(state, plPlayer, matches: 20);
    seedStats(state, laLigaPlayer, matches: 20);

    final plBefore = (plPlayer.overall, attributeSum(plPlayer), plPlayer.potential);
    final laLigaBefore = (laLigaPlayer.overall, attributeSum(laLigaPlayer), laLigaPlayer.potential);
    final plState = state.players[plPlayer.id]!;
    final laLigaState = state.players[laLigaPlayer.id]!;

    // 12 недель подряд: развивается только своя лига.
    for (var week = 0; week < 12; week++) {
      ProgressionEngine.weekly(data, state, DateTime(2025, 9, 1).add(Duration(days: 7 * week)));
    }
    expect(plState.trainingProgress, greaterThan(0));
    expect(
      plPlayer.overall > plBefore.$1 || attributeSum(plPlayer) > plBefore.$2,
      isTrue,
      reason: 'Игрок АПЛ должен развиваться при недельной оценке',
    );
    expect(plPlayer.overall, lessThanOrEqualTo(plPlayer.potential));
    expect(plState.minutesPlayed, 1800, reason: 'Оценка не должна менять статистику');
    expect(state.playerDevelopment[plPlayer.id], isNotNull);
    expect(state.playerDevelopment[plPlayer.id]!.attributes, plPlayer.attributes);

    // Игрок Ла Лиги при недельных оценках не тронут.
    expect(laLigaState.trainingProgress, 0);
    expect(laLigaState.trainingAttributeGains, 0);
    expect(laLigaPlayer.overall, laLigaBefore.$1);
    expect(attributeSum(laLigaPlayer), laLigaBefore.$2);
    expect(data.playerById(plPlayer.id)!.attributes, plPlayer.attributes);

    // Месячные оценки не трогают свою лигу, но развивают остальные.
    final plProgressBeforeMonthly = plState.trainingProgress;
    final plAttrsBeforeMonthly = attributeSum(plPlayer);
    for (var month = 0; month < 6; month++) {
      ProgressionEngine.monthly(data, state, DateTime(2025, 10, 1).add(Duration(days: 31 * month)));
    }
    expect(plState.trainingProgress, plProgressBeforeMonthly);
    expect(attributeSum(plPlayer), plAttrsBeforeMonthly);
    expect(
      laLigaPlayer.overall > laLigaBefore.$1 || attributeSum(laLigaPlayer) > laLigaBefore.$2,
      isTrue,
      reason: 'Игрок Ла Лиги должен развиваться при месячной оценке',
    );
    expect(laLigaPlayer.overall, lessThanOrEqualTo(laLigaPlayer.potential));
    expect(laLigaState.minutesPlayed, 1800);
    expect(state.playerDevelopment[laLigaPlayer.id]!.attributes, laLigaPlayer.attributes);
  });

  test('календарь CareerEngine: недельная оценка по понедельникам, месячная — 1-го числа', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final plPlayer = findProspect(
      data,
      clubFilter: (club) => club.leagueId == premierId && club.id != arsenalId,
    );
    final laLigaPlayer = findProspect(data, clubFilter: (club) => club.leagueId == 'league:esp_la_liga');
    final plState = state.players[plPlayer.id]!;
    final laLigaState = state.players[laLigaPlayer.id]!;

    for (var i = 0; i < 6; i++) {
      CareerEngine.advanceOneDay(data, state);
    }
    expect(isoDate(state.date), '2025-07-07');
    expect(state.date.weekday, DateTime.monday);
    expect(plState.trainingProgress, greaterThan(0), reason: 'Недельная оценка своей лиги');
    expect(laLigaState.trainingProgress, 0, reason: 'До 1 августа другие лиги не оцениваются');

    while (isoDate(state.date).compareTo('2025-07-31') < 0) {
      CareerEngine.advanceOneDay(data, state);
    }
    expect(isoDate(state.date), '2025-07-31');
    expect(laLigaState.trainingProgress, 0);

    CareerEngine.advanceOneDay(data, state);
    expect(isoDate(state.date), '2025-08-01');
    expect(laLigaState.trainingProgress, greaterThan(0), reason: '1-го числа — месячная оценка остальных лиг');
    expect(state.clubState(state.clubId)!.matchesPlayed, 0);
  });

  test('игровое время, статистика и рейтинг ускоряют развитие, возраст ведёт к спаду', () {
    // Один и тот же игрок в двух одинаковых карьерах: с игровым временем и без.
    final dataA = baseData.cloneForCareer();
    final stateA = newCareer(dataA);
    final dataB = baseData.cloneForCareer();
    final stateB = newCareer(dataB);
    final player = findProspect(
      dataA,
      clubFilter: (club) => club.leagueId == premierId && club.id != arsenalId,
    );
    seedStats(stateA, player, matches: 25, rating: 7.8, goals: 14, assists: 5);
    final playerB = dataB.playerById(player.id)!;
    final beforeOverall = player.overall;
    final beforeAttrs = attributeSum(player);
    expect(attributeSum(playerB), beforeAttrs);

    for (var week = 0; week < 25; week++) {
      final date = DateTime(2025, 9, 1).add(Duration(days: 7 * week));
      ProgressionEngine.weekly(dataA, stateA, date);
      ProgressionEngine.weekly(dataB, stateB, date);
    }
    final playedGain = attributeSum(player) - beforeAttrs;
    final benchGain = attributeSum(playerB) - beforeAttrs;
    expect(playedGain, greaterThan(benchGain), reason: 'Игровое время и статистика должны ускорять рост');
    expect(player.overall, greaterThanOrEqualTo(playerB.overall));
    expect(stateA.players[player.id]!.ratingCount, 25);
    expect(stateB.players[player.id]!.minutesPlayed, 0);
    expect(beforeOverall, lessThanOrEqualTo(player.overall));

    // Ветеран 34+ лет постепенно теряет атрибуты.
    final veteranData = baseData.cloneForCareer();
    final veteranState = newCareer(veteranData);
    Player? veteran;
    for (final club in veteranData.clubs) {
      if (club.leagueId != premierId || club.id == arsenalId) continue;
      for (final candidate in veteranData.playersOfClub(club.id)) {
        if (candidate.age >= 34 && candidate.positionGroup != 'GK') {
          veteran = candidate;
          break;
        }
      }
      if (veteran != null) break;
    }
    expect(veteran, isNotNull);
    final veteranBefore = attributeSum(veteran!);
    final veteranOverallBefore = veteran.overall;
    seedStats(veteranState, veteran, matches: 10, rating: 6.4, goals: 0, assists: 0);
    for (var week = 0; week < 30; week++) {
      ProgressionEngine.weekly(veteranData, veteranState, DateTime(2025, 9, 1).add(Duration(days: 7 * week)));
    }
    final veteranStateAfter = veteranState.players[veteran.id]!;
    expect(veteranStateAfter.declineProgress, greaterThan(0));
    expect(
      attributeSum(veteran) < veteranBefore || veteran.overall < veteranOverallBefore,
      isTrue,
      reason: 'Возрастной спад должен снижать показатели ветерана',
    );
    expect(veteranStateAfter.averageRating, closeTo(6.4, 0.001));
  });

  test('прогресс ИИ сохраняется и восстанавливается, старые сейвы v5 читаются', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final plPlayer = findProspect(
      data,
      clubFilter: (club) => club.leagueId == premierId && club.id != arsenalId,
    );
    seedStats(state, plPlayer, matches: 20, rating: 7.5, goals: 8, assists: 3);
    for (var week = 0; week < 15; week++) {
      ProgressionEngine.weekly(data, state, DateTime(2025, 9, 1).add(Duration(days: 7 * week)));
    }
    final psBefore = state.players[plPlayer.id]!;
    final snapshot = (
      overall: plPlayer.overall,
      attrs: Map<String, int>.of(plPlayer.attributes),
      progress: psBefore.trainingProgress,
      minutes: psBefore.minutesPlayed,
      ratingSum: psBefore.ratingSum,
      ratingCount: psBefore.ratingCount,
      redCards: psBefore.redCards,
      clubMatches: state.clubState(psBefore.clubId!)!.matchesPlayed,
    );
    expect(snapshot.progress, greaterThan(0));

    final encoded = SaveCodec.encode(state);
    final loaded = SaveCodec.decode(encoded);
    final loadedPs = loaded.players[plPlayer.id]!;
    expect(loadedPs.trainingProgress, snapshot.progress);
    expect(loadedPs.minutesPlayed, snapshot.minutes);
    expect(loadedPs.ratingSum, snapshot.ratingSum);
    expect(loadedPs.ratingCount, snapshot.ratingCount);
    expect(loadedPs.averageRating, closeTo(7.5, 0.001));
    expect(loadedPs.redCards, snapshot.redCards);
    expect(loaded.clubState(psBefore.clubId!)!.matchesPlayed, snapshot.clubMatches);

    final freshData = baseData.cloneForCareer();
    SeasonEngine.applyLoadedState(freshData, loaded);
    final restored = freshData.playerById(plPlayer.id)!;
    expect(restored.overall, snapshot.overall);
    expect(restored.attributes, snapshot.attrs);

    // Совместимость: сохранение схемы v5 без новых полей читается со значениями по умолчанию.
    final json = (jsonDecode(encoded) as Map).cast<String, dynamic>();
    json['schemaVersion'] = 5;
    final playersJson = (json['players'] as Map).cast<String, dynamic>();
    for (final value in playersJson.values) {
      final map = (value as Map).cast<String, dynamic>();
      map.remove('minutesPlayed');
      map.remove('ratingSum');
      map.remove('ratingCount');
      map.remove('redCards');
      map.remove('declineProgress');
      map.remove('declineAttributeLosses');
    }
    final clubsJson = (json['clubs'] as Map).cast<String, dynamic>();
    for (final value in clubsJson.values) {
      (value as Map).remove('matchesPlayed');
    }
    final legacy = SaveCodec.decodeMap(json);
    final legacyPs = legacy.players[plPlayer.id]!;
    expect(legacyPs.minutesPlayed, 0);
    expect(legacyPs.minutesPlayed, 0);
    expect(legacyPs.averageRating, 0);
    expect(legacyPs.redCards, 0);
    expect(legacyPs.declineProgress, 0);
    expect(legacy.clubState(psBefore.clubId!)!.matchesPlayed, 0);
  });
}
