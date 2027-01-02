import 'dart:math';

/// Каналы доставки событий и моментов.
class StoryDelivery {
  const StoryDelivery._();

  /// Новость в ленте (не блокирует игру).
  static const String news = 'news';

  /// Решение тренера: карточка с выбором (останавливает автопрогон).
  static const String decision = 'decision';

  /// Строка ленты мира (ИИ-клубы, не блокирует).
  static const String worldFeed = 'worldFeed';

  /// Кат-сцена (останавливает автопрогон).
  static const String cutscene = 'cutscene';
}

/// Виды эффектов событий.
class StoryEffectKind {
  const StoryEffectKind._();

  static const String morale = 'morale';
  static const String form = 'form';
  static const String fitness = 'fitness';
  static const String trust = 'trust';
  static const String bond = 'bond';
  static const String board = 'board';
  static const String fans = 'fans';
  static const String media = 'media';
  static const String budget = 'budget';
  static const String reputation = 'reputation';
  static const String goalProgress = 'goal';

  static const Set<String> all = {
    morale,
    form,
    fitness,
    trust,
    bond,
    board,
    fans,
    media,
    budget,
    reputation,
    goalProgress,
  };
}

/// Декларативный эффект выбора или события.
class StoryEffect {
  const StoryEffect(this.kind, this.value, {this.target = 'actor', this.label = ''});

  /// Вид из [StoryEffectKind].
  final String kind;

  /// Целевое значение (для morale/board — пункты, для budget — евро и т.д.).
  final double value;

  /// `actor` (основной игрок), `player2`, `squad`, `club`, `coach`, `all`.
  final String target;

  /// Готовая подпись для предпросмотра («Мораль: +5»). Если пусто — строится движком.
  final String label;
}

/// Вариант ответа тренера в новом событии.
class StoryChoiceDef {
  const StoryChoiceDef({
    required this.id,
    required this.label,
    required this.description,
    required this.reaction,
    this.effects = const [],
    this.followUpChainId,
  });

  final String id;
  final String label;
  final String description;
  final String reaction;
  final List<StoryEffect> effects;

  /// Цепочка, которая запустится после выбора.
  final String? followUpChainId;
}

/// Событие нового поколения: шаблон с условиями, актёрами, эффектами и цепочками.
class EventTemplateDef {
  const EventTemplateDef({
    required this.id,
    required this.category,
    required this.delivery,
    required this.title,
    required this.body,
    this.requires = 'always',
    this.weight = 1.0,
    this.cooldownDays = 30,
    this.maxPerCareer = 0,
    this.actorKey,
    this.secondActorKey,
    this.choices = const [],
    this.effects = const [],
    this.sceneId,
    this.priority = 1,
    this.chainId,
    this.chainStep = 0,
    this.outletId = 'club',
    this.newsPreview = false,
    this.importance = 1,
    this.isRumor = false,
    this.tone = 'neutral',
    this.followUpDays = 2,
    this.followUpChainId,
  });

  final String id;
  final String category;
  final String delivery;
  final String title;
  final String body;
  final String requires;
  final double weight;
  final int cooldownDays;
  final int maxPerCareer;
  final String? actorKey;
  final String? secondActorKey;
  final List<StoryChoiceDef> choices;
  final List<StoryEffect> effects;

  /// Для кат-сцен: идентификатор сцены (UI-каталог).
  final String? sceneId;

  /// 1 — обычное, 2 — важное, 3 — ключевое (не истекает, не отключается).
  final int priority;

  /// Цепочка: события одной цепочки не выбираются случайно.
  final String? chainId;
  final int chainStep;

  final String outletId;
  final bool newsPreview;
  final int importance;
  final bool isRumor;
  final String tone;

  /// Задержка перед следующим шагом цепочки.
  final int followUpDays;

  /// Цепочка, которая стартует автоматически после этого события
  /// (для новостных затравок; у решений цепочка задаётся в варианте ответа).
  final String? followUpChainId;

  bool get isDecision => delivery == StoryDelivery.decision;
  bool get isNews => delivery == StoryDelivery.news;
  bool get isCutscene => delivery == StoryDelivery.cutscene;
}

