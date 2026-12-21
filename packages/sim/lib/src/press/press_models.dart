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

  /// Влияние тона ответа на давление СМИ (в пунктах 0–100).
  static int pressureDelta(String tone) {
    switch (tone) {
      case PressTones.aggressive:
      case PressTones.conflict:
      case PressTones.blamePlayers:
      case PressTones.blameRefs:
        return 2;
      case PressTones.evasive:
        return 1;
      case PressTones.humble:
      case PressTones.cautious:
      case PressTones.accountable:
        return -1;
      default:
        return 0;
    }
  }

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
    this.mediaPressureDelta = 0,
    this.cancelsPromise = false,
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

  /// Дополнительное изменение давления СМИ сверх тонального.
  final int mediaPressureDelta;

  /// Ответ означает снятие ранее данного обещания.
  final bool cancelsPromise;

  bool get provokesFollowUp => followUpTrigger || PressTones.triggersFollowUp(tone);

  String get toneLabel => PressTones.label(tone);

  String get effectiveImpression =>
      mediaImpression.isNotEmpty ? mediaImpression : PressTones.impression(tone);

  /// Компактное предупреждение о риске, показывается до выбора ответа.
  String get riskHint {
    final parts = <String>[];
    if (promise != null) {
      parts.add('Обещание: ${PressPromises.label(promise)}');
    }
    if (cancelsPromise) parts.add('Снятие обещания');
    if (teamMoraleDelta < 0) parts.add('Риск: мораль команды снизится');
    if (targetMoraleDelta < 0) parts.add('Риск: настроение игрока может упасть');
    final pressure = PressTones.pressureDelta(tone) + mediaPressureDelta;
    if (pressure > 0) {
      parts.add('Давление СМИ вырастет');
    } else if (pressure < 0) {
      parts.add('Давление СМИ снизится');
    }
    if (provokesFollowUp) parts.add('Возможен уточняющий вопрос');
    return parts.join(' · ');
  }
}

/// Итог ответа на вопрос прессы: реакция, фактические изменения и обещание.
class PressOutcome {
  const PressOutcome({
    required this.reaction,
    this.teamMoraleDelta = 0,
    this.targetMoraleDelta = 0,
    this.targetPlayerId,
    this.targetPlayerName = '',
    this.mediaPressureDelta = 0,
    this.promiseKey,
    this.cancelsPromise = false,
    this.tone = PressTones.neutral,
    this.impression = '',
    this.affectedTeamPlayers = 0,
  });

  final String reaction;

  /// Среднее фактическое изменение морали доступных игроков команды.
  final double teamMoraleDelta;

  /// Фактическое изменение морали адресного игрока.
  final double targetMoraleDelta;
  final String? targetPlayerId;
  final String targetPlayerName;

  /// Фактическое изменение давления СМИ (с учётом ограничения 0–100).
  final int mediaPressureDelta;

  /// Созданное или подтверждённое обещание.
  final String? promiseKey;
  final bool cancelsPromise;
  final String tone;
  final String impression;
  final int affectedTeamPlayers;

  List<String> get effectLines {
    final lines = <String>[];
    if (teamMoraleDelta.abs() >= 0.05) {
      lines.add('Команда: мораль ${_signedDouble(teamMoraleDelta)}');
    }
    if (targetPlayerId != null && targetMoraleDelta.abs() >= 0.05) {
      final name = targetPlayerName.isEmpty ? 'Игрок' : targetPlayerName;
      lines.add('$name: мораль ${_signedDouble(targetMoraleDelta)}');
    }
    if (mediaPressureDelta != 0) {
      final value = mediaPressureDelta > 0 ? '+$mediaPressureDelta' : '$mediaPressureDelta';
      lines.add('Давление СМИ: $value');
    }
    if (cancelsPromise) {
      lines.add('Обещание снято');
    } else if (promiseKey != null && promiseKey!.isNotEmpty) {
      lines.add('Обещание: ${PressPromises.label(promiseKey)}');
    }
    return lines;
  }

  String get effectSummary =>
      effectLines.isEmpty ? 'Без немедленных последствий' : effectLines.join(' · ');

  String? get promiseStatus =>
      cancelsPromise ? 'cancelled' : (promiseKey == null || promiseKey!.isEmpty ? null : 'created');

