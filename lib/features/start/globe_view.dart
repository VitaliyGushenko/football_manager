import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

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

/// Интерактивный стилизованный глобус Европы с подсветкой играбельных стран.
class GlobeView extends StatelessWidget {
  const GlobeView({
    super.key,
    required this.selectedCountryCode,
    required this.onCountryTap,
  });

  final String? selectedCountryCode;
  final ValueChanged<String> onCountryTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight);
        final size = Size.square(math.max(160, side));
        final pinPositions = _pinPositions(size);
        return Center(
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _GlobePainter(
                      accent: AppColors.accent,
                      surface: AppColors.surface,
                      surfaceHigh: AppColors.surfaceHigh,
                      border: AppColors.border,
                      textDim: AppColors.textDim,
                      isLight: AppColors.isLight,
                    ),
                  ),
                ),
                for (final country in playableCountries)
                  _buildPin(country, pinPositions[country.code]!),
              ],
            ),
          ),
        );
      },
    );
  }

  Map<String, Offset> _pinPositions(Size size) {
    final radius = _globeRadius(size);
    final center = Offset(size.width / 2, size.height / 2);
    final result = <String, Offset>{
      for (final country in playableCountries)
        country.code: projectGeo(country.lon, country.lat, size) +
            Offset(country.pinDx * radius, country.pinDy * radius),
    };
    final codes = [for (final country in playableCountries) country.code];
    const minDistance = 32.0;
    final maxRadius = math.max(24.0, radius - 18.0);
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
          final direction =
              distance < 0.001 ? const Offset(1, 0) : delta / distance;
          final push = (minDistance - distance) / 2;
          result[codes[i]] = a - direction * push;
          result[codes[j]] = b + direction * push;
        }
      }
      for (final code in codes) {
        final point = result[code]!;
        final fromCenter = point - center;
        final distance = fromCenter.distance;
        if (distance > maxRadius) {
          result[code] = center + fromCenter / distance * maxRadius;
        }
      }
      if (!moved) break;
    }
    return result;
  }

  Widget _buildPin(PlayableCountry country, Offset point) {
    final selected = selectedCountryCode == country.code;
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
              onTap: () => onCountryTap(country.code),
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

const double _centerLon = 15.0;
const double _centerLat = 51.0;

double _globeRadius(Size size) => size.shortestSide / 2 - size.shortestSide * 0.07;

Offset projectGeo(double lon, double lat, Size size) {
  final radius = _globeRadius(size);
  final center = Offset(size.width / 2, size.height / 2);
  const lat0 = _centerLat * math.pi / 180.0;
  final phi = lat * math.pi / 180.0;
  final lambda = (lon - _centerLon) * math.pi / 180.0;
  final x = math.cos(phi) * math.sin(lambda);
  final y = math.cos(lat0) * math.sin(phi) -
      math.sin(lat0) * math.cos(phi) * math.cos(lambda);
  final visibility =
      math.sin(lat0) * math.sin(phi) + math.cos(lat0) * math.cos(phi) * math.cos(lambda);
  final scale = visibility < 0 ? 1.0 : 1.0;
  return Offset(
    center.dx + x * radius * scale,
    center.dy - y * radius * scale,
  );
}

class _GlobePainter extends CustomPainter {
  _GlobePainter({
    required this.accent,
    required this.surface,
    required this.surfaceHigh,
    required this.border,
    required this.textDim,
    required this.isLight,
  });

  final Color accent;
  final Color surface;
  final Color surfaceHigh;
  final Color border;
  final Color textDim;
  final bool isLight;

  // Упрощённые контуры суши в координатах (долгота, широта), чтобы глобус
  // читался как карта Европы без внешних гео-ассетов.
  static const List<List<Offset>> _land = [
    // Основная Европа
    [
      Offset(-9, 36), Offset(-9, 43), Offset(-1, 44), Offset(3, 43),
      Offset(8, 44), Offset(12, 46), Offset(14, 41), Offset(18, 40),
      Offset(24, 40), Offset(28, 41), Offset(29, 46), Offset(38, 47),
      Offset(40, 55), Offset(32, 60), Offset(30, 66), Offset(28, 70),
      Offset(12, 70), Offset(8, 62), Offset(10, 57), Offset(8, 54),
      Offset(4, 52), Offset(0, 51), Offset(-5, 48),
    ],
    // Британские острова
    [
      Offset(-6, 50), Offset(-2, 50), Offset(1, 51), Offset(0, 55),
      Offset(-2, 58), Offset(-5, 57), Offset(-6, 54),
    ],
    // Ирландия
    [
      Offset(-10, 51.5), Offset(-6, 51.5), Offset(-6, 55), Offset(-9, 55),
    ],
    // Скандинавия
    [
      Offset(5, 60), Offset(10, 58), Offset(18, 59), Offset(25, 65),
      Offset(31, 70), Offset(22, 71), Offset(12, 66), Offset(6, 62),
    ],
    // Италия
    [
      Offset(10, 44), Offset(14, 45), Offset(18, 40), Offset(16, 38),
      Offset(12, 42),
    ],
    // Балканы и Греция
    [
      Offset(18, 45), Offset(28, 45), Offset(27, 40), Offset(23, 37),
      Offset(20, 40),
    ],
    // Малая Азия
    [
      Offset(27, 38), Offset(42, 38), Offset(45, 42), Offset(38, 44),
      Offset(30, 43),
    ],
    // Северная Африка
    [
      Offset(-10, 31), Offset(10, 32), Offset(25, 32), Offset(32, 31),
      Offset(32, 35), Offset(10, 36), Offset(-8, 35),
    ],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = _globeRadius(size);
    final globeRect = Rect.fromCircle(center: center, radius: radius);

    // Внешнее свечение.
    final glowPaint = Paint()
      ..color = accent.withValues(alpha: isLight ? 0.12 : 0.18)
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

    final clip = Path()..addOval(globeRect);
    canvas.save();
    canvas.clipPath(clip);

    // Сетка меридианов и параллелей.
    final gridPaint = Paint()
      ..color = border.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (var lat = -40.0; lat <= 80.0; lat += 20.0) {
      final path = Path();
      var started = false;
      for (var lon = -60.0; lon <= 90.0; lon += 5.0) {
        if (!_isVisible(lon, lat)) {
          started = false;
          continue;
        }
        final p = projectGeo(lon, lat, size);
        if (!started) {
          path.moveTo(p.dx, p.dy);
          started = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      canvas.drawPath(path, gridPaint);
    }
    for (var lon = -60.0; lon <= 90.0; lon += 15.0) {
      final path = Path();
      var started = false;
      for (var lat = -40.0; lat <= 80.0; lat += 5.0) {
        if (!_isVisible(lon, lat)) {
          started = false;
          continue;
        }
        final p = projectGeo(lon, lat, size);
        if (!started) {
          path.moveTo(p.dx, p.dy);
          started = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      canvas.drawPath(path, gridPaint);
    }

    // Суша.
    final landPaint = Paint()
      ..color = Color.lerp(surfaceHigh, accent, isLight ? 0.32 : 0.26)!;
    final coastPaint = Paint()
      ..color = accent.withValues(alpha: 0.38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    for (final polygon in _land) {
      final path = Path();
      var started = false;
      for (final point in polygon) {
        if (!_isVisible(point.dx, point.dy)) continue;
        final p = projectGeo(point.dx, point.dy, size);
        if (!started) {
          path.moveTo(p.dx, p.dy);
          started = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      if (started) {
        path.close();
        canvas.drawPath(path, landPaint);
        canvas.drawPath(path, coastPaint);
      }
    }

    // Блик на сфере.
    final highlightPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.55, -0.6),
        radius: 0.6,
        colors: [
          Colors.white.withValues(alpha: isLight ? 0.22 : 0.10),
          Colors.transparent,
        ],
      ).createShader(globeRect);
    canvas.drawCircle(center, radius, highlightPaint);
    canvas.restore();

    // Контур глобуса.
    final rimPaint = Paint()
      ..color = border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, radius, rimPaint);
    final innerRimPaint = Paint()
      ..color = accent.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, radius - 3.5, innerRimPaint);
  }

  bool _isVisible(double lon, double lat) {
    const lat0 = _centerLat * math.pi / 180.0;
    final phi = lat * math.pi / 180.0;
    final lambda = (lon - _centerLon) * math.pi / 180.0;
    final z = math.sin(lat0) * math.sin(phi) +
        math.cos(lat0) * math.cos(phi) * math.cos(lambda);
    return z > -0.05;
  }

  @override
  bool shouldRepaint(covariant _GlobePainter oldDelegate) {
    return oldDelegate.accent != accent ||
        oldDelegate.surface != surface ||
        oldDelegate.surfaceHigh != surfaceHigh ||
        oldDelegate.border != border ||
        oldDelegate.textDim != textDim ||
        oldDelegate.isLight != isLight;
  }
}
