import 'dart:math';

import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import 'league_table.dart';

/// Расширенная пресса и слухи: еженедельные заметки СМИ о клубе и тренере.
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
    final rumors = <(String, String)>[];

    if (played >= 3 && position > 0 && position <= max(2, state.objectiveTarget)) {
      rumors.add((
        'СМИ хвалят ${club.name}',
        'Пресса отмечает уверенную игру ${club.name} и хвалит тренерский штаб. Команда идёт на $position-м месте.',
      ));
    }
    if (state.boardConfidence < 40 && played >= 3) {
      rumors.add((
        'СМИ обсуждают будущее тренера',
        'По данным СМИ, руководство ${club.name} недовольно результатами. Тренер сохраняет поддержку раздевалки.',
      ));
    }
    if (topScorer != null) {
      rumors.add((
        'Слухи: ${topScorer.$1} в сфере интересов клубов',
        'Скауты нескольких клубов следят за ${topScorer.$1} (${topScorer.$2} гол(ов) в сезоне). ${club.name} не намерен расставаться с игроком.',
      ));
    }
    if (state.jobOffers.isNotEmpty) {
      final offerClub = data.clubById(state.jobOffers[rng.nextInt(state.jobOffers.length)].clubId)?.name;
      if (offerClub != null) {
        rumors.add((
          'Слухи: $offerClub хочет видеть тренера',
          'По информации СМИ, $offerClub рассматривает ${state.coachName} в качестве кандидата на пост главного тренера.',
        ));
      }
    }
    if (rumors.isEmpty) {
      final leagueName = league?.name ?? 'чемпионат';
      rumors.add((
        'Обзор прессы',
        'СМИ пишут о подготовке ${club.name} к матчам $leagueName и атмосфере в команде.',
      ));
    }
    final pick = rumors[rng.nextInt(rumors.length)];
    state.addArticle(category: 'media', headline: pick.$1, body: pick.$2, date: date);
    return pick.$1;
  }

  static (String, int)? _topScorer(GameData data, CareerState state, String clubId) {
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
    return (name, goals);
  }
}
