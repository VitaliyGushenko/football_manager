import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/common/tournament_bracket.dart';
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

Fixture _fixture({
  required String id,
  String? stage,
  int? leg,
  required String roundLabel,
  required int round,
  required String home,
  required String away,
  required String date,
}) => Fixture(
      id: id,
      leagueId: 'competition:test',
      season: '2025/26',
      round: round,
      roundLabel: roundLabel,
      date: date,
      time: '20:00',
      homeClubId: home,
      awayClubId: away,
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
      stage: stage,
      leg: leg,
    );

void main() {
  late GameData base;

  setUpAll(() {
    base = _loadDatasetFromFiles();
  });

  testWidgets('кубковая сетка отображается колонками раундов с карточками пар', (tester) async {
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 1,
    );
    final fixtures = [
      _fixture(id: 'q1', stage: null, roundLabel: '1/4 финала', round: 1, home: 'club:eng_arsenal', away: 'club:eng_chelsea', date: '2026-01-10'),
      _fixture(id: 'q2', stage: null, roundLabel: '1/4 финала', round: 1, home: 'club:eng_liverpool', away: 'club:eng_everton', date: '2026-01-10'),
      _fixture(id: 's1', stage: null, roundLabel: '1/2 финала', round: 2, home: 'club:eng_arsenal', away: 'club:eng_liverpool', date: '2026-02-10'),
      _fixture(id: 'f1', stage: null, roundLabel: 'Финал', round: 3, home: 'club:eng_arsenal', away: 'club:eng_liverpool', date: '2026-03-10'),
    ];
    state.results['q1'] = const FixtureResult(homeScore: 2, awayScore: 0);
    final rounds = buildCupBracketRounds(data: data, career: state, fixtures: fixtures);
    expect(rounds.map((r) => r.title), ['1/4 финала', '1/2 финала', 'Финал']);
    expect(rounds.first.ties.first.home.isWinner, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SizedBox(
            height: 400,
            child: TournamentBracketView(data: data, career: state, rounds: rounds),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tournament-bracket')), findsOneWidget);
    expect(find.byKey(const ValueKey('bracket-round-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('bracket-round-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('bracket-tie-cup:q1')), findsOneWidget);
    expect(find.byKey(const ValueKey('bracket-tie-cup:f1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('еврокубковая сетка объединяет два матча в одну пару по сумме голов', (tester) async {
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 2,
    );
    final leg1 = _fixture(
      id: 'r16-l1',
      stage: 'r16',
      leg: 1,
      roundLabel: '1/8 финала',
      round: 10,
      home: 'club:eng_arsenal',
      away: 'club:esp_real_madrid',
      date: '2026-02-17',
    );
    final leg2 = _fixture(
      id: 'r16-l2',
      stage: 'r16',
      leg: 2,
      roundLabel: '1/8 финала',
      round: 11,
      home: 'club:esp_real_madrid',
      away: 'club:eng_arsenal',
      date: '2026-03-10',
    );
    state.results['r16-l1'] = const FixtureResult(homeScore: 2, awayScore: 1);
    state.results['r16-l2'] = const FixtureResult(homeScore: 1, awayScore: 1);
    final rounds = buildEuropeanBracketRounds(data: data, career: state, fixtures: [leg1, leg2]);
    expect(rounds, hasLength(1));
    expect(rounds.first.title, '1/8 финала');
    expect(rounds.first.ties, hasLength(1));
    final tie = rounds.first.ties.first;
    expect(tie.home.clubId, 'club:eng_arsenal');
    expect(tie.home.score, '3');
    expect(tie.away.score, '2');
    expect(tie.home.isWinner, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SizedBox(
            height: 300,
            child: TournamentBracketView(data: data, career: state, rounds: rounds),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bracket-tie-euro:r16-l1')), findsOneWidget);
    expect(find.textContaining('сумма'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
