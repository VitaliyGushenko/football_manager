import 'dart:math';

import '../engine/league_table.dart';
import '../match/match_engine.dart' show MatchEventType, MatchReport;
import '../models/career_state.dart';
import '../models/european_competition.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/player.dart';
import '../models/player_traits.dart';
import '../press/press_models.dart';
import '../tactics/tactical_resolver.dart';

/// Тональности командных установок (используются для памяти и затухания).
class TeamTalkTones {
  const TeamTalkTones._();

  static const String calm = 'calm';
  static const String confident = 'confident';
  static const String demanding = 'demanding';
  static const String supportive = 'supportive';
  static const String tactical = 'tactical';
  static const String defiant = 'defiant';
  static const String proud = 'proud';
  static const String focused = 'focused';
  static const String critical = 'critical';
  static const String none = 'none';
}

class TeamTalkOption {
  const TeamTalkOption({
    required this.id,
    required this.label,
    required this.description,
    this.tone = TeamTalkTones.calm,
  });

  final String id;
  final String label;
  final String description;
  final String tone;

  TeamTalkOption copyWith({String? label, String? description}) => TeamTalkOption(
        id: id,
        label: label ?? this.label,
        description: description ?? this.description,
        tone: tone,
      );
}

/// Командная установка тренера до или после матча.
class TeamTalk {
  const TeamTalk({
    required this.title,
    required this.subtitle,
    required this.options,
    required this.preMatch,
    this.scenario = 'neutral',
    this.contextLines = const [],
  });

  final String title;
  final String subtitle;
  final List<TeamTalkOption> options;
  final bool preMatch;

  /// Контекстный сценарий разговора (derby, favorite, underdog, ...).
  final String scenario;

  /// Короткие факты о ситуации для шапки диалога.
  final List<String> contextLines;
}

class TeamTalkReaction {
  const TeamTalkReaction({
    required this.playerId,
    required this.playerName,
    required this.text,
    required this.sentiment,
  });

  final String playerId;
  final String playerName;
  final String text;

  /// positive / negative / neutral.
  final String sentiment;
}

/// Результат применения установки: реплики игроков, эффекты и сводка.
class TeamTalkOutcome {
  const TeamTalkOutcome({
    required this.applied,
    required this.optionId,
    required this.tone,
    required this.scenario,
    required this.message,
    this.reactions = const [],
    this.effects = const [],
    this.moraleDelta = 0,
    this.formDelta = 0,
    this.affectedCount = 0,
    this.attenuated = false,
  });

  final bool applied;
  final String optionId;
  final String tone;
  final String scenario;
  final String message;
  final List<TeamTalkReaction> reactions;
  final List<String> effects;

  /// Средние фактические изменения среди затронутых игроков.
  final double moraleDelta;
  final double formDelta;
  final int affectedCount;

  /// true, если повтор тона был ослаблен.
  final bool attenuated;

  bool get skipped => optionId == 'none';
}

/// Контекст установки: факты о команде, сопернике, серии, таблице и прессе.
class TeamTalkContext {
  const TeamTalkContext({
    required this.preMatch,
    required this.fixtureId,
    required this.date,
    required this.opponentId,
    required this.opponentName,
    required this.userClubName,
    required this.scenario,
    required this.scenarioLabel,
    required this.reputationDiff,
    required this.userForm,
    required this.opponentForm,
    required this.winStreak,
    required this.lossStreak,
    required this.unbeatenStreak,
    required this.winlessStreak,
    required this.lastUserGoals,
    required this.lastOpponentGoals,
    required this.margin,
    required this.lastWasHeavyLoss,
    required this.avgMorale,
    required this.avgFitness,
    required this.lowMoraleCount,
    required this.tiredCount,
    required this.matchesInTenDays,
    required this.denseCalendar,
    required this.isDerby,
    required this.isCup,
    required this.isEuropean,
    required this.isFinal,
    required this.isKnockout,
    required this.outcome,
    required this.wonByShootout,
    required this.lostByShootout,
    required this.cleanSheet,
    required this.bigWin,
    required this.heavyLoss,
    required this.comebackWin,
    required this.redCard,
    required this.lateGoalConceded,
    required this.importanceLabel,
    this.userPosition,
    this.opponentPosition,
    this.tableSize,
    this.tableZone = 'unknown',
    this.hasPressContext = false,
    this.pressTone = '',
    this.pressPromise,
  });

  final bool preMatch;
  final String fixtureId;
  final String date;
  final String opponentId;
  final String opponentName;
  final String userClubName;
  final String scenario;
  final String scenarioLabel;
  final int reputationDiff;
  final List<String> userForm;
  final List<String> opponentForm;
  final int winStreak;
  final int lossStreak;
  final int unbeatenStreak;
  final int winlessStreak;
  final int lastUserGoals;
  final int lastOpponentGoals;

  /// Разница мячей пользователя в последнем/текущем матче.
  final int margin;
  final bool lastWasHeavyLoss;
  final double avgMorale;
  final double avgFitness;
  final int lowMoraleCount;
  final int tiredCount;
  final int matchesInTenDays;
  final bool denseCalendar;
  final bool isDerby;
  final bool isCup;
  final bool isEuropean;
  final bool isFinal;
  final bool isKnockout;
  final String outcome;
  final bool wonByShootout;
  final bool lostByShootout;
  final bool cleanSheet;
  final bool bigWin;
  final bool heavyLoss;
  final bool comebackWin;
  final bool redCard;
  final bool lateGoalConceded;
  final String importanceLabel;
  final int? userPosition;
  final int? opponentPosition;
  final int? tableSize;
  final String tableZone;
  final bool hasPressContext;
  final String pressTone;
  final String? pressPromise;

  bool get hostilePress =>
      pressTone == PressTones.aggressive ||
      pressTone == PressTones.conflict ||
      pressTone == PressTones.blamePlayers ||
      pressTone == PressTones.blameRefs;

  String get pressToneLabel => pressTone.isEmpty ? '' : PressTones.label(pressTone);

  String? get pressPromiseLabel {
    final key = pressPromise;
    if (key == null || key.isEmpty) return null;
    return PressPromises.label(key);
  }
}

class _TalkDef {
  const _TalkDef({
    required this.id,
    required this.label,
    required this.description,
    required this.tone,
    required this.message,
  });

  final String id;
  final String label;
  final String description;
  final String tone;
  final String message;
}

class _Delta {
  const _Delta(this.morale, this.form);
  final double morale;
  final double form;
}

class _RecentResult {
  const _RecentResult({
    required this.fixtureId,
    required this.date,
    required this.opponentId,
    required this.outcome,
    required this.userGoals,
    required this.opponentGoals,
    this.shootoutDecided = false,
  });

  final String fixtureId;
  final String date;
  final String opponentId;

  /// W / D / L относительно клуба пользователя.
  final String outcome;
  final int userGoals;
  final int opponentGoals;
  final bool shootoutDecided;

  int get margin => userGoals - opponentGoals;
}

class _StreakInfo {
  const _StreakInfo({
    required this.winStreak,
    required this.lossStreak,
    required this.unbeatenStreak,
    required this.winlessStreak,
  });

  final int winStreak;
  final int lossStreak;
  final int unbeatenStreak;
  final int winlessStreak;
}

class _SquadStats {
  const _SquadStats({
    required this.avgMorale,
    required this.avgFitness,
    required this.lowMoraleCount,
    required this.tiredCount,
  });

  final double avgMorale;
  final double avgFitness;
  final int lowMoraleCount;
  final int tiredCount;
}

class _TableInfo {
  const _TableInfo({
    this.userPosition,
    this.opponentPosition,
    this.tableSize,
    this.zone = 'unknown',
    this.finalStretch = false,
  });

  final int? userPosition;
  final int? opponentPosition;
  final int? tableSize;
  final String zone;
  final bool finalStretch;
}

class _PressCtx {
  const _PressCtx({this.tone = '', this.promise});
  final String tone;
  final String? promise;
}

/// Командные установки до и после матча: контекстные сценарии, адресные
/// эффекты на заявку, память тона и реплики игроков.
class TeamTalkEngine {
  const TeamTalkEngine._();

  static const TeamTalkOption noTalkOption = TeamTalkOption(
    id: 'none',
    label: 'Без разговора',
    description: 'Оставить команду в покое: мораль и форма не изменятся.',
    tone: TeamTalkTones.none,
  );

  static const Map<String, String> _scenarioLabels = {
    'derby': 'Дерби',
    'favorite': 'Мы фавориты',
    'underdog': 'Мы андердоги',
    'crisis_run': 'Серия неудач',
    'good_run': 'Удачная серия',
    'cup_rotation': 'Кубковый матч',
    'euro_night': 'Еврокубковый вечер',
    'after_heavy_loss': 'После крупного поражения',
    'must_win': 'Решающий матч',
    'neutral': 'Обычный матч',
  };

  static const Map<String, List<String>> _preScenarioOptions = {
    'neutral': ['calm', 'confident', 'demanding', 'relaxed'],
    'derby': ['derby_fans', 'derby_battle', 'derby_cool', 'calm'],
    'favorite': ['confident', 'favorite_press', 'favorite_patience', 'favorite_rotation', 'calm'],
    'underdog': ['underdog_fight', 'underdog_compact', 'underdog_nothing_to_lose', 'calm'],
    'crisis_run': ['crisis_truth', 'crisis_unite', 'crisis_ultimatum', 'calm'],
    'good_run': ['good_run_keep', 'good_run_humble', 'good_run_rotate', 'confident'],
    'cup_rotation': ['cup_serious', 'cup_rotate', 'cup_youngsters', 'calm'],
    'euro_night': ['euro_history', 'euro_discipline', 'euro_believe', 'demanding'],
    'after_heavy_loss': ['heavy_own_it', 'heavy_reset', 'heavy_anger', 'calm'],
    'must_win': ['must_final', 'must_focus', 'must_believe', 'demanding'],
  };

