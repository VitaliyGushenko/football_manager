import '../engine/club_strategy_engine.dart';
import '../engine/cup_engine.dart';
import '../engine/european_cup_engine.dart';
import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import '../models/hash.dart';

/// Типы матчевых комментариев, для которых банк хранит 4–6 вариантов.
enum MatchCommentaryType {
  goal,
  shot,
  save,
  woodwork,
  block,
  miss,
  yellowCard,
  redCard,
  injury,
  substitution,
  penalty,
  penaltyGoal,
  penaltyMiss,
  offside,
  corner,
  freeKick,
  foul,
  kickoff,
  halftime,
  fulltime,
  shootout,
  intro,
}

/// Контекст для подбора формулировки комментария.
class MatchCommentaryContext {
  const MatchCommentaryContext({
    this.minute = 1,
    this.homeScore = 0,
    this.awayScore = 0,
    this.isHomeTeam = true,
    this.isDerby = false,
    this.isCup = false,
    this.isEuro = false,
    this.isSecondHalf = false,
    this.isExtraTime = false,
    this.playerName = '',
    this.clubName = '',
    this.opponentName = '',
    this.opponentManager = '',
    this.tournament = '',
    this.homeClubName = '',
    this.awayClubName = '',
    this.assistName = '',
    this.keeperName = '',
    this.blockerName = '',
    this.playerInName = '',
    this.playerGoals = 0,
    this.playerSeasonGoals = 0,
    this.weeks = 0,
    this.frame = 'post',
    this.extra = '',
    this.seed = '',
  });

  final int minute;
  final int homeScore;
  final int awayScore;
  final bool isHomeTeam;
  final bool isDerby;
  final bool isCup;
  final bool isEuro;
  final bool isSecondHalf;
  final bool isExtraTime;
  final String playerName;
  final String clubName;
  final String opponentName;
  final String opponentManager;
  final String tournament;
  final String homeClubName;
  final String awayClubName;
  final String assistName;
  final String keeperName;
  final String blockerName;
  final String playerInName;
  final int playerGoals;
  final int playerSeasonGoals;
  final int weeks;
  final String frame;
  final String extra;
  final String seed;

  String get score => '$homeScore:$awayScore';

  int get scoringTeamScore => isHomeTeam ? homeScore : awayScore;
  int get otherTeamScore => isHomeTeam ? awayScore : homeScore;
  int get goalDiff => scoringTeamScore - otherTeamScore;

  MatchCommentaryContext copyWith({
    int? minute,
    int? homeScore,
    int? awayScore,
    bool? isHomeTeam,
    String? playerName,
    String? clubName,
    String? opponentName,
    String? opponentManager,
    String? tournament,
    String? assistName,
    String? keeperName,
    String? blockerName,
    String? playerInName,
    int? playerGoals,
    int? playerSeasonGoals,
    int? weeks,
    String? frame,
    String? extra,
    String? seed,
  }) =>
      MatchCommentaryContext(
        minute: minute ?? this.minute,
        homeScore: homeScore ?? this.homeScore,
        awayScore: awayScore ?? this.awayScore,
        isHomeTeam: isHomeTeam ?? this.isHomeTeam,
        isDerby: isDerby,
        isCup: isCup,
        isEuro: isEuro,
        isSecondHalf: isSecondHalf,
        isExtraTime: isExtraTime,
        playerName: playerName ?? this.playerName,
        clubName: clubName ?? this.clubName,
        opponentName: opponentName ?? this.opponentName,
        opponentManager: opponentManager ?? this.opponentManager,
        tournament: tournament ?? this.tournament,
        homeClubName: homeClubName,
        awayClubName: awayClubName,
        assistName: assistName ?? this.assistName,
        keeperName: keeperName ?? this.keeperName,
        blockerName: blockerName ?? this.blockerName,
        playerInName: playerInName ?? this.playerInName,
        playerGoals: playerGoals ?? this.playerGoals,
        playerSeasonGoals: playerSeasonGoals ?? this.playerSeasonGoals,
        weeks: weeks ?? this.weeks,
        frame: frame ?? this.frame,
        extra: extra ?? this.extra,
        seed: seed ?? this.seed,
      );
}

