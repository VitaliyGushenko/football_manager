import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';
import 'globe_geometry_data.dart';

/// Описание играбельной страны для глобуса выбора карьеры.
class PlayableCountry {
  const PlayableCountry({
    required this.code,
    required this.nameRu,
    required this.flagIso3,
    required this.lat,
    required this.lon,
    this.pinDx = 0,
    this.pinDy = 0,
  });

  final String code;
  final String nameRu;
  final String flagIso3;
  final double lat;
  final double lon;

  /// Небольшое визуальное смещение маркера (в долях радиуса глобуса),
  /// чтобы плотные страны Европы не перекрывали друг друга.
  final double pinDx;
  final double pinDy;
}

const List<PlayableCountry> playableCountries = [
  PlayableCountry(code: 'ENG', nameRu: 'Англия', flagIso3: 'GBR', lat: 52.5, lon: -1.5, pinDx: -0.06, pinDy: 0.02),
  PlayableCountry(code: 'SCO', nameRu: 'Шотландия', flagIso3: 'GBR', lat: 56.8, lon: -4.0, pinDx: -0.06, pinDy: -0.04),
  PlayableCountry(code: 'ESP', nameRu: 'Испания', flagIso3: 'ESP', lat: 40.2, lon: -3.7, pinDx: -0.02, pinDy: 0.01),
  PlayableCountry(code: 'POR', nameRu: 'Португалия', flagIso3: 'PRT', lat: 39.5, lon: -8.0, pinDx: -0.06, pinDy: 0.03),
  PlayableCountry(code: 'FRA', nameRu: 'Франция', flagIso3: 'FRA', lat: 46.6, lon: 2.2, pinDx: -0.01, pinDy: -0.01),
  PlayableCountry(code: 'GER', nameRu: 'Германия', flagIso3: 'DEU', lat: 51.2, lon: 10.4, pinDx: 0.01, pinDy: -0.02),
  PlayableCountry(code: 'NED', nameRu: 'Нидерланды', flagIso3: 'NLD', lat: 52.3, lon: 5.3, pinDx: 0.05, pinDy: -0.05),
  PlayableCountry(code: 'BEL', nameRu: 'Бельгия', flagIso3: 'BEL', lat: 50.8, lon: 4.5, pinDx: -0.06, pinDy: 0.04),
  PlayableCountry(code: 'ITA', nameRu: 'Италия', flagIso3: 'ITA', lat: 42.8, lon: 12.6, pinDx: 0.02, pinDy: 0.05),
  PlayableCountry(code: 'AUT', nameRu: 'Австрия', flagIso3: 'AUT', lat: 47.6, lon: 14.1, pinDx: 0.04, pinDy: 0.0),
  PlayableCountry(code: 'TUR', nameRu: 'Турция', flagIso3: 'TUR', lat: 39.0, lon: 35.2, pinDx: 0.02, pinDy: 0.02),
];

const double _defaultCenterLon = 15.0;
const double _defaultCenterLat = 51.0;
const double _defaultZoom = 1.0;
const double _minZoom = 0.78;
const double _maxZoom = 1.55;
const double _minPitch = -80.0;
const double _maxPitch = 80.0;
const double _dragSensitivity = 0.42;

class _Vec3 {
  const _Vec3(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;
}

_Vec3 _geoVector(double lonDeg, double latDeg) {
  final lon = lonDeg * math.pi / 180.0;
  final lat = latDeg * math.pi / 180.0;
  final cosLat = math.cos(lat);
  return _Vec3(cosLat * math.sin(lon), math.sin(lat), cosLat * math.cos(lon));
}

double _dot(_Vec3 a, _Vec3 b) => a.x * b.x + a.y * b.y + a.z * b.z;

class _GeoPoint {
  _GeoPoint(this.lon, this.lat) : vec = _geoVector(lon, lat);

  final double lon;
  final double lat;
  final _Vec3 vec;
}

class _GeoPolygon {
  _GeoPolygon(this.points);

