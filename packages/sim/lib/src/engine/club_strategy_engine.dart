import 'dart:math';

import '../models/career_state.dart';
import '../models/club_strategy.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import 'facilities_engine.dart';
import 'league_table.dart';
import 'pyramid_engine.dart';

/// Тренеры, стиль и инфраструктура клубов ИИ.
///
/// Раньше клубы ИИ были статичными: один тренер «навсегда», неизменные
/// формация и стиль, инфраструктура 1-го уровня. Движок делает их акторами:
/// неудачный сезон приводит к отставке, новый тренер меняет схему и стиль,
/// а заработанные деньги вкладываются в базу, академию, медцентр и стадион.
class ClubStrategyEngine {
  const ClubStrategyEngine._();

  static const List<String> _firstNames = [
    'Александр', 'Марко', 'Луис', 'Томас', 'Джанни', 'Пабло', 'Юрген', 'Карло',
    'Роджер', 'Диего', 'Рафа', 'Оливер', 'Франк', 'Хосе', 'Стефан', 'Андреа',
    'Мигель', 'Патрик', 'Сержио', 'Дэвид', 'Ларс', 'Иван', 'Матиас', 'Роберто',
  ];

  static const List<String> _lastNames = [
    'Шмидт', 'Морено', 'Конти', 'Лоран', 'ван Дейк', 'Силва', 'Ковач', 'Бергер',
    'Хьюз', 'Феррейра', 'Сантос', 'Мартинес', 'Нильсен', 'Вайс', 'Дюпон', 'Росси',
    'Гарсия', 'Оливейра', 'Келлер', 'Браун', 'Перес', 'де Йонг', 'Соколов', 'Ромеро',
  ];

  static const List<String> _styles = ['balanced', 'possession', 'counter'];

  static String _managerName(String clubId, String season, int seed, int salt) {
    final rng = Random(stableHash('club_manager|$clubId|$season|$seed|$salt'));
    return '${_firstNames[rng.nextInt(_firstNames.length)]} ${_lastNames[rng.nextInt(_lastNames.length)]}';
  }

  /// Создаёт стратегии для клубов, у которых их ещё нет (новая карьера,
  /// старое сохранение, новый клуб после выхода из низшего дивизиона).
  static void ensure(GameData data, CareerState state) {
    for (final club in data.clubs) {
      if (state.clubStrategies.containsKey(club.id)) continue;
      final rng = Random(stableHash('club_strategy|${club.id}|${state.season}|${state.careerSeed}'));
      final strategy = ClubStrategy(
        managerName: _managerName(club.id, state.season, state.careerSeed, 0),
        managerQuality: (club.reputation + rng.nextInt(15) - 7).clamp(38, 93),
        style: const {'balanced', 'possession', 'counter'}.contains(club.preferredStyle)
            ? club.preferredStyle
            : 'balanced',
        formation: formationSlots.containsKey(club.preferredFormation) ? club.preferredFormation : '4-3-3',
        persona: ClubStrategy.personaOf(
          club.id,
          _managerName(club.id, state.season, state.careerSeed, 0),
        ),
        reputation: (40 + ((club.reputation + rng.nextInt(15) - 7).clamp(38, 93)) ~/ 2).clamp(0, 100),
        pressure: 15,
      );
      state.clubStrategies[club.id] = strategy;
    }
  }

  static ClubStrategy strategyOf(GameData data, CareerState state, String clubId) {
    final existing = state.clubStrategies[clubId];
    if (existing != null) return existing;
    ensure(data, state);
    return state.clubStrategies[clubId]!;
  }

