import 'dart:math';

import '../contract/player_talks.dart' show formatEuroShort;
import '../engine/board_engine.dart';
import '../engine/cup_engine.dart';
import '../engine/european_cup_engine.dart';
import '../engine/trophy_engine.dart';
import '../match/match_engine.dart' show MatchReport;
import '../models/career_state.dart';
import '../models/club_event.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player_career.dart' show CareerMode;
import '../transfer/transfer_calendar.dart';
import 'event_library.dart';
import 'player_goals.dart';
import 'relations.dart';
import 'scenarios.dart';
import 'story_arcs.dart';
import 'story_context.dart';
import 'story_models.dart';
import 'world_pulse.dart';

/// Бюджет внимания: сколько историй и решений получает игрок за период.
class StoryBudget {
  const StoryBudget({
    required this.maxActiveArcs,
    required this.arcGapDays,
    required this.decisionGapDays,
    required this.decisionsPerMonth,
    required this.cutsceneGapDays,
    required this.newsPerDay,
    required this.quietDays,
  });

  final int maxActiveArcs;
  final int arcGapDays;
  final int decisionGapDays;
  final int decisionsPerMonth;
  final int cutsceneGapDays;
  final int newsPerDay;
  final int quietDays;
}

/// Режиссёр историй: двигает арки и цепочки, выбирает свободные события,
/// применяет эффекты и наполняет очередь кат-сцен и хронику.
class StoryEngine {
  const StoryEngine._();

  static const int maxDecisionQueue = 4;

  // ─────────────────────────── ПУБЛИЧНЫЙ API ───────────────────────────

  static StoryBudget budgetFor(CareerState state) {
    switch (state.eventDensity) {
      case 'calm':
        return const StoryBudget(
          maxActiveArcs: 2,
          arcGapDays: 21,
          decisionGapDays: 14,
          decisionsPerMonth: 2,
          cutsceneGapDays: 14,
          newsPerDay: 1,
          quietDays: 2,
        );
      case 'dramatic':
        return const StoryBudget(
          maxActiveArcs: 4,
          arcGapDays: 10,
          decisionGapDays: 4,
          decisionsPerMonth: 5,
          cutsceneGapDays: 4,
          newsPerDay: 2,
          quietDays: 0,
        );
      default:
        return const StoryBudget(
          maxActiveArcs: 3,
          arcGapDays: 14,
          decisionGapDays: 6,
          decisionsPerMonth: 3,
          cutsceneGapDays: 7,
          newsPerDay: 2,
          quietDays: 1,
        );
    }
  }

  static bool isStoryTemplate(String templateId) => EventLibrary.has(templateId);

  /// Приоритет шаблона (для истечения решений): 3 — ключевые не протухают.
  static int priorityOfTemplate(String templateId) => EventLibrary.byId(templateId)?.priority ?? 1;

  /// Вызывается в конце игрового дня после старых клубных событий.
  static void processDay(GameData data, CareerState state, DateTime date) {
    if (state.clubId.isNotEmpty && !state.careerOver) {
      RelationsEngine.ensure(data, state);
      RelationsEngine.onDay(data, state, date);
      final goalUpdates = PlayerGoalsEngine.refresh(data, state, date);
      final ctx = StoryContext(data: data, state: state, date: date);
      _handleGoalUpdates(ctx, goalUpdates);
      _processCues(ctx);
      _processChains(ctx);
      _processArcs(ctx);
      _chooseFreeEvents(ctx);
      // Челлендж «Сценарий недели» (если карьера создана из челленджа).
      ChallengeEngine.processDay(data, state, date);
    }
    // Мир живёт и без клуба пользователя: тренеры, владельцы, трансферы.
    WorldPulseEngine.processDay(data, state, date);
  }

  /// Вызывается после матча пользователя (статистика и эффекты уже применены).
  static void onUserMatch(GameData data, CareerState state, MatchReport report, DateTime date) {
    if (state.clubId.isEmpty || state.careerOver) return;
    RelationsEngine.ensure(data, state);
    RelationsEngine.onUserMatch(data, state, report);
    final updates = PlayerGoalsEngine.onMatch(data, state, date);
    if (updates.isNotEmpty) {
      final ctx = StoryContext(data: data, state: state, date: date);
      _handleGoalUpdates(ctx, updates);
    }
  }

  /// Старт новой карьеры: приветственная кат-сцена и первая запись хроники.
  static void onCareerStart(GameData data, CareerState state, DateTime date) {
    if (state.clubId.isEmpty) return;
    final club = data.clubById(state.clubId);
    enqueueCutscene(
      state,
      'season_kickoff',
      params: {
        'clubId': state.clubId,
        'clubName': club?.name ?? 'Клуб',
        'season': state.season,
        'objective': state.objectiveText,
        'title': 'Старт сезона ${state.season}',
      },
      priority: 2,
      source: 'season',
      date: date,
      onceKey: 'kickoff:${state.season}',
    );
    state.addChronicle(
      kind: 'club',
      title: 'Начало карьеры в ${club?.name ?? 'клубе'}',
      text: '${state.coachName} возглавил ${club?.name ?? 'клуб'}. Цель сезона — ${state.objectiveText.toLowerCase()}.',
      weight: 2,
      date: date,
    );
  }

  /// Старт нового сезона: трофеи, повышение/понижение, награды, чистка арок.
  static void onSeasonStart(
    GameData data,
    CareerState state, {
    required String previousClubId,
    required DateTime date,
    String? previousLeagueId,
  }) {
    // Завершаем незакрытые арки прошлого сезона.
    for (final arc in state.story.activeArcs.toList()) {
      final def = StoryArcLibrary.byId(arc.arcId);
      _completeArc(state, arc, def: def, outcome: arc.outcome, date: date);
    }
    state.playerGoals.clear();
    if (previousClubId.isEmpty) return;

    final archive = state.seasonHistory.isEmpty ? null : state.seasonHistory.last;
    final club = data.clubById(previousClubId);
    if (archive != null) {
      // Трофеи.
      for (final entry in archive.competitions.entries) {
        if (entry.value.winnerClubId != previousClubId) continue;
        final name = _competitionName(data, entry.key);
        state.addChronicle(
          kind: 'trophy',
          title: '$name: золото!',
          text: '${club?.name ?? 'Клуб'} выигрывает $name в сезоне ${archive.season}.',
          weight: 3,
          clubId: previousClubId,
          competitionId: entry.key,
          date: date,
          season: archive.season,
        );
        enqueueCutscene(
          state,
          'trophy_lift',
          params: {
            'clubId': previousClubId,
            'competitionId': entry.key,
            'competitionName': name,
            'season': archive.season,
            'clubName': club?.name ?? 'Клуб',
          },
          priority: 3,
          source: 'trophy:${entry.key}:${archive.season}',
          date: date,
          onceKey: 'trophy:${archive.season}:${entry.key}',
        );
      }
      // Награды сезона.
      final awards = archive.awards;
      final awardClubIds = {
        if (awards.playerOfSeasonClubId != null) awards.playerOfSeasonClubId!,
        if (awards.topScorerClubId != null) awards.topScorerClubId!,
        if (awards.youngPlayerClubId != null) awards.youngPlayerClubId!,
      };
      if (awardClubIds.contains(previousClubId)) {
        enqueueCutscene(
          state,
          'award_gala',
          params: {
            'clubId': previousClubId,
            'season': archive.season,
            'playerOfSeason': awards.playerOfSeasonName,
            'topScorer': awards.topScorerName,
            'topScorerGoals': '${awards.topScorerGoals}',
            'youngPlayer': awards.youngPlayerName,
          },
          priority: 2,
          source: 'awards:${archive.season}',
          date: date,
          onceKey: 'awards:${archive.season}',
        );
      }
    }

    // Повышение / понижение.
    final oldLeague = previousLeagueId == null ? null : data.leagueById(previousLeagueId);
    final newLeagueId = data.clubById(previousClubId)?.leagueId;
    final newLeague = newLeagueId == null ? null : data.leagueById(newLeagueId);
    if (oldLeague != null && newLeague != null && oldLeague.id != newLeague.id) {
      if (newLeague.tier < oldLeague.tier) {
        state.addChronicle(
          kind: 'promotion',
          title: 'Выход в ${newLeague.name}',
          text: '${club?.name ?? 'Клуб'} повышается в классе: сезон ${state.season} пройдёт в ${newLeague.name}.',
          weight: 3,
          clubId: previousClubId,
          date: date,
        );
        enqueueCutscene(
          state,
          'promotion_parade',
          params: {
            'clubId': previousClubId,
            'clubName': club?.name ?? 'Клуб',
            'leagueName': newLeague.name,
            'season': state.season,
          },
          priority: 3,
          source: 'promotion:${state.season}',
          date: date,
          onceKey: 'promotion:${state.season}',
        );
      } else if (newLeague.tier > oldLeague.tier) {
        state.addChronicle(
          kind: 'relegation',
          title: 'Понижение в ${newLeague.name}',
          text: '${club?.name ?? 'Клуб'} понижается в классе: сезон ${state.season} пройдёт в ${newLeague.name}.',
          weight: 3,
          clubId: previousClubId,
          date: date,
        );
      }
    }

    state.addChronicle(
      kind: 'season',
      title: 'Старт сезона ${state.season}',
      text: 'Новый сезон открывает новые возможности. Цель совета: ${state.objectiveText.toLowerCase()}.',
      weight: 1,
      date: date,
    );
  }