  final List<_GeoPoint> points;
}

class _GeoLine {
  _GeoLine(this.points);

  final List<_GeoPoint> points;
}

/// Загруженная и подготовленная геометрия глобуса из assets/geo.
class _GlobeGeometry {
  _GlobeGeometry._({
    required this.land,
    required this.countries,
    required this.gridLines,
  });

  final List<_GeoPolygon> land;
  final Map<String, List<_GeoPolygon>> countries;
  final List<_GeoLine> gridLines;

  static _GlobeGeometry? _cached;

  static _GlobeGeometry load() {
    return _cached ??= _parse();
  }

  static _GlobeGeometry _parse() {
    final decoded = jsonDecode(globeGeometryJson) as Map<String, dynamic>;

    List<_GeoPolygon> parseRings(dynamic value) {
      final result = <_GeoPolygon>[];
      if (value is! List) return result;
      for (final ring in value) {
        if (ring is! List) continue;
        final points = <_GeoPoint>[];
        for (final coord in ring) {
          if (coord is! List || coord.length < 2) continue;
          final lon = (coord[0] as num).toDouble();
          final lat = (coord[1] as num).toDouble();
          points.add(_GeoPoint(lon, lat));
        }
        if (points.length >= 3) result.add(_GeoPolygon(points));
      }
      return result;
    }

    final countriesRaw = decoded['countries'] as Map<String, dynamic>? ?? const {};
    final countries = <String, List<_GeoPolygon>>{
      for (final entry in countriesRaw.entries) entry.key: parseRings(entry.value),
    };

    final gridLines = <_GeoLine>[];
    for (var lat = -80.0; lat <= 80.0; lat += 20.0) {
      gridLines.add(_GeoLine([
        for (var lon = -180.0; lon <= 180.0; lon += 4.0) _GeoPoint(lon, lat),
      ]));
    }
    for (var lon = -180.0; lon <= 180.0; lon += 15.0) {
      gridLines.add(_GeoLine([
        for (var lat = -84.0; lat <= 84.0; lat += 4.0) _GeoPoint(lon, lat),
      ]));
    }

    return _GlobeGeometry._(
      land: parseRings(decoded['land']),
      countries: countries,
      gridLines: gridLines,
    );
  }
}

class _CamPoint {
  const _CamPoint(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;
}

/// Проекция единичной сферы на экран: центр задаётся широтой/долготой,
/// поворот — ортонормированный базис камеры (right, up, front).
class _GlobeProjection {
  _GlobeProjection({
    required this.size,
    required double centerLon,
    required double centerLat,
    required double zoom,
  }) : center = Offset(size.width / 2, size.height / 2),
       radius = _globeRadius(size) * zoom,
       right = _Vec3(
         math.cos(centerLon * math.pi / 180.0),
         0,
         -math.sin(centerLon * math.pi / 180.0),
       ),
       up = _Vec3(
         -math.sin(centerLat * math.pi / 180.0) * math.sin(centerLon * math.pi / 180.0),
         math.cos(centerLat * math.pi / 180.0),
         -math.sin(centerLat * math.pi / 180.0) * math.cos(centerLon * math.pi / 180.0),
       ),
       front = _geoVector(centerLon, centerLat);

  final Size size;
  final Offset center;
  final double radius;
  final _Vec3 right;
  final _Vec3 up;
  final _Vec3 front;

  _CamPoint camera(_Vec3 v) => _CamPoint(_dot(v, right), _dot(v, up), _dot(v, front));

  Offset screenOfCamera(_CamPoint p) => Offset(
    center.dx + p.x * radius,
    center.dy - p.y * radius,
  );

  Offset screenOfVec(_Vec3 v) => screenOfCamera(camera(v));

  double depthOfVec(_Vec3 v) => _dot(v, front);

