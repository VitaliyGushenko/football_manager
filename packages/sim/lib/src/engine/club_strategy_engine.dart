import 'dart:math';

import '../models/career_state.dart';
import '../models/club_strategy.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import 'facilities_engine.dart';
import 'league_table.dart';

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
      ..seasonsAtClub = 0;
    club.preferredStyle = strategy.style;
    club.preferredFormation = strategy.formation;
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
            ..seasonsAtClub = 0;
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

  static String _styleLabel(String style) => switch (style) {
        'possession' => 'контроль мяча',
        'counter' => 'быстрые контратаки',
        _ => 'сбалансированная игра',
      };
}
