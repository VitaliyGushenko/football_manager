import 'dart:convert';
import 'dart:io';

import 'package:footballmanager_sim/coach_career_sim.dart';

/// Калибровочный отчёт живого (continuous) движка матча.
///
/// Запуск из packages/sim:
///   dart run tool/match_calibration_report.dart [количество матчей]
///
/// Печатает средние показатели на матч: голы, удары, xG, владение, пасы и
/// процент точности, угловые, фолы, карточки, пенальти, распределение исходов.
/// Используется для контроля реализма после изменений движка.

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
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
  );
}

void main(List<String> args) {
  final count = args.isNotEmpty ? (int.tryParse(args.first) ?? 30) : 30;
  final data = _loadData(_projectRoot()).cloneForCareer();
  final pool = data
      .fixturesOfLeague('league:eng_premier')
      .where((f) => f.homeClubId != 'club:eng_arsenal' && f.awayClubId != 'club:eng_arsenal')
      .toList();
  // Равномерная выборка по всему сезону, а не первые N матчей подряд: иначе
  // в выборку попадают только первые туры и средние показатели смещаются.
  final step = pool.isEmpty ? 1 : (pool.length / count).floor().clamp(1, pool.length);
  final fixtures = <Fixture>[];
  for (var i = 0; i < pool.length && fixtures.length < count; i += step) {
    fixtures.add(pool[i]);
  }
  if (fixtures.isEmpty) {
    stdout.writeln('Нет матчей для калибровки.');
    return;
  }
  var goals = 0;
  var homeWins = 0;
  var draws = 0;
  var awayWins = 0;
  var shots = 0;
  var onTarget = 0;
  var xg = 0.0;
  var passes = 0;
  var completed = 0;
  var corners = 0;
  var fouls = 0;
  var yellows = 0;
  var reds = 0;
  var homePossession = 0.0;
  const livelinessKeys = <String>[
    'progressivePasses',
    'backwardPassesOwnThird',
    'dribbles',
    'successfulDribbles',
    'interceptions',
    'tackles',
    'tacklesWon',
    'tacklesToLoose',
    'looseBallWins',
    'secondBalls',
    'aerialDuels',
    'aerialWon',
    'gkClaims',
    'blocks',
  ];
  final liveliness = <String, num>{for (final k in livelinessKeys) k: 0};
  final sw = Stopwatch()..start();
  for (final fixture in fixtures) {
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Калибровка',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 17,
    );
    final session = ContinuousMatchSession(data: data, state: state, fixture: fixture);
    var guard = 0;
    while (session.phase != MatchPhase.finished && guard++ < 20000) {
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        continue;
      }
      session.advance(0.1);
    }
    final report = session.report;
    if (report == null) continue;
    goals += report.homeScore + report.awayScore;
    if (report.homeScore > report.awayScore) {
      homeWins++;
    } else if (report.homeScore == report.awayScore) {
      draws++;
    } else {
      awayWins++;
    }
    final s = report.stats;
    shots += s.homeShots + s.awayShots;
    onTarget += s.homeShotsOnTarget + s.awayShotsOnTarget;
    xg += s.homeXg + s.awayXg;
    passes += s.homePasses + s.awayPasses;
    completed += s.homeCompletedPasses + s.awayCompletedPasses;
    corners += s.homeCorners + s.awayCorners;
    fouls += s.homeFouls + s.awayFouls;
    yellows += s.homeYellowCards + s.awayYellowCards;
    reds += s.homeRedCards + s.awayRedCards;
    homePossession += s.homePossession;
    final live = session.debugLivelinessMetrics;
    for (final k in livelinessKeys) {
      liveliness[k] = liveliness[k]! + (live[k] ?? 0);
    }
  }
  sw.stop();
  final n = fixtures.length;
  String f(num v, [int digits = 2]) => v.toStringAsFixed(digits);
  stdout
    ..writeln('Калибровка живого движка: матчей $n, время ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} с')
    ..writeln('Голы/матч: ${f(goals / n)}')
    ..writeln('Исходы: дома ${(homeWins * 100 / n).round()}%, ничьи ${(draws * 100 / n).round()}%, в гостях ${(awayWins * 100 / n).round()}%')
    ..writeln('Удары/матч: ${f(shots / n, 1)} (в створ ${f(onTarget / n, 1)})')
    ..writeln('xG/матч: ${f(xg / n)} (сумма xG / голы: ${f(goals == 0 ? 0 : xg / goals)})')
    ..writeln('Владение хозяев: ${f(homePossession / n, 1)}%')
    ..writeln('Пасы/матч: ${f(passes / n, 0)}, точность: ${f(passes == 0 ? 0 : completed * 100 / passes, 1)}%')
    ..writeln('Угловые/матч: ${f(corners / n, 1)}, фолы/матч: ${f(fouls / n, 1)}, ЖК/матч: ${f(yellows / n, 2)}, КК/матч: ${f(reds / n, 3)}')
    ..writeln(
      'Живость/матч: прогрессивные пасы ${f(liveliness['progressivePasses']! / n, 1)}, '
      'назад в своей трети ${f(liveliness['backwardPassesOwnThird']! / n, 1)}, '
      'дриблинг ${f(liveliness['dribbles']! / n, 1)} (успешно ${f(liveliness['successfulDribbles']! / n, 1)}), '
      'отборы ${f(liveliness['tackles']! / n, 1)} (чистых ${f(liveliness['tacklesWon']! / n, 1)}, в борьбу ${f(liveliness['tacklesToLoose']! / n, 1)}, '
      'доля борьбы ${f(liveliness['tacklesWon']! + liveliness['tacklesToLoose']! == 0 ? 0 : liveliness['tacklesToLoose']! * 100 / (liveliness['tacklesWon']! + liveliness['tacklesToLoose']!), 0)}%), '
      'перехваты ${f(liveliness['interceptions']! / n, 1)}',
    )
    ..writeln(
      'Живость-2/матч: подборы ${f(liveliness['looseBallWins']! / n, 1)}, '
      'второй темп ${f(liveliness['secondBalls']! / n, 1)}, '
      'верховые дуэли ${f(liveliness['aerialDuels']! / n, 1)} (выиграно ${f(liveliness['aerialWon']! / n, 1)}), '
      'выходы вратаря ${f(liveliness['gkClaims']! / n, 1)}, '
      'блоки ${f(liveliness['blocks']! / n, 1)}',
    );
}
