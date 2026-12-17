import 'dart:math';

import '../models/career_state.dart';
import '../models/club.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/job_offer.dart';
import 'board_engine.dart';

/// Предложения возглавить другие клубы и смена места работы.
class JobOfferEngine {
  const JobOfferEngine._();

  static const int maxOffers = 3;

  /// Подбирает до трёх предложений от клубов, подходящих по репутации тренера.
  /// [afterDismissal] — после увольнения клубы скромнее; [fromClubId] — клуб,
  /// который нужно исключить (текущий или только что покинутый).
  static List<JobOffer> generateOffers(
    GameData data,
    CareerState state, {
    required bool afterDismissal,
    String? fromClubId,
  }) {
    final currentClubId = fromClubId ?? (state.clubId.isEmpty ? null : state.clubId);
    final reputation = state.coachReputation.clamp(20, 95);
    final rng = Random(stableHash(
      'job_offers|${state.season}|${state.careerSeed}|$reputation|${afterDismissal ? 'out' : 'in'}|${currentClubId ?? ''}',
    ));
    // Репутация клуба в датасете лежит в диапазоне ~53–95: переводим в него
    // репутацию тренера (0–100). После увольнения клубы скромнее.
    double clubLevel(int coachReputation) => 53 + (coachReputation.clamp(20, 95) - 20) * 0.56;
    final center = clubLevel(reputation) - (afterDismissal ? 4 : 0);
    final minReputation = center - (afterDismissal ? 14 : 10);
    final maxReputation = center + (afterDismissal ? 2 : 8);

    var eligible = data.clubs
        .where((club) => club.id != currentClubId && club.reputation <= maxReputation && club.reputation >= minReputation)
        .toList();
    // Если клубов в диапазоне мало — расширяем его (вниз и немного вверх).
    for (var widen = 6; eligible.length < maxOffers && widen <= 30; widen += 6) {
      final low = minReputation - widen;
      final high = maxReputation + (afterDismissal ? (widen >= 18 ? 2 : 0) : widen);
      eligible = data.clubs
          .where((club) => club.id != currentClubId && club.reputation <= high && club.reputation >= low)
          .toList();
    }
    if (eligible.isEmpty) return const [];

    final shuffled = List<Club>.of(eligible)..shuffle(rng);
    final picked = <Club>[];
    final usedLeagues = <String>{};
    // Сначала стараемся предложить клубы из разных лиг.
    for (final club in shuffled) {
      if (picked.length >= maxOffers) break;
      if (usedLeagues.contains(club.leagueId)) continue;
      picked.add(club);
      usedLeagues.add(club.leagueId);
    }
    for (final club in shuffled) {
      if (picked.length >= maxOffers) break;
      if (picked.any((existing) => existing.id == club.id)) continue;
      picked.add(club);
    }
    picked.sort((a, b) => b.reputation.compareTo(a.reputation));

    final seasonCode = state.season.replaceAll('/', '');
    final offers = <JobOffer>[];
    for (var i = 0; i < picked.length; i++) {
      final club = picked[i];
      offers.add(JobOffer(
        id: 'job:$seasonCode:${club.id}:$i',
        clubId: club.id,
        season: state.season,
        message: afterDismissal
            ? 'Клуб готов дать вам новый шанс и предлагает возглавить команду.'
            : 'Руководство клуба впечатлено вашей работой и предлагает возглавить команду.',
      ));
    }
    return offers;
  }

  /// Принимает предложение: тренер переходит в новый клуб, сбрасываются
  /// клубные настройки, лидержер и тактика, назначается новая цель совета.
  static bool acceptOffer(GameData data, CareerState state, String offerId) {
    final index = state.jobOffers.indexWhere((offer) => offer.id == offerId);
    if (index < 0) return false;
    final offer = state.jobOffers[index];
    final club = data.clubById(offer.clubId);
    if (club == null) return false;
    final league = data.leagueById(club.leagueId);

    state.jobOffers.clear();
    state.clubId = club.id;
    state.careerOver = false;
    state.careerOverReason = '';
    state.lineup = <String>[];
    state.bench = <String>[];
    state.transferListed.clear();
    state.loanListed.clear();
    state.incomingOffers.clear();
    state.lastMatchReport = null;
    state.trainingFocus = 'balanced';
    state.trainingIntensity = 1;
    state.individualPrograms.clear();
    final confidenceBefore = state.boardConfidence;
    state.boardConfidence = 60;
    if (60 != confidenceBefore) {
      state.recordBoardConfidenceEvent(
        delta: 60 - confidenceBefore,
        confidenceAfter: 60,
        reason: 'Назначение главным тренером ${club.name}',
      );
    }
    BoardEngine.assignObjective(data, state);

    state.ledger.clear();
    state.addLedgerEntry(
      category: 'budget',
      description: 'Бюджет клуба на сезон',
      amountEur: state.clubState(club.id)?.balanceEur ?? club.balanceEur,
      date: state.date,
    );
    state.addInboxMessage(
      category: 'club',
      title: 'Вы назначены главным тренером ${club.name}',
      body: '${state.coachName} возглавил ${club.name} (${league?.name ?? ''}). '
          'Цель сезона — ${state.objectiveText.toLowerCase()} (не ниже ${state.objectiveTarget}-го места). '
          'Доверие совета директоров: ${state.boardConfidence}%.',
      requiresAction: true,
      actionType: 'board',
      targetId: club.id,
      date: state.date,
    );
    return true;
  }
}
