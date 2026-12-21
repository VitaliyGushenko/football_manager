/// Тип издания — влияет на стиль текста, заголовки и угол подачи.
enum NewsOutletKind {
  broadsheet,
  mass,
  tabloid,
  analytical,
  insider,
  fan,
  regional,
  live,
  arbiter,
  international,
}

/// Издание, инсайдер или клубная пресс-служба, публикующие материалы в ленте
/// новостей. Все названия и авторы вымышленные.
class NewsOutlet {
  const NewsOutlet({
    required this.id,
    required this.name,
    required this.kind,
    required this.tagline,
    required this.authors,
    this.optimism = 0.5,
    this.drama = 0.5,
    this.analytics = 0.5,
  });

  final String id;
  final String name;
  final NewsOutletKind kind;
  final String tagline;
  final List<String> authors;

  /// 0 — пессимистичный/критичный тон, 1 — оптимистичный/восторженный.
  final double optimism;

  /// 0 — сухой факт, 1 — максимальная драма и эмоции.
  final double drama;

  /// 0 — без цифр, 1 — ставка на статистику и разбор.
  final double analytics;

  String get kindLabel {
    switch (kind) {
      case NewsOutletKind.broadsheet:
        return 'качественная пресса';
      case NewsOutletKind.mass:
        return 'массовая газета';
      case NewsOutletKind.tabloid:
        return 'таблоид';
      case NewsOutletKind.analytical:
        return 'аналитическое издание';
      case NewsOutletKind.insider:
        return 'инсайдер';
      case NewsOutletKind.fan:
        return 'фанатский блог';
      case NewsOutletKind.regional:
        return 'региональная газета';
      case NewsOutletKind.live:
        return 'матч-центр';
      case NewsOutletKind.arbiter:
        return 'судейский обозреватель';
      case NewsOutletKind.international:
        return 'международный обзор';
    }
  }
}

/// Каталог изданий и инсайдеров. Добавление нового издания не требует
/// изменений в движке — достаточно описать его профиль здесь.
class NewsOutlets {
  const NewsOutlets._();

  static const NewsOutlet clubPress = NewsOutlet(
    id: 'club',
    name: 'Клубная пресса',
    kind: NewsOutletKind.broadsheet,
    tagline: 'Официальные сообщения клуба',
    authors: ['Пресс-служба клуба'],
    optimism: 0.7,
    drama: 0.2,
    analytics: 0.3,
  );

  static const NewsOutlet archive = NewsOutlet(
    id: 'archive',
    name: 'Архив',
    kind: NewsOutletKind.broadsheet,
    tagline: 'Перенесённые записи из старого инбокса',
    authors: [],
    optimism: 0.5,
    drama: 0.2,
    analytics: 0.3,
  );

  static const List<NewsOutlet> all = [
    NewsOutlet(
      id: 'football_herald',
      name: 'Футбольный вестник',
      kind: NewsOutletKind.broadsheet,
      tagline: 'Солидная ежедневка: факты, контекст, взвешенные оценки',
      authors: ['Андрей Соловьёв', 'Мария Левина', 'Пётр Дубов'],
      optimism: 0.5,
      drama: 0.25,
      analytics: 0.6,
    ),
    NewsOutlet(
      id: 'tribuna',
      name: 'Трибуна',
      kind: NewsOutletKind.mass,
      tagline: 'Массовая газета: эмоции, характеры, большие заголовки',
      authors: ['Игорь Хабаров', 'Ольга Мельник', 'Сергей Громкий'],
      optimism: 0.55,
      drama: 0.8,
      analytics: 0.25,
    ),
    NewsOutlet(
      id: 'zheltaya_kartochka',
      name: 'Жёлтая карточка',
      kind: NewsOutletKind.tabloid,
      tagline: 'Таблоид: громкие слова, гиперболы и немного провокации',
      authors: ['Максим Громов', 'Вика Соколова'],
      optimism: 0.45,
      drama: 1.0,
      analytics: 0.1,
    ),
    NewsOutlet(
      id: 'tactical_board',
      name: 'Тактическая доска',
      kind: NewsOutletKind.analytical,
      tagline: 'Разборы, тактика и решения на поле',
      authors: ['Артём Ковалёв', 'Никита Меркин'],
      optimism: 0.5,
      drama: 0.2,
      analytics: 1.0,
    ),
    NewsOutlet(
      id: 'transfer_radar',
      name: 'Трансферный радар',
      kind: NewsOutletKind.insider,
      tagline: 'Рынок, слухи и инсайды со степенью уверенности',
      authors: ['Лев Орлов', 'Марк Тихий'],
      optimism: 0.5,
      drama: 0.65,
      analytics: 0.35,
    ),
    NewsOutlet(
      id: 'fan_voice',
      name: 'Голос трибуны',
      kind: NewsOutletKind.fan,
      tagline: 'Фанатский блог: мы переживаем это вместе с вами',
      authors: ['Денис с трибуны', 'Редакция «Голоса трибуны»', 'Костя Барабанщик'],
      optimism: 0.6,
      drama: 0.85,
      analytics: 0.15,
    ),
    NewsOutlet(
      id: 'regional_courier',
      name: 'Региональный курьер',
      kind: NewsOutletKind.regional,
      tagline: 'Местный взгляд: клуб, город, болельщики',
      authors: ['Сергей Тихий', 'Анна Домовая'],
      optimism: 0.6,
      drama: 0.45,
      analytics: 0.3,
    ),
    NewsOutlet(
      id: 'match_center',
      name: 'Матч-центр',
      kind: NewsOutletKind.live,
      tagline: 'Оперативные отчёты и короткие сводки',
      authors: ['Служба матч-центра', 'Илья Оперативный'],
      optimism: 0.5,
      drama: 0.35,
      analytics: 0.45,
    ),
    NewsOutlet(
      id: 'sport_arbiter',
      name: 'Спортивный арбитр',
      kind: NewsOutletKind.arbiter,
      tagline: 'Судейство, дисциплина и спорные эпизоды',
      authors: ['Павел Свисток', 'Роман Протокол'],
      optimism: 0.4,
      drama: 0.55,
      analytics: 0.5,
    ),
    NewsOutlet(
      id: 'world_football',
      name: 'Мир футбола',
      kind: NewsOutletKind.international,
      tagline: 'Обзоры чемпионатов и еврокубков',
      authors: ['Елена Мировая', 'Алексей Континентальный'],
      optimism: 0.5,
      drama: 0.4,
      analytics: 0.55,
    ),
    clubPress,
    archive,
  ];

