import 'story_models.dart';

/// Биты арок наследия (0.54.0): прощание ветерана, гонка бомбардиров,
/// борьба за повышение и открытие стадиона.
const List<EventTemplateDef> legacyArcEventTemplates = <EventTemplateDef>[
  // ─────────────── Прощание ветерана ───────────────
  EventTemplateDef(
    id: 'veteran_farewell_tour',
    category: 'legacy',
    delivery: StoryDelivery.decision,
    actorKey: 'veteran',
    cooldownDays: 0,
    priority: 2,
    title: 'Прощание {player}',
    body: 'Ветеран {player} объявил, что этот сезон станет для него последним. '
        'Клуб может устроить ему достойные проводы.',
    choices: [
      StoryChoiceDef(
        id: 'ceremony',
        label: 'Устроить прощальный тур',
        description: 'Чествование на каждом домашнем матче.',
        reaction: 'Болельщики готовят баннеры и аплодисменты для {player}.',
        effects: [
          StoryEffect(StoryEffectKind.fans, 4),
          StoryEffect(StoryEffectKind.morale, 5),
          StoryEffect(StoryEffectKind.trust, 5),
        ],
      ),
      StoryChoiceDef(
        id: 'modest',
        label: 'Проводить скромно',
        description: 'Как он сам просил — без лишнего пафоса.',
        reaction: '{player} благодарен за понимание.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 2),
          StoryEffect(StoryEffectKind.trust, 2),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'veteran_farewell_legacy',
    category: 'legacy',
    delivery: StoryDelivery.news,
    actorKey: 'veteran',
    cooldownDays: 0,
    title: '{player}: спасибо за всё',
    body: 'Болельщики {club} благодарят {player} за годы, отданные клубу. '
        'Его имя навсегда вписано в историю.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'club',
  ),

  // ─────────────── Гонка бомбардиров ───────────────
  EventTemplateDef(
    id: 'golden_boot_race',
    category: 'legacy',
    delivery: StoryDelivery.news,
    actorKey: 'striker',
    cooldownDays: 0,
    title: 'Гонка бомбардиров',
    body: '{player} идёт в лидерах гонки бомбардиров. Каждый гол приближает его к званию лучшего снайпера.',
    effects: [
      StoryEffect(StoryEffectKind.morale, 2),
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'match_center',
  ),
  EventTemplateDef(
    id: 'golden_boot_prize',
    category: 'legacy',
    delivery: StoryDelivery.decision,
    actorKey: 'striker',
    cooldownDays: 0,
    priority: 1,
    title: 'Гонка за золотую бутсу',
    body: 'Форвард в шаге от лидерства в списке бомбардиров. Тренерский штаб выбирает стратегию.',
    choices: [
      StoryChoiceDef(
        id: 'support',
        label: 'Сделать ставку на бомбардира',
        description: 'Позволить ему чаще завершать атаки.',
        reaction: '{player} чувствует доверие и горит желанием забивать.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 3),
          StoryEffect(StoryEffectKind.form, 4),
          StoryEffect(StoryEffectKind.trust, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'team',
        label: 'Играть на команду',
        description: 'Голы придут через командные действия.',
        reaction: 'Партнёры ценят такой подход.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 2, target: 'squad'),
          StoryEffect(StoryEffectKind.form, 2, target: 'squad'),
        ],
      ),
    ],
  ),

  // ─────────────── Борьба за повышение ───────────────
  EventTemplateDef(
    id: 'promotion_push_sprint',
    category: 'competition',
    delivery: StoryDelivery.decision,
    cooldownDays: 0,
    priority: 2,
    title: 'Финиш гонки за повышение',
    body: 'Команда вплотную подошла к зоне выхода в высший дивизион. Впереди решающие матчи.',
    choices: [
      StoryChoiceDef(
        id: 'push',
        label: 'Выложиться по максимуму',
        description: 'Каждый матч — как финал.',
        reaction: 'Трибуны готовы нести команду вперёд.',
        effects: [
          StoryEffect(StoryEffectKind.morale, 3, target: 'squad'),
          StoryEffect(StoryEffectKind.fans, 3),
        ],
      ),
      StoryChoiceDef(
        id: 'rotate',
        label: 'Поберечь силы',
        description: 'Ротация и свежесть.',
        reaction: 'Штаб сохраняет игроков свежими к решающим турам.',
        effects: [
          StoryEffect(StoryEffectKind.fitness, 4, target: 'squad'),
        ],
      ),
    ],
  ),
  EventTemplateDef(
    id: 'promotion_push_finale',
    category: 'competition',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Повышение совсем близко',
    body: '{club} продолжает борьбу за путёвку в высший дивизион. Город живёт надеждой.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 2),
    ],
    outletId: 'match_center',
  ),

  // ─────────────── Открытие стадиона ───────────────
  EventTemplateDef(
    id: 'stadium_opening_news',
    category: 'club',
    delivery: StoryDelivery.news,
    cooldownDays: 0,
    title: 'Новый стадион готов принять болельщиков',
    body: 'Реконструкция арены {club} завершена. Болельщиков ждёт праздник открытия.',
    effects: [
      StoryEffect(StoryEffectKind.fans, 3),
      StoryEffect(StoryEffectKind.board, 1),
    ],
    outletId: 'club',
  ),
];
