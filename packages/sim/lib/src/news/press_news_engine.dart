import 'dart:math';

import '../engine/league_table.dart';
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/news_models.dart';
import '../press/press_models.dart';
import 'news_outlets.dart';
import 'press_news_text_bank_expanded.dart';

/// Превращает сохранённые пресс-конференции тренера в материалы СМИ:
/// новость с цитатами, колонку/мнение и (при необходимости) реакцию или
/// альтернативный взгляд. Учитывает разрыв между славой/ожиданиями и
/// результатами, тон ответов, обещания и пропуск общения с прессой.
class PressNewsEngine {
  const PressNewsEngine._();

  static const int _maxArticlesPerConference = 3;

  static List<NewsArticle> processPending(
    GameData data,
    CareerState state, {
    required DateTime date,
  }) {
    final generated = <NewsArticle>[];
    final pending = [
      for (final record in state.pressHistory.reversed)
        if (!record.covered) record,
    ];
    for (final record in pending) {
      final articles = _generate(data, state, record, date);
      generated.addAll(articles);
      record.coveredDate = isoDate(date);
    }
    return generated;
  }

  static List<NewsArticle> _generate(
    GameData data,
    CareerState state,
    PressConferenceRecord record,
    DateTime date,
  ) {
    final facts = _CoverageFacts(data: data, state: state, record: record);
    final storyId = 'story:${record.id}';
    final promiseKey = _promiseKeyOf(record);
    final threadId = promiseKey != null
        ? 'thread:promise:$promiseKey'
        : (record.fixtureId.isNotEmpty
            ? 'thread:press:${record.fixtureId}'
            : 'thread:press:${record.date}');
    PressResponseRecord? promiseResponse;
    if (promiseKey != null) {
      for (final response in record.responses) {
        if (response.promise == promiseKey) {
          promiseResponse = response;
          break;
        }
      }
    }
    final sourceResponse =
        promiseResponse ?? (record.responses.isEmpty ? null : record.responses.first);
    final usedOutlets = <String>{};
    final specs = <_ArticleSpec>[];

    final reportOutlets = ['football_herald', 'match_center', 'world_football', 'tribuna'];
    final reportOutlet = _pickOutlet(reportOutlets, usedOutlets, facts.rng);
    specs.add(_buildReport(
      data: data,
      state: state,
      record: record,
      facts: facts,
      storyId: storyId,
      threadId: threadId,
      sourceResponse: sourceResponse,
      outlet: reportOutlet,
      date: date,
    ));

    if (facts.record.skipped) {
      final angle = facts.critical ? _ColumnAngle.critical : _ColumnAngle.skeptical;
      final outlet = _pickOutlet(
        angle == _ColumnAngle.critical
            ? ['zheltaya_kartochka', 'tactical_board', 'fan_voice', 'tribuna']
            : ['football_herald', 'tactical_board', 'world_football', 'sport_arbiter'],
        usedOutlets,
        facts.rng,
      );
      specs.add(_buildColumn(
        state: state,
        record: record,
        facts: facts,
        storyId: storyId,
        threadId: threadId,
        sourceResponse: sourceResponse,
        outlet: outlet,
        angle: angle,
        date: date,
      ));
    } else if (facts.scandalous) {
      final reactionOutlet = _pickOutlet(
        ['zheltaya_kartochka', 'fan_voice', 'tribuna', 'sport_arbiter'],
        usedOutlets,
        facts.rng,
      );
      specs.add(_buildReaction(
        state: state,
        record: record,
        facts: facts,
        storyId: storyId,
        threadId: threadId,
        sourceResponse: sourceResponse,
        outlet: reactionOutlet,
        date: date,
      ));
      final angle = facts.critical
          ? _ColumnAngle.defense
          : (facts.positive ? _ColumnAngle.counter : _ColumnAngle.skeptical);
      final outlet = _pickOutlet(
        _outletsForAngle(angle),
        usedOutlets,
        facts.rng,
      );
      specs.add(_buildColumn(
        state: state,
        record: record,
        facts: facts,
        storyId: storyId,
        threadId: threadId,
        sourceResponse: sourceResponse,
        outlet: outlet,
        angle: angle,
        date: date,
      ));
    } else if (facts.critical && (facts.strongMismatch || facts.pressure)) {
      final criticalOutlet = _pickOutlet(
        _outletsForAngle(_ColumnAngle.critical),
        usedOutlets,
        facts.rng,
      );
      specs.add(_buildColumn(
        state: state,
        record: record,
        facts: facts,
        storyId: storyId,
        threadId: threadId,
        sourceResponse: sourceResponse,
        outlet: criticalOutlet,
        angle: _ColumnAngle.critical,
        date: date,
      ));
      final defenseOutlet = _pickOutlet(
        _outletsForAngle(_ColumnAngle.defense),
        usedOutlets,
        facts.rng,
      );
      specs.add(_buildColumn(
        state: state,
        record: record,
        facts: facts,
        storyId: storyId,
        threadId: threadId,
        sourceResponse: sourceResponse,
        outlet: defenseOutlet,
        angle: _ColumnAngle.defense,
        date: date,
      ));
    } else if (facts.positive && facts.strongMismatch) {
      final supportiveOutlet = _pickOutlet(
        _outletsForAngle(_ColumnAngle.supportive),
        usedOutlets,
        facts.rng,
      );
      specs.add(_buildColumn(
        state: state,
        record: record,
        facts: facts,
        storyId: storyId,
        threadId: threadId,
        sourceResponse: sourceResponse,
        outlet: supportiveOutlet,
        angle: _ColumnAngle.supportive,
        date: date,
      ));
      final counterOutlet = _pickOutlet(
        _outletsForAngle(_ColumnAngle.counter),
        usedOutlets,
        facts.rng,
      );
      specs.add(_buildColumn(
        state: state,
        record: record,
        facts: facts,
        storyId: storyId,
        threadId: threadId,
        sourceResponse: sourceResponse,
        outlet: counterOutlet,
        angle: _ColumnAngle.counter,
        date: date,
      ));
    } else {
      final angle = facts.mood == 'critical'
          ? _ColumnAngle.critical
          : facts.mood == 'skeptical'
              ? _ColumnAngle.skeptical
              : facts.mood == 'positive' || facts.mood == 'supportive'
                  ? _ColumnAngle.positive
                  : _ColumnAngle.neutral;
      final outlet = _pickOutlet(_outletsForAngle(angle), usedOutlets, facts.rng);
      specs.add(_buildColumn(
        state: state,
        record: record,
        facts: facts,
        storyId: storyId,
        threadId: threadId,
        sourceResponse: sourceResponse,
        outlet: outlet,
        angle: angle,
        date: date,
      ));
    }

    final limited = specs.take(_maxArticlesPerConference).toList();
    // Первая статья плана должна оказаться верхней в ленте (addArticle кладёт в начало).
    final emitted = <NewsArticle>[];
    for (final spec in limited.reversed) {
      emitted.insert(0, _emit(state, spec, facts.rng));
    }
    return emitted;
  }

