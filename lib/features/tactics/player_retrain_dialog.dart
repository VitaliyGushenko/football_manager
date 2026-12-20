import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
/// Диалог переобучения игрока: анализ помощника до старта, выбор позиции,
/// сроки и ожидаемое изменение рейтинга.
class PlayerRetrainDialog extends StatefulWidget {
  const PlayerRetrainDialog({
    super.key,
    required this.data,
    required this.career,
    required this.playerId,
  });

  final GameData data;
  final CareerState career;
  final String playerId;

  @override
  State<PlayerRetrainDialog> createState() => _PlayerRetrainDialogState();
}

class _PlayerRetrainDialogState extends State<PlayerRetrainDialog> {
  String? _target;
  String? _message;
  bool _messageGood = true;

  Player? get _player => widget.data.playerById(widget.playerId);

  @override
  void initState() {
    super.initState();
    final player = _player;
    if (player == null) return;
    final ps = widget.career.playerState(widget.playerId);
    if (ps?.retrainPosition != null) {
      _target = ps!.retrainPosition;
      return;
    }
    RetrainAssessment? best;
    for (final position in retrainPositions) {
      final item = RetrainEngine.assess(
        data: widget.data,
        state: widget.career,
        player: player,
        targetPosition: position,
      );
      if (!item.allowed) continue;
      if (best == null || item.targetRating > best.targetRating) best = item;
    }
    _target = best?.targetPosition;
    if (_target == null) {
      for (final position in retrainPositions) {
        final item = RetrainEngine.assess(
          data: widget.data,
          state: widget.career,
          player: player,
          targetPosition: position,
        );
        if (!item.alreadyKnown) {
          _target = position;
          break;
        }
      }
    }
  }

  void _start(RetrainAssessment assessment) {
    final player = _player;
    if (player == null) return;
    final result = RetrainEngine.start(
      data: widget.data,
      state: widget.career,
      player: player,
      targetPosition: assessment.targetPosition,
    );
    if (!mounted) return;
    if (result.success) {
      Navigator.of(context).pop(result.message);
      return;
    }
    setState(() {
      _message = result.message;
      _messageGood = false;
    });
  }

