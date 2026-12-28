import 'dart:math' as math;

import 'match_balance.dart';

/// Параметры движения одного игрока на шаг симуляции.
class PlayerMotionParams {
  const PlayerMotionParams({
    required this.maxSpeed,
    required this.agility,
    required this.energyFactor,
    this.manual = false,
    this.chasing = false,
    this.intensity = 1.0,
    this.movingBackward = false,
    this.strafing = false,
    this.allowBackpedal = true,
  });

  final double maxSpeed;
  final double agility;
  final double energyFactor;
  final bool manual;
  final bool chasing;
  final double intensity;
  final bool movingBackward;
  final bool strafing;
  final bool allowBackpedal;

  double get accelLimit =>
      (manual ? MatchBalance.manualAccel : MatchBalance.aiAccelBase + agility * MatchBalance.aiAccelAgility) *
      energyFactor;

  double get brakeLimit =>
      (manual ? MatchBalance.manualBrake : MatchBalance.aiBrakeBase + agility * MatchBalance.aiBrakeAgility) *
      energyFactor;

  double get turnRate =>
      (MatchBalance.turnRateBase + agility * MatchBalance.turnRateAgility) *
      (manual ? 1.8 : 1.0);
}

/// Результат шага планарного движения: новая скорость, поворот корпуса и
/// признаки резкого разворота/потери равновесия.
class PlayerMotionStep {
  const PlayerMotionStep({
    required this.vx,
    required this.vy,
    required this.angularVelocity,
    required this.sharpTurn,
    required this.offBalance,
  });

  final double vx;
  final double vy;

  /// Угловая скорость поворота корпуса (рад/с).
  final double angularVelocity;

  /// Игрок сделал резкий разворот на скорости в этом шаге.
  final bool sharpTurn;
  final bool offBalance;
}

double _approachAngle(double current, double target, double maxDelta) {
  var delta = (target - current) % (math.pi * 2);
  if (delta > math.pi) delta -= math.pi * 2;
  if (delta < -math.pi) delta += math.pi * 2;
  if (delta.abs() <= maxDelta) return target;
  return current + delta.sign * maxDelta;
}

