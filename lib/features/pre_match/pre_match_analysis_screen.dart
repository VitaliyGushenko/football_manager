import 'dart:convert';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/charts.dart';
import '../common/widgets.dart';
import '../tactics/tactics_screen.dart';

import '../../l10n/arb_consts.dart';
/// Результат выхода с экрана подготовки: план на ближайший матч, факт
/// изменения карьеры и команда «Начать матч».
class PreMatchAnalysisResult {
  const PreMatchAnalysisResult({
    this.matchPlan,
    this.careerChanged = false,
    this.startMatch = false,
    this.planModified = false,
  });

  final TacticalPlan? matchPlan;
  final bool careerChanged;
  final bool startMatch;

  /// Отличается ли итоговый план на матч от исходного плана карьеры.
  final bool planModified;
}

Future<PreMatchAnalysisResult?> showPreMatchAnalysisScreen(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required Fixture fixture,
  TacticalPlan? initialPlan,
  TacticalPlan? originalPlan,
}) {
  return Navigator.of(context).push<PreMatchAnalysisResult>(
    MaterialPageRoute<PreMatchAnalysisResult>(
      builder: (_) => PreMatchAnalysisScreen(
        data: data,
        career: career,
        fixture: fixture,
        initialPlan: initialPlan,
        originalPlan: originalPlan,
      ),
    ),
  );
}

class PreMatchAnalysisScreen extends StatefulWidget {
  const PreMatchAnalysisScreen({
    super.key,
    required this.data,
    required this.career,
    required this.fixture,
    this.initialPlan,
    this.originalPlan,
  });

  final GameData data;
  final CareerState career;
  final Fixture fixture;

  /// Текущий план на матч при повторном входе в подготовку.
  final TacticalPlan? initialPlan;

  /// Исходный план карьеры для кнопки «Вернуть исходный».
  final TacticalPlan? originalPlan;

  @override
  State<PreMatchAnalysisScreen> createState() => _PreMatchAnalysisScreenState();
}

