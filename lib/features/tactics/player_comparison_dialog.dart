import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
/// Диалог сравнения двух игроков на выбранной позиции с разбором помощника.
class PlayerComparisonDialog extends StatefulWidget {
  const PlayerComparisonDialog({
    super.key,
    required this.data,
    required this.career,
    required this.firstId,
    required this.secondId,
    this.initialPosition,
  });

  final GameData data;
  final CareerState career;
  final String firstId;
  final String secondId;
  final String? initialPosition;

  @override
  State<PlayerComparisonDialog> createState() => _PlayerComparisonDialogState();
}

class _PlayerComparisonDialogState extends State<PlayerComparisonDialog> {
  late String _position;

  @override
  void initState() {
    super.initState();
    final first = widget.data.playerById(widget.firstId);
    final second = widget.data.playerById(widget.secondId);
    final initial = widget.initialPosition;
    if (initial != null && RetrainEngine.isValidPosition(initial)) {
      _position = initial;
    } else if (first != null) {
      _position = first.primaryPosition;
    } else if (second != null) {
      _position = second.primaryPosition;
    } else {
      _position = 'CM';
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.data.playerById(widget.firstId);
    final second = widget.data.playerById(widget.secondId);
    final screen = MediaQuery.sizeOf(context);
    final phone = usePhoneLayout(context);
    final width = math.min(screen.width - (phone ? 10 : 24), 680.0);
    final height = math.min(screen.height * (phone ? 0.90 : 0.88), phone ? 560.0 : 620.0);
    if (first == null || second == null) {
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
    final report = PlayerComparisonAdvisor.compare(
      data: widget.data,
      state: widget.career,
      first: first,
      second: second,
      position: _position,
    );
    final verdictColor = report.isClose
        ? AppColors.warning
        : (report.preferredPlayerId == first.id ? AppColors.teal : AppColors.info);
    return Dialog(
      key: const ValueKey('player-comparison-dialog'),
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
                  Icon(Icons.support_agent_rounded, size: 17, color: AppColors.info),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      ArbStrings.ui_1278,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('close-player-comparison'),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: ArbStrings.close,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              _buildPlayersHeader(report, phone),
              const SizedBox(height: 5),
              SizedBox(
                height: 28,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final position in retrainPositions) ...[
                      _positionChip(position),
                      const SizedBox(width: 4),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        key: const ValueKey('comparison-verdict'),
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        decoration: BoxDecoration(
                          color: verdictColor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: verdictColor.withValues(alpha: 0.35)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  report.isClose
                                      ? Icons.balance_rounded
                                      : Icons.emoji_events_outlined,
                                  size: 16,
                                  color: verdictColor,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    report.verdictTitle,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      color: verdictColor,
                                      height: 1.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              report.summary,
                              style: const TextStyle(fontSize: 10.5, height: 1.28),
                            ),
                            const SizedBox(height: 5),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                _metricChip(
                                  '${first.shortName}: ${report.firstScore.toStringAsFixed(1)}',
                                  report.preferredPlayerId == first.id,
                                  verdictColor,
                                ),
                                _metricChip(
                                  '${second.shortName}: ${report.secondScore.toStringAsFixed(1)}',
                                  report.preferredPlayerId == second.id,
                                  verdictColor,
                                ),
                                _metricChip(
                                  report.isClose
                                      ? ArbStrings.ui_1279((report.scoreDelta.toStringAsFixed(1)))
                                      : ArbStrings.ui_1280((report.scoreDelta.toStringAsFixed(1))),
                                  false,
                                  verdictColor,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 7),
                      _sectionLabel(ArbStrings.ui_1281((report.preferredName))),
                      const SizedBox(height: 3),
                      for (final line in report.reasonsForPreferred)
                        _bullet(line, AppColors.teal),
                      if (report.risks.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        _sectionLabel(ArbStrings.ui_1282),
                        const SizedBox(height: 3),
                        for (final line in report.risks) _bullet(line, AppColors.warning),
                      ],
                      if (report.reasonsForOther.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        _sectionLabel(ArbStrings.ui_1283((report.otherName))),
                        const SizedBox(height: 3),
                        for (final line in report.reasonsForOther) _bullet(line, AppColors.info),
                      ],
                      if (report.attributes.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        _sectionLabel(ArbStrings.ui_1284),
                        const SizedBox(height: 3),
                        for (final item in report.attributes.take(8))
                          _attributeRow(item, first.id == report.preferredPlayerId),
                      ],
                      if (report.tacticalNotes.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        _sectionLabel(ArbStrings.ui_1285),
                        const SizedBox(height: 3),
                        for (final line in report.tacticalNotes) _bullet(line, AppColors.accent),
                      ],
                      if (report.retrainNotes.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        _sectionLabel(ArbStrings.ui_1286),
                        const SizedBox(height: 3),
                        for (final line in report.retrainNotes) _bullet(line, AppColors.gold),
                      ],
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlayersHeader(PlayerComparisonReport report, bool phone) {
    Widget card(Player player, double score, bool preferred) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: preferred ? AppColors.teal.withValues(alpha: 0.10) : AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: preferred ? AppColors.teal.withValues(alpha: 0.5) : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      player.shortName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: phone ? 11.5 : 11,
                        fontWeight: FontWeight.w800,
                        color: preferred ? AppColors.teal : AppColors.text,
                      ),
                    ),
                    Text(
                      '${positionLabel(player.primaryPosition)} · ${player.overall} · '
                      '${score.toStringAsFixed(1)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 8.8, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              if (preferred)
                Icon(Icons.thumb_up_alt_rounded, size: 13, color: AppColors.teal),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        card(report.first, report.firstScore, report.preferredPlayerId == report.first.id && !report.isClose),
        const SizedBox(width: 5),
        Text('VS', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: AppColors.textDim)),
        const SizedBox(width: 5),
        card(report.second, report.secondScore, report.preferredPlayerId == report.second.id && !report.isClose),
      ],
    );
  }

  Widget _positionChip(String position) {
    final selected = _position == position;
    return InkWell(
      key: ValueKey('comparison-position-$position'),
      borderRadius: BorderRadius.circular(7),
      onTap: () => setState(() => _position = position),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border),
        ),
        child: Text(
          positionLabel(position),
          style: TextStyle(
            fontSize: 9.2,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _metricChip(String label, bool highlight, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: highlight ? color.withValues(alpha: 0.16) : AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: highlight ? color.withValues(alpha: 0.55) : AppColors.border),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 8.8,
          fontWeight: FontWeight.w800,
          color: highlight ? color : AppColors.textMuted,
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 8.4,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
        color: AppColors.textMuted,
      ),
    );
  }

  Widget _bullet(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 10, height: 1.28, color: AppColors.text)),
          ),
        ],
      ),
    );
  }

  Widget _attributeRow(AttributeComparison item, bool firstPreferred) {
    final firstBetter = item.first >= item.second;
    final firstColor = firstBetter ? AppColors.teal : AppColors.textMuted;
    final secondColor = !firstBetter ? AppColors.teal : AppColors.textMuted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '${item.first}',
              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: firstColor),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 8.8, color: AppColors.textMuted),
                ),
                const SizedBox(height: 2),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: Row(
                    children: [
                      Expanded(
                        child: LinearProgressIndicator(
                          value: (item.first / 99).clamp(0.0, 1.0),
                          minHeight: 4,
                          backgroundColor: AppColors.surfaceHigher,
                          color: firstColor,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: (item.second / 99).clamp(0.0, 1.0),
                          minHeight: 4,
                          backgroundColor: AppColors.surfaceHigher,
                          color: secondColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              '${item.second}',
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: secondColor),
            ),
          ),
        ],
      ),
    );
  }
}
