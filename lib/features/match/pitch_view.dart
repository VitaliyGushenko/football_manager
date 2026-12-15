import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'match_flow_controller.dart';

/// 2D-поле сверху: 22 маркера, мяч, траектория, зоны. Слушает [MatchFlowController]
/// и перерисовывается на каждом кадре проигрывания такта.
class LivePitchView extends StatefulWidget {
  const LivePitchView({
    super.key,
    required this.controller,
    required this.homeClub,
    required this.awayClub,
    this.showZones = false,
  });

  final MatchFlowController controller;
  final Club homeClub;
  final Club awayClub;
  final bool showZones;

  @override
  State<LivePitchView> createState() => _LivePitchViewState();
}

class _LivePitchViewState extends State<LivePitchView> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final beat = controller.currentBeat;
        final snapshot = controller.snapshot;
        final activeIds = <String>{
          ...snapshot.homePlayers.map((p) => p.playerId),
          ...snapshot.awayPlayers.map((p) => p.playerId),
        };
        if (_selectedId != null && !activeIds.contains(_selectedId)) {
          _selectedId = null;
        }
        final selected = _selectedId == null ? null : _findPlayer(snapshot, _selectedId!);
        return LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) {
                final field = LivePitchPainter.fitRect(size);
                final anchors = beat == null
                    ? const <String, Offset>{}
                    : LivePitchPainter.anchorsAt(beat, controller.progress);
                String? nearest;
                var bestDistance = double.infinity;
                for (final entry in anchors.entries) {
                  if (!activeIds.contains(entry.key)) continue;
                  final pos = Offset(field.left + entry.value.dx * field.width, field.top + entry.value.dy * field.height);
                  final distance = (pos - details.localPosition).distance;
                  if (distance < bestDistance) {
                    bestDistance = distance;
                    nearest = entry.key;
                  }
                }
                if (nearest != null && bestDistance <= 26) {
                  setState(() => _selectedId = _selectedId == nearest ? null : nearest);
                } else {
                  setState(() => _selectedId = null);
                }
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: LivePitchPainter(
                      controller: controller,
                      homeClub: widget.homeClub,
                      awayClub: widget.awayClub,
                      snapshot: snapshot,
                      beat: beat,
                      showZones: widget.showZones,
                      selectedId: _selectedId,
                    ),
                  ),
                  Positioned(
                    left: 10,
                    top: 8,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.34),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Text(
                          'ВЫ АТАКУЕТЕ →',
                          style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: Colors.white70),
                        ),
                      ),
                    ),
                  ),
                  if (selected != null)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: _PlayerChip(info: selected, onClose: () => setState(() => _selectedId = null)),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  MatchPlayerInfo? _findPlayer(MatchSnapshot snapshot, String id) {
    for (final p in [...snapshot.homePlayers, ...snapshot.awayPlayers]) {
      if (p.playerId == id) return p;
    }
    return null;
  }
}

class _PlayerChip extends StatelessWidget {
  const _PlayerChip({required this.info, required this.onClose});

