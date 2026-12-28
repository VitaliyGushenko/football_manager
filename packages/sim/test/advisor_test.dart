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

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer(GameData data) => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 13,
      );

  test('SquadProfile считает потребности состава, а скауты используют ту же модель', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final profile = SquadProfile.build(data, state, arsenalId);
    expect(profile.roster, isNotEmpty);
    expect(profile.teamLevel, greaterThan(70));
    expect(profile.wageBillEur, TransferEngine.wageBill(state, arsenalId));
    expect(profile.transferBudgetEur, state.clubState(arsenalId)!.transferBudgetEur);
    expect(profile.wageRoomEur, greaterThanOrEqualTo(0));

    // Убираем одного вратаря — появляется потребность в глубине на позиции GK.
    final gks = [
      for (final entry in state.players.entries)
        if (entry.value.clubId == arsenalId && data.playerById(entry.key)!.positionGroup == 'GK') entry.key,
    ];
    expect(gks.length, greaterThanOrEqualTo(2));
    state.players[gks.first]!.clubId = null;
    final after = SquadProfile.build(data, state, arsenalId);
    final gkNeed = after.needForSlot('GK');
    expect(gkNeed, isNotNull);
    expect(gkNeed!.kind, 'depth');
    expect(gkNeed.reason, contains('нужна глубина'));
    for (var i = 1; i < after.needs.length; i++) {
      expect(after.needs[i - 1].priority >= after.needs[i].priority, isTrue);
    }

    final recommendations = ScoutingEngine.recommendations(data, state);
    expect(recommendations.any((rec) => rec.slot == 'GK'), isTrue);
    expect(recommendations.firstWhere((rec) => rec.slot == 'GK').reason, contains('нужна глубина'));
  });

  test('TransferAdvisor объясняет вердикт по игроку и блокировки с числами', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    state.clubState(arsenalId)!
      ..transferBudgetEur = 500000000
      ..wageBudgetEurPerWeek = 10000000;

    // Игрок другой команды: вердикт, причины и точные финансовые расчёты.
    final targetEntry = state.players.entries.firstWhere((entry) {
      final ps = entry.value;
      final player = data.playerById(entry.key);
      if (player == null || ps.clubId == null || ps.clubId == arsenalId) return false;
      if (ps.loanParentClubId != null) return false;
      return player.overall >= 78 && player.overall <= 86;
    });
    final targetId = targetEntry.key;
    final verdict = TransferAdvisor.evaluate(data, state, targetId);
    expect(verdict.kind, isNot(TransferVerdictKind.ownPlayer));
    expect(verdict.kind, isNot(TransferVerdictKind.blocked));
    expect(verdict.headline, isNotEmpty);
    expect(verdict.reasons.length, greaterThanOrEqualTo(3));
    expect(verdict.askingPriceEur, TransferEngine.askingPrice(data, state, targetId));
    expect(verdict.wageDemandEur, TransferEngine.wageDemand(data, state, targetId, arsenalId));
    expect(verdict.transferBudgetAfterEur, 500000000 - verdict.askingPriceEur);
    expect(verdict.wageRoomAfterEur, lessThanOrEqualTo(10000000 - verdict.wageDemandEur));

    // Свой игрок.
    final ownPlayer = data.playersOfClub(arsenalId).first;
    final ownVerdict = TransferAdvisor.evaluate(data, state, ownPlayer.id);
    expect(ownVerdict.kind, TransferVerdictKind.ownPlayer);
    expect(ownVerdict.headline, 'Игрок вашего клуба');

    // Блокировка бюджетом.
    state.clubState(arsenalId)!.transferBudgetEur = 0;
    final blocked = TransferAdvisor.evaluate(data, state, targetId);
    expect(blocked.kind, TransferVerdictKind.blocked);
    expect(blocked.headline, 'Сделка заблокирована');
    expect(blocked.reasons.any((reason) => reason.contains('трансферного бюджета')), isTrue);

    // Слишком слабый игрок не нужен команде (на позиции нет дефицита).
    state.clubState(arsenalId)!.transferBudgetEur = 500000000;
    final profile = SquadProfile.build(data, state, arsenalId);
    var foundNotNeeded = false;
    for (final entry in state.players.entries) {
      final ps = entry.value;
      final player = data.playerById(entry.key);
      if (player == null || ps.clubId == null || ps.clubId == arsenalId) continue;
      if (ps.loanParentClubId != null || player.age < 26 || player.overall > 64) continue;
      if (profile.needForSlot(SquadProfile.slotOf(player)) != null) continue;
      final seller = data.clubById(ps.clubId!);
      if (seller == null || seller.reputation - data.clubById(arsenalId)!.reputation > 12) continue;
      final candidate = TransferAdvisor.evaluate(data, state, entry.key);
      if (candidate.kind == TransferVerdictKind.notNeeded) {
        foundNotNeeded = true;
        expect(candidate.headline, 'Не нужен');
        expect(candidate.reasons.first, contains('Не усилит состав'));
        break;
      }
    }
    expect(foundNotNeeded, isTrue);

    // Свободный агент: компенсация не нужна.
    final freeEntry = state.players.entries.firstWhere((entry) {
      final ps = entry.value;
      final player = data.playerById(entry.key);
      return ps.clubId == null && player != null && player.overall >= 70 && player.overall <= 82 && player.age <= 30;
    });
    final freeVerdict = TransferAdvisor.evaluate(data, state, freeEntry.key);
    expect(freeVerdict.isFreeAgent, isTrue);
    expect(freeVerdict.askingPriceEur, 0);
    expect(freeVerdict.kind, isNot(TransferVerdictKind.blocked));
    expect(freeVerdict.reasons.any((reason) => reason.contains('Свободный агент')), isTrue);
  });

  test('TransferAdvisor подсказывает, кого продать или отдать в аренду', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final clubState = state.clubState(arsenalId)!;
    clubState.matchesPlayed = 10;
    final player = data.playersOfClub(arsenalId).first;
    final ps = state.players[player.id]!;
    player.age = 34;
    ps.weeklyWageEur = 250000;
    ps.appearances = 0;

    final candidates = TransferAdvisor.sellCandidates(data, state, limit: 10);
    expect(candidates, isNotEmpty);
    final target = candidates.where((candidate) => candidate.playerId == player.id).toList();
    expect(target, hasLength(1));
    expect(target.single.reason, contains('ветеран'));
    expect(target.single.reason, contains('не провёл'));
    expect(target.single.suggestion, isNotEmpty);
    expect(target.single.priority, greaterThan(0));
  });

  test('TacticsAdvisor: прогноз модели, предупреждения о составе и рекомендации', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final report = TacticsAdvisor.report(data, state);
    expect(report.clubId, arsenalId);
    expect(report.planLabel, contains(state.formation));
    expect(report.opponentName, isNotEmpty);
    expect(report.userXg, greaterThan(0));
    expect(report.opponentXg, greaterThan(0));
    expect(report.possession, inInclusiveRange(0.0, 1.0));
    expect(report.winProbability, inInclusiveRange(0.0, 1.0));
    expect(report.strengths, isNotEmpty);
    expect(report.suggestions, isNotEmpty);
    for (final suggestion in report.suggestions) {
      expect(suggestion.title, isNotEmpty);
      expect(suggestion.expectedEffect, contains('xG'));
      expect(suggestion.risk, isNotEmpty);
      expect(suggestion.plan.validate().where((issue) => issue.isError), isEmpty);
      expect(suggestion.changes, isNotEmpty);
    }
    expect(report.recentTrends, isNotEmpty);
    expect(TrainingEngine.isValidFocus(report.trainingAdvice.focusKey), isTrue);
    expect(report.trainingAdvice.reason, isNotEmpty);

    // Неподходящие качества под высокую линию и высокий прессинг дают предупреждения.
    for (final entry in state.players.entries) {
      if (entry.value.clubId != arsenalId) continue;
      final p = data.playerById(entry.key)!;
      if (const {'CB', 'LB', 'RB'}.contains(p.primaryPosition)) {
        p.attributes['pace'] = 8;
        p.attributes['acceleration'] = 8;
      }
      if (p.positionGroup != 'GK') {
        p.attributes['stamina'] = 8;
      }
    }
    state.defensiveLine = 2;
    state.pressing = 2;
    final risky = TacticsAdvisor.report(data, state);
    expect(risky.fitWarnings.any((line) => line.contains('Высокая линия обороны')), isTrue);
    expect(risky.fitWarnings.any((line) => line.contains('Высокий прессинг')), isTrue);

    // Тренды после сыгранного матча.
    final fixture = data.fixturesOfClub(arsenalId).firstWhere((f) => f.leagueId == 'league:eng_premier');
    final matchReport = MatchEngine.simulate(data: data, state: state, fixture: fixture, detailed: true);
    state.results[fixture.id] = FixtureResult(homeScore: matchReport.homeScore, awayScore: matchReport.awayScore);
    PlayerStatsEngine.applyMatch(data, state, matchReport, fixture: fixture);
    final withMatch = TacticsAdvisor.report(data, state);
    expect(withMatch.recentTrends.first, contains('Последние 1 матч'));

    // Совет по тренировкам реагирует на высокий темп.
    state.tempo = 2;
    state.pressing = 1;
    expect(TacticsAdvisor.trainingAdvice(data, state).focusKey, 'physical');
    state.tempo = 1;
    expect(TacticsAdvisor.trainingAdvice(data, state).focusKey, 'balanced');
  });

  test('BoardAdvisor прогнозирует бюджет и предупреждает о превышении ведомости', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final forecast = BoardAdvisor.forecast(data, state);
    expect(forecast.monthlyRevenueEur, greaterThan(0));
    expect(forecast.monthlyWagesEur, greaterThan(0));
    expect(forecast.monthlyOperatingCostsEur, greaterThan(0));
    expect(
      forecast.monthlyNetEur,
      forecast.monthlyRevenueEur - forecast.monthlyWagesEur - forecast.monthlyOperatingCostsEur,
    );
    expect(forecast.balanceAfter3MonthsEur, forecast.balanceNowEur + forecast.monthlyNetEur * 3);
    expect(
      forecast.tvRevenueEur +
          forecast.commercialRevenueEur +
          forecast.matchdayRevenueEur +
          forecast.sponsorMonthlyEur,
      forecast.monthlyRevenueEur,
    );
    expect(forecast.warnings, isNotEmpty);

    final clubState = state.clubState(arsenalId)!;
    clubState.wageBudgetEurPerWeek = 1000;
    final over = BoardAdvisor.forecast(data, state);
    expect(over.warnings.any((line) => line.contains('превышает бюджет')), isTrue);
  });
}