  static const Map<String, _TalkDef> _preBank = {
    'calm': _TalkDef(
      id: 'calm',
      label: 'Спокойно, играем в свой футбол',
      description: 'Без лишнего давления: собранность и уверенность всей команды.',
      tone: TeamTalkTones.calm,
      message: 'Команда спокойно и уверенно подходит к матчу.',
    ),
    'confident': _TalkDef(
      id: 'confident',
      label: 'Уверенно: мы сильнее',
      description: 'Заряжает против равного или более слабого соперника. Против явно более сильного — риск переоценить силы.',
      tone: TeamTalkTones.confident,
      message: 'Игроки заряжены уверенностью тренера.',
    ),
    'demanding': _TalkDef(
      id: 'demanding',
      label: 'Требую максимум',
      description: 'Мотивированные игроки получат заряд и прибавят в форме, но не всем понравится жёсткий тон.',
      tone: TeamTalkTones.demanding,
      message: 'Часть игроков загорелась идеей, но не всем понравился жёсткий тон.',
    ),
    'relaxed': _TalkDef(
      id: 'relaxed',
      label: 'Никакого давления',
      description: 'Поддержит игроков с низкой моралью, остальным настроение почти не изменит.',
      tone: TeamTalkTones.supportive,
      message: 'Команда почувствовала свободу и поддержку тренера.',
    ),
    'derby_fans': _TalkDef(
      id: 'derby_fans',
      label: 'За дерби отвечаем перед болельщиками',
      description: 'Атмосфера трибун зарядит команду, но добавит ответственности.',
      tone: TeamTalkTones.defiant,
      message: 'Трибуны услышали тренера — команда заряжена на дерби.',
    ),
    'derby_battle': _TalkDef(
      id: 'derby_battle',
      label: 'Битва за каждый метр',
      description: 'Каждая дуэль — принципиальная. Требует собранности и характера.',
      tone: TeamTalkTones.demanding,
      message: 'Настрой на борьбу передан: в раздевалке чувствуется злость и концентрация.',
    ),
    'derby_cool': _TalkDef(
      id: 'derby_cool',
      label: 'Холодная голова в дерби',
      description: 'Эмоции — в сторону: дисциплина и тактика важнее запала.',
      tone: TeamTalkTones.tactical,
      message: 'Команда сохранила холодную голову перед дерби.',
    ),
    'favorite_press': _TalkDef(
      id: 'favorite_press',
      label: 'Играем первым номером',
      description: 'Возьмите мяч и диктуйте темп — соперник слабее.',
      tone: TeamTalkTones.confident,
      message: 'Команда готова играть первым номером.',
    ),
    'favorite_patience': _TalkDef(
      id: 'favorite_patience',
      label: 'Терпение до первого шанса',
      description: 'Не форсируем, вскрываем оборону соперника.',
      tone: TeamTalkTones.tactical,
      message: 'Игроки настроены терпеливо вскрывать оборону.',
    ),
    'favorite_rotation': _TalkDef(
      id: 'favorite_rotation',
      label: 'Дадим шанс свежим',
      description: 'Ротация сохранит силы, но может стоить сыгранности.',
      tone: TeamTalkTones.calm,
      message: 'Свежие игроки получили шанс, лидеры — передышку.',
    ),
    'underdog_fight': _TalkDef(
      id: 'underdog_fight',
      label: 'Бьёмся за каждое очко',
      description: 'Соперник сильнее, но характер и дисциплина могут уравновесить.',
      tone: TeamTalkTones.defiant,
      message: 'Команда готова биться за каждый метр.',
    ),
    'underdog_compact': _TalkDef(
      id: 'underdog_compact',
      label: 'Компактно и на контратаках',
      description: 'Отдаём мяч и ждём свой шанс.',
      tone: TeamTalkTones.tactical,
      message: 'План на компактную игру и контратаки принят.',
    ),
    'underdog_nothing_to_lose': _TalkDef(
      id: 'underdog_nothing_to_lose',
      label: 'Нам нечего терять',
      description: 'Свобода от давления поможет раскрепоститься.',
      tone: TeamTalkTones.supportive,
      message: 'Игроки почувствовали свободу: терять действительно нечего.',
    ),
    'crisis_truth': _TalkDef(
      id: 'crisis_truth',
      label: 'Честный разговор: где мы просели',
      description: 'Признаём проблемы и возвращаемся к простым вещам.',
      tone: TeamTalkTones.tactical,
      message: 'Команда спокойно посмотрела на свои проблемы.',
    ),
    'crisis_unite': _TalkDef(
      id: 'crisis_unite',
      label: 'Сейчас важнее сплотиться',
      description: 'Поддержка и единство важнее жёстких требований.',
      tone: TeamTalkTones.supportive,
      message: 'Раздевалка сплотилась вокруг тренера.',
    ),
    'crisis_ultimatum': _TalkDef(
      id: 'crisis_ultimatum',
      label: 'Или меняем отношение, или ничего не изменится',
      description: 'Рискованно: может встряхнуть, а может добить мораль.',
      tone: TeamTalkTones.demanding,
      message: 'Ультиматум встряхнул одних и придавил других.',
    ),
    'good_run_keep': _TalkDef(
      id: 'good_run_keep',
      label: 'Держим уровень',
      description: 'Хвалим за серию, но требуем не сбавлять.',
      tone: TeamTalkTones.focused,
      message: 'Команда держит планку и не собирается сбавлять.',
    ),
    'good_run_humble': _TalkDef(
      id: 'good_run_humble',
      label: 'Скромно: работа ещё не закончена',
      description: 'Не даём эйфории взять верх.',
      tone: TeamTalkTones.calm,
      message: 'Игроки приняли похвалу сдержанно и вернулись к работе.',
    ),
    'good_run_rotate': _TalkDef(
      id: 'good_run_rotate',
      label: 'Свежая кровь в составе',
      description: 'Серия — не повод изматывать лидеров.',
      tone: TeamTalkTones.supportive,
      message: 'Ротация оживила раздевалку, лидеры отдохнут.',
    ),
    'cup_rotate': _TalkDef(
      id: 'cup_rotate',
      label: 'Ротация: проверяем резерв',
      description: 'Даём шанс запасным, не сбрасывая турнир.',
      tone: TeamTalkTones.calm,
      message: 'Резерв получил шанс, основа — передышку.',
    ),
    'cup_serious': _TalkDef(
      id: 'cup_serious',
      label: 'Кубок — тоже трофей',
      description: 'Сильнейший состав и максимальная концентрация.',
      tone: TeamTalkTones.demanding,
      message: 'Команда понимает: кубок — тоже трофей.',
    ),
    'cup_youngsters': _TalkDef(
      id: 'cup_youngsters',
      label: 'Шанс молодым',
      description: 'Молодёжь получит минуты, но ответственность на всех.',
      tone: TeamTalkTones.supportive,
      message: 'Молодёжь загорелась шансом, опытные подстрахуют.',
    ),
    'euro_history': _TalkDef(
      id: 'euro_history',
      label: 'Европейский вечер — время больших матчей',
      description: 'Заряжаем на особенный вечер под огнями стадиона.',
      tone: TeamTalkTones.defiant,
      message: 'Европейский вечер ощущается в раздевалке.',
    ),
    'euro_discipline': _TalkDef(
      id: 'euro_discipline',
      label: 'Дисциплина важнее эмоций',
      description: 'На таком уровне наказывают за любую ошибку.',
      tone: TeamTalkTones.tactical,
      message: 'Команда сосредоточена на дисциплине и деталях.',
    ),
    'euro_believe': _TalkDef(
      id: 'euro_believe',
      label: 'Верим в себя',
      description: 'Никакого страха перед именем соперника.',
      tone: TeamTalkTones.confident,
      message: 'Игроки не боятся имени соперника.',
    ),
    'heavy_own_it': _TalkDef(
      id: 'heavy_own_it',
      label: 'Беру ответственность на себя',
      description: 'Тренер защищает игроков, снимая часть давления.',
      tone: TeamTalkTones.supportive,
      message: 'Тренер взял удар на себя — игроки почувствовали поддержку.',
    ),
    'heavy_reset': _TalkDef(
      id: 'heavy_reset',
      label: 'Забываем счёт, но помним ошибки',
      description: 'Рабочий разбор без поиска виноватых.',
      tone: TeamTalkTones.tactical,
      message: 'Команда переключилась с эмоций на работу над ошибками.',
    ),
    'heavy_anger': _TalkDef(
      id: 'heavy_anger',
      label: 'Такой игры я не потерплю',
      description: 'Жёсткий тон после разгрома может дать обратный эффект.',
      tone: TeamTalkTones.demanding,
      message: 'Жёсткие слова после разгрома только усилили напряжение.',
    ),
    'must_final': _TalkDef(
      id: 'must_final',
      label: 'Это финальный экзамен',
      description: 'Один матч решает сезон — максимальная концентрация.',
      tone: TeamTalkTones.demanding,
      message: 'Команда собрана на решающий матч.',
    ),
    'must_focus': _TalkDef(
      id: 'must_focus',
      label: 'Одна игра — одна задача',
      description: 'Не думаем о таблице, играем здесь и сейчас.',
      tone: TeamTalkTones.tactical,
      message: 'Игроки думают только об одной игре.',
    ),
    'must_believe': _TalkDef(
      id: 'must_believe',
      label: 'Судьба в наших руках',
      description: 'Уверенность и вера в план на игру.',
      tone: TeamTalkTones.confident,
      message: 'В раздевалке верят, что судьба в своих руках.',
    ),
  };

