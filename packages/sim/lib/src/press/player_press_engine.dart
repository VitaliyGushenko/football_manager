import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/player_career.dart';
import 'player_press_models.dart';
import 'player_press_question_bank.dart';

/// Движок личных пресс-конференций игрока. Меняет только личные показатели
/// персонажа и не трогает совет директоров, обещания тренера и jobOffers.
class PlayerPressEngine {
  const PlayerPressEngine._();

  static const int maxPressHistory = 40;

  /// После любого сыгранного матча с участием персонажа доступно интервью,
  /// если за этот матч пресса ещё не была.
  static bool canInterview(CareerState state, String fixtureId) {
    final career = state.playerCareer;
    if (career == null || fixtureId.isEmpty) return false;
    if (career.hasPressRecord(fixtureId)) return false;
    final log = _logFor(career, fixtureId);
    return log != null && log.played;
  }

  /// Автоматическое предложение прессы после яркого матча или инфоповода.
  static bool autoOffer(CareerState state, String fixtureId) {
    final career = state.playerCareer;
    if (career == null || !canInterview(state, fixtureId)) return false;
    final log = _logFor(career, fixtureId)!;
    if (log.rating >= 7.0 || log.goals > 0 || log.assists > 0 || log.motm) {
      return true;
    }
    if (_isDebut(career, log)) return true;
    // Серия голов.
    final played = career.matchLog.where((l) => l.played).toList(growable: false);
    final index = played.indexWhere((l) => l.fixtureId == fixtureId);
    if (index > 0 && log.goals > 0 && played[index - 1].goals > 0) return true;
    // Трансферные слухи/предложения.
    if (career.offers.isNotEmpty) return true;
    return false;
  }

  static bool _isDebut(PlayerCareerState career, PlayerMatchLog log) {
    for (final item in career.matchLog) {
      if (item.fixtureId == log.fixtureId) return item == log && career.matchLog.where((l) => l.played).length == 1;
      if (item.played) break;
    }
    return false;
  }

  static PlayerMatchLog? _logFor(PlayerCareerState career, String fixtureId) {
    for (final log in career.matchLog.reversed) {
      if (log.fixtureId == fixtureId) return log;
    }
    return null;
  }

  static PlayerPressConference? buildConference(
    GameData data,
    CareerState state,
    String fixtureId,
  ) {
    final career = state.playerCareer;
    if (career == null || !canInterview(state, fixtureId)) return null;
    final log = _logFor(career, fixtureId)!;
    final player = data.playerById(career.playerId);
    final club = data.clubById(state.clubId);
    final opponent = data.clubById(log.opponentClubId);
    final clubName = club?.name ?? state.clubId;
    final opponentName = opponent?.name ?? log.opponentClubId;
    final playerName = player?.shortName ?? 'Игрок';
    final score = '${log.homeScore}:${log.awayScore}';
    final rating = log.rating > 0 ? log.rating.toStringAsFixed(1) : '—';

    final topics = <String>[];
    void add(String topic) {
      if (!topics.contains(topic)) topics.add(topic);
    }

    if (_isDebut(career, log)) add('debut');
    if (log.goals >= 2) {
      add('brace');
    } else if (log.goals == 1) {
      add('goal');
    }
    if (log.assists > 0) add('assist');
    if (log.motm || log.rating >= 7.5) add('praise');
    if (log.rating > 0 && log.rating < 5.5) add('criticism');
    if ((log.homeScore - log.awayScore).abs() >= 3) add('result');
    if (log.subOnMinute != null) add('substitute');
    final played = career.matchLog.where((l) => l.played).toList(growable: false);
    final index = played.indexWhere((l) => l.fixtureId == fixtureId);
    if (index > 0 && log.goals > 0 && played[index - 1].goals > 0) add('streak');
    if (career.offers.isNotEmpty) add('contract');
    if (topics.isEmpty) add('performance');

    final selected = topics.take(3).toList(growable: false);
    final questions = [
      for (final topic in selected)
        PlayerPressQuestionBank.build(
          topic: topic,
          clubName: clubName,
          playerName: playerName,
          opponentName: opponentName,
          score: score,
          rating: rating,
        ),
    ];
    return PlayerPressConference(
      fixtureId: fixtureId,
      date: log.date,
      opponentClubId: log.opponentClubId,
      questions: List.unmodifiable(questions),
      context: {
        'debut': _isDebut(career, log) ? '1' : '0',
        'goals': '${log.goals}',
        'assists': '${log.assists}',
        'rating': rating,
        'motm': log.motm ? '1' : '0',
      },
    );
  }

  static int _diminish(int delta, double factor) {
    if (delta == 0) return 0;
    final value = (delta / factor).round();
    if (delta > 0 && value == 0) return 0;
    if (delta < 0 && value == 0) return 0;
    return value;
  }

