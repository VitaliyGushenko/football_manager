import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';
import 'globe_geometry_data.dart';

import '../../l10n/arb_consts.dart';
part 'globe_core.dart';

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
  PlayableCountry(code: 'ENG', nameRu: ArbStrings.ui_102, flagIso3: 'GBR', lat: 52.5, lon: -1.5, pinDx: -0.06, pinDy: 0.02),
  PlayableCountry(code: 'SCO', nameRu: ArbStrings.ui_112, flagIso3: 'GBR', lat: 56.8, lon: -4.0, pinDx: -0.06, pinDy: -0.04),
  PlayableCountry(code: 'ESP', nameRu: ArbStrings.ui_103, flagIso3: 'ESP', lat: 40.2, lon: -3.7, pinDx: -0.02, pinDy: 0.01),
  PlayableCountry(code: 'POR', nameRu: ArbStrings.ui_107, flagIso3: 'PRT', lat: 39.5, lon: -8.0, pinDx: -0.06, pinDy: 0.03),
  PlayableCountry(code: 'FRA', nameRu: ArbStrings.ui_105, flagIso3: 'FRA', lat: 46.6, lon: 2.2, pinDx: -0.01, pinDy: -0.01),
  PlayableCountry(code: 'GER', nameRu: ArbStrings.ui_104, flagIso3: 'DEU', lat: 51.2, lon: 10.4, pinDx: 0.01, pinDy: -0.02),
  PlayableCountry(code: 'NED', nameRu: ArbStrings.ui_108, flagIso3: 'NLD', lat: 52.3, lon: 5.3, pinDx: 0.05, pinDy: -0.05),
  PlayableCountry(code: 'BEL', nameRu: ArbStrings.ui_109, flagIso3: 'BEL', lat: 50.8, lon: 4.5, pinDx: -0.06, pinDy: 0.04),
  PlayableCountry(code: 'ITA', nameRu: ArbStrings.ui_106, flagIso3: 'ITA', lat: 42.8, lon: 12.6, pinDx: 0.02, pinDy: 0.05),
  PlayableCountry(code: 'AUT', nameRu: ArbStrings.ui_111, flagIso3: 'AUT', lat: 47.6, lon: 14.1, pinDx: 0.04, pinDy: 0.0),
  PlayableCountry(code: 'TUR', nameRu: ArbStrings.ui_110, flagIso3: 'TUR', lat: 39.0, lon: 35.2, pinDx: 0.02, pinDy: 0.02),
];

const double _defaultCenterLon = 15.0;
const double _defaultCenterLat = 51.0;
const double _defaultZoom = 1.0;
const double _minZoom = 0.78;
const double _maxZoom = 1.55;
const double _minPitch = -80.0;
const double _maxPitch = 80.0;
const double _dragSensitivity = 0.42;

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
                        message: ArbStrings.ui_571,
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
          label: ArbStrings.ui_1057((country.nameRu)),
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
