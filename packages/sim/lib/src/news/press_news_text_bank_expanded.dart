import 'press_news_text_bank.dart';

/// Дополнительные шаблоны для материалов прессы (этап 7: расширение и
/// разнообразие формулировок). Слоты те же, что и в [PressNewsTextBank].
class PressNewsTextBankExtra {
  const PressNewsTextBankExtra._();

  static const List<String> criticalHeadlines = [
    'Слова есть — игры нет: {coach} не убедил прессу после разговора {conference}',
    'Обещания на словах, очки на бумаге: вопросы к тренеру растут',
    'Команда {club} тонет в ожиданиях, а {coach} говорит о плане',
    'Тренер команды {club} снова обещает, но болельщики ждут другого',
  ];

  static const List<String> criticalLeads = [
    'Говорить об амбициях легко, но {tableStatus} — и это главный фон разговора с тренером.',
    'Пресса напомнила тренеру, что задача на сезон — {objective}, а не красивые фразы.',
    'Ответы тренера команды {club} звучали уверенно, но вопросы о результате остались без внятного ответа.',
    'После разговора {conference} критики тренера получили новые аргументы: слова и игра по-прежнему далеки друг от друга.',
  ];

  static const List<String> criticalOpeners = [
    'Тренер команды {club} пытался говорить о прогрессе, но журналисты снова вернули его к таблице и обещаниям.',
    'Когда {tableStatus}, каждое слово тренера проверяется особенно придирчиво — и {coach} это почувствовал.',
    'На пресс-конференции {coach} защищал игроков, но прессу интересовало, почему команда {club} не показывает обещанного.',
    'Разговор получился напряжённым: {coach} говорил об амбициях, а журналисты — о разрыве между словами и делом.',
  ];

  static const List<String> criticalVerdicts = [
    'Пресса не услышала конкретики: {coach} снова говорил о вере в команду, а не о том, что изменится в игре.',
    'Пока {tableStatus}, любые обещания тренера будут встречать скепсисом.',
    'Ответы тренера только подтвердили: команде {club} нужен результат, а не новые обещания.',
    'Вопрос о будущем тренера звучит всё громче, и одной пресс-конференцией его не закрыть.',
  ];

  static const List<String> promiseCriticalLines = [
    'История с обещанием «{promise}» уже стала любимым аргументом критиков тренера.',
    'Тренер команды {club} снова вспомнил про {promise}, но пресса не увидела в этом ответа на вопросы о результате.',
    'Между словами про {promise} и турнирным положением команды {club} — пропасть, которую пока нечем заполнить.',
  ];

  static const List<String> skepticalHeadlines = [
    'Слишком осторожно: {coach} избежал громких обещаний {conference}',
    'Вопросов больше, чем ответов: {coach} пообщался с прессой',
    'Тренер команды {club} не стал раскрывать карты перед игрой с {opponent}',
    'Ответы по делу, но без ясности: {coach} о ситуации в команде {club}',
  ];

  static const List<String> skepticalLeads = [
    'На пресс-конференции {coach} держал дистанцию: конкретики по игре команды {club} журналисты так и не услышали.',
    'Тренер команды {club} говорил осторожно, и это лишь подогрело вопросы о том, что происходит с командой.',
    'Разговор {conference} напомнил: в команде {club} сейчас больше неопределённости, чем уверенности.',
  ];

  static const List<String> skepticalOpeners = [
    'На прямой вопрос о причинах нестабильности команды {club} {coach} ответил общими словами.',
    'Журналисты пытались понять, как команда {club} собирается исправлять ситуацию, но {coach} ограничился общими оценками.',
    'Тренер команды {club} не стал называть сроки и конкретные решения — пресса осталась в догадках.',
    'Спокойный тон тренера не скрыл того, что вопросы к игре команды {club} остаются открытыми.',
  ];

