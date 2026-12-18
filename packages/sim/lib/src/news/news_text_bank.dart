/// Банк шаблонов для генератора новостей. Слоты обозначаются `{slot}`.
/// Шаблоны намеренно различаются по ритму, длине и эмоциональной окраске,
/// чтобы тексты не выглядели клонированными.
class NewsTextBank {
  const NewsTextBank._();

  // --- Матчевый отчёт -------------------------------------------------------

  static const List<String> reportHeadlinesWin = [
    '{winnerClub} обыгрывает {loserClub} — {score}',
    '{winnerClub} сильнее {loserClub}: {score} ({matchLabel})',
    'Итог за {winnerClub}: {loserClub} уступает — {score}',
    '{winnerClub} берёт своё: {score} в матче с {loserClub}',
    '{matchLabel}: {winnerClub} — {loserClub} — {score}',
    'Три очка достаются {winnerClub}: {score} против {loserClub}',
    '{winnerClub} побеждает {loserClub} со счётом {score}',
    'Без лишних вопросов: {winnerClub} разбирается с {loserClub} — {score}',
    'Счёт {score} в пользу {winnerClub}: что важно знать',
  ];

  static const List<String> reportHeadlinesDraw = [
    '{homeClub} и {awayClub} расходятся миром — {score}',
    'Боевая ничья {score}: {homeClub} и {awayClub} не выявляют сильнейшего',
    'Ничья со вкусом разочарования: {homeClub} — {awayClub} — {score}',
    '{matchLabel}: {homeClub} и {awayClub} делят очки — {score}',
    'Без победителя: {homeClub} — {awayClub} — {score}',
    'Счёт {score} — и вопросы остаются: {homeClub} и {awayClub} расходятся миром',
    '{homeClub} — {awayClub}: {score} и по очку в копилку',
  ];

  static const List<String> reportLeadsWin = [
    '{winnerClub} обыгрывает {loserClub} со счётом {score}. {matchLabel}.',
    'Победа {winnerClub} над {loserClub} — {score}. {matchLabel}.',
    '{winnerClub} забирает три очка в игре с {loserClub}: {score}.',
    'Сильнее оказывается {winnerClub} — {score} над {loserClub}. {matchLabel}.',
    '{score} — {winnerClub} празднует успех, {loserClub} остаётся с вопросами.',
  ];

  static const List<String> reportLeadsDraw = [
    '{homeClub} и {awayClub} завершают матч вничью — {score}. {matchLabel}.',
    'Ничья {score} в матче {homeClub} — {awayClub}.',
    '{homeClub} и {awayClub} делят очки — {score}. {matchLabel}.',
    '{score} — {homeClub} и {awayClub} расходятся миром, так и не найдя ключ к победе.',
  ];

  static const List<String> reportOpenersWin = [
    'Матч уже к финальному свистку превращается в историю про характер и детали: табло фиксирует {score} ({matchLabel}).',
    'Встреча проходит в борьбе, но развязка оказывается в пользу {winnerClub} ({matchLabel}).',
    '{winnerClub} и {loserClub} выясняют отношения — и счёт {score} отвечает на главный вопрос ({matchLabel}).',
    'Команды подходят к матчу с разными задачами, но итог один: {winnerClub} сильнее — {score} ({matchLabel}).',
  ];

  static const List<String> reportOpenersDraw = [
    'Матч заканчивается без победителя: {homeClub} и {awayClub} делят очки ({matchLabel}).',
    '{homeClub} и {awayClub} подходят к матчу с разными амбициями, но сильнейшего не выявляют ({matchLabel}).',
    'Встреча превращается в шахматную партию, где счёт {score} устраивает не всех, но фиксирует справедливый итог ({matchLabel}).',
  ];

  static const List<String> reportMidfieldWin = [
    '{leftLine} {rightLine}',
    '{leftLine} {rightLine}',
    '{leftLine} {rightLine}',
  ];

  // --- Эмоциональная реакция / мнение --------------------------------------

  static const List<String> reactionHeadlinesWin = [
    'Вот это заявка! {focusClub} не оставляет шансов {rivalClub} — {focusScore}:{rivalScore}',
    '{focusClub} в ударе! {rivalClub} не находит ответа',
    'Праздник для своих: {focusClub} обыгрывает {rivalClub}',
    'На кураже: {focusClub} берёт своё в игре с {rivalClub}',
    'Браво! {focusClub} — {rivalClub}: {focusScore}:{rivalScore}',
    'Всё по делу: {focusClub} сильнее {rivalClub}, и это видно по игре',
    'Ни шанса: {focusClub} разбирает {rivalClub} на детали',
    'Вот за это мы и любим футбол! {focusClub} — {rivalClub} — {focusScore}:{rivalScore}',
  ];

