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

  /// В лигах без вылета (Испания, Германия, Франция, Италия) используем
  /// условную зону вылета из трёх команд для целей совета.
  static int effectiveRelegationSpots(League league) {
    if (league.relegationSpots > 0) return league.relegationSpots;
    final n = league.clubIds.length;
    return n >= 18 ? 3 : 2;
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
      if (expected <= 6) {
        return BoardObjective(
          type: 'promotion',
          text: 'Выйти в Английскую Премьер-лигу',
          target: league.promotionSpots,
        );
      }
      if (expected <= half + 2) {
        return BoardObjective(
          type: 'topHalf',
          text: 'Финишировать в верхней половине Чемпионшипа',
          target: half,
        );
      }
      return BoardObjective(type: 'avoidRelegation', text: 'Сохранить место в Чемпионшипе', target: safe);
    }

    if (expected <= 2) {
      return const BoardObjective(type: 'title', text: 'Выиграть чемпионат', target: 1);
    }
    if (expected <= 5) {
      return const BoardObjective(type: 'top4', text: 'Финишировать в топ-4', target: 4);
    }
    if (expected <= 9) {
      return BoardObjective(type: 'topHalf', text: 'Финишировать в верхней половине таблицы', target: half);
    }
    return BoardObjective(type: 'avoidRelegation', text: 'Сохранить прописку в лиге', target: safe);
  }
}
