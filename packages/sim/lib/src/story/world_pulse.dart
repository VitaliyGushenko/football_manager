import 'dart:math';

import '../engine/club_strategy_engine.dart';
import '../engine/league_table.dart';
import '../contract/player_talks.dart' show formatEuroShort;
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import 'player_persona.dart';
import 'story_models.dart';

/// «Мир в движении»: ИИ-клубы и их тренеры живут своей жизнью.
///
/// Каждый день движок обновляет давление на тренеров, замечает назначения,
/// редкие смены владельцев, крупные трансферы, прорывы вундеркиндов и лидеров
/// таблиц, складывая всё в «Ленту мира» (`StoryDirectorState.worldFeed`) и
/// изредка — в новости. Работает детерминированно от `careerSeed`.
class WorldPulseEngine {
  const WorldPulseEngine._();

  static const List<String> _leaderTemplates = [
    '{leader} удерживает первое место в {league} после {round} туров',
    '{league}: {leader} — лидер таблицы, отрыв от преследователей растёт',
    '{leader} не отдаёт вершину в {league}: сыграно {round} туров',
  ];

  static const List<String> _bottomTemplates = [
    '{bottom} замыкает таблицу {league}: положение близко к критическому',
    '{league}: {bottom} в зоне вылета — тренерский штаб под ударом',
    '{bottom} буксует в {league}: команда набрала лишь {points} очков',
  ];

  static const List<String> _wonderkidTemplates = [
    'Прорыв недели: {player} ({club}, {age}) — {overall}/{potential}',
    '{club}: вундеркинд {player} всё чаще появляется в основе',
    'Скауты грандов следят за {player} ({club})',
  ];

