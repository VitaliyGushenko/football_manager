import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';

class FinanceScreen extends StatelessWidget {
  const FinanceScreen({
    super.key,
    required this.data,
    required this.career,
    this.embedded = false,
  });

  final GameData data;
  final CareerState career;

  /// Встроенный режим: без собственного Scaffold, шапки и кнопки «Назад».
  final bool embedded;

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
    final body = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 4, child: _buildBudgets(clubState, wageBill, wageBudget, wageRoom, squadSize, squadValue)),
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
                    tooltip: 'Назад',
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
                        const Text('Финансы', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05)),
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
    ClubState? clubState,
    int wageBill,
    int wageBudget,
    int wageRoom,
    int squadSize,
    int squadValue,
  ) {
    final utilization = wageBudget <= 0 ? 0.0 : (wageBill / wageBudget).clamp(0.0, 1.0);
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Бюджеты', icon: Icons.account_balance_wallet_outlined),
            const SizedBox(height: 6),
            _FinanceCard(
              title: 'Баланс клуба',
              value: formatEuro(clubState?.balanceEur ?? 0),
              subtitle: 'Свободные средства клуба',
              color: AppColors.accent,
              icon: Icons.account_balance_outlined,
            ),
            const SizedBox(height: 6),
            _FinanceCard(
              title: 'Трансферный бюджет',
              value: formatEuro(clubState?.transferBudgetEur ?? 0),
              subtitle: 'Доступно на покупку игроков',
              color: AppColors.teal,
              icon: Icons.swap_horiz_rounded,
            ),
            const SizedBox(height: 6),
            _FinanceCard(
              title: 'Зарплатная ведомость',
              value: '${formatEuro(wageBill)}/нед',
              subtitle: 'Бюджет ${formatEuro(wageBudget)}/нед · свободно ${formatEuro(wageRoom)}/нед',
              color: AppColors.warning,
              icon: Icons.payments_outlined,
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: utilization,
                minHeight: 7,
                backgroundColor: AppColors.surfaceHigher,
                color: utilization > 0.95 ? AppColors.danger : AppColors.warning,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                MetricPill(label: 'Игроков', value: '$squadSize'),
                MetricPill(label: 'Стоимость состава', value: formatEuro(squadValue)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Доходы: ТВ, спонсоры и коммерция. Расходы: зарплаты (ежемесячно), трансферы и компенсации. '
              'В конце сезона клуб получает призовые и бюджет на новый сезон.',
              style: TextStyle(fontSize: 10, color: AppColors.textDim, height: 1.3),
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
          SectionTitle('Леджер операций · ${ledger.length}', icon: Icons.receipt_long_outlined),
          const SizedBox(height: 5),
          Expanded(
            child: ledger.isEmpty
                ? Center(
                    child: Text('Операций пока нет', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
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
                            child: Text(
                              entry.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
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
      case 'revenue':
        return AppColors.teal;
      case 'prize':
        return AppColors.gold;
      case 'budget':
        return AppColors.info;
      case 'contract':
        return AppColors.warning;
      default:
        return AppColors.textMuted;
    }
  }

  String _categoryLabel(String category) {
    switch (category) {
      case 'transfer':
        return 'Трансферы';
      case 'wages':
        return 'Зарплаты';
      case 'revenue':
        return 'Доходы';
      case 'prize':
        return 'Призовые';
      case 'budget':
        return 'Бюджет';
      case 'contract':
        return 'Контракты';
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
