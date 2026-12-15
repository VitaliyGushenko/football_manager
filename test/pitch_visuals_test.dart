import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/features/match/pitch_view.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

MatchBeat _beat({
  BeatKind kind = BeatKind.progression,
  String possessionClubId = 'club:a',
  List<BallKeyframe> ballPath = const [BallKeyframe(0, 0.2, 0.5), BallKeyframe(1, 0.3, 0.5)],
  List<BeatEvent> events = const [],
}) {
  return MatchBeat(
    index: 1,
    startSecond: 0,
    endSecond: 10,
    kind: kind,
    homePossession: possessionClubId == 'club:a',
    possessionClubId: possessionClubId,
    ballPath: ballPath,
    startAnchors: const {
      'p1': PitchPoint(0.2, 0.5),
      'p2': PitchPoint(0.6, 0.5),
      'p3': PitchPoint(0.9, 0.5),
    },
    endAnchors: const {
      'p1': PitchPoint(0.25, 0.5),
      'p2': PitchPoint(0.6, 0.5),
      'p3': PitchPoint(0.7, 0.5),
    },
    events: events,
    homeScore: 0,
    awayScore: 0,
  );
}

void main() {
  test('2D: подпись владения зависит от possessionClubId и фазы', () {
    expect(
      LivePitchVisuals.possessionLabel(
        beat: _beat(possessionClubId: 'club:a'),
        userClubId: 'club:a',
        phase: MatchPhase.firstHalf,
      ),
      'Наша атака →',
    );
    expect(
      LivePitchVisuals.possessionLabel(
        beat: _beat(possessionClubId: 'club:b'),
        userClubId: 'club:a',
        phase: MatchPhase.firstHalf,
      ),
      'Атака соперника ←',
    );
    expect(
      LivePitchVisuals.possessionLabel(
        beat: _beat(possessionClubId: 'club:b'),
        userClubId: 'club:a',
        phase: MatchPhase.halfTime,
      ),
      'Стандарт',
    );
    expect(
      LivePitchVisuals.possessionLabel(
        beat: _beat(kind: BeatKind.kickoff, possessionClubId: 'club:a'),
        userClubId: 'club:a',
        phase: MatchPhase.firstHalf,
      ),
      'Стандарт',
    );
  });

  test('2D: стиль следа мяча различает короткий пас, длинную передачу и удар', () {
    final short = _beat(ballPath: const [BallKeyframe(0, 0.2, 0.5), BallKeyframe(1, 0.3, 0.5)]);
    final long = _beat(ballPath: const [BallKeyframe(0, 0.2, 0.5), BallKeyframe(1, 0.8, 0.5)]);
    final shot = _beat(
      kind: BeatKind.shot,
      ballPath: const [BallKeyframe(0, 0.8, 0.5), BallKeyframe(1, 0.95, 0.5)],
      events: const [
        BeatEvent(offset: 0.4, type: BeatEventType.shot, text: 'Удар'),
      ],
    );
    expect(LivePitchVisuals.trailStyle(short), BallTrailStyle.shortPass);
    expect(LivePitchVisuals.trailStyle(long), BallTrailStyle.longPass);
    expect(LivePitchVisuals.trailStyle(shot), BallTrailStyle.shot);
  });

  test('2D: владелец, адресат и вспышка события вычисляются детерминированно', () {
    final goal = _beat(
      kind: BeatKind.goal,
      ballPath: const [BallKeyframe(0, 0.2, 0.5), BallKeyframe(1, 0.9, 0.5)],
      events: const [
        BeatEvent(offset: 0.5, type: BeatEventType.goal, text: 'Гол', playerId: 'p3'),
      ],
    );
    expect(LivePitchVisuals.ownerId(goal), 'p1');
    expect(LivePitchVisuals.targetId(goal), 'p3');
    expect(LivePitchVisuals.flashEvent(goal, 0.55), isNotNull);
    expect(LivePitchVisuals.flashIntensity(goal, 0.55), greaterThan(0));
    expect(LivePitchVisuals.flashIntensity(goal, 0.95), 0);

    final pass = _beat();
    expect(LivePitchVisuals.ownerId(pass), 'p1');
    expect(LivePitchVisuals.targetId(pass), isNot('p1'));
  });

  test('визуальный код поля не использует Random и не трогает поток случайности', () {
    for (final path in ['lib/features/match/pitch_view.dart', 'lib/features/match/live_match_screen.dart']) {
      final source = File('${Directory.current.path}/$path').readAsStringSync();
      expect(source.contains('Random'), isFalse, reason: '$path не должен использовать Random');
      expect(source.contains('nextDouble'), isFalse, reason: '$path не должен вызывать RNG');
      expect(source.contains('nextInt'), isFalse, reason: '$path не должен вызывать RNG');
    }
  });
}
