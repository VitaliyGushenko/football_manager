import 'dart:math';

import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../news/media_text_bank.dart';
import '../news/news_outlets.dart';
import 'league_table.dart';

/// Еженедельные медийные материалы о клубе и тренере. Использует общий банк
/// формулировок и профили изданий (optimism / drama / analytics).
class MediaEngine {
  const MediaEngine._();

  static String? weekly(GameData data, CareerState state, DateTime date) {
    if (state.clubId.isEmpty) return null;
    final club = data.clubById(state.clubId);
    if (club == null) return null;
    final rng = Random(stableHash('media|${state.season}|${isoDate(date)}|${state.careerSeed}'));
    if (rng.nextDouble() > 0.55) return null;
    final league = data.leagueById(club.leagueId);
    final table = LeagueTable.compute(data, state, club.leagueId);
    final index = table.indexWhere((row) => row.clubId == club.id);
    final position = index < 0 ? 0 : index + 1;
    final played = index < 0 ? 0 : table[index].played;
    final topScorer = _topScorer(data, state, club.id);
    final scenarios = <String>[];
    if (played >= 3 && position > 0 && position <= max(2, state.objectiveTarget)) {
      scenarios.add('praise');
    }
    if (state.boardConfidence < 40 && played >= 3) {
      scenarios.add('pressure');
    }
    if (topScorer != null) {
      scenarios.add('rumor');
    }
    if (scenarios.isEmpty) scenarios.add('overview');
    final scenario = scenarios[rng.nextInt(scenarios.length)];
    final outlet = scenario == 'rumor'
        ? NewsOutlets.resolve('transfer_radar')
        : _pickOutlet(scenario, rng);
    final slots = <String, String>{
      'club': club.name,
      'coach': state.coachName,
      'league': league?.name ?? 'чемпионат',
      'position': position > 0 ? '$position' : '—',
      'scorer': topScorer?.$2 ?? 'лидер команды',
      'goals': '${topScorer?.$3 ?? 0}',
    };
    final key = 'media:${scenario}:${outlet.id}';
    final String headline;
    final String lead;
    final String body;
    final bool isRumor;
    final String tone;
    double? confidence;
    switch (scenario) {
      case 'praise':
        headline = _fill(_pickTemplate(state, rng, '$key:headline', MediaTextBank.praiseHeadlines, outlet), slots);
        lead = _fill(_pickTemplate(state, rng, '$key:lead', MediaTextBank.praiseLeads, outlet), slots);
        body = _fill(_pickTemplate(state, rng, '$key:body', MediaTextBank.praiseBodies, outlet), slots);
        isRumor = false;
        tone = 'positive';
        break;
      case 'pressure':
        headline = _fill(_pickTemplate(state, rng, '$key:headline', MediaTextBank.pressureHeadlines, outlet), slots);
        lead = _fill(_pickTemplate(state, rng, '$key:lead', MediaTextBank.pressureLeads, outlet), slots);
        body = _fill(_pickTemplate(state, rng, '$key:body', MediaTextBank.pressureBodies, outlet), slots);
        isRumor = false;
        tone = 'negative';
        break;
      case 'rumor':
        headline = _fill(_pickTemplate(state, rng, '$key:headline', MediaTextBank.rumorHeadlines, outlet), slots);
        lead = _fill(_pickTemplate(state, rng, '$key:lead', MediaTextBank.rumorLeads, outlet), slots);
        body = _fill(_pickTemplate(state, rng, '$key:body', MediaTextBank.rumorBodies, outlet), slots);
        isRumor = true;
        tone = 'hype';
        confidence = 0.5 + rng.nextDouble() * 0.25;
        break;
      default:
        headline = _fill(_pickTemplate(state, rng, '$key:headline', MediaTextBank.overviewHeadlines, outlet), slots);
        lead = _fill(_pickTemplate(state, rng, '$key:lead', MediaTextBank.overviewLeads, outlet), slots);
        body = _fill(_pickTemplate(state, rng, '$key:body', MediaTextBank.overviewBodies, outlet), slots);
        isRumor = false;
        tone = outlet.optimism >= 0.6 ? 'positive' : (outlet.optimism <= 0.45 ? 'alarm' : 'neutral');
        break;
    }
    final author = outlet.authors.isEmpty ? '' : outlet.authors[rng.nextInt(outlet.authors.length)];
    final storyId = isRumor && topScorer != null
        ? 'story:rumor:media:${topScorer.$1}:${isoDate(date)}'
        : 'story:media:${scenario}:${isoDate(date)}:${state.clubId}';
    state.mediaMemory.rememberStory(storyId);
    state.addArticle(
      category: 'media',
      headline: headline,
      lead: lead,
      body: body,
      date: date,
      outletId: outlet.id,
      authorName: author,
      storyId: storyId,
      threadId: isRumor && topScorer != null
          ? 'thread:transfer:${topScorer.$1}'
          : 'thread:media:$scenario:${state.clubId}',
      tone: tone,
      importance: scenario == 'pressure' || isRumor ? 2 : 1,
      isRumor: isRumor,
      confidence: confidence,
      relatedClubIds: [club.id],
      relatedPlayerIds: [
        if (isRumor && topScorer != null) topScorer.$1,
      ],
    );
    return headline;
  }

