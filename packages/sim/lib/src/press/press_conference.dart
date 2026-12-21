import 'dart:math';

import '../engine/cup_engine.dart';
import '../engine/european_cup_engine.dart';
import '../engine/league_table.dart';
import '../engine/club_strategy_engine.dart';
import '../engine/team_talk_engine.dart';
import '../match/match_engine.dart';
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../news/news_outlets.dart';
import '../transfer/transfer_calendar.dart';
import 'press_models.dart';
import 'press_question_bank.dart';

/// Пресс-конференция до или после матча: вопросы от разных изданий,
/// контекстные темы, память и уточняющие вопросы.
class PressConference {
  const PressConference({
    required this.title,
    required this.preMatch,
    required this.questions,
    this.id = '',
    this.fixtureId = '',
    this.date = '',
    this.eligiblePlayerIds = const [],
  });

  final String id;
  final String title;
  final bool preMatch;
  final String fixtureId;
  final String date;
  final List<PressQuestion> questions;

  /// Доступные игроки заявки/участники на момент генерации конференции.
  final List<String> eligiblePlayerIds;

  bool get isEmpty => questions.isEmpty;

  static PressConference beforeMatch(GameData data, CareerState state, Fixture fixture) {
    final date = parseIsoDate(fixture.date);
    return _PressConferenceEngine.build(
      data: data,
      state: state,
      fixture: fixture,
      date: date,
      preMatch: true,
    );
  }

  static PressConference afterMatch(GameData data, CareerState state, MatchReport report) {
    final fixture = _findFixture(data, state, report);
    final date = parseIsoDate(fixture?.date ?? isoDate(state.date));
    return _PressConferenceEngine.build(
      data: data,
      state: state,
      fixture: fixture,
      report: report,
      date: date,
      preMatch: false,
    );
  }

  /// Применяет ответ и возвращает реакцию для показа в диалоге.
  /// Оставлен для совместимости; структурированный результат — [applyOutcome].
  static String apply(CareerState state, PressQuestion question, PressAnswer answer) =>
      applyOutcome(state, question, answer).reaction;

  /// Псевдоним [applyOutcome] для единообразия с другими движками.
  static PressOutcome applyDetailed(
    CareerState state,
    PressQuestion question,
    PressAnswer answer, {
    GameData? data,
    Fixture? fixture,
    MatchReport? report,
    bool preMatch = true,
    List<String>? eligiblePlayerIds,
  }) =>
      applyOutcome(
        state,
        question,
        answer,
        data: data,
        fixture: fixture,
        report: report,
        preMatch: preMatch,
        eligiblePlayerIds: eligiblePlayerIds,
      );

  /// Применяет ответ и возвращает структурированный итог: фактические
  /// изменения морали, давления СМИ и обещания.
  static PressOutcome applyOutcome(
    CareerState state,
    PressQuestion question,
    PressAnswer answer, {
    GameData? data,
    Fixture? fixture,
    MatchReport? report,
    bool preMatch = true,
    List<String>? eligiblePlayerIds,
  }) {
    final today = state.isoDateValue;
    final guardKey = 'press:$today:${question.id}';
    final alreadyApplied = question.id.isNotEmpty &&
        (state.talkHistory.contains(guardKey) ||
            state.pressMemory.recentAnswers.any(
              (a) => a.questionId == question.id && a.date == today,
            ));
    if (alreadyApplied) {
      return PressOutcome(
        reaction: answer.reaction,
        tone: answer.tone,
        impression: answer.effectiveImpression,
        targetPlayerId: question.targetPlayerId,
        promiseKey: answer.cancelsPromise ? null : answer.promise,
        cancelsPromise: answer.cancelsPromise,
      );
    }
    if (question.id.isNotEmpty) {
      state.talkHistory.add(guardKey);
      if (state.talkHistory.length > CareerState.maxTalkHistory) {
        state.talkHistory.removeRange(
          0,
          state.talkHistory.length - CareerState.maxTalkHistory,
        );
      }
    }

    final eligibleIds = (eligiblePlayerIds != null && eligiblePlayerIds.isNotEmpty)
        ? [
            for (final id in eligiblePlayerIds)
              if (state.players[id] != null &&
                  state.players[id]!.clubId == state.clubId &&
                  !state.players[id]!.isYouth &&
                  state.players[id]!.isAvailable)
                id,
          ]
        : _eligiblePlayerIds(
            state,
            data: data,
            fixture: fixture,
            report: report,
            preMatch: preMatch,
          );

    final targetId = question.targetPlayerId;
    final targetMoraleBefore =
        targetId == null ? null : state.players[targetId]?.morale;

    // Командный эффект — только для доступных игроков заявки/состава.
    var teamMoraleDelta = 0.0;
    if (answer.teamMoraleDelta != 0 && eligibleIds.isNotEmpty) {
      final before = <String, double>{};
      for (final id in eligibleIds) {
        final ps = state.players[id];
        if (ps == null) continue;
        before[id] = ps.morale;
        ps.addMorale(answer.teamMoraleDelta * 0.5);
      }
      var sum = 0.0;
      var count = 0;
      for (final entry in before.entries) {
        final ps = state.players[entry.key];
        if (ps == null) continue;
        sum += ps.morale - entry.value;
        count++;
      }
      teamMoraleDelta = count == 0 ? 0 : sum / count;
    }

    var targetMoraleDelta = 0.0;
    if (targetId != null && answer.targetMoraleDelta != 0 && eligibleIds.contains(targetId)) {
      final target = state.players[targetId];
      if (target != null) {
        target.addMorale(answer.targetMoraleDelta);
      }
    }
    if (targetId != null && targetMoraleBefore != null) {
      final target = state.players[targetId];
      if (target != null) {
        targetMoraleDelta = target.morale - targetMoraleBefore;
      }
    }

    // Реальное изменение давления СМИ (с учётом ограничения 0–100).
    final pressureBefore = state.mediaMemory.pressure;
    final pressureRaw = PressTones.pressureDelta(answer.tone) + answer.mediaPressureDelta;
    if (pressureRaw != 0) {
      state.mediaMemory.pressure = (pressureBefore + pressureRaw).clamp(0, 100);
    }
    final pressureDelta = state.mediaMemory.pressure - pressureBefore;

    if (answer.cancelsPromise) {
      _cancelActivePromises(state);
    } else if (answer.promise != null && answer.promise!.isNotEmpty) {
      state.pressMemory.rememberPromise(PressPromise(
        date: today,
        key: answer.promise!,
        answerText: answer.text,
        deadline: isoDate(state.date.add(const Duration(days: 28))),
        status: PressPromise.active,
        questionId: question.id,
        answerId: answer.id,
      ));
    }

    final targetName = targetId == null
        ? ''
        : (_playerNameFor(data, state, targetId) ?? '');

    return PressOutcome(
      reaction: answer.reaction,
      teamMoraleDelta: teamMoraleDelta,
      targetMoraleDelta: targetMoraleDelta,
      targetPlayerId: targetId,
      targetPlayerName: targetName,
      mediaPressureDelta: pressureDelta,
      promiseKey: answer.cancelsPromise ? null : answer.promise,
      cancelsPromise: answer.cancelsPromise,
      tone: answer.tone,
      impression: answer.effectiveImpression,
      affectedTeamPlayers: eligibleIds.length,
    );
  }

  static void _cancelActivePromises(CareerState state) {
    for (final promise in state.pressMemory.promises) {
      if (promise.isActive) promise.status = PressPromise.broken;
    }
  }

  static String? _playerNameFor(GameData? data, CareerState state, String? playerId) {
    if (playerId == null || playerId.isEmpty) return null;
    final fromData = data?.playerById(playerId)?.shortName;
    if (fromData != null && fromData.trim().isNotEmpty) return fromData.trim();
    return null;
  }

  static List<String> _eligiblePlayerIds(
    CareerState state, {
    GameData? data,
    Fixture? fixture,
    MatchReport? report,
    bool preMatch = true,
  }) {
    if (data != null) {
      try {
        if (preMatch && fixture != null) {
          final squad = TeamTalkEngine.matchdaySquad(data, state, fixture);
          return [
            for (final entry in state.players.entries)
              if (squad.any((ps) => identical(ps, entry.value))) entry.key,
          ];
        }
        if (!preMatch && report != null) {
          final participants = TeamTalkEngine.matchParticipants(data, state, report);
          return [
            for (final entry in state.players.entries)
              if (participants.any((ps) => identical(ps, entry.value))) entry.key,
          ];
        }
      } catch (_) {
        // Переходим к безопасному резервному варианту.
      }
    }
    return [
      for (final entry in state.players.entries)
        if (entry.value.clubId == state.clubId &&
            entry.value.isAvailable &&
            !entry.value.isYouth)
          entry.key,
    ];
  }

  /// Сохраняет итог конференции: историю, память вопросов/ответов/обещаний
  /// и медийное давление.
  static PressConferenceRecord complete(
    CareerState state,
    PressConference conference,
    List<PressResponseRecord> responses, {
    bool skipped = false,
  }) {
    final date = conference.date.isNotEmpty ? conference.date : state.isoDateValue;
    // Одна и та же конференция (фикстур/дата/тип) не должна применяться дважды:
    // иначе повторно начисляются давление, обещания и история.
    for (final existing in state.pressHistory) {
      if (existing.fixtureId == conference.fixtureId &&
          existing.date == date &&
          existing.preMatch == conference.preMatch &&
          existing.title == conference.title) {
        return existing;
      }
    }
    final parsedDate = parseIsoDate(date);
    final record = PressConferenceRecord(
      id: 'press:${state.nextPressId++}',
      date: date,
      fixtureId: conference.fixtureId,
      preMatch: conference.preMatch,
      title: conference.title,
      responses: List<PressResponseRecord>.unmodifiable(responses),
      skipped: skipped,
    );
    state.pressHistory.insert(0, record);
    if (state.pressHistory.length > CareerState.maxPressHistory) {
      state.pressHistory.removeRange(CareerState.maxPressHistory, state.pressHistory.length);
    }
    _rememberResponses(state, responses, date, parsedDate, recordId: record.id);
    if (skipped) {
      state.mediaMemory.pressure = (state.mediaMemory.pressure + 1).clamp(0, 100);
    }
    return record;
  }

