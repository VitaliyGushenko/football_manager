import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/season_archive.dart';
import 'story_models.dart';

/// Заметка «Газеты сезона».
class NewspaperStory {
  const NewspaperStory({
    required this.title,
    required this.text,
    required this.kind,
    required this.date,
    this.weight = 1,
  });

  final String title;
  final String text;
  final String kind;
  final String date;
  final int weight;
}

/// «Газета сезона»: первая полоса и главные сюжеты завершившегося сезона.
class SeasonNewspaper {
  const SeasonNewspaper({
    required this.season,
    required this.headline,
    required this.lead,
    required this.stories,
    this.coachName = '',
    this.clubName = '',
  });

  final String season;
  final String headline;
  final String lead;
  final List<NewspaperStory> stories;
  final String coachName;
  final String clubName;
}

/// Хроника карьеры: газета сезона, итоги и ключевые моменты для альманаха.
class ChronicleEngine {
  const ChronicleEngine._();

  /// «Газета сезона» по последнему завершённому сезону (или указанному).
  static SeasonNewspaper newspaper(GameData data, CareerState state, {String? season}) {
    String target = season ?? '';
    if (target.isEmpty) {
      for (final archive in state.seasonHistory) {
        if (archive.season.compareTo(target) > 0) target = archive.season;
      }
      if (target.isEmpty) target = state.season;
    }
    final entries = state.chronicle
        .where((e) => e.season == target && e.kind != 'season')
        .toList()
      ..sort((a, b) {
        final byWeight = b.weight.compareTo(a.weight);
        if (byWeight != 0) return byWeight;
        final byDate = b.date.compareTo(a.date);
        if (byDate != 0) return byDate;
        return b.id.compareTo(a.id);
      });

    final archive = _archiveFor(state, target);
    final stories = <NewspaperStory>[];
    // Итоги турниров из архива — главные факты сезона.
    if (archive != null) {
      for (final competition in archive.competitions.values) {
        if (competition.winnerClubId != null) {
          stories.add(NewspaperStory(
            title: '${competition.name}: чемпион — ${competition.winnerClubName}',
            text: 'Сезон ${archive.season} завершён. Победителем ${competition.name} стал ${competition.winnerClubName}.',
            kind: 'trophy',
            date: '',
            weight: 3,
          ));
        }
      }
      final awards = archive.awards;
      if (awards.playerOfSeasonName.isNotEmpty) {
        stories.add(NewspaperStory(
          title: 'Игрок сезона — ${awards.playerOfSeasonName}',
          text: 'Лучшим игроком сезона признан ${awards.playerOfSeasonName}.'
              '${awards.topScorerName.isNotEmpty ? ' Лучший бомбардир — ${awards.topScorerName} (${awards.topScorerGoals}).' : ''}',
          kind: 'award',
          date: '',
          weight: 2,
        ));
      }
    }
    for (final entry in entries) {
      if (stories.length >= 6) break;
      stories.add(NewspaperStory(
        title: entry.title,
        text: entry.text,
        kind: entry.kind,
        date: entry.date,
        weight: entry.weight,
      ));
    }
    final club = data.clubById(state.clubId);
    String headline;
    String lead;
    if (entries.isNotEmpty) {
      headline = entries.first.title;
      lead = entries.first.text;
    } else if (stories.isNotEmpty) {
      headline = stories.first.title;
      lead = stories.first.text;
    } else {
      headline = 'Сезон $target завершён';
      lead = '${club?.name ?? 'Клуб'} завершает сезон. Впереди — новые цели и новые истории.';
    }
    return SeasonNewspaper(
      season: target,
      headline: headline,
      lead: lead,
      stories: List<NewspaperStory>.unmodifiable(stories),
      coachName: state.coachName,
      clubName: club?.name ?? '',
    );
  }

  static SeasonArchive? _archiveFor(CareerState state, String season) {
    SeasonArchive? found;
    for (final archive in state.seasonHistory) {
      if (archive.season == season) found = archive;
    }
    return found;
  }

  /// Число трофеев и повышений в хронике карьеры.
  static int trophiesCount(CareerState state) =>
      state.chronicle.where((e) => e.kind == 'trophy' || e.kind == 'promotion').length;

  /// Счёт карьеры для рейтинга эпох в альманахе.
  static int careerScore(CareerState state) {
    final trophies = trophiesCount(state);
    final awards = state.chronicle.where((e) => e.kind == 'award').length;
    final seasons = state.seasonHistory.length;
    return trophies * 10 + awards * 3 + seasons * 2;
  }

  /// Ключевые моменты карьеры для альманаха (строки «заголовок — текст»).
  static List<String> careerHighlights(CareerState state, {int limit = 6}) {
    final sorted = [...state.chronicle]..sort((a, b) {
        final byWeight = b.weight.compareTo(a.weight);
        if (byWeight != 0) return byWeight;
        return b.date.compareTo(a.date);
      });
    return sorted
        .where((e) => e.weight >= 2)
        .take(limit)
        .map((e) => e.text.isEmpty ? e.title : '${e.title}. ${e.text}')
        .toList(growable: false);
  }

  /// Сводка карьеры: сезоны, трофеи, счёт и ключевые моменты.
  static Map<String, Object> careerSummary(CareerState state) => {
        'seasons': state.seasonHistory.length,
        'trophies': trophiesCount(state),
        'score': careerScore(state),
        'highlights': careerHighlights(state),
      };

  /// Добавляет запись в хронику, если такой ещё нет (по заголовку и дате).
  static bool recordOnce(
    CareerState state, {
    required String kind,
    required String title,
    required String text,
    int weight = 1,
    String? playerId,
    String? clubId,
    String? competitionId,
    DateTime? date,
    String? arcId,
  }) {
    for (final entry in state.chronicle) {
      if (entry.kind == kind && entry.title == title && entry.date == isoDate(date ?? state.date)) {
        return false;
      }
    }
    state.addChronicle(
      kind: kind,
      title: title,
      text: text,
      weight: weight,
      playerId: playerId,
      clubId: clubId,
      competitionId: competitionId,
      date: date,
      arcId: arcId,
    );
    return true;
  }
}

/// Пустая заметка-заглушка не нужна: тип используется только для списков газеты.
typedef ChronicleStory = ChronicleEntry;