  static NewsOutlet _pickOutlet(String scenario, Random rng) {
    final candidates = [
      for (final outlet in NewsOutlets.all)
        if (outlet.id != 'club' && outlet.id != 'archive' && outlet.authors.isNotEmpty)
          outlet,
    ];
    final weights = <double>[];
    var total = 0.0;
    for (final outlet in candidates) {
      var weight = 0.4;
      if (scenario == 'praise') {
        weight += outlet.optimism * 1.8 + (outlet.kind == NewsOutletKind.fan || outlet.kind == NewsOutletKind.regional ? 0.6 : 0.0);
        weight += outlet.analytics * 0.4;
      } else if (scenario == 'pressure') {
        weight += (1.0 - outlet.optimism) * 1.8 + outlet.drama * 0.8 + outlet.analytics * 0.35;
      } else {
        weight += outlet.analytics * 0.9 + outlet.drama * 0.4;
        if (outlet.kind == NewsOutletKind.regional || outlet.kind == NewsOutletKind.fan) {
          weight += 0.5;
        }
      }
      weights.add(weight);
      total += weight;
    }
    if (total <= 0 || candidates.isEmpty) {
      return NewsOutlets.resolve('football_herald');
    }
    var roll = rng.nextDouble() * total;
    for (var i = 0; i < candidates.length; i++) {
      roll -= weights[i];
      if (roll <= 0) return candidates[i];
    }
    return candidates.last;
  }

  static String _pickTemplate(
    CareerState state,
    Random rng,
    String key,
    List<String> options,
    NewsOutlet outlet,
  ) {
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
    if (available.length > 1) {
      final weights = <double>[];
      var total = 0.0;
      for (final i in available) {
        final affinity = NewsOutletStyle.templateAffinity(outlet, options[i]);
        final weight = (0.7 + affinity.clamp(-0.5, 1.3)).clamp(0.2, 2.3).toDouble();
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

  static String _fill(String template, Map<String, String> slots) {
    return template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
      final key = match.group(1)!;
      return slots[key] ?? match.group(0)!;
    });
  }

  static (String id, String name, int goals)? _topScorer(
    GameData data,
    CareerState state,
    String clubId,
  ) {
    String? bestId;
    var goals = 0;
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      if (entry.value.goals > goals) {
        goals = entry.value.goals;
        bestId = entry.key;
      }
    }
    if (bestId == null || goals == 0) return null;
    final name = data.playerById(bestId)?.shortName;
    if (name == null) return null;
    return (bestId, name, goals);
  }
}