  static _ArticleSpec _buildReport({
    required GameData data,
    required CareerState state,
    required PressConferenceRecord record,
    required _CoverageFacts facts,
    required String storyId,
    required String threadId,
    required PressResponseRecord? sourceResponse,
    required NewsOutlet outlet,
    required DateTime date,
  }) {
    final rng = Random(stableHash(
      'pressnews|${state.careerSeed}|${state.season}|${record.id}|report|${outlet.id}',
    ));
    final bank = _reportBank(facts.mood);
    final slots = facts.slots;
    final headline = _fill(
      _pickTemplate(state, rng, 'press_report_headline:${outlet.id}:${facts.mood}', bank.headlines),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'press_report_lead:${outlet.id}:${facts.mood}', bank.leads),
      slots,
    );
    final paragraphs = <String>[
      _fill(
        _pickTemplate(state, rng, 'press_report_opener:${outlet.id}:${facts.mood}', bank.openers),
        slots,
      ),
      facts.contextLine,
    ];
    if (!record.skipped) {
      paragraphs.addAll(_quoteParagraphs(state, record, facts, outlet, rng));
      if (facts.unfulfilledPromise) {
        paragraphs.add(_fill(
          _pickTemplate(state, rng, 'press_promise_critical:${outlet.id}', PressNewsTextBankExpanded.promiseCriticalLines),
          slots,
        ));
      } else if (facts.positive && facts.promiseLabel != null) {
        paragraphs.add(_fill(
          _pickTemplate(state, rng, 'press_promise_positive:${outlet.id}', PressNewsTextBankExpanded.promisePositiveLines),
          slots,
        ));
      }
      paragraphs.add(_fill(
        _pickTemplate(state, rng, 'press_report_verdict:${outlet.id}:${facts.mood}', bank.verdicts),
        slots,
      ));
    } else {
      if (facts.promiseLabel != null && (facts.critical || facts.pressure)) {
        paragraphs.add(_fill(
          _pickTemplate(state, rng, 'press_skipped_pressure:${outlet.id}', PressNewsTextBankExpanded.skippedPoorPressureLines),
          slots,
        ));
      }
      paragraphs.add(_fill(
        _pickTemplate(state, rng, 'press_report_verdict:${outlet.id}:${facts.mood}', bank.verdicts),
        slots,
      ));
    }
    final important = facts.impactful;
    return _ArticleSpec(
      outlet: outlet,
      storyId: storyId,
      threadId: threadId,
      headline: headline,
      lead: lead,
      body: paragraphs.where((p) => p.trim().isNotEmpty).join('\n\n'),
      tone: bank.tone,
      importance: important ? 3 : 2,
      relatedClubIds: facts.relatedClubIds,
      relatedPlayerIds: facts.relatedPlayerIds,
      competitionId: facts.fixture?.leagueId,
      fixtureId: record.fixtureId.isEmpty ? null : record.fixtureId,
      date: date,
      sourceConferenceId: record.id,
      sourceQuestionId: sourceResponse?.questionId,
      sourceAnswerId: sourceResponse?.answerId,
    );
  }

  static _ArticleSpec _buildColumn({
    required CareerState state,
    required PressConferenceRecord record,
    required _CoverageFacts facts,
    required String storyId,
    required String threadId,
    required PressResponseRecord? sourceResponse,
    required NewsOutlet outlet,
    required _ColumnAngle angle,
    required DateTime date,
  }) {
    final rng = Random(stableHash(
      'pressnews|${state.careerSeed}|${state.season}|${record.id}|column|${angle.key}|${outlet.id}',
    ));
    final bank = _columnBank(angle);
    final slots = facts.slots;
    final headline = _fill(
      _pickTemplate(state, rng, 'press_column_headline:${outlet.id}:${angle.key}', bank.headlines),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'press_column_lead:${outlet.id}:${angle.key}', bank.leads),
      slots,
    );
    final paragraphs = <String>[
      _fill(
        _pickTemplate(state, rng, 'press_column_opener:${outlet.id}:${angle.key}', bank.openers),
        slots,
      ),
      facts.contextLine,
    ];
    if (!record.skipped) {
      final quotes = _quoteParagraphs(state, record, facts, outlet, rng, limit: 1);
      if (quotes.isNotEmpty) paragraphs.add(quotes.first);
      if (facts.unfulfilledPromise) {
        paragraphs.add(_fill(
          _pickTemplate(state, rng, 'press_promise_critical:${outlet.id}:${angle.key}', PressNewsTextBankExpanded.promiseCriticalLines),
          slots,
        ));
      } else if (facts.positive && facts.promiseLabel != null) {
        paragraphs.add(_fill(
          _pickTemplate(state, rng, 'press_promise_positive:${outlet.id}:${angle.key}', PressNewsTextBankExpanded.promisePositiveLines),
          slots,
        ));
      }
    } else if (facts.promiseLabel != null && facts.critical && angle == _ColumnAngle.critical) {
      paragraphs.add(_fill(
        _pickTemplate(state, rng, 'press_skipped_pressure:${outlet.id}:column', PressNewsTextBankExpanded.skippedPoorPressureLines),
        slots,
      ));
    }
    paragraphs.add(_fill(
      _pickTemplate(state, rng, 'press_column_verdict:${outlet.id}:${angle.key}', bank.verdicts),
      slots,
    ));
    final important = facts.impactful && angle != _ColumnAngle.defense && angle != _ColumnAngle.counter;
    return _ArticleSpec(
      outlet: outlet,
      storyId: storyId,
      threadId: threadId,
      headline: headline,
      lead: lead,
      body: paragraphs.where((p) => p.trim().isNotEmpty).join('\n\n'),
      tone: bank.tone,
      importance: important ? 3 : 2,
      relatedClubIds: facts.relatedClubIds,
      relatedPlayerIds: facts.relatedPlayerIds,
      competitionId: facts.fixture?.leagueId,
      fixtureId: record.fixtureId.isEmpty ? null : record.fixtureId,
      date: date,
      sourceConferenceId: record.id,
      sourceQuestionId: sourceResponse?.questionId,
      sourceAnswerId: sourceResponse?.answerId,
    );
  }

  static _ArticleSpec _buildReaction({
    required CareerState state,
    required PressConferenceRecord record,
    required _CoverageFacts facts,
    required String storyId,
    required String threadId,
    required PressResponseRecord? sourceResponse,
    required NewsOutlet outlet,
    required DateTime date,
  }) {
    final rng = Random(stableHash(
      'pressnews|${state.careerSeed}|${state.season}|${record.id}|reaction|${outlet.id}',
    ));
    final slots = facts.slots;
    final headline = _fill(
      _pickTemplate(state, rng, 'press_reaction_headline:${outlet.id}', PressNewsTextBankExpanded.scandalHeadlines),
      slots,
    );
    final lead = _fill(
      _pickTemplate(state, rng, 'press_reaction_lead:${outlet.id}', PressNewsTextBankExpanded.scandalLeads),
      slots,
    );
    final paragraphs = <String>[];
    paragraphs.add(_fill(
      _pickTemplate(state, rng, 'press_reaction_opener:${outlet.id}', PressNewsTextBankExpanded.scandalOpeners),
      slots,
    ));
    final sharp = [
      for (final response in record.responses)
        if (PressTones.triggersFollowUp(response.tone) || response.tone == PressTones.aggressive) response,
    ];
    final selected = sharp.isEmpty ? record.responses : sharp;
    for (final response in selected.take(2)) {
      paragraphs.add(_fill(
        _pickTemplate(state, rng, 'press_reaction_quote:${outlet.id}', PressNewsTextBankExpanded.quoteWrappers),
        {
          ...slots,
          'quote': response.answerText,
          'coach': facts.coachName,
        },
      ));
    }
    paragraphs.add(_fill(
      _pickTemplate(state, rng, 'press_reaction_verdict:${outlet.id}', PressNewsTextBankExpanded.scandalVerdicts),
      slots,
    ));
    return _ArticleSpec(
      outlet: outlet,
      storyId: storyId,
      threadId: threadId,
      headline: headline,
      lead: lead,
      body: paragraphs.where((p) => p.trim().isNotEmpty).join('\n\n'),
      tone: 'negative',
      importance: 3,
      relatedClubIds: facts.relatedClubIds,
      relatedPlayerIds: facts.relatedPlayerIds,
      competitionId: facts.fixture?.leagueId,
      fixtureId: record.fixtureId.isEmpty ? null : record.fixtureId,
      date: date,
      sourceConferenceId: record.id,
      sourceQuestionId: sourceResponse?.questionId,
      sourceAnswerId: sourceResponse?.answerId,
    );
  }

  static NewsArticle _emit(
    CareerState state,
    _ArticleSpec spec,
    Random rng,
  ) {
    final outlet = spec.outlet;
    final author = outlet.authors.isEmpty ? '' : outlet.authors[rng.nextInt(outlet.authors.length)];
    state.mediaMemory.rememberStory(spec.storyId);
    return state.addArticle(
      category: 'media',
      headline: spec.headline,
      lead: spec.lead,
      body: spec.body,
      outletId: outlet.id,
      authorName: author,
      storyId: spec.storyId,
      threadId: spec.threadId,
      sourceConferenceId: spec.sourceConferenceId,
      sourceQuestionId: spec.sourceQuestionId,
      sourceAnswerId: spec.sourceAnswerId,
      tone: spec.tone,
      importance: spec.importance,
      relatedClubIds: spec.relatedClubIds,
      relatedPlayerIds: spec.relatedPlayerIds,
      competitionId: spec.competitionId,
      fixtureId: spec.fixtureId,
      date: spec.date,
    );
  }

  static List<String> _quoteParagraphs(
    CareerState state,
    PressConferenceRecord record,
    _CoverageFacts facts,
    NewsOutlet outlet,
    Random rng, {
    int limit = 3,
  }) {
    final result = <String>[];
    for (final response in record.responses.take(limit)) {
      final text = response.answerText.trim();
      if (text.isEmpty) continue;
      result.add(_fill(
        _pickTemplate(state, rng, 'press_report_quote:${outlet.id}', PressNewsTextBankExpanded.quoteWrappers),
        {
          ...facts.slots,
          'quote': text,
          'coach': facts.coachName,
        },
      ));
    }
    return result;
  }

  static List<String> _outletsForAngle(_ColumnAngle angle) {
    switch (angle) {
      case _ColumnAngle.critical:
        return ['zheltaya_kartochka', 'tactical_board', 'fan_voice', 'tribuna'];
      case _ColumnAngle.skeptical:
        return ['football_herald', 'tactical_board', 'world_football', 'sport_arbiter'];
      case _ColumnAngle.neutral:
        return ['tactical_board', 'football_herald', 'transfer_radar', 'tribuna'];
      case _ColumnAngle.positive:
        return ['tribuna', 'fan_voice', 'regional_courier', 'football_herald'];
      case _ColumnAngle.supportive:
        return ['regional_courier', 'fan_voice', 'tribuna', 'world_football'];
      case _ColumnAngle.defense:
        return ['regional_courier', 'football_herald', 'world_football', 'tribuna'];
      case _ColumnAngle.counter:
        return ['tactical_board', 'sport_arbiter', 'football_herald', 'world_football'];
    }
  }

  static NewsOutlet _pickOutlet(List<String> ids, Set<String> used, Random rng) {
    final available = [for (final id in ids) if (!used.contains(id)) id];
    final pool = available.isNotEmpty ? available : ids;
    final id = pool[rng.nextInt(pool.length)];
    used.add(id);
    return NewsOutlets.resolve(id);
  }

  static String? _promiseKeyOf(PressConferenceRecord record) {
    for (final response in record.responses) {
      final promise = response.promise;
      if (promise != null && promise.isNotEmpty) return promise;
    }
    return null;
  }

  static _ToneBank _reportBank(String mood) {
    switch (mood) {
      case 'critical':
        return const _ToneBank(
          key: 'critical',
          tone: 'negative',
          headlines: PressNewsTextBankExpanded.criticalHeadlines,
          leads: PressNewsTextBankExpanded.criticalLeads,
          openers: PressNewsTextBankExpanded.criticalOpeners,
          verdicts: PressNewsTextBankExpanded.criticalVerdicts,
        );
      case 'skeptical':
        return const _ToneBank(
          key: 'skeptical',
          tone: 'alarm',
          headlines: PressNewsTextBankExpanded.skepticalHeadlines,
          leads: PressNewsTextBankExpanded.skepticalLeads,
          openers: PressNewsTextBankExpanded.skepticalOpeners,
          verdicts: PressNewsTextBankExpanded.skepticalVerdicts,
        );
      case 'positive':
        return const _ToneBank(
          key: 'positive',
          tone: 'positive',
          headlines: PressNewsTextBankExpanded.positiveHeadlines,
          leads: PressNewsTextBankExpanded.positiveLeads,
          openers: PressNewsTextBankExpanded.positiveOpeners,
          verdicts: PressNewsTextBankExpanded.positiveVerdicts,
        );
      case 'supportive':
        return const _ToneBank(
          key: 'supportive',
          tone: 'positive',
          headlines: PressNewsTextBankExpanded.supportiveHeadlines,
          leads: PressNewsTextBankExpanded.supportiveLeads,
          openers: PressNewsTextBankExpanded.supportiveOpeners,
          verdicts: PressNewsTextBankExpanded.supportiveVerdicts,
        );
      case 'skipped':
        return const _ToneBank(
          key: 'skipped',
          tone: 'negative',
          headlines: PressNewsTextBankExpanded.skippedHeadlines,
          leads: PressNewsTextBankExpanded.skippedLeads,
          openers: PressNewsTextBankExpanded.skippedOpeners,
          verdicts: PressNewsTextBankExpanded.skippedVerdicts,
        );
      default:
        return const _ToneBank(
          key: 'neutral',
          tone: 'neutral',
          headlines: PressNewsTextBankExpanded.neutralHeadlines,
          leads: PressNewsTextBankExpanded.neutralLeads,
          openers: PressNewsTextBankExpanded.neutralOpeners,
          verdicts: PressNewsTextBankExpanded.neutralVerdicts,
        );
    }
  }

  static _ToneBank _columnBank(_ColumnAngle angle) {
    switch (angle) {
      case _ColumnAngle.critical:
        return const _ToneBank(
          key: 'critical',
          tone: 'negative',
          headlines: PressNewsTextBankExpanded.criticalHeadlines,
          leads: PressNewsTextBankExpanded.criticalLeads,
          openers: PressNewsTextBankExpanded.criticalOpeners,
          verdicts: PressNewsTextBankExpanded.criticalVerdicts,
        );
      case _ColumnAngle.skeptical:
        return const _ToneBank(
          key: 'skeptical',
          tone: 'alarm',
          headlines: PressNewsTextBankExpanded.skepticalHeadlines,
          leads: PressNewsTextBankExpanded.skepticalLeads,
          openers: PressNewsTextBankExpanded.skepticalOpeners,
          verdicts: PressNewsTextBankExpanded.skepticalVerdicts,
        );
      case _ColumnAngle.positive:
        return const _ToneBank(
          key: 'positive',
          tone: 'positive',
          headlines: PressNewsTextBankExpanded.positiveHeadlines,
          leads: PressNewsTextBankExpanded.positiveLeads,
          openers: PressNewsTextBankExpanded.positiveOpeners,
          verdicts: PressNewsTextBankExpanded.positiveVerdicts,
        );
      case _ColumnAngle.supportive:
        return const _ToneBank(
          key: 'supportive',
          tone: 'hype',
          headlines: PressNewsTextBankExpanded.supportiveHeadlines,
          leads: PressNewsTextBankExpanded.supportiveLeads,
          openers: PressNewsTextBankExpanded.supportiveOpeners,
          verdicts: PressNewsTextBankExpanded.supportiveVerdicts,
        );
      case _ColumnAngle.defense:
        return const _ToneBank(
          key: 'defense',
          tone: 'analytical',
          headlines: PressNewsTextBankExpanded.defenseHeadlines,
          leads: PressNewsTextBankExpanded.defenseLeads,
          openers: PressNewsTextBankExpanded.defenseOpeners,
          verdicts: PressNewsTextBankExpanded.defenseVerdicts,
        );
      case _ColumnAngle.counter:
        return const _ToneBank(
          key: 'counter',
          tone: 'analytical',
          headlines: PressNewsTextBankExpanded.counterHeadlines,
          leads: PressNewsTextBankExpanded.counterLeads,
          openers: PressNewsTextBankExpanded.counterOpeners,
          verdicts: PressNewsTextBankExpanded.counterVerdicts,
        );
      case _ColumnAngle.neutral:
        return const _ToneBank(
          key: 'neutral',
          tone: 'neutral',
          headlines: PressNewsTextBankExpanded.neutralHeadlines,
          leads: PressNewsTextBankExpanded.neutralLeads,
          openers: PressNewsTextBankExpanded.neutralOpeners,
          verdicts: PressNewsTextBankExpanded.neutralVerdicts,
        );
    }
  }

  static String _fill(String template, Map<String, String> slots) {
    return template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
      final key = match.group(1)!;
      return slots[key] ?? match.group(0)!;
    });
  }

  static String _pickTemplate(
    CareerState state,
    Random rng,
    String key,
    List<String> options,
  ) {
    NewsOutlet? outlet;
    for (final candidate in NewsOutlets.all) {
      if (candidate.id == 'club' || candidate.id == 'archive') continue;
      if (key.contains(':${candidate.id}') || key.endsWith(candidate.id)) {
        outlet = candidate;
        break;
      }
    }
    if (options.length == 1) {
      state.mediaMemory.rememberTemplate('$key#0');
      return options.first;
    }
    final prefix = '$key#';
    final used = <int>{};
    for (final id in state.mediaMemory.recentTemplateIds) {
      if (!id.startsWith(prefix)) continue;
      final index = int.tryParse(id.substring(prefix.length));
      if (index != null) used.add(index);
    }
    var available = [
      for (var i = 0; i < options.length; i++)
        if (!used.contains(i)) i,
    ];
    if (available.isEmpty) {
      state.mediaMemory.recentTemplateIds.removeWhere((id) => id.startsWith(prefix));
      available = [for (var i = 0; i < options.length; i++) i];
    }
    var index = available[rng.nextInt(available.length)];
    if (outlet != null && available.length > 1) {
      final weights = <double>[];
      var total = 0.0;
      for (final i in available) {
        final affinity = NewsOutletStyle.templateAffinity(outlet, options[i]);
        final weight = (0.65 + affinity.clamp(-0.5, 1.3)).clamp(0.15, 2.2).toDouble();
        weights.add(weight);
        total += weight;
      }
      var roll = rng.nextDouble() * total;
      for (var j = 0; j < available.length; j++) {
        roll -= weights[j];
        if (roll <= 0) {
          index = available[j];
          break;
        }
      }
    }
    state.mediaMemory.rememberTemplate('$prefix$index');
    return options[index];
  }
}

