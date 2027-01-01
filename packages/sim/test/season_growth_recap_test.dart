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

void main() {
  late Directory root;
  late GameData data;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    root = _projectRoot();
    data = _loadData(root);
  });

  CareerState newCareer() => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 3,
      );

  test('базовые рейтинг и стоимость фиксируются на старте сезона', () {
    final state = newCareer();
    final player = data.playersOfClub(arsenalId).first;
    final ps = state.players[player.id]!;
    expect(ps.seasonStartOverall, player.overall);
    expect(ps.seasonStartPotential, player.potential);
    expect(ps.seasonStartMarketValueEur, ps.marketValueEur);
    expect(ps.overallSeasonDelta(player.overall), 0);
    expect(ps.potentialSeasonDelta(player.potential), 0);
    expect(ps.marketValueSeasonGrowthPct, 0);

    player.overall += 2;
    player.potential += 1;
    ps.marketValueEur = (ps.marketValueEur * 1.12).round();
    expect(ps.overallSeasonDelta(player.overall), 2);
    expect(ps.potentialSeasonDelta(player.potential), 1);
    expect(ps.marketValueSeasonGrowthPct, closeTo(12, 0.5));
  });

  test('итоги окна: топ по цене только за нужное окно', () {
    final state = newCareer();
    void add(String id, String date, int fee, {bool loan = false, String? from = arsenalId}) {
      state.transferHistory.add(TransferRecord(
        id: id,
        date: date,
        playerId: 'player:test-$id',
        fromClubId: from,
        toClubId: 'club:eng_chelsea',
        feeEur: fee,
        wageEur: 1000,
        years: loan ? 0 : 3,
        isLoan: loan,
        loanFeeEur: loan ? fee : 0,
      ));
    }

    add('summer-low', '2025-07-05', 1000000);
    add('summer-high', '2025-08-20', 40000000);
    add('summer-mid', '2025-08-01', 20000000);
    add('summer-loan', '2025-07-15', 3000000, loan: true);
    add('summer-free', '2025-08-10', 0, from: null);
    add('september', '2025-09-01', 50000000);
    add('winter-high', '2026-01-10', 35000000);

    final recap = TransferWindowRecap.forKey(state, 'summer-2025/26');
    expect(recap, isNotNull);
    expect(recap!.isSummer, isTrue);
    expect(recap.season, '2025/26');
    expect(
      recap.transfers.map((r) => r.id).toList(),
      [
        'summer-high',
        'summer-mid',
        'summer-loan',
        'summer-low',
        'summer-free',
      ],
    );
    expect(recap.transfers, hasLength(5));

    final topTwo = TransferWindowRecap.forKey(state, 'summer-2025/26', limit: 2)!;
    expect(topTwo.transfers.map((r) => r.id).toList(), ['summer-high', 'summer-mid']);

    final winter = TransferWindowRecap.forKey(state, 'winter-2025/26')!;
    expect(winter.isSummer, isFalse);
    expect(winter.transfers.map((r) => r.id).toList(), ['winter-high']);
    expect(TransferWindowRecap.forKey(state, 'bad-key'), isNull);
  });

  test('закрытие окна ставит итоги в очередь один раз', () {
    final state = newCareer();
    state.date = DateTime(2025, 8, 31);
    state.syncTransferWindowRecap();
    expect(state.pendingTransferWindowRecaps, isEmpty);

    state.date = DateTime(2025, 9, 1);
    state.syncTransferWindowRecap();
    expect(state.pendingTransferWindowRecaps, ['summer-2025/26']);
    state.syncTransferWindowRecap();
    expect(state.pendingTransferWindowRecaps, ['summer-2025/26']);

    state.date = DateTime(2026, 2, 1);
    state.syncTransferWindowRecap();
    expect(state.pendingTransferWindowRecaps, ['summer-2025/26']);
    state.date = DateTime(2026, 2, 2);
    state.syncTransferWindowRecap();
    expect(state.pendingTransferWindowRecaps, ['summer-2025/26', 'winter-2025/26']);
  });

  test('новые поля сохраняются и восстанавливаются', () {
    final state = newCareer();
    final player = data.playersOfClub(arsenalId).first;
    final ps = state.players[player.id]!;
    state.transferHistory.add(TransferRecord(
      id: 'transfer:save-test',
      date: '2025-07-10',
      playerId: player.id,
      fromClubId: 'club:eng_chelsea',
      toClubId: arsenalId,
      feeEur: 10000000,
      wageEur: 100000,
      years: 4,
      isLoan: false,
      loanFeeEur: 0,
    ));
    state.date = DateTime(2025, 9, 1);
    state.syncTransferWindowRecap();
    final restored = SaveCodec.decode(SaveCodec.encode(state));
    final restoredPs = restored.players[player.id]!;
    expect(restoredPs.seasonStartOverall, ps.seasonStartOverall);
    expect(restoredPs.seasonStartPotential, ps.seasonStartPotential);
    expect(restoredPs.seasonStartMarketValueEur, ps.seasonStartMarketValueEur);
    expect(restored.pendingTransferWindowRecaps, ['summer-2025/26']);
    expect(restored.lastTransferWindowRecapKey, 'summer-2025/26');
  });
}
