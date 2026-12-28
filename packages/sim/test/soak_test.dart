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

List<Player> _roster(GameData data, CareerState state, String clubId) {
  final result = <Player>[];
  for (final entry in state.players.entries) {
    if (entry.value.clubId != clubId) continue;
    final player = data.playerById(entry.key);
    if (player != null) result.add(player);
  }
  return result;
}

void _expectValidSquads(GameData data, CareerState state, {String? context, int maxAge = 45}) {
  final label = context == null ? '' : ' [$context]';
  for (final club in data.clubs) {
    final roster = _roster(data, state, club.id);
    expect(roster.length, inInclusiveRange(18, 30), reason: '${club.name}$label');
    int count(String group) => roster.where((p) => p.positionGroup == group).length;
    expect(count('GK'), greaterThanOrEqualTo(2), reason: '${club.name} GK$label');
    expect(count('DEF'), greaterThanOrEqualTo(7), reason: '${club.name} DEF$label');
    expect(count('MID'), greaterThanOrEqualTo(7), reason: '${club.name} MID$label');
    expect(count('FWD'), greaterThanOrEqualTo(3), reason: '${club.name} FWD$label');
    for (final player in roster) {
      expect(state.players[player.id] != null, isTrue, reason: player.id);
      expect(player.overall, inInclusiveRange(40, 99), reason: player.id);
      expect(player.potential, greaterThanOrEqualTo(player.overall), reason: player.id);
      expect(player.age, inInclusiveRange(15, maxAge), reason: player.id);
      final attrs = player.isGoalkeeper ? player.goalkeeping : player.attributes;
      expect(attrs.values.every((v) => v >= 1 && v <= 99), isTrue, reason: player.id);
    }
  }
}

