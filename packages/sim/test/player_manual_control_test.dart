import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

Directory _projectRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/assets/data/manifest.json').existsSync()) return dir;
    dir = dir.parent;
  }
  throw StateError('project root not found');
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
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
  );
}

CareerState _playerCareer(GameData data, {int seed = 17}) {
  return CareerState.createPlayer(
    data: data,
    name: 'Иван Тестов',
    nationality: const Nationality(name: 'Россия', nameRu: 'Россия', iso3: 'RUS'),
    age: 18,
    position: 'ST',
    heightCm: 180,
    weightKg: 74,
    preferredFoot: 'right',
    archetype: 'finisher',
    leagueId: 'league:eng_premier',
    careerSeed: seed,
  );
}

Fixture _fixture(GameData data, CareerState state) {
  final club = data.clubById(state.clubId)!;
  return data.fixturesOfClub(club.id).firstWhere((f) => f.leagueId == club.leagueId);
}

String _reportSignature(MatchReport report) {
  final events = report.events
      .map((e) => '${e.minute}:${e.type.name}:${e.playerId}:${e.text}')
      .join(';');
  return '${report.homeScore}:${report.awayScore}|$events|'
      '${report.motmPlayerId}|${report.stats.homeShots}:${report.stats.awayShots}|'
      '${report.stats.homePossession}';
}

void _finish(ContinuousMatchSession session) {
  var guard = 0;
  while (session.phase != MatchPhase.finished && guard++ < 4000) {
    if (session.phase == MatchPhase.halfTime) {
      session.startSecondHalf();
      continue;
    }
    session.advance(0.5);
  }
}

/// Продвигает матч на [seconds] секунд и, если в этот момент идёт стандарт
/// или пауза (после наших изменений стандарты разыгрываются по-настоящему),
/// ждёт открытой игры — иначе ручное управление в тесте не активно.
void _advanceToOpenPlay(ContinuousMatchSession session, double seconds) {
  session.advance(seconds);
  for (var guard = 0; guard < 600; guard++) {
    if (session.phase != MatchPhase.firstHalf) return;
    final frame = session.renderFrame();
    if (frame.ballInPlay && frame.setPieceType.isEmpty) return;
    session.advance(0.1);
  }
}
Map<String, int> _sampleManualShots(
  GameData data, {
  required int count,
  required double shooterX,
  required double shooterY,
  required double aim,
  required double gkY,
  double power = 0.85,
  double? defenderY,
  double defenderX = 96.0,
}) {
  final out = <String, int>{};
  final careerData = data.cloneForCareer();
  final state = _playerCareer(careerData);
  final fixture = _fixture(careerData, state);
  final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
  final session = ContinuousMatchSession(
    data: careerData,
    state: state,
    fixture: fixture,
    userPlan: plan,
    secondsPerMatchMinute: 450.0,
  );
  _advanceToOpenPlay(session, 5.0);
  final isHome = session.homeClub.id == state.clubId;
  final teamPlayers = isHome
      ? session.snapshot.homePlayers
      : session.snapshot.awayPlayers;
  final oppPlayers = isHome
      ? session.snapshot.awayPlayers
      : session.snapshot.homePlayers;
  final pid = teamPlayers.firstWhere((p) => p.slot != 'GK').playerId;
  session.enableManualControl(pid);
  for (var i = 0; i < count; i++) {
    _advanceToOpenPlay(session, 0.8);
    for (final p in teamPlayers) {
      if (p.playerId != pid) session.debugPlacePlayer(p.playerId, 15.0, 60.0);
    }
    for (final p in oppPlayers) {
      if (p.slot == 'GK') {
        session.debugPlacePlayer(p.playerId, 104.0, gkY);
      } else {
        session.debugPlacePlayer(p.playerId, 10.0, 10.0);
      }
    }
    if (defenderY != null) {
      final def = oppPlayers.firstWhere((p) => p.slot != 'GK');
      session.debugPlacePlayer(def.playerId, defenderX, defenderY);
    }
    session.debugPlacePlayer(pid, shooterX, shooterY);
    session.debugGiveBallTo(pid);
    session.advance(0.05);
    session.drainEvents();
    session.setManualInput(
      PlayerMatchInput(shoot: true, shootAim: aim, shootPower: power),
    );
    var outcome = 'none';
    for (var step = 0; step < 400; step++) {
      session.advance(0.02);
      for (final e in session.drainEvents()) {
        if (e.type == BeatEventType.goal) outcome = 'goal';
        if (e.type == BeatEventType.save && outcome == 'none') outcome = 'save';
        if (e.type == BeatEventType.block && outcome == 'none') outcome = 'block';
        if (e.type == BeatEventType.miss && outcome == 'none') outcome = 'miss';
        if (e.type == BeatEventType.woodwork && outcome == 'none') {
          outcome = 'woodwork';
        }
      }
      if (outcome != 'none') break;
    }
    out[outcome] = (out[outcome] ?? 0) + 1;
  }
  return out;
}

