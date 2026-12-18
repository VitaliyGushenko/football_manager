import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/transfers/transfers_screen.dart';
import 'package:footballmanager/features/world/club_screen.dart';
import 'package:footballmanager/features/world/competition_screen.dart';
import 'package:footballmanager/features/world/player_screen.dart';
import 'package:footballmanager/features/world/world_screen.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _readJson(String path) {
  final file = File('${Directory.current.path}/$path');
  return (jsonDecode(file.readAsStringSync()) as Map).cast<String, dynamic>();
}

GameData _loadDatasetFromFiles() {
  final manifest = _readJson('assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((key, value) {
    playersFiles[key.toString()] = _readJson(value.toString());
  });
  (files['fixtures'] as Map).forEach((key, value) {
    fixturesFiles[key.toString()] = _readJson(value.toString());
  });
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson('assets/data/leagues.json'),
    clubsJson: _readJson('assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(files['freeAgents'] as String),
  );
}

const _arsenalId = 'club:eng_arsenal';
const _premierId = 'league:eng_premier';

class _Harness {
  _Harness(this.data, this.career);

  final GameData data;
  final CareerState career;

  String get topScorerId =>
      StatisticsEngine.topScorers(data, career, competitionId: _premierId, limit: 1).first.playerId;
}

_Harness _makeHarness(GameData base) {
  final data = base.cloneForCareer();
  final career = CareerState.create(
    data: data,
    clubId: _arsenalId,
    coachName: 'Тестовый тренер',
    coachNationality: 'Россия',
    coachAge: 40,
    careerSeed: 9,
  );
  for (final message in career.inbox) {
    message.isRead = true;
  }
  final fixtures = <Fixture>[];
  final seen = <String>{};
  void addFixture(Fixture fixture) {
    if (seen.add(fixture.id)) fixtures.add(fixture);
  }

  for (final fixture in data.fixturesOfLeague(_premierId).where((f) => f.season == '2025/26').take(12)) {
    addFixture(fixture);
  }
  final arsenalFixtures = data
      .fixturesOfClub(_arsenalId)
      .where((f) => f.season == '2025/26' && f.leagueId == _premierId)
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  for (final fixture in arsenalFixtures.take(4)) {
    addFixture(fixture);
  }
  for (final fixture in fixtures) {
    final report = MatchEngine.simulate(data: data, state: career, fixture: fixture, detailed: true);
    career.results[fixture.id] = CareerEngine.recordResult(data, career, fixture, report.homeScore, report.awayScore);
    PlayerStatsEngine.applyMatch(data, career, report, fixture: fixture);
  }
  return _Harness(data, career);
}

