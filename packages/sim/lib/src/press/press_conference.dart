import 'dart:math';

import '../engine/cup_engine.dart';
import '../engine/european_cup_engine.dart';
import '../engine/league_table.dart';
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
  });

  final String id;
  final String title;
  final bool preMatch;
  final String fixtureId;
  final String date;
  final List<PressQuestion> questions;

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
  static String apply(CareerState state, PressQuestion question, PressAnswer answer) {
    // Повторное применение того же вопроса в тот же день не удваивает эффект.
    final today = state.isoDateValue;
    final guardKey = 'press:$today:${question.id}';
    final alreadyApplied = question.id.isNotEmpty &&
        (state.talkHistory.contains(guardKey) ||
            state.pressMemory.recentAnswers.any(
              (a) => a.questionId == question.id && a.date == today,
            ));
    if (alreadyApplied) return answer.reaction;
    if (question.id.isNotEmpty) {
      state.talkHistory.add(guardKey);
      if (state.talkHistory.length > CareerState.maxTalkHistory) {
        state.talkHistory.removeRange(
          0,
          state.talkHistory.length - CareerState.maxTalkHistory,
        );
      }
    }
    if (answer.teamMoraleDelta != 0) {
      for (final entry in state.players.entries) {
        final ps = entry.value;
        if (ps.clubId != state.clubId) continue;
        ps.addMorale(answer.teamMoraleDelta * 0.5);
      }
    }
    final targetId = question.targetPlayerId;
    if (targetId != null && answer.targetMoraleDelta != 0) {
      final target = state.playerState(targetId);
      if (target != null && target.clubId == state.clubId) {
        target.addMorale(answer.targetMoraleDelta);
      }
    }
    return answer.reaction;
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
    _rememberResponses(state, responses, date, parsedDate);
    if (skipped) {
      state.mediaMemory.pressure = (state.mediaMemory.pressure + 1).clamp(0, 100);
    }
    return record;
  }

  static void _rememberResponses(
    CareerState state,
    List<PressResponseRecord> responses,
    String date,
    DateTime parsedDate,
  ) {
    if (responses.isEmpty) return;
    var pressureDelta = 0;
    for (final response in responses) {
      if (response.questionId.isNotEmpty) state.pressMemory.rememberQuestion(response.questionId);
      state.pressMemory.rememberTopic(response.topic, parsedDate);
      state.pressMemory.rememberAnswer(PressAnswerMemory(
        date: date,
        topic: response.topic,
        questionId: response.questionId,
        answerText: response.answerText,
        tone: response.tone,
        promise: response.promise,
      ));
      final promise = response.promise;
      if (promise != null && promise.isNotEmpty) {
        state.pressMemory.rememberPromise(PressPromise(
          date: date,
          key: promise,
          answerText: response.answerText,
          deadline: isoDate(parsedDate.add(const Duration(days: 28))),
          status: PressPromise.active,
        ));
      }
      pressureDelta += _pressureDeltaForTone(response.tone);
    }
    state.mediaMemory.pressure = (state.mediaMemory.pressure + pressureDelta).clamp(0, 100);
  }

  static int _pressureDeltaForTone(String tone) {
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
      final outlet = _pickOutlet(outlets, usedOutlets, rng);
      final journalist = outlet.authors[rng.nextInt(outlet.authors.length)];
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
        'result_win' || 'result_draw' || 'result_loss' || 'result_shootout_win' =>
          ctx.bestPlayerId,
        _ => null,
      };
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
        followUp: _buildFollowUp(
          questionId: questionId,
          topic: topic,
          journalistName: journalist,
          outletId: outlet.id,
          slots: ctx.slots,
          rng: rng,
        ),
      );
      questions.add(question);
    }
    final opponentName = ctx.opponentName;
    final title = preMatch
        ? 'Пресс-конференция перед матчем с $opponentName'
        : 'Послематчевая пресс-конференция';
    return PressConference(
      title: title,
      preMatch: preMatch,
      questions: questions,
      fixtureId: fixture?.id ?? report?.fixtureId ?? '',
      date: isoDate(date),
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

  static NewsOutlet _pickOutlet(List<NewsOutlet> outlets, Set<String> used, Random rng) {
    final fresh = [
      for (final outlet in outlets)
        if (!used.contains(outlet.id)) outlet,
    ];
    final pool = fresh.isNotEmpty ? fresh : outlets;
    final outlet = pool[rng.nextInt(pool.length)];
    used.add(outlet.id);
    return outlet;
  }

  static PressQuestion _buildFollowUp({
    required String questionId,
    required PressTopicTemplate topic,
    required String journalistName,
    required String outletId,
    required Map<String, String> slots,
    required Random rng,
  }) {
    const prompts = [
      'Вы ответили довольно эмоционально. Можете уточнить свою мысль?',
      'Звучит громко. Готовы повторить это и объяснить, что имеете в виду?',
      'Ваш ответ прозвучал неоднозначно. Ответьте, пожалуйста, прямо: что вы имели в виду?',
      'Пресса хочет понять вас правильно. Не могли бы вы сформулировать точнее?',
      'Вы ответили резко. Не боитесь, что эти слова разойдутся по заголовкам?',
      'Можно ли считать ваш ответ обещанием?',
      'Ваши слова прозвучали как вызов. Кому именно вы его бросили?',
      'Не кажется ли вам, что сейчас важнее спокойствие, чем громкие фразы?',
    ];
    final prompt = prompts[rng.nextInt(prompts.length)];
    const followUpAnswers = [
      PressAnswer(
        id: 'clarify',
        text: 'Я сказал то, что думаю, и готов повторить: команда играет по моему плану.',
        reaction: 'Пресса отметила твёрдость тренера, но не все оценили резкость.',
        tone: PressTones.confident,
        mediaImpression: 'уверенная риторика',
        tags: [PressTones.confident],
      ),
      PressAnswer(
        id: 'calm',
        text: 'Если мои слова прозвучали резко, готов уточнить: отвечаю за результат и работу команды.',
        reaction: 'Журналисты оценили готовность тренера к диалогу.',
        tone: PressTones.accountable,
        mediaImpression: 'готовность отвечать за результат',
        tags: [PressTones.accountable],
      ),
      PressAnswer(
        id: 'evasive',
        text: 'Я уже всё сказал. Добавить мне нечего.',
        reaction: 'Ответ лишь усилил ощущение, что тренер уходит от темы.',
        tone: PressTones.evasive,
        mediaImpression: 'уход от ответа',
        tags: [PressTones.evasive],
      ),
      PressAnswer(
        id: 'conflict',
        text: 'Не вижу смысла продолжать этот разговор в таком тоне.',
        reaction: 'Короткая перепалка с журналистом попадёт в заголовки.',
        tone: PressTones.conflict,
        mediaImpression: 'конфликт с прессой',
        tags: [PressTones.conflict],
      ),
      PressAnswer(
        id: 'humble',
        text: 'Возможно, я сказал лишнего. Команде важнее спокойная работа.',
        reaction: 'Пресса оценила готовность тренера признать резкость.',
        tone: PressTones.humble,
        mediaImpression: 'скромная оценка',
        tags: [PressTones.humble],
      ),
    ];
    return PressQuestion(
      id: '$questionId:followup',
      topic: topic.topic,
      topicLabel: topic.label,
      text: fillPressTemplate(prompt, slots),
      journalistName: journalistName,
      outletId: outletId,
      intensity: min(3, topic.intensity + 1),
      answers: followUpAnswers,
    );
  }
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

  String? bestPlayerId;
  String? worstPlayerId;
  String? youngsterId;
  String? injuredPlayerId;
  String? sentOffPlayerId;
  String? subPlayerId;
  String? keyPlayerId;
  String? nextOpponentName;
  String? positionText;
  final Map<String, bool> _flags = {};

  bool matches(String condition) => _flags[condition] ?? condition == 'always';

  bool get notablePostMatch =>
      (report != null &&
          (matches('referee') || matches('swing') || matches('shootout'))) ||
      matches('derby');

  String _resolveOpponentName() {
    final fixture = this.fixture;
    if (fixture != null) {
      final opponentId = fixture.homeClubId == state.clubId
          ? fixture.awayClubId
          : fixture.homeClubId;
      return data.clubById(opponentId)?.name ?? 'соперник';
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
          if (entry.value.clubId == state.clubId && entry.value.isAvailable) entry.key,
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
      best = rated.entries
          .reduce((a, b) => b.value > a.value ? b : a)
          .key;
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

  void _resolveConditions() {
    bool flag(String key, bool value) => _flags[key] = value;
    flag('always', true);

    final fixture = this.fixture;
    var isCup = false;
    var isDerby = false;
    if (fixture != null) {
      isCup = CupEngine.competitionForFixture(fixture) != null ||
          EuropeanCupEngine.competitionForFixture(fixture) != null;
      final home = data.clubById(fixture.homeClubId);
      final away = data.clubById(fixture.awayClubId);
      if (home != null && away != null) {
        isDerby = home.rivalClubIds.contains(away.id) || away.rivalClubIds.contains(home.id);
      }
    }
    flag('cup', isCup);
    flag('derby', isDerby);
    flag('transfer_window', TransferCalendar.isOpen(date));

    var hasInjury = false;
    var hasSuspension = false;
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != state.clubId) continue;
      if (ps.injuryWeeks > 0) hasInjury = true;
      if (ps.suspensionMatches > 0) hasSuspension = true;
    }
    flag('injury', hasInjury);
    flag('suspension', hasSuspension);
    flag('promise', state.pressMemory.latestPromise != null);
    flag('best_player', bestPlayerId != null);
    flag('worst_player', worstPlayerId != null);
    flag('youngster', youngsterId != null);

    final club = data.clubById(state.clubId);
    final leagueId = club?.leagueId;
    final table = leagueId == null ? const <TableRow>[] : LeagueTable.compute(data, state, leagueId);
    final index = table.indexWhere((row) => row.clubId == state.clubId);
    final row = index >= 0 ? table[index] : null;
    final position = index >= 0 ? index + 1 : null;
    positionText = position?.toString();
    final badForm = row != null && row.lastFive.where((item) => item == 'L').length >= 3;
    flag('pressure', state.boardConfidence < 55 || badForm);
    flag('title_race', row != null && row.played >= 3 && position != null && position <= 6);

    final report = this.report;
    if (report != null) {
      final isHome = report.homeClubId == state.clubId;
      final userGoals = isHome ? report.homeScore : report.awayScore;
      final opponentGoals = isHome ? report.awayScore : report.homeScore;
      final shootout = report.decidedOnPenalties && userGoals == opponentGoals;
      final homeShootout = report.shootoutHome ?? 0;
      final awayShootout = report.shootoutAway ?? 0;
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
      flag('post_pressure', (_flags['pressure'] ?? false) || lostOrDrew);
      flag('goals', userGoals + opponentGoals > 0);

      var redCard = false;
      var yellowCard = false;
      var penalty = false;
      var matchInjury = false;
      var userSubs = false;
      final goals = <MatchEvent>[];
      for (final event in report.events) {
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
          report.stats.homeYellowCards + report.stats.awayYellowCards > 0;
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
    }

    nextOpponentName = _resolveNextOpponent();
    flag('next_opponent', nextOpponentName != null);
  }

  String? _resolveNextOpponent() {
    final byId = <String, Fixture>{};
    for (final item in data.fixturesOfClub(state.clubId)) {
      byId[item.id] = item;
    }
    for (final item in state.fixtures) {
      if (item.homeClubId == state.clubId || item.awayClubId == state.clubId) {
        byId[item.id] = item;
      }
    }
    final fixtures = byId.values.toList()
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
      final opponentId = item.homeClubId == state.clubId ? item.awayClubId : item.homeClubId;
      final name = data.clubById(opponentId)?.name;
      if (name != null && name.isNotEmpty) return name;
    }
    return null;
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
