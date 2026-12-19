/// Тональность и медийное впечатление ответов тренера на пресс-конференции.
class PressTones {
  const PressTones._();

  static const String confident = 'confident';
  static const String humble = 'humble';
  static const String aggressive = 'aggressive';
  static const String cautious = 'cautious';
  static const String praisePlayer = 'praise_player';
  static const String blamePlayers = 'blame_players';
  static const String blameRefs = 'blame_refs';
  static const String conflict = 'conflict';
  static const String evasive = 'evasive';
  static const String accountable = 'accountable';
  static const String neutral = 'neutral';

  static const Map<String, String> labels = {
    confident: 'уверенно',
    humble: 'скромно',
    aggressive: 'агрессивно',
    cautious: 'осторожно',
    praisePlayer: 'хвалю игрока',
    blamePlayers: 'виню игроков',
    blameRefs: 'виню судейство',
    conflict: 'иду на конфликт',
    evasive: 'уклончиво',
    accountable: 'беру ответственность',
    neutral: 'спокойно',
  };

  static const Map<String, String> mediaImpressions = {
    confident: 'уверенная риторика',
    humble: 'скромная оценка',
    aggressive: 'резкая атака',
    cautious: 'осторожная позиция',
    praisePlayer: 'похвала игроку',
    blamePlayers: 'перекладывание вины на игроков',
    blameRefs: 'критика судейства',
    conflict: 'конфликт с прессой',
    evasive: 'уход от ответа',
    accountable: 'готовность отвечать за результат',
    neutral: 'взвешенная позиция',
  };

  static String label(String tone) => labels[tone] ?? labels[neutral]!;
  static String impression(String tone) => mediaImpressions[tone] ?? mediaImpressions[neutral]!;

  /// Резкие или уклончивые ответы провоцируют уточняющий вопрос.
  static bool triggersFollowUp(String tone) =>
      tone == aggressive ||
      tone == conflict ||
      tone == evasive ||
      tone == blamePlayers ||
      tone == blameRefs;
}

/// Человекочитаемые формулировки обещаний тренера (используются в вопросах
/// и статьях следующих этапов).
class PressPromises {
  const PressPromises._();

  static const String attackingFootball = 'attacking_football';
  static const String topFinish = 'top_finish';
  static const String trophy = 'trophy';
  static const String rotationTrust = 'rotation_trust';
  static const String youthChance = 'youth_chance';
  static const String cleanSheets = 'clean_sheets';
  static const String neverGiveUp = 'never_give_up';

  static const Map<String, String> labels = {
    attackingFootball: 'атакующий футбол',
    topFinish: 'высокое место в таблице',
    trophy: 'борьба за трофей',
    rotationTrust: 'доверие к ротации состава',
    youthChance: 'шанс для молодых игроков',
    cleanSheets: 'надёжная игра в обороне',
    neverGiveUp: 'характер до финального свистка',
  };

  static String label(String? key) => key == null ? '' : (labels[key] ?? key);
}

class PressAnswer {
  const PressAnswer({
    this.id = '',
    required this.text,
    required this.reaction,
    this.teamMoraleDelta = 0.0,
    this.targetMoraleDelta = 0.0,
    this.tone = PressTones.neutral,
    this.mediaImpression = '',
    List<String>? tags,
    this.promise,
    this.followUpTrigger = false,
  }) : tags = tags ?? const [];

  final String id;
  final String text;
  final String reaction;
  final double teamMoraleDelta;
  final double targetMoraleDelta;

  /// Тон ответа: см. [PressTones].
  final String tone;

  /// Короткое медиа-впечатление от ответа.
  final String mediaImpression;

  /// Дополнительные теги тона/смысла для новостного движка.
  final List<String> tags;

  /// Ключ обещания (см. [PressPromises]), если ответ его содержит.
  final String? promise;

  /// Явный триггер уточняющего вопроса (помимо тональных правил).
  final bool followUpTrigger;

