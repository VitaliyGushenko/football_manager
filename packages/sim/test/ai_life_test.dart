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

const _emptyStats = MatchStats(
  homePossession: 50,
  awayPossession: 50,
  homeShots: 10,
  awayShots: 8,
  homeShotsOnTarget: 4,
  awayShotsOnTarget: 2,
  homeCorners: 5,
  awayCorners: 3,
  homeFouls: 9,
  awayFouls: 11,
  homeYellowCards: 1,
  awayYellowCards: 0,
  homeRedCards: 0,
  awayRedCards: 1,
  homeInjuries: 1,
  awayInjuries: 0,
  homeXg: 1.6,
  awayXg: 0.9,
);

MatchEvent _event(int minute, MatchEventType type, String clubId, String playerId, String name,
    {String? assistId, String? assistName, String? inId, String? inName, int? weeks}) {
  return MatchEvent(
    minute: minute,
    type: type,
    clubId: clubId,
    playerId: playerId,
    playerName: name,
    assistPlayerId: assistId,
    assistName: assistName,
    playerInId: inId,
    playerInName: inName,
    weeks: weeks,
    text: "$minute' $type",
  );
}

void main() {
  late Directory root;
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';
  const chelseaId = 'club:eng_chelsea';
  const liverpoolId = 'club:eng_liverpool';

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  CareerState newCareer(GameData data) => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 1,
      );

  Fixture fixture(String id, String home, String away) => Fixture(
        id: id,
        leagueId: 'league:eng_premier',
        season: '2025/26',
        round: 1,
        roundLabel: 'Тур 1',
        date: '2025-08-15',
        time: '20:00',
        homeClubId: home,
        awayClubId: away,
        status: 'scheduled',
        homeScore: null,
        awayScore: null,
      );

  test('послематчевые последствия для клубов ИИ: минуты, усталость, травмы, карточки и дисквалификации', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final chelsea = data.playersOfClub(chelseaId).take(13).toList();
    final liverpool = data.playersOfClub(liverpoolId).take(12).toList();
    final homeLineup = chelsea.take(11).map((p) => p.id).toList();
    final awayLineup = liverpool.take(11).map((p) => p.id).toList();
    final chelseaSubOut = homeLineup[4];
    final chelseaSubIn = chelsea[11].id;
    final chelseaScorer = homeLineup[0];
    final chelseaAssister = homeLineup[1];
    final chelseaBooked = homeLineup[2];
    final chelseaInjured = homeLineup[3];
    final liverpoolScorer = awayLineup[0];
    final liverpoolSentOff = awayLineup[1];

    String name(String id) => data.playerById(id)!.shortName;
    final report = MatchReport(
      fixtureId: 'fixture:ai_effects_1',
      homeClubId: chelseaId,
      awayClubId: liverpoolId,
      homeClubName: 'Chelsea',
      awayClubName: 'Liverpool',
      homeScore: 2,
      awayScore: 1,
      stats: _emptyStats,
      ratings: const {},
      homeLineup: homeLineup,
      awayLineup: awayLineup,
      motmPlayerId: null,
      motmPlayerName: null,
      detailed: false,
      events: [
        _event(12, MatchEventType.goal, chelseaId, chelseaScorer, name(chelseaScorer), assistId: chelseaAssister, assistName: name(chelseaAssister)),
        _event(25, MatchEventType.yellowCard, chelseaId, chelseaBooked, name(chelseaBooked)),
        _event(34, MatchEventType.goal, liverpoolId, liverpoolScorer, name(liverpoolScorer)),
        _event(41, MatchEventType.injury, chelseaId, chelseaInjured, name(chelseaInjured), weeks: 3),
        _event(55, MatchEventType.redCard, liverpoolId, liverpoolSentOff, name(liverpoolSentOff)),
        _event(60, MatchEventType.substitution, chelseaId, chelseaSubOut, name(chelseaSubOut), inId: chelseaSubIn, inName: name(chelseaSubIn)),
        _event(78, MatchEventType.goal, chelseaId, chelseaScorer, name(chelseaScorer)),
      ],
    );

    final fitnessBefore = {for (final p in chelsea) p.id: state.players[p.id]!.fitness};
    final moraleBefore = {for (final p in liverpool) p.id: state.players[p.id]!.morale};

    PlayerStatsEngine.applyMatch(data, state, report);

    expect(state.clubState(chelseaId)!.matchesPlayed, 1);
    expect(state.clubState(liverpoolId)!.matchesPlayed, 1);
    expect(state.clubState(arsenalId)!.matchesPlayed, 0);

    // Стартовые 11 и вышедший на замену.
    final starter = state.players[homeLineup[0]]!;
    expect(starter.appearances, 1);
    expect(starter.starts, 1);
    expect(starter.minutesPlayed, 90);
    expect(starter.ratingCount, 1);
    expect(starter.averageRating, inInclusiveRange(4.5, 9.9));
    expect(starter.fitness, lessThan(fitnessBefore[homeLineup[0]]!));
    expect(starter.goals, 2);

    final assister = state.players[chelseaAssister]!;
    expect(assister.assists, 1);
    expect(assister.appearances, 1);

    final subOut = state.players[chelseaSubOut]!;
    expect(subOut.minutesPlayed, 60);
    expect(subOut.appearances, 1);
    expect(subOut.starts, 1);
    final subIn = state.players[chelseaSubIn]!;
    expect(subIn.minutesPlayed, 30);
    expect(subIn.appearances, 1);
    expect(subIn.starts, 0);
    expect(subIn.fitness, lessThan(100));

    expect(state.players[chelseaBooked]!.yellowCards, 1);
    expect(state.players[chelseaBooked]!.redCards, 0);
    expect(state.players[chelseaInjured]!.injuryWeeks, 3);
    expect(state.players[chelseaInjured]!.isAvailable, isFalse);
    expect(state.players[chelseaInjured]!.morale, lessThan(65 + 15));

    final sentOff = state.players[liverpoolSentOff]!;
    expect(sentOff.redCards, 1);
    expect(sentOff.suspensionMatches, 2);
    expect(sentOff.isAvailable, isFalse);
    expect(sentOff.minutesPlayed, 55);
    expect(sentOff.morale, lessThan(moraleBefore[liverpoolSentOff]! - 5));
    expect(state.players[liverpoolScorer]!.goals, 1);

    // Незадействованный запасной не получил ни минут, ни усталости.
    final unused = state.players[liverpool[11].id]!;
    expect(unused.appearances, 0);
    expect(unused.minutesPlayed, 0);
    expect(unused.fitness, 100);

    // Дисквалификация отбывается по матчам: пропустил матч — срок сократился.
    final nextReport = MatchReport(
      fixtureId: 'fixture:ai_effects_2',
      homeClubId: liverpoolId,
      awayClubId: chelseaId,
      homeClubName: 'Liverpool',
      awayClubName: 'Chelsea',
      homeScore: 0,
      awayScore: 0,
      stats: _emptyStats,
      ratings: const {},
      homeLineup: awayLineup.where((id) => id != liverpoolSentOff).toList(),
      awayLineup: homeLineup,
      motmPlayerId: null,
      motmPlayerName: null,
      detailed: false,
      events: const [],
    );
    PlayerStatsEngine.applyMatch(data, state, nextReport);
    expect(state.players[liverpoolSentOff]!.suspensionMatches, 1);
    expect(state.players[liverpoolSentOff]!.appearances, 1);
    PlayerStatsEngine.applyMatch(data, state, nextReport);
    expect(state.players[liverpoolSentOff]!.suspensionMatches, 0);
    expect(state.players[liverpoolSentOff]!.isAvailable, isTrue);
  });

  test('пять жёлтых карточек игрока ИИ приводят к дисквалификации', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final roster = data.playersOfClub(chelseaId).take(11).toList();
    final lineup = roster.map((p) => p.id).toList();
    final target = roster[5];
    for (var match = 0; match < 4; match++) {
      final report = MatchReport(
        fixtureId: 'fixture:ai_yellow_$match',
        homeClubId: chelseaId,
        awayClubId: liverpoolId,
        homeClubName: 'Chelsea',
        awayClubName: 'Liverpool',
        homeScore: 1,
        awayScore: 0,
        stats: _emptyStats,
        ratings: const {},
        homeLineup: lineup,
        awayLineup: data.playersOfClub(liverpoolId).take(11).map((p) => p.id).toList(),
        motmPlayerId: null,
        motmPlayerName: null,
        detailed: false,
        events: [_event(20, MatchEventType.yellowCard, chelseaId, target.id, target.shortName)],
      );
      PlayerStatsEngine.applyMatch(data, state, report);
    }
    expect(state.players[target.id]!.yellowCards, 4);
    expect(state.players[target.id]!.suspensionMatches, 0);
    final fifth = MatchReport(
      fixtureId: 'fixture:ai_yellow_4',
      homeClubId: chelseaId,
      awayClubId: liverpoolId,
      homeClubName: 'Chelsea',
      awayClubName: 'Liverpool',
      homeScore: 1,
      awayScore: 0,
      stats: _emptyStats,
      ratings: const {},
      homeLineup: lineup,
      awayLineup: data.playersOfClub(liverpoolId).take(11).map((p) => p.id).toList(),
      motmPlayerId: null,
      motmPlayerName: null,
      detailed: false,
      events: [_event(20, MatchEventType.yellowCard, chelseaId, target.id, target.shortName)],
    );
    PlayerStatsEngine.applyMatch(data, state, fifth);
    expect(state.players[target.id]!.yellowCards, 0);
    expect(state.players[target.id]!.suspensionMatches, 1);
    expect(state.players[target.id]!.isAvailable, isFalse);
  });

  test('новости пользователя о травмах и карточках по-прежнему создаются', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final roster = data.playersOfClub(arsenalId).take(11).toList();
    final lineup = roster.map((p) => p.id).toList();
    final injured = roster[2];
    final sentOff = roster[3];
    final news = <InboxMessage>[];
    final report = MatchReport(
      fixtureId: 'fixture:user_news_1',
      homeClubId: arsenalId,
      awayClubId: chelseaId,
      homeClubName: 'Arsenal',
      awayClubName: 'Chelsea',
      homeScore: 1,
      awayScore: 0,
      stats: _emptyStats,
      ratings: const {},
      homeLineup: lineup,
      awayLineup: data.playersOfClub(chelseaId).take(11).map((p) => p.id).toList(),
      motmPlayerId: null,
      motmPlayerName: null,
      detailed: false,
      events: [
        _event(30, MatchEventType.injury, arsenalId, injured.id, injured.shortName, weeks: 2),
        _event(70, MatchEventType.redCard, arsenalId, sentOff.id, sentOff.shortName),
      ],
    );
    PlayerStatsEngine.applyMatch(data, state, report, inbox: news, date: DateTime(2025, 8, 15));
    expect(state.players[injured.id]!.injuryWeeks, 2);
    expect(state.players[sentOff.id]!.suspensionMatches, 2);
    expect(news.where((n) => n.category == 'injury'), hasLength(1));
    expect(news.where((n) => n.category == 'squad' && n.title.contains('Красная карточка')), hasLength(1));
    expect(state.inbox.any((n) => n.title.contains('Травма')), isTrue);
    expect(state.inbox.any((n) => n.title.contains('Красная карточка')), isTrue);
  });

  test('ротация ИИ: уставший или дисквалифицированный игрок уступает место свежему', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final clubs = data.clubsOfLeague('league:eng_premier').where((c) => c.id != arsenalId).toList();
    Player? tired;
    Player? backup;
    Fixture? testFixture;
    for (final home in clubs) {
      final away = clubs.firstWhere((c) => c.id != home.id);
      final candidateFixture = fixture('fixture:rotation_${home.id}', home.id, away.id);
      final probe = MatchEngine.simulate(data: data, state: state, fixture: candidateFixture);
      final starters = probe.homeLineup.toSet();
      for (final starterId in probe.homeLineup) {
        final starter = data.playerById(starterId)!;
        for (final other in data.playersOfClub(home.id)) {
          if (starters.contains(other.id)) continue;
          if (other.positionGroup != starter.positionGroup) continue;
          if (starter.overall - other.overall <= 7) {
            tired = starter;
            backup = other;
            testFixture = candidateFixture;
            break;
          }
        }
        if (tired != null) break;
      }
      if (tired != null) break;
    }
    expect(tired, isNotNull, reason: 'Нужен клуб ИИ с близким запасным той же позиции');
    expect(backup, isNotNull);
    final freshReport = MatchEngine.simulate(data: data, state: state, fixture: testFixture!);
    expect(freshReport.homeLineup, contains(tired!.id));

    // Уставший (fitness 45) должен уступить место свежему запасному.
    state.players[tired.id]!.fitness = 45;
    final tiredReport = MatchEngine.simulate(data: data, state: state, fixture: testFixture);
    expect(tiredReport.homeLineup, isNot(contains(tired.id)));
    expect(tiredReport.homeLineup, contains(backup!.id));

    // Дисквалифицированный и травмированный не попадают в состав.
    state.players[tired.id]!.fitness = 100;
    state.players[tired.id]!.injuryWeeks = 2;
    final injuredReport = MatchEngine.simulate(data: data, state: state, fixture: testFixture);
    expect(injuredReport.homeLineup, isNot(contains(tired.id)));
    state.players[tired.id]!.injuryWeeks = 0;
    state.players[tired.id]!.suspensionMatches = 1;
    final suspendedReport = MatchEngine.simulate(data: data, state: state, fixture: testFixture);
    expect(suspendedReport.homeLineup, isNot(contains(tired.id)));
  });

  test('начало дня: восстановление физики и заживление травм у всех игроков', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final aiPlayer = data.playersOfClub(chelseaId).first;
    final userPlayer = data.playersOfClub(arsenalId).first;
    for (final player in [aiPlayer, userPlayer]) {
      final ps = state.players[player.id]!;
      ps.fitness = 50;
      ps.injuryWeeks = 3;
      ps.suspensionMatches = 1;
    }
    CareerEngine.advanceOneDay(data, state);
    expect(isoDate(state.date), '2025-07-02');
    for (final player in [aiPlayer, userPlayer]) {
      final ps = state.players[player.id]!;
      expect(ps.fitness, 53, reason: player.id);
      expect(ps.injuryWeeks, 3, reason: 'Травма в неделях не заживает за один день: ${player.id}');
      expect(ps.suspensionMatches, 1, reason: 'Без матча дисквалификация не отбывается');
    }
    // До понедельника (7 июля) травмы не уменьшаются.
    for (var i = 0; i < 4; i++) {
      CareerEngine.advanceOneDay(data, state);
    }
    expect(isoDate(state.date), '2025-07-06');
    for (final player in [aiPlayer, userPlayer]) {
      expect(state.players[player.id]!.injuryWeeks, 3, reason: player.id);
    }
    // В понедельник проходит ровно одна неделя восстановления.
    CareerEngine.advanceOneDay(data, state);
    expect(isoDate(state.date), '2025-07-07');
    for (final player in [aiPlayer, userPlayer]) {
      expect(state.players[player.id]!.injuryWeeks, 2, reason: player.id);
    }
  });
}