  /// Включить кат-сцену в очередь. Возвращает созданный запрос или null,
  /// если сцена уже в очереди / не прошла бюджет или ключ `onceKey`.
  static CutsceneCue? enqueueCutscene(
    CareerState state,
    String sceneId, {
    Map<String, String> params = const {},
    int priority = 1,
    String source = '',
    String? followUpEventId,
    DateTime? date,
    String? onceKey,
  }) {
    if (sceneId.isEmpty) return null;
    final today = isoDate(date ?? state.date);
    if (onceKey != null) {
      final key = 'cue_once:$onceKey';
      if (state.story.hasMemory(key)) return null;
      state.story.remember(key, today);
    }
    for (final cue in state.story.cues) {
      if (cue.sceneId == sceneId && _sameCueIdentity(cue.params, params)) return null;
    }
    final effectivePriority = priority.clamp(1, 3);
    if (effectivePriority < 3) {
      final budget = budgetFor(state);
      final last = state.story.lastCutsceneDate;
      if (last.isNotEmpty) {
        final lastPriority = state.story.counters['last_cutscene_priority'] ?? 1;
        if (lastPriority < 3 && storyDaysBetween(last, today) < budget.cutsceneGapDays) {
          return null;
        }
      }
    }
    final cue = CutsceneCue(
      id: 'cue:${state.story.nextCueId++}',
      sceneId: sceneId,
      params: Map<String, String>.unmodifiable(params),
      priority: effectivePriority,
      source: source,
      createdAt: today,
      followUpEventId: followUpEventId,
    );
    state.story.addCue(cue);
    state.story.lastCutsceneDate = today;
    state.story.counters['last_cutscene_priority'] = effectivePriority;
    state.story.counters['cues_total'] = (state.story.counters['cues_total'] ?? 0) + 1;
    return cue;
  }

  /// Забирает запрос кат-сцены из очереди (UI вызывает после показа/пропуска).
  static CutsceneCue? takeCue(CareerState state, String cueId) {
    final index = state.story.cues.indexWhere((cue) => cue.id == cueId);
    if (index < 0) return null;
    final cue = state.story.cues.removeAt(index);
    cue.seen = true;
    return cue;
  }

  /// Применяет выбор игрока в событии нового поколения.
  /// Возвращает список применённых эффектов (подписи) или null, если шаблон
  /// не из новой библиотеки (тогда работает старый обработчик).
  static List<String>? applyChoice(
    GameData data,
    CareerState state,
    ClubEvent event,
    String choiceId,
    DateTime date,
  ) {
    final template = EventLibrary.byId(event.templateId);
    if (template == null) return null;
    final ctx = StoryContext(data: data, state: state, date: date);
    final actorId = event.targetPlayerId ?? ctx.actor(template.actorKey);
    final secondId = ctx.actor(template.secondActorKey);
    final labels = <String>[];
    if (choiceId != 'ignore') {
      StoryChoiceDef? choice;
      for (final item in template.choices) {
        if (item.id == choiceId) choice = item;
      }
      if (choice != null) {
        labels.addAll(applyEffectsToState(ctx, template, choice.effects, actorId, secondId));
        final chainId = choice.followUpChainId;
        if (chainId != null && chainId.isNotEmpty) {
          _startChain(ctx, chainId, targetPlayerId: actorId, otherPlayerId: secondId, delayDays: 0);
        }
      }
    }
    return labels;
  }

  /// Хук после разрешения любого решения: продвигает арки, цепочки и хронику.
  static void onDecisionResolved(
    GameData data,
    CareerState state,
    ClubEvent event,
    String choiceId,
    DateTime date,
  ) {
    final template = EventLibrary.byId(event.templateId);
    // Арки: отмечаем, что бит разрешён.
    for (final arc in state.story.activeArcs) {
      if (arc.beatEventId == event.id) {
        arc.beatResolved = true;
        arc.flags['choice'] = choiceId;
      }
    }
    if (template == null) return;
    // Цепочки.
    final chainId = template.chainId;
    if (chainId != null) {
      final chain = state.story.chains[chainId];
      if (chain != null && chain.step == template.chainStep) {
        final nextStep = chain.step + 1;
        if (nextStep >= EventLibrary.chainLength(chainId)) {
          state.story.chains.remove(chainId);
        } else {
          chain.step = nextStep;
          chain.nextDate = isoDate(date.add(Duration(days: template.followUpDays)));
          chain.flags['last_choice'] = choiceId;
        }
      }
    }
    // Хроника заметных решений.
    if (template.priority >= 2) {
      String reaction = '';
      for (final choice in event.choices) {
        if (choice.id == choiceId) reaction = choice.reaction;
      }
      state.addChronicle(
        kind: 'event',
        title: event.title,
        text: reaction.isEmpty ? event.body : reaction,
        weight: template.priority >= 3 ? 3 : 2,
        playerId: event.targetPlayerId,
        date: date,
      );
    }
  }

  /// Применение декларативных эффектов (используется также событиями-новостями).
  static List<String> applyEffectsToState(
    StoryContext ctx,
    EventTemplateDef template,
    List<StoryEffect> effects,
    String? actorId,
    String? secondId,
  ) {
    final labels = <String>[];
    for (final effect in effects) {
      final label = _applyEffect(ctx, template, effect, actorId, secondId);
      if (label.isNotEmpty) labels.add(label);
    }
    return labels;
  }

  // ─────────────────────────── ВЫБОР СОБЫТИЙ ───────────────────────────