  static void _rememberResponses(
    CareerState state,
    List<PressResponseRecord> responses,
    String date,
    DateTime parsedDate, {
    String recordId = '',
  }) {
    if (responses.isEmpty) return;
    final today = state.isoDateValue;
    var pressureDelta = 0;
    for (final response in responses) {
      final guard = 'press:$date:${response.questionId}';
      final guardToday = 'press:$today:${response.questionId}';
      final alreadyApplied = response.questionId.isNotEmpty &&
          (state.talkHistory.contains(guard) ||
              state.talkHistory.contains(guardToday) ||
              state.pressMemory.recentAnswers.any(
                (a) => a.questionId == response.questionId && a.date == date,
              ));
      if (response.questionId.isNotEmpty) state.pressMemory.rememberQuestion(response.questionId);
      state.pressMemory.rememberTopic(response.topic, parsedDate);
      state.pressMemory.rememberAnswer(PressAnswerMemory(
        date: date,
        topic: response.topic,
        questionId: response.questionId,
        answerText: response.answerText,
        tone: response.tone,
        promise: response.cancelsPromise ? null : response.promise,
      ));
      state.pressMemory.rememberOutlet(
        outletId: response.outletId,
        date: date,
        topic: response.topic,
        tone: response.tone,
        journalistName: response.journalistName,
      );
      if (response.cancelsPromise) {
        _cancelActivePromises(state);
      } else {
        final promise = response.promise;
        if (promise != null && promise.isNotEmpty) {
          state.pressMemory.rememberPromise(PressPromise(
            date: date,
            key: promise,
            answerText: response.answerText,
            deadline: isoDate(parsedDate.add(const Duration(days: 28))),
            status: PressPromise.active,
            conferenceId: recordId,
            questionId: response.questionId,
            answerId: response.answerId,
          ));
        }
      }
      if (!alreadyApplied) {
        pressureDelta += PressTones.pressureDelta(response.tone);
      }
    }
    state.mediaMemory.pressure = (state.mediaMemory.pressure + pressureDelta).clamp(0, 100);
  }

  /// Два-три вероятных направления заголовков по итогам конференции.
  static List<String> probableHeadlines(
    CareerState state,
    PressConference conference,
    List<PressResponseRecord> responses,
  ) {
    if (responses.isEmpty) return const [];
    final lines = <String>[];
    void add(String line) {
      if (line.isEmpty || lines.contains(line)) return;
      if (lines.length < 3) lines.add(line);
    }

    for (final response in responses) {
      if (response.cancelsPromise) {
        add('Тренер снял обещание: «${response.topicLabel}»');
      } else if (response.promise != null && response.promise!.isNotEmpty) {
        add('«${PressPromises.label(response.promise)}»: тренер дал обещание');
      } else {
        switch (response.tone) {
          case PressTones.aggressive:
          case PressTones.blamePlayers:
          case PressTones.blameRefs:
          case PressTones.conflict:
            add('Жёсткий ответ тренера: «${response.topicLabel}»');
            break;
          case PressTones.praisePlayer:
            add('Тренер публично похвалил игрока');
            break;
          case PressTones.evasive:
            add('Пресса осталась без прямого ответа: «${response.topicLabel}»');
            break;
          case PressTones.accountable:
          case PressTones.humble:
            add('Тренер взял ответственность на себя');
            break;
          case PressTones.confident:
            add('Уверенный тон тренера: «${response.topicLabel}»');
            break;
          default:
            add('Спокойный ответ тренера: «${response.topicLabel}»');
        }
      }
    }
    if (lines.length < 2) add('Тренер подвёл итоги пресс-конференции');
    if (lines.length < 2) add('Главные темы дня: «${conference.title}»');
    return lines.take(3).toList(growable: false);
  }

  /// Активные обещания тренера с датой проверки для итогового экрана.
  static List<String> activePromiseLines(CareerState state) => [
        for (final promise in state.pressMemory.activePromises)
          promise.deadline.isEmpty
              ? promise.label
              : '${promise.label} · до ${promise.deadline}',
      ];

  static Fixture? _findFixture(GameData data, CareerState state, MatchReport report) {
    final clubIds = {state.clubId, report.homeClubId, report.awayClubId};
    for (final clubId in clubIds) {
      if (clubId.isEmpty) continue;
      for (final fixture in data.fixturesOfClub(clubId)) {
        if (fixture.id == report.fixtureId) return fixture;
      }
    }
    for (final fixture in state.fixtures) {
      if (fixture.id == report.fixtureId) return fixture;
    }
    return null;
  }
}

class _PressConferenceEngine {
  const _PressConferenceEngine._();

  static const int _preQuestionCount = 3;
  static const int _postQuestionCount = 3;
  static const int _postQuestionCountNotable = 4;
  static const int _topicCooldownDays = 7;

  static PressConference build({
    required GameData data,
    required CareerState state,
    required Fixture? fixture,
    required DateTime date,
    required bool preMatch,
    MatchReport? report,
  }) {
    final ctx = _PressContext(
      data: data,
      state: state,
      fixture: fixture,
      report: report,
      date: date,
      preMatch: preMatch,
    );
    final rng = Random(stableHash(
      'press|${state.careerSeed}|${state.season}|${isoDate(date)}|${fixture?.id ?? report?.fixtureId ?? ''}|${preMatch ? 'pre' : 'post'}',
    ));
    final topics = preMatch ? PressQuestionBank.preMatch : PressQuestionBank.postMatch;
    final eligibleTopics = [
      for (final topic in topics)
        if (ctx.matches(topic.requires) && _hasEligibleVariant(topic, ctx)) topic,
    ];
    final desired = preMatch
        ? _preQuestionCount
        : (ctx.notablePostMatch ? _postQuestionCountNotable : _postQuestionCount);
    final selected = _selectTopics(
      topics: eligibleTopics,
      ctx: ctx,
      memory: state.pressMemory,
      date: date,
      desired: desired,
      rng: rng,
    );
    final outlets = [
      for (final outlet in NewsOutlets.all)
        if (outlet.id != 'club' && outlet.id != 'archive' && outlet.authors.isNotEmpty) outlet,
    ];
    final usedOutlets = <String>{};
    final questions = <PressQuestion>[];
    for (var i = 0; i < selected.length; i++) {
      final topic = selected[i];
      final variant = _pickVariant(preMatch, topic, rng, state.pressMemory, ctx);
      final questionId = variant.id;
      final variantText = variant.text;
      final outlet = _pickOutlet(
        outlets,
        usedOutlets,
        rng,
        topic: topic,
        memory: state.pressMemory,
      );
      final journalist = _pickJournalist(outlet, rng, state.pressMemory);
      final answers = [for (final template in topic.answers) template.build(ctx.slots)];
      final String? targetId = switch (topic.topic) {
        'best_player' => ctx.bestPlayerId,
        'worst_player' => ctx.worstPlayerId,
        'debutant' => ctx.youngsterId,
        'match_injury' => ctx.injuredPlayerId,
        'substitutions' => ctx.subPlayerId,
        'turning_point' => ctx.keyPlayerId,
        'rotation' => ctx.youngsterId,
        'key_player' => ctx.bestPlayerId,
        'return_from_injury' => ctx.returnedPlayerId,
        'milestone' => ctx.milestonePlayerId,
        'new_signing' => ctx.newSigningId,
        'ex_club' => ctx.exPlayerId,
        'result_win' || 'result_draw' || 'result_loss' || 'result_shootout_win' =>
          ctx.bestPlayerId,
        _ => null,
      };
      final followUps = <String, PressQuestion>{};
      for (final answer in answers) {
        followUps[answer.id] = _buildFollowUp(
          questionId: questionId,
          topic: topic,
          sourceAnswer: answer,
          journalistName: journalist,
          outletId: outlet.id,
          outletProfile: '${outlet.name} · ${outlet.kindLabel}',
          slots: ctx.slots,
          rng: rng,
          ctx: ctx,
          memory: state.pressMemory,
        );
      }
      final firstProvoking = answers.where((a) => a.provokesFollowUp);
      final defaultAnswer = firstProvoking.isNotEmpty ? firstProvoking.first : answers.first;
      final question = PressQuestion(
        id: questionId,
        topic: topic.topic,
        topicLabel: topic.label,
        text: fillPressTemplate(variantText, ctx.slots),
        journalistName: journalist,
        outletId: outlet.id,
        intensity: topic.intensity,
        targetPlayerId: targetId,
        answers: answers,
        outletProfile: '${outlet.name} · ${outlet.kindLabel}',
        reason: ctx.reasonFor(topic.topic),
        followUps: followUps,
        followUp: followUps[defaultAnswer.id],
      );
      questions.add(question);
    }
    final opponentName = ctx.opponentName;
    final title = preMatch
        ? 'Пресс-конференция перед матчем с $opponentName'
        : 'Послематчевая пресс-конференция';
    final eligibleIds = <String>[];
    if (preMatch && fixture != null) {
      final squad = TeamTalkEngine.matchdaySquad(data, state, fixture);
      for (final entry in state.players.entries) {
        if (squad.any((ps) => identical(ps, entry.value))) eligibleIds.add(entry.key);
      }
    } else if (!preMatch && report != null) {
      final participants = TeamTalkEngine.matchParticipants(data, state, report);
      for (final entry in state.players.entries) {
        if (participants.any((ps) => identical(ps, entry.value))) eligibleIds.add(entry.key);
      }
    }
    return PressConference(
      title: title,
      preMatch: preMatch,
      questions: questions,
      fixtureId: fixture?.id ?? report?.fixtureId ?? '',
      date: isoDate(date),
      eligiblePlayerIds: List<String>.unmodifiable(eligibleIds),
    );
  }

