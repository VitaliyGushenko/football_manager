import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'match_replay.dart';

import '../../l10n/arb_consts.dart';
/// Стиль следа мяча в такте.
enum BallTrailStyle { none, shortPass, longPass, shot }

/// Детерминированные визуальные правила 2D-поля. Никакого RNG: всё
/// вычисляется из [MatchBeat], поэтому визуал не влияет на исходы матча.
class LivePitchVisuals {
  const LivePitchVisuals._();

  static String possessionLabel({
    required MatchBeat? beat,
    required String userClubId,
    required MatchPhase phase,
  }) {
    if (beat == null) return ArbStrings.ui_393;
    if (phase == MatchPhase.halfTime || phase == MatchPhase.finished) return ArbStrings.ui_393;
    final hasOnlySetPiece = beat.events.any((e) =>
        (e.type == BeatEventType.kickoff || e.type == BeatEventType.halftime || e.type == BeatEventType.fulltime) &&
        beat.ballPath.length <= 2);
    if (beat.kind == BeatKind.kickoff || hasOnlySetPiece) return ArbStrings.ui_393;
    if (beat.possessionClubId == userClubId) return ArbStrings.ui_394;
    return ArbStrings.ui_395;
  }

  static BallTrailStyle trailStyle(MatchBeat? beat) {
    if (beat == null || beat.ballPath.length < 2) return BallTrailStyle.none;
    final shot = beat.kind == BeatKind.shot ||
        beat.kind == BeatKind.goal ||
        beat.events.any((e) =>
            e.type == BeatEventType.shot ||
            e.type == BeatEventType.goal ||
            e.type == BeatEventType.save ||
            e.type == BeatEventType.miss ||
            e.type == BeatEventType.block);
    if (shot) return BallTrailStyle.shot;
    var distance = 0.0;
    for (var i = 1; i < beat.ballPath.length; i++) {
      final a = beat.ballPath[i - 1];
      final b = beat.ballPath[i];
      distance += math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
    }
    if (distance >= 0.32) return BallTrailStyle.longPass;
    if (distance >= 0.015) return BallTrailStyle.shortPass;
    return BallTrailStyle.none;
  }

  /// Владелец мяча в начале такта (ближайший игрок к первой точке мяча).
  static String? ownerId(MatchBeat? beat) {
    if (beat == null || beat.ballPath.isEmpty) return null;
    final start = beat.ballPath.first;
    String? best;
    var bestDistance = double.infinity;
    for (final entry in beat.startAnchors.entries) {
      final dx = entry.value.x - start.x;
      final dy = entry.value.y - start.y;
      final d = dx * dx + dy * dy;
      if (d < bestDistance) {
        bestDistance = d;
        best = entry.key;
      }
    }
    return bestDistance <= 0.09 ? best : null;
  }

  /// Адресат передачи или бьющий (ближайший к последней точке мяча / автор удара).
  static String? targetId(MatchBeat? beat) {
    if (beat == null) return null;
    for (final e in beat.events.reversed) {
      if (e.type == BeatEventType.goal ||
          e.type == BeatEventType.shot ||
          e.type == BeatEventType.save ||
          e.type == BeatEventType.miss ||
          e.type == BeatEventType.block) {
        if (e.playerId != null) return e.playerId;
      }
    }
    if (beat.ballPath.isEmpty) return null;
    final owner = ownerId(beat);
    final end = beat.ballPath.last;
    String? best;
    var bestDistance = double.infinity;
    for (final entry in beat.endAnchors.entries) {
      if (entry.key == owner) continue;
      final dx = entry.value.x - end.x;
      final dy = entry.value.y - end.y;
      final d = dx * dx + dy * dy;
      if (d < bestDistance) {
        bestDistance = d;
        best = entry.key;
      }
    }
    return bestDistance <= 0.04 ? best : null;
  }

  /// Событие для вспышки у мяча (гол, сейв, блок, фол, карточка).
  static BeatEvent? flashEvent(MatchBeat? beat, double progress) {
    if (beat == null) return null;
    BeatEvent? best;
    var bestDelta = double.infinity;
    for (final e in beat.events) {
      final isFlash = e.type == BeatEventType.goal ||
          e.type == BeatEventType.save ||
          e.type == BeatEventType.block ||
          e.type == BeatEventType.foul ||
          e.type == BeatEventType.yellowCard ||
          e.type == BeatEventType.redCard;
      if (!isFlash) continue;
      final delta = progress - e.offset;
      if (delta < 0 || delta > 0.16) continue;
      if (delta < bestDelta) {
        bestDelta = delta;
        best = e;
      }
    }
    return best;
  }

