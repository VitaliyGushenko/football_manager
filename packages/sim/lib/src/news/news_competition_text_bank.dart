/// Шаблоны для сюжетов соревнований: предсезонные прогнозы, чемпионская
/// гонка, овер/андерперформеры, борьба за выживание, фавориты кубков и
/// итоги сезона. Слоты обозначаются `{slot}`.
class CompetitionTextBank {
  const CompetitionTextBank._();

  // --- Предсезонные прогнозы и фавориты -----------------------------------

  static const List<String> previewHeadlines = [
    '{competitionName}: наш фаворит — {favoriteClub}',
    'Прогноз на сезон: {competitionName} — ставим на {favoriteClub}',
    'Кто возьмёт титул? {competitionName}: {favoriteClub} впереди остальных',
    '{competitionName}: {favoriteClub} — главный претендент, {rivalClub} рядом',
    'Наш прогноз: {favoriteClub} — первый, {rivalClub} — главный конкурент ({competitionName})',
    '{competitionName}: почему {favoriteClub} может забрать титул',
    'Фаворит сезона — {favoriteClub}. Кто его остановит? ({competitionName})',
    'Прогноз без компромиссов: {favoriteClub} — чемпион, {darkHorseClub} — сенсация ({competitionName})',
  ];

  static const List<String> previewAltHeadlines = [
    'Не только {topFavorite}: почему {favoriteClub} может вмешаться в борьбу',
    'Смелый прогноз: {favoriteClub} — тёмная лошадка сезона ({competitionName})',
    'А если без шаблонов? Наш фаворит — не {topFavorite}, а {favoriteClub}',
    '{competitionName}: ставим на {favoriteClub} — и объясняем почему',
    'Прогноз-вызов: {favoriteClub} выше {topFavorite}? ({competitionName})',
    'Кто сказал, что всё решено? {favoriteClub} — наш неожиданный выбор ({competitionName})',
  ];

  static const List<String> previewLeads = [
    '{competitionName}: называем {favoriteClub} главным фаворитом, {rivalClub} — первым конкурентом, {darkHorseClub} — тёмной лошадкой.',
    'Наш прогноз на сезон: {favoriteClub} — первый, {rivalClub} — второй, {darkHorseClub} — сенсация.',
    '{competitionName}: наша ставка — {favoriteClub}. В погоню за ним отправляем {rivalClub}, а за сюрприз отвечает {darkHorseClub}.',
    'Перед стартом сезона расставляем силы: {favoriteClub} — главный претендент, {rivalClub} и {contendersList} — рядом.',
  ];

  static const List<String> previewAltLeads = [
    'Большинство назовёт фаворитом {topFavorite}, но наш выбор иной: {favoriteClub}. {competitionName} может удивить.',
    '{competitionName}: не {topFavorite}, а {favoriteClub} — наша смелая ставка на сезон.',
    'Попробуем взглянуть иначе: {favoriteClub} способен навязать борьбу {topFavorite}.',
    'Пусть {topFavorite} считают главным фаворитом. Мы ставим на {favoriteClub} — и вот почему.',
  ];

  static const List<String> previewOpeners = [
    '{favoriteClub} подходит к сезону как наш главный фаворит. Аргументы: {favoriteFacts}. {favoriteReasonSentence}',
    'Почему именно {favoriteClub}? Смотрим на исходные данные: {favoriteFacts}. {favoriteReasonSentence}',
    'Наша ставка на {favoriteClub} объясняется просто: {favoriteReason}. Цифры тоже на стороне: {favoriteFacts}.',
    '{competitionName}: выделяем {favoriteClub}. {favoriteReasonSentence} {favoriteFacts}.',
  ];

  static const List<String> previewAltOpeners = [
    '{topFavorite} выглядит очевидным выбором, но у нас есть вопросы к его запасу прочности. {favoriteClub} — ставка на смелость: {favoriteReasonSentence} {favoriteFacts}.',
    'Если не хочется идти по общему пути, присмотритесь к {favoriteClub}. {favoriteReasonSentence} {favoriteFacts}.',
    'Да, {topFavorite} — логичный фаворит. Но сезон длинный, и {favoriteClub} способен переписать прогнозы: {favoriteReasonSentence} {favoriteFacts}.',
  ];

