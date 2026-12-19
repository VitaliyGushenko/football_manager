/// Европейский клубный турнир под эгидой УЕФА.
class EuropeanCompetition {
  const EuropeanCompetition({
    required this.id,
    required this.name,
    required this.shortName,
    required this.tier,
    required this.finalPrizeEur,
    required this.transferBonusEur,
    required this.reputationBonus,
    required this.boardBonus,
    this.leagueWinPrizeEur = 0,
    this.leagueDrawPrizeEur = 0,
    this.playoffPrizeEur = 0,
    this.r16PrizeEur = 0,
    this.qfPrizeEur = 0,
    this.sfPrizeEur = 0,
    this.finalistPrizeEur = 0,
  });

  final String id;
  final String name;
  final String shortName;

  /// 1 — Лига чемпионов, 2 — Лига Европы, 3 — Лига конференций.
  final int tier;
  final int finalPrizeEur;
  final int transferBonusEur;
  final int reputationBonus;
  final int boardBonus;

  /// Призовые за победу/ничью в общем этапе и за проход стадий.
  final int leagueWinPrizeEur;
  final int leagueDrawPrizeEur;
  final int playoffPrizeEur;
  final int r16PrizeEur;
  final int qfPrizeEur;
  final int sfPrizeEur;
  final int finalistPrizeEur;
}

const List<EuropeanCompetition> europeanCompetitions = [
  EuropeanCompetition(
    id: 'euro:ucl',
    name: 'Лига чемпионов УЕФА',
    shortName: 'Лига чемпионов',
    tier: 1,
    finalPrizeEur: 20000000,
    transferBonusEur: 8000000,
    reputationBonus: 10,
    boardBonus: 10,
    leagueWinPrizeEur: 2100000,
    leagueDrawPrizeEur: 700000,
    playoffPrizeEur: 1000000,
    r16PrizeEur: 2000000,
    qfPrizeEur: 4000000,
    sfPrizeEur: 6000000,
    finalistPrizeEur: 8000000,
  ),
  EuropeanCompetition(
    id: 'euro:uel',
    name: 'Лига Европы УЕФА',
    shortName: 'Лига Европы',
    tier: 2,
    finalPrizeEur: 10000000,
    transferBonusEur: 4000000,
    reputationBonus: 7,
    boardBonus: 6,
    leagueWinPrizeEur: 630000,
    leagueDrawPrizeEur: 210000,
    playoffPrizeEur: 400000,
    r16PrizeEur: 800000,
    qfPrizeEur: 1600000,
    sfPrizeEur: 2500000,
    finalistPrizeEur: 4000000,
  ),
  EuropeanCompetition(
    id: 'euro:uecl',
    name: 'Лига конференций УЕФА',
    shortName: 'Лига конференций',
    tier: 3,
    finalPrizeEur: 5000000,
    transferBonusEur: 2000000,
    reputationBonus: 5,
    boardBonus: 4,
    leagueWinPrizeEur: 400000,
    leagueDrawPrizeEur: 133000,
    playoffPrizeEur: 250000,
    r16PrizeEur: 500000,
    qfPrizeEur: 1000000,
    sfPrizeEur: 1500000,
    finalistPrizeEur: 2500000,
  ),
];

EuropeanCompetition? europeanCompetitionById(String id) {
  for (final competition in europeanCompetitions) {
    if (competition.id == id) return competition;
  }
  return null;
}

bool isEuropeanId(String id) => id.startsWith('euro:');

/// Квоты стран в еврокубках: сколько клубов из лиги попадает в каждый турнир.
class EuropeanSlots {
  const EuropeanSlots(this.championsLeague, this.europaLeague, this.conferenceLeague);

  final int championsLeague;
  final int europaLeague;
  final int conferenceLeague;
}

/// Порядок лиг соответствует силе чемпионата: первые места идут в ЛЧ,
/// следующие — в ЛЕ, затем — в Лигу конференций.
const Map<String, EuropeanSlots> europeanSlotsByLeague = {
  'league:eng_premier': EuropeanSlots(5, 4, 4),
  'league:esp_la_liga': EuropeanSlots(5, 4, 3),
  'league:ger_bundesliga': EuropeanSlots(5, 4, 3),
  'league:ita_serie_a': EuropeanSlots(5, 4, 3),
  'league:fra_ligue_1': EuropeanSlots(4, 4, 3),
  'league:ned_eredivisie': EuropeanSlots(3, 3, 4),
  'league:por_primeira': EuropeanSlots(3, 3, 4),
  'league:bel_pro_league': EuropeanSlots(2, 3, 3),
  'league:tur_super_lig': EuropeanSlots(2, 3, 3),
  'league:sco_premiership': EuropeanSlots(1, 2, 3),
  'league:aut_bundesliga': EuropeanSlots(1, 2, 3),
};

const int europeanLeaguePhaseSize = 36;
const int europeanLeaguePhaseMatchesPerTeam = 8;
