import '../tactics/pitch_zones.dart';
import '../tactics/player_instructions.dart';


/// Фаза матча.
enum MatchPhase { firstHalf, halfTime, secondHalf, finished }

/// Основной характер такта матча.
enum BeatKind {
  kickoff,
  buildUp,
  progression,
  entry,
  shot,
  goal,
  foul,
  card,
  injury,
  substitution,
  tactics,
  halftime,
  fulltime,
}

/// Тип события внутри такта.
enum BeatEventType {
  commentary,
  kickoff,
  goal,
  shot,
  save,
  miss,
  woodwork,
  block,
  entry,
  turnover,
  foul,
  yellowCard,
  redCard,
  injury,
  substitution,
  tactical,
  halftime,
  fulltime,
  info,
}

/// Замена, запрошенная тренером.
class MatchSubstitution {
  const MatchSubstitution({required this.outPlayerId, required this.inPlayerId});

  final String outPlayerId;
  final String inPlayerId;

  @override
  bool operator ==(Object other) =>
      other is MatchSubstitution && other.outPlayerId == outPlayerId && other.inPlayerId == inPlayerId;

  @override
  int get hashCode => Object.hash(outPlayerId, inPlayerId);
}

/// Изменения, которые тренер вносит в игру. Применяются перед следующим тактом.
class CoachOrders {
  const CoachOrders({
    this.formation,
    this.mentality,
    this.pressing,
    this.tempo,
    this.width,
    this.passingStyle,
    this.defensiveLine,
    this.attackFocus,
    this.playerDuties,
    this.playerInstructions,
    this.substitutions = const [],
    this.note = '',
  });

  final String? formation;
  final String? mentality;
  final int? pressing;
  final int? tempo;
  final int? width;
  final int? passingStyle;
  final int? defensiveLine;
  final String? attackFocus;

  /// Новые роли для перечисленных игроков (ключ — id игрока).
  final Map<String, PlayerDuty>? playerDuties;

  /// Новые наборы указаний для перечисленных игроков (пустой список — снять все).
  final Map<String, List<PlayerInstruction>>? playerInstructions;
  final List<MatchSubstitution> substitutions;

  /// Произвольная пометка инициатора (например, id рекомендации помощника).
  final String note;

  bool get isEmpty =>
      formation == null &&
      mentality == null &&
      pressing == null &&
      tempo == null &&
      width == null &&
      passingStyle == null &&
      defensiveLine == null &&
      attackFocus == null &&
      playerDuties == null &&
      playerInstructions == null &&
      substitutions.isEmpty;
}

/// Ключевая точка траектории мяча. Координаты — в системе показа (пользователь
/// всегда атакует слева направо): x = 0 — его ворота, x = 1 — чужие.
class BallKeyframe {
  const BallKeyframe(this.offset, this.x, this.y);

  final double offset;
  final double x;
  final double y;
}

/// Событие внутри такта: комментарий, гол, карточка, замена и т. д.
class BeatEvent {
  const BeatEvent({
    required this.offset,
    required this.type,
    required this.text,
    this.clubId,
    this.playerId,
    this.playerName,
    this.assistPlayerId,
    this.assistPlayerName,
    this.playerInId,
    this.playerInName,
    this.important = false,
  });

  /// Доля времени такта 0..1, когда событие появляется в ленте.
  final double offset;
  final BeatEventType type;
  final String text;
  final String? clubId;
  final String? playerId;
  final String? playerName;
  final String? assistPlayerId;
  final String? assistPlayerName;
  final String? playerInId;
  final String? playerInName;
  final bool important;
}

/// Один синхронизированный такт матча: движение мяча, позиции игроков и события.
class MatchBeat {
  const MatchBeat({
    required this.index,
    required this.startSecond,
    required this.endSecond,
    required this.kind,
    required this.homePossession,
    required this.possessionClubId,
    required this.ballPath,
    required this.startAnchors,
    required this.endAnchors,
    required this.events,
    required this.homeScore,
    required this.awayScore,
    this.playerTracks = const {},
  });

  final int index;

  /// Внутреннее время матча в секундах (с учётом компенсированного).
  final int startSecond;
  final int endSecond;
  final BeatKind kind;
  final bool homePossession;
  final String possessionClubId;

  /// Траектория мяча в координатах показа.
  final List<BallKeyframe> ballPath;

  /// Позиции всех игроков на поле в начале и конце такта (id → точка в координатах показа).
  final Map<String, PitchPoint> startAnchors;
  final Map<String, PitchPoint> endAnchors;