  static const List<String> skepticalVerdicts = [
    'Осторожность тренера понятна, но болельщикам {club} нужны более конкретные обещания и результат.',
    'Ответы тренера не сняли вопросов, а лишь отложили их до следующего матча.',
    'Похоже, {coach} сам ещё ищет оптимальные решения для команды {club}.',
    'Пресса услышала не план, а намерение разобраться по ходу сезона.',
  ];

  static const List<String> neutralHeadlines = [
    '{coach} дал развёрнутые ответы на пресс-конференции {conference}',
    'Пресс-конференция команды {club}: {coach} о планах и настрое команды',
    '{coach} коротко подвёл итоги разговора с журналистами {conference}',
    'Тренерский штаб команды {club} ответил на вопросы прессы {conference}',
  ];

  static const List<String> neutralLeads = [
    'Пресс-конференция {conference} прошла в рабочем ключе: {coach} ответил на вопросы о составе, плане и ожиданиях.',
    'Тренер команды {club} не стал делать громких заявлений, сосредоточившись на ближайшей игре.',
    '{coach} рассказал журналистам о подготовке команды {club} к матчу с {opponent} и оценил состояние команды.',
  ];

  static const List<String> neutralOpeners = [
    'Тренер команды {club} начал общение с прессой с оценки состояния команды перед игрой с {opponent}.',
    'Вопросы журналистов касались готовности состава, тактики и ожиданий от ближайшего матча.',
    '{coach} последовательно ответил на вопросы о планах команды {club} и настрое игроков.',
    'Разговор {conference} получился деловым: без эмоциональных заявлений и громких оценок.',
  ];

  static const List<String> neutralVerdicts = [
    'Тренер команды {club} предпочёл говорить о работе и подготовке, а не о прогнозах.',
    'Пресс-конференция завершилась без сенсаций, обозначив привычный рабочий настрой {club}.',
    'Главные выводы тренера связаны с подготовкой к ближайшему матчу.',
    'Общение с прессой {conference} оставило спокойное, рабочее впечатление.',
  ];

  static const List<String> positiveHeadlines = [
    'Уверенный разбор: {coach} спокойно ответил на вопросы о команде {club}',
    '{coach} знает ответы: пресс-конференция команды {club} прошла на позитиве',
    'В команде {club} видят цель: {coach} объяснил, как команда идёт вперёд',
    'Доверие и результат: {coach} ответил прессе {conference}',
  ];

  static const List<String> positiveLeads = [
    'На пресс-конференции {coach} не стал обещать невозможного, но показал: в команде {club} понимают, как двигаться дальше.',
    'Ответы тренера команды {club} отличались спокойной уверенностью, подкреплённой игрой команды.',
    '{coach} сумел объяснить текущий курс команды {club} так, что вопросов у прессы стало меньше.',
  ];

  static const List<String> positiveOpeners = [
    'Журналисты ожидали услышать оправдания, но {coach} говорил о плане и прогрессе команды {club}.',
    'На фоне последних матчей {coach} выглядел уверенно: его слова не расходились с игрой команды.',
    'Тренер команды {club} отвечал спокойно, без лишних обещаний, и это произвело хорошее впечатление на прессу.',
    'Разговор {conference} показал: {coach} чётко понимает, за счёт чего команда {club} прибавляет.',
  ];

  static const List<String> positiveVerdicts = [
    'Уверенность тренера команды {club} выглядит обоснованной — команда действительно прибавляет.',
    'Похоже, в команде {club} нашли рабочую формулу, и {coach} не боится об этом говорить.',
    'Пресс-конференция {conference} укрепила репутацию тренера как тренера, который знает путь.',
    'Главный итог: команда {club} движется вперёд, а {coach} умеет это объяснить без громких слов.',
  ];

  static const List<String> supportiveHeadlines = [
    '{coach} не ищет славы: скромность тренера команды {club} подкупает прессу',
    'Талант молчать о себе: {coach} ответил журналистам {conference}',
    'Скромность и класс: {coach} вновь похвалил своих игроков',
    'Тренер команды {club} доказал делом: пресс-конференция {conference}',
  ];

