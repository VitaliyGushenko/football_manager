import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

void main() {
  test('Player переживает round-trip через JSON', () {
    final player = Player(
      id: 'player:test_1',
      sourceId: '1',
      name: 'Test Player',
      shortName: 'T. Player',
      nationality: const Nationality(name: 'England', nameRu: 'Англия', iso3: 'GBR'),
      age: 24,
      dateOfBirth: '2001-01-01',
      heightCm: 180,
      weightKg: 75,
      preferredFoot: 'right',
      positions: const ['ST', 'LW'],
      primaryPosition: 'ST',
      overall: 78,
      potential: 85,
      attributes: const {'finishing': 80, 'passing': 70},
      goalkeeping: const {},
      marketValueEur: 12000000,
      weeklyWageEur: 45000,
      contractUntil: '2028-06-30',
      morale: 72,
      fitness: 98,
      form: 0.25,
      isGenerated: false,
      isLoanedIn: false,
      squadNumber: 9,
      clubId: 'club:test',
    );

    final json = player.toJson();
    final restored = Player.fromJson(json);

    expect(restored.id, player.id);
    expect(restored.name, player.name);
    expect(restored.nationality.nameRu, 'Англия');
    expect(restored.positions, ['ST', 'LW']);
    expect(restored.attributes['finishing'], 80);
    expect(restored.goalkeeping, isEmpty);
    expect(restored.contractUntilDate, DateTime(2028, 6, 30));
    expect(restored.positionGroup, 'FWD');
    expect(restored.isGoalkeeper, isFalse);
  });

  test('Club и League переживают round-trip через JSON', () {
    final club = Club(
      id: 'club:test',
      name: 'Test FC',
      shortName: 'Test',
      country: 'ENG',
      leagueId: 'league:test',
      city: null,
      stadium: null,
      capacity: null,
      colors: ClubColors(primary: '#112233', secondary: '#FFFFFF'),
      reputation: 70,
      transferBudgetEur: 10000000,
      wageBudgetEurPerWeek: 500000,
      balanceEur: 5000000,
      squadValueEur: 80000000,
      wageBillEur: 400000,
      squadOverall: 74,
      badgeAsset: 'assets/badges/test.png',
      preferredFormation: '4-3-3',
      preferredStyle: 'balanced',
      rivalClubIds: ['club:other'],
    );
    final restoredClub = Club.fromJson(club.toJson());
    expect(restoredClub.id, club.id);
    expect(restoredClub.colors.primary, '#112233');
    expect(restoredClub.rivalClubIds, ['club:other']);

    const league = League(
      id: 'league:test',
      name: 'Тестовая лига',
      shortName: 'Тест',
      country: 'ENG',
      tier: 1,
      season: '2025/26',
      clubIds: ['club:test'],
      promotionSpots: 0,
      relegationSpots: 3,
      tvRevenueEurPerSeason: 100000000,
    );
    final restoredLeague = League.fromJson(league.toJson());
    expect(restoredLeague.name, 'Тестовая лига');
    expect(restoredLeague.clubIds, ['club:test']);
    expect(restoredLeague.relegationSpots, 3);
  });

  test('Fixture и GameData работают вместе', () {
    const fixture = Fixture(
      id: 'fixture:test_1',
      leagueId: 'league:test',
      season: '2025/26',
      round: 1,
      roundLabel: 'Matchday 1',
      date: '2025-08-15',
      time: '20:00',
      homeClubId: 'club:home',
      awayClubId: 'club:away',
      status: 'scheduled',
      homeScore: null,
      awayScore: null,
    );
    final restored = Fixture.fromJson(fixture.toJson());
    expect(restored.id, fixture.id);
    expect(restored.isPlayed, isFalse);
    expect(restored.date, '2025-08-15');

    final gameData = GameData(
      datasetVersion: 'test',
      season: '2025/26',
      leagues: const [
        League(
          id: 'league:test',
          name: 'Тест',
          shortName: 'Тест',
          country: 'ENG',
          tier: 1,
          season: '2025/26',
          clubIds: ['club:home', 'club:away'],
          promotionSpots: 0,
          relegationSpots: 0,
          tvRevenueEurPerSeason: 0,
        ),
      ],
      clubs: [
        Club(
          id: 'club:home',
          name: 'Home FC',
          shortName: 'Home',
          country: 'ENG',
          leagueId: 'league:test',
          city: null,
          stadium: null,
          capacity: null,
          colors: ClubColors(primary: '#000000', secondary: '#FFFFFF'),
          reputation: 60,
          transferBudgetEur: 0,
          wageBudgetEurPerWeek: 0,
          balanceEur: 0,
          squadValueEur: 0,
          wageBillEur: 0,
          squadOverall: 60,
          badgeAsset: '',
          preferredFormation: '4-3-3',
          preferredStyle: 'balanced',
          rivalClubIds: [],
        ),
        Club(
          id: 'club:away',
          name: 'Away FC',
          shortName: 'Away',
          country: 'ENG',
          leagueId: 'league:test',
          city: null,
          stadium: null,
          capacity: null,
          colors: ClubColors(primary: '#000000', secondary: '#FFFFFF'),
          reputation: 60,
          transferBudgetEur: 0,
          wageBudgetEurPerWeek: 0,
          balanceEur: 0,
          squadValueEur: 0,
          wageBillEur: 0,
          squadOverall: 60,
          badgeAsset: '',
          preferredFormation: '4-3-3',
          preferredStyle: 'balanced',
          rivalClubIds: [],
        ),
      ],
      playersByLeague: const {},
      fixturesByLeague: const {
        'league:test': [fixture],
      },
    );

    expect(gameData.clubsOfLeague('league:test').length, 2);
    expect(gameData.fixturesOfLeague('league:test').length, 1);
    expect(gameData.fixturesOfClub('club:home').length, 1);
    expect(gameData.nextFixture('club:home', DateTime(2025, 1, 1))?.id, 'fixture:test_1');
    expect(gameData.nextFixture('club:home', DateTime(2026, 1, 1)), isNull);
  });
}
