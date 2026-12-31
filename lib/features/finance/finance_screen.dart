import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/charts.dart';
import '../common/format.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
class FinanceScreen extends StatelessWidget {
  const FinanceScreen({
    super.key,
    required this.data,
    required this.career,
    this.embedded = false,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;

  /// Встроенный режим: без собственного Scaffold, шапки и кнопки «Назад».
  final bool embedded;
  final Future<void> Function()? onChanged;

  Club? get _club => data.clubById(career.clubId);
  ClubState? get _clubState => career.clubState(career.clubId);

  @override
  Widget build(BuildContext context) {
    final club = _club;
    final clubState = _clubState;
    final wageBill = TransferEngine.wageBill(career, career.clubId);
    final wageBudget = clubState?.wageBudgetEurPerWeek ?? 0;
    final wageRoom = math.max(0, wageBudget - wageBill);
    final squadSize = TransferEngine.squadSize(career, career.clubId);
    var squadValue = 0;
    for (final entry in career.players.entries) {
      if (entry.value.clubId == career.clubId) squadValue += entry.value.marketValueEur;
    }
    final ledger = career.ledger.reversed.toList(growable: false);
    final body = AdaptiveRow(
      breakpoint: 760,
      children: [
        Expanded(
          flex: 4,
          child: _buildBudgets(context, clubState, wageBill, wageBudget, wageRoom, squadSize, squadValue),
        ),
        const SizedBox(width: 10),
        Expanded(flex: 6, child: _buildLedger(ledger)),
      ],
    );
    if (embedded) {
      return body;
    }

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
                        const Text(ArbStrings.ui_188, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05)),
                        Text(
                          '${club?.name ?? ''} · ${career.season}',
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

  Widget _buildBudgets(
    BuildContext context,
    ClubState? clubState,
    int wageBill,
    int wageBudget,
    int wageRoom,
    int squadSize,
    int squadValue,
  ) {
    final utilization = wageBudget <= 0 ? 0.0 : (wageBill / wageBudget).clamp(0.0, 1.0);
    final forecast = BoardAdvisor.forecast(data, career);
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle(ArbStrings.ui_189, icon: Icons.account_balance_wallet_outlined),
            const SizedBox(height: 6),
            _FinanceCard(
              title: ArbStrings.ui_51,
              value: formatEuro(clubState?.balanceEur ?? 0),
              subtitle: ArbStrings.ui_190,
              color: AppColors.accent,
              icon: Icons.account_balance_outlined,
            ),
            const SizedBox(height: 6),
            _FinanceCard(
              title: ArbStrings.ui_54,
              value: formatEuro(clubState?.transferBudgetEur ?? 0),
              subtitle: ArbStrings.ui_191,
              color: AppColors.teal,
              icon: Icons.swap_horiz_rounded,
            ),
            const SizedBox(height: 6),
            _FinanceCard(
              title: ArbStrings.ui_52,
              value: ArbStrings.ui_933((formatEuro(wageBill))),
              subtitle: ArbStrings.ui_956((formatEuro(wageBudget)), (formatEuro(wageRoom))),
              color: AppColors.warning,
              icon: Icons.payments_outlined,
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                RingGauge(
                  value: utilization,
                  size: 52,
                  strokeWidth: 6,
                  color: utilization > 0.95 ? AppColors.danger : AppColors.warning,
                  center: Text(
                    '${(utilization * 100).round()}%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: utilization > 0.95 ? AppColors.danger : AppColors.warning,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: DualBar(
                    leftValue: wageBill.toDouble(),
                    rightValue: math.max(0, wageBudget - wageBill).toDouble(),
                    leftLabel: formatEuro(wageBill),
                    rightLabel: formatEuro(wageRoom),
                    leftColor: utilization > 0.95 ? AppColors.danger : AppColors.warning,
                    rightColor: AppColors.accent,
                    height: 6,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                MetricPill(label: ArbStrings.ui_192, value: '$squadSize'),
                MetricPill(label: ArbStrings.ui_193, value: formatEuro(squadValue)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              ArbStrings.ui_957((forecast.expectedAttendance), (forecast.stadiumCapacity), (formatEuro(forecast.matchdayRevenueEur)), (forecast.monthlyNetEur >= 0 ? '+' : ''), (formatEuro(forecast.monthlyNetEur))),
              style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.3),
            ),
            const SizedBox(height: 3),
            Text(
              ArbStrings.financeForecastBreakdown(
                (formatEuro(forecast.tvRevenueEur)),
                (formatEuro(forecast.commercialRevenueEur)),
                (formatEuro(forecast.matchdayRevenueEur)),
                (formatEuro(forecast.sponsorMonthlyEur)),
                (formatEuro(forecast.monthlyWagesEur)),
                (forecast.monthlyNetEur >= 0 ? '+' : ''),
                (formatEuro(forecast.monthlyNetEur)),
              ),
              key: const ValueKey('finance-forecast-breakdown'),
              style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.3),
            ),
            const SizedBox(height: 3),
            Text(
              ArbStrings.financeForecastBalance(
                (formatEuro(forecast.balanceNowEur)),
                (formatEuro(forecast.balanceAfter3MonthsEur)),
              ),
              key: const ValueKey('finance-forecast-balance'),
              style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.3),
            ),
            if (forecast.warnings.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                ArbStrings.financeForecastWarning((forecast.warnings.first)),
                key: const ValueKey('finance-forecast-warning'),
                style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.3),
              ),
            ],
            if (career.transferInstallments.any(
              (item) => item.buyerClubId == career.clubId || item.sellerClubId == career.clubId,
            )) ...[
              const SizedBox(height: 8),
              const SectionTitle(ArbStrings.ui_194, icon: Icons.event_repeat_rounded),
              const SizedBox(height: 4),
              for (final item in career.transferInstallments.where(
                (item) => item.buyerClubId == career.clubId || item.sellerClubId == career.clubId,
              ))
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    ArbStrings.ui_958((data.playerById(item.playerId)?.shortName ?? ArbStrings.ui_531), (item.buyerClubId == career.clubId ? ArbStrings.ui_1221 : ArbStrings.ui_1222), (formatEuro(item.amountEur)), (item.dueDate)),
                    key: ValueKey('finance-installment-${item.id}'),
                    style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.25),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            const SectionTitle(ArbStrings.ui_195, icon: Icons.apartment_rounded),
            const SizedBox(height: 4),
            for (final type in FacilityType.values) _buildFacilityRow(context, type),
            const SizedBox(height: 8),
            const SectionTitle(ArbStrings.ui_196, icon: Icons.handshake_outlined),
            const SizedBox(height: 4),
            _buildSponsorSection(context),
            const SizedBox(height: 6),
            Text(
              ArbStrings.ui_959,
              style: TextStyle(fontSize: 10, color: AppColors.textDim, height: 1.3),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSponsorSection(BuildContext context) {
    final clubState = _clubState;
    if (clubState != null && clubState.sponsorName.isNotEmpty && clubState.sponsorSeasonsLeft > 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              clubState.sponsorName,
              key: const ValueKey('sponsor-active'),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 1),
            Text(
              ArbStrings.ui_960((formatEuro(clubState.sponsorAnnualEur)), (clubState.sponsorSeasonsLeft)),
              style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
            ),
            if (clubState.sponsorBonusEur > 0 && clubState.sponsorBonusTarget > 0) ...[
              const SizedBox(height: 1),
              Text(
                ArbStrings.sponsorBonus(formatEuro(clubState.sponsorBonusEur), '${clubState.sponsorBonusTarget}'),
                key: const ValueKey('sponsor-active-bonus'),
                style: TextStyle(fontSize: 9, color: AppColors.accent, height: 1.2),
              ),
            ],
          ],
        ),
      );
    }
    final offers = SponsorEngine.offers(data, career);
    if (offers.isEmpty) {
      return Text(ArbStrings.ui_197, style: TextStyle(fontSize: 10, color: AppColors.textMuted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final offer in offers)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          offer.name,
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          ArbStrings.ui_961((formatEuro(offer.annualEur)), (offer.seasons), (formatEuro(offer.signingBonusEur))),
                          style: TextStyle(fontSize: 9, color: AppColors.textMuted, height: 1.2),
                        ),
                        if (offer.bonusEur > 0 && offer.bonusTargetPosition > 0)
                          Text(
                            ArbStrings.sponsorBonus(formatEuro(offer.bonusEur), '${offer.bonusTargetPosition}'),
                            style: TextStyle(fontSize: 8.5, color: AppColors.accent, height: 1.2),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    height: 28,
                    child: OutlinedButton(
                      key: ValueKey('sponsor-accept-${offer.seasons}'),
                      onPressed: () async {
                        final result = SponsorEngine.accept(
                          data: data,
                          state: career,
                          offerId: offer.id,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(result.message)));
                        }
                        await onChanged?.call();
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(ArbStrings.ui_198, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFacilityRow(BuildContext context, FacilityType type) {
    final info = FacilitiesEngine.info(career, type);
    final canAfford = (_clubState?.balanceEur ?? 0) >= info.nextCostEur;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ArbStrings.ui_962((type.label), (info.level), (info.maxLevel)),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    info.effectSummary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              height: 30,
              child: FilledButton(
                key: ValueKey('facility-upgrade-${type.key}'),
                onPressed: info.canUpgrade && canAfford
                    ? () async {
                        final result = FacilitiesEngine.upgrade(data: data, state: career, type: type);
                        if (context.mounted) {
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(result.message)));
                        }
                        await onChanged?.call();
                      }
                    : null,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  info.canUpgrade
                      ? (canAfford ? formatEuro(info.nextCostEur) : ArbStrings.financeInsufficientFunds)
                      : ArbStrings.ui_199,
                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLedger(List<FinanceEntry> ledger) {
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_963((ledger.length)), icon: Icons.receipt_long_outlined),
          const SizedBox(height: 5),
          Expanded(
            child: ledger.isEmpty
                ? Center(
                    child: Text(ArbStrings.ui_200, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: ledger.length,
                    separatorBuilder: (_, index) => Divider(height: 8, color: AppColors.border),
                    itemBuilder: (context, index) {
                      final entry = ledger[index];
                      final color = _categoryColor(entry.category);
                      final positive = entry.amountEur > 0;
                      final negative = entry.amountEur < 0;
                      final amountText = positive
                          ? '+${formatEuro(entry.amountEur)}'
                          : (negative ? '-${formatEuro(-entry.amountEur)}' : formatEuro(0));
                      return Row(
                        children: [
                          SizedBox(
                            width: 40,
                            child: Text(
                              _shortDate(entry.date),
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                            ),
                          ),
                          Tooltip(
                            message: _categoryLabel(entry.category),
                            child: Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.only(right: 7),
                              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  entry.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                                ),
                                if (entry.source.isNotEmpty)
                                  Text(
                                    entry.source,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 9.5, color: AppColors.textDim, height: 1.15),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 84,
                            child: Text(
                              amountText,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: positive ? AppColors.accent : (negative ? AppColors.danger : AppColors.textMuted),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  String _shortDate(String iso) {
    final date = DateTime.tryParse(iso);
    if (date == null) return iso;
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    return '$dd.$mm';
  }

  Color _categoryColor(String category) {
    switch (category) {
      case 'transfer':
        return AppColors.accent;
      case 'wages':
        return AppColors.danger;
      case 'operations':
        return AppColors.warning;
      case 'revenue':
        return AppColors.teal;
      case 'prize':
        return AppColors.gold;
      case 'budget':
        return AppColors.info;
      case 'contract':
        return AppColors.warning;
      case 'infrastructure':
        return AppColors.info;
      case 'scouting':
        return AppColors.teal;
      case 'sponsor':
        return AppColors.gold;
      default:
        return AppColors.textMuted;
    }
  }

  String _categoryLabel(String category) {
    switch (category) {
      case 'transfer':
        return ArbStrings.ui_201;
      case 'wages':
        return ArbStrings.ui_202;
      case 'operations':
        return ArbStrings.ledgerOperations;
      case 'revenue':
        return ArbStrings.ui_203;
      case 'prize':
        return ArbStrings.ui_204;
      case 'budget':
        return ArbStrings.ui_205;
      case 'contract':
        return ArbStrings.ui_206;
      case 'infrastructure':
        return ArbStrings.ledgerInfrastructure;
      case 'scouting':
        return ArbStrings.ledgerScouting;
      case 'sponsor':
        return ArbStrings.ledgerSponsor;
      default:
        return category;
    }
  }
}

class _FinanceCard extends StatelessWidget {
  const _FinanceCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
    required this.icon,
  });

  final String title;
  final String value;
  final String subtitle;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: AppColors.textMuted),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color, height: 1.1),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: AppColors.textDim),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
