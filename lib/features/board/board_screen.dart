import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart' hide TableRow;

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';

class BoardScreen extends StatelessWidget {
  const BoardScreen({super.key, required this.data, required this.career});

  final GameData data;
  final CareerState career;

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
                      side: const BorderSide(color: AppColors.border),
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
                        const Text('Совет директоров', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05)),
                        Text(
                          '${club?.name ?? ''} · ${league?.name ?? ''} · ${career.season}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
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
                              const SectionTitle('Цель сезона', icon: Icons.flag_outlined),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  color: AppColors.accent.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      career.objectiveText.isEmpty ? 'Цель не назначена' : career.objectiveText,
                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.accent, height: 1.15),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Итоговое место — не ниже ${career.objectiveTarget}-го.',
                                      style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: MetricPill(
                                      label: 'Место сейчас',
                                      value: played == 0 || position == 0 ? '—' : '$position-е',
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(child: MetricPill(label: 'Матчей сыграно', value: '$played')),
                                  const SizedBox(width: 6),
                                  Expanded(child: MetricPill(label: 'Цель', value: 'Топ-${career.objectiveTarget}')),
                                  const SizedBox(width: 6),
                                  Expanded(child: MetricPill(label: 'Репутация', value: '${career.coachReputation}')),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SectionTitle('Доверие совета · $confidence%', icon: Icons.favorite_outline_rounded),
                              const SizedBox(height: 6),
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
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _confidenceColor(confidence)),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'В конце сезона совет оценивает итоговое место относительно цели. '
                                'Выполнение цели повышает доверие и приносит бонус к трансферному бюджету. '
                                'Невыполнение цели снижает доверие; при низком доверии, провале сезона или вылете '
                                'тренер может быть уволен.',
                                style: TextStyle(fontSize: 10.5, color: AppColors.textDim, height: 1.35),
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
                              const SectionTitle('Финансы и доверие', icon: Icons.account_balance_outlined),
                              const SizedBox(height: 6),
                              _FinanceLine(
                                label: 'Баланс клуба',
                                value: formatEuro(balance),
                                color: balance < 0 ? AppColors.danger : AppColors.teal,
                              ),
                              _FinanceLine(
                                label: 'Зарплатная ведомость',
                                value: '${formatEuro(wages)}/нед',
                                color: overBudget ? AppColors.danger : AppColors.warning,
                              ),
                              _FinanceLine(
                                label: 'Зарплатный бюджет',
                                value: '${formatEuro(wageBudget)}/нед',
                                color: AppColors.text,
                              ),
                              _FinanceLine(
                                label: 'Трансферный бюджет',
                                value: formatEuro(clubState?.transferBudgetEur ?? 0),
                                color: AppColors.accent,
                              ),
                              const SizedBox(height: 8),
                              if (overBudget)
                                const _BoardNote(
                                  color: AppColors.danger,
                                  text: 'Зарплатная ведомость превышает бюджет — совет недоволен расточительностью.',
                                ),
                              if (balance < 0)
                                const _BoardNote(
                                  color: AppColors.danger,
                                  text: 'Отрицательный баланс клуба снижает доверие совета директоров.',
                                ),
                              if (!overBudget && balance >= 0)
                                const _BoardNote(
                                  color: AppColors.teal,
                                  text: 'Финансы под контролем: бюджет соблюдается, баланс положительный.',
                                ),
                              const SizedBox(height: 8),
                              const SectionTitle('Как меняется доверие', icon: Icons.insights_outlined),
                              const SizedBox(height: 4),
                              const _Bullet(text: 'Победа в матче: +2…+3, ничья: 0, поражение: −2…−3.'),
                              const _Bullet(text: 'Еженедельный обзор: позиция в таблице относительно цели.'),
                              const _Bullet(text: 'Финансы: отрицательный баланс или превышение зарплатного бюджета — минус.'),
                              const _Bullet(text: 'Итоги сезона: выполнение цели +8…+10, провал — снижение доверия.'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
    if (value >= 80) return 'Полная поддержка совета';
    if (value >= 60) return 'Совет доверяет тренеру';
    if (value >= 40) return 'Под пристальным вниманием';
    if (value >= 21) return 'На грани увольнения';
    return 'Критическое недоверие';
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
              style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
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
            decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.accent),
          ),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3)),
          ),
        ],
      ),
    );
  }
}