  static double _diminishDouble(double delta, double factor) {
    if (delta == 0) return 0;
    final value = delta / factor;
    return (value * 10).round() / 10.0;
  }

  /// Применяет ответ к личным показателям персонажа (с затуханием повторов).
  static PlayerPressOutcome applyAnswer(
    GameData data,
    CareerState state,
    PlayerPressQuestion question,
    PlayerPressAnswerOption answer,
  ) {
    final career = state.playerCareer;
    if (career == null) {
      return PlayerPressOutcome(
        reaction: answer.reaction,
        probableHeadline: answer.headline,
      );
    }
    final isFollowUp = question.id.endsWith(':followup');
    final currentRepeats = career.pressMemory.repetitionsFor(question.topic);
    // Follow-up идёт в том же интервью: не считаем его повторным вопросом темы.
    final repetitions = isFollowUp && currentRepeats > 0
        ? currentRepeats - 1
        : currentRepeats;
    final factor = 1.0 + repetitions * 0.35;
    final trust = _diminish(answer.coachTrustDelta, factor);
    final fans = _diminish(answer.fanAffinityDelta, factor);
    final media = _diminish(answer.mediaReputationDelta, factor);
    final morale = _diminishDouble(answer.moraleDelta, factor);
    career.addCoachTrust(trust);
    career.addFanAffinity(fans);
    career.addMediaReputation(media);
    final ps = state.players[career.playerId];
    if (ps != null && morale != 0) ps.addMorale(morale);
    final outletDelta = media > 0 ? 1 : (media < 0 ? -1 : 0);
    career.pressMemory.rememberResponse(
      topic: question.topic,
      answerId: answer.id,
      outletId: question.outletId,
      outletDelta: outletDelta,
      countRepeat: !isFollowUp,
    );
    final player = data.playerById(career.playerId);
    final name = player?.shortName ?? 'Игрок';
    final headline = answer.headline.isEmpty
        ? '$name прокомментировал матч'
        : '$name: ${answer.headline}';
    return PlayerPressOutcome(
      reaction: answer.reaction,
      probableHeadline: headline,
      coachTrustDelta: trust,
      fanAffinityDelta: fans,
      mediaReputationDelta: media,
      moraleDelta: morale,
    );
  }

  /// Завершает конференцию: сохраняет запись и добавляет новость с цитатой
  /// (без дублей по storyId).
  static PlayerPressRecord complete(
    GameData data,
    CareerState state,
    PlayerPressConference conference, {
    required List<PlayerPressResponseRecord> responses,
    required String headline,
    bool skipped = false,
  }) {
    final career = state.playerCareer;
    if (career == null) {
      return PlayerPressRecord(
        id: 'player-press:${conference.fixtureId}',
        fixtureId: conference.fixtureId,
        date: conference.date,
        skipped: skipped,
        responses: responses,
        headline: headline,
      );
    }
    final existing = career.pressHistory
        .where((r) => r.fixtureId == conference.fixtureId)
        .toList(growable: false);
    if (existing.isNotEmpty) return existing.first;
    final id = 'player-press:${conference.fixtureId}';
    final record = PlayerPressRecord(
      id: id,
      fixtureId: conference.fixtureId,
      date: conference.date,
      skipped: skipped,
      responses: List.unmodifiable(responses),
      headline: skipped ? '' : headline,
    );
    career.pressHistory.add(record);
    if (career.pressHistory.length > maxPressHistory) {
      career.pressHistory.removeRange(0, career.pressHistory.length - maxPressHistory);
    }
    if (!skipped) {
      final storyId = 'player-press:${conference.fixtureId}';
      if (!state.newsFeed.any((article) => article.storyId == storyId)) {
        final playerId = career.playerId;
        final player = data.playerById(playerId);
        final quote = responses.isEmpty ? '' : responses.last.text;
        final outlet = conference.questions.isEmpty ? 'club' : conference.questions.first.outletId;
        state.addArticle(
          category: 'press',
          headline: headline.isEmpty ? '${player?.shortName ?? 'Игрок'} ответил прессе' : headline,
          lead: quote,
          body: '${player?.name ?? 'Игрок'} ответил на вопросы журналистов после матча. '
              '${quote.isNotEmpty ? '«$quote»' : ''}',
          outletId: outlet,
          authorName: '',
          storyId: storyId,
          relatedClubIds: [state.clubId],
          relatedPlayerIds: [playerId],
          fixtureId: conference.fixtureId,
          date: parseIsoDate(conference.date),
        );
      }
    }
    return record;
  }

  static PlayerPressRecord? recordFor(CareerState state, String fixtureId) {
    final career = state.playerCareer;
    if (career == null) return null;
    for (final record in career.pressHistory.reversed) {
      if (record.fixtureId == fixtureId) return record;
    }
    return null;
  }
}