  /// Назначает клубу нового тренера со сменой схемы и стиля. Используется
  /// при отставке тренера ИИ, уходе пользователя из клуба и его назначении.
  static void replaceManager(
    GameData data,
    CareerState state,
    String clubId, {
    String tag = '',
    DateTime? date,
  }) {
    final club = data.clubById(clubId);
    if (club == null) return;
    final strategy = strategyOf(data, state, clubId);
    final rng = Random(stableHash('manager_replace|$clubId|${state.season}|$tag|${state.careerSeed}'));
    strategy
      ..managerName = _managerName(clubId, state.season, state.careerSeed, rng.nextInt(1 << 20))
      ..managerQuality = (club.reputation + rng.nextInt(13) - 6).clamp(38, 93)
      ..style = _styles[rng.nextInt(_styles.length)]
      ..formation = formationNames[rng.nextInt(formationNames.length)]
      ..seasonsAtClub = 0
      ..appointedDate = isoDate(date ?? state.date)
      ..persona = ClubStrategy.personaOf(clubId, strategy.managerName)
      ..pressure = 10
      ..reputation = (40 + strategy.managerQuality ~/ 2).clamp(0, 100)
      ..trophies = 0;
    club.preferredStyle = strategy.style;
    club.preferredFormation = strategy.formation;
  }

  /// Человекочитаемая строка о тренере клуба для UI (без скрытого рейтинга).
  static String managerLine(GameData data, CareerState state, String clubId) {
    if (clubId == state.clubId) {
      return 'Тренер: ${state.coachName} · ${state.formation} · ваш клуб';
    }
    final strategy = strategyOf(data, state, clubId);
    final seasons = strategy.seasonsAtClub;
    final seasonsLabel = seasons <= 0
        ? 'новый тренер'
        : '$seasons ${seasons % 10 == 1 && seasons % 100 != 11 ? 'сезон' : (seasons % 10 >= 2 && seasons % 10 <= 4 && (seasons % 100 < 12 || seasons % 100 > 14) ? 'сезона' : 'сезонов')} в клубе';
    return 'Тренер: ${strategy.managerName} · ${styleLabel(strategy.style)} · ${strategy.formation} · $seasonsLabel';
  }

  /// Внутрисезонные отставки тренеров ИИ: раз в месяц клубы, провалившие
  /// ожидания или потерявшие серию, меняют тренера (не более 1–2 на лигу).
  static List<String> processMonthlyAI(GameData data, CareerState state, DateTime date) {
    ensure(data, state);
    if (state.clubId.isEmpty || data.leagues.isEmpty) return const [];
    final changed = <String>[];
    final monthKey = '${date.year}-${date.month.toString().padLeft(2, '0')}';
    for (final league in data.leagues) {
      final table = LeagueTable.compute(data, state, league.id);
      if (table.isEmpty) continue;
      var maxPlayed = 0;
      for (final row in table) {
        if (row.played > maxPlayed) maxPlayed = row.played;
      }
      if (maxPlayed < 10) continue;
      final n = table.length;
      final capKey = 'ai_dismissals:${league.id}:$monthKey';
      final alreadySacked = state.clubEvents.counters[capKey] ?? 0;
      final remaining = 2 - alreadySacked;
      if (remaining <= 0) continue;
      final candidates = <(int, double)>[];
      for (var i = 0; i < table.length; i++) {
        final row = table[i];
        final club = data.clubById(row.clubId);
        if (club == null || club.id == state.clubId) continue;
        final strategy = state.clubStrategies[club.id];
        if (strategy == null) continue;
        final appointed = strategy.appointedDate;
        if (appointed != null && appointed.isNotEmpty) {
          final parsed = DateTime.tryParse(appointed);
          if (parsed != null && date.difference(parsed).inDays < 90) continue;
        }
        final actual = i + 1;
        final expected = expectedRank(data, league.id, club.id);
        var poor = actual - expected >= 5 ||
            (expected <= 4 && actual >= max(8, n ~/ 2)) ||
            (actual >= n - 2 && expected <= n ~/ 2);
        var winless = 0;
        var lossStreak = 0;
        for (var j = row.form.length - 1; j >= 0; j--) {
          final item = row.form[j];
          if (item == 'W') break;
          winless++;
          if (item == 'L') {
            lossStreak++;
          } else {
            break;
          }
        }
        if (winless >= 6 || lossStreak >= 4) poor = true;
        if (!poor) continue;
        final rng = Random(stableHash('ai_manager_form|${club.id}|$monthKey|${state.careerSeed}'));
        final severity = (actual - expected) + lossStreak;
        final chance = (0.35 + severity * 0.05).clamp(0.35, 0.85);
        if (rng.nextDouble() > chance) continue;
        candidates.add((i, chance + rng.nextDouble()));
      }
      if (candidates.isEmpty) continue;
      candidates.sort((a, b) => b.$2.compareTo(a.$2));
      final sackLimit = min(remaining, candidates.length);
      var sacked = 0;
      for (var k = 0; k < candidates.length && sacked < sackLimit; k++) {
        final row = table[candidates[k].$1];
        final club = data.clubById(row.clubId);
        if (club == null) continue;
        final strategy = state.clubStrategies[club.id]!;
        final oldName = strategy.managerName;
        final actual = candidates[k].$1 + 1;
        final expected = expectedRank(data, league.id, club.id);
        replaceManager(
          data,
          state,
          club.id,
          tag: 'inseason_$monthKey',
          date: date,
        );
        changed.add(club.id);
        sacked++;
        state.addArticle(
          category: 'club',
          headline: '${club.name}: новый главный тренер — ${strategy.managerName}',
          body: '${club.name} сменил тренера по ходу сезона: $oldName покинул пост после '
              '$actual-го места при ожиданиях не ниже ${min(n, expected + 2)}-го. '
              'Новым главным тренером назначен ${strategy.managerName}. '
              'Клуб переходит на схему ${strategy.formation} и стиль ${styleLabel(strategy.style)}.',
          date: date,
          outletId: 'football_herald',
          relatedClubIds: [club.id],
          importance: 2,
        );
      }
      if (sacked > 0) {
        state.clubEvents.counters[capKey] = alreadySacked + sacked;
      }
    }
    return changed;
  }

