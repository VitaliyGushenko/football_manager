import 'dart:math';

import '../contract/player_talks.dart' show formatEuroShort;
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/sponsor_models.dart';
import 'league_table.dart';
import 'pyramid_engine.dart';

/// Спонсорские контракты: сезонные предложения, подписной бонус, срок и
/// влияние репутации/инфраструктуры на годовой доход.
class SponsorEngine {
  const SponsorEngine._();

  static const List<String> _sponsorNames = [
    'Apex Sports',
    'Nordic Energy',
    'Fly Emirates',
    'Global Bank',
    'Stellar Telecom',
    'Iberia Airlines',
    'Volt Motors',
    'Atlas Insurance',
    'Vanguard Tech',
    'Crown Beverages',
  ];

  static bool hasActiveSponsor(CareerState state, [String? clubId]) {
    final clubState = state.clubState(clubId ?? state.clubId);
    return clubState != null && clubState.sponsorName.isNotEmpty && clubState.sponsorSeasonsLeft > 0;
  }

  /// Детерминированные предложения на текущий сезон.
  static List<SponsorOffer> offers(GameData data, CareerState state, {String? clubId}) {
    final targetClubId = clubId ?? state.clubId;
    final club = data.clubById(targetClubId);
    final clubState = state.clubState(targetClubId);
    if (club == null || clubState == null) return const [];
    final rng = Random(stableHash('sponsors|$targetClubId|${state.season}|${state.careerSeed}'));
    final stadiumBoost = 1 + 0.06 * (clubState.stadiumLevel - 1);
    final base = (club.reputation * club.reputation * 1800 * stadiumBoost).round();
    final seasonCode = state.season.replaceAll('/', '');
    final offset = rng.nextInt(_sponsorNames.length);
    final names = [
      for (var i = 0; i < 3; i++) _sponsorNames[(offset + i * 3) % _sponsorNames.length],
    ];
    final leagueSize = data.leagueById(club.leagueId)?.clubIds.length ?? 20;
    final topHalfTarget = max(1, (leagueSize / 2).round());
    final topSixTarget = leagueSize <= 12 ? 4 : 6;
    final topFourTarget = leagueSize <= 12 ? 3 : 4;
    final result = <SponsorOffer>[
      // Долгосрочные контракты выгоднее однолетних: годовой доход растёт
      // с сроком, а подписной бонус и бонус за место компенсируют риск.
      // Раньше, наоборот, всегда выгоднее было перезаключать контракт на
      // один сезон и ежегодно получать подписной бонус.
      SponsorOffer(
        id: 'sponsor:$seasonCode:$targetClubId:0',
        name: names[0],
        annualEur: (base * 0.98).round(),
        seasons: 1,
        signingBonusEur: (base * 0.02).round(),
        bonusEur: (base * 0.10).round(),
        bonusTargetPosition: topHalfTarget,
      ),
      SponsorOffer(
        id: 'sponsor:$seasonCode:$targetClubId:1',
        name: names[1],
        annualEur: (base * 1.02).round(),
        seasons: 2,
        signingBonusEur: (base * 0.06).round(),
        bonusEur: (base * 0.25).round(),
        bonusTargetPosition: topSixTarget,
      ),
      SponsorOffer(
        id: 'sponsor:$seasonCode:$targetClubId:2',
        name: names[2],
        annualEur: (base * 1.06).round(),
        seasons: 3,
        signingBonusEur: (base * 0.09).round(),
        bonusEur: (base * 0.40).round(),
        bonusTargetPosition: topFourTarget,
      ),
    ];
    return List.unmodifiable(result);
  }

  static SponsorResult accept({
    required GameData data,
    required CareerState state,
    required String offerId,
  }) {
    final clubState = state.clubState(state.clubId);
    if (clubState == null) {
      return const SponsorResult(success: false, message: 'Клуб не найден.');
    }
    if (hasActiveSponsor(state)) {
      return SponsorResult(
        success: false,
        message: 'У клуба уже действует контракт со спонсором «${clubState.sponsorName}».',
      );
    }
    SponsorOffer? offer;
    for (final candidate in offers(data, state)) {
      if (candidate.id == offerId) {
        offer = candidate;
        break;
      }
    }
    if (offer == null) {
      return const SponsorResult(success: false, message: 'Предложение спонсора больше не актуально.');
    }
    clubState.sponsorName = offer.name;
    clubState.sponsorAnnualEur = offer.annualEur;
    clubState.sponsorSeasonsLeft = offer.seasons;
    clubState.sponsorBonusEur = offer.bonusEur;
    clubState.sponsorBonusTarget = offer.bonusTargetPosition;
    if (offer.signingBonusEur > 0) {
      clubState.balanceEur += offer.signingBonusEur;
      state.addLedgerEntry(
        category: 'sponsor',
        description: 'Подписной бонус: ${offer.name}',
        amountEur: offer.signingBonusEur,
        date: state.date,
      );
    }
    state.addInboxMessage(
      category: 'finance',
      title: 'Спонсорский контракт: ${offer.name}',
      body: 'Клуб подписал контракт с «${offer.name}» на ${offer.seasons} сез. '
          'Годовой доход: ${(offer.annualEur / 1000000).toStringAsFixed(1)} млн евро, '
          'подписной бонус: ${(offer.signingBonusEur / 1000000).toStringAsFixed(1)} млн евро.'
          '${offer.bonusEur > 0 && offer.bonusTargetPosition > 0 ? ' Бонус: ${formatEuroShort(offer.bonusEur)} за место не ниже ${offer.bonusTargetPosition}-го.' : ''}',
      requiresAction: false,
      actionType: 'finance',
      targetId: offer.id,
      date: state.date,
    );
    return SponsorResult(
      success: true,
      message: 'Контракт с «${offer.name}» подписан на ${offer.seasons} сез.',
      offer: offer,
    );
  }

