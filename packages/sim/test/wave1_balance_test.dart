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
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  late GameData base;
  setUpAll(() {
    base = _loadData(_projectRoot());
  });

  test('волна 1: стартовая экономика сбалансирована (есть дефицитные клубы и умеренная медианная маржа)', () {
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 4,
    );
    final margins = <double>[];
    var deficit = 0;
    for (final club in data.clubs) {
      final forecast = BoardAdvisor.forecastForClub(data, state, club.id);
      expect(forecast.monthlyOperatingCostsEur, greaterThan(0), reason: club.id);
      expect(
        forecast.tvRevenueEur +
            forecast.commercialRevenueEur +
            forecast.matchdayRevenueEur +
            forecast.sponsorMonthlyEur,
        forecast.monthlyRevenueEur,
        reason: club.id,
      );
      if (forecast.monthlyNetEur < 0) deficit++;
      margins.add(forecast.monthlyNetEur / forecast.monthlyRevenueEur);
    }
    margins.sort();
    final median = margins[margins.length ~/ 2];
    final deficitShare = deficit / data.clubs.length;
    expect(deficitShare, inInclusiveRange(0.20, 0.65), reason: 'доля дефицитных клубов: $deficitShare');
    expect(median, inInclusiveRange(-0.05, 0.25), reason: 'медианная маржа: $median');
  });

  test('волна 1: зарплатный запрос зависит от клуба-покупателя, а не только от текущей зарплаты', () {
    final rich = WageModel.transferDemand(
      currentWage: 20000,
      overall: 82,
      age: 25,
      buyerReputation: 90,
    );
    final modest = WageModel.transferDemand(
      currentWage: 20000,
      overall: 82,
      age: 25,
      buyerReputation: 55,
    );
    expect(rich, greaterThan(modest));
    expect(rich, greaterThan(20000));
    final marketTop = WageModel.marketWeeklyWage(overall: 82, age: 25, clubReputation: 90);
    final marketSmall = WageModel.marketWeeklyWage(overall: 82, age: 25, clubReputation: 50);
    expect(marketTop, greaterThan(marketSmall));
    // Продление не должно позволять срезать зарплату более чем на 10%.
    final renewal = WageModel.renewalDemand(
      currentWage: 50000,
      overall: 70,
      age: 32,
      clubReputation: 55,
    );
    expect(renewal, greaterThanOrEqualTo(45000));
  });

  test('волна 1: ключевой игрок основы не продаётся по рыночной цене и не отдаётся в аренду', () {
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 6,
    );
    // Арсенал не покупает своего игрока — ищем ключевого игрока другого клуба.
    Player? key;
    for (final club in data.clubs) {
      if (club.id == state.clubId) continue;
      final roster = [
        for (final p in data.playersOfClub(club.id))
          if (state.players[p.id]?.clubId == club.id) p,
      ]..sort((a, b) => b.overall.compareTo(a.overall));
      if (roster.isEmpty) continue;
      final top = roster.first;
      if (top.age <= 29 && top.overall >= 80) {
        key = top;
        break;
      }
    }
    expect(key, isNotNull);
    expect(TransferEngine.isKeyPlayer(data, state, key!.id), isTrue);
    final ps = state.players[key.id]!;
    final asking = TransferEngine.askingPrice(data, state, key.id);
    expect(asking, greaterThan((ps.marketValueEur * 2.0).round()));
    final loan = TransferEngine.loanRequest(data: data, state: state, playerId: key.id);
    expect(loan.accepted, isFalse, reason: 'ключевой игрок основы не отдаётся в аренду');
  });

  test('волна 1: просроченное предложение карьеры игрока сгорает и не принимается', () {
    final offer = PlayerCareerOffer(
      id: 'offer:test',
      clubId: 'club:eng_arsenal',
      kind: PlayerOfferKind.transfer,
      weeklyWageEur: 50000,
      contractUntil: '2029-06-30',
      createdAt: '2026-07-10',
      expiresOn: '2026-07-31',
    );
    expect(offer.isExpiredOn(DateTime(2026, 7, 31)), isFalse);
    expect(offer.isExpiredOn(DateTime(2026, 8, 1)), isTrue);
    final decoded = PlayerCareerOffer.fromJson(offer.toJson());
    expect(decoded.expiresOn, '2026-07-31');
    final legacy = PlayerCareerOffer.fromJson({
      'id': 'old',
      'clubId': 'club:eng_arsenal',
      'kind': 'transfer',
      'weeklyWageEur': 1,
      'contractUntil': '2029-06-30',
      'createdAt': '2025-07-10',
    });
    expect(legacy.expiresOn, isNull);
    expect(legacy.isExpiredOn(DateTime(2030, 1, 1)), isFalse);
  });
}
