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

  final state = CareerState.create(
    data: data,
    clubId: 'club:eng_arsenal',
    coachName: 'Отчёт',
    coachNationality: 'Россия',
    coachAge: 35,
    careerSeed: 1,
  );

  final sw = Stopwatch()..start();
  final result = CareerEngine.advanceToEndOfSeason(data, state);
  sw.stop();

  var homeWins = 0;
  var draws = 0;
  var awayWins = 0;
  var goals = 0;
  var bigWins = 0;
  for (final entry in state.results.entries) {
    final r = entry.value;
    goals += r.homeScore + r.awayScore;
    if (r.homeScore > r.awayScore) {
      homeWins++;
    } else if (r.homeScore == r.awayScore) {
      draws++;
    } else {
      awayWins++;
    }
    if ((r.homeScore - r.awayScore).abs() >= 5) bigWins++;
  }
  final matches = state.results.length;
  print('Симуляция сезона: ${sw.elapsedMilliseconds} мс, матчей: $matches, завершён: ${result.seasonFinished}');
  print('Трансферов за сезон: ${state.transferHistory.length}');
  print('Голов за матч: ${(goals / matches).toStringAsFixed(2)}');
  print('Домашние победы: ${(homeWins * 100 / matches).toStringAsFixed(1)}%');
  print('Ничьи: ${(draws * 100 / matches).toStringAsFixed(1)}%');
  print('Гостевые победы: ${(awayWins * 100 / matches).toStringAsFixed(1)}%');
  print('Разгромы (5+): ${(bigWins * 100 / matches).toStringAsFixed(2)}%');

  var arsenalYellows = 0;
  var arsenalGoals = 0;
  for (final entry in state.players.entries) {
    final ps = entry.value;
    if (ps.clubId != 'club:eng_arsenal') continue;
    arsenalYellows += ps.yellowCards;
    arsenalGoals += ps.goals;
  }
  final arsenalRow = LeagueTable.compute(data, state, 'league:eng_premier').firstWhere((r) => r.clubId == 'club:eng_arsenal');
  print('Арсенал: матчей — ${arsenalRow.played}, голов игроков — $arsenalGoals, жёлтых — $arsenalYellows');

  for (final league in data.leagues) {
    final table = LeagueTable.compute(data, state, league.id);
    print('\n${league.name}:');
    for (var i = 0; i < 5 && i < table.length; i++) {
      final row = table[i];
      final club = data.clubById(row.clubId);
      print('  ${i + 1}. ${club?.name ?? row.clubId} — ${row.points} очк, ${row.goalsFor}:${row.goalsAgainst}');
    }
    final bottom = table.last;
    print('  ... ${table.length}. ${data.clubById(bottom.clubId)?.name} — ${bottom.points} очк');
  }
}