  static void _chooseFreeEvents(StoryContext ctx) {
    final state = ctx.state;
    final budget = budgetFor(state);
    final rng = Random(stableHash('story_events|${state.careerSeed}|${ctx.today}|${state.clubEvents.nextEventId}'));

    // Новости (не блокируют).
    final newsKey = 'news_day_date';
    if ((state.story.counters[newsKey] ?? 0) != _dayNumber(ctx.date)) {
      state.story.counters[newsKey] = _dayNumber(ctx.date);
      state.story.counters['news_day'] = 0;
    }
    var newsToday = state.story.counters['news_day'] ?? 0;
    final picked = <String>{};
    while (newsToday < budget.newsPerDay) {
      final candidates = <EventTemplateDef>[
        for (final template in EventLibrary.freeByDelivery(StoryDelivery.news))
          if (_eligible(ctx, template, picked)) template,
      ];
      if (candidates.isEmpty) break;
      final template = _weightedPick(candidates, rng);
      if (template == null) break;
      _fireNewsEvent(ctx, template);
      picked.add(template.id);
      newsToday++;
      state.story.counters['news_day'] = newsToday;
    }

    // Одно свободное решение в день, если позволяет бюджет внимания.
    final decisions = <EventTemplateDef>[
      for (final template in EventLibrary.freeByDelivery(StoryDelivery.decision))
        if (_eligible(ctx, template, const <String>{})) template,
    ];
    // Факты бюджета считаем один раз на день (иначе каждый кандидат заново
    // перебирал бы историю событий).
    final thisMonth = _decisionsThisMonth(state, ctx.date);
    final lastDecision = _lastDecisionDate(state);
    final allowed = <EventTemplateDef>[
      for (final template in decisions)
        if (_decisionBudgetAllows(
          ctx,
          budget,
          template.priority,
          thisMonth: thisMonth,
          lastDecision: lastDecision,
        ))
          template,
    ];
    if (allowed.isNotEmpty) {
      final template = _weightedPick(allowed, rng);
      if (template != null) {
        _createDecision(ctx, template);
      }
    }
  }

  static bool _eligible(StoryContext ctx, EventTemplateDef template, Set<String> exclude) {
    if (exclude.contains(template.id)) return false;
    if (!ctx.eval(template.requires)) return false;
    if (template.actorKey != null && ctx.actor(template.actorKey) == null) return false;
    if (template.secondActorKey != null && ctx.actor(template.secondActorKey) == null) return false;
    final state = ctx.state;
    if (state.clubEvents.cooldownActive(template.id, ctx.today, template.cooldownDays)) return false;
    if (template.maxPerCareer > 0 && state.story.eventCount(template.id) >= template.maxPerCareer) {
      return false;
    }
    return true;
  }

  static EventTemplateDef? _weightedPick(List<EventTemplateDef> candidates, Random rng) {
    if (candidates.isEmpty) return null;
    final total = candidates.fold<double>(0, (sum, item) => sum + max(0.01, item.weight));
    var roll = rng.nextDouble() * total;
    for (final item in candidates) {
      roll -= max(0.01, item.weight);
      if (roll <= 0) return item;
    }
    return candidates.last;
  }

  static int _decisionsThisMonth(CareerState state, DateTime date) {
    final prefix = '${date.year}-${date.month.toString().padLeft(2, '0')}';
    var count = 0;
    for (final record in state.clubEvents.history) {
      if (record.delivery == ClubEventDelivery.inboxChoice && record.date.startsWith(prefix)) {
        count++;
      }
    }
    return count;
  }

  static String? _lastDecisionDate(CareerState state) {
    String? latest = state.story.lastDecisionDate.isNotEmpty ? state.story.lastDecisionDate : null;
    for (final record in state.clubEvents.history) {
      if (record.delivery != ClubEventDelivery.inboxChoice || record.date.isEmpty) continue;
      if (latest == null || record.date.compareTo(latest) > 0) latest = record.date;
    }
    final active = state.clubEvents.activeEvent;
    if (active != null && active.delivery == ClubEventDelivery.inboxChoice) {
      if (latest == null || active.date.compareTo(latest) > 0) latest = active.date;
    }
    for (final pending in state.clubEvents.pending) {
      if (pending.delivery != ClubEventDelivery.inboxChoice) continue;
      if (latest == null || pending.date.compareTo(latest) > 0) latest = pending.date;
    }
    return latest;
  }

  static bool _decisionBudgetAllows(
    StoryContext ctx,
    StoryBudget budget,
    int priority, {
    bool force = false,
    int? thisMonth,
    String? lastDecision,
  }) {
    final state = ctx.state;
    if (state.clubEvents.decisionCount >= maxDecisionQueue) return false;
    if (priority >= 3) return true;
    // Первые 10 дней сезона — без выбора: старт карьеры и нового сезона
    // не должен прерываться решением в первый же день.
    if (ctx.flags['season_start'] == true) return false;
    if (force) return true;
    final monthCount = thisMonth ?? _decisionsThisMonth(state, ctx.date);
    if (monthCount >= budget.decisionsPerMonth) return false;
    final last = lastDecision ?? _lastDecisionDate(state);
    if (last != null && last.isNotEmpty) {
      final gap = storyDaysBetween(last, ctx.today);
      if (gap < budget.decisionGapDays) return false;
    }
    // Тихий день после «громкого» (катсцены вчера).
    if (budget.quietDays > 0 && state.story.lastCutsceneDate.isNotEmpty) {
      final sinceCutscene = storyDaysBetween(state.story.lastCutsceneDate, ctx.today);
      if (sinceCutscene < budget.quietDays) return false;
    }
    return true;
  }

  static ClubEvent _createDecision(
    StoryContext ctx,
    EventTemplateDef template, {
    String? actorOverride,
    String? secondOverride,
    String? arcId,
  }) {
    final state = ctx.state;
    final today = ctx.today;
    final actorId = actorOverride ?? ctx.actor(template.actorKey);
    final secondId = secondOverride ?? ctx.actor(template.secondActorKey);
    final slots = _slotsFor(ctx, actorId, secondId);
    final eventId = 'club_event:${state.clubEvents.nextEventId++}';
    final choices = <ClubEventChoice>[
      for (final choice in template.choices)
        ClubEventChoice(
          id: choice.id,
          label: _fill(choice.label, slots),
          description: _fill(choice.description, slots),
          reaction: _fill(choice.reaction, slots),
          effectHints: [
            for (final effect in choice.effects)
              if (_describeEffect(ctx, effect, actorId, secondId, slots).isNotEmpty)
                _describeEffect(ctx, effect, actorId, secondId, slots),
          ],
        ),
    ];
    if (!choices.any((choice) => choice.id == 'ignore')) {
      choices.add(const ClubEventChoice(
        id: 'ignore',
        label: 'Оставить без ответа',
        description: 'Не вмешиваться — событие останется без последствий.',
        reaction: 'Вы решили не вмешиваться. Ситуация осталась без ответа.',
      ));
    }
    final title = _fill(template.title, slots);
    final body = _fill(template.body, slots);
    final event = ClubEvent(
      id: eventId,
      templateId: template.id,
      date: today,
      category: template.category,
      delivery: ClubEventDelivery.inboxChoice,
      title: title,
      body: body,
      choices: List<ClubEventChoice>.unmodifiable(choices),
      targetPlayerId: actorId,
      opponentClubId: template.category == 'derby' || template.category == 'competition'
          ? ctx.nextOpponentId
          : null,
      fixtureId: template.category == 'derby' || template.category == 'competition'
          ? ctx.nextFixtureId
          : null,
      requiresAction: true,
    );
    state.clubEvents.enqueueDecision(event);
    state.clubEvents.markSeen(template.id, today);
    state.clubEvents.addRecord(ClubEventRecord(
      eventId: eventId,
      templateId: template.id,
      date: today,
      delivery: ClubEventDelivery.inboxChoice,
      headline: title,
    ));
    state.addInboxMessage(
      category: template.category,
      title: title,
      body: body,
      requiresAction: true,
      actionType: 'event',
      targetId: eventId,
      date: ctx.date,
    );
    state.story.incrementEventCount(template.id);
    state.story.lastDecisionDate = today;
    state.story.counters['decisions_total'] = (state.story.counters['decisions_total'] ?? 0) + 1;
    final autoChain = template.followUpChainId;
    if (autoChain != null && autoChain.isNotEmpty) {
      _startChain(
        ctx,
        autoChain,
        targetPlayerId: actorId,
        otherPlayerId: secondId,
        delayDays: template.followUpDays,
      );
    }
    if (template.newsPreview) {
      state.addArticle(
        category: template.category,
        headline: title,
        body: body,
        outletId: template.outletId,
        relatedClubIds: [state.clubId],
        relatedPlayerIds: [if (actorId != null) actorId],
        date: ctx.date,
        importance: 2,
        tone: template.tone,
        storyId: 'story:${template.id}:$today',
      );
    }
    return event;
  }

