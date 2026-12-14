import '../match/match_engine.dart';
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';

class PressAnswer {
  const PressAnswer({
    required this.text,
    required this.reaction,
    this.teamMoraleDelta = 0.0,
    this.targetMoraleDelta = 0.0,
  });

  final String text;
  final String reaction;
  final double teamMoraleDelta;
  final double targetMoraleDelta;
}

class PressQuestion {
  const PressQuestion({
    required this.text,
    required this.answers,
    this.targetPlayerId,
  });

  final String text;
  final List<PressAnswer> answers;
  final String? targetPlayerId;
}

/// Пресс-конференция до или после матча. Вопросы детерминированы контекстом.
class PressConference {
  const PressConference({
    required this.title,
    required this.preMatch,
    required this.questions,
  });

  final String title;
  final bool preMatch;
  final List<PressQuestion> questions;

  static PressConference beforeMatch(GameData data, CareerState state, Fixture fixture) {
    final clubId = state.clubId;
    final isHome = fixture.homeClubId == clubId;
    final opponentId = isHome ? fixture.awayClubId : fixture.homeClubId;
    final opponentName = data.clubById(opponentId)?.name ?? 'соперник';
    return PressConference(
      title: 'Пресс-конференция перед матчем с $opponentName',
      preMatch: true,
      questions: const [],
    ).copyWithQuestions([
      PressQuestion(
        text: 'Впереди матч с $opponentName. Чего вы ждёте от команды?',
        answers: const [
          PressAnswer(
            text: 'Настраиваемся только на победу.',
            reaction: 'Игроки услышали уверенность тренера. Настрой боевой.',
            teamMoraleDelta: 2.5,
          ),
          PressAnswer(
            text: 'Соперник силён, но мы готовы побороться.',
            reaction: 'Команда оценила уважение к сопернику.',
            teamMoraleDelta: 1.0,
          ),
          PressAnswer(
            text: 'Главное — показать хорошую игру.',
            reaction: 'Спокойный настрой перед матчем.',
          ),
        ],
      ),
      PressQuestion(
        text: 'Болельщики ждут атакующего футбола. Что скажете о плане на игру?',
        answers: const [
          PressAnswer(
            text: 'Будем играть в свой футбол и идти вперёд.',
            reaction: 'Атакующий настрой добавил команде уверенности.',
            teamMoraleDelta: 1.5,
          ),
          PressAnswer(
            text: 'Тактика — дело тренерского штаба.',
            reaction: 'Игроки сосредоточены на игре.',
          ),
          PressAnswer(
            text: 'Сначала надёжная оборона.',
            reaction: 'Осторожность немного охладила пыл команды.',
            teamMoraleDelta: -1.0,
          ),
        ],
      ),
    ]);
  }

  static PressConference afterMatch(GameData data, CareerState state, MatchReport report) {
    final clubId = state.clubId;
    final isHome = report.homeClubId == clubId;
    final userGoals = isHome ? report.homeScore : report.awayScore;
    final opponentGoals = isHome ? report.awayScore : report.homeScore;
    final opponentName = isHome ? report.awayClubName : report.homeClubName;
    final userClubName = isHome ? report.homeClubName : report.awayClubName;
    final userLineup = isHome ? report.homeLineup : report.awayLineup;

    String? bestId;
    var bestRating = -1.0;
    for (final id in userLineup) {
      final rating = report.ratings[id] ?? 0;
      if (rating > bestRating) {
        bestRating = rating;
        bestId = id;
      }
    }
    final bestName = bestId == null ? 'лучший игрок' : (data.playerById(bestId)?.shortName ?? 'лучший игрок');

    final List<PressAnswer> resultAnswers;
    final String resultQuestion;
    if (userGoals > opponentGoals) {
      resultQuestion = '$userClubName побеждает $opponentName со счётом $userGoals:$opponentGoals. Что скажете об игре?';
      resultAnswers = const [
        PressAnswer(
          text: 'Горжусь ребятами — отличная работа.',
          reaction: 'Игроки воодушевлены похвалой тренера.',
          teamMoraleDelta: 3.0,
        ),
        PressAnswer(
          text: 'Результат важен, но есть над чем работать.',
          reaction: 'Команда восприняла слова тренера спокойно.',
          teamMoraleDelta: 1.0,
        ),
        PressAnswer(
          text: 'Нам просто повезло.',
          reaction: 'Игроки расстроены словами о везении.',
          teamMoraleDelta: -2.5,
        ),
      ];
    } else if (userGoals == opponentGoals) {
      resultQuestion = 'Ничья $userGoals:$opponentGoals с $opponentName. Справедливый итог?';
      resultAnswers = const [
        PressAnswer(
          text: 'Мы потеряли два очка.',
          reaction: 'Команда согласна: ничья — не лучший результат.',
          teamMoraleDelta: -1.5,
        ),
        PressAnswer(
          text: 'Игра была равной.',
          reaction: 'Игроки спокойно приняли ничью.',
        ),
        PressAnswer(
          text: 'Соперник давил, но мы выстояли.',
          reaction: 'Команда гордится проявленным характером.',
          teamMoraleDelta: 2.0,
        ),
      ];
    } else {
      resultQuestion = 'Поражение от $opponentName со счётом $userGoals:$opponentGoals. Что пошло не так?';
      resultAnswers = const [
        PressAnswer(
          text: 'Я беру ответственность на себя.',
          reaction: 'Игроки оценили смелость тренера.',
          teamMoraleDelta: 1.5,
        ),
        PressAnswer(
          text: 'Игроки не выполнили установку.',
          reaction: 'В раздевалке напряжённая атмосфера.',
          teamMoraleDelta: -4.0,
        ),
        PressAnswer(
          text: 'Нам не хватило везения.',
          reaction: 'Игроки считают, что им просто не повезло.',
        ),
      ];
    }

    return PressConference(
      title: 'Послематчевая пресс-конференция',
      preMatch: false,
      questions: [
        PressQuestion(text: resultQuestion, answers: resultAnswers),
        PressQuestion(
          text: 'Как оцените игру $bestName?',
          targetPlayerId: bestId,
          answers: [
            PressAnswer(
              text: 'Он был лучшим на поле.',
              reaction: '$bestName польщён похвалой тренера.',
              targetMoraleDelta: 4.0,
            ),
            PressAnswer(
              text: 'Ему ещё есть куда расти.',
              reaction: '$bestName воспринял критику болезненно.',
              targetMoraleDelta: -2.0,
            ),
            PressAnswer(
              text: 'Команда важнее одного игрока.',
              reaction: '$bestName спокойно отреагировал на слова тренера.',
            ),
          ],
        ),
      ],
    );
  }

  PressConference copyWithQuestions(List<PressQuestion> value) {
    return PressConference(title: title, preMatch: preMatch, questions: value);
  }

  /// Применяет ответ и возвращает реакцию для показа в диалоге.
  static String apply(CareerState state, PressQuestion question, PressAnswer answer) {
    if (answer.teamMoraleDelta != 0) {
      for (final entry in state.players.entries) {
        final ps = entry.value;
        if (ps.clubId != state.clubId) continue;
        ps.addMorale(answer.teamMoraleDelta * 0.5);
      }
    }
    final targetId = question.targetPlayerId;
    if (targetId != null && answer.targetMoraleDelta != 0) {
      final target = state.playerState(targetId);
      if (target != null && target.clubId == state.clubId) {
        target.addMorale(answer.targetMoraleDelta);
      }
    }
    return answer.reaction;
  }
}
