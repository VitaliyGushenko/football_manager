/// Способ доставки клубного события.
class ClubEventDelivery {
  const ClubEventDelivery._();

  /// Новостная заметка без выбора (не останавливает автопрогон).
  static const String news = 'news';

  /// Событие во «Входящих» с выбором реакции тренера.
  static const String inboxChoice = 'inboxChoice';
}

/// Вариант реакции тренера на клубное событие.
class ClubEventChoice {
  const ClubEventChoice({
    required this.id,
    required this.label,
    required this.description,
    required this.reaction,
  });

  final String id;
  final String label;
  final String description;

  /// Текст реакции после выбора (показывается в диалоге и попадает в новость).
  final String reaction;

  factory ClubEventChoice.fromJson(Map<String, dynamic> json) => ClubEventChoice(
        id: json['id'] as String? ?? '',
        label: json['label'] as String? ?? '',
        description: json['description'] as String? ?? '',
        reaction: json['reaction'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'description': description,
        'reaction': reaction,
      };
}

/// Шаблон клубного события живого мира.
class ClubEventTemplate {
  const ClubEventTemplate({
    required this.id,
    required this.category,
    required this.requires,
    required this.cooldownDays,
    required this.weight,
    required this.delivery,
    required this.title,
    required this.body,
    this.choices = const [],
    this.newsPreview = false,
    this.outletId = 'club',
  });

  final String id;
  final String category;

  /// Ключ условия доступности (см. ClubEventEngine).
  final String requires;
  final int cooldownDays;
  final double weight;
  final String delivery;
  final String title;
  final String body;
  final List<ClubEventChoice> choices;

  /// Публиковать ли превью события в новостной ленте вместе с письмом.
  final bool newsPreview;
  final String outletId;
}

/// Созданный экземпляр события (активное событие или запись истории).
class ClubEvent {
  const ClubEvent({
    required this.id,
    required this.templateId,
    required this.date,
    required this.category,
    required this.delivery,
    required this.title,
    required this.body,
    this.choices = const [],
    this.targetPlayerId,
    this.opponentClubId,
    this.fixtureId,
    this.requiresAction = false,
  });

  final String id;
  final String templateId;
  final String date;
  final String category;
  final String delivery;
  final String title;
  final String body;
  final List<ClubEventChoice> choices;
  final String? targetPlayerId;
  final String? opponentClubId;
  final String? fixtureId;
  final bool requiresAction;

  bool get isChoice => delivery == ClubEventDelivery.inboxChoice;

  ClubEventChoice? choiceById(String choiceId) {
    for (final choice in choices) {
      if (choice.id == choiceId) return choice;
    }
    return null;
  }

  factory ClubEvent.fromJson(Map<String, dynamic> json) => ClubEvent(
        id: json['id'] as String? ?? '',
        templateId: json['templateId'] as String? ?? '',
        date: json['date'] as String? ?? '',
        category: json['category'] as String? ?? 'club',
        delivery: json['delivery'] as String? ?? ClubEventDelivery.news,
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        choices: [
          for (final raw in (json['choices'] as List?) ?? const [])
            if (raw is Map) ClubEventChoice.fromJson(raw.cast<String, dynamic>()),
        ],
        targetPlayerId: json['targetPlayerId'] as String?,
        opponentClubId: json['opponentClubId'] as String?,
        fixtureId: json['fixtureId'] as String?,
        requiresAction: json['requiresAction'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'templateId': templateId,
        'date': date,
        'category': category,
        'delivery': delivery,
        'title': title,
        'body': body,
        if (choices.isNotEmpty)
          'choices': choices.map((choice) => choice.toJson()).toList(growable: false),
        if (targetPlayerId != null) 'targetPlayerId': targetPlayerId,
        if (opponentClubId != null) 'opponentClubId': opponentClubId,
        if (fixtureId != null) 'fixtureId': fixtureId,
        if (requiresAction) 'requiresAction': true,
      };
}

/// Запись истории клубных событий (для кулдаунов и статистики).
class ClubEventRecord {
  const ClubEventRecord({
    required this.eventId,
    required this.templateId,
    required this.date,
    required this.delivery,
    this.choiceId = '',
    this.headline = '',
    this.outcome = '',
  });

  final String eventId;
  final String templateId;
  final String date;
  final String delivery;
  final String choiceId;
  final String headline;
  final String outcome;

