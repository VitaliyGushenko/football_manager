import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Поле конструктора тактики: слоты схемы с игроками, перетаскивание и нажатия.
///
/// Виджет не хранит состояние состава: все решения принимает родитель через
/// колбэки [onSlotTap] и [onDropOnSlot]. Благодаря этому одно и то же поле
/// можно использовать и в редакторе, и в матчевых панелях.
class PitchEditor extends StatelessWidget {
  const PitchEditor({
    super.key,
    required this.formation,
    required this.lineup,
    required this.playerOf,
    required this.familiarityOf,
    required this.instructionCountOf,
    required this.onSlotTap,
    required this.onDropOnSlot,
    required this.heldPlayerId,
    this.club,
  });

  final String formation;
  final List<String?> lineup;
  final Player? Function(String? playerId) playerOf;
  final double Function(String playerId, String slot) familiarityOf;
  final int Function(String playerId) instructionCountOf;
  final void Function(int slotIndex) onSlotTap;
  final void Function(int slotIndex, String playerId) onDropOnSlot;

  /// Игрок, выбранный нажатием для перестановки (подсвечивается).
  final String? heldPlayerId;
  final Club? club;

  @override
  Widget build(BuildContext context) {
    final slots = formationSlots[formation] ?? formationSlots['4-3-3']!;
    final anchors = anchorsForFormation(formation);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final field = _fieldRect(size);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _TacticsBoardPainter(field)),
            ),
            for (var i = 0; i < slots.length && i < anchors.length; i++)
              _positionedMarker(i, slots[i], anchors[i], field),
          ],
        );
      },
    );
  }

  Rect _fieldRect(Size size) {
    const aspect = 105 / 68;
    const pad = 22.0;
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

  Widget _positionedMarker(int index, String slot, PitchPoint anchor, Rect field) {
    final playerId = index < lineup.length ? lineup[index] : null;
    final player = playerOf(playerId);
    final x = field.left + anchor.x * field.width;
    final y = field.top + anchor.y * field.height;
    final familiarity = player == null ? 0.0 : familiarityOf(player.id, slot);
    final instructionCount = player == null ? 0 : instructionCountOf(player.id);

    final marker = _SlotMarker(
      slot: slot,
      player: player,
      familiarity: familiarity,
      instructionCount: instructionCount,
      club: club,
      held: player != null && heldPlayerId == player.id,
    );

    Widget interactive;
    if (player == null) {
      interactive = DragTarget<String>(
        onWillAcceptWithDetails: (_) => true,
        onAcceptWithDetails: (details) => onDropOnSlot(index, details.data),
        builder: (context, candidate, rejected) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSlotTap(index),
            child: _hoverWrapper(marker, candidate.isNotEmpty),
          );
        },
      );
    } else {
      final id = player.id;
      interactive = DragTarget<String>(
        onWillAcceptWithDetails: (details) => details.data != id,
        onAcceptWithDetails: (details) => onDropOnSlot(index, details.data),
        builder: (context, candidate, rejected) {
          final hovering = candidate.isNotEmpty;
          final draggable = Draggable<String>(
            data: id,
            maxSimultaneousDrags: 1,
            feedback: Material(
              color: Colors.transparent,
              child: _DragFeedback(marker: marker),
            ),
            childWhenDragging: Opacity(opacity: 0.28, child: marker),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSlotTap(index),
              child: marker,
            ),
          );
          return _hoverWrapper(draggable, hovering);
        },
      );
    }

    // Маркер 42×42: круг 26 и подпись под ним; позиционируем по центру круга.
    return Positioned(
      left: x - 21,
      top: y - 17,
      width: 42,
      height: 42,
      child: interactive,
    );
  }

  Widget _hoverWrapper(Widget child, bool hovering) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: hovering
            ? [BoxShadow(color: AppColors.accent.withValues(alpha: 0.55), blurRadius: 10, spreadRadius: 2)]
            : null,
      ),
      child: child,
    );
  }
}

class _DragFeedback extends StatelessWidget {
  const _DragFeedback({required this.marker});

  final Widget marker;

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: 1.12,
      child: SizedBox(width: 42, height: 42, child: marker),
    );
  }
}