  static const List<String> previewContenders = [
    'Главные конкуренты: {contendersList}. Тёмная лошадка — {darkHorseClub}: {darkHorseReason}.',
    '{contendersList} — ближайший круг преследователей. Отдельно выделим {darkHorseClub}: {darkHorseReason}.',
    'Конкуренты на дистанции: {contendersList}. За сенсацию отвечает {darkHorseClub} — {darkHorseReason}.',
    'В числе претендентов — {contendersList}. А {darkHorseClub} — наш кандидат на громкий прорыв: {darkHorseReason}.',
  ];

  static const List<String> previewVerdicts = [
    'Прогноз — дело неблагодарное, но состав и ресурсы на бумаге дают {favoriteClub} заметное преимущество.',
    'Сезон длинный: {favoriteClub} обязан подтверждать статус каждый тур, а {rivalClub} будет ждать первой осечки.',
    'Таблица рассудит. Наш прогноз: {favoriteClub} — на вершине, {darkHorseClub} — главный возмутитель спокойствия.',
    'Если {favoriteClub} избежит провалов, конкурентам придётся играть на максимуме с первых туров.',
    'На бумаге {favoriteClub} выглядит сильнее всех, но именно такие прогнозы чаще всего и проверяются на прочность.',
  ];

  // --- Чемпионская гонка ----------------------------------------------------

  static const List<String> titleRaceAliveHeadlines = [
    '{leagueName}: {leaderClub} лидирует, но {secondClub} дышит в спину',
    'Интрига жива: {leaderClub} — {leaderPoints}, {secondClub} — {secondPoints} ({leagueName})',
    '{leaderClub} впереди всего на {gap}: {secondClub} не отпускает ({leagueName})',
    'Гонка обостряется: {leaderClub} и {secondClub} делят верх таблицы ({leagueName})',
    '{leagueName}: {leaderClub} на вершине, {secondClub} и {thirdClub} рядом',
    'Кто остановит {leaderClub}? {secondClub} готов спорить до конца ({leagueName})',
  ];

  static const List<String> titleRaceGapHeadlines = [
    '{leagueName}: {leaderClub} уходит в отрыв — {gap} от {secondClub}',
    '{leaderClub} не отпускает: {secondClub} рискует потерять гонку ({leagueName})',
    'Запас прочности: {leaderClub} впереди на {gap} очк. ({leagueName})',
    '{leaderClub} диктует условия: {leaderPoints} против {secondPoints} у {secondClub} ({leagueName})',
    'Всё под контролем? {leaderClub} уходит от {secondClub} ({leagueName})',
  ];

  static const List<String> titleRaceAliveLeads = [
    'После {played} матчей {leaderClub} — на первом месте ({leaderPoints} очк.), {secondClub} — на втором ({secondPoints}). Разрыв — {gap}.',
    'Лидерство {leaderClub} пока выглядит уверенным, но {secondClub} дышит в спину: {leaderPoints} против {secondPoints}, отставание — {gap}.',
    '{leagueName}: {leaderClub} идёт впереди, однако {secondClub} не отпускает — разрыв {gap} очк. после {played} игр.',
  ];

  static const List<String> titleRaceGapLeads = [
    '{leaderClub} уходит в отрыв: после {played} игр у лидера {leaderPoints} очк., у {secondClub} — {secondPoints}. Разрыв — {gap}.',
    '{secondClub} отпускает {leaderClub} на {gap} очк. — {leagueName} грозит превратиться в формальность.',
  ];

  static const List<String> titleRaceBody = [
    'Третий в таблице — {thirdClub} ({thirdPoints} очк.). Форма лидера: {leaderForm}. Остальные преследователи: {chasersList}.',
    'Замыкает тройку {thirdClub} с {thirdPoints} очк.. Последние результаты {leaderClub}: {leaderForm}. Ближайший круг: {chasersList}.',
    '{thirdClub} идёт третьим ({thirdPoints}). Лидер набрал ход — {leaderForm}. Из остальных выделяются {chasersList}.',
  ];