  static String _fireNewsEvent(
    StoryContext ctx,
    EventTemplateDef template, {
    String? actorOverride,
    String? secondOverride,
  }) {
    final state = ctx.state;
    final today = ctx.today;
    final actorId = actorOverride ?? ctx.actor(template.actorKey);
    final secondId = secondOverride ?? ctx.actor(template.secondActorKey);
    final slots = _slotsFor(ctx, actorId, secondId);
    final title = _fill(template.title, slots);
    final body = _fill(template.body, slots);
    state.addArticle(
      category: template.category,
      headline: title,
      body: body,
      outletId: template.outletId,
      tone: template.tone,
      importance: template.importance,
      isRumor: template.isRumor,
      relatedClubIds: [state.clubId],
      relatedPlayerIds: [if (actorId != null) actorId],
      date: ctx.date,
      storyId: 'story:${template.id}:$today',
    );
    // Новостные события нового поколения не пишутся в историю клубных
    // событий: она нужна для кулдаунов, бюджета решений и памяти прессы,
    // а новости и так хранятся в ленте и учитываются счётчиком дня.
    final eventId = 'club_event:${state.clubEvents.nextEventId++}';
    state.clubEvents.markSeen(template.id, today);
    state.story.incrementEventCount(template.id);
    applyEffectsToState(ctx, template, template.effects, actorId, secondId);
    final chainId = template.followUpChainId;
    if (chainId != null && chainId.isNotEmpty) {
      _startChain(
        ctx,
        chainId,
        targetPlayerId: actorId,
        otherPlayerId: secondId,
        delayDays: template.followUpDays,
      );
    }
    return eventId;
  }

  // ─────────────────────────── ЭФФЕКТЫ ───────────────────────────

  static String _signed(int value) => value >= 0 ? '+$value' : '$value';

  static String _nameOf(StoryContext ctx, String? playerId, String fallback) {
    if (playerId == null) return fallback;
    final player = ctx.data.playerById(playerId);
    if (player == null) return fallback;
    final short = player.shortName.trim();
    if (short.isNotEmpty) return short;
    return player.name.isNotEmpty ? player.name : fallback;
  }

  static String _targetPlayerId(StoryEffect effect, String? actorId, String? secondId) {
    switch (effect.target) {
      case 'player2':
        return secondId ?? '';
      case 'actor':
        return actorId ?? '';
      default:
        return actorId ?? '';
    }
  }

  static String _describeEffect(
    StoryContext ctx,
    StoryEffect effect,
    String? actorId,
    String? secondId,
    Map<String, String> slots,
  ) {
    if (effect.label.isNotEmpty) return effect.label;
    final value = effect.value.round();
    final name = _nameOf(ctx, _targetPlayerId(effect, actorId, secondId), 'игрок');
    switch (effect.kind) {
      case StoryEffectKind.morale:
        return effect.target == 'squad' || effect.target == 'all'
            ? 'Мораль команды: ${_signed(value)}'
            : 'Мораль $name: ${_signed(value)}';
      case StoryEffectKind.form:
        return effect.target == 'squad' || effect.target == 'all'
            ? 'Форма команды: ${_signed(value)}'
            : 'Форма $name: ${_signed(value)}';
      case StoryEffectKind.fitness:
        return effect.target == 'squad' || effect.target == 'all'
            ? 'Свежесть команды: ${_signed(value)}'
            : 'Свежесть $name: ${_signed(value)}';
      case StoryEffectKind.trust:
        return effect.target == 'squad' || effect.target == 'all'
            ? 'Доверие команды: ${_signed(value)}'
            : 'Доверие $name: ${_signed(value)}';
      case StoryEffectKind.bond:
        return 'Отношения ${_nameOf(ctx, actorId, 'игрока')} и ${_nameOf(ctx, secondId, 'партнёра')}: ${_signed(value)}';
      case StoryEffectKind.board:
        return 'Доверие совета: ${_signed(value)}';
      case StoryEffectKind.fans:
        return 'Настроение болельщиков: ${_signed(value)}';
      case StoryEffectKind.media:
        return 'Медиа-давление: ${_signed(value)}';
      case StoryEffectKind.budget:
        return 'Трансферный бюджет: ${formatEuroShort(value)}';
      case StoryEffectKind.reputation:
        return 'Репутация клуба: ${_signed(value)}';
      case StoryEffectKind.goalProgress:
        return 'Цель $name: ${_signed(value)}%';
      default:
        return '';
    }
  }

  static String _applyEffect(
    StoryContext ctx,
    EventTemplateDef template,
    StoryEffect effect,
    String? actorId,
    String? secondId,
  ) {
    final data = ctx.data;
    final state = ctx.state;
    final date = ctx.date;
    final value = effect.value;
    final intValue = value.round();
    final target = effect.target;
    final isSquad = target == 'squad' || target == 'all';

    switch (effect.kind) {
      case StoryEffectKind.morale:
        if (isSquad) {
          for (final id in RelationsEngine.squadIds(data, state)) {
            state.players[id]?.addMorale(value);
          }
          return 'Мораль команды: ${_signed(intValue)}';
        }
        final id = _targetPlayerId(effect, actorId, secondId);
        final ps = state.players[id];
        if (ps == null) return '';
        ps.addMorale(value);
        return 'Мораль ${_nameOf(ctx, id, 'игрока')}: ${_signed(intValue)}';

      case StoryEffectKind.form:
        if (isSquad) {
          for (final sid in RelationsEngine.squadIds(data, state)) {
            state.players[sid]?.addForm(value / 100);
          }
          return 'Форма команды: ${_signed(intValue)}';
        }
        final id = _targetPlayerId(effect, actorId, secondId);
        final ps = state.players[id];
        if (ps == null) return '';
        ps.addForm(value / 100);
        return 'Форма ${_nameOf(ctx, id, 'игрока')}: ${_signed(intValue)}';

      case StoryEffectKind.fitness:
        if (isSquad) {
          for (final sid in RelationsEngine.squadIds(data, state)) {
            state.players[sid]?.addFitness(value);
          }
          return 'Свежесть команды: ${_signed(intValue)}';
        }
        final id = _targetPlayerId(effect, actorId, secondId);
        final ps = state.players[id];
        if (ps == null) return '';
        ps.addFitness(value);
        return 'Свежесть ${_nameOf(ctx, id, 'игрока')}: ${_signed(intValue)}';

      case StoryEffectKind.trust:
        if (isSquad) {
          for (final sid in RelationsEngine.squadIds(data, state)) {
            RelationsEngine.addTrust(data, state, sid, value);
          }
          return 'Доверие команды: ${_signed(intValue)}';
        }
        final id = _targetPlayerId(effect, actorId, secondId);
        if (id.isEmpty) return '';
        final applied = RelationsEngine.addTrust(data, state, id, value);
        if (applied == 0) return '';
        return 'Доверие ${_nameOf(ctx, id, 'игрока')}: ${_signed(applied.round())}';

      case StoryEffectKind.bond:
        if (actorId == null || secondId == null) return '';
        final applied = RelationsEngine.addBond(data, state, actorId, secondId, intValue);
        if (applied == 0) return '';
        return 'Отношения ${_nameOf(ctx, actorId, 'игрока')} и ${_nameOf(ctx, secondId, 'партнёра')}: ${_signed(applied)}';

      case StoryEffectKind.board:
        BoardEngine.adjustConfidence(state, intValue, reason: 'Событие: ${template.title}', date: date);
        return 'Доверие совета: ${_signed(intValue)}';

      case StoryEffectKind.fans:
        state.adjustFanMood(intValue);
        return 'Настроение болельщиков: ${_signed(intValue)}';

      case StoryEffectKind.media:
        state.mediaMemory.pressure = (state.mediaMemory.pressure + intValue).clamp(0, 100).toInt();
        return 'Медиа-давление: ${_signed(intValue)}';

      case StoryEffectKind.budget:
        final clubState = state.clubState(state.clubId);
        if (clubState == null) return '';
        clubState.transferBudgetEur = max(0, clubState.transferBudgetEur + intValue);
        return 'Трансферный бюджет: ${formatEuroShort(intValue)}';

      case StoryEffectKind.reputation:
        final current = state.clubReputation[state.clubId] ??
            data.clubById(state.clubId)?.reputation ??
            50;
        state.clubReputation[state.clubId] = (current + intValue).clamp(20, 99).toInt();
        return 'Репутация клуба: ${_signed(intValue)}';

      case StoryEffectKind.goalProgress:
        final id = _targetPlayerId(effect, actorId, secondId);
        final goal = state.playerGoals[id];
        if (goal == null || !goal.isActive) return '';
        goal.progress = (goal.progress + intValue).clamp(0, 99).toInt();
        return 'Цель ${_nameOf(ctx, id, 'игрока')}: ${_signed(intValue)}%';

      default:
        return '';
    }
  }