  static double flashIntensity(MatchBeat? beat, double progress) {
    final event = flashEvent(beat, progress);
    if (event == null) return 0;
    final delta = (progress - event.offset).clamp(0.0, 1.0);
    return (1.0 - delta / 0.16).clamp(0.0, 1.0);
  }

  static Color flashColor(BeatEventType type) => switch (type) {
        BeatEventType.goal => AppColors.accent,
        BeatEventType.save => AppColors.teal,
        BeatEventType.block => AppColors.warning,
        BeatEventType.redCard => AppColors.danger,
        BeatEventType.yellowCard => AppColors.gold,
        BeatEventType.foul => AppColors.warning,
        _ => Colors.white,
      };
}

/// 2D-поле сверху: 22 маркера, мяч, траектория, зоны. Слушает поток
/// прогресса [MatchFlowController] и перерисовывается на каждом кадре такта.
class LivePitchView extends StatefulWidget {
  const LivePitchView({
    super.key,
    required this.controller,
    required this.homeClub,
    required this.awayClub,
    this.showZones = false,
    this.minimal = false,
  });

  final MatchPlayback controller;
  final Club homeClub;
  final Club awayClub;
  final bool showZones;

  /// Fullscreen mode: no possession label, legend, player chip or tap select.
  final bool minimal;

  @override
  State<LivePitchView> createState() => _LivePitchViewState();
}

class _LivePitchViewState extends State<LivePitchView> {
  String? _selectedId;
  bool _showLegend = false;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return AnimatedBuilder(
      animation: Listenable.merge([controller, controller.progressListenable]),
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
        final selected = widget.minimal || _selectedId == null ? null : _findPlayer(snapshot, _selectedId!);
        final progress = controller.progress;
        final label = LivePitchVisuals.possessionLabel(
          beat: beat,
          userClubId: controller.userClub.id,
          phase: controller.phase,
        );
        return LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            return Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: widget.minimal ? null : (details) {
                    final field = LivePitchPainter.fitRect(size);
                    final anchors = beat == null
                        ? const <String, Offset>{}
                        : LivePitchPainter.anchorsAt(beat, progress);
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
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: LivePitchPainter(
                        controller: controller,
                        homeClub: widget.homeClub,
                        awayClub: widget.awayClub,
                        snapshot: snapshot,
                        beat: beat,
                        progress: progress,
                        showZones: widget.showZones && !widget.minimal,
                        selectedId: widget.minimal ? null : _selectedId,
                        minimal: widget.minimal,
                      ),
                    ),
                  ),
                ),
                if (!widget.minimal)
                  Positioned(
                    left: 10,
                    top: 8,
                    child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        label,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: Colors.white),
                      ),
                    ),
                  ),
                ),
                if (!widget.minimal)
                  Positioned(
                    left: 10,
                    top: 34,
                    child: Tooltip(
                      message: ArbStrings.ui_396,
                    child: InkWell(
                      key: const ValueKey('pitch-legend-button'),
                      onTap: () => setState(() => _showLegend = !_showLegend),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _showLegend ? AppColors.accent : Colors.black.withValues(alpha: 0.42),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '?',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: _showLegend ? const Color(0xFF0A100D) : Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!widget.minimal && _showLegend)
                  Positioned(
                    left: 10,
                    top: 64,
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 230),
                      padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
                      decoration: BoxDecoration(
                        color: AppColors.surface.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(ArbStrings.ui_397, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                          SizedBox(height: 3),
                          Text('${ArbStrings.ui_1271}\n${ArbStrings.ui_1272}',
                              style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.25)),
                          SizedBox(height: 2),
                          Text(ArbStrings.ui_398,
                              style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.25)),
                          SizedBox(height: 2),
                          Text(ArbStrings.ui_399,
                              style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.25)),
                        ],
                      ),
                    ),
                  ),
                if (selected != null)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: MatchPlayerChip(info: selected, onClose: () => setState(() => _selectedId = null)),
                  ),
              ],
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

