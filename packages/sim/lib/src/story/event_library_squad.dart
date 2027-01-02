import 'story_models.dart';

/// События о живых игроках: раздевалка, характеры, цели, медицина, штаб.
/// Часть библиотеки событий (категории squad, medical, staff, academy).
const List<EventTemplateDef> squadEventTemplates = <EventTemplateDef>[
  // ─────────────────────────── РАЗДЕВАЛКА ───────────────────────────
  EventTemplateDef(
    id: 'player_requests_talk',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'matches_5 & has_unhappy_player',
    actorKey: 'unhappy',
    weight: 1.4,
    cooldownDays: 20,
    priority: 2,
    title: '{player} просит разговора',
    body: 'После тренировки {player} попросил встретиться наедине. '
        'Игрок недоволен своей ролью в команде и хочет услышать вашу позицию. '
        'В раздевалке пристально следят за тем, как вы решите этот вопрос.',
    choices: [
      StoryChoiceDef(
        id: 'listen',
        label: 'Выслушать и поддержать',
        description: 'Показать игроку, что его ценят и слышат.',
        reaction: '{player} вышел из кабинета воодушевлённым: «Тренер, я всё понял. Буду работать».',
        effects: [
          StoryEffect(StoryEffectKind.trust, 10),
          StoryEffect(StoryEffectKind.morale, 5),
        ],
      ),
      StoryChoiceDef(
        id: 'challenge',
        label: 'Бросить вызов',
        description: 'Сказать прямо: место в составе нужно заслужить.',
        reaction: '{player} был задет, но на тренировке выложился по полной.',
        effects: [
          StoryEffect(StoryEffectKind.trust, -4),
          StoryEffect(StoryEffectKind.morale, -2),
          StoryEffect(StoryEffectKind.form, 4),
        ],
      ),
      StoryChoiceDef(
        id: 'promise',
        label: 'Пообещать больше минут',
        description: 'Заверить, что в ближайших матчах игрок получит шанс.',
        reaction: 'Вы дали {player} обещание. Теперь слово нужно сдержать.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 6),
          StoryEffect(StoryEffectKind.morale, 3),
          StoryEffect(StoryEffectKind.goalProgress, 10),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'captain_dressing_room',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'has_captain & matches_5',
    actorKey: 'captain',
    weight: 1.0,
    cooldownDays: 45,
    priority: 1,
    title: 'Слово капитана',
    body: 'Капитан {player} просит разрешения собрать команду без тренерского штаба. '
        'Он считает, что игроки должны сами разобрать последние ошибки.',
    choices: [
      StoryChoiceDef(
        id: 'support',
        label: 'Довериться капитану',
        description: 'Пусть лидеры команды сами наведут порядок.',
        reaction: 'После собрания команда вышла на тренировку собранной. {player} взял ответственность на себя.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 8),
          StoryEffect(StoryEffectKind.morale, 4, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'attend',
        label: 'Прийти самому',
        description: 'Выслушать игроков и взять разговор под контроль.',
        reaction: 'Вы пришли на собрание и вместе с капитаном расставили акценты.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 4),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'decline',
        label: 'Отклонить',
        description: 'Тренерский штаб сам отвечает за климат в команде.',
        reaction: '{player} кивнул, но в глазах читалось разочарование.',
        effects: [
          StoryEffect(StoryEffectKind.trust, -4),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'rebel_outburst',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'matches_5 & has_unhappy_player',
    actorKey: 'rebel',
    weight: 1.2,
    cooldownDays: 30,
    priority: 2,
    title: 'Резкие слова {player}',
    body: 'В микст-зоне {player} публично раскритиковал методы тренировок. '
        'Цитаты уже разлетелись по соцсетям, а журналисты ждут вашей реакции.',
    choices: [
      StoryChoiceDef(
        id: 'fine',
        label: 'Оштрафовать',
        description: 'Дисциплина превыше всего: штраф и место на скамейке.',
        reaction: 'Вы оштрафовали {player}. Совет оценил твёрдость, но игрок затаил обиду.',
        effects: [
          StoryEffect(StoryEffectKind.trust, -12),
          StoryEffect(StoryEffectKind.morale, -4),
          StoryEffect(StoryEffectKind.board, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'private',
        label: 'Поговорить с глазу на глаз',
        description: 'Разобраться без публичного шума.',
        reaction: '{player} признал, что погорячился, и принёс извинения команде.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 8),
          StoryEffect(StoryEffectKind.morale, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'silence',
        label: 'Не отвечать',
        description: 'Слова — не повод отвлекаться от работы.',
        reaction: 'Вы промолчали. Пресса раскручивает историю, а игрок чувствует безнаказанность.',
        effects: [
          StoryEffect(StoryEffectKind.trust, -5),
          StoryEffect(StoryEffectKind.morale, -3),
          StoryEffect(StoryEffectKind.media, 5),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'showman_interview',
    category: 'media',
    delivery: StoryDelivery.decision,
    requires: 'matches_5',
    actorKey: 'showman',
    weight: 1.0,
    cooldownDays: 35,
    priority: 1,
    title: 'Большое интервью {player}',
    body: '{player} получил приглашение на большое телевизионное интервью. '
        'Пресс-служба спрашивает, стоит ли отпускать звезду говорить без подготовки.',
    choices: [
      StoryChoiceDef(
        id: 'allow',
        label: 'Отпустить',
        description: 'Пусть игрок сам представляет клуб.',
        reaction: 'Интервью получилось ярким: {player} очаровал зрителей и упомянул тренера.',
        effects: [
          StoryEffect(StoryEffectKind.media, 5),
          StoryEffect(StoryEffectKind.fans, 4),
          StoryEffect(StoryEffectKind.morale, 4),
          StoryEffect(StoryEffectKind.trust, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'prepare',
        label: 'Подготовить с пресс-службой',
        description: 'Провести брифинг и согласовать темы.',
        reaction: 'Интервью прошло спокойно и по делу.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 4),
          StoryEffect(StoryEffectKind.media, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'ban',
        label: 'Запретить',
        description: 'Сейчас не время для телеэфиров.',
        reaction: '{player} остался недоволен запретом и пробурчал что-то про «тотальный контроль».',
        effects: [
          StoryEffect(StoryEffectKind.trust, -6),
          StoryEffect(StoryEffectKind.morale, -4),
          StoryEffect(StoryEffectKind.media, -2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'joker_prank',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'matches_5',
    actorKey: 'joker',
    secondActorKey: 'star',
    weight: 0.9,
    cooldownDays: 40,
    priority: 1,
    title: 'Розыгрыш в раздевалке',
    body: '{player} решил подшутить над партнёрами: в раздевалке спрятаны кроссовки и перепутаны номера. '
        'Половина команды смеётся, но {player2} явно не в восторге.',
    choices: [
      StoryChoiceDef(
        id: 'laugh',
        label: 'Посмеяться вместе со всеми',
        description: 'Разрядка полезна для климата в команде.',
        reaction: 'Раздевалка взорвалась хохотом. Даже {player2} в итоге улыбнулся.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 4, target: 'squad'),
          StoryEffect(StoryEffectKind.bond, 8, target: 'pair'),
        ],
      ),
      StoryChoiceDef(
        id: 'strict',
        label: 'Пресечь',
        description: 'Профессионализм превыше розыгрышей.',
        reaction: '{player} извинился, но осадок остался.',
        effects: [
          StoryEffect(StoryEffectKind.trust, -8),
          StoryEffect(StoryEffectKind.morale, -2, target: 'squad'),
          StoryEffect(StoryEffectKind.board, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'professional_extra_training',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'matches_5',
    actorKey: 'professional',
    weight: 1.0,
    cooldownDays: 30,
    priority: 1,
    title: '{player} остаётся после тренировок',
    body: '{player} попросил разрешения работать индивидуально после общих занятий. '
        'Он хочет добавить нагрузки на завершение атак.',
    choices: [
      StoryChoiceDef(
        id: 'approve',
        label: 'Разрешить индивидуальный план',
        description: 'Дополнительные занятия — но под контролем штаба.',
        reaction: '{player} с энтузиазмом взялся за дело: форма растёт, хотя усталость накапливается.',
        effects: [
          StoryEffect(StoryEffectKind.form, 6),
          StoryEffect(StoryEffectKind.fitness, -3),
          StoryEffect(StoryEffectKind.trust, 5),
        ],
      ),
      StoryChoiceDef(
        id: 'rest',
        label: 'Отправить отдыхать',
        description: 'Свежесть важнее лишних ударов.',
        reaction: '{player} нехотя согласился, но оценил заботу.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 6),
          StoryEffect(StoryEffectKind.morale, 2),
          StoryEffect(StoryEffectKind.trust, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'group',
        label: 'Включить в общую группу',
        description: 'Пусть работает над завершением со всей командой.',
        reaction: 'Идея понравилась: к работе подключились партнёры.',
        effects: [
          StoryEffect(StoryEffectKind.form, 3),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'mentor_youth_talk',
    category: 'academy',
    delivery: StoryDelivery.decision,
    requires: 'matches_5',
    actorKey: 'mentor',
    secondActorKey: 'youngster',
    weight: 1.0,
    cooldownDays: 40,
    priority: 1,
    title: 'Наставник для молодых',
    body: '{player} готов лично опекать {player2}. '
        'Ветеран просит доверить ему молодого игрока — на тренировках и вне поля.',
    choices: [
      StoryChoiceDef(
        id: 'pair',
        label: 'Закрепить наставника',
        description: 'Официально назначить {player} наставником {player2}.',
        reaction: '{player} и {player2} быстро нашли общий язык: молодой игрок прибавляет на глазах.',
        effects: [
          StoryEffect(StoryEffectKind.bond, 15, target: 'pair'),
          StoryEffect(StoryEffectKind.trust, 5),
          StoryEffect(StoryEffectKind.form, 4, target: 'player2'),
        ],
      ),
      StoryChoiceDef(
        id: 'group',
        label: 'Сделать это общим делом',
        description: 'Пусть ветераны помогают всей молодёжи.',
        reaction: 'В команде появилась традиция разборов после тренировок.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 3, target: 'squad'),
          StoryEffect(StoryEffectKind.trust, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'no',
        label: 'Не отвлекать от игры',
        description: 'У ветерана свои задачи на поле.',
        reaction: '{player} пожал плечами: «Как скажете, тренер».',
        effects: [
          StoryEffect(StoryEffectKind.trust, -2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'conflict_after_training',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'matches_5 & has_conflict_pair',
    actorKey: 'conflictA',
    secondActorKey: 'conflictB',
    weight: 1.2,
    cooldownDays: 30,
    priority: 2,
    title: 'Стычка на тренировке',
    body: 'На двусторонке {player} и {player2} сцепились после жёсткого подката. '
        'Партнёров еле разняли. В команде давно чувствуется напряжение между ними.',
    choices: [
      StoryChoiceDef(
        id: 'separate',
        label: 'Развести по разным группам',
        description: 'Пока пусть работают отдельно друг от друга.',
        reaction: 'Стычка забыта, но напряжение между {player} и {player2} никуда не делось.',
        effects: [
          StoryEffect(StoryEffectKind.bond, 15, target: 'pair'),
          StoryEffect(StoryEffectKind.morale, -2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'mediate',
        label: 'Посадить за один стол',
        description: 'Поговорить с обоими и заставить пожать руки.',
        reaction: 'После разговора {player} и {player2} пожали руки. Лёд тронулся.',
        effects: [
          StoryEffect(StoryEffectKind.bond, 10, target: 'pair'),
          StoryEffect(StoryEffectKind.trust, 4),
          StoryEffect(StoryEffectKind.trust, 4, target: 'player2'),
        ],
      ),
      StoryChoiceDef(
        id: 'let_them',
        label: 'Пусть выяснят на поле',
        description: 'Конкуренция — двигатель прогресса.',
        reaction: 'Оба вышли на следующую тренировку как на бой. Тренерский штаб доволен интенсивностью.',
        effects: [
          StoryEffect(StoryEffectKind.bond, -8, target: 'pair'),
          StoryEffect(StoryEffectKind.form, 3),
          StoryEffect(StoryEffectKind.form, 3, target: 'player2'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'friends_celebration',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'has_friend_pair & matches_5',
    actorKey: 'friendA',
    secondActorKey: 'friendB',
    weight: 0.9,
    cooldownDays: 40,
    priority: 1,
    title: 'Дружный тандем',
    body: '{player} и {player2} проводят вместе всё свободное время и отлично понимают друг друга на поле. '
        'Пресс-служба предлагает снять о них небольшой сюжет.',
    choices: [
      StoryChoiceDef(
        id: 'public',
        label: 'Снять сюжет',
        description: 'Показать болельщикам настоящую дружбу в команде.',
        reaction: 'Тёплый сюжет о {player} и {player2} растрогал трибуны.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 3),
          StoryEffect(StoryEffectKind.bond, 5, target: 'pair'),
          StoryEffect(StoryEffectKind.morale, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'focus',
        label: 'Сосредоточиться на игре',
        description: 'Не отвлекать игроков от футбола.',
        reaction: 'Оба восприняли это спокойно и продолжили работу.',
        effects: [
          StoryEffect(StoryEffectKind.form, 3),
          StoryEffect(StoryEffectKind.form, 2, target: 'player2'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'veteran_rest_request',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'has_veteran & matches_10',
    actorKey: 'veteran',
    weight: 1.0,
    cooldownDays: 35,
    priority: 1,
    title: '{player} просит паузу',
    body: 'Ветеран {player} чувствует, что накопилась усталость, и просит дать ему передышку '
        'в одном из ближайших матчей.',
    choices: [
      StoryChoiceDef(
        id: 'rest',
        label: 'Дать отдых',
        description: 'Поберечь ветерана ради важных матчей.',
        reaction: '{player} поблагодарил за понимание и вернулся в хорошем тонусе.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 10),
          StoryEffect(StoryEffectKind.morale, 3),
          StoryEffect(StoryEffectKind.trust, 4),
        ],
      ),
      StoryChoiceDef(
        id: 'rotate',
        label: 'Оставить в обойме, но поберечь',
        description: 'Начать со скамейки, выпустить во втором тайме.',
        reaction: '{player} принял решение как профессионал.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 5),
          StoryEffect(StoryEffectKind.trust, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'play',
        label: 'Играть через усталость',
        description: 'Опыт ветерана сейчас важнее свежести.',
        reaction: '{player} вышел на поле, но в раздевалке было заметно его недовольство.',
        effects: [
          StoryEffect(StoryEffectKind.trust, -5),
          StoryEffect(StoryEffectKind.form, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'striker_goal_drought',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'matches_10',
    actorKey: 'striker',
    weight: 1.1,
    cooldownDays: 35,
    priority: 2,
    title: '{player} не может забить',
    body: 'Без гола {player} уже несколько матчей. Нападающий остался после тренировки отрабатывать удары '
        'и просит штаб помочь ему выйти из ямы.',
    choices: [
      StoryChoiceDef(
        id: 'support',
        label: 'Поддержать',
        description: 'Дать почувствовать, что в команде ему доверяют.',
        reaction: '{player} воспрянул духом: «Спасибо. Я верну вам эти голы».',
        effects: [
          StoryEffect(StoryEffectKind.morale, 5),
          StoryEffect(StoryEffectKind.trust, 4),
          StoryEffect(StoryEffectKind.goalProgress, 10),
        ],
      ),
      StoryChoiceDef(
        id: 'penalties',
        label: 'Отдать ему стандарты',
        description: 'Пусть чаще бьёт штрафные и пенальти.',
        reaction: '{player} теперь первым подходит к мячу при стандартах.',
        effects: [
          StoryEffect(StoryEffectKind.form, 5),
          StoryEffect(StoryEffectKind.trust, 4),
        ],
      ),
      StoryChoiceDef(
        id: 'bench',
        label: 'Дать паузу',
        description: 'Перезагрузка со скамейки иногда помогает.',
        reaction: '{player} воспринял решение болезненно.',
        effects: [
          StoryEffect(StoryEffectKind.trust, -8),
          StoryEffect(StoryEffectKind.morale, -4),
          StoryEffect(StoryEffectKind.form, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'youngster_debut_ready',
    category: 'academy',
    delivery: StoryDelivery.decision,
    requires: 'has_youngster & matches_5',
    actorKey: 'youngster',
    weight: 1.1,
    cooldownDays: 25,
    priority: 2,
    title: 'Готов ли {player} к основе?',
    body: 'Тренер академии уверяет: {player} созрел для матчей за основу. '
        'Молодой игрок тренируется с первой командой и ждёт шанса.',
    choices: [
      StoryChoiceDef(
        id: 'start',
        label: 'Дать место в старте',
        description: 'Довериться молодому в ближайшем матче.',
        reaction: '{player} узнал о решении первым: глаза горели от волнения и гордости.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 8),
          StoryEffect(StoryEffectKind.morale, 6),
          StoryEffect(StoryEffectKind.fans, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'cup',
        label: 'Постепенно, через кубок',
        description: 'Дать минут в кубковом матче.',
        reaction: '{player} воспринял план с пониманием.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 4),
          StoryEffect(StoryEffectKind.morale, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'wait',
        label: 'Ещё рано',
        description: 'Пусть докажет в молодёжной команде.',
        reaction: '{player} ушёл с тренировки расстроенным.',
        effects: [
          StoryEffect(StoryEffectKind.trust, -4),
          StoryEffect(StoryEffectKind.morale, -2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'contract_renewal_talks',
    category: 'transfer',
    delivery: StoryDelivery.decision,
    requires: 'has_contract_expiring',
    actorKey: 'contract',
    weight: 1.2,
    cooldownDays: 25,
    priority: 2,
    title: 'Контракт {player} истекает',
    body: 'Срок соглашения {player} с клубом подходит к концу. '
        'Агент намекает, что готов обсуждать продление, но хочет ясности.',
    choices: [
      StoryChoiceDef(
        id: 'offer',
        label: 'Предложить продление',
        description: 'Обсудить новый контракт на выгодных клубу условиях.',
        reaction: '{player} доволен: переговоры о новом контракте стартуют в ближайшие дни.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 8),
          StoryEffect(StoryEffectKind.morale, 4),
          StoryEffect(StoryEffectKind.budget, -500000),
        ],
      ),
      StoryChoiceDef(
        id: 'delay',
        label: 'Отложить до конца сезона',
        description: 'Сейчас важнее результаты на поле.',
        reaction: '{player} нахмурился: определённости хотелось бы раньше.',
        effects: [
          StoryEffect(StoryEffectKind.trust, -5),
          StoryEffect(StoryEffectKind.morale, -3),
        ],
      ),
      StoryChoiceDef(
        id: 'sell',
        label: 'Выставить на рынок',
        description: 'Лучше получить компенсацию, чем потерять игрока бесплатно.',
        reaction: 'Совет одобрил прагматичный подход, но трибуны не оценили расчётливость.',
        effects: [
          StoryEffect(StoryEffectKind.board, 3),
          StoryEffect(StoryEffectKind.fans, -4),
          StoryEffect(StoryEffectKind.trust, -10),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'goal_minutes_plan',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'goal_minutes',
    actorKey: 'goalPlayer',
    weight: 1.0,
    cooldownDays: 25,
    priority: 1,
    title: 'План для {player}',
    body: '{player} хочет закрепиться в основе и просит план развития. '
        'Штаб может предложить индивидуальную программу или работу в общей группе.',
    choices: [
      StoryChoiceDef(
        id: 'individual',
        label: 'Индивидуальный план',
        description: 'Персональные занятия и разбор матчей.',
        reaction: '{player} вдохновлён: у него появилась ясная цель на каждую неделю.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 6),
          StoryEffect(StoryEffectKind.morale, 4),
          StoryEffect(StoryEffectKind.form, 3),
          StoryEffect(StoryEffectKind.goalProgress, 15),
        ],
      ),
      StoryChoiceDef(
        id: 'team',
        label: 'Работать в общей группе',
        description: 'Прогресс через конкуренцию за место.',
        reaction: '{player} принял вызов.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
          StoryEffect(StoryEffectKind.trust, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'fight_for_place',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'has_unhappy_player & matches_10',
    actorKey: 'unhappy',
    weight: 1.0,
    cooldownDays: 30,
    priority: 1,
    title: '{player} требует ясности',
    body: '{player} пришёл к вам с вопросом: на что он может рассчитывать в этом сезоне? '
        'Терпение игрока на исходе.',
    choices: [
      StoryChoiceDef(
        id: 'fair',
        label: 'Честный разговор о конкуренции',
        description: 'Объяснить, что всё зависит от формы на тренировках.',
        reaction: '{player} уважает прямоту и готов бороться.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 5),
          StoryEffect(StoryEffectKind.morale, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'promise',
        label: 'Дать шанс в ближайшем матче',
        description: 'Пообещать игровое время.',
        reaction: '{player} ждёт выполнения обещания.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 7),
          StoryEffect(StoryEffectKind.morale, 4),
          StoryEffect(StoryEffectKind.goalProgress, 10),
        ],
      ),
      StoryChoiceDef(
        id: 'loan',
        label: 'Предложить аренду',
        description: 'Пусть набирает форму в другой команде.',
        reaction: '{player} задумался: «Аренда? Я хотел играть здесь...».',
        effects: [
          StoryEffect(StoryEffectKind.trust, -3),
          StoryEffect(StoryEffectKind.morale, 2),
          StoryEffect(StoryEffectKind.fans, -2),
        ],
      ),
    ],
  ),
  // ─────────────────────────── МЕДИЦИНА ───────────────────────────
  EventTemplateDef(
    id: 'player_hides_injury',
    category: 'medical',
    delivery: StoryDelivery.decision,
    requires: 'matches_10',
    actorKey: 'star',
    weight: 0.9,
    cooldownDays: 40,
    priority: 1,
    title: '{player} играет через боль',
    body: 'Врач заметил, что {player} скрывает дискомфорт в мышцах. '
        'Игрок рвётся выйти на поле в ближайшем матче и просит не тормозить его.',
    choices: [
      StoryChoiceDef(
        id: 'medical',
        label: 'Настоять на обследовании',
        description: 'Здоровье игрока важнее одного матча.',
        reaction: '{player} недоволен, но врач начинает курс профилактики.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 5),
          StoryEffect(StoryEffectKind.trust, -3),
          StoryEffect(StoryEffectKind.morale, -2),
        ],
      ),
      StoryChoiceDef(
        id: 'believe',
        label: 'Поверить игроку',
        description: 'Если он готов играть — пусть играет.',
        reaction: '{player} оценил доверие и выложился на тренировке.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 4),
          StoryEffect(StoryEffectKind.form, 3),
          StoryEffect(StoryEffectKind.fitness, -5),
        ],
      ),
      StoryChoiceDef(
        id: 'rest',
        label: 'Дать отдых',
        description: 'Пропустить пару дней тренировок.',
        reaction: '{player} провёл время в восстановительном центре.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 10),
          StoryEffect(StoryEffectKind.trust, 1),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'medical_staff_warning',
    category: 'medical',
    delivery: StoryDelivery.decision,
    requires: 'matches_15',
    weight: 1.0,
    cooldownDays: 45,
    priority: 1,
    title: 'Медштаб бьёт тревогу',
    body: 'Врачи отмечают: график матчей плотный, а несколько игроков подходят к опасной черте усталости. '
        'Штаб предлагает пересмотреть нагрузки.',
    choices: [
      StoryChoiceDef(
        id: 'reduce',
        label: 'Снизить нагрузки',
        description: 'Дать команде больше восстановления.',
        reaction: 'Игроки вздохнули с облегчением: свежести прибавилось.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 6, target: 'squad'),
          StoryEffect(StoryEffectKind.form, -2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'individual',
        label: 'Точечно разгрузить лидеров',
        description: 'Работать по индивидуальным планам.',
        reaction: 'Штаб взял на контроль состояние ключевых игроков.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 3, target: 'squad'),
          StoryEffect(StoryEffectKind.trust, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'keep',
        label: 'Продолжать в том же ритме',
        description: 'Каждый матч сейчас на вес золота.',
        reaction: 'Команда продолжает пахать, но врачи предупреждают о рисках.',
        effects: [
          StoryEffect(StoryEffectKind.board, 2),
          StoryEffect(StoryEffectKind.fitness, -4, target: 'squad'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'returning_player_ready',
    category: 'medical',
    delivery: StoryDelivery.decision,
    requires: 'has_injury_return',
    actorKey: 'returned',
    weight: 1.1,
    cooldownDays: 20,
    priority: 2,
    title: '{player} вернулся в строй',
    body: '{player} полностью восстановился после травмы и рвётся играть. '
        'Врачи дают добро, но советуют не форсировать нагрузку.',
    choices: [
      StoryChoiceDef(
        id: 'straight_in',
        label: 'Сразу в старт',
        description: 'Игрок готов и хочет играть.',
        reaction: '{player} вышел на поле с первых минут и был заметно счастлив.',
        effects: [
          StoryEffect(StoryEffectKind.trust, 6),
          StoryEffect(StoryEffectKind.morale, 5),
        ],
      ),
      StoryChoiceDef(
        id: 'bench',
        label: 'Постепенно, со скамейки',
        description: 'Сначала 20–30 минут во втором тайме.',
        reaction: '{player} принял план, хотя и надеялся на большее.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 5),
          StoryEffect(StoryEffectKind.trust, 2),
        ],
      ),
    ],
  ),
  // ─────────────────────────── ШТАБ И АКАДЕМИЯ ───────────────────────────
  EventTemplateDef(
    id: 'scout_found_talent',
    category: 'staff',
    delivery: StoryDelivery.decision,
    requires: 'matches_10',
    weight: 0.9,
    cooldownDays: 60,
    priority: 1,
    title: 'Скаут нашёл талант',
    body: 'Скаутский отдел принёс отчёт о перспективном молодом игроке. '
        'Штаб предлагает быстро оформить его переход, пока им не заинтересовались другие клубы.',
    choices: [
      StoryChoiceDef(
        id: 'sign',
        label: 'Оформить переход',
        description: 'Заплатить отступные и подписать игрока.',
        reaction: 'Скаутская служба празднует успех: талант едет к нам.',
        effects: [
          StoryEffect(StoryEffectKind.budget, -1500000),
          StoryEffect(StoryEffectKind.fans, 3),
          StoryEffect(StoryEffectKind.reputation, 1),
        ],
      ),
      StoryChoiceDef(
        id: 'trial',
        label: 'Пригласить на просмотр',
        description: 'Сначала посмотреть игрока в деле.',
        reaction: 'Игрок приедет на недельный просмотр.',
        effects: [
          StoryEffect(StoryEffectKind.reputation, 1),
        ],
      ),
      StoryChoiceDef(
        id: 'skip',
        label: 'Отказаться',
        description: 'Сейчас другие приоритеты.',
        reaction: 'Скаут вздохнул и убрал папку в стол.',
        effects: [],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'academy_reform',
    category: 'academy',
    delivery: StoryDelivery.decision,
    requires: 'many_youth',
    weight: 1.0,
    cooldownDays: 60,
    priority: 1,
    title: 'Развитие академии',
    body: 'В академии подросло сразу несколько талантов. Тренеры просят вложиться в инфраструктуру '
        'и расширить штат детских тренеров.',
    choices: [
      StoryChoiceDef(
        id: 'invest',
        label: 'Инвестировать',
        description: 'Вложить средства в будущее клуба.',
        reaction: 'В академии кипит работа: условия стали заметно лучше.',
        effects: [
          StoryEffect(StoryEffectKind.budget, -2000000),
          StoryEffect(StoryEffectKind.reputation, 2),
          StoryEffect(StoryEffectKind.fans, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'later',
        label: 'Отложить',
        description: 'Вернуться к вопросу, когда появится бюджет.',
        reaction: 'Тренеры академии восприняли новость без восторга.',
        effects: [],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'staff_courses',
    category: 'staff',
    delivery: StoryDelivery.decision,
    requires: 'matches_10',
    weight: 0.8,
    cooldownDays: 55,
    priority: 1,
    title: 'Курсы повышения для штаба',
    body: 'Ассистент предлагает отправить тренеров штаба на стажировку. '
        'Это потребует расходов, но должно помочь команде в работе с молодёжью.',
    choices: [
      StoryChoiceDef(
        id: 'invest',
        label: 'Оплатить стажировку',
        description: 'Вложиться в квалификацию штаба.',
        reaction: 'Штаб вернулся со стажировки с новыми идеями.',
        effects: [
          StoryEffect(StoryEffectKind.budget, -800000),
          StoryEffect(StoryEffectKind.trust, 3),
          StoryEffect(StoryEffectKind.form, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'skip',
        label: 'Обойтись своими силами',
        description: 'Сэкономить средства.',
        reaction: 'Ассистент кивнул: «Понял, работаем дальше».',
        effects: [],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'goalkeeper_plan',
    category: 'squad',
    delivery: StoryDelivery.decision,
    requires: 'matches_10',
    actorKey: 'goalkeeper',
    weight: 0.8,
    cooldownDays: 50,
    priority: 1,
    title: 'План для вратаря',
    body: 'Тренер вратарей предлагает пересмотреть подготовку {player}. '
        'Голкипер готов добавить работу над игрой на выходах.',
    choices: [
      StoryChoiceDef(
        id: 'yes',
        label: 'Утвердить план',
        description: 'Пусть вратарь работает по новой программе.',
        reaction: '{player} с энтузиазмом взялся за новые упражнения.',
        effects: [
          StoryEffect(StoryEffectKind.form, 5),
          StoryEffect(StoryEffectKind.trust, 4),
        ],
      ),
      StoryChoiceDef(
        id: 'keep',
        label: 'Оставить как есть',
        description: 'Не менять отлаженную работу.',
        reaction: 'Тренер вратарей пожал плечами: «Как скажете».',
        effects: [],
      ),
    ],
  ),
  // ─────────────────────────── НОВОСТНЫЕ СОБЫТИЯ ───────────────────────────
  EventTemplateDef(
    id: 'news_dressing_room_mood',
    category: 'media',
    delivery: StoryDelivery.news,
    requires: 'matches_5 & high_morale_squad',
    weight: 1.0,
    cooldownDays: 25,
    title: 'Атмосфера в раздевалке — на высоте',
    body: 'Журналисты отмечают: в команде царит рабочая и дружелюбная атмосфера. '
        'Игроки шутят на тренировках и поддерживают друг друга.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
      StoryEffect(StoryEffectKind.board, 1),
    ],
    outletId: 'club',
  ),
  EventTemplateDef(
    id: 'news_player_form',
    category: 'media',
    delivery: StoryDelivery.news,
    requires: 'win_streak_2',
    actorKey: 'star',
    weight: 1.0,
    cooldownDays: 14,
    title: '{player} в отличной форме',
    body: 'После серии побед обозреватели хвалят {player}. '
        'Лидер команды набирает форму, которой хватило бы на топ-клуб.',
    effects: [
      StoryEffect(StoryEffectKind.morale, 3),
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'match_center',
  ),
  EventTemplateDef(
    id: 'news_academy_feature',
    category: 'academy',
    delivery: StoryDelivery.news,
    requires: 'has_academy_prospect',
    actorKey: 'prospect',
    weight: 0.9,
    cooldownDays: 40,
    title: 'В академии растёт звезда',
    body: 'Клубная академия гордится успехами {player}. '
        'Специалисты уверяют: у воспитанника большой потенциал.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
      StoryEffect(StoryEffectKind.morale, 2),
    ],
    outletId: 'club',
  ),
  EventTemplateDef(
    id: 'news_veteran_feature',
    category: 'media',
    delivery: StoryDelivery.news,
    requires: 'has_veteran',
    actorKey: 'veteran',
    weight: 0.8,
    cooldownDays: 45,
    title: 'Ветеран — пример для молодых',
    body: '{player} не сбавляет оборотов. Опытный игрок стал настоящим ориентиром для партнёров.',
    effects: [
      StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
    ],
    outletId: 'tactical_board',
  ),
  EventTemplateDef(
    id: 'news_preseason_camp',
    category: 'club',
    delivery: StoryDelivery.news,
    requires: 'preseason',
    weight: 1.0,
    cooldownDays: 14,
    title: 'Предсезонные сборы в разгаре',
    body: 'Команда работает на сборах под руководством {coach}. '
        'Тренерский штаб доволен настроем игроков.',
    effects: [
      StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
    ],
    outletId: 'club',
  ),
];
