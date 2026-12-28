import 'dart:math' as math;

import '../models/hash.dart';
import '../tactics/pitch_zones.dart';

/// Режим стандарта. Выбирается детерминированно до расстановки игроков.
enum SetPieceMode {
  cornerCross,
  cornerShort,
  freeKickShot,
  freeKickCross,
  freeKickShort,
  freeKickForward,
  freeKickCarry,
  throwInShort,
  throwInLong,
  goalKickShort,
  goalKickLong,
  kickoffPass,
}

/// Цель игрока на стандарте в абсолютных координатах поля (метры).
/// [ownX]/[ownY] продублированы в атакующей системе команды.
class SetPieceTarget {
  const SetPieceTarget({
    required this.x,
    required this.y,
    required this.ownX,
    required this.ownY,
    required this.role,
    this.priority = 0,
  });

  final double x;
  final double y;
  final double ownX;
  final double ownY;
  final String role;
  final int priority;

  @override
  String toString() =>
      'SetPieceTarget($role @ ${x.toStringAsFixed(1)},${y.toStringAsFixed(1)})';
}

/// Готовый сценарий стандарта: роли и цели всех активных игроков, адресат,
/// точка встречи, стенка и решение об ударе.
class SetPiecePlan {
  SetPiecePlan({
    required this.kind,
    required this.mode,
    required this.takerId,
    required this.spotX,
    required this.spotY,
    required this.goalX,
    required this.goalY,
    required this.attackDirection,
    required Map<String, SetPieceTarget> targets,
    Map<String, SetPieceTarget> runTargets = const <String, SetPieceTarget>{},
    this.receiverId,
    this.shortReceiverId,
    this.shortOptionId,
    this.targetX,
    this.targetY,
    this.targetZ = 0.0,
    List<String> wallIds = const <String>[],
    this.directShot = false,
    this.directGoalDist = 0.0,
    this.directLaneClear = 0.0,
    this.directNearestOpp = 0.0,
    this.createdSim = 0.0,
  }) : targets = Map<String, SetPieceTarget>.unmodifiable(targets),
       runTargets = Map<String, SetPieceTarget>.unmodifiable(runTargets),
       wallIds = List<String>.unmodifiable(wallIds);

  final String kind;
  final SetPieceMode mode;
  final String takerId;
  final double spotX;
  final double spotY;
  final double goalX;
  final double goalY;
  final double attackDirection;
  final Map<String, SetPieceTarget> targets;

  /// Цели движения в фазе kick/ready (например, рывок на точку встречи).
  final Map<String, SetPieceTarget> runTargets;
  final String? receiverId;
  final String? shortReceiverId;
  final String? shortOptionId;
  final double? targetX;
  final double? targetY;
  final double targetZ;
  final List<String> wallIds;
  final bool directShot;
  final double directGoalDist;
  final double directLaneClear;
  final double directNearestOpp;
  final double createdSim;

  bool get isShortCorner => mode == SetPieceMode.cornerShort;
  bool get isCross =>
      mode == SetPieceMode.cornerCross || mode == SetPieceMode.freeKickCross;
  bool get isLofted =>
      isCross ||
      mode == SetPieceMode.goalKickLong ||
      mode == SetPieceMode.kickoffPass;
}

/// Снимок игрока для чистого планировщика.
class SetPiecePlayer {
  SetPiecePlayer({
    required this.id,
    required this.slot,
    required this.slotIndex,
    required this.x,
    required this.y,
    required Map<String, double> attributes,
  }) : attributes = Map<String, double>.unmodifiable(attributes);

  final String id;
  final String slot;
  final int slotIndex;
  final double x;
  final double y;
  final Map<String, double> attributes;

  double attr(String key) => attributes[key] ?? 0.5;
}

/// Снимок команды для чистого планировщика.
class SetPieceTeam {
  SetPieceTeam({
    required this.id,
    required this.attacksRight,
    required this.players,
    required Map<String, PitchPoint> formationTargets,
    this.pressing = 1,
    this.gkDistribution = 'normal',
  }) : formationTargets = Map<String, PitchPoint>.unmodifiable(
         formationTargets,
       );

  final String id;
  final bool attacksRight;
  final List<SetPiecePlayer> players;

  /// Абсолютные цели обычной формации (для резервных ролей).
  final Map<String, PitchPoint> formationTargets;
  final int pressing;
  final String gkDistribution;
}

/// Чистые детерминированные планировщики стандартов.
///
/// Не используют RNG матча: только seeded [stableHash]-шум. Одинаковые
/// аргументы всегда дают одинаковый план.
class SetPiecePlanner {
  const SetPiecePlanner._();

  static const double kFarFreeKickDist = 35.0;
  static const double kDirectShotMaxDist = 30.0;
  static const double kCentralHalfWidth = 15.0;
  static const double kCrossMaxDist = 32.0;
  static const double kMinProgressPass = 3.0;
  static const double shortCornerChance = 0.22;
  static const double wallDistance = 9.15;

  static double _noise(String key, int seed, [int salt = 0]) {
    final h = stableHash('setpiece|$key|$seed|$salt');
    return ((h & 0x7fffffff) / 0x7fffffff).toDouble();
  }

  static double _ownX(SetPieceTeam t, double x) =>
      t.attacksRight ? x : 105.0 - x;
  static double _ownY(SetPieceTeam t, double y) =>
      t.attacksRight ? y : 68.0 - y;
  static double _absX(SetPieceTeam t, double ownX) =>
      t.attacksRight ? ownX : 105.0 - ownX;
  static double _absY(SetPieceTeam t, double ownY) =>
      t.attacksRight ? ownY : 68.0 - ownY;

  static double _dist(double x1, double y1, double x2, double y2) {
    final dx = x1 - x2;
    final dy = y1 - y2;
    return math.sqrt(dx * dx + dy * dy);
  }

  static double _pointSegmentDistance(
    double px,
    double py,
    double ax,
    double ay,
    double bx,
    double by,
  ) {
    final abx = bx - ax;
    final aby = by - ay;
    final len2 = abx * abx + aby * aby;
    if (len2 < 1e-9) return _dist(px, py, ax, ay);
    final t = (((px - ax) * abx + (py - ay) * aby) / len2).clamp(0.0, 1.0);
    return _dist(px, py, ax + abx * t, ay + aby * t);
  }

  static SetPieceTarget _target(
    SetPieceTeam team,
    double ownX,
    double ownY,
    String role, {
    int priority = 0,
    bool allowClamp = true,
  }) {
    final ox = allowClamp ? ownX.clamp(3.0, 102.0).toDouble() : ownX;
    final oy = allowClamp ? ownY.clamp(3.0, 65.0).toDouble() : ownY;
    return SetPieceTarget(
      x: _absX(team, ox),
      y: _absY(team, oy),
      ownX: ox,
      ownY: oy,
      role: role,
      priority: priority,
    );
  }

