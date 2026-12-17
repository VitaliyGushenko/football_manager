import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../board/board_screen.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../tactics/tactics_screen.dart';
import '../training/training_screen.dart';
import '../transfers/transfers_screen.dart';
import '../world/world_widgets.dart';

/// «Штаб помощников»: сводка объяснений по составу и трансферам, тактике,
/// тренировкам, финансам и совету директоров с действиями в один клик.
class AdvisorScreen extends StatefulWidget {
  const AdvisorScreen({
    super.key,
    required this.data,
    required this.career,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final Future<void> Function()? onChanged;

  @override
  State<AdvisorScreen> createState() => _AdvisorScreenState();
}

class _AdvisorScreenState extends State<AdvisorScreen> {
  Future<void> _refresh() async {
    final callback = widget.onChanged;
    if (callback != null) await callback();
    if (mounted) setState(() {});
  }

  Future<void> _openTransfers(int tab) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TransfersScreen(
          data: widget.data,
          career: widget.career,
          onChanged: widget.onChanged,
          initialTab: tab,
        ),
      ),
    );
    if (!mounted) return;
    await _refresh();
  }

  Future<void> _openTactics() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TacticsScreen(data: widget.data, career: widget.career),
      ),
    );
    if (!mounted) return;
    if (changed == true) await _refresh();
  }

  Future<void> _openTraining() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TrainingScreen(data: widget.data, career: widget.career),
      ),
    );
    if (!mounted) return;
    if (changed == true) await _refresh();
  }

  Future<void> _openBoard() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BoardScreen(data: widget.data, career: widget.career),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _applySuggestion(TacticSuggestion suggestion) async {
    widget.career.applyTacticalPlan(suggestion.plan);
    await _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Тактика обновлена: ${suggestion.title}')));
  }

  Future<void> _applyTraining(TrainingAdvice advice) async {
    widget.career.trainingFocus = advice.focusKey;
    await _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Фокус тренировок: ${TrainingEngine.focusLabel(advice.focusKey)}')));
  }

  Widget _action(String label, VoidCallback onTap, {Key? key, IconData? icon}) {
    return OutlinedButton.icon(
      key: key,
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.accent,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(0, 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
      ),
      icon: Icon(icon ?? Icons.arrow_forward_rounded, size: 14),
      label: Text(label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final career = widget.career;
    final club = data.clubById(career.clubId);
    final profile = SquadProfile.build(data, career, career.clubId);
    final sell = TransferAdvisor.sellCandidates(data, career, limit: 4);
    final tactics = TacticsAdvisor.report(data, career);
    final forecast = BoardAdvisor.forecast(data, career);
    return Scaffold(
      key: const ValueKey('advisor-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WorldHeader(
                title: 'Штаб помощников',
                subtitle: '${club?.name ?? ''} · ${career.season} · доверие совета ${career.boardConfidence}%',
                icon: Icons.support_agent_rounded,
                iconColor: AppColors.teal,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 5,
                      child: SingleChildScrollView(
                        padding: EdgeInsets.zero,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildSquadCard(profile),
                            const SizedBox(height: 8),
                            _buildSellCard(sell),
                            const SizedBox(height: 8),
                            _buildTrainingCard(tactics.trainingAdvice),
                            const SizedBox(height: 8),
                            _buildBoardCard(forecast),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 5,
                      child: SingleChildScrollView(
                        padding: EdgeInsets.zero,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildTacticsCard(tactics),
                            const SizedBox(height: 8),
                            _buildMatchesCard(tactics),
                          ],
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

  Widget _buildSquadCard(SquadProfile profile) {
    return ExplainCard(
      title: 'Состав и потребности',
      icon: Icons.groups_2_outlined,
      evidence: [
        'Уровень команды ${profile.teamLevel.round()}, игроков в заявке ${profile.squadSize}, '
            'трансферный бюджет ${formatEuro(profile.transferBudgetEur)}.',
        'Свободно в зарплатном бюджете ${formatEuro(profile.wageRoomEur)}/нед '
            '(ведомость ${formatEuro(profile.wageBillEur)} из ${formatEuro(profile.wageBudgetEurPerWeek)}).',
        if (profile.needs.isEmpty)
          'Позиции укомплектованы — явных дефицитов нет.'
        else
          ...profile.needs.take(3).map((need) => need.reason),
      ],
      conclusion: 'Скауты и клубы ИИ считают потребности состава по этой же модели.',
      actions: [
        _action(
          'Рекомендации скаутов',
          () => _openTransfers(4),
          key: const ValueKey('advisor-open-recommendations'),
          icon: Icons.travel_explore_rounded,
        ),
        _action(
          'Рынок',
          () => _openTransfers(0),
          icon: Icons.public_rounded,
        ),
      ],
    );
  }

  Widget _buildSellCard(List<SellCandidate> sell) {
    return ExplainCard(
      title: 'Кого продать или отдать в аренду',
      icon: Icons.sell_outlined,
      color: AppColors.warning,
      evidence: [
        if (sell.isEmpty)
          'Явных кандидатов на выход нет: состав сбалансирован по глубине, возрасту и зарплатам.'
        else
          ...sell.map(
            (candidate) => '${candidate.name} (${TransferAdvisor.slotLabel(candidate.slot)}): '
                '${candidate.reason}. Совет: ${candidate.suggestion}.',
          ),
      ],
      conclusion: 'Список учитывает глубину позиции, возраст, зарплату и игровое время.',
      actions: [
        _action(
          'Мои игроки',
          () => _openTransfers(1),
          key: const ValueKey('advisor-open-squad'),
          icon: Icons.groups_2_rounded,
        ),
      ],
    );
  }

  Widget _buildTrainingCard(TrainingAdvice advice) {
    final current = widget.career.trainingFocus;
    return ExplainCard(
      title: 'Тренировки',
      icon: Icons.fitness_center_rounded,
      color: AppColors.info,
      evidence: [
        'Совет: ${TrainingEngine.focusLabel(advice.focusKey)} — ${advice.reason}',
        'Текущий фокус: ${TrainingEngine.focusLabel(current)}.',
      ],
      actions: [
        _action(
          'Открыть тренировки',
          _openTraining,
          key: const ValueKey('advisor-open-training'),
          icon: Icons.tune_rounded,
        ),
        if (advice.focusKey != current)
          _action(
            'Включить «${TrainingEngine.focusLabel(advice.focusKey)}»',
            () => _applyTraining(advice),
            key: const ValueKey('advisor-apply-training'),
            icon: Icons.check_rounded,
          ),
      ],
    );
  }

  Widget _buildBoardCard(BoardBudgetForecast forecast) {
    final career = widget.career;
    final events = career.boardConfidenceLog.reversed.take(2).toList();
    return ExplainCard(
      title: 'Совет директоров и финансы',
      icon: Icons.gavel_rounded,
      color: AppColors.gold,
      evidence: [
        'Доверие совета: ${career.boardConfidence}%. Цель: ${career.objectiveText.toLowerCase()} '
            '(не ниже ${career.objectiveTarget}-го места).',
        for (final event in events)
          '${event.date}: ${event.delta > 0 ? '+' : ''}${event.delta}% — ${event.reason}',
        'Прогноз: через 3 месяца баланс ${formatEuro(forecast.balanceAfter3MonthsEur)} '
            '(${forecast.monthlyNetEur >= 0 ? '+' : ''}${formatEuro(forecast.monthlyNetEur)}/мес).',
        for (final warning in forecast.warnings.take(2)) warning,
      ],
      actions: [
        _action(
          'Открыть совет',
          _openBoard,
          key: const ValueKey('advisor-open-board'),
          icon: Icons.account_balance_outlined,
        ),
      ],
    );
  }

  Widget _buildTacticsCard(TacticsReport tactics) {
    final suggestions = tactics.suggestions;
    return ExplainCard(
      title: 'Тактика: ${tactics.planLabel}',
      icon: Icons.dashboard_customize_outlined,
      evidence: [
        'Оценка против ${tactics.opponentName}'
            '${tactics.againstNextOpponent ? ' (ближайший матч)' : ' (типичный соперник лиги)'}.',
        'Прогноз модели: xG ${formatMetricNumber(tactics.userXg)} — ${formatMetricNumber(tactics.opponentXg)}, '
            'владение ${(tactics.possession * 100).round()}%, победа ${(tactics.winProbability * 100).round()}%.',
        for (final strength in tactics.strengths.take(2)) 'Сильно: $strength',
        for (final weakness in tactics.weaknesses.take(2)) 'Слабо: $weakness',
        for (final warning in tactics.fitWarnings.take(3)) warning,
        for (var i = 0; i < suggestions.take(2).length; i++)
          'Вариант ${i + 1}: ${suggestions[i].title} — ${suggestions[i].expectedEffect} ${suggestions[i].risk}',
      ],
      conclusion: suggestions.isEmpty
          ? 'Модель не нашла заметных улучшений — план сбалансирован.'
          : 'Варианты ниже проверены тактической моделью: xG, владение и риски пересчитаны.',
      actions: [
        _action(
          'Открыть тактику',
          _openTactics,
          key: const ValueKey('advisor-open-tactics'),
          icon: Icons.dashboard_customize_outlined,
        ),
        for (var i = 0; i < suggestions.take(2).length; i++)
          _action(
            'Применить вариант ${i + 1}',
            () => _applySuggestion(suggestions[i]),
            key: ValueKey('advisor-apply-suggestion-$i'),
            icon: Icons.check_rounded,
          ),
      ],
    );
  }

  Widget _buildMatchesCard(TacticsReport tactics) {
    return ExplainCard(
      title: 'Последние матчи и уроки',
      icon: Icons.history_rounded,
      evidence: tactics.recentTrends.isEmpty
          ? const ['Данных по матчам пока нет.']
          : [
              for (final trend in tactics.recentTrends.take(6)) trend,
            ],
    );
  }
}