/// Общий банк комментариев для continuous и detailed движков.
///
/// Банк не использует игровой RNG: выбор варианта детерминирован через
/// [stableHash], поэтому добавление банка не меняет события, счёт и тайминги.
class MatchCommentaryBank {
  const MatchCommentaryBank._();

  static const Map<MatchCommentaryType, List<String>> _templates = {
    MatchCommentaryType.goal: [
      'ГОЛ! {player} ({club}) — мяч в сетке! Счёт {score}.',
      "{minute}' {player} ({club}) наносит точный удар — {score}!",
      'Мяч в воротах! {player} ({club}) не промахивается — {score}.',
      'Гол! {player} ({club}) завершает атаку — {score}.',
      'Точный удар {player} ({club}) — счёт {score}!',
      'Судья показывает на центр: {player} ({club}) забивает — {score}.',
    ],
    MatchCommentaryType.shot: [
      '{player} ({club}) бьёт по воротам — удар {xg} xG.',
      '{player} ({club}) решается на удар — {xg} xG.',
      'Опасный удар! {player} ({club}) проверяет вратаря — {xg} xG.',
      '{player} ({club}) прицеливается и бьёт — {xg} xG.',
      'Момент у {club}: {player} наносит удар ({xg} xG).',
    ],
    MatchCommentaryType.save: [
      '{keeper} ({club}) спасает после удара {player}!',
      '{player} бьёт — {keeper} отражает удар!',
      'Вратарь {keeper} выручает {club} после выстрела {player}!',
      '{keeper} в броске достаёт мяч после удара {player}!',
      'Надёжно играет {keeper}: удар {player} парирован.',
    ],
    MatchCommentaryType.woodwork: [
      '{player} ({club}) бьёт — мяч попадает в {frame}!',
      'Каркас ворот спасает {club}: удар {player} пришёлся в {frame}!',
      '{player} ({club}) почти забил, но мяч угодил в {frame}!',
      'Удар {player} ({club}) — мяч отскакивает от {frame}!',
      'Столько не везёт: {player} ({club}) попадает в {frame}.',
    ],
    MatchCommentaryType.block: [
      '{player} ({club}) бьёт — {blocker} успевает накрыть удар!',
      'Блок! {blocker} преграждает путь мячу после удара {player}.',
      '{player} ({club}) готов был бить, но {blocker} встаёт на пути мяча.',
      'Защитник {blocker} блокирует удар {player} ({club})!',
      'Мяч вязнет в защите: {blocker} накрывает выстрел {player}.',
    ],
    MatchCommentaryType.miss: [
      '{player} ({club}) бьёт — мяч проходит мимо ворот.',
      'Удар {player} ({club}) получается неточным.',
      '{player} ({club}) целится в дальний угол, но мяч летит мимо.',
      'Выше ворот: удар {player} ({club}) не попадает в створ.',
      'Не получилось у {player} ({club}) — мяч проходит рядом со створом.',
    ],
    MatchCommentaryType.yellowCard: [
      'Жёлтая карточка: {player} ({club}).',
      'Судья предупреждает {player} ({club}) — жёлтая!',
      '{player} ({club}) получает жёлтую карточку за нарушение.',
      'Горчичник для {player} ({club}): арбитр показывает жёлтую.',
      'Жёлтая! {player} ({club}) наказан за грубый подкат.',
    ],
    MatchCommentaryType.redCard: [
      'Красная карточка! {player} ({club}) покидает поле.',
      'Удаление: {player} ({club}) отправляется в раздевалку.',
      'Судья показывает красную! {club} остаётся в меньшинстве.',
      '{player} ({club}) удалён с поля.',
      'Прямая красная карточка: {player} ({club}) досрочно завершает матч.',
    ],
    MatchCommentaryType.injury: [
      'Травма: {player} ({club}) не может продолжать игру.',
      '{player} ({club}) получает повреждение и покидает поле.',
      'Тревожный момент: {player} ({club}) нуждается в помощи врачей.',
      'Матч для {player} ({club}), похоже, окончен — повреждение.',
      '{club} теряет {player}: игрок травмирован.',
    ],
    MatchCommentaryType.substitution: [
      'Замена: {player} → {playerIn} ({club}).',
      '{club} меняет состав: вместо {player} выходит {playerIn}.',
      'С поля уходит {player}, на поле появляется {playerIn} ({club}).',
      'Тренерский штаб {club} делает замену: {player} → {playerIn}.',
      'Свежие силы у {club}: {playerIn} заменяет {player}.',
    ],
    MatchCommentaryType.penalty: [
      'ПЕНАЛЬТИ! {club} получает право на 11-метровый удар.',
      'Судья указывает на точку — пенальти в пользу {club}!',
      '11-метровый! {player} готовится пробить за {club}.',
      'Пенальти! {club} получает шанс открыть счёт с точки.',
      'Арбитр назначает пенальти: {player} ({club}) подходит к мячу.',
    ],
    MatchCommentaryType.penaltyGoal: [
      'ГОЛ с пенальти! {player} ({club}) точен — {score}.',
      '{player} ({club}) реализует 11-метровый — {score}.',
      'С точки — в цель: {player} ({club}) забивает пенальти, {score}.',
      'Хладнокровно! {player} ({club}) реализует пенальти — {score}.',
      'Пенальти забит: {player} ({club}) не оставляет {keeper} шансов — {score}.',
    ],
    MatchCommentaryType.penaltyMiss: [
      '{player} бьёт с пенальти — {keeper} спасает!',
      'Пенальти не реализован: {keeper} отражает удар {player}.',
      '{keeper} угадывает направление и парирует 11-метровый {player}!',
      'Промах с точки: {player} ({club}) не забивает пенальти.',
      'Голкипер {keeper} становится героем — удар {player} с пенальти отражён.',
    ],
    MatchCommentaryType.offside: [
      'Оффсайд: {player} ({club}) оказывается вне игры.',
      'Флажок поднят — {player} ({club}) в положении вне игры.',
      'Оффсайд у {club}: {player} опередил защитников.',
      'Судья фиксирует оффсайд — {player} ({club}) вне игры.',
      'Атака {club} прервана: {player} в оффсайде.',
    ],
    MatchCommentaryType.corner: [
      'Угловой: {club} разыгрывает мяч с угла поля.',
      'Мяч уходит на угловой в пользу {club}.',
      '{club} подаёт с угла поля.',
      'Угловой: {club} получит ещё один шанс.',
      'Арбитр показывает на угловой — {club} готовит подачу.',
    ],
    MatchCommentaryType.freeKick: [
      'Штрафной удар: {club} разыгрывает мяч.',
      'Назначен штрафной в пользу {club}.',
      '{player} ({club}) готовится выполнить штрафной.',
      'Штрафной удар у {club} — мяч устанавливают на точке.',
    ],
    MatchCommentaryType.foul: [
      'Фол: {player} ({club}) останавливает соперника.',
      'Судья фиксирует нарушение со стороны {player} ({club}).',
      '{player} ({club}) сбивает соперника — штрафной.',
      'Нарушение правил: {player} ({club}) играет не по мячу.',
      'Фол в исполнении {player} ({club}).',
    ],
    MatchCommentaryType.kickoff: [
      'Первый свисток! Матч начался.',
      'Второй тайм начался!',
      'Мяч в игре — продолжаем матч.',
      'Стартовый свисток — встреча началась.',
      'Судья даёт свисток, игра возобновляется.',
    ],
    MatchCommentaryType.halftime: [
      'Перерыв: {home} — {away}, {score}.',
      'Первый тайм завершён: {score} в пользу {home} и {away}.',
      'После 45 минут счёт {score} в матче {home} — {away}.',
      'На перерыв команды уходят при счёте {score}.',
      '45 минут позади: {home} — {away}, {score}.',
    ],
    MatchCommentaryType.fulltime: [
      'Финальный свисток! {home} — {away}, {score}.',
      'Матч завершён: {home} и {away} разошлись со счётом {score}.',
      'Итоговый счёт встречи {home} — {away} — {score}.',
      'Время вышло: {score} в матче {home} — {away}.',
      'Финальный свисток — {home} — {away}, {score}.',
    ],
    MatchCommentaryType.shootout: [
      'Серия пенальти: {home} — {away}, {extra}.',
      'Судьба матча решится с точки: серия пенальти, {extra}.',
      'Пенальти! Серия одиннадцатиметровых завершилась со счётом {extra}.',
      'После серии пенальти: {extra}.',
    ],
    MatchCommentaryType.intro: [
      '{tournament}: {home} — {away}. {importance} {managerLine} {series}',
      'Матч {tournament}: {home} принимает {away}. {importance} {managerLine} {series}',
      '{home} — {away}, {tournament}. {importance} {managerLine} {series}',
      'Сегодня играют {home} и {away} в рамках турнира «{tournament}». {importance} {managerLine} {series}',
      'Внимание на {tournament}: {home} — {away}. {managerLine} {importance} {series}',
    ],
  };

