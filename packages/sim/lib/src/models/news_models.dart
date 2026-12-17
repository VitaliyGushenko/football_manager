/// Сообщение во «Входящих»: важное событие или действие, требующее внимания
/// тренера. Публичная информация (матчи, трансферы, пресса, турниры) сюда
/// не попадает — для неё есть [NewsArticle] и лента новостей.
class InboxMessage {
  InboxMessage({
    required this.id,
    required this.date,
    required this.category,
    required this.title,
    required this.body,
    this.isRead = false,
    this.requiresAction = false,
    this.actionType,
    this.targetId,
    List<String>? relatedIds,
  }) : relatedIds = relatedIds ?? <String>[];

  final String id;
  final String date;
  final String category;
  final String title;
  final String body;
  bool isRead;

  /// Требует реакции пользователя (а не просто уведомление).
  final bool requiresAction;

  /// Тип действия для UI: например, `transferOffers`, `squad`, `board`.
  final String? actionType;

  /// Идентификатор связанной сущности (игрок, предложение, клуб и т. п.).
  final String? targetId;
  final List<String> relatedIds;

  factory InboxMessage.fromJson(Map<String, dynamic> json) => InboxMessage(
        id: json['id'] as String? ?? 'inbox:0',
        date: json['date'] as String? ?? '2025-07-01',
        category: json['category'] as String? ?? 'club',
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        isRead: json['isRead'] as bool? ?? false,
        requiresAction: json['requiresAction'] as bool? ?? false,
        actionType: json['actionType'] as String?,
        targetId: json['targetId'] as String?,
        relatedIds: ((json['relatedIds'] as List?) ?? const [])
            .map((item) => item.toString())
            .toList(growable: false),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'category': category,
        'title': title,
        'body': body,
        'isRead': isRead,
        'requiresAction': requiresAction,
        if (actionType != null) 'actionType': actionType,
        if (targetId != null) 'targetId': targetId,
        if (relatedIds.isNotEmpty) 'relatedIds': relatedIds,
      };
}

/// Публикация в ленте новостей: материал издания, инсайдера или клубной
/// пресс-службы. Несколько статей об одном событии объединяются [storyId].
class NewsArticle {
  NewsArticle({
    required this.id,
    required this.date,
    required this.category,
    required this.headline,
    required this.body,
    this.outletId = 'club',
    this.authorName = '',
    this.storyId = '',
    this.lead = '',
    this.tone = 'neutral',
    this.importance = 1,
    this.isRumor = false,
    this.confidence,
    List<String>? relatedClubIds,
    List<String>? relatedPlayerIds,
    this.competitionId,
    this.fixtureId,
    this.isRead = false,
  })  : relatedClubIds = relatedClubIds ?? <String>[],
        relatedPlayerIds = relatedPlayerIds ?? <String>[];

  final String id;
  final String date;
  final String category;

  /// Идентификатор издания/источника (`club` — клубная пресс-служба,
  /// `archive` — перенесённые старые записи).
  final String outletId;
  final String authorName;

  /// Сюжет: статьи с одинаковым [storyId] освещают одно событие.
  final String storyId;
  final String headline;
  final String lead;
  final String body;

  /// Эмоциональная окраска: `neutral`, `positive`, `negative`, `hype`,
  /// `alarm` и т. п. — используется генератором и UI.
  final String tone;

  /// Важность 1–3: 1 — обычная заметка, 2 — заметная, 3 — главная новость.
  final int importance;

  /// Слух/неподтверждённая информация.
  final bool isRumor;

  /// Уверенность источника для слухов (0–1), иначе null.
  final double? confidence;
  final List<String> relatedClubIds;
  final List<String> relatedPlayerIds;
  final String? competitionId;
  final String? fixtureId;
  bool isRead;