class _SlotMarker extends StatelessWidget {
  const _SlotMarker({
    required this.slot,
    required this.player,
    required this.familiarity,
    required this.instructionCount,
    required this.held,
    required this.club,
  });

  final String slot;
  final Player? player;
  final double familiarity;
  final int instructionCount;
  final bool held;
  final Club? club;

  @override
  Widget build(BuildContext context) {
    final p = player;
    if (p == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.28),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white54, width: 1.2),
            ),
            child: const Icon(Icons.add_rounded, size: 13, color: Colors.white70),
          ),
          const SizedBox(height: 1),
          _nameLabel(positionLabel(slot), muted: true),
        ],
      );
    }

    final base = club == null ? const Color(0xFF1E6B3A) : colorFromHex(club!.colors.primary);
    final secondary = club == null ? Colors.white : colorFromHex(club!.colors.secondary);
    final ringColor = familiarity >= 0.99
        ? (base.computeLuminance() > 0.55 ? Colors.white : secondary)
        : (familiarity >= 0.80 ? AppColors.warning : AppColors.danger);
    final number = p.squadNumber?.toString() ?? positionLabel(p.primaryPosition);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 32,
          height: 26,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: 25,
                height: 25,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: base,
                  shape: BoxShape.circle,
                  border: Border.all(color: held ? AppColors.accent : ringColor, width: held ? 2.4 : 1.8),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.30), blurRadius: 3, offset: const Offset(0, 1)),
                  ],
                ),
                child: Text(
                  number,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    fontSize: number.length > 2 ? 7.5 : 9.5,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                    color: _onColor(base),
                  ),
                ),
              ),
              if (instructionCount > 0)
                Positioned(
                  right: 1,
                  top: -1,
                  child: Container(
                    width: 13,
                    height: 13,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.bg, width: 1),
                    ),
                    child: Text(
                      '$instructionCount',
                      style: const TextStyle(fontSize: 7.5, fontWeight: FontWeight.w900, color: Color(0xFF0A100D), height: 1.0),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 1),
        _nameLabel(_shortDisplayName(p.shortName), muted: false),
      ],
    );
  }
}

String _shortDisplayName(String shortName) {
  final trimmed = shortName.trim();
  if (trimmed.isEmpty) return '?';
  final parts = trimmed.split(RegExp(r'\s+'));
  return parts.length == 1 ? parts.first : parts.last;
}

Widget _nameLabel(String text, {required bool muted}) {
  return Container(
    constraints: const BoxConstraints(maxWidth: 46),
    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.46),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 7.2,
        fontWeight: FontWeight.w800,
        height: 1.12,
        color: muted ? Colors.white70 : Colors.white,
      ),
    ),
  );
}

Color _onColor(Color fill) => fill.computeLuminance() > 0.52 ? const Color(0xFF0A100D) : Colors.white;

class _TacticsBoardPainter extends CustomPainter {
  const _TacticsBoardPainter(this.field);

  final Rect field;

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
        Rect.fromLTWH(field.left + field.width * i / stripes, field.top, field.width / stripes, field.height),
        stripe,
      );
    }
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.46)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    Offset p(double x, double y) => Offset(field.left + x * field.width, field.top + y * field.height);
    void rect(double x1, double y1, double x2, double y2) {
      canvas.drawRect(Rect.fromPoints(p(x1, y1), p(x2, y2)), line);
    }

    rect(0, 0, 1, 1);
    canvas.drawLine(p(0.5, 0), p(0.5, 1), line);
    canvas.drawCircle(p(0.5, 0.5), field.height * 0.13, line);
    rect(0, 0.21, 0.157, 0.79);
    rect(1 - 0.157, 0.21, 1, 0.79);
    rect(0, 0.36, 0.052, 0.64);
    rect(1 - 0.052, 0.36, 1, 0.64);
    canvas.drawCircle(p(0.105, 0.5), 1.1, Paint()..color = Colors.white54);
    canvas.drawCircle(p(0.895, 0.5), 1.1, Paint()..color = Colors.white54);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TacticsBoardPainter oldDelegate) => oldDelegate.field != field;
}