/// Запрос на показ кат-сцены: sim-ядро решает когда и что, UI — как.
class CutsceneCue {
  CutsceneCue({
    required this.id,
    required this.sceneId,
    required this.params,
    required this.priority,
    required this.source,
    required this.createdAt,
    this.followUpEventId,
    this.seen = false,
  });

  final String id;
  final String sceneId;
  final Map<String, String> params;
  final int priority;
  final String source;
  final String createdAt;

  /// Решение, которое показывается после сцены (если есть).
  final String? followUpEventId;
  bool seen;

  factory CutsceneCue.fromJson(Map<String, dynamic> json) => CutsceneCue(
        id: json['id'] as String? ?? 'cue:0',
        sceneId: json['sceneId'] as String? ?? '',
        params: {
          for (final entry in ((json['params'] as Map?) ?? const {}).entries)
            entry.key.toString(): entry.value.toString(),
        },
        priority: ((json['priority'] as num?)?.toInt() ?? 1).clamp(1, 3),
        source: json['source'] as String? ?? '',
        createdAt: json['createdAt'] as String? ?? '',
        followUpEventId: json['followUpEventId'] as String?,
        seen: json['seen'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'sceneId': sceneId,
        if (params.isNotEmpty) 'params': params,
        'priority': priority,
        if (source.isNotEmpty) 'source': source,
        'createdAt': createdAt,
        if (followUpEventId != null) 'followUpEventId': followUpEventId,
        if (seen) 'seen': true,
      };
}

/// Запись хроники карьеры: ключевой факт для «Дневника», газеты сезона и фильма.
class ChronicleEntry {
  const ChronicleEntry({
    required this.id,
    required this.date,
    required this.season,
    required this.kind,
    required this.title,
    required this.text,
    this.weight = 1,
    this.clubId,
    this.playerId,
    this.opponentClubId,
    this.competitionId,
    this.fixtureId,
    this.arcId,
  });

  final String id;
  final String date;
  final String season;

  /// `trophy`, `promotion`, `relegation`, `transfer`, `debut`, `record`,
  /// `arc`, `board`, `takeover`, `stadium`, `farewell`, `award`, `match`, `club`.
  final String kind;
  final String title;
  final String text;

  /// 1 — обычный факт, 2 — заметный, 3 — ключевой момент карьеры.
  final int weight;
  final String? clubId;
  final String? playerId;
  final String? opponentClubId;
  final String? competitionId;
  final String? fixtureId;
  final String? arcId;

  factory ChronicleEntry.fromJson(Map<String, dynamic> json) => ChronicleEntry(
        id: json['id'] as String? ?? 'chron:0',
        date: json['date'] as String? ?? '',
        season: json['season'] as String? ?? '',
        kind: json['kind'] as String? ?? 'club',
        title: json['title'] as String? ?? '',
        text: json['text'] as String? ?? '',
        weight: ((json['weight'] as num?)?.toInt() ?? 1).clamp(1, 3),
        clubId: json['clubId'] as String?,
        playerId: json['playerId'] as String?,
        opponentClubId: json['opponentClubId'] as String?,
        competitionId: json['competitionId'] as String?,
        fixtureId: json['fixtureId'] as String?,
        arcId: json['arcId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'season': season,
        'kind': kind,
        'title': title,
        'text': text,
        'weight': weight,
        if (clubId != null) 'clubId': clubId,
        if (playerId != null) 'playerId': playerId,
        if (opponentClubId != null) 'opponentClubId': opponentClubId,
        if (competitionId != null) 'competitionId': competitionId,
        if (fixtureId != null) 'fixtureId': fixtureId,
        if (arcId != null) 'arcId': arcId,
      };
}

/// Строка «Ленты мира»: событие другого клуба или тренера.
class WorldFeedItem {
  const WorldFeedItem({
    required this.id,
    required this.date,
    required this.kind,
    required this.text,
    this.clubId,
    this.playerId,
    this.importance = 1,
  });

  final String id;
  final String date;
  final String kind;
  final String text;
  final String? clubId;
  final String? playerId;
  final int importance;

