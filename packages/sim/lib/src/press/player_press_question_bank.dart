import 'player_press_models.dart';

/// Банк вопросов личной прессы персонажа. Ключи вопросов и ответов стабильны,
/// тексты строятся по фактическому матчу и состоянию карьеры.
class PlayerPressQuestionBank {
  const PlayerPressQuestionBank._();

  static const Map<String, String> topicPrompts = {
    'debut': 'Вы дебютировали за {club} в матче с {opponent}. Какие эмоции?',
    'goal': 'Вы забили гол в ворота {opponent} ({score}). Как оцените свой матч?',
    'brace': 'Дубль в ворота {opponent} ({score}). Это лучший матч в вашей карьере?',
    'assist': 'Вы отдали результативную передачу в матче с {opponent}. Насколько важна командная игра?',
    'praise': 'Оценка {rating} за матч с {opponent}. Готовы к роли лидера?',
    'criticism': 'Оценка {rating} за матч с {opponent}. Что скажете критикам?',
    'result': 'Матч с {opponent} завершился со счётом {score}. Что произошло?',
    'substitute': 'Вы вышли на замену в матче с {opponent}. Довольны своей ролью?',
    'contract': 'В прессе пишут о вашем контракте и интересе клубов. Что скажете?',
    'streak': 'Вы забиваете несколько матчей подряд. В чём причина?',
    'performance': 'Как оцените свою игру в матче с {opponent} ({score})?',
  };

  static const Map<String, String> _outletsByTopic = {
    'debut': 'football_herald',
    'goal': 'match_center',
    'brace': 'tribuna',
    'assist': 'match_center',
    'praise': 'football_herald',
    'criticism': 'sport_arbiter',
    'result': 'world_football',
    'substitute': 'tribuna',
    'contract': 'transfer_radar',
    'streak': 'tribuna',
    'performance': 'match_center',
  };

  static PlayerPressQuestion build({
    required String topic,
    required String clubName,
    required String playerName,
    required String opponentName,
    required String score,
    required String rating,
  }) {
    final template = topicPrompts[topic] ?? topicPrompts['performance']!;
    final prompt = template
        .replaceAll('{club}', clubName)
        .replaceAll('{player}', playerName)
        .replaceAll('{opponent}', opponentName)
        .replaceAll('{score}', score)
        .replaceAll('{rating}', rating);
    final outletId = _outletsByTopic[topic] ?? 'club';
    final answers = <PlayerPressAnswerOption>[
      const PlayerPressAnswerOption(
        id: 'team',
        tone: 'team',
        text: 'Это заслуга всей команды. Я просто делаю свою работу.',
        reaction: 'Тренеру понравился командный тон ответа.',
        headline: '«Это заслуга команды»',
        coachTrustDelta: 3,
        fanAffinityDelta: 1,
        mediaReputationDelta: 1,
        moraleDelta: 1.0,
      ),
      const PlayerPressAnswerOption(
        id: 'confident',
        tone: 'confident',
        text: 'Я готов брать на себя ответственность и играть ещё лучше.',
        reaction: 'Пресса отметила уверенность игрока.',
        headline: '«Готов вести команду за собой»',
        coachTrustDelta: 1,
        fanAffinityDelta: 2,
        mediaReputationDelta: 3,
        moraleDelta: 1.0,
      ),
      const PlayerPressAnswerOption(
        id: 'humble',
        tone: 'humble',
        text: 'Мне ещё многому предстоит научиться, продолжаю работать.',
        reaction: 'Болельщикам понравилась скромность ответа.',
        headline: '«Буду работать дальше»',
        coachTrustDelta: 2,
        fanAffinityDelta: 2,
        mediaReputationDelta: 1,
        moraleDelta: 0.5,
      ),
      PlayerPressAnswerOption(
        id: 'individual',
        tone: 'individual',
        text: 'Главное — моя статистика. Партнёры должны чаще искать меня.',
        reaction: 'Резкий ответ может задеть партнёров и тренера.',
        headline: '«Партнёры должны чаще искать меня»',
        coachTrustDelta: -3,
        fanAffinityDelta: -1,
        mediaReputationDelta: 4,
        moraleDelta: 1.0,
      ),
      const PlayerPressAnswerOption(
        id: 'evasive',
        tone: 'evasive',
        text: 'Не хочу обсуждать это сейчас. Давайте следующий вопрос.',
        reaction: 'Журналисты остались недовольны уклончивым ответом.',
        headline: '«Не хочу обсуждать это»',
        coachTrustDelta: -1,
        fanAffinityDelta: -1,
        mediaReputationDelta: -2,
        moraleDelta: -0.5,
      ),
    ];
    return PlayerPressQuestion(
      id: 'player_${topic}_q1',
      topic: topic,
      outletId: outletId,
      prompt: prompt,
      answers: answers,
      followUpPrompt: 'Вы сказали: «{quote}». Не слишком ли это громкие слова?',
      followUpAnswers: const [
        PlayerPressAnswerOption(
          id: 'clarify',
          tone: 'humble',
          text: 'Я имел в виду только стремление прогрессировать вместе с командой.',
          reaction: 'Ответ сгладил ситуацию.',
          headline: '«Стремлюсь прогрессировать вместе с командой»',
          coachTrustDelta: 2,
          fanAffinityDelta: 1,
          mediaReputationDelta: 0,
          moraleDelta: 0.5,
        ),
        PlayerPressAnswerOption(
          id: 'stand',
          tone: 'confident',
          text: 'Да, я готов говорить это открыто и доказывать на поле.',
          reaction: 'Смелый ответ привлёк внимание медиа.',
          headline: '«Готов доказывать это на поле»',
          coachTrustDelta: -1,
          fanAffinityDelta: -1,
          mediaReputationDelta: 2,
          moraleDelta: 0.5,
        ),
      ],
    );
  }
}