  static const Map<String, _TalkDef> _postBank = {
    'praise': _TalkDef(
      id: 'praise',
      label: 'Отличная работа, так держать',
      description: 'Похвала всей команде и отдельно лучшему игроку матча.',
      tone: TeamTalkTones.proud,
      message: 'Команда воодушевлена похвалой тренера.',
    ),
    'focused': _TalkDef(
      id: 'focused',
      label: 'Хорошая победа, но не расслабляемся',
      description: 'Сдержанная похвала и настрой на дальнейшую работу.',
      tone: TeamTalkTones.focused,
      message: 'Победа отмечена, но тренер сразу вернул команду к работе.',
    ),
    'critical_win': _TalkDef(
      id: 'critical_win',
      label: 'Победа есть, но игра сырая',
      description: 'Требовательный разбор: чуть больше концентрации, но удар по настроению.',
      tone: TeamTalkTones.critical,
      message: 'Игроки понимают требования, но недовольны резкой оценкой игры.',
    ),
    'win_streak_keep': _TalkDef(
      id: 'win_streak_keep',
      label: 'Серия — это теперь наш стандарт',
      description: 'Хвалим за серию и требуем держать планку.',
      tone: TeamTalkTones.focused,
      message: 'Команда приняла серию как стандарт и готова держать уровень.',
    ),
    'win_streak_humble': _TalkDef(
      id: 'win_streak_humble',
      label: 'Не зазнавайтесь: впереди новый тест',
      description: 'Сбиваем эйфорию и возвращаем команду к работе.',
      tone: TeamTalkTones.calm,
      message: 'Игроки не дали эйфории взять верх.',
    ),
    'big_win_humble': _TalkDef(
      id: 'big_win_humble',
      label: 'Красиво, но впереди более серьёзные тесты',
      description: 'Признаём качество игры, но не позволяем почивать на лаврах.',
      tone: TeamTalkTones.focused,
      message: 'Команда рада победе, но понимает: впереди более серьёзные тесты.',
    ),
    'derby_win_fans': _TalkDef(
      id: 'derby_win_fans',
      label: 'Праздник для болельщиков',
      description: 'Отмечаем победу в дерби вместе с трибунами.',
      tone: TeamTalkTones.proud,
      message: 'Раздевалка празднует победу в дерби вместе с болельщиками.',
    ),
    'shootout_win_cool': _TalkDef(
      id: 'shootout_win_cool',
      label: 'Характер в серии пенальти',
      description: 'Отмечаем хладнокровие и выдержку в решающей серии.',
      tone: TeamTalkTones.proud,
      message: 'Команда выстояла в серии пенальти и поверила в свой характер.',
    ),
    'win_clean_sheet': _TalkDef(
      id: 'win_clean_sheet',
      label: 'Победа на ноль — порядок в обороне',
      description: 'Отдельно хвалим оборону за надёжность.',
      tone: TeamTalkTones.focused,
      message: 'Тренер отметил надёжную игру в обороне.',
    ),
    'win_comeback': _TalkDef(
      id: 'win_comeback',
      label: 'Волевая победа — это характер',
      description: 'Отмечаем умение переломить ход матча.',
      tone: TeamTalkTones.proud,
      message: 'Волевая победа сплотила команду.',
    ),
    'cup_win_rotated': _TalkDef(
      id: 'cup_win_rotated',
      label: 'Ротация справилась',
      description: 'Хвалим резерв за победу в кубковом матче.',
      tone: TeamTalkTones.proud,
      message: 'Резерв доказал, что на него можно рассчитывать.',
    ),
    'euro_win_away': _TalkDef(
      id: 'euro_win_away',
      label: 'Выездная победа в Европе — дорогого стоит',
      description: 'Отмечаем значимый результат на европейской арене.',
      tone: TeamTalkTones.proud,
      message: 'Выездная победа в Европе — дорогого стоит.',
    ),
    'support': _TalkDef(
      id: 'support',
      label: 'Не опускаем головы, поддерживаем друг друга',
      description: 'Поддержит расстроенных игроков и поможет сохранить единство.',
      tone: TeamTalkTones.supportive,
      message: 'Команда сохранила рабочий настрой.',
    ),
    'analyze': _TalkDef(
      id: 'analyze',
      label: 'Разберём, где не хватило остроты',
      description: 'Спокойный разбор без лишних эмоций.',
      tone: TeamTalkTones.tactical,
      message: 'Команда спокойно разобрала игру и готова прибавить.',
    ),
    'demand': _TalkDef(
      id: 'demand',
      label: 'Нам нужно больше!',
      description: 'Требование прибавить: мотивирует не всех, по морали может ударить.',
      tone: TeamTalkTones.demanding,
      message: 'Требовательный тон подстегнул не всех — часть игроков расстроилась.',
    ),
    'derby_draw_pride': _TalkDef(
      id: 'derby_draw_pride',
      label: 'Очко в дерби — не предел',
      description: 'Признаём характер, но требуем большего в следующий раз.',
      tone: TeamTalkTones.tactical,
      message: 'Команда понимает: очко в дерби — не предел.',
    ),
    'draw_frustration': _TalkDef(
      id: 'draw_frustration',
      label: 'Два очка потеряны',
      description: 'Честно говорим о разочаровании результатом.',
      tone: TeamTalkTones.critical,
      message: 'Потеря очков разочаровала раздевалку.',
    ),
    'draw_keep_run': _TalkDef(
      id: 'draw_keep_run',
      label: 'Серия продолжается, но темп снижать нельзя',
      description: 'Сохраняем уверенность, но подчёркиваем цену ничьей.',
      tone: TeamTalkTones.focused,
      message: 'Серия продолжается, но темп снижать нельзя.',
    ),
    'draw_clean_sheet': _TalkDef(
      id: 'draw_clean_sheet',
      label: 'Сухая ничья — оборона отработала',
      description: 'Отмечаем надёжность обороны в матче без голов.',
      tone: TeamTalkTones.tactical,
      message: 'Сухая ничья: оборона получила признание.',
    ),
    'euro_draw_away': _TalkDef(
      id: 'euro_draw_away',
      label: 'Ничья на выезде — рабочий результат',
      description: 'Принимаем результат и готовимся к ответной игре.',
      tone: TeamTalkTones.calm,
      message: 'Ничья на выезде в Европе — рабочий результат.',
    ),
    'fury': _TalkDef(
      id: 'fury',
      label: 'Так играть нельзя!',
      description: 'Жёсткий разговор: может встряхнуть, но серьёзно бьёт по морали.',
      tone: TeamTalkTones.critical,
      message: 'Жёсткий разговор встряхнул команду, но сильно ударил по морали.',
    ),
    'heavy_loss_own': _TalkDef(
      id: 'heavy_loss_own',
      label: 'Беру удар на себя',
      description: 'Защищаем игроков от внешнего давления после разгрома.',
      tone: TeamTalkTones.supportive,
      message: 'Тренер защитил игроков — в раздевалке стало легче.',
    ),
    'heavy_loss_reset': _TalkDef(
      id: 'heavy_loss_reset',
      label: 'Разберём и пойдём дальше',
      description: 'Спокойный разбор без поиска виноватых.',
      tone: TeamTalkTones.tactical,
      message: 'После разгрома команда сосредоточилась на разборе ошибок.',
    ),
    'crisis_meeting': _TalkDef(
      id: 'crisis_meeting',
      label: 'Собираемся без лишних слов',
      description: 'Короткий деловой разговор о том, что нужно менять.',
      tone: TeamTalkTones.tactical,
      message: 'Команда собралась без лишних слов.',
    ),
    'derby_loss_pain': _TalkDef(
      id: 'derby_loss_pain',
      label: 'Такие поражения запоминаются надолго',
      description: 'Говорим о боли дерби и требуем ответа в следующем матче.',
      tone: TeamTalkTones.critical,
      message: 'Боль дерби останется с командой до следующего матча.',
    ),
    'shootout_loss_brave': _TalkDef(
      id: 'shootout_loss_brave',
      label: 'Вышли с гордо поднятой головой',
      description: 'Поддерживаем команду после серии пенальти.',
      tone: TeamTalkTones.supportive,
      message: 'Команда вышла из серии пенальти с гордо поднятой головой.',
    ),
    'euro_loss_lesson': _TalkDef(
      id: 'euro_loss_lesson',
      label: 'Урок на выезде — используем его',
      description: 'Разбираем европейский матч как опыт для следующих встреч.',
      tone: TeamTalkTones.tactical,
      message: 'Европейский урок принят: команда поняла, где прибавить.',
    ),
    'loss_red_card': _TalkDef(
      id: 'loss_red_card',
      label: 'Красная карточка сломала план',
      description: 'Разбираем эпизод без поиска крайнего.',
      tone: TeamTalkTones.tactical,
      message: 'Команда осознала: красная карточка сломала план.',
    ),
    'loss_late_goal': _TalkDef(
      id: 'loss_late_goal',
      label: 'Пропустили в концовке — это концентрация',
      description: 'Требуем собранности до финального свистка.',
      tone: TeamTalkTones.critical,
      message: 'Пропущенный в концовке гол заставил команду злиться на себя.',
    ),
    'loss_character': _TalkDef(
      id: 'loss_character',
      label: 'Не хватило характера',
      description: 'Жёсткая оценка борьбы и характера команды.',
      tone: TeamTalkTones.critical,
      message: 'Разговор о характере задел команду за живое.',
    ),
  };

  // ---------------------------------------------------------------------------
  // Контекст
  // ---------------------------------------------------------------------------

  static TeamTalkContext preMatchContext(GameData data, CareerState state, Fixture fixture) {
    final userClubId = state.clubId;
    final isHome = fixture.homeClubId == userClubId;
    final opponentId = isHome ? fixture.awayClubId : fixture.homeClubId;
    final userClub = data.clubById(userClubId);
    final opponentClub = data.clubById(opponentId);
    final opponentName = opponentClub?.name ?? 'соперник';
    final userClubName = userClub?.name ?? 'команда';
    final isDerby = (userClub?.rivalClubIds.contains(opponentId) ?? false) ||
        (opponentClub?.rivalClubIds.contains(userClubId) ?? false);
    final isCup = fixture.leagueId.startsWith('cup:');
    final isEuropean = isEuropeanId(fixture.leagueId);
    final isFinal = fixture.stage == 'final' || fixture.roundLabel.trim().toLowerCase() == 'финал';
    final isKnockout = isCup || (isEuropean && fixture.stage != null && fixture.stage != 'league');
    final ownRep = _reputationOf(data, state, userClubId);
    final oppRep = _reputationOf(data, state, opponentId);
    final userRecent = _recentResultsFor(data, state, userClubId);
    final oppRecent = _recentResultsFor(data, state, opponentId);
    final streaks = _streaks(userRecent);
    final last = userRecent.isEmpty ? null : userRecent.first;
    final heavyLossLast = last != null && last.outcome == 'L' && last.margin <= -3;
    final squad = _squadStats(state);
    final table = _tableInfo(data, state, fixture, userClubId, opponentId);
    final refDate = DateTime.tryParse(fixture.date) ?? state.date;
    final inTen = _countInWindow(_allClubFixtures(data, state, userClubId), refDate, 10);
    final dense = inTen >= 3;
    final press = _pressContext(state, fixture.id);

    String scenario;
    if (isDerby) {
      scenario = 'derby';
    } else if (heavyLossLast) {
      scenario = 'after_heavy_loss';
    } else if (streaks.lossStreak >= 3 || streaks.winlessStreak >= 4) {
      scenario = 'crisis_run';
    } else if (isFinal) {
      scenario = 'must_win';
    } else if (isEuropean) {
      scenario = 'euro_night';
    } else if (isCup) {
      scenario = 'cup_rotation';
    } else if (table.finalStretch && (table.zone == 'top' || table.zone == 'relegation')) {
      scenario = 'must_win';
    } else if (streaks.winStreak >= 3 || streaks.unbeatenStreak >= 5) {
      scenario = 'good_run';
    } else if (ownRep - oppRep >= 8) {
      scenario = 'favorite';
    } else if (oppRep - ownRep >= 8) {
      scenario = 'underdog';
    } else {
      scenario = 'neutral';
    }

    return TeamTalkContext(
      preMatch: true,
      fixtureId: fixture.id,
      date: fixture.date,
      opponentId: opponentId,
      opponentName: opponentName,
      userClubName: userClubName,
      scenario: scenario,
      scenarioLabel: _scenarioLabels[scenario] ?? scenario,
      reputationDiff: ownRep - oppRep,
      userForm: userRecent.take(5).map((r) => r.outcome).toList(growable: false),
      opponentForm: oppRecent.take(5).map((r) => r.outcome).toList(growable: false),
      winStreak: streaks.winStreak,
      lossStreak: streaks.lossStreak,
      unbeatenStreak: streaks.unbeatenStreak,
      winlessStreak: streaks.winlessStreak,
      lastUserGoals: last?.userGoals ?? 0,
      lastOpponentGoals: last?.opponentGoals ?? 0,
      margin: last?.margin ?? 0,
      lastWasHeavyLoss: heavyLossLast,
      avgMorale: squad.avgMorale,
      avgFitness: squad.avgFitness,
      lowMoraleCount: squad.lowMoraleCount,
      tiredCount: squad.tiredCount,
      matchesInTenDays: inTen,
      denseCalendar: dense,
      isDerby: isDerby,
      isCup: isCup,
      isEuropean: isEuropean,
      isFinal: isFinal,
      isKnockout: isKnockout,
      outcome: '',
      wonByShootout: false,
      lostByShootout: false,
      cleanSheet: false,
      bigWin: false,
      heavyLoss: false,
      comebackWin: false,
      redCard: false,
      lateGoalConceded: false,
      importanceLabel: _importanceLabel(
        isDerby: isDerby,
        isFinal: isFinal,
        isEuropean: isEuropean,
        isCup: isCup,
        scenario: scenario,
      ),
      userPosition: table.userPosition,
      opponentPosition: table.opponentPosition,
      tableSize: table.tableSize,
      tableZone: table.zone,
      hasPressContext: press.tone.isNotEmpty,
      pressTone: press.tone,
      pressPromise: press.promise,
    );
  }