  static const List<String> supportiveLeads = [
    'Пока команда {club} идёт выше ожиданий, {coach} продолжает говорить о команде, а не о себе — и это вызывает уважение.',
    'Тренер команды {club} снова отказался от громких фраз, хотя его результаты дают право на большее.',
    'На пресс-конференции {coach} был скромен, а его футболисты — убедительны, и пресса это отметила.',
    'Скромность тренера на фоне успехов команды {club} выглядит особенно сильно.',
  ];

  static const List<String> supportiveOpeners = [
    'Тренер команды {club} говорил о деталях, работе и партнёрстве, старательно избегая разговоров о собственных заслугах.',
    'Журналисты пытались вывести {coach} на похвалу самому себе, но он снова говорил об игроках.',
    'На фоне успехов команды {club} {coach} сохраняет удивительное спокойствие и скромность.',
    'Ответы тренера были пронизаны уважением к футболистам, и пресса оценила этот тон.',
  ];

  static const List<String> supportiveVerdicts = [
    'Скромность тренера делает его победы только убедительнее.',
    'Тренер команды {club} доказал: большие результаты не требуют громких заявлений.',
    'Игроки команды {club} платят тренеру за доверие результатом на поле.',
    'Таких тренеров ценят и в раздевалке, и на трибунах.',
  ];

  static const List<String> skippedHeadlines = [
    'Без слов: {coach} не вышел к прессе {conference}',
    'Команда {club} промолчала: {coach} проигнорировал журналистов {conference}',
    'Тренер команды {club} оставил вопросы без ответа {conference}',
    'Отсутствие тренера на пресс-конференции {conference} удивило СМИ',
  ];

  static const List<String> skippedLeads = [
    'Журналисты ждали тренера, но тренер {club} не появился {conference}: пресса уже пишет об уходе от вопросов.',
    'Отказ тренера от общения {conference} стал главной темой разговора в медиапространстве.',
    'Тренер команды {club} предпочёл не комментировать игру {conference}, оставив болельщиков без объяснений.',
  ];

  static const List<String> skippedOpeners = [
    'За столиком тренера команды {club} было пусто: {coach} решил не выходить к журналистам.',
    'Сотрудники пресс-службы развели руками — {coach} не появился на мероприятии {conference}.',
    'Журналисты подготовили вопросы, но {coach} не стал их выслушивать.',
    'Вместо привычного диалога {coach} с прессой вышел лишь короткий пресс-релиз клуба.',
  ];

  static const List<String> skippedVerdicts = [
    'Журналисты уже называют молчание тренера тревожным знаком для команды {club}.',
    'Уклонение от прессы не добавит тренеру доверия ни со стороны трибун, ни со стороны руководства.',
    'Рано или поздно {coach} придётся ответить на вопросы, которые сегодня остались без ответа.',
    'В такой ситуации молчание воспринимается как признание проблем.',
  ];

  static const List<String> scandalHeadlines = [
    'Искры в зале: {coach} наговорил на новые заголовки',
    '{coach} вышел из себя: ответы тренера команды {club} вызвали скандал',
    'Словесная перепалка: {coach} поспорил с журналистами {conference}',
    'Слишком резко: {coach} на пресс-конференции {conference}',
  ];

  static const List<String> scandalLeads = [
    'Пресс-конференция {conference} едва не переросла в скандал: {coach} отвечал резко и не выбирал выражений.',
    'Реплики тренера уже разлетелись по заголовкам: пресса обсуждает эмоции тренера команды {club}.',
  ];

  static const List<String> scandalOpeners = [
    'Тренер команды {club} не скрывал раздражения, и уже через несколько вопросов разговор вышел за рамки этикета.',
    'Журналисты пытались вернуть диалог в деловое русло, но {coach} продолжал отвечать резко.',
    'Пресс-конференция {conference} запомнилась не анализом, а эмоциональными репликами тренера.',
    '{coach} несколько раз повысил голос, и атмосфера в зале стала напряжённой.',
  ];