  static SetPieceTarget _targetAbs(
    SetPieceTeam team,
    double absX,
    double absY,
    String role, {
    int priority = 0,
  }) {
    return _target(
      team,
      _ownX(team, absX),
      _ownY(team, absY),
      role,
      priority: priority,
    );
  }

  static SetPieceTarget _formationTarget(
    SetPieceTeam team,
    String playerId,
    String role, {
    int priority = 0,
  }) {
    final p = team.formationTargets[playerId];
    if (p == null) {
      return _target(team, 50.0, 34.0, role, priority: priority);
    }
    return _targetAbs(team, p.x, p.y, role, priority: priority);
  }

  static SetPiecePlayer? _playerById(SetPieceTeam team, String id) {
    for (final p in team.players) {
      if (p.id == id) return p;
    }
    return null;
  }

  static SetPiecePlayer? _takerOf(SetPieceTeam team, String takerId) {
    final direct = _playerById(team, takerId);
    if (direct != null) return direct;
    for (final p in team.players) {
      if (p.slot != 'GK') return p;
    }
    return team.players.isEmpty ? null : team.players.first;
  }

  static double _aerialScore(SetPiecePlayer p) =>
      p.attr('heading') * 0.45 +
      p.attr('strength') * 0.25 +
      p.attr('offTheBall') * 0.15 +
      p.attr('heading') * 0.15;

  static double _nearestOpponentDistance(
    double x,
    double y,
    SetPieceTeam opp,
  ) {
    var best = 99.0;
    for (final o in opp.players) {
      if (o.slot == 'GK') continue;
      final d = _dist(x, y, o.x, o.y);
      if (d < best) best = d;
    }
    return best;
  }

  static double _openLane(
    double fromX,
    double fromY,
    double toX,
    double toY,
    SetPieceTeam opp,
  ) {
    var best = 99.0;
    for (final o in opp.players) {
      if (o.slot == 'GK') continue;
      final d = _pointSegmentDistance(o.x, o.y, fromX, fromY, toX, toY);
      if (d < best) best = d;
    }
    return best;
  }

  // -------------------------------------------------------------------------
  // Corner
  // -------------------------------------------------------------------------

  static SetPiecePlan planCorner({
    required SetPieceTeam team,
    required SetPieceTeam opp,
    required String takerId,
    required double spotX,
    required double spotY,
    required int seed,
    double simTime = 0.0,
  }) {
    final taker = _takerOf(team, takerId);
    final goalX = team.attacksRight ? 105.0 : 0.0;
    final targets = <String, SetPieceTarget>{};
    final runTargets = <String, SetPieceTarget>{};
    for (final p in team.players) {
      targets[p.id] = _formationTarget(team, p.id, 'shape');
    }
    for (final p in opp.players) {
      targets[p.id] = _formationTarget(opp, p.id, 'shape');
    }
    if (taker == null) {
      return SetPiecePlan(
        kind: 'corner',
        mode: SetPieceMode.cornerCross,
        takerId: takerId,
        spotX: spotX,
        spotY: spotY,
        goalX: goalX,
        goalY: 34.0,
        attackDirection: team.attacksRight ? 1.0 : -1.0,
        targets: targets,
        createdSim: simTime,
      );
    }

    final cornerOwnY = _ownY(team, spotY);
    final side = cornerOwnY < 34.0 ? -1.0 : 1.0;
    final outfield = team.players
        .where((p) => p.id != taker.id && p.slot != 'GK')
        .toList()
      ..sort((a, b) {
        final sa = _aerialScore(a) +
            _noise('corner:aerial:${a.id}', seed) * 0.04;
        final sb = _aerialScore(b) +
            _noise('corner:aerial:${b.id}', seed) * 0.04;
        if ((sb - sa).abs() > 1e-9) return sb.compareTo(sa);
        return a.id.compareTo(b.id);
      });
    final topAerial = outfield.take(math.min(5, outfield.length)).toList();
    final aerialIds = topAerial.map((p) => p.id).toSet();
    final shortCandidates = outfield
        .where((p) => !aerialIds.contains(p.id))
        .toList()
      ..sort((a, b) {
        final da = _dist(a.x, a.y, spotX, spotY);
        final db = _dist(b.x, b.y, spotX, spotY);
        if ((da - db).abs() > 1e-9) return da.compareTo(db);
        return a.id.compareTo(b.id);
      });
    final modeRoll = _noise(
      'corner:mode:${team.id}:${(simTime * 100).round()}',
      seed,
    );
    final shortReceiver =
        modeRoll < shortCornerChance && shortCandidates.isNotEmpty
        ? shortCandidates.first
        : null;
    final mode = shortReceiver == null
        ? SetPieceMode.cornerCross
        : SetPieceMode.cornerShort;

    final zones = <({String role, double ownX, double ownY})>[
      (role: 'nearPost', ownX: 100.5, ownY: 34.0 + side * 4.5),
      (role: 'penaltySpot', ownX: 94.0, ownY: 34.0),
      (role: 'farPost', ownX: 99.0, ownY: 34.0 - side * 6.5),
      (role: 'keeperBlock', ownX: 99.5, ownY: 34.0 + side * 5.5),
      (role: 'edge', ownX: 87.5, ownY: 34.0),
    ];
    // Выбор зоны навеса: лучший по воздуху, плотность соперников и вратарь.
    final gk = opp.players.where((p) => p.slot == 'GK').firstOrNull;
    var bestZone = zones[0];
    var bestZoneValue = double.negativeInfinity;
    final bestAerial = topAerial.isEmpty ? 0.5 : _aerialScore(topAerial.first);
    for (var i = 0; i < 3; i++) {
      final z = zones[i];
      final zx = _absX(team, z.ownX);
      final zy = _absY(team, z.ownY);
      var density = 0;
      for (final o in opp.players) {
        if (o.slot == 'GK') continue;
        if (_dist(o.x, o.y, zx, zy) <= 1.5) density++;
      }
      final gkFar = gk != null &&
          _dist(gk.x, gk.y, zx, zy) > 5.5;
      final value =
          bestAerial -
          density * 0.15 +
          (gkFar ? 0.15 : 0.0) +
          _noise('corner:zone:${z.role}:${z.ownX.round()}', seed) * 0.30 -
          0.15;
      if (value > bestZoneValue) {
        bestZoneValue = value;
        bestZone = z;
      }
    }

    // Распределяем лучших по воздуху: выбранная зона получает лучшего.
    final roleOrder = <({String role, double ownX, double ownY})>[
      bestZone,
      ...zones.where((z) => z.role != bestZone.role),
    ];
    String? receiverId;
    for (var i = 0; i < topAerial.length && i < roleOrder.length; i++) {
      final p = topAerial[i];
      final r = roleOrder[i];
      targets[p.id] = _target(
        team,
        r.ownX,
        r.ownY,
        r.role,
        priority: i + 1,
      );
      if (i == 0) receiverId = p.id;
    }
    final assigned = aerialIds.toSet();
    SetPieceTarget? shortTarget;
    if (shortReceiver != null) {
      final meetX = 96.0;
      final meetY = cornerOwnY < 34.0 ? 3.2 : 64.8;
      final startOwnX = 92.0;
      final startOwnY = cornerOwnY < 34.0 ? 4.0 : 64.0;
      targets[shortReceiver.id] = _target(
        team,
        startOwnX,
        startOwnY,
        'shortReceiver',
        priority: 2,
      );
      shortTarget = _target(team, meetX, meetY, 'runOntoBall', priority: 1);
      runTargets[shortReceiver.id] = shortTarget;
      assigned.add(shortReceiver.id);
    }
    final rest = outfield.where((p) => !assigned.contains(p.id)).toList()
      ..sort((a, b) => b.slotIndex.compareTo(a.slotIndex));
    final restRoles = <({String role, double ownX, double ownY})>[
      (
        role: 'shortOption',
        ownX: 96.0,
        ownY: cornerOwnY < 34.0 ? 8.0 : 60.0,
      ),
      (role: 'cover', ownX: 82.0, ownY: 34.0 - side * 8.0),
      (role: 'support', ownX: 78.0, ownY: 34.0),
    ];
    for (var i = 0; i < rest.length && i < restRoles.length; i++) {
      final r = restRoles[i];
      targets[rest[i].id] = _target(team, r.ownX, r.ownY, r.role);
    }

    // Исполнитель.
    final takerOwnY = cornerOwnY < 34.0 ? 2.1 : 65.9;
    targets[taker.id] = _target(team, 101.0, takerOwnY, 'taker');

    // Оборона: вратарь, штанги, опека в штрафной, дуга/подбор.
    _assignCornerDefense(
      opp: opp,
      team: team,
      targets: targets,
      spotY: spotY,
      side: side,
      boxes: zones,
      shortTarget: shortTarget,
      seed: seed,
    );

    final targetPoint = mode == SetPieceMode.cornerShort
        ? shortTarget!
        : _target(team, bestZone.ownX, bestZone.ownY, bestZone.role);
    final shortOptId = rest.isEmpty ? null : rest.first.id;
    return SetPiecePlan(
      kind: 'corner',
      mode: mode,
      takerId: taker.id,
      spotX: spotX,
      spotY: spotY,
      goalX: goalX,
      goalY: 34.0,
      attackDirection: team.attacksRight ? 1.0 : -1.0,
      targets: targets,
      runTargets: runTargets,
      receiverId: mode == SetPieceMode.cornerShort
          ? shortReceiver!.id
          : receiverId,
      shortReceiverId: shortReceiver?.id,
      shortOptionId: shortOptId,
      targetX: targetPoint.x,
      targetY: targetPoint.y,
      targetZ: mode == SetPieceMode.cornerShort ? 0.15 : 1.95,
      createdSim: simTime,
    );
  }