  static TeamTalkContext postMatchContext(GameData data, CareerState state, MatchReport report) {
    final userClubId = state.clubId;
    final isHome = report.homeClubId == userClubId;
    final opponentId = isHome ? report.awayClubId : report.homeClubId;
    final opponentName = isHome ? report.awayClubName : report.homeClubName;
    final userClubName = isHome ? report.homeClubName : report.awayClubName;
    final fixture = _findFixture(data, state, report.fixtureId);
    final userGoals = isHome ? report.homeScore : report.awayScore;
    final opponentGoals = isHome ? report.awayScore : report.homeScore;
    final soUser = isHome ? report.shootoutHome : report.shootoutAway;
    final soOpp = isHome ? report.shootoutAway : report.shootoutHome;
    final hasShootout = soUser != null && soOpp != null;
    String outcome;
    if (userGoals > opponentGoals) {
      outcome = 'win';
    } else if (userGoals < opponentGoals) {
      outcome = 'loss';
    } else if (hasShootout && soUser != soOpp) {
      outcome = soUser > soOpp ? 'win' : 'loss';
    } else {
      outcome = 'draw';
    }
    final wonByShootout = outcome == 'win' && userGoals == opponentGoals && hasShootout;
    final lostByShootout = outcome == 'loss' && userGoals == opponentGoals && hasShootout;
    final margin = userGoals - opponentGoals;
    final heavyLoss = outcome == 'loss' && margin <= -3;
    final bigWin = outcome == 'win' && margin >= 3;
    final cleanSheet = opponentGoals == 0;

    var wasBehind = false;
    var redCard = false;
    var lateGoalConceded = false;
    final events = [...report.events]..sort((a, b) => a.minute.compareTo(b.minute));
    var userRunning = 0;
    var oppRunning = 0;
    for (final event in events) {
      if (event.type == MatchEventType.goal) {
        if (event.clubId == userClubId) {
          userRunning++;
        } else if (event.clubId == opponentId) {
          oppRunning++;
          if (event.minute >= 85) lateGoalConceded = true;
        }
        if (userRunning < oppRunning) wasBehind = true;
      } else if (event.type == MatchEventType.redCard && event.clubId == userClubId) {
        redCard = true;
      }
    }
    final comebackWin = outcome == 'win' && wasBehind;

    final userClub = data.clubById(userClubId);
    final opponentClub = data.clubById(opponentId);
    final isDerby = (userClub?.rivalClubIds.contains(opponentId) ?? false) ||
        (opponentClub?.rivalClubIds.contains(userClubId) ?? false);
    final isCup = fixture?.leagueId.startsWith('cup:') ?? false;
    final isEuropean = fixture != null && isEuropeanId(fixture.leagueId);
    final isFinal = fixture != null &&
        (fixture.stage == 'final' || fixture.roundLabel.trim().toLowerCase() == 'финал');
    var isKnockout = isCup;
    if (isEuropean) {
      isKnockout = fixture.stage != null && fixture.stage != 'league';
    }
    final ownRep = _reputationOf(data, state, userClubId);
    final oppRep = _reputationOf(data, state, opponentId);

    final synthetic = _RecentResult(
      fixtureId: report.fixtureId,
      date: fixture?.date ?? state.isoDateValue,
      opponentId: opponentId,
      outcome: outcome == 'win' ? 'W' : (outcome == 'loss' ? 'L' : 'D'),
      userGoals: userGoals,
      opponentGoals: opponentGoals,
      shootoutDecided: hasShootout,
    );
    final userRecent = _recentResultsFor(
      data,
      state,
      userClubId,
      excludeFixtureId: report.fixtureId,
      synthetic: synthetic,
    );
    final oppRecent = _recentResultsFor(
      data,
      state,
      opponentId,
      excludeFixtureId: report.fixtureId,
    );
    final streaks = _streaks(userRecent);
    final squad = _squadStats(state);
    final table = fixture != null
        ? _tableInfo(data, state, fixture, userClubId, opponentId)
        : const _TableInfo();
    final refDate = fixture != null ? (DateTime.tryParse(fixture.date) ?? state.date) : state.date;
    final inTen = _countInWindow(_allClubFixtures(data, state, userClubId), refDate, 10);
    final dense = inTen >= 3;

    String scenario;
    if (isDerby) {
      scenario = 'derby';
    } else if (heavyLoss) {
      scenario = 'after_heavy_loss';
    } else if (streaks.lossStreak >= 3 || streaks.winlessStreak >= 4) {
      scenario = 'crisis_run';
    } else if (outcome == 'win' && (streaks.winStreak >= 3 || streaks.unbeatenStreak >= 5)) {
      scenario = 'good_run';
    } else if (isFinal) {
      scenario = 'must_win';
    } else if (isEuropean) {
      scenario = 'euro_night';
    } else if (isCup) {
      scenario = 'cup_rotation';
    } else if (ownRep - oppRep >= 8) {
      scenario = 'favorite';
    } else if (oppRep - ownRep >= 8) {
      scenario = 'underdog';
    } else {
      scenario = 'neutral';
    }

    return TeamTalkContext(
      preMatch: false,
      fixtureId: report.fixtureId,
      date: fixture?.date ?? state.isoDateValue,
      opponentId: opponentId,
      opponentName: opponentName,
      userClubName: userClubName,
      scenario: scenario,
      scenarioLabel: _scenarioLabels[scenario] ?? scenario,
      reputationDiff: ownRep - oppRep,
      userForm: userRecent.take(5).map((r) => r.outcome).toList(growable: false),
      opponentForm: oppRecent.take(5).map((r) => r.outcome).toList(growable: false),
      winStreak: streaks.winStreak,
      lossStreak: streaks.lossStreak,
      unbeatenStreak: streaks.unbeatenStreak,
      winlessStreak: streaks.winlessStreak,
      lastUserGoals: userGoals,
      lastOpponentGoals: opponentGoals,
      margin: margin,
      lastWasHeavyLoss: heavyLoss,
      avgMorale: squad.avgMorale,
      avgFitness: squad.avgFitness,
      lowMoraleCount: squad.lowMoraleCount,
      tiredCount: squad.tiredCount,
      matchesInTenDays: inTen,
      denseCalendar: dense,
      isDerby: isDerby,
      isCup: isCup,
      isEuropean: isEuropean,
      isFinal: isFinal,
      isKnockout: isKnockout,
      outcome: outcome,
      wonByShootout: wonByShootout,
      lostByShootout: lostByShootout,
      cleanSheet: cleanSheet,
      bigWin: bigWin,
      heavyLoss: heavyLoss,
      comebackWin: comebackWin,
      redCard: redCard,
      lateGoalConceded: lateGoalConceded,
      importanceLabel: _importanceLabel(
        isDerby: isDerby,
        isFinal: isFinal,
        isEuropean: isEuropean,
        isCup: isCup,
        scenario: scenario,
      ),
      userPosition: table.userPosition,
      opponentPosition: table.opponentPosition,
      tableSize: table.tableSize,
      tableZone: table.zone,
    );
  }

  // ---------------------------------------------------------------------------
  // Предложение диалога
  // ---------------------------------------------------------------------------

  static TeamTalk preMatch(GameData data, CareerState state, Fixture fixture) {
    final ctx = preMatchContext(data, state, fixture);
    final isHome = fixture.homeClubId == state.clubId;
    final opponentId = isHome ? fixture.awayClubId : fixture.homeClubId;
    final opponentName = data.clubById(opponentId)?.name ?? 'соперник';
    final competition = fixture.leagueId.startsWith('cup:') || isEuropeanId(fixture.leagueId)
        ? fixture.roundLabel
        : 'Тур ${fixture.round}';
    final ids = _preScenarioOptions[ctx.scenario] ?? _preScenarioOptions['neutral']!;
    final options = <TeamTalkOption>[];
    for (final id in ids) {
      final def = _preBank[id];
      if (def == null) continue;
      var description = def.description;
      if (ctx.pressTone == PressTones.confident && def.id == 'confident') {
        description = '$description Пресса уже услышала вашу уверенность — теперь её нужно подтвердить на поле.';
      }
      if (ctx.hostilePress && def.id == 'demanding') {
        description = '$description После резкой прессы этот тон рискует усилить давление.';
      }
      if (ctx.hostilePress && def.id == 'calm') {
        description = '$description Спокойный тон после шумной прессы поможет снять напряжение.';
      }
      options.add(TeamTalkOption(
        id: def.id,
        label: def.label,
        description: description,
        tone: def.tone,
      ));
    }
    options.add(noTalkOption);
    final lines = List<String>.of(_contextLines(ctx));
    final eventLine = _recentClubEventLine(state, fixture.date);
    if (eventLine != null) {
      if (lines.length >= 4) lines.removeLast();
      lines.insert(1, eventLine);
    }
    return TeamTalk(
      title: 'Установка на матч',
      subtitle: '$opponentName · $competition',
      preMatch: true,
      scenario: ctx.scenario,
      contextLines: lines,
      options: options,
    );
  }

  static String? _recentClubEventLine(CareerState state, String referenceDate) {
    final ref = DateTime.tryParse(referenceDate);
    if (ref == null) return null;
    final today = DateTime(ref.year, ref.month, ref.day);
    for (final record in state.clubEvents.history) {
      if (record.delivery != 'inboxChoice') continue;
      if (record.choiceId.isEmpty ||
          record.choiceId == 'expired' ||
          record.choiceId == 'ignore') {
        continue;
      }
      final parsed = DateTime.tryParse(record.date);
      if (parsed == null) continue;
      final day = DateTime(parsed.year, parsed.month, parsed.day);
      if (today.difference(day).inDays.abs() > 14) continue;
      if (record.templateId == 'dressing_room_meeting') {
        switch (record.choiceId) {
          case 'support':
            return 'Раздевалка: спокойная уверенность после разговора';
          case 'demand':
            return 'Раздевалка: напряжение после жёсткого разговора';
          case 'self':
            return 'Игроки сами взяли ответственность на себя';
        }
      }
      if (record.templateId == 'derby_week') {
        switch (record.choiceId) {
          case 'support_fans':
            return 'Болельщики заряжены на дерби';
          case 'closed_prep':
            return 'Команда готовится к дерби в закрытом режиме';
          case 'heat_up':
            return 'Пресса подогревает интерес к дерби';
        }
      }
    }
    return null;
  }

  static TeamTalk postMatch(GameData data, CareerState state, MatchReport report) {
    final ctx = postMatchContext(data, state, report);
    final isHome = report.homeClubId == state.clubId;
    final userGoals = isHome ? report.homeScore : report.awayScore;
    final opponentGoals = isHome ? report.awayScore : report.homeScore;
    final opponentName = isHome ? report.awayClubName : report.homeClubName;
    final userClubName = isHome ? report.homeClubName : report.awayClubName;
    String resultLabel;
    if (ctx.outcome == 'win') {
      resultLabel = ctx.wonByShootout ? 'победа по пенальти' : 'победа';
    } else if (ctx.outcome == 'draw') {
      resultLabel = 'ничья';
    } else {
      resultLabel = ctx.lostByShootout ? 'поражение по пенальти' : 'поражение';
    }
    final ids = _postOptionIds(ctx);
    final options = <TeamTalkOption>[
      for (final id in ids)
        if (_postBank[id] != null)
          TeamTalkOption(
            id: _postBank[id]!.id,
            label: _postBank[id]!.label,
            description: _postBank[id]!.description,
            tone: _postBank[id]!.tone,
          ),
      noTalkOption,
    ];
    return TeamTalk(
      title: 'Разговор после матча',
      subtitle: '$userClubName $userGoals:$opponentGoals $opponentName · $resultLabel',
      preMatch: false,
      scenario: ctx.scenario,
      contextLines: _contextLines(ctx),
      options: options,
    );
  }

  static List<String> _postOptionIds(TeamTalkContext ctx) {
    final ids = <String>[];
    if (ctx.outcome == 'win') {
      ids.addAll(const ['praise', 'focused', 'critical_win']);
      if (ctx.wonByShootout) ids.add('shootout_win_cool');
      if (ctx.isDerby) ids.add('derby_win_fans');
      if (ctx.bigWin) ids.add('big_win_humble');
      if (ctx.comebackWin) ids.add('win_comeback');
      if (ctx.winStreak >= 3) ids.addAll(const ['win_streak_keep', 'win_streak_humble']);
      if (ctx.cleanSheet) ids.add('win_clean_sheet');
      if (ctx.isEuropean) {
        ids.add('euro_win_away');
      } else if (ctx.isCup) {
        ids.add('cup_win_rotated');
      }
    } else if (ctx.outcome == 'draw') {
      ids.addAll(const ['support', 'analyze', 'demand']);
      if (ctx.isDerby) ids.add('derby_draw_pride');
      if (ctx.cleanSheet) ids.add('draw_clean_sheet');
      if (ctx.isEuropean) ids.add('euro_draw_away');
      if (ctx.winlessStreak >= 3) {
        ids.add('draw_frustration');
      } else if (ctx.unbeatenStreak >= 4) {
        ids.add('draw_keep_run');
      }
    } else {
      ids.addAll(const ['support', 'analyze', 'fury']);
      if (ctx.lostByShootout) ids.add('shootout_loss_brave');
      if (ctx.isDerby) ids.add('derby_loss_pain');
      if (ctx.heavyLoss) ids.addAll(const ['heavy_loss_own', 'heavy_loss_reset']);
      if (ctx.redCard) ids.add('loss_red_card');
      if (ctx.lateGoalConceded) ids.add('loss_late_goal');
      if (ctx.isEuropean) ids.add('euro_loss_lesson');
      if (ctx.lossStreak >= 3 || ctx.winlessStreak >= 4) ids.add('crisis_meeting');
      if (ctx.lossStreak >= 2 && ctx.margin >= -1) ids.add('loss_character');
    }
    final unique = <String>[];
    for (final id in ids) {
      if (unique.length >= 5) break;
      if (!unique.contains(id)) unique.add(id);
    }
    return unique;
  }

