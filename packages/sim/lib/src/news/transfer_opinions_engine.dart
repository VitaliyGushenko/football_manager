import 'dart:math';

import '../contract/player_talks.dart' show formatEuroShort;
import '../models/attribute_defs.dart';
import '../models/career_state.dart';
import '../models/club.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/news_models.dart';
import '../models/player.dart';
import '../transfer/transfer_models.dart';

/// Генерирует 1–3 живых мнения экспертов о трансфере: усилит ли игрок клуб,
/// закрывает ли проблемную позицию или переход выглядит непонятным. Плюс
/// короткую реакцию болельщиков/околофутбольных людей для текста новости.
class TransferOpinionsEngine {
  const TransferOpinionsEngine._();

  static const List<(String, String)> _experts = [
    ('Александр Громов', 'бывший главный тренер'),
    ('Игорь Ветров', 'скаут'),
    ('Марина Крылова', 'футбольный аналитик'),
    ('Сергей Поляков', 'экс-полузащитник'),
    ('Дмитрий Королёв', 'футбольный агент'),
    ('Ольга Наумова', 'обозреватель'),
    ('Виктор Савельев', 'тренер по развитию'),
    ('Тимур Асланов', 'эксперт по трансферам'),
    ('Павел Ершов', 'бывший спортивный директор'),
    ('Наталья Воронова', 'журналист'),
    ('Антон Мельников', 'аналитик данных'),
    ('Роман Карпов', 'экс-защитник'),
    ('Елена Ковалёва', 'редактор футбольного отдела'),
    ('Кирилл Смирнов', 'селекционер'),
    ('Вадим Лебедев', 'известный комментатор'),
    ('Григорий Осипов', 'специалист по трансферному рынку'),
    ('Алиса Румянцева', 'тактический обозреватель'),
    ('Максим Дроздов', 'бывший спортивный психолог'),
    ('Юрий Тарасов', 'экс-вратарь'),
    ('Никита Белов', 'скаут по молодёжному футболу'),
  ];

  static const Map<String, List<String>> _templates = {
    'strengthen': [
      '{to} получил игрока, который сильнее тех, кто играл на позиции {position}. {player} способен усилить стартовый состав уже сейчас.',
      'Цена — {price}, и это выглядит как усиление. {player} добавляет {quality}, а {to} давно нуждался в таком профиле.',
      'Не сомневаюсь: {player} усилит {to}. Его уровень соответствует амбициям клуба, а возраст позволяет прогрессировать.',
      'Это шаг вперёд для обеих сторон. {player} получает больше ответственности, а {to} — качество в линии.',
      'Если {to} искал футболиста под свой стиль, то {player} — попадание. Он добавит {quality} и конкуренцию в состав.',
    ],
    'doubt': [
      'Не уверен, что {player} усилит {to}. Цена — {price}, а хочется игрока, который сразу решает исходы. Здесь больше вопросов, чем ответов.',
      '{player} — добротный футболист, но попадает ли он в основной состав {to}? Пока это выглядит как усиление скамейки, а не старта.',
      'В {to} и так есть игроки на эту позицию. {player} добавит глубину, но вряд ли изменит игру команды кардинально.',
      'Если {to} берёт {player} под ротацию — вопросов нет. Но если это главная ставка на сезон, риск слишком велик.',
      'Сомневаюсь, что переход {player} в {to} стоит потраченных денег. Состав укомплектован, а конкуренция за место будет серьёзной.',
    ],
    'need': [
      'Проблемная позиция в {to} наконец закрыта. {player} — именно тот тип игрока, которого не хватало на позиции {position}.',
      '{to} закрывает самую слабую зону. На позиции {position} у клуба не было стабильности, и {player} должен это исправить.',
      'Считаю переход точечным: {to} слишком долго играл на этой позиции по остаточному принципу. {player} возвращает баланс составу.',
      'Главный вопрос к {to} был в позиции {position}. Теперь он снят — {player} даёт клубу то, чего не хватало.',
    ],
    'unclear': [
      'Трансфер {player} в {to} пока непонятен. Клуб не закрывает очевидную проблему, а сам игрок вряд ли гарантирует место в основе.',
      'Зачем {to} понадобился {player} именно сейчас? Логика сделки неочевидна: состав и так укомплектован, а цена выглядит завышенной.',
      'Это тот случай, когда говорят: посмотрим. {player} — неплохой игрок, но его роль в {to} пока туманна.',
      'Непонятный трансфер. {to} мог бы закрыть более важную позицию, а {player} рискует застрять в ротации.',
      'Пока не вижу картины, как {player} вписывается в {to}. Сумма солидная, а под эту роль у клуба уже есть исполнители.',
    ],
  };