  static List<PressTopicTemplate> _selectTopics({
    required List<PressTopicTemplate> topics,
    required _PressContext ctx,
    required PressMemory memory,
    required DateTime date,
    required int desired,
    required Random rng,
  }) {
    final eligible = [
      for (final topic in topics)
        if (ctx.matches(topic.requires)) topic,
    ];
    final fresh = [
      for (final topic in eligible)
        if (!memory.isTopicOnCooldown(topic.topic, date, days: _topicCooldownDays)) topic,
    ];
    final result = <PressTopicTemplate>[];
    // Под давлением возвращаемся к прошлым словам и обещаниям тренера.
    if (ctx.matches('promise') && ctx.matches('pressure')) {
      final promiseTopics = [
        for (final topic in eligible)
          if (topic.topic == 'promise_followup' || topic.topic == 'promises_post') topic,
      ];
      if (promiseTopics.isNotEmpty) {
        final freshPromise = [
          for (final topic in promiseTopics)
            if (!memory.isTopicOnCooldown(topic.topic, date, days: _topicCooldownDays)) topic,
        ];
        result.add(freshPromise.isNotEmpty ? freshPromise.first : promiseTopics.first);
      }
    }
    final pool = [
      for (final topic in fresh)
        if (!result.contains(topic)) topic,
    ];
    if (pool.length < desired - result.length) {
      final cooling = [
        for (final topic in eligible)
          if (!pool.contains(topic) && !result.contains(topic)) topic,
      ]..sort((a, b) => b.weight.compareTo(a.weight));
      pool.addAll(cooling);
    }
    while (result.length < desired && pool.isNotEmpty) {
      final total = pool.fold<double>(0, (sum, topic) => sum + topic.weight);
      if (total <= 0) break;
      var roll = rng.nextDouble() * total;
      var pickedIndex = pool.length - 1;
      for (var i = 0; i < pool.length; i++) {
        roll -= pool[i].weight;
        if (roll <= 0) {
          pickedIndex = i;
          break;
        }
      }
      result.add(pool.removeAt(pickedIndex));
    }
    return result;
  }

  static bool _hasEligibleVariant(PressTopicTemplate topic, _PressContext ctx) {
    for (var i = 0; i < topic.variants.length; i++) {
      final requires = i < topic.variantRequires.length ? topic.variantRequires[i] : '';
      if (requires.isEmpty || ctx.matches(requires)) return true;
    }
    return false;
  }

  static ({String id, String text}) _pickVariant(
    bool preMatch,
    PressTopicTemplate topic,
    Random rng,
    PressMemory memory,
    _PressContext ctx,
  ) {
    final prefix = '${preMatch ? 'pre' : 'post'}:${topic.topic}#';
    final allowed = <int>[];
    for (var i = 0; i < topic.variants.length; i++) {
      final requires = i < topic.variantRequires.length ? topic.variantRequires[i] : '';
      if (requires.isNotEmpty && !ctx.matches(requires)) continue;
      allowed.add(i);
    }
    if (allowed.isEmpty) {
      final index = rng.nextInt(topic.variants.length);
      return (id: '$prefix$index', text: topic.variants[index]);
    }
    final available = [
      for (final i in allowed)
        if (!memory.hasRecentQuestion('$prefix$i')) i,
    ];
    final pool = available.isNotEmpty ? available : allowed;
    final index = pool[rng.nextInt(pool.length)];
    return (id: '$prefix$index', text: topic.variants[index]);
  }

  static NewsOutlet _pickOutlet(
    List<NewsOutlet> outlets,
    Set<String> used,
    Random rng, {
    required PressTopicTemplate topic,
    required PressMemory memory,
  }) {
    final fresh = [
      for (final outlet in outlets)
        if (!used.contains(outlet.id)) outlet,
    ];
    final pool = fresh.isNotEmpty ? fresh : outlets;
    final weights = <double>[];
    var total = 0.0;
    for (final outlet in pool) {
      var weight = topic.preferredOutlets.contains(outlet.id) ? 30.0 : 1.0;
      final memoryItem = memory.outletFor(outlet.id);
      if (memoryItem != null) {
        if (memoryItem.lastTopic == topic.topic) weight *= 1.15;
        if (memoryItem.wary && topic.intensity >= 2) weight *= 1.15;
      }
      weights.add(weight);
      total += weight;
    }
    NewsOutlet picked = pool.last;
    if (total > 0) {
      var roll = rng.nextDouble() * total;
      for (var i = 0; i < pool.length; i++) {
        roll -= weights[i];
        if (roll <= 0) {
          picked = pool[i];
          break;
        }
      }
    } else {
      picked = pool[rng.nextInt(pool.length)];
    }
    used.add(picked.id);
    return picked;
  }

  static String _pickJournalist(NewsOutlet outlet, Random rng, PressMemory memory) {
    final authors = outlet.authors;
    if (authors.isEmpty) return outlet.name;
    final remembered = memory.outletFor(outlet.id)?.journalistName;
    if (remembered != null && remembered.isNotEmpty && authors.contains(remembered)) {
      return remembered;
    }
    return authors[rng.nextInt(authors.length)];
  }

  static PressQuestion _buildFollowUp({
    required String questionId,
    required PressTopicTemplate topic,
    required PressAnswer sourceAnswer,
    required String journalistName,
    required String outletId,
    required String outletProfile,
    required Map<String, String> slots,
    required Random rng,
    required _PressContext ctx,
    required PressMemory memory,
  }) {
    final branch = _followUpBranch(sourceAnswer, ctx);
    final prompts = _followUpPrompts[branch]!;
    final outletMemory = memory.outletFor(outletId);
    var promptIndex = rng.nextInt(prompts.length);
    // Настороженное издание чаще выбирает более острый уточняющий вопрос.
    if (outletMemory != null && outletMemory.wary && prompts.length > 1) {
      promptIndex = (promptIndex + 1) % prompts.length;
    }
    final localSlots = <String, String>{
      ...slots,
      'quote': _shortAnswer(sourceAnswer.text),
      'refPlayer': ctx.matches('red_card')
          ? slots['sentOffPlayer'] ?? slots['keyPlayer'] ?? 'игрок'
          : (ctx.matches('penalty')
              ? slots['keyPlayer'] ?? slots['bestPlayer'] ?? 'игрок'
              : slots['unspecifiedPlayer'] ?? slots['keyPlayer'] ?? 'игрок'),
    };
    final prompt = prompts[promptIndex];
    final answers = _followUpAnswers(branch, sourceAnswer, topic, localSlots);
    final intensityBonus = outletMemory?.wary == true ? 1 : 0;
    return PressQuestion(
      id: '$questionId:followup',
      topic: topic.topic,
      topicLabel: topic.label,
      text: fillPressTemplate(prompt, localSlots),
      journalistName: journalistName,
      outletId: outletId,
      intensity: min(3, topic.intensity + 1 + intensityBonus),
      outletProfile: outletProfile,
      reason: ctx.reasonFor(topic.topic),
      answers: answers,
    );
  }

  static String _followUpBranch(PressAnswer answer, _PressContext ctx) {
    if (answer.promise != null || answer.cancelsPromise) return 'promise';
    if (answer.tone == PressTones.praisePlayer) return 'praise';
    if (answer.tone == PressTones.blameRefs) return 'refs';
    if (answer.tone == PressTones.evasive) return 'evasive';
    if (answer.tone == PressTones.blamePlayers ||
        answer.tone == PressTones.aggressive ||
        answer.tone == PressTones.conflict) {
      if (ctx.matches('loss')) return 'aggressive_loss';
      return 'aggressive';
    }
    return 'general';
  }

  static const Map<String, List<String>> _followUpPrompts = {
    'aggressive_loss': [
      'Вы сказали: «{quote}». Кто конкретно не выполнил установку?',
      'Вы сказали: «{quote}». Готовы назвать игроков, к которым есть претензии?',
      'Вы сказали: «{quote}». Это эмоции после матча или позиция тренера?',
      'Вы сказали: «{quote}». Почему команда не выполнила ваши требования?',
    ],
    'aggressive': [
      'Вы сказали: «{quote}». Готовы повторить это после матча?',
      'Вы сказали: «{quote}». Не боитесь, что эти слова разойдутся по заголовкам?',
      'Вы сказали: «{quote}». Что именно вы имели в виду?',
      'Вы сказали: «{quote}». Кому адресован этот вызов?',
    ],
    'refs': [
      'Вы считаете, что эпизод с {refPlayer} решил исход? Готовы повторить это после просмотра?',
      'Вы сказали: «{quote}». Будете ли вы обращаться в лигу по судейству?',
      'Вы сказали: «{quote}». Не рискуете ли вы дисквалификацией за такие слова?',
      'Вы сказали: «{quote}». Что именно должен был сделать арбитр?',
    ],
    'praise': [
      'Не боитесь, что после такой похвалы {bestPlayer} заинтересует другие клубы?',
      'Вы сказали: «{quote}». Готовы повторить, что {bestPlayer} — лучший в команде?',
      'Вы сказали: «{quote}». Не перехвалите ли вы игрока перед следующим матчем?',
      'Вы сказали: «{quote}». Как отреагируют другие игроки на такую похвалу?',
    ],
    'promise': [
      'Какой срок вы даёте себе и команде, чтобы выполнить обещание про {promise}?',
      'Вы сказали: «{quote}». Это обещание или оценка текущего состояния?',
      'Вы сказали: «{quote}». Что скажете, если обещание про {promise} не выполните?',
      'Вы сказали: «{quote}». Готовы повторить обещание про {promise} с конкретным сроком?',
    ],
    'evasive': [
      'Вы ответили: «{quote}». Можно ли считать, что вы уходите от прямого ответа?',
      'Вы ответили уклончиво: «{quote}». Что именно вы хотели скрыть?',
      'Вы сказали: «{quote}». Ответьте прямо: да или нет?',
      'Вы сказали: «{quote}». Почему вы не хотите говорить по существу?',
    ],
    'general': [
      'Вы сказали: «{quote}». Можете уточнить свою мысль?',
      'Вы сказали: «{quote}». Готовы повторить это и объяснить, что имеете в виду?',
      'Ваш ответ прозвучал неоднозначно. Ответьте прямо: что вы имели в виду?',
      'Вы сказали: «{quote}». Не кажется ли вам, что сейчас важнее спокойствие?',
    ],
  };