  factory NewsArticle.fromJson(Map<String, dynamic> json) => NewsArticle(
        id: json['id'] as String? ?? 'news:0',
        date: json['date'] as String? ?? '2025-07-01',
        category: json['category'] as String? ?? 'news',
        outletId: json['outletId'] as String? ?? 'club',
        authorName: json['authorName'] as String? ?? '',
        storyId: json['storyId'] as String? ?? '',
        headline: json['headline'] as String? ?? json['title'] as String? ?? '',
        lead: json['lead'] as String? ?? '',
        body: json['body'] as String? ?? '',
        tone: json['tone'] as String? ?? 'neutral',
        importance: ((json['importance'] as num?)?.toInt() ?? 1).clamp(1, 3),
        isRumor: json['isRumor'] as bool? ?? false,
        confidence: (json['confidence'] as num?)?.toDouble(),
        relatedClubIds: ((json['relatedClubIds'] as List?) ?? const [])
            .map((item) => item.toString())
            .toList(growable: false),
        relatedPlayerIds: ((json['relatedPlayerIds'] as List?) ?? const [])
            .map((item) => item.toString())
            .toList(growable: false),
        competitionId: json['competitionId'] as String?,
        fixtureId: json['fixtureId'] as String?,
        isRead: json['isRead'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'category': category,
        'outletId': outletId,
        if (authorName.isNotEmpty) 'authorName': authorName,
        if (storyId.isNotEmpty) 'storyId': storyId,
        'headline': headline,
        if (lead.isNotEmpty) 'lead': lead,
        'body': body,
        'tone': tone,
        'importance': importance,
        'isRumor': isRumor,
        if (confidence != null) 'confidence': confidence,
        if (relatedClubIds.isNotEmpty) 'relatedClubIds': relatedClubIds,
        if (relatedPlayerIds.isNotEmpty) 'relatedPlayerIds': relatedPlayerIds,
        if (competitionId != null) 'competitionId': competitionId,
        if (fixtureId != null) 'fixtureId': fixtureId,
        'isRead': isRead,
      };
}

/// Сохраняемая память медиамира: защита от повторов, кулдауны тем,
/// медийное давление на тренера и последние сюжеты. Заполняется движком
/// новостей и прессы на следующих этапах.
class MediaMemory {
  MediaMemory({
    List<String>? recentTemplateIds,
    List<String>? recentQuestionIds,
    List<String>? recentStoryIds,
    Map<String, String>? topicCooldowns,
    this.pressure = 0,
  })  : recentTemplateIds = recentTemplateIds ?? <String>[],
        recentQuestionIds = recentQuestionIds ?? <String>[],
        recentStoryIds = recentStoryIds ?? <String>[],
        topicCooldowns = topicCooldowns ?? <String, String>{};

  static const int maxTemplateHistory = 400;
  static const int maxQuestionHistory = 200;
  static const int maxStoryHistory = 600;

  /// Недавно использованные шаблоны (новые в начале списка).
  final List<String> recentTemplateIds;
  final List<String> recentQuestionIds;
  final List<String> recentStoryIds;

  /// Тема → ISO-дата, до которой тема находится на кулдауне.
  final Map<String, String> topicCooldowns;

  /// Медийное давление на тренера (0–100).
  int pressure;

  bool hasRecentTemplate(String id) => recentTemplateIds.contains(id);
  bool hasRecentQuestion(String id) => recentQuestionIds.contains(id);
  bool hasRecentStory(String id) => recentStoryIds.contains(id);

  void rememberTemplate(String id) {
    _remember(recentTemplateIds, id, maxTemplateHistory);
  }

  void rememberQuestion(String id) {
    _remember(recentQuestionIds, id, maxQuestionHistory);
  }

  void rememberStory(String id) => _remember(recentStoryIds, id, maxStoryHistory);

  static void _remember(List<String> list, String value, int limit) {
    if (value.isEmpty) return;
    list.remove(value);
    list.insert(0, value);
    if (list.length > limit) list.removeRange(limit, list.length);
  }

  factory MediaMemory.fromJson(Map<String, dynamic> json) {
    List<String> strings(dynamic raw, int limit) {
      if (raw is! List) return <String>[];
      return raw.map((item) => item.toString()).where((item) => item.isNotEmpty).take(limit).toList();
    }

    final cooldowns = <String, String>{};
    final rawCooldowns = json['topicCooldowns'];
    if (rawCooldowns is Map) {
      rawCooldowns.forEach((key, value) {
        if (key is String && value is String && key.isNotEmpty && value.isNotEmpty) {
          cooldowns[key] = value;
        }
      });
    }
    return MediaMemory(
      recentTemplateIds: strings(json['recentTemplateIds'], maxTemplateHistory),
      recentQuestionIds: strings(json['recentQuestionIds'], maxQuestionHistory),
      recentStoryIds: strings(json['recentStoryIds'], maxStoryHistory),
      topicCooldowns: cooldowns,
      pressure: ((json['pressure'] as num?)?.toInt() ?? 0).clamp(0, 100),
    );
  }

  Map<String, dynamic> toJson() => {
        'recentTemplateIds': recentTemplateIds,
        'recentQuestionIds': recentQuestionIds,
        'recentStoryIds': recentStoryIds,
        'topicCooldowns': topicCooldowns,
        'pressure': pressure,
      };
}