enum _ColumnAngle { critical, skeptical, neutral, positive, supportive, defense, counter }

extension on _ColumnAngle {
  String get key {
    switch (this) {
      case _ColumnAngle.critical:
        return 'critical';
      case _ColumnAngle.skeptical:
        return 'skeptical';
      case _ColumnAngle.neutral:
        return 'neutral';
      case _ColumnAngle.positive:
        return 'positive';
      case _ColumnAngle.supportive:
        return 'supportive';
      case _ColumnAngle.defense:
        return 'defense';
      case _ColumnAngle.counter:
        return 'counter';
    }
  }
}

class _ToneBank {
  const _ToneBank({
    required this.key,
    required this.tone,
    required this.headlines,
    required this.leads,
    required this.openers,
    required this.verdicts,
  });

  final String key;
  final String tone;
  final List<String> headlines;
  final List<String> leads;
  final List<String> openers;
  final List<String> verdicts;
}

class _ArticleSpec {
  const _ArticleSpec({
    required this.outlet,
    required this.storyId,
    required this.threadId,
    required this.headline,
    required this.lead,
    required this.body,
    required this.tone,
    required this.importance,
    required this.relatedClubIds,
    required this.relatedPlayerIds,
    required this.competitionId,
    required this.fixtureId,
    required this.date,
    this.sourceConferenceId,
    this.sourceQuestionId,
    this.sourceAnswerId,
  });

