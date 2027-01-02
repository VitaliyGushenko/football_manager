import 'dart:math';

import '../match/match_engine.dart' show MatchReport;
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';
import '../models/player_traits.dart';
import 'player_persona.dart';

/// Отношения внутри клуба пользователя: доверие игроков к тренеру, связи
/// в раздевалке, легендарность и капитан.
///
/// Хранятся только для клуба пользователя, чтобы не раздувать сохранение.
/// Связи в раздевалке хранятся как отклонение от детерминированной стартовой
/// совместимости характеров: в сейв попадают только изменившиеся пары.
class RelationsEngine {
  const RelationsEngine._();

  static const int maxTrustEntries = 40;
  static const int maxBondEntries = 400;
  static const int maxLegendEntries = 40;
  static const int _maxSquad = 30;

  /// Порог, начиная с которого пара считается друзьями / конфликтом.
  static const int friendThreshold = 50;
  static const int conflictThreshold = -40;

  /// Игроки основной команды пользователя (без молодёжи), стабильный порядок.
  static List<String> squadIds(GameData data, CareerState state) {
    if (state.clubId.isEmpty) return const [];
    final ids = <String>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != state.clubId || ps.isYouth) continue;
      if (data.playerById(entry.key) == null) continue;
      ids.add(entry.key);
    }
    ids.sort((a, b) {
      final pa = data.playerById(a);
      final pb = data.playerById(b);
      final byOverall = (pb?.overall ?? 0).compareTo(pa?.overall ?? 0);
      if (byOverall != 0) return byOverall;
      return a.compareTo(b);
    });
    if (ids.length > _maxSquad) return ids.sublist(0, _maxSquad);
    return ids;
  }

  static double initialTrust(GameData data, Player player, PlayerState ps) {
    var value = 45 + (ps.morale - 60) / 2;
    final persona = PlayerPersonaEngine.of(player);
    switch (persona.archetype) {
      case PersonaArchetype.patriot:
        value += 10;
      case PersonaArchetype.professional:
        value += 5;
      case PersonaArchetype.mentor:
        value += 4;
      case PersonaArchetype.rebel:
        value -= 5;
      case PersonaArchetype.mercenary:
        value -= 4;
      default:
        break;
    }
    if (PlayerTraits.has(player, PlayerTrait.loyal)) value += 5;
    return value.clamp(0.0, 100.0).toDouble();
  }

  static String bondKey(String a, String b) => a.compareTo(b) <= 0 ? '$a|$b' : '$b|$a';

  /// Детерминированная стартовая совместимость двух игроков.
  static int initialBond(GameData data, Player a, Player b) {
    if (a.id == b.id) return 100;
    final pa = PlayerPersonaEngine.of(a);
    final pb = PlayerPersonaEngine.of(b);
    var value = 0;

    void add(int delta) => value += delta;

    // Совместимость архетипов.
    final types = {pa.archetype, pb.archetype};
    if (types.contains(PersonaArchetype.rebel) && types.contains(PersonaArchetype.professional)) {
      add(-18);
    }
    if (types.contains(PersonaArchetype.rebel) && types.contains(PersonaArchetype.leader)) {
      add(-12);
    }
    if (types.contains(PersonaArchetype.mercenary) && types.contains(PersonaArchetype.patriot)) {
      add(-14);
    }
    if (types.contains(PersonaArchetype.mercenary) && types.contains(PersonaArchetype.leader)) {
      add(-6);
    }
    if (types.contains(PersonaArchetype.showman) && types.contains(PersonaArchetype.professional)) {
      add(-6);
    }
    if (pa.archetype == pb.archetype) {
      add(pa.archetype == PersonaArchetype.rebel ? 6 : 8);
    }
    if (pa.archetype == PersonaArchetype.leader || pb.archetype == PersonaArchetype.leader) {
      add(6);
    }
    if (pa.archetype == PersonaArchetype.joker || pb.archetype == PersonaArchetype.joker) {
      add(6);
    }
    final ageGap = (a.age - b.age).abs();
    if ((pa.archetype == PersonaArchetype.mentor || pb.archetype == PersonaArchetype.mentor) &&
        ageGap >= 6) {
      add(20);
    }
    if (a.nationality.iso3.isNotEmpty && a.nationality.iso3 == b.nationality.iso3) {
      add(10);
    }
    // Конкуренция за одну позицию при близком рейтинге.
    if (a.positionGroup == b.positionGroup &&
        a.primaryPosition == b.primaryPosition &&
        (a.overall - b.overall).abs() <= 3) {
      add(ageGap >= 8 ? -6 : -18);
    }
    if (ageGap >= 10 && pa.archetype != PersonaArchetype.mentor && pb.archetype != PersonaArchetype.mentor) {
      add(4);
    }
    // Небольшая детерминированная вариация пары.
    final jitterSeed = stableHash('bond_v1|${a.id}|${b.id}');
    add((jitterSeed % 9) - 4);
    return value.clamp(-100, 100).toInt();
  }

  /// Ленивая инициализация доверия, капитана и чистка устаревших записей.
  static void ensure(GameData data, CareerState state) {
    if (state.clubId.isEmpty) return;
    final squad = squadIds(data, state);
    final squadSet = squad.toSet();
    for (final id in squad) {
      if (state.playerTrust.containsKey(id)) continue;
      final player = data.playerById(id);
      final ps = state.players[id];
      if (player == null || ps == null) continue;
      if (state.playerTrust.length >= maxTrustEntries) break;
      state.playerTrust[id] = initialTrust(data, player, ps);
    }
    state.playerTrust.removeWhere((id, _) => !squadSet.contains(id));
    if (state.captainId == null || !squadSet.contains(state.captainId)) {
      chooseCaptain(data, state);
    } else if (state.viceCaptainId == null || !squadSet.contains(state.viceCaptainId)) {
      _pickVice(data, state);
    }
  }

  static int _captainScore(Player player) {
    final persona = PlayerPersonaEngine.of(player);
    final leadership = ((player.attributes['teamwork'] ?? 12) + (player.attributes['determination'] ?? 12));
    var score = leadership * 4 + player.overall;
    switch (persona.archetype) {
      case PersonaArchetype.leader:
        score += 80;
      case PersonaArchetype.mentor:
        score += 35;
      case PersonaArchetype.patriot:
        score += 30;
      case PersonaArchetype.professional:
        score += 20;
      case PersonaArchetype.rebel:
        score -= 40;
      case PersonaArchetype.mercenary:
        score -= 25;
      default:
        break;
    }
    if (player.age >= 26) score += 15;
    if (player.age <= 21) score -= 40;
    return score;
  }

  /// Выбирает капитана (и вице-капитана) из состава: Вожак в приоритете.
  static String? chooseCaptain(GameData data, CareerState state, {String? preferredId}) {
    final squad = squadIds(data, state);
    if (squad.isEmpty) {
      state.captainId = null;
      state.viceCaptainId = null;
      return null;
    }
    final scored = <MapEntry<String, int>>[];
    for (final id in squad) {
      final player = data.playerById(id);
      if (player == null) continue;
      var score = _captainScore(player);
      if (preferredId != null && id == preferredId) score += 10000;
      scored.add(MapEntry(id, score));
    }
    if (scored.isEmpty) {
      state.captainId = null;
      state.viceCaptainId = null;
      return null;
    }
    scored.sort((a, b) {
      final byScore = b.value.compareTo(a.value);
      if (byScore != 0) return byScore;
      return a.key.compareTo(b.key);
    });
    state.captainId = scored.first.key;
    _pickVice(data, state);
    return state.captainId;
  }

  static void _pickVice(GameData data, CareerState state) {
    final squad = squadIds(data, state);
    String? best;
    var bestScore = -1 << 30;
    for (final id in squad) {
      if (id == state.captainId) continue;
      final player = data.playerById(id);
      if (player == null) continue;
      final score = _captainScore(player);
      if (score > bestScore || (score == bestScore && (best == null || id.compareTo(best) < 0))) {
        bestScore = score;
        best = id;
      }
    }
    state.viceCaptainId = best;
  }

  static double trustOf(GameData data, CareerState state, String playerId) {
    final stored = state.playerTrust[playerId];
    if (stored != null) return stored;
    final player = data.playerById(playerId);
    final ps = state.players[playerId];
    if (player == null || ps == null) return 50;
    return initialTrust(data, player, ps);
  }

  static double addTrust(GameData data, CareerState state, String playerId, double delta) {
    if (playerId.isEmpty || state.clubId.isEmpty) return 0;
    if (!state.players.containsKey(playerId)) return 0;
    final before = trustOf(data, state, playerId);
    final after = (before + delta).clamp(0.0, 100.0).toDouble();
    state.playerTrust[playerId] = after;
    if (state.playerTrust.length > maxTrustEntries) {
      final removable = state.playerTrust.keys
          .where((id) => id != playerId && state.players[id]?.clubId != state.clubId)
          .toList();
      for (final id in removable) {
        state.playerTrust.remove(id);
      }
      while (state.playerTrust.length > maxTrustEntries) {
        final key = state.playerTrust.keys.firstWhere((id) => id != playerId, orElse: () => playerId);
        if (key == playerId) break;
        state.playerTrust.remove(key);
      }
    }
    return after - before;
  }

  static int bondOf(GameData data, CareerState state, String a, String b) {
    if (a == b) return 100;
    final pa = data.playerById(a);
    final pb = data.playerById(b);
    if (pa == null || pb == null) return 0;
    final key = bondKey(a, b);
    final base = initialBond(data, pa, pb);
    final delta = state.squadBonds[key] ?? 0;
    return (base + delta).clamp(-100, 100).toInt();
  }

  static int addBond(GameData data, CareerState state, String a, String b, int delta) {
    if (a == b || a.isEmpty || b.isEmpty) return 0;
    if (data.playerById(a) == null || data.playerById(b) == null) return 0;
    final key = bondKey(a, b);
    final before = bondOf(data, state, a, b);
    final base = initialBond(data, data.playerById(a)!, data.playerById(b)!);
    final nextDelta = ((state.squadBonds[key] ?? 0) + delta).clamp(-100, 100).toInt();
    // Храним только ненулевое отклонение; если совпало со стартом — удаляем.
    if (nextDelta == 0) {
      state.squadBonds.remove(key);
    } else {
      state.squadBonds[key] = nextDelta;
    }
    if (state.squadBonds.length > maxBondEntries) {
      state.squadBonds.remove(key);
    }
    final after = (base + nextDelta).clamp(-100, 100).toInt();
    return after - before;
  }

  static List<String> friendsOf(GameData data, CareerState state, String playerId) {
    final result = <String>[];
    for (final other in squadIds(data, state)) {
      if (other == playerId) continue;
      if (bondOf(data, state, playerId, other) >= friendThreshold) result.add(other);
    }
    return result;
  }

  static List<String> conflictsOf(GameData data, CareerState state, String playerId) {
    final result = <String>[];
    for (final other in squadIds(data, state)) {
      if (other == playerId) continue;
      if (bondOf(data, state, playerId, other) <= conflictThreshold) result.add(other);
    }
    return result;
  }

  /// Самая крепкая дружба и самый острый конфликт состава.
  static List<String>? bestFriendPair(GameData data, CareerState state) {
    final squad = squadIds(data, state);
    List<String>? best;
    var bestValue = friendThreshold - 1;
    for (var i = 0; i < squad.length; i++) {
      for (var j = i + 1; j < squad.length; j++) {
        final value = bondOf(data, state, squad[i], squad[j]);
        if (value > bestValue) {
          bestValue = value;
          best = [squad[i], squad[j]];
        }
      }
    }
    return best;
  }

  static List<String>? worstConflictPair(GameData data, CareerState state) {
    final squad = squadIds(data, state);
    List<String>? worst;
    var worstValue = conflictThreshold + 1;
    for (var i = 0; i < squad.length; i++) {
      for (var j = i + 1; j < squad.length; j++) {
        final value = bondOf(data, state, squad[i], squad[j]);
        if (value < worstValue) {
          worstValue = value;
          worst = [squad[i], squad[j]];
        }
      }
    }
    return worst;
  }

  static int legendOf(CareerState state, String playerId) => state.legendScores[playerId] ?? 0;

  static void addLegend(CareerState state, String playerId, int delta) {
    if (playerId.isEmpty || delta == 0) return;
    final value = (legendOf(state, playerId) + delta).clamp(0, 1000).toInt();
    if (value == 0) {
      state.legendScores.remove(playerId);
      return;
    }
    state.legendScores[playerId] = value;
    if (state.legendScores.length > maxLegendEntries) {
      final keys = state.legendScores.keys.toList()
        ..sort((a, b) => state.legendScores[a]!.compareTo(state.legendScores[b]!));
      while (state.legendScores.length > maxLegendEntries) {
        state.legendScores.remove(keys.removeAt(0));
      }
    }
  }

  static String? legendStatus(int score) {
    if (score >= 400) return 'Легенда клуба';
    if (score >= 200) return 'Ветеран-символ';
    if (score >= 100) return 'Любимец трибун';
    if (score >= 40) return 'Игрок основы';
    return null;
  }

  static String bondLabel(int bond) {
    if (bond >= 70) return 'лучшие друзья';
    if (bond >= friendThreshold) return 'друзья';
    if (bond <= -70) return 'вражда';
    if (bond <= conflictThreshold) return 'конфликт';
    if (bond <= -20) return 'напряжение';
    if (bond >= 25) return 'приятели';
    return 'нейтрально';
  }

  /// Ежедневная (по понедельникам) динамика доверия и легендарности.
  static void onDay(GameData data, CareerState state, DateTime date) {
    if (state.clubId.isEmpty || date.weekday != DateTime.monday) return;
    final clubState = state.clubState(state.clubId);
    if (clubState == null || clubState.matchesPlayed < 5) return;
    for (final id in squadIds(data, state)) {
      final player = data.playerById(id);
      final ps = state.players[id];
      if (player == null || ps == null || !ps.isAvailable) continue;
      final persona = PlayerPersonaEngine.of(player);
      // Амбициозный игрок, который почти не выходит в основе, теряет доверие.
      if (persona.ambition >= 60 && ps.starts * 2 < clubState.matchesPlayed && ps.morale < 58) {
        addTrust(data, state, id, -3);
      }
      // Молодой игрок, которому дают минуты, проникается доверием.
      if (player.age <= 23 && ps.starts > 0 && ps.starts * 2 >= clubState.matchesPlayed) {
        addTrust(data, state, id, 1);
      }
      // Преданные клубу ветераны чуть теплее относятся к тренеру на длинной дистанции.
      if (persona.loyalty >= 70 && ps.starts >= 10) {
        addTrust(data, state, id, 1);
      }
    }
  }

  /// Обновление после матча пользователя: легендарность и доверие.
  static void onUserMatch(GameData data, CareerState state, MatchReport report) {
    final userClubId = state.clubId;
    if (userClubId.isEmpty) return;
    final isHome = report.homeClubId == userClubId;
    final lineup = isHome ? report.homeLineup : report.awayLineup;
    for (final id in lineup) {
      if (state.players[id]?.clubId != userClubId) continue;
      addLegend(state, id, id == state.captainId ? 2 : 1);
      final player = data.playerById(id);
      if (player == null) continue;
      final persona = PlayerPersonaEngine.of(player);
      if (persona.archetype == PersonaArchetype.patriot) {
        addTrust(data, state, id, 1);
      }
    }
    final userGoals = isHome ? report.homeScore : report.awayScore;
    final oppGoals = isHome ? report.awayScore : report.homeScore;
    if (userGoals > oppGoals) {
      // Победа укрепляет доверие всей команды.
      for (final id in lineup) {
        addTrust(data, state, id, 1);
      }
    }
  }

  /// Детерминированный «слух о раздевалке»: кто с кем дружит и кто конфликтует.
  static int pairSeed(String a, String b) => stableHash('bond_pair|${bondKey(a, b)}');

  /// Максимальная абсолютная связь в составе (для тестов и метрик).
  static int strongestBond(GameData data, CareerState state) {
    final squad = squadIds(data, state);
    var strongest = 0;
    for (var i = 0; i < squad.length; i++) {
      for (var j = i + 1; j < squad.length; j++) {
        final value = bondOf(data, state, squad[i], squad[j]).abs();
        if (value > strongest) strongest = value;
      }
    }
    return min(strongest, 100);
  }
}
