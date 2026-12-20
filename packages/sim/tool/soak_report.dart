import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:footballmanager_sim/coach_career_sim.dart';

Map<String, dynamic> _read(Directory root, String path) =>
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();

GameData _load() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/assets/data/manifest.json').existsSync()) break;
    dir = dir.parent;
  }
  final manifest = _read(dir, 'assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((k, v) => playersFiles[k.toString()] = _read(dir, v.toString()));
  (files['fixtures'] as Map).forEach((k, v) => fixturesFiles[k.toString()] = _read(dir, v.toString()));
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _read(dir, 'assets/data/leagues.json'),
    clubsJson: _read(dir, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: _read(dir, files['freeAgents'] as String),
  );
}

String _m(int eur) => (eur / 1000000).toStringAsFixed(1);

List<Player> _roster(GameData data, CareerState state, String clubId) {
  final result = <Player>[];
  for (final entry in state.players.entries) {
    if (entry.value.clubId != clubId) continue;
    final player = data.playerById(entry.key);
    if (player != null) result.add(player);
  }
  return result;
}

double _top11Avg(GameData data, CareerState state, String clubId) {
  final overalls = _roster(data, state, clubId).map((p) => p.overall).toList()..sort((a, b) => b.compareTo(a));
  final top = overalls.take(11).toList();
  if (top.isEmpty) return 0;
  return top.fold<int>(0, (s, v) => s + v) / top.length;
}