  final MatchPlayerInfo info;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 230),
      padding: const EdgeInsets.fromLTRB(9, 6, 4, 6),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${info.shortName} · ${positionLabel(info.slot)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 1),
                Text(
                  'Силы ${info.energy.round()}% · роль: ${info.duty.label.toLowerCase()}'
                  '${info.yellowCards > 0 ? ' · ЖК ${info.yellowCards}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: onClose,
            borderRadius: BorderRadius.circular(8),
            child: const Padding(
              padding: EdgeInsets.all(3),
              child: Icon(Icons.close_rounded, size: 14, color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class LivePitchPainter extends CustomPainter {
  LivePitchPainter({
    required this.controller,
    required this.homeClub,
    required this.awayClub,
    required this.snapshot,
    required this.beat,
    required this.showZones,
    required this.selectedId,
  });

  final MatchFlowController controller;
  final Club homeClub;
  final Club awayClub;
  final MatchSnapshot snapshot;
  final MatchBeat? beat;
  final bool showZones;
  final String? selectedId;

  static Rect fitRect(Size size) {
    const aspect = 105 / 68;
    const margin = 8.0;
    final availableW = math.max(1.0, size.width - margin * 2);
    final availableH = math.max(1.0, size.height - margin * 2);
    double w;
    double h;
    if (availableW / availableH > aspect) {
      h = availableH;
      w = h * aspect;
    } else {
      w = availableW;
      h = w / aspect;
    }
    return Rect.fromLTWH((size.width - w) / 2, (size.height - h) / 2, w, h);
  }

  static Map<String, Offset> anchorsAt(MatchBeat beat, double progress) {
    final t = progress.clamp(0.0, 1.0);
    final result = <String, Offset>{};
    final bulge = math.sin(math.pi * t);
    for (final entry in beat.endAnchors.entries) {
      final track = beat.playerTracks[entry.key];
      if (track != null && track.length >= 2) {
        // Индивидуальная траектория ключевого игрока: прибежал к мячу раньше
        // и остаётся в точке удара/приёма, пока мяч летит дальше.
        if (t <= track.first.offset) {
          result[entry.key] = Offset(track.first.x, track.first.y);
          continue;
        }
        var placed = false;
        for (var i = 1; i < track.length; i++) {
          final previous = track[i - 1];
          final next = track[i];
          if (t <= next.offset) {
            final span = next.offset - previous.offset;
            final local = span <= 1e-9 ? 1.0 : ((t - previous.offset) / span).clamp(0.0, 1.0);
            result[entry.key] = Offset(
              previous.x + (next.x - previous.x) * local,
              previous.y + (next.y - previous.y) * local,
            );
            placed = true;
            break;
          }
        }
        if (!placed) {
          result[entry.key] = Offset(track.last.x, track.last.y);
        }
        continue;
      }
      final start = beat.startAnchors[entry.key] ?? entry.value;
      final end = entry.value;
      final dx = end.x - start.x;
      final dy = end.y - start.y;
      final length = math.sqrt(dx * dx + dy * dy);
      if (length < 0.004) {
        result[entry.key] = Offset(
          start.x + dx * t,
          start.y + dy * t,
        );
        continue;
      }
      // Лёгкая дуга поперёк направления бега: игроки не скользят по идеально
      // прямым и не движутся одним блоком. В начале и конце дуги совпадают
      // со стартом и финишем, поэтому стык тактов остаётся непрерывным.
      final side = _runBend(entry.key, beat.index);
      final arc = math.min(0.032, length * 0.20) * side;
      final ox = -dy / length * arc;
      final oy = dx / length * arc;
      result[entry.key] = Offset(
        start.x + dx * t + ox * bulge,
        start.y + dy * t + oy * bulge,
      );
    }
    return result;
  }

  static double _runBend(String playerId, int beatIndex) {
    var hash = (beatIndex * 131 + playerId.length * 17) & 0x7fffffff;
    for (final unit in playerId.codeUnits) {
      hash = (hash * 33 + unit) & 0x7fffffff;
    }
    return hash.isEven ? 1.0 : -1.0;
  }

  static Offset? ballAt(MatchBeat beat, double progress) {
    final path = beat.ballPath;
    if (path.isEmpty) return null;
    final t = progress.clamp(0.0, 1.0);
    if (t <= path.first.offset) return Offset(path.first.x, path.first.y);
    for (var i = 1; i < path.length; i++) {
      final prev = path[i - 1];
      final next = path[i];
      if (t <= next.offset) {
        final span = next.offset - prev.offset;
        final local = span <= 1e-9 ? 1.0 : ((t - prev.offset) / span).clamp(0.0, 1.0);
        return Offset(prev.x + (next.x - prev.x) * local, prev.y + (next.y - prev.y) * local);
      }
    }
    return Offset(path.last.x, path.last.y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final field = fitRect(size);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(field, const Radius.circular(8)));

    // Газон и полосы.
    canvas.drawRect(field, Paint()..color = const Color(0xFF173E2A));
    final stripePaint = Paint()..color = const Color(0xFF1D4A32);
    const stripes = 10;
    for (var i = 0; i < stripes; i += 2) {
      canvas.drawRect(
        Rect.fromLTWH(field.left + field.width * i / stripes, field.top, field.width / stripes, field.height),
        stripePaint,
      );
    }
    final vignette = Paint()
      ..shader = RadialGradient(colors: [Colors.transparent, Colors.black.withValues(alpha: 0.24)]).createShader(field);
    canvas.drawRect(field, vignette);

    // Разметка.
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.52)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    Offset p(double x, double y) => Offset(field.left + x * field.width, field.top + y * field.height);
    void line(Offset a, Offset b) => canvas.drawLine(a, b, linePaint);
    void rect(double x1, double y1, double x2, double y2, [Paint? paint]) {
      canvas.drawRect(Rect.fromPoints(p(x1, y1), p(x2, y2)), paint ?? linePaint);
    }

    rect(0, 0, 1, 1);
    line(p(0.5, 0), p(0.5, 1));
    canvas.drawCircle(p(0.5, 0.5), field.height * 0.13, linePaint);
    canvas.drawCircle(p(0.5, 0.5), 1.4, Paint()..color = Colors.white.withValues(alpha: 0.6));

    // Штрафные и вратарские.
    rect(0, 0.21, 0.157, 0.79);
    rect(0, 0.36, 0.052, 0.64);
    rect(1 - 0.157, 0.21, 1, 0.79);
    rect(1 - 0.052, 0.36, 1, 0.64);
    canvas.drawCircle(p(0.105, 0.5), 1.3, Paint()..color = Colors.white.withValues(alpha: 0.55));
    canvas.drawCircle(p(0.895, 0.5), 1.3, Paint()..color = Colors.white.withValues(alpha: 0.55));
    // Ворота.
    line(p(0, 0.445), p(-0.005, 0.555));
    line(p(1, 0.445), p(1.005, 0.555));

    // Сетка зон.
    if (showZones) {
      final zonePaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8;
      for (var i = 1; i < 5; i++) {
        canvas.drawLine(p(i / 5, 0), p(i / 5, 1), zonePaint);
      }
      canvas.drawLine(p(0, 0.34), p(1, 0.34), zonePaint);
      canvas.drawLine(p(0, 0.67), p(1, 0.67), zonePaint);
    }

    final currentBeat = beat;
    if (currentBeat != null) {
      final progress = controller.progress;
      // След мяча.
      final path = currentBeat.ballPath;
      if (path.length >= 2) {
        final trail = Path();
        var started = false;
        for (final k in path) {
          if (k.offset > progress + 1e-6) break;
          final pos = p(k.x, k.y);
          if (!started) {
            trail.moveTo(pos.dx, pos.dy);
            started = true;
          } else {
            trail.lineTo(pos.dx, pos.dy);
          }
        }
        final ball = ballAt(currentBeat, progress);
        if (started && ball != null) trail.lineTo(p(ball.dx, ball.dy).dx, p(ball.dx, ball.dy).dy);
        if (started) {
          canvas.drawPath(
            trail,
            Paint()
              ..color = Colors.white.withValues(alpha: 0.28)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..strokeCap = StrokeCap.round,
          );
        }
      }

      // Маркеры игроков.
      final anchors = anchorsAt(currentBeat, progress);
      final homeColor = colorFromHex(homeClub.colors.primary);
      final awayColor = _distinctAwayColor(
        homeColor,
        colorFromHex(awayClub.colors.primary),
        colorFromHex(awayClub.colors.secondary),
      );
      final homeSecondary = _readableSecondary(homeColor, colorFromHex(homeClub.colors.secondary));
      final awaySecondary = _readableSecondary(awayColor, colorFromHex(awayClub.colors.secondary));
      final homeInfo = {for (final info in snapshot.homePlayers) info.playerId: info};
      final awayInfo = {for (final info in snapshot.awayPlayers) info.playerId: info};
      final radius = (field.shortestSide * 0.036).clamp(8.0, 12.0).toDouble();

      // Сортируем по глубине (y), чтобы нижние маркеры перекрывали верхние.
      final players = <_Marker>[];
      for (final entry in anchors.entries) {
        final info = homeInfo[entry.key] ?? awayInfo[entry.key];
        if (info == null) continue;
        final isHome = homeInfo.containsKey(entry.key);
        players.add(_Marker(
          id: entry.key,
          info: info,
          pos: p(entry.value.dx, entry.value.dy),
          fill: isHome ? homeColor : awayColor,
          ring: isHome ? homeSecondary : awaySecondary,
        ));
      }
      players.sort((a, b) => a.pos.dy.compareTo(b.pos.dy));
      for (final marker in players) {
        final info = marker.info;
        final isSelected = selectedId == marker.id;
        // Кольцо запаса сил.
        if (info.energy < 60) {
          final energyColor = info.energy < 35 ? AppColors.danger : AppColors.warning;
          canvas.drawArc(
            Rect.fromCircle(center: marker.pos, radius: radius + 3.2),
            -math.pi / 2,
            2 * math.pi * (info.energy / 100.0).clamp(0.0, 1.0),
            false,
            Paint()
              ..color = energyColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.2
              ..strokeCap = StrokeCap.round,
          );
        }
        if (isSelected) {
          canvas.drawCircle(
            marker.pos,
            radius + 4.2,
            Paint()
              ..color = AppColors.accent
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0,
          );
        }
        canvas.drawCircle(
          marker.pos + const Offset(0, 1.2),
          radius,
          Paint()..color = Colors.black.withValues(alpha: 0.30),
        );
        canvas.drawCircle(marker.pos, radius, Paint()..color = marker.fill);
        canvas.drawCircle(
          marker.pos,
          radius,
          Paint()
            ..color = info.slot == 'GK' ? AppColors.gold : marker.ring
            ..style = PaintingStyle.stroke
            ..strokeWidth = info.slot == 'GK' ? 2.4 : 1.7,
        );
        final label = info.squadNumber?.toString() ??
            (info.shortName.isEmpty ? '?' : info.shortName.substring(0, 1).toUpperCase());
        final textPainter = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              fontSize: radius * 0.95,
              fontWeight: FontWeight.w900,
              height: 1.0,
              color: _onColor(marker.fill),
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        textPainter.paint(canvas, marker.pos - Offset(textPainter.width / 2, textPainter.height / 2));
        if (info.yellowCards > 0) {
          final dot = marker.pos + Offset(radius * 0.78, -radius * 0.78);
          canvas.drawCircle(dot, 3.2, Paint()..color = AppColors.gold);
          canvas.drawCircle(
            dot,
            3.2,
            Paint()
              ..color = Colors.black54
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.8,
          );
        }
      }

      // Мяч.
      final ball = ballAt(currentBeat, progress);
      if (ball != null) {
        final ballPos = p(ball.dx, ball.dy);
        canvas.drawCircle(ballPos + const Offset(0, 1), 4.4, Paint()..color = Colors.black.withValues(alpha: 0.35));
        canvas.drawCircle(ballPos, 4.0, Paint()..color = Colors.white);
        canvas.drawCircle(ballPos, 1.3, Paint()..color = const Color(0xFF2B2B2B));
      }
    }

    canvas.restore();
    // Внешняя рамка.
    canvas.drawRRect(
      RRect.fromRectAndRadius(field, const Radius.circular(8)),
      Paint()
        ..color = AppColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant LivePitchPainter oldDelegate) => true;
}

class _Marker {
  _Marker({required this.id, required this.info, required this.pos, required this.fill, required this.ring});

  final String id;
  final MatchPlayerInfo info;
  final Offset pos;
  final Color fill;
  final Color ring;
}

Color _distinctAwayColor(Color home, Color away, Color awaySecondary) {
  double distance(Color a, Color b) {
    final dr = a.r - b.r;
    final dg = a.g - b.g;
    final db = a.b - b.b;
    return math.sqrt(dr * dr + dg * dg + db * db);
  }

  if (distance(home, away) > 0.28) return away;
  if (distance(home, awaySecondary) > 0.28) return awaySecondary;
  return Colors.white;
}

Color _readableSecondary(Color fill, Color secondary) {
  final lum = fill.computeLuminance();
  final edge = secondary.computeLuminance();
  if ((lum - edge).abs() < 0.18) return lum > 0.5 ? Colors.black : Colors.white;
  return secondary;
}

Color _onColor(Color fill) => fill.computeLuminance() > 0.52 ? const Color(0xFF0A100D) : Colors.white;