  static void processDay(GameData data, CareerState state, DateTime date) {
    if (data.leagues.isEmpty) return;
    final today = isoDate(date);
    if (state.story.lastWorldPulseDate == today) return;
    state.story.lastWorldPulseDate = today;
    final rng = Random(stableHash('world_pulse|${state.careerSeed}|$today'));
    final feedCap = switch (state.eventDensity) {
      'calm' => 2,
      'dramatic' => 4,
      _ => 3,
    };
    var added = 0;

    bool addFeed(String kind, String text, {String? clubId, String? playerId, int importance = 1}) {
      if (added >= feedCap || text.isEmpty) return false;
      state.story.addFeed(WorldFeedItem(
        id: 'feed:${state.story.nextFeedId++}',
        date: today,
        kind: kind,
        text: text,
        clubId: clubId,
        playerId: playerId,
        importance: importance.clamp(1, 3),
      ));
      state.story.counters['world_feed_total'] = (state.story.counters['world_feed_total'] ?? 0) + 1;
      added++;
      return true;
    }

    // 1. Новые назначения тренеров (после отставок ИИ или смены клуба).
    for (final entry in state.clubStrategies.entries) {
      final clubId = entry.key;
      if (clubId == state.clubId) continue;
      final strategy = entry.value;
      if (strategy.appointedDate != today) continue;
      final club = data.clubById(clubId);
      if (club == null) continue;
      final key = 'wp_appointed:$clubId:$today:${strategy.managerName}';
      if (state.story.hasMemory(key)) continue;
      state.story.remember(key, today);
      addFeed(
        'manager',
        'Новый тренер ${club.name}: ${strategy.managerName} (${strategy.personaLabelRu})',
        clubId: clubId,
        importance: 2,
      );
    }

    // 2. Давление на тренеров: лига пользователя + одна лига по ротации.
    final leagues = data.leagues;
    final indices = <int>{};
    final userClub = data.clubById(state.clubId);
    if (userClub != null) {
      final idx = leagues.indexWhere((l) => l.id == userClub.leagueId);
      if (idx >= 0) indices.add(idx);
    }
    indices.add((date.year * 372 + date.month * 31 + date.day) % leagues.length);
    for (final idx in indices) {
      final league = leagues[idx];
      final table = LeagueTable.compute(data, state, league.id);
      if (table.length < 4) continue;
      var maxPlayed = 0;
      for (final row in table) {
        if (row.played > maxPlayed) maxPlayed = row.played;
      }
      for (var i = 0; i < table.length; i++) {
        final row = table[i];
        if (row.clubId == state.clubId) continue;
        final strategy = state.clubStrategies[row.clubId];
        if (strategy == null) continue;
        if (maxPlayed >= 6) {
          final expected = ClubStrategyEngine.expectedRank(data, league.id, row.clubId);
          final actual = i + 1;
          final diff = actual - expected;
          if (diff >= 4) {
            strategy.pressure = (strategy.pressure + 6).clamp(0, 100);
          } else if (diff <= -3) {
            strategy.pressure = (strategy.pressure - 5).clamp(0, 100);
          } else {
            strategy.pressure = (strategy.pressure - 1).clamp(0, 100);
          }
          final pressKey = 'wp_pressure:${row.clubId}:${strategy.managerName}';
          if (strategy.pressure >= 70) {
            if (!state.story.hasMemory(pressKey)) {
              state.story.remember(pressKey, today);
              final club = data.clubById(row.clubId);
              if (club != null) {
                addFeed(
                  'pressure',
                  '${strategy.managerName} (${club.name}) под давлением: ${actual}-е место вместо ожидаемого ${expected}-го',
                  clubId: row.clubId,
                  importance: 2,
                );
              }
            }
          } else if (strategy.pressure < 50) {
            state.story.memory.remove(pressKey);
          }
        }
      }
    }

    // 3. Смена владельца: редко, не чаще раза в сезон на весь мир.
    final seasonKey = 'wp_takeover:${state.season}';
    final windowOk = date.month >= 9 || date.month <= 3;
    if (!state.story.hasMemory(seasonKey) && windowOk && rng.nextDouble() < 0.03) {
      final candidates = <String>[];
      for (final league in leagues) {
        final table = LeagueTable.compute(data, state, league.id);
        if (table.length < 6) continue;
        for (var i = 0; i < table.length; i++) {
          final row = table[i];
          if (row.clubId == state.clubId) continue;
          final club = data.clubById(row.clubId);
          if (club == null || club.reputation < 45 || club.reputation > 80) continue;
          if (row.played < 8) continue;
          if (i + 1 < table.length - 4) continue;
          candidates.add(club.id);
        }
      }
      if (candidates.isNotEmpty) {
        candidates.sort();
        final pick = candidates[rng.nextInt(candidates.length)];
        final club = data.clubById(pick)!;
        final cs = state.clubState(pick);
        final invest = 12000000 + rng.nextInt(18) * 1000000;
        if (cs != null) {
          cs.transferBudgetEur += invest;
          cs.balanceEur += invest;
        }
        state.clubReputation[pick] = ((state.clubReputation[pick] ?? club.reputation) + 3).clamp(20, 99).toInt();
        state.story.remember(seasonKey, today);
        state.story.counters['world_takeovers'] = (state.story.counters['world_takeovers'] ?? 0) + 1;
        addFeed(
          'takeover',
          '${club.name} сменил владельца: инвестиции ${formatEuroShort(invest)}',
          clubId: pick,
          importance: 3,
        );
        state.addArticle(
          category: 'club',
          headline: 'Новый владелец ${club.name}',
          body: 'Клуб ${club.name} объявил о смене владельца. Новый инвестор обещает вложить '
              '${formatEuroShort(invest)} в развитие команды.',
          outletId: 'world_football',
          relatedClubIds: [pick],
          date: date,
          importance: 2,
        );
      }
    }

    // 4. Крупные трансферы ИИ (новые записи в истории переходов).
    final cursor = int.tryParse(state.story.memory['wp_transfer_cursor'] ?? '') ?? 0;
    final records = state.transferHistory;
    if (cursor < records.length) {
      var count = 0;
      for (var i = cursor; i < records.length && count < 2; i++) {
        final record = records[i];
        if (record.feeEur < 12000000) continue;
        final from = data.clubById(record.fromClubId ?? '')?.name ?? 'свободный агент';
        final to = data.clubById(record.toClubId)?.name ?? 'клуб';
        final player = data.playerById(record.playerId);
        final name = player?.shortName ?? 'Игрок';
        if (addFeed(
          'transfer',
          '$name: $from → $to за ${formatEuroShort(record.feeEur)}',
          clubId: record.toClubId,
          playerId: record.playerId,
          importance: 2,
        )) {
          count++;
        }
      }
      state.story.remember('wp_transfer_cursor', '${records.length}');
    }

    // 5. Прорыв вундеркинда — раз в неделю.
    if (date.weekday == DateTime.monday) {
      _wonderkidBreakthrough(data, state, date, rng, addFeed);
    }

    // 6. Лидеры и аутсайдеры таблиц (по одной лиге в день, с кулдауном).
    final league = leagues[rng.nextInt(leagues.length)];
    final table = LeagueTable.compute(data, state, league.id);
    if (table.length >= 4 && table.first.played >= 3) {
      final top = table.first;
      final bottom = table.last;
      final leaderKey = 'wp_leader:${league.id}';
      final lastLeader = state.story.memory[leaderKey];
      if (lastLeader == null || storyDaysBetween(lastLeader, today) >= 21) {
        final leaderClub = data.clubById(top.clubId);
        if (leaderClub != null && addFeed(
          'leader',
          _fill(_leaderTemplates[rng.nextInt(_leaderTemplates.length)], {
            'leader': leaderClub.name,
            'league': league.name,
            'round': '${top.played}',
          }),
          clubId: leaderClub.id,
        )) {
          state.story.remember(leaderKey, today);
        }
      }
      final bottomKey = 'wp_bottom:${league.id}';
      final lastBottom = state.story.memory[bottomKey];
      if (lastBottom == null || storyDaysBetween(lastBottom, today) >= 21) {
        final bottomClub = data.clubById(bottom.clubId);
        if (bottomClub != null && addFeed(
          'bottom',
          _fill(_bottomTemplates[rng.nextInt(_bottomTemplates.length)], {
            'bottom': bottomClub.name,
            'league': league.name,
            'points': '${bottom.points}',
          }),
          clubId: bottomClub.id,
        )) {
          state.story.remember(bottomKey, today);
        }
      }
    }
  }