void main(List<String> args) {
  final seasons = args.isNotEmpty ? int.tryParse(args.first) ?? 5 : 5;
  final base = _load();
  final careers = <(String, String, int)>[
    ('PSG (титул)', 'club:fra_paris_saint_germain', 101),
    ('Осасуна (середняк Ла Лиги)', 'club:esp_ca_osasuna', 202),
    ('Рексем (Чемпионшип)', 'club:eng_wrexham', 303),
    ('Арсенал (топ-4 АПЛ)', 'club:eng_arsenal', 404),
  ];

  final swTotal = Stopwatch()..start();
  for (final (label, initialClubId, seed) in careers) {
    print('\n=== $label ===');
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: initialClubId,
      coachName: 'Soak',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: seed,
    );
    var clubId = initialClubId;
    for (var year = 1; year <= seasons; year++) {
      final clubBefore = data.clubById(clubId)!;
      final leagueBeforeId = clubBefore.leagueId;
      final clubOfBefore = <String, String?>{for (final e in state.players.entries) e.key: e.value.clubId};
      final freeBefore = state.players.values.where((ps) => ps.clubId == null).length;
      final sw = Stopwatch()..start();
      final result = CareerEngine.advanceToEndOfSeason(data, state);
      sw.stop();
      if (!result.seasonFinished) {
        print('  ! сезон не завершён (${state.season})');
        break;
      }
      final table = LeagueTable.compute(data, state, leagueBeforeId);
      final position = table.indexWhere((r) => r.clubId == clubId) + 1;
      final champion = table.isEmpty ? '—' : (data.clubById(table.first.clubId)?.shortName ?? '?');
      final championPts = table.isEmpty ? 0 : table.first.points;
      final movedDuringSeason = state.players.entries
          .where((e) => clubOfBefore[e.key] != e.value.clubId && e.value.clubId != null && clubOfBefore[e.key] != null)
          .length;

      // Глобальные метрики по всем игрокам с контрактами.
      var overallSum = 0;
      var attrSum = 0;
      var attrCount = 0;
      var ageSum = 0;
      var players = 0;
      var high85 = 0;
      var high80 = 0;
      var minSquad = 99;
      var maxSquad = 0;
      var violations = 0;
      var minAttr = 99;
      var maxAttr = 0;
      var negBudgets = 0;
      final clubTop11 = <double>[];
      for (final club in data.clubs) {
        final roster = _roster(data, state, club.id);
        final size = roster.length;
        minSquad = min(minSquad, size);
        maxSquad = max(maxSquad, size);
        if (size < 18 || size > 30) violations++;
        int count(String group) => roster.where((p) => p.positionGroup == group).length;
        if (count('GK') < 2 || count('DEF') < 7 || count('MID') < 7 || count('FWD') < 3) violations++;
        clubTop11.add(_top11Avg(data, state, club.id));
        final cs = state.clubState(club.id);
        if (cs != null && cs.balanceEur < 0) negBudgets++;
        for (final p in roster) {
          players++;
          overallSum += p.overall;
          ageSum += p.age;
          if (p.overall >= 85) high85++;
          if (p.overall >= 80) high80++;
          for (final v in p.attributes.values) {
            attrSum += v;
            attrCount++;
            if (v < minAttr) minAttr = v;
            if (v > maxAttr) maxAttr = v;
          }
          for (final v in p.goalkeeping.values) {
            if (v < minAttr) minAttr = v;
            if (v > maxAttr) maxAttr = v;
          }
        }
      }
      final avgTop11 = clubTop11.reduce((a, b) => a + b) / clubTop11.length;
      final maxTop11 = clubTop11.reduce(max);
      final wages = TransferEngine.wageBill(state, clubId);
      final cs = state.clubState(clubId)!;
      final avgAttr = attrCount == 0 ? 0 : attrSum / attrCount;
      print(
        '  ${state.season}: $position-е (цель <=${state.objectiveTarget}, ${position <= state.objectiveTarget ? "выполнена" : "нет"}), '
        'доверие ${state.boardConfidence}%, чемпион $champion ($championPts очк), '
        'состав ${_roster(data, state, clubId).length}, '
        'топ-11 ${_top11Avg(data, state, clubId).toStringAsFixed(1)}, возраст ${(ageSum / players).toStringAsFixed(1)}, '
        'ЗП ${_m(wages * 52)}M/год, баланс ${_m(cs.balanceEur)}M, трансфер ${_m(cs.transferBudgetEur)}M, '
        'репутация ${clubBefore.reputation}${(state.clubReputationChange[clubId] ?? 0) == 0 ? '' : ' (${(state.clubReputationChange[clubId] ?? 0) > 0 ? '+' : ''}${state.clubReputationChange[clubId]})'}',
      );
      print(
        '    лига/мир: ср.топ-11 ${avgTop11.toStringAsFixed(1)} (макс ${maxTop11.toStringAsFixed(1)}), '
        'ср.overall ${(overallSum / players).toStringAsFixed(1)}, 80+ $high80, 85+ $high85, '
        'ср.атрибут ${avgAttr.toStringAsFixed(1)} (мин $minAttr, макс $maxAttr), '
        'составы $minSquad–$maxSquad (наруш. $violations), своб.агенты ${state.players.values.where((ps) => ps.clubId == null).length}, '
        'перешли за сезон $movedDuringSeason, клубы с минус-балансом $negBudgets, '
        'симуляция ${sw.elapsedMilliseconds} мс',
      );

      final transitionSw = Stopwatch()..start();
      final transition = SeasonEngine.startNextSeason(data, state);
      transitionSw.stop();
      if (transition.dismissed) {
        print('    УВОЛЕН: ${transition.message}');
        if (state.jobOffers.isEmpty) break;
        final offer = state.jobOffers.first;
        JobOfferEngine.acceptOffer(data, state, offer.id);
        final previousClubId = clubId;
        clubId = state.clubId;
        print('    => продолжил карьеру: ${data.clubById(previousClubId)?.name} -> ${data.clubById(clubId)?.name}');
        if (year >= seasons) break;
      }
      if (!transition.success) {
        print('    ! переход не удался: ${transition.message}');
        break;
      }
      // Проверка сохранения/загрузки после межсезонья.
      final encoded = SaveCodec.encode(state);
      final gz = gzip.encode(utf8.encode(encoded));
      final loaded = SaveCodec.decode(encoded);
      final fresh = base.cloneForCareer();
      SeasonEngine.applyLoadedState(fresh, loaded);
      final roundtripOk = loaded.careerSeed == state.careerSeed &&
          loaded.results.isEmpty &&
          loaded.fixtures.length == state.fixtures.length &&
          fresh.fixturesOfLeague(leagueBeforeId).length == data.fixturesOfLeague(leagueBeforeId).length &&
          fresh.playerById(state.players.keys.first) != null;
      final freeAfter = state.players.values.where((ps) => ps.clubId == null).length;
      print(
        '    -> ${transition.newSeason}: переход ${transitionSw.elapsedMilliseconds} мс, '
        'новых свободных агентов ${freeAfter - freeBefore}, сейв ${(gz.length / 1024).toStringAsFixed(0)} КБ, '
        'загрузка ${roundtripOk ? "OK" : "ОШИБКА"}',
      );
      if (!roundtripOk) {
        print('    ! проверка сохранения/загрузки не пройдена');
      }
      final oldLeague = leagueBeforeId;
      final newLeague = data.clubById(clubId)!.leagueId;
      if (oldLeague != newLeague) {
        print('    лига клуба изменилась: $oldLeague -> $newLeague');
      }
    }
  }
  print('\nВсего: ${swTotal.elapsedMilliseconds} мс');
}