  static const List<String> scandalVerdicts = [
    'Эмоции тренера станут отдельной темой для критики, и оправдаться будет непросто.',
    'Пресса запомнит этот разговор надолго — и вернёт цитаты тренера при первой же осечке.',
    'Тренеру команды {club} стоило бы быть сдержаннее: лишние слова теперь будут работать против него.',
    'Вместо того чтобы снять напряжение, {coach} только добавил его себе и команде.',
  ];

  static const List<String> defenseHeadlines = [
    'Не всё так однозначно: аргументы в защиту тренера',
    'Время покажет: почему {coach} заслуживает терпения',
    'Критика в адрес тренера не учитывает контекст',
    'У тренера есть план: почему команду {club} нельзя судить только по словам',
  ];

  static const List<String> defenseLeads = [
    'Обвинять тренера в пустых словах легко, но в команде {club} идёт непростая работа, которая требует времени.',
    'Ответы тренера команды {club} стоит оценивать в контексте сезона, а не по отдельным фразам.',
    'У тренера есть видение игры, и торопливые выводы о его работе едва ли справедливы.',
    'Пресса сконцентрировалась на словах, но забыла о том, с каким давлением работает {coach}.',
  ];

  static const List<String> defenseOpeners = [
    'На фоне критики легко забыть, что {coach} принял команду {club} в непростой момент и строит команду шаг за шагом.',
    'Тренер команды {club} не уходит от ответственности, а признаёт проблемы — это уже немало для роста.',
    'Ответы тренера показывают, что он понимает масштаб задачи и не собирается обещать невозможного.',
    'Вместо поиска виноватых {coach} пытается найти решения вместе с игроками, и это важно для команды {club}.',
  ];

  static const List<String> defenseVerdicts = [
    'Работа тренера измерится не одной пресс-конференцией, а тем, как команда {club} будет выглядеть через несколько месяцев.',
    'В критике тренера не хватает терпения: тренеру нужно время, чтобы его идеи дали плоды.',
    'У команды {club} ещё есть шанс доказать, что критика была преждевременной.',
    'Справедливости ради стоит вспомнить и о том, что {coach} уже дал команде {club}.',
  ];

  static const List<String> counterHeadlines = [
    'Не время для эйфории: критика и похвала идут рука об руку для тренера',
    'Успех {club} — не повод расслабляться: мнение скептика',
    'Впереди проверка: тренеру стоит готовиться к более сложным временам',
    'Комплименты подождут: тренеру и команде {club} ещё предстоит пройти главные испытания',
  ];

  static const List<String> counterLeads = [
    'Вокруг команды {club} всё больше комплиментов, но пресса предупреждает: сезон длинный, и всё может измениться.',
    '{coach} заслуженно получает похвалу, но команда {club} ещё не встречалась с настоящими кризисами.',
    'Ответы тренера команды {club} звучат убедительно, однако скептики напоминают о запасе прочности.',
    'Пока команда {club} радует результатом, аналитики уже ищут слабые места, которые могут проявиться позже.',
  ];

  static const List<String> counterOpeners = [
    'Не стоит делать выводы по удачному отрезку: впереди у команды {club} ещё будут проверки.',
    'Комплименты тренеру приятны, но настоящая сила команды проверяется в трудные моменты.',
    'Сейчас команда {club} выглядит убедительно, и всё же прессе есть над чем поразмыслить.',
    'Успех тренера не отменяет вопросов, на которые у команды {club} пока нет ответов.',
  ];

  static const List<String> counterVerdicts = [
    'Похвала быстро забудется, если результат команды {club} ухудшится.',
    'Пресса советует тренеру не расслабляться: впереди главные матчи сезона.',
    'Пока команда {club} идёт уверенно, но дистанция сезона ещё всё изменит.',
    'Скепсис — не отрицание успехов, а трезвый взгляд на перспективу.',
  ];

  static const List<String> promisePositiveLines = [
    'Обещание про {promise} выглядит уже не громкой фразой, а частью работы {club}.',
    'Слова тренера про {promise} нашли подтверждение в игре команды {club}.',
    'Про {promise} журналисты вспомнили не с иронией, а как о реальном плане.',
  ];