void _setLandscape(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pump(WidgetTester tester, Widget screen) async {
  _setLandscape(tester);
  await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: screen));
  await tester.pumpAndSettle();
}

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  testWidgets('путь: Мир → турнир → таблица → бомбардиры → игрок → клуб → игрок', (tester) async {
    final h = _makeHarness(base);
    final top = h.topScorerId;
    final topClubId = h.career.playerState(top)!.clubId!;

    await _pump(tester, WorldScreen(data: h.data, career: h.career));
    expect(find.byKey(const ValueKey('world-screen')), findsOneWidget);

    final tile = find.byKey(const ValueKey('world-competition-league:eng_premier'));
    expect(tile, findsOneWidget);
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('competition-screen-league:eng_premier')), findsOneWidget);
    expect(find.byKey(const ValueKey('competition-table-row-club:eng_arsenal')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('competition-tab-2')));
    await tester.pumpAndSettle();
    final scorerRow = find.byKey(ValueKey('competition-scorer-$top'));
    expect(scorerRow, findsOneWidget);
    await tester.ensureVisible(scorerRow);
    await tester.tap(scorerRow);
    await tester.pumpAndSettle();

    expect(find.byKey(ValueKey('player-screen-$top')), findsOneWidget);
    expect(find.textContaining('СТАТИСТИКА ПО ТУРНИРАМ'), findsOneWidget);
    expect(find.byKey(const ValueKey('player-comp-league:eng_premier')), findsOneWidget);

    final clubChip = find.byKey(const ValueKey('player-club'));
    expect(clubChip, findsOneWidget);
    await tester.ensureVisible(clubChip);
    await tester.tap(clubChip);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('club-screen-$topClubId')), findsOneWidget);

    final roster = <Player>[
      for (final entry in h.career.players.entries)
        if (entry.value.clubId == topClubId && h.data.playerById(entry.key) != null) h.data.playerById(entry.key)!,
    ]..sort((a, b) {
        final byOverall = b.overall.compareTo(a.overall);
        if (byOverall != 0) return byOverall;
        return a.shortName.compareTo(b.shortName);
      });
    expect(roster, isNotEmpty);
    final squadRow = find.byKey(ValueKey('club-player-${roster.first.id}'));
    expect(squadRow, findsOneWidget);
    await tester.ensureVisible(squadRow);
    await tester.tap(squadRow);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('player-screen-${roster.first.id}')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('в рейтинге бомбардиров эмблема клуба без названия открывает клуб, игрок — профиль', (tester) async {
    final h = _makeHarness(base);
    final top = h.topScorerId;
    final clubId = h.career.playerState(top)!.clubId!;
    await _pump(
      tester,
      CompetitionScreen(
        data: h.data,
        career: h.career,
        competitionId: _premierId,
        initialTab: 2,
      ),
    );
    final row = find.byKey(ValueKey('competition-scorer-$top'));
    expect(row, findsOneWidget);
    await tester.ensureVisible(row);
    final badge = find.byKey(ValueKey('player-club-badge-$top'));
    expect(badge, findsOneWidget);
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('club-screen-$clubId')), findsOneWidget);
    final statsTabIndex = clubId == _arsenalId ? 4 : 2;
    await tester.ensureVisible(find.byKey(ValueKey('club-tab-$statsTabIndex')));
    await tester.tap(find.byKey(ValueKey('club-tab-$statsTabIndex')));
    await tester.pumpAndSettle();
    expect(find.textContaining('СТАТИСТИКА КЛУБА'), findsOneWidget);

    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    final rowAgain = find.byKey(ValueKey('competition-scorer-$top'));
    await tester.ensureVisible(rowAgain);
    await tester.tap(rowAgain);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('player-screen-$top')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('поиск в мире находит клуб и игрока и открывает их страницы', (tester) async {
    final h = _makeHarness(base);
    final player = h.data.playersOfClub(_arsenalId).first;
    await _pump(tester, WorldScreen(data: h.data, career: h.career));

    await tester.enterText(find.byKey(const ValueKey('world-search')), 'Arsenal');
    await tester.pumpAndSettle();
    final clubResult = find.byKey(const ValueKey('world-search-club-$_arsenalId'));
    expect(clubResult, findsOneWidget);
    await tester.tap(clubResult);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('club-screen-$_arsenalId')), findsOneWidget);
    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('world-screen')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('world-search')), player.shortName);
    await tester.pumpAndSettle();
    final playerResult = find.byKey(ValueKey('world-search-player-${player.id}'));
    expect(playerResult, findsOneWidget);
    await tester.ensureVisible(playerResult);
    await tester.pumpAndSettle();
    await tester.tap(playerResult);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('player-screen-${player.id}')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('клуб: вкладки, календарь и матч-центр из результата', (tester) async {
    final h = _makeHarness(base);
    final fixtures = h.data
        .fixturesOfClub(_arsenalId)
        .where((f) => f.season == '2025/26' && f.leagueId == _premierId)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final playedFixture = fixtures.firstWhere((f) => h.career.results.containsKey(f.id));

    await _pump(tester, ClubScreen(data: h.data, career: h.career, clubId: _arsenalId));
    expect(find.byKey(const ValueKey('club-screen-$_arsenalId')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('club-tab-3')));
    await tester.tap(find.byKey(const ValueKey('club-tab-3')));
    await tester.pumpAndSettle();
    final score = find.byKey(ValueKey('match-open-${playedFixture.id}'));
    expect(score, findsOneWidget);
    await tester.ensureVisible(score);
    await tester.tap(score);
    await tester.pumpAndSettle();
    expect(find.text('ХОД МАТЧА'), findsOneWidget);
    expect(find.text('СОСТАВЫ'), findsOneWidget);
    await tester.tap(find.text('Закрыть'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('club-tab-4')));
    await tester.tap(find.byKey(const ValueKey('club-tab-4')));
    await tester.pumpAndSettle();
    expect(find.textContaining('СТАТИСТИКА КЛУБА'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('club-tab-10')));
    await tester.tap(find.byKey(const ValueKey('club-tab-10')));
    await tester.pumpAndSettle();
    expect(find.textContaining('ИСТОРИЯ КЛУБА'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('чужой клуб показывает урезанный набор вкладок', (tester) async {
    final h = _makeHarness(base);
    const otherClubId = 'club:eng_manchester_city';
    await _pump(tester, ClubScreen(data: h.data, career: h.career, clubId: otherClubId));
    expect(find.byKey(const ValueKey('club-screen-$otherClubId')), findsOneWidget);
    // У чужого клуба шесть вкладок: состав, календарь, статистика, трансферы,
    // трофеи и история; вкладок управления своим клубом нет.
    expect(find.byKey(const ValueKey('club-tab-5')), findsOneWidget);
    expect(find.byKey(const ValueKey('club-tab-6')), findsNothing);
    expect(find.text('Тактика'), findsNothing);
    expect(find.text('Тренировки'), findsNothing);
    expect(find.text('Финансы'), findsNothing);
    expect(find.text('Совет'), findsNothing);
    expect(find.text('Штаб'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('club-tab-4')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trophy-room-screen')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('список наблюдения: профиль игрока и фильтр на рынке трансферов', (tester) async {
    final h = _makeHarness(base);
    final target = h.data.allPlayers.firstWhere((player) {
      final ps = h.career.playerState(player.id);
      return ps != null && ps.clubId != null && ps.clubId != _arsenalId && ps.loanParentClubId == null && player.overall >= 75;
    });
    await _pump(tester, PlayerScreen(data: h.data, career: h.career, playerId: target.id));
    final watchButton = find.byKey(const ValueKey('player-watchlist'));
    expect(watchButton, findsOneWidget);
    await tester.ensureVisible(watchButton);
    await tester.tap(watchButton);
    await tester.pumpAndSettle();
    expect(h.career.isWatched(target.id), isTrue);
    expect(find.textContaining('Убрать из наблюдения'), findsWidgets);

    await _pump(tester, TransfersScreen(data: h.data, career: h.career, onChanged: () async {}));
    await tester.tap(find.text('Наблюдение'));
    await tester.pumpAndSettle();
    expect(find.text(target.shortName), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('в мире есть лидеры Европы, главные новости и история сезонов', (tester) async {
    final h = _makeHarness(base);
    await _pump(tester, WorldScreen(data: h.data, career: h.career));
    expect(find.textContaining('ЛУЧШИЕ БОМБАРДИРЫ ЕВРОПЫ'), findsOneWidget);
    expect(find.textContaining('ГЛАВНЫЕ НОВОСТИ'), findsOneWidget);
    expect(find.textContaining('ИСТОРИЯ СЕЗОНОВ'), findsOneWidget);
    final europeScorer = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key as ValueKey<String>).value.startsWith('world-europe-scorer-'),
    );
    expect(europeScorer, findsWidgets);
    final newsItem = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> && (widget.key as ValueKey<String>).value.startsWith('world-news-'),
    );
    expect(newsItem, findsWidgets);
    await tester.ensureVisible(newsItem.first);
    await tester.pumpAndSettle();
    await tester.tap(newsItem.first);
    await tester.pumpAndSettle();
    expect(find.text('Закрыть'), findsOneWidget);
    await tester.tap(find.text('Закрыть'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('в профиле игрока показываются связи с партнёрами по сыгранности', (tester) async {
    final h = _makeHarness(base);
    String? playerId;
    for (final entry in h.career.pairCohesion.entries) {
      final parts = entry.key.split('|');
      if (parts.length != 2) continue;
      if (h.career.playerState(parts[0])?.clubId != _arsenalId) continue;
      if (h.career.playerState(parts[1])?.clubId != _arsenalId) continue;
      if (CohesionEngine.pairLevel(h.career, parts[0], parts[1]) <= 0) continue;
      playerId = parts[0];
      break;
    }
    expect(playerId, isNotNull);
    await _pump(tester, PlayerScreen(data: h.data, career: h.career, playerId: playerId!));
    expect(find.byKey(ValueKey('player-screen-$playerId')), findsOneWidget);
    expect(find.textContaining('СВЯЗИ С ПАРТНЁРАМИ'), findsOneWidget);
    final partnerRows = find.byWidgetPredicate(
      (widget) => widget.key is ValueKey<String> && (widget.key as ValueKey<String>).value.startsWith('player-partner-'),
    );
    expect(partnerRows, findsWidgets);
    expect(find.textContaining('Сыграно вместе:'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('в трансферах из карточки игрока открывается профиль', (tester) async {
    final h = _makeHarness(base);
    final strikers = h.data.playersOfClub(_arsenalId).where((p) => ScoutingEngine.slotOf(p) == 'ST').toList();
    for (var i = 1; i < strikers.length; i++) {
      h.career.playerState(strikers[i].id)!.clubId = null;
    }
    final recommendations = ScoutingEngine.recommendations(h.data, h.career);
    expect(recommendations, isNotEmpty);
    final first = recommendations.first;

    await _pump(tester, TransfersScreen(data: h.data, career: h.career, onChanged: () async {}));
    await tester.tap(find.text('Рекомендации'));
    await tester.pumpAndSettle();
    final row = find.byKey(ValueKey('scout-rec-${first.playerId}'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    final profile = find.byKey(const ValueKey('transfer-profile-market'));
    expect(profile, findsOneWidget);
    await tester.ensureVisible(profile);
    await tester.tap(profile);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('player-screen-${first.playerId}')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