  static List<PressAnswer> _followUpAnswers(
    String branch,
    PressAnswer sourceAnswer,
    PressTopicTemplate topic,
    Map<String, String> slots,
  ) {
    PressAnswer answer(
      String id,
      String tone,
      String text,
      String reaction, {
      double team = 0,
      double target = 0,
      int pressure = 0,
      String? promise,
      bool cancels = false,
    }) =>
        PressAnswer(
          id: id,
          text: fillPressTemplate(text, slots),
          reaction: fillPressTemplate(reaction, slots),
          tone: tone,
          teamMoraleDelta: team,
          targetMoraleDelta: target,
          mediaImpression: PressTones.impression(tone),
          tags: [tone],
          mediaPressureDelta: pressure,
          promise: promise,
          cancelsPromise: cancels,
        );

    final originalPromise = sourceAnswer.cancelsPromise ? null : sourceAnswer.promise;
    switch (branch) {
      case 'aggressive_loss':
        return [
          answer('clarify', PressTones.confident,
              'Я сказал то, что думаю: команда обязана играть иначе. Готов повторить.',
              'Пресса отметила твёрдость тренера, но не все оценили резкость.',
              team: 1.0),
          answer('calm', PressTones.accountable,
              'Отвечаю за результат я. Претензии к игрокам оставлю внутри команды.',
              'Игроки оценили защиту тренера.',
              team: 2.0, pressure: 0),
          answer('humble', PressTones.humble,
              'Если мои слова прозвучали резко, готов уточнить: команде важнее спокойная работа.',
              'Пресса оценила готовность тренера смягчить тон.',
              team: 1.0, pressure: -1),
          answer('evasive', PressTones.evasive,
              'Имена называть не буду. Разберём всё внутри команды.',
              'Ответ лишь усилил ощущение, что тренер уходит от темы.',
              team: 0.0),
          answer('conflict', PressTones.conflict,
              'Не вижу смысла продолжать этот разговор в таком тоне.',
              'Короткая перепалка с журналистом попадёт в заголовки.',
              team: 0.0),
        ];
      case 'refs':
        return [
          answer('clarify', PressTones.confident,
              'Повторю: эпизод с {refPlayer} повлиял на исход. Готов объяснить это ещё раз.',
              'Слова тренера о судействе разошлись по заголовкам.',
              team: 0.5, pressure: 1),
          answer('calm', PressTones.accountable,
              'Я больше думаю о своей команде, чем о судействе.',
              'Игроки оценили готовность тренера сосредоточиться на команде.',
              team: 1.5),
          answer('humble', PressTones.humble,
              'Если мои слова прозвучали резко, готов уточнить: отвечаю за результат и работу команды.',
              'Журналисты оценили готовность тренера к диалогу.',
              team: 1.0, pressure: -1),
          answer('evasive', PressTones.evasive,
              'Я уже всё сказал по судейству. Добавить мне нечего.',
              'Пресса отметила уклончивость тренера.',
              team: 0.0),
          answer('conflict', PressTones.conflict,
              'Не вижу смысла продолжать этот разговор в таком тоне.',
              'Конфликт с прессой станет отдельной темой дня.',
              team: 0.0),
        ];
      case 'praise':
        return [
          answer('clarify', PressTones.confident,
              'Да, готов повторить: {bestPlayer} — лучший в команде.',
              'Игрок был польщён публичной поддержкой тренера.',
              team: 1.0, target: 2.0),
          answer('calm', PressTones.cautious,
              'Контракт и будущее игрока — не тема сегодняшнего разговора.',
              'Тренер дал понять, что не обсуждает рынок.',
              team: 1.0, target: 0.5),
          answer('humble', PressTones.humble,
              'Я не хочу перехваливать {bestPlayer}. Главное — команда.',
              'Игрок и раздевалка оценили командную риторику.',
              team: 1.0, target: -0.5),
          answer('evasive', PressTones.evasive,
              'Не буду обсуждать трансферные перспективы игрока.',
              'Ответ подогрел интерес к игроку на рынке.',
              team: 0.0),
          answer('conflict', PressTones.conflict,
              'Не пытайтесь превратить похвалу в разговоры о продаже.',
              'Резкий ответ тренера стал заголовком дня.',
              team: 0.0),
        ];
      case 'promise':
        return [
          answer('clarify', PressTones.confident,
              'Срок? Ближайшие матчи покажут. Обещание про {promise} остаётся в силе.',
              'Тренер подтвердил обещание перед прессой.',
              team: 1.5, promise: originalPromise),
          answer('calm', PressTones.accountable,
              'Срок дам после следующего матча. Отвечаю за свои слова.',
              'Игроки оценили готовность тренера отвечать за слова.',
              team: 1.5),
          answer('humble', PressTones.humble,
              'Если слова прозвучали слишком громко, готов их скорректировать.',
              'Пресса отметила, что тренер готов снять обещание.',
              team: -1.5, pressure: -1, cancels: true),
          answer('evasive', PressTones.evasive,
              'Не хочу возвращаться к старым формулировкам.',
              'Пресса расценила ответ как отказ от обещания.',
              team: 0.0),
          answer('conflict', PressTones.conflict,
              'Не передёргивайте мои слова.',
              'Спор с журналистом добавил давления вокруг клуба.',
              team: 0.0),
        ];
      case 'evasive':
        return [
          answer('clarify', PressTones.confident,
              'Отвечаю прямо: команда готовится к матчу и выйдет за победой.',
              'Пресса оценила прямой ответ тренера.',
              team: 1.5),
          answer('calm', PressTones.accountable,
              'Признаю, что ответил уклончиво. Отвечаю за результат и работу команды.',
              'Журналисты оценили готовность тренера к диалогу.',
              team: 2.0),
          answer('humble', PressTones.humble,
              'Возможно, я сказал лишнего. Команде важнее спокойная работа.',
              'Пресса оценила готовность тренера признать резкость.',
              team: 1.0, pressure: -1),
          answer('evasive', PressTones.evasive,
              'Я уже всё сказал. Добавить мне нечего.',
              'Ответ лишь усилил ощущение, что тренер уходит от темы.',
              team: 0.0),
          answer('conflict', PressTones.conflict,
              'Не вижу смысла продолжать этот разговор в таком тоне.',
              'Короткая перепалка с журналистом попадёт в заголовки.',
              team: 0.0),
        ];
      case 'aggressive':
      case 'general':
      default:
        return [
          answer('clarify', PressTones.confident,
              'Я сказал то, что думаю, и готов повторить: команда играет по моему плану.',
              'Пресса отметила твёрдость тренера, но не все оценили резкость.',
              team: 1.0),
          answer('calm', PressTones.accountable,
              'Если мои слова прозвучали резко, готов уточнить: отвечаю за результат и работу команды.',
              'Журналисты оценили готовность тренера к диалогу.',
              team: 1.5),
          answer('humble', PressTones.humble,
              'Возможно, я сказал лишнего. Команде важнее спокойная работа.',
              'Пресса оценила готовность тренера признать резкость.',
              team: 1.0, pressure: -1),
          answer('evasive', PressTones.evasive,
              'Я уже всё сказал. Добавить мне нечего.',
              'Ответ лишь усилил ощущение, что тренер уходит от темы.',
              team: 0.0),
          answer('conflict', PressTones.conflict,
              'Не вижу смысла продолжать этот разговор в таком тоне.',
              'Короткая перепалка с журналистом попадёт в заголовки.',
              team: 0.0),
        ];
    }
  }

  static String _shortAnswer(String text) {
    final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final cleaned = normalized.replaceAll('«', '').replaceAll('»', '');
    if (cleaned.length <= 70) return cleaned;
    return '${cleaned.substring(0, 69).trimRight()}…';
  }
}

class _PressResult {
  const _PressResult({
    required this.fixtureId,
    required this.date,
    required this.opponentId,
    required this.outcome,
    required this.userGoals,
    required this.opponentGoals,
  });

  final String fixtureId;
  final String date;
  final String opponentId;

  /// W / D / L относительно клуба пользователя.
  final String outcome;
  final int userGoals;
  final int opponentGoals;
}

class _PressContext {
  _PressContext({
    required this.data,
    required this.state,
    required this.fixture,
    required this.report,
    required this.date,
    required this.preMatch,
  }) {
    final club = data.clubById(state.clubId);
    userClubName = club?.name ?? 'клуб';
    opponentId = _resolveOpponentId();
    opponentName = _resolveOpponentName();
    competitionName = _resolveCompetitionName();
    _resolvePlayers();
    _resolveConditions();
    slots = _buildSlots();
  }

  final GameData data;
  final CareerState state;
  final Fixture? fixture;
  final MatchReport? report;
  final DateTime date;
  final bool preMatch;

  late final String userClubName;
  late final String opponentName;
  late final String competitionName;
  late final Map<String, String> slots;

  String? opponentId;
  String? bestPlayerId;
  String? worstPlayerId;
  String? youngsterId;
  String? injuredPlayerId;
  String? sentOffPlayerId;
  String? subPlayerId;
  String? keyPlayerId;
  String? nextOpponentName;
  String? positionText;

  String? returnedPlayerId;
  int returnedWeeks = 0;
  String? milestonePlayerId;
  String milestoneText = '';
  String? newSigningId;
  String? exPlayerId;
  String opponentCoachName = 'главный тренер соперника';
  String opponentStyleLabel = 'сбалансированный футбол';
  String opponentFormationLabel = '4-3-3';
  String fanMoodLabel = 'рабочая атмосфера';
  String talkMoodLine = '';

  int? userPosition;
  int? opponentPosition;
  int tableSize = 0;
  int pointsGap = 0;
  bool fixtureIsLeague = false;
  bool isEuropeanFixture = false;
  bool isCupFixture = false;
  bool isDerbyFixture = false;

  int injuredCount = 0;
  int suspendedCount = 0;
  int matchesInTenDays = 0;
  double avgFitness = 100;
  double avgMorale = 65;
  List<String> userForm = const [];
  List<String> opponentForm = const [];
  int winStreak = 0;
  int lossStreak = 0;
  int unbeatenStreak = 0;
  int winlessStreak = 0;

  bool _denseCalendar = false;
  bool _lowFreshness = false;
  bool _fixtureCongestion = false;
  bool _isCup = false;
  bool _isEuropean = false;

  final Map<String, bool> _flags = {};

  bool matches(String condition) => _flags[condition] ?? condition == 'always';

  bool get notablePostMatch =>
      (report != null &&
          (matches('referee') || matches('swing') || matches('shootout'))) ||
      matches('derby');

  String? _resolveOpponentId() {
    final fixture = this.fixture;
    if (fixture != null) {
      return fixture.homeClubId == state.clubId ? fixture.awayClubId : fixture.homeClubId;
    }
    final report = this.report;
    if (report != null) {
      return report.homeClubId == state.clubId ? report.awayClubId : report.homeClubId;
    }
    return null;
  }

