import '../models/career_state.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';
import 'team_talk_engine.dart';

/// Шаг матчевого дня и его статус.
class MatchDayStep {
  const MatchDayStep({
    required this.id,
    required this.label,
    required this.status,
  });

  final String id;
  final String label;

  /// `done` | `available` | `optional`.
  final String status;

  bool get isDone => status == 'done';
  bool get isAvailable => status == 'available';
  bool get isOptional => status == 'optional';

  String get statusLabel => switch (status) {
        'done' => 'сделано',
        'available' => 'доступно',
        _ => 'необязательно',
      };

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'status': status};
}

/// Собирает компактную цепочку шагов матчевого дня для карточки следующего
/// матча: Пресса · Установка · Подготовка · Матч · Разбор · Пресса после.
class MatchDayStepsEngine {
  const MatchDayStepsEngine._();

  static bool hasPrePress(CareerState state, String fixtureId) {
    if (fixtureId.isEmpty) return false;
    return state.pressHistory.any((r) => r.fixtureId == fixtureId && r.preMatch);
  }

  static bool hasPostPress(CareerState state, String fixtureId) {
    if (fixtureId.isEmpty) return false;
    return state.pressHistory.any((r) => r.fixtureId == fixtureId && !r.preMatch);
  }

  static bool hasTalk(CareerState state, String fixtureId, {bool talkDone = false}) {
    if (talkDone) return true;
    if (fixtureId.isEmpty) return false;
    return TeamTalkEngine.lastPreMatchRecord(state, fixtureId) != null;
  }

  static List<MatchDayStep> build(
    GameData data,
    CareerState state,
    Fixture fixture, {
    bool talkDone = false,
    bool analysisDone = false,
  }) {
    final today = DateTime(state.date.year, state.date.month, state.date.day);
    final fixtureDate = DateTime.tryParse(fixture.date);
    var near = false;
    if (fixtureDate != null) {
      final day = DateTime(fixtureDate.year, fixtureDate.month, fixtureDate.day);
      final diff = day.difference(today).inDays;
      near = diff >= 0 && diff <= 1;
    }
    final played = state.results.containsKey(fixture.id);
    final lastReport = state.lastMatchReport;
    final reportForFixture = played && lastReport?.fixtureId == fixture.id;
    final prePressDone = hasPrePress(state, fixture.id);
    final talkReady = hasTalk(state, fixture.id, talkDone: talkDone);
    final postPressDone = hasPostPress(state, fixture.id);

    String pressStatus;
    if (prePressDone) {
      pressStatus = 'done';
    } else if (near) {
      pressStatus = 'available';
    } else {
      pressStatus = 'optional';
    }

    String talkStatus;
    if (talkReady) {
      talkStatus = 'done';
    } else if (near) {
      talkStatus = 'available';
    } else {
      talkStatus = 'optional';
    }

    String prepStatus;
    if (analysisDone) {
      prepStatus = 'done';
    } else if (near) {
      prepStatus = 'available';
    } else {
      prepStatus = 'optional';
    }

    String matchStatus;
    if (played) {
      matchStatus = 'done';
    } else if (near) {
      matchStatus = 'available';
    } else {
      matchStatus = 'optional';
    }

    String reviewStatus;
    if (reportForFixture) {
      reviewStatus = 'done';
    } else {
      reviewStatus = 'optional';
    }

    String postPressStatus;
    if (postPressDone) {
      postPressStatus = 'done';
    } else if (reportForFixture) {
      postPressStatus = 'available';
    } else {
      postPressStatus = 'optional';
    }

    return [
      MatchDayStep(id: 'press', label: 'Пресса', status: pressStatus),
      MatchDayStep(id: 'talk', label: 'Установка', status: talkStatus),
      MatchDayStep(id: 'prep', label: 'Подготовка', status: prepStatus),
      MatchDayStep(id: 'match', label: 'Матч', status: matchStatus),
      MatchDayStep(id: 'review', label: 'Разбор', status: reviewStatus),
      MatchDayStep(id: 'post_press', label: 'Пресса после', status: postPressStatus),
    ];
  }
}