  static final Map<String, NewsOutlet> _byId = {
    for (final outlet in all) outlet.id: outlet,
  };

  static NewsOutlet? byId(String id) => _byId[id];

  static NewsOutlet resolve(String id) => _byId[id] ?? clubPress;
}

/// Профиль издания для выбора формулировок и угла подачи.
class NewsOutletStyle {
  const NewsOutletStyle._();

  static String lensLabel(NewsOutlet outlet) {
    if (outlet.analytics >= 0.75) return 'аналитический разбор';
    if (outlet.drama >= 0.8) return 'эмоциональная подача';
    if (outlet.drama >= 0.65) return 'драматичная подача';
    if (outlet.optimism >= 0.6) return 'оптимистичный взгляд';
    if (outlet.optimism <= 0.45) return 'критический взгляд';
    if (outlet.kind == NewsOutletKind.regional) return 'взгляд с мест';
    if (outlet.kind == NewsOutletKind.fan) return 'голос трибуны';
    return outlet.kindLabel;
  }

  static int _hits(String text, List<String> words) {
    var count = 0;
    for (final word in words) {
      if (text.contains(word)) count++;
    }
    return count;
  }

  /// Насколько шаблон подходит характеру издания (чем больше, тем лучше).
  static double templateAffinity(NewsOutlet outlet, String template) {
    final text = template.toLowerCase();
    var score = 0.0;
    final analytics = _hits(text, [
      'xg', '%', 'очк', 'статистик', 'цифр', 'тактик', 'баланс', 'структур',
      'вероятн', 'шанс', 'прессинг', 'схем', 'форма', 'матч', 'игр',
    ]);
    if (analytics > 0) {
      score += outlet.analytics * 0.55;
    } else {
      score -= outlet.analytics * 0.12;
    }
    final drama = _hits(text, [
      '!', 'шок', 'сенсац', 'разгром', 'катастроф', 'кризис', 'скандал',
      'взрыв', 'ярость', 'боль', 'провал', 'громк', 'уничтож', 'дерби',
      'борьб', 'сердц', 'характер', 'эмоц',
    ]);
    if (drama > 0) {
      score += outlet.drama * 0.55;
    } else {
      score -= outlet.drama * 0.10;
    }
    final positive = _hits(text, [
      'побед', 'уверен', 'молодц', 'блестящ', 'отличн', 'сильн', 'прогресс',
      'надёжн', 'вера', 'триумф', 'хорош', 'воодушев',
    ]);
    final negative = _hits(text, [
      'критик', 'провал', 'ошиб', 'слаб', 'кризис', 'поражен', 'давлен',
      'риск', 'скандал', 'неуд', 'тревог', 'проблем', 'провал',
    ]);
    if (positive > negative) {
      score += (outlet.optimism - 0.5) * 0.9;
    } else if (negative > positive) {
      score += (0.5 - outlet.optimism) * 0.9;
    }
    if (outlet.kind == NewsOutletKind.regional || outlet.kind == NewsOutletKind.fan) {
      if (text.contains('болельщик') ||
          text.contains('трибун') ||
          text.contains('город') ||
          text.contains('фанат') ||
          text.contains('домашн')) {
        score += 0.5;
      }
    }
    return score.clamp(-0.6, 1.3).toDouble();
  }
}