class MatchPlayerChip extends StatelessWidget {
  const MatchPlayerChip({super.key, required this.info, required this.onClose});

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
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 1),
                Text(
                  ArbStrings.ui_1014((info.energy.round()), (info.duty.label.toLowerCase()), (info.yellowCards > 0 ? ArbStrings.ui_1228((info.yellowCards)) : '')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                ),
                const SizedBox(height: 3),
                SizedBox(
                  width: 120,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      key: const ValueKey('player-chip-energy'),
                      value: (info.energy / 100).clamp(0.0, 1.0),
                      minHeight: 4,
                      backgroundColor: AppColors.surfaceHigher,
                      color: info.energy >= 60
                          ? AppColors.accent
                          : (info.energy >= 30 ? AppColors.warning : AppColors.danger),
                    ),
                  ),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: onClose,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, size: 15, color: AppColors.textMuted),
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
    required this.progress,
    required this.showZones,
    required this.selectedId,
    this.minimal = false,
  });

  final MatchPlayback controller;
  final Club homeClub;
  final Club awayClub;
  final MatchSnapshot snapshot;
  final MatchBeat? beat;
  final double progress;
  final bool showZones;
  final String? selectedId;
  final bool minimal;

  static Rect fitRect(Size size, {bool edgeToEdge = false}) {
    const aspect = 105 / 68;
    final margin = edgeToEdge ? 0.0 : 8.0;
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
        result[entry.key] = Offset(start.x + dx * t, start.y + dy * t);
        continue;
      }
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
    final field = fitRect(size, edgeToEdge: minimal);
    canvas.save();
    final radius = minimal ? 0.0 : 8.0;
    canvas.clipRRect(RRect.fromRectAndRadius(field, Radius.circular(radius)));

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

    rect(0, 0.21, 0.157, 0.79);
    rect(0, 0.36, 0.052, 0.64);
    rect(1 - 0.157, 0.21, 1, 0.79);
    rect(1 - 0.052, 0.36, 1, 0.64);
    canvas.drawCircle(p(0.105, 0.5), 1.3, Paint()..color = Colors.white.withValues(alpha: 0.55));
    canvas.drawCircle(p(0.895, 0.5), 1.3, Paint()..color = Colors.white.withValues(alpha: 0.55));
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
      final progressNow = progress;
      final style = LivePitchVisuals.trailStyle(currentBeat);
      // След мяча: короткий пас — сплошная тонкая, длинная — пунктир, удар — толстая с затуханием.
      final path = currentBeat.ballPath;
      if (path.length >= 2 && style != BallTrailStyle.none) {
        final trail = Path();
        var started = false;
        for (final k in path) {
          if (k.offset > progressNow + 1e-6) break;
          final pos = p(k.x, k.y);
          if (!started) {
            trail.moveTo(pos.dx, pos.dy);
            started = true;
          } else {
            trail.lineTo(pos.dx, pos.dy);
          }
        }
        final ball = ballAt(currentBeat, progressNow);
        if (started && ball != null) trail.lineTo(p(ball.dx, ball.dy).dx, p(ball.dx, ball.dy).dy);
        if (started) {
          switch (style) {
            case BallTrailStyle.shortPass:
              canvas.drawPath(
                trail,
                Paint()
                  ..color = Colors.white.withValues(alpha: 0.34)
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1.4
                  ..strokeCap = StrokeCap.round,
              );
              break;
            case BallTrailStyle.longPass:
              _drawDashed(canvas, trail, Colors.white.withValues(alpha: 0.42), 1.8, 7, 5);
              break;
            case BallTrailStyle.shot:
              canvas.drawPath(
                trail,
                Paint()
                  ..color = Colors.white.withValues(alpha: 0.20)
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 4.2
                  ..strokeCap = StrokeCap.round,
              );
              canvas.drawPath(
                trail,
                Paint()
                  ..color = Colors.white.withValues(alpha: 0.55)
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 2.6
                  ..strokeCap = StrokeCap.round,
              );
              break;
            case BallTrailStyle.none:
              break;
          }
        }
      }

      // Активные участники такта.
      final ownerId = LivePitchVisuals.ownerId(currentBeat);
      final targetId = LivePitchVisuals.targetId(currentBeat);
      final hasActive = ownerId != null || targetId != null;

      // Маркеры игроков.
      final anchors = anchorsAt(currentBeat, progressNow);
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

      final players = <_Marker>[];
      for (final entry in anchors.entries) {
        final info = homeInfo[entry.key] ?? awayInfo[entry.key];
        if (info == null) continue;
        final isHome = homeInfo.containsKey(entry.key);
        final dimmed = hasActive && entry.key != ownerId && entry.key != targetId;
        players.add(_Marker(
          id: entry.key,
          info: info,
          pos: p(entry.value.dx, entry.value.dy),
          fill: isHome ? homeColor : awayColor,
          ring: isHome ? homeSecondary : awaySecondary,
          teamColor: isHome ? homeColor : awayColor,
          dimmed: dimmed,
        ));
      }
      players.sort((a, b) => a.pos.dy.compareTo(b.pos.dy));
      for (final marker in players) {
        final info = marker.info;
        final isSelected = selectedId == marker.id;
        final isOwner = ownerId == marker.id;
        final isTarget = targetId == marker.id;
        if (info.energy < 60) {
          final energyColor = info.energy < 35 ? AppColors.danger : AppColors.warning;
          canvas.drawArc(
            Rect.fromCircle(center: marker.pos, radius: radius + 3.2),
            -math.pi / 2,
            2 * math.pi * (info.energy / 100.0).clamp(0.0, 1.0),
            false,
            Paint()
              ..color = energyColor.withValues(alpha: marker.dimmed ? 0.55 : 1.0)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.2
              ..strokeCap = StrokeCap.round,
          );
        }
        final fill = marker.dimmed ? Color.lerp(marker.fill, const Color(0xFF173E2A), 0.18)! : marker.fill;
        canvas.drawCircle(
          marker.pos + const Offset(0, 1.2),
          radius,
          Paint()..color = Colors.black.withValues(alpha: 0.30),
        );
        canvas.drawCircle(marker.pos, radius, Paint()..color = fill);
        canvas.drawCircle(
          marker.pos,
          radius,
          Paint()
            ..color = (info.slot == 'GK' ? AppColors.gold : marker.ring).withValues(alpha: marker.dimmed ? 0.7 : 1.0)
            ..style = PaintingStyle.stroke
            ..strokeWidth = info.slot == 'GK' ? 2.4 : 1.7,
        );
        // Кольцо владельца мяча.
        if (isOwner) {
          canvas.drawCircle(
            marker.pos,
            radius + 4.4,
            Paint()
              ..color = marker.teamColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.4,
          );
        }
        // Пунктирное кольцо адресата/бьющего.
        if (isTarget && !isOwner) {
          _drawDashedCircle(canvas, marker.pos, radius + 4.6, Colors.white.withValues(alpha: 0.9), 1.8);
        }
        if (isSelected) {
          canvas.drawCircle(
            marker.pos,
            radius + 5.8,
            Paint()
              ..color = AppColors.accent
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6,
          );
        }
        final label = info.squadNumber?.toString() ??
            (info.shortName.isEmpty ? '?' : info.shortName.substring(0, 1).toUpperCase());
        final textPainter = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              fontSize: radius * 0.95,
              fontWeight: FontWeight.w900,
              height: 1.0,
              color: _onColor(fill).withValues(alpha: marker.dimmed ? 0.85 : 1.0),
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

      // Вспышка события у точки мяча.
      final flashEvent = LivePitchVisuals.flashEvent(currentBeat, progressNow);
      final flashStrength = LivePitchVisuals.flashIntensity(currentBeat, progressNow);
      final ball = ballAt(currentBeat, progressNow);
      if (ball != null) {
        final ballPos = p(ball.dx, ball.dy);
        if (flashEvent != null && flashStrength > 0) {
          final flashColor = LivePitchVisuals.flashColor(flashEvent.type);
          final flashRadius = 10.0 + (1.0 - flashStrength) * 20.0;
          canvas.drawCircle(
            ballPos,
            flashRadius,
            Paint()
              ..color = flashColor.withValues(alpha: 0.35 * flashStrength)
              ..style = PaintingStyle.fill,
          );
          canvas.drawCircle(
            ballPos,
            flashRadius,
            Paint()
              ..color = flashColor.withValues(alpha: 0.9 * flashStrength)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0,
          );
        }
        canvas.drawCircle(ballPos + const Offset(0, 1), 4.4, Paint()..color = Colors.black.withValues(alpha: 0.35));
        canvas.drawCircle(ballPos, 4.0, Paint()..color = Colors.white);
        canvas.drawCircle(ballPos, 1.3, Paint()..color = const Color(0xFF2B2B2B));
      }
    }

    canvas.restore();
    if (!minimal) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(field, const Radius.circular(8)),
        Paint()
          ..color = AppColors.border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
  }

  void _drawDashed(Canvas canvas, Path path, Color color, double width, double dash, double gap) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gap;
      }
    }
  }

  void _drawDashedCircle(Canvas canvas, Offset center, double radius, Color color, double width) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    const segments = 12;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (var i = 0; i < segments; i++) {
      final start = i * 1.0 / segments * math.pi * 2;
      canvas.drawArc(rect, start, 0.55 / segments * math.pi * 2, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant LivePitchPainter oldDelegate) {
    return oldDelegate.beat?.index != beat?.index ||
        (oldDelegate.progress - progress).abs() > 1e-6 ||
        oldDelegate.selectedId != selectedId ||
        oldDelegate.minimal != minimal ||
        oldDelegate.showZones != showZones ||
        !identical(oldDelegate.snapshot, snapshot) ||
        !identical(oldDelegate.homeClub, homeClub) ||
        !identical(oldDelegate.awayClub, awayClub);
  }
}

class _Marker {
  _Marker({
    required this.id,
    required this.info,
    required this.pos,
    required this.fill,
    required this.ring,
    required this.teamColor,
    required this.dimmed,
  });

  final String id;
  final MatchPlayerInfo info;
  final Offset pos;
  final Color fill;
  final Color ring;
  final Color teamColor;
  final bool dimmed;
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