  // ---------------------------------------------------------------------------
  // Применение: до матча
  // ---------------------------------------------------------------------------

  /// Заявка на матч (старт + запас): только доступные игроки основы.
  static List<PlayerState> matchdaySquad(GameData data, CareerState state, Fixture fixture) =>
      _matchdaySquadEntries(data, state, fixture).values.toList(growable: false);

  static Map<String, PlayerState> _matchdaySquadEntries(
    GameData data,
    CareerState state,
    Fixture fixture,
  ) {
    final result = <String, PlayerState>{};
    try {
      final resolved = ResolvedTacticalPlan.resolve(
        data: data,
        state: state,
        clubId: state.clubId,
        plan: state.tacticalPlan,
        useUserSelection: true,
        applyCondition: false,
      );
      for (final slot in resolved.slots) {
        _addEligible(state, data, result, slot.player.id);
      }
      for (final player in resolved.bench) {
        _addEligible(state, data, result, player.id);
      }
    } catch (_) {
      // Если состав ещё не разрешается, работаем с доступной основой.
    }
    if (result.isEmpty) {
      for (final entry in state.players.entries) {
        _addEligible(state, data, result, entry.key);
      }
    }
    return result;
  }

  static void _addEligible(
    CareerState state,
    GameData data,
    Map<String, PlayerState> target,
    String playerId,
  ) {
    final ps = state.players[playerId];
    if (ps == null || ps.clubId != state.clubId) return;
    if (ps.isYouth || !ps.isAvailable) return;
    if (data.playerById(playerId) == null) return;
    target[playerId] = ps;
  }

  /// Участники матча пользователя (стартовый состав, замены и оценённые игроки).
  static List<PlayerState> matchParticipants(
    GameData data,
    CareerState state,
    MatchReport report,
  ) =>
      _matchParticipantsEntries(data, state, report).values.toList(growable: false);

  static String _talkKey(String prefix, String id, String date) =>
      id.isEmpty ? '$prefix:$date' : '$prefix:$id:$date';

  static bool _alreadyHeld(CareerState state, String key) => state.talkHistory.contains(key);

  static void _rememberTalk(CareerState state, String key) {
    state.talkHistory.remove(key);
    state.talkHistory.add(key);
    if (state.talkHistory.length > CareerState.maxTalkHistory) {
      state.talkHistory.removeRange(
        0,
        state.talkHistory.length - CareerState.maxTalkHistory,
      );
    }
  }

  static String applyPreMatch(GameData data, CareerState state, Fixture fixture, String optionId) =>
      applyPreMatchDetailed(data, state, fixture, optionId).message;

  static TeamTalkOutcome applyPreMatchDetailed(
    GameData data,
    CareerState state,
    Fixture fixture,
    String optionId,
  ) {
    final key = _talkKey('pre', fixture.id, fixture.date);
    if (_alreadyHeld(state, key)) {
      return const TeamTalkOutcome(
        applied: false,
        optionId: '',
        tone: TeamTalkTones.none,
        scenario: '',
        message: 'Установка на этот матч уже проводилась.',
      );
    }
    _rememberTalk(state, key);
    final ctx = preMatchContext(data, state, fixture);
    if (optionId == 'none') {
      final record = TeamTalkRecord(
        date: fixture.date,
        fixtureId: fixture.id,
        preMatch: true,
        scenario: ctx.scenario,
        optionId: 'none',
        tone: TeamTalkTones.none,
        result: '',
      );
      state.recordTeamTalk(record);
      return TeamTalkOutcome(
        applied: true,
        optionId: 'none',
        tone: TeamTalkTones.none,
        scenario: ctx.scenario,
        message: 'Вы решили не разговаривать с командой — настрой остался прежним.',
        effects: const ['Мораль и форма не изменились'],
      );
    }
    final def = _preBank[optionId];
    if (def == null) {
      return TeamTalkOutcome(
        applied: true,
        optionId: optionId,
        tone: TeamTalkTones.calm,
        scenario: ctx.scenario,
        message: 'Установка принята.',
      );
    }
    final tone = def.tone;
    final toneRun = _sameToneRun(state, tone);
    final squad = _matchdaySquadEntries(data, state, fixture);
    final adjusted = <String, _Delta>{};
    for (final entry in squad.entries) {
      final player = data.playerById(entry.key);
      if (player == null) continue;
      final base = _preBaseDelta(def.id, entry.value, player, ctx);
      final multiplied = _applyMultipliers(base, tone, ctx, toneRun);
      adjusted[entry.key] = _adjustForTraits(player, tone, multiplied);
    }
    _applyLeaderAura(data, adjusted);
    final applied = _applyDeltas(state, adjusted);
    final actualMorale = applied.morale;
    final actualForm = applied.form;
    final affectedIds = adjusted.keys.toList(growable: false);
    final leaderId = _leaderId(data, affectedIds);
    final effects = _buildEffects(data, affectedIds, actualMorale, actualForm, leaderId);
    final reactions = _buildReactions(
      data: data,
      state: state,
      ctx: ctx,
      optionId: def.id,
      tone: tone,
      playerIds: affectedIds,
      moraleDeltas: actualMorale,
      formDeltas: actualForm,
      preferredId: leaderId,
    );
    final summary = _preMessage(def, ctx);
    final avgMorale = _averageOf(actualMorale, affectedIds);
    final avgForm = _averageOf(actualForm, affectedIds);
    final affectedCount = affectedIds
        .where((id) => (actualMorale[id] ?? 0).abs() > 0.0001 || (actualForm[id] ?? 0).abs() > 0.0001)
        .length;
    state.recordTeamTalk(TeamTalkRecord(
      date: fixture.date,
      fixtureId: fixture.id,
      preMatch: true,
      scenario: ctx.scenario,
      optionId: def.id,
      tone: tone,
      result: '',
      moraleDelta: avgMorale,
      formDelta: avgForm,
      affected: affectedCount,
    ));
    return TeamTalkOutcome(
      applied: true,
      optionId: def.id,
      tone: tone,
      scenario: ctx.scenario,
      message: summary,
      reactions: reactions,
      effects: effects,
      moraleDelta: avgMorale,
      formDelta: avgForm,
      affectedCount: affectedCount,
      attenuated: toneRun >= 2,
    );
  }

  // ---------------------------------------------------------------------------
  // Применение: после матча
  // ---------------------------------------------------------------------------

  static String applyPostMatch(GameData data, CareerState state, MatchReport report, String optionId) =>
      applyPostMatchDetailed(data, state, report, optionId).message;

  static TeamTalkOutcome applyPostMatchDetailed(
    GameData data,
    CareerState state,
    MatchReport report,
    String optionId,
  ) {
    final key = _talkKey('post', report.fixtureId, state.isoDateValue);
    if (_alreadyHeld(state, key)) {
      return const TeamTalkOutcome(
        applied: false,
        optionId: '',
        tone: TeamTalkTones.none,
        scenario: '',
        message: 'Разговор после этого матча уже состоялся.',
      );
    }
    _rememberTalk(state, key);
    final ctx = postMatchContext(data, state, report);
    if (optionId == 'none') {
      state.recordTeamTalk(TeamTalkRecord(
        date: ctx.date,
        fixtureId: report.fixtureId,
        preMatch: false,
        scenario: ctx.scenario,
        optionId: 'none',
        tone: TeamTalkTones.none,
        result: ctx.outcome,
      ));
      return TeamTalkOutcome(
        applied: true,
        optionId: 'none',
        tone: TeamTalkTones.none,
        scenario: ctx.scenario,
        message: 'Вы решили не разговаривать с командой — настрой остался прежним.',
        effects: const ['Мораль и форма не изменились'],
      );
    }
    final def = _postBank[optionId];
    if (def == null) {
      return TeamTalkOutcome(
        applied: true,
        optionId: optionId,
        tone: TeamTalkTones.tactical,
        scenario: ctx.scenario,
        message: 'Разговор завершён.',
      );
    }
    final tone = def.tone;
    final toneRun = _sameToneRun(state, tone);
    final squad = _matchParticipantsEntries(data, state, report);
    final bestId = _bestPlayerId(data, report, squad);
    final adjusted = <String, _Delta>{};
    for (final entry in squad.entries) {
      final player = data.playerById(entry.key);
      if (player == null) continue;
      final base = _postBaseDelta(def.id, entry.value, entry.key, bestId, ctx);
      final multiplied = _applyMultipliers(base, tone, ctx, toneRun);
      adjusted[entry.key] = _adjustForTraits(player, tone, multiplied);
    }
    _applyLeaderAura(data, adjusted);
    final applied = _applyDeltas(state, adjusted);
    final actualMorale = applied.morale;
    final actualForm = applied.form;
    final affectedIds = adjusted.keys.toList(growable: false);
    final leaderId = _leaderId(data, affectedIds);
    final effects = _buildEffects(data, affectedIds, actualMorale, actualForm, leaderId);
    final reactions = _buildReactions(
      data: data,
      state: state,
      ctx: ctx,
      optionId: def.id,
      tone: tone,
      playerIds: affectedIds,
      moraleDeltas: actualMorale,
      formDeltas: actualForm,
      preferredId: bestId ?? leaderId,
    );
    final summary = _postMessage(def, ctx);
    final avgMorale = _averageOf(actualMorale, affectedIds);
    final avgForm = _averageOf(actualForm, affectedIds);
    final affectedCount = affectedIds
        .where((id) => (actualMorale[id] ?? 0).abs() > 0.0001 || (actualForm[id] ?? 0).abs() > 0.0001)
        .length;
    state.recordTeamTalk(TeamTalkRecord(
      date: ctx.date,
      fixtureId: report.fixtureId,
      preMatch: false,
      scenario: ctx.scenario,
      optionId: def.id,
      tone: tone,
      result: ctx.outcome,
      moraleDelta: avgMorale,
      formDelta: avgForm,
      affected: affectedCount,
    ));
    return TeamTalkOutcome(
      applied: true,
      optionId: def.id,
      tone: tone,
      scenario: ctx.scenario,
      message: summary,
      reactions: reactions,
      effects: effects,
      moraleDelta: avgMorale,
      formDelta: avgForm,
      affectedCount: affectedCount,
      attenuated: toneRun >= 2,
    );
  }

  static Map<String, PlayerState> _matchParticipantsEntries(
    GameData data,
    CareerState state,
    MatchReport report,
  ) {
    final clubId = state.clubId;
    final ids = <String>{};
    final userLineup = report.homeClubId == clubId
        ? report.homeLineup
        : (report.awayClubId == clubId ? report.awayLineup : const <String>[]);
    for (final id in userLineup) {
      ids.add(id);
    }
    for (final id in report.ratings.keys) {
      final ps = state.players[id];
      if (ps != null && ps.clubId == clubId) ids.add(id);
    }
    final motm = report.motmPlayerId;
    if (motm != null) {
      final ps = state.players[motm];
      if (ps != null && ps.clubId == clubId) ids.add(motm);
    }
    final result = <String, PlayerState>{};
    for (final id in ids) {
      final ps = state.players[id];
      if (ps == null || ps.clubId != clubId || ps.isYouth) continue;
      if (data.playerById(id) == null) continue;
      result[id] = ps;
    }
    if (result.isEmpty) {
      final fixture = _findFixture(data, state, report.fixtureId);
      if (fixture != null) {
        return _matchdaySquadEntries(data, state, fixture);
      }
      for (final entry in state.players.entries) {
        _addEligible(state, data, result, entry.key);
      }
    }
    return result;
  }

