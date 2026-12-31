import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart' hide TableRow;

import '../../app/theme.dart';
import '../../app/ui/charts.dart';
import '../../l10n/l10n.dart';
import '../common/format.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
class BoardScreen extends StatelessWidget {
  const BoardScreen({
    super.key,
    required this.data,
    required this.career,
    this.embedded = false,
  });

  final GameData data;
  final CareerState career;

  /// Встроенный режим: без собственного Scaffold, шапки и кнопки «Назад».
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final club = data.clubById(career.clubId);
    final league = club == null ? null : data.leagueById(club.leagueId);
    final table = club == null ? const <TableRow>[] : LeagueTable.compute(data, career, club.leagueId);
    final position = table.indexWhere((row) => row.clubId == career.clubId) + 1;
    final played = position > 0 ? table[position - 1].played : 0;
    final confidence = career.boardConfidence;
    final clubState = career.clubState(career.clubId);
    final wages = TransferEngine.wageBill(career, career.clubId);
    final wageBudget = clubState?.wageBudgetEurPerWeek ?? 0;
    final overBudget = wageBudget > 0 && wages > wageBudget;
    final balance = clubState?.balanceEur ?? 0;
    final forecast = BoardAdvisor.forecast(data, career);
    final objectiveProgress = career.objectiveTarget <= 0
        ? 0.0
        : (played == 0 || position == 0
            ? 0.0
            : ((career.objectiveTarget + 1 - position)
                    .clamp(0, career.objectiveTarget) /
                career.objectiveTarget)
                .toDouble());

