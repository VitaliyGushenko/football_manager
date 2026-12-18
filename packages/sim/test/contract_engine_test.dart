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
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  late GameData baseData;

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  test('месяцы до конца контракта и статус истекающего контракта', () {
    final now = DateTime(2025, 7, 1);
    expect(ContractEngine.monthsLeft(now, '2026-06-30'), 11);
    expect(ContractEngine.isExpiring(now, '2026-06-30'), isTrue);
    expect(ContractEngine.isExpiring(now, '2027-06-30'), isFalse);
    expect(ContractEngine.statusLabel(now, '2026-06-30'), 'истекает через 11 мес.');
    expect(ContractEngine.monthsLeft(DateTime(2026, 6, 10), '2026-06-30'), 0);
    expect(ContractEngine.statusLabel(DateTime(2026, 6, 10), '2026-06-30'), 'истекает в этом месяце');
  });

  test('истекающие контракты клуба и ежемесячное напоминание без дублей', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 13,
    );
    final roster = data.playersOfClub('club:eng_arsenal');
    final expiringPlayer = roster[0];
    final longPlayer = roster[1];
    state.playerState(expiringPlayer.id)!.contractUntil = '2026-06-30';
    state.playerState(longPlayer.id)!.contractUntil = '2028-06-30';
    for (final player in roster.skip(2)) {
      state.playerState(player.id)!.contractUntil = '2028-06-30';
    }

    final items = ContractEngine.expiringContracts(data, state, onDate: DateTime(2025, 7, 1));
    expect(items.map((e) => e.playerId), contains(expiringPlayer.id));
    expect(items.map((e) => e.playerId), isNot(contains(longPlayer.id)));

    final august = DateTime(2025, 8, 1);
    expect(ContractEngine.monthlyReminder(data, state, august), 1);
    final reminder = state.inbox.firstWhere((m) => m.title.startsWith(ContractEngine.reminderPrefix));
    expect(reminder.category, 'contract');
    expect(reminder.body, contains(expiringPlayer.shortName));
    expect(reminder.relatedIds, contains(expiringPlayer.id));

    // Повторный вызов в том же месяце не создаёт дубль.
    expect(ContractEngine.monthlyReminder(data, state, august), 0);
    // В следующем месяце напоминание приходит снова.
    expect(ContractEngine.monthlyReminder(data, state, DateTime(2025, 9, 1)), 1);
  });

  test('довольный игрок сам инициирует продление контракта', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 14,
    );
    final roster = data.playersOfClub('club:eng_arsenal');
    final star = roster.firstWhere((p) => p.age <= 29);
    final unhappy = roster.firstWhere((p) => p.id != star.id && p.age <= 29);
    for (final player in roster) {
      state.playerState(player.id)!.contractUntil = '2028-06-30';
    }
    state.playerState(star.id)!
      ..contractUntil = '2026-06-30'
      ..morale = 85
      ..appearances = 10;
    state.playerState(unhappy.id)!
      ..contractUntil = '2026-06-30'
      ..morale = 30
      ..appearances = 10;
    state.clubState('club:eng_arsenal')!.matchesPlayed = 12;

    final created = ContractEngine.monthlyPlayerRenewalRequests(
      data,
      state,
      DateTime(2025, 8, 1),
    );
    expect(created, 1);
    final request = state.inbox.firstWhere(
      (m) => m.title.startsWith(ContractEngine.playerRenewalPrefix),
    );
    expect(request.targetId, star.id);
    expect(request.body, contains(star.shortName));
    expect(request.requiresAction, isTrue);
    expect(
      state.inbox.any((m) => m.title == '${ContractEngine.playerRenewalPrefix}: ${unhappy.shortName}'),
      isFalse,
    );

    // Повторно в этом же сезоне игрок не пишет.
    expect(
      ContractEngine.monthlyPlayerRenewalRequests(data, state, DateTime(2025, 9, 1)),
      0,
    );
  });

  test('напоминание приходит через ежемесячный хук CareerEngine', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тест',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 17,
    );
    final roster = data.playersOfClub('club:eng_arsenal');
    for (final player in roster.skip(1)) {
      state.playerState(player.id)!.contractUntil = '2028-06-30';
    }
    state.playerState(roster[0].id)!.contractUntil = '2026-06-30';
    state.date = DateTime(2025, 7, 31);

    CareerEngine.advanceOneDay(data, state);
    expect(state.date, DateTime(2025, 8, 1));
    expect(
      state.inbox.any((m) => m.title.startsWith(ContractEngine.reminderPrefix)),
      isTrue,
    );
  });
}