  /// Обратная проекция точки экрана на видимую полусферу: возвращает
  /// (долгота, широта) или null, если точка вне диска глобуса.
  ({double lon, double lat})? unproject(Offset local) {
    final nx = (local.dx - center.dx) / radius;
    final ny = -(local.dy - center.dy) / radius;
    final r2 = nx * nx + ny * ny;
    if (r2 > 1.0) return null;
    final nz = math.sqrt(math.max(0.0, 1.0 - r2));
    final x = right.x * nx + up.x * ny + front.x * nz;
    final y = right.y * nx + up.y * ny + front.y * nz;
    final z = right.z * nx + up.z * ny + front.z * nz;
    final lat = math.asin(y.clamp(-1.0, 1.0)) * 180.0 / math.pi;
    final lon = math.atan2(x, z) * 180.0 / math.pi;
    return (lon: lon, lat: lat);
  }
}

double _globeRadius(Size size) => size.shortestSide / 2 - size.shortestSide * 0.07;

/// Пересечение отрезка камеры с передней полусферой (z >= 0). Точка
/// пересечения нормализуется, чтобы лежать ровно на лимбе сферы.
_CamPoint? _horizonIntersection(_CamPoint a, _CamPoint b) {
  final denom = a.z - b.z;
  if (denom.abs() < 1e-9) return null;
  final t = a.z / denom;
  var x = a.x + (b.x - a.x) * t;
  var y = a.y + (b.y - a.y) * t;
  final len = math.sqrt(x * x + y * y);
  if (len > 1e-9) {
    x /= len;
    y /= len;
  }
  return _CamPoint(x, y, 0);
}

/// Отсечение многоугольника по передней полусфере (z >= 0).
List<_CamPoint> _clipPolygonToFront(List<_CamPoint> points) {
  if (points.isEmpty) return const [];
  final result = <_CamPoint>[];
  var prev = points.last;
  var prevInside = prev.z >= 0;
  for (final current in points) {
    final currentInside = current.z >= 0;
    if (currentInside) {
      if (!prevInside) {
        final hit = _horizonIntersection(prev, current);
        if (hit != null) result.add(hit);
      }
      result.add(current);
    } else if (prevInside) {
      final hit = _horizonIntersection(prev, current);
      if (hit != null) result.add(hit);
    }
    prev = current;
    prevInside = currentInside;
  }
  return result;
}

/// Накладывает контур на Canvas, отсекая его по горизонту.
bool _addProjectedRing(
  Path path,
  List<_GeoPoint> ring,
  _GlobeProjection projection,
) {
  final camera = <_CamPoint>[];
  var anyFront = false;
  var allFront = true;
  for (final point in ring) {
    final cam = projection.camera(point.vec);
    camera.add(cam);
    if (cam.z >= 0) {
      anyFront = true;
    } else {
      allFront = false;
    }
  }
  if (!anyFront) return false;
  final visible = allFront ? camera : _clipPolygonToFront(camera);
  if (visible.length < 3) return false;
  final first = projection.screenOfCamera(visible.first);
  path.moveTo(first.dx, first.dy);
  for (var i = 1; i < visible.length; i++) {
    final p = projection.screenOfCamera(visible[i]);
    path.lineTo(p.dx, p.dy);
  }
  path.close();
  return true;
}

void _addProjectedPolyline(
  Path path,
  List<_GeoPoint> points,
  _GlobeProjection projection,
) {
  if (points.length < 2) return;
  var prev = projection.camera(points.first.vec);
  for (var i = 1; i < points.length; i++) {
    final current = projection.camera(points[i].vec);
    _addClippedSegment(path, prev, current, projection);
    prev = current;
  }
}

void _addClippedSegment(
  Path path,
  _CamPoint a,
  _CamPoint b,
  _GlobeProjection projection,
) {
  if (a.z < 0 && b.z < 0) return;
  _CamPoint start = a;
  _CamPoint end = b;
  if (a.z < 0) {
    final hit = _horizonIntersection(a, b);
    if (hit == null) return;
    start = hit;
  } else if (b.z < 0) {
    final hit = _horizonIntersection(a, b);
    if (hit == null) return;
    end = hit;
  }
  final s = projection.screenOfCamera(start);
  final e = projection.screenOfCamera(end);
  path.moveTo(s.dx, s.dy);
  path.lineTo(e.dx, e.dy);
}

bool _pointInRing(double lon, double lat, List<_GeoPoint> ring) {
  var inside = false;
  var j = ring.length - 1;
  for (var i = 0; i < ring.length; i++) {
    final a = ring[j];
    final b = ring[i];
    if ((a.lat > lat) != (b.lat > lat)) {
      final x = (b.lon - a.lon) * (lat - a.lat) / (b.lat - a.lat) + a.lon;
      if (lon < x) inside = !inside;
    }
    j = i;
  }
  return inside;
}

String? _countryAt(_GlobeGeometry geometry, double lon, double lat) {
  for (final country in playableCountries) {
    final polygons = geometry.countries[country.code];
    if (polygons == null) continue;
    for (final polygon in polygons) {
      if (_pointInRing(lon, lat, polygon.points)) return country.code;
    }
  }
  return null;
}

/// Интерактивный 3D-глобус: вращение перетаскиванием, инерция, зум,
/// выбор играбельной страны по территории или флажку.
class GlobeView extends StatefulWidget {
  const GlobeView({
    super.key,
    required this.selectedCountryCode,
    required this.onCountryTap,
  });

