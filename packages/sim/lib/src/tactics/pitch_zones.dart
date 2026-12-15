/// Геометрия поля для тактической модели, конструктора и 2D-матча.
///
/// Координаты нормализованы и заданы в системе атакующей команды:
/// x = 0 — свои ворота, x = 1 — чужие ворота; y = 0 — левая бровка,
/// y = 1 — правая бровка (если смотреть в направлении атаки).
library;

/// Треть поля.
enum PitchThird { defensive, middle, finalThird }

/// Канал поля: два фланга, два полуфланга и центр.
enum PitchChannel { leftFlank, leftHalfSpace, center, rightHalfSpace, rightFlank }

/// Точка на нормализованном поле.
class PitchPoint {
  const PitchPoint(this.x, this.y);

  final double x;
  final double y;

  PitchPoint clamp() => PitchPoint(x.clamp(0.0, 1.0).toDouble(), y.clamp(0.0, 1.0).toDouble());

  /// Зеркальная точка для команды, атакующей в обратную сторону.
  PitchPoint mirror() => PitchPoint(1.0 - x, 1.0 - y);

  @override
  String toString() => 'PitchPoint(${x.toStringAsFixed(3)}, ${y.toStringAsFixed(3)})';

  @override
  bool operator ==(Object other) => other is PitchPoint && (other.x - x).abs() < 1e-9 && (other.y - y).abs() < 1e-9;

  @override
  int get hashCode => Object.hash((x * 1e6).round(), (y * 1e6).round());
}

/// Одна из 15 зон: канал × треть.
class PitchZone {
  const PitchZone(this.third, this.channel);

  final PitchThird third;
  final PitchChannel channel;

  String get id => '${_thirdCode(third)}-${_channelCode(channel)}';

  String get labelRu {
    final thirdLabel = switch (third) {
      PitchThird.defensive => 'своя треть',
      PitchThird.middle => 'средняя треть',
      PitchThird.finalThird => 'финальная треть',
    };
    return '${channelLabelRu[channel]} · $thirdLabel';
  }

  /// Центр зоны в нормализованных координатах.
  PitchPoint get center => PitchPoint(_thirdCenterX[third]!, _channelCenterY[channel]!);

  static const Map<PitchThird, double> _thirdCenterX = {
    PitchThird.defensive: 0.18,
    PitchThird.middle: 0.50,
    PitchThird.finalThird: 0.82,
  };

  static const Map<PitchChannel, double> _channelCenterY = {
    PitchChannel.leftFlank: 0.09,
    PitchChannel.leftHalfSpace: 0.28,
    PitchChannel.center: 0.50,
    PitchChannel.rightHalfSpace: 0.72,
    PitchChannel.rightFlank: 0.91,
  };

  static String _thirdCode(PitchThird third) => switch (third) {
        PitchThird.defensive => 'd',
        PitchThird.middle => 'm',
        PitchThird.finalThird => 'f',
      };

  static String _channelCode(PitchChannel channel) => switch (channel) {
        PitchChannel.leftFlank => 'LF',
        PitchChannel.leftHalfSpace => 'LH',
        PitchChannel.center => 'C',
        PitchChannel.rightHalfSpace => 'RH',
        PitchChannel.rightFlank => 'RF',
      };

  @override
  String toString() => id;

  @override
  bool operator ==(Object other) => other is PitchZone && other.third == third && other.channel == channel;

  @override
  int get hashCode => Object.hash(third, channel);
}

const Map<PitchChannel, String> channelLabelRu = {
  PitchChannel.leftFlank: 'Левый фланг',
  PitchChannel.leftHalfSpace: 'Левый полуфланг',
  PitchChannel.center: 'Центр',
  PitchChannel.rightHalfSpace: 'Правый полуфланг',
  PitchChannel.rightFlank: 'Правый фланг',
};

