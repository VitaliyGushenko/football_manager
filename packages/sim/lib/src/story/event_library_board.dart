import 'story_models.dart';

/// Свободные события: совет, болельщики, трансферы, медиа, дерби, турниры
/// и наследие. Часть библиотеки событий «Живого мира».
const List<EventTemplateDef> boardEventTemplates = <EventTemplateDef>[
  // ─────────────────────────── СОВЕТ ДИРЕКТОРОВ ───────────────────────────
  EventTemplateDef(
    id: 'board_transfer_policy',
    category: 'board',
    delivery: StoryDelivery.decision,
    requires: 'board_low & matches_10',
    weight: 1.1,
    cooldownDays: 30,
    priority: 2,
    title: 'Совет недоволен трансферной политикой',
    body: 'На заседании совета прозвучала критика: {boardMood}. '
        'Членов совета интересует, как клуб будет усиливаться дальше.',
    choices: [
      StoryChoiceDef(
        id: 'explain',
        label: 'Объяснить стратегию',
        description: 'Спокойно изложить план развития состава.',
        reaction: 'Совет внимательно выслушал и согласился подождать результатов.',
        effects: [
          StoryEffect(StoryEffectKind.board, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'promise',
        label: 'Пообещать усиление',
        description: 'Заверить совет, что зимой команда получит новичков.',
        reaction: 'Члены совета кивнули, но теперь будут следить за исполнением обещания.',
        effects: [
          StoryEffect(StoryEffectKind.board, 4),
          StoryEffect(StoryEffectKind.media, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'push_back',
        label: 'Возразить публично',
        description: 'Заявить, что команда сильнее, чем кажется.',
        reaction: 'Пресса с удовольствием подхватила вашу уверенность, а совет насторожился.',
        effects: [
          StoryEffect(StoryEffectKind.board, -3),
          StoryEffect(StoryEffectKind.media, 4),
          StoryEffect(StoryEffectKind.fans, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'board_budget_cut',
    category: 'board',
    delivery: StoryDelivery.decision,
    requires: 'budget_low & matches_10',
    weight: 1.0,
    cooldownDays: 40,
    priority: 2,
    title: 'Бюджет пришлось урезать',
    body: 'Финансы клуба оставляют желать лучшего. Совет предлагает сократить расходы '
        'и временно заморозить трансферные траты.',
    choices: [
      StoryChoiceDef(
        id: 'accept',
        label: 'Принять экономию',
        description: 'Считать каждую копейку до конца сезона.',
        reaction: 'Бухгалтерия довольно кивает, а в раздевалке слышен ропот.',
        effects: [
          StoryEffect(StoryEffectKind.board, 2),
          StoryEffect(StoryEffectKind.morale, -2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'argue',
        label: 'Отстоять бюджет',
        description: 'Доказать совету, что без инвестиций не будет результата.',
        reaction: 'Совет остался при своём, но вы хотя бы попытались.',
        effects: [
          StoryEffect(StoryEffectKind.board, -3),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'board_bonus_request',
    category: 'board',
    delivery: StoryDelivery.decision,
    requires: 'top_half & matches_15',
    weight: 0.9,
    cooldownDays: 50,
    priority: 1,
    title: 'Премия за еврокубки',
    body: 'Команда идёт в верхней половине таблицы. Совет готов обсудить премию за высокое место, '
        'если вы готовы пообещать еврокубки по итогам сезона.',
    choices: [
      StoryChoiceDef(
        id: 'ask',
        label: 'Попросить бонус',
        description: 'Дополнительные средства на усиление.',
        reaction: 'Совет согласился выделить средства, но ждёт от вас еврокубков.',
        effects: [
          StoryEffect(StoryEffectKind.budget, 2000000),
          StoryEffect(StoryEffectKind.board, -2),
        ],
      ),
      StoryChoiceDef(
        id: 'decline',
        label: 'Обойтись без авансов',
        description: 'Сначала результат, потом премии.',
        reaction: 'Совет оценил скромность и уверенность в команде.',
        effects: [
          StoryEffect(StoryEffectKind.board, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'board_youth_demand',
    category: 'board',
    delivery: StoryDelivery.decision,
    requires: 'board_high & matches_10',
    weight: 0.9,
    cooldownDays: 45,
    priority: 1,
    title: 'Ставка на молодёжь',
    body: 'Совет предлагает чаще давать игровое время молодым футболистам. '
        'Это должно снизить расходы и зажечь новых любимцев трибун.',
    choices: [
      StoryChoiceDef(
        id: 'give_chance',
        label: 'Дать шанс молодым',
        description: 'Пообещать больше минут воспитанникам.',
        reaction: 'Трибуны и совет одобряют курс на своих воспитанников.',
        effects: [
          StoryEffect(StoryEffectKind.board, 2),
          StoryEffect(StoryEffectKind.fans, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'results_first',
        label: 'Сначала результат',
        description: 'Играть сильнейшими здесь и сейчас.',
        reaction: 'Совет принял вашу позицию без энтузиазма.',
        effects: [
          StoryEffect(StoryEffectKind.board, -1),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'news_board_backing',
    category: 'media',
    delivery: StoryDelivery.news,
    requires: 'board_high & win_streak_2',
    weight: 1.0,
    cooldownDays: 20,
    title: 'Совет публично поддержал тренера',
    body: 'После серии побед совет директоров выступил с заявлением: '
        '{coach} пользуется полным доверием руководства клуба.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
      StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
    ],
    outletId: 'club',
  ),
  // ─────────────────────────── БОЛЕЛЬЩИКИ ───────────────────────────
  EventTemplateDef(
    id: 'fans_open_training',
    category: 'fans',
    delivery: StoryDelivery.decision,
    requires: 'matches_5',
    weight: 1.0,
    cooldownDays: 40,
    priority: 1,
    title: 'Открытая тренировка',
    body: 'Фанаты просят провести открытую тренировку и пообщаться с командой. '
        'Болельщики хотят увидеть игроков вживую.',
    choices: [
      StoryChoiceDef(
        id: 'open',
        label: 'Провести открытую тренировку',
        description: 'Пригласить фанатов на базу.',
        reaction: 'Трибуны были в восторге: дети получили автографы, а игроки — заряд эмоций.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 5),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
          StoryEffect(StoryEffectKind.budget, -100000),
        ],
        followUpChainId: 'fan_dialogue',
      ),
      StoryChoiceDef(
        id: 'closed',
        label: 'Закрытая тренировка',
        description: 'Сейчас не до публичных мероприятий.',
        reaction: 'Фанаты расстроились: «Мы что, не часть клуба?»',
        effects: [
          StoryEffect(StoryEffectKind.fans, -2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'fans_tifo_request',
    category: 'fans',
    delivery: StoryDelivery.decision,
    requires: 'matches_5 & !fans_low',
    weight: 0.9,
    cooldownDays: 40,
    priority: 1,
    title: 'Фанаты готовят тифо',
    body: 'Лидеры трибун предлагают устроить красочное шоу на ближайшем домашнем матче. '
        'Клуб может помочь с материалами и согласованиями.',
    choices: [
      StoryChoiceDef(
        id: 'support',
        label: 'Поддержать инициативу',
        description: 'Оплатить материалы и помочь с организацией.',
        reaction: 'Трибуны обещают незабываемое зрелище.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 4),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
          StoryEffect(StoryEffectKind.budget, -150000),
        ],
      ),
      StoryChoiceDef(
        id: 'decline',
        label: 'Вежливо отказать',
        description: 'Ограничиться словами поддержки.',
        reaction: 'Фанаты надеются справиться своими силами.',
        effects: [],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'fans_ultras_pressure',
    category: 'fans',
    delivery: StoryDelivery.decision,
    requires: 'fans_low & matches_5',
    weight: 1.2,
    cooldownDays: 25,
    priority: 2,
    title: 'Трибуны недовольны',
    body: 'На последних матчах фанаты всё громче выражают недовольство. '
        'Лидеры группировок просят встречи с тренером.',
    choices: [
      StoryChoiceDef(
        id: 'meet',
        label: 'Встретиться с фанатами',
        description: 'Выслушать претензии и объяснить ситуацию.',
        reaction: 'Разговор был непростым, но фанаты оценили открытость.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 4),
          StoryEffect(StoryEffectKind.media, -2),
        ],
      ),
      StoryChoiceDef(
        id: 'silent',
        label: 'Игнорировать',
        description: 'Пусть высказываются, пока команда не начнёт побеждать.',
        reaction: 'На следующем матче трибуны встретили команду свистом.',
        effects: [
          StoryEffect(StoryEffectKind.fans, -3),
          StoryEffect(StoryEffectKind.media, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'harsh',
        label: 'Призвать к порядку',
        description: 'Через клубную пресс-службу попросить фанатов о терпении.',
        reaction: 'Заявление прозвучало жёстко и вызвало новую волну споров.',
        effects: [
          StoryEffect(StoryEffectKind.fans, -2),
          StoryEffect(StoryEffectKind.board, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'news_fans_support',
    category: 'media',
    delivery: StoryDelivery.news,
    requires: 'fans_high & win_streak_2',
    weight: 1.0,
    cooldownDays: 18,
    title: 'Трибуны поют команде славу',
    body: 'После ярких побед атмосфера на домашнем стадионе стала особенной: '
        'болельщики поддерживают команду от первой до последней минуты.',
    effects: [
      StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
      StoryEffect(StoryEffectKind.board, 1),
    ],
    outletId: 'fan_voice',
  ),
  // ─────────────────────────── ТРАНСФЕРЫ И АГЕНТЫ ───────────────────────────
  EventTemplateDef(
    id: 'agent_demands_raise',
    category: 'transfer',
    delivery: StoryDelivery.decision,
    requires: 'has_star & matches_10',
    actorKey: 'star',
    weight: 1.1,
    cooldownDays: 45,
    priority: 2,
    title: 'Агент {player} требует повышения',
    body: 'Агент {player} пришёл с предложением пересмотреть условия личного контракта. '
        'По его словам, зарплата звезды не соответствует её роли в команде.',
    choices: [
      StoryChoiceDef(
        id: 'raise',
        label: 'Повысить зарплату',
        description: 'Пойти навстречу и переписать контракт.',
        reaction: '{player} доволен: теперь его мотивация на пике.',
        effects: [
          StoryEffect(StoryEffectKind.budget, -1000000),
          StoryEffect(StoryEffectKind.morale, 4),
          StoryEffect(StoryEffectKind.trust, 6),
        ],
      ),
      StoryChoiceDef(
        id: 'refuse',
        label: 'Отказать',
        description: 'Контракт действует — обсуждать нечего.',
        reaction: 'Агент сухо попрощался: «Мы вернёмся к этому разговору».',
        effects: [
          StoryEffect(StoryEffectKind.trust, -6),
          StoryEffect(StoryEffectKind.morale, -3),
        ],
        followUpChainId: 'agent_pressure',
      ),
      StoryChoiceDef(
        id: 'bonus',
        label: 'Предложить бонусы за результат',
        description: 'Привязать доход к голам и победам.',
        reaction: 'Агент взял паузу, чтобы изучить предложение.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 3),
          StoryEffect(StoryEffectKind.morale, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'star_wants_big_club',
    category: 'transfer',
    delivery: StoryDelivery.decision,
    requires: 'has_transfer_interest & matches_10',
    actorKey: 'starTransfer',
    weight: 1.1,
    cooldownDays: 35,
    priority: 2,
    title: '{player} хочет попробовать силы выше',
    body: 'Агент {player} намекает: интерес от более амбициозного клуба — реальный. '
        'Игрок ждёт, что вы скажете о будущем.',
    choices: [
      StoryChoiceDef(
        id: 'keep',
        label: 'Убедить остаться',
        description: 'Пообещать лидерскую роль и борьбу за трофеи.',
        reaction: '{player} согласился подождать до конца сезона.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 5),
          StoryEffect(StoryEffectKind.morale, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'price',
        label: 'Назначить цену',
        description: 'Пусть уходят, но только за достойную сумму.',
        reaction: 'Совет одобрил прагматичный подход.',
        effects: [
          StoryEffect(StoryEffectKind.board, 2),
          StoryEffect(StoryEffectKind.trust, -4),
        ],
      ),
      StoryChoiceDef(
        id: 'new_contract',
        label: 'Предложить новый контракт',
        description: 'Попытаться закрепить игрока надолго.',
        reaction: '{player} задумался: предложение звучит серьёзно.',
        effects: [
          StoryEffect(StoryEffectKind.budget, -600000),
          StoryEffect(StoryEffectKind.trust, 7),
          StoryEffect(StoryEffectKind.morale, 3),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'free_agent_veteran',
    category: 'transfer',
    delivery: StoryDelivery.decision,
    requires: 'window_open & matches_5',
    weight: 0.9,
    cooldownDays: 50,
    priority: 1,
    title: 'Свободный агент-ветеран',
    body: 'На рынке появился опытный свободный агент. Он готов присоединиться к команде '
        'за скромные деньги и стать наставником для молодёжи.',
    choices: [
      StoryChoiceDef(
        id: 'sign',
        label: 'Подписать ветерана',
        description: 'Опыт и харизма пригодятся раздевалке.',
        reaction: 'Ветеран подписал контракт и сразу стал душой коллектива.',
        effects: [
          StoryEffect(StoryEffectKind.budget, -500000),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
          StoryEffect(StoryEffectKind.fans, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'pass',
        label: 'Отказаться',
        description: 'Ставка на уже имеющихся игроков.',
        reaction: 'Агент ветерана продолжает поиски нового клуба.',
        effects: [],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'agent_offers_client',
    category: 'transfer',
    delivery: StoryDelivery.decision,
    requires: 'window_open & matches_10',
    weight: 0.8,
    cooldownDays: 45,
    priority: 1,
    title: 'Агент предлагает клиента',
    body: 'Известный агент предлагает рассмотреть полузащитника из-за границы. '
        'Сумма трансфера выглядит разумной.',
    choices: [
      StoryChoiceDef(
        id: 'consider',
        label: 'Запросить досье',
        description: 'Пусть скауты изучат игрока.',
        reaction: 'Скауты получили новое задание и обещали отчёт через неделю.',
        effects: [
          StoryEffect(StoryEffectKind.reputation, 1),
        ],
      ),
      StoryChoiceDef(
        id: 'decline',
        label: 'Отказаться',
        description: 'Сейчас в команде и так есть кем играть.',
        reaction: 'Агент развёл руками: «Ваше право».',
        effects: [],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'news_transfer_interest',
    category: 'media',
    delivery: StoryDelivery.news,
    requires: 'has_transfer_rumor',
    actorKey: 'starTransfer',
    weight: 1.0,
    cooldownDays: 20,
    title: 'Гранд интересуется {player}',
    body: 'Инсайдеры сообщают: {player} попал в шорт-лист одного из сильнейших клубов. '
        'Сумма возможного трансфера может стать рекордной для клуба.',
    isRumor: true,
    tone: 'hype',
    importance: 2,
    effects: [
      StoryEffect(StoryEffectKind.media, 2),
    ],
    outletId: 'transfer_radar',
  ),
  EventTemplateDef(
    id: 'news_window_active',
    category: 'transfer',
    delivery: StoryDelivery.news,
    requires: 'window_open & matches_5',
    weight: 1.2,
    cooldownDays: 10,
    title: 'Трансферное окно набирает обороты',
    body: 'Клубы активно работают на рынке. Эксперты напоминают: до закрытия окна '
        'осталось не так много времени.',
    effects: [],
    outletId: 'transfer_radar',
  ),
  // ─────────────────────────── МЕДИА ───────────────────────────
  EventTemplateDef(
    id: 'journalist_investigation',
    category: 'media',
    delivery: StoryDelivery.decision,
    requires: 'media_pressure_high',
    weight: 1.2,
    cooldownDays: 30,
    priority: 2,
    title: 'Журналист нашёл инсайд',
    body: 'Издание готовит материал о внутренних проблемах в клубе. '
        'У вас есть шанс отреагировать до публикации.',
    choices: [
      StoryChoiceDef(
        id: 'deny',
        label: 'Опровергнуть',
        description: 'Заявить, что всё это домыслы.',
        reaction: 'Опровержение прозвучало уверенно, но журналист явно не сдался.',
        effects: [
          StoryEffect(StoryEffectKind.media, 3),
          StoryEffect(StoryEffectKind.board, 1),
        ],
      ),
      StoryChoiceDef(
        id: 'admit',
        label: 'Признать трудности',
        description: 'Честно сказать, что команда переживает не лучшие времена.',
        reaction: 'Честность оценили болельщики, но пресса почувствовала слабость.',
        effects: [
          StoryEffect(StoryEffectKind.media, -3),
          StoryEffect(StoryEffectKind.fans, 2),
          StoryEffect(StoryEffectKind.board, -1),
        ],
      ),
      StoryChoiceDef(
        id: 'silence',
        label: 'Промолчать',
        description: 'Не давать повода для новых заголовков.',
        reaction: 'Тишина лишь подогрела интерес: материал всё равно вышел.',
        effects: [
          StoryEffect(StoryEffectKind.media, 4),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'expert_criticism',
    category: 'media',
    delivery: StoryDelivery.decision,
    requires: 'loss_streak_2',
    weight: 1.0,
    cooldownDays: 28,
    priority: 1,
    title: 'Эксперт раскритиковал игру команды',
    body: 'Известный аналитик в эфире разобрал поражения {club} и назвал игру команды '
        '«предсказуемой и робкой».',
    choices: [
      StoryChoiceDef(
        id: 'respond',
        label: 'Ответить в эфире',
        description: 'Защитить свой стиль и свою команду.',
        reaction: 'Ваш ответ разошёлся по спортивным лентам — болельщикам понравилась стойкость.',
        effects: [
          StoryEffect(StoryEffectKind.media, 3),
          StoryEffect(StoryEffectKind.fans, 2),
          StoryEffect(StoryEffectKind.morale, 1, target: 'squad'),
        ],
        followUpChainId: 'media_feud',
      ),
      StoryChoiceDef(
        id: 'agree',
        label: 'Согласиться и работать',
        description: 'Признать критику и исправлять ошибки.',
        reaction: 'Эксперт оценил скромность, но пресса сочла ответ скучным.',
        effects: [
          StoryEffect(StoryEffectKind.form, 2, target: 'squad'),
          StoryEffect(StoryEffectKind.media, -1),
        ],
      ),
      StoryChoiceDef(
        id: 'no_comment',
        label: 'Не обращать внимания',
        description: 'Слова не помогут набрать очки.',
        reaction: 'Вы промолчали, сосредоточившись на тренировках.',
        effects: [],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'captain_interview',
    category: 'media',
    delivery: StoryDelivery.decision,
    requires: 'has_captain & matches_5',
    actorKey: 'captain',
    weight: 0.9,
    cooldownDays: 35,
    priority: 1,
    title: 'Капитан просит слова',
    body: 'Капитан {player} хочет выступить с интервью перед болельщиками. '
        'Он уверен, что команде нужна публичная поддержка.',
    choices: [
      StoryChoiceDef(
        id: 'allow',
        label: 'Разрешить интервью',
        description: 'Пусть капитан говорит от лица команды.',
        reaction: 'Слова капитана вдохновили трибуны и подняли дух раздевалки.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 3),
          StoryEffect(StoryEffectKind.media, 2),
          StoryEffect(StoryEffectKind.trust, 4),
        ],
      ),
      StoryChoiceDef(
        id: 'deny',
        label: 'Отложить',
        description: 'Сейчас не лучшее время для публичных заявлений.',
        reaction: 'Капитан был явно разочарован.',
        effects: [
          StoryEffect(StoryEffectKind.trust, -4),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'news_media_praise',
    category: 'media',
    delivery: StoryDelivery.news,
    requires: 'win_streak_2',
    weight: 1.0,
    cooldownDays: 16,
    title: 'Пресса хвалит команду {coach}',
    body: 'Обозреватели единодушны: {club} набрал отличный ход, '
        'а тренерский штаб угадал с тактикой и составом.',
    effects: [
      StoryEffect(StoryEffectKind.media, -2),
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'football_herald',
  ),
  // ─────────────────────────── ДЕРБИ И ТУРНИРЫ ───────────────────────────
  EventTemplateDef(
    id: 'derby_rival_jab',
    category: 'derby',
    delivery: StoryDelivery.decision,
    requires: 'derby_week & derby_next',
    weight: 1.5,
    cooldownDays: 14,
    priority: 2,
    title: 'Тренер соперника сделал выпад',
    body: 'Наставник {opponent} в эфире заявил, что {club} «переоценивают себя». '
        'Пресса ждёт ответа от вас.',
    choices: [
      StoryChoiceDef(
        id: 'hit_back',
        label: 'Ответить в том же тоне',
        description: 'Показать, что команда не боится словесной войны.',
        reaction: 'Перепалка попала в заголовки, а болельщики уже предвкушают дерби.',
        effects: [
          StoryEffect(StoryEffectKind.media, 4),
          StoryEffect(StoryEffectKind.fans, 3),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'calm',
        label: 'Ответить спокойно',
        description: 'Пожелать сопернику удачи и вернуться к работе.',
        reaction: 'Ваша выдержка понравилась прессе.',
        effects: [
          StoryEffect(StoryEffectKind.media, -1),
          StoryEffect(StoryEffectKind.form, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'quiet',
        label: 'Оставить без внимания',
        description: 'Пусть за соперника говорят результаты.',
        reaction: 'Команда сохранила концентрацию на подготовке.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 1),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'cup_rotation',
    category: 'competition',
    delivery: StoryDelivery.decision,
    requires: 'matches_5',
    weight: 0.8,
    cooldownDays: 40,
    priority: 1,
    title: 'Кубковый матч: ротация?',
    body: 'Впереди кубковая встреча. Часть игроков основы устала, '
        'а молодёжь рвётся доказать право на место в составе.',
    choices: [
      StoryChoiceDef(
        id: 'rotate',
        label: 'Ротация состава',
        description: 'Дать шанс резервистам и молодёжи.',
        reaction: 'Резервисты вышли на кубковый матч с горящими глазами.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 4, target: 'squad'),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'strongest',
        label: 'Сильнейший состав',
        description: 'Кубок тоже турнир, где нужны победы.',
        reaction: 'Команда выйдет на матч в сильнейшем составе.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 2),
          StoryEffect(StoryEffectKind.fitness, -2, target: 'squad'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'title_decider_prep',
    category: 'competition',
    delivery: StoryDelivery.decision,
    requires: 'title_contender & match_soon',
    weight: 1.2,
    cooldownDays: 25,
    priority: 2,
    title: 'Решающий матч на носу',
    body: 'Болельщики и пресса уже называют следующий матч «решающим». '
        'Как команда подойдёт к этой встрече?',
    choices: [
      StoryChoiceDef(
        id: 'maximum',
        label: 'Максимум концентрации',
        description: 'Провести усиленную подготовку и разобрать соперника.',
        reaction: 'На базе царит рабочая атмосфера: каждая деталь отработана.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
          StoryEffect(StoryEffectKind.form, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'normal',
        label: 'Обычный режим',
        description: 'Не нагнетать лишнего — это просто игра.',
        reaction: 'Команда сохраняет спокойствие.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 2, target: 'squad'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'news_euro_night',
    category: 'competition',
    delivery: StoryDelivery.news,
    requires: 'top_half & matches_10',
    weight: 0.9,
    cooldownDays: 25,
    title: 'Еврокубковая лихорадка',
    body: 'Эксперты уже рассуждают о шансах {club} попасть в еврокубки. '
        'Каждый следующий матч может стать ключевым.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'world_football',
  ),
  EventTemplateDef(
    id: 'news_derby_atmosphere',
    category: 'derby',
    delivery: StoryDelivery.news,
    requires: 'derby_week & derby_next',
    weight: 1.4,
    cooldownDays: 12,
    title: 'Город живёт дерби',
    body: 'Улицы города окрашены в клубные цвета: до дерби с {opponent} остались считанные дни. '
        'Билеты давно раскуплены.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
      StoryEffect(StoryEffectKind.media, 2),
    ],
    outletId: 'regional_courier',
  ),
  EventTemplateDef(
    id: 'news_stadium_project',
    category: 'club',
    delivery: StoryDelivery.news,
    requires: 'matches_15 & board_high',
    weight: 0.8,
    cooldownDays: 45,
    title: 'Клуб объявил о развитии инфраструктуры',
    body: 'Руководство {club} представило план модернизации базы и стадиона. '
        'Болельщики довольны амбициями клуба.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 3),
      StoryEffect(StoryEffectKind.board, 1),
    ],
    outletId: 'club',
  ),
  EventTemplateDef(
    id: 'news_recovery_update',
    category: 'medical',
    delivery: StoryDelivery.news,
    requires: 'injuries_any',
    weight: 1.0,
    cooldownDays: 20,
    title: 'Медштаб: восстановление идёт по плану',
    body: 'Врачи {club} сообщают: травмированные игроки работают по индивидуальным программам '
        'и постепенно возвращаются в общую группу.',
    effects: [
      StoryEffect(StoryEffectKind.morale, 1, target: 'squad'),
    ],
    outletId: 'club',
  ),
  EventTemplateDef(
    id: 'news_autumn_slog',
    category: 'competition',
    delivery: StoryDelivery.news,
    requires: 'matches_10 & window_closed',
    weight: 0.9,
    cooldownDays: 30,
    title: 'Плотный календарь: играем без пауз',
    body: 'Чемпионат, кубок и еврокубки требуют от команд максимальной глубины состава. '
        '{coach} отмечает: ротация неизбежна.',
    effects: [],
    outletId: 'match_center',
  ),
  EventTemplateDef(
    id: 'news_unbeaten_streak',
    category: 'media',
    delivery: StoryDelivery.news,
    requires: 'unbeaten_3',
    weight: 1.0,
    cooldownDays: 18,
    title: '{club} не проигрывает в серии матчей',
    body: 'Команда продлила беспроигрышную серию. В прессе всё чаще звучит фамилия {coach}.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
      StoryEffect(StoryEffectKind.media, -2),
    ],
    outletId: 'match_center',
  ),
  // ─────────────────────────── НАСЛЕДИЕ ───────────────────────────
  EventTemplateDef(
    id: 'milestone_ceremony',
    category: 'legacy',
    delivery: StoryDelivery.decision,
    requires: 'has_milestone',
    actorKey: 'milestone',
    weight: 1.2,
    cooldownDays: 30,
    priority: 2,
    title: 'Юбилей {player}',
    body: '{player} приближается к круглой дате: {milestone}. '
        'Клуб может устроить торжественное чествование на стадионе.',
    choices: [
      StoryChoiceDef(
        id: 'celebrate',
        label: 'Провести церемонию',
        description: 'Чествование перед болельщиками.',
        reaction: 'Трибуны устроили овацию, а {player} едва сдерживал эмоции.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 4),
          StoryEffect(StoryEffectKind.morale, 5),
          StoryEffect(StoryEffectKind.trust, 5),
        ],
      ),
      StoryChoiceDef(
        id: 'modest',
        label: 'Скромно поздравить в раздевалке',
        description: 'Без пафоса, тёплые слова при всех.',
        reaction: '{player} был тронут вниманием команды.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 3),
          StoryEffect(StoryEffectKind.trust, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'record_chase',
    category: 'legacy',
    delivery: StoryDelivery.decision,
    requires: 'has_star & matches_15',
    actorKey: 'star',
    weight: 0.8,
    cooldownDays: 50,
    priority: 1,
    title: 'Рекорд клуба близко',
    body: '{player} подбирается к клубному рекорду результативности. '
        'Пресса уже подсчитывает, сколько мячей осталось до исторической отметки.',
    choices: [
      StoryChoiceDef(
        id: 'support',
        label: 'Поддержать снайпера',
        description: 'Позволить игроку чаще брать игру на себя.',
        reaction: '{player} благодарен за доверие.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 3),
          StoryEffect(StoryEffectKind.trust, 3),
          StoryEffect(StoryEffectKind.form, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'team',
        label: 'Всё в интересах команды',
        description: 'Рекорды придут вместе с победами.',
        reaction: 'Команда восприняла тезис правильно.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
        ],
      ),
    ],
  ),
];
