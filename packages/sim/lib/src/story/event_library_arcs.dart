import 'story_models.dart';

/// Биты сюжетных арок: новости и решения, которые Режиссёр запускает
/// на стадиях арок (не выбираются как свободные события).
const List<EventTemplateDef> arcEventTemplates = <EventTemplateDef>[
  // ─────────────── Вундеркинд ───────────────
  EventTemplateDef(
    id: 'wonderkid_rumor',
    category: 'academy',
    delivery: StoryDelivery.news,
    actorKey: 'prospect',
    cooldownDays: 0,
    title: 'Академия готовит сенсацию',
    body: 'В клубной академии растёт {player}. Специалисты говорят о нём как о будущем основы.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'club',
  ),
  EventTemplateDef(
    id: 'wonderkid_debut',
    category: 'academy',
    delivery: StoryDelivery.decision,
    actorKey: 'prospect',
    cooldownDays: 0,
    priority: 2,
    title: 'Дебют {player}?',
    body: '{player} тренируется с основой и готов к первому матчу. '
        'Тренерский штаб решает, как дать молодому таланту шанс.',
    choices: [
      StoryChoiceDef(
        id: 'start',
        label: 'Доверить место в старте',
        description: 'Смелое решение — сразу в бой.',
        reaction: '{player} вышел в старте и не подвёл: трибуны запомнили дебют.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 8),
          StoryEffect(StoryEffectKind.morale, 8),
          StoryEffect(StoryEffectKind.fans, 4),
          StoryEffect(StoryEffectKind.form, 4),
        ],
      ),
      StoryChoiceDef(
        id: 'cup',
        label: 'Дать шанс в кубке',
        description: 'Постепенное введение в состав.',
        reaction: '{player} дебютировал в кубковом матче и выглядел достойно.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 4),
          StoryEffect(StoryEffectKind.morale, 4),
          StoryEffect(StoryEffectKind.fans, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'wait',
        label: 'Оставить в академии',
        description: 'Сначала пусть докажет в молодёжке.',
        reaction: '{player} был расстроен, но тренеры академии поддержали ваше решение.',
        effects: [
          StoryEffect(StoryEffectKind.morale, -3),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'wonderkid_interest',
    category: 'academy',
    delivery: StoryDelivery.decision,
    actorKey: 'prospect',
    cooldownDays: 0,
    priority: 2,
    title: 'Гранд интересуется {player}',
    body: 'За {player} готовы заплатить серьёзные деньги уже сейчас. '
        'Совет и агент ждут вашего решения.',
    choices: [
      StoryChoiceDef(
        id: 'keep',
        label: 'Отклонить предложение',
        description: 'Воспитанник остаётся и получит больше минут.',
        reaction: '{player} вдохновлён: «Я хочу стать легендой этого клуба».',
        effects: [
          StoryEffect(StoryEffectKind.trust, 8),
          StoryEffect(StoryEffectKind.morale, 6),
          StoryEffect(StoryEffectKind.fans, 4),
        ],
      ),
      StoryChoiceDef(
        id: 'price',
        label: 'Назначить цену',
        description: 'Пусть гранд думает, а вы посмотрите на предложение.',
        reaction: 'Совет одобрил жёсткую позицию.',
        effects: [
          StoryEffect(StoryEffectKind.board, 2),
          StoryEffect(StoryEffectKind.trust, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'sell',
        label: 'Продать за большие деньги',
        description: 'Деньги помогут построить команду.',
        reaction: 'Трансфер оформлен. Трибуны в ярости, а совет доволен.',
        effects: [
          StoryEffect(StoryEffectKind.budget, 8000000),
          StoryEffect(StoryEffectKind.fans, -5),
          StoryEffect(StoryEffectKind.trust, -8),
          StoryEffect(StoryEffectKind.board, 3),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'wonderkid_finale',
    category: 'academy',
    delivery: StoryDelivery.news,
    actorKey: 'prospect',
    cooldownDays: 0,
    title: 'Судьба {player} определена',
    body: 'История вокруг юного таланта получила своё продолжение. '
        'Пресса подводит итоги: клуб сделал свою ставку.',
    effects: [],
    outletId: 'club',
  ),

  // ─────────────── Недовольная звезда ───────────────
  EventTemplateDef(
    id: 'unhappy_talk',
    category: 'squad',
    delivery: StoryDelivery.decision,
    actorKey: 'unhappy',
    cooldownDays: 0,
    priority: 2,
    title: 'Разговор с {player}',
    body: '{player} недоволен своим положением и просит определённости. '
        'В раздевалке внимательно следят за этим разговором.',
    choices: [
      StoryChoiceDef(
        id: 'promise',
        label: 'Пообещать роль в основе',
        description: 'Дать игроку гарантии игрового времени.',
        reaction: '{player} поверил вам и с новыми силами вышел на тренировку.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 8),
          StoryEffect(StoryEffectKind.morale, 6),
          StoryEffect(StoryEffectKind.goalProgress, 15),
        ],
      ),
      StoryChoiceDef(
        id: 'compete',
        label: 'Предложить честную конкуренцию',
        description: 'Место в составе нужно заслужить.',
        reaction: '{player} принял вызов, но предупредил: «Я не собираюсь сидеть на лавке».',
        effects: [
          StoryEffect(StoryEffectKind.trust, 2),
          StoryEffect(StoryEffectKind.form, 5),
        ],
      ),
      StoryChoiceDef(
        id: 'let_go',
        label: 'Отпустить, если найдёт клуб',
        description: 'Не держать игрока против воли.',
        reaction: 'Агент игрока немедленно начал обзвон клубов.',
        effects: [
          StoryEffect(StoryEffectKind.trust, -4),
          StoryEffect(StoryEffectKind.morale, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'unhappy_ultimatum',
    category: 'squad',
    delivery: StoryDelivery.decision,
    actorKey: 'unhappy',
    cooldownDays: 0,
    priority: 2,
    title: '{player}: последнее предупреждение',
    body: 'Терпение {player} на исходе. Игрок требует либо места в составе, '
        'либо трансфера — иначе готов публично попросить об уходе.',
    choices: [
      StoryChoiceDef(
        id: 'transfer_list',
        label: 'Выставить на трансфер',
        description: 'Хватит терпеть недовольство.',
        reaction: 'Игрок выставлен на трансфер. Совет вздохнул спокойнее, трибуны — нет.',
        effects: [
          StoryEffect(StoryEffectKind.board, 2),
          StoryEffect(StoryEffectKind.fans, -3),
          StoryEffect(StoryEffectKind.trust, -8),
        ],
      ),
      StoryChoiceDef(
        id: 'persuade',
        label: 'Уговорить подождать до конца сезона',
        description: 'Пообещать разговор летом.',
        reaction: '{player} согласился доиграть сезон, но осадок остался.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 3),
          StoryEffect(StoryEffectKind.morale, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'role',
        label: 'Дать ключевую роль',
        description: 'Построить игру вокруг недовольной звезды.',
        reaction: 'Игрок почувствовал себя нужным и вернулся в общую группу.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 5),
          StoryEffect(StoryEffectKind.trust, 6),
          StoryEffect(StoryEffectKind.form, 4),
        ],
      ),
    ],
  ),

  // ─────────────── Эпопея с контрактом ───────────────
  EventTemplateDef(
    id: 'contract_agent',
    category: 'transfer',
    delivery: StoryDelivery.decision,
    actorKey: 'contract',
    cooldownDays: 0,
    priority: 2,
    title: 'Агент {player} требует ясности',
    body: 'Контракт {player} истекает. Агент хочет услышать конкретные цифры и сроки, '
        'иначе игрок начнёт слушать другие предложения.',
    choices: [
      StoryChoiceDef(
        id: 'negotiate',
        label: 'Начать переговоры',
        description: 'Обсудить новый контракт на разумных условиях.',
        reaction: 'Переговоры стартовали конструктивно.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 6),
          StoryEffect(StoryEffectKind.morale, 3),
          StoryEffect(StoryEffectKind.goalProgress, 25),
        ],
      ),
      StoryChoiceDef(
        id: 'hardball',
        label: 'Держать жёсткую позицию',
        description: 'Клуб не будет переплачивать.',
        reaction: 'Агент предупредил: «Тогда мы дождёмся лета».',
        effects: [
          StoryEffect(StoryEffectKind.board, 1),
          StoryEffect(StoryEffectKind.trust, -4),
        ],
      ),
      StoryChoiceDef(
        id: 'promise',
        label: 'Пообещать повышение позже',
        description: 'Отложить вопрос, но дать надежду.',
        reaction: '{player} согласился подождать — пока что.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 3),
          StoryEffect(StoryEffectKind.morale, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'contract_deadline',
    category: 'transfer',
    delivery: StoryDelivery.decision,
    actorKey: 'contract',
    cooldownDays: 0,
    priority: 3,
    title: 'Последнее предложение {player}',
    body: 'До истечения контракта {player} остались считанные недели. '
        'Нужно принять окончательное решение.',
    choices: [
      StoryChoiceDef(
        id: 'extend',
        label: 'Продлить контракт',
        description: 'Договориться о новом соглашении.',
        reaction: '{player} поставил подпись и назвал клуб своим домом.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 10),
          StoryEffect(StoryEffectKind.morale, 6),
          StoryEffect(StoryEffectKind.fans, 3),
          StoryEffect(StoryEffectKind.budget, -500000),
        ],
      ),
      StoryChoiceDef(
        id: 'sell',
        label: 'Продать сейчас',
        description: 'Получить компенсацию, пока это возможно.',
        reaction: 'Клуб получил деньги, а болельщики — повод для споров.',
        effects: [
          StoryEffect(StoryEffectKind.budget, 2500000),
          StoryEffect(StoryEffectKind.fans, -3),
          StoryEffect(StoryEffectKind.trust, -6),
        ],
      ),
      StoryChoiceDef(
        id: 'release',
        label: 'Отпустить бесплатно',
        description: 'Поблагодарить и попрощаться.',
        reaction: 'Игрок покинет клуб летом на правах свободного агента.',
        effects: [
          StoryEffect(StoryEffectKind.fans, -2),
          StoryEffect(StoryEffectKind.trust, -3),
          StoryEffect(StoryEffectKind.morale, 1, target: 'squad'),
        ],
      ),
    ],
  ),

  // ─────────────── Капитан ───────────────
  EventTemplateDef(
    id: 'captain_candidates',
    category: 'squad',
    delivery: StoryDelivery.decision,
    actorKey: 'leaderArchetype',
    secondActorKey: 'captain',
    cooldownDays: 0,
    priority: 2,
    title: 'Кому доверить капитанскую повязку?',
    body: 'В команде зреет спор о лидерстве. {player} набирает авторитет, '
        'но {player2} уже носит повязку и не собирается её отдавать.',
    choices: [
      StoryChoiceDef(
        id: 'keep',
        label: 'Оставить {player2} капитаном',
        description: 'Стабильность важнее экспериментов.',
        reaction: 'Раздевалка восприняла решение спокойно.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 5, target: 'player2'),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'new_leader',
        label: 'Назначить {player} капитаном',
        description: 'Новый лидер — новая энергия.',
        reaction: 'В раздевалке началась новая эпоха. Не все этому рады.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 8),
          StoryEffect(StoryEffectKind.trust, -6, target: 'player2'),
          StoryEffect(StoryEffectKind.morale, 1, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'rotate',
        label: 'Ротация повязки',
        description: 'Пусть лидеры сменяют друг друга.',
        reaction: 'Идея понравилась обоим: здоровая конкуренция за роль лидера.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 3),
          StoryEffect(StoryEffectKind.trust, 3, target: 'player2'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'captain_reaction',
    category: 'squad',
    delivery: StoryDelivery.news,
    actorKey: 'leaderArchetype',
    cooldownDays: 0,
    title: 'Раздевалка отреагировала на решение по капитану',
    body: 'Команда обсудила выбор лидера. {player} готов вести партнёров за собой.',
    effects: [
      StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
    ],
    outletId: 'club',
  ),

  // ─────────────── Возвращение ───────────────
  EventTemplateDef(
    id: 'comeback_rehab',
    category: 'medical',
    delivery: StoryDelivery.news,
    actorKey: 'injured',
    cooldownDays: 0,
    title: '{player} продолжает восстановление',
    body: 'Врачи клуба работают с {player} по индивидуальной программе. '
        'Болельщики с нетерпением ждут возвращения игрока.',
    effects: [],
    outletId: 'club',
  ),
  EventTemplateDef(
    id: 'comeback_fight',
    category: 'medical',
    delivery: StoryDelivery.decision,
    actorKey: 'injured',
    cooldownDays: 0,
    priority: 2,
    title: 'Возвращение {player}: сразу в основу?',
    body: '{player} снова в строю и сгорает от желания играть. '
        'Штаб решает, как вернуть его в состав.',
    choices: [
      StoryChoiceDef(
        id: 'straight',
        label: 'Сразу в стартовый состав',
        description: 'Игрок готов — зачем ждать?',
        reaction: '{player} вышел в основе и был признан одним из лучших на поле.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 6),
          StoryEffect(StoryEffectKind.morale, 5),
          StoryEffect(StoryEffectKind.form, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'bench',
        label: 'Через скамейку',
        description: 'Постепенно набирать форму.',
        reaction: '{player} вышел на замену и получил порцию аплодисментов.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 3),
          StoryEffect(StoryEffectKind.trust, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'reserve',
        label: 'В резерв на пару матчей',
        description: 'Сначала набрать кондиции в молодёжке.',
        reaction: '{player} не в восторге, но врачи довольны.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 5),
          StoryEffect(StoryEffectKind.morale, -2),
        ],
      ),
    ],
  ),

  // ─────────────── Безголевая серия ───────────────
  EventTemplateDef(
    id: 'goal_drought_pressure',
    category: 'squad',
    delivery: StoryDelivery.news,
    actorKey: 'striker',
    cooldownDays: 0,
    title: '{player} без голов: пресса ищет виноватых',
    body: 'Нападающий {player} не забивает несколько матчей подряд. '
        'Эксперты спорят, в чём причина: в форме игрока или в игре команды.',
    effects: [
      StoryEffect(StoryEffectKind.media, 2),
    ],
    outletId: 'tribuna',
  ),
  EventTemplateDef(
    id: 'goal_drought_choice',
    category: 'squad',
    delivery: StoryDelivery.decision,
    actorKey: 'striker',
    cooldownDays: 0,
    priority: 2,
    title: 'Как вытащить {player} из ямы?',
    body: 'Форвард переживает тяжёлый отрезок. Тренерский штаб выбирает метод поддержки.',
    choices: [
      StoryChoiceDef(
        id: 'support',
        label: 'Поддержать и поверить',
        description: 'Оставить в составе и дать время.',
        reaction: '{player} благодарен за доверие и обещает вернуть долг голами.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 5),
          StoryEffect(StoryEffectKind.trust, 5),
          StoryEffect(StoryEffectKind.form, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'bench',
        label: 'Дать паузу',
        description: 'Перезагрузка со скамейки.',
        reaction: '{player} тяжело принял решение, но признал: так будет лучше.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 4),
          StoryEffect(StoryEffectKind.trust, -5),
          StoryEffect(StoryEffectKind.morale, -2),
        ],
      ),
      StoryChoiceDef(
        id: 'extra',
        label: 'Индивидуальные занятия по завершению',
        description: 'Дополнительная работа над ударом.',
        reaction: '{player} остаётся после тренировок и отрабатывает удары до темноты.',
        effects: [
          StoryEffect(StoryEffectKind.form, 6),
          StoryEffect(StoryEffectKind.fitness, -2),
          StoryEffect(StoryEffectKind.trust, 3),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'goal_drought_verdict',
    category: 'squad',
    delivery: StoryDelivery.news,
    actorKey: 'striker',
    cooldownDays: 0,
    title: 'Голевая засуха {player}: итоги',
    body: 'Форвард наконец-то снова забивает — или близок к этому. '
        'Пресса подводит черту под непростым отрезком.',
    effects: [
      StoryEffect(StoryEffectKind.morale, 3),
    ],
    outletId: 'match_center',
  ),

  // ─────────────── Ультиматум совета ───────────────
  EventTemplateDef(
    id: 'board_warning',
    category: 'board',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Совет выражает обеспокоенность',
    body: 'В заявлении совета директоров говорится: результаты команды не соответствуют '
        'ожиданиям. Тренеру дали понять, что терпение не безгранично.',
    effects: [
      StoryEffect(StoryEffectKind.media, 3),
    ],
    outletId: 'club',
  ),
  EventTemplateDef(
    id: 'board_target',
    category: 'board',
    delivery: StoryDelivery.decision,
    cooldownDays: 0,
    priority: 3,
    title: 'Ультиматум совета: ваш ответ',
    body: 'Совет требует результата в ближайших матчах. Как вы ответите руководству?',
    choices: [
      StoryChoiceDef(
        id: 'promise',
        label: 'Пообещать очки',
        description: 'Взять на себя конкретные обязательства.',
        reaction: 'Вы дали совету слово. Теперь каждый матч — как финал.',
        effects: [
          StoryEffect(StoryEffectKind.board, 4),
          StoryEffect(StoryEffectKind.media, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'time',
        label: 'Попросить время',
        description: 'Объяснить, что команде нужно время.',
        reaction: 'Совет дал вам отсрочку, но вздохнул с недоверием.',
        effects: [
          StoryEffect(StoryEffectKind.board, -2),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'public',
        label: 'Публично ответить критикам',
        description: 'Защитить команду и себя в прессе.',
        reaction: 'Болельщики оценили характер, совет — не очень.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 4),
          StoryEffect(StoryEffectKind.media, 4),
          StoryEffect(StoryEffectKind.board, -3),
        ],
      ),
    ],
  ),

  // ─────────────── Трибуны недовольны ───────────────
  EventTemplateDef(
    id: 'fans_protest_action',
    category: 'fans',
    delivery: StoryDelivery.decision,
    cooldownDays: 0,
    priority: 2,
    title: 'Фанатская акция перед матчем',
    body: 'Недовольные болельщики готовят акцию протеста. '
        'Клуб может вмешаться и перевести конфликт в диалог.',
    choices: [
      StoryChoiceDef(
        id: 'meet',
        label: 'Встретиться с лидерами трибун',
        description: 'Выслушать и предложить план.',
        reaction: 'После встречи лидеры трибун согласились дать команде время.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 6),
          StoryEffect(StoryEffectKind.media, -2),
        ],
      ),
      StoryChoiceDef(
        id: 'open',
        label: 'Провести открытую тренировку',
        description: 'Показать болельщикам команду изнутри.',
        reaction: 'Болельщики увидели, как команда работает, и смягчились.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 4),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'hardline',
        label: 'Призвать фанатов к порядку',
        description: 'Резко осадить недовольных.',
        reaction: 'Заявление только подлило масла в огонь.',
        effects: [
          StoryEffect(StoryEffectKind.fans, -4),
          StoryEffect(StoryEffectKind.media, 3),
          StoryEffect(StoryEffectKind.board, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'fans_protest_result',
    category: 'fans',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Трибуны: послесловие',
    body: 'История с недовольством болельщиков получила продолжение. '
        'Атмосфера на стадионе постепенно меняется.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'fan_voice',
  ),

  // ─────────────── Дерби ───────────────
  EventTemplateDef(
    id: 'derby_buildup',
    category: 'derby',
    delivery: StoryDelivery.decision,
    cooldownDays: 0,
    priority: 2,
    title: 'Настрой на дерби',
    body: 'До дерби с {opponent} остались дни. Город живёт этим матчем. '
        'Как вы готовите команду?',
    choices: [
      StoryChoiceDef(
        id: 'fire',
        label: 'Зажечь эмоции',
        description: 'Напомнить игрокам, что значит этот матч для болельщиков.',
        reaction: 'На тренировке царит боевой настрой.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 3, target: 'squad'),
          StoryEffect(StoryEffectKind.fans, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'calm',
        label: 'Сохранить холодную голову',
        description: 'Играть в свой футбол без лишних эмоций.',
        reaction: 'Команда сосредоточена на плане на игру.',
        effects: [
          StoryEffect(StoryEffectKind.form, 2, target: 'squad'),
          StoryEffect(StoryEffectKind.media, -1),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'derby_result',
    category: 'derby',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Дерби позади: что говорят в городе',
    body: 'После дерби с {opponent} город гудит. Пресса разбирает тактические ходы тренерского штаба.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 1),
    ],
    outletId: 'match_center',
  ),

  // ─────────────── Гонка за титул ───────────────
  EventTemplateDef(
    id: 'title_chase',
    category: 'competition',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: '{club} в гонке за титул',
    body: 'Команда идёт в лидирующей группе. Пресса уже составляет график чемпионской гонки.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
      StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
    ],
    outletId: 'football_herald',
  ),
  EventTemplateDef(
    id: 'title_finale',
    category: 'competition',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Финишная прямая чемпионской гонки',
    body: 'Гонка за титул выходит на решающий отрезок. Каждый матч может стать историческим.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'match_center',
  ),

  // ─────────────── Пресса против тебя ───────────────
  EventTemplateDef(
    id: 'media_wave',
    category: 'media',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Волна критики в адрес {coach}',
    body: 'Несколько изданий одновременно вышли с критикой методов работы тренера {club}.',
    effects: [
      StoryEffect(StoryEffectKind.media, 4),
    ],
    outletId: 'tribuna',
  ),
  EventTemplateDef(
    id: 'media_questions',
    category: 'media',
    delivery: StoryDelivery.decision,
    cooldownDays: 0,
    priority: 2,
    title: 'Острые вопросы прессы',
    body: 'На пресс-конференции вам готовят серию неудобных вопросов. '
        'Как вы поведёте себя?',
    choices: [
      StoryChoiceDef(
        id: 'hit_back',
        label: 'Ответить жёстко',
        description: 'Показать, что не боитесь прессы.',
        reaction: 'Вы поставили журналистов на место — болельщикам это понравилось.',
        effects: [
          StoryEffect(StoryEffectKind.media, 4),
          StoryEffect(StoryEffectKind.fans, 2),
          StoryEffect(StoryEffectKind.board, -1),
        ],
      ),
      StoryChoiceDef(
        id: 'calm',
        label: 'Спокойно ответить по делу',
        description: 'Не давать эмоциям взять верх.',
        reaction: 'Зал оценил профессионализм.',
        effects: [
          StoryEffect(StoryEffectKind.media, -2),
          StoryEffect(StoryEffectKind.board, 1),
        ],
      ),
      StoryChoiceDef(
        id: 'boycott',
        label: 'Свернуть конференцию',
        description: 'Покинуть зал после первого же вопроса.',
        reaction: 'Жест оценили не все: пресса обещает «ответить».',
        effects: [
          StoryEffect(StoryEffectKind.media, 3),
          StoryEffect(StoryEffectKind.fans, 1),
          StoryEffect(StoryEffectKind.board, -1),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'media_answer',
    category: 'media',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Пресса оценила ответ тренера',
    body: 'Медиа обсуждают ваше поведение на пресс-конференции. '
        'Рейтинг упоминаний тренера {club} заметно вырос.',
    effects: [],
    outletId: 'sport_arbiter',
  ),

  // ─────────────── Трансферное окно ───────────────
  EventTemplateDef(
    id: 'window_rumors',
    category: 'transfer',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Слухи вокруг {club}',
    body: 'Трансферные инсайдеры связывают {club} с несколькими игроками. '
        'До закрытия окна остаются считанные дни.',
    isRumor: true,
    tone: 'hype',
    effects: [],
    outletId: 'transfer_radar',
  ),
  EventTemplateDef(
    id: 'window_day',
    category: 'transfer',
    delivery: StoryDelivery.decision,
    cooldownDays: 0,
    priority: 2,
    title: 'Дедлайн-день: кого подписать?',
    body: 'До закрытия окна — часы. У клуба есть возможность усилиться, '
        'но рынок предлагает непростые варианты.',
    choices: [
      StoryChoiceDef(
        id: 'star',
        label: 'Взять опытную звезду',
        description: 'Дорого, но сразу усилит состав.',
        reaction: 'Звезда прилетела на медосмотр под вспышки фотокамер.',
        effects: [
          StoryEffect(StoryEffectKind.budget, -2500000),
          StoryEffect(StoryEffectKind.morale, 3, target: 'squad'),
          StoryEffect(StoryEffectKind.fans, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'young',
        label: 'Инвестировать в молодого',
        description: 'Взять таланта на перспективу.',
        reaction: 'Скауты довольны: талант за небольшие деньги.',
        effects: [
          StoryEffect(StoryEffectKind.budget, -800000),
          StoryEffect(StoryEffectKind.reputation, 1),
        ],
      ),
      StoryChoiceDef(
        id: 'none',
        label: 'Не рисковать',
        description: 'Доиграть сезон этим составом.',
        reaction: 'Совет оценил благоразумие.',
        effects: [
          StoryEffect(StoryEffectKind.board, 1),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'window_close',
    category: 'transfer',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Окно закрыто: итоги {club}',
    body: 'Трансферная кампания {club} завершена. Пресса оценивает работу клуба на рынке.',
    effects: [],
    outletId: 'transfer_radar',
  ),
];