  static List<String> variantsFor(MatchCommentaryType type) =>
      List.unmodifiable(_templates[type] ?? const []);

  static String text(
    MatchCommentaryType type,
    MatchCommentaryContext ctx, {
    String? variantSeed,
  }) {
    final list = _templates[type];
    if (list == null || list.isEmpty) return '';
    var baseSeed = variantSeed ?? ctx.seed;
    if (baseSeed.isEmpty) {
      baseSeed =
          '${ctx.minute}|${ctx.playerName}|${ctx.homeScore}:${ctx.awayScore}|${ctx.extra}';
    }
    final index = stableHash('commentary|${type.name}|$baseSeed|${ctx.playerName}|${ctx.minute}')
            .abs() %
        list.length;
    final filled = _fill(list[index], ctx);
    return _decorate(filled, type, ctx).replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String goal(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.goal, ctx, variantSeed: variantSeed);

  static String save(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.save, ctx, variantSeed: variantSeed);

  static String woodwork(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.woodwork, ctx, variantSeed: variantSeed);

  static String block(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.block, ctx, variantSeed: variantSeed);

  static String miss(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.miss, ctx, variantSeed: variantSeed);

  static String yellowCard(MatchCommentaryContext ctx, {String? variantSeed}) {
    if (ctx.extra == 'second' || ctx.extra == 'second_yellow') {
      return 'Вторая жёлтая карточка: ${_n(ctx.playerName, 'игрок')} (${_n(ctx.clubName, 'команда')})!';
    }
    return text(MatchCommentaryType.yellowCard, ctx, variantSeed: variantSeed);
  }

  static String redCard(MatchCommentaryContext ctx, {String? variantSeed}) {
    if (ctx.extra == 'second') {
      return 'Красная карточка: ${_n(ctx.playerName, 'игрок')} (${_n(ctx.clubName, 'команда')}) покидает поле за две жёлтые.';
    }
    return text(MatchCommentaryType.redCard, ctx, variantSeed: variantSeed);
  }

  static String injury(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.injury, ctx, variantSeed: variantSeed);

  static String substitution(MatchCommentaryContext ctx, {String? variantSeed}) {
    final forced = ctx.extra == 'forced';
    final list = _templates[MatchCommentaryType.substitution]!;
    final seed = variantSeed ?? ctx.seed;
    final index = stableHash('commentary|sub|${forced ? 'forced' : 'normal'}|$seed|${ctx.playerName}')
            .abs() %
        list.length;
    final prefix = forced ? 'Вынужденная замена: ' : '';
    final filled = _fill(list[index], ctx);
    if (forced) return _decorate('$prefix$filled', MatchCommentaryType.substitution, ctx);
    return _decorate(filled, MatchCommentaryType.substitution, ctx);
  }

  static String penalty(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.penalty, ctx, variantSeed: variantSeed);

  static String penaltyGoal(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.penaltyGoal, ctx, variantSeed: variantSeed);

  static String penaltyMiss(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.penaltyMiss, ctx, variantSeed: variantSeed);

  static String offside(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.offside, ctx, variantSeed: variantSeed);

  static String corner(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.corner, ctx, variantSeed: variantSeed);

  static String freeKick(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.freeKick, ctx, variantSeed: variantSeed);

  static String foul(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.foul, ctx, variantSeed: variantSeed);

  static String kickoff(MatchCommentaryContext ctx, {String? variantSeed}) {
    final phase = ctx.extra.isEmpty ? 'first' : ctx.extra;
    if (phase == 'extra_time') {
      return 'Дополнительное время началось! Игра продолжается.';
    }
    if (phase == 'after_goal') {
      final list = const [
        'Мяч в центре поля — игра продолжается.',
        'После забитого мяча команды возвращаются к центру.',
        'Судья даёт свисток — розыгрыш с центра.',
        'Встреча продолжается после взятия ворот.',
      ];
      final index =
          stableHash('commentary|kickoff|after_goal|${ctx.seed}|${ctx.minute}').abs() % list.length;
      return list[index];
    }
    if (phase == 'second') {
      final list = const [
        'Второй тайм начался!',
        'Мяч в игре — игра продолжается.',
        'Судья даёт свисток, встреча возобновляется.',
        'Команды возвращаются на поле — продолжаем.',
      ];
      final index =
          stableHash('commentary|kickoff|second|${ctx.seed}|${ctx.minute}').abs() % list.length;
      return list[index];
    }
    final list = _templates[MatchCommentaryType.kickoff]!;
    final index = stableHash('commentary|kickoff|${ctx.seed}|${ctx.minute}').abs() % list.length;
    return _fill(list[index], ctx);
  }

  static String halftime(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.halftime, ctx, variantSeed: variantSeed);

  static String fulltime(MatchCommentaryContext ctx, {String? variantSeed}) {
    final base = text(MatchCommentaryType.fulltime, ctx, variantSeed: variantSeed);
    return ctx.extra.isEmpty ? base : '$base ${ctx.extra}';
  }

  static String shootout(MatchCommentaryContext ctx, {String? variantSeed}) =>
      text(MatchCommentaryType.shootout, ctx, variantSeed: variantSeed);

  /// Контекст начала матча: турнир, важность, тренер соперника и серия.
  static MatchCommentaryContext contextForMatch({
    required GameData data,
    required CareerState state,
    required Fixture fixture,
    int minute = 1,
    int homeScore = 0,
    int awayScore = 0,
    bool isHomeTeam = true,
    bool isSecondHalf = false,
    bool isExtraTime = false,
    String playerName = '',
    String clubName = '',
    String assistName = '',
    String keeperName = '',
    String blockerName = '',
    String playerInName = '',
    int playerGoals = 0,
    int playerSeasonGoals = 0,
    int weeks = 0,
    String frame = 'post',
    String extra = '',
    String seed = '',
    bool includeOpponentManager = false,
  }) {
    final home = data.clubById(fixture.homeClubId);
    final away = data.clubById(fixture.awayClubId);
    final isDerby = home != null &&
        away != null &&
        (home.rivalClubIds.contains(away.id) || away.rivalClubIds.contains(home.id));
    final cup = CupEngine.competitionForFixture(fixture);
    final euro = EuropeanCupEngine.competitionForFixture(fixture);
    final isCup = cup != null || fixture.leagueId.startsWith('cup:');
    final isEuro = euro != null || fixture.leagueId.startsWith('euro:');
    final league = data.leagueById(fixture.leagueId);
    final tournament = league?.name ??
        cup?.name ??
        euro?.name ??
        (fixture.roundLabel.isNotEmpty ? fixture.roundLabel : 'футбольный матч');
    final opponentClub = state.clubId == fixture.homeClubId
        ? away
        : (state.clubId == fixture.awayClubId ? home : (away ?? home));
    final opponentName = opponentClub?.name ?? '';
    final opponentManager = includeOpponentManager && opponentClub != null
        ? ClubStrategyEngine.managerLine(data, state, opponentClub.id)
        : '';
    return MatchCommentaryContext(
      minute: minute,
      homeScore: homeScore,
      awayScore: awayScore,
      isHomeTeam: isHomeTeam,
      isDerby: isDerby,
      isCup: isCup,
      isEuro: isEuro,
      isSecondHalf: isSecondHalf,
      isExtraTime: isExtraTime,
      playerName: playerName,
      clubName: clubName,
      opponentName: opponentName,
      opponentManager: opponentManager,
      tournament: tournament,
      homeClubName: home?.name ?? fixture.homeClubId,
      awayClubName: away?.name ?? fixture.awayClubId,
      assistName: assistName,
      keeperName: keeperName,
      blockerName: blockerName,
      playerInName: playerInName,
      playerGoals: playerGoals,
      playerSeasonGoals: playerSeasonGoals,
      weeks: weeks,
      frame: frame,
      extra: extra,
      seed: seed,
    );
  }

  /// Короткая контекстная строка для ленты в начале матча.
  static String intro({
    required GameData data,
    required CareerState state,
    required Fixture fixture,
  }) {
    final ctx = contextForMatch(
      data: data,
      state: state,
      fixture: fixture,
      seed: 'intro|${fixture.id}|${state.season}',
      includeOpponentManager: true,
    );
    final home = data.clubById(fixture.homeClubId);
    final away = data.clubById(fixture.awayClubId);
    final importance = _importanceLine(fixture, ctx, home?.reputation ?? 60, away?.reputation ?? 60);
    final series = _seriesLine(data, state);
    final list = _templates[MatchCommentaryType.intro]!;
    final index = stableHash('commentary|intro|${ctx.seed}|${fixture.date}').abs() % list.length;
    final filled = list[index]
        .replaceAll('{tournament}', ctx.tournament)
        .replaceAll('{home}', home?.name ?? fixture.homeClubId)
        .replaceAll('{away}', away?.name ?? fixture.awayClubId)
        .replaceAll('{importance}', importance)
        .replaceAll('{managerLine}', ctx.opponentManager)
        .replaceAll('{series}', series);
    return filled.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _importanceLine(
    Fixture fixture,
    MatchCommentaryContext ctx,
    int homeRep,
    int awayRep,
  ) {
    if (ctx.isDerby) return 'Принципиальное дерби — обе команды играют на максимуме.';
    if (ctx.isEuro) return 'Еврокубковый вечер обещает напряжённую борьбу.';
    if (ctx.isCup) return 'Кубковый матч: ошибка может стоить выхода дальше.';
    if (fixture.round <= 3) return 'Старт сезона — команды только набирают форму.';
    if (homeRep >= 80 && awayRep >= 80) return 'Центральный матч тура.';
    if (fixture.round >= 30) return 'Важный матч на финише сезона.';
    return 'Матч очередного тура.';
  }

  static String _seriesLine(GameData data, CareerState state) {
    if (state.clubId.isEmpty) return 'Серия только начинается.';
    final played = <(Fixture, FixtureResult)>[];
    final seen = <String>{};
    final all = <Fixture>[
      ...data.fixturesOfClub(state.clubId),
      ...state.fixtures.where(
        (f) => f.homeClubId == state.clubId || f.awayClubId == state.clubId,
      ),
    ];
    for (final fixture in all) {
      if (!seen.add(fixture.id)) continue;
      final result = state.results[fixture.id];
      if (result == null) continue;
      played.add((fixture, result));
    }
    if (played.length < 2) return 'Серия только начинается.';
    played.sort((a, b) => b.$1.date.compareTo(a.$1.date));
    String? kind;
    var streak = 0;
    for (final item in played.take(5)) {
      final fixture = item.$1;
      final result = item.$2;
      final isHome = fixture.homeClubId == state.clubId;
      final gf = isHome ? result.homeScore : result.awayScore;
      final ga = isHome ? result.awayScore : result.homeScore;
      final outcome = gf > ga ? 'W' : (gf == ga ? 'D' : 'L');
      if (kind == null) {
        kind = outcome;
        streak = 1;
      } else if (kind == outcome) {
        streak++;
      } else {
        break;
      }
    }
    if (streak < 2) return 'Без длинной серии.';
    return switch (kind) {
      'W' => 'Серия: $streak побед подряд.',
      'L' => 'Серия: $streak поражений подряд.',
      _ => 'Серия: $streak ничьих подряд.',
    };
  }

  static String _fill(String template, MatchCommentaryContext ctx) {
    final slots = <String, String>{
      'player': _n(ctx.playerName, 'игрок'),
      'club': _n(ctx.clubName, 'команда'),
      'opponent': _n(ctx.opponentName, 'соперник'),
      'score': ctx.score,
      'minute': '${ctx.minute}',
      'assist': _n(ctx.assistName, 'партнёр'),
      'keeper': _n(ctx.keeperName, 'вратарь'),
      'blocker': _n(ctx.blockerName, 'защитник'),
      'playerIn': _n(ctx.playerInName, 'партнёр'),
      'weeks': ctx.weeks > 0 ? '${ctx.weeks} нед.' : 'несколько недель',
      'frame': ctx.frame == 'bar' ? 'перекладину' : 'штангу',
      'home': _n(ctx.homeClubName, 'хозяева'),
      'away': _n(ctx.awayClubName, 'гости'),
      'tournament': _n(ctx.tournament, 'футбольный матч'),
      'importance': ctx.extra,
      'managerLine': ctx.opponentManager,
      'series': '',
      'xg': _n(ctx.extra, '0.10'),
      'extra': ctx.extra,
    };
    return template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) {
      final key = m.group(1)!;
      return slots[key] ?? m.group(0)!;
    });
  }