  final NewsOutlet outlet;
  final String storyId;
  final String threadId;
  final String? sourceConferenceId;
  final String? sourceQuestionId;
  final String? sourceAnswerId;
  final String headline;
  final String lead;
  final String body;
  final String tone;
  final int importance;
  final List<String> relatedClubIds;
  final List<String> relatedPlayerIds;
  final String? competitionId;
  final String? fixtureId;
  final DateTime date;
}

class _CoverageFacts {
  _CoverageFacts({
    required this.data,
    required this.state,
    required this.record,
  }) : rng = Random(stableHash(
          'pressnews-context|${state.careerSeed}|${state.season}|${record.id}',
        )) {
    final userClub = data.clubById(state.clubId);
    userClubName = userClub?.name ?? 'клуб';
    coachName = state.coachName;
    fixture = _findFixture(data, state, record.fixtureId);
    opponentName = _resolveOpponentName();
    final result = record.fixtureId.isEmpty ? null : state.results[record.fixtureId];
    final clubLeagueId = userClub?.leagueId;
    final table = clubLeagueId == null ? const <TableRow>[] : LeagueTable.compute(data, state, clubLeagueId);
    final index = table.indexWhere((row) => row.clubId == state.clubId);
    row = index >= 0 ? table[index] : null;
    position = index >= 0 ? index + 1 : null;

    var standing = 0.0;
    var playedTable = false;
    if (row != null && row!.played >= 3 && position != null) {
      playedTable = true;
      final diff = state.objectiveTarget - position!;
      if (diff > 0) {
        standing += min(3.0, diff * 0.6);
      } else if (diff < 0) {
        standing += max(-3.0, diff * 0.6);
      }
      final formPoints = row!.lastFive.fold<int>(0, (sum, item) {
        if (item == 'W') return sum + 3;
        if (item == 'D') return sum + 1;
        return sum;
      });
      if (row!.lastFive.length >= 3) {
        if (formPoints >= 10) {
          standing += 2;
        } else if (formPoints >= 7) {
          standing += 1;
        } else if (formPoints <= 4) {
          standing -= 2;
        }
      }
    }
    final confidence = state.boardConfidence;
    if (confidence <= 45) {
      standing -= 2;
    } else if (confidence <= 55) {
      standing -= 1;
    } else if (confidence >= 75) {
      standing += 1;
    }
    if (state.coachReputation >= 70 && standing < 0) {
      standing -= 1;
    } else if (state.coachReputation <= 45 && standing > 0) {
      standing += 1;
    }

    var matchMood = 0;
    String? scoreLine;
    if (fixture != null && result != null) {
      final isHome = fixture!.homeClubId == state.clubId;
      final userGoals = isHome ? result.homeScore : result.awayScore;
      final opponentGoals = isHome ? result.awayScore : result.homeScore;
      scoreLine = '$userGoals:$opponentGoals';
      final margin = (userGoals - opponentGoals).abs();
      if (userGoals > opponentGoals) {
        matchMood = margin >= 3 ? 2 : 1;
      } else if (userGoals < opponentGoals) {
        matchMood = margin >= 3 ? -2 : -1;
      }
    } else if (result != null && fixture == null) {
      // Синтетические/тестовые записи без фикстура: счёт недоступен.
      scoreLine = '${result.homeScore}:${result.awayScore}';
    }
    standing += matchMood;
    this.standing = standing.clamp(-8.0, 8.0);

    var aggressive = 0;
    var confident = 0;
    var accountable = 0;
    var humble = 0;
    var cautious = 0;
    var praise = 0;
    var deflection = 0;
    var sharpCount = 0;
    var conflict = 0;
    var promiseCount = 0;
    for (final response in record.responses) {
      switch (response.tone) {
        case PressTones.confident:
          confident++;
          break;
        case PressTones.aggressive:
          aggressive++;
          sharpCount++;
          break;
        case PressTones.conflict:
          conflict++;
          sharpCount++;
          deflection++;
          break;
        case PressTones.evasive:
          sharpCount++;
          deflection++;
          break;
        case PressTones.blamePlayers:
        case PressTones.blameRefs:
          sharpCount++;
          deflection++;
          break;
        case PressTones.accountable:
          accountable++;
          break;
        case PressTones.humble:
          humble++;
          break;
        case PressTones.cautious:
          cautious++;
          break;
        case PressTones.praisePlayer:
          praise++;
          break;
        default:
          break;
      }
      if (response.promise != null && response.promise!.isNotEmpty) promiseCount++;
    }
    deflectionCount = deflection;
    sharpCountTotal = sharpCount;
    bravadoCount = confident + aggressive;
    accountabilityCount = accountable + humble + cautious;
    praiseCount = praise;
    promiseCountTotal = promiseCount;
    promiseKey = _promiseFromRecord(record) ?? state.pressMemory.latestPromise?.key;
    promiseLabel = promiseKey == null ? null : PressPromises.label(promiseKey);
    mediaPressure = state.mediaMemory.pressure;
    pressure = mediaPressure >= 55 || state.boardConfidence < 50 || this.standing <= -1.5;
    scandalous = conflict >= 1 ||
        sharpCount >= 2 ||
        (sharpCount >= 1 && (this.standing < 0 || pressure));
    unfulfilledPromise = promiseKey != null &&
        (this.standing < -0.5 || mediaPressure >= 55 || matchMood < 0);
    bravadoAfterLoss = matchMood < 0 && (bravadoCount > 0 || promiseCount > 0);
    final criticalScore = max(0.0, -this.standing) +
        deflectionCount * 0.9 +
        (bravadoAfterLoss ? 1.5 : 0.0) +
        (unfulfilledPromise ? 2.0 : 0.0) +
        (record.skipped ? (pressure ? 1.0 : 0.5) : 0.0) +
        (mediaPressure >= 60 ? 0.5 : 0.0);
    final supportScore = max(0.0, this.standing) +
        accountabilityCount * 0.2 +
        praiseCount * 0.1 -
        deflectionCount * 0.5 -
        (unfulfilledPromise ? 1.0 : 0.0);

    if (record.skipped) {
      critical = criticalScore >= 1.8 || this.standing <= -2.0;
      skeptical = !critical;
      positive = false;
      supportive = false;
      mood = 'skipped';
    } else if (criticalScore >= 2.5 ||
        this.standing <= -2.5 ||
        (unfulfilledPromise && this.standing < -0.5) ||
        (scandalous && (this.standing < -0.5 || deflectionCount >= 1))) {
      critical = true;
      skeptical = false;
      positive = false;
      supportive = false;
      mood = 'critical';
    } else if (criticalScore >= 1.2 || this.standing <= -1.0 || scandalous) {
      critical = false;
      skeptical = true;
      positive = false;
      supportive = false;
      mood = 'skeptical';
    } else if (supportScore >= 2.0 && this.standing >= 2.5 && deflectionCount == 0) {
      critical = false;
      skeptical = false;
      positive = true;
      supportive = true;
      mood = 'supportive';
    } else if (this.standing >= 1.5 && deflectionCount == 0) {
      critical = false;
      skeptical = false;
      positive = true;
      supportive = false;
      mood = 'positive';
    } else {
      critical = false;
      skeptical = false;
      positive = false;
      supportive = false;
      mood = 'neutral';
    }

    tableStatus = _buildTableStatus(state, userClubName, position, row, playedTable);
    objective = state.objectiveText.trim().isEmpty ? 'выполнить задачи сезона' : state.objectiveText.trim();
    contextLine = _buildContextLine();
    slots = {
      'coach': coachName,
      'club': '«$userClubName»',
      'opponent': opponentName,
      'conference': record.preMatch
          ? 'перед матчем с $opponentName'
          : 'после матча с $opponentName',
      'tableStatus': tableStatus,
      'objective': objective,
      'promise': promiseLabel ?? 'данное обещание',
      'lastAnswer': state.pressMemory.latestAnswer?.answerText ?? 'прошлые слова',
      'score': ?scoreLine,
    };
  }

