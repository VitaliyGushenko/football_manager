import 'dart:convert';
import 'dart:io';

import 'package:footballmanager_sim/coach_career_sim.dart';

/// Замер производительности боевого continuous-движка и контракта рендера.
///
/// Запуск из packages/sim:
///   dart run tool/continuous_performance_report.dart [количество матчей]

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
  final count = args.isNotEmpty ? (int.tryParse(args.first) ?? 5) : 5;
  final data = _loadData(_projectRoot()).cloneForCareer();
  final fixtures = data
      .fixturesOfLeague('league:eng_premier')
      .where((f) => f.homeClubId != 'club:eng_arsenal' && f.awayClubId != 'club:eng_arsenal')
      .take(count)
      .toList();
  final state = CareerState.create(
    data: data,
    clubId: 'club:eng_arsenal',
    coachName: 'Перф',
    coachNationality: 'Россия',
    coachAge: 35,
    careerSeed: 5,
  );
  var advanceMicros = 0;
  var frameMicros = 0;
  var interpMicros = 0;
  var steps = 0;
  var frames = 0;
  var interpFrames = 0;
  final advanceSamples = <int>[];
  final frameSamples = <int>[];
  final interpSamples = <int>[];
  for (final fixture in fixtures) {
    final session = ContinuousMatchSession(data: data, state: state, fixture: fixture);
    var guard = 0;
    while (session.phase != MatchPhase.finished && guard++ < 20000) {
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        continue;
      }
      final sw = Stopwatch()..start();
      session.advance(0.05);
      sw.stop();
      advanceMicros += sw.elapsedMicroseconds;
      advanceSamples.add(sw.elapsedMicroseconds);
      steps++;
      if (steps % 40 == 0) {
        final fw = Stopwatch()..start();
        session.renderFrame();
        fw.stop();
        frameMicros += fw.elapsedMicroseconds;
        frameSamples.add(fw.elapsedMicroseconds);
        frames++;
        final iw = Stopwatch()..start();
        session.renderFrameInterpolated(0.5);
        iw.stop();
        interpMicros += iw.elapsedMicroseconds;
        interpSamples.add(iw.elapsedMicroseconds);
        interpFrames++;
      }
    }
  }
  String ms(int micros, int n) => n == 0 ? 'n/a' : '${(micros / n / 1000).toStringAsFixed(3)} мс';
  double percentile(List<int> values, double p) {
    if (values.isEmpty) return 0;
    final sorted = [...values]..sort();
    final idx = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
    return sorted[idx] / 1000.0;
  }
  String pLine(List<int> values) =>
      'p50 ${percentile(values, 0.50).toStringAsFixed(3)} мс, '
      'p95 ${percentile(values, 0.95).toStringAsFixed(3)} мс, '
      'p99 ${percentile(values, 0.99).toStringAsFixed(3)} мс';
  stdout
    ..writeln('Матчей: ${fixtures.length}, шагов симуляции: $steps')
    ..writeln('Шаг advance(0.05): ${ms(advanceMicros, steps)} (всего ${(advanceMicros / 1e6).toStringAsFixed(2)} с); ${pLine(advanceSamples)}')
    ..writeln('renderFrame(): ${ms(frameMicros, frames)}; ${pLine(frameSamples)}')
    ..writeln('renderFrameInterpolated(): ${ms(interpMicros, interpFrames)}; ${pLine(interpSamples)}')
    ..writeln('Бюджет: шаг симуляции < 10 мс (бюджет 20 Гц тика 50 мс), renderFrame p95 < 16.7 мс (60 fps).');
}