  static const List<String> reactionHeadlinesLoss = [
    'Катастрофа! {focusClub} проваливается в игре с {rivalClub}',
    'Холодный душ: {focusClub} уступает {rivalClub} — {focusScore}:{rivalScore}',
    'Тревожный звонок: {focusClub} не справляется с {rivalClub}',
    'Без оправданий: {focusClub} проигрывает {rivalClub}',
    'Снова боль: {focusClub} уступает {rivalClub}',
    'Где характер? {focusClub} разочаровывает в матче с {rivalClub}',
    'Провал на ровном месте: {focusClub} — {rivalClub} — {focusScore}:{rivalScore}',
    'Слишком мягко: {focusClub} дарит игру {rivalClub}',
  ];

  static const List<String> reactionHeadlinesDraw = [
    'Ни рыба ни мясо: {focusClub} и {rivalClub} делят очки',
    'Снова не хватило чуть-чуть: {focusClub} — {rivalClub} — {focusScore}:{rivalScore}',
    'Обидная ничья: {focusClub} и {rivalClub} расходятся миром',
    'Спор ни о чём: {focusClub} — {rivalClub} — {focusScore}:{rivalScore}',
    'Ни победы, ни поражения: {focusClub} и {rivalClub} не убеждают',
    'Два очка на ветер? {focusClub} не дожимает {rivalClub}',
  ];

  static const List<String> reactionOpenersWin = [
    'Табло горит {score}, и цифры здесь не врут: {focusClub} заслуживает победы по игре — {rivalClub} так и не находит ответа.',
    'Есть матчи, после которых хочется аплодировать стоя. {focusClub} выдаёт именно такой вечер против {rivalClub}.',
    '{focusClub} выходит на поле с холодной головой и делает то, что нужно: {rivalClub} так и не находит противоядие.',
    'Сначала была интрига, а потом — уверенность. {focusClub} постепенно забирает инициативу и доводит дело до победы.',
  ];

  static const List<String> reactionOpenersLoss = [
    'Табло беспощадно: {score} не в пользу {focusClub}. И дело даже не в одной ошибке — вопросов слишком много.',
    'Это тот случай, когда хочется пересмотреть матч и понять: где именно всё пошло не так у {focusClub}?',
    '{rivalClub} выглядит собраннее и злее, а {focusClub} словно остаётся в раздевалке после стартового свистка.',
    'Болельщики ждали ответа после последних матчей, но получили очередной холодный душ: {focusClub} уступает {rivalClub}.',
  ];

  static const List<String> reactionOpenersDraw = [
    'Ничья оставляет странное послевкусие: вроде бы не проиграли, но и повода для радости мало.',
    '{focusClub} и {rivalClub} бьются до конца, но так и не находят способ поставить точку.',
    'Матч обещал большего: моменты были, желание было, а вот победы нет.',
    'Счёт {score} — честное отражение происходящего: обе команды заслужили по очку, но не больше.',
  ];

  static const List<String> reactionVerdictsWin = [
    'Что дальше? Если {focusClub} сохранит такой настрой, соперникам придётся несладко.',
    'Скептики скажут, что это лишь один матч. Но такие победы умеют менять настроение в раздевалке.',
    'Победа есть победа, но главный экзамен ещё впереди.',
    'Пока {focusClub} празднует, соперникам стоит задуматься: против такой команды нужно играть иначе.',
  ];

  static const List<String> reactionVerdictsLoss = [
    'Где искать спасение? Ответы должны появиться уже в следующем матче.',
    'Болельщики имеют право на вопросы. И тренерскому штабу придётся на них отвечать.',
    'Одной отговоркой про невезение уже не обойтись.',
    'Пока одни считают очки, другие задаются вопросом: что вообще происходит с этой командой?',
  ];

  static const List<String> reactionVerdictsDraw = [
    'Эти два очка потеряны или одно заработано? Ответ зависит от ожиданий.',
    'Ничья не убивает надежду, но и не даёт повода расслабиться.',
    'Чтобы двигаться вверх, такие матчи нужно забирать.',
    'Вопрос остаётся открытым: где взять чуть больше агрессии и хладнокровия?',
  ];

  // --- Аналитика ------------------------------------------------------------