  static const List<String> titleRaceAliveVerdicts = [
    'Очные матчи и плотность календаря могут решить исход: интрига ещё жива.',
    '{leaderClub} нельзя расслабляться: одна осечка — и {secondClub} вернёт гонку.',
    'Ключ к титулу — стабильность в матчах с командами из нижней половины таблицы.',
    'Судя по игре, {secondClub} способен навязать борьбу до последних туров.',
    'Впереди ещё очные встречи, а значит, гонка далека от завершения.',
  ];

  static const List<String> titleRaceGapVerdicts = [
    'Если {leaderClub} сохранит текущий темп, гонка рискует закончиться досрочно.',
    '{secondClub} нужен длинный победный отрезок — иначе разрыв продолжит расти.',
    'Самое интересное впереди: {leaderClub} ещё примет {secondClub}, и этот матч может стать последним шансом.',
    'В таблице всё может измениться за пару туров, но запас прочности у {leaderClub} серьёзный.',
    'Формально интрига жива, но график и очки говорят в пользу {leaderClub}.',
  ];

  // --- Оверперформеры (сенсация) -------------------------------------------

  static const List<String> overPraiseHeadlines = [
    'Сенсация сезона: {club} идёт на {position}-м месте — прогноз сулил {expectedPosition}-е',
    '{club} выше всех ожиданий: {position}-е место после {played} матчей',
    'История успеха: {club} удивляет в {leagueName}',
    'Кто бы мог подумать? {club} — {position}-е место и {points} очк.',
    'На кураже: {club} идёт на {position}-м месте',
    '{club} ломает прогнозы: {points} очк. и {position}-е место ({leagueName})',
  ];

  static const List<String> overDoubtHeadlines = [
    '{club} — вспышка или новая сила? Проверяем сенсацию ({leagueName})',
    'Сможет ли {club} удержать темп? {position}-е место — серьёзный вызов',
    'Взлёт {club}: что стоит за неожиданным рывком',
    '{club} на {position}-м месте: хватит ли запаса прочности на сезон? ({leagueName})',
  ];

  static const List<String> overPraiseOpeners = [
    'После {played} матчей {club} занимает {position}-е место и уже набрал {points} очк. — хотя перед сезоном команду видели в районе {expectedPosition}-го. {formSentence}',
    '{club} — главное открытие {leagueName}: {position}-е место и {points} очк. после {played} туров. {formSentence}',
    'Перед стартом сезона {club} относили к середнякам, а сейчас команда идёт на {position}-м месте. {formSentence}',
  ];

  static const List<String> overDoubtOpeners = [
    '{club} действительно удивляет: после {played} матчей — {position}-е место и {points} очк.. Но {formSentence}',
    'Рывок {club} выглядит ярко: {position}-е место после {played} туров. Однако {formSentence}',
    'На бумаге {club} должен был бороться за {expectedPosition}-е место, а идёт на {position}-м. {formSentence}',
  ];

  static const List<String> overBodyPraise = [
    'В таблице команда опережает куда более статусных соперников. {heroLine}',
    'Успех строится на серии результатов и уверенности в раздевалке. {heroLine}',
    'Болельщики уже привыкают смотреть вверх по таблице. {heroLine}',
  ];

  static const List<String> overBodyDoubt = [
    'Соперники уже начинают играть против {club} иначе, а календарь впереди плотный. {heroLine}',
    'Важно понять, что стоит за рывком: системная работа или удачная серия. {heroLine}',
    'Впереди матчи с более сильными командами — они и станут настоящей проверкой. {heroLine}',
  ];

  static const List<String> overVerdictsPraise = [
    'Пока {club} играет на кураже, болельщики имеют полное право мечтать о большом сезоне.',
    'Если удастся избежать потерь в составе, сенсация может стать историей сезона.',
    'Такие команды и делают чемпионат интересным.',
    'Главное теперь — не поймать звёздную болезнь.',
  ];