  factory WorldFeedItem.fromJson(Map<String, dynamic> json) => WorldFeedItem(
        id: json['id'] as String? ?? 'feed:0',
        date: json['date'] as String? ?? '',
        kind: json['kind'] as String? ?? 'world',
        text: json['text'] as String? ?? '',
        clubId: json['clubId'] as String?,
        playerId: json['playerId'] as String?,
        importance: ((json['importance'] as num?)?.toInt() ?? 1).clamp(1, 3),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'kind': kind,
        'text': text,
        if (clubId != null) 'clubId': clubId,
        if (playerId != null) 'playerId': playerId,
        'importance': importance,
      };
}

/// Состояние событийной цепочки.
class EventChainState {
  EventChainState({
    required this.chainId,
    this.step = 0,
    this.nextDate = '',
    this.targetPlayerId,
    this.otherPlayerId,
    this.otherClubId,
    Map<String, String>? flags,
  }) : flags = flags ?? <String, String>{};

  final String chainId;
  int step;
  String nextDate;
  String? targetPlayerId;
  String? otherPlayerId;
  String? otherClubId;
  final Map<String, String> flags;

  factory EventChainState.fromJson(Map<String, dynamic> json) => EventChainState(
        chainId: json['chainId'] as String? ?? '',
        step: (json['step'] as num?)?.toInt() ?? 0,
        nextDate: json['nextDate'] as String? ?? '',
        targetPlayerId: json['targetPlayerId'] as String?,
        otherPlayerId: json['otherPlayerId'] as String?,
        otherClubId: json['otherClubId'] as String?,
        flags: {
          for (final entry in ((json['flags'] as Map?) ?? const {}).entries)
            entry.key.toString(): entry.value.toString(),
        },
      );

  Map<String, dynamic> toJson() => {
        'chainId': chainId,
        'step': step,
        if (nextDate.isNotEmpty) 'nextDate': nextDate,
        if (targetPlayerId != null) 'targetPlayerId': targetPlayerId,
        if (otherPlayerId != null) 'otherPlayerId': otherPlayerId,
        if (otherClubId != null) 'otherClubId': otherClubId,
        if (flags.isNotEmpty) 'flags': flags,
      };
}

/// Активная или завершённая сюжетная арка.
class StoryArcState {
  StoryArcState({
    required this.arcId,
    required this.stageId,
    required this.startedDate,
    required this.stageSince,
    this.beatFired = false,
    this.beatResolved = false,
    this.beatEventId,
    this.targetPlayerId,
    this.otherClubId,
    this.otherPlayerId,
    this.completed = false,
    this.outcome = '',
    Map<String, String>? flags,
  }) : flags = flags ?? <String, String>{};

  final String arcId;
  String stageId;
  String startedDate;
  String stageSince;
  bool beatFired;
  bool beatResolved;
  String? beatEventId;
  String? targetPlayerId;
  String? otherClubId;
  String? otherPlayerId;
  bool completed;
  String outcome;
  final Map<String, String> flags;

  factory StoryArcState.fromJson(Map<String, dynamic> json) => StoryArcState(
        arcId: json['arcId'] as String? ?? '',
        stageId: json['stageId'] as String? ?? '',
        startedDate: json['startedDate'] as String? ?? '',
        stageSince: json['stageSince'] as String? ?? '',
        beatFired: json['beatFired'] as bool? ?? false,
        beatResolved: json['beatResolved'] as bool? ?? false,
        beatEventId: json['beatEventId'] as String?,
        targetPlayerId: json['targetPlayerId'] as String?,
        otherClubId: json['otherClubId'] as String?,
        otherPlayerId: json['otherPlayerId'] as String?,
        completed: json['completed'] as bool? ?? false,
        outcome: json['outcome'] as String? ?? '',
        flags: {
          for (final entry in ((json['flags'] as Map?) ?? const {}).entries)
            entry.key.toString(): entry.value.toString(),
        },
      );

  Map<String, dynamic> toJson() => {
        'arcId': arcId,
        'stageId': stageId,
        'startedDate': startedDate,
        'stageSince': stageSince,
        if (beatFired) 'beatFired': true,
        if (beatResolved) 'beatResolved': true,
        if (beatEventId != null) 'beatEventId': beatEventId,
        if (targetPlayerId != null) 'targetPlayerId': targetPlayerId,
        if (otherClubId != null) 'otherClubId': otherClubId,
        if (otherPlayerId != null) 'otherPlayerId': otherPlayerId,
        if (completed) 'completed': true,
        if (outcome.isNotEmpty) 'outcome': outcome,
        if (flags.isNotEmpty) 'flags': flags,
      };
}

/// Описание стадии арки (библиотека, не хранится в сейве).
class ArcStageDef {
  const ArcStageDef({
    required this.id,
    this.beatTemplateId,
    this.cutsceneId,
    this.cutscenePriority = 2,
    this.advanceOn = '',
    this.waitDays = 21,
    this.advanceNext,
    this.timeoutNext,
    this.timeoutOutcome = '',
    this.enterEffects = const [],
    this.setsFlags = const {},
    this.outcome = '',
  });