  /// Индивидуальные траектории ключевых игроков такта (например, бьющего,
  /// который прибегает к мячу раньше, чем тот долетит до ворот). Координаты —
  /// в системе показа; если игрока нет в map, используется линейный путь
  /// startAnchors → endAnchors с лёгкой дугой.
  final Map<String, List<BallKeyframe>> playerTracks;
  final List<BeatEvent> events;
  final int homeScore;
  final int awayScore;

  int get durationSeconds => endSecond - startSecond;

  /// Внутреннее время матча в момент прогресса 0..1.
  int secondAt(double progress) {
    final p = progress.clamp(0.0, 1.0);
    return (startSecond + (endSecond - startSecond) * p).round();
  }
}

/// Игрок на поле в текущем снимке матча.
class MatchPlayerInfo {
  const MatchPlayerInfo({
    required this.playerId,
    required this.name,
    required this.shortName,
    required this.squadNumber,
    required this.positionGroup,
    required this.slot,
    required this.slotIndex,
    required this.energy,
    required this.yellowCards,
    required this.sentOff,
    required this.injured,
    required this.duty,
  });

  final String playerId;
  final String name;
  final String shortName;
  final int? squadNumber;
  final String positionGroup;
  final String slot;
  final int slotIndex;
  final double energy;
  final int yellowCards;
  final bool sentOff;
  final bool injured;
  final PlayerDuty duty;
}

/// Игрок скамейки в снимке матча.
class MatchBenchInfo {
  const MatchBenchInfo({
    required this.playerId,
    required this.name,
    required this.shortName,
    required this.squadNumber,
    required this.positionGroup,
    required this.primaryPosition,
  });

  final String playerId;
  final String name;
  final String shortName;
  final int? squadNumber;
  final String positionGroup;
  final String primaryPosition;
}

/// Накопленные наблюдаемые показатели команды в матче.
class TeamLiveMetrics {
  const TeamLiveMetrics({
    required this.clubId,
    required this.possessionSeconds,
    required this.possessions,
    required this.turnoversOwnThird,
    required this.finalThirdEntriesByChannel,
    required this.shotsByChannel,
    required this.shots,
    required this.shotsOnTarget,
    required this.goals,
    required this.corners,
    required this.fouls,
    required this.yellowCards,
    required this.redCards,
    required this.injuries,
    required this.xg,
    this.passes = 0,
    this.completedPasses = 0,
    this.longPasses = 0,
    this.completedLongPasses = 0,
    this.dribbles = 0,
    this.successfulDribbles = 0,
    this.interceptions = 0,
  });

  final String clubId;
  final double possessionSeconds;

  /// Число владений команды (тактов с мячом).
  final int possessions;

  /// Потери в своей трети (не считая фолов).
  final int turnoversOwnThird;
  final Map<PitchChannel, int> finalThirdEntriesByChannel;
  final Map<PitchChannel, int> shotsByChannel;
  final int shots;
  final int shotsOnTarget;
  final int goals;
  final int corners;
  final int fouls;
  final int yellowCards;
  final int redCards;
  final int injuries;
  final double xg;
  final int passes;
  final int completedPasses;
  final int longPasses;
  final int completedLongPasses;
  final int dribbles;
  final int successfulDribbles;
  final int interceptions;

  int get finalThirdEntries => finalThirdEntriesByChannel.values.fold<int>(0, (a, b) => a + b);

  TeamLiveMetrics copyWith({
    String? clubId,
    double? possessionSeconds,
    int? possessions,
    int? turnoversOwnThird,
    Map<PitchChannel, int>? finalThirdEntriesByChannel,
    Map<PitchChannel, int>? shotsByChannel,
    int? shots,
    int? shotsOnTarget,
    int? goals,
    int? corners,
    int? fouls,
    int? yellowCards,
    int? redCards,
    int? injuries,
    double? xg,
    int? passes,
    int? completedPasses,
    int? longPasses,
    int? completedLongPasses,
    int? dribbles,
    int? successfulDribbles,
    int? interceptions,
  }) {
    return TeamLiveMetrics(
      clubId: clubId ?? this.clubId,
      possessionSeconds: possessionSeconds ?? this.possessionSeconds,
      possessions: possessions ?? this.possessions,
      turnoversOwnThird: turnoversOwnThird ?? this.turnoversOwnThird,
      finalThirdEntriesByChannel: finalThirdEntriesByChannel ?? this.finalThirdEntriesByChannel,
      shotsByChannel: shotsByChannel ?? this.shotsByChannel,
      shots: shots ?? this.shots,
      shotsOnTarget: shotsOnTarget ?? this.shotsOnTarget,
      goals: goals ?? this.goals,
      corners: corners ?? this.corners,
      fouls: fouls ?? this.fouls,
      yellowCards: yellowCards ?? this.yellowCards,
      redCards: redCards ?? this.redCards,
      injuries: injuries ?? this.injuries,
      xg: xg ?? this.xg,
      passes: passes ?? this.passes,
      completedPasses: completedPasses ?? this.completedPasses,
      longPasses: longPasses ?? this.longPasses,
      completedLongPasses: completedLongPasses ?? this.completedLongPasses,
      dribbles: dribbles ?? this.dribbles,
      successfulDribbles: successfulDribbles ?? this.successfulDribbles,
      interceptions: interceptions ?? this.interceptions,
    );
  }