  static const List<String> overVerdictsDoubt = [
    'Вопрос лишь в том, хватит ли ресурсов на длинную дистанцию: соперники уже начинают играть против {club} иначе.',
    'Первый серьёзный спад покажет, насколько этот рывок устойчив.',
    'Прогнозы часто переписываются, но класс соперников и плотность календаря ещё проверят {club} на прочность.',
    'Сенсация — прекрасная история, только бы её не испортила серия травм или потеря формы.',
  ];

  // --- Андерперформеры (кризис) --------------------------------------------

  static const List<String> underCrisisHeadlines = [
    'Кризис: {club} буксует на {position}-м месте после {played} матчей',
    'Провал ожиданий: {club} — {position}-е место вместо борьбы за топ',
    '{club} теряет лицо: {points} очк. и {position}-е место ({leagueName})',
    'Тревожный звонок: {club} не оправдывает прогноз — {position}-е место',
    'Где гранд? {club} идёт на {position}-м месте, прогноз сулил {expectedPosition}-е',
    '{leagueName}: {club} проваливает старт — {position}-е место',
  ];

  static const List<String> underCalmHeadlines = [
    'Не время паниковать? {club} на {position}-м месте — разбираем причины',
    'Статус обязывает: {club} должен прибавлять, иначе сезон пойдёт не по плану',
    'Что не так с {club}: разбор проблем на {position}-м месте',
    'Кризис или временный спад? {club} пока далёк от своих ожиданий',
  ];

  static const List<String> underCrisisOpeners = [
    'После {played} матчей у {club} {points} очк. и только {position}-е место, хотя перед сезоном команду ставили в район {expectedPosition}-го. {formSentence}',
    '{club} — главное разочарование старта: {position}-е место и {points} очк. после {played} туров. {formSentence}',
    '{leagueName}: {club} идёт на {position}-м месте, хотя прогноз отводил ему борьбу за {expectedPosition}-е место. {formSentence}',
  ];

  static const List<String> underCalmOpeners = [
    'Да, {club} находится на {position}-м месте — это ниже прогноза ({expectedPosition}-е). Но {formSentence}',
    '{club} пока не оправдывает ожиданий: {position}-е место после {played} матчей и {points} очк.. Однако {formSentence}',
    'Спешить с выводами не стоит: {club} идёт на {position}-м месте, но {formSentence}',
  ];

  static const List<String> underBodyCrisis = [
    'Разница между ожиданиями и реальностью уже бросается в глаза. Болельщики ждут не оправданий, а реакции на поле.',
    'Таблица не врёт: отставание от привычных позиций слишком велико, чтобы списывать всё на случайность.',
    'В раздевалке явно не хватает уверенности, а соперники перестали бояться {club}.',
  ];

  static const List<String> underBodyCalm = [
    'В таблице всё выглядит тревожно, но до конца сезона ещё далеко, и запас времени у {club} есть.',
    'Проблемы видны, однако класс исполнителей и длина дистанции оставляют пространство для исправления.',
    'Иногда спад объясняется календарём и серией травм — важно не потерять раздевалку.',
  ];

  static const List<String> underVerdictsCrisis = [
    'Если ничего не изменится, сезон для {club} может пойти под откос.',
    'Давление растёт с каждым туром: времени на исправление всё меньше.',
    'Болельщики требуют ответа, и ждать его долго не будут.',
    'Пока конкуренты набирают ход, {club} рискует остаться за бортом борьбы.',
  ];

  static const List<String> underVerdictsCalm = [
    'У {club} ещё есть время и матчи, чтобы вернуть сезон в нужное русло.',
    'Не стоит списывать {club} со счетов: класс исполнителей позволяет прибавить.',
    'Главное — не паниковать и найти баланс между атакой и обороной.',
    'Следующие туры станут проверкой для тренерского штаба и характера игроков.',
  ];

  // --- Борьба за выживание --------------------------------------------------

  static const List<String> relegationHeadlines = [
    '{leagueName}: борьба за выживание — {candidatesList} рискуют',
    'Зона вылета рядом: {leagueName} — {gap} очк. отделяют {bottomClub} от спасения',
    '{leagueName}: {bottomClub} в опасности — {candidatesList} в борьбе за выживание',
    'На дне таблицы: {candidatesList} — кто рискует вылететь ({leagueName})',
    'Битва за выживание: {leagueName} — {bottomClub} и {safeClub} рядом в таблице',
    '{leagueName}: {gap} очк. до спасительной строчки — {candidatesList} не имеют права на ошибку',
  ];

