import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/charts.dart';
import '../../app/ui/motion_kit.dart';
import '../../l10n/arb_consts.dart';
import '../common/widgets.dart';

/// Полноэкранная церемония финала сезона: подиум, поднятие кубка, наследие
/// тренера и галерея лучших моментов. Конечная анимация (~900ms), при
/// `reduceMotion` кубок сразу в финальной позиции.
Future<void> showSeasonCeremonyDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _SeasonCeremonyDialog(data: data, career: career),
  );
}

class _SeasonCeremonyDialog extends StatefulWidget {
  const _SeasonCeremonyDialog({required this.data, required this.career});

  final GameData data;
  final CareerState career;

  @override
  State<_SeasonCeremonyDialog> createState() => _SeasonCeremonyDialogState();
}

class _SeasonCeremonyDialogState extends State<_SeasonCeremonyDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _lift;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _lift = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MotionScope.reduceMotionOf(context)) {
      _lift.value = 1;
    } else {
      _lift.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _lift.dispose();
    super.dispose();
  }

  Widget _podium(int place, double height, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$place', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: color)),
        const SizedBox(height: 2),
        Container(
          width: 38,
          height: height,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [color.withValues(alpha: 0.8), color.withValues(alpha: 0.25)],
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
            border: Border.all(color: color.withValues(alpha: 0.65)),
          ),
        ),
      ],
    );
  }

  Widget _momentTile(IconData icon, Color color, String caption) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [color.withValues(alpha: 0.22), AppColors.surfaceHigh],
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 4),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final career = widget.career;
    final legacy = CoachLegacyEngine.build(widget.data, career);
    final phone = usePhoneLayout(context);
    final reduce = MotionScope.reduceMotionOf(context);
    return Dialog(
      key: const ValueKey('season-ceremony-dialog'),
      insetPadding: EdgeInsets.all(phone ? 8 : 16),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 620),
        child: Panel(
          variant: PanelVariant.hero,
          tint: AppColors.gold,
          radius: 20,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            ArbStrings.seasonCeremonyTitle,
                            style: AppTypography.title(size: 18, color: AppColors.gold),
                          ),
                          Text(
                            '${ArbStrings.seasonCeremonySubtitle} · ${career.season}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption(size: 10.5, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: ArbStrings.close,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 116,
                  child: AnimatedBuilder(
                    animation: _lift,
                    builder: (context, child) {
                      final t = reduce ? 1.0 : MotionTokens.overshoot.transform(_lift.value.clamp(0.0, 1.0));
                      final lift = (1 - t) * 44;
                      return Transform.translate(
                        offset: Offset(0, lift),
                        child: Opacity(opacity: _lift.value.clamp(0.0, 1.0), child: child),
                      );
                    },
                    child: Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              AppColors.gold.withValues(alpha: 0.45),
                              Color.lerp(AppColors.surface, AppColors.gold, 0.15)!,
                            ],
                          ),
                          border: Border.all(color: AppColors.gold.withValues(alpha: 0.85), width: 2),
                          boxShadow: AppShadows.glow(AppColors.gold, 0.35),
                        ),
                        child: Icon(Icons.emoji_events_rounded, size: 48, color: AppColors.gold),
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _podium(2, 26, AppColors.info),
                    const SizedBox(width: 6),
                    _podium(1, 40, AppColors.gold),
                    const SizedBox(width: 6),
                    _podium(3, 18, AppColors.teal),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    RingGauge(
                      value: (legacy.boardConfidence / 100).clamp(0.0, 1.0),
                      size: 58,
                      strokeWidth: 6,
                      color: AppColors.gold,
                      center: Text(
                        '${legacy.boardConfidence}%',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _CeremonyMetric(
                            label: ArbStrings.ui_80,
                            child: CountUp(
                              value: legacy.legacyScore,
                              duration: MotionTokens.dramatic,
                              style: AppTypography.title(size: 14, color: AppColors.gold),
                            ),
                          ),
                          _CeremonyMetric(
                            label: ArbStrings.ui_85,
                            child: Text(
                              '${legacy.titles}',
                              style: AppTypography.title(size: 14, color: AppColors.accent),
                            ),
                          ),
                          _CeremonyMetric(
                            label: ArbStrings.ui_81,
                            child: Text(
                              '${legacy.seasonsManaged}',
                              style: AppTypography.title(size: 14, color: AppColors.text),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SectionTitle(ArbStrings.ceremonyMoments, icon: Icons.auto_awesome_rounded),
                const SizedBox(height: 5),
                Row(
                  children: [
                    _momentTile(Icons.sports_soccer_rounded, AppColors.accent, career.season),
                    const SizedBox(width: 6),
                    _momentTile(Icons.emoji_events_rounded, AppColors.gold, ArbStrings.seasonCeremonyTitle),
                    const SizedBox(width: 6),
                    _momentTile(Icons.star_rounded, AppColors.info, ArbStrings.ui_80),
                  ],
                ),
                const SizedBox(height: 10),
                FilledButton(
                  key: const ValueKey('season-ceremony-close'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(ArbStrings.continueGame),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CeremonyMetric extends StatelessWidget {
  const _CeremonyMetric({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          child,
          Text(label, style: TextStyle(fontSize: 8.5, color: AppColors.textMuted)),
        ],
      ),
    );
  }
}