  void _cancelRetraining() {
    final changed = RetrainEngine.cancel(widget.career, widget.playerId);
    if (!mounted) return;
    if (changed) {
      Navigator.of(context).pop(ArbStrings.ui_1289);
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    final screen = MediaQuery.sizeOf(context);
    final phone = usePhoneLayout(context);
    final width = math.min(screen.width - (phone ? 10 : 24), 640.0);
    final height = math.min(screen.height * (phone ? 0.90 : 0.88), phone ? 560.0 : 600.0);
    if (player == null) {
      return Dialog(
        backgroundColor: AppColors.surface,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(ArbStrings.ui_1277, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text(ArbStrings.close)),
            ],
          ),
        ),
      );
    }
    final ps = widget.career.playerState(player.id);
    final active = ps?.retrainPosition != null && (ps?.retrainDaysLeft ?? 0) > 0;
    final selectedPosition = _target ?? player.primaryPosition;
    final assessment = RetrainEngine.assess(
      data: widget.data,
      state: widget.career,
      player: player,
      targetPosition: selectedPosition,
    );
    final verdictColor = switch (assessment.verdictKey) {
      'excellent' => AppColors.teal,
      'good' => AppColors.info,
      'risky' => AppColors.warning,
      _ => AppColors.danger,
    };
    return Dialog(
      key: const ValueKey('player-retrain-dialog'),
      backgroundColor: AppColors.surface,
      insetPadding: EdgeInsets.all(phone ? 6 : 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border),
      ),
      child: SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: EdgeInsets.fromLTRB(phone ? 10 : 12, 9, phone ? 10 : 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.school_outlined, size: 17, color: AppColors.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      ArbStrings.ui_1290((player.shortName)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('close-player-retrain'),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: ArbStrings.close,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                ArbStrings.ui_1291((positionFullLabel(player.primaryPosition)), (player.overall), (player.positions.isEmpty ? positionLabel(player.primaryPosition) : player.positions.map(positionLabel).join(', '))),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
              ),
              const SizedBox(height: 6),
              if (active) ...[
                Container(
                  key: const ValueKey('retrain-active-card'),
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  decoration: BoxDecoration(
                    color: AppColors.info.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.info.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        ArbStrings.ui_1292((positionLabel(ps!.retrainPosition!))),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.info),
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: ps.retrainProgress,
                        minHeight: 6,
                        backgroundColor: AppColors.surfaceHigher,
                        color: AppColors.info,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        ps.retrainDaysLeft == 1
                            ? ArbStrings.ui_1293((ps.retrainTotalDays))
                            : ArbStrings.ui_1294((ps.retrainDaysLeft), (ps.retrainTotalDays)),
                        style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 5),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          key: const ValueKey('cancel-retrain'),
                          onPressed: _cancelRetraining,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.close_rounded, size: 13),
                          label: const Text(ArbStrings.ui_1295, style: TextStyle(fontSize: 10)),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Text(
                  ArbStrings.ui_1296,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final position in retrainPositions) _targetChip(player, position),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.zero,
                  child: active
                      ? _buildActiveInfo(player, ps)
                      : _buildAssessment(assessment, verdictColor),
                ),
              ),
              if (_message != null && !active) ...[
                const SizedBox(height: 3),
                Text(
                  _message!,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: _messageGood ? AppColors.teal : AppColors.warning,
                  ),
                ),
              ],
              if (!active) ...[
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(ArbStrings.close, style: TextStyle(fontSize: 11)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        key: const ValueKey('start-retrain'),
                        onPressed: assessment.allowed ? () => _start(assessment) : null,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 15),
                        label: const Text(ArbStrings.ui_1297, style: TextStyle(fontSize: 11)),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _targetChip(Player player, String position) {
    final selected = _target == position;
    final item = RetrainEngine.assess(
      data: widget.data,
      state: widget.career,
      player: player,
      targetPosition: position,
    );
    final Color color;
    if (item.alreadyKnown) {
      color = AppColors.textDim;
    } else if (item.allowed) {
      color = item.improves
          ? AppColors.teal
          : (item.declines ? AppColors.warning : AppColors.info);
    } else {
      color = AppColors.danger;
    }
    return InkWell(
      key: ValueKey('retrain-target-$position'),
      borderRadius: BorderRadius.circular(7),
      onTap: () => setState(() {
        _target = position;
        _message = null;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: selected ? color.withValues(alpha: 0.75) : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (item.alreadyKnown) ...[
              Icon(Icons.check_rounded, size: 11, color: AppColors.textDim),
              const SizedBox(width: 2),
            ],
            Text(
              positionLabel(position),
              style: TextStyle(
                fontSize: 10,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? color : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssessment(RetrainAssessment assessment, Color color) {
    final delta = assessment.expectedOverallDelta;
    final deltaText = delta > 0 ? '+$delta' : '$delta';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey('retrain-assessment'),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ArbStrings.ui_1298((positionLabel(assessment.targetPosition)), (assessment.verdictLabel)),
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: color),
                    ),
                  ),
                  if (assessment.allowed)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        ArbStrings.ui_1299((assessment.durationDays)),
                        style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 5,
                runSpacing: 4,
                children: [
                  _pill(
                    ArbStrings.ui_1300((assessment.currentRating.toStringAsFixed(1))),
                    AppColors.textMuted,
                  ),
                  _pill(
                    ArbStrings.ui_1301((assessment.targetRating.toStringAsFixed(1))),
                    assessment.targetRating >= assessment.currentRating ? AppColors.teal : AppColors.warning,
                  ),
                  if (assessment.allowed)
                    _pill(
                      ArbStrings.ui_1302((assessment.overall), (assessment.expectedOverall), (deltaText)),
                      assessment.improves
                          ? AppColors.teal
                          : (assessment.declines ? AppColors.warning : AppColors.info),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                assessment.recommendation,
                style: const TextStyle(fontSize: 10.5, height: 1.3),
              ),
            ],
          ),
        ),
        if (assessment.strengths.isNotEmpty) ...[
          const SizedBox(height: 6),
          _sectionLabel(ArbStrings.ui_1303),
          const SizedBox(height: 2),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final line in assessment.strengths)
                _pill(line, AppColors.teal),
            ],
          ),
        ],
        if (assessment.weaknesses.isNotEmpty) ...[
          const SizedBox(height: 6),
          _sectionLabel(ArbStrings.ui_1304),
          const SizedBox(height: 2),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final line in assessment.weaknesses)
                _pill(line, AppColors.warning),
            ],
          ),
        ],
        if (assessment.tacticNote.isNotEmpty) ...[
          const SizedBox(height: 6),
          _sectionLabel(ArbStrings.ui_1305),
          const SizedBox(height: 2),
          Text(
            assessment.tacticNote,
            style: TextStyle(fontSize: 10, height: 1.3, color: AppColors.textMuted),
          ),
        ],
        if (assessment.hasActiveRetraining && assessment.blockReason != null) ...[
          const SizedBox(height: 5),
          Text(
            assessment.blockReason!,
            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: AppColors.danger),
          ),
        ],
      ],
    );
  }

  Widget _buildActiveInfo(Player player, PlayerState? ps) {
    final target = ps?.retrainPosition;
    final position = target ?? player.primaryPosition;
    final ratingNow = ratingForSlot(player, position);
    final currentRating = ratingForSlot(player, player.primaryPosition);
    final compatibility = slotFamiliarity(
      positions: player.positions,
      primaryPosition: player.primaryPosition,
      slot: position,
    );
    final gap = ratingNow - currentRating;
    var expectedDelta = gap >= 2
        ? 1
        : (gap >= -2 ? 0 : -(((-gap - 2) / 4).ceil()).clamp(1, 3));
    if (compatibility <= 0.68 && expectedDelta == 0) expectedDelta = -1;
    final expected = (player.overall + expectedDelta).clamp(40, 99);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionLabel(ArbStrings.ui_1306),
        const SizedBox(height: 3),
        Text(
          ArbStrings.ui_1307((positionLabel(position)), (expected), (expectedDelta > 0 ? '+$expectedDelta' : '$expectedDelta'), ((compatibility * 100).round())),
          style: const TextStyle(fontSize: 10.5, height: 1.3),
        ),
        const SizedBox(height: 6),
        Text(
          ArbStrings.ui_1308,
          style: TextStyle(fontSize: 10, height: 1.3, color: AppColors.textMuted),
        ),
      ],
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 8.2,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
        color: AppColors.textMuted,
      ),
    );
  }

  Widget _pill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 8.8, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}