  final String id;

  /// Событие-бит, которое запускается при входе в стадию (шаблон из библиотеки).
  final String? beatTemplateId;

  /// Кат-сцена, запускаемая при входе в стадию (вместо/вместе с битом).
  final String? cutsceneId;
  final int cutscenePriority;

  /// Условие досрочного перехода: ключ флага, `beat_resolved`, `days:N`.
  /// Можно комбинировать через `&`.
  final String advanceOn;

  /// Максимальное ожидание стадии в днях (после — переход по таймауту).
  final int waitDays;

  /// Следующая стадия при выполнении [advanceOn] (`null` — завершение арки).
  final String? advanceNext;

  /// Следующая стадия при таймауте (`null` — завершение арки).
  final String? timeoutNext;

  /// Итог арки при таймауте/завершении (для хроники).
  final String timeoutOutcome;

  /// Эффекты, применяемые при входе в стадию.
  final List<StoryEffect> enterEffects;

  /// Флаги, выставляемые в состояние арки при входе в стадию.
  final Map<String, String> setsFlags;

  /// Итог арки при успешном завершении стадии (для хроники).
  final String outcome;
}

/// Определение сюжетной арки (библиотека).
class StoryArcDef {
  const StoryArcDef({
    required this.id,
    required this.title,
    required this.category,
    required this.icon,
    required this.requires,
    required this.stages,
    this.weight = 1.0,
    this.cooldownDays = 240,
    this.maxActiveDays = 150,
    this.actorKey,
    this.secondActorKey,
  });

  final String id;
  final String title;
  final String category;
  final String icon;
  final String requires;
  final List<ArcStageDef> stages;
  final double weight;
  final int cooldownDays;
  final int maxActiveDays;
  final String? actorKey;
  final String? secondActorKey;

  ArcStageDef? stageById(String stageId) {
    for (final stage in stages) {
      if (stage.id == stageId) return stage;
    }
    return null;
  }

  ArcStageDef get firstStage => stages.first;
}

/// Состояние Режиссёра историй в сохранении.
class StoryDirectorState {
  StoryDirectorState({
    List<StoryArcState>? activeArcs,
    List<StoryArcState>? completedArcs,
    Map<String, EventChainState>? chains,
    Map<String, String>? cooldowns,
    Map<String, int>? counters,
    Map<String, String>? memory,
    Map<String, int>? eventCounts,
    List<CutsceneCue>? cues,
    List<WorldFeedItem>? worldFeed,
    this.nextCueId = 1,
    this.nextFeedId = 1,
    this.nextChronicleId = 1,
    this.lastDecisionDate = '',
    this.lastCutsceneDate = '',
    this.lastArcStartDate = '',
    this.lastArcBeatDate = '',
    this.lastWorldPulseDate = '',
  })  : activeArcs = activeArcs ?? <StoryArcState>[],
        completedArcs = completedArcs ?? <StoryArcState>[],
        chains = chains ?? <String, EventChainState>{},
        cooldowns = cooldowns ?? <String, String>{},
        counters = counters ?? <String, int>{},
        memory = memory ?? <String, String>{},
        eventCounts = eventCounts ?? <String, int>{},
        cues = cues ?? <CutsceneCue>[],
        worldFeed = worldFeed ?? <WorldFeedItem>[];

  static const int maxActiveArcs = 4;
  static const int maxCompletedArcs = 60;
  static const int maxChains = 20;
  static const int maxCues = 10;
  static const int maxFeed = 40;
  static const int maxMemory = 400;
  static const int maxEventCounts = 300;
  static const int maxCooldowns = 120;