  static const List<String> relegationLeads = [
    'В зоне риска — {candidatesList}. До спасительной строчки {gap} очк.; у {bottomClub} — {bottomPoints} очк. после {played} матчей.',
    '{leagueName}: {bottomClub} замыкает таблицу с {bottomPoints} очк., {safeClub} — последний в безопасной зоне с {safePoints}. Разрыв — {gap}.',
    '{candidatesList} ведут борьбу за выживание: {bottomClub} имеет {bottomPoints} очк., а спасительная строчка — на отметке {safePoints}.',
  ];

  static const List<String> relegationBody = [
    'Положение в нижней части таблицы: {candidatesLine}. Пока безопаснее всех чувствует себя {safeClub} ({safePoints} очк.). {formSentence}',
    'Кандидаты на вылет: {candidatesLine}. Ориентир для них — {safeClub} с {safePoints} очк.. {formSentence}',
    'За чертой безопасности пока находится {bottomClub} ({bottomPoints} очк.), а {safeClub} — последний в безопасной зоне ({safePoints} очк.). {formSentence}',
  ];

  static const List<String> relegationVerdicts = [
    'Каждый матч с прямым конкурентом теперь превращается в финал.',
    'Календарь и характер решат, кто сохранит прописку.',
    'Опыт борьбы за выживание — главный козырь для одних и тревожный фактор для других.',
    'В нижней части таблицы очков много не бывает: каждая ничья может оказаться золотой.',
    'Психология здесь важнее тактики: ошибаться рядом с зоной вылета просто нельзя.',
  ];

  // --- Фавориты кубков и еврокубков ----------------------------------------

  static const List<String> cupFavoritesHeadlines = [
    '{competitionName}: наш фаворит — {favoriteClub}',
    '{competitionName}: {favoriteClub} — главный претендент, {rivalClub} рядом',
    'Кубковый прогноз: {favoriteClub} ведёт в нашей ставке ({competitionName})',
    'Кто возьмёт трофей? {competitionName}: ставим на {favoriteClub}',
    '{competitionName}: {remainingCount} команд, но фаворит — {favoriteClub}',
    'После {stageLabel}: {favoriteClub} — наш главный кандидат на трофей ({competitionName})',
  ];

  static const List<String> cupFavoritesAltHeadlines = [
    'Не {topFavorite}, а {favoriteClub}? Смелый кубковый прогноз ({competitionName})',
    '{competitionName}: ставим на {favoriteClub} — и объясняем почему',
    'Кубковый сюрприз: {favoriteClub} может обойти {topFavorite}',
    'А если не {topFavorite}? {favoriteClub} — наша тёмная лошадка ({competitionName})',
  ];

  static const List<String> cupFavoritesOpeners = [
    '{competitionName}: после {stageLabel} в борьбе осталось участников: {remainingCount}. Наш фаворит — {favoriteClub}: {favoriteReasonSentence} {favoriteFacts}.',
    'Кубковая сетка редеет: участников осталось {remainingCount}. Мы ставим на {favoriteClub}. {favoriteReasonSentence} {favoriteFacts}.',
    'На пути к трофею осталось участников: {remainingCount}. Ярче всех выглядит {favoriteClub}. {favoriteReasonSentence} {favoriteFacts}.',
  ];

  static const List<String> cupFavoritesAltOpeners = [
    'Многие назовут фаворитом {topFavorite}, но в кубке всё возможно. Наша ставка — {favoriteClub}: {favoriteReasonSentence} {favoriteFacts}.',
    'Кубок любит неожиданности, и мы готовы рискнуть: {favoriteClub} способен обойти {topFavorite}. {favoriteReasonSentence} {favoriteFacts}.',
    '{competitionName}: пусть {topFavorite} считается главным претендентом, а мы присмотримся к {favoriteClub}. {favoriteReasonSentence} {favoriteFacts}.',
  ];