  final GameData data;
  final CareerState state;
  final PressConferenceRecord record;
  final Random rng;

  late final String userClubName;
  late final String coachName;
  late final String opponentName;
  late final String objective;
  late final String tableStatus;
  late final String contextLine;
  late final Map<String, String> slots;
  Fixture? fixture;
  TableRow? row;
  int? position;
  late final double standing;
  late final String mood;
  late final bool critical;
  late final bool skeptical;
  late final bool positive;
  late final bool supportive;
  late final bool pressure;
  late final bool scandalous;
  late final bool unfulfilledPromise;
  late final bool bravadoAfterLoss;
  late final int deflectionCount;
  late final int sharpCountTotal;
  late final int bravadoCount;
  late final int accountabilityCount;
  late final int praiseCount;
  late final int promiseCountTotal;
  late final int mediaPressure;
  late final String? promiseKey;
  late final String? promiseLabel;

  bool get strongMismatch =>
      standing.abs() >= 2.5 ||
      (critical && (unfulfilledPromise || scandalous || pressure)) ||
      (positive && standing >= 2.5);

  bool get impactful => critical || (positive && standing >= 2.5) || scandalous || unfulfilledPromise;

  List<String> get relatedClubIds {
    final ids = <String>[];
    if (state.clubId.isNotEmpty) ids.add(state.clubId);
    final fixture = this.fixture;
    if (fixture != null) {
      final other = fixture.homeClubId == state.clubId ? fixture.awayClubId : fixture.homeClubId;
      if (other.isNotEmpty && !ids.contains(other)) ids.add(other);
    }
    return ids;
  }