  static const List<String> _fanReactions = [
    'В соцсетях болельщики {to} уже спорят, станет ли {player} усилением или очередной ошибкой на трансферном рынке.',
    'Фанаты {to} встретили новость о {player} неоднозначно: часть ждёт быстрого усиления, часть напоминает, что адаптация займёт время.',
    'Бывшие партнёры {player} желают ему удачи, а болельщики {to} требуют, чтобы новичок доказывал пользу на поле, а не в пресс-релизах.',
    'В околофутбольных чатах уже шутят, что {to} снова взялся за перестройку, но к переходу {player} в целом относятся с интересом.',
    'Ультрас {to} просят не делать поспешных выводов: {player} получит время, но обещания в клубе любят подкреплять игрой.',
  ];

  static List<NewsOpinion> build({
    required GameData data,
    required CareerState state,
    required TransferRecord record,
    required Player player,
    required Club? fromClub,
    required Club toClub,
  }) {
    final rng = Random(
      stableHash(
        'transfer_opinions|${record.id}|${state.careerSeed}|${toClub.id}',
      ),
    );
    final roster = <Player>[];
    for (final entry in state.players.entries) {
      if (entry.value.clubId != toClub.id || entry.key == player.id) continue;
      final candidate = data.playerById(entry.key);
      if (candidate != null) roster.add(candidate);
    }
    roster.sort((a, b) => b.overall.compareTo(a.overall));

    var squadLevel = toClub.squadOverall.toDouble();
    if (roster.isNotEmpty) {
      final top = roster.take(11).toList(growable: false);
      squadLevel =
          top.fold<double>(0, (sum, item) => sum + item.overall) / top.length;
    }
    final sameSlot = roster
        .where((item) => item.primaryPosition == player.primaryPosition)
        .toList(growable: false);
    final sameGroup = roster
        .where((item) => item.positionGroup == player.positionGroup)
        .toList(growable: false);
    final bestAtSlot = sameSlot.isEmpty
        ? 0
        : sameSlot.map((item) => item.overall).reduce(max);
    final solvesNeed =
        sameSlot.length < 2 ||
        (bestAtSlot > 0 &&
            bestAtSlot < squadLevel &&
            player.overall > bestAtSlot) ||
        sameGroup.length <= 2;
    final strengthens =
        player.overall >= squadLevel - 0.5 ||
        player.overall >= toClub.squadOverall ||
        (player.age <= 22 && player.potential - player.overall >= 7);

    final playerState = state.playerState(player.id);
    final marketValue = max(
      playerState?.marketValueEur ?? player.marketValueEur,
      1,
    );
    final paidFee = record.isLoan ? record.loanFeeEur : record.feeEur.abs();
    final overpay =
        !record.isLoan &&
        record.fromClubId != null &&
        record.feeEur > marketValue * 1.3 &&
        record.feeEur >= 5000000;
    final bargain =
        !record.isLoan &&
        record.fromClubId != null &&
        record.feeEur > 0 &&
        record.feeEur < marketValue * 0.78;
    final isYoung = player.age <= 22;
    final isVeteran = player.age >= 31;
    final stepUp =
        fromClub == null || toClub.reputation > fromClub.reputation + 2;
    final stepDown =
        fromClub != null && toClub.reputation < fromClub.reputation - 2;

    final weights = <String, double>{
      'strengthen': 1.0,
      'doubt': 1.0,
      'need': 1.0,
      'unclear': 1.0,
    };
    if (solvesNeed) weights['need'] = weights['need']! + 3.0;
    if (strengthens) {
      weights['strengthen'] = weights['strengthen']! + 2.6;
    } else {
      weights['doubt'] = weights['doubt']! + 1.5;
      weights['unclear'] = weights['unclear']! + 0.8;
    }
    if (overpay) {
      weights['doubt'] = weights['doubt']! + 1.8;
      weights['unclear'] = weights['unclear']! + 1.6;
      weights['strengthen'] = weights['strengthen']! - 0.5;
    }
    if (bargain) weights['strengthen'] = weights['strengthen']! + 1.6;
    if (isYoung) {
      weights['unclear'] = weights['unclear']! + 1.0;
      weights['strengthen'] = weights['strengthen']! + 0.6;
    }
    if (isVeteran) {
      weights['doubt'] = weights['doubt']! + 1.4;
      weights['unclear'] = weights['unclear']! + 0.6;
    }
    if (record.isLoan) {
      weights['unclear'] = weights['unclear']! + 0.5;
      weights['need'] = weights['need']! + 0.7;
    }
    if (fromClub == null) weights['strengthen'] = weights['strengthen']! + 0.8;
    if (stepUp) {
      weights['strengthen'] = weights['strengthen']! + 0.7;
    } else if (stepDown) {
      weights['doubt'] = weights['doubt']! + 0.8;
      weights['unclear'] = weights['unclear']! + 0.7;
    }
    if (!record.isLoan && paidFee >= 40000000) {
      weights['doubt'] = weights['doubt']! + 0.5;
      weights['unclear'] = weights['unclear']! + 0.4;
    }
    for (final key in weights.keys.toList()) {
      weights[key] = max(0.15, weights[key]!);
    }

    final expertPool = List.of(_experts)..shuffle(rng);
    final count =
        (1 +
                (rng.nextDouble() < 0.62 ? 1 : 0) +
                (rng.nextDouble() < 0.28 ? 1 : 0))
            .clamp(1, 3);
    final slots = <String, String>{
      'player': player.shortName,
      'to': '«${toClub.name}»',
      'from': fromClub == null ? 'свободный агент' : '«${fromClub.name}»',
      'position': positionFullLabel(player.primaryPosition).toLowerCase(),
      'quality': _qualityPhrase(player),
      'price': formatEuroShort(
        record.isLoan
            ? record.loanFeeEur
            : (record.fromClubId == null ? 0 : record.feeEur.abs()),
      ),
    };

    final opinions = <NewsOpinion>[];
    String? previousVerdict;
    for (var i = 0; i < count; i++) {
      final expert = expertPool[i % expertPool.length];
      final stepWeights = Map<String, double>.of(weights);
      if (previousVerdict != null) {
        stepWeights[previousVerdict] = stepWeights[previousVerdict]! * 0.3;
      }
      final verdict = _pickVerdict(rng, stepWeights);
      final templates = _templates[verdict]!;
      final quote = _fill(templates[rng.nextInt(templates.length)], slots);
      opinions.add(
        NewsOpinion(
          author: expert.$1,
          role: expert.$2,
          verdict: verdict,
          quote: quote,
        ),
      );
      previousVerdict = verdict;
    }
    return opinions;
  }

