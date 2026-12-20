import 'game_data.dart';
import 'league.dart';

/// Запись журнала доверия совета директоров: когда, на сколько и почему изменилось.
class BoardConfidenceEvent {
  const BoardConfidenceEvent({
    required this.date,
    required this.delta,
    required this.confidenceAfter,
    required this.reason,
  });

  final String date;
  final int delta;
  final int confidenceAfter;
  final String reason;

  Map<String, dynamic> toJson() => {
        'date': date,
        'delta': delta,
        'confidenceAfter': confidenceAfter,
        'reason': reason,
      };

  factory BoardConfidenceEvent.fromJson(Map<String, dynamic> json) => BoardConfidenceEvent(
        date: json['date'] as String? ?? '',
        delta: (json['delta'] as num?)?.toInt() ?? 0,
        confidenceAfter: (json['confidenceAfter'] as num?)?.toInt() ?? 0,
        reason: json['reason'] as String? ?? '',
      );
}

/// Цель совета директоров на сезон.
class BoardObjective {
  const BoardObjective({required this.type, required this.text, required this.target});

  final String type;
  final String text;

  /// Максимально допустимое итоговое место (включительно).
  final int target;
}

/// Правила назначения целей совета директоров по силе клуба в лиге.
class BoardObjectiveRules {
  const BoardObjectiveRules._();

  /// Ожидаемое место клуба: позиция по репутации среди клубов лиги.
  static int expectedRank(GameData data, String leagueId, String clubId) {
    final league = data.leagueById(leagueId);
    if (league == null) return 1;
    final ids = List<String>.of(league.clubIds);
    ids.sort((a, b) {
      final repA = data.clubById(a)?.reputation ?? 50;
      final repB = data.clubById(b)?.reputation ?? 50;
      final byRep = repB.compareTo(repA);
      if (byRep != 0) return byRep;
      return a.compareTo(b);
    });
    final index = ids.indexOf(clubId);
    return index < 0 ? 1 : index + 1;
  }

  /// Реальная зона вылета строго по правилам лиги. Для закрытых лиг
  /// (без второго дивизиона в датасете) это 0 — фиктивный вылет не используется.
  static int effectiveRelegationSpots(League league) => league.relegationSpots;

  static League? _upperDivision(GameData data, League league) {
    if (league.tier <= 1) return null;
    for (final candidate in data.leagues) {
      if (candidate.country == league.country && candidate.tier == league.tier - 1) {
        return candidate;
      }
    }
    return null;
  }

  static BoardObjective objectiveFor(GameData data, String leagueId, String clubId) {
    final league = data.leagueById(leagueId);
    if (league == null || league.clubIds.isEmpty) {
      return const BoardObjective(type: 'topHalf', text: 'Финишировать в верхней половине таблицы', target: 10);
    }
    final n = league.clubIds.length;
    final expected = expectedRank(data, leagueId, clubId);
    final rel = effectiveRelegationSpots(league);
    final safe = n - rel;
    final half = (n / 2).round();

    if (league.promotionSpots > 0) {
      final upper = _upperDivision(data, league);
      final upperName = upper?.name ?? 'высший дивизион';
      if (expected <= 6) {
        return BoardObjective(
          type: 'promotion',
          text: 'Выйти в $upperName',
          target: league.promotionSpots,
        );
      }
      if (expected <= half + 2) {
        return BoardObjective(
          type: 'topHalf',
          text: 'Финишировать в верхней половине турнирной таблицы (${league.name})',
          target: half,
        );
      }
      // Нижняя половина таблицы: если вылет из дивизиона реально существует
      // (в том числе через пул нижнего дивизиона), цель — сохранить прописку.
      if (rel > 0) {
        return BoardObjective(
          type: 'avoidRelegation',
          text: 'Сохранить прописку в лиге (${league.name})',
          target: safe,
        );
      }
      final midTarget = n >= 18 ? n - 3 : n - 2;
      return BoardObjective(
        type: 'midTable',
        text: 'Финишировать не ниже $midTarget-го места в ${league.name}',
        target: midTarget,
      );
    }

    if (expected <= 2) {
      return const BoardObjective(type: 'title', text: 'Выиграть чемпионат', target: 1);
    }
    if (expected <= 5) {
      return const BoardObjective(type: 'top4', text: 'Финишировать в топ-4', target: 4);
    }
    if (expected <= 9) {
      return BoardObjective(
        type: 'topHalf',
        text: 'Финишировать в верхней половине таблицы (${league.name})',
        target: half,
      );
    }
    if (rel > 0) {
      return BoardObjective(
        type: 'avoidRelegation',
        text: 'Сохранить прописку в лиге (${league.name})',
        target: safe,
      );
    }
    // Закрытая лига: вылета не существует, поэтому цель — конкретное место,
    // а не фиктивное «избежание вылета».
    final midTarget = n >= 18 ? n - 3 : n - 2;
    return BoardObjective(
      type: 'midTable',
      text: 'Финишировать не ниже $midTarget-го места в ${league.name}',
      target: midTarget,
    );
  }
}