  static void _assignCornerDefense({
    required SetPieceTeam opp,
    required SetPieceTeam team,
    required Map<String, SetPieceTarget> targets,
    required double spotY,
    required double side,
    required List<({String role, double ownX, double ownY})> boxes,
    required SetPieceTarget? shortTarget,
    required int seed,
  }) {
    final outfield = opp.players.where((p) => p.slot != 'GK').toList()
      ..sort((a, b) => a.slotIndex.compareTo(b.slotIndex));
    final gk = opp.players.where((p) => p.slot == 'GK').firstOrNull;
    final nearPost = boxes[0];
    final farPost = boxes[2];
    final nearAbsX = _absX(team, nearPost.ownX);
    final nearAbsY = _absY(team, nearPost.ownY);
    final farAbsX = _absX(team, farPost.ownX);
    final farAbsY = _absY(team, farPost.ownY);
    if (gk != null) {
      final defCornerY = _ownY(opp, spotY);
      targets[gk.id] = _target(
        opp,
        2.0,
        34.0 + (defCornerY - 34.0).clamp(-8.0, 8.0) * 0.18,
        'goalkeeper',
      );
    }
    final available = List<SetPiecePlayer>.of(outfield);
    SetPiecePlayer? takeNearest(double absX, double absY) {
      if (available.isEmpty) return null;
      var best = available.first;
      var bestD = _dist(best.x, best.y, absX, absY);
      for (final p in available.skip(1)) {
        final d = _dist(p.x, p.y, absX, absY);
        if (d < bestD - 1e-9 ||
            ((d - bestD).abs() <= 1e-9 && p.id.compareTo(best.id) < 0)) {
          best = p;
          bestD = d;
        }
      }
      available.remove(best);
      return best;
    }

    // Два защитника на штангах.
    final nearPostDef = takeNearest(nearAbsX, nearAbsY);
    if (nearPostDef != null) {
      targets[nearPostDef.id] = _targetAbs(
        opp,
        _absX(opp, 1.5),
        nearAbsY,
        'postNear',
      );
    }
    final farPostDef = takeNearest(farAbsX, farAbsY);
    if (farPostDef != null) {
      targets[farPostDef.id] = _targetAbs(
        opp,
        _absX(opp, 1.5),
        farAbsY,
        'postFar',
      );
    }
    // Опека четырёх атакующих в штрафной (goal-side).
    for (var i = 0; i < 4 && i < boxes.length; i++) {
      final box = boxes[i];
      final absX = _absX(team, box.ownX);
      final absY = _absY(team, box.ownY);
      final def = takeNearest(absX, absY);
      if (def == null) break;
      final defOwnX = (_ownX(opp, absX) - 1.5).clamp(3.0, 101.0).toDouble();
      targets[def.id] = _targetAbs(
        opp,
        _absX(opp, defOwnX),
        absY,
        'mark:${box.role}',
      );
    }
    // Игрок на дуге/подборе.
    final edgeDef = takeNearest(_absX(team, 87.5), _absY(team, 34.0));
    if (edgeDef != null) {
      targets[edgeDef.id] = _targetAbs(
        opp,
        _absX(opp, 16.0),
        _absY(team, 34.0),
        'edgeGuard',
      );
    }
    // Страж короткой опции.
    if (shortTarget != null) {
      final guard = takeNearest(shortTarget.x, shortTarget.y);
      if (guard != null) {
        final ownX = (_ownX(opp, shortTarget.x) - 1.8).clamp(3.0, 101.0);
        targets[guard.id] = _targetAbs(
          opp,
          _absX(opp, ownX),
          shortTarget.y,
          'shortGuard',
        );
      }
    } else {
      final cover = takeNearest(_absX(team, 88.0), _absY(team, 34.0));
      if (cover != null) {
        targets[cover.id] = _targetAbs(
          opp,
          _absX(opp, 18.0),
          _absY(team, 34.0 + side * 4.0),
          'cover',
        );
      }
    }
    // Оставшиеся защитники страхуют подбор/контратаку.
    var idx = 0;
    for (final p in available) {
      targets[p.id] = _target(
        opp,
        22.0 + idx * 3.0,
        26.0 + (idx.isEven ? 0.0 : 16.0),
        'cover',
      );
      idx++;
    }
  }