  static String _signedDouble(double value) {
    final rounded = double.parse(value.toStringAsFixed(1));
    if (rounded == 0) return '0';
    final text = rounded.abs().toStringAsFixed(1);
    final trimmed = text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
    return rounded > 0 ? '+$trimmed' : '−$trimmed';
  }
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
    this.outletProfile = '',
    this.reason = '',
    this.followUps = const {},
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

  /// Характер издания и его профиль (например, «аналитическое издание»).
  final String outletProfile;

  /// Короткая фактическая причина вопроса («3 поражения подряд», «дерби»).
  final String reason;

  /// Уточняющие вопросы, зависящие от конкретного ответа ([PressAnswer.id]).
  final Map<String, PressQuestion> followUps;

  /// Уточняющий вопрос под конкретный ответ (с откатом к общему followUp).
  PressQuestion? followUpFor(PressAnswer answer) => followUps[answer.id] ?? followUp;

  PressQuestion copyWith({
    List<PressAnswer>? answers,
    PressQuestion? followUp,
    Map<String, PressQuestion>? followUps,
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
        outletProfile: outletProfile,
        reason: reason,
        followUps: followUps ?? this.followUps,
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
    this.cancelsPromise = false,
    this.targetPlayerId,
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
  final bool cancelsPromise;

  /// Игрок, к которому относился вопрос (для ссылок в материалах прессы).
  final String? targetPlayerId;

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
        cancelsPromise: answer.cancelsPromise,
        targetPlayerId: question.targetPlayerId,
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
        cancelsPromise: json['cancelsPromise'] as bool? ?? false,
        targetPlayerId: json['targetPlayerId'] as String?,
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
        if (cancelsPromise) 'cancelsPromise': true,
        if (targetPlayerId != null && targetPlayerId!.isNotEmpty) 'targetPlayerId': targetPlayerId,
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
    this.conferenceId = '',
    this.questionId = '',
    this.answerId = '',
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

  /// Ссылка на исходную конференцию и ответ, где было дано обещание.
  final String conferenceId;
  final String questionId;
  final String answerId;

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
        conferenceId: json['conferenceId'] as String? ?? '',
        questionId: json['questionId'] as String? ?? '',
        answerId: json['answerId'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'date': date,
        'key': key,
        'answerText': answerText,
        if (deadline.isNotEmpty) 'deadline': deadline,
        'status': status,
        if (conferenceId.isNotEmpty) 'conferenceId': conferenceId,
        if (questionId.isNotEmpty) 'questionId': questionId,
        if (answerId.isNotEmpty) 'answerId': answerId,
      };
}

/// Краткая память об издании и его журналисте: последние темы, тон и
/// отношение («уважение» / «настороженность»).
class PressOutletMemory {
  PressOutletMemory({
    required this.outletId,
    this.journalistName = '',
    this.lastTopic = '',
    this.lastTone = '',
    this.lastDate = '',
    this.score = 50,
    List<String>? recentTopics,
  }) : recentTopics = recentTopics ?? <String>[];

  final String outletId;
  String journalistName;
  String lastTopic;
  String lastTone;
  String lastDate;

  /// 0 — настороженное отношение, 100 — уважительное.
  int score;
  final List<String> recentTopics;

  bool get wary => score < 40;

  bool get respected => score > 60;

  String get stanceLabel => wary
      ? 'настороженность'
      : (respected ? 'уважение' : 'нейтралитет');

  void remember({
    required String date,
    required String topic,
    required String tone,
    required String journalistName,
  }) {
    if (journalistName.isNotEmpty) this.journalistName = journalistName;
    lastTopic = topic;
    lastTone = tone;
    lastDate = date;
    if (topic.isNotEmpty) {
      recentTopics.remove(topic);
      recentTopics.insert(0, topic);
      if (recentTopics.length > 5) {
        recentTopics.removeRange(5, recentTopics.length);
      }
    }
    var delta = 0;
    switch (tone) {
      case PressTones.accountable:
        delta = 4;
        break;
      case PressTones.humble:
        delta = 3;
        break;
      case PressTones.confident:
      case PressTones.praisePlayer:
        delta = 2;
        break;
      case PressTones.cautious:
        delta = 1;
        break;
      case PressTones.evasive:
        delta = -2;
        break;
      case PressTones.aggressive:
        delta = -3;
        break;
      case PressTones.blamePlayers:
      case PressTones.blameRefs:
        delta = -4;
        break;
      case PressTones.conflict:
        delta = -5;
        break;
      default:
        delta = 0;
    }
    score = (score + delta).clamp(0, 100).toInt();
  }

  factory PressOutletMemory.fromJson(Map<String, dynamic> json) => PressOutletMemory(
        outletId: json['outletId'] as String? ?? '',
        journalistName: json['journalistName'] as String? ?? '',
        lastTopic: json['lastTopic'] as String? ?? '',
        lastTone: json['lastTone'] as String? ?? '',
        lastDate: json['lastDate'] as String? ?? '',
        score: ((json['score'] as num?)?.toInt() ?? 50).clamp(0, 100),
        recentTopics: ((json['recentTopics'] as List?) ?? const [])
            .map((e) => e.toString())
            .take(5)
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'outletId': outletId,
        if (journalistName.isNotEmpty) 'journalistName': journalistName,
        if (lastTopic.isNotEmpty) 'lastTopic': lastTopic,
        if (lastTone.isNotEmpty) 'lastTone': lastTone,
        if (lastDate.isNotEmpty) 'lastDate': lastDate,
        if (score != 50) 'score': score,
        if (recentTopics.isNotEmpty) 'recentTopics': recentTopics,
      };
}

/// Память прессы: недавние вопросы и темы, последние ответы и обещания.
class PressMemory {
  PressMemory({
    List<String>? recentQuestionIds,
    Map<String, String>? topicLastAsked,
    List<PressAnswerMemory>? recentAnswers,
    List<PressPromise>? promises,
    Map<String, PressOutletMemory>? outletMemory,
  })  : recentQuestionIds = recentQuestionIds ?? <String>[],
        topicLastAsked = topicLastAsked ?? <String, String>{},
        recentAnswers = recentAnswers ?? <PressAnswerMemory>[],
        promises = promises ?? <PressPromise>[],
        outletMemory = outletMemory ?? <String, PressOutletMemory>{};

  static const int maxQuestionHistory = 36;
  static const int maxRecentAnswers = 30;
  static const int maxPromises = 10;
  static const int maxOutletMemory = 12;

  /// ID заданных вопросов (новые в начале) — защита от повторов.
  final List<String> recentQuestionIds;

  /// Тема → ISO-дата последнего вопроса по ней.
  final Map<String, String> topicLastAsked;
  final List<PressAnswerMemory> recentAnswers;
  final List<PressPromise> promises;

  /// История изданий и журналистов (ключ — id издания).
  final Map<String, PressOutletMemory> outletMemory;

  List<PressPromise> get activePromises =>
      promises.where((promise) => promise.isActive).toList(growable: false);

  PressOutletMemory? outletFor(String outletId) => outletMemory[outletId];

  void rememberOutlet({
    required String outletId,
    required String date,
    required String topic,
    required String tone,
    required String journalistName,
  }) {
    if (outletId.isEmpty) return;
    final memory = outletMemory.putIfAbsent(
      outletId,
      () => PressOutletMemory(outletId: outletId),
    );
    memory.remember(
      date: date,
      topic: topic,
      tone: tone,
      journalistName: journalistName,
    );
    if (outletMemory.length > maxOutletMemory) {
      final oldest = outletMemory.values.toList()
        ..sort((a, b) => a.lastDate.compareTo(b.lastDate));
      while (outletMemory.length > maxOutletMemory && oldest.isNotEmpty) {
        final victim = oldest.removeAt(0);
        outletMemory.remove(victim.outletId);
      }
    }
  }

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
      outletMemory: {
        for (final entry in ((json['outletMemory'] as Map?) ?? const {}).entries)
          if (entry.value is Map)
            entry.key.toString(): PressOutletMemory.fromJson(
              (entry.value as Map).cast<String, dynamic>(),
            ),
      },
    );
  }

  Map<String, dynamic> toJson() => {
        'recentQuestionIds': recentQuestionIds,
        'topicLastAsked': topicLastAsked,
        'recentAnswers': recentAnswers.map((item) => item.toJson()).toList(growable: false),
        'promises': promises.map((item) => item.toJson()).toList(growable: false),
        if (outletMemory.isNotEmpty)
          'outletMemory': {
            for (final entry in outletMemory.entries) entry.key: entry.value.toJson(),
          },
      };

  static String _iso(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
