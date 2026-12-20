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
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  late GameData baseData;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  CareerState newCareer(GameData data) => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 31,
      );

  test('клубы сами присылают предложения по игрокам пользователя', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final seenOffers = <String>{};
    var sawActiveOffer = false;
    for (var day = 0; day < 45; day++) {
      state.date = DateTime(2025, 7, 1).add(Duration(days: day));
      TransferEngine.processDailyAI(data, state);
      expect(
        state.incomingOffers.length,
        lessThanOrEqualTo(TransferEngine.maxActiveIncomingOffers),
      );
      for (final offer in state.incomingOffers) {
        if (seenOffers.add(offer.id)) sawActiveOffer = true;
      }
    }
    expect(sawActiveOffer, isTrue, reason: 'клубы должны сами предлагать трансферы');
    expect(seenOffers, isNotEmpty);
    expect(state.transferOfferAttempts, isNotEmpty);
    expect(seenOffers.length, lessThanOrEqualTo(45 * TransferEngine.maxIncomingOffersPerDay));

    // Попытки сохраняются вместе с карьерой.
    final restored = SaveCodec.decode(SaveCodec.encode(state));
    expect(restored.transferOfferAttempts.length, state.transferOfferAttempts.length);
    expect(
      restored.transferOfferAttempts.first.feeEur,
      state.transferOfferAttempts.first.feeEur,
    );
  });

  test('один клуб не спамит одинаковыми предложениями, а после паузы повышает сумму (максимум 3 раза)', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    for (var day = 0; day < 62; day++) {
      state.date = DateTime(2025, 7, 1).add(Duration(days: day));
      TransferEngine.processDailyAI(data, state);
      // Отклоняем все предложения, чтобы проверить поведение клуба при отказе.
      for (final offer in List<TransferOffer>.of(state.incomingOffers)) {
        final before = state.incomingOffers.length;
        final result = TransferEngine.respondToOffer(data, state, offer.id, accept: false);
        expect(result.success, isTrue);
        expect(state.incomingOffers.length, before - 1);
      }
    }
    final attempts = state.transferOfferAttempts;
    expect(attempts, isNotEmpty);
    final groups = <String, List<TransferOfferAttempt>>{};
    for (final attempt in attempts) {
      groups.putIfAbsent('${attempt.playerId}|${attempt.clubId}', () => []).add(attempt);
    }
    var hasRepeat = false;
    for (final group in groups.values) {
      group.sort((a, b) => a.date.compareTo(b.date));
      expect(group.length, lessThanOrEqualTo(TransferEngine.maxOfferAttemptsPerClubPlayer));
      for (var i = 1; i < group.length; i++) {
        final previous = group[i - 1];
        final next = group[i];
        hasRepeat = true;
        final gapDays = parseIsoDate(next.date).difference(parseIsoDate(previous.date)).inDays;
        expect(
          gapDays,
          greaterThanOrEqualTo(TransferEngine.offerRetryCooldownDays),
          reason: '${next.clubId} → ${next.playerId} повторил предложение слишком рано',
        );
        expect(previous.isSwap, isFalse, reason: 'обмен не должен повторяться тем же клубом');
        if (previous.isLoan) {
          expect(next.isLoan, isTrue);
          expect(next.loanWageSharePct, greaterThan(previous.loanWageSharePct));
        } else {
          expect(next.isLoan, isFalse);
          expect(next.feeEur, greaterThan(previous.feeEur));
        }
      }
    }
    expect(hasRepeat, isTrue, reason: 'за окно должен найтись хотя бы один повтор после паузы с улучшением');
  });
}