  static String? _bestPlayerId(
    GameData data,
    MatchReport report,
    Map<String, PlayerState> squad,
  ) {
    String? bestId;
    final motm = report.motmPlayerId;
    if (motm != null && squad.containsKey(motm)) return motm;
    var bestRating = -1.0;
    for (final entry in report.ratings.entries) {
      if (!squad.containsKey(entry.key)) continue;
      if (entry.value > bestRating) {
        bestRating = entry.value;
        bestId = entry.key;
      }
    }
    if (bestId != null) return bestId;
    var bestOverall = -1;
    for (final id in squad.keys) {
      final player = data.playerById(id);
      if (player == null) continue;
      if (player.overall > bestOverall) {
        bestOverall = player.overall;
        bestId = id;
      }
    }
    return bestId;
  }

  // ---------------------------------------------------------------------------
  // Эффекты и модификаторы
  // ---------------------------------------------------------------------------

  static _Delta _preBaseDelta(
    String id,
    PlayerState ps,
    Player player,
    TeamTalkContext ctx,
  ) {
    final highMorale = ps.morale >= 65;
    final lowMorale = ps.morale < 60;
    switch (id) {
      case 'calm':
        return const _Delta(2.0, 0.05);
      case 'confident':
        if (ctx.reputationDiff <= -8 || ctx.scenario == 'underdog') {
          return const _Delta(-3.0, -0.04);
        }
        return const _Delta(3.5, 0.07);
      case 'demanding':
        if (ctx.lastWasHeavyLoss || ctx.scenario == 'after_heavy_loss') {
          return highMorale ? const _Delta(-1.5, -0.02) : const _Delta(-3.5, -0.04);
        }
        return highMorale ? const _Delta(3.5, 0.09) : const _Delta(-3.0, -0.05);
      case 'relaxed':
        return lowMorale ? const _Delta(4.5, 0.06) : const _Delta(1.5, 0.02);
      case 'derby_fans':
        return lowMorale ? const _Delta(4.5, 0.08) : const _Delta(3.5, 0.08);
      case 'derby_battle':
        return highMorale ? const _Delta(4.0, 0.10) : const _Delta(-2.5, -0.04);
      case 'derby_cool':
        return lowMorale ? const _Delta(3.5, 0.06) : const _Delta(2.0, 0.07);
      case 'favorite_press':
        return const _Delta(3.5, 0.08);
      case 'favorite_patience':
        return const _Delta(2.5, 0.07);
      case 'favorite_rotation':
        return ps.fitness < 80 ? const _Delta(3.5, 0.06) : const _Delta(2.0, 0.05);
      case 'underdog_fight':
        return lowMorale ? const _Delta(4.5, 0.08) : const _Delta(3.5, 0.08);
      case 'underdog_compact':
        return const _Delta(2.5, 0.07);
      case 'underdog_nothing_to_lose':
        return lowMorale ? const _Delta(5.0, 0.06) : const _Delta(3.5, 0.05);
      case 'crisis_truth':
        return const _Delta(2.5, 0.07);
      case 'crisis_unite':
        return lowMorale ? const _Delta(4.5, 0.05) : const _Delta(2.0, 0.05);
      case 'crisis_ultimatum':
        return highMorale ? const _Delta(2.5, 0.08) : const _Delta(-4.0, -0.05);
      case 'good_run_keep':
        return const _Delta(3.5, 0.08);
      case 'good_run_humble':
        return const _Delta(2.0, 0.07);
      case 'good_run_rotate':
        return const _Delta(2.5, 0.05);
      case 'cup_rotate':
        return ps.fitness < 80 ? const _Delta(3.5, 0.06) : const _Delta(2.0, 0.05);
      case 'cup_serious':
        return const _Delta(3.5, 0.09);
      case 'cup_youngsters':
        return player.age <= 21 ? const _Delta(4.5, 0.07) : const _Delta(2.0, 0.06);
      case 'euro_history':
        return const _Delta(4.0, 0.09);
      case 'euro_discipline':
        return const _Delta(2.5, 0.07);
      case 'euro_believe':
        return const _Delta(3.5, 0.08);
      case 'heavy_own_it':
        return lowMorale ? const _Delta(4.5, 0.05) : const _Delta(2.5, 0.05);
      case 'heavy_reset':
        return const _Delta(3.0, 0.08);
      case 'heavy_anger':
        return highMorale ? const _Delta(-1.5, -0.02) : const _Delta(-3.5, -0.04);
      case 'must_final':
        return const _Delta(3.5, 0.09);
      case 'must_focus':
        return const _Delta(2.5, 0.07);
      case 'must_believe':
        return const _Delta(3.5, 0.08);
    }
    return const _Delta(0, 0);
  }

  static _Delta _postBaseDelta(
    String id,
    PlayerState ps,
    String playerId,
    String? bestId,
    TeamTalkContext ctx,
  ) {
    final highMorale = ps.morale >= 65;
    final lowMorale = ps.morale < 60;
    switch (id) {
      case 'praise':
        if (ctx.outcome != 'win') return const _Delta(0, 0);
        return playerId == bestId ? const _Delta(5.0, 0.10) : const _Delta(3.0, 0.07);
      case 'focused':
        return const _Delta(2.5, 0.08);
      case 'critical_win':
        return const _Delta(-2.0, 0.06);
      case 'win_streak_keep':
        return const _Delta(3.0, 0.08);
      case 'win_streak_humble':
        return const _Delta(2.0, 0.07);
      case 'big_win_humble':
        return const _Delta(2.5, 0.06);
      case 'derby_win_fans':
        return const _Delta(4.5, 0.08);
      case 'shootout_win_cool':
        return const _Delta(4.0, 0.06);
      case 'win_clean_sheet':
        return const _Delta(3.0, 0.07);
      case 'win_comeback':
        return const _Delta(4.5, 0.08);
      case 'cup_win_rotated':
        return const _Delta(3.0, 0.07);
      case 'euro_win_away':
        return const _Delta(4.0, 0.08);
      case 'support':
        if (ctx.outcome == 'loss') {
          return lowMorale ? const _Delta(4.5, 0.05) : const _Delta(2.5, 0.05);
        }
        return const _Delta(2.5, 0.05);
      case 'analyze':
        return const _Delta(2.5, 0.08);
      case 'demand':
        return highMorale ? const _Delta(2.5, 0.08) : const _Delta(-2.5, 0.04);
      case 'derby_draw_pride':
        return const _Delta(3.0, 0.07);
      case 'draw_frustration':
        return const _Delta(-1.5, 0.07);
      case 'draw_keep_run':
        return const _Delta(2.5, 0.07);
      case 'draw_clean_sheet':
        return const _Delta(2.5, 0.06);
      case 'euro_draw_away':
        return const _Delta(2.5, 0.06);
      case 'fury':
        if (ctx.heavyLoss) return const _Delta(-4.5, 0.03);
        return const _Delta(-4.0, 0.06);
      case 'heavy_loss_own':
        return lowMorale ? const _Delta(5.0, 0.05) : const _Delta(3.0, 0.05);
      case 'heavy_loss_reset':
        return const _Delta(2.5, 0.08);
      case 'crisis_meeting':
        return const _Delta(2.0, 0.08);
      case 'derby_loss_pain':
        return const _Delta(-1.5, 0.07);
      case 'shootout_loss_brave':
        return const _Delta(3.5, 0.05);
      case 'euro_loss_lesson':
        return const _Delta(2.0, 0.08);
      case 'loss_red_card':
        return const _Delta(1.5, 0.08);
      case 'loss_late_goal':
        return const _Delta(-1.5, 0.08);
      case 'loss_character':
        return const _Delta(-2.0, 0.07);
    }
    return const _Delta(0, 0);
  }

  static _Delta _applyMultipliers(
    _Delta base,
    String tone,
    TeamTalkContext ctx,
    int toneRun,
  ) {
    var m = base.morale;
    var f = base.form;
    if (tone == TeamTalkTones.none) return base;
    // Затухание: третий и последующие разы одного тона подряд слабее.
    final fatigue = toneRun >= 3 ? 0.4 : (toneRun >= 2 ? 0.6 : 1.0);
    if (fatigue != 1.0) {
      m *= fatigue;
      f *= fatigue;
    }
    // Связка с предматчевой прессой.
    if (tone == TeamTalkTones.confident && ctx.pressTone == PressTones.confident && m > 0) {
      m *= 1.15;
      f *= 1.10;
    }
    if (ctx.hostilePress) {
      if ((tone == TeamTalkTones.demanding || tone == TeamTalkTones.defiant) && m < 0) {
        m *= 1.15;
      }
      if (tone == TeamTalkTones.calm && m > 0) {
        m *= 1.10;
      }
    }
    return _Delta(m, f);
  }

  static _Delta _adjustForTraits(Player player, String tone, _Delta delta) {
    var m = delta.morale;
    var f = delta.form;
    final traits = PlayerTraits.of(player);
    if (traits.contains(PlayerTrait.leader)) {
      m *= 1.25;
      f *= 1.25;
    }
    if (traits.contains(PlayerTrait.ambitious) &&
        (tone == TeamTalkTones.demanding || tone == TeamTalkTones.defiant)) {
      if (m > 0) {
        m *= 1.2;
      } else if (m < 0) {
        m *= 1.15;
      }
    }
    if (traits.contains(PlayerTrait.loyal) && m < 0) {
      m *= 0.75;
    }
    if (traits.contains(PlayerTrait.workhorse) &&
        (tone == TeamTalkTones.demanding || tone == TeamTalkTones.defiant)) {
      if (f > 0) {
        f += 0.02;
      } else if (f < 0) {
        f *= 0.5;
      }
      if (m < 0) m *= 0.9;
    }
    return _Delta(m, f);
  }

  static void _applyLeaderAura(GameData data, Map<String, _Delta> adjusted) {
    final leaderId = _leaderId(data, adjusted.keys.toList(growable: false));
    if (leaderId == null) return;
    final leaderDelta = adjusted[leaderId];
    if (leaderDelta == null) return;
    for (final id in adjusted.keys.toList(growable: false)) {
      if (id == leaderId) continue;
      final d = adjusted[id]!;
      if (leaderDelta.morale > 0.1) {
        adjusted[id] = _Delta(d.morale + 0.5, d.form);
      } else if (leaderDelta.morale < -0.1 && d.morale < 0) {
        adjusted[id] = _Delta(d.morale * 0.85, d.form);
      }
    }
  }

  static String? _leaderId(GameData data, List<String> playerIds) {
    String? bestId;
    var bestOverall = -1;
    for (final id in playerIds) {
      final player = data.playerById(id);
      if (player == null) continue;
      if (!PlayerTraits.has(player, PlayerTrait.leader)) continue;
      if (player.overall > bestOverall) {
        bestOverall = player.overall;
        bestId = id;
      }
    }
    return bestId;
  }

  static _AppliedDeltas _applyDeltas(CareerState state, Map<String, _Delta> adjusted) {
    final morale = <String, double>{};
    final form = <String, double>{};
    for (final entry in adjusted.entries) {
      final ps = state.players[entry.key];
      if (ps == null) continue;
      final beforeMorale = ps.morale;
      final beforeForm = ps.form;
      if (entry.value.morale != 0) ps.addMorale(entry.value.morale);
      if (entry.value.form != 0) ps.addForm(entry.value.form);
      morale[entry.key] = ps.morale - beforeMorale;
      form[entry.key] = ps.form - beforeForm;
    }
    return _AppliedDeltas(morale, form);
  }

  static double _averageOf(Map<String, double> values, List<String> ids) {
    if (ids.isEmpty) return 0;
    var sum = 0.0;
    var count = 0;
    for (final id in ids) {
      if (!values.containsKey(id)) continue;
      sum += values[id]!;
      count++;
    }
    return count == 0 ? 0 : sum / count;
  }