  final List<StoryArcState> activeArcs;
  final List<StoryArcState> completedArcs;
  final Map<String, EventChainState> chains;
  final Map<String, String> cooldowns;
  final Map<String, int> counters;
  final Map<String, String> memory;
  final Map<String, int> eventCounts;
  final List<CutsceneCue> cues;
  final List<WorldFeedItem> worldFeed;
  int nextCueId;
  int nextFeedId;
  int nextChronicleId;
  String lastDecisionDate;
  String lastCutsceneDate;
  String lastArcStartDate;
  String lastArcBeatDate;
  String lastWorldPulseDate;

  bool get isNotEmpty =>
      activeArcs.isNotEmpty ||
      completedArcs.isNotEmpty ||
      chains.isNotEmpty ||
      cooldowns.isNotEmpty ||
      counters.isNotEmpty ||
      memory.isNotEmpty ||
      eventCounts.isNotEmpty ||
      cues.isNotEmpty ||
      worldFeed.isNotEmpty ||
      nextCueId > 1 ||
      nextFeedId > 1 ||
      lastDecisionDate.isNotEmpty ||
      lastCutsceneDate.isNotEmpty ||
      lastArcStartDate.isNotEmpty ||
      lastArcBeatDate.isNotEmpty ||
      lastWorldPulseDate.isNotEmpty;

  StoryArcState? arc(String arcId) {
    for (final arc in activeArcs) {
      if (arc.arcId == arcId) return arc;
    }
    return null;
  }

  bool hasActiveArc(String arcId) => arc(arcId) != null;

  /// Была ли арка завершена меньше [cooldownDays] дней назад.
  bool isArcOnCooldown(String arcId, String today, int cooldownDays) {
    final last = cooldowns[arcId];
    if (last == null || last.isEmpty) return false;
    final gap = _daysBetween(last, today);
    if (gap == null) return false;
    return gap < cooldownDays;
  }

  void remember(String key, String value) {
    memory[key] = value;
    if (memory.length > maxMemory) {
      final removable = memory.keys.take(memory.length - maxMemory).toList();
      for (final k in removable) {
        memory.remove(k);
      }
    }
  }

  bool hasMemory(String key) => memory.containsKey(key);

  void incrementEventCount(String templateId) {
    eventCounts[templateId] = (eventCounts[templateId] ?? 0) + 1;
    if (eventCounts.length > maxEventCounts) {
      final keys = eventCounts.keys.take(eventCounts.length - maxEventCounts).toList();
      for (final key in keys) {
        eventCounts.remove(key);
      }
    }
  }

  int eventCount(String templateId) => eventCounts[templateId] ?? 0;

  void addCue(CutsceneCue cue) {
    cues.add(cue);
    if (cues.length > maxCues) {
      // Вытесняем самый старый некритичный запрос.
      final index = cues.indexWhere((item) => item.priority < 3);
      cues.removeAt(index >= 0 ? index : 0);
    }
  }

  void addFeed(WorldFeedItem item) {
    worldFeed.insert(0, item);
    if (worldFeed.length > maxFeed) {
      worldFeed.removeRange(maxFeed, worldFeed.length);
    }
  }

  /// Ближайший ожидающий запрос кат-сцены (по приоритету, затем по дате).
  CutsceneCue? get nextCue {
    if (cues.isEmpty) return null;
    final sorted = [...cues]..sort((a, b) {
        final byPriority = b.priority.compareTo(a.priority);
        if (byPriority != 0) return byPriority;
        final byDate = a.createdAt.compareTo(b.createdAt);
        if (byDate != 0) return byDate;
        return a.id.compareTo(b.id);
      });
    return sorted.first;
  }