  // -------------------------------------------------------------------------
  // Free kick
  // -------------------------------------------------------------------------

  static SetPiecePlan planFreeKick({
    required SetPieceTeam team,
    required SetPieceTeam opp,
    required String takerId,
    required double spotX,
    required double spotY,
    required int seed,
    double simTime = 0.0,
  }) {
    final taker = _takerOf(team, takerId);
    final goalX = team.attacksRight ? 105.0 : 0.0;
    final targets = <String, SetPieceTarget>{};
    final runTargets = <String, SetPieceTarget>{};
    for (final p in team.players) {
      targets[p.id] = _formationTarget(team, p.id, 'shape');
    }
    for (final p in opp.players) {
      targets[p.id] = _formationTarget(opp, p.id, 'shape');
    }
    final goalDist = _dist(spotX, spotY, goalX, 34.0);
    if (taker == null) {
      return SetPiecePlan(
        kind: 'freeKick',
        mode: SetPieceMode.freeKickForward,
        takerId: takerId,
        spotX: spotX,
        spotY: spotY,
        goalX: goalX,
        goalY: 34.0,
        attackDirection: team.attacksRight ? 1.0 : -1.0,
        targets: targets,
        createdSim: simTime,
      );
    }
    final spotOwnX = _ownX(team, spotX);
    final spotOwnY = _ownY(team, spotY);
    final central = (spotOwnY - 34.0).abs() <= kCentralHalfWidth;
    final outfield = team.players
        .where((p) => p.id != taker.id && p.slot != 'GK')
        .toList();
    final key = '${team.id}:${(simTime * 100).round()}';

    // Классификация зоны и выбор режима.
    SetPieceMode mode;
    var directShot = false;
    if (goalDist > kFarFreeKickDist) {
      mode = SetPieceMode.freeKickForward;
    } else {
      final centralFactor = central ? 1.0 : 0.25;
      final pShot = (0.10 +
              (0.35 * taker.attr('finishing') +
                      0.35 * taker.attr('longShots')) *
                  (0.55 + 0.45 * centralFactor) *
                  (1.15 - goalDist / 40.0))
          .clamp(0.05, 0.45)
          .toDouble();
      final shotZone = goalDist <= kDirectShotMaxDist && central;
      final roll = _noise('fk:mode:$key', seed);
      if (shotZone && roll < pShot) {
        mode = SetPieceMode.freeKickShot;
        directShot = true;
      } else if (goalDist <= kCrossMaxDist) {
        final roll2 = _noise('fk:mode:$key', seed, 1);
        mode = roll2 < 0.70
            ? SetPieceMode.freeKickCross
            : SetPieceMode.freeKickShort;
      } else {
        mode = SetPieceMode.freeKickForward;
      }
    }

    if (mode == SetPieceMode.freeKickForward) {
      return _planFarFreeKick(
        team: team,
        opp: opp,
        taker: taker,
        spotX: spotX,
        spotY: spotY,
        goalX: goalX,
        targets: targets,
        runTargets: runTargets,
        seed: seed,
        simTime: simTime,
        key: key,
      );
    }

    // Ближний/средний штрафной.
    targets[taker.id] = _target(
      team,
      spotOwnX - 0.75,
      spotOwnY,
      'taker',
    );
    final side = spotOwnY < 34.0 ? -1.0 : 1.0;
    final sortedAerial = List<SetPiecePlayer>.of(outfield)
      ..sort((a, b) {
        final sa = _aerialScore(a) +
            _noise('fk:aerial:${a.id}:$key', seed) * 0.03;
        final sb = _aerialScore(b) +
            _noise('fk:aerial:${b.id}:$key', seed) * 0.03;
        if ((sb - sa).abs() > 1e-9) return sb.compareTo(sa);
        return a.id.compareTo(b.id);
      });
    final topAerial = sortedAerial.take(math.min(5, sortedAerial.length)).toList();
    final aerialIds = topAerial.map((p) => p.id).toSet();
    final zones = <({String role, double ownX, double ownY})>[
      (role: 'nearPost', ownX: 100.5, ownY: 34.0 + side * 4.5),
      (role: 'penaltySpot', ownX: 94.0, ownY: 34.0),
      (role: 'farPost', ownX: 99.0, ownY: 34.0 - side * 6.5),
      (role: 'keeperBlock', ownX: 99.5, ownY: 34.0 + side * 5.5),
      (role: 'edge', ownX: 87.5, ownY: 34.0),
    ];
    final gk = opp.players.where((p) => p.slot == 'GK').firstOrNull;
    var chosenZone = zones[0];
    var bestZoneValue = double.negativeInfinity;
    final bestAerial =
        topAerial.isEmpty ? 0.5 : _aerialScore(topAerial.first);
    for (var i = 0; i < 3; i++) {
      final z = zones[i];
      final zx = _absX(team, z.ownX);
      final zy = _absY(team, z.ownY);
      var density = 0;
      for (final o in opp.players) {
        if (o.slot == 'GK') continue;
        if (_dist(o.x, o.y, zx, zy) <= 1.5) density++;
      }
      final gkFar = gk != null && _dist(gk.x, gk.y, zx, zy) > 5.5;
      final value =
          bestAerial -
          density * 0.15 +
          (gkFar ? 0.15 : 0.0) +
          _noise('fk:zone:${z.role}:$key', seed) * 0.30 -
          0.15;
      if (value > bestZoneValue) {
        bestZoneValue = value;
        chosenZone = z;
      }
    }
    final roleOrder = <({String role, double ownX, double ownY})>[
      chosenZone,
      ...zones.where((z) => z.role != chosenZone.role),
    ];
    String? crossReceiver;
    for (var i = 0; i < topAerial.length && i < roleOrder.length; i++) {
      final p = topAerial[i];
      final r = roleOrder[i];
      targets[p.id] = _target(team, r.ownX, r.ownY, r.role, priority: i + 1);
      if (i == 0) crossReceiver = p.id;
    }
    final assigned = aerialIds.toSet();

    SetPiecePlayer? shortReceiver;
    SetPieceTarget? shortTarget;
    if (mode == SetPieceMode.freeKickShort) {
      final candidates = outfield
          .where((p) => !assigned.contains(p.id))
          .toList()
        ..sort((a, b) {
          final da = _dist(a.x, a.y, spotX, spotY);
          final db = _dist(b.x, b.y, spotX, spotY);
          if ((da - db).abs() > 1e-9) return da.compareTo(db);
          return a.id.compareTo(b.id);
        });
      if (candidates.isNotEmpty) {
        shortReceiver = candidates.first;
        final tx = (spotOwnX + 7.0).clamp(3.0, 100.0).toDouble();
        final ty = (spotOwnY + side * 4.0).clamp(4.0, 64.0).toDouble();
        shortTarget = _target(team, tx, ty, 'runOntoBall', priority: 1);
        runTargets[shortReceiver.id] = shortTarget;
        targets[shortReceiver.id] = _target(
          team,
          (tx - 1.5).clamp(3.0, 100.0).toDouble(),
          (ty + side * 1.5).clamp(4.0, 64.0).toDouble(),
          'shortReceiver',
          priority: 2,
        );
        assigned.add(shortReceiver.id);
      } else {
        mode = SetPieceMode.freeKickForward;
      }
    }
    // Короткие опции впереди/в стороне + страховка.
    final rest = outfield.where((p) => !assigned.contains(p.id)).toList()
      ..sort((a, b) => b.slotIndex.compareTo(a.slotIndex));
    final shortOpts = <({double ownX, double ownY})>[
      (
        ownX: math.max(spotOwnX + 6.0, 4.0).clamp(4.0, 99.0).toDouble(),
        ownY: (spotOwnY + 12.0).clamp(5.0, 63.0).toDouble(),
      ),
      (
        ownX: math.max(spotOwnX + 11.0, 5.0).clamp(5.0, 100.0).toDouble(),
        ownY: (spotOwnY - 12.0).clamp(5.0, 63.0).toDouble(),
      ),
    ];
    String? shortOptionId;
    for (var i = 0; i < rest.length; i++) {
      final p = rest[i];
      if (i == 0 && mode != SetPieceMode.freeKickShort) {
        final t = shortOpts[0];
        targets[p.id] = _target(team, t.ownX, t.ownY, 'shortOption');
        shortOptionId = p.id;
      } else if (i == 1 && mode != SetPieceMode.freeKickShort) {
        final t = shortOpts[1];
        targets[p.id] = _target(team, t.ownX, t.ownY, 'shortOption');
      } else if (i == 0) {
        targets[p.id] = _target(team, 83.0, 34.0, 'cover');
      } else {
        targets[p.id] = _target(
          team,
          (spotOwnX - 4.0).clamp(5.0, 86.0).toDouble(),
          (34.0 + (i.isEven ? 8.0 : -8.0)),
          'cover',
        );
      }
    }

    // Стенка 9.15 м строго по дуге от мяча к центру ворот.
    final wallCount = _wallCount(goalDist, central);
    final wallIds = <String>[];
    final wallPlayers = List<SetPiecePlayer>.of(
      opp.players.where((p) => p.slot != 'GK'),
    );
    final wallCenterX = spotX + (goalX - spotX) / goalDist * wallDistance;
    final wallCenterY = spotY + (34.0 - spotY) / goalDist * wallDistance;
    wallPlayers.sort((a, b) {
      final da = _dist(a.x, a.y, wallCenterX, wallCenterY);
      final db = _dist(b.x, b.y, wallCenterX, wallCenterY);
      if ((da - db).abs() > 1e-9) return da.compareTo(db);
      return a.id.compareTo(b.id);
    });
    final wallSelected = wallPlayers.take(math.min(wallCount, wallPlayers.length)).toList();
    final dirX = (goalX - spotX) / goalDist;
    final dirY = (34.0 - spotY) / goalDist;
    for (var i = 0; i < wallSelected.length; i++) {
      final offset = (i - (wallSelected.length - 1) / 2.0) * 0.92;
      final angle = math.atan2(offset, wallDistance);
      final cosA = math.cos(angle);
      final sinA = math.sin(angle);
      final rx = dirX * cosA - dirY * sinA;
      final ry = dirX * sinA + dirY * cosA;
      final wx = spotX + rx * wallDistance;
      final wy = spotY + ry * wallDistance;
      final man = wallSelected[i];
      wallIds.add(man.id);
      // Без ограничения координат: каждый стенщик остаётся ровно в 9.15 м
      // от мяча (дуга вокруг точки штрафного).
      targets[man.id] = _target(
        opp,
        _ownX(opp, wx),
        _ownY(opp, wy),
        'wall',
        priority: 1,
        allowClamp: false,
      );
    }
    _assignSetPieceDefense(
      opp: opp,
      team: team,
      targets: targets,
      boxZones: roleOrder,
      wallIds: wallIds.toSet(),
      seed: seed,
      key: key,
    );

    final targetPoint = mode == SetPieceMode.freeKickShot
        ? SetPieceTarget(
            x: goalX,
            y: 34.0,
            ownX: _ownX(team, goalX),
            ownY: 34.0,
            role: 'goal',
          )
        : mode == SetPieceMode.freeKickShort && shortTarget != null
        ? shortTarget
        : _target(team, chosenZone.ownX, chosenZone.ownY, chosenZone.role);
    return SetPiecePlan(
      kind: 'freeKick',
      mode: mode,
      takerId: taker.id,
      spotX: spotX,
      spotY: spotY,
      goalX: goalX,
      goalY: 34.0,
      attackDirection: team.attacksRight ? 1.0 : -1.0,
      targets: targets,
      runTargets: runTargets,
      receiverId:
          mode == SetPieceMode.freeKickShort
          ? shortReceiver?.id
          : mode == SetPieceMode.freeKickShot
          ? null
          : crossReceiver,
      shortReceiverId: shortReceiver?.id,
      shortOptionId: shortOptionId,
      targetX: targetPoint.x,
      targetY: targetPoint.y,
      targetZ: mode == SetPieceMode.freeKickShot
          ? 1.1
          : mode == SetPieceMode.freeKickShort
          ? 0.15
          : 1.95,
      wallIds: wallIds,
      directShot: directShot,
      directGoalDist: directShot ? goalDist : 0.0,
      directLaneClear: directShot ? 1.25 : 0.0,
      directNearestOpp: directShot ? 6.0 : 0.0,
      createdSim: simTime,
    );
  }