  static void _handleGoalUpdates(StoryContext ctx, List<PlayerGoalUpdate> updates) {
    final state = ctx.state;
    for (final update in updates) {
      final name = _nameOf(ctx, update.playerId, 'Игрок');
      final title = update.completed ? '$name: цель выполнена' : '$name: цель не достигнута';
      final body = update.completed
          ? '${update.goal.label} — выполнено. Игрок доволен и чувствует поддержку тренера.'
          : '${update.goal.label} — цель осталась невыполненной. Игрок разочарован.';
      state.addArticle(
        category: 'squad',
        headline: title,
        body: body,
        outletId: 'club',
        relatedClubIds: [state.clubId],
        relatedPlayerIds: [update.playerId],
        date: ctx.date,
        importance: 1,
      );
      state.addChronicle(
        kind: 'goal',
        title: title,
        text: body,
        weight: 1,
        playerId: update.playerId,
        date: ctx.date,
      );
      RelationsEngine.addTrust(ctx.data, state, update.playerId, update.completed ? 4 : -4);
    }
  }

  // ─────────────────────────── ЦЕПОЧКИ ───────────────────────────

  static void _startChain(
    StoryContext ctx,
    String chainId, {
    String? targetPlayerId,
    String? otherPlayerId,
    String? otherClubId,
    int delayDays = 0,
  }) {
    final state = ctx.state;
    if (state.story.chains.containsKey(chainId)) return;
    if (EventLibrary.chainStep(chainId, 0) == null) {
      // У цепочки нет шаблонов — ничего не запускаем.
      return;
    }
    if (state.story.chains.length >= StoryDirectorState.maxChains) return;
    state.story.chains[chainId] = EventChainState(
      chainId: chainId,
      step: 0,
      nextDate: isoDate(ctx.date.add(Duration(days: delayDays))),
      targetPlayerId: targetPlayerId,
      otherPlayerId: otherPlayerId,
      otherClubId: otherClubId,
    );
    state.story.counters['chains_started'] = (state.story.counters['chains_started'] ?? 0) + 1;
  }

  static void _processChains(StoryContext ctx) {
    final state = ctx.state;
    final budget = budgetFor(state);
    for (final chain in state.story.chains.values.toList()) {
      if (chain.nextDate.isNotEmpty && chain.nextDate.compareTo(ctx.today) > 0) continue;
      final template = EventLibrary.chainStep(chain.chainId, chain.step);
      if (template == null) {
        state.story.chains.remove(chain.chainId);
        continue;
      }
      if (template.isDecision) {
        if (!_decisionBudgetAllows(ctx, budget, template.priority, force: true)) continue;
        final event = _createDecision(
          ctx,
          template,
          actorOverride: chain.targetPlayerId,
          secondOverride: chain.otherPlayerId,
        );
        // Ждём разрешения решения (см. onDecisionResolved).
        chain.nextDate = '9999-12-31';
        chain.flags['event'] = event.id;
      } else if (template.isNews) {
        _fireNewsEvent(
          ctx,
          template,
          actorOverride: chain.targetPlayerId,
          secondOverride: chain.otherPlayerId,
        );
        _advanceChainAfterAuto(ctx, chain, template);
      } else if (template.isCutscene) {
        final cue = enqueueCutscene(
          state,
          template.sceneId ?? '',
          params: _chainParams(ctx, chain),
          priority: template.priority,
          source: 'chain:${chain.chainId}',
          date: ctx.date,
        );
        if (cue == null && state.story.cues.any((c) => c.sceneId == (template.sceneId ?? ''))) {
          _advanceChainAfterAuto(ctx, chain, template);
        } else if (cue == null) {
          // Не прошла бюджет — попробуем на следующий день.
          continue;
        } else {
          _advanceChainAfterAuto(ctx, chain, template);
        }
      }
    }
  }

  static void _advanceChainAfterAuto(StoryContext ctx, EventChainState chain, EventTemplateDef template) {
    final nextStep = chain.step + 1;
    if (nextStep >= EventLibrary.chainLength(chain.chainId)) {
      ctx.state.story.chains.remove(chain.chainId);
      return;
    }
    chain.step = nextStep;
    chain.nextDate = isoDate(ctx.date.add(Duration(days: template.followUpDays)));
  }

  static Map<String, String> _chainParams(StoryContext ctx, EventChainState chain) {
    return {
      'clubId': ctx.state.clubId,
      if (chain.targetPlayerId != null) 'playerId': chain.targetPlayerId!,
      if (chain.targetPlayerId != null) 'playerName': _nameOf(ctx, chain.targetPlayerId, 'Игрок'),
      if (chain.otherPlayerId != null) 'player2Id': chain.otherPlayerId!,
      if (chain.otherPlayerId != null) 'player2Name': _nameOf(ctx, chain.otherPlayerId, 'Игрок'),
      if (chain.otherClubId != null) 'opponentId': chain.otherClubId!,
    };
  }

  // ─────────────────────────── АРКИ ───────────────────────────