  static const List<String> analyticsHeadlinesWin = [
    'Почему {winnerClub} сильнее {loserClub} ({score})',
    'Разбор: как {winnerClub} обыгрывает {loserClub} — {score}',
    'Тактическая анатомия матча {homeClub} — {awayClub}',
    '{score}: тактический разбор — где {loserClub} теряет игру',
    '{matchLabel}: разбор — {winnerClub} побеждает за счёт деталей',
    'Не только счёт: что стоит за победой {winnerClub} со счётом {score}',
  ];

  static const List<String> analyticsHeadlinesDraw = [
    '{score}: где {homeClub} и {awayClub} не доиграли',
    'Разбор ничьей {score}: эмоции против холодного расчёта',
    'Кто был ближе к победе в матче {homeClub} — {awayClub}',
    '{matchLabel}: тактический разбор ничьей {score}',
    'Почему {homeClub} и {awayClub} не смогли выявить победителя: разбор',
  ];

  static const List<String> analyticsOpeners = [
    'Счёт {score} — только верхушка айсберга: разберём, что стоит за цифрами.',
    'Если отбросить эмоции, картина матча становится понятнее.',
    'Начнём с главного вопроса: почему матч закончился именно так?',
    '{matchLabel}: разберём, что именно произошло на поле.',
  ];

  static const List<String> analyticsVerdicts = [
    'Вывод прост: детали и реализация решают исход, даже когда соперник выглядит не хуже.',
    'Главный урок матча — не в счёте, а в том, насколько команды готовы терпеть и использовать свои шансы.',
    'В следующей игре тренерскому штабу стоит сохранить то, что работало, и исправить то, что дало сбой.',
    'Тактически матч получился интереснее, чем итоговый счёт. И это хорошая новость для тех, кто любит разбираться в игре.',
  ];

  // --- Голоса экспертов и трибун -------------------------------------------

  static const List<String> expertVoicesWin = [
    'В студии отмечают: {winnerClub} победил за счёт дисциплины и умения использовать свои моменты.',
    'Эксперты выделяют игру {hero}: именно он задавал темп и не давал сопернику перехватить инициативу.',
    'Обозреватели сходятся: у {loserClub} были отрезки, но концовка осталась за {winnerClub}.',
    'Мнение эксперта: эта победа важнее турнирных очков — она возвращает команде уверенность.',
  ];

  static const List<String> expertVoicesDraw = [
    'Эксперты считают ничью закономерной: обе команды показали характер, но не сумели найти финальный аргумент.',
    'В студии спорят, кому достались два очка, но сходятся в одном: {hero} был заметнее остальных.',
    'Обозреватели отмечают, что {homeClub} и {awayClub} сыграли слишком осторожно в решающей зоне.',
  ];

  static const List<String> fanVoicesWin = [
    'На трибунах не смолкают песни в честь {focusClub} — болельщики уверены, что команда наконец поймала свою игру.',
    '«Вот за такие вечера мы и ходим на футбол!» — говорят фанаты {focusClub}.',
    'В клубных чатах после матча только одно настроение: гордость за {focusClub} и ожидание следующей игры.',
  ];

  static const List<String> fanVoicesDraw = [
    'Болельщики расходятся с противоречивыми чувствами: без поражения — уже неплохо, но победа была так близко.',
    'На трибунах звучат споры о том, почему {focusClub} снова не дожал соперника.',
    'Фанаты благодарят команду за характер и ждут более смелой игры в следующем туре.',
  ];

  static const List<String> fanVoicesLoss = [
    'Трибуны покидают с тяжёлым молчанием: болельщики ждали от {focusClub} другого ответа.',
    'В фанатских чатах кипят эмоции — вопросы в первую очередь к концентрации и характеру команды.',
    '«Мы переживём и это» — пишут самые стойкие болельщики, но требуют перемен уже в следующем матче.',
  ];

  // --- Фанатский взгляд -----------------------------------------------------

  static const List<String> fanHeadlinesWin = [
    'МЫ ЭТО СДЕЛАЛИ! {focusClub} — {rivalClub} — {focusScore}:{rivalScore}',
    'Наша команда, наша гордость: {focusClub} обыгрывает {rivalClub}',
    'Не зря верили! {focusClub} в порядке — {score}',
    'Сердце стучит быстрее: {focusClub} дарит праздник!',
    'Вот такой футбол нам нужен: {focusClub} — {rivalClub} — {score}',
  ];

