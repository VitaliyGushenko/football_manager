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

  test('командная установка до матча: контекст, заявка, тональность и затухание', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final fixture = _fixture(arsenalId, burnleyId);
    var squad = TeamTalkEngine.matchdaySquad(data, state, fixture);
    expect(squad.length, greaterThanOrEqualTo(11));
    final squadIds = {
      for (final entry in state.players.entries)
        if (entry.value.clubId == arsenalId &&
            !entry.value.isYouth &&
            entry.value.isAvailable &&
            squad.any((ps) => identical(ps, entry.value)))
          entry.key,
    };
    expect(squadIds, isNotEmpty);

    // Арсенал против Бернли — фаворит: сценарий и опции из банка + «Без разговора».
    final talk = TeamTalkEngine.preMatch(data, state, fixture);
    expect(talk.preMatch, isTrue);
    expect(talk.scenario, 'favorite');
    expect(talk.contextLines, isNotEmpty);
    expect(talk.options.map((option) => option.id), containsAll(['confident', 'calm', 'none']));
    expect(talk.options.map((option) => option.id).toSet().length, talk.options.length);
    expect(talk.options.length, greaterThanOrEqualTo(4));

    // Недоступный (травмированный) игрок не получает эффект.
    String? injuredId;
    for (final entry in state.players.entries) {
      if (entry.value.clubId != arsenalId) continue;
      if (squadIds.contains(entry.key)) continue;
      injuredId = entry.key;
      entry.value.injuryWeeks = 3;
      break;
    }
    expect(injuredId, isNotNull);
    final injured = state.players[injuredId!]!;
    final injuredMoraleBefore = injured.morale;
    final injuredFormBefore = injured.form;

    // Выравниваем мораль/форму у всех доступных игроков клуба: автосостав
    // учитывает эти показатели, поэтому иначе заявка может смениться между
    // выбором состава и применением установки, и проверка станет нестабильной.
    for (final ps in state.players.values) {
      if (ps.clubId != arsenalId || !ps.isAvailable) continue;
      ps.morale = 70;
      ps.form = 0;
    }
    squad = TeamTalkEngine.matchdaySquad(data, state, fixture);
    final calm = TeamTalkEngine.applyPreMatchDetailed(
      data,
      state,
      _fixture(arsenalId, burnleyId, suffix: '1'),
      'calm',
    );
    expect(calm.applied, isTrue);
    expect(calm.reactions.length, inInclusiveRange(2, 4));
    expect(calm.reactions.every((r) => r.playerName.isNotEmpty), isTrue);
    expect(calm.effects, isNotEmpty);
    // Вся заявка получила положительный заряд, явно травмированный — нет.
    for (final ps in squad) {
      expect(ps.morale, greaterThan(70.0));
      expect(ps.form, greaterThan(0.0));
    }
    expect(injured.morale, closeTo(injuredMoraleBefore, 0.001));
    expect(injured.form, closeTo(injuredFormBefore, 0.001));

    // Повторная установка на тот же матч не даёт эффекта.
    final beforeRepeat = squad.first.morale;
    final repeated = TeamTalkEngine.applyPreMatchDetailed(
      data,
      state,
      _fixture(arsenalId, burnleyId, suffix: '1'),
      'calm',
    );
    expect(repeated.applied, isFalse);
    expect(repeated.message, contains('уже проводилась'));
    expect(squad.first.morale, closeTo(beforeRepeat, 0.001));

    // «Без разговора» ничего не меняет.
    for (final ps in squad) {
      ps.morale = 70;
      ps.form = 0;
    }
    final skipped = TeamTalkEngine.applyPreMatchDetailed(
      data,
      state,
      _fixture(arsenalId, burnleyId, suffix: 'skip'),
      'none',
    );
    expect(skipped.applied, isTrue);
    expect(skipped.skipped, isTrue);
    expect(skipped.effects, isNotEmpty);
    expect(squad.every((ps) => (ps.morale - 70).abs() < 0.001), isTrue);
    expect(squad.every((ps) => ps.form.abs() < 0.001), isTrue);

    // Против явно более сильного соперника уверенность оборачивается нервозностью.
    final data2 = baseData.cloneForCareer();
    final state2 = newCareer(data2, clubId: osasunaId);
    final strongFixture = _fixture(osasunaId, realMadridId);
    final osasunaSquad = TeamTalkEngine.matchdaySquad(data2, state2, strongFixture);
    for (final ps in osasunaSquad) {
      ps.morale = 70;
      ps.form = 0;
    }
    final strongTalk = TeamTalkEngine.preMatch(data2, state2, strongFixture);
    expect(strongTalk.subtitle, contains('Real Madrid'));
    expect(strongTalk.scenario, 'underdog');
    final strongOutcome = TeamTalkEngine.applyPreMatchDetailed(
      data2,
      state2,
      _fixture(osasunaId, realMadridId, suffix: '1'),
      'confident',
    );
    expect(strongOutcome.message, contains('занервничала'));
    expect(osasunaSquad.every((ps) => ps.morale < 70.0), isTrue);

    // «Требую максимум»: моральные игроки получают заряд, остальные — давление.
    final data3 = baseData.cloneForCareer();
    final state3 = newCareer(data3);
    final fixture3 = _fixture(arsenalId, burnleyId);
    final players3 = TeamTalkEngine.matchdaySquad(data3, state3, fixture3);
    players3[0].morale = 80;
    players3[0].form = 0;
    players3[1].morale = 50;
    players3[1].form = 0;
    TeamTalkEngine.applyPreMatchDetailed(
      data3,
      state3,
      _fixture(arsenalId, burnleyId, suffix: '1'),
      'demanding',
    );
    expect(players3[0].morale, greaterThan(80.0));
    expect(players3[0].form, greaterThan(0.0));
    expect(players3[1].morale, lessThan(50.0));
    expect(players3[1].form, lessThan(0.0));

    // «Никакого давления» поддерживает только тех, у кого низкая мораль.
    for (final ps in players3) {
      ps.morale = 70;
      ps.form = 0;
    }
    players3[0].morale = 80;
    players3[1].morale = 50;
    final relaxedBeforeLow = players3[1].morale;
    final relaxedBeforeHigh = players3[0].morale;
    TeamTalkEngine.applyPreMatchDetailed(
      data3,
      state3,
      _fixture(arsenalId, burnleyId, suffix: '2'),
      'relaxed',
    );
    expect(players3[1].morale - relaxedBeforeLow, greaterThan(players3[0].morale - relaxedBeforeHigh));

    // Повтор одного тона 3 раза подряд даёт меньший эффект.
    final data4 = baseData.cloneForCareer();
    final state4 = newCareer(data4);
    double averageMoraleGain(String suffix) {
      final fixture = _fixture(arsenalId, burnleyId, suffix: suffix);
      final squad = TeamTalkEngine.matchdaySquad(data4, state4, fixture);
      for (final ps in squad) {
        ps.morale = 70;
        ps.form = 0;
      }
      TeamTalkEngine.applyPreMatchDetailed(
        data4,
        state4,
        _fixture(arsenalId, burnleyId, suffix: suffix),
        'calm',
      );
      return squad.map((ps) => ps.morale - 70).reduce((a, b) => a + b) / squad.length;
    }

    final gain1 = averageMoraleGain('repeat1');
    averageMoraleGain('repeat2');
    final gain3 = averageMoraleGain('repeat3');
    final gain4 = averageMoraleGain('repeat4');
    expect(gain1, greaterThan(0));
    expect(gain3, lessThan(gain1));
    expect(gain4, lessThanOrEqualTo(gain3));
    expect(state4.talkMemory.length, lessThanOrEqualTo(CareerState.maxTalkMemory));

    // Память установок сохраняется и загружается из сейва.
    final decoded = CareerState.fromJson(state4.toJson());
    expect(decoded.talkMemory.length, state4.talkMemory.length);
    expect(decoded.talkMemory.first.optionId, 'calm');
    expect(decoded.talkMemory.first.scenario, 'favorite');

    // Соперник не затронут.
    final burnleyData = baseData.cloneForCareer();
    final burnleyState = newCareer(burnleyData, clubId: burnleyId);
    final burnleyPlayers = [
      for (final entry in burnleyState.players.entries)
        if (entry.value.clubId == burnleyId) entry.value,
    ];
    final burnleyBefore = burnleyPlayers.map((ps) => ps.morale).toList();
    TeamTalkEngine.applyPreMatchDetailed(
      data4,
      state4,
      _fixture(arsenalId, burnleyId, suffix: 'opponent_check'),
      'relaxed',
    );
    expect(burnleyPlayers.map((ps) => ps.morale).toList(), burnleyBefore);
  });

  test('разговор после матча: варианты по исходу, участники и память', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final squad = TeamTalkEngine.matchdaySquad(data, state, _fixture(arsenalId, burnleyId));
    String idOf(PlayerState target) => state.players.entries
        .firstWhere((entry) => identical(entry.value, target))
        .key;
    final topId = idOf(squad[0]);
    final otherId = idOf(squad[1]);
    final nonParticipant = state.players.entries.firstWhere(
      (e) => e.value.clubId == arsenalId && e.key != topId && e.key != otherId && e.value.isAvailable && !e.value.isYouth,
    );
    final top = squad[0];
    final other = squad[1];
    final nonParticipantBefore = nonParticipant.value.morale;

    // Победа.
    final winTalk = TeamTalkEngine.postMatch(
      data,
      state,
      _report(homeId: arsenalId, awayId: burnleyId, homeScore: 2, awayScore: 0),
    );
    expect(winTalk.preMatch, isFalse);
    expect(winTalk.options.map((o) => o.id), containsAll(['praise', 'focused', 'critical_win', 'none']));
    expect(winTalk.subtitle, contains('победа'));

    // Похвала: вся заявка растёт, лучший игрок матча — сильнее остальных.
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
    final praise = TeamTalkEngine.applyPostMatchDetailed(data, state, praiseReport, 'praise');
    expect(praise.applied, isTrue);
    expect(praise.reactions.length, inInclusiveRange(2, 4));
    expect(praise.reactions.any((r) => r.playerId == topId), isTrue);
    expect(top.morale - 70, greaterThan(other.morale - 70));
    expect(other.morale, greaterThan(70.0));
    expect(other.form, greaterThan(0.0));
    expect(nonParticipant.value.morale, closeTo(nonParticipantBefore, 0.001));

    // Повторный разговор после того же матча не даёт эффекта.
    final topMoraleAfter = top.morale;
    final again = TeamTalkEngine.applyPostMatchDetailed(data, state, praiseReport, 'praise');
    expect(again.applied, isFalse);
    expect(again.message, contains('уже состоялся'));
    expect(top.morale, closeTo(topMoraleAfter, 0.001));

    // Ничья и поражение: отличаются наборы опций и сообщения.
    final drawTalk = TeamTalkEngine.postMatch(
      data,
      state,
      _report(homeId: arsenalId, awayId: burnleyId, homeScore: 1, awayScore: 1),
    );
    expect(drawTalk.subtitle, contains('ничья'));
    expect(drawTalk.options.map((o) => o.id), containsAll(['support', 'analyze', 'demand']));
    other.morale = 60;
    other.form = 0;
    TeamTalkEngine.applyPostMatchDetailed(
      data,
      state,
      _report(
        homeId: arsenalId,
        awayId: burnleyId,
        homeScore: 1,
        awayScore: 1,
        ratings: {topId: 7.0, otherId: 6.0},
        fixtureId: 'fixture:talk_draw',
      ),
      'analyze',
    );
    expect(other.morale, greaterThan(60.0));
    expect(other.form, greaterThan(0.0));

    final lossTalk = TeamTalkEngine.postMatch(
      data,
      state,
      _report(homeId: arsenalId, awayId: burnleyId, homeScore: 0, awayScore: 2),
    );
    expect(lossTalk.subtitle, contains('поражение'));
    expect(lossTalk.options.map((o) => o.id), containsAll(['support', 'analyze', 'fury']));
    top.morale = 50;
    other.morale = 80;
    top.form = 0;
    other.form = 0;
    TeamTalkEngine.applyPostMatchDetailed(
      data,
      state,
      _report(
        homeId: arsenalId,
        awayId: burnleyId,
        homeScore: 0,
        awayScore: 2,
        ratings: {topId: 5.5, otherId: 6.5},
        fixtureId: 'fixture:talk_loss1',
      ),
      'support',
    );
    expect(top.morale, greaterThan(50.0));

    other.morale = 70;
    other.form = 0;
    TeamTalkEngine.applyPostMatchDetailed(
      data,
      state,
      _report(
        homeId: arsenalId,
        awayId: burnleyId,
        homeScore: 0,
        awayScore: 1,
        ratings: {topId: 5.5, otherId: 6.5},
        fixtureId: 'fixture:talk_loss2',
      ),
      'fury',
    );
    expect(other.morale, lessThan(70.0));

    // Поражение по пенальти не считается ничьей и даёт вариант «достойно вышли».
    final shootoutTalk = TeamTalkEngine.postMatch(
      data,
      state,
      MatchReport(
        fixtureId: 'fixture:talk_shootout',
        homeClubId: arsenalId,
        awayClubId: burnleyId,
        homeClubName: arsenalId,
        awayClubName: burnleyId,
        homeScore: 1,
        awayScore: 1,
        events: const [],
        stats: _stats,
        ratings: {topId: 7.0, otherId: 6.0},
        homeLineup: [topId, otherId],
        awayLineup: const [],
        motmPlayerId: null,
        motmPlayerName: null,
        detailed: false,
        shootoutHome: 3,
        shootoutAway: 4,
      ),
    );
    expect(shootoutTalk.subtitle, contains('поражение по пенальти'));
    expect(shootoutTalk.options.map((o) => o.id), contains('shootout_loss_brave'));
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

  test('молодые игроки до 23 лет получают опыт молодёжной команды, даже не выходя в основе', () {
    // Сравниваем одного и того же молодого игрока в 19 и 24 года без матчей за основу.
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
    older.age = 24;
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
    aiOlder.age = 24;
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