    final body = AdaptiveRow(
      breakpoint: 760,
      children: [
                    Expanded(
                      flex: 5,
                      child: Panel(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: SingleChildScrollView(
                          padding: EdgeInsets.zero,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SectionTitle(ArbStrings.boardAgendaTitle, icon: Icons.event_note_rounded),
                              const SizedBox(height: 6),
                              Container(
                                key: const ValueKey('board-agenda'),
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: AppColors.accent.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const SectionTitle(ArbStrings.ui_44, icon: Icons.flag_outlined),
                                          const SizedBox(height: 4),
                                          Text(
                                            career.objectiveText.isEmpty ? ArbStrings.ui_45 : career.objectiveText,
                                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.accent, height: 1.15),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            ArbStrings.ui_928((career.objectiveTarget)),
                                            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                          ),
                                          if (career.cupObjectiveText.isNotEmpty || career.euroObjectiveText.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            if (career.cupObjectiveText.isNotEmpty)
                                              Text(
                                                context.l10n.boardCupObjective(career.cupObjectiveText),
                                                key: const ValueKey('board-cup-objective'),
                                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.text),
                                              ),
                                            if (career.euroObjectiveText.isNotEmpty)
                                              Padding(
                                                padding: const EdgeInsets.only(top: 2),
                                                child: Text(
                                                  context.l10n.boardEuroObjective(career.euroObjectiveText),
                                                  key: const ValueKey('board-euro-objective'),
                                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.text),
                                                ),
                                              ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    RingGauge(
                                      value: objectiveProgress,
                                      size: 56,
                                      strokeWidth: 6,
                                      color: AppColors.accent,
                                      center: Icon(Icons.flag_rounded, size: 20, color: AppColors.accent),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: MetricPill(
                                      label: ArbStrings.ui_46,
                                      value: played == 0 || position == 0 ? '—' : ArbStrings.ui_929((position)),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(child: MetricPill(label: ArbStrings.ui_47, value: '$played')),
                                  const SizedBox(width: 6),
                                  Expanded(child: MetricPill(label: ArbStrings.ui_48, value: ArbStrings.ui_930((career.objectiveTarget)))),
                                  const SizedBox(width: 6),
                                  Expanded(child: MetricPill(label: ArbStrings.ui_49, value: '${career.coachReputation}')),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SectionTitle(ArbStrings.ui_931((confidence)), icon: Icons.favorite_outline_rounded),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  RingGauge(
                                    value: (confidence / 100).clamp(0.0, 1.0),
                                    size: 68,
                                    strokeWidth: 8,
                                    color: _confidenceColor(confidence),
                                    center: Text(
                                      '$confidence',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        color: _confidenceColor(confidence),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(6),
                                          child: LinearProgressIndicator(
                                            value: (confidence / 100).clamp(0.0, 1.0),
                                            minHeight: 9,
                                            backgroundColor: AppColors.surfaceHigher,
                                            color: _confidenceColor(confidence),
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          _confidenceLabel(confidence),
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: _confidenceColor(confidence),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                ArbStrings.ui_932,
                                style: TextStyle(fontSize: 10.5, color: AppColors.textDim, height: 1.35),
                              ),
                              const SizedBox(height: 8),
                              InkWell(
                                key: const ValueKey('board-letter'),
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => _showBoardLetter(context, confidence),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceHigh,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.mark_email_unread_outlined, size: 17, color: AppColors.gold),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          ArbStrings.boardLetterTitle,
                                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                      Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textDim),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 5,
                      child: Panel(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: SingleChildScrollView(
                          padding: EdgeInsets.zero,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SectionTitle(ArbStrings.ui_50, icon: Icons.account_balance_outlined),
                              const SizedBox(height: 6),
                              _FinanceLine(
                                label: ArbStrings.ui_51,
                                value: formatEuro(balance),
                                color: balance < 0 ? AppColors.danger : AppColors.teal,
                              ),
                              _FinanceLine(
                                label: ArbStrings.ui_52,
                                value: ArbStrings.ui_933((formatEuro(wages))),
                                color: overBudget ? AppColors.danger : AppColors.warning,
                              ),
                              _FinanceLine(
                                label: ArbStrings.ui_53,
                                value: ArbStrings.ui_933((formatEuro(wageBudget))),
                                color: AppColors.text,
                              ),
                              _FinanceLine(
                                label: ArbStrings.ui_54,
                                value: formatEuro(clubState?.transferBudgetEur ?? 0),
                                color: AppColors.accent,
                              ),
                              const SizedBox(height: 8),
                              if (overBudget)
                                _BoardNote(
                                  color: AppColors.danger,
                                  text: ArbStrings.ui_55,
                                ),
                              if (balance < 0)
                                _BoardNote(
                                  color: AppColors.danger,
                                  text: ArbStrings.ui_56,
                                ),
                              if (!overBudget && balance >= 0)
                                _BoardNote(
                                  color: AppColors.teal,
                                  text: ArbStrings.ui_57,
                                ),
                              const SizedBox(height: 8),
                              const SectionTitle(ArbStrings.ui_58, icon: Icons.trending_up_rounded),
                              const SizedBox(height: 4),
                              _FinanceLine(
                                label: ArbStrings.ui_59,
                                value: formatEuro(forecast.monthlyRevenueEur),
                                color: AppColors.teal,
                              ),
                              _FinanceLine(
                                label: ArbStrings.ui_60,
                                value: formatEuro(forecast.monthlyWagesEur),
                                color: AppColors.warning,
                              ),
                              _FinanceLine(
                                label: ArbStrings.ui_61,
                                value: '${forecast.monthlyNetEur >= 0 ? '+' : ''}${formatEuro(forecast.monthlyNetEur)}',
                                color: forecast.monthlyNetEur >= 0 ? AppColors.teal : AppColors.danger,
                              ),
                              _FinanceLine(
                                label: ArbStrings.ui_62,
                                value: formatEuro(forecast.balanceAfter3MonthsEur),
                                color: forecast.balanceAfter3MonthsEur < 0 ? AppColors.danger : AppColors.text,
                              ),
                              for (final warning in forecast.warnings)
                                _BoardNote(
                                  color: warning.contains(ArbStrings.ui_63)
                                      ? AppColors.teal
                                      : (warning.contains(ArbStrings.ui_64) || warning.contains(ArbStrings.ui_65)
                                          ? AppColors.danger
                                          : AppColors.warning),
                                  text: warning,
                                ),
                              const SizedBox(height: 8),
                              const SectionTitle(ArbStrings.ui_66, icon: Icons.history_rounded),
                              const SizedBox(height: 4),
                              if (career.boardConfidenceLog.isEmpty)
                                const _Bullet(text: ArbStrings.ui_67)
                              else
                                for (final event in career.boardConfidenceLog.reversed.take(8))
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 4),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceHigh,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: AppColors.border),
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 54,
                                          child: Text(
                                            event.date.length >= 10 ? event.date.substring(5) : event.date,
                                            style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                                          ),
                                        ),
                                        SizedBox(
                                          width: 34,
                                          child: Text(
                                            '${event.delta > 0 ? '+' : ''}${event.delta}',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w900,
                                              color: event.delta > 0 ? AppColors.teal : AppColors.danger,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            event.reason,
                                            style: const TextStyle(fontSize: 10, height: 1.22),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              const SizedBox(height: 8),
                              const SectionTitle(ArbStrings.ui_68, icon: Icons.insights_outlined),
                              const SizedBox(height: 4),
                              const _Bullet(text: ArbStrings.ui_69),
                              const _Bullet(text: ArbStrings.ui_70),
                              const _Bullet(text: ArbStrings.ui_71),
                              const _Bullet(text: ArbStrings.ui_72),
                            ],
                          ),
                        ),
                      ),
                    ),
      ],
    );
    if (embedded) return body;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: ArbStrings.back,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surfaceHigh,
                      side: BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      minimumSize: const Size(38, 38),
                      maximumSize: const Size(38, 38),
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  ),
                  const SizedBox(width: 8),
                  if (club != null) ...[
                    ClubBadge(
                      asset: club.badgeAsset,
                      name: club.name,
                      primary: colorFromHex(club.colors.primary),
                      secondary: colorFromHex(club.colors.secondary),
                      size: 38,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(ArbStrings.ui_73, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05)),
                        Text(
                          '${club?.name ?? ''} · ${league?.name ?? ''} · ${career.season}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showBoardLetter(BuildContext context, int confidence) {
    final color = _confidenceColor(confidence);
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(14),
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.mark_email_read_outlined, size: 22, color: AppColors.gold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        ArbStrings.boardLetterTitle,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${career.objectiveText.isEmpty ? ArbStrings.ui_45 : career.objectiveText} · ${ArbStrings.ui_928(career.objectiveTarget)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.3),
                ),
                const SizedBox(height: 6),
                Text(
                  _confidenceLabel(confidence),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color),
                ),
                const SizedBox(height: 8),
                Text(
                  ArbStrings.ui_932,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        career.coachName,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        ArbStrings.boardLetterSignature,
                        style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    key: const ValueKey('board-letter-close'),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text(ArbStrings.close),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _confidenceColor(int value) {
    if (value >= 70) return AppColors.teal;
    if (value >= 50) return AppColors.accent;
    if (value >= 30) return AppColors.warning;
    return AppColors.danger;
  }

  String _confidenceLabel(int value) {
    if (value >= 80) return ArbStrings.ui_74;
    if (value >= 60) return ArbStrings.ui_75;
    if (value >= 40) return ArbStrings.ui_76;
    if (value >= 21) return ArbStrings.ui_77;
    return ArbStrings.ui_78;
  }
}

class _FinanceLine extends StatelessWidget {
  const _FinanceLine({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
          ),
          const SizedBox(width: 6),
          Text(value, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }
}

class _BoardNote extends StatelessWidget {
  const _BoardNote({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(text, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color, height: 1.25)),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 5,
            height: 5,
            margin: const EdgeInsets.only(top: 4, right: 6),
            decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.accent),
          ),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3)),
          ),
        ],
      ),
    );
  }
}