  static int _sameToneRun(CareerState state, String tone) {
    var run = 0;
    for (final record in state.talkMemory) {
      if (record.tone == TeamTalkTones.none || record.optionId == 'none') break;
      if (record.tone == tone) {
        run++;
      } else {
        break;
      }
    }
    return run;
  }

  // ---------------------------------------------------------------------------
  // Тексты реакции, сводка эффектов, реплики игроков
  // ---------------------------------------------------------------------------

  static String _preMessage(_TalkDef def, TeamTalkContext ctx) {
    if (def.id == 'confident' && (ctx.reputationDiff <= -8 || ctx.scenario == 'underdog')) {
      return 'Соперник заметно сильнее — часть игроков занервничала.';
    }
    if (def.id == 'demanding' && (ctx.lastWasHeavyLoss || ctx.scenario == 'after_heavy_loss')) {
      return 'Жёсткие слова после разгрома не нашли отклика — часть игроков только сильнее напряглась.';
    }
    return def.message;
  }

  static String _postMessage(_TalkDef def, TeamTalkContext ctx) {
    if (def.id == 'praise' && ctx.outcome != 'win') {
      return 'После такого матча похвала звучит неубедительно — мораль не изменилась.';
    }
    if (def.id == 'fury' && ctx.heavyLoss) {
      return 'Жёсткий разговор после разгрома добил мораль, но заставил команду говорить о характере.';
    }
    return def.message;
  }

  static List<String> _buildEffects(
    GameData data,
    List<String> playerIds,
    Map<String, double> moraleDeltas,
    Map<String, double> formDeltas,
    String? leaderId,
  ) {
    final lines = <String>[];
    if (playerIds.isEmpty) {
      return const ['В заявке нет доступных игроков'];
    }
    var sumM = 0.0;
    for (final id in playerIds) {
      sumM += moraleDeltas[id] ?? 0;
    }
    final avgM = sumM / playerIds.length;
    if (avgM.abs() >= 0.05) {
      lines.add('Мораль команды: ${_signed(avgM, digits: 1)}');
    } else {
      lines.add('Мораль команды: без изменений');
    }
    var upForm = 0;
    var downForm = 0;
    var sumF = 0.0;
    for (final id in playerIds) {
      final f = formDeltas[id] ?? 0;
      sumF += f;
      if (f > 0.001) upForm++;
      if (f < -0.001) downForm++;
    }
    if (upForm > 0 || downForm > 0) {
      final parts = <String>[];
      if (upForm > 0) parts.add('$upForm ${_plural(upForm, 'игрок', 'игрока', 'игроков')} ↑');
      if (downForm > 0) parts.add('$downForm ${_plural(downForm, 'игрок', 'игрока', 'игроков')} ↓');
      lines.add('Форма: ${parts.join(', ')} (${_signed(sumF / playerIds.length, digits: 2)})');
    } else {
      lines.add('Форма: без изменений');
    }
    // Игроки с самой заметной реакцией.
    String? topPositiveId;
    var topPositive = 0.0;
    String? topNegativeId;
    var topNegative = 0.0;
    for (final id in playerIds) {
      final m = moraleDeltas[id] ?? 0;
      if (m > topPositive) {
        topPositive = m;
        topPositiveId = id;
      }
      if (m < topNegative) {
        topNegative = m;
        topNegativeId = id;
      }
    }
    if (topPositiveId != null && topPositive >= 0.8) {
      final name = data.playerById(topPositiveId)?.shortName ?? 'Игрок';
      final tag = topPositiveId == leaderId ? ' (лидер)' : '';
      lines.add('$name$tag: мораль ${_signed(topPositive, digits: 1)}');
    }
    if (topNegativeId != null && topNegative <= -0.8) {
      final name = data.playerById(topNegativeId)?.shortName ?? 'Игрок';
      lines.add('$name недоволен: мораль ${_signed(topNegative, digits: 1)}');
    }
    return lines;
  }

  static List<TeamTalkReaction> _buildReactions({
    required GameData data,
    required CareerState state,
    required TeamTalkContext ctx,
    required String optionId,
    required String tone,
    required List<String> playerIds,
    required Map<String, double> moraleDeltas,
    required Map<String, double> formDeltas,
    String? preferredId,
  }) {
    if (playerIds.isEmpty) return const [];
    final ids = [...playerIds];
    // Сортируем по id для полной детерминированности при равных приоритетах.
    ids.sort();
    final ranked = <String>[];
    void addRanked(String? id) {
      if (id == null || !playerIds.contains(id) || ranked.contains(id)) return;
      ranked.add(id);
    }

    addRanked(preferredId);
    String? mostNegative;
    var minM = 0.0;
    String? mostPositive;
    var maxM = 0.0;
    for (final id in ids) {
      final m = moraleDeltas[id] ?? 0;
      if (m < minM) {
        minM = m;
        mostNegative = id;
      }
      if (m > maxM) {
        maxM = m;
        mostPositive = id;
      }
    }
    if (minM <= -0.8) addRanked(mostNegative);
    if (maxM >= 0.8) addRanked(mostPositive);
    // Молодой игрок.
    String? youngest;
    var youngestAge = 999;
    for (final id in ids) {
      final player = data.playerById(id);
      if (player == null) continue;
      if (player.age <= 21 && player.age < youngestAge) {
        youngestAge = player.age;
        youngest = id;
      }
    }
    addRanked(youngest);
    // Уставший игрок.
    String? tired;
    var lowestFitness = 999.0;
    for (final id in ids) {
      final ps = state.players[id];
      if (ps == null) continue;
      if (ps.fitness < 72 && ps.fitness < lowestFitness) {
        lowestFitness = ps.fitness;
        tired = id;
      }
    }
    addRanked(tired);
    for (final id in ids) {
      if (ranked.length >= 4) break;
      addRanked(id);
    }
    if (ranked.isEmpty) return const [];
    final take = ranked.length >= 2 ? min(ranked.length, 4) : ranked.length;
    final result = <TeamTalkReaction>[];
    for (final id in ranked.take(take)) {
      final player = data.playerById(id);
      if (player == null) continue;
      final m = moraleDeltas[id] ?? 0;
      final f = formDeltas[id] ?? 0;
      final sentiment = (m + f * 20) >= 0.8
          ? 'positive'
          : ((m + f * 20) <= -0.8 ? 'negative' : 'neutral');
      final text = _reactionText(
        state: state,
        ctx: ctx,
        optionId: optionId,
        tone: tone,
        player: player,
        playerId: id,
        sentiment: sentiment,
      );
      result.add(TeamTalkReaction(
        playerId: id,
        playerName: player.shortName,
        text: text,
        sentiment: sentiment,
      ));
    }
    return result;
  }

  static String _reactionText({
    required CareerState state,
    required TeamTalkContext ctx,
    required String optionId,
    required String tone,
    required Player player,
    required String playerId,
    required String sentiment,
  }) {
    final traits = PlayerTraits.of(player);
    List<String> pool;
    if (traits.contains(PlayerTrait.leader) && sentiment == 'positive') {
      pool = const [
        '«В раздевалке все поняли: идём за тренером»',
        '«Слова услышаны. Сделаем всё, чтобы команда вышла злой и собранной»',
        '«Я прослежу, чтобы никто не расслабился»',
      ];
    } else if (traits.contains(PlayerTrait.ambitious) &&
        sentiment == 'positive' &&
        (tone == TeamTalkTones.demanding || tone == TeamTalkTones.defiant)) {
      pool = const [
        '«Люблю, когда требуют по максимуму»',
        '«Такой вызов мне по душе — докажем на поле»',
        '«Требования понятны, я готов»',
      ];
    } else if (traits.contains(PlayerTrait.loyal) && sentiment == 'negative') {
      pool = const [
        '«Критика по делу — мы должны отвечать игрой»',
        '«Неприятно слышать, но переживём и станем сильнее»',
        '«Я остаюсь с командой и сделаю свою работу»',
      ];
    } else if (traits.contains(PlayerTrait.workhorse) &&
        (tone == TeamTalkTones.demanding || tone == TeamTalkTones.defiant)) {
      pool = const [
        '«Нагрузка не пугает — будем работать»',
        '«Сделаем объём, а качество придёт»',
        '«После такого разговора ноги сами понесут»',
      ];
    } else if (sentiment == 'positive') {
      if (tone == TeamTalkTones.demanding || tone == TeamTalkTones.defiant) {
        pool = const [
          '«Такой настрой мне по душе: выйдем и докажем»',
          '«Требования понятны — сделаем максимум»',
          '«После этих слов хочется выложиться на поле»',
        ];
      } else if (tone == TeamTalkTones.supportive || tone == TeamTalkTones.calm) {
        pool = const [
          '«Спасибо за поддержку — отдадим всё на поле»',
          '«Стало легче на душе, играем в свой футбол»',
          '«Спокойствие — то, что нам сейчас нужно»',
        ];
      } else if (tone == TeamTalkTones.proud) {
        pool = const [
          '«Мы заслужили эти эмоции, но расслабляться рано»',
          '«Приятно слышать такую оценку — её нужно подтверждать»',
          '«Празднуем, но уже думаем о следующем матче»',
        ];
      } else if (tone == TeamTalkTones.tactical || tone == TeamTalkTones.focused) {
        pool = const [
          '«План понятен, будем выполнять его до конца»',
          '«Концентрация — главное, и мы это понимаем»',
          '«Разбор по делу, теперь осталось сделать это на поле»',
        ];
      } else {
        pool = const [
          '«Настрой хороший — теперь нужно подтвердить его игрой»',
          '«Мы поняли задачу и готовы выходить на поле»',
        ];
      }
    } else if (sentiment == 'negative') {
      pool = const [
        '«Не уверен, что это поможет: в раздевалке повисло напряжение»',
        '«После такого разговора хочется ответить на поле»',
        '«Давление чувствуется, но отступать некуда»',
        '«Сказано жёстко — посмотрим, что покажет игра»',
      ];
    } else {
      pool = const [
        '«Слова сказаны — теперь всё решается на поле»',
        '«Главное — сделать работу на поле»',
        '«Настроение рабочее, выходим играть»',
      ];
    }
    if (pool.isEmpty) pool = const ['«Готовы выходить на поле»'];
    final hash = stableHash(
      'team_talk_reaction|${state.careerSeed}|${ctx.fixtureId}|${ctx.date}|$optionId|$playerId|$sentiment',
    );
    return pool[hash % pool.length];
  }

  // ---------------------------------------------------------------------------
  // Подготовка к матчу
  // ---------------------------------------------------------------------------

  static TeamTalkRecord? lastPreMatchRecord(CareerState state, String fixtureId) {
    for (final record in state.talkMemory) {
      if (record.preMatch && record.fixtureId == fixtureId) return record;
    }
    return null;
  }

  /// Короткая подпись выбранной предматчевой установки для выводов помощника.
  static String preMatchTalkSummary(CareerState state, String fixtureId) {
    final record = lastPreMatchRecord(state, fixtureId);
    if (record == null) return '';
    if (record.optionId == 'none' || record.tone == TeamTalkTones.none) {
      return 'Установка перед матчем: без разговора';
    }
    final label = _preBank[record.optionId]?.label ?? record.optionId;
    return 'Установка перед матчем: $label';
  }