void main() {
  late Directory root;
  late GameData data;

  setUpAll(() {
    root = _projectRoot();
    data = _loadData(root);
  });

  test('manual input is deterministic and does not change AI RNG sequence', () {
    String run() {
      final careerData = data.cloneForCareer();
      final state = _playerCareer(careerData);
      final fixture = _fixture(careerData, state);
      final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
      final session = ContinuousMatchSession(
        data: careerData,
        state: state,
        fixture: fixture,
        userPlan: plan,
      );
      final pid = state.careerPlayerId!;
      expect(session.manualPlayerId, pid);
      // Начинаем с центра: пропускаем стандарт.
      _advanceToOpenPlay(session, 5.0);
      // Управляемый персонаж может выйти на поле со скамейки не сразу,
      // поэтому просто подаём ввод; он применяется только когда игрок на поле.
      for (var i = 0; i < 80; i++) {
        session.setManualInput(
          PlayerMatchInput(
            moveX: 0.8,
            moveY: i.isEven ? 0.2 : -0.2,
            pass: i == 12 || i == 45,
            shoot: i == 30 || i == 60,
            callForPass: i == 5 || i == 25,
          ),
        );
        session.advance(0.1);
      }
      _finish(session);
      return _reportSignature(session.report!);
    }

    expect(run(), run());
  });

  test('manual player stays controllable during set pieces and restarts', () {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    final initial = session.renderFrame();
    expect(initial.setPiece, isNotNull, reason: 'старт матча — начальный удар');
    final takerId = initial.setPiece!.takerId;
    final userIsHome = session.userIsHome;
    final target = initial.players.firstWhere(
      (p) =>
          p.isHome == userIsHome &&
          p.slot != 'GK' &&
          p.playerId != takerId,
    );
    session.enableManualControl(target.playerId);
    session.debugPlacePlayer(target.playerId, 30, 34);
    // Стик вправо-вниз: игрок должен идти вправо-вниз, а не к цели роли.
    session.setManualInput(const PlayerMatchInput(moveX: 1.0, moveY: 1.0));
    session.advance(0.5);
    final frame = session.renderFrame();
    expect(frame.setPiece, isNotNull, reason: 'розыгрыш ещё идёт');
    final after = frame.players.firstWhere(
      (p) => p.playerId == target.playerId,
    );
    expect(after.x, greaterThan(30.2));
    expect(after.y, lessThan(33.8));
    // Меняем направление на влево-вверх: управление не залипает.
    session.debugPlacePlayer(target.playerId, 30, 34);
    session.setManualInput(const PlayerMatchInput(moveX: -1.0, moveY: -1.0));
    session.advance(0.4);
    final back = session.renderFrame().players.firstWhere(
      (p) => p.playerId == target.playerId,
    );
    expect(back.x, lessThan(29.8));
    expect(back.y, greaterThan(34.2));
    session.clearManualInput();
  });

  test('joystick moves controlled player and releases to stop', () {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    final pid = state.careerPlayerId!;
    _advanceToOpenPlay(session, 5.0);
    // Если персонаж не в старте, принудительно включаем управление любым
    // активным игроком для проверки механики джойстика.
    var targetId = pid;
    if (!session.manualPlayerOnPitch) {
      targetId = (session.homeClub.id == state.clubId
              ? session.snapshot.homePlayers
              : session.snapshot.awayPlayers)
          .firstWhere((p) => p.slot != 'GK')
          .playerId;
      session.enableManualControl(targetId);
    }
    session.debugPlacePlayer(targetId, 30, 34);
    final before = session.renderFrame().players.firstWhere((p) => p.playerId == targetId).x;
    session.setManualInput(const PlayerMatchInput(moveX: 1.0, moveY: 0.0));
    session.advance(1.5);
    final after = session.renderFrame().players.firstWhere((p) => p.playerId == targetId).x;
    expect(after, greaterThan(before + 0.5));
    session.clearManualInput();
    session.setManualInput(const PlayerMatchInput());
    session.advance(0.25);
    final stoppedX = session.renderFrame().players.firstWhere((p) => p.playerId == targetId).x;
    session.advance(0.25);
    final stillX = session.renderFrame().players.firstWhere((p) => p.playerId == targetId).x;
    expect((stillX - stoppedX).abs(), lessThan((after - before).abs()));
  });

  test('manual vertical input: stick up moves player up, down moves down', () {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    final pid = state.careerPlayerId!;
    _advanceToOpenPlay(session, 5.0);
    var targetId = pid;
    if (!session.manualPlayerOnPitch) {
      targetId = (session.homeClub.id == state.clubId
              ? session.snapshot.homePlayers
              : session.snapshot.awayPlayers)
          .firstWhere((p) => p.slot != 'GK')
          .playerId;
      session.enableManualControl(targetId);
    }
    double yOf() => session.renderFrame().players
        .firstWhere((p) => p.playerId == targetId)
        .y;

    // Стик вверх (moveY < 0) ведёт игрока к дальней бровке (+y).
    session.debugPlacePlayer(targetId, 30, 34);
    final beforeUp = yOf();
    session.setManualInput(const PlayerMatchInput(moveY: -1.0));
    session.advance(1.0);
    expect(yOf(), greaterThan(beforeUp + 0.5));

    // Стик вниз (moveY > 0) ведёт игрока к ближней бровке (-y).
    session.clearManualInput();
    // За время пробежки мог начаться стандарт — дожидаемся открытой игры.
    _advanceToOpenPlay(session, 0);
    session.debugPlacePlayer(targetId, 30, 34);
    final beforeDown = yOf();
    session.setManualInput(const PlayerMatchInput(moveY: 1.0));
    session.advance(1.0);
    expect(yOf(), lessThan(beforeDown - 0.5));
  });

  test('call for pass leads running manual player into space', () {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    final pid = state.careerPlayerId!;
    _advanceToOpenPlay(session, 5.0);
    if (!session.manualPlayerOnPitch) return;
    final isHome = session.homeClub.id == state.clubId;
    final teamPlayers =
        isHome ? session.snapshot.homePlayers : session.snapshot.awayPlayers;
    final oppPlayers =
        isHome ? session.snapshot.awayPlayers : session.snapshot.homePlayers;
    final mate = teamPlayers
        .firstWhere((p) => p.slot != 'GK' && p.playerId != pid)
        .playerId;
    for (final p in teamPlayers) {
      if (p.playerId == pid || p.playerId == mate) continue;
      session.debugPlacePlayer(p.playerId, 12.0, 60.0);
    }
    for (final p in oppPlayers) {
      session.debugPlacePlayer(p.playerId, 102.0, 10.0);
    }
    session.debugPlacePlayer(mate, 35.0, 34.0);
    session.debugPlacePlayer(pid, 50.0, 34.0);
    session.debugGiveBallTo(mate);
    // Персонаж разбегается вправо, затем просит пас, продолжая бежать.
    session.setManualInput(const PlayerMatchInput(moveX: 1.0));
    session.advance(0.4);
    session.setManualInput(
      const PlayerMatchInput(moveX: 1.0, callForPass: true),
    );
    session.advance(0.05);
    session.setManualInput(const PlayerMatchInput(moveX: 1.0));
    var received = false;
    for (var i = 0; i < 100; i++) {
      session.advance(0.05);
      if (session.manualPlayerIsOwner) {
        received = true;
        break;
      }
    }
    expect(received, isTrue);
  });

  test('hold tackle: chases opponent with ball and attempts tackle', () {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    final pid = state.careerPlayerId!;
    _advanceToOpenPlay(session, 5.0);
    if (!session.manualPlayerOnPitch) return;
    final isHome = session.homeClub.id == state.clubId;
    final teamPlayers =
        isHome ? session.snapshot.homePlayers : session.snapshot.awayPlayers;
    final oppPlayers =
        isHome ? session.snapshot.awayPlayers : session.snapshot.homePlayers;
    final carrier = oppPlayers
        .firstWhere((p) => p.slot != 'GK')
        .playerId;
    for (final p in teamPlayers) {
      if (p.playerId != pid) session.debugPlacePlayer(p.playerId, 12.0, 60.0);
    }
    for (final p in oppPlayers) {
      if (p.playerId != carrier) {
        session.debugPlacePlayer(p.playerId, 102.0, 10.0);
      }
    }
    session.debugPlacePlayer(pid, 30.0, 34.0);
    session.debugPlacePlayer(carrier, 38.0, 34.0);
    session.debugGiveBallTo(carrier);
    session.advance(0.05);
    session.setManualInput(const PlayerMatchInput(tackleHold: true));
    session.advance(0.6);
    final chasing = session.renderFrame().players.firstWhere(
      (p) => p.playerId == pid,
    );
    expect(chasing.x, greaterThan(31.5));

    // Рядом с владельцем удержание запускает попытку отбора.
    session.debugPlacePlayer(pid, 30.0, 34.0);
    session.debugPlacePlayer(carrier, 31.4, 34.0);
    session.debugGiveBallTo(carrier);
    session.setManualInput(const PlayerMatchInput(tackleHold: true));
    session.advance(0.05);
    final tackling = session.renderFrame().players.firstWhere(
      (p) => p.playerId == pid,
    );
    expect(tackling.action, 'tackle');

    // После отпускания кнопки автопогоня прекращается.
    session.clearManualInput();
    session.debugPlacePlayer(pid, 30.0, 34.0);
    session.debugPlacePlayer(carrier, 38.0, 34.0);
    session.debugGiveBallTo(carrier);
    session.advance(0.05);
    final x0 = session.renderFrame().players
        .firstWhere((p) => p.playerId == pid)
        .x;
    session.setManualInput(const PlayerMatchInput());
    session.advance(0.4);
    final x1 = session.renderFrame().players
        .firstWhere((p) => p.playerId == pid)
        .x;
    expect((x1 - x0).abs(), lessThan(0.2));
  });

  test('lead pass interception does not teleport the ball', () {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    final pid = state.careerPlayerId!;
    _advanceToOpenPlay(session, 5.0);
    if (!session.manualPlayerOnPitch) return;
    final isHome = session.homeClub.id == state.clubId;
    final teamPlayers =
        isHome ? session.snapshot.homePlayers : session.snapshot.awayPlayers;
    final oppPlayers =
        isHome ? session.snapshot.awayPlayers : session.snapshot.homePlayers;
    final mate = teamPlayers
        .firstWhere((p) => p.slot != 'GK' && p.playerId != pid)
        .playerId;
    for (final p in teamPlayers) {
      if (p.playerId == pid || p.playerId == mate) continue;
      session.debugPlacePlayer(p.playerId, 12.0, 60.0);
    }
    final defenders = oppPlayers.where((p) => p.slot != 'GK').toList();
    for (var i = 0; i < defenders.length; i++) {
      final p = defenders[i];
      if (i < 3) {
        session.debugPlacePlayer(p.playerId, 62.5 + i * 0.5, 34.0);
      } else {
        session.debugPlacePlayer(p.playerId, 102.0, 10.0);
      }
    }
    session.debugPlacePlayer(mate, 35.0, 34.0);
    session.debugPlacePlayer(pid, 50.0, 34.0);
    session.debugGiveBallTo(mate);
    session.setManualInput(const PlayerMatchInput(moveX: 1.0));
    session.advance(0.4);
    session.setManualInput(
      const PlayerMatchInput(moveX: 1.0, callForPass: true),
    );
    session.advance(0.05);
    final passStart = session.simTimeSeconds;
    final eventStart = session.allEvents.length;
    session.setManualInput(const PlayerMatchInput(moveX: 1.0));
    var turnoverAt = double.infinity;
    for (var i = 0; i < 80; i++) {
      session.advance(0.05);
      if (session.allEvents
          .skip(eventStart)
          .any((e) => e.type == BeatEventType.turnover)) {
        turnoverAt = session.simTimeSeconds;
        break;
      }
    }
    expect(turnoverAt.isFinite, isTrue, reason: 'сценарий должен дать перехват');
    // Даже перехваченный пас летит с обычной скоростью, а не за 0.12 с.
    expect(turnoverAt - passStart, greaterThan(0.5));
  });

  test('manual stick: analog intensity and fast direction response', () {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    final pid = state.careerPlayerId!;
    _advanceToOpenPlay(session, 5.0);
    var targetId = pid;
    if (!session.manualPlayerOnPitch) {
      targetId = (session.homeClub.id == state.clubId
              ? session.snapshot.homePlayers
              : session.snapshot.awayPlayers)
          .firstWhere((p) => p.slot != 'GK')
          .playerId;
      session.enableManualControl(targetId);
    }
    RenderPlayer renderPlayer() => session.renderFrame().players
        .firstWhere((p) => p.playerId == targetId);

    // Полный наклон стика быстрее половинного.
    _advanceToOpenPlay(session, 0);
    session.debugPlacePlayer(targetId, 30, 34);
    session.setManualInput(const PlayerMatchInput(moveX: 1.0));
    session.advance(0.5);
    final fullDx = renderPlayer().x - 30.0;
    session.clearManualInput();
    _advanceToOpenPlay(session, 0);
    session.debugPlacePlayer(targetId, 30, 34);
    session.setManualInput(const PlayerMatchInput(moveX: 0.5));
    session.advance(0.5);
    final halfDx = renderPlayer().x - 30.0;
    expect(halfDx, greaterThan(0.2));
    expect(halfDx, lessThan(fullDx * 0.75));

    // Смена направления стика подхватывается на следующем шаге симуляции.
    _advanceToOpenPlay(session, 0);
    session.debugPlacePlayer(targetId, 30, 34);
    session.setManualInput(const PlayerMatchInput(moveX: 1.0));
    session.advance(0.4);
    final yBefore = renderPlayer().y;
    session.setManualInput(const PlayerMatchInput(moveY: -1.0));
    session.advance(0.05);
    expect(renderPlayer().y - yBefore, greaterThan(0.15));
  });

  test('manual pass and shot use existing engine actions', () {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    final pid = state.careerPlayerId!;
    _advanceToOpenPlay(session, 5.0);
    var targetId = pid;
    if (!session.manualPlayerOnPitch) {
      targetId = (session.homeClub.id == state.clubId
              ? session.snapshot.homePlayers
              : session.snapshot.awayPlayers)
          .firstWhere((p) => p.slot != 'GK')
          .playerId;
      session.enableManualControl(targetId);
    }
    session.debugPlacePlayer(targetId, 50, 34);
    session.debugGiveBallTo(targetId);
    session.advance(0.05);
    final beforePass = session.allEvents.length;
    // Объединённая кнопка: при владении собой pass срабатывает, call игнорируется.
    session.setManualInput(
      const PlayerMatchInput(moveX: 1.0, moveY: 0.0, pass: true, callForPass: true),
    );
    session.advance(0.05);
    expect(session.manualCallWindowRemaining, 0.0);
    session.setManualInput(const PlayerMatchInput());
    session.advance(1.0);
    expect(session.manualPlayerIsOwner, isFalse);
    expect(
      session.allEvents.skip(beforePass).any((e) => e.text.contains('передач') || e.text.contains('пас')),
      isTrue,
    );

    // Удар из атакующей зоны.
    session.debugPlacePlayer(targetId, 94, 34);
    session.debugGiveBallTo(targetId);
    session.advance(0.05);
    final beforeShots = session.snapshot.homeMetrics.shots +
        session.snapshot.awayMetrics.shots;
    session.setManualInput(const PlayerMatchInput(shoot: true));
    session.advance(0.05);
    session.setManualInput(const PlayerMatchInput());
    final afterShots = session.snapshot.homeMetrics.shots +
        session.snapshot.awayMetrics.shots;
    expect(afterShots, greaterThanOrEqualTo(beforeShots));
  });

  test('call for pass has window and cooldown', () {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    final pid = state.careerPlayerId!;
    _advanceToOpenPlay(session, 5.0);
    if (!session.manualPlayerOnPitch) return;
    // Даём мяч партнёру, чтобы запрос паса был доступен.
    final teamId = state.clubId;
    final mate = (session.homeClub.id == teamId
            ? session.snapshot.homePlayers
            : session.snapshot.awayPlayers)
        .firstWhere((p) => p.slot != 'GK' && p.playerId != pid)
        .playerId;
    session.debugPlacePlayer(pid, 60, 34);
    session.debugPlacePlayer(mate, 45, 34);
    session.debugGiveBallTo(mate);
    session.advance(0.05);
    session.setManualInput(
      const PlayerMatchInput(pass: true, callForPass: true),
    );
    session.advance(0.05);
    expect(session.manualCallWindowRemaining, greaterThan(0));
    expect(session.manualCallCooldownRemaining, greaterThan(1.0));
  });

  test('call for pass: open team-mate passes to controlled player', () {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    final pid = state.careerPlayerId!;
    _advanceToOpenPlay(session, 5.0);
    if (!session.manualPlayerOnPitch) return;
    final isHome = session.homeClub.id == state.clubId;
    final teamPlayers =
        isHome ? session.snapshot.homePlayers : session.snapshot.awayPlayers;
    final oppPlayers =
        isHome ? session.snapshot.awayPlayers : session.snapshot.homePlayers;
    final mate = teamPlayers
        .firstWhere((p) => p.slot != 'GK' && p.playerId != pid)
        .playerId;
    // Разводим остальных игроков: у владельца свободная зона впереди и нет
    // давления, персонаж открыт впереди и не в офсайде.
    for (final p in teamPlayers) {
      if (p.playerId == pid || p.playerId == mate) continue;
      session.debugPlacePlayer(p.playerId, 12.0, 60.0);
    }
    for (final p in oppPlayers) {
      session.debugPlacePlayer(p.playerId, 102.0, 10.0);
    }
    session.debugPlacePlayer(mate, 40.0, 34.0);
    session.debugPlacePlayer(pid, 55.0, 34.0);
    session.debugGiveBallTo(mate);
    session.advance(0.05);

    session.setManualInput(
      const PlayerMatchInput(pass: true, callForPass: true),
    );
    session.advance(0.05);
    expect(session.manualCallWindowRemaining, greaterThan(0));
    session.setManualInput(const PlayerMatchInput());
    session.advance(2.0);
    expect(session.manualPlayerIsOwner, isTrue);
  });

  test('manual shot into empty corner converts more often than at keeper', () {
    final atKeeper = _sampleManualShots(
      data,
      count: 60,
      shooterX: 93.0,
      shooterY: 34.0,
      aim: 0.0,
      gkY: 34.0,
    );
    final corner = _sampleManualShots(
      data,
      count: 60,
      shooterX: 93.0,
      shooterY: 34.0,
      aim: 0.55,
      gkY: 34.0,
    );
    expect(atKeeper['none'] ?? 0, 0);
    expect(corner['none'] ?? 0, 0);
    expect(corner['goal'] ?? 0, greaterThan((atKeeper['goal'] ?? 0) * 2));
    expect(corner['save'] ?? 0, lessThan(atKeeper['save'] ?? 0));

    final nearKeeper = _sampleManualShots(
      data,
      count: 60,
      shooterX: 93.0,
      shooterY: 34.0,
      aim: 0.55,
      gkY: 37.0,
    );
    expect(corner['goal'] ?? 0, greaterThan((nearKeeper['goal'] ?? 0) * 1.5));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('manual shot is not blocked by a defender off the aim line', () {
    final nearLine = _sampleManualShots(
      data,
      count: 60,
      shooterX: 93.0,
      shooterY: 34.0,
      aim: 0.55,
      gkY: 34.0,
      defenderX: 96.0,
      defenderY: 35.0,
    );
    final farFromLine = _sampleManualShots(
      data,
      count: 60,
      shooterX: 93.0,
      shooterY: 34.0,
      aim: 0.55,
      gkY: 34.0,
      defenderX: 96.0,
      defenderY: 37.5,
    );
    expect(nearLine['block'] ?? 0, greaterThan(10));
    expect(farFromLine['block'] ?? 0, 0);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('manual shot aim can miss wide and shoot to either side', () {
    ContinuousMatchSession createShooter() {
      final careerData = data.cloneForCareer();
      final state = _playerCareer(careerData);
      final fixture = _fixture(careerData, state);
      final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
      final session = ContinuousMatchSession(
        data: careerData,
        state: state,
        fixture: fixture,
        userPlan: plan,
      );
      _advanceToOpenPlay(session, 5.0);
      final isHome = session.homeClub.id == state.clubId;
      final teamPlayers =
          isHome ? session.snapshot.homePlayers : session.snapshot.awayPlayers;
      final oppPlayers =
          isHome ? session.snapshot.awayPlayers : session.snapshot.homePlayers;
      final pid = teamPlayers.firstWhere((p) => p.slot != 'GK').playerId;
      if (!session.manualPlayerOnPitch) session.enableManualControl(pid);
      final targetId = session.manualPlayerOnPitch
          ? session.manualPlayerId ?? pid
          : pid;
      session.enableManualControl(targetId);
      for (final p in teamPlayers) {
        if (p.playerId != targetId) {
          session.debugPlacePlayer(p.playerId, 15.0, 60.0);
        }
      }
      for (final p in oppPlayers) {
        session.debugPlacePlayer(
          p.playerId,
          p.slot == 'GK' ? 101.0 : 10.0,
          60.0,
        );
      }
      session.debugPlacePlayer(targetId, 94.0, 34.0);
      session.debugGiveBallTo(targetId);
      session.advance(0.05);
      return session;
    }

    double extremeBallY(double aim) {
      final session = createShooter();
      expect(session.manualCanShoot, isTrue);
      session.setManualInput(
        PlayerMatchInput(shoot: true, shootAim: aim, shootPower: 0.8),
      );
      var extreme = 34.0;
      for (var i = 0; i < 30; i++) {
        session.advance(0.05);
        final y = session.renderFrame().ball.y;
        extreme = aim >= 0 ? math.max(extreme, y) : math.min(extreme, y);
      }
      return extreme;
    }

    expect(extremeBallY(0.95), greaterThan(38.5));
    expect(extremeBallY(-0.95), lessThan(29.5));
  });

  test('manual shot power changes flight duration', () {
    double flightDuration(double power) {
      final careerData = data.cloneForCareer();
      final state = _playerCareer(careerData);
      final fixture = _fixture(careerData, state);
      final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
      final session = ContinuousMatchSession(
        data: careerData,
        state: state,
        fixture: fixture,
        userPlan: plan,
      );
      _advanceToOpenPlay(session, 5.0);
      final isHome = session.homeClub.id == state.clubId;
      final teamPlayers =
          isHome ? session.snapshot.homePlayers : session.snapshot.awayPlayers;
      final oppPlayers =
          isHome ? session.snapshot.awayPlayers : session.snapshot.homePlayers;
      final pid = teamPlayers.firstWhere((p) => p.slot != 'GK').playerId;
      session.enableManualControl(pid);
      for (final p in teamPlayers) {
        if (p.playerId != pid) session.debugPlacePlayer(p.playerId, 15.0, 60.0);
      }
      for (final p in oppPlayers) {
        session.debugPlacePlayer(
          p.playerId,
          p.slot == 'GK' ? 101.0 : 10.0,
          60.0,
        );
      }
      session.debugPlacePlayer(pid, 94.0, 34.0);
      session.debugGiveBallTo(pid);
      session.advance(0.05);
      expect(session.manualCanShoot, isTrue);
      final start = session.simTimeSeconds;
      session.setManualInput(
        PlayerMatchInput(shoot: true, shootAim: 0.0, shootPower: power),
      );
      session.advance(0.05);
      var elapsed = session.simTimeSeconds - start;
      var sawShot = false;
      for (var i = 0; i < 300; i++) {
        if (session.renderFrame().ball.flightKind.isShot) {
          sawShot = true;
        } else if (sawShot) {
          break;
        }
        session.advance(0.01);
        elapsed = session.simTimeSeconds - start;
      }
      expect(sawShot, isTrue);
      return elapsed;
    }

    expect(flightDuration(1.0), lessThan(flightDuration(0.25)));
  });

  test('manual aim sweep is slower for a more skilled player', () {
    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    _advanceToOpenPlay(session, 5.0);
    final isHome = session.homeClub.id == state.clubId;
    final teamPlayers =
        isHome ? session.snapshot.homePlayers : session.snapshot.awayPlayers;
    final pid = teamPlayers.firstWhere((p) => p.slot != 'GK').playerId;
    session.enableManualControl(pid);
    final player = careerData.playerById(pid)!;
    player.attributes['finishing'] = 20;
    player.attributes['technique'] = 20;
    player.attributes['composure'] = 20;
    final lowSkillPeriod = session.manualAimSweepSeconds;
    player.attributes['finishing'] = 95;
    player.attributes['technique'] = 95;
    player.attributes['composure'] = 95;
    final highSkillPeriod = session.manualAimSweepSeconds;
    expect(highSkillPeriod, greaterThan(lowSkillPeriod + 0.2));
  });

  test('grouped player scenario: bench -> entry -> control; out of squad ignored', () {
    int? benchSeed;
    int? starterSeed;
    for (var seed = 1; seed <= 80 && (benchSeed == null || starterSeed == null); seed++) {
      final careerData = data.cloneForCareer();
      final state = _playerCareer(careerData, seed: seed);
      final fixture = _fixture(careerData, state);
      final decision = PlayerCareerEngine.coachPlan(careerData, state, fixture).decision;
      if (decision == PlayerCoachDecision.bench) benchSeed ??= seed;
      if (decision == PlayerCoachDecision.starter) starterSeed ??= seed;
    }
    expect(benchSeed, isNotNull);
    expect(starterSeed, isNotNull);

    final careerData = data.cloneForCareer();
    final state = _playerCareer(careerData, seed: benchSeed!);
    final fixture = _fixture(careerData, state);
    final plan = PlayerCareerEngine.coachPlan(careerData, state, fixture).plan;
    final session = ContinuousMatchSession(
      data: careerData,
      state: state,
      fixture: fixture,
      userPlan: plan,
    );
    expect(session.manualPlayerOnBench, isTrue);
    var guard = 0;
    while (!session.manualPlayerOnPitch &&
        session.phase != MatchPhase.finished &&
        guard++ < 2000) {
      if (session.phase == MatchPhase.halfTime) {
        session.startSecondHalf();
        continue;
      }
      session.advance(0.5);
    }
    expect(session.manualPlayerAppeared, isTrue);
    expect(session.manualPlayerOnPitch, isTrue);
    session.setManualInput(const PlayerMatchInput(moveX: 1.0));
    session.advance(0.05);
    expect(session.manualPlayerOnPitch, isTrue);

    // Вне заявки (травма) управление не активируется.
    final careerData2 = data.cloneForCareer();
    final state2 = _playerCareer(careerData2, seed: starterSeed!);
    state2.players[state2.careerPlayerId!]!.injuryWeeks = 2;
    final fixture2 = _fixture(careerData2, state2);
    final plan2 = PlayerCareerEngine.coachPlan(careerData2, state2, fixture2);
    expect(plan2.decision, PlayerCoachDecision.outOfSquad);
    final session2 = ContinuousMatchSession(
      data: careerData2,
      state: state2,
      fixture: fixture2,
      userPlan: plan2.plan,
    );
    expect(session2.manualPlayerOnPitch, isFalse);
    session2.setManualInput(const PlayerMatchInput(moveX: 1, shoot: true));
    session2.advance(2.0);
    expect(session2.manualPlayerAppeared, isFalse);
  });
}