  factory ClubEventRecord.fromJson(Map<String, dynamic> json) => ClubEventRecord(
        eventId: json['eventId'] as String? ?? '',
        templateId: json['templateId'] as String? ?? '',
        date: json['date'] as String? ?? '',
        delivery: json['delivery'] as String? ?? ClubEventDelivery.news,
        choiceId: json['choiceId'] as String? ?? '',
        headline: json['headline'] as String? ?? '',
        outcome: json['outcome'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'eventId': eventId,
        'templateId': templateId,
        'date': date,
        'delivery': delivery,
        if (choiceId.isNotEmpty) 'choiceId': choiceId,
        if (headline.isNotEmpty) 'headline': headline,
        if (outcome.isNotEmpty) 'outcome': outcome,
      };
}

/// Состояние событий клубной жизни в карьере.
class ClubEventState {
  ClubEventState({
    this.activeEvent,
    List<ClubEventRecord>? history,
    Map<String, String>? lastSeen,
    Map<String, int>? counters,
    this.nextEventId = 1,
  })  : history = history ?? <ClubEventRecord>[],
        lastSeen = lastSeen ?? <String, String>{},
        counters = counters ?? <String, int>{};

  static const int maxHistory = 80;

  /// Активное событие с выбором (не более одного одновременно).
  ClubEvent? activeEvent;

  /// История событий (новые в начале).
  final List<ClubEventRecord> history;

  /// Шаблон → ISO-дата последнего появления (для кулдаунов).
  final Map<String, String> lastSeen;

  /// Служебные счётчики месяца/лиги (например, отставки тренеров ИИ).
  final Map<String, int> counters;
  int nextEventId;

  bool get isNotEmpty =>
      activeEvent != null ||
      history.isNotEmpty ||
      lastSeen.isNotEmpty ||
      counters.isNotEmpty ||
      nextEventId > 1;

  bool get hasActiveChoice =>
      activeEvent != null && activeEvent!.delivery == ClubEventDelivery.inboxChoice;

  bool cooldownActive(String templateId, String isoDate, int cooldownDays) {
    if (cooldownDays <= 0) return false;
    final last = lastSeen[templateId];
    if (last == null || last.isEmpty) return false;
    final lastDate = DateTime.tryParse(last);
    final current = DateTime.tryParse(isoDate);
    if (lastDate == null || current == null) return false;
    final a = DateTime(lastDate.year, lastDate.month, lastDate.day);
    final b = DateTime(current.year, current.month, current.day);
    return b.difference(a).inDays < cooldownDays;
  }

  void markSeen(String templateId, String isoDate) {
    lastSeen[templateId] = isoDate;
  }

  void addRecord(ClubEventRecord record) {
    history.insert(0, record);
    if (history.length > maxHistory) {
      history.removeRange(maxHistory, history.length);
    }
  }

  void updateRecord(ClubEventRecord record) {
    final index = history.indexWhere((item) => item.eventId == record.eventId);
    if (index >= 0) {
      history[index] = record;
    } else {
      addRecord(record);
    }
  }

  String? lastChoiceDate() {
    String? latest;
    for (final record in history) {
      if (record.delivery != ClubEventDelivery.inboxChoice) continue;
      if (record.date.isEmpty) continue;
      if (latest == null || record.date.compareTo(latest) > 0) latest = record.date;
    }
    return latest;
  }

  factory ClubEventState.fromJson(Map<String, dynamic> json) => ClubEventState(
        activeEvent: json['activeEvent'] is Map
            ? ClubEvent.fromJson((json['activeEvent'] as Map).cast<String, dynamic>())
            : null,
        history: [
          for (final raw in (json['history'] as List?) ?? const [])
            if (raw is Map) ClubEventRecord.fromJson(raw.cast<String, dynamic>()),
        ].take(maxHistory).toList(),
        lastSeen: {
          for (final entry in ((json['lastSeen'] as Map?) ?? const {}).entries)
            if (entry.value != null) entry.key.toString(): entry.value.toString(),
        },
        counters: {
          for (final entry in ((json['counters'] as Map?) ?? const {}).entries)
            if (entry.value is num) entry.key.toString(): (entry.value as num).toInt(),
        },
        nextEventId: (json['nextEventId'] as num?)?.toInt() ?? 1,
      );

  Map<String, dynamic> toJson() => {
        if (activeEvent != null) 'activeEvent': activeEvent!.toJson(),
        if (history.isNotEmpty)
          'history': history.map((item) => item.toJson()).toList(growable: false),
        if (lastSeen.isNotEmpty) 'lastSeen': lastSeen,
        if (counters.isNotEmpty) 'counters': counters,
        if (nextEventId > 1) 'nextEventId': nextEventId,
      };
}