  /// Применяет сохранённые тренерские стили и схемы к клубам датасета.
  static void applyToData(GameData data, CareerState state) {
    for (final entry in state.clubStrategies.entries) {
      final club = data.clubById(entry.key);
      if (club == null) continue;
      final strategy = entry.value;
      if (formationSlots.containsKey(strategy.formation)) club.preferredFormation = strategy.formation;
      if (_styles.contains(strategy.style)) club.preferredStyle = strategy.style;
    }
  }

  /// Ожидаемое место клуба в лиге по репутации на старте сезона.
  static int expectedRank(GameData data, String leagueId, String clubId) {
    final league = data.leagueById(leagueId);
    if (league == null) return 10;
    final ids = List<String>.of(league.clubIds)
      ..sort((a, b) {
        final repA = data.clubById(a)?.reputation ?? 50;
        final repB = data.clubById(b)?.reputation ?? 50;
        final byRep = repB.compareTo(repA);
        return byRep != 0 ? byRep : a.compareTo(b);
      });
    final index = ids.indexOf(clubId);
    return index < 0 ? ids.length : index + 1;
  }

  /// Межсезонный обзор тренеров и инфраструктуры клубов ИИ. Вызывается до
  /// пересчёта репутации, чтобы ожидания считались по стартовым силам.
  static void processSeasonEnd({
    required GameData data,
    required CareerState state,
    required Map<String, List<TableRow>> tables,
    required DateTime date,
  }) {
    ensure(data, state);
    final seasonCode = state.season.replaceAll('/', '');
    var sackedCount = 0;
    for (final league in data.leagues) {
      final table = tables[league.id];
      if (table == null || table.isEmpty) continue;
      final n = table.length;
      for (var i = 0; i < table.length; i++) {
        final club = data.clubById(table[i].clubId);
        if (club == null || club.id == state.clubId) continue;
        final strategy = state.clubStrategies[club.id]!;
        final actual = i + 1;
        final expected = expectedRank(data, league.id, club.id);
        final collapsed = expected <= 2 && actual >= 6;
        final underperformed = actual - expected >= 7;
        final bottomCrash = actual > n - 4 && expected <= n ~/ 2;
        var sacked = collapsed || underperformed || bottomCrash;
        // Небольшая стохастика: не каждый провал заканчивается отставкой,
        // но она воспроизводима от сезона и сида карьеры.
        if (sacked) {
          final rng = Random(stableHash('manager_sack|${club.id}|$seasonCode|${state.careerSeed}'));
          if (!collapsed && rng.nextDouble() < 0.25) sacked = false;
        }
        if (sacked) {
          final salt = strategy.managerName.hashCode ^ seasonCode.hashCode;
          final rng = Random(stableHash('manager_new|${club.id}|$seasonCode|${state.careerSeed}'));
          final oldName = strategy.managerName;
          strategy
            ..managerName = _managerName(club.id, state.season, state.careerSeed, salt)
            ..managerQuality = (club.reputation + rng.nextInt(13) - 6).clamp(38, 93)
            ..style = _styles[rng.nextInt(_styles.length)]
            ..formation = formationNames[rng.nextInt(formationNames.length)]
            ..seasonsAtClub = 0
            ..appointedDate = isoDate(date);
          // Новый тренер может сменить и предпочтительную схему клуба.
          club.preferredStyle = strategy.style;
          club.preferredFormation = strategy.formation;
          sackedCount++;
          // Не засыпаем ленту десятками заметок об отставках: подробно
          // освещаем первые самые заметные перестановки сезона.
          final newsworthy = sackedCount <= 8 || club.id == state.clubId;
          if (newsworthy) {
            state.addArticle(
              category: 'club',
              headline: '${club.name}: новый главный тренер — ${strategy.managerName}',
              body: '${club.name} объявил об отставке $oldName после сезона ($actual-е место при ожиданиях '
                  'не ниже ${min(n, expected + 2)}-го). Новым главным тренером назначен ${strategy.managerName}. '
                  'Клуб переходит на схему ${strategy.formation} и стиль ${_styleLabel(strategy.style)}.',
              date: date,
              relatedClubIds: [club.id],
              importance: 2,
            );
          }
        } else {
          strategy.seasonsAtClub += 1;
          if (actual <= expected - 2) {
            strategy.managerQuality = (strategy.managerQuality + 1).clamp(35, 95);
          }
        }
      }
    }

    // Инфраструктура ИИ: клубы вкладывают свободные средства в развитие.
    for (final club in data.clubs) {
      if (club.id == state.clubId) continue;
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      final clubState = state.clubState(club.id);
      if (clubState == null) continue;
      _maybeUpgradeAIFacility(clubState);
    }
  }

