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

/// Живое мнение стороннего эксперта о событии (например, о трансфере):
/// кто высказался, его роль, вердикт и цитата. Отображается внутри статьи.
class NewsOpinion {
  const NewsOpinion({
    required this.author,
    required this.role,
    required this.verdict,
    required this.quote,
  });

  final String author;
  final String role;

  /// Код вердикта: `strengthen`, `doubt`, `need`, `unclear`.
  final String verdict;
  final String quote;

  factory NewsOpinion.fromJson(Map<String, dynamic> json) => NewsOpinion(
        author: json['author'] as String? ?? '',
        role: json['role'] as String? ?? '',
        verdict: json['verdict'] as String? ?? 'unclear',
        quote: json['quote'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'author': author,
        'role': role,
        'verdict': verdict,
        'quote': quote,
      };
}

/// Настройки контента газеты/ленты новостей. Хранятся в приложении отдельно
/// от сохранения, но копируются в [CareerState] перед генерацией новостей,
/// чтобы движок мог не создавать лишние материалы.
class NewsPreferences {
  const NewsPreferences({
    this.showRumors = true,
    this.minTransferFeeEur = 0,
    this.strongClubsOnly = false,
    this.strongClubMinReputation = 80,
  });

  /// Показывать слухи о возможных переходах.
  final bool showRumors;

  /// Минимальная сумма трансфера для публикации в ленте (0 — без порога).
  final int minTransferFeeEur;

  /// Показывать матчевые материалы и обзоры только сильных клубов.
  final bool strongClubsOnly;

  /// Порог репутации «сильного» клуба для [strongClubsOnly].
  final int strongClubMinReputation;

  bool get isDefault =>
      showRumors && minTransferFeeEur <= 0 && !strongClubsOnly;

  NewsPreferences copyWith({
    bool? showRumors,
    int? minTransferFeeEur,
    bool? strongClubsOnly,
    int? strongClubMinReputation,
  }) =>
      NewsPreferences(
        showRumors: showRumors ?? this.showRumors,
        minTransferFeeEur: (minTransferFeeEur ?? this.minTransferFeeEur).clamp(0, 1000000000),
        strongClubsOnly: strongClubsOnly ?? this.strongClubsOnly,
        strongClubMinReputation:
            (strongClubMinReputation ?? this.strongClubMinReputation).clamp(40, 99),
      );

  factory NewsPreferences.fromJson(Map<String, dynamic> json) => NewsPreferences(
        showRumors: json['showRumors'] as bool? ?? true,
        minTransferFeeEur: ((json['minTransferFeeEur'] as num?)?.toInt() ?? 0).clamp(0, 1000000000),
        strongClubsOnly: json['strongClubsOnly'] as bool? ?? false,
        strongClubMinReputation:
            ((json['strongClubMinReputation'] as num?)?.toInt() ?? 80).clamp(40, 99),
      );

  Map<String, dynamic> toJson() => {
        'showRumors': showRumors,
        'minTransferFeeEur': minTransferFeeEur,
        'strongClubsOnly': strongClubsOnly,
        'strongClubMinReputation': strongClubMinReputation,
      };

  /// Проходит ли статья фильтр настроек ленты. Пользовательские материалы
  /// (связанные с его клубом) не скрываются порогом суммы трансфера и
  /// фильтром сильных клубов, чтобы тренер не пропустил важное.
  bool allowsArticle(
    NewsArticle article, {
    String userClubId = '',
    int Function(String clubId)? reputationOf,
  }) {
    if (!showRumors && article.isRumor) return false;
    final userInvolved = userClubId.isNotEmpty && article.relatedClubIds.contains(userClubId);
    if (article.category == 'transfer' && !userInvolved && minTransferFeeEur > 0) {
      final fee = article.transferFeeEur;
      if (fee == null || fee < minTransferFeeEur) return false;
    }
    if (strongClubsOnly && !userInvolved && _isMatchScoreNews(article)) {
      final threshold = strongClubMinReputation;
      final strong = article.relatedClubIds.any(
        (clubId) => (reputationOf?.call(clubId) ?? 0) >= threshold,
      );
      if (!strong) return false;
    }
    return true;
  }

  static bool _isMatchScoreNews(NewsArticle article) =>
      article.category == 'match' || article.category == 'roundup';

  bool isStrongClub(String clubId, int Function(String clubId) reputationOf) =>
      reputationOf(clubId) >= strongClubMinReputation;

  @override
  bool operator ==(Object other) =>
      other is NewsPreferences &&
      other.showRumors == showRumors &&
      other.minTransferFeeEur == minTransferFeeEur &&
      other.strongClubsOnly == strongClubsOnly &&
      other.strongClubMinReputation == strongClubMinReputation;

  @override
  int get hashCode => Object.hash(
        showRumors,
        minTransferFeeEur,
        strongClubsOnly,
        strongClubMinReputation,
      );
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
    List<NewsOpinion>? opinions,
    this.transferFeeEur,
    this.competitionId,
    this.fixtureId,
    this.isRead = false,
  })  : relatedClubIds = relatedClubIds ?? <String>[],
        relatedPlayerIds = relatedPlayerIds ?? <String>[],
        opinions = opinions ?? const <NewsOpinion>[];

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

  /// Мнения экспертов/сторонних людей, встроенные в статью (для трансферов).
  final List<NewsOpinion> opinions;

  /// Сумма трансфера для фильтра «трансферы от суммы» (null — не указана).
  final int? transferFeeEur;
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
        opinions: [
          for (final raw in (json['opinions'] as List?) ?? const [])
            if (raw is Map) NewsOpinion.fromJson(raw.cast<String, dynamic>()),
        ],
        transferFeeEur: (json['transferFeeEur'] as num?)?.toInt(),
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
        if (opinions.isNotEmpty)
          'opinions': opinions.map((item) => item.toJson()).toList(growable: false),
        if (transferFeeEur != null) 'transferFeeEur': transferFeeEur,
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