  final String? selectedCountryCode;
  final ValueChanged<String> onCountryTap;

  @override
  State<GlobeView> createState() => _GlobeViewState();
}

class _GlobeViewState extends State<GlobeView> with SingleTickerProviderStateMixin {
  late final _GlobeGeometry _geometry;

  double _centerLon = _defaultCenterLon;
  double _centerLat = _defaultCenterLat;
  double _zoom = _defaultZoom;

  DateTime _lastMoveTime = DateTime.now();
  double _inertiaLonPerSec = 0;
  double _inertiaLatPerSec = 0;
  double _lastInertiaValue = 0;

  int _lastPointerCount = 0;
  double _lastScale = 1.0;

  late final AnimationController _inertiaController;

  @override
  void initState() {
    super.initState();
    _geometry = _GlobeGeometry.load();
    _inertiaController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..addListener(_onInertiaTick);
  }

  @override
  void dispose() {
    _inertiaController.dispose();
    super.dispose();
  }

  void _stopInertia() {
    if (_inertiaController.isAnimating) _inertiaController.stop();
    _lastInertiaValue = 0;
  }

  void _startInertia() {
    final speed = math.sqrt(
      _inertiaLonPerSec * _inertiaLonPerSec + _inertiaLatPerSec * _inertiaLatPerSec,
    );
    if (speed < 12) return;
    // Не даём слишком сильному броску улетать на пол-оборота.
    final maxSpeed = 900.0;
    if (speed > maxSpeed) {
      final k = maxSpeed / speed;
      _inertiaLonPerSec *= k;
      _inertiaLatPerSec *= k;
    }
    _lastInertiaValue = 0;
    _inertiaController.forward(from: 0);
  }

  void _onInertiaTick() {
    final value = _inertiaController.value;
    final delta = value - _lastInertiaValue;
    _lastInertiaValue = value;
    if (delta <= 0) return;
    const seconds = 0.85;
    final decay = math.pow(1.0 - value, 1.6).toDouble();
    final dLon = _inertiaLonPerSec * seconds * delta * decay;
    final dLat = _inertiaLatPerSec * seconds * delta * decay;
    if (dLon.abs() < 0.0001 && dLat.abs() < 0.0001) return;
    setState(() {
      _centerLon = _wrapLon(_centerLon + dLon);
      _centerLat = (_centerLat + dLat).clamp(_minPitch, _maxPitch);
    });
  }