  static void _maybeUpgradeAIFacility(ClubState clubState) {
    final options = <(FacilityType, int)>[
      (FacilityType.training, clubState.trainingLevel),
      (FacilityType.academy, clubState.academyLevel),
      (FacilityType.medical, clubState.medicalLevel),
      (FacilityType.stadium, clubState.stadiumLevel),
    ];
    // Сначала самые дешёвые и полезные направления; стадион — в последнюю очередь.
    options.sort((a, b) {
      final costA = FacilitiesEngine.costFor(a.$1, a.$2);
      final costB = FacilitiesEngine.costFor(b.$1, b.$2);
      final byCost = costA.compareTo(costB);
      return byCost != 0 ? byCost : a.$2.compareTo(b.$2);
    });
    for (final (type, level) in options) {
      if (level >= FacilitiesEngine.maxLevel) continue;
      final cost = FacilitiesEngine.costFor(type, level);
      // Оставляем резерв на трансферы и зарплаты: апгрейд только из ощутимого
      // профицита, а не в ущерб составу.
      if (clubState.balanceEur < cost * 3) continue;
      clubState.balanceEur -= cost;
      switch (type) {
        case FacilityType.stadium:
          clubState.stadiumLevel = level + 1;
        case FacilityType.training:
          clubState.trainingLevel = level + 1;
        case FacilityType.academy:
          clubState.academyLevel = level + 1;
        case FacilityType.medical:
          clubState.medicalLevel = level + 1;
      }
      return;
    }
  }

  static String styleLabel(String style) => switch (style) {
        'possession' => 'контроль мяча',
        'counter' => 'быстрые контратаки',
        _ => 'сбалансированная игра',
      };

  static String _styleLabel(String style) => styleLabel(style);
}
