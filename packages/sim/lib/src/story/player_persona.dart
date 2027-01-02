import 'dart:math';

import '../models/hash.dart';
import '../models/player.dart';

/// Архетип личности игрока. Определяет, как игрок ведёт себя в историях
/// (событиях, разговорах, прессе) и какие малые бонусы получает.
enum PersonaArchetype {
  leader,
  mentor,
  professional,
  showman,
  rebel,
  patriot,
  mercenary,
  joker,
  reliable,
}

extension PersonaArchetypeInfo on PersonaArchetype {
  String get label => switch (this) {
        PersonaArchetype.leader => 'Вожак',
        PersonaArchetype.mentor => 'Наставник',
        PersonaArchetype.professional => 'Профессионал',
        PersonaArchetype.showman => 'Шоумен',
        PersonaArchetype.rebel => 'Бунтарь',
        PersonaArchetype.patriot => 'Патриот клуба',
        PersonaArchetype.mercenary => 'Наёмник',
        PersonaArchetype.joker => 'Душа компании',
        PersonaArchetype.reliable => 'Надёжный',
      };

  String get tagline => switch (this) {
        PersonaArchetype.leader => 'Ведёт за собой раздевалку и не боится брать ответственность.',
        PersonaArchetype.mentor => 'Помогает молодым расти и достойно провожает карьеру.',
        PersonaArchetype.professional => 'Режим, дисциплина и работа над собой каждый день.',
        PersonaArchetype.showman => 'Любит большие матчи, вспышки камер и внимание трибун.',
        PersonaArchetype.rebel => 'Говорит, что думает, и тяжело переживает лавку.',
        PersonaArchetype.patriot => 'Ценит клуб и готов отказать даже грандам.',
        PersonaArchetype.mercenary => 'Слушает агента и выбирает лучшие условия.',
        PersonaArchetype.joker => 'Душа раздевалки: шутки, музыка и хорошее настроение.',
        PersonaArchetype.reliable => 'Стабильный профессионал без лишнего шума.',
      };
}

/// Личность игрока: шесть осей 0..100 и вычисленный архетип.
/// Не хранится в сохранении — детерминированно вычисляется из датасета.
class PlayerPersona {
  const PlayerPersona({
    required this.ambition,
    required this.loyalty,
    required this.professionalism,
    required this.temperament,
    required this.ego,
    required this.mediaFriendly,
    required this.archetype,
  });

  /// Хочет расти, выигрывать трофеи и пробовать силы в более сильном клубе.
  final int ambition;

  /// Привязан к клубу и готов остаться даже при интересе грандов.
  final int loyalty;

  /// Режим, тренировки, дисциплина.
  final int professionalism;

  /// Хладнокровие и сдержанность.
  final int temperament;

  /// Потребность быть звездой и в центре внимания.
  final int ego;

  /// Охотно общается с прессой и публикой.
  final int mediaFriendly;

  final PersonaArchetype archetype;

  String get archetypeLabel => archetype.label;
  String get tagline => archetype.tagline;

  /// Короткие черты для профиля: 1–2 сильные стороны и 1 слабость.
  List<String> get traitWords {
    final result = <String>[];
    if (ambition >= 65) result.add('амбициозен');
    if (loyalty >= 65) result.add('предан клубу');
    if (professionalism >= 65) result.add('профессионал в быту');
    if (temperament >= 65) result.add('хладнокровен');
    if (ego >= 65) result.add('звезда');
    if (mediaFriendly >= 65) result.add('любимец прессы');
    final positives = result.take(2).toList();

    String? weakness;
    if (temperament <= 35) {
      weakness = 'вспыльчив';
    } else if (professionalism <= 35) {
      weakness = 'недисциплинирован';
    } else if (loyalty <= 35) {
      weakness = 'непостоянен';
    } else if (ambition <= 32) {
      weakness = 'непритязателен';
    } else if (mediaFriendly <= 30) {
      weakness = 'закрыт от прессы';
    } else if (ego <= 28) {
      weakness = 'скромен';
    }
    if (positives.isEmpty) positives.add('надёжен');
    if (weakness != null) positives.add(weakness);
    return List<String>.unmodifiable(positives);
  }

  /// Короткое описание для карточки игрока.
  String get summary => '$archetypeLabel · ${traitWords.join(' · ')}';
}

/// Детерминированный расчёт личности игрока.
class PlayerPersonaEngine {
  const PlayerPersonaEngine._();

  static int _attr(Player player, String key, int fallback) {
    final value = player.attributes[key];
    if (value != null) return value;
    final gk = player.goalkeeping[key];
    if (gk != null) return gk;
    return fallback;
  }

  /// Нормализует значение атрибута к шкале 0..100 (датасет уже в ней,
  /// но старые/синтетические данные могут быть в шкале 1..20).
  static int _scaled(int value) => value <= 20 ? value * 5 : value;

