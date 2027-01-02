import 'dart:convert';
import 'dart:io';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

Directory _projectRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/assets/data/manifest.json').existsSync()) return dir;
    dir = dir.parent;
  }
  throw StateError('Не найден корень проекта');
}

Map<String, dynamic> _readJson(Directory root, String path) =>
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map)
        .cast<String, dynamic>();

GameData _loadData(Directory root) {
  final manifest = _readJson(root, 'assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((key, value) {
    playersFiles[key.toString()] = _readJson(root, value.toString());
  });
  (files['fixtures'] as Map).forEach((key, value) {
    fixturesFiles[key.toString()] = _readJson(root, value.toString());
  });
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: files['freeAgents'] == null
        ? null
        : _readJson(root, files['freeAgents'] as String),
  );
}

void _finish(ContinuousMatchSession session) {
  var guard = 0;
  while (session.phase != MatchPhase.finished && guard++ < 100000) {
    if (session.phase == MatchPhase.halfTime) {
      session.startSecondHalf();
      continue;
    }
    session.advance(0.5);
  }
}

void main() {
  late GameData data;
  const arsenalId = 'club:eng_arsenal';

  setUpAll(() {
    data = _loadData(_projectRoot()).cloneForCareer();
  });

  CareerState newCareer() => CareerState.create(
        data: data,
        clubId: arsenalId,
        coachName: 'Тест',
        coachNationality: 'Россия',
        coachAge: 35,
        careerSeed: 11,
      );

  test('плановая замена выполняется помощником в указанную минуту', () {
    final state = newCareer();
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final resolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: arsenalId,
      plan: state.tacticalPlan,
      useUserSelection: true,
    );
    final out = resolved.slots.firstWhere((s) => s.slot != 'GK').player;
    final incoming = resolved.bench.firstWhere(
      (p) => p.primaryPosition != 'GK' && p.positionGroup != 'GK',
    );
    state.applyTacticalPlan(
      state.tacticalPlan.copyWith(
        lineup: [for (final s in resolved.slots) s.player.id],
        bench: [for (final p in resolved.bench) p.id],
        plannedSubstitutions: [
          PlannedSubstitution(minute: 60, outPlayerId: out.id, inPlayerId: incoming.id),
        ],
      ),
    );

    final session = ContinuousMatchSession(data: data, state: state, fixture: fixture);
    _finish(session);
    final report = session.report!;
    final subEvent = report.events.where(
      (e) =>
          e.type == MatchEventType.substitution &&
          e.clubId == arsenalId &&
          e.playerInId == incoming.id,
    );
    expect(subEvent, isNotEmpty, reason: 'плановая замена должна попасть в отчёт');
    expect(subEvent.first.minute, greaterThanOrEqualTo(60));
    expect(subEvent.first.playerId, out.id);
  });

  test('помощник подбирает замену, если указанный игрок уже недоступен', () {
    final state = newCareer();
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final resolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: arsenalId,
      plan: state.tacticalPlan,
      useUserSelection: true,
    );
    final incoming = resolved.bench.firstWhere(
      (p) => p.primaryPosition != 'GK' && p.positionGroup != 'GK',
    );
    state.applyTacticalPlan(
      state.tacticalPlan.copyWith(
        lineup: [for (final s in resolved.slots) s.player.id],
        bench: [for (final p in resolved.bench) p.id],
        plannedSubstitutions: [
          PlannedSubstitution(
            minute: 55,
            outPlayerId: 'player:does_not_exist',
            inPlayerId: incoming.id,
          ),
        ],
      ),
    );

    final session = ContinuousMatchSession(data: data, state: state, fixture: fixture);
    _finish(session);
    final report = session.report!;
    expect(
      report.events.any(
        (e) =>
            e.type == MatchEventType.substitution &&
            e.clubId == arsenalId &&
            e.playerInId == incoming.id,
      ),
      isTrue,
      reason: 'запасной из плана всё равно должен выйти на поле',
    );
  });

  test('план замен сохраняется в сейве и очищается после матча', () {
    final state = newCareer();
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final resolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: arsenalId,
      plan: state.tacticalPlan,
      useUserSelection: true,
    );
    final out = resolved.slots.firstWhere((s) => s.slot != 'GK').player;
    final incoming = resolved.bench.firstWhere(
      (p) => p.primaryPosition != 'GK' && p.positionGroup != 'GK',
    );
    state.plannedSubstitutions.add(
      PlannedSubstitution(minute: 70, outPlayerId: out.id, inPlayerId: incoming.id),
    );
    final restored = SaveCodec.decode(SaveCodec.encode(state));
    expect(restored.plannedSubstitutions, hasLength(1));
    expect(restored.plannedSubstitutions.first.minute, 70);
    expect(restored.plannedSubstitutions.first.outPlayerId, out.id);
    expect(restored.plannedSubstitutions.first.inPlayerId, incoming.id);
    expect(restored.tacticalPlan.plannedSubstitutions, hasLength(1));

    final session = ContinuousMatchSession(data: data, state: restored, fixture: fixture);
    _finish(session);
    final applied = CareerEngine.completePendingUserMatch(data, restored, session.report!);
    expect(applied, isNotNull);
    expect(restored.plannedSubstitutions, isEmpty);
  });
}