class _PreMatchAnalysisScreenState extends State<PreMatchAnalysisScreen> {
  late TacticalPlan _initialPlan;
  late TacticalPlan _currentPlan;
  PreMatchAnalysis? _analysis;
  Object? _error;
  int _tab = 0; // 0 — план на матч, 1 — почему, 2 — состав соперника
  bool _careerChanged = false;
  bool _saveToCareer = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _initialPlan = widget.originalPlan ?? widget.initialPlan ?? widget.career.tacticalPlan;
    _currentPlan = widget.initialPlan ?? _initialPlan;
    _rebuild();
  }

  void _rebuild() {
    try {
      _analysis = PreMatchAnalyzer.analyze(
        data: widget.data,
        state: widget.career,
        fixture: widget.fixture,
        userPlan: _currentPlan,
      );
      _error = null;
    } catch (error) {
      _analysis = null;
      _error = error;
    }
  }

  bool _samePlan(TacticalPlan a, TacticalPlan b) => jsonEncode(a.toJson()) == jsonEncode(b.toJson());

  bool get _planDirty => !_samePlan(_currentPlan, _initialPlan);

  String get _setupShort => ArbStrings.ui_1022((mentalityLabelsRu[_currentPlan.mentality]?.toLowerCase() ?? _currentPlan.mentality), (pressingLabelsRu[_currentPlan.pressing.clamp(0, 2)].toLowerCase()));

  void _applyRecommendation(PlanRecommendation recommendation) {
    setState(() {
      _currentPlan = recommendation.plan;
      _rebuild();
      _message = ArbStrings.ui_1023((recommendation.title));
      if (_saveToCareer) {
        widget.career.applyTacticalPlan(_currentPlan);
        _careerChanged = true;
      }
    });
  }

  void _resetPlan() {
    setState(() {
      _currentPlan = _initialPlan;
      _rebuild();
      if (_saveToCareer) {
        widget.career.applyTacticalPlan(_currentPlan);
        _careerChanged = true;
      }
      _message = ArbStrings.ui_444;
      _tab = 0;
    });
  }

  void _saveToCareerSelected() {
    setState(() {
      _saveToCareer = true;
      widget.career.applyTacticalPlan(_currentPlan);
      _careerChanged = true;
      _message = ArbStrings.ui_445;
    });
  }

  void _matchOnlySelected() {
    setState(() {
      _saveToCareer = false;
      _message = ArbStrings.ui_446;
    });
  }

  Future<void> _editTactics() async {
    final plan = await Navigator.of(context).push<TacticalPlan>(
      MaterialPageRoute<TacticalPlan>(
        builder: (_) => TacticsScreen(
          data: widget.data,
          career: widget.career,
          initialPlan: _currentPlan,
          editDraft: true,
          onSaved: () async {
            if (mounted) setState(() => _careerChanged = true);
          },
        ),
      ),
    );
    if (!mounted || plan == null) return;
    setState(() {
      _currentPlan = plan;
      _rebuild();
      if (_saveToCareer) {
        widget.career.applyTacticalPlan(_currentPlan);
        _careerChanged = true;
      }
      _message = ArbStrings.ui_447;
    });
  }

  LineupValidationResult _checkLineup(TacticalPlan plan) =>
      ResolvedTacticalPlan.validateUserLineup(
        data: widget.data,
        state: widget.career,
        plan: plan,
      );

  bool get _canStart => _checkLineup(_currentPlan).isValid;

  String _lineupProblemText(LineupValidationResult check) {
    final names = <String>[];
    for (final id in [
      ...check.unavailableStarterIds,
      ...check.unavailableBenchIds,
      ...check.unknownPlayerIds,
    ]) {
      final name = widget.data.playerById(id)?.shortName;
      if (name != null && !names.contains(name)) names.add(name);
    }
    if (names.isNotEmpty) return '${ArbStrings.ui_619} ${names.join(', ')}';
    if (check.benchOverlapsStarters) return ArbStrings.ui_618;
    return ArbStrings.ui_616;
  }

  Future<void> _savePreset() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _PrematchPresetDialog(
        initialName: ArbStrings.ui_1073((widget.career.savedPlans.length + 1)),
      ),
    );
    if (name == null || !mounted) return;
    setState(() {
      widget.career.addSavedPlan(name, _currentPlan);
      _careerChanged = true;
      _message = ArbStrings.ui_1318;
    });
  }

  void _applySavedPreset(SavedTacticalPlan saved) {
    final targetFormation = formationSlots.containsKey(saved.plan.formation)
        ? saved.plan.formation
        : _currentPlan.formation;
    setState(() {
      _currentPlan = saved.plan.copyWith(formation: targetFormation);
      _rebuild();
      if (_saveToCareer) {
        widget.career.applyTacticalPlan(_currentPlan);
        _careerChanged = true;
      }
      _message = ArbStrings.ui_1077((saved.name));
    });
  }

  Future<void> _confirmBack() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(ArbStrings.ui_448, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        content: Text(
          ArbStrings.ui_449,
          style: TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.3),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text(ArbStrings.cancel)),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text(ArbStrings.ui_450)),
        ],
      ),
    );
    if (leave == true && mounted) _finish(startMatch: false);
  }

  void _finish({required bool startMatch}) {
    if (startMatch) {
      final check = _checkLineup(_currentPlan);
      if (!check.isValid) {
        setState(() {
          _message = _lineupProblemText(check);
          _tab = 0;
        });
        return;
      }
    }
    Navigator.of(context).pop(PreMatchAnalysisResult(
      matchPlan: _currentPlan,
      careerChanged: _careerChanged,
      startMatch: startMatch,
      planModified: _planDirty,
    ));
  }

  Club? get _userClub => widget.data.clubById(widget.career.clubId);
  Club? get _opponentClub {
    final fixture = widget.fixture;
    final opponentId = fixture.homeClubId == widget.career.clubId ? fixture.awayClubId : fixture.homeClubId;
    return widget.data.clubById(opponentId);
  }

  @override
  Widget build(BuildContext context) {
    if (_analysis == null) return _buildErrorScreen();
    final analysis = _analysis!;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmBack();
      },
      child: Scaffold(
        body: AppBackground(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 5, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(analysis),
                  const SizedBox(height: 4),
                  Expanded(
                    child: AdaptiveRow(
                      breakpoint: 760,
                      children: [
                        Expanded(flex: 42, child: _buildLeftColumn(analysis)),
                        const SizedBox(width: 6),
                        Expanded(flex: 58, child: _buildRightPanel(analysis)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  _buildActionBar(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorScreen() {
    final user = _userClub;
    final opponent = _opponentClub;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _headerIcon(Icons.arrow_back_rounded, ArbStrings.back, _confirmBack),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      ArbStrings.ui_1024((user?.shortName ?? ArbStrings.ui_455), (opponent?.shortName ?? ArbStrings.ui_456)),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    constraints: const BoxConstraints(maxWidth: 460),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.warning_amber_rounded, color: AppColors.danger, size: 28),
                        const SizedBox(height: 6),
                        const Text(ArbStrings.ui_451, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text(
                          '$_error',
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            OutlinedButton(
                              key: const ValueKey('prematch-back'),
                              onPressed: () => _finish(startMatch: false),
                              child: const Text(ArbStrings.ui_452),
                            ),
                            FilledButton.icon(
                              key: const ValueKey('start-match-without-analysis'),
                              onPressed: _canStart ? () => _finish(startMatch: true) : null,
                              icon: const Icon(Icons.play_arrow_rounded, size: 17),
                              label: const Text(ArbStrings.ui_453),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(PreMatchAnalysis analysis) {
    final user = _userClub;
    final opponent = _opponentClub;
    final fixture = widget.fixture;
    final league = widget.data.leagueById(fixture.leagueId);
    final userPrimary = colorFromHex(user?.colors.primary ?? '#1B5E20');
    final opponentPrimary = colorFromHex(opponent?.colors.primary ?? '#4FA3FF');
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        gradient: AppGradients.club(userPrimary, opponentPrimary),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: userPrimary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          _headerIcon(Icons.arrow_back_rounded, ArbStrings.back, _confirmBack),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ArbStrings.ui_1025((opponent?.shortName ?? '')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.title(size: 13.5, color: AppColors.text),
                ),
                Text(
                  '${user?.shortName ?? ''} — ${opponent?.shortName ?? ''} · ${fixture.date}'
                  '${league == null ? (EuropeanCupEngine.competitionForFixture(fixture) == null ? '' : ' · ${EuropeanCupEngine.competitionForFixture(fixture)!.shortName}') : ' · ${league.name}'} · '
                  '${analysis.userResolved.formation} vs ${analysis.opponentResolved.formation} · ${analysis.lineupNote}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.15),
                ),
              ],
            ),
          ),
          if (_message != null) ...[
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 210),
              child: Text(
                _message!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.accent, height: 1.15),
              ),
            ),
          ],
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
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 18, color: AppColors.text),
        ),
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsetsGeometry? padding}) {
    return Container(
      padding: padding ?? const EdgeInsets.fromLTRB(9, 7, 9, 7),
      decoration: BoxDecoration(
        gradient: AppGradients.card(),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.card,
      ),
      child: child,
    );
  }

  Widget _cardTitle(String text) => Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.textMuted),
      );

  // ---------------------------------------------------------------------------
  // Левая колонка: прогноз, своя тактика, уроки
  // ---------------------------------------------------------------------------

  Widget _buildLeftColumn(PreMatchAnalysis analysis) {
    final check = _checkLineup(_currentPlan);
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildExpectedCard(analysis),
          const SizedBox(height: 5),
          KeyedSubtree(
            key: const ValueKey('prematch-motivation'),
            child: _buildMotivationCard(),
          ),
          const SizedBox(height: 5),
          _buildOwnTacticsCard(analysis),
          _buildWarningsCard(analysis, check),
          if (widget.career.matchLessons.isNotEmpty) ...[
            const SizedBox(height: 5),
            _buildLessonsCard(),
          ],
        ],
      ),
    );
  }

  Widget _buildMotivationCard() {
    final line = TeamTalkEngine.motivationLine(widget.data, widget.career, widget.fixture);
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardTitle(ArbStrings.teamTalkPreparationTitle),
          const SizedBox(height: 3),
          Text(
            line,
            style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.25),
          ),
        ],
      ),
    );
  }

  Widget _buildWarningsCard(PreMatchAnalysis analysis, LineupValidationResult check) {
    final showLineup = !check.isValid;
    final fatigue = analysis.fatigueWarnings;
    if (!showLineup && fatigue.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showLineup) ...[
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 14, color: AppColors.danger),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      ArbStrings.ui_1321,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.danger),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                _lineupProblemText(check),
                style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.22),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 30,
                child: OutlinedButton.icon(
                  key: const ValueKey('prematch-fix-lineup'),
                  onPressed: _editTactics,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.edit_rounded, size: 14),
                  label: const Text(ArbStrings.ui_1322, style: TextStyle(fontSize: 10.5)),
                ),
              ),
            ],
            if (showLineup && fatigue.isNotEmpty) const SizedBox(height: 7),
            if (fatigue.isNotEmpty) ...[
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 14, color: AppColors.warning),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      ArbStrings.ui_1319,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.warning),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              for (final item in fatigue)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '• $item',
                    style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.2),
                  ),
                ),
              Text(
                ArbStrings.ui_1320,
                style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.2),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildExpectedCard(PreMatchAnalysis analysis) {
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
          _cardTitle(ArbStrings.ui_454),
          if (analysis.opponentManagerLine.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              analysis.opponentManagerLine,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.2),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: _xgBlock(
                  label: user?.shortName ?? ArbStrings.ui_455,
                  value: formatMetricNumber(userExp.xg),
                  color: AppColors.accent,
                  alignEnd: false,
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 5),
                child: Text('xG', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.textDim)),
              ),
              Expanded(
                child: _xgBlock(
                  label: opponent?.shortName ?? ArbStrings.ui_456,
                  value: formatMetricNumber(oppExp.xg),
                  color: AppColors.warning,
                  alignEnd: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              RingGauge(
                value: win.clamp(0.0, 1.0),
                size: 44,
                strokeWidth: 5,
                color: AppColors.accent,
                center: Text(formatMetricPercent(win), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 10),
              RingGauge(
                value: draw.clamp(0.0, 1.0),
                size: 44,
                strokeWidth: 5,
                color: AppColors.textDim,
                center: Text(formatMetricPercent(draw), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 10),
              RingGauge(
                value: loss.clamp(0.0, 1.0),
                size: 44,
                strokeWidth: 5,
                color: AppColors.warning,
                center: Text(formatMetricPercent(loss), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          DualBar(
            leftValue: win,
            rightValue: loss,
            leftColor: AppColors.accent,
            rightColor: AppColors.warning,
            height: 5,
            showLabels: false,
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Expanded(
                  child: Text(ArbStrings.ui_1026((formatMetricPercent(win))),
                      style: TextStyle(fontSize: 10.5, color: AppColors.accent, fontWeight: FontWeight.w700))),
              Text(ArbStrings.ui_1027((formatMetricPercent(draw))), style: TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
              Expanded(
                child: Text(ArbStrings.ui_1028((formatMetricPercent(loss))),
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 10.5, color: AppColors.warning, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 5),
          _metricRow(ArbStrings.ui_325, formatMetricPercent(userExp.possession), formatMetricPercent(oppExp.possession)),
          _metricRow(ArbStrings.ui_323, formatMetricNumber(userExp.shots, digits: 1), formatMetricNumber(oppExp.shots, digits: 1)),
          _metricRow(ArbStrings.ui_457, formatMetricNumber(userExp.finalThirdEntries, digits: 1),
              formatMetricNumber(oppExp.finalThirdEntries, digits: 1)),
          const SizedBox(height: 4),
          Text(
            xgTermExplanation,
            style: TextStyle(fontSize: 10, color: AppColors.textDim, height: 1.22),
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
          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, fontWeight: FontWeight.w700),
        ),
        Text(value, style: AppTypography.scoreboard.copyWith(fontSize: 20, color: color)),
      ],
    );
  }

  Widget _metricRow(String label, String left, String right) {
    final l = double.tryParse(left.replaceAll('%', '').replaceAll(',', '.')) ?? 0;
    final r = double.tryParse(right.replaceAll('%', '').replaceAll(',', '.')) ?? 0;
    final sum = l + r;
    final ratio = sum > 0 ? l / sum : 0.5;
    final lf = (ratio * 1000).round().clamp(10, 990);
    final rf = (1000 - lf).clamp(10, 990);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(width: 40, child: Text(left, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900))),
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
              ),
              SizedBox(
                width: 40,
                child: Text(right, textAlign: TextAlign.right, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
          const SizedBox(height: 2),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 4,
              child: Row(
                children: [
                  Expanded(flex: lf, child: ColoredBox(color: AppColors.accent)),
                  const SizedBox(width: 2),
                  Expanded(flex: rf, child: ColoredBox(color: AppColors.warning.withValues(alpha: 0.85))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOwnTacticsCard(PreMatchAnalysis analysis) {
    final plan = _currentPlan;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardTitle(ArbStrings.ui_458),
          const SizedBox(height: 3),
          Text(
            '${plan.formation} · $_setupShort',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 1),
          Text(
            ArbStrings.ui_1029((tempoLabelsRu[plan.tempo.clamp(0, 2)].toLowerCase()), (widthLabelsRu[plan.width.clamp(0, 2)].toLowerCase()), (passingStyleLabelsRu[plan.passingStyle.clamp(0, 2)].toLowerCase()), (defensiveLineLabelsRu[plan.defensiveLine.clamp(0, 2)].toLowerCase()), (attackFocusLabelsRu[plan.attackFocus]?.toLowerCase() ?? plan.attackFocus)),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.2),
          ),
          const SizedBox(height: 5),
          SizedBox(
            height: 32,
            child: OutlinedButton.icon(
              key: const ValueKey('prematch-edit-tactics'),
              onPressed: _editTactics,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.tune_rounded, size: 15),
              label: const Text(ArbStrings.ui_459, style: TextStyle(fontSize: 11)),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: _scopeChip(
                  key: const ValueKey('prematch-scope-match'),
                  label: ArbStrings.ui_460,
                  selected: !_saveToCareer,
                  onTap: _matchOnlySelected,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _scopeChip(
                  key: const ValueKey('save-prematch-tactics'),
                  label: ArbStrings.ui_461,
                  selected: _saveToCareer,
                  onTap: _saveToCareerSelected,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  ArbStrings.ui_1316,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                ),
              ),
              InkWell(
                key: const ValueKey('prematch-save-preset'),
                borderRadius: BorderRadius.circular(7),
                onTap: _savePreset,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: AppColors.accent.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    '+ ${ArbStrings.ui_1317}',
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.accent),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final saved in widget.career.savedPlans)
                InkWell(
                  key: ValueKey('prematch-preset-${saved.id}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _applySavedPreset(saved),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      saved.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.accent),
                    ),
                  ),
                ),
            ],
          ),
          if (analysis.userResolved.formation != widget.career.formation) ...[
            const SizedBox(height: 3),
            Text(
              ArbStrings.ui_1030((widget.career.formation), (_saveToCareer ? '' : ArbStrings.ui_1229)),
              style: TextStyle(fontSize: 10, color: AppColors.textDim, height: 1.18),
            ),
          ],
        ],
      ),
    );
  }

  Widget _scopeChip({required Key key, required String label, required bool selected, required VoidCallback onTap}) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 32,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? AppColors.accent : AppColors.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
              size: 13,
              color: selected ? AppColors.accent : AppColors.textMuted,
            ),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  color: selected ? AppColors.accent : AppColors.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLessonsCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardTitle(ArbStrings.ui_462),
          const SizedBox(height: 3),
          for (final lesson in widget.career.matchLessons.take(2))
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text('• $lesson', style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.22)),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Правая панель
  // ---------------------------------------------------------------------------

  Widget _buildRightPanel(PreMatchAnalysis analysis) {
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
              _tabButton(ArbStrings.ui_463, 0),
              const SizedBox(width: 4),
              _tabButton(ArbStrings.ui_464, 1),
              const SizedBox(width: 4),
              _tabButton(ArbStrings.ui_465, 2),
            ],
          ),
          const SizedBox(height: 5),
          Expanded(
            child: switch (_tab) {
              0 => _buildPlanTab(analysis),
              1 => _buildWhyTab(analysis),
              _ => _buildOpponentSquadTab(analysis),
            },
          ),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index) {
    final selected = _tab == index;
    return Expanded(
      child: InkWell(
        key: ValueKey('prematch-tab-$index'),
        onTap: () => setState(() => _tab = index),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
              color: selected ? AppColors.accent : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  List<String> _takeaways(PreMatchAnalysis analysis) {
    final items = <String>[];
    final findings = [...analysis.findings]..sort((a, b) => b.impact.compareTo(a.impact));
    for (final finding in findings.take(2)) {
      items.add('${finding.title}. ${finding.detail}');
    }
    final threat = _opponentThreat(analysis);
    if (threat != null) {
      items.add(ArbStrings.ui_1031((threat), (_opponentThreatStrength(analysis))));
    }
    if (items.length < 3) {
      items.add(
        ArbStrings.ui_1032((formatMetricNumber(analysis.userExpected.xg)), (formatMetricNumber(analysis.opponentExpected.xg)), (formatMetricPercent(analysis.userWinProbability))),
      );
    }
    return items.take(4).toList();
  }

  String? _opponentThreat(PreMatchAnalysis analysis) {
    final profile = analysis.opponentProfile;
    if (profile.attackImpact.isEmpty) return null;
    final id = profile.attackImpact.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    final slot = analysis.opponentResolved.slotByPlayerId(id);
    return slot?.player.shortName;
  }

  String _opponentThreatStrength(PreMatchAnalysis analysis) {
    final profile = analysis.opponentProfile;
    if (profile.attackImpact.isEmpty) return ArbStrings.ui_466;
    final id = profile.attackImpact.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    final slot = analysis.opponentResolved.slotByPlayerId(id);
    if (slot == null) return ArbStrings.ui_466;
    return ArbStrings.ui_1033((positionFullLabel(slot.slot).toLowerCase()), (slot.player.overall));
  }

  Widget _buildPlanTab(PreMatchAnalysis analysis) {
    final recs = analysis.recommendations;
    final baseUserXg = analysis.userExpected.xg;
    final baseOppXg = analysis.opponentExpected.xg;
    final baseWin = analysis.userWinProbability;
    final basePoss = analysis.userExpected.possession;
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final line in _takeaways(analysis))
            Container(
              margin: const EdgeInsets.only(bottom: 3),
              padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, height: 1.2, color: AppColors.text)),
            ),
          const SizedBox(height: 3),
          _cardTitle(ArbStrings.ui_467),
          const SizedBox(height: 3),
          if (recs.isEmpty)
            Padding(
              padding: EdgeInsets.all(10),
              child: Text(
                ArbStrings.ui_468,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.3),
              ),
            )
          else
            for (final rec in recs) _recommendationCard(rec, baseUserXg, baseOppXg, baseWin, basePoss),
        ],
      ),
    );
  }

  Widget _recommendationCard(
    PlanRecommendation rec,
    double baseUserXg,
    double baseOppXg,
    double baseWin,
    double basePossession,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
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
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                ),
              ),
              _badge(ArbStrings.ui_1034((rec.riskLabel)),
                  rec.risk <= 0.2 ? AppColors.accent : (rec.risk <= 0.55 ? AppColors.warning : AppColors.danger)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            rec.changes.join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: AppColors.text, fontWeight: FontWeight.w600, height: 1.18),
          ),
          const SizedBox(height: 3),
          Text(
            ArbStrings.ui_1035((formatMetricNumber(baseUserXg)), (formatMetricNumber(rec.userXg)), (formatMetricNumber(baseOppXg)), (formatMetricNumber(rec.opponentXg))),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.accent, height: 1.18),
          ),
          Text(
            ArbStrings.ui_1036((formatMetricPercent(baseWin)), (formatMetricPercent((baseWin + rec.deltaWinProbability).clamp(0.0, 1.0))), (formatMetricPercent(basePossession)), (formatMetricPercent(rec.userPossession))),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.teal, height: 1.18),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: rec.rationale,
                  child: Text(
                    rec.rationale,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.18),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              SizedBox(
                height: 32,
                child: FilledButton(
                  key: ValueKey('apply-${rec.id}'),
                  onPressed: () => _applyRecommendation(rec),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(ArbStrings.ui_287, style: TextStyle(fontSize: 10.5)),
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
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color)),
    );
  }

  // ---------------------------------------------------------------------------
  // Вкладка «Почему»
  // ---------------------------------------------------------------------------

  Widget _buildWhyTab(PreMatchAnalysis analysis) {
    final findings = analysis.findings;
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final finding in findings) _findingCard(finding),
          const SizedBox(height: 4),
          _cardTitle(ArbStrings.ui_469),
          const SizedBox(height: 2),
          for (final duel in analysis.duels) _duelCard(duel),
          const SizedBox(height: 4),
          _buildCorridorSection(analysis),
        ],
      ),
    );
  }

  Widget _findingCard(AnalysisFinding finding) {
    final (icon, color, label) = switch (finding.kind) {
      FindingKind.strength => (Icons.trending_up_rounded, AppColors.accent, ArbStrings.ui_470),
      FindingKind.weakness => (Icons.trending_down_rounded, AppColors.danger, ArbStrings.ui_471),
      FindingKind.neutral => (Icons.remove_rounded, AppColors.textMuted, ArbStrings.ui_472),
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
            width: 24,
            height: 24,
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
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w800, color: color == AppColors.textMuted ? AppColors.text : color),
                      ),
                    ),
                    Text(label, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: color)),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  finding.evidence,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textMuted, height: 1.18),
                ),
                const SizedBox(height: 2),
                Text(
                  finding.detail,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.22),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _duelCard(PlayerDuel duel) {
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
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text('vs', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textDim)),
              ),
              Expanded(
                child: Text(
                  '${duel.opponentPlayerName} (${positionLabel(duel.opponentSlot)})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${duel.corridorLabel} · ${duel.verdict} (${formatMetricSigned(duel.edge, digits: 1)})',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildCorridorSection(PreMatchAnalysis analysis) {
    const labels = [ArbStrings.ui_473, ArbStrings.ui_474, ArbStrings.ui_475];
    final userProfile = analysis.userProfile;
    final oppProfile = analysis.opponentProfile;
    final shares = analysis.userExpected.corridorShares;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _cardTitle(ArbStrings.ui_476),
        const SizedBox(height: 2),
        Text(
          '${analysis.userResolved.formation} · $_setupShort vs ${analysis.opponentResolved.formation} · ${analysis.opponentSetupLabel}',
          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 3),
        for (var c = 0; c < 3; c++)
          _corridorRow(c, labels[c], shares[c], userProfile.attackByChannel[c], oppProfile.defenseByChannel[c]),
        const SizedBox(height: 2),
        Text(
          ArbStrings.ui_1037((corridorTermExplanation)),
          style: TextStyle(fontSize: 10, color: AppColors.textDim, height: 1.2),
        ),
      ],
    );
  }

  Widget _corridorRow(int index, String label, double share, double ourAttack, double theirDefense) {
    final edge = ourAttack - theirDefense;
    final color = edge >= 1.5 ? AppColors.accent : (edge <= -1.5 ? AppColors.danger : AppColors.textMuted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(width: 48, child: Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700))),
          SizedBox(
            width: 50,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: share.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: AppColors.surfaceHigh,
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.teal.withValues(alpha: 0.8)),
              ),
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 30,
            child: Text(formatMetricPercent(share), style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
          ),
          const Spacer(),
          Text(
            '${formatMetricNumber(ourAttack, digits: 0)} / ${formatMetricNumber(theirDefense, digits: 0)}',
            style: TextStyle(fontSize: 10, color: AppColors.textDim),
          ),
          const SizedBox(width: 5),
          Container(
            width: 36,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: color.withValues(alpha: 0.4)),
            ),
            child: Text(
              formatMetricSigned(edge, digits: 0),
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: color),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Вкладка «Состав соперника»
  // ---------------------------------------------------------------------------

  Widget _buildOpponentSquadTab(PreMatchAnalysis analysis) {
    final slots = analysis.opponentResolved.slots;
    final sorted = [...slots]..sort((a, b) => b.player.overall.compareTo(a.player.overall));
    final keyPlayers = sorted.take(3).toList();
    final weaknesses = <String>[];
    for (final slot in slots) {
      final ps = widget.career.playerState(slot.player.id);
      if (ps == null) continue;
      if (ps.injuryWeeks > 0) weaknesses.add(ArbStrings.ui_1038((slot.player.shortName), (positionLabel(slot.slot))));
      if (ps.suspensionMatches > 0) weaknesses.add(ArbStrings.ui_1039((slot.player.shortName), (positionLabel(slot.slot))));
      if (ps.fitness < 75) weaknesses.add(ArbStrings.ui_1040((slot.player.shortName), (positionLabel(slot.slot)), (ps.fitness.round())));
    }
    final gk = slots.where((s) => s.slot == 'GK').toList();
    if (gk.isNotEmpty) {
      final g = gk.first.player;
      final reach = g.attributeValue('aerialReach') ?? 60;
      final handling = g.attributeValue('handling') ?? 60;
      if (reach < 55) weaknesses.add(ArbStrings.ui_1041((g.shortName), (reach.round())));
      if (handling < 55) weaknesses.add(ArbStrings.ui_1042((g.shortName), (handling.round())));
    }
    final weakestDefender = slots
        .where((s) => const {'CB', 'LB', 'RB'}.contains(s.slot))
        .toList()
      ..sort((a, b) => a.player.overall.compareTo(b.player.overall));
    if (weakestDefender.isNotEmpty) {
      final w = weakestDefender.first;
      weaknesses.add(ArbStrings.ui_1043((w.player.shortName), (positionLabel(w.slot)), (w.player.overall)));
    }
    final weakCorridor = _weakestOpponentCorridor(analysis);
    if (weakCorridor != null) weaknesses.add(weakCorridor);

    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        Text(
          analysis.lineupNote,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.warning),
        ),
        const SizedBox(height: 4),
        _cardTitle(ArbStrings.ui_477),
        const SizedBox(height: 2),
        for (final slot in keyPlayers)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              '${slot.player.shortName} (${positionFullLabel(slot.slot).toLowerCase()}, ${slot.player.overall}) — '
              '${_playerStrength(slot.player)}',
              style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.2),
            ),
          ),
        const SizedBox(height: 4),
        _cardTitle(ArbStrings.ui_478),
        const SizedBox(height: 2),
        if (weaknesses.isEmpty)
          Text(ArbStrings.ui_479,
              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted))
        else
          for (final line in weaknesses.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text('• $line', style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.2)),
            ),
        const SizedBox(height: 4),
        _cardTitle(ArbStrings.ui_480),
        const SizedBox(height: 2),
        for (final slot in slots)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1.5),
            child: Row(
              children: [
                Container(
                  width: 38,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(positionLabel(slot.slot),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted)),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    slot.player.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                Text('${slot.player.overall}', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _playerStrength(Player player) {
    int attr(String key) => player.attributeValue(key) ?? player.overall;
    final entries = <String, int>{
      ArbStrings.ui_481: attr('finishing'),
      ArbStrings.ui_482: attr('passing'),
      ArbStrings.ui_483: attr('dribbling'),
      ArbStrings.ui_484: attr('pace'),
      ArbStrings.ui_485: attr('tackling'),
      ArbStrings.ui_486: attr('heading'),
    }.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ArbStrings.ui_1044((entries.first.key), (entries.first.value));
  }

  String? _weakestOpponentCorridor(PreMatchAnalysis analysis) {
    final edges = <double>[
      analysis.userProfile.attackByChannel[0] - analysis.opponentProfile.defenseByChannel[0],
      analysis.userProfile.attackByChannel[1] - analysis.opponentProfile.defenseByChannel[1],
      analysis.userProfile.attackByChannel[2] - analysis.opponentProfile.defenseByChannel[2],
    ];
    var best = 0;
    for (var i = 1; i < 3; i++) {
      if (edges[i] > edges[best]) best = i;
    }
    if (edges[best] < 1.0) return null;
    return ArbStrings.ui_1045((corridorLabelRu(best)), (formatMetricSigned(edges[best], digits: 1)));
  }

  // ---------------------------------------------------------------------------
  // Нижняя панель действий
  // ---------------------------------------------------------------------------

  Widget _buildActionBar() {
    final phone = usePhonePortraitLayout(context);
    if (phone) {
      return Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            if (_planDirty) ...[
              Tooltip(
                message: ArbStrings.ui_487,
                child: Icon(Icons.edit_rounded, size: 16, color: AppColors.accent),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: ArbStrings.ui_488,
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: OutlinedButton(
                    key: const ValueKey('reset-prematch-plan'),
                    onPressed: _resetPlan,
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(36, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Icon(Icons.undo_rounded, size: 17),
                  ),
                ),
              ),
            ] else
              Expanded(
                child: Text(
                  ArbStrings.ui_489,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
              ),
            const SizedBox(width: 4),
            Flexible(
              child: SizedBox(
                height: 38,
                child: OutlinedButton(
                  key: const ValueKey('prematch-back'),
                  onPressed: _confirmBack,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 38),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.arrow_back_rounded, size: 15),
                        const SizedBox(width: 4),
                        Text(
                          ArbStrings.back,
                          maxLines: 1,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: SizedBox(
                height: 38,
                child: FilledButton(
                  key: const ValueKey('start-match'),
                  onPressed: _canStart ? () => _finish(startMatch: true) : null,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 38),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.play_arrow_rounded, size: 18),
                        const SizedBox(width: 4),
                        Text(
                          ArbStrings.ui_490,
                          maxLines: 1,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          if (_planDirty) ...[
            Icon(Icons.edit_rounded, size: 15, color: AppColors.accent),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                ArbStrings.ui_487,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.accent),
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              height: 30,
              child: OutlinedButton.icon(
                key: const ValueKey('reset-prematch-plan'),
                onPressed: _resetPlan,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.undo_rounded, size: 14),
                label: const Text(ArbStrings.ui_488, style: TextStyle(fontSize: 10)),
              ),
            ),
          ] else
            Expanded(
              child: Text(
                ArbStrings.ui_489,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
            ),
          const SizedBox(width: 5),
          SizedBox(
            height: 32,
            child: OutlinedButton(
              key: const ValueKey('prematch-back'),
              onPressed: _confirmBack,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(ArbStrings.ui_452, style: TextStyle(fontSize: 10.5)),
            ),
          ),
          const SizedBox(width: 5),
          SizedBox(
            height: 34,
            child: FilledButton.icon(
              key: const ValueKey('start-match'),
              onPressed: _canStart ? () => _finish(startMatch: true) : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(0, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text(ArbStrings.ui_490, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

class _PrematchPresetDialog extends StatefulWidget {
  const _PrematchPresetDialog({required this.initialName});

  final String initialName;

  @override
  State<_PrematchPresetDialog> createState() => _PrematchPresetDialogState();
}

class _PrematchPresetDialogState extends State<_PrematchPresetDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final name = _controller.text.trim();
    Navigator.of(context).pop(name.isEmpty ? widget.initialName : name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text(
        ArbStrings.ui_1317,
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
      ),
      content: TextField(
        key: const ValueKey('prematch-preset-name'),
        controller: _controller,
        autofocus: true,
        style: const TextStyle(fontSize: 13),
        decoration: const InputDecoration(hintText: ArbStrings.ui_1316),
        onSubmitted: (_) => _confirm(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(ArbStrings.cancel),
        ),
        FilledButton(
          key: const ValueKey('prematch-preset-confirm'),
          onPressed: _confirm,
          child: const Text(ArbStrings.saveButton),
        ),
      ],
    );
  }
}
