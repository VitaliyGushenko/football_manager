import 'dart:convert';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Результат выхода с экрана анализа: план на ближайший матч и факт изменения карьеры.
class PreMatchAnalysisResult {
  const PreMatchAnalysisResult({this.matchPlan, this.careerChanged = false});

  final TacticalPlan? matchPlan;
  final bool careerChanged;
}

Future<PreMatchAnalysisResult?> showPreMatchAnalysisScreen(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required Fixture fixture,
}) {
  return Navigator.of(context).push<PreMatchAnalysisResult>(
    MaterialPageRoute<PreMatchAnalysisResult>(
      builder: (_) => PreMatchAnalysisScreen(data: data, career: career, fixture: fixture),
    ),
  );
}

class PreMatchAnalysisScreen extends StatefulWidget {
  const PreMatchAnalysisScreen({super.key, required this.data, required this.career, required this.fixture});

  final GameData data;
  final CareerState career;
  final Fixture fixture;

  @override
  State<PreMatchAnalysisScreen> createState() => _PreMatchAnalysisScreenState();
}

class _PreMatchAnalysisScreenState extends State<PreMatchAnalysisScreen> {
  late final TacticalPlan _initialPlan;
  late TacticalPlan _currentPlan;
  late PreMatchAnalysis _analysis;
  int _tab = 0; // 0 — обзор, 1 — дуэли, 2 — план
  bool _careerChanged = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _initialPlan = widget.career.tacticalPlan;
    _currentPlan = _initialPlan;
    _analysis = _analyze(_currentPlan);
  }

  PreMatchAnalysis _analyze(TacticalPlan plan) => PreMatchAnalyzer.analyze(
        data: widget.data,
        state: widget.career,
        fixture: widget.fixture,
        userPlan: plan,
      );

  bool _samePlan(TacticalPlan a, TacticalPlan b) => jsonEncode(a.toJson()) == jsonEncode(b.toJson());

  bool get _planDirty => !_samePlan(_currentPlan, _initialPlan);

  void _applyRecommendation(PlanRecommendation recommendation) {
    setState(() {
      _currentPlan = recommendation.plan;
      _analysis = _analyze(_currentPlan);
      _message = 'План обновлён: ${recommendation.title}';
      _tab = 2;
    });
  }

  void _resetPlan() {
    setState(() {
      _currentPlan = _initialPlan;
      _analysis = _analyze(_currentPlan);
      _message = 'План возвращён к исходной тактике.';
      _tab = 0;
    });
  }

  void _saveToCareer() {
    widget.career.applyTacticalPlan(_currentPlan);
    setState(() {
      _careerChanged = true;
      _message = 'Тактика сохранена в карьеру.';
    });
  }

  void _finish() {
    final matchPlan = _planDirty ? _currentPlan : null;
    Navigator.of(context).pop(PreMatchAnalysisResult(matchPlan: matchPlan, careerChanged: _careerChanged));
  }

  Club? get _userClub => widget.data.clubById(_analysis.userClubId);
  Club? get _opponentClub => widget.data.clubById(_analysis.opponentClubId);

  @override
  Widget build(BuildContext context) {
    final user = _userClub;
    final opponent = _opponentClub;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(user, opponent),
                const SizedBox(height: 5),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 41, child: _buildLeftColumn()),
                      const SizedBox(width: 7),
                      Expanded(flex: 59, child: _buildRightPanel()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(Club? user, Club? opponent) {
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          _headerIcon(Icons.arrow_back_rounded, 'Назад', _finish),
          const SizedBox(width: 7),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Анализ соперника', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, height: 1.05)),
              Text(
                '${user?.shortName ?? ''} — ${opponent?.shortName ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.1),
              ),
            ],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _message == null
                ? const SizedBox.shrink()
                : Text(
                    _message!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 8.8, fontWeight: FontWeight.w700, color: AppColors.accent, height: 1.15),
                  ),
          ),
          const SizedBox(width: 5),
          if (_planDirty)
            Tooltip(
              message: 'Вернуть исходный план',
              child: InkWell(
                onTap: _resetPlan,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Icon(Icons.undo_rounded, size: 16, color: AppColors.textMuted),
                ),
              ),
            ),
          if (_planDirty) const SizedBox(width: 5),
          SizedBox(
            height: 30,
            child: OutlinedButton.icon(
              key: const ValueKey('save-prematch-tactics'),
              onPressed: _planDirty ? _saveToCareer : null,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.save_outlined, size: 14),
              label: const Text('В тактику', style: TextStyle(fontSize: 10.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerIcon(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 17, color: AppColors.text),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Левая колонка: ожидаемая картина и коридоры
  // ---------------------------------------------------------------------------

  Widget _buildLeftColumn() {
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildExpectedCard(),
          const SizedBox(height: 6),
          _buildCorridorCard(),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  Widget _cardTitle(String text) => Text(
        text,
        style: const TextStyle(fontSize: 8.3, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.textMuted),
      );

  Widget _buildExpectedCard() {
    final analysis = _analysis;
    final user = _userClub;
    final opponent = _opponentClub;
    final userExp = analysis.userExpected;
    final oppExp = analysis.opponentExpected;
    final win = analysis.userWinProbability;
    final draw = analysis.drawProbability;
    final loss = analysis.opponentWinProbability;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardTitle('ОЖИДАЕМАЯ КАРТИНА'),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: _xgBlock(
                  label: user?.shortName ?? 'Мы',
                  value: _n(userExp.xg),
                  color: AppColors.accent,
                  alignEnd: false,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text('xG', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.textDim)),
              ),
              Expanded(
                child: _xgBlock(
                  label: opponent?.shortName ?? 'Соперник',
                  value: _n(oppExp.xg),
                  color: AppColors.warning,
                  alignEnd: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 7,
              child: Row(
                children: [
                  Expanded(flex: (win * 1000).round().clamp(1, 1000), child: Container(color: AppColors.accent)),
                  if (draw > 0.001)
                    Expanded(flex: (draw * 1000).round().clamp(1, 1000), child: Container(color: AppColors.textDim)),
                  Expanded(flex: (loss * 1000).round().clamp(1, 1000), child: Container(color: AppColors.warning.withValues(alpha: 0.85))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Expanded(child: Text('Победа ${_pct(win)}', style: const TextStyle(fontSize: 8.2, color: AppColors.accent, fontWeight: FontWeight.w700))),
              Text('Ничья ${_pct(draw)}', style: const TextStyle(fontSize: 8.2, color: AppColors.textMuted)),
              Expanded(
                child: Text('Поражение ${_pct(loss)}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 8.2, color: AppColors.warning, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _metricRow('Владение', _pct(userExp.possession), _pct(oppExp.possession)),
          _metricRow('Удары', _n(userExp.shots, 1), _n(oppExp.shots, 1)),
          _metricRow('Входы в финальную треть', _n(userExp.finalThirdEntries, 1), _n(oppExp.finalThirdEntries, 1)),
          const SizedBox(height: 3),
          Text(
            'Прогноз вероятностный: ротация состава соперника может его сдвинуть (уверенность в составе ${_pct(analysis.lineupConfidence)}).',
            style: const TextStyle(fontSize: 7.9, color: AppColors.textDim, height: 1.2),
          ),
        ],
      ),
    );
  }

  Widget _xgBlock({required String label, required String value, required Color color, required bool alignEnd}) {
    return Column(
      crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 8.5, color: AppColors.textMuted, fontWeight: FontWeight.w700),
        ),
        Text(value, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: color, height: 1.0)),
      ],
    );
  }

  Widget _metricRow(String label, String left, String right) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(left, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900)),
          ),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 8.6, color: AppColors.textMuted),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              right,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCorridorCard() {
    final analysis = _analysis;
    final userProfile = analysis.userProfile;
    final oppProfile = analysis.opponentProfile;
    const labels = ['Левый', 'Центр', 'Правый'];
    final shares = analysis.userExpected.corridorShares;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardTitle('СХЕМА ПРОТИВ СХЕМЫ'),
          const SizedBox(height: 4),
          Text(
            '${analysis.userResolved.formation} · ${_setupShort(_currentPlan)}  vs  ${analysis.opponentResolved.formation}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9.3, fontWeight: FontWeight.w800, color: AppColors.text),
          ),
          const SizedBox(height: 1),
          Text(
            'Соперник: ${analysis.opponentSetupLabel}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 8.3, color: AppColors.textMuted),
          ),
          const SizedBox(height: 5),
          for (var c = 0; c < 3; c++) _corridorRow(c, labels[c], shares[c], userProfile.attackByChannel[c], oppProfile.defenseByChannel[c]),
          const SizedBox(height: 3),
          const Text(
            'Число справа — перевес нашей атаки над их обороной в коридоре (в пунктах рейтинга).',
            style: TextStyle(fontSize: 7.9, color: AppColors.textDim, height: 1.2),
          ),
        ],
      ),
    );
  }

  String _setupShort(TacticalPlan plan) {
    final mentality = switch (plan.mentality) {
      'defensive' => 'оборона',
      'cautious' => 'осторожно',
      'positive' => 'позитивно',
      'attacking' => 'атака',
      _ => 'баланс',
    };
    return mentality;
  }

  Widget _corridorRow(int index, String label, double share, double ourAttack, double theirDefense) {
    final edge = ourAttack - theirDefense;
    final color = edge >= 1.5 ? AppColors.accent : (edge <= -1.5 ? AppColors.danger : AppColors.textMuted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(width: 42, child: Text(label, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700))),
          SizedBox(
            width: 54,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (share).clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: AppColors.surfaceHigh,
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.teal.withValues(alpha: 0.8)),
              ),
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 28,
            child: Text('${(share * 100).round()}%', style: const TextStyle(fontSize: 8, color: AppColors.textMuted)),
          ),
          const Spacer(),
          Text(
            '${_n(ourAttack, 0)} / ${_n(theirDefense, 0)}',
            style: const TextStyle(fontSize: 8.4, color: AppColors.textDim),
          ),
          const SizedBox(width: 5),
          Container(
            width: 34,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 1.5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: color.withValues(alpha: 0.4)),
            ),
            child: Text(
              _signed(edge, digits: 0),
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: color),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Правая панель: вкладки
  // ---------------------------------------------------------------------------

  Widget _buildRightPanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _tabButton('Обзор', 0, _analysis.findings.length),
              const SizedBox(width: 5),
              _tabButton('Дуэли', 1, _analysis.duels.length),
              const SizedBox(width: 5),
              _tabButton('План', 2, _analysis.recommendations.length),
            ],
          ),
          const SizedBox(height: 5),
          Expanded(
            child: switch (_tab) {
              0 => _buildFindingsTab(),
              1 => _buildDuelsTab(),
              _ => _buildPlanTab(),
            },
          ),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index, int count) {
    final selected = _tab == index;
    return Expanded(
      child: InkWell(
        key: ValueKey('prematch-tab-$index'),
        onTap: () => setState(() => _tab = index),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 25,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border),
          ),
          child: Text(
            '$label · $count',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
              color: selected ? AppColors.accent : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFindingsTab() {
    final findings = _analysis.findings;
    if (findings.isEmpty) {
      return const Center(
        child: Text('Явных закономерностей модель не нашла.', style: TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: findings.length,
      itemBuilder: (context, index) => _findingCard(findings[index]),
    );
  }

  Widget _findingCard(AnalysisFinding finding) {
    final (icon, color, label) = switch (finding.kind) {
      FindingKind.strength => (Icons.trending_up_rounded, AppColors.accent, 'СИЛЬНАЯ СТОРОНА'),
      FindingKind.weakness => (Icons.trending_down_rounded, AppColors.danger, 'СЛАБОЕ МЕСТО'),
      FindingKind.neutral => (Icons.remove_rounded, AppColors.textMuted, 'НЕЙТРАЛЬНО'),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        finding.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.3, fontWeight: FontWeight.w800, color: color == AppColors.textMuted ? AppColors.text : color),
                      ),
                    ),
                    Text(label, style: TextStyle(fontSize: 6.8, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: color)),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  finding.evidence,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 8.4, fontWeight: FontWeight.w700, color: AppColors.textMuted, height: 1.18),
                ),
                const SizedBox(height: 2),
                Text(
                  finding.detail,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9.2, color: AppColors.text, height: 1.22),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDuelsTab() {
    final duels = _analysis.duels;
    if (duels.isEmpty) {
      return const Center(
        child: Text('Ключевых дуэлей модель не выделила.', style: TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: duels.length,
      itemBuilder: (context, index) {
        final duel = duels[index];
        final color = duel.edge >= 2.5 ? AppColors.accent : (duel.edge <= -2.5 ? AppColors.danger : AppColors.warning);
        return Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: color.withValues(alpha: 0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${duel.userPlayerName} (${positionLabel(duel.userSlot)})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.2, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text('vs', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: AppColors.textDim)),
                  ),
                  Expanded(
                    child: Text(
                      '${duel.opponentPlayerName} (${positionLabel(duel.opponentSlot)})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 10.2, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Наша атака ${_n(duel.userRating, 0)} · их оборона ${_n(duel.opponentRating, 0)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 8.5, color: AppColors.textMuted),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '${duel.verdict} · ${_signed(duel.edge, digits: 1)}',
                      style: TextStyle(fontSize: 8.3, fontWeight: FontWeight.w800, color: color),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPlanTab() {
    final recs = _analysis.recommendations;
    final baseDiff = _analysis.userExpected.xg - _analysis.opponentExpected.xg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'ТЕКУЩАЯ РАЗНИЦА xG: ${_signed(baseDiff, digits: 2)} · ПЛАН НА МАТЧ ${_planDirty ? 'ИЗМЕНЁН' : 'БАЗОВЫЙ'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 8.2,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: _planDirty ? AppColors.accent : AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: recs.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Модель не видит изменений, которые дали бы устойчивый выигрыш относительно текущего плана. Это нормально: план уже близок к оптимальному под этого соперника.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.3),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: recs.length,
                  itemBuilder: (context, index) => _recommendationCard(recs[index]),
                ),
        ),
      ],
    );
  }

  Widget _recommendationCard(PlanRecommendation rec) {
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  rec.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.3, fontWeight: FontWeight.w900),
                ),
              ),
              _badge('риск: ${rec.riskLabel}', rec.risk <= 0.2 ? AppColors.accent : (rec.risk <= 0.55 ? AppColors.warning : AppColors.danger)),
              const SizedBox(width: 3),
              _badge('уверенность: ${rec.confidenceLabel}', AppColors.teal),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            rec.rationale,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 8.9, color: AppColors.textMuted, height: 1.2),
          ),
          const SizedBox(height: 3),
          Text(
            'Δ разницы xG ${_signed(rec.deltaXgDiff, digits: 2)} · наш xG ${_signed(rec.deltaUserXg, digits: 2)} · их xG ${_signed(rec.deltaOpponentXg, digits: 2)} · владение ${_signed(rec.deltaPossession * 100, digits: 1)}%',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 8.4, fontWeight: FontWeight.w700, color: AppColors.accent),
          ),
          const SizedBox(height: 3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  rec.changes.join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 8.5, color: AppColors.text, fontWeight: FontWeight.w600, height: 1.18),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                height: 26,
                child: FilledButton(
                  key: ValueKey('apply-${rec.id}'),
                  onPressed: () => _applyRecommendation(rec),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 26),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Применить', style: TextStyle(fontSize: 10)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(text, style: TextStyle(fontSize: 7.3, fontWeight: FontWeight.w800, color: color)),
    );
  }
}

String _n(double value, [int digits = 2]) => value.toStringAsFixed(digits).replaceAll('.', ',');

String _pct(double probability) => '${(probability * 100).round()}%';

String _signed(double value, {int digits = 1}) =>
    '${value >= 0 ? '+' : '−'}${value.abs().toStringAsFixed(digits).replaceAll('.', ',')}';
