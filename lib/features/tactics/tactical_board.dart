import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
/// Вертикальная тактическая доска: своё поле внизу, атака вверх.
/// Показывает игроков, стрелки направлений атаки и линии связей (сыгранность).
class TacticalBoardPitch extends StatelessWidget {
  const TacticalBoardPitch({
    super.key,
    required this.data,
    this.onSlotTap,
    this.onDropOnSlot,
    this.heldPlayerId,
    this.showArrows = true,
    this.showLinks = true,
    this.showEmptySlots = true,
    this.selectedSlotIndex,
  });

  final TacticalBoardData data;
  final ValueChanged<int>? onSlotTap;
  final void Function(int slotIndex, String playerId)? onDropOnSlot;
  final String? heldPlayerId;
  final bool showArrows;
  final bool showLinks;
  final bool showEmptySlots;
  final int? selectedSlotIndex;

  static const double _nodeWidth = 68;
  static const double _nodeHeight = 54;

  @override
  Widget build(BuildContext context) {
    final formation = data.formation;
    final slots = formationSlots[formation] ?? formationSlots['4-3-3']!;
    final anchors = anchorsForFormation(formation);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final horizontal = size.width > size.height * 1.15;
        final field = _fieldRect(size, horizontal: horizontal);
        Offset positionOfSlot(int slotIndex) {
          final anchor = slotIndex >= 0 && slotIndex < anchors.length
              ? anchors[slotIndex]
              : const PitchPoint(0.5, 0.5);
          if (horizontal) {
            // Горизонтальное поле: свои ворота слева, атака вправо.
            return Offset(
              field.left + anchor.x * field.width,
              field.top + anchor.y * field.height,
            );
          }
          return Offset(
            field.left + anchor.y * field.width,
            field.top + (1.0 - anchor.x) * field.height,
          );
        }

        // На маленьком экране узлы пропорционально уменьшаются, чтобы не перекрываться.
        final nodeWidth = horizontal
            ? math.min(64.0, math.max(34.0, field.width * 0.15))
            : math.min(_nodeWidth, math.max(30.0, field.width * 0.18));
        final nodeHeight = horizontal
            ? math.max(32.0, nodeWidth * (_nodeHeight / _nodeWidth))
            : math.max(38.0, nodeWidth * (_nodeHeight / _nodeWidth));
        final nodeScale = nodeWidth / _nodeWidth;
        final minVisualScale = horizontal ? 0.76 : 0.66;

        final positions = <int, Offset>{};
        for (final node in data.nodes) {
          positions[node.slotIndex] = positionOfSlot(node.slotIndex);
        }

        final paintLinks = <_PaintLink>[];
        if (showLinks) {
          for (final link in data.links) {
            if (link.from >= data.nodes.length || link.to >= data.nodes.length) continue;
            final from = positions[data.nodes[link.from].slotIndex];
            final to = positions[data.nodes[link.to].slotIndex];
            if (from == null || to == null) continue;
            paintLinks.add(_PaintLink(
              from: from,
              to: to,
              strength: link.strength,
              cohesion: link.cohesion,
            ));
          }
        }

        final paintArrows = <_PaintArrow>[];
        if (showArrows) {
          for (final node in data.nodes) {
            if (!node.arrow.active) continue;
            final pos = positions[node.slotIndex];
            if (pos == null) continue;
            paintArrows.add(_PaintArrow(
              origin: pos,
              dx: node.arrow.dx,
              dy: node.arrow.dy,
              color: node.arrow.magnitude >= 0.6 ? AppColors.pitchAccent : Colors.white,
            ));
          }
        }

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _VerticalBoardPainter(
                  field: field,
                  horizontal: horizontal,
                  links: paintLinks,
                  arrows: paintArrows,
                ),
              ),
            ),
            Positioned(
              left: field.left,
              top: field.top + 4,
              width: field.width,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    horizontal ? ArbStrings.ui_1276 : ArbStrings.ui_336,
                    style: const TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
            ),
            if (showEmptySlots && onDropOnSlot != null)
              for (var i = 0; i < slots.length && i < anchors.length; i++)
                if (!positions.containsKey(i))
                  Positioned(
                    left: positionOfSlot(i).dx - nodeWidth / 2,
                    top: positionOfSlot(i).dy - nodeHeight / 2,
                    width: nodeWidth,
                    height: nodeHeight,
                    child: _buildEmptySlot(i, slots[i], nodeScale, minVisualScale),
                  ),
            for (final node in data.nodes)
              Positioned(
                left: (positions[node.slotIndex] ?? Offset.zero).dx - nodeWidth / 2,
                top: (positions[node.slotIndex] ?? Offset.zero).dy - nodeHeight / 2,
                width: nodeWidth,
                height: nodeHeight,
                child: KeyedSubtree(
                  key: ValueKey('board-node-${node.slotIndex}'),
                  child: _buildNode(node, nodeScale, minVisualScale),
                ),
              ),
          ],
        );
      },
    );
  }

  Rect _fieldRect(Size size, {required bool horizontal}) {
    final aspect = horizontal ? 105 / 68 : 68 / 105;
    const pad = 2.0;
    final aw = math.max(1.0, size.width - pad * 2);
    final ah = math.max(1.0, size.height - pad * 2);
    double w;
    double h;
    if (aw / ah > aspect) {
      h = ah;
      w = h * aspect;
    } else {
      w = aw;
      h = w / aspect;
    }
    return Rect.fromLTWH((size.width - w) / 2, (size.height - h) / 2, w, h);
  }

  Widget _buildNode(BoardNode node, double scale, double minVisualScale) {
    final isHeld = heldPlayerId == node.playerId;
    final isSelected = selectedSlotIndex == node.slotIndex;
    final energyColor = fitnessColor(node.energy * 100);
    // Даже на маленьком поле оставляем круг и значки читаемыми.
    final visualScale = math.max(scale, minVisualScale);
    final circle = 27.0 * visualScale;
    Widget content = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onSlotTap == null ? null : () => onSlotTap!(node.slotIndex),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: circle + 5 * scale,
            height: circle + 3 * scale,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Container(
                  width: circle,
                  height: circle,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isHeld || isSelected
                          ? AppColors.accent
                          : (node.isNatural ? Colors.white70 : AppColors.warning),
                      width: isHeld || isSelected ? 2.4 : 1.6,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Text(
                    '${node.player.squadNumber ?? '—'}',
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                      fontSize: (9 * visualScale).clamp(6.5, 9.0),
                      fontWeight: FontWeight.w900,
                      height: 1.0,
                      color: AppColors.text,
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 10 * visualScale,
                    height: 10 * visualScale,
                    decoration: BoxDecoration(
                      color: energyColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF0B1A12), width: 1.4),
                    ),
                  ),
                ),
                if (node.yellowCards > 0)
                  Positioned(
                    left: 1,
                    top: 0,
                    child: Container(
                      width: 9 * visualScale,
                      height: 10 * visualScale,
                      decoration: BoxDecoration(
                        color: AppColors.warning,
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(color: Colors.black54, width: 0.8),
                      ),
                    ),
                  ),
                if (node.instructionCount > 0)
                  Positioned(
                    right: -1,
                    top: -2,
                    child: Container(
                      width: 13 * visualScale,
                      height: 13 * visualScale,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF0B1A12), width: 1),
                      ),
                      child: Text(
                        '${node.instructionCount}',
                        style: TextStyle(
                          fontSize: (7.5 * visualScale).clamp(5.5, 7.5),
                          fontWeight: FontWeight.w900,
                          color: AppColors.onAccent,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 1),
          Container(
            constraints: BoxConstraints(maxWidth: math.max(64 * scale + 2, 30)),
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              _shortDisplayName(node.shortName),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: (8.2 * visualScale).clamp(6.4, 8.2),
                fontWeight: FontWeight.w800,
                height: 1.12,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );

    if (onDropOnSlot != null) {
      final baseContent = content;
      final dropTarget = DragTarget<String>(
        onWillAcceptWithDetails: (details) => details.data != node.playerId,
        onAcceptWithDetails: (details) => onDropOnSlot!(node.slotIndex, details.data),
        builder: (context, candidate, rejected) => _hoverWrapper(baseContent, candidate.isNotEmpty),
      );
      content = Draggable<String>(
        data: node.playerId,
        maxSimultaneousDrags: 1,
        feedback: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _shortDisplayName(node.shortName),
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppColors.onAccent),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: baseContent),
        child: dropTarget,
      );
    }
    if (onSlotTap != null) {
      content = Tooltip(
        message: '${node.player.shortName}\n${positionLabel(node.slot)} · ${_dutyShort(node.duty)}\n${ArbStrings.ui_1273}${node.arrow.label}',
        waitDuration: const Duration(milliseconds: 600),
        child: Semantics(
          button: true,
          label: '${node.player.shortName}, ${positionLabel(node.slot)}, ${_dutyShort(node.duty)}',
          child: content,
        ),
      );
    }
    return content;
  }

  Widget _buildEmptySlot(int slotIndex, String slot, double scale, double minVisualScale) {
    final visualScale = math.max(scale, minVisualScale);
    final content = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onSlotTap == null ? null : () => onSlotTap!(slotIndex),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 26 * visualScale,
            height: 26 * visualScale,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.28),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white38, width: 1.2),
            ),
            child: Text(
              '+',
              style: TextStyle(
                fontSize: 13 * visualScale,
                fontWeight: FontWeight.w800,
                color: Colors.white70,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            positionLabel(slot),
            style: TextStyle(
              fontSize: (7.5 * visualScale).clamp(5.8, 7.5),
              fontWeight: FontWeight.w700,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
    if (onDropOnSlot == null) return content;
    return DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) => onDropOnSlot!(slotIndex, details.data),
      builder: (context, candidate, rejected) => _hoverWrapper(content, candidate.isNotEmpty),
    );
  }

  Widget _hoverWrapper(Widget child, bool hovering) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hovering ? AppColors.accent.withValues(alpha: 0.18) : Colors.transparent,
        border: hovering ? Border.all(color: AppColors.accent, width: 1.2) : null,
      ),
      child: child,
    );
  }
}