  static int _wallCount(double goalDist, bool central) {
    if (goalDist < 18.0 || goalDist > 38.0) return 0;
    if (goalDist <= 23.0) return central ? 5 : 3;
    if (goalDist <= 30.0) return central ? 4 : 2;
    return central ? 3 : 1;
  }

  static void _assignSetPieceDefense({
    required SetPieceTeam opp,
    required SetPieceTeam team,
    required Map<String, SetPieceTarget> targets,
    required List<({String role, double ownX, double ownY})> boxZones,
    required Set<String> wallIds,
    required int seed,
    required String key,
  }) {
    final gk = opp.players.where((p) => p.slot == 'GK').firstOrNull;
    if (gk != null) {
      final boxSpot = boxZones.isEmpty ? null : boxZones.first;
      final spotAbsY = boxSpot == null ? 34.0 : _absY(team, boxSpot.ownY);
      final spotY = _ownY(opp, spotAbsY);
      targets[gk.id] = _target(
        opp,
        2.2,
        (34.0 + (spotY - 34.0).clamp(-8.0, 8.0) * 0.35)
            .clamp(27.0, 41.0)
            .toDouble(),
        'goalkeeper',
      );
    }
    final available = opp.players
        .where((p) => p.slot != 'GK' && !wallIds.contains(p.id))
        .toList();
    SetPiecePlayer? takeNearest(double absX, double absY) {
      if (available.isEmpty) return null;
      var best = available.first;
      var bestD = _dist(best.x, best.y, absX, absY);
      for (final p in available.skip(1)) {
        final d = _dist(p.x, p.y, absX, absY);
        if (d < bestD - 1e-9 ||
            ((d - bestD).abs() <= 1e-9 && p.id.compareTo(best.id) < 0)) {
          best = p;
          bestD = d;
        }
      }
      available.remove(best);
      return best;
    }

    for (var i = 0; i < 4 && i < boxZones.length; i++) {
      final z = boxZones[i];
      final absX = _absX(team, z.ownX);
      final absY = _absY(team, z.ownY);
      final def = takeNearest(absX, absY);
      if (def == null) break;
      final defOwnX = (_ownX(opp, absX) - 1.5).clamp(3.0, 101.0).toDouble();
      targets[def.id] = _targetAbs(
        opp,
        _absX(opp, defOwnX),
        absY,
        'mark:${z.role}',
      );
    }
    final edge = takeNearest(_absX(team, 87.5), _absY(team, 34.0));
    if (edge != null) {
      targets[edge.id] = _targetAbs(
        opp,
        _absX(opp, 16.0),
        _absY(team, 34.0),
        'edgeGuard',
      );
    }
    var idx = 0;
    for (final p in available) {
      targets[p.id] = _target(
        opp,
        (16.0 + idx * 3.0).clamp(4.0, 80.0).toDouble(),
        22.0 + (idx.isEven ? 0.0 : 24.0),
        'cover',
      );
      idx++;
    }
  }

