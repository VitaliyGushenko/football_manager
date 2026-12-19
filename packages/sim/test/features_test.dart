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

Map<String, dynamic> _readJson(Directory root, String path) {
  return (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();
}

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
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  late Directory root;
  late GameData data;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    root = _projectRoot();
    data = _loadData(root);
  });

  CareerState newCareer() => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 1,
      );

  test('пользовательский состав, формация и скамейка используются в матче', () {
    final state = newCareer();
    final squad = data
        .playersOfClub(arsenalId)
        .where((p) => state.players[p.id]!.isAvailable)
        .toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    final used = <String>{};
    final lineup = <String>[];
    for (final slot in formationSlots['4-4-2']!) {
      final group = slotGroup(slot);
      Player? pick;
      for (final p in squad) {
        if (!used.contains(p.id) && p.positionGroup == group) {
          pick = p;
          break;
        }
      }
      pick ??= squad.firstWhere((p) => !used.contains(p.id));
      lineup.add(pick.id);
      used.add(pick.id);
    }
    final bench = squad.where((p) => !used.contains(p.id)).take(7).map((p) => p.id).toList();

    state.formation = '4-4-2';
    state.mentality = 'attacking';
    state.pressing = 2;
    state.tempo = 2;
    state.width = 2;
    state.passingStyle = 0;
    state.lineup = lineup;
    state.bench = bench;

    final fixture = data.fixturesOfClub(arsenalId).first;
    final report = MatchEngine.simulate(data: data, state: state, fixture: fixture, detailed: true);
    final userIsHome = fixture.homeClubId == arsenalId;
    final userLineup = userIsHome ? report.homeLineup : report.awayLineup;
    expect(userLineup, lineup);

    final subs = report.events.where((e) => e.type == MatchEventType.substitution && e.clubId == arsenalId).toList();
    expect(subs, isNotEmpty);
    expect(subs.every((e) => e.playerInId != null && bench.contains(e.playerInId)), isTrue);
    expect(subs.length, lessThanOrEqualTo(5));
  });

  test('SaveCodec хранит тактику и поля разговоров; старые сейвы v1 читаются', () {
    final state = newCareer();
    state.formation = '3-5-2';
    state.mentality = 'positive';
    state.pressing = 2;
    state.tempo = 0;
    state.width = 2;
    state.passingStyle = 0;
    final ids = data.playersOfClub(arsenalId).take(18).map((p) => p.id).toList();
    state.lineup = ids.take(11).toList();
    state.bench = ids.skip(11).take(7).toList();
    final ps = state.players[ids.first]!;
    ps.starts = 12;
    ps.promisedRole = 'starter';
    ps.unfulfilledPromiseMatches = 1;
    ps.lastTalkDate = '2025-07-05';

    final encoded = SaveCodec.encode(state);
    final restored = SaveCodec.decode(encoded);
    expect(restored.formation, '3-5-2');
    expect(restored.mentality, 'positive');
    expect(restored.pressing, 2);
    expect(restored.tempo, 0);
    expect(restored.width, 2);
    expect(restored.passingStyle, 0);
    expect(restored.lineup, state.lineup);
    expect(restored.bench, state.bench);
    final restoredPs = restored.players[ids.first]!;
    expect(restoredPs.starts, 12);
    expect(restoredPs.promisedRole, 'starter');
    expect(restoredPs.unfulfilledPromiseMatches, 1);
    expect(restoredPs.lastTalkDate, '2025-07-05');

    // Сейв версии 1 без новых полей должен читаться с дефолтами.
    final legacy = (jsonDecode(encoded) as Map).cast<String, dynamic>();
    legacy['schemaVersion'] = 1;
    legacy.remove('formation');
    legacy.remove('mentality');
    legacy.remove('pressing');
    legacy.remove('tempo');
    legacy.remove('width');
    legacy.remove('passingStyle');
    legacy.remove('lineup');
    legacy.remove('bench');
    final legacyPlayers = (legacy['players'] as Map).cast<String, dynamic>();
    for (final value in legacyPlayers.values) {
      final map = (value as Map).cast<String, dynamic>();
      map.remove('starts');
      map.remove('promisedRole');
      map.remove('unfulfilledPromiseMatches');
      map.remove('lastTalkDate');
    }
    final migrated = SaveCodec.decodeMap(legacy);
    expect(SaveCodec.currentVersion, CareerState.schemaVersion);
    expect(migrated.formation, '4-3-3');
    expect(migrated.mentality, 'balanced');
    expect(migrated.lineup, isEmpty);
    expect(migrated.players[ids.first]!.starts, 0);
  });

  test('PlayerTalks: похвала, кулдаун, критика и обещание', () {
    final state = newCareer();
    final rice = data.playersByLeague.values.expand((l) => l).firstWhere((p) => p.name == 'Declan Rice');
    final ps = state.players[rice.id]!;
    ps.morale = 65;
    ps.form = 0.0;
    ps.lastTalkDate = null;

    final praise = PlayerTalks.praise(data, state, rice.id);
    expect(praise.changed, isTrue);
    expect(ps.morale, greaterThan(65));
    expect(praise.message, contains('ценит'));

    final second = PlayerTalks.praise(data, state, rice.id);
    expect(second.changed, isFalse);
    expect(second.message, contains('недавно'));

    state.date = state.date.add(const Duration(days: 10));
    expect(PlayerTalks.canTalk(state, rice.id), isTrue);

    ps.morale = 70;
    ps.form = -0.3;
    final criticism = PlayerTalks.criticize(data, state, rice.id);
    expect(criticism.changed, isTrue);
    expect(ps.form, greaterThan(-0.3));
    expect(criticism.message, contains('пользу'));

    state.date = state.date.add(const Duration(days: 10));
    final promise = PlayerTalks.promisePlayingTime(data, state, rice.id);
    expect(promise.changed, isTrue);
    expect(ps.promisedRole, 'starter');
    final again = PlayerTalks.promisePlayingTime(data, state, rice.id);
    expect(again.changed, isFalse);
    expect(again.message, contains('уже обещали'));
  });

  test('PlayerTalks: переговоры о контракте — отказ, контрпредложение, согласие', () {
    final state = newCareer();
    final rice = data.playersByLeague.values.expand((l) => l).firstWhere((p) => p.name == 'Declan Rice');
    final ps = state.players[rice.id]!;
    ps.morale = 70;
    ps.form = 0.1;
    final oldWage = ps.weeklyWageEur;
    final oldContract = ps.contractUntil;
    final demand = PlayerTalks.contractDemandWage(data, state, rice.id);
    final years = PlayerTalks.preferredContractYears(data, rice.id);
    expect(demand, greaterThan(oldWage));

    final low = PlayerTalks.proposeContract(
      data: data,
      state: state,
      playerId: rice.id,
      weeklyWageEur: (demand * 0.5).round(),
      years: years,
    );
    expect(low.accepted, isFalse);
    expect(low.changed, isFalse);
    expect(low.countered, isFalse);

    final mid = PlayerTalks.proposeContract(
      data: data,
      state: state,
      playerId: rice.id,
      weeklyWageEur: (demand * 0.9).round(),
      years: years,
    );
    expect(mid.accepted, isFalse);
    expect(mid.countered, isTrue);
    expect(mid.demandWageEur, demand);

    final moraleBefore = ps.morale;
    final ok = PlayerTalks.proposeContract(
      data: data,
      state: state,
      playerId: rice.id,
      weeklyWageEur: demand,
      years: years,
    );
    expect(ok.accepted, isTrue);
    expect(ok.changed, isTrue);
    expect(ps.weeklyWageEur, demand);
    // Продление не сокращает действующий контракт: новый срок отсчитывается
    // от более поздней из дат — текущей или уже действующей.
    final oldEndYear = int.parse(oldContract.substring(0, 4));
    final baseYear = oldEndYear > state.date.year ? oldEndYear : state.date.year;
    expect(ps.contractUntil, '${baseYear + years}-06-30');
    expect(ps.contractUntil, isNot(oldContract));
    expect(ps.morale, greaterThan(moraleBefore));
    expect(state.newsFeed.first.category, 'contract');
    expect(state.newsFeed.first.headline, contains('Контракт продлён'));
    expect(state.inbox.any((message) => message.category == 'contract'), isFalse);
  });

  test('PlayerTalks: расторжение контракта освобождает игрока и списывает компенсацию', () {
    final state = newCareer();
    final squad = data.playersOfClub(arsenalId);
    final groupCounts = <String, int>{};
    for (final p in squad) {
      groupCounts[p.positionGroup] = (groupCounts[p.positionGroup] ?? 0) + 1;
    }
    const groupMin = {'GK': 2, 'DEF': 7, 'MID': 7, 'FWD': 3};
    final cheap = squad
        .where((p) => (groupCounts[p.positionGroup] ?? 0) > (groupMin[p.positionGroup] ?? 1))
        .toList()
      ..sort((a, b) => a.weeklyWageEur.compareTo(b.weeklyWageEur));
    expect(cheap, isNotEmpty);
    final target = cheap.first;
    final ps = state.players[target.id]!;
    final balanceBefore = state.clubState(arsenalId)!.balanceEur;
    state.lineup = [target.id];

    final result = PlayerTalks.terminateContract(data: data, state: state, playerId: target.id);
    expect(result.changed, isTrue);
    expect(ps.clubId, isNull);
    expect(ps.squadNumber, isNull);
    expect(state.clubState(arsenalId)!.balanceEur, lessThan(balanceBefore));
    expect(state.lineup, isNot(contains(target.id)));
    expect(state.inbox.first.title, contains('расторгнут'));
    expect(state.ledger.any((e) => e.category == 'contract' && e.amountEur < 0), isTrue);

    final again = PlayerTalks.terminateContract(data: data, state: state, playerId: target.id);
    expect(again.changed, isFalse);
  });

  test('невыполненное обещание игрового времени снижает мораль через 3 матча', () {
    final state = newCareer();
    final squad = data.playersOfClub(arsenalId).toList()
      ..sort((a, b) => a.overall.compareTo(b.overall));
    final benchPlayer = squad.first;
    final ps = state.players[benchPlayer.id]!;
    ps.promisedRole = 'starter';
    ps.unfulfilledPromiseMatches = 0;
    ps.morale = 75;

    for (var i = 0; i < 3; i++) {
      final result = CareerEngine.advanceToNextUserMatch(data, state);
      expect(result.userMatch, isNotNull);
    }
    expect(ps.starts, 0);
    expect(ps.promisedRole, isNull);
    expect(ps.morale, lessThan(75));
    expect(state.inbox.any((item) => item.title.contains('Обещание не выполнено')), isTrue);
  });

  test('пресса до и после матча: банк вопросов, издания и влияние на мораль', () {
    final state = newCareer();
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final pre = PressConference.beforeMatch(data, state, fixture);
    expect(pre.questions, hasLength(3));
    expect(pre.questions.every((q) => q.answers.length >= 4), isTrue);
    expect(pre.questions.every((q) => q.id.isNotEmpty && q.topic.isNotEmpty), isTrue);
    expect(pre.questions.every((q) => q.journalistName.isNotEmpty && q.outletId.isNotEmpty), isTrue);

    double avgMorale() {
      final values = state.players.values.where((p) => p.clubId == arsenalId).map((p) => p.morale).toList();
      return values.reduce((a, b) => a + b) / values.length;
    }

    final before = avgMorale();
    final reaction = PressConference.apply(state, pre.questions.first, pre.questions.first.answers.first);
    expect(reaction, isNotEmpty);
    expect(avgMorale(), greaterThan(before));

    final result = CareerEngine.advanceToNextUserMatch(data, state);
    expect(result.userMatch, isNotNull);
    final post = PressConference.afterMatch(data, state, result.userMatch!);
    expect(post.questions.length, inInclusiveRange(3, 4));
    expect(post.questions.every((q) => q.answers.length >= 4), isTrue);
    final postReaction = PressConference.apply(state, post.questions.first, post.questions.first.answers.first);
    expect(postReaction, isNotEmpty);
  });
}