const Map<PitchThird, String> thirdLabelRu = {
  PitchThird.defensive: 'Своя треть',
  PitchThird.middle: 'Средняя треть',
  PitchThird.finalThird: 'Финальная треть',
};

const List<PitchChannel> pitchChannels = [
  PitchChannel.leftFlank,
  PitchChannel.leftHalfSpace,
  PitchChannel.center,
  PitchChannel.rightHalfSpace,
  PitchChannel.rightFlank,
];

const List<PitchThird> pitchThirds = [
  PitchThird.defensive,
  PitchThird.middle,
  PitchThird.finalThird,
];

/// Все 15 зон в порядке «треть → канал».
final List<PitchZone> pitchZones = [
  for (final third in pitchThirds)
    for (final channel in pitchChannels) PitchZone(third, channel),
];

final Map<String, PitchZone> _zonesById = {for (final zone in pitchZones) zone.id: zone};

PitchZone? pitchZoneById(String id) => _zonesById[id];

/// Три коридора для тактической модели: левый, центр, правый.
const List<List<PitchChannel>> corridorChannels = [
  [PitchChannel.leftFlank, PitchChannel.leftHalfSpace],
  [PitchChannel.center],
  [PitchChannel.rightHalfSpace, PitchChannel.rightFlank],
];

/// Доля канала внутри коридора: [фланг, полуфланг].
const List<double> leftFlankSplit = [0.62, 0.38];
const List<double> rightFlankSplit = [0.38, 0.62];

/// Канал по поперечной координате.
PitchChannel channelForY(double y) {
  if (y < 0.19) return PitchChannel.leftFlank;
  if (y < 0.38) return PitchChannel.leftHalfSpace;
  if (y < 0.62) return PitchChannel.center;
  if (y < 0.82) return PitchChannel.rightHalfSpace;
  return PitchChannel.rightFlank;
}

/// Треть по продольной координате.
PitchThird thirdForX(double x) {
  if (x < 0.34) return PitchThird.defensive;
  if (x < 0.67) return PitchThird.middle;
  return PitchThird.finalThird;
}

/// Зона точки поля.
PitchZone zoneForPoint(PitchPoint point) => PitchZone(thirdForX(point.x), channelForY(point.y));

/// Индекс коридора (0 — левый, 1 — центр, 2 — правый) для точки поля.
int corridorIndexForY(double y) {
  if (y < 0.38) return 0;
  if (y < 0.62) return 1;
  return 2;
}

/// Индекс коридора для канала.
int corridorIndexForChannel(PitchChannel channel) {
  switch (channel) {
    case PitchChannel.leftFlank:
    case PitchChannel.leftHalfSpace:
      return 0;
    case PitchChannel.center:
      return 1;
    case PitchChannel.rightHalfSpace:
    case PitchChannel.rightFlank:
      return 2;
  }
}

