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
        careerSeed: 31,
      );

  test('список наблюдения: добавление, переключение, сохранение/загрузка и старый сейв', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final target = data.playersOfClub(arsenalId).first.id;
    final other = data.playersOfClub(arsenalId)[1].id;
    state.toggleWatchlist(target);
    state.toggleWatchlist(other);
    expect(state.isWatched(target), isTrue);
    expect(state.watchlist, [target, other]);
    state.toggleWatchlist(target);
    expect(state.isWatched(target), isFalse);
    expect(state.watchlist, [other]);

    final restored = SaveCodec.decode(SaveCodec.encode(state));
    expect(restored.watchlist, [other]);
    final raw = (jsonDecode(SaveCodec.encode(state)) as Map).cast<String, dynamic>();
    raw['schemaVersion'] = 18;
    raw.remove('watchlist');
    final legacy = SaveCodec.decodeMap(raw);
    expect(legacy.watchlist, isEmpty);
  });

  test('трансферные новости: слух + завершение сделки, защита от повторов, недельный дайджест', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final player = data.playersOfClub('club:eng_chelsea').first;
    final toClub = data.clubById('club:eng_liverpool')!;
    final fromClub = data.clubById('club:eng_chelsea')!;
    final date = DateTime(2025, 8, 4); // понедельник
    state.transferHistory.add(TransferRecord(
      id: 'transfer:test1',
      date: isoDate(date),
      playerId: player.id,
      fromClubId: fromClub.id,
      toClubId: toClub.id,
      feeEur: 15000000,
      wageEur: 120000,
      years: 4,
      isLoan: false,
    ));
    final loanPlayer = data.playersOfClub('club:eng_chelsea').firstWhere((p) => p.overall < 80);
    state.transferHistory.add(TransferRecord(
      id: 'transfer:test2',
      date: isoDate(date),
      playerId: loanPlayer.id,
      fromClubId: fromClub.id,
      toClubId: toClub.id,
      feeEur: 0,
      wageEur: 40000,
      years: 0,
      isLoan: true,
      loanWageSharePct: 50,
    ));

    final generated = TransferNewsEngine.processDay(data, state, date: date);
    expect(generated, isNotEmpty);
    final story = state.newsFeed.where((article) => article.storyId == 'story:transfer:transfer:test1').toList();
    expect(story.length, 1);
    // Слух не дорисовывается задним числом: он должен появляться до сделки
    // через TransferEngine, а не из уже завершённого перехода.
    expect(story.any((article) => article.isRumor), isFalse);
    expect(story.any((article) => article.headline.contains(player.shortName)), isTrue);
    final loanStory = state.newsFeed.where((article) => article.storyId == 'story:transfer:transfer:test2').toList();
    expect(loanStory, hasLength(1));
    expect(loanStory.single.body.toLowerCase(), contains('аренд'));
    final digest = state.newsFeed.where((article) => article.storyId.startsWith('story:transfer_digest:')).toList();
    expect(digest, hasLength(1));
    expect(digest.single.headline, contains('Трансферная неделя'));

    // Повторная обработка того же дня не создаёт дублей.
    final before = state.newsFeed.length;
    expect(TransferNewsEngine.processDay(data, state, date: date), isEmpty);
    expect(state.newsFeed.length, before);
  });

  test('гонка бомбардиров: материалы каждые 5 туров без дублей', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final fixtures = data.fixturesOfLeague(premierId).where((f) => f.season == '2025/26').toList()
      ..sort((a, b) {
        final byRound = a.round.compareTo(b.round);
        if (byRound != 0) return byRound;
        return a.id.compareTo(b.id);
      });
    final firstFiveRounds = fixtures.where((f) => f.round <= 5).toList();
    expect(firstFiveRounds, hasLength(50));
    for (final fixture in firstFiveRounds) {
      final report = MatchEngine.simulate(data: data, state: state, fixture: fixture);
      state.results[fixture.id] = FixtureResult(homeScore: report.homeScore, awayScore: report.awayScore);
      PlayerStatsEngine.applyMatch(data, state, report, fixture: fixture);
    }
    final date = DateTime(2025, 9, 15);
    final articles = LeadersNewsEngine.processDay(data, state, date: date);
    expect(articles, hasLength(1));
    final article = articles.single;
    expect(article.category, 'leaders');
    expect(article.storyId, startsWith('story:leaders:$premierId:'));
    expect(article.body, contains('Тройка лучших'));
    expect(article.competitionId, premierId);
    // Повторно тот же сюжет не публикуется.
    expect(LeadersNewsEngine.processDay(data, state, date: date), isEmpty);
    // Новости в ленте доступны и в разделе «Новости» (категория leaders).
    expect(state.newsFeed.any((item) => item.category == 'leaders'), isTrue);
  });

  test('недовольный игрок без игрового времени пишет во входящие в понедельник', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    state.date = DateTime(2025, 6, 22); // воскресенье; следующий день — понедельник без матчей
    final clubState = state.clubState(arsenalId)!;
    clubState.matchesPlayed = 10;
    final roster = data.playersOfClub(arsenalId).toList()
      ..sort((a, b) => a.overall.compareTo(b.overall));
    final player = roster.first;
    final ps = state.players[player.id]!;
    ps.appearances = 0;
    ps.morale = 30;
    ps.promisedRole = null;

    CareerEngine.advanceOneDay(data, state);
    final messages = state.inbox.where(
      (message) => message.title.startsWith('Недовольство') && message.targetId == player.id,
    ).toList();
    expect(messages, hasLength(1));
    expect(messages.single.requiresAction, isTrue);
    expect(messages.single.body, contains(player.shortName));

    // На следующей неделе повторного письма по тому же игроку нет.
    CareerEngine.advanceOneDay(data, state);
    CareerEngine.advanceOneDay(data, state);
    CareerEngine.advanceOneDay(data, state);
    CareerEngine.advanceOneDay(data, state);
    CareerEngine.advanceOneDay(data, state);
    CareerEngine.advanceOneDay(data, state);
    CareerEngine.advanceOneDay(data, state); // следующий понедельник
    final again = state.inbox.where(
      (message) => message.title.startsWith('Недовольство') && message.targetId == player.id,
    ).toList();
    expect(again, hasLength(1));
  });

  test('прогноз бюджета учитывает результаты команды и может быть дефицитным', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final initial = BoardAdvisor.forecast(data, state);
    expect(initial.monthlyRevenueEur, greaterThan(0));
    expect(
      initial.monthlyNetEur,
      initial.monthlyRevenueEur - initial.monthlyWagesEur - initial.monthlyOperatingCostsEur,
    );
    // Искусственной гарантии безубыточности больше нет: у клуба с большой
    // ведомостью (Реал Мадрид) прогноз отрицательный и есть предупреждение.
    final madridState = CareerState.create(
      data: data,
      clubId: 'club:esp_real_madrid',
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 31,
    );
    final before = BoardAdvisor.forecast(data, madridState);
    expect(before.monthlyNetEur, lessThan(0));
    expect(before.warnings.any((warning) => warning.contains('превышают доходы')), isTrue);
  });
}