  String _resolveOpponentName() {
    final id = opponentId;
    if (id != null) {
      final name = data.clubById(id)?.name;
      if (name != null && name.isNotEmpty) return name;
    }
    final fixture = this.fixture;
    if (fixture != null) {
      final otherId = fixture.homeClubId == state.clubId ? fixture.awayClubId : fixture.homeClubId;
      return data.clubById(otherId)?.name ?? 'соперник';
    }
    final report = this.report;
    if (report != null) {
      return report.homeClubId == state.clubId ? report.awayClubName : report.homeClubName;
    }
    return 'соперник';
  }

  String _resolveCompetitionName() {
    final fixture = this.fixture;
    if (fixture == null) return 'турнир';
    final league = data.leagueById(fixture.leagueId);
    if (league != null) return league.name;
    final cup = CupEngine.competitionForFixture(fixture);
    if (cup != null) return cup.name;
    final euro = EuropeanCupEngine.competitionForFixture(fixture);
    if (euro != null) return euro.name;
    return 'турнир';
  }

  void _resolvePlayers() {
    final report = this.report;
    if (report == null) {
      final candidates = [
        for (final entry in state.players.entries)
          if (entry.value.clubId == state.clubId &&
              entry.value.isAvailable &&
              !entry.value.isYouth)
            entry.key,
      ];
      String? best;
      var bestOverall = -1;
      String? young;
      var youngestAge = 99;
      for (final id in candidates) {
        final player = data.playerById(id);
        if (player == null) continue;
        if (player.overall > bestOverall) {
          bestOverall = player.overall;
          best = id;
        }
        if (player.age < youngestAge) {
          youngestAge = player.age;
          young = id;
        }
      }
      bestPlayerId = best;
      youngsterId = young != null && youngestAge <= 21 ? young : null;
      return;
    }

    final isHome = report.homeClubId == state.clubId;
    final lineup = isHome ? report.homeLineup : report.awayLineup;
    final participants = <String>{...lineup};
    final subIns = <String>[];
    String? injured;
    String? sentOff;
    for (final event in report.events) {
      if (event.clubId != state.clubId) continue;
      if (event.type == MatchEventType.substitution && event.playerInId != null) {
        subIns.add(event.playerInId!);
        participants.add(event.playerInId!);
      } else if (event.type == MatchEventType.injury &&
          event.playerId != null &&
          injured == null) {
        injured = event.playerId;
      } else if (event.type == MatchEventType.redCard &&
          event.playerId != null &&
          sentOff == null) {
        sentOff = event.playerId;
      }
    }

    final rated = <String, double>{};
    for (final id in participants) {
      final rating = report.ratings[id];
      if (rating != null) rated[id] = rating;
    }
    String? best;
    final motm = report.motmPlayerId;
    if (motm != null && participants.contains(motm)) {
      best = motm;
    } else if (rated.isNotEmpty) {
      best = rated.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    }
    String? worst;
    if (rated.length > 1) {
      final others = rated.entries.where((entry) => entry.key != best).toList();
      if (others.isNotEmpty) {
        worst = others.reduce((a, b) => b.value < a.value ? b : a).key;
      }
    }
    String? young;
    var youngestAge = 99;
    for (final id in participants) {
      final age = data.playerById(id)?.age ?? 30;
      if (age <= 21 && age < youngestAge) {
        youngestAge = age;
        young = id;
      }
    }
    String? subPlayer;
    if (subIns.isNotEmpty) {
      final ratedSubs = [for (final id in subIns) if (rated[id] != null) id];
      if (ratedSubs.isNotEmpty) {
        subPlayer = ratedSubs.reduce((a, b) => rated[b]! > rated[a]! ? b : a);
      } else {
        subPlayer = subIns.last;
      }
    }
    String? keyPlayer;
    for (final event in report.events) {
      if (event.type == MatchEventType.goal &&
          event.clubId == state.clubId &&
          event.playerId != null &&
          subIns.contains(event.playerId)) {
        keyPlayer = event.playerId;
      }
    }
    keyPlayer ??= subPlayer ?? best;

    bestPlayerId = best;
    worstPlayerId = worst;
    youngsterId = young;
    injuredPlayerId = injured;
    sentOffPlayerId = sentOff;
    subPlayerId = subPlayer;
    keyPlayerId = keyPlayer;
  }

  List<Fixture> _allFixturesOfClub(String clubId) {
    final byId = <String, Fixture>{};
    for (final item in data.fixturesOfClub(clubId)) {
      byId[item.id] = item;
    }
    for (final item in state.fixtures) {
      if (item.homeClubId == clubId || item.awayClubId == clubId) {
        byId[item.id] = item;
      }
    }
    return byId.values.toList(growable: false);
  }

  _PressResult? _syntheticUserResult() {
    final report = this.report;
    if (report == null) return null;
    final isHome = report.homeClubId == state.clubId;
    final userGoals = isHome ? report.homeScore : report.awayScore;
    final opponentGoals = isHome ? report.awayScore : report.homeScore;
    final soUser = isHome ? report.shootoutHome : report.shootoutAway;
    final soOpp = isHome ? report.shootoutAway : report.shootoutHome;
    final hasShootout = soUser != null && soOpp != null;
    String outcome;
    if (userGoals > opponentGoals) {
      outcome = 'W';
    } else if (userGoals < opponentGoals) {
      outcome = 'L';
    } else if (hasShootout && soUser != soOpp) {
      outcome = soUser > soOpp ? 'W' : 'L';
    } else {
      outcome = 'D';
    }
    return _PressResult(
      fixtureId: report.fixtureId,
      date: fixture?.date ?? isoDate(date),
      opponentId: opponentId ?? '',
      outcome: outcome,
      userGoals: userGoals,
      opponentGoals: opponentGoals,
    );
  }

