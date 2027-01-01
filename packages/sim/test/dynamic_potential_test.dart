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
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map)
        .cast<String, dynamic>();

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

void main() {
  late Directory root;
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  CareerState newCareer(GameData data) => CareerState.create(
    data: data,
    clubId: arsenalId,
    coachName: 'Тестовый тренер',
    coachNationality: 'Россия',
    coachAge: 35,
    careerSeed: 7,
  );

  void seedGoodSeason(CareerState state, Player player, {int matches = 25}) {
    final ps = state.players[player.id]!;
    ps.appearances = matches;
    ps.starts = matches;
    ps.minutesPlayed = matches * 90;
    ps.goals = (matches * 0.45).round();
    ps.assists = (matches * 0.2).round();
    ps.ratingSum = 7.8 * matches;
    ps.ratingCount = matches;
    state.clubState(ps.clubId!)!.matchesPlayed = matches;
  }

  test(
    'низкий потолок растёт вместе с рейтингом при стабильно хорошей игре',
    () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final player = data
          .playersOfClub(arsenalId)
          .firstWhere((p) => p.positionGroup != 'GK');
      player.age = 24;
      player.overall = 70;
      player.potential = 70;
      state.players[player.id]!.seasonStartOverall = 70;
      state.players[player.id]!.seasonStartPotential = 70;
      seedGoodSeason(state, player);

      for (var week = 0; week < 20; week++) {
        TrainingEngine.weeklyUpdate(
          data,
          state,
          DateTime(2025, 9, 1).add(Duration(days: 7 * week)),
        );
        expect(player.overall, lessThanOrEqualTo(player.potential));
      }

      expect(
        player.potential,
        greaterThan(70),
        reason: 'Хорошая игра должна поднять потолок',
      );
      expect(
        player.overall,
        greaterThan(70),
        reason: 'Вместе с потенциалом растёт и рейтинг',
      );
      expect(
        state.players[player.id]!.potentialSeasonDelta(player.potential),
        greaterThan(0),
      );
      expect(state.playerDevelopment[player.id]!.potential, player.potential);
      expect(state.playerDevelopment[player.id]!.overall, player.overall);
    },
  );

  test('звезда 85/85 без игрового времени теряет и рейтинг, и потенциал', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final player = data
        .playersOfClub(arsenalId)
        .firstWhere((p) => p.positionGroup != 'GK');
    player.age = 27;
    player.overall = 85;
    player.potential = 85;
    final ps = state.players[player.id]!;
    ps.seasonStartOverall = 85;
    ps.seasonStartPotential = 85;
    ps.appearances = 1;
    ps.minutesPlayed = 10;
    ps.ratingSum = 6.8;
    ps.ratingCount = 1;
    state.clubState(arsenalId)!.matchesPlayed = 20;

    for (var week = 0; week < 15; week++) {
      TrainingEngine.weeklyUpdate(
        data,
        state,
        DateTime(2025, 9, 1).add(Duration(days: 7 * week)),
      );
    }

    expect(
      player.potential,
      lessThan(85),
      reason: 'Без практики потолок должен падать',
    );
    expect(
      player.overall,
      lessThan(85),
      reason: 'Рейтинг должен падать вместе с потенциалом',
    );
    expect(player.overall, lessThanOrEqualTo(player.potential));
    expect(state.players[player.id]!.potentialMomentum, lessThanOrEqualTo(0));
  });

  test(
    'провальные оценки при регулярной игре тоже снижают потенциал и рейтинг',
    () {
      final data = baseData.cloneForCareer();
      final state = newCareer(data);
      final player = data
          .playersOfClub(arsenalId)
          .firstWhere((p) => p.positionGroup != 'GK');
      player.age = 25;
      player.overall = 75;
      player.potential = 75;
      final ps = state.players[player.id]!;
      ps.appearances = 20;
      ps.starts = 20;
      ps.minutesPlayed = 20 * 90;
      ps.ratingSum = 5.5 * 20;
      ps.ratingCount = 20;
      state.clubState(arsenalId)!.matchesPlayed = 20;

      for (var week = 0; week < 18; week++) {
        TrainingEngine.weeklyUpdate(
          data,
          state,
          DateTime(2025, 9, 1).add(Duration(days: 7 * week)),
        );
      }

      expect(player.potential, lessThan(75));
      expect(player.overall, lessThan(75));
      expect(player.overall, lessThanOrEqualTo(player.potential));
    },
  );

  test('динамический потенциал работает и для игроков ИИ', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    Club? aiClub;
    for (final club in data.clubs) {
      if (club.leagueId == 'league:esp_la_liga') {
        aiClub = club;
        break;
      }
    }
    expect(aiClub, isNotNull);
    final squad = data
        .playersOfClub(aiClub!.id)
        .where((p) => p.positionGroup != 'GK')
        .toList();
    expect(squad.length, greaterThanOrEqualTo(2));
    final benchStar = squad[0];
    final performer = squad[1];
    benchStar.age = 27;
    benchStar.overall = 85;
    benchStar.potential = 85;
    final benchPs = state.players[benchStar.id]!;
    benchPs.appearances = 0;
    benchPs.minutesPlayed = 0;
    performer.age = 24;
    performer.overall = 72;
    performer.potential = 72;
    seedGoodSeason(state, performer, matches: 25);
    state.clubState(aiClub.id)!.matchesPlayed = 25;

    var potentialImproved = 0;
    var potentialDeclined = 0;
    for (var month = 0; month < 5; month++) {
      final report = ProgressionEngine.monthly(
        data,
        state,
        DateTime(2025, 9, 1).add(Duration(days: 30 * month)),
      );
      potentialImproved += report.potentialImproved;
      potentialDeclined += report.potentialDeclined;
    }

    expect(benchStar.potential, lessThan(85));
    expect(benchStar.overall, lessThan(85));
    expect(performer.potential, greaterThan(72));
    expect(performer.overall, greaterThan(72));
    expect(potentialImproved, greaterThan(0));
    expect(potentialDeclined, greaterThan(0));
    expect(
      state.playerDevelopment[performer.id]!.potential,
      performer.potential,
    );
  });

  test('баланс потенциала сохраняется в сейве, а старые сейвы получают значения по умолчанию', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final player = data.playersOfClub(arsenalId).first;
    final ps = state.players[player.id]!;
    ps.potentialMomentum = 4.25;

    final restored = SaveCodec.decode(SaveCodec.encode(state));
    expect(restored.players[player.id]!.potentialMomentum, closeTo(4.25, 1e-9));
    expect(
      restored.players[player.id]!.seasonStartPotential,
      ps.seasonStartPotential,
    );

    final json = (jsonDecode(SaveCodec.encode(state)) as Map)
        .cast<String, dynamic>();
    json['schemaVersion'] = 23;
    final playersJson = (json['players'] as Map).cast<String, dynamic>();
    for (final value in playersJson.values) {
      final map = (value as Map).cast<String, dynamic>();
      map.remove('potentialMomentum');
      map.remove('seasonStartPotential');
    }
    final legacy = SaveCodec.decodeMap(json);
    expect(legacy.players[player.id]!.potentialMomentum, 0);
    expect(legacy.players[player.id]!.seasonStartPotential, isNull);
    final freshData = baseData.cloneForCareer();
    SeasonEngine.applyLoadedState(freshData, legacy);
    expect(
      legacy.players[player.id]!.seasonStartPotential,
      freshData.playerById(player.id)!.potential,
    );
  });
}
