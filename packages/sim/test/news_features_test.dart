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

  CareerState newCareer(GameData data, {String clubId = arsenalId}) => CareerState.create(
        data: data,
        clubId: clubId,
        coachName: 'Тестовый тренер',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 31,
      );

  test('игрок не переходит дважды за одно трансферное окно (ИИ)', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data, clubId: 'club:eng_wrexham');
    for (var day = 0; day < 62; day++) {
      final date = DateTime(2025, 7, 1).add(Duration(days: day));
      final previous = state.date;
      state.date = date;
      // Проверяем, что перед днём окна новый повторный переход запрещён.
      TransferEngine.processDailyAI(data, state);
      state.date = previous;
    }
    expect(state.transferHistory, isNotEmpty);
    final perWindow = <String, int>{};
    for (final record in state.transferHistory) {
      final date = parseIsoDate(record.date);
      final window = TransferCalendar.windowFor(date);
      if (window == TransferWindow.closed) continue;
      final key = '${record.playerId}|${date.year}|${window.name}';
      perWindow[key] = (perWindow[key] ?? 0) + 1;
    }
    expect(
      perWindow.values.every((count) => count <= 1),
      isTrue,
      reason: 'один игрок не должен дважды менять клуб в одном окне',
    );
    final first = state.transferHistory.first;
    state.date = parseIsoDate(first.date);
    expect(TransferEngine.hasMovedThisWindow(state, first.playerId), isTrue);
    expect(
      TransferEngine.bidForPlayer(
        data: data,
        state: state,
        playerId: first.playerId,
        feeEur: 30000000,
        wageEur: 200000,
        years: 4,
      ).message,
      contains('окно'),
    );
  });

  test('трансферная новость содержит 1–3 мнения экспертов, реакцию болельщиков и сумму', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final player = data.playersOfClub('club:eng_chelsea').first;
    final fromClub = data.clubById('club:eng_chelsea')!;
    final toClub = data.clubById('club:eng_liverpool')!;
    final date = DateTime(2025, 8, 4); // понедельник
    state.date = date;
    state.transferHistory.add(TransferRecord(
      id: 'transfer:test_opinions',
      date: isoDate(date),
      playerId: player.id,
      fromClubId: fromClub.id,
      toClubId: toClub.id,
      feeEur: 15000000,
      wageEur: 120000,
      years: 4,
      isLoan: false,
    ));
    final generated = TransferNewsEngine.processDay(data, state, date: date);
    final article = generated.firstWhere(
      (item) => item.storyId == 'story:transfer:transfer:test_opinions',
    );
    expect(article.transferFeeEur, 15000000);
    expect(article.opinions.length, inInclusiveRange(1, 3));
    for (final opinion in article.opinions) {
      expect(opinion.author, isNotEmpty);
      expect(opinion.role, isNotEmpty);
      expect(opinion.quote, isNotEmpty);
      expect(
        const {'strengthen', 'doubt', 'need', 'unclear'},
        contains(opinion.verdict),
      );
    }
    expect(article.body.split('\n\n').length, greaterThanOrEqualTo(2));
    expect(article.body, contains('«Liverpool»'));

    // Мнения и сумма сохраняются в сейве и восстанавливаются.
    final restored = SaveCodec.decode(SaveCodec.encode(state));
    final restoredArticle = restored.newsFeed.firstWhere((item) => item.storyId == article.storyId);
    expect(restoredArticle.opinions.length, article.opinions.length);
    expect(restoredArticle.opinions.first.quote, article.opinions.first.quote);
    expect(restoredArticle.transferFeeEur, 15000000);
  });

  test('настройки новостей: порог трансфера, слухи и сильные клубы', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final date = DateTime(2025, 8, 4);
    state.date = date;
    final players = data.playersOfClub('club:eng_chelsea').toList();
    final fromClub = data.clubById('club:eng_chelsea')!;
    final toClub = data.clubById('club:eng_liverpool')!;
    state.transferHistory
      ..add(TransferRecord(
        id: 'transfer:low',
        date: isoDate(date),
        playerId: players[0].id,
        fromClubId: fromClub.id,
        toClubId: toClub.id,
        feeEur: 2000000,
        wageEur: 40000,
        years: 3,
        isLoan: false,
      ))
      ..add(TransferRecord(
        id: 'transfer:high',
        date: isoDate(date),
        playerId: players[1].id,
        fromClubId: fromClub.id,
        toClubId: toClub.id,
        feeEur: 30000000,
        wageEur: 150000,
        years: 4,
        isLoan: false,
      ));

    state.newsPreferences = const NewsPreferences(
      minTransferFeeEur: 10000000,
      strongClubsOnly: true,
      showRumors: false,
    );
    final generated = TransferNewsEngine.processDay(data, state, date: date);
    expect(
      generated.any((item) => item.storyId == 'story:transfer:transfer:low'),
      isFalse,
    );
    final high = generated.firstWhere(
      (item) => item.storyId == 'story:transfer:transfer:high',
    );
    expect(high.transferFeeEur, 30000000);

    final weakClub = data.clubs.firstWhere((club) => club.reputation < 55);
    final strongClub = data.clubs.firstWhere((club) => club.reputation >= 90);
    final oldRumor = state.addArticle(
      category: 'transfer',
      headline: 'Слух о переходе',
      body: 'Тело слуха',
      isRumor: true,
      transferFeeEur: 30000000,
      relatedClubIds: [fromClub.id, toClub.id],
    );
    final lowOldTransfer = state.addArticle(
      category: 'transfer',
      headline: 'Мелкий трансфер',
      body: 'Тело мелкого трансфера',
      transferFeeEur: 2000000,
      relatedClubIds: [fromClub.id, toClub.id],
    );
    final weakMatch = state.addArticle(
      category: 'match',
      headline: 'Матч слабых клубов',
      body: 'Тело матча',
      relatedClubIds: [weakClub.id],
    );
    final strongMatch = state.addArticle(
      category: 'match',
      headline: 'Матч сильного клуба',
      body: 'Тело матча',
      relatedClubIds: [strongClub.id, weakClub.id],
    );
    final visible = state.visibleNews(data).map((item) => item.id).toSet();
    expect(visible, isNot(contains(oldRumor.id)));
    expect(visible, isNot(contains(lowOldTransfer.id)));
    expect(visible, isNot(contains(weakMatch.id)));
    expect(visible, contains(strongMatch.id));
    expect(visible, contains(high.id));
    expect(state.visibleUnreadNewsCount(data), greaterThan(0));

    // Настройки сериализуются вместе с состоянием.
    final restored = SaveCodec.decode(SaveCodec.encode(state));
    expect(restored.newsPreferences, state.newsPreferences);
  });

  test('фильтр сильных клубов не скрывает матчи и трансферы пользователя', () {
    final data = baseData.cloneForCareer();
    final state = newCareer(data);
    final weakClub = data.clubs.firstWhere((club) => club.reputation < 55);
    state.clubId = weakClub.id;
    state.newsPreferences = const NewsPreferences(strongClubsOnly: true);
    final userMatch = state.addArticle(
      category: 'match',
      headline: 'Матч пользователя',
      body: 'Тело',
      relatedClubIds: [weakClub.id],
    );
    final userTransfer = state.addArticle(
      category: 'transfer',
      headline: 'Трансфер пользователя',
      body: 'Тело',
      transferFeeEur: 0,
      relatedClubIds: [weakClub.id],
    );
    final visible = state.visibleNews(data).map((item) => item.id).toSet();
    expect(visible, contains(userMatch.id));
    expect(visible, contains(userTransfer.id));
  });
}