  static String fanLine({
    required TransferRecord record,
    required CareerState state,
    required Player player,
    required Club? fromClub,
    required Club toClub,
  }) {
    final rng = Random(
      stableHash('transfer_fan|${record.id}|${state.careerSeed}'),
    );
    final slots = <String, String>{
      'player': player.shortName,
      'to': '«${toClub.name}»',
      'from': fromClub == null ? 'свободный агент' : '«${fromClub.name}»',
    };
    return _fill(_fanReactions[rng.nextInt(_fanReactions.length)], slots);
  }

  static String _qualityPhrase(Player player) {
    switch (player.positionGroup) {
      case 'GK':
        return 'надёжность на линии и уверенность на выходах';
      case 'DEF':
        return 'надёжность в обороне и умение читать игру';
      case 'MID':
        return 'видение поля и контроль темпа';
      default:
        return 'хладнокровие в завершении и движение без мяча';
    }
  }

  static String _pickVerdict(Random rng, Map<String, double> weights) {
    final total = weights.values.fold<double>(0, (sum, value) => sum + value);
    var roll = rng.nextDouble() * total;
    for (final entry in weights.entries) {
      roll -= entry.value;
      if (roll <= 0) return entry.key;
    }
    return weights.keys.last;
  }

  static String _fill(String template, Map<String, String> slots) =>
      template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
        final key = match.group(1)!;
        return slots[key] ?? match.group(0)!;
      });
}
