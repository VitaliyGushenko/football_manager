import 'dart:math';

import '../models/career_state.dart';
import '../models/club.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/job_offer.dart';
import 'board_engine.dart';
import 'club_strategy_engine.dart';
import 'league_table.dart';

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
    bool midSeason = false,
  }) {
    final currentClubId = fromClubId ?? (state.clubId.isEmpty ? null : state.clubId);
    final reputation = state.coachReputation.clamp(20, 95);
    final rng = Random(stableHash(
      'job_offers|${state.season}|${state.careerSeed}|$reputation|${afterDismissal ? 'out' : 'in'}|${currentClubId ?? ''}${midSeason ? '|mid' : ''}',
    ));
    // Репутация клуба в датасете лежит в диапазоне ~53–95: переводим в него
    // репутацию тренера (0–100). После увольнения клубы скромнее.
    double clubLevel(int coachReputation) => 53 + (coachReputation.clamp(20, 95) - 20) * 0.56;
    final center = clubLevel(reputation) - (afterDismissal ? 4 : 0);
    final minReputation = center - (afterDismissal ? 14 : 10);
    final maxReputation = center + (afterDismissal ? 2 : 8);

    final activeClubs = data.clubs
        .where((club) => data.leagues.any((league) => league.clubIds.contains(club.id)))
        .toList(growable: false);
    var eligible = activeClubs
        .where((club) => club.id != currentClubId && club.reputation <= maxReputation && club.reputation >= minReputation)
        .toList();
    // Если клубов в диапазоне мало — расширяем его (вниз и немного вверх).
    for (var widen = 6; eligible.length < maxOffers && widen <= 30; widen += 6) {
      final low = minReputation - widen;
      final high = maxReputation + (afterDismissal ? (widen >= 18 ? 2 : 0) : widen);
      eligible = activeClubs
          .where((club) => club.id != currentClubId && club.reputation <= high && club.reputation >= low)
          .toList();
    }
    // В середине сезона приглашают прежде всего клубы, которые проваливают
    // ожидания и готовы сменить тренера. Если таких в диапазоне нет (например,
    // в тестовой ситуации без сыгранных матчей) — работает обычный подбор.
    if (midSeason) {
      final struggling = eligible
          .where((club) => _isStruggling(data, state, club))
          .toList(growable: false);
      if (struggling.isNotEmpty) eligible = struggling;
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
            : (midSeason
                ? 'Клуб ищет нового тренера и хочет видеть вас у руля уже в этом сезоне.'
                : 'Руководство клуба впечатлено вашей работой и предлагает возглавить команду.'),
      ));
    }
    return offers;
  }

  /// Предложения работы в течение сезона (январское окно): приходят успешным
  /// тренерам с высокой репутацией, если у них ещё нет активных предложений.
  static List<JobOffer> maybeMidSeasonOffers(GameData data, CareerState state, DateTime date) {
    if (state.careerOver || state.clubId.isEmpty) return const [];
    if (date.month != 1 || date.day != 1) return const [];
    if (state.jobOffers.isNotEmpty) return const [];
    if (state.coachReputation < 58 || state.boardConfidence < 45) return const [];
    final seasonStartYear = int.tryParse(state.season.split('/').first) ?? state.date.year;
    final midSeasonDate = isoDate(DateTime(seasonStartYear + 1, 1, 1));
    final alreadySent = state.inbox.any(
      (message) =>
          message.category == 'job' &&
          message.title.startsWith('Предложение работы в середине сезона') &&
          message.date == midSeasonDate,
    );
    if (alreadySent) return const [];
    final offers = generateOffers(data, state, afterDismissal: false, midSeason: true).take(2).toList(growable: false);
    if (offers.isEmpty) return const [];
    final names = offers.map((offer) => data.clubById(offer.clubId)?.name ?? offer.clubId).join(', ');
    state.addInboxMessage(
      category: 'job',
      title: 'Предложение работы в середине сезона (${state.season})',
      body: 'Ваши успехи заметили другие клубы. Поступили предложения: $names. '
          'Открыть их можно в хабе или на экране клуба.',
      requiresAction: true,
      actionType: 'board',
      targetId: offers.first.id,
      date: date,
    );
    return offers;
  }

  /// Клуб в середине сезона идёт заметно ниже ожиданий или близок к зоне
  /// вылета — именно такие команды обычно меняют тренера.
  static bool _isStruggling(GameData data, CareerState state, Club club) {
    final table = LeagueTable.compute(data, state, club.leagueId);
    if (table.isEmpty) return false;
    final index = table.indexWhere((row) => row.clubId == club.id);
    if (index < 0) return false;
    final actual = index + 1;
    final n = table.length;
    final expected = ClubStrategyEngine.expectedRank(data, club.leagueId, club.id);
    return actual - expected >= 4 || (actual > n - 4 && expected <= n ~/ 2);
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

    final previousClubId = state.clubId;
    if (previousClubId.isNotEmpty) {
      ClubStrategyEngine.replaceManager(data, state, previousClubId, tag: 'user_left');
    }
    state.jobOffers.clear();
    state.clubId = club.id;
    state.careerOver = false;
    state.careerOverReason = '';
    state.lineup = <String>[];
    state.bench = <String>[];
    state.transferListed.clear();
    state.loanListed.clear();
    state.incomingOffers.clear();
    state.syncTransferOfferInbox();
    state.transferOfferAttempts.clear();
    state.lastMatchReport = null;
    state.trainingFocus = 'balanced';
    state.trainingIntensity = 1;
    state.individualPrograms.clear();
    // Новый клуб — новая раздевалка: сбрасываем обещания игрокам, пресс-память,
    // сыгранность и текущую тактику прежнего клуба.
    state.pressMemory.recentQuestionIds.clear();
    state.pressMemory.topicLastAsked.clear();
    state.pressMemory.recentAnswers.clear();
    state.pressMemory.promises.clear();
    state.pairCohesion.clear();
    state.tacticUsage.clear();
    state.matchLessons.clear();
    state.scoutingMissions.clear();
    state.playerDuties.clear();
    state.playerInstructions.clear();
    for (final ps in state.players.values) {
      ps.promisedRole = null;
      ps.unfulfilledPromiseMatches = 0;
    }
    state.formation = formationSlots.containsKey(club.preferredFormation) ? club.preferredFormation : '4-3-3';
    state.mentality = 'balanced';
    state.pressing = 1;
    state.tempo = 1;
    state.width = 1;
    state.passingStyle = 1;
    state.defensiveLine = 1;
    state.attackFocus = 'balanced';
    final confidenceBefore = state.boardConfidence;
    state.boardConfidence = 60;
    if (60 != confidenceBefore) {
      state.recordBoardConfidenceEvent(
        delta: 60 - confidenceBefore,
        confidenceAfter: 60,
        reason: 'Назначение главным тренером ${club.name}',
      );
    }
    // Клуб ИИ расстаётся с прежним тренером и получает нового — пользователя.
    final strategy = ClubStrategyEngine.strategyOf(data, state, club.id);
    strategy
      ..managerName = state.coachName
      ..managerQuality = state.coachReputation.clamp(35, 95)
      ..seasonsAtClub = 0;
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