  static void _processArcs(StoryContext ctx) {
    final state = ctx.state;
    final budget = budgetFor(state);
    final today = ctx.today;

    for (final arc in state.story.activeArcs.toList()) {
      final def = StoryArcLibrary.byId(arc.arcId);
      if (def == null) {
        _completeArc(state, arc, def: null, outcome: arc.outcome, date: ctx.date);
        continue;
      }
      final stage = def.stageById(arc.stageId) ?? def.firstStage;
      if (arc.stageId != stage.id) {
        arc.stageId = stage.id;
        arc.stageSince = today;
        arc.beatFired = false;
        arc.beatResolved = false;
        arc.beatEventId = null;
      }
      // Бит стадии.
      if (!arc.beatFired) {
        final fired = _fireStageBeat(ctx, arc, def, stage, budget);
        if (!fired && stage.beatTemplateId == null && stage.cutsceneId == null) {
          arc.beatFired = true;
          arc.beatResolved = true;
        }
      }
      final elapsed = storyDaysBetween(arc.stageSince, today);

      // Завершение по решению последнего бита без advanceOn.
      if (arc.beatResolved && stage.advanceOn.isEmpty && stage.advanceNext == null) {
        // Стадия ждёт таймаута (например, финальный исход арки по календарю).
      }

      // Досрочный переход по условию.
      if (arc.beatResolved && stage.advanceOn.isNotEmpty && _evalArc(ctx, arc, stage.advanceOn)) {
        _enterArcStage(ctx, arc, def, stage.advanceNext, outcome: stage.outcome);
        continue;
      }

      // Таймаут стадии.
      final beatPending = arc.beatEventId != null && state.clubEvents.eventById(arc.beatEventId!) != null;
      if (!beatPending && elapsed >= stage.waitDays) {
        _enterArcStage(ctx, arc, def, stage.timeoutNext, outcome: stage.timeoutOutcome);
        continue;
      }

      // Страховка от зависшей арки.
      if (storyDaysBetween(arc.startedDate, today) > def.maxActiveDays) {
        _completeArc(state, arc, def: def, outcome: arc.outcome, date: ctx.date);
      }
    }

    // Запуск новой арки.
    if (state.story.activeArcs.length >= budget.maxActiveArcs) return;
    if (state.story.activeArcs.isNotEmpty &&
        state.story.lastArcStartDate.isNotEmpty &&
        storyDaysBetween(state.story.lastArcStartDate, today) < budget.arcGapDays) {
      return;
    }
    final usedPlayers = <String>{
      for (final arc in state.story.activeArcs)
        if (arc.targetPlayerId != null) arc.targetPlayerId!,
    };
    final candidates = <StoryArcDef>[];
    for (final def in StoryArcLibrary.all) {
      if (state.story.hasActiveArc(def.id)) continue;
      if (state.story.isArcOnCooldown(def.id, today, def.cooldownDays)) continue;
      if (!ctx.eval(def.requires)) continue;
      final actorId = ctx.actor(def.actorKey);
      if (def.actorKey != null && actorId == null) continue;
      if (def.secondActorKey != null && ctx.actor(def.secondActorKey) == null) continue;
      if (actorId != null && usedPlayers.contains(actorId)) continue;
      candidates.add(def);
    }
    if (candidates.isEmpty) return;
    final rng = Random(stableHash('arc_pick|${state.careerSeed}|$today|${state.story.completedArcs.length}'));
    final total = candidates.fold<double>(0, (sum, def) => sum + max(0.01, def.weight));
    var roll = rng.nextDouble() * total;
    var picked = candidates.last;
    for (final def in candidates) {
      roll -= max(0.01, def.weight);
      if (roll <= 0) {
        picked = def;
        break;
      }
    }
    final arc = StoryArcState(
      arcId: picked.id,
      stageId: picked.firstStage.id,
      startedDate: today,
      stageSince: today,
      targetPlayerId: ctx.actor(picked.actorKey),
      otherClubId: ctx.nextOpponentId,
      otherPlayerId: ctx.actor(picked.secondActorKey),
    );
    arc.flags['title'] = picked.title;
    state.story.activeArcs.add(arc);
    state.story.lastArcStartDate = today;
    state.story.counters['arcs_started'] = (state.story.counters['arcs_started'] ?? 0) + 1;
    _enterArcStage(ctx, arc, picked, picked.firstStage.id, isStart: true);
    state.addChronicle(
      kind: 'arc',
      title: 'Новая история: ${picked.title}',
      text: _fill(
        picked.firstStage.outcome.isNotEmpty
            ? picked.firstStage.outcome
            : 'В клубе начинается новая история — «${picked.title}».',
        _arcSlots(ctx, arc),
      ),
      weight: 2,
      playerId: arc.targetPlayerId,
      arcId: picked.id,
      date: ctx.date,
    );
  }

  static void _enterArcStage(
    StoryContext ctx,
    StoryArcState arc,
    StoryArcDef def,
    String? nextStageId, {
    bool isStart = false,
    String outcome = '',
  }) {
    if (!isStart) {
      if (nextStageId == null) {
        _completeArc(ctx.state, arc, def: def, outcome: outcome, date: ctx.date);
        return;
      }
      final next = def.stageById(nextStageId);
      if (next == null) {
        _completeArc(ctx.state, arc, def: def, outcome: outcome, date: ctx.date);
        return;
      }
      arc.stageId = next.id;
      arc.stageSince = ctx.today;
      arc.beatFired = false;
      arc.beatResolved = false;
      arc.beatEventId = null;
      arc.flags.addAll(next.setsFlags);
      if (next.enterEffects.isNotEmpty) {
        applyEffectsToState(
          ctx,
          EventTemplateDef(
            id: 'arc:${def.id}:${next.id}',
            category: def.category,
            delivery: StoryDelivery.news,
            title: def.title,
            body: '',
          ),
          next.enterEffects,
          arc.targetPlayerId,
          arc.otherPlayerId,
        );
      }
      return;
    }
    final first = def.stageById(arc.stageId) ?? def.firstStage;
    arc.flags.addAll(first.setsFlags);
    if (first.enterEffects.isNotEmpty) {
      applyEffectsToState(
        ctx,
        EventTemplateDef(
          id: 'arc:${def.id}:${first.id}',
          category: def.category,
          delivery: StoryDelivery.news,
          title: def.title,
          body: '',
        ),
        first.enterEffects,
        arc.targetPlayerId,
        arc.otherPlayerId,
      );
    }
  }

  static bool _fireStageBeat(
    StoryContext ctx,
    StoryArcState arc,
    StoryArcDef def,
    ArcStageDef stage,
    StoryBudget budget,
  ) {
    final state = ctx.state;
    final actorId = arc.targetPlayerId ?? ctx.actor(def.actorKey);
    final secondId = arc.otherPlayerId ?? ctx.actor(def.secondActorKey);

    if (stage.cutsceneId != null) {
      final params = _arcParams(ctx, arc, def);
      final existing = state.story.cues.any(
        (cue) => cue.sceneId == stage.cutsceneId && _sameCueIdentity(cue.params, params),
      );
      final cue = existing
          ? null
          : enqueueCutscene(
              state,
              stage.cutsceneId!,
              params: params,
              priority: stage.cutscenePriority,
              source: 'arc:${def.id}',
              date: ctx.date,
            );
      if (cue == null && !existing) return false;
      if (stage.beatTemplateId == null) {
        arc.beatFired = true;
        arc.beatResolved = true;
        state.story.lastArcBeatDate = ctx.today;
        return true;
      }
    }

    final templateId = stage.beatTemplateId;
    if (templateId == null) {
      arc.beatFired = true;
      arc.beatResolved = true;
      return true;
    }
    final template = EventLibrary.byId(templateId);
    if (template == null) {
      arc.beatFired = true;
      arc.beatResolved = true;
      return true;
    }
    if (template.isDecision) {
      if (!_decisionBudgetAllows(ctx, budget, 3, force: true)) return false;
      final event = _createDecision(
        ctx,
        template,
        actorOverride: actorId,
        secondOverride: secondId,
        arcId: def.id,
      );
      arc.beatFired = true;
      arc.beatResolved = false;
      arc.beatEventId = event.id;
      state.story.lastArcBeatDate = ctx.today;
      return true;
    }
    if (template.isNews) {
      _fireNewsEvent(ctx, template, actorOverride: actorId, secondOverride: secondId);
      arc.beatFired = true;
      arc.beatResolved = true;
      state.story.lastArcBeatDate = ctx.today;
      return true;
    }
    if (template.isCutscene) {
      final params = _arcParams(ctx, arc, def);
      final existing = state.story.cues.any(
        (cue) => cue.sceneId == (template.sceneId ?? '') && _sameCueIdentity(cue.params, params),
      );
      final cue = existing
          ? null
          : enqueueCutscene(
              state,
              template.sceneId ?? '',
              params: params,
              priority: template.priority,
              source: 'arc:${def.id}',
              date: ctx.date,
            );
      if (cue == null && !existing) return false;
      arc.beatFired = true;
      arc.beatResolved = true;
      state.story.lastArcBeatDate = ctx.today;
      return true;
    }
    return false;
  }

