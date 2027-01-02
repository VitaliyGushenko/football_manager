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

Fixture _fixture({
  required String id,
  required String homeId,
  required String awayId,
  required String date,
  String leagueId = 'league:eng_premier',
  int round = 1,
  String roundLabel = 'Тур 1',
}) =>
    Fixture(
      id: id,
      leagueId: leagueId,
      season: '2025/26',
      round: round,
      roundLabel: roundLabel,
      date: date,
      time: '20:00',
      homeClubId: homeId,
      awayClubId: awayId,
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );

MatchReport _report({
  required String fixtureId,
  required String homeId,
  required String awayId,
  required int homeScore,
  required int awayScore,
}) =>
    MatchReport(
      fixtureId: fixtureId,
      homeClubId: homeId,
      awayClubId: awayId,
      homeClubName: homeId,
      awayClubName: awayId,
      homeScore: homeScore,
      awayScore: awayScore,
      events: const [],
      stats: MatchStats.fromJson(const {}),
      ratings: const {},
      homeLineup: const [],
      awayLineup: const [],
      motmPlayerId: null,
      motmPlayerName: null,
      detailed: false,
    );

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';
  const burnleyId = 'club:eng_burnley';
  const chelseaId = 'club:eng_chelsea';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer(GameData data, {String clubId = arsenalId, int seed = 31}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 40,
        careerSeed: seed,
      );

  ClubEvent _activate(
    GameData data,
    CareerState state,
    String templateId, {
    String? targetPlayerId,
    String eventId = 'club_event:test',
  }) {
    final template = ClubEventEngine.templateById(templateId)!;
    final choices = <ClubEventChoice>[
      ...template.choices,
      const ClubEventChoice(
        id: 'ignore',
        label: 'Оставить без ответа',
        description: 'Не вмешиваться.',
        reaction: 'Вы решили не вмешиваться.',
      ),
    ];
    final event = ClubEvent(
      id: eventId,
      templateId: templateId,
      date: isoDate(state.date),
      category: template.category,
      delivery: ClubEventDelivery.inboxChoice,
      title: template.title,
      body: template.body,
      choices: choices,
      targetPlayerId: targetPlayerId,
      requiresAction: true,
    );
    state.clubEvents.activeEvent = event;
    state.addInboxMessage(
      category: template.category,
      title: template.title,
      body: template.body,
      requiresAction: true,
      actionType: 'event',
      targetId: event.id,
      date: state.date,
    );
    return event;
  }

  test('генерация: событие с выбором попадает во входящие и останавливает автопрогон', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    // Убираем академию из доступных триггеров, чтобы проверить derby_week.
    for (final ps in state.players.values) {
      if (ps.clubId == arsenalId) ps.isYouth = false;
    }
    final rivalId = data.clubById(arsenalId)!.rivalClubIds.first;
    state.date = DateTime(2025, 9, 10);
    final derbyFixture = _fixture(
      id: 'fixture:derby_week_test',
      homeId: arsenalId,
      awayId: rivalId,
      date: '2025-09-12',
    );
    state.fixtures.add(derbyFixture);
    final created = ClubEventEngine.processDaily(data, state, state.date);
    expect(created, isNotEmpty);
    final active = state.clubEvents.activeEvent;
    expect(active, isNotNull);
    expect(active!.templateId, 'derby_week');
    expect(active.delivery, ClubEventDelivery.inboxChoice);
    expect(active.choices.any((c) => c.id == 'ignore'), isTrue);
    final message = state.inbox.firstWhere((m) => m.targetId == active.id);
    expect(message.actionType, 'event');
    expect(message.requiresAction, isTrue);
    expect(message.isRead, isFalse);
    expect(state.clubEvents.lastSeen['derby_week'], isoDate(state.date));

    // Нейтральный выбор ничего не меняет и не публикует новость.
    final fanBefore = state.fanMood;
    final boardBefore = state.boardConfidence;
    final newsBefore = state.newsFeed.length;
    final outcome = ClubEventEngine.resolve(data, state, active.id, 'ignore');
    expect(outcome.applied, isTrue);
    expect(outcome.choiceId, 'ignore');
    expect(state.fanMood, fanBefore);
    expect(state.boardConfidence, boardBefore);
    expect(state.clubEvents.activeEvent, isNull);
    expect(message.isRead, isTrue);
    expect(state.newsFeed.length, newsBefore);

    // Повторное применение не проходит.
    final repeated = ClubEventEngine.resolve(data, state, active.id, 'support_fans');
    expect(repeated.applied, isFalse);
  });

  test('эффекты выборов: раздевалка, болельщики, академия, отдых, дерби, совет, слух, юбилей', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    PlayerState firstPlayer() => state.players.entries
        .firstWhere((e) => e.value.clubId == arsenalId && !e.value.isYouth && e.value.isAvailable)
        .value;
    final player = firstPlayer();
    final playerId = state.players.entries
        .firstWhere((e) => identical(e.value, player))
        .key;

    // Разговор в раздевалке: поддержка поднимает мораль.
    _activate(data, state, 'dressing_room_meeting', eventId: 'club_event:dr');
    player.morale = 60;
    var outcome = ClubEventEngine.resolve(data, state, 'club_event:dr', 'support');
    expect(outcome.applied, isTrue);
    expect(outcome.effects.join(' '), contains('мораль'));
    expect(state.players[playerId]!.morale, greaterThan(60));

    // Протест болельщиков: встреча повышает настроение трибун и доверие совета.
    state.fanMood = 35;
    state.boardConfidence = 60;
    state.mediaMemory.pressure = 50;
    _activate(data, state, 'fan_protest', eventId: 'club_event:fan');
    outcome = ClubEventEngine.resolve(data, state, 'club_event:fan', 'meet_fans');
    expect(state.fanMood, greaterThan(35));
    expect(state.boardConfidence, greaterThan(60));
    expect(state.mediaMemory.pressure, lessThan(50));
    expect(outcome.effects.join(' '), contains('Настроение болельщиков'));

    // Академия: перевод в основу меняет isYouth и не ломает состав.
    String? youthId;
    for (final entry in state.players.entries) {
      if (entry.value.clubId == arsenalId && entry.value.isYouth) {
        youthId = entry.key;
        break;
      }
    }
    if (youthId != null) {
      _activate(data, state, 'academy_graduate_impresses', targetPlayerId: youthId, eventId: 'club_event:ac');
      outcome = ClubEventEngine.resolve(data, state, 'club_event:ac', 'promote');
      expect(outcome.applied, isTrue);
      expect(state.players[youthId]!.isYouth, isFalse);
    }

    // Запрос отдыха: свежесть игрока растёт, состав не меняется принудительно.
    final lineupBefore = List<String>.of(state.lineup);
    final benchBefore = List<String>.of(state.bench);
    final target = state.players[playerId]!;
    target.fitness = 45;
    _activate(data, state, 'star_requests_rest', targetPlayerId: playerId, eventId: 'club_event:rest');
    outcome = ClubEventEngine.resolve(data, state, 'club_event:rest', 'rest');
    expect(target.fitness, greaterThan(45));
    expect(state.lineup, lineupBefore);
    expect(state.bench, benchBefore);

    // Дерби: поддержка болельщиков поднимает мораль и настроение трибун.
    final moraleBefore = player.morale;
    state.fanMood = 50;
    _activate(data, state, 'derby_week', eventId: 'club_event:derby');
    ClubEventEngine.resolve(data, state, 'club_event:derby', 'support_fans');
    expect(player.morale, greaterThan(moraleBefore));
    expect(state.fanMood, greaterThan(50));

    // Совет директоров: ответ в прессе создаёт обещание и повышает давление.
    state.boardConfidence = 80;
    state.mediaMemory.pressure = 20;
    _activate(data, state, 'board_statement', eventId: 'club_event:board');
    outcome = ClubEventEngine.resolve(data, state, 'club_event:board', 'respond_press');
    expect(state.pressMemory.activePromises.any((p) => p.key == PressPromises.neverGiveUp), isTrue);
    expect(state.mediaMemory.pressure, greaterThan(20));
    expect(outcome.effects.join(' '), contains('Обещание'));

    // Трансферный слух: публичный отказ от продажи поднимает мораль игрока и трибун.
    target.morale = 60;
    state.fanMood = 50;
    _activate(data, state, 'star_transfer_rumor', targetPlayerId: playerId, eventId: 'club_event:tr');
    ClubEventEngine.resolve(data, state, 'club_event:tr', 'rule_out');
    expect(target.morale, greaterThan(60));
    expect(state.fanMood, greaterThan(50));

    // Юбилей: публичное поздравление поднимает мораль игрока.
    target.morale = 60;
    _activate(data, state, 'milestone_player', targetPlayerId: playerId, eventId: 'club_event:ms');
    ClubEventEngine.resolve(data, state, 'club_event:ms', 'public_celebrate');
    expect(target.morale, greaterThan(60));
  });

  test('новостные события: tactical_leak, injury_return, international_callup', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    for (final ps in state.players.values) {
      if (ps.clubId == arsenalId) ps.isYouth = false;
    }
    // tactical_leak: два поражения подряд.
    state.fixtures.add(_fixture(id: 'fixture:leak1', homeId: arsenalId, awayId: burnleyId, date: '2025-09-01'));
    state.results['fixture:leak1'] = const FixtureResult(homeScore: 0, awayScore: 2);
    state.fixtures.add(_fixture(id: 'fixture:leak2', homeId: chelseaId, awayId: arsenalId, date: '2025-09-05'));
    state.results['fixture:leak2'] = const FixtureResult(homeScore: 3, awayScore: 0);
    state.date = DateTime(2025, 9, 6);
    final mediaBefore = state.mediaMemory.pressure;
    final created = ClubEventEngine.processDaily(data, state, state.date);
    expect(created.any((e) => e.templateId == 'tactical_leak'), isTrue);
    expect(state.newsFeed.any((a) => a.headline.contains('слабое место')), isTrue);
    expect(state.mediaMemory.pressure, greaterThan(mediaBefore));
    expect(state.matchLessons.any((lesson) => lesson.contains('Пресса указывает')), isTrue);

    // injury_return: вернувшийся после 2+ недель травмы.
    String playerId() => state.players.entries
        .firstWhere((e) => e.value.clubId == arsenalId && !e.value.isYouth)
        .key;
    final id = playerId();
    final ps = state.players[id]!;
    ps.injuryWeeks = 0;
    ps.suspensionMatches = 0;
    ps.injuryReturnDate = isoDate(state.date);
    ps.injuryTotalWeeks = 3;
    final moraleBefore = ps.morale;
    final created2 = ClubEventEngine.processDaily(data, state, state.date);
    expect(created2.any((e) => e.templateId == 'injury_return'), isTrue);
    expect(ps.morale, greaterThan(moraleBefore));
    expect(state.newsFeed.any((a) => a.headline.contains('вернулся в строй')), isTrue);

    // international_callup: молодой игрок сформулирован как факт.
    final young = state.players.entries.firstWhere(
      (e) => e.value.clubId == arsenalId && !e.value.isYouth && e.value.isAvailable,
    );
    final player = data.playerById(young.key)!;
    player.age = 21;
    player.overall = 75;
    young.value.appearances = 5;
    state.date = DateTime(2025, 10, 20);
    final created3 = ClubEventEngine.processDaily(data, state, state.date);
    expect(created3.any((e) => e.templateId == 'international_callup'), isTrue);
    expect(state.newsFeed.any((a) => a.headline.contains('вызван в сборную')), isTrue);
  });

  test('охлаждение, детерминизм, истечение и сохранение событий', () {
    final dataA = baseData.cloneForCareer();
    final dataB = baseData.cloneForCareer();
    final stateA = newCareer(dataA);
    final stateB = newCareer(dataB);
    for (final ps in stateA.players.values) {
      if (ps.clubId == arsenalId) ps.isYouth = false;
    }
    for (final ps in stateB.players.values) {
      if (ps.clubId == arsenalId) ps.isYouth = false;
    }
    stateA.date = DateTime(2025, 9, 10);
    stateB.date = DateTime(2025, 9, 10);
    stateA.boardConfidence = 80;
    stateB.boardConfidence = 80;
    final a = ClubEventEngine.processDaily(dataA, stateA, stateA.date);
    final b = ClubEventEngine.processDaily(dataB, stateB, stateB.date);
    expect(a.map((e) => e.templateId).toList(), b.map((e) => e.templateId).toList());
    expect(a.map((e) => e.title).toList(), b.map((e) => e.title).toList());
    final active = stateA.clubEvents.activeEvent!;

    // При активном выборе новое событие с выбором не создаётся.
    stateA.date = DateTime(2025, 9, 13);
    final more = ClubEventEngine.processDaily(dataA, stateA, stateA.date);
    expect(more.where((e) => e.delivery == ClubEventDelivery.inboxChoice), isEmpty);

    // Просрочка активного события: через 5 дней оно закрывается без эффектов.
    stateA.date = DateTime(2025, 9, 15);
    ClubEventEngine.processDaily(dataA, stateA, stateA.date);
    expect(stateA.clubEvents.activeEvent, isNull);
    expect(
      stateA.clubEvents.history.any((r) => r.eventId == active.id && r.choiceId == 'expired'),
      isTrue,
    );
    expect(stateA.inbox.firstWhere((m) => m.targetId == active.id).isRead, isTrue);

    // Сохранение и загрузка.
    final encoded = SaveCodec.encode(stateA);
    final restored = SaveCodec.decode(encoded);
    expect(restored.fanMood, stateA.fanMood);
    expect(restored.clubEvents.history.length, stateA.clubEvents.history.length);
    expect(restored.clubEvents.lastSeen, stateA.clubEvents.lastSeen);
    expect(restored.clubEvents.nextEventId, stateA.clubEvents.nextEventId);

    // Старое сохранение без новых полей читается с дефолтами.
    final raw = (jsonDecode(encoded) as Map).cast<String, dynamic>();
    raw.remove('fanMood');
    raw.remove('clubEvents');
    raw['schemaVersion'] = 20;
    final old = SaveCodec.decodeMap(raw);
    expect(old.fanMood, 60);
    expect(old.clubEvents.isNotEmpty, isFalse);
  });

  test('настроение болельщиков: матчи, пресса и границы', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    expect(state.fanMood, 60);
    ClubEventEngine.onUserMatch(
      data,
      state,
      _report(fixtureId: 'f:win', homeId: arsenalId, awayId: burnleyId, homeScore: 3, awayScore: 0),
    );
    expect(state.fanMood, greaterThan(60));
    final afterWin = state.fanMood;
    ClubEventEngine.onUserMatch(
      data,
      state,
      _report(fixtureId: 'f:loss', homeId: arsenalId, awayId: burnleyId, homeScore: 0, awayScore: 4),
    );
    expect(state.fanMood, lessThan(afterWin));
    for (var i = 0; i < 30; i++) {
      ClubEventEngine.onUserMatch(
        data,
        state,
        _report(fixtureId: 'f:loss$i', homeId: arsenalId, awayId: burnleyId, homeScore: 0, awayScore: 3),
      );
    }
    expect(state.fanMood, inInclusiveRange(0, 100));

    // Пресса отражает настроение трибун в причине вопроса.
    state.fanMood = 30;
    final fixture = _fixture(id: 'fixture:mood', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12');
    PressQuestion? moodQuestion;
    for (var i = 0; i < 80 && moodQuestion == null; i++) {
      final conference = PressConference.beforeMatch(
        data,
        state,
        _fixture(id: 'fixture:mood_$i', homeId: arsenalId, awayId: burnleyId, date: '2025-09-12'),
      );
      for (final q in conference.questions) {
        if (q.topic == 'fans_expectations' && q.text.contains('/100')) {
          moodQuestion = q;
        }
      }
    }
    expect(moodQuestion, isNotNull);
    expect(moodQuestion!.reason, contains('30/100'));
    expect(fixture.id, isNotEmpty);
  });

  test('тренеры ИИ: видимость, внутрисезонные отставки и вопрос прессы', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final line = ClubStrategyEngine.managerLine(data, state, burnleyId);
    final strategy = ClubStrategyEngine.strategyOf(data, state, burnleyId);
    expect(line, contains(strategy.managerName));
    expect(line, contains(ClubStrategyEngine.styleLabel(strategy.style)));
    expect(line, contains(strategy.formation));

    // Предматчевый анализ показывает тренера соперника.
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final analysis = PreMatchAnalyzer.analyze(data: data, state: state, fixture: fixture);
    expect(analysis.opponentManagerLine, contains('Тренер'));

    // Смена тренера у соперника открывает тему прессы.
    final opponentId = fixture.homeClubId == state.clubId ? fixture.awayClubId : fixture.homeClubId;
    final oppStrategy = ClubStrategyEngine.strategyOf(data, state, opponentId);
    ClubStrategyEngine.replaceManager(data, state, opponentId, tag: 'test_change', date: state.date);
    oppStrategy.appointedDate = isoDate(state.date);
    PressQuestion? newManagerQuestion;
    for (var i = 0; i < 100 && newManagerQuestion == null; i++) {
      final conference = PressConference.beforeMatch(
        data,
        state,
        _fixture(id: 'fixture:newmgr_$i', homeId: arsenalId, awayId: opponentId, date: isoDate(state.date)),
      );
      for (final q in conference.questions) {
        if (q.topic == 'opponent_new_manager') newManagerQuestion = q;
      }
    }
    expect(newManagerQuestion, isNotNull);
    expect(newManagerQuestion!.text, contains(oppStrategy.managerName));
    expect(newManagerQuestion.reason, contains('сменил тренера'));

    // Внутрисезонные отставки ИИ: провальный клуб меняет тренера.
    final aiData = baseData.cloneForCareer();
    final aiState = newCareer(aiData, seed: 7);
    final strongClubId = 'club:eng_manchester_city';
    final leagueFixtures = aiData.fixturesOfLeague('league:eng_premier').where((f) =>
        (f.homeClubId == strongClubId || f.awayClubId == strongClubId) &&
        f.season == aiState.season).take(12).toList();
    for (final f in leagueFixtures) {
      final home = f.homeClubId == strongClubId;
      aiState.results[f.id] = FixtureResult(
        homeScore: home ? 0 : 3,
        awayScore: home ? 3 : 0,
      );
    }
    // Остальные матчи лиги доиграны до 10+ туров, чтобы таблица считалась.
    for (final f in aiData.fixturesOfLeague('league:eng_premier').where((f) => f.round <= 12)) {
      aiState.results.putIfAbsent(f.id, () => const FixtureResult(homeScore: 1, awayScore: 0));
    }
    final oldManagers = {
      for (final club in aiData.clubs)
        if (club.id != aiState.clubId && aiState.clubStrategies.containsKey(club.id))
          club.id: aiState.clubStrategies[club.id]!.managerName,
    };
    expect(oldManagers.containsKey(strongClubId), isTrue);
    final sacked = ClubStrategyEngine.processMonthlyAI(aiData, aiState, DateTime(2025, 11, 1));
    expect(sacked, isNotEmpty);
    expect(sacked.length, lessThanOrEqualTo(2));
    for (final clubId in sacked) {
      final changedStrategy = ClubStrategyEngine.strategyOf(aiData, aiState, clubId);
      expect(changedStrategy.managerName, isNot(oldManagers[clubId]));
      expect(changedStrategy.appointedDate, '2025-11-01');
      expect(
        aiState.newsFeed.any((a) => a.headline.contains('новый главный тренер')),
        isTrue,
      );
    }
  });

  test('soak одного сезона: 18+ выборных событий, 25+ новостных, без нарушений кулдаунов', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data, seed: 101);
    var guard = 0;
    while (!CareerEngine.isSeasonFinished(data, state) && guard < 400) {
      CareerEngine.advanceOneDay(data, state);
      guard++;
      final active = state.clubEvents.activeEvent;
      if (active != null && active.delivery == ClubEventDelivery.inboxChoice) {
        ClubEventEngine.resolve(data, state, active.id, active.choices.first.id, date: state.date);
      }
    }
    final history = state.clubEvents.history;
    final choices = history.where((r) => r.delivery == ClubEventDelivery.inboxChoice).toList();
    final resolved = choices.where((r) => r.choiceId.isNotEmpty && r.choiceId != 'expired').toList();
    final news = history.where((r) => r.delivery == ClubEventDelivery.news).toList();
    // «Стандарт»: 3 свободных решения в месяц плюс биты арок и цепочек.
    expect(resolved.length, inInclusiveRange(18, 60));
    expect(news.length, greaterThanOrEqualTo(25));
    expect(state.fanMood, inInclusiveRange(0, 100));

    // Кулдауны шаблонов и глобальный интервал выборных событий.
    final byTemplate = <String, List<DateTime>>{};
    for (final record in history) {
      final parsed = DateTime.tryParse(record.date);
      if (parsed == null) continue;
      byTemplate.putIfAbsent(record.templateId, () => []).add(parsed);
    }
    for (final entry in byTemplate.entries) {
      final template = ClubEventEngine.templateById(entry.key);
      if (template == null) continue;
      final dates = entry.value..sort();
      for (var i = 1; i < dates.length; i++) {
        final gap = dates[i].difference(dates[i - 1]).inDays;
        expect(gap, greaterThanOrEqualTo(template.cooldownDays), reason: entry.key);
      }
    }
    // Старые шаблоны по-прежнему соблюдают глобальную паузу в 7 дней между собой.
    final legacyDates = choices
        .where((r) => ClubEventEngine.templateById(r.templateId) != null)
        .map((r) => DateTime.tryParse(r.date))
        .whereType<DateTime>()
        .toList()
      ..sort();
    for (var i = 1; i < legacyDates.length; i++) {
      expect(legacyDates[i].difference(legacyDates[i - 1]).inDays, greaterThanOrEqualTo(7));
    }
    // Бюджет внимания: не больше 8 решений в месяц (3 свободных решения,
    // старые шаблоны, биты арок и шаги цепочек).
    final perMonth = <String, int>{};
    for (final record in choices) {
      final month = record.date.length >= 7 ? record.date.substring(0, 7) : record.date;
      perMonth[month] = (perMonth[month] ?? 0) + 1;
    }
    for (final entry in perMonth.entries) {
      expect(entry.value, lessThanOrEqualTo(8), reason: entry.key);
    }
  });
}