  static SetPiecePlan _planFarFreeKick({
    required SetPieceTeam team,
    required SetPieceTeam opp,
    required SetPiecePlayer taker,
    required double spotX,
    required double spotY,
    required double goalX,
    required Map<String, SetPieceTarget> targets,
    required Map<String, SetPieceTarget> runTargets,
    required int seed,
    required double simTime,
    required String key,
  }) {
    final spotOwnX = _ownX(team, spotX);
    final spotOwnY = _ownY(team, spotY);
    // Вся команда сдвигается на 10 м выше обычной формации.
    for (final p in team.players) {
      if (p.id == taker.id) continue;
      final base = team.formationTargets[p.id];
      if (base == null) continue;
      final baseOwnX = _ownX(team, base.x);
      final baseOwnY = _ownY(team, base.y);
      if (p.slot == 'GK') continue;
      targets[p.id] = _target(
        team,
        math.min(100.0, baseOwnX + 10.0),
        baseOwnY,
        'shape',
      );
    }
    targets[taker.id] = _target(
      team,
      (spotOwnX - 0.75).clamp(3.0, 100.0).toDouble(),
      spotOwnY,
      'taker',
    );
    final outfield = team.players
        .where((p) => p.id != taker.id && p.slot != 'GK')
        .toList();
    final used = <String>{};
    SetPiecePlayer? pick(Set<String> preferred, List<SetPiecePlayer> pool) {
      for (final slots in [preferred]) {
        for (final p in pool) {
          if (used.contains(p.id)) continue;
          if (slots.contains(p.slot)) return p;
        }
      }
      for (final p in pool) {
        if (!used.contains(p.id)) return p;
      }
      return null;
    }

    final candidates = <({SetPiecePlayer player, SetPieceTarget target})>[];
    final support = pick(const {'CM', 'DM', 'LM', 'RM'}, outfield);
    if (support != null) {
      used.add(support.id);
      final tx = math.max(spotOwnX + 10.0, spotOwnX + kMinProgressPass)
          .clamp(3.0, 100.0)
          .toDouble();
      final ty = (spotOwnY + (spotOwnY < 34.0 ? 6.0 : -6.0))
          .clamp(5.0, 63.0)
          .toDouble();
      final target = _target(team, tx, ty, 'nearSupport', priority: 2);
      targets[support.id] = target;
      candidates.add((player: support, target: target));
    }
    final wide = pick(const {'LM', 'RM', 'LW', 'RW'}, outfield);
    if (wide != null) {
      used.add(wide.id);
      final tx = math.max(spotOwnX + 14.0, spotOwnX + kMinProgressPass)
          .clamp(3.0, 100.0)
          .toDouble();
      final ty = spotOwnY < 34.0 ? 52.0 : 16.0;
      final target = _target(team, tx, ty, 'wideOption', priority: 2);
      targets[wide.id] = target;
      candidates.add((player: wide, target: target));
    }
    final forward = pick(const {'ST', 'AM'}, outfield);
    if (forward != null) {
      used.add(forward.id);
      final tx = math.max(spotOwnX + 22.0, spotOwnX + kMinProgressPass)
          .clamp(3.0, 100.0)
          .toDouble();
      final ty = 34.0 + (_noise('fk:forwardY:$key', seed) - 0.5) * 8.0;
      final target = _target(
        team,
        tx,
        ty.clamp(6.0, 62.0).toDouble(),
        'forwardOption',
        priority: 2,
      );
      targets[forward.id] = target;
      candidates.add((player: forward, target: target));
    }
    // Остальные получают сдвинутые цели, но не являются адресатами.
    for (final p in outfield) {
      if (used.contains(p.id)) continue;
      final t = targets[p.id]!;
      if (t.ownX - spotOwnX < 2.0) {
        targets[p.id] = _target(
          team,
          math.min(100.0, spotOwnX + 8.0 + p.slotIndex * 1.2),
          t.ownY,
          'shape',
        );
      }
    }
    SetPiecePlayer? receiver;
    SetPieceTarget? targetPoint;
    var bestScore = double.negativeInfinity;
    for (final c in candidates) {
      final progress = c.target.ownX - spotOwnX;
      if (progress < kMinProgressPass) continue;
      final d = _dist(spotX, spotY, c.target.x, c.target.y);
      if (d > 36.0) continue;
      final open = _nearestOpponentDistance(c.target.x, c.target.y, opp)
          .clamp(0.0, 8.0);
      final lane = _openLane(
        spotX,
        spotY,
        c.target.x,
        c.target.y,
        opp,
      ).clamp(0.0, 8.0);
      final score =
          progress * 0.12 +
          open * 0.20 +
          lane * 0.15 -
          d * 0.04 +
          _noise('fk:pick:${c.player.id}:$key', seed) * 0.2;
      if (score > bestScore) {
        bestScore = score;
        receiver = c.player;
        targetPoint = c.target;
      }
    }
    final mode = receiver == null
        ? SetPieceMode.freeKickCarry
        : SetPieceMode.freeKickForward;
    if (receiver != null) {
      runTargets[receiver.id] = targetPoint!;
    }
    return SetPiecePlan(
      kind: 'freeKick',
      mode: mode,
      takerId: taker.id,
      spotX: spotX,
      spotY: spotY,
      goalX: goalX,
      goalY: 34.0,
      attackDirection: team.attacksRight ? 1.0 : -1.0,
      targets: targets,
      runTargets: runTargets,
      receiverId: receiver?.id,
      targetX: targetPoint?.x,
      targetY: targetPoint?.y,
      targetZ: 0.15,
      createdSim: simTime,
    );
  }