  /// Короткая строка о настрое и прессе для экрана подготовки к матчу.
  static String motivationLine(GameData data, CareerState state, Fixture fixture) {
    final record = lastPreMatchRecord(state, fixture.id);
    final ctx = preMatchContext(data, state, fixture);
    final pressParts = <String>[];
    if (ctx.hasPressContext) {
      pressParts.add('Пресса: ${ctx.pressToneLabel}');
      final promise = ctx.pressPromiseLabel;
      if (promise != null && promise.isNotEmpty) {
        pressParts.add('обещание: $promise');
      }
    }
    final pressText = pressParts.isEmpty ? '' : '${pressParts.join(' · ')}.';
    String talkText;
    if (record == null) {
      talkText = 'Установка ещё не проводилась.';
    } else if (record.optionId == 'none' || record.tone == TeamTalkTones.none) {
      talkText = 'Без установки: команда выходит на матч без специального разговора.';
    } else if (record.moraleDelta >= 1.5) {
      talkText = 'Настрой: команда заряжена (мораль +${record.moraleDelta.toStringAsFixed(1)}).';
    } else if (record.moraleDelta <= -1.0) {
      talkText = 'Настрой: часть игроков напряжена (мораль ${record.moraleDelta.toStringAsFixed(1)}).';
    } else {
      talkText = 'Настрой: рабочая атмосфера.';
    }
    return pressText.isEmpty ? talkText : '$pressText $talkText';
  }

  // ---------------------------------------------------------------------------
  // Вспомогательные расчёты контекста
  // ---------------------------------------------------------------------------

  static List<String> _contextLines(TeamTalkContext ctx) {
    final lines = <String>[];
    final specialImportance = ctx.scenario == 'derby' ||
        ctx.scenario == 'must_win' ||
        ctx.scenario == 'euro_night' ||
        ctx.scenario == 'cup_rotation' ||
        ctx.scenario == 'after_heavy_loss';
    lines.add(specialImportance ? ctx.importanceLabel : ctx.scenarioLabel);
    lines.add('Мораль ${ctx.avgMorale.round()} · Свежесть ${ctx.avgFitness.round()}');
    final streak = _streakLabel(ctx);
    if (streak != null) lines.add(streak);
    if (ctx.hasPressContext) {
      final promise = ctx.pressPromiseLabel;
      lines.add(promise == null || promise.isEmpty
          ? 'Пресса: ${ctx.pressToneLabel}'
          : 'Пресса: ${ctx.pressToneLabel} · $promise');
    }
    if (lines.length < 4) {
      if (ctx.denseCalendar) {
        lines.add('Плотный календарь: ${ctx.matchesInTenDays} матча за 10 дней');
      } else if (ctx.lowMoraleCount > 0) {
        lines.add('${ctx.lowMoraleCount} ${_plural(ctx.lowMoraleCount, 'игрок', 'игрока', 'игроков')} с низкой моралью');
      } else if (ctx.tiredCount > 0) {
        lines.add('${ctx.tiredCount} ${_plural(ctx.tiredCount, 'уставший игрок', 'уставших игрока', 'уставших игроков')}');
      }
    }
    return lines.take(4).toList(growable: false);
  }

  static String? _streakLabel(TeamTalkContext ctx) {
    if (ctx.winStreak >= 2) {
      return '${ctx.winStreak} ${_plural(ctx.winStreak, 'победа', 'победы', 'побед')} подряд';
    }
    if (ctx.lossStreak >= 2) {
      return '${ctx.lossStreak} ${_plural(ctx.lossStreak, 'поражение', 'поражения', 'поражений')} подряд';
    }
    if (ctx.winlessStreak >= 3) {
      return '${ctx.winlessStreak} ${_plural(ctx.winlessStreak, 'матч', 'матча', 'матчей')} без побед';
    }
    if (ctx.unbeatenStreak >= 3) {
      return '${ctx.unbeatenStreak} ${_plural(ctx.unbeatenStreak, 'матч', 'матча', 'матчей')} без поражений';
    }
    return null;
  }

  static String _importanceLabel({
    required bool isDerby,
    required bool isFinal,
    required bool isEuropean,
    required bool isCup,
    required String scenario,
  }) {
    if (isDerby) return 'Дерби — особый матч';
    if (isFinal) return 'Финал — решающий матч';
    if (isEuropean) return 'Еврокубковый вечер';
    if (isCup) return 'Кубковый матч';
    if (scenario == 'must_win') return 'Решающий матч';
    if (scenario == 'after_heavy_loss') return 'Матч после крупного поражения';
    return 'Обычный календарный матч';
  }

  static int _reputationOf(GameData data, CareerState state, String clubId) =>
      state.clubReputation[clubId] ?? data.clubById(clubId)?.reputation ?? 60;

  static _SquadStats _squadStats(CareerState state) {
    final eligible = <PlayerState>[];
    final fallback = <PlayerState>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != state.clubId) continue;
      fallback.add(ps);
      if (!ps.isYouth && ps.isAvailable) eligible.add(ps);
    }
    final pool = eligible.isNotEmpty ? eligible : fallback;
    if (pool.isEmpty) {
      return const _SquadStats(avgMorale: 0, avgFitness: 0, lowMoraleCount: 0, tiredCount: 0);
    }
    var moraleSum = 0.0;
    var fitnessSum = 0.0;
    var low = 0;
    var tired = 0;
    for (final ps in pool) {
      moraleSum += ps.morale;
      fitnessSum += ps.fitness;
      if (ps.morale < 50) low++;
      if (ps.fitness < 70) tired++;
    }
    return _SquadStats(
      avgMorale: moraleSum / pool.length,
      avgFitness: fitnessSum / pool.length,
      lowMoraleCount: low,
      tiredCount: tired,
    );
  }

  static List<Fixture> _allClubFixtures(GameData data, CareerState state, String clubId) {
    final byId = <String, Fixture>{};
    for (final fixture in data.fixturesOfClub(clubId)) {
      byId[fixture.id] = fixture;
    }
    for (final fixture in state.fixtures) {
      if (fixture.homeClubId == clubId || fixture.awayClubId == clubId) {
        byId[fixture.id] = fixture;
      }
    }
    return byId.values.toList(growable: false);
  }

  static List<_RecentResult> _recentResultsFor(
    GameData data,
    CareerState state,
    String clubId, {
    String? excludeFixtureId,
    _RecentResult? synthetic,
  }) {
    final results = <_RecentResult>[];
    for (final fixture in _allClubFixtures(data, state, clubId)) {
      if (fixture.id == excludeFixtureId) continue;
      final result = state.results[fixture.id];
      if (result == null) continue;
      final isHome = fixture.homeClubId == clubId;
      final userGoals = isHome ? result.homeScore : result.awayScore;
      final oppGoals = isHome ? result.awayScore : result.homeScore;
      final soUser = isHome ? result.shootoutHome : result.shootoutAway;
      final soOpp = isHome ? result.shootoutAway : result.shootoutHome;
      final hasShootout = soUser != null && soOpp != null;
      String outcome;
      if (userGoals > oppGoals) {
        outcome = 'W';
      } else if (userGoals < oppGoals) {
        outcome = 'L';
      } else if (hasShootout && soUser != soOpp) {
        outcome = soUser > soOpp ? 'W' : 'L';
      } else {
        outcome = 'D';
      }
      results.add(_RecentResult(
        fixtureId: fixture.id,
        date: fixture.date,
        opponentId: isHome ? fixture.awayClubId : fixture.homeClubId,
        outcome: outcome,
        userGoals: userGoals,
        opponentGoals: oppGoals,
        shootoutDecided: hasShootout,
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

  static _StreakInfo _streaks(List<_RecentResult> recent) {
    var winStreak = 0;
    for (final item in recent) {
      if (item.outcome == 'W') {
        winStreak++;
      } else {
        break;
      }
    }
    var lossStreak = 0;
    for (final item in recent) {
      if (item.outcome == 'L') {
        lossStreak++;
      } else {
        break;
      }
    }
    var unbeatenStreak = 0;
    for (final item in recent) {
      if (item.outcome != 'L') {
        unbeatenStreak++;
      } else {
        break;
      }
    }
    var winlessStreak = 0;
    for (final item in recent) {
      if (item.outcome != 'W') {
        winlessStreak++;
      } else {
        break;
      }
    }
    return _StreakInfo(
      winStreak: winStreak,
      lossStreak: lossStreak,
      unbeatenStreak: unbeatenStreak,
      winlessStreak: winlessStreak,
    );
  }

  static _TableInfo _tableInfo(
    GameData data,
    CareerState state,
    Fixture fixture,
    String userClubId,
    String opponentId,
  ) {
    if (!fixture.leagueId.startsWith('league:')) return const _TableInfo();
    try {
      final rows = LeagueTable.compute(data, state, fixture.leagueId);
      if (rows.isEmpty) return const _TableInfo();
      var userIndex = -1;
      var oppIndex = -1;
      for (var i = 0; i < rows.length; i++) {
        if (rows[i].clubId == userClubId) userIndex = i;
        if (rows[i].clubId == opponentId) oppIndex = i;
      }
      if (userIndex < 0) return const _TableInfo();
      final size = rows.length;
      final pos = userIndex + 1;
      String zone;
      if (pos <= 4) {
        zone = 'top';
      } else if (pos >= size - 2) {
        zone = 'relegation';
      } else {
        zone = 'mid';
      }
      var maxRound = 0;
      final leagueFixtures = <Fixture>[
        ...data.fixturesOfLeague(fixture.leagueId),
        ...state.fixtures.where((f) => f.leagueId == fixture.leagueId),
      ];
      for (final f in leagueFixtures) {
        if (f.round > maxRound) maxRound = f.round;
      }
      final finalStretch = maxRound > 0 && fixture.round >= maxRound - 2;
      return _TableInfo(
        userPosition: pos,
        opponentPosition: oppIndex >= 0 ? oppIndex + 1 : null,
        tableSize: size,
        zone: zone,
        finalStretch: finalStretch,
      );
    } catch (_) {
      return const _TableInfo();
    }
  }

  static int _countInWindow(List<Fixture> fixtures, DateTime refDate, int days) {
    final ref = DateTime(refDate.year, refDate.month, refDate.day);
    final start = ref.subtract(Duration(days: days - 1));
    var count = 0;
    final seen = <String>{};
    for (final fixture in fixtures) {
      if (!seen.add(fixture.id)) continue;
      final parsed = DateTime.tryParse(fixture.date);
      if (parsed == null) continue;
      final day = DateTime(parsed.year, parsed.month, parsed.day);
      if (day.isBefore(start)) continue;
      if (day.isAfter(ref)) continue;
      count++;
    }
    return count;
  }

  static _PressCtx _pressContext(CareerState state, String fixtureId) {
    PressConferenceRecord? match;
    for (final record in state.pressHistory) {
      if (!record.preMatch) continue;
      if (record.fixtureId == fixtureId && record.responses.isNotEmpty) {
        match = record;
        break;
      }
    }
    if (match == null) return const _PressCtx();
    final responses = match.responses;
    final last = responses.last;
    String? promise;
    for (final response in responses.reversed) {
      if (response.promise != null && response.promise!.isNotEmpty) {
        promise = response.promise;
        break;
      }
    }
    return _PressCtx(tone: last.tone, promise: promise);
  }

  static Fixture? _findFixture(GameData data, CareerState state, String fixtureId) {
    for (final fixture in data.fixturesOfClub(state.clubId)) {
      if (fixture.id == fixtureId) return fixture;
    }
    for (final fixture in state.fixtures) {
      if (fixture.id == fixtureId) return fixture;
    }
    return null;
  }

  static String _signed(double value, {int digits = 1}) {
    final rounded = double.parse(value.toStringAsFixed(digits));
    if (rounded == 0) return '0';
    final text = rounded.abs().toStringAsFixed(digits);
    final trimmed = digits > 0 && text.endsWith('.0')
        ? text.substring(0, text.length - 2)
        : text;
    return rounded > 0 ? '+$trimmed' : '−$trimmed';
  }

  static String _plural(int n, String one, String few, String many) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 == 1 && mod100 != 11) return one;
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return few;
    return many;
  }
}

class _AppliedDeltas {
  const _AppliedDeltas(this.morale, this.form);
  final Map<String, double> morale;
  final Map<String, double> form;
}