  static int _clamp(int value) => value.clamp(0, 100).toInt();

  /// Кэш личностей: расчёт детерминирован, а вызывается часто (связи, цели,
  /// контекст событий), поэтому храним результат по id игрока.
  static final Map<String, PlayerPersona> _cache = <String, PlayerPersona>{};

  /// Ключ кэша включает значимые для личности поля: если игрока изменили
  /// (возраст, рейтинг, потенциал, ключевые атрибуты), личность пересчитается.
  static String _cacheKey(Player player) {
    final a = player.attributes;
    return '${player.id}|${player.age}|${player.overall}|${player.potential}|${player.primaryPosition}'
        '|${a['determination']}|${a['teamwork']}|${a['composure']}|${a['concentration']}';
  }

  /// Личность игрока: зависит только от id и атрибутов датасета.
  static PlayerPersona of(Player player) {
    final key = _cacheKey(player);
    final cached = _cache[key];
    if (cached != null) return cached;
    final persona = _compute(player);
    if (_cache.length > 8000) _cache.clear();
    _cache[key] = persona;
    return persona;
  }

  static PlayerPersona _compute(Player player) {
    final rng = Random(stableHash('persona_v1|${player.id}'));
    int jitter(int spread) => rng.nextInt(spread * 2 + 1) - spread;

    final determination = _scaled(_attr(player, 'determination', 60));
    final teamwork = _scaled(_attr(player, 'teamwork', 60));
    final composure = _scaled(_attr(player, 'composure', 60));
    final concentration = _scaled(_attr(player, 'concentration', 60));
    final potentialGap = player.potential - player.overall;
    final young = player.age <= 24;
    final isAttacker = const {'ST', 'LW', 'RW', 'AM'}.contains(player.primaryPosition);

    // Атрибуты датасета — по шкале 0..100; личность считается вокруг 50
    // со сдвигами от атрибутов и детерминированным джиттером.
    final ambition = _clamp(50 +
        ((determination - 60) * 0.7).round() +
        (potentialGap > 6 ? 8 : 0) +
        (young ? 6 : 0) +
        jitter(10));
    final loyalty = _clamp(50 +
        (player.age >= 26 ? 8 : 0) +
        ((teamwork - 60) * 0.35).round() +
        jitter(16));
    final professionalism = _clamp(50 +
        ((((determination + concentration) / 2) - 60) * 0.9).round() +
        jitter(9));
    final temperament = _clamp(50 +
        ((composure - 60) * 0.7).round() +
        ((concentration - 60) * 0.3).round() +
        jitter(9));
    final ego = _clamp(50 +
        ((player.overall - 74) * 1.2).round() +
        (potentialGap <= 3 && player.age >= 25 ? 4 : 0) +
        jitter(16));
    final mediaFriendly = _clamp(50 + jitter(20) + (young ? 5 : 0) + (isAttacker ? 6 : 0));

    final archetype = _archetype(
      age: player.age,
      determination: determination,
      teamwork: teamwork,
      ambition: ambition,
      loyalty: loyalty,
      professionalism: professionalism,
      temperament: temperament,
      ego: ego,
      mediaFriendly: mediaFriendly,
    );

    return PlayerPersona(
      ambition: ambition,
      loyalty: loyalty,
      professionalism: professionalism,
      temperament: temperament,
      ego: ego,
      mediaFriendly: mediaFriendly,
      archetype: archetype,
    );
  }

  static PersonaArchetype _archetype({
    required int age,
    required int determination,
    required int teamwork,
    required int ambition,
    required int loyalty,
    required int professionalism,
    required int temperament,
    required int ego,
    required int mediaFriendly,
  }) {
    if (teamwork >= 76 && determination >= 78 && age >= 25) {
      return PersonaArchetype.leader;
    }
    if (age >= 31 && professionalism >= 62 && teamwork >= 62) {
      return PersonaArchetype.mentor;
    }
    if (professionalism >= 68) {
      return PersonaArchetype.professional;
    }
    if (ego >= 68 && mediaFriendly >= 62) {
      return PersonaArchetype.showman;
    }
    if (temperament <= 38 && ambition >= 58) {
      return PersonaArchetype.rebel;
    }
    if (loyalty >= 72) {
      return PersonaArchetype.patriot;
    }
    if (ambition >= 68 && loyalty <= 38) {
      return PersonaArchetype.mercenary;
    }
    if (mediaFriendly >= 62 && professionalism <= 46 && temperament >= 48) {
      return PersonaArchetype.joker;
    }
    return PersonaArchetype.reliable;
  }

  static PersonaArchetype archetypeOf(Player player) => of(player).archetype;

  static bool hasArchetype(Player player, PersonaArchetype archetype) =>
      of(player).archetype == archetype;
}