  static const List<String> fanHeadlinesLoss = [
    'Опять боль: {focusClub} уступает {rivalClub}',
    'Мы это уже видели: {focusClub} снова не тянет матч',
    'Держитесь, болельщики: {focusClub} разочаровывает',
    'Без слов. Просто без слов: {focusClub} — {rivalClub} — {score}',
    'Сколько можно? {focusClub} снова дарит очки сопернику',
  ];

  static const List<String> fanHeadlinesDraw = [
    'Смешанные чувства: {focusClub} и {rivalClub} делят очки',
    'И снова качели: {focusClub} не дожимает {rivalClub}',
    'Мы верили до конца, но получили только ничью',
    'Терпим и ждём: {focusClub} — {rivalClub} — {score}',
  ];

  static const List<String> fanOpenersWin = [
    'Мы до последнего верили, и это тот самый вечер, когда вера возвращается сторицей!',
    'Трибуны заводятся с первых минут, а команда отвечает игрой — что может быть лучше?',
    'Сегодня можно выдохнуть и просто порадоваться: {focusClub} играет так, как мы мечтали.',
  ];

  static const List<String> fanOpenersLoss = [
    'Мы хотим видеть характер, а видим очередную серию ошибок. Больно, но это правда.',
    'После такого матча хочется молчать. А потом всё равно включать следующий.',
    'Критиковать легко, но вопросы всё равно остаются: почему так часто не хватает концентрации?',
  ];

  static const List<String> fanOpenersDraw = [
    'Есть ощущение, что победа была совсем рядом — но снова не хватило последнего удара.',
    'Не проиграли — уже что-то, но болельщику всегда мало очка, когда команда может больше.',
    'Смотрим, переживаем, верим. Футбол без эмоций — не футбол.',
  ];

  static const List<String> fanVerdictsWin = [
    'Мы с вами до конца. Вперёд, {focusClub}!',
    'Так держать! Ждём продолжения банкета.',
    'Сегодня мы имеем полное право на гордость.',
    'Спасибо за вечер, {focusClub}!',
  ];

  static const List<String> fanVerdictsLoss = [
    'Мы всё равно с командой. Но вопросы остаются.',
    'Переживём и это. Вперёд, {focusClub}!',
    'Хочется верить, что это дно, от которого оттолкнутся.',
    'Ждём ответа на поле в следующем матче.',
  ];

  static const List<String> fanVerdictsDraw = [
    'Мы с вами до конца. Вперёд, {focusClub}!',
    'Очко в копилку — идём дальше.',
    'Ждём следующего матча и верим в лучшее.',
    'Завтра будет новый день, а пока — делаем выводы.',
  ];

  // --- Обзоры туров ---------------------------------------------------------

  static const List<String> roundupHeadlines = [
    '{roundLabel}: тур без скуки — разгром, интрига и три очка лидера',
    'Итоги {roundLabel}: {totalGoals} {goalWord}, борьба и яркие развязки',
    '{leagueName}: {leaderClub} удерживает вершину после {roundLabel}',
    'Что показал {roundLabel}: {feature}',
    'Голевая феерия и характер: обзор {roundLabel}',
    '{leagueName}, {roundLabel}: главное в одном материале',
    'Тур, который запомнится: {feature} в {roundLabel}',
  ];

  static const List<String> roundupOpinionHeadlines = [
    '{roundLabel} на дистанции: кто прибавляет, а кто буксует',
    'После {roundLabel}: {leaderClub} на вершине, но расслабляться рано',
    'Разбор {roundLabel}: сенсации, характер и тревожные звоночки',
    '{roundLabel}: почему этот тур говорит о сезоне больше, чем кажется',
  ];

  static const List<String> roundupLeads = [
    '{leagueName}, {roundLabel}: {matchCount} матчей и {totalGoals} {goalWord} — главное в одном материале.',
    '{roundLabel}: {matchCount} матчей, {totalGoals} {goalWord} и несколько ярких развязок.',
    '{leagueName}, {roundLabel}: {feature} и другие сюжеты тура.',
  ];

  static const List<String> roundupVerdicts = [
    'Тур получился разным: где-то всё решила реализация, где-то — характер и один точный удар.',
    'Таблица становится всё интереснее, и следующие туры обещают не меньше вопросов.',
    'Пока одни набирают ход, другие теряют очки там, где меньше всего этого ждали.',
    'Футбол снова напомнил, что на бумаге фавориты значат меньше, чем готовность бороться до конца.',
  ];
}