/// Ограничивает ускорение/торможение и считает поворот корпуса.
///
/// Чистая функция: не использует RNG и не читает состояние мира. Торможение
/// применяется, если целевая скорость противоположна текущей или мала, иначе
/// ускорение. Резкий разворот на скорости режет темп и помечает игрока как
/// потерявшего равновесие (визуальный наклон/замедление).
PlayerMotionStep stepPlayerMotion({
  required double currentX,
  required double currentY,
  required double vx,
  required double vy,
  required double facing,
  required double targetX,
  required double targetY,
  required double dt,
  required PlayerMotionParams params,
}) {
  if (dt <= 0) {
    return PlayerMotionStep(
      vx: vx,
      vy: vy,
      angularVelocity: 0,
      sharpTurn: false,
      offBalance: false,
    );
  }
  final dx = targetX - currentX;
  final dy = targetY - currentY;
  final dist = math.sqrt(dx * dx + dy * dy);
  var desiredX = 0.0;
  var desiredY = 0.0;
  var desiredSpeed = 0.0;
  var desiredAngle = facing;
  if (dist > 0.35) {
    var topSpeed = params.maxSpeed;
    if (params.manual) {
      topSpeed *= params.chasing ? 1.0 : params.intensity.clamp(0.0, 1.5);
    } else if (params.allowBackpedal) {
      if (params.movingBackward) {
        topSpeed *= MatchBalance.backpedalSpeedFactor;
      } else if (params.strafing) {
        topSpeed *= MatchBalance.strafeSpeedFactor;
      }
    }
    desiredAngle = math.atan2(dy, dx);
    // Подход к точке: не перелетаем её и умеем затормозить заранее.
    final curSpeed = math.sqrt(vx * vx + vy * vy);
    desiredSpeed = math.min(topSpeed, dist / dt * 0.75);
    if (curSpeed > 0.1 && dist < curSpeed * curSpeed / (2.0 * params.brakeLimit)) {
      desiredSpeed = math.min(desiredSpeed, dist / dt * 0.75);
    }
    desiredX = dx / dist * desiredSpeed;
    desiredY = dy / dist * desiredSpeed;
  }

  final curSpeed = math.sqrt(vx * vx + vy * vy);
  var angularVelocity = 0.0;
  var sharpTurn = false;
  var offBalance = false;
  var nextFacing = facing;
  if (curSpeed > 0.6 && params.manual) {
    final moveAngle = math.atan2(vy, vx);
    final diff = _angleDelta(facing, moveAngle).abs();
    sharpTurn = diff > MatchBalance.sharpTurnAngle &&
        curSpeed > MatchBalance.sharpTurnMinSpeed;
    if (sharpTurn) offBalance = true;
    nextFacing = _approachAngle(facing, moveAngle, params.turnRate * dt);
    angularVelocity = _angleDelta(facing, nextFacing) / dt;
  } else if (desiredX != 0 || desiredY != 0) {
    final diff = _angleDelta(facing, desiredAngle).abs();
    final speedRatio = (curSpeed / math.max(1.0, params.maxSpeed)).clamp(0.0, 1.0);
    sharpTurn = diff > MatchBalance.sharpTurnAngle * 1.15 &&
        curSpeed > MatchBalance.sharpTurnMinSpeed * 1.25;
    if (sharpTurn) {
      offBalance = true;
      // Потеря темпа и части скорости при резком развороте на спринте.
      desiredX *= MatchBalance.sharpTurnSpeedLoss;
      desiredY *= MatchBalance.sharpTurnSpeedLoss;
    }
    final turnSpeed = params.turnRate * (1.0 - 0.30 * speedRatio);
    nextFacing = _approachAngle(facing, desiredAngle, turnSpeed * dt);
    angularVelocity = _angleDelta(facing, nextFacing) / dt;
    if (diff > 0.7 && speedRatio > 0.5) {
      angularVelocity += _angleDelta(facing, desiredAngle).sign * 0.15;
    }
  } else if (curSpeed > 0.6) {
    // Торможение: корпус ещё смотрит по инерции, но угловая скорость гаснет.
    nextFacing = facing;
  }

  final dvx = desiredX - vx;
  final dvy = desiredY - vy;
  double nextVx;
  double nextVy;
  if (params.manual) {
    // Ручной персонаж отзывается на стик быстро (см. тесты управления), но
    // интенсивность стика по-прежнему ограничивает скорость.
    final k = math.min(1.0, dt * (18.0 + params.agility * 10.0)).toDouble();
    nextVx = vx + dvx * k;
    nextVy = vy + dvy * k;
    if (sharpTurn) {
      nextVx *= MatchBalance.sharpTurnSpeedLoss;
      nextVy *= MatchBalance.sharpTurnSpeedLoss;
    }
  } else {
    final dvLen = math.sqrt(dvx * dvx + dvy * dvy);
    final accelerating =
        (desiredX != 0 || desiredY != 0) &&
        (vx * desiredX + vy * desiredY) >= 0;
    final limit = (accelerating ? params.accelLimit : params.brakeLimit) * dt;
    if (dvLen > limit && dvLen > 1e-9) {
      final k = limit / dvLen;
      nextVx = vx + dvx * k;
      nextVy = vy + dvy * k;
    } else {
      nextVx = desiredX;
      nextVy = desiredY;
    }
  }
  // Легкое затухание при полной остановке на месте.
  if (desiredSpeed == 0 && nextVx.abs() + nextVy.abs() < 0.02) {
    nextVx = 0;
    nextVy = 0;
  }
  return PlayerMotionStep(
    vx: nextVx,
    vy: nextVy,
    angularVelocity: angularVelocity,
    sharpTurn: sharpTurn,
    offBalance: offBalance,
  );
}

double _angleDelta(double from, double to) {
  var delta = (to - from) % (math.pi * 2);
  if (delta > math.pi) delta -= math.pi * 2;
  if (delta < -math.pi) delta += math.pi * 2;
  return delta;
}

/// Разводит двух соприкасающихся игроков с учётом их массы (силы).
/// Возвращает сдвиги позиций `(dx1, dy1, dx2, dy2)`.
({double ax, double ay, double bx, double by}) resolvePlayerContact({
  required double ax,
  required double ay,
  required double bx,
  required double by,
  double strengthA = 0.5,
  double strengthB = 0.5,
  double radius = MatchBalance.contactRadius,
  double impulse = MatchBalance.contactImpulse,
}) {
  final dx = ax - bx;
  final dy = ay - by;
  final dist = math.sqrt(dx * dx + dy * dy);
  if (dist >= radius || dist < 1e-3) {
    return (ax: 0, ay: 0, bx: 0, by: 0);
  }
  final push = (radius - dist) * impulse;
  final massA = 0.55 + strengthA * 0.9;
  final massB = 0.55 + strengthB * 0.9;
  final total = massA + massB;
  final shareA = massB / total;
  final shareB = massA / total;
  final nx = dx / dist;
  final ny = dy / dist;
  return (
    ax: nx * push * shareA,
    ay: ny * push * shareA,
    bx: -nx * push * shareB,
    by: -ny * push * shareB,
  );
}
