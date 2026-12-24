/// Модели личной прессы карьеры игрока. Не связаны с тренерской прессой
/// (совет директоров, обещания, тактика команды).
class PlayerPressAnswerOption {
  const PlayerPressAnswerOption({
    required this.id,
    required this.tone,
    required this.text,
    required this.reaction,
    this.headline = '',
    this.coachTrustDelta = 0,
    this.fanAffinityDelta = 0,
    this.mediaReputationDelta = 0,
    this.moraleDelta = 0.0,
  });

  /// Стабильный ключ варианта ответа (не зависит от локализации).
  final String id;

  /// Тон: team, confident, humble, individual, evasive.
  final String tone;
  final String text;
  final String reaction;
  final String headline;
  final int coachTrustDelta;
  final int fanAffinityDelta;
  final int mediaReputationDelta;
  final double moraleDelta;
}

class PlayerPressQuestion {
  const PlayerPressQuestion({
    required this.id,
    required this.topic,
    required this.outletId,
    required this.prompt,
    required this.answers,
    this.followUpPrompt,
    this.followUpAnswers = const [],
  });

  /// Стабильный ключ вопроса.
  final String id;
  final String topic;
  final String outletId;
  final String prompt;
  final List<PlayerPressAnswerOption> answers;
  final String? followUpPrompt;
  final List<PlayerPressAnswerOption> followUpAnswers;

  PlayerPressQuestion? followUpFor(PlayerPressAnswerOption answer) {
    final prompt = followUpPrompt;
    if (prompt == null || prompt.isEmpty || followUpAnswers.isEmpty) return null;
    if (answer.tone != 'individual' && answer.tone != 'evasive' && answer.tone != 'confident') {
      return null;
    }
    return PlayerPressQuestion(
      id: '$id:followup',
      topic: topic,
      outletId: outletId,
      prompt: prompt,
      answers: followUpAnswers,
    );
  }
}

class PlayerPressConference {
  const PlayerPressConference({
    required this.fixtureId,
    required this.date,
    required this.opponentClubId,
    required this.questions,
    this.context = const {},
  });

  final String fixtureId;
  final String date;
  final String opponentClubId;
  final List<PlayerPressQuestion> questions;
  final Map<String, String> context;
}

class PlayerPressOutcome {
  const PlayerPressOutcome({
    required this.reaction,
    required this.probableHeadline,
    this.coachTrustDelta = 0,
    this.fanAffinityDelta = 0,
    this.mediaReputationDelta = 0,
    this.moraleDelta = 0.0,
  });

  final String reaction;
  final String probableHeadline;
  final int coachTrustDelta;
  final int fanAffinityDelta;
  final int mediaReputationDelta;
  final double moraleDelta;
}

class PlayerPressResponseRecord {
  const PlayerPressResponseRecord({
    required this.questionId,
    required this.topic,
    required this.answerId,
    required this.tone,
    required this.text,
  });

  final String questionId;
  final String topic;
  final String answerId;
  final String tone;
  final String text;

  factory PlayerPressResponseRecord.fromJson(Map<String, dynamic> json) =>
      PlayerPressResponseRecord(
        questionId: json['questionId'] as String? ?? '',
        topic: json['topic'] as String? ?? '',
        answerId: json['answerId'] as String? ?? '',
        tone: json['tone'] as String? ?? 'neutral',
        text: json['text'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'questionId': questionId,
        'topic': topic,
        'answerId': answerId,
        'tone': tone,
        'text': text,
      };
}

class PlayerPressRecord {
  const PlayerPressRecord({
    required this.id,
    required this.fixtureId,
    required this.date,
    this.skipped = false,
    this.responses = const [],
    this.headline = '',
  });

  final String id;
  final String fixtureId;
  final String date;
  final bool skipped;
  final List<PlayerPressResponseRecord> responses;
  final String headline;

  factory PlayerPressRecord.fromJson(Map<String, dynamic> json) => PlayerPressRecord(
        id: json['id'] as String? ?? '',
        fixtureId: json['fixtureId'] as String? ?? '',
        date: json['date'] as String? ?? '',
        skipped: json['skipped'] == true,
        responses: [
          for (final raw in (json['responses'] as List?) ?? const [])
            if (raw is Map)
              PlayerPressResponseRecord.fromJson(raw.cast<String, dynamic>()),
        ],
        headline: json['headline'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'fixtureId': fixtureId,
        'date': date,
        'skipped': skipped,
        'responses': responses.map((r) => r.toJson()).toList(growable: false),
        'headline': headline,
      };
}

/// Память прессы: повторы тем и последние ответы.
class PlayerPressMemory {
  PlayerPressMemory({
    Map<String, int>? topicCounts,
    Map<String, String>? lastAnswers,
    Map<String, int>? outletRelations,
  })  : topicCounts = topicCounts ?? <String, int>{},
        lastAnswers = lastAnswers ?? <String, String>{},
        outletRelations = outletRelations ?? <String, int>{};

  /// topic → сколько раз тема уже задавалась.
  final Map<String, int> topicCounts;

  /// topic → id последнего ответа.
  final Map<String, String> lastAnswers;

  /// outletId → отношение издания (-100..100).
  final Map<String, int> outletRelations;

  int repetitionsFor(String topic) => topicCounts[topic] ?? 0;

  void rememberResponse({
    required String topic,
    required String answerId,
    required String outletId,
    required int outletDelta,
    bool countRepeat = true,
  }) {
    if (countRepeat) topicCounts[topic] = repetitionsFor(topic) + 1;
    lastAnswers[topic] = answerId;
    if (outletId.isNotEmpty) {
      final current = outletRelations[outletId] ?? 0;
      outletRelations[outletId] = (current + outletDelta).clamp(-100, 100);
    }
  }

  factory PlayerPressMemory.fromJson(Map<String, dynamic> json) => PlayerPressMemory(
        topicCounts: {
          for (final entry in ((json['topicCounts'] as Map?) ?? const {}).entries)
            if (entry.value is num) entry.key.toString(): (entry.value as num).toInt(),
        },
        lastAnswers: {
          for (final entry in ((json['lastAnswers'] as Map?) ?? const {}).entries)
            if (entry.value is String) entry.key.toString(): entry.value as String,
        },
        outletRelations: {
          for (final entry in ((json['outletRelations'] as Map?) ?? const {}).entries)
            if (entry.value is num) entry.key.toString(): (entry.value as num).toInt(),
        },
      );

  Map<String, dynamic> toJson() => {
        'topicCounts': topicCounts,
        'lastAnswers': lastAnswers,
        'outletRelations': outletRelations,
      };
}