  /// Входы в финальную треть по коридорам: 0 — левый, 1 — центр, 2 — правый.
  int corridorEntries(int corridor) {
    switch (corridor) {
      case 0:
        return (finalThirdEntriesByChannel[PitchChannel.leftFlank] ?? 0) +
            (finalThirdEntriesByChannel[PitchChannel.leftHalfSpace] ?? 0);
      case 2:
        return (finalThirdEntriesByChannel[PitchChannel.rightFlank] ?? 0) +
            (finalThirdEntriesByChannel[PitchChannel.rightHalfSpace] ?? 0);
      default:
        return finalThirdEntriesByChannel[PitchChannel.center] ?? 0;
    }
  }

  int corridorShots(int corridor) {
    switch (corridor) {
      case 0:
        return (shotsByChannel[PitchChannel.leftFlank] ?? 0) + (shotsByChannel[PitchChannel.leftHalfSpace] ?? 0);
      case 2:
        return (shotsByChannel[PitchChannel.rightFlank] ?? 0) + (shotsByChannel[PitchChannel.rightHalfSpace] ?? 0);
      default:
        return shotsByChannel[PitchChannel.center] ?? 0;
    }
  }
}

/// Снимок состояния матча для интерфейса (после последнего сыгранного такта).
class MatchSnapshot {
  const MatchSnapshot({
    required this.phase,
    required this.clockSeconds,
    required this.homeScore,
    required this.awayScore,
    required this.homePlayers,
    required this.awayPlayers,
    this.homeInactive = const [],
    this.awayInactive = const [],
    required this.homeBench,
    required this.awayBench,
    required this.homeMetrics,
    required this.awayMetrics,
    required this.homeFormation,
    required this.awayFormation,
    required this.userFormation,
    required this.homeSubsMade,
    required this.awaySubsMade,
    required this.userSubsRemaining,
    required this.userMentality,
    required this.userPressing,
    required this.userTempo,
    required this.userWidth,
    required this.userPassingStyle,
    required this.userDefensiveLine,
    required this.userAttackFocus,
  });

  final MatchPhase phase;
  final int clockSeconds;
  final int homeScore;
  final int awayScore;

  /// Игроки на поле (без удалённых и травмированных, заменённых).
  final List<MatchPlayerInfo> homePlayers;
  final List<MatchPlayerInfo> awayPlayers;

  /// Травмированные игроки, которые ещё не заменены вручную.
  final List<MatchPlayerInfo> homeInactive;
  final List<MatchPlayerInfo> awayInactive;
  final List<MatchBenchInfo> homeBench;
  final List<MatchBenchInfo> awayBench;
  final TeamLiveMetrics homeMetrics;
  final TeamLiveMetrics awayMetrics;
  final String homeFormation;
  final String awayFormation;
  final String userFormation;
  final int homeSubsMade;
  final int awaySubsMade;
  final int userSubsRemaining;

  // Текущие командные установки пользователя (для панели тактики).
  final String userMentality;
  final int userPressing;
  final int userTempo;
  final int userWidth;
  final int userPassingStyle;
  final int userDefensiveLine;
  final String userAttackFocus;
}

/// Запись о применённом тактическом изменении.
class MatchChangeRecord {
  const MatchChangeRecord({
    required this.minute,
    required this.clubId,
    required this.changes,
    required this.substitutions,
    this.note = '',
  });

  final int minute;
  final String clubId;
  final List<String> changes;
  final List<MatchSubstitution> substitutions;
  final String note;

  String get summary => changes.join('; ');
}
