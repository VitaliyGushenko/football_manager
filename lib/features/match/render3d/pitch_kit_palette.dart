part of 'pitch3d_view.dart';

class _KitPalette {
  const _KitPalette({
    required this.homePrimary,
    required this.awayPrimary,
    required this.homeSecondaryRaw,
    required this.awaySecondaryRaw,
    required this.homeTrim,
    required this.awayTrim,
    required this.homeShorts,
    required this.awayShorts,
    required this.gkHome,
    required this.gkAway,
  });

  final Color homePrimary;
  final Color awayPrimary;
  final Color homeSecondaryRaw;
  final Color awaySecondaryRaw;
  final Color homeTrim;
  final Color awayTrim;
  final Color homeShorts;
  final Color awayShorts;
  final Color gkHome;
  final Color gkAway;
}

double _angleDelta(double from, double to) {
  var delta = (to - from) % (math.pi * 2);
  if (delta > math.pi) delta -= math.pi * 2;
  if (delta < -math.pi) delta += math.pi * 2;
  return delta;
}

Color _goalkeeperColor(List<Color> candidates, List<Color> avoid) {
  for (final candidate in candidates) {
    var distinct = true;
    for (final other in avoid) {
      if (_colorDistance(candidate, other) < 0.32) {
        distinct = false;
        break;
      }
    }
    if (distinct) return candidate;
  }
  return candidates.first;
}

// -----------------------------------------------------------------------------
// Kit colour helpers
// -----------------------------------------------------------------------------

double _distanceToSegment(
  double px,
  double py,
  double ax,
  double ay,
  double bx,
  double by,
) {
  final dx = bx - ax;
  final dy = by - ay;
  final lenSq = dx * dx + dy * dy;
  if (lenSq <= 1e-9) {
    return math.sqrt((px - ax) * (px - ax) + (py - ay) * (py - ay));
  }
  final t = (((px - ax) * dx + (py - ay) * dy) / lenSq).clamp(0.0, 1.0);
  final cx = ax + dx * t;
  final cy = ay + dy * t;
  return math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy));
}

double _colorDistance(Color a, Color b) {
  final dr = a.r - b.r;
  final dg = a.g - b.g;
  final db = a.b - b.b;
  return math.sqrt(dr * dr + dg * dg + db * db);
}

Color _distinctColor(Color home, Color away, Color awaySecondary) {
  if (_colorDistance(home, away) > 0.28) return away;
  if (_colorDistance(home, awaySecondary) > 0.28) return awaySecondary;
  return Colors.white;
}

Color _readableTrim(Color shirt, Color secondary) {
  final lum = shirt.computeLuminance();
  final edge = secondary.computeLuminance();
  if ((lum - edge).abs() < 0.18) return lum > 0.5 ? Colors.black : Colors.white;
  return secondary;
}

Color _shortsColor(Color homeShirt, Color shirt, Color secondary) {
  // Keep the away shorts distinct from the home shirt as well.
  if (_colorDistance(shirt, secondary) > 0.25 &&
      _colorDistance(homeShirt, secondary) > 0.2) {
    return secondary;
  }
  return shirt.computeLuminance() > 0.55
      ? const Color(0xFF14231B)
      : Colors.white;
}