  bool get provokesFollowUp => followUpTrigger || PressTones.triggersFollowUp(tone);

  String get toneLabel => PressTones.label(tone);

  String get effectiveImpression =>
      mediaImpression.isNotEmpty ? mediaImpression : PressTones.impression(tone);
}

class PressQuestion {
  const PressQuestion({
    this.id = '',
    required this.text,
    required this.answers,
    this.topic = '',
    this.topicLabel = '',
    this.journalistName = '',
    this.outletId = '',
    this.intensity = 1,
    this.targetPlayerId,
    this.followUp,
  });

  final String id;
  final String topic;
  final String topicLabel;
  final String text;
  final String journalistName;
  final String outletId;

  /// Накал вопроса: 1 — спокойный, 2 — острый, 3 — провокационный.
  final int intensity;
  final List<PressAnswer> answers;
  final String? targetPlayerId;

  /// Возможный уточняющий вопрос после резкого или уклончивого ответа.
  final PressQuestion? followUp;

  PressQuestion copyWith({
    List<PressAnswer>? answers,
    PressQuestion? followUp,
  }) =>
      PressQuestion(
        id: id,
        text: text,
        answers: answers ?? this.answers,
        topic: topic,
        topicLabel: topicLabel,
        journalistName: journalistName,
        outletId: outletId,
        intensity: intensity,
        targetPlayerId: targetPlayerId,
        followUp: followUp ?? this.followUp,
      );
}

/// Одна зафиксированная реплика тренера (включая уточняющий вопрос).
class PressResponseRecord {
  const PressResponseRecord({
    required this.questionId,
    required this.topic,
    required this.topicLabel,
    required this.questionText,
    required this.journalistName,
    required this.outletId,
    required this.answerId,
    required this.answerText,
    required this.tone,
    required this.reaction,
    this.promise,
    this.followUp = false,
  });

  final String questionId;
  final String topic;
  final String topicLabel;
  final String questionText;
  final String journalistName;
  final String outletId;
  final String answerId;
  final String answerText;
  final String tone;
  final String reaction;
  final String? promise;
  final bool followUp;

  factory PressResponseRecord.fromAnswer(
    PressQuestion question,
    PressAnswer answer, {
    bool followUp = false,
  }) =>
      PressResponseRecord(
        questionId: question.id,
        topic: question.topic,
        topicLabel: question.topicLabel,
        questionText: question.text,
        journalistName: question.journalistName,
        outletId: question.outletId,
        answerId: answer.id,
        answerText: answer.text,
        tone: answer.tone,
        reaction: answer.reaction,
        promise: answer.promise,
        followUp: followUp,
      );

  factory PressResponseRecord.fromJson(Map<String, dynamic> json) => PressResponseRecord(
        questionId: json['questionId'] as String? ?? '',
        topic: json['topic'] as String? ?? '',
        topicLabel: json['topicLabel'] as String? ?? '',
        questionText: json['questionText'] as String? ?? '',
        journalistName: json['journalistName'] as String? ?? '',
        outletId: json['outletId'] as String? ?? '',
        answerId: json['answerId'] as String? ?? '',
        answerText: json['answerText'] as String? ?? '',
        tone: json['tone'] as String? ?? PressTones.neutral,
        reaction: json['reaction'] as String? ?? '',
        promise: json['promise'] as String?,
        followUp: json['followUp'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'questionId': questionId,
        'topic': topic,
        'topicLabel': topicLabel,
        'questionText': questionText,
        'journalistName': journalistName,
        'outletId': outletId,
        'answerId': answerId,
        'answerText': answerText,
        'tone': tone,
        'reaction': reaction,
        if (promise != null) 'promise': promise,
        if (followUp) 'followUp': true,
      };
}

/// Сохранённая запись пресс-конференции: кто спрашивал, что ответил тренер
/// и какое впечатление это произвело.
class PressConferenceRecord {
  PressConferenceRecord({
    required this.id,
    required this.date,
    required this.fixtureId,
    required this.preMatch,
    required this.title,
    required this.responses,
    this.skipped = false,
    this.coveredDate,
  });