  static void _wonderkidBreakthrough(
    GameData data,
    CareerState state,
    DateTime date,
    Random rng,
    bool Function(String kind, String text, {String? clubId, String? playerId, int importance}) addFeed,
  ) {
    final today = isoDate(date);
    final candidates = <String>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      final clubId = ps.clubId;
      if (clubId == null || clubId == state.clubId) continue;
      if (ps.appearances < 3) continue;
      if (state.story.hasMemory('wp_wonderkid:${entry.key}')) continue;
      final player = data.playerById(entry.key);
      if (player == null || player.age > 19 || player.potential < 80) continue;
      candidates.add(entry.key);
    }
    if (candidates.isEmpty) return;
    candidates.sort();
    final id = candidates[rng.nextInt(candidates.length)];
    final player = data.playerById(id)!;
    final club = data.clubById(player.clubId ?? ps_club(state, id) ?? '');
    state.story.remember('wp_wonderkid:$id', today);
    addFeed(
      'wonderkid',
      _fill(_wonderkidTemplates[rng.nextInt(_wonderkidTemplates.length)], {
        'player': player.shortName,
        'club': club?.name ?? 'клуб',
        'age': '${player.age}',
        'overall': '${player.overall}',
        'potential': '${player.potential}',
      }),
      clubId: club?.id,
      playerId: id,
      importance: 2,
    );
    state.story.counters['world_wonderkids'] = (state.story.counters['world_wonderkids'] ?? 0) + 1;
  }

  static String? ps_club(CareerState state, String playerId) => state.players[playerId]?.clubId;

  static String _fill(String template, Map<String, String> slots) {
    return template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => slots[m.group(1)!] ?? '');
  }

  /// Короткая подпись персоны тренера для UI.
  static String personaOf(GameData data, CareerState state, String clubId) {
    final strategy = state.clubStrategies[clubId];
    if (strategy == null) return '';
    return '${strategy.managerName} · ${strategy.personaLabelRu}';
  }

  /// Личность игрока для тегов (используется в UI мира).
  static String playerArchetype(GameData data, String playerId) {
    final player = data.playerById(playerId);
    if (player == null) return '';
    return PlayerPersonaEngine.of(player).archetypeLabel;
  }
}