void main() {
  late Directory root;
  late GameData baseData;
  const psgId = 'club:fra_paris_saint_germain';

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  CareerState newCareer(GameData data, {int seed = 1, String clubId = psgId}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Soak',
        coachNationality: 'Россия',
        coachAge: 40,
        careerSeed: seed,
      );

  test('выпуск академий: по 1–2 юных игрока в клуб, корректные данные и сохранение', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final teamsBefore = data.allPlayers.length;
    final created = YouthEngine.conductIntake(data: data, state: state, season: '2026/27', startYear: 2026);
    // Клубы с заполненной заявкой (30 игроков) выпуск не получают.
    // Клубы с заполненной заявкой (30 игроков) выпуск не получают.
    expect(created.length, greaterThanOrEqualTo(60));
    expect(created.length, lessThanOrEqualTo(data.clubs.length * 3));
    expect(data.allPlayers.length, teamsBefore + created.length);
    expect(state.newPlayers, hasLength(created.length));
    expect(state.newPlayers.every((p) => p.id.startsWith('player:youth_202627_')), isTrue);
    expect(created.every((p) => p.age >= 16 && p.age <= 18), isTrue);
    expect(created.every((p) => p.isGenerated && p.overall <= p.potential), isTrue);
    expect(created.every((p) => p.potential <= 97), isTrue);
    expect(created.where((p) => p.isGoalkeeper).every((p) => p.goalkeeping.length == 9), isTrue);
    expect(created.where((p) => !p.isGoalkeeper).every((p) => p.attributes.length == 25 && p.goalkeeping.isEmpty), isTrue);
    expect(created.every((p) => p.contractUntil == '2029-06-30' || p.contractUntil == '2030-06-30'), isTrue);
    expect(created.every((p) => data.playerById(p.id) != null), isTrue);
    final firstYouth = created.first;
    expect(clubNameOf(data, firstYouth), isNotEmpty);
    expect(state.players[firstYouth.id]!.clubId, firstYouth.clubId);

    // Сохранение/загрузка возвращает выпускников академии в датасет.
    final encoded = SaveCodec.encode(state);
    final loaded = SaveCodec.decode(encoded);
    expect(loaded.newPlayers, hasLength(created.length));
    final freshData = baseData.cloneForCareer();
    expect(freshData.playerById(created.first.id), isNull);
    SeasonEngine.applyLoadedState(freshData, loaded);
    final restored = freshData.playerById(created.first.id);
    expect(restored, isNotNull);
    expect(restored!.overall, created.first.overall);
    expect(restored.shortName, created.first.shortName);
    expect(restored.clubId, loaded.players[created.first.id]!.clubId);
  });

  test('академии: 1–3 выпускника в клуб за сезон и редкие вундеркинды 76+/88+', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data, seed: 505);
    final created = <Player>[];
    for (var i = 0; i < 5; i++) {
      final startYear = 2026 + i;
      final season = '$startYear/${((startYear + 1) % 100).toString().padLeft(2, '0')}';
      created.addAll(
        YouthEngine.conductIntake(
          data: data,
          state: state,
          season: season,
          startYear: startYear,
        ),
      );
    }
    expect(created.length, greaterThan(data.clubs.length * 2));
    expect(created.every((p) => p.potential <= 97), isTrue);
    expect(created.where((p) => p.potential >= 88).length, greaterThan(0));
    expect(
      created.any((p) => p.overall >= 76 && p.potential >= 88),
      isTrue,
      reason: 'среди выпускников должны встречаться редкие готовые таланты 76+ с потенциалом 88+',
    );
    // Скромные клубы с базовой академией получают меньше выпускников, чем гранды.
    expect(created.where((p) => p.overall >= 79).length, lessThan(created.length ~/ 20));
    for (final club in data.clubs) {
      final roster = <Player>[];
      for (final entry in state.players.entries) {
        if (entry.value.clubId != club.id) continue;
        final player = data.playerById(entry.key);
        if (player != null) roster.add(player);
      }
      expect(roster.length, lessThanOrEqualTo(30), reason: club.name);
      int count(String group) => roster.where((p) => p.positionGroup == group).length;
      expect(count('GK'), greaterThanOrEqualTo(2), reason: '${club.name} GK');
      expect(count('DEF'), greaterThanOrEqualTo(7), reason: '${club.name} DEF');
      expect(count('MID'), greaterThanOrEqualTo(7), reason: '${club.name} MID');
      expect(count('FWD'), greaterThanOrEqualTo(3), reason: '${club.name} FWD');
    }
  });

  test('страховка заявок: applyLoadedState возвращает минимальных игроков из свободных агентов', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    const clubId = 'club:eng_burnley';
    final roster = _roster(data, state, clubId);
    expect(roster.length, greaterThanOrEqualTo(18));
    // Имитируем старое «схлопнувшееся» сохранение: оставляем 5 игроков, включая 0 вратарей.
    var kept = 0;
    for (final player in roster) {
      if (player.positionGroup != 'GK' && kept < 5) {
        kept++;
        continue;
      }
      state.players[player.id]!.clubId = null;
    }
    expect(_roster(data, state, clubId), hasLength(5));

    SeasonEngine.applyLoadedState(data, state);
    final repaired = _roster(data, state, clubId);
    expect(repaired.length, greaterThanOrEqualTo(18));
    int count(String group) => repaired.where((p) => p.positionGroup == group).length;
    expect(count('GK'), greaterThanOrEqualTo(2));
    expect(count('DEF'), greaterThanOrEqualTo(7));
    expect(count('MID'), greaterThanOrEqualTo(7));
    expect(count('FWD'), greaterThanOrEqualTo(3));
    for (final player in repaired) {
      expect(state.players[player.id]!.clubId, clubId);
      expect(state.players[player.id]!.contractUntil.compareTo(isoDate(state.date)), greaterThan(0));
    }
  });

  test('многолетний soak: 3 сезона подряд без разрушения составов, сейвов и баланса', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data, seed: 505);
    expect(state.season, '2025/26');

    for (var seasonIndex = 0; seasonIndex < 3; seasonIndex++) {
      final sw = Stopwatch()..start();
      final result = CareerEngine.advanceToEndOfSeason(data, state);
      sw.stop();
      expect(result.seasonFinished, isTrue, reason: 'сезон ${state.season}');
      // Щедрый предел против деградации (а не бенчмарк): на медленных
      // машинах и загруженных раннерах сезон может идти дольше трёх минут.
      expect(sw.elapsed, lessThan(const Duration(seconds: 240)), reason: 'слишком медленный сезон ${state.season}');
      _expectValidSquads(data, state, context: 'конец ${state.season}');

      final transition = SeasonEngine.startNextSeason(data, state);
      expect(transition.dismissed, isFalse, reason: transition.message);
      expect(transition.success, isTrue, reason: transition.message);
      _expectValidSquads(data, state, context: 'старт ${state.season}', maxAge: 36);

      // Новая заявка и календарь нового сезона.
      expect(state.results, isEmpty);
      expect(state.fixtures, hasLength(4672));
      expect(state.incomingOffers, isEmpty);
      expect(state.clubs.values.every((cs) => cs.matchesPlayed == 0), isTrue);
      expect(state.players.values.where((ps) => ps.clubId != null).every((ps) => ps.appearances == 0 && ps.minutesPlayed == 0), isTrue);

      // Молодёжь появляется, средний возраст и сила лиг остаются в разумных пределах.
      expect(state.newPlayers.length, greaterThan(100 * (seasonIndex + 1)));
      expect(state.players.values.where((ps) => ps.clubId != null).length, inInclusiveRange(4500, 8500));
      final ages = <int>[];
      final top11Averages = <double>[];
      for (final club in data.clubs) {
        final roster = _roster(data, state, club.id);
        ages.addAll(roster.map((p) => p.age));
        final overalls = roster.map((p) => p.overall).toList()..sort((a, b) => b.compareTo(a));
        final top = overalls.take(11).toList();
        top11Averages.add(top.fold<int>(0, (s, v) => s + v) / top.length);
      }
      final avgAge = ages.fold<int>(0, (s, v) => s + v) / ages.length;
      final avgTop11 = top11Averages.fold<double>(0, (s, v) => s + v) / top11Averages.length;
      expect(avgAge, inInclusiveRange(22.0, 30.5), reason: 'средний возраст после ${state.season}');
      expect(avgTop11, inInclusiveRange(72.0, 84.0), reason: 'средний топ-11 после ${state.season}');

      // Сохранение/загрузка после каждого межсезонья.
      final encoded = SaveCodec.encode(state);
      final loaded = SaveCodec.decode(encoded);
      expect(loaded.careerSeed, 505);
      expect(loaded.newPlayers.length, state.newPlayers.length);
      final freshData = baseData.cloneForCareer();
      SeasonEngine.applyLoadedState(freshData, loaded);
      _expectValidSquads(freshData, loaded, context: 'после загрузки ${state.season}', maxAge: 36);
      expect(freshData.fixturesOfLeague('league:fra_ligue_1'), hasLength(306));
      expect(freshData.allPlayers.length, data.allPlayers.length);
    }
    expect(state.season, '2028/29');
    expect(state.date, DateTime(2028, 7, 1));
  });
}

String clubNameOf(GameData data, Player player) => data.clubById(player.clubId ?? '')?.name ?? '';