  List<_PressResult> _recentResults(
    String clubId, {
    String? excludeFixtureId,
    _PressResult? synthetic,
  }) {
    final results = <_PressResult>[];
    for (final item in _allFixturesOfClub(clubId)) {
      if (item.id == excludeFixtureId) continue;
      final result = state.results[item.id];
      if (result == null) continue;
      final isHome = item.homeClubId == clubId;
      final userGoals = isHome ? result.homeScore : result.awayScore;
      final opponentGoals = isHome ? result.awayScore : result.homeScore;
      final soUser = isHome ? result.shootoutHome : result.shootoutAway;
      final soOpp = isHome ? result.shootoutAway : result.shootoutHome;
      final hasShootout = soUser != null && soOpp != null;
      String outcome;
      if (userGoals > opponentGoals) {
        outcome = 'W';
      } else if (userGoals < opponentGoals) {
        outcome = 'L';
      } else if (hasShootout && soUser != soOpp) {
        outcome = soUser > soOpp ? 'W' : 'L';
      } else {
        outcome = 'D';
      }
      results.add(_PressResult(
        fixtureId: item.id,
        date: item.date,
        opponentId: isHome ? item.awayClubId : item.homeClubId,
        outcome: outcome,
        userGoals: userGoals,
        opponentGoals: opponentGoals,
      ));
    }
    results.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      if (byDate != 0) return byDate;
      return b.fixtureId.compareTo(a.fixtureId);
    });
    if (synthetic != null) {
      results.removeWhere((item) => item.fixtureId == synthetic.fixtureId);
      results.insert(0, synthetic);
    }
    return results;
  }

  int _countFixturesInWindow(String clubId, DateTime refDate, int days) {
    final ref = DateTime(refDate.year, refDate.month, refDate.day);
    final start = ref.subtract(Duration(days: days - 1));
    final seen = <String>{};
    var count = 0;
    for (final item in _allFixturesOfClub(clubId)) {
      if (!seen.add(item.id)) continue;
      final parsed = DateTime.tryParse(item.date);
      if (parsed == null) continue;
      final day = DateTime(parsed.year, parsed.month, parsed.day);
      if (day.isBefore(start) || day.isAfter(ref)) continue;
      count++;
    }
    return count;
  }

  List<PlayerState> _eligibleSquadStates() {
    final eligible = <PlayerState>[];
    final fallback = <PlayerState>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != state.clubId) continue;
      fallback.add(ps);
      if (!ps.isYouth && ps.isAvailable) eligible.add(ps);
    }
    return eligible.isNotEmpty ? eligible : fallback;
  }

  void _resolveConditions() {
    bool flag(String key, bool value) => _flags[key] = value;
    flag('always', true);

    final fixture = this.fixture;
    var isCup = false;
    var isDerby = false;
    var isEuropean = false;
    if (fixture != null) {
      isCup = CupEngine.competitionForFixture(fixture) != null ||
          EuropeanCupEngine.competitionForFixture(fixture) != null;
      isEuropean = EuropeanCupEngine.competitionForFixture(fixture) != null;
      fixtureIsLeague = fixture.leagueId.startsWith('league:');
      isCupFixture = CupEngine.competitionForFixture(fixture) != null;
      isEuropeanFixture = isEuropean;
      final home = data.clubById(fixture.homeClubId);
      final away = data.clubById(fixture.awayClubId);
      if (home != null && away != null) {
        isDerby = home.rivalClubIds.contains(away.id) || away.rivalClubIds.contains(home.id);
      }
    }
    _isCup = isCup;
    _isEuropean = isEuropean;
    isDerbyFixture = isDerby;
    flag('cup', isCup);
    flag('european', isEuropean);
    flag('derby', isDerby);
    flag('transfer_window', TransferCalendar.isOpen(date));

    var hasInjury = false;
    var hasSuspension = false;
    var injured = 0;
    var suspended = 0;
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != state.clubId) continue;
      if (ps.injuryWeeks > 0) {
        hasInjury = true;
        injured++;
      }
      if (ps.suspensionMatches > 0) {
        hasSuspension = true;
        suspended++;
      }
    }
    injuredCount = injured;
    suspendedCount = suspended;
    flag('injury', hasInjury);
    flag('suspension', hasSuspension);

    // Последние результаты пользователя (для post-матча включаем текущий отчёт).
    final synthetic = _syntheticUserResult();
    final userRecent = _recentResults(
      state.clubId,
      excludeFixtureId: report?.fixtureId,
      synthetic: synthetic,
    );
    userForm = userRecent.take(5).map((r) => r.outcome).toList(growable: false);
    final opponentRecent = opponentId == null
        ? const <_PressResult>[]
        : _recentResults(
            opponentId!,
            excludeFixtureId: fixture?.id ?? report?.fixtureId,
          );
    opponentForm = opponentRecent.take(5).map((r) => r.outcome).toList(growable: false);

    winStreak = 0;
    for (final item in userRecent) {
      if (item.outcome == 'W') {
        winStreak++;
      } else {
        break;
      }
    }
    lossStreak = 0;
    for (final item in userRecent) {
      if (item.outcome == 'L') {
        lossStreak++;
      } else {
        break;
      }
    }
    unbeatenStreak = 0;
    for (final item in userRecent) {
      if (item.outcome != 'L') {
        unbeatenStreak++;
      } else {
        break;
      }
    }
    winlessStreak = 0;
    for (final item in userRecent) {
      if (item.outcome != 'W') {
        winlessStreak++;
      } else {
        break;
      }
    }
    final goodStreak = winStreak >= 3;
    final badStreak = lossStreak >= 3 || winlessStreak >= 4;
    flag('good_streak', goodStreak);
    flag('bad_streak', badStreak);
    flag('streak', goodStreak || badStreak);

    // Форма соперника за последние матчи.
    var opponentGoodForm = false;
    var opponentBadForm = false;
    if (opponentForm.length >= 3) {
      final wins = opponentForm.where((o) => o == 'W').length;
      final losses = opponentForm.where((o) => o == 'L').length;
      opponentGoodForm = wins >= 3;
      opponentBadForm = wins == 0 || losses >= 3;
    }
    flag('opponent_good_form', opponentGoodForm);
    flag('opponent_bad_form', opponentBadForm);

    // Календарь и свежесть состава.
    final refDate = fixture != null ? parseIsoDate(fixture.date) : date;
    matchesInTenDays = _countFixturesInWindow(state.clubId, refDate, 10);
    final squad = _eligibleSquadStates();
    if (squad.isNotEmpty) {
      var fitnessSum = 0.0;
      var moraleSum = 0.0;
      for (final ps in squad) {
        fitnessSum += ps.fitness;
        moraleSum += ps.morale;
      }
      avgFitness = fitnessSum / squad.length;
      avgMorale = moraleSum / squad.length;
    }
    _denseCalendar = matchesInTenDays >= 3;
    _lowFreshness = avgFitness < 75;
    _fixtureCongestion = _denseCalendar || _lowFreshness;
    flag('dense_calendar', _denseCalendar);
    flag('low_freshness', _lowFreshness);
    flag('fixture_congestion', _fixtureCongestion);
    flag('fatigue', _fixtureCongestion);
    flag('rotation', _fixtureCongestion || isCup);
    flag('rotation_fatigue', _fixtureCongestion);

    flag('promise', state.pressMemory.latestPromise != null);
    flag('best_player', bestPlayerId != null);
    flag('worst_player', worstPlayerId != null);
    flag('youngster', youngsterId != null);

    final club = data.clubById(state.clubId);
    final leagueId = fixture?.leagueId ?? club?.leagueId;
    final table = leagueId == null ? const <TableRow>[] : LeagueTable.compute(data, state, leagueId);
    final index = table.indexWhere((row) => row.clubId == state.clubId);
    final row = index >= 0 ? table[index] : null;
    final position = index >= 0 ? index + 1 : null;
    userPosition = position;
    tableSize = table.length;
    positionText = position?.toString();
    final badForm = row != null && row.lastFive.where((item) => item == 'L').length >= 3;
    final pressure = state.boardConfidence < 55 || badForm;
    flag('pressure', pressure);
    flag('coach_pressure', pressure || state.boardConfidence < 55);
    flag('title_race', row != null && row.played >= 3 && position != null && position <= 6);
    flag('fan_doubt_pre', pressure || badStreak || avgMorale < 55 || state.fanMood < 45);

    // Табличные дуэли: соседи наверху и внизу с минимальным разрывом.
    var sixPointer = false;
    var topClash = false;
    if (row != null && opponentId != null && table.isNotEmpty) {
      final oppIndex = table.indexWhere((item) => item.clubId == opponentId);
      if (oppIndex >= 0) {
        final oppRow = table[oppIndex];
        opponentPosition = oppIndex + 1;
        pointsGap = (row.points - oppRow.points).abs();
        final posDiff = (position! - (oppIndex + 1)).abs();
        if (row.played >= 1 && oppRow.played >= 1 && posDiff <= 2 && pointsGap <= 3) {
          if (position <= 6 && oppIndex + 1 <= 6) topClash = true;
          if (table.length >= 8 &&
              position >= table.length - 5 &&
              oppIndex + 1 >= table.length - 5) {
            sixPointer = true;
          }
        }
      }
    }
    flag('six_pointer', sixPointer);
    flag('top_clash', topClash);

    // Тренер и стиль соперника для слотов и причин вопросов.
    var hasOpponentManager = false;
    var opponentNewManager = false;
    if (opponentId != null) {
      final strategy = ClubStrategyEngine.strategyOf(data, state, opponentId!);
      if (strategy.managerName.trim().isNotEmpty) {
        hasOpponentManager = true;
        opponentCoachName = strategy.managerName.trim();
      }
      opponentStyleLabel = switch (strategy.style) {
        'possession' => 'контроль мяча',
        'counter' => 'быстрые контратаки',
        _ => 'сбалансированный футбол',
      };
      opponentFormationLabel = strategy.formation;
      final appointed = strategy.appointedDate;
      if (appointed != null && appointed.isNotEmpty) {
        final parsed = DateTime.tryParse(appointed);
        if (parsed != null) {
          final diff = date.difference(DateTime(parsed.year, parsed.month, parsed.day)).inDays;
          if (diff >= 0 && diff <= 60) opponentNewManager = true;
        }
      }
    }
    flag('opponent_manager', hasOpponentManager);
    flag('opponent_new_manager', opponentNewManager);
    flag('fan_mood_low', state.fanMood <= 40);
    flag('fan_mood_high', state.fanMood >= 70);

    // Общий тон командной установки (без цитирования закрытой раздевалки).
    flag('talk_context', false);
    flag('talk_positive', false);
    flag('talk_negative', false);
    final currentFixtureId = fixture?.id ?? report?.fixtureId ?? '';
    if (currentFixtureId.isNotEmpty) {
      TeamTalkRecord? talk;
      for (final record in state.talkMemory) {
        if (record.fixtureId == currentFixtureId && !record.preMatch) {
          talk = record;
          break;
        }
      }
      if (talk == null) {
        for (final record in state.talkMemory) {
          if (record.fixtureId == currentFixtureId && record.preMatch) {
            talk = record;
            break;
          }
        }
      }
      if (talk != null &&
          talk.optionId != 'none' &&
          talk.tone != TeamTalkTones.none) {
        flag('talk_context', true);
        if (talk.moraleDelta >= 0.5) {
          flag('talk_positive', true);
          if (talk.tone == TeamTalkTones.supportive ||
              talk.tone == TeamTalkTones.calm) {
            talkMoodLine = 'Команда вышла на матч спокойной и уверенной';
          } else if (talk.tone == TeamTalkTones.demanding ||
              talk.tone == TeamTalkTones.defiant) {
            talkMoodLine = 'Команда вышла на матч с высокой требовательностью к себе';
          } else {
            talkMoodLine = 'Настрой команды перед матчем был уверенным';
          }
        } else if (talk.moraleDelta <= -0.5) {
          flag('talk_negative', true);
          talkMoodLine = 'В раздевалке чувствовалось напряжение, но детали остались внутри команды';
        } else {
          talkMoodLine = 'Команда вышла на матч без лишних эмоций';
        }
      }
    }

    // Фактура для новых тем и трансферных слухов.
    final userPlayerIds = {
      for (final entry in state.players.entries)
        if (entry.value.clubId == state.clubId) entry.key,
    };
    final cutoff = date.subtract(const Duration(days: 14));
    var hasUserRumor = false;
    var hasOutgoingRumor = false;
    for (final article in state.newsFeed) {
      if (!article.isRumor) continue;
      final parsed = DateTime.tryParse(article.date);
      if (parsed != null && parsed.isBefore(cutoff)) continue;
      final involvesUser = article.relatedClubIds.contains(state.clubId) ||
          article.relatedPlayerIds.any(userPlayerIds.contains);
      if (!involvesUser) continue;
      hasUserRumor = true;
      if (article.relatedPlayerIds.any(userPlayerIds.contains)) hasOutgoingRumor = true;
    }
    final transferInterest = state.watchlist.isNotEmpty || state.scoutingMissions.isNotEmpty;
    final transferOutgoing =
        state.incomingOffers.isNotEmpty || state.transferOfferAttempts.isNotEmpty || hasOutgoingRumor;
    String? expiringContractId;
    for (final id in userPlayerIds) {
      final ps = state.players[id];
      if (ps == null || ps.isYouth) continue;
      final until = DateTime.tryParse(ps.contractUntil);
      if (until == null) continue;
      final days = until.difference(date).inDays;
      if (days <= 180) {
        expiringContractId = id;
        break;
      }
    }
    final hasTransferRumors =
        hasUserRumor || transferInterest || expiringContractId != null || transferOutgoing;
    flag('transfer_rumor', hasUserRumor);
    flag('transfer_interest', transferInterest);
    flag('transfer_outgoing', transferOutgoing);
    flag('transfer_talk', hasUserRumor || transferInterest || transferOutgoing);
    flag('expiring_contract', expiringContractId != null);
    flag('transfer_rumors', hasTransferRumors);

    // Игрок против бывшего клуба.
    if (opponentId != null) {
      for (final record in state.transferHistory.reversed) {
        final ps = state.players[record.playerId];
        if (ps == null || ps.clubId != state.clubId || ps.isYouth) continue;
        if (record.toClubId == state.clubId && record.fromClubId == opponentId) {
          exPlayerId = record.playerId;
          break;
        }
      }
    }
    flag('ex_player', exPlayerId != null);
    flag('ex_club', isDerby || exPlayerId != null);

    // Новичок, пришедший в последние 14 дней.
    DateTime? newestSigning;
    for (final record in state.transferHistory) {
      if (record.toClubId != state.clubId) continue;
      final parsed = DateTime.tryParse(record.date);
      if (parsed == null) continue;
      final diff = date.difference(parsed).inDays;
      if (diff < 0 || diff > 14) continue;
      final ps = state.players[record.playerId];
      if (ps == null || ps.clubId != state.clubId) continue;
      if (newestSigning == null || parsed.isAfter(newestSigning)) {
        newestSigning = parsed;
        newSigningId = record.playerId;
      }
    }
    flag('new_signing', newSigningId != null);

    // Возвращение после травмы 2+ недель (в пределах последних 14 дней).
    DateTime? latestReturn;
    for (final id in userPlayerIds) {
      final ps = state.players[id];
      if (ps == null || !ps.isAvailable) continue;
      final raw = ps.injuryReturnDate;
      if (raw == null || raw.isEmpty) continue;
      final parsed = DateTime.tryParse(raw);
      if (parsed == null) continue;
      final diff = date.difference(parsed).inDays;
      if (diff < 0 || diff > 14) continue;
      if (latestReturn == null || parsed.isAfter(latestReturn)) {
        latestReturn = parsed;
        returnedPlayerId = id;
        returnedWeeks = ps.injuryTotalWeeks >= 2 ? ps.injuryTotalWeeks : 2;
      }
    }
    flag('return_from_injury', returnedPlayerId != null);

    // Юбилей: следующий матч 50-й/100-й или круглая сумма голов.
    final milestoneCandidates = userPlayerIds.toList()..sort();
    for (final id in milestoneCandidates) {
      final ps = state.players[id];
      if (ps == null || ps.isYouth || !ps.isAvailable) continue;
      final nextApps = ps.appearances + 1;
      if (nextApps == 50) {
        milestonePlayerId = id;
        milestoneText = '50 матчей за клуб';
        break;
      }
      if (nextApps == 100) {
        milestonePlayerId = id;
        milestoneText = '100 матчей за клуб';
        break;
      }
      final nextGoals = ps.goals + 1;
      if (nextGoals == 10 || nextGoals == 20 || nextGoals == 50) {
        milestonePlayerId = id;
        milestoneText = '$nextGoals ${_plural(nextGoals, 'гол', 'гола', 'голов')} за клуб';
        break;
      }
    }
    flag('milestone', milestonePlayerId != null);

    final matchReport = this.report;
    if (matchReport != null) {
      final isHome = matchReport.homeClubId == state.clubId;
      final userGoals = isHome ? matchReport.homeScore : matchReport.awayScore;
      final opponentGoals = isHome ? matchReport.awayScore : matchReport.homeScore;
      final shootout = matchReport.decidedOnPenalties && userGoals == opponentGoals;
      final homeShootout = matchReport.shootoutHome ?? 0;
      final awayShootout = matchReport.shootoutAway ?? 0;
      final userShootout = isHome ? homeShootout : awayShootout;
      final opponentShootout = isHome ? awayShootout : homeShootout;
      final wonShootout = shootout && userShootout > opponentShootout;
      final lostOrDrew = userGoals < opponentGoals ||
          (shootout && !wonShootout) ||
          (!shootout && userGoals == opponentGoals);
      flag('shootout', shootout);
      flag('shootout_win', wonShootout);
      flag('shootout_loss', shootout && !wonShootout);
      flag('win', userGoals > opponentGoals);
      flag('draw', userGoals == opponentGoals && !shootout);
      flag('loss', userGoals < opponentGoals);
      flag('fan_doubt', lostOrDrew);
      flag('post_pressure', pressure || lostOrDrew);
      flag('goals', userGoals + opponentGoals > 0);

      var redCard = false;
      var yellowCard = false;
      var penalty = false;
      var matchInjury = false;
      var userSubs = false;
      final goals = <MatchEvent>[];
      for (final event in matchReport.events) {
        if (event.type == MatchEventType.redCard) redCard = true;
        if (event.type == MatchEventType.yellowCard) yellowCard = true;
        if (event.type == MatchEventType.injury && event.clubId == state.clubId) {
          matchInjury = true;
        }
        if (event.type == MatchEventType.substitution &&
            event.clubId == state.clubId &&
            event.playerInId != null) {
          userSubs = true;
        }
        if (event.type == MatchEventType.penaltyMissed) penalty = true;
        if (event.type == MatchEventType.goal) goals.add(event);
        final text = event.text.toLowerCase();
        if (text.contains('пенальт') || text.contains('penalty')) penalty = true;
      }
      yellowCard = yellowCard ||
          matchReport.stats.homeYellowCards + matchReport.stats.awayYellowCards > 0;
      flag('red_card', redCard);
      flag('yellow_cards', yellowCard);
      flag('penalty', penalty);
      flag('referee', redCard || penalty);
      flag('match_injury', matchInjury);
      flag('user_subs', userSubs);

      goals.sort((a, b) => a.minute.compareTo(b.minute));
      var diff = 0;
      var prevSign = 0;
      var leadChanged = false;
      var maxUserLead = 0;
      var maxOppLead = 0;
      for (final goal in goals) {
        if (goal.clubId == state.clubId) {
          diff++;
        } else if (goal.clubId != null) {
          diff--;
        }
        final sign = diff > 0 ? 1 : (diff < 0 ? -1 : 0);
        if (prevSign != 0 && sign != 0 && sign != prevSign) leadChanged = true;
        prevSign = sign;
        if (diff > maxUserLead) maxUserLead = diff;
        if (-diff > maxOppLead) maxOppLead = -diff;
      }
      final finalDiff = userGoals - opponentGoals;
      final swing = leadChanged ||
          (maxOppLead > 0 && finalDiff >= 0) ||
          (maxUserLead > 0 && finalDiff <= 0);
      flag('swing', swing);

      final goodStreakPost = winStreak >= 3 || unbeatenStreak >= 3;
      final badStreakPost = lossStreak >= 3 || winlessStreak >= 3;
      flag('good_streak_post', goodStreakPost);
      flag('bad_streak_post', badStreakPost);
      flag('streak_post', goodStreakPost || badStreakPost);
      flag(
        'dressing_pressure',
        (_flags['loss'] ?? false) ||
            badStreak ||
            (_flags['post_pressure'] ?? false),
      );
      flag('dramatic_finish', swing || shootout);
      flag('rotation_post', userSubs || _fixtureCongestion);
      flag('fatigue_post', _fixtureCongestion);
    } else {
      flag('shootout', false);
      flag('shootout_win', false);
      flag('shootout_loss', false);
      flag('win', false);
      flag('draw', false);
      flag('loss', false);
      flag('fan_doubt', false);
      flag('post_pressure', false);
      flag('goals', false);
      flag('red_card', false);
      flag('yellow_cards', false);
      flag('penalty', false);
      flag('referee', false);
      flag('match_injury', false);
      flag('user_subs', false);
      flag('swing', false);
      flag('good_streak_post', false);
      flag('bad_streak_post', false);
      flag('streak_post', false);
      flag('dressing_pressure', false);
      flag('dramatic_finish', false);
      flag('rotation_post', false);
      flag('fatigue_post', false);
    }

    nextOpponentName = _resolveNextOpponent();
    flag('next_opponent', nextOpponentName != null);

    if (badStreak || lossStreak >= 2) {
      fanMoodLabel = 'напряжение на трибунах';
    } else if (goodStreak) {
      fanMoodLabel = 'воодушевление на трибунах';
    } else {
      fanMoodLabel = 'рабочая атмосфера';
    }
    if (state.fanMood <= 40) {
      fanMoodLabel = 'напряжение на трибунах';
    } else if (state.fanMood >= 70) {
      fanMoodLabel = 'воодушевление на трибунах';
    } else {
      fanMoodLabel = 'рабочая атмосфера';
    }
  }

  String? _resolveNextOpponent() {
    final fixtures = _allFixturesOfClub(state.clubId)
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        return a.id.compareTo(b.id);
      });
    final currentId = fixture?.id ?? report?.fixtureId;
    final currentDate = isoDate(date);
    for (final item in fixtures) {
      if (item.id == currentId) continue;
      if (state.results.containsKey(item.id)) continue;
      if (item.date.compareTo(currentDate) < 0) continue;
      final oppId = item.homeClubId == state.clubId ? item.awayClubId : item.homeClubId;
      final name = data.clubById(oppId)?.name;
      if (name != null && name.isNotEmpty) return name;
    }
    return null;
  }

  String _plural(int n, String one, String few, String many) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return one;
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return few;
    return many;
  }

  String _formText(List<String> form) {
    if (form.isEmpty) return 'нет данных';
    return form
        .map((item) => switch (item) {
              'W' => 'В',
              'L' => 'П',
              _ => 'Н',
            })
        .join('-');
  }

  String? _recentEventChoice(String templateId) {
    final ref = DateTime(date.year, date.month, date.day);
    for (final record in state.clubEvents.history) {
      if (record.templateId != templateId) continue;
      if (record.choiceId.isEmpty ||
          record.choiceId == 'expired' ||
          record.choiceId == 'ignore') {
        continue;
      }
      final parsed = DateTime.tryParse(record.date);
      if (parsed == null) continue;
      final day = DateTime(parsed.year, parsed.month, parsed.day);
      if (ref.difference(day).inDays.abs() > 14) continue;
      return record.choiceId;
    }
    return null;
  }

  String reasonFor(String topic) {
    final score = slots['score'] ?? '';
    final opponent = slots['opponent'] ?? 'соперник';
    switch (topic) {
      case 'opponent_form':
        if (matches('opponent_good_form')) {
          return 'Соперник в хорошей форме: ${_formText(opponentForm)}';
        }
        if (matches('opponent_bad_form')) {
          return 'Соперник в кризисе: ${_formText(opponentForm)}';
        }
        return 'Оценка формы $opponent перед матчем';
      case 'rivalry':
        final event = _recentEventChoice('derby_week');
        if (event == 'support_fans') return 'Дерби с $opponent · болельщики заряжены';
        if (event == 'heat_up') return 'Дерби с $opponent · пресса подогревает интерес';
        if (event == 'closed_prep') return 'Дерби с $opponent · закрытая подготовка';
        return 'Дерби с $opponent';
      case 'table_situation':
        return userPosition != null
            ? 'Таблица: ${userPosition!}-е место'
            : 'Турнирная ситуация перед матчем';
      case 'streak':
        if (matches('good_streak')) {
          return '$winStreak ${_plural(winStreak, 'победа', 'победы', 'побед')} подряд';
        }
        if (lossStreak >= 3) {
          return '$lossStreak ${_plural(lossStreak, 'поражение', 'поражения', 'поражений')} подряд';
        }
        return '$winlessStreak ${_plural(winlessStreak, 'матч', 'матча', 'матчей')} без побед';
      case 'pressure':
        return state.boardConfidence < 55
            ? 'Доверие совета: ${state.boardConfidence}%'
            : 'Неудачная серия в последних матчах';
      case 'title_race':
        return userPosition != null
            ? 'Борьба за высокие места: ${userPosition!}-е место'
            : 'Гонка за титул';
      case 'cup':
        return _isEuropean ? 'Еврокубковый матч' : 'Кубковый матч';
      case 'rotation':
        if (_fixtureCongestion) {
          return _denseCalendar
              ? '$matchesInTenDays ${_plural(matchesInTenDays, 'матч', 'матча', 'матчей')} за 10 дней'
              : 'Низкая свежесть состава: ${avgFitness.round()}';
        }
        return _isCup ? 'Кубковый матч' : 'Плотность календаря';
      case 'injuries':
        return 'В лазарете: $injuredCount ${_plural(injuredCount, 'игрок', 'игрока', 'игроков')}';
      case 'suspensions':
        return 'Дисквалифицированы: $suspendedCount ${_plural(suspendedCount, 'игрок', 'игрока', 'игроков')}';
      case 'lineup_tactics':
        return 'Тактика на матч с $opponent';
      case 'transfer_rumors':
        if (matches('transfer_rumor')) return 'Реальный слух в прессе';
        if (matches('transfer_outgoing')) return 'Интерес к игрокам клуба';
        if (matches('transfer_interest')) return 'Наблюдение за игроками';
        return 'Истекающий контракт игрока';
      case 'key_player':
        return 'Лидер команды: ${slots['bestPlayer']}';
      case 'fans_expectations':
        if (matches('fan_mood_low')) {
          return 'Настроение болельщиков: ${state.fanMood}/100';
        }
        if (matches('fan_doubt_pre')) {
          return 'Болельщики сомневаются после неудач';
        }
        return 'Ожидания болельщиков перед матчем';
      case 'coach_future':
        if (matches('coach_pressure')) {
          return state.boardConfidence < 55
              ? 'Доверие совета: ${state.boardConfidence}%'
              : 'Давление после серии неудач';
        }
        return 'Планы тренера на сезон';
      case 'fatigue':
        return _denseCalendar
            ? '$matchesInTenDays ${_plural(matchesInTenDays, 'матч', 'матча', 'матчей')} за 10 дней'
            : 'Средняя свежесть состава: ${avgFitness.round()}';
      case 'ex_club':
        return exPlayerId != null
            ? 'Игрок против бывшего клуба: ${slots['exPlayer']}'
            : 'Дерби с $opponent';
      case 'motivation':
        return 'Подготовка к матчу с $opponent';
      case 'style_of_play':
        return 'Тактический разбор: $opponentStyleLabel';
      case 'promise_followup':
        return 'Обещание тренера: ${slots['promise']}';
      case 'return_from_injury':
        return 'Возвращение после травмы: ${slots['returnedPlayer']}';
      case 'milestone':
        return '${slots['milestonePlayer']}: ${slots['milestone']}';
      case 'new_signing':
        return 'Новичок команды: ${slots['newSigning']}';
      case 'six_pointer':
        return 'Соседи внизу таблицы, разрыв $pointsGap ${_plural(pointsGap, 'очко', 'очка', 'очков')}';
      case 'top_clash':
        return 'Соседи наверху таблицы, разрыв $pointsGap ${_plural(pointsGap, 'очко', 'очка', 'очков')}';
      case 'opponent_manager':
        return 'Тренер соперника: $opponentCoachName';
      case 'opponent_new_manager':
        return 'Соперник сменил тренера: $opponentCoachName';
      case 'result_win':
        return 'Победа $score над $opponent';
      case 'result_draw':
        return 'Ничья $score с $opponent';
      case 'result_loss':
        return 'Поражение $score от $opponent';
      case 'result_shootout_win':
        return 'Победа по пенальти ${slots['shootout']}';
      case 'result_shootout_loss':
        return 'Поражение по пенальти ${slots['shootout']}';
      case 'performance':
        return 'Разбор игры с $opponent';
      case 'turning_point':
        return 'Ключевые эпизоды матча с $opponent';
      case 'substitutions':
        return 'Замены в матче с $opponent';
      case 'best_player':
        return 'Лучший игрок матча: ${slots['bestPlayer']}';
      case 'worst_player':
        return 'Оценка игры: ${slots['worstPlayer']}';
      case 'defense_attack':
        return 'Баланс обороны и атаки';
      case 'refereeing':
        return matches('red_card') ? 'Удаление в матче' : 'Спорный эпизод в матче';
      case 'match_injury':
        return 'Травма по ходу матча: ${slots['injuredPlayer']}';
      case 'comeback_collapse':
        return 'Ход матча менялся';
      case 'streak_post':
        if (matches('good_streak_post')) {
          return '$winStreak ${_plural(winStreak, 'победа', 'победы', 'побед')} подряд';
        }
        return '$lossStreak ${_plural(lossStreak, 'поражение', 'поражения', 'поражений')} подряд';
      case 'prospects':
        return userPosition != null
            ? 'Таблица: ${userPosition!}-е место'
            : 'Турнирные перспективы после матча';
      case 'pressure_post':
        return 'Давление после результата $score';
      case 'rotation_post':
        if (matches('user_subs')) return 'Замены в матче';
        if (_fixtureCongestion) return 'Плотность календаря и свежесть';
        return 'Свежесть состава';
      case 'debutant':
        return 'Молодой игрок: ${slots['subPlayer']}';
      case 'promises_post':
        return 'Обещание тренера: ${slots['promise']}';
      case 'next_opponent':
        return 'Следующий матч с ${slots['nextOpponent']}';
      case 'dressing_room':
        if (matches('loss')) return 'Поражение $score';
        if (matches('win')) return 'Победа $score';
        if (matches('draw')) return 'Ничья $score';
        return 'Атмосфера в раздевалке';
      case 'fatigue_post':
        return _fixtureCongestion
            ? 'Плотность календаря и свежесть'
            : 'Свежесть после матча';
      case 'fans_post':
        if (matches('fan_mood_low')) {
          return 'Настроение болельщиков: ${state.fanMood}/100';
        }
        return matches('fan_doubt')
            ? 'Результат $score вызвал вопросы болельщиков'
            : 'Поддержка болельщиков на матче с $opponent';
    }
    return 'Подготовка к матчу с $opponent';
  }

  Map<String, String> _buildSlots() {
    final report = this.report;
    final bestName = _playerName(bestPlayerId, 'лидер команды');
    final worstName = _playerName(worstPlayerId, bestName);
    final youngsterName = _playerName(youngsterId, bestName);
    final subName = _playerName(subPlayerId, bestName);
    final keyName = _playerName(keyPlayerId, bestName);
    final injuredName = _playerName(injuredPlayerId, 'травмированный игрок');
    final sentOffName = _playerName(sentOffPlayerId, 'удалённый игрок');
    final returnedName = _playerName(returnedPlayerId, 'вернувшийся игрок');
    final milestoneName = _playerName(milestonePlayerId, 'игрок команды');
    final newSigningName = _playerName(newSigningId, 'новичок');
    final exPlayerName = _playerName(exPlayerId, 'игрок команды');
    var score = '0:0';
    var shootout = '';
    var result = 'результат';
    if (report != null) {
      final isHome = report.homeClubId == state.clubId;
      final userGoals = isHome ? report.homeScore : report.awayScore;
      final opponentGoals = isHome ? report.awayScore : report.homeScore;
      score = '$userGoals:$opponentGoals';
      if (report.decidedOnPenalties && userGoals == opponentGoals) {
        final homeShootout = report.shootoutHome ?? 0;
        final awayShootout = report.shootoutAway ?? 0;
        final userShootout = isHome ? homeShootout : awayShootout;
        final opponentShootout = isHome ? awayShootout : homeShootout;
        shootout = '$userShootout:$opponentShootout';
        result = userShootout > opponentShootout ? 'победа по пенальти' : 'поражение по пенальти';
      } else {
        result = userGoals > opponentGoals
            ? 'победа'
            : userGoals == opponentGoals
                ? 'ничья'
                : 'поражение';
      }
    }
    final venue = fixture != null
        ? (fixture!.awayClubId == state.clubId ? 'в гостях' : 'дома')
        : (report != null
            ? (report.awayClubId == state.clubId ? 'в гостях' : 'дома')
            : '');
    final promise = state.pressMemory.latestPromise;
    return {
      'club': '«$userClubName»',
      'opponent': '«$opponentName»',
      'competition': competitionName,
      'score': score,
      'shootout': shootout,
      'result': result,
      'bestPlayer': bestName,
      'worstPlayer': worstName,
      'player': youngsterName,
      'subPlayer': subName,
      'keyPlayer': keyName,
      'injuredPlayer': injuredName,
      'sentOffPlayer': sentOffName,
      'returnedPlayer': returnedName,
      'returnedWeeks': '${returnedWeeks > 0 ? returnedWeeks : 2}',
      'milestonePlayer': milestoneName,
      'milestone': milestoneText.isNotEmpty ? milestoneText : 'круглую дату',
      'newSigning': newSigningName,
      'exPlayer': exPlayerName,
      'pointsGap': '${pointsGap > 0 ? pointsGap : 1}',
      'userPosition': userPosition?.toString() ?? positionText ?? '—',
      'opponentPosition': opponentPosition?.toString() ?? '—',
      'opponentCoach': opponentCoachName,
      'opponentStyle': opponentStyleLabel,
      'opponentFormation': opponentFormationLabel,
      'fanMood': '${state.fanMood}/100',
      'talkMood': talkMoodLine.isEmpty ? 'рабочий настрой' : talkMoodLine,
      'nextOpponent': nextOpponentName == null
          ? '«следующий соперник»'
          : '«$nextOpponentName»',
      'promise': promise?.label ?? 'данное обещание',
      'lastAnswer': _shortText(state.pressMemory.latestAnswer?.answerText ?? 'прошлые слова', 90),
      'coach': state.coachName,
      'position': positionText ?? '—',
      'venue': venue,
    };
  }

  String _playerName(String? id, String fallback) {
    if (id == null) return fallback;
    final player = data.playerById(id);
    if (player == null) return fallback;
    final short = player.shortName.trim();
    return short.isNotEmpty ? short : player.name;
  }

  static String _shortText(String value, int maxLength) {
    final normalized = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.length <= maxLength) return normalized;
    return '${normalized.substring(0, maxLength - 1).trimRight()}…';
  }
}