  List<String> get relatedPlayerIds {
    final ids = <String>[];
    for (final response in record.responses) {
      final id = response.targetPlayerId;
      if (id == null || id.isEmpty) continue;
      if (!ids.contains(id)) ids.add(id);
    }
    return ids;
  }

  String _resolveOpponentName() {
    final fixture = this.fixture;
    if (fixture == null) return 'соперник';
    final opponentId = fixture.homeClubId == state.clubId ? fixture.awayClubId : fixture.homeClubId;
    final name = data.clubById(opponentId)?.name;
    return name == null || name.isEmpty ? 'соперник' : name;
  }

  String _buildTableStatus(
    CareerState state,
    String clubName,
    int? position,
    TableRow? row,
    bool playedTable,
  ) {
    if (position != null && row != null && playedTable) {
      return '«$clubName» идёт на $position-м месте в таблице (${row.points} очк. после ${row.played} игр)';
    }
    if (state.objectiveText.trim().isNotEmpty) {
      return '«$clubName» продолжает борьбу в сезоне';
    }
    return '«$clubName» продолжает сезон';
  }

  String _buildContextLine() {
    final parts = <String>[
      record.preMatch
          ? '$coachName пообщался с журналистами перед матчем с $opponentName.'
          : '$coachName ответил на вопросы прессы после матча с $opponentName.',
    ];
    final fixture = this.fixture;
    final result = record.fixtureId.isEmpty ? null : state.results[record.fixtureId];
    if (fixture != null && result != null) {
      final isHome = fixture.homeClubId == state.clubId;
      final userGoals = isHome ? result.homeScore : result.awayScore;
      final opponentGoals = isHome ? result.awayScore : result.homeScore;
      parts.add('Матч завершился со счётом $userGoals:$opponentGoals.');
    }
    if (position != null && row != null && row!.played > 0) {
      parts.add('$tableStatus.');
    }
    parts.add('Задача на сезон — $objective.');
    return parts.join(' ');
  }

  static Fixture? _findFixture(GameData data, CareerState state, String fixtureId) {
    if (fixtureId.isEmpty) return null;
    for (final fixture in data.fixturesOfClub(state.clubId)) {
      if (fixture.id == fixtureId) return fixture;
    }
    return null;
  }

  static String? _promiseFromRecord(PressConferenceRecord record) {
    for (final response in record.responses) {
      final promise = response.promise;
      if (promise != null && promise.isNotEmpty) return promise;
    }
    return null;
  }
}