  factory StoryDirectorState.fromJson(Map<String, dynamic> json) => StoryDirectorState(
        activeArcs: [
          for (final raw in (json['activeArcs'] as List?) ?? const [])
            if (raw is Map) StoryArcState.fromJson(raw.cast<String, dynamic>()),
        ].take(maxActiveArcs + 1).toList(),
        completedArcs: [
          for (final raw in (json['completedArcs'] as List?) ?? const [])
            if (raw is Map) StoryArcState.fromJson(raw.cast<String, dynamic>()),
        ].take(maxCompletedArcs).toList(),
        chains: {
          for (final entry in ((json['chains'] as Map?) ?? const {}).entries)
            if (entry.value is Map)
              entry.key.toString(): EventChainState.fromJson((entry.value as Map).cast<String, dynamic>()),
        },
        cooldowns: {
          for (final entry in ((json['cooldowns'] as Map?) ?? const {}).entries)
            if (entry.value != null) entry.key.toString(): entry.value.toString(),
        },
        counters: {
          for (final entry in ((json['counters'] as Map?) ?? const {}).entries)
            if (entry.value is num) entry.key.toString(): (entry.value as num).toInt(),
        },
        memory: {
          for (final entry in ((json['memory'] as Map?) ?? const {}).entries)
            if (entry.value != null) entry.key.toString(): entry.value.toString(),
        },
        eventCounts: {
          for (final entry in ((json['eventCounts'] as Map?) ?? const {}).entries)
            if (entry.value is num) entry.key.toString(): (entry.value as num).toInt(),
        },
        cues: [
          for (final raw in (json['cues'] as List?) ?? const [])
            if (raw is Map) CutsceneCue.fromJson(raw.cast<String, dynamic>()),
        ].take(maxCues).toList(),
        worldFeed: [
          for (final raw in (json['worldFeed'] as List?) ?? const [])
            if (raw is Map) WorldFeedItem.fromJson(raw.cast<String, dynamic>()),
        ].take(maxFeed).toList(),
        nextCueId: (json['nextCueId'] as num?)?.toInt() ?? 1,
        nextFeedId: (json['nextFeedId'] as num?)?.toInt() ?? 1,
        nextChronicleId: (json['nextChronicleId'] as num?)?.toInt() ?? 1,
        lastDecisionDate: json['lastDecisionDate'] as String? ?? '',
        lastCutsceneDate: json['lastCutsceneDate'] as String? ?? '',
        lastArcStartDate: json['lastArcStartDate'] as String? ?? '',
        lastArcBeatDate: json['lastArcBeatDate'] as String? ?? '',
        lastWorldPulseDate: json['lastWorldPulseDate'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        if (activeArcs.isNotEmpty) 'activeArcs': activeArcs.map((a) => a.toJson()).toList(growable: false),
        if (completedArcs.isNotEmpty)
          'completedArcs': completedArcs.map((a) => a.toJson()).toList(growable: false),
        if (chains.isNotEmpty) 'chains': {for (final e in chains.entries) e.key: e.value.toJson()},
        if (cooldowns.isNotEmpty) 'cooldowns': cooldowns,
        if (counters.isNotEmpty) 'counters': counters,
        if (memory.isNotEmpty) 'memory': memory,
        if (eventCounts.isNotEmpty) 'eventCounts': eventCounts,
        if (cues.isNotEmpty) 'cues': cues.map((c) => c.toJson()).toList(growable: false),
        if (worldFeed.isNotEmpty) 'worldFeed': worldFeed.map((f) => f.toJson()).toList(growable: false),
        if (nextCueId > 1) 'nextCueId': nextCueId,
        if (nextFeedId > 1) 'nextFeedId': nextFeedId,
        if (nextChronicleId > 1) 'nextChronicleId': nextChronicleId,
        if (lastDecisionDate.isNotEmpty) 'lastDecisionDate': lastDecisionDate,
        if (lastCutsceneDate.isNotEmpty) 'lastCutsceneDate': lastCutsceneDate,
        if (lastArcStartDate.isNotEmpty) 'lastArcStartDate': lastArcStartDate,
        if (lastArcBeatDate.isNotEmpty) 'lastArcBeatDate': lastArcBeatDate,
        if (lastWorldPulseDate.isNotEmpty) 'lastWorldPulseDate': lastWorldPulseDate,
      };
}

int? _daysBetween(String from, String to) {
  final a = DateTime.tryParse(from);
  final b = DateTime.tryParse(to);
  if (a == null || b == null) return null;
  return DateTime(b.year, b.month, b.day).difference(DateTime(a.year, a.month, a.day)).inDays;
}

/// Безопасное расстояние между датами в днях (для движков истории).
int storyDaysBetween(String from, String to) => _daysBetween(from, to) ?? 0;

/// Ограничение значения целым диапазоном.
int storyClampInt(int value, int low, int high) => value < low ? low : (value > high ? high : value);

/// Максимум из двух чисел (локальный помощник без dart:math в вызывающих файлах).
int storyMaxInt(int a, int b) => max(a, b);