  final String id;
  final String date;
  final String fixtureId;
  final bool preMatch;
  final String title;
  final List<PressResponseRecord> responses;

  /// Тренер пропустил конференцию (полностью или досрочно).
  final bool skipped;

  /// Дата выпуска материалов прессы по этой конференции (null — ещё не освещена).
  String? coveredDate;

  bool get covered => coveredDate != null;

  bool get hasAnswers => responses.isNotEmpty;

  factory PressConferenceRecord.fromJson(Map<String, dynamic> json) => PressConferenceRecord(
        id: json['id'] as String? ?? 'press:0',
        date: json['date'] as String? ?? '',
        fixtureId: json['fixtureId'] as String? ?? '',
        preMatch: json['preMatch'] as bool? ?? false,
        title: json['title'] as String? ?? '',
        responses: [
          for (final raw in (json['responses'] as List?) ?? const [])
            if (raw is Map) PressResponseRecord.fromJson(raw.cast<String, dynamic>()),
        ],
        skipped: json['skipped'] as bool? ?? false,
        coveredDate: json['coveredDate'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'fixtureId': fixtureId,
        'preMatch': preMatch,
        'title': title,
        'responses': responses.map((item) => item.toJson()).toList(growable: false),
        'skipped': skipped,
        if (coveredDate != null) 'coveredDate': coveredDate,
      };
}

/// Последний ответ тренера, сохранённый для будущих вопросов и статей.
class PressAnswerMemory {
  const PressAnswerMemory({
    required this.date,
    required this.topic,
    required this.questionId,
    required this.answerText,
    required this.tone,
    this.promise,
  });

  final String date;
  final String topic;
  final String questionId;
  final String answerText;
  final String tone;
  final String? promise;

  factory PressAnswerMemory.fromJson(Map<String, dynamic> json) => PressAnswerMemory(
        date: json['date'] as String? ?? '',
        topic: json['topic'] as String? ?? '',
        questionId: json['questionId'] as String? ?? '',
        answerText: json['answerText'] as String? ?? '',
        tone: json['tone'] as String? ?? PressTones.neutral,
        promise: json['promise'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'date': date,
        'topic': topic,
        'questionId': questionId,
        'answerText': answerText,
        'tone': tone,
        if (promise != null) 'promise': promise,
      };
}

class PressPromise {
  PressPromise({
    required this.date,
    required this.key,
    required this.answerText,
    this.deadline = '',
    this.status = active,
  });

  static const String active = 'active';
  static const String fulfilled = 'fulfilled';
  static const String broken = 'broken';

  final String date;
  final String key;
  final String answerText;

  /// ISO-дата, к которой обещание должно быть выполнено (пустая — без срока).
  final String deadline;

  /// `active` | `fulfilled` | `broken`.
  String status;

  String get label => PressPromises.label(key);

  bool get isActive => status == active;

  bool isExpired(DateTime date) {
    if (!isActive || deadline.isEmpty) return false;
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d'.compareTo(deadline) >= 0;
  }

  factory PressPromise.fromJson(Map<String, dynamic> json) => PressPromise(
        date: json['date'] as String? ?? '',
        key: json['key'] as String? ?? '',
        answerText: json['answerText'] as String? ?? '',
        deadline: json['deadline'] as String? ?? '',
        status: json['status'] as String? ?? active,
      );

  Map<String, dynamic> toJson() => {
        'date': date,
        'key': key,
        'answerText': answerText,
        if (deadline.isNotEmpty) 'deadline': deadline,
        'status': status,
      };
}

/// Память прессы: недавние вопросы и темы, последние ответы и обещания.
class PressMemory {
  PressMemory({
    List<String>? recentQuestionIds,
    Map<String, String>? topicLastAsked,
    List<PressAnswerMemory>? recentAnswers,
    List<PressPromise>? promises,
  })  : recentQuestionIds = recentQuestionIds ?? <String>[],
        topicLastAsked = topicLastAsked ?? <String, String>{},
        recentAnswers = recentAnswers ?? <PressAnswerMemory>[],
        promises = promises ?? <PressPromise>[];

