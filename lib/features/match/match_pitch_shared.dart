import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/arb_consts.dart';

/// Общие визуальные правила поля, используемые 2.5D-рендером.
/// Никакого RNG: всё вычисляется из [MatchBeat].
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
                  ArbStrings.ui_1014(
                    (info.energy.round()),
                    (info.duty.label.toLowerCase()),
                    (info.yellowCards > 0 ? ArbStrings.ui_1228((info.yellowCards)) : ''),
                  ),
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
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.close_rounded, size: 15, color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

/// Field-fit rectangle used by legacy-free field helpers.
Rect fitPitchRect(Size size, {bool edgeToEdge = false}) {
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