/// Базовые позиции слотов формации в атаке (x — к чужим воротам).
/// Списки строго соответствуют [formationSlots].
const Map<String, List<PitchPoint>> formationAnchors = {
  '4-3-3': [
    PitchPoint(0.05, 0.50), // GK
    PitchPoint(0.24, 0.12), // LB
    PitchPoint(0.20, 0.38), // CB
    PitchPoint(0.20, 0.62), // CB
    PitchPoint(0.24, 0.88), // RB
    PitchPoint(0.46, 0.28), // CM
    PitchPoint(0.42, 0.50), // CM
    PitchPoint(0.46, 0.72), // CM
    PitchPoint(0.73, 0.12), // LW
    PitchPoint(0.81, 0.50), // ST
    PitchPoint(0.73, 0.88), // RW
  ],
  '4-2-3-1': [
    PitchPoint(0.05, 0.50), // GK
    PitchPoint(0.24, 0.12), // LB
    PitchPoint(0.20, 0.38), // CB
    PitchPoint(0.20, 0.62), // CB
    PitchPoint(0.24, 0.88), // RB
    PitchPoint(0.38, 0.36), // DM
    PitchPoint(0.38, 0.64), // DM
    PitchPoint(0.63, 0.16), // AM
    PitchPoint(0.63, 0.50), // AM
    PitchPoint(0.63, 0.84), // AM
    PitchPoint(0.81, 0.50), // ST
  ],
  '4-4-2': [
    PitchPoint(0.05, 0.50), // GK
    PitchPoint(0.24, 0.12), // LB
    PitchPoint(0.20, 0.38), // CB
    PitchPoint(0.20, 0.62), // CB
    PitchPoint(0.24, 0.88), // RB
    PitchPoint(0.50, 0.10), // LM
    PitchPoint(0.44, 0.38), // CM
    PitchPoint(0.44, 0.62), // CM
    PitchPoint(0.50, 0.90), // RM
    PitchPoint(0.78, 0.42), // ST
    PitchPoint(0.78, 0.58), // ST
  ],
  '4-1-4-1': [
    PitchPoint(0.05, 0.50), // GK
    PitchPoint(0.24, 0.12), // LB
    PitchPoint(0.20, 0.38), // CB
    PitchPoint(0.20, 0.62), // CB
    PitchPoint(0.24, 0.88), // RB
    PitchPoint(0.36, 0.50), // DM
    PitchPoint(0.56, 0.10), // LM
    PitchPoint(0.50, 0.38), // CM
    PitchPoint(0.50, 0.62), // CM
    PitchPoint(0.56, 0.90), // RM
    PitchPoint(0.80, 0.50), // ST
  ],
  '3-5-2': [
    PitchPoint(0.05, 0.50), // GK
    PitchPoint(0.20, 0.25), // CB
    PitchPoint(0.17, 0.50), // CB
    PitchPoint(0.20, 0.75), // CB
    PitchPoint(0.50, 0.08), // LM
    PitchPoint(0.50, 0.32), // CM
    PitchPoint(0.38, 0.50), // DM
    PitchPoint(0.50, 0.68), // CM
    PitchPoint(0.50, 0.92), // RM
    PitchPoint(0.78, 0.42), // ST
    PitchPoint(0.78, 0.58), // ST
  ],
  '5-3-2': [
    PitchPoint(0.05, 0.50), // GK
    PitchPoint(0.31, 0.08), // LB
    PitchPoint(0.18, 0.28), // CB
    PitchPoint(0.15, 0.50), // CB
    PitchPoint(0.18, 0.72), // CB
    PitchPoint(0.31, 0.92), // RB
    PitchPoint(0.48, 0.30), // CM
    PitchPoint(0.44, 0.50), // CM
    PitchPoint(0.48, 0.70), // CM
    PitchPoint(0.76, 0.42), // ST
    PitchPoint(0.76, 0.58), // ST
  ],
};

/// Базовые позиции слотов для формации (с безопасным запасным вариантом).
List<PitchPoint> anchorsForFormation(String formation) =>
    formationAnchors[formation] ?? formationAnchors['4-3-3']!;

/// Позиция слота по индексу в формации.
PitchPoint? anchorForSlot(String formation, int index) {
  final anchors = anchorsForFormation(formation);
  if (index < 0 || index >= anchors.length) return null;
  return anchors[index];
}

/// Канал слота формации.
PitchChannel? channelForSlot(String formation, int index) {
  final anchor = anchorForSlot(formation, index);
  return anchor == null ? null : channelForY(anchor.y);
}

/// Коридор слота формации.
int? corridorForSlot(String formation, int index) {
  final anchor = anchorForSlot(formation, index);
  return anchor == null ? null : corridorIndexForY(anchor.y);
}

/// Сторона слота: -1 — левая, 1 — правая (для центральных слотов — 0).
int sideForSlot(String formation, int index) {
  final anchor = anchorForSlot(formation, index);
  if (anchor == null) return 0;
  if (anchor.y < 0.40) return -1;
  if (anchor.y > 0.60) return 1;
  return 0;
}
