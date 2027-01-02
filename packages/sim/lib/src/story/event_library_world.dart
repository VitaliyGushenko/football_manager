import 'story_models.dart';

/// Биты арок «Мир в движении» (0.53.0): соперничество, наставничество,
/// блудный сын, тренер-соперник, смена владельца, кубковая сказка, борьба
/// за выживание и еврокубковая ночь.
const List<EventTemplateDef> worldArcEventTemplates = <EventTemplateDef>[
  // ─────────────── Соперничество в раздевалке ───────────────
  EventTemplateDef(
    id: 'rival_teammates_clash',
    category: 'squad',
    delivery: StoryDelivery.decision,
    actorKey: 'conflictA',
    secondActorKey: 'conflictB',
    cooldownDays: 0,
    priority: 2,
    title: 'Конфликт {player} и {player2}',
    body: 'Отношения {player} и {player2} накалились до предела: партнёры избегают друг друга '
        'и отказываются играть в одной связке. Это уже сказывается на тренировках.',
    choices: [
      StoryChoiceDef(
        id: 'separate',
        label: 'Развести по разным группам',
        description: 'Пусть работают отдельно.',
        reaction: '{player} и {player2} перестали пересекаться на тренировках.',
        effects: [
          StoryEffect(StoryEffectKind.bond, 12, target: 'pair'),
          StoryEffect(StoryEffectKind.morale, -1, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'compete',
        label: 'Столкнуть в честной борьбе',
        description: 'Пусть конкуренция решит всё на поле.',
        reaction: 'Оба выкладываются на тренировках, доказывая тренеру свою правоту.',
        effects: [
          StoryEffect(StoryEffectKind.bond, -6, target: 'pair'),
          StoryEffect(StoryEffectKind.form, 3),
          StoryEffect(StoryEffectKind.form, 3, target: 'player2'),
        ],
      ),
      StoryChoiceDef(
        id: 'heart',
        label: 'Поговорить с обоими',
        description: 'Найти корень конфликта и помирить игроков.',
        reaction: 'После откровенного разговора {player} и {player2} пожали друг другу руки.',
        effects: [
          StoryEffect(StoryEffectKind.bond, 8, target: 'pair'),
          StoryEffect(StoryEffectKind.trust, 3),
          StoryEffect(StoryEffectKind.trust, 3, target: 'player2'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'rival_teammates_aftermath',
    category: 'squad',
    delivery: StoryDelivery.news,
    actorKey: 'conflictA',
    secondActorKey: 'conflictB',
    cooldownDays: 0,
    title: 'Развязка в раздевалке',
    body: 'История с конфликтом {player} и {player2} получила продолжение. '
        'Команда делает выводы и готовится к следующим матчам.',
    effects: [
      StoryEffect(StoryEffectKind.morale, 1, target: 'squad'),
    ],
    outletId: 'club',
  ),

  // ─────────────── Наставник ───────────────
  EventTemplateDef(
    id: 'mentor_work',
    category: 'academy',
    delivery: StoryDelivery.decision,
    actorKey: 'mentor',
    secondActorKey: 'youngster',
    cooldownDays: 0,
    priority: 1,
    title: 'Наставничество: {player} и {player2}',
    body: '{player} готов взять {player2} под крыло. Тренерский штаб может оформить это '
        'как официальное наставничество.',
    choices: [
      StoryChoiceDef(
        id: 'pair',
        label: 'Закрепить наставника',
        description: 'Совместные тренировки и разбор матчей.',
        reaction: '{player2} явно прибавляет: опыт партнёра бесценен.',
        effects: [
          StoryEffect(StoryEffectKind.bond, 12, target: 'pair'),
          StoryEffect(StoryEffectKind.form, 3, target: 'player2'),
          StoryEffect(StoryEffectKind.trust, 4),
        ],
      ),
      StoryChoiceDef(
        id: 'individual',
        label: 'Пусть помогает советами',
        description: 'Без формальностей.',
        reaction: '{player2} ценит внимание ветерана.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 2, target: 'player2'),
          StoryEffect(StoryEffectKind.bond, 5, target: 'pair'),
        ],
      ),
      StoryChoiceDef(
        id: 'stop',
        label: 'Не отвлекать ветерана',
        description: 'У {player} свои задачи на поле.',
        reaction: '{player} воспринял это с пониманием.',
        effects: [],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'mentor_result',
    category: 'academy',
    delivery: StoryDelivery.news,
    actorKey: 'youngster',
    cooldownDays: 0,
    title: '{player} растёт на глазах',
    body: 'Молодой игрок {player} прогрессирует, и в этом немалая заслуга опытных партнёров.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'club',
  ),

  // ─────────────── Блудный сын ───────────────
  EventTemplateDef(
    id: 'prodigal_rumor',
    category: 'transfer',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Воспитанник хочет вернуться',
    body: 'По слухам, бывший воспитанник {club} готов вернуться домой. '
        'Трибуны уже обсуждают возможное возвращение.',
    isRumor: true,
    tone: 'hype',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'transfer_radar',
  ),
  EventTemplateDef(
    id: 'prodigal_return',
    category: 'transfer',
    delivery: StoryDelivery.decision,
    cooldownDays: 0,
    priority: 2,
    title: 'Возвращение воспитанника',
    body: 'Воспитанник {club} доступен для перехода. Клуб может вернуть своего игрока, '
        'но сумма трансфера ощутима для бюджета.',
    choices: [
      StoryChoiceDef(
        id: 'sign',
        label: 'Вернуть домой',
        description: 'Заплатить и порадовать трибуны.',
        reaction: 'Возвращение воспитанника стало главной новостью дня.',
        effects: [
          StoryEffect(StoryEffectKind.budget, -2000000),
          StoryEffect(StoryEffectKind.fans, 5),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'talk',
        label: 'Начать переговоры',
        description: 'Попробовать сбить цену.',
        reaction: 'Переговоры идут непросто, но стороны настроены конструктивно.',
        effects: [
          StoryEffect(StoryEffectKind.reputation, 1),
        ],
      ),
      StoryChoiceDef(
        id: 'refuse',
        label: 'Отказаться',
        description: 'Прошлое остаётся прошлым.',
        reaction: 'Часть болельщиков расстроилась.',
        effects: [
          StoryEffect(StoryEffectKind.fans, -1),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'prodigal_finale',
    category: 'transfer',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'История блудного сына завершена',
    body: 'Пресса подводит итоги саги о возвращении воспитанника в {club}.',
    effects: [],
    outletId: 'tribuna',
  ),

  // ─────────────── Тренер-соперник ───────────────
  EventTemplateDef(
    id: 'rival_coach_duel',
    category: 'derby',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Тренерская дуэль с {opponentCoach}',
    body: 'Пресса называет противостояние {coach} и {opponentCoach} главной тренерской дуэлью сезона.',
    effects: [
      StoryEffect(StoryEffectKind.media, 2),
    ],
    outletId: 'sport_arbiter',
  ),
  EventTemplateDef(
    id: 'rival_coach_meeting',
    category: 'derby',
    delivery: StoryDelivery.decision,
    cooldownDays: 0,
    priority: 2,
    title: 'Очная встреча с {opponentCoach}',
    body: 'Соперник снова на слуху. Как вы построите игру против команды {opponentCoach}?',
    choices: [
      StoryChoiceDef(
        id: 'attack',
        label: 'Сыграть агрессивно',
        description: 'Взять инициативу с первых минут.',
        reaction: 'Команда вышла на матч с боевым настроем.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 3, target: 'squad'),
          StoryEffect(StoryEffectKind.fans, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'cautious',
        label: 'Сыграть от обороны',
        description: 'Надёжность прежде всего.',
        reaction: 'Команда сосредоточена на дисциплине.',
        effects: [
          StoryEffect(StoryEffectKind.form, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'mind_games',
        label: 'Ответить в прессе',
        description: 'Вывести соперника из равновесия.',
        reaction: 'Слова подхватили все издания.',
        effects: [
          StoryEffect(StoryEffectKind.media, 3),
          StoryEffect(StoryEffectKind.fans, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'rival_coach_finale',
    category: 'derby',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Итоги тренерской дуэли',
    body: 'Противостояние с {opponentCoach} получило продолжение — пресса уже строит прогнозы на следующую встречу.',
    effects: [],
    outletId: 'tribuna',
  ),

  // ─────────────── Смена владельца ───────────────
  EventTemplateDef(
    id: 'takeover_rumors',
    category: 'board',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Слухи о продаже {club}',
    body: 'Инсайдеры сообщают: владельцы {club} рассматривают предложение о продаже клуба. '
        'В руководстве ситуацию не комментируют.',
    isRumor: true,
    tone: 'hype',
    importance: 2,
    effects: [
      StoryEffect(StoryEffectKind.media, 2),
    ],
    outletId: 'world_football',
  ),
  EventTemplateDef(
    id: 'takeover_bid',
    category: 'board',
    delivery: StoryDelivery.decision,
    cooldownDays: 0,
    priority: 3,
    title: 'Предложение о покупке клуба',
    body: 'Инвесторы готовы купить {club} и обещают серьёзные вложения. '
        'Тренерский штаб может поддержать сделку — или выступить против.',
    choices: [
      StoryChoiceDef(
        id: 'support',
        label: 'Поддержать сделку',
        description: 'Новые деньги — новые возможности.',
        reaction: 'Совет оценил вашу дальновидность.',
        effects: [
          StoryEffect(StoryEffectKind.board, 3),
          StoryEffect(StoryEffectKind.budget, 8000000),
          StoryEffect(StoryEffectKind.fans, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'wary',
        label: 'Занять нейтральную позицию',
        description: 'Пусть решают владельцы.',
        reaction: 'Вы сосредоточились на футболе.',
        effects: [],
      ),
      StoryChoiceDef(
        id: 'reject',
        label: 'Выступить против',
        description: 'Новые владельцы — новые риски.',
        reaction: 'Часть совета поддержала вас, часть — нет.',
        effects: [
          StoryEffect(StoryEffectKind.board, -2),
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'takeover_outcome',
    category: 'board',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Новая эпоха в {club}',
    body: 'Смена владельца состоялась. Новый инвестор обещает превратить {club} в силу. '
        'Тренерский штаб получил карт-бланш и ресурсы.',
    importance: 2,
    effects: [
      StoryEffect(StoryEffectKind.budget, 5000000),
      StoryEffect(StoryEffectKind.fans, 3),
    ],
    outletId: 'world_football',
  ),

  // ─────────────── Кубковая сказка ───────────────
  EventTemplateDef(
    id: 'cup_fairytale_draw',
    category: 'competition',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Кубковая жеребьёвка',
    body: 'Жребий свёл {club} с непростым соперником. Кубок всегда полон сюрпризов.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 1),
    ],
    outletId: 'match_center',
  ),
  EventTemplateDef(
    id: 'cup_fairytale_giant',
    category: 'competition',
    delivery: StoryDelivery.decision,
    cooldownDays: 0,
    priority: 2,
    title: 'Кубковый матч с грандом',
    body: 'Впереди кубковая встреча, которая может войти в историю. '
        'Как команда подойдёт к матчу?',
    choices: [
      StoryChoiceDef(
        id: 'all_in',
        label: 'Сыграть сильнейшим составом',
        description: 'Кубок — шанс на трофей.',
        reaction: 'Все лидеры готовы выйти на поле.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 3, target: 'squad'),
          StoryEffect(StoryEffectKind.form, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'rotate',
        label: 'Дать шанс резервистам',
        description: 'Поберечь основу.',
        reaction: 'Резервисты выйдут на матч с горящими глазами.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 4, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'brave',
        label: 'Сыграть смело и открыто',
        description: 'Идти вперёд и радовать болельщиков.',
        reaction: 'Болельщики предвкушают яркий футбол.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 3),
          StoryEffect(StoryEffectKind.morale, 1, target: 'squad'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'cup_fairytale_finale',
    category: 'competition',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Кубковая сказка {club}',
    body: 'Путь в кубке продолжается. Пресса называет {club} главной сенсацией турнира.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'match_center',
  ),

  // ─────────────── Битва за выживание ───────────────
  EventTemplateDef(
    id: 'relegation_meeting',
    category: 'competition',
    delivery: StoryDelivery.decision,
    cooldownDays: 0,
    priority: 2,
    title: 'Собрание перед битвой за выживание',
    body: 'Команда в опасной зоне. В раздевалке нужно сказать главные слова.',
    choices: [
      StoryChoiceDef(
        id: 'fire',
        label: 'Зажечь команду',
        description: 'Сказать, что каждый матч — как финал.',
        reaction: 'Игроки вышли из раздевалки с огнём в глазах.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 3, target: 'squad'),
          StoryEffect(StoryEffectKind.fans, 2),
        ],
      ),
      StoryChoiceDef(
        id: 'calm',
        label: 'Сохранить спокойствие',
        description: 'Играть в свой футбол без паники.',
        reaction: 'Команда сосредоточена на деталях игры.',
        effects: [
          StoryEffect(StoryEffectKind.form, 2, target: 'squad'),
        ],
      ),
      StoryChoiceDef(
        id: 'promise',
        label: 'Пообещать совету спасение',
        description: 'Взять ответственность на себя.',
        reaction: 'Совет принял обещание к сведению.',
        effects: [
          StoryEffect(StoryEffectKind.board, 2),
          StoryEffect(StoryEffectKind.trust, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'relegation_sprint',
    category: 'competition',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Битва за выживание в разгаре',
    body: 'Каждый тур внизу таблицы — как финал. {club} продолжает борьбу за место в элите.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 1),
    ],
    outletId: 'match_center',
  ),
  EventTemplateDef(
    id: 'relegation_finale',
    category: 'competition',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Финиш борьбы за выживание',
    body: 'Судьба {club} решится в последних турах. Пресса не отходит от тренерского штаба.',
    effects: [],
    outletId: 'tribuna',
  ),

  // ─────────────── Еврокубковая ночь ───────────────
  EventTemplateDef(
    id: 'european_draw',
    category: 'competition',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Еврокубковая ночь на подходе',
    body: 'Жеребьёвка подарила {club} еврокубковый вечер. Стадион будет полон.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 3),
      StoryEffect(StoryEffectKind.morale, 1, target: 'squad'),
    ],
    outletId: 'world_football',
  ),
  EventTemplateDef(
    id: 'european_after',
    category: 'competition',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'После еврокубковой ночи',
    body: 'Европейский вечер оставил след: пресса и болельщики обсуждают игру {club}.',
    effects: [
      StoryEffect(StoryEffectKind.media, 2),
    ],
    outletId: 'world_football',
  ),
];