  // -------------------------------------------------------------------------
  // Throw-in
  // -------------------------------------------------------------------------

  static SetPiecePlan planThrowIn({
    required SetPieceTeam team,
    required SetPieceTeam opp,
    required String takerId,
    required double spotX,
    required double spotY,
    required int seed,
    double simTime = 0.0,
  }) {
    final taker = _takerOf(team, takerId);
    final goalX = team.attacksRight ? 105.0 : 0.0;
    final targets = <String, SetPieceTarget>{};
    for (final p in team.players) {
      targets[p.id] = _formationTarget(team, p.id, 'shape');
    }
    for (final p in opp.players) {
      targets[p.id] = _formationTarget(opp, p.id, 'shape');
    }
    if (taker == null) {
      return SetPiecePlan(
        kind: 'throwIn',
        mode: SetPieceMode.throwInShort,
        takerId: takerId,
        spotX: spotX,
        spotY: spotY,
        goalX: goalX,
        goalY: 34.0,
        attackDirection: team.attacksRight ? 1.0 : -1.0,
        targets: targets,
        createdSim: simTime,
      );
    }
    final spotOwnX = _ownX(team, spotX);
    final spotOwnY = _ownY(team, spotY);
    targets[taker.id] = _targetAbs(team, spotX, spotY, 'taker');
    final candidates = team.players
        .where((p) => p.id != taker.id && p.slot != 'GK')
        .where((p) => _dist(p.x, p.y, spotX, spotY) <= 20.0)
        .toList();
    var forwardOptions = candidates.where((p) {
      return _ownX(team, p.x) - spotOwnX >= 0.0;
    }).toList();
    SetPiecePlayer? receiver;
    SetPieceTarget? targetPoint;
    var bestScore = double.negativeInfinity;
    void consider(SetPiecePlayer p, {required bool backwardSafe}) {
      final progress = _ownX(team, p.x) - spotOwnX;
      final d = _dist(spotX, spotY, p.x, p.y);
      final open = _nearestOpponentDistance(p.x, p.y, opp).clamp(0.0, 8.0);
      final lane = _openLane(spotX, spotY, p.x, p.y, opp).clamp(0.0, 8.0);
      final score = open * 0.5 +
          lane * 0.3 +
          progress * 0.35 -
          d * 0.12 +
          (backwardSafe ? -2.0 : 0.0) +
          _noise('throw:pick:${p.id}', seed, simTime.round()) * 0.15;
      if (score > bestScore) {
        bestScore = score;
        receiver = p;
        targetPoint = _targetAbs(team, p.x, p.y, 'throwTarget');
      }
    }

    for (final p in forwardOptions) {
      consider(p, backwardSafe: false);
    }
    if (receiver == null) {
      final safeBack = <SetPiecePlayer>[];
      for (final p in candidates) {
        final d = _dist(spotX, spotY, p.x, p.y);
        if (d > 12.0) continue;
        final open = _nearestOpponentDistance(p.x, p.y, opp);
        final lane = _openLane(spotX, spotY, p.x, p.y, opp);
        if (open >= 2.0 && lane >= 1.0) safeBack.add(p);
      }
      if (safeBack.isNotEmpty) {
        safeBack.sort((a, b) {
          final da = _dist(a.x, a.y, spotX, spotY);
          final db = _dist(b.x, b.y, spotX, spotY);
          if ((da - db).abs() > 1e-9) return da.compareTo(db);
          return a.id.compareTo(b.id);
        });
        consider(safeBack.first, backwardSafe: true);
      } else if (candidates.isNotEmpty) {
        final sorted = List<SetPiecePlayer>.of(candidates)
          ..sort((a, b) {
            final da = _dist(a.x, a.y, spotX, spotY);
            final db = _dist(b.x, b.y, spotX, spotY);
            if ((da - db).abs() > 1e-9) return da.compareTo(db);
            return a.id.compareTo(b.id);
          });
        consider(sorted.first, backwardSafe: true);
      }
    }
    final chosenReceiver = receiver;
    final chosenTarget = targetPoint;
    if (chosenReceiver != null && chosenTarget != null) {
      targets[chosenReceiver.id] = SetPieceTarget(
        x: chosenTarget.x,
        y: chosenTarget.y,
        ownX: chosenTarget.ownX,
        ownY: chosenTarget.ownY,
        role: 'throwTarget',
        priority: 1,
      );
      // Ближайшие партнёры делают шаг к линии/открываются под бросок.
      for (final p in team.players) {
        if (p.id == taker.id ||
            p.id == chosenReceiver.id ||
            p.slot == 'GK') {
          continue;
        }
        final d = _dist(p.x, p.y, spotX, spotY);
        if (d > 16.0) continue;
        final base = targets[p.id]!;
        final towardY = base.ownY + (spotOwnY >= 34.0 ? 2.5 : -2.5);
        final towardX = base.ownX + 0.6;
        targets[p.id] = _target(
          team,
          towardX,
          towardY,
          'openForThrow',
        );
      }
    }
    final dToReceiver = receiver == null
        ? 10.0
        : _dist(spotX, spotY, targetPoint!.x, targetPoint!.y);
    return SetPiecePlan(
      kind: 'throwIn',
      mode: dToReceiver > 12.0
          ? SetPieceMode.throwInLong
          : SetPieceMode.throwInShort,
      takerId: taker.id,
      spotX: spotX,
      spotY: spotY,
      goalX: goalX,
      goalY: 34.0,
      attackDirection: team.attacksRight ? 1.0 : -1.0,
      targets: targets,
      receiverId: receiver?.id,
      targetX: targetPoint?.x,
      targetY: targetPoint?.y,
      targetZ: 1.25,
      createdSim: simTime,
    );
  }

  // -------------------------------------------------------------------------
  // Goal kick
  // -------------------------------------------------------------------------

