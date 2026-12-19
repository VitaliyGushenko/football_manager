part of 'globe_view.dart';

Map<String, dynamic>? _decodedGeometryCache;

/// Разбор JSON геометрии глобуса (выполняется в фоновом isolate через [compute]).
Map<String, dynamic> decodeGlobeGeometryJson(String source) =>
    (jsonDecode(source) as Map).cast<String, dynamic>();

/// Заранее подготовить геометрию глобуса в отдельном isolate, чтобы не
/// блокировать первый кадр приложения тяжёлым JSON-разбором.
Future<void> warmUpGlobeGeometryInIsolate() async {
  if (_decodedGeometryCache != null) return;
  _decodedGeometryCache = await compute(decodeGlobeGeometryJson, globeGeometryJson);
}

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
    final decoded = _decodedGeometryCache ??= decodeGlobeGeometryJson(globeGeometryJson);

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
