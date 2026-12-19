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

const _stats = MatchStats(
  homePossession: 50,
  awayPossession: 50,
  homeShots: 10,
  awayShots: 10,
  homeShotsOnTarget: 4,
  awayShotsOnTarget: 4,
  homeCorners: 5,
  awayCorners: 5,
  homeFouls: 10,
  awayFouls: 10,
  homeYellowCards: 0,
  awayYellowCards: 0,
  homeRedCards: 0,
  awayRedCards: 0,
  homeInjuries: 0,
  awayInjuries: 0,
  homeXg: 1.0,
  awayXg: 1.0,
);

MatchReport _report({
  required String homeId,
  required String awayId,
  required int homeScore,
  required int awayScore,
  Map<String, double> ratings = const {},
  String fixtureId = 'fixture:talk_test',
}) {
  return MatchReport(
    fixtureId: fixtureId,
    homeClubId: homeId,
    awayClubId: awayId,
    homeClubName: homeId,
    awayClubName: awayId,
    homeScore: homeScore,
    awayScore: awayScore,
    events: const [],
    stats: _stats,
    ratings: ratings,
    homeLineup: const [],
    awayLineup: const [],
    motmPlayerId: null,
    motmPlayerName: null,
    detailed: false,
  );
}

Fixture _fixture(String homeId, String awayId, {String suffix = ''}) => Fixture(
      id: 'fixture:talk_fixture$suffix',
      leagueId: 'league:eng_premier',
      season: '2025/26',
      round: 1,
      roundLabel: 'Тур 1',
      date: '2025-08-15',
      time: '20:00',
      homeClubId: homeId,
      awayClubId: awayId,
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );

void main() {
  late Directory root;
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';
  const burnleyId = 'club:eng_burnley';
  const osasunaId = 'club:esp_ca_osasuna';
  const realMadridId = 'club:esp_real_madrid';

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  CareerState newCareer(GameData data, {String clubId = arsenalId, int seed = 1}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: seed,
      );

  List<PlayerState> clubStates(CareerState state, String clubId) => [
        for (final entry in state.players.entries)
          if (entry.value.clubId == clubId) entry.value,
      ];

  test('командная установка до матча влияет на мораль и форму в зависимости от ситуации', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final clubPlayers = clubStates(state, arsenalId);
    expect(clubPlayers.length, greaterThanOrEqualTo(20));
    final talk = TeamTalkEngine.preMatch(data, state, _fixture(arsenalId, burnleyId));
    expect(talk.preMatch, isTrue);
    expect(talk.options.map((option) => option.id), containsAll(['calm', 'confident', 'demanding', 'relaxed']));

    // «Спокойно» — небольшой подъём морали и формы у всех.
    for (final ps in clubPlayers) {
      ps.morale = 70;
      ps.form = 0;
    }
    TeamTalkEngine.applyPreMatch(data, state, _fixture(arsenalId, burnleyId, suffix: '1'), 'calm');
    for (final ps in clubPlayers) {
      expect(ps.morale, closeTo(71.0, 0.001));
      expect(ps.form, closeTo(0.01, 0.001));
    }

    // «Уверенно: мы сильнее» против слабого соперника — заметный подъём.
    for (final ps in clubPlayers) {
      ps.morale = 70;
      ps.form = 0;
    }
    TeamTalkEngine.applyPreMatch(data, state, _fixture(arsenalId, burnleyId, suffix: '2'), 'confident');
    expect(clubPlayers.every((ps) => (ps.morale - 72.5).abs() < 0.001), isTrue);
    expect(clubPlayers.every((ps) => (ps.form - 0.02).abs() < 0.001), isTrue);

    // Повторная установка на тот же матч не даёт эффекта.
    final beforeRepeat = clubPlayers.first.morale;
    final repeated = TeamTalkEngine.applyPreMatch(
      data,
      state,
      _fixture(arsenalId, burnleyId, suffix: '2'),
      'confident',
    );
    expect(repeated, contains('уже проводилась'));
    expect(clubPlayers.first.morale, closeTo(beforeRepeat, 0.001));

    // Против явно более сильного соперника уверенность оборачивается нервозностью.
    final data2 = baseData.cloneForCareer();
    final state2 = newCareer(data2, clubId: osasunaId);
    final osasunaPlayers = clubStates(state2, osasunaId);
    for (final ps in osasunaPlayers) {
      ps.morale = 70;
    }
    final strongTalk = TeamTalkEngine.preMatch(data2, state2, _fixture(osasunaId, realMadridId));
    expect(strongTalk.subtitle, contains('Real Madrid'));
    TeamTalkEngine.applyPreMatch(data2, state2, _fixture(osasunaId, realMadridId, suffix: '1'), 'confident');
    expect(osasunaPlayers.every((ps) => (ps.morale - 68.5).abs() < 0.001), isTrue);

    // «Требую максимум»: моральные игроки получают заряд, остальные — давление.
    final data3 = baseData.cloneForCareer();
    final state3 = newCareer(data3);
    final players3 = clubStates(state3, arsenalId);
    players3[0].morale = 80;
    players3[0].form = 0;
    players3[1].morale = 50;
    players3[1].form = 0;
    TeamTalkEngine.applyPreMatch(data3, state3, _fixture(arsenalId, burnleyId, suffix: '1'), 'demanding');
    expect(players3[0].morale, closeTo(82.0, 0.001));
    expect(players3[0].form, closeTo(0.03, 0.001));
    expect(players3[1].morale, closeTo(48.0, 0.001));

    // «Никакого давления» поддерживает только тех, у кого низкая мораль.
    players3[0].morale = 80;
    players3[1].morale = 50;
    TeamTalkEngine.applyPreMatch(data3, state3, _fixture(arsenalId, burnleyId, suffix: '2'), 'relaxed');
    expect(players3[0].morale, closeTo(80.5, 0.001));
    expect(players3[1].morale, closeTo(53.0, 0.001));

    // Соперник не затронут.
    final burnleyBefore = clubStates(state3, burnleyId).map((ps) => ps.morale).toList();
    final burnleyData = baseData.cloneForCareer();
    final burnleyState = newCareer(burnleyData, clubId: burnleyId);
    expect(clubStates(burnleyState, burnleyId).map((ps) => ps.morale).toList(), burnleyBefore);
  });

  test('разговор после матча: разные варианты для победы, ничьей и поражения', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final clubIds = [
      for (final entry in state.players.entries)
        if (entry.value.clubId == arsenalId) entry.key,
    ];
    final topId = clubIds[0];
    final otherId = clubIds[1];
    final top = state.players[topId]!;
    final other = state.players[otherId]!;

    // Победа.
    final winTalk = TeamTalkEngine.postMatch(data, state, _report(homeId: arsenalId, awayId: burnleyId, homeScore: 2, awayScore: 0));
    expect(winTalk.preMatch, isFalse);
    expect(winTalk.options.map((o) => o.id), containsAll(['praise', 'focused', 'critical_win']));
    expect(winTalk.subtitle, contains('победа'));

    // Похвала: вся команда +2 к морали и +0.03 к форме, лучший игрок — ещё +3.
    top.morale = 70;
    top.form = 0;
    other.morale = 70;
    other.form = 0;
    final praiseReport = _report(
      homeId: arsenalId,
      awayId: burnleyId,
      homeScore: 2,
      awayScore: 0,
      ratings: {topId: 8.8, otherId: 6.4},
      fixtureId: 'fixture:talk_praise',
    );
    TeamTalkEngine.applyPostMatch(data, state, praiseReport, 'praise');
    expect(top.morale, closeTo(75.0, 0.001));
    expect(other.morale, closeTo(72.0, 0.001));
    expect(other.form, closeTo(0.03, 0.001));

    // Повторный разговор после того же матча не даёт эффекта.
    final again = TeamTalkEngine.applyPostMatch(data, state, praiseReport, 'praise');
    expect(again, contains('уже состоялся'));
    expect(top.morale, closeTo(75.0, 0.001));

    // Ничья.
    final drawTalk = TeamTalkEngine.postMatch(data, state, _report(homeId: arsenalId, awayId: burnleyId, homeScore: 1, awayScore: 1));
    expect(drawTalk.subtitle, contains('ничья'));
    expect(drawTalk.options.map((o) => o.id), containsAll(['support', 'analyze', 'demand']));
    other.morale = 60;
    other.form = 0;
    TeamTalkEngine.applyPostMatch(
      data,
      state,
      _report(homeId: arsenalId, awayId: burnleyId, homeScore: 1, awayScore: 1, fixtureId: 'fixture:talk_draw'),
      'analyze',
    );
    expect(other.morale, closeTo(61.0, 0.001));
    expect(other.form, closeTo(0.03, 0.001));

    // Поражение: поддержка сильнее действует на расстроенных игроков.
    final lossTalk = TeamTalkEngine.postMatch(data, state, _report(homeId: arsenalId, awayId: burnleyId, homeScore: 0, awayScore: 2));
    expect(lossTalk.subtitle, contains('поражение'));
    expect(lossTalk.options.map((o) => o.id), containsAll(['support', 'analyze', 'fury']));
    top.morale = 50;
    other.morale = 80;
    TeamTalkEngine.applyPostMatch(
      data,
      state,
      _report(homeId: arsenalId, awayId: burnleyId, homeScore: 0, awayScore: 2, fixtureId: 'fixture:talk_loss1'),
      'support',
    );
    expect(top.morale, closeTo(53.5, 0.001));
    expect(other.morale, closeTo(81.5, 0.001));

    other.morale = 70;
    TeamTalkEngine.applyPostMatch(
      data,
      state,
      _report(homeId: arsenalId, awayId: burnleyId, homeScore: 0, awayScore: 1, fixtureId: 'fixture:talk_loss2'),
      'fury',
    );
    expect(other.morale, closeTo(67.0, 0.001));
  });

  test('индивидуальная программа развивает выбранные атрибуты и сохраняется в сейве', () {
    final dataA = baseData.cloneForCareer();
    final stateA = newCareer(dataA, seed: 77);
    final dataB = baseData.cloneForCareer();
    final stateB = newCareer(dataB, seed: 77);
    stateA.trainingFocus = 'defense';
    stateB.trainingFocus = 'defense';

    // Молодой полевой игрок с запасом потенциала.
    Player? prospect;
    for (final entry in stateA.players.entries) {
      if (entry.value.clubId != arsenalId) continue;
      final player = dataA.playerById(entry.key)!;
      if (player.positionGroup != 'GK' && player.age <= 22 && player.potential - player.overall >= 5) {
        prospect = player;
        break;
      }
    }
    expect(prospect, isNotNull);
    stateA.individualPrograms[prospect!.id] = 'attack';
    const attackKeys = ['finishing', 'offTheBall', 'composure', 'dribbling', 'heading', 'acceleration', 'pace'];
    int attackSum(Player p) => attackKeys.fold<int>(0, (sum, key) => sum + (p.attributes[key] ?? 0));
    final beforeA = attackSum(prospect);
    final beforeB = attackSum(dataB.playerById(prospect.id)!);
    expect(beforeA, beforeB);

    final dates = [for (var week = 0; week < 16; week++) DateTime(2025, 9, 1).add(Duration(days: 7 * week))];
    for (final date in dates) {
      TrainingEngine.weeklyUpdate(dataA, stateA, date);
      TrainingEngine.weeklyUpdate(dataB, stateB, date);
    }
    final playerB = dataB.playerById(prospect.id)!;
    final gainA = attackSum(prospect) - beforeA;
    final gainB = attackSum(playerB) - beforeB;
    expect(gainA, greaterThan(gainB), reason: 'Индивидуальная программа «Атака» должна усилить атакующие атрибуты');
    expect(stateA.players[prospect.id]!.trainingProgress, inInclusiveRange(0, 10));

    // Сохранение/загрузка и совместимость со старым сейвом v9.
    final encoded = SaveCodec.encode(stateA);
    final loaded = SaveCodec.decode(encoded);
    expect(loaded.individualPrograms[prospect.id], 'attack');
    final freshData = baseData.cloneForCareer();
    SeasonEngine.applyLoadedState(freshData, loaded);
    expect(freshData.playerById(prospect.id)!.overall, prospect.overall);
    final json = (jsonDecode(encoded) as Map).cast<String, dynamic>();
    json['schemaVersion'] = 9;
    json.remove('individualPrograms');
    expect(SaveCodec.decodeMap(json).individualPrograms, isEmpty);
  });

  test('игроки до 19 лет получают опыт молодёжной команды, даже не выходя в основе', () {
    // Сравниваем одного и того же молодого игрока в 19 и 20 лет без матчей за основу.
    final dataYoung = baseData.cloneForCareer();
    final stateYoung = newCareer(dataYoung, seed: 5);
    final dataOlder = baseData.cloneForCareer();
    final stateOlder = newCareer(dataOlder, seed: 5);

    Player? youngster;
    for (final entry in stateYoung.players.entries) {
      if (entry.value.clubId != arsenalId) continue;
      final player = dataYoung.playerById(entry.key)!;
      if (player.positionGroup != 'GK' && player.age <= 19 && player.potential - player.overall >= 4) {
        youngster = player;
        break;
      }
    }
    expect(youngster, isNotNull);
    final older = dataOlder.playerById(youngster!.id)!;
    older.age = 20;
    for (final state in [stateYoung, stateOlder]) {
      final ps = state.players[youngster.id]!;
      ps.minutesPlayed = 0;
      ps.appearances = 0;
      ps.trainingProgress = 0;
    }
    for (var week = 0; week < 3; week++) {
      final date = DateTime(2025, 10, 6).add(Duration(days: 7 * week));
      TrainingEngine.weeklyUpdate(dataYoung, stateYoung, date);
      TrainingEngine.weeklyUpdate(dataOlder, stateOlder, date);
    }
    final progressYoung = stateYoung.players[youngster.id]!.trainingProgress;
    final progressOlder = stateOlder.players[youngster.id]!.trainingProgress;
    expect(progressYoung, greaterThan(progressOlder * 1.4), reason: 'Игрок до 19 лет должен получать опыт молодёжной команды');

    // Аналогично для игроков ИИ при недельной оценке.
    final dataAiYoung = baseData.cloneForCareer();
    final stateAiYoung = newCareer(dataAiYoung, seed: 6);
    final dataAiOlder = baseData.cloneForCareer();
    final stateAiOlder = newCareer(dataAiOlder, seed: 6);
    Player? aiYoungster;
    for (final club in dataAiYoung.clubs) {
      if (club.leagueId != 'league:eng_premier' || club.id == arsenalId) continue;
      for (final player in dataAiYoung.playersOfClub(club.id)) {
        if (player.positionGroup != 'GK' && player.age <= 19 && player.potential - player.overall >= 4) {
          aiYoungster = player;
          break;
        }
      }
      if (aiYoungster != null) break;
    }
    expect(aiYoungster, isNotNull);
    final aiOlder = dataAiOlder.playerById(aiYoungster!.id)!;
    aiOlder.age = 20;
    final clubStateYoung = stateAiYoung.clubState(aiYoungster.clubId!)!;
    final clubStateOlder = stateAiOlder.clubState(aiYoungster.clubId!)!;
    clubStateYoung.matchesPlayed = 10;
    clubStateOlder.matchesPlayed = 10;
    final date = DateTime(2025, 10, 6);
    ProgressionEngine.weekly(dataAiYoung, stateAiYoung, date);
    ProgressionEngine.weekly(dataAiOlder, stateAiOlder, date);
    expect(
      stateAiYoung.players[aiYoungster.id]!.trainingProgress,
      greaterThan(stateAiOlder.players[aiYoungster.id]!.trainingProgress * 1.4),
    );
  });

  test('скаутинг подбирает реалистичные цели под потребности, бюджет и репутацию', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data, seed: 9);
    // Создаём явную потребность: убираем одного вратаря из состава.
    final gks = [
      for (final entry in state.players.entries)
        if (entry.value.clubId == arsenalId && data.playerById(entry.key)!.positionGroup == 'GK') entry.key,
    ];
    expect(gks.length, greaterThanOrEqualTo(2));
    state.players[gks.first]!.clubId = null;

    final clubState = state.clubState(arsenalId)!;
    final budget = clubState.transferBudgetEur;
    final wageBudget = clubState.wageBudgetEurPerWeek;
    final wageBill = TransferEngine.wageBill(state, arsenalId);
    final recommendations = ScoutingEngine.recommendations(data, state);
    expect(recommendations, isNotEmpty);
    expect(recommendations.any((rec) => rec.slot == 'GK'), isTrue, reason: 'Скауты должны найти вратаря при нехватке');
    expect(recommendations.length, lessThanOrEqualTo(8));
    expect(recommendations.map((rec) => rec.playerId).toSet().length, recommendations.length);
    for (final rec in recommendations) {
      final player = data.playerById(rec.playerId)!;
      final ps = state.players[rec.playerId]!;
      expect(ps.clubId, isNot(arsenalId));
      expect(player.age, lessThanOrEqualTo(32));
      expect(rec.askingPriceEur, lessThanOrEqualTo(budget));
      expect(rec.askingPriceEur == 0, ps.clubId == null);
      expect(wageBill + rec.wageDemandEur, lessThanOrEqualTo(wageBudget));
      expect(rec.estimatedMin, inInclusiveRange(40, 99));
      expect(rec.estimatedMax, inInclusiveRange(rec.estimatedMin, 99));
      expect(rec.reason, isNotEmpty);
      expect(ScoutingEngine.slotNamesRu[rec.slot], isNotNull);
      if (ps.clubId != null) {
        expect(rec.askingPriceEur, TransferEngine.askingPrice(data, state, rec.playerId));
        final fromClub = data.clubById(ps.clubId!)!;
        if (player.overall >= 80 && player.age >= 23 && player.age <= 29) {
          expect(fromClub.reputation - data.clubById(arsenalId)!.reputation, lessThanOrEqualTo(12));
        }
      }
    }
    // Повторный вызов в тот же день детерминирован.
    final again = ScoutingEngine.recommendations(data, state);
    expect(again.map((rec) => rec.playerId).toList(), recommendations.map((rec) => rec.playerId).toList());
    final perSlot = <String, int>{};
    for (final rec in recommendations) {
      perSlot[rec.slot] = (perSlot[rec.slot] ?? 0) + 1;
    }
    expect(perSlot.values.every((count) => count <= 2), isTrue);
  });

  test('еженедельные слухи и медиа: публикации появляются в ленте новостей, без клуба — нет', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data, seed: 21);
    final newsBefore = state.newsFeed.length;
    final inboxBefore = state.inbox.length;
    final sharedCount = state.players.length;
    // Ищем дату, когда СМИ публикуют заметку.
    String? title;
    for (var week = 0; week < 12 && title == null; week++) {
      title = MediaEngine.weekly(data, state, DateTime(2025, 9, 1).add(Duration(days: 7 * week)));
    }
    expect(title, isNotNull);
    expect(state.newsFeed.length, newsBefore + 1);
    expect(state.inbox.length, inboxBefore);
    expect(state.newsFeed.first.category, 'media');
    expect(state.newsFeed.first.headline, title);
    expect(state.newsFeed.first.body, isNotEmpty);
    expect(state.players.length, sharedCount);

    // Без клуба (после увольнения) медиа-сводка не генерируется.
    state.clubId = '';
    expect(MediaEngine.weekly(data, state, DateTime(2025, 12, 1)), isNull);
  });
}
