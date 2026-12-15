import 'dart:convert';
import 'dart:io';

import 'package:footballmanager_sim/coach_career_sim.dart';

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

void main() {
  final root = _projectRoot();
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
  final data = GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
  );

  const userClubId = 'club:eng_arsenal';
  final state = CareerState.create(
    data: data,
    clubId: userClubId,
    coachName: 'Отчёт',
    coachNationality: 'Россия',
    coachAge: 35,
    careerSeed: 1,
  );

  final sw = Stopwatch()..start();
  var matches = 0;
  var totalHomeXg = 0.0;
  var totalAwayXg = 0.0;
  var totalHomeWin = 0.0;
  var totalDraw = 0.0;
  var totalAwayWin = 0.0;
  var totalHomePossession = 0.0;
  var totalHomeShots = 0.0;
  var totalAwayShots = 0.0;
  var totalHomeFouls = 0.0;
  var totalHomeYellows = 0.0;
  var totalHomeEntries = 0.0;

  final leagueIds = data.leagues.map((league) => league.id).toSet();
  for (final entry in data.fixturesByLeague.entries) {
    if (!leagueIds.contains(entry.key)) continue;
    for (final fixture in entry.value) {
      final homeClub = data.clubById(fixture.homeClubId);
      final awayClub = data.clubById(fixture.awayClubId);
      if (homeClub == null || awayClub == null) continue;
      final homeIsUser = homeClub.id == userClubId;
      final awayIsUser = awayClub.id == userClubId;

      final homePlan = homeIsUser ? state.tacticalPlan : OpponentPlanBuilder.forClub(homeClub);
      final awayPlan = awayIsUser ? state.tacticalPlan : OpponentPlanBuilder.forClub(awayClub);
      final home = ResolvedTacticalPlan.resolve(
        data: data,
        state: state,
        clubId: homeClub.id,
        plan: homePlan,
        useUserSelection: homeIsUser,
      );
      final away = ResolvedTacticalPlan.resolve(
        data: data,
        state: state,
        clubId: awayClub.id,
        plan: awayPlan,
        useUserSelection: awayIsUser,
      );

      final expected = TacticalModel.expected(home: home, away: away);
      matches++;
      totalHomeXg += expected.home.xg;
      totalAwayXg += expected.away.xg;
      totalHomeWin += expected.homeWinProbability;
      totalDraw += expected.drawProbability;
      totalAwayWin += expected.awayWinProbability;
      totalHomePossession += expected.home.possession;
      totalHomeShots += expected.home.shots;
      totalAwayShots += expected.away.shots;
      totalHomeFouls += expected.home.fouls;
      totalHomeYellows += expected.home.yellowCards;
      totalHomeEntries += expected.home.finalThirdEntries;
    }
  }
  sw.stop();

  String pct(double value) => '${(value / matches * 100).toStringAsFixed(1)}%';
  print('Матчей в выборке: $matches, время расчёта: ${sw.elapsedMilliseconds} мс');
  print('Ожидаемые голы за матч: ${((totalHomeXg + totalAwayXg) / matches).toStringAsFixed(2)} '
      '(хозяева ${(totalHomeXg / matches).toStringAsFixed(2)}, гости ${(totalAwayXg / matches).toStringAsFixed(2)})');
  print('Модельные вероятности: дом. победа ${pct(totalHomeWin)}, ничья ${pct(totalDraw)}, гостевая ${pct(totalAwayWin)}');
  print('Владение хозяев: ${(totalHomePossession / matches * 100).toStringAsFixed(1)}%');
  print('Удары: хозяева ${(totalHomeShots / matches).toStringAsFixed(1)}, гости ${(totalAwayShots / matches).toStringAsFixed(1)}');
  print('Фолы хозяев: ${(totalHomeFouls / matches).toStringAsFixed(1)}, жёлтые: ${(totalHomeYellows / matches).toStringAsFixed(2)}');
  print('Входы в финальную треть хозяев: ${(totalHomeEntries / matches).toStringAsFixed(1)}');

  // Наглядные эффекты рычагов на примере одного матча.
  final sampleFixture = data.fixturesByLeague['league:eng_premier']!.firstWhere(
    (f) => f.homeClubId == userClubId || f.awayClubId == userClubId,
  );
  final homeClub = data.clubById(sampleFixture.homeClubId)!;
  final awayClub = data.clubById(sampleFixture.awayClubId)!;
  final userHome = homeClub.id == userClubId;
  final baseUserPlan = state.tacticalPlan;
  final baseUser = ResolvedTacticalPlan.resolve(
    data: data,
    state: state,
    clubId: userClubId,
    plan: baseUserPlan,
    useUserSelection: true,
  );
  final opponent = ResolvedTacticalPlan.resolve(
    data: data,
    state: state,
    clubId: userHome ? awayClub.id : homeClub.id,
    plan: OpponentPlanBuilder.forClub(userHome ? awayClub : homeClub),
    useUserSelection: false,
  );
  final userBaseProfile = TacticalModel.profile(baseUser, opponent: opponent);
  print('\nПример: $userClubId против ${userHome ? awayClub.name : homeClub.name}');
  print('База: xG ${userBaseProfile.attackMultiplier.toStringAsFixed(3)} / уязвимость '
      '${userBaseProfile.vulnerabilityMultiplier.toStringAsFixed(3)}, '
      'владение-логит ${userBaseProfile.possessionLogit.toStringAsFixed(3)}, '
      'коридоры ${userBaseProfile.corridorShares.map((v) => (v * 100).round()).toList()}');

  void report(String label, TacticalPlan variant) {
    final resolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: userClubId,
      plan: variant,
      useUserSelection: true,
    );
    final profile = TacticalModel.profile(resolved, opponent: opponent);
    print('$label: xG×${profile.attackMultiplier.toStringAsFixed(3)} '
        'уязв.×${profile.vulnerabilityMultiplier.toStringAsFixed(3)} '
        'влад.лог.${profile.possessionLogit.toStringAsFixed(3)} '
        'коридоры ${profile.corridorShares.map((v) => (v * 100).round()).toList()}');
  }

  report('Атакующая ментальность', baseUserPlan.copyWith(mentality: 'attacking'));
  report('Высокая линия', baseUserPlan.copyWith(defensiveLine: 2));
  report('Низкая линия', baseUserPlan.copyWith(defensiveLine: 0));
  report('Высокий прессинг', baseUserPlan.copyWith(pressing: 2));
  report('Низкий прессинг', baseUserPlan.copyWith(pressing: 0));
  report('Длинный пас', baseUserPlan.copyWith(passingStyle: 2));
  report('Короткий пас', baseUserPlan.copyWith(passingStyle: 0));
  report('Акцент влево', baseUserPlan.copyWith(attackFocus: 'left'));
  report('Акцент вправо', baseUserPlan.copyWith(attackFocus: 'right'));
}