  static String _decorate(
    String text,
    MatchCommentaryType type,
    MatchCommentaryContext ctx,
  ) {
    final parts = <String>[text];
    if (type == MatchCommentaryType.goal) {
      if (ctx.assistName.isNotEmpty) {
        parts.add('Ассист — ${ctx.assistName}.');
      }
      if (ctx.playerGoals >= 3) {
        parts.add('Хет-трик ${_n(ctx.playerName, 'игрока')}!');
      } else if (ctx.playerGoals == 2) {
        parts.add('Дубль ${_n(ctx.playerName, 'игрока')}!');
      }
      if (ctx.playerSeasonGoals > 0 && ctx.playerSeasonGoals % 5 == 0) {
        parts.add('${_n(ctx.playerName, 'игрок')} доводит счёт голов в сезоне до ${ctx.playerSeasonGoals}.');
      }
      if (ctx.minute >= 70 && ctx.goalDiff == 0) {
        parts.add('Счёт сравнялся на ${ctx.minute}-й минуте!');
      } else if (ctx.minute >= 80 && ctx.goalDiff == 1) {
        parts.add('Похоже, это победный гол!');
      }
    } else if (type == MatchCommentaryType.save ||
        type == MatchCommentaryType.penaltyMiss) {
      if (ctx.minute >= 85 && ctx.goalDiff.abs() <= 1) {
        parts.add('Это спасение может решить исход матча!');
      }
    } else if (type == MatchCommentaryType.redCard) {
      if (ctx.minute >= 70) {
        parts.add('Численное преимущество может решить исход.');
      }
    }
    if (type == MatchCommentaryType.goal ||
        type == MatchCommentaryType.penaltyGoal) {
      if (ctx.isDerby) {
        parts.add('Гол в дерби!');
      } else if (ctx.isCup) {
        parts.add('Важный гол в кубковом матче!');
      } else if (ctx.isEuro) {
        parts.add('Гол в еврокубковом матче!');
      }
    } else if (type == MatchCommentaryType.redCard && ctx.isDerby) {
      parts.add('Дерби — накал на пределе.');
    } else if (type == MatchCommentaryType.injury && ctx.weeks > 0) {
      parts.add('Вне игры на ${ctx.weeks} нед.');
    }
    return parts.join(' ');
  }

  static String _n(String value, String fallback) =>
      value.trim().isEmpty ? fallback : value.trim();
}