  static void _completeArc(
    CareerState state,
    StoryArcState arc, {
    StoryArcDef? def,
    String outcome = '',
    required DateTime date,
  }) {
    state.story.activeArcs.remove(arc);
    arc.completed = true;
    arc.outcome = outcome;
    state.story.completedArcs.insert(0, arc);
    if (state.story.completedArcs.length > StoryDirectorState.maxCompletedArcs) {
      state.story.completedArcs.removeRange(
        StoryDirectorState.maxCompletedArcs,
        state.story.completedArcs.length,
      );
    }
    if (state.story.cooldowns.length > StoryDirectorState.maxCooldowns) {
      state.story.cooldowns.remove(state.story.cooldowns.keys.first);
    }
    state.story.cooldowns[arc.arcId] = isoDate(date);
    state.story.counters['arcs_completed'] = (state.story.counters['arcs_completed'] ?? 0) + 1;
    final title = def?.title ?? arc.arcId;
    state.addChronicle(
      kind: 'arc',
      title: 'История завершена: $title',
      text: outcome.isNotEmpty ? outcome : 'История «$title» завершена.',
      weight: 2,
      playerId: arc.targetPlayerId,
      arcId: arc.arcId,
      date: date,
    );
  }

  static bool _evalArc(StoryContext ctx, StoryArcState arc, String condition) {
    for (final raw in condition.split('&')) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      if (part == 'beat_resolved') {
        if (!arc.beatResolved) return false;
        continue;
      }
      if (part.startsWith('days:')) {
        final days = int.tryParse(part.substring(5)) ?? 0;
        if (storyDaysBetween(arc.stageSince, ctx.today) < days) return false;
        continue;
      }
      if (part.startsWith('flag:')) {
        final key = part.substring(5);
        if ((arc.flags[key] ?? '').isEmpty) return false;
        continue;
      }
      if (part.startsWith('!flag:')) {
        final key = part.substring(6);
        if ((arc.flags[key] ?? '').isNotEmpty) return false;
        continue;
      }
      if (!ctx.eval(part)) return false;
    }
    return true;
  }

  static Map<String, String> _arcParams(StoryContext ctx, StoryArcState arc, StoryArcDef def) {
    return {
      'clubId': ctx.state.clubId,
      'clubName': ctx.slots['club'] ?? 'Клуб',
      'arcId': def.id,
      'title': def.title,
      if (arc.targetPlayerId != null) 'playerId': arc.targetPlayerId!,
      if (arc.targetPlayerId != null) 'playerName': _nameOf(ctx, arc.targetPlayerId, 'Игрок'),
      if (arc.otherPlayerId != null) 'player2Id': arc.otherPlayerId!,
      if (arc.otherPlayerId != null) 'player2Name': _nameOf(ctx, arc.otherPlayerId, 'Игрок'),
      if (arc.otherClubId != null) 'opponentId': arc.otherClubId!,
      if (ctx.nextOpponentId != null) 'nextOpponentId': ctx.nextOpponentId!,
      if (ctx.nextOpponentId != null) 'nextOpponentName': ctx.slots['opponent'] ?? 'соперник',
      if (ctx.nextFixtureId != null) 'fixtureId': ctx.nextFixtureId!,
      'season': ctx.state.season,
      'date': ctx.today,
    };
  }

  static Map<String, String> _arcSlots(StoryContext ctx, StoryArcState arc) {
    return {
      ...ctx.slots,
      'player': _nameOf(ctx, arc.targetPlayerId ?? ctx.actor('star'), ctx.slots['player'] ?? 'игрок'),
      'player2': _nameOf(ctx, arc.otherPlayerId ?? ctx.actor('young'), 'молодой игрок'),
      'title': arc.flags['title'] ?? '',
    };
  }

  // ─────────────────────────── ТРИГГЕРЫ КАТ-СЦЕН ───────────────────────────

  static void _processCues(StoryContext ctx) {
    final state = ctx.state;
    if (state.mode == CareerMode.player) {
      _processPlayerCues(ctx);
      return;
    }
    // Подписание игрока (входящий трансфер пользователя).
    for (final record in state.transferHistory) {
      if (record.toClubId != state.clubId) continue;
      if (record.date.isEmpty) continue;
      final gap = storyDaysBetween(record.date, ctx.today);
      if (gap < 0 || gap > 1) continue;
      final key = 'cue_once:signing:${record.id}';
      if (state.story.hasMemory(key)) continue;
      state.story.remember(key, ctx.today);
      final player = ctx.data.playerById(record.playerId);
      enqueueCutscene(
        state,
        'signing_presentation',
        params: {
          'clubId': state.clubId,
          'clubName': ctx.slots['club'] ?? 'Клуб',
          'playerId': record.playerId,
          'playerName': player?.name ?? 'Новичок',
          'position': player?.primaryPosition ?? '',
          'overall': '${player?.overall ?? 0}',
          'fee': record.feeEur > 0
              ? formatEuroShort(record.feeEur)
              : (record.isLoan ? 'аренда' : 'свободный агент'),
          'years': '${record.years}',
          'number': '${player?.squadNumber ?? 0}',
        },
        priority: 2,
        source: 'transfer:${record.id}',
        date: ctx.date,
      );
    }

    // Возвращение после тяжёлой травмы.
    final squad = RelationsEngine.squadIds(ctx.data, state);
    for (final id in squad) {
      final ps = state.players[id];
      if (ps == null) continue;
      final raw = ps.injuryReturnDate;
      if (raw == null || raw.isEmpty) continue;
      if (storyDaysBetween(raw, ctx.today) != 0) continue;
      if (ps.injuryTotalWeeks < 4) continue;
      final key = 'cue_once:comeback:$id:${ps.injuryReturnDate}';
      if (state.story.hasMemory(key)) continue;
      state.story.remember(key, ctx.today);
      enqueueCutscene(
        state,
        'injury_comeback',
        params: {
          'clubId': state.clubId,
          'clubName': ctx.slots['club'] ?? 'Клуб',
          'playerId': id,
          'playerName': _nameOf(ctx, id, 'Игрок'),
          'weeks': '${ps.injuryTotalWeeks}',
        },
        priority: 1,
        source: 'medical:$id',
        date: ctx.date,
      );
    }

    // Дебют молодого игрока в основе.
    for (final id in squad) {
      final ps = state.players[id];
      final player = ctx.data.playerById(id);
      if (ps == null || player == null) continue;
      if (ps.appearances != 1 || player.age > 21) continue;
      final key = 'cue_once:debut:$id';
      if (state.story.hasMemory(key)) continue;
      state.story.remember(key, ctx.today);
      enqueueCutscene(
        state,
        'academy_debut',
        params: {
          'clubId': state.clubId,
          'clubName': ctx.slots['club'] ?? 'Клуб',
          'playerId': id,
          'playerName': player.name,
          'age': '${player.age}',
          'position': player.primaryPosition,
        },
        priority: 2,
        source: 'debut:$id',
        date: ctx.date,
      );
    }

    // Закрытие трансферного окна, если пользователь был активен на рынке.
    final windowKey = TransferCalendar.closedWindowKey(ctx.date);
    if (windowKey != null) {
      final active =
          _windowActiveFor(ctx.date, state) ||
          state.transferHistory.any((r) =>
              (r.toClubId == state.clubId || r.fromClubId == state.clubId) &&
              _sameWindow(ctx.date, r.date));
      final key = 'cue_once:deadline:$windowKey';
      if (active && !state.story.hasMemory(key)) {
        state.story.remember(key, ctx.today);
        final deals = state.transferHistory
            .where((r) => (r.toClubId == state.clubId || r.fromClubId == state.clubId) && _sameWindow(ctx.date, r.date))
            .length;
        enqueueCutscene(
          state,
          'deadline_finale',
          params: {
            'clubId': state.clubId,
            'clubName': ctx.slots['club'] ?? 'Клуб',
            'window': windowKey,
            'deals': '$deals',
          },
          priority: 1,
          source: 'window',
          date: ctx.date,
        );
      }
    }

    // Выход из тоннеля накануне большого матча.
    final fixture = _nextFixture(ctx);
    if (fixture != null) {
      final days = storyDaysBetween(ctx.today, fixture.date);
      if (days == 1 && ctx.flags['match_soon'] == true) {
        final isCup =
            CupEngine.competitionForFixture(fixture) != null || EuropeanCupEngine.competitionForFixture(fixture) != null;
        final derby = ctx.flags['derby_next'] == true;
        final bigCup = isCup && _isBigCupFixture(fixture);
        final titleDecider = ctx.flags['title_contender'] == true;
        if (derby || bigCup || titleDecider) {
          enqueueCutscene(
            state,
            'matchday_tunnel',
            params: {
              'clubId': state.clubId,
              'clubName': ctx.slots['club'] ?? 'Клуб',
              'opponentId': ctx.nextOpponentId ?? '',
              'opponentName': ctx.slots['opponent'] ?? 'соперник',
              'competitionId': fixture.leagueId,
              'competitionName': _competitionName(ctx.data, fixture.leagueId),
              'fixtureId': fixture.id,
              'derby': derby ? '1' : '0',
              'season': state.season,
            },
            priority: 1,
            source: 'fixture:${fixture.id}',
            date: ctx.date,
            onceKey: 'tunnel:${fixture.id}',
          );
        }
      }
    }
  }

  static void _processPlayerCues(StoryContext ctx) {
    final state = ctx.state;
    final pc = state.playerCareer;
    if (pc == null) return;
    final playerId = pc.playerId;
    final ps = state.players[playerId];
    if (ps == null) return;
    if (ps.appearances == 1) {
      final key = 'cue_once:player_debut:$playerId';
      if (!state.story.hasMemory(key)) {
        state.story.remember(key, ctx.today);
        final player = ctx.data.playerById(playerId);
        enqueueCutscene(
          state,
          'player_debut',
          params: {
            'clubId': state.clubId,
            'clubName': ctx.slots['club'] ?? 'Клуб',
            'playerId': playerId,
            'playerName': player?.name ?? 'Игрок',
            'number': '${player?.squadNumber ?? 0}',
            'position': player?.primaryPosition ?? '',
          },
          priority: 2,
          source: 'debut:$playerId',
          date: ctx.date,
        );
      }
    }
  }

  static Fixture? _nextFixture(StoryContext ctx) {
    if (ctx.nextFixtureId == null) return null;
    for (final fixture in ctx.data.fixturesOfClub(ctx.state.clubId)) {
      if (fixture.id == ctx.nextFixtureId) return fixture;
    }
    for (final fixture in ctx.state.fixtures) {
      if (fixture.id == ctx.nextFixtureId) return fixture;
    }
    return null;
  }

  static bool _isBigCupFixture(Fixture fixture) {
    final label = fixture.roundLabel.toLowerCase();
    return label.contains('финал') ||
        label.contains('1/2') ||
        label.contains('1/4') ||
        label.contains('1/8') ||
        label.contains('полуфинал') ||
        label.contains('плей-офф');
  }

  static bool _sameWindow(DateTime date, String recordDate) {
    final parsed = DateTime.tryParse(recordDate);
    if (parsed == null) return false;
    final window = TransferCalendar.windowFor(date);
    if (TransferCalendar.windowFor(parsed) != window) return false;
    if (window == TransferWindow.summer) {
      return parsed.year == date.year && parsed.month >= 7 && parsed.month <= 8;
    }
    if (window == TransferWindow.winter) {
      final start = date.month == 1 ? DateTime(date.year, 1, 1) : DateTime(date.year - 1, 1, 1);
      return !parsed.isBefore(start);
    }
    return false;
  }

  static bool _windowActiveFor(DateTime date, CareerState state) {
    // Пользователь совершал сделки в только что закрывшемся окне.
    final window = date.month >= 7 ? TransferWindow.summer : TransferWindow.winter;
    for (final record in state.transferHistory) {
      if (record.toClubId != state.clubId && record.fromClubId != state.clubId) continue;
      final parsed = DateTime.tryParse(record.date);
      if (parsed == null) continue;
      if (window == TransferWindow.summer) {
        final start = DateTime(date.year, 7, 1);
        if (!parsed.isBefore(start) && !parsed.isAfter(DateTime(date.year, 8, 31))) return true;
      } else {
        final start = DateTime(date.year, 1, 1);
        if (!parsed.isBefore(start) && !parsed.isAfter(date)) return true;
      }
    }
    return false;
  }

  static String _competitionName(GameData data, String competitionId) {
    final league = data.leagueById(competitionId);
    if (league != null) return league.name;
    return TrophyEngine.competitionName(data, competitionId);
  }

  // ─────────────────────────── ВСПОМОГАТЕЛЬНОЕ ───────────────────────────

  static int _dayNumber(DateTime date) => date.year * 10000 + date.month * 100 + date.day;

  static Map<String, String> _slotsFor(StoryContext ctx, String? actorId, String? secondId) {
    final slots = Map<String, String>.of(ctx.slots);
    slots['player'] = _nameOf(ctx, actorId ?? ctx.actor('star'), ctx.slots['player'] ?? 'игрок');
    slots['player2'] = _nameOf(ctx, secondId ?? ctx.actor('young'), 'партнёр');
    if (actorId != null) {
      final player = ctx.data.playerById(actorId);
      if (player != null) {
        slots['playerAge'] = '${player.age}';
        slots['playerPosition'] = player.primaryPosition;
        slots['playerOverall'] = '${player.overall}';
      }
    }
    return slots;
  }

  static String _fill(String text, Map<String, String> slots) {
    if (!text.contains('{')) return text;
    return text.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
      final key = match.group(1)!;
      return slots[key] ?? '';
    });
  }

  static bool _sameParams(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  /// Идентичность кат-сцены: сравниваем только ключевые параметры
  /// (клуб, игрок, матч, турнир, соперник, сезон), чтобы одна и та же сцена
  /// из разных источников (арка, авто-триггер, цепочка) не задваивалась.
  static const List<String> _cueIdentityKeys = [
    'clubId',
    'playerId',
    'player2Id',
    'fixtureId',
    'competitionId',
    'opponentId',
    'season',
    'window',
  ];

  static bool _sameCueIdentity(Map<String, String> a, Map<String, String> b) {
    var compared = 0;
    for (final key in _cueIdentityKeys) {
      final va = a[key];
      final vb = b[key];
      if (va == null && vb == null) continue;
      if (va != vb) return false;
      compared++;
    }
    if (compared == 0) {
      // Сцены без ключевых параметров различаем по полному набору.
      return _sameParams(a, b);
    }
    return true;
  }
}