  double _wrapLon(double lon) {
    var value = lon;
    while (value > 180.0) {
      value -= 360.0;
    }
    while (value < -180.0) {
      value += 360.0;
    }
    return value;
  }

  void _onScaleStart(ScaleStartDetails details) {
    _stopInertia();
    _lastMoveTime = DateTime.now();
    _lastPointerCount = details.pointerCount;
    _lastScale = 1.0;
    _inertiaLonPerSec = 0;
    _inertiaLatPerSec = 0;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (details.pointerCount != _lastPointerCount) {
      _lastPointerCount = details.pointerCount;
      _lastScale = details.scale;
    }
    final scaleDelta = details.scale / _lastScale;
    _lastScale = details.scale;
    if (details.pointerCount > 1) {
      setState(() {
        _zoom = (_zoom * scaleDelta).clamp(_minZoom, _maxZoom);
      });
      return;
    }
    final now = DateTime.now();
    final dt = math.max(0.008, now.difference(_lastMoveTime).inMicroseconds / 1000000.0);
    _lastMoveTime = now;
    final dx = details.focalPointDelta.dx;
    final dy = details.focalPointDelta.dy;
    final dLon = -dx * _dragSensitivity / _zoom;
    final dLat = dy * _dragSensitivity / _zoom;
    final vLon = dLon / dt;
    final vLat = dLat / dt;
    _inertiaLonPerSec = _inertiaLonPerSec * 0.7 + vLon * 0.3;
    _inertiaLatPerSec = _inertiaLatPerSec * 0.7 + vLat * 0.3;
    setState(() {
      _centerLon = _wrapLon(_centerLon + dLon);
      _centerLat = (_centerLat + dLat).clamp(_minPitch, _maxPitch);
    });
  }

  void _onScaleEnd(ScaleEndDetails details) {
    _lastPointerCount = 0;
    _startInertia();
  }

  void _resetView() {
    _stopInertia();
    setState(() {
      _centerLon = _defaultCenterLon;
      _centerLat = _defaultCenterLat;
      _zoom = _defaultZoom;
    });
  }