  static const int maxQuestionHistory = 36;
  static const int maxRecentAnswers = 30;
  static const int maxPromises = 10;

  /// ID заданных вопросов (новые в начале) — защита от повторов.
  final List<String> recentQuestionIds;

  /// Тема → ISO-дата последнего вопроса по ней.
  final Map<String, String> topicLastAsked;
  final List<PressAnswerMemory> recentAnswers;
  final List<PressPromise> promises;

  bool hasRecentQuestion(String id) => recentQuestionIds.contains(id);

  void rememberQuestion(String id) {
    if (id.isEmpty) return;
    recentQuestionIds.remove(id);
    recentQuestionIds.insert(0, id);
    if (recentQuestionIds.length > maxQuestionHistory) {
      recentQuestionIds.removeRange(maxQuestionHistory, recentQuestionIds.length);
    }
  }

  void rememberTopic(String topic, DateTime date) {
    if (topic.isEmpty) return;
    topicLastAsked[topic] = _iso(date);
  }

  bool isTopicOnCooldown(String topic, DateTime date, {int days = 7}) {
    final last = topicLastAsked[topic];
    if (last == null) return false;
    final parsed = DateTime.tryParse(last);
    if (parsed == null) return false;
    final current = DateTime(date.year, date.month, date.day);
    final lastDay = DateTime(parsed.year, parsed.month, parsed.day);
    return current.difference(lastDay).inDays < days;
  }

  void rememberAnswer(PressAnswerMemory answer) {
    recentAnswers.insert(0, answer);
    if (recentAnswers.length > maxRecentAnswers) {
      recentAnswers.removeRange(maxRecentAnswers, recentAnswers.length);
    }
  }

  void rememberPromise(PressPromise promise) {
    if (promise.key.isEmpty) return;
    promises.removeWhere((item) => item.key == promise.key);
    promises.insert(0, promise);
    if (promises.length > maxPromises) {
      promises.removeRange(maxPromises, promises.length);
    }
  }

  PressPromise? get latestPromise => promises.isEmpty ? null : promises.first;

  PressAnswerMemory? get latestAnswer => recentAnswers.isEmpty ? null : recentAnswers.first;

  factory PressMemory.fromJson(Map<String, dynamic> json) {
    final recentQuestions = <String>[];
    for (final raw in (json['recentQuestionIds'] as List?) ?? const []) {
      final value = raw.toString();
      if (value.isNotEmpty && !recentQuestions.contains(value)) recentQuestions.add(value);
      if (recentQuestions.length >= maxQuestionHistory) break;
    }
    final topicLastAsked = <String, String>{};
    final rawTopics = json['topicLastAsked'];
    if (rawTopics is Map) {
      rawTopics.forEach((key, value) {
        if (key is String && value is String && key.isNotEmpty && value.isNotEmpty) {
          topicLastAsked[key] = value;
        }
      });
    }
    return PressMemory(
      recentQuestionIds: recentQuestions,
      topicLastAsked: topicLastAsked,
      recentAnswers: [
        for (final raw in (json['recentAnswers'] as List?) ?? const [])
          if (raw is Map) PressAnswerMemory.fromJson(raw.cast<String, dynamic>()),
      ].take(maxRecentAnswers).toList(),
      promises: [
        for (final raw in (json['promises'] as List?) ?? const [])
          if (raw is Map) PressPromise.fromJson(raw.cast<String, dynamic>()),
      ].take(maxPromises).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'recentQuestionIds': recentQuestionIds,
        'topicLastAsked': topicLastAsked,
        'recentAnswers': recentAnswers.map((item) => item.toJson()).toList(growable: false),
        'promises': promises.map((item) => item.toJson()).toList(growable: false),
      };

  static String _iso(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