  static const List<String> quoteWrappers = [
    '{coach} сказал: «{quote}» — и вернулся к теме подготовки команды {club}.',
    '«{quote}» — эту фразу {coach} повторил дважды.',
    'Ответ тренера звучал так: «{quote}».',
    '«{quote}» — так тренер {club} обозначил свою позицию.',
  ];

  static const List<String> skippedPoorPressureLines = [
    'На фоне разговоров о задаче «{objective}» молчание тренера выглядит особенно красноречиво.',
    'Пресса считает: если тренеру нечего сказать {conference}, у команды {club} накопилось слишком много вопросов.',
    'Пропуск разговора с прессой {conference} контрастирует с давлением, которое растёт вокруг тренера.',
  ];
}

/// Расширенные списки шаблонов, используемые движком прессы.
class PressNewsTextBankExpanded {
  const PressNewsTextBankExpanded._();

  static const List<String> criticalHeadlines = [
    ...PressNewsTextBank.criticalHeadlines,
    ...PressNewsTextBankExtra.criticalHeadlines,
  ];
  static const List<String> criticalLeads = [
    ...PressNewsTextBank.criticalLeads,
    ...PressNewsTextBankExtra.criticalLeads,
  ];
  static const List<String> criticalOpeners = [
    ...PressNewsTextBank.criticalOpeners,
    ...PressNewsTextBankExtra.criticalOpeners,
  ];
  static const List<String> criticalVerdicts = [
    ...PressNewsTextBank.criticalVerdicts,
    ...PressNewsTextBankExtra.criticalVerdicts,
  ];
  static const List<String> promiseCriticalLines = [
    ...PressNewsTextBank.promiseCriticalLines,
    ...PressNewsTextBankExtra.promiseCriticalLines,
  ];
  static const List<String> skepticalHeadlines = [
    ...PressNewsTextBank.skepticalHeadlines,
    ...PressNewsTextBankExtra.skepticalHeadlines,
  ];
  static const List<String> skepticalLeads = [
    ...PressNewsTextBank.skepticalLeads,
    ...PressNewsTextBankExtra.skepticalLeads,
  ];
  static const List<String> skepticalOpeners = [
    ...PressNewsTextBank.skepticalOpeners,
    ...PressNewsTextBankExtra.skepticalOpeners,
  ];
  static const List<String> skepticalVerdicts = [
    ...PressNewsTextBank.skepticalVerdicts,
    ...PressNewsTextBankExtra.skepticalVerdicts,
  ];
  static const List<String> neutralHeadlines = [
    ...PressNewsTextBank.neutralHeadlines,
    ...PressNewsTextBankExtra.neutralHeadlines,
  ];
  static const List<String> neutralLeads = [
    ...PressNewsTextBank.neutralLeads,
    ...PressNewsTextBankExtra.neutralLeads,
  ];
  static const List<String> neutralOpeners = [
    ...PressNewsTextBank.neutralOpeners,
    ...PressNewsTextBankExtra.neutralOpeners,
  ];
  static const List<String> neutralVerdicts = [
    ...PressNewsTextBank.neutralVerdicts,
    ...PressNewsTextBankExtra.neutralVerdicts,
  ];
  static const List<String> positiveHeadlines = [
    ...PressNewsTextBank.positiveHeadlines,
    ...PressNewsTextBankExtra.positiveHeadlines,
  ];
  static const List<String> positiveLeads = [
    ...PressNewsTextBank.positiveLeads,
    ...PressNewsTextBankExtra.positiveLeads,
  ];
  static const List<String> positiveOpeners = [
    ...PressNewsTextBank.positiveOpeners,
    ...PressNewsTextBankExtra.positiveOpeners,
  ];
  static const List<String> positiveVerdicts = [
    ...PressNewsTextBank.positiveVerdicts,
    ...PressNewsTextBankExtra.positiveVerdicts,
  ];
  static const List<String> supportiveHeadlines = [
    ...PressNewsTextBank.supportiveHeadlines,
    ...PressNewsTextBankExtra.supportiveHeadlines,
  ];
  static const List<String> supportiveLeads = [
    ...PressNewsTextBank.supportiveLeads,
    ...PressNewsTextBankExtra.supportiveLeads,
  ];
  static const List<String> supportiveOpeners = [
    ...PressNewsTextBank.supportiveOpeners,
    ...PressNewsTextBankExtra.supportiveOpeners,
  ];
  static const List<String> supportiveVerdicts = [
    ...PressNewsTextBank.supportiveVerdicts,
    ...PressNewsTextBankExtra.supportiveVerdicts,
  ];
  static const List<String> skippedHeadlines = [
    ...PressNewsTextBank.skippedHeadlines,
    ...PressNewsTextBankExtra.skippedHeadlines,
  ];
  static const List<String> skippedLeads = [
    ...PressNewsTextBank.skippedLeads,
    ...PressNewsTextBankExtra.skippedLeads,
  ];
  static const List<String> skippedOpeners = [
    ...PressNewsTextBank.skippedOpeners,
    ...PressNewsTextBankExtra.skippedOpeners,
  ];
  static const List<String> skippedVerdicts = [
    ...PressNewsTextBank.skippedVerdicts,
    ...PressNewsTextBankExtra.skippedVerdicts,
  ];
  static const List<String> scandalHeadlines = [
    ...PressNewsTextBank.scandalHeadlines,
    ...PressNewsTextBankExtra.scandalHeadlines,
  ];
  static const List<String> scandalLeads = [
    ...PressNewsTextBank.scandalLeads,
    ...PressNewsTextBankExtra.scandalLeads,
  ];
  static const List<String> scandalOpeners = [
    ...PressNewsTextBank.scandalOpeners,
    ...PressNewsTextBankExtra.scandalOpeners,
  ];
  static const List<String> scandalVerdicts = [
    ...PressNewsTextBank.scandalVerdicts,
    ...PressNewsTextBankExtra.scandalVerdicts,
  ];
  static const List<String> defenseHeadlines = [
    ...PressNewsTextBank.defenseHeadlines,
    ...PressNewsTextBankExtra.defenseHeadlines,
  ];
  static const List<String> defenseLeads = [
    ...PressNewsTextBank.defenseLeads,
    ...PressNewsTextBankExtra.defenseLeads,
  ];
  static const List<String> defenseOpeners = [
    ...PressNewsTextBank.defenseOpeners,
    ...PressNewsTextBankExtra.defenseOpeners,
  ];
  static const List<String> defenseVerdicts = [
    ...PressNewsTextBank.defenseVerdicts,
    ...PressNewsTextBankExtra.defenseVerdicts,
  ];
  static const List<String> counterHeadlines = [
    ...PressNewsTextBank.counterHeadlines,
    ...PressNewsTextBankExtra.counterHeadlines,
  ];
  static const List<String> counterLeads = [
    ...PressNewsTextBank.counterLeads,
    ...PressNewsTextBankExtra.counterLeads,
  ];
  static const List<String> counterOpeners = [
    ...PressNewsTextBank.counterOpeners,
    ...PressNewsTextBankExtra.counterOpeners,
  ];
  static const List<String> counterVerdicts = [
    ...PressNewsTextBank.counterVerdicts,
    ...PressNewsTextBankExtra.counterVerdicts,
  ];
  static const List<String> promisePositiveLines = [
    ...PressNewsTextBank.promisePositiveLines,
    ...PressNewsTextBankExtra.promisePositiveLines,
  ];
  static const List<String> quoteWrappers = [
    ...PressNewsTextBank.quoteWrappers,
    ...PressNewsTextBankExtra.quoteWrappers,
  ];
  static const List<String> skippedPoorPressureLines = [
    ...PressNewsTextBank.skippedPoorPressureLines,
    ...PressNewsTextBankExtra.skippedPoorPressureLines,
  ];
}