  static SetPiecePlan planGoalKick({
    required SetPieceTeam team,
    required SetPieceTeam opp,
    required String takerId,
    required int seed,
    double simTime = 0.0,
  }) {
    final taker = _takerOf(team, takerId);
    final goalX = team.attacksRight ? 105.0 : 0.0;
    final spotOwnX = 5.5;
    final spotOwnY = 34.0;
    final spotX = _absX(team, spotOwnX);
    final spotY = _absY(team, spotOwnY);
    final targets = <String, SetPieceTarget>{};
    for (final p in team.players) {
      targets[p.id] = _formationTarget(team, p.id, 'shape');
    }
    for (final p in opp.players) {
      targets[p.id] = _formationTarget(opp, p.id, 'shape');
    }
    if (taker == null) {
      return SetPiecePlan(
        kind: 'goalKick',
        mode: SetPieceMode.goalKickLong,
        takerId: takerId,
        spotX: spotX,
        spotY: spotY,
        goalX: goalX,
        goalY: 34.0,
        attackDirection: team.attacksRight ? 1.0 : -1.0,
        targets: targets,
        createdSim: simTime,
      );
    }
    targets[taker.id] = _target(team, 4.5, 34.0, 'taker');
    final preferLong = team.gkDistribution == 'long';
    final preferShort = team.gkDistribution == 'short';
    final shortMode =
        !preferLong && (preferShort || opp.pressing <= 0);
    final key = '${team.id}:${(simTime * 100).round()}';

    if (shortMode) {
      final defenders = team.players
          .where(
            (p) =>
                p.id != taker.id &&
                const {'LB', 'RB', 'CB', 'LCB', 'RCB'}.contains(p.slot),
          )
          .toList();
      final options = (defenders.isEmpty ? team.players : defenders)
          .where((p) => p.id != taker.id && p.slot != 'GK')
          .toList();
      SetPiecePlayer? receiver;
      SetPieceTarget? targetPoint;
      var best = double.negativeInfinity;
      for (var i = 0; i < options.length; i++) {
        final p = options[i];
        final ownY = i.isEven ? 14.0 + (i % 3) * 3.0 : 54.0 - (i % 3) * 3.0;
        final ownX = 18.0 + (i % 3) * 3.5;
        final t = _target(team, ownX, ownY, 'gkShortOption', priority: 2);
        targets[p.id] = t;
        final open = _nearestOpponentDistance(t.x, t.y, opp).clamp(0.0, 8.0);
        final lane = _openLane(spotX, spotY, t.x, t.y, opp).clamp(0.0, 8.0);
        final score = open * 0.45 +
            lane * 0.35 -
            _dist(spotX, spotY, t.x, t.y) * 0.04 +
            _noise('gk:short:${p.id}:$key', seed) * 0.2;
        if (score > best) {
          best = score;
          receiver = p;
          targetPoint = t;
        }
      }
      for (final p in team.players) {
        if (p.id == taker.id || p.id == receiver?.id || p.slot == 'GK') {
          continue;
        }
        final base = targets[p.id]!;
        targets[p.id] = _target(
          team,
          math.min(72.0, base.ownX + 4.0),
          base.ownY,
          'shape',
        );
      }
      return SetPiecePlan(
        kind: 'goalKick',
        mode: SetPieceMode.goalKickShort,
        takerId: taker.id,
        spotX: spotX,
        spotY: spotY,
        goalX: goalX,
        goalY: 34.0,
        attackDirection: team.attacksRight ? 1.0 : -1.0,
        targets: targets,
        receiverId: receiver?.id,
        targetX: targetPoint?.x,
        targetY: targetPoint?.y,
        targetZ: 0.15,
        createdSim: simTime,
      );
    }

    // Длинный заброс на форварда/атакующего.
    final forwards = team.players
        .where(
          (p) =>
              p.id != taker.id &&
              p.slot != 'GK' &&
              const {'ST', 'AM', 'LW', 'RW', 'W'}.contains(p.slot),
        )
        .toList();
    final pool = forwards.isEmpty
        ? team.players.where((p) => p.id != taker.id && p.slot != 'GK').toList()
        : forwards;
    final sorted = List<SetPiecePlayer>.of(pool)
      ..sort((a, b) {
        final sa = _aerialScore(a) +
            _noise('gk:long:${a.id}:$key', seed) * 0.1;
        final sb = _aerialScore(b) +
            _noise('gk:long:${b.id}:$key', seed) * 0.1;
        if ((sb - sa).abs() > 1e-9) return sb.compareTo(sa);
        return a.id.compareTo(b.id);
      });
    final receiver = sorted.isEmpty ? null : sorted.first;
    SetPieceTarget? targetPoint;
    if (receiver != null) {
      final targetOwnX = 52.0 + _noise('gk:longX:$key', seed) * 13.0;
      final targetOwnY =
          34.0 + (_noise('gk:longY:$key', seed) - 0.5) * 22.0;
      targetPoint = _target(
        team,
        targetOwnX,
        targetOwnY.clamp(14.0, 54.0).toDouble(),
        'gkLongTarget',
        priority: 1,
      );
      targets[receiver.id] = targetPoint;
    }
    for (final p in team.players) {
      if (p.id == taker.id || p.id == receiver?.id || p.slot == 'GK') {
        continue;
      }
      final base = targets[p.id]!;
      final ownX = base.ownX < 35.0 ? base.ownX + 8.0 : base.ownX;
      final ty = base.ownY < 34.0 ? base.ownY : base.ownY;
      targets[p.id] = _target(
        team,
        ownX.clamp(6.0, 92.0).toDouble(),
        ty,
        'secondBall',
      );
    }
    return SetPiecePlan(
      kind: 'goalKick',
      mode: SetPieceMode.goalKickLong,
      takerId: taker.id,
      spotX: spotX,
      spotY: spotY,
      goalX: goalX,
      goalY: 34.0,
      attackDirection: team.attacksRight ? 1.0 : -1.0,
      targets: targets,
      receiverId: receiver?.id,
      targetX: targetPoint?.x,
      targetY: targetPoint?.y,
      targetZ: 2.0,
      createdSim: simTime,
    );
  }

  // -------------------------------------------------------------------------
  // Kickoff
  // -------------------------------------------------------------------------

  static SetPiecePlan planKickoff({
    required SetPieceTeam team,
    required SetPieceTeam opp,
    required String takerId,
    double simTime = 0.0,
  }) {
    final goalX = team.attacksRight ? 105.0 : 0.0;
    final targets = <String, SetPieceTarget>{};
    for (final p in team.players) {
      targets[p.id] = _formationTarget(team, p.id, 'shape');
    }
    for (final p in opp.players) {
      targets[p.id] = _formationTarget(opp, p.id, 'shape');
    }
    final taker = _takerOf(team, takerId);
    if (taker != null) {
      targets[taker.id] = _target(team, 51.85, 34.0, 'taker');
    }
    return SetPiecePlan(
      kind: 'kickoff',
      mode: SetPieceMode.kickoffPass,
      takerId: takerId,
      spotX: 52.5,
      spotY: 34.0,
      goalX: goalX,
      goalY: 34.0,
      attackDirection: team.attacksRight ? 1.0 : -1.0,
      targets: targets,
      createdSim: simTime,
    );
  }
}