  /// Назначает детерминированный спонсорский контракт клубу ИИ, если у него
  /// нет активного контракта. Пользователь подписывает спонсора сам.
  static void _ensureAIClubSponsor(GameData data, CareerState state, String clubId) {
    if (clubId == state.clubId) return;
    final clubState = state.clubState(clubId);
    if (clubState == null) return;
    if (clubState.sponsorName.isNotEmpty && clubState.sponsorSeasonsLeft > 0) return;
    final clubOffers = offers(data, state, clubId: clubId);
    if (clubOffers.isEmpty) return;
    // Долгосрочный контракт (2 сезона) — стабильный доход и ежегодное продление.
    final offer = clubOffers.length > 1 ? clubOffers[1] : clubOffers.first;
    clubState.sponsorName = offer.name;
    clubState.sponsorAnnualEur = offer.annualEur;
    clubState.sponsorSeasonsLeft = offer.seasons;
    clubState.sponsorBonusEur = offer.bonusEur;
    clubState.sponsorBonusTarget = offer.bonusTargetPosition;
  }

  /// Дозаполняет спонсорские контракты всех клубов ИИ.
  static void ensureAIContracts(GameData data, CareerState state) {
    for (final club in data.clubs) {
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      _ensureAIClubSponsor(data, state, club.id);
    }
  }

  /// Стартовые контракты ИИ на первый сезон (без уменьшения срока).
  static void ensureInitialAIContracts(GameData data, CareerState state) {
    ensureAIContracts(data, state);
  }

  /// В начале нового сезона уменьшает срок действующих контрактов и
  /// автоматически продлевает/заключает спонсорские контракты ИИ-клубов.
  static void processNewSeason(GameData data, CareerState state) {
    for (final club in data.clubs) {
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      final clubState = state.clubState(club.id);
      if (clubState == null || clubState.sponsorName.isEmpty) continue;
      if (clubState.sponsorSeasonsLeft > 0) {
        clubState.sponsorSeasonsLeft -= 1;
      }
      if (clubState.sponsorSeasonsLeft <= 0) {
        clubState.sponsorName = '';
        clubState.sponsorAnnualEur = 0;
        clubState.sponsorSeasonsLeft = 0;
        clubState.sponsorBonusEur = 0;
        clubState.sponsorBonusTarget = 0;
      }
    }
    ensureAIContracts(data, state);
  }

  /// Выплачивает спонсорские бонусы за итоговое место в лиге. Бонус получают
  /// и клубы ИИ, и пользователь; у пользователя он попадает в леджер,
  /// входящие и ленту новостей.
  static void applyPerformanceBonuses({
    required GameData data,
    required CareerState state,
    required Map<String, List<TableRow>> tables,
    required DateTime date,
  }) {
    for (final club in data.clubs) {
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      final clubState = state.clubState(club.id);
      if (clubState == null) continue;
      if (clubState.sponsorName.isEmpty || clubState.sponsorSeasonsLeft <= 0) continue;
      final bonus = clubState.sponsorBonusEur;
      final target = clubState.sponsorBonusTarget;
      if (bonus <= 0 || target <= 0) continue;
      final table = tables[club.leagueId];
      if (table == null || table.isEmpty) continue;
      final index = table.indexWhere((row) => row.clubId == club.id);
      if (index < 0) continue;
      final position = index + 1;
      if (position > target) continue;
      clubState.balanceEur += bonus;
      clubState.transferBudgetEur += (bonus * 0.25).round();
      if (club.id != state.clubId) continue;
      state.addLedgerEntry(
        category: 'sponsor',
        description: 'Спонсорский бонус: ${clubState.sponsorName} (${position}-е место)',
        amountEur: bonus,
        date: date,
      );
      state.addInboxMessage(
        category: 'finance',
        title: 'Спонсорский бонус',
        body: '${clubState.sponsorName} выплатил бонус ${formatEuroShort(bonus)} за ${position}-е место '
            'в чемпионате (условие — не ниже ${target}-го). Часть суммы добавлена в трансферный бюджет.',
        requiresAction: false,
        actionType: 'finance',
        targetId: club.id,
        date: date,
      );
      state.addArticle(
        category: 'club',
        outletId: 'club',
        headline: '${club.name} получил спонсорский бонус',
        body: '${clubState.sponsorName} выплатил ${formatEuroShort(bonus)} за ${position}-е место в лиге. '
            'Бонус предусмотрен контрактом за финиш не ниже ${target}-го места.',
        date: date,
        relatedClubIds: [club.id],
      );
    }
  }
}