  static const List<String> cupFavoritesVerdicts = [
    'Кубковая история любит сюрпризы, но класс и глубина состава пока на стороне {favoriteClub}.',
    'Один матч может перевернуть всё: именно поэтому {rivalClub} и остальные будут опасны до конца.',
    'Жеребьёвка и характер способны изменить расклад, но наш фаворит — {favoriteClub}.',
    'Впереди ещё раунды, где проверится не только мастерство, но и нервная система.',
  ];

  // --- Итоги сезона ---------------------------------------------------------

  static const List<String> seasonReviewHeadlines = [
    '{leagueName}: {championClub} — чемпион сезона {season}',
    'Итоги сезона: {championClub} берёт титул, {runnerUpClub} — второй ({leagueName})',
    'Чемпион — {championClub}! Разбор сезона {season} ({leagueName})',
    '{leagueName}, сезон {season}: {championClub} на вершине, {relegatedList} покидают лигу',
    'Сезон позади: {championClub} празднует титул, {runnerUpClub} — серебро ({leagueName})',
    'Главные итоги {leagueName}: титул для {championClub}, вылет для {relegatedList}',
  ];

  static const List<String> seasonReviewHeadlinesNoRelegation = [
    '{leagueName}: {championClub} — чемпион сезона {season}',
    'Итоги сезона: {championClub} берёт титул, {runnerUpClub} — второй ({leagueName})',
    'Чемпион — {championClub}! Разбор сезона {season} ({leagueName})',
    'Сезон позади: {championClub} празднует титул, {runnerUpClub} — серебро ({leagueName})',
  ];

  static const List<String> seasonReviewAnalyticsHeadlines = [
    'Анатомия чемпионства: почему {championClub} оказался сильнее всех ({leagueName})',
    'Итоги {leagueName}: от триумфа {championClub} до провала {underClub}',
    '{leagueName}: что мы запомним из сезона {season}',
    'Сезон {season} в {leagueName}: цифры, герои и разочарования',
  ];

  static const List<String> seasonReviewLeads = [
    '{championClub} завершает сезон {season} на первом месте. {runnerUpClub} — второй, {thirdClub} — третий; {leagueName} прощается с {relegatedList}.',
    'Сезон {season} в {leagueName} завершён: {championClub} — чемпион, {runnerUpClub} — серебро, {thirdClub} — бронза.',
    '{leagueName}: {championClub} забирает титул, опережая {runnerUpClub} и {thirdClub}. Вниз отправляются {relegatedList}.',
  ];

  static const List<String> seasonReviewLeadsNoRelegation = [
    '{championClub} завершает сезон {season} на первом месте. {runnerUpClub} — второй, {thirdClub} — третий.',
    'Сезон {season} в {leagueName} завершён: {championClub} — чемпион, {runnerUpClub} — серебро, {thirdClub} — бронза.',
    '{leagueName}: {championClub} забирает титул, опережая {runnerUpClub} и {thirdClub}.',
  ];

  static const List<String> seasonReviewBody = [
    'У {championClub} {championPoints} очк.; {runnerUpClub} финиширует с {runnerUpPoints}, {thirdClub} — с {thirdPoints}. {topScorerLine}',
    'Чемпион набрал {championPoints} очк., серебряный призёр — {runnerUpPoints}, бронзовый — {thirdPoints}. {topScorerLine}',
  ];

  static const List<String> seasonReviewVerdicts = [
    'Сезон получился богатым на сюжеты: от чемпионской поступи {championClub} до борьбы за выживание.',
    'Теперь внимание переключается на трансферы и подготовку к новому сезону.',
    'Болельщикам {championClub} этот год запомнится надолго.',
    'Главное открытие сезона — {overClub}, главное разочарование — {underClub}. {relegatedSentence}',
  ];

  static const List<String> seasonReviewVerdictsNoRelegation = [
    'Сезон получился богатым на сюжеты: от чемпионской поступи {championClub} до ярких индивидуальных историй.',
    'Теперь внимание переключается на трансферы и подготовку к новому сезону.',
    'Болельщикам {championClub} этот год запомнится надолго.',
    'Главное открытие сезона — {overClub}, главное разочарование — {underClub}.',
  ];
}
