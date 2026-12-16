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