String _shortDisplayName(String shortName) {
  final trimmed = shortName.trim();
  if (trimmed.isEmpty) return '?';
  final parts = trimmed.split(RegExp(r'\s+'));
  return parts.length == 1 ? parts.first : parts.last;
}

String _dutyShort(PlayerDuty duty) => switch (duty) {
      PlayerDuty.defend => ArbStrings.ui_605,
      PlayerDuty.support => ArbStrings.ui_606,
      PlayerDuty.attack => ArbStrings.ui_607,
    };

class _PaintLink {
  const _PaintLink({required this.from, required this.to, required this.strength, required this.cohesion});

  final Offset from;
  final Offset to;
  final double strength;
  final double cohesion;
}

class _PaintArrow {
  const _PaintArrow({required this.origin, required this.dx, required this.dy, required this.color});

  final Offset origin;
  final double dx;
  final double dy;
  final Color color;
}

class _VerticalBoardPainter extends CustomPainter {
  const _VerticalBoardPainter({
    required this.field,
    required this.horizontal,
    required this.links,
    required this.arrows,
  });

  final Rect field;
  final bool horizontal;
  final List<_PaintLink> links;
  final List<_PaintArrow> arrows;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(field.inflate(3), const Radius.circular(10)),
      Paint()..color = const Color(0xFF0B1A12),
    );
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(field, const Radius.circular(7)));
    canvas.drawRect(field, Paint()..color = const Color(0xFF173E2A));
    final stripe = Paint()..color = const Color(0xFF1D4A32);
    const stripes = 10;
    for (var i = 0; i < stripes; i += 2) {
      canvas.drawRect(
        horizontal
            ? Rect.fromLTWH(field.left + field.width * i / stripes, field.top, field.width / stripes, field.height)
            : Rect.fromLTWH(field.left, field.top + field.height * i / stripes, field.width, field.height / stripes),
        stripe,
      );
    }
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    Offset p(double x, double y) => Offset(field.left + x * field.width, field.top + y * field.height);
    void rect(double x1, double y1, double x2, double y2) {
      canvas.drawRect(Rect.fromPoints(p(x1, y1), p(x2, y2)), line);
    }

    rect(0, 0, 1, 1);
    if (horizontal) {
      // Горизонтальное поле: ворота слева (свои) и справа (чужие).
      canvas.drawLine(p(0.5, 0), p(0.5, 1), line);
      canvas.drawCircle(p(0.5, 0.5), field.height * 0.16, line);
      rect(0, 0.21, 0.157, 0.79);
      rect(0, 0.36, 0.052, 0.64);
      rect(1 - 0.157, 0.21, 1, 0.79);
      rect(1 - 0.052, 0.36, 1, 0.64);
      canvas.drawCircle(p(0.105, 0.5), 1.1, Paint()..color = Colors.white54);
      canvas.drawCircle(p(0.895, 0.5), 1.1, Paint()..color = Colors.white54);
    } else {
      canvas.drawLine(p(0, 0.5), p(1, 0.5), line);
      canvas.drawCircle(p(0.5, 0.5), field.width * 0.16, line);
      // Штрафные и вратарские у нижних (своих) и верхних (чужих) ворот.
      rect(0.21, 0, 0.79, 0.157);
      rect(0.36, 0, 0.64, 0.052);
      rect(0.21, 1 - 0.157, 0.79, 1);
      rect(0.36, 1 - 0.052, 0.64, 1);
      canvas.drawCircle(p(0.5, 0.105), 1.1, Paint()..color = Colors.white54);
      canvas.drawCircle(p(0.5, 0.895), 1.1, Paint()..color = Colors.white54);
    }
    canvas.restore();

    // Линии связей: толщина — сила связки, цвет — сыгранность пары.
    for (final link in links) {
      final color = Color.lerp(AppColors.warning, AppColors.teal, link.cohesion) ?? AppColors.accent;
      final paint = Paint()
        ..color = color.withValues(alpha: 0.28 + 0.55 * link.strength)
        ..strokeWidth = 1.0 + 2.6 * link.strength
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(link.from, link.to, paint);
    }

    // Стрелки направлений атаки игроков.
    for (final arrow in arrows) {
      final len = math.sqrt(arrow.dx * arrow.dx + arrow.dy * arrow.dy);
      if (len < 0.01) continue;
      final ux = arrow.dx / len;
      final uy = arrow.dy / len;
      // Экранные координаты: вперёд — вверх (вертикальное поле) или вправо (горизонтальное).
      final dirX = horizontal ? uy : ux;
      final dirY = horizontal ? ux : -uy;
      final length = 24.0 + 20.0 * len.clamp(0.0, 1.0);
      final start = arrow.origin + Offset(dirX, dirY) * 12.0;
      final end = arrow.origin + Offset(dirX, dirY) * length;
      final paint = Paint()
        ..color = arrow.color.withValues(alpha: 0.92)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(start, end, paint);
      // Наконечник.
      const head = 5.5;
      final perpX = -dirY;
      final perpY = dirX;
      final left = Offset(end.dx - dirX * head + perpX * head * 0.55, end.dy - dirY * head + perpY * head * 0.55);
      final right = Offset(end.dx - dirX * head - perpX * head * 0.55, end.dy - dirY * head - perpY * head * 0.55);
      final path = Path()
        ..moveTo(end.dx, end.dy)
        ..lineTo(left.dx, left.dy)
        ..lineTo(right.dx, right.dy)
        ..close();
      canvas.drawPath(path, Paint()..color = arrow.color.withValues(alpha: 0.92));
    }
  }

  @override
  bool shouldRepaint(covariant _VerticalBoardPainter oldDelegate) =>
      oldDelegate.field != field ||
      oldDelegate.horizontal != horizontal ||
      oldDelegate.links != links ||
      oldDelegate.arrows != arrows;
}