  void _handleCanvasTap(Offset localPosition, _GlobeProjection projection) {
    final hit = projection.unproject(localPosition);
    if (hit == null) return;
    final code = _countryAt(_geometry, hit.lon, hit.lat);
    if (code != null) widget.onCountryTap(code);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight);
        final size = Size.square(math.max(160, side));
        final projection = _GlobeProjection(
          size: size,
          centerLon: _centerLon,
          centerLat: _centerLat,
          zoom: _zoom,
        );
        final geometry = _geometry;
        final pinPositions = _pinPositions(projection);
        return Center(
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: ClipRect(
              child: GestureDetector(
                key: const ValueKey('globe-surface'),
                behavior: HitTestBehavior.opaque,
                onScaleStart: _onScaleStart,
                onScaleUpdate: _onScaleUpdate,
                onScaleEnd: _onScaleEnd,
                onTapUp: (details) => _handleCanvasTap(details.localPosition, projection),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _GlobePainter(
                            geometry: geometry,
                            projection: projection,
                            selectedCountryCode: widget.selectedCountryCode,
                            accent: AppColors.accent,
                            surface: AppColors.surface,
                            surfaceHigh: AppColors.surfaceHigh,
                            border: AppColors.border,
                            isLight: AppColors.isLight,
                          ),
                        ),
                      ),
                    ),
                    for (final country in playableCountries)
                      if (pinPositions[country.code] != null)
                        _buildPin(country, pinPositions[country.code]!),
                    Positioned(
                      right: 2,
                      top: 2,
                      child: Tooltip(
                        message: 'Сбросить ракурс',
                        child: Material(
                          color: AppColors.surface.withValues(alpha: 0.86),
                          shape: const CircleBorder(),
                          child: InkWell(
                            key: const ValueKey('globe-reset'),
                            customBorder: const CircleBorder(),
                            onTap: _resetView,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                Icons.my_location_rounded,
                                size: 16,
                                color: AppColors.accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Map<String, Offset> _pinPositions(_GlobeProjection projection) {
    final result = <String, Offset>{};
    for (final country in playableCountries) {
      final vector = _geoVector(country.lon, country.lat);
      if (projection.depthOfVec(vector) <= 0.06) continue;
      final point = projection.screenOfVec(vector) +
          Offset(country.pinDx * projection.radius, country.pinDy * projection.radius);
      result[country.code] = point;
    }
    final codes = result.keys.toList();
    const minDistance = 32.0;
    final maxRadius = math.max(24.0, projection.radius - 18.0);
    for (var iteration = 0; iteration < 30; iteration++) {
      var moved = false;
      for (var i = 0; i < codes.length; i++) {
        for (var j = i + 1; j < codes.length; j++) {
          final a = result[codes[i]]!;
          final b = result[codes[j]]!;
          final delta = b - a;
          final distance = delta.distance;
          if (distance >= minDistance) continue;
          moved = true;
          final direction = distance < 0.001 ? const Offset(1, 0) : delta / distance;
          final push = (minDistance - distance) / 2;
          result[codes[i]] = a - direction * push;
          result[codes[j]] = b + direction * push;
        }
      }
      for (final code in codes) {
        final point = result[code]!;
        final fromCenter = point - projection.center;
        final distance = fromCenter.distance;
        if (distance > maxRadius) {
          result[code] = projection.center + fromCenter / distance * maxRadius;
        }
      }
      if (!moved) break;
    }
    return result;
  }

  Widget _buildPin(PlayableCountry country, Offset point) {
    final selected = widget.selectedCountryCode == country.code;
    final pinSize = selected ? 36.0 : 30.0;
    return Positioned(
      left: point.dx - pinSize / 2,
      top: point.dy - pinSize / 2,
      width: pinSize,
      height: pinSize,
      child: Tooltip(
        message: country.nameRu,
        child: Semantics(
          button: true,
          label: 'Страна ${country.nameRu}',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: ValueKey('globe-country-${country.code}'),
              customBorder: const CircleBorder(),
              onTap: () => widget.onCountryTap(country.code),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: EdgeInsets.all(selected ? 4 : 3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected
                      ? AppColors.accent.withValues(alpha: 0.24)
                      : AppColors.surface.withValues(alpha: 0.94),
                  border: Border.all(
                    color: selected ? AppColors.accent : AppColors.border,
                    width: selected ? 2.0 : 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: selected ? 0.45 : 0.16),
                      blurRadius: selected ? 12 : 6,
                      spreadRadius: selected ? 1 : 0,
                    ),
                  ],
                ),
                child: Center(
                  child: FlagIcon(
                    iso3: country.flagIso3,
                    size: selected ? 22 : 18,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlobePainter extends CustomPainter {
  _GlobePainter({
    required this.geometry,
    required this.projection,
    required this.selectedCountryCode,
    required this.accent,
    required this.surface,
    required this.surfaceHigh,
    required this.border,
    required this.isLight,
  });

  final _GlobeGeometry geometry;
  final _GlobeProjection projection;
  final String? selectedCountryCode;
  final Color accent;
  final Color surface;
  final Color surfaceHigh;
  final Color border;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final center = projection.center;
    final radius = projection.radius;
    final globeRect = Rect.fromCircle(center: center, radius: radius);

    // Внешнее свечение.
    final glowPaint = Paint()
      ..color = accent.withValues(alpha: isLight ? 0.10 : 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22);
    canvas.drawCircle(center, radius * 1.03, glowPaint);

    // Океан.
    final oceanPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.4),
        radius: 1.15,
        colors: [
          Color.lerp(surfaceHigh, accent, isLight ? 0.14 : 0.16)!,
          Color.lerp(surface, const Color(0xFF000000), isLight ? 0.02 : 0.25)!,
        ],
      ).createShader(globeRect);
    canvas.drawCircle(center, radius, oceanPaint);

    canvas.save();
    canvas.clipPath(Path()..addOval(globeRect));

    // Сетка меридианов и параллелей.
    final gridPaint = Paint()
      ..color = border.withValues(alpha: 0.42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    final gridPath = Path();
    for (final line in geometry.gridLines) {
      _addProjectedPolyline(gridPath, line.points, projection);
    }
    canvas.drawPath(gridPath, gridPaint);

    // Суша.
    final landColor = Color.lerp(surfaceHigh, accent, isLight ? 0.28 : 0.22)!;
    final landPath = Path();
    for (final polygon in geometry.land) {
      _addProjectedRing(landPath, polygon.points, projection);
    }
    canvas.drawPath(landPath, Paint()..color = landColor);
    canvas.drawPath(
      landPath,
      Paint()
        ..color = accent.withValues(alpha: 0.26)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    // Играбельные страны: заливка, границы и подсветка выбранной.
    final playableFill = Color.lerp(landColor, accent, isLight ? 0.36 : 0.32)!;
    for (final entry in geometry.countries.entries) {
      final selected = entry.key == selectedCountryCode;
      final countryPath = Path();
      var added = false;
      for (final polygon in entry.value) {
        if (_addProjectedRing(countryPath, polygon.points, projection)) added = true;
      }
      if (!added) continue;
      canvas.drawPath(
        countryPath,
        Paint()
          ..color = selected
              ? Color.lerp(landColor, accent, isLight ? 0.58 : 0.52)!
              : playableFill,
      );
      if (selected) {
        canvas.drawPath(
          countryPath,
          Paint()
            ..color = accent.withValues(alpha: 0.24)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5.5
            ..strokeJoin = StrokeJoin.round,
        );
        canvas.drawPath(
          countryPath,
          Paint()
            ..color = accent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0
            ..strokeJoin = StrokeJoin.round,
        );
      } else {
        canvas.drawPath(
          countryPath,
          Paint()
            ..color = accent.withValues(alpha: 0.80)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }

    // Блик и затенение сферы для объёма.
    final highlightPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.55, -0.6),
        radius: 0.65,
        colors: [
          Colors.white.withValues(alpha: isLight ? 0.22 : 0.10),
          Colors.transparent,
        ],
      ).createShader(globeRect);
    canvas.drawCircle(center, radius, highlightPaint);
    final shadePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.45, 0.55),
        radius: 0.95,
        colors: [
          Colors.transparent,
          const Color(0xFF000000).withValues(alpha: isLight ? 0.10 : 0.26),
        ],
        stops: const [0.55, 1.0],
      ).createShader(globeRect);
    canvas.drawCircle(center, radius, shadePaint);
    canvas.restore();

    // Контур глобуса.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    canvas.drawCircle(
      center,
      radius - 3.5,
      Paint()
        ..color = accent.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _GlobePainter oldDelegate) {
    return oldDelegate.geometry != geometry ||
        oldDelegate.projection.center != projection.center ||
        oldDelegate.projection.radius != projection.radius ||
        oldDelegate.projection.right.x != projection.right.x ||
        oldDelegate.projection.right.z != projection.right.z ||
        oldDelegate.projection.up.x != projection.up.x ||
        oldDelegate.projection.up.y != projection.up.y ||
        oldDelegate.projection.up.z != projection.up.z ||
        oldDelegate.projection.front.x != projection.front.x ||
        oldDelegate.projection.front.y != projection.front.y ||
        oldDelegate.projection.front.z != projection.front.z ||
        oldDelegate.selectedCountryCode != selectedCountryCode ||
        oldDelegate.accent != accent ||
        oldDelegate.surface != surface ||
        oldDelegate.surfaceHigh != surfaceHigh ||
        oldDelegate.border != border ||
        oldDelegate.isLight != isLight;
  }
}
