import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/charts.dart';
import '../common/format.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
class TrainingScreen extends StatefulWidget {
  const TrainingScreen({
    super.key,
    required this.data,
    required this.career,
    this.embedded = false,
    this.onSaved,
  });

  final GameData data;
  final CareerState career;

  /// Встроенный режим: без собственного Scaffold, шапки и кнопки «Назад».
  final bool embedded;

  /// Вызывается после сохранения тренировок во встроенном режиме.
  final Future<void> Function()? onSaved;

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> {
  late String _focus;
  late int _intensity;
  late Map<String, String> _programs;
  int _tab = 0;
  String? _scoutSlot;
  String? _scoutMessage;

  Future<void> _startScoutMission(String slot, int budgetEur) async {
    final result = ScoutingEngine.startMission(
      data: widget.data,
      state: widget.career,
      slot: slot,
      budgetEur: budgetEur,
    );
    setState(() => _scoutMessage = result.message);
    await widget.onSaved?.call();
  }

  @override
  void initState() {
    super.initState();
    final career = widget.career;
    _focus = TrainingEngine.isValidFocus(career.trainingFocus) ? career.trainingFocus : 'balanced';
    _intensity = career.trainingIntensity.clamp(0, 2);
    _programs = Map<String, String>.of(career.individualPrograms);
  }

  Club? get _club => widget.data.clubById(widget.career.clubId);

  List<Player> get _squad {
    final result = <Player>[];
    for (final entry in widget.career.players.entries) {
      if (entry.value.clubId != widget.career.clubId) continue;
      final player = widget.data.playerById(entry.key);
      if (player != null) result.add(player);
    }
    result.sort((a, b) {
      final gapA = a.potential - a.overall;
      final gapB = b.potential - b.overall;
      final byGap = gapB.compareTo(gapA);
      if (byGap != 0) return byGap;
      return b.overall.compareTo(a.overall);
    });
    return result;
  }

  List<Player> get _academySquad {
    final result = _squad
        .where((player) => widget.career.players[player.id]?.isYouth ?? false)
        .toList()
      ..sort((a, b) {
        final byPotential = b.potential.compareTo(a.potential);
        if (byPotential != 0) return byPotential;
        return b.overall.compareTo(a.overall);
      });
    return result;
  }

  Future<void> _save() async {
    widget.career.trainingFocus = _focus;
    widget.career.trainingIntensity = _intensity;
    final squadIds = {for (final player in _squad) player.id};
    widget.career.individualPrograms
      ..clear()
      ..addEntries(_programs.entries.where(
        (entry) => squadIds.contains(entry.key) && TrainingEngine.isValidFocus(entry.value),
      ));
    if (widget.embedded) {
      await widget.onSaved?.call();
      return;
    }
    Navigator.of(context).pop(true);
  }

  String? _programKeyFor(String playerId) {
    final key = _programs[playerId];
    return key != null && TrainingEngine.isValidFocus(key) ? key : null;
  }

  String _programLabel(String playerId) {
    final key = _programKeyFor(playerId);
    return key == null ? ArbStrings.ui_664 : ArbStrings.ui_1085((TrainingEngine.focusLabel(key)));
  }

  Future<void> _openProgramDialog(Player player) async {
    final current = _programKeyFor(player.id);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        contentPadding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        title: Text(
          ArbStrings.ui_1086((player.shortName)),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _programOption(context, '__team__', ArbStrings.ui_664, ArbStrings.ui_665, current == null),
                for (final focus in TrainingEngine.focuses)
                  _programOption(context, focus.key, focus.label, focus.description, current == focus.key),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text(ArbStrings.cancel)),
        ],
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (result == '__team__') {
        _programs.remove(player.id);
      } else {
        _programs[player.id] = result;
      }
    });
  }

  Widget _programOption(BuildContext context, String value, String label, String description, bool selected) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? AppColors.accent.withValues(alpha: 0.14) : AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          key: ValueKey('program-$value'),
          borderRadius: BorderRadius.circular(9),
          onTap: () => Navigator.of(context).pop(value),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: selected ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    size: 14,
                    color: selected ? AppColors.accent : AppColors.textDim,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                          color: selected ? AppColors.accent : AppColors.text,
                        ),
                      ),
                      Text(
                        description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
                      ),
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

  String get _intensityHint {
    switch (_intensity) {
      case 0:
        return ArbStrings.ui_666;
      case 2:
        return ArbStrings.ui_667;
      default:
        return ArbStrings.ui_668;
    }
  }

  @override
  Widget build(BuildContext context) {
    final club = _club;
    final saveButton = SizedBox(
      height: 36,
      child: FilledButton.icon(
        onPressed: _save,
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: const Icon(Icons.check_rounded, size: 16),
        label: const Text(ArbStrings.saveButton, style: TextStyle(fontSize: 12.5)),
      ),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.embedded)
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
                    const Text(ArbStrings.ui_35, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05)),
                    Text(
                      ArbStrings.ui_1087((club?.name ?? '')),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              saveButton,
            ],
          ),
        if (!widget.embedded) const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _tabChip(ArbStrings.ui_35, 0),
                    const SizedBox(width: 6),
                    _tabChip(ArbStrings.ui_669, 1),
                    const SizedBox(width: 6),
                    _tabChip(ArbStrings.ui_670, 2),
                  ],
                ),
              ),
            ),
            if (widget.embedded) ...[
              const SizedBox(width: 6),
              saveButton,
            ],
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: _tab == 0
              ? _buildTrainingTab()
              : (_tab == 1 ? _buildAcademyTab() : _buildScoutsTab()),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: body,
        ),
      ),
    );
  }

  Widget _tabChip(String label, int index) {
    final selected = _tab == index;
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      selectedColor: AppColors.accent.withValues(alpha: 0.15),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: selected ? AppColors.accent : AppColors.textMuted,
        ),
      ),
      onSelected: (_) => setState(() => _tab = index),
    );
  }

  Widget _buildWeekBoard() {
    final today = widget.career.date.weekday;
    final tint = switch (_focus) {
      'attack' => AppColors.danger,
      'defense' => AppColors.info,
      'physical' => AppColors.warning,
      'tactical' => AppColors.teal,
      _ => AppColors.accent,
    };
    final focusSeed = _focus.codeUnits.fold<int>(0, (sum, unit) => sum + unit);
    return Container(
      key: const ValueKey('training-week-board'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var day = 1; day <= 7; day++) ...[
            if (day > 1) const SizedBox(width: 4),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 12 + ((focusSeed + day * 7) % 14).toDouble() + _intensity * 4,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          tint.withValues(alpha: day == today ? 0.9 : 0.55),
                          tint.withValues(alpha: day == today ? 0.45 : 0.2),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(4),
                      border: day == today ? Border.all(color: tint, width: 1.4) : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$day',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: day == today ? FontWeight.w900 : FontWeight.w600,
                      color: day == today ? tint : AppColors.textDim,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTrainingTab() {
    final focusInfo = TrainingEngine.focusInfo(_focus);
    final advice = TacticsAdvisor.trainingAdvice(widget.data, widget.career);
    return AdaptiveRow(
      breakpoint: 760,
      children: [
        Expanded(
          flex: 6,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle(ArbStrings.trainingWeekBoard, icon: Icons.calendar_view_week_rounded),
                  const SizedBox(height: 5),
                  _buildWeekBoard(),
                  const SizedBox(height: 8),
                  const SectionTitle(ArbStrings.ui_671, icon: Icons.fitness_center_rounded),
                  const SizedBox(height: 5),
                  for (final focus in TrainingEngine.focuses)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Material(
                        color: _focus == focus.key ? AppColors.accent.withValues(alpha: 0.14) : AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(9),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setState(() => _focus = focus.key),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: _focus == focus.key
                                    ? AppColors.accent.withValues(alpha: 0.7)
                                    : AppColors.border,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Icon(
                                    _focus == focus.key
                                        ? Icons.radio_button_checked_rounded
                                        : Icons.radio_button_off_rounded,
                                    size: 14,
                                    color: _focus == focus.key ? AppColors.accent : AppColors.textDim,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        focus.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: _focus == focus.key ? FontWeight.w800 : FontWeight.w700,
                                          color: _focus == focus.key ? AppColors.accent : AppColors.text,
                                        ),
                                      ),
                                      Text(
                                        focus.description,
                                        style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.25),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  const SectionTitle(ArbStrings.ui_672, icon: Icons.speed_rounded),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      for (var i = 0; i < TrainingEngine.intensityLabels.length; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        Expanded(
                          child: ChoiceChip(
                            selected: _intensity == i,
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            labelPadding: const EdgeInsets.symmetric(horizontal: 0),
                            selectedColor: AppColors.accent.withValues(alpha: 0.15),
                            backgroundColor: AppColors.surfaceHigh,
                            side: BorderSide(
                              color: _intensity == i
                                  ? AppColors.accent.withValues(alpha: 0.65)
                                  : AppColors.border,
                            ),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            label: SizedBox(
                              width: double.infinity,
                              child: Text(
                                TrainingEngine.intensityLabels[i],
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: _intensity == i ? FontWeight.w800 : FontWeight.w500,
                                  color: _intensity == i ? AppColors.accent : AppColors.textMuted,
                                ),
                              ),
                            ),
                            onSelected: (_) => setState(() => _intensity = i),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _intensityHint,
                    style: TextStyle(fontSize: 10, color: AppColors.textDim, height: 1.3),
                  ),
                  const SizedBox(height: 8),
                  ExplainCard(
                    title: ArbStrings.ui_673,
                    icon: Icons.support_agent_rounded,
                    color: AppColors.info,
                    evidence: [
                      ArbStrings.ui_1088((TrainingEngine.focusLabel(advice.focusKey)), (advice.reason)),
                      ArbStrings.ui_917((TrainingEngine.focusLabel(_focus))),
                    ],
                    actions: [
                      if (_focus != advice.focusKey)
                        OutlinedButton.icon(
                          key: const ValueKey('training-apply-advice'),
                          onPressed: () => setState(() => _focus = advice.focusKey),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.accent,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 30),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                          icon: const Icon(Icons.check_rounded, size: 14),
                          label: Text(ArbStrings.ui_1089((TrainingEngine.focusLabel(advice.focusKey)))),
                        ),
                    ],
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
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle(ArbStrings.ui_1090((focusInfo)), icon: Icons.trending_up_rounded),
                const SizedBox(height: 2),
                Text(
                  ArbStrings.ui_1091,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.25),
                ),
                const SizedBox(height: 5),
                Expanded(child: _buildSquadList(_squad)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Map<String, double> _playerRadar(Player player) {
    final labels = {for (final def in player.displayAttributes) def.key: def.label};
    final keys = player.isGoalkeeper
        ? const ['reflexes', 'handling', 'oneOnOnes', 'aerialReach', 'kicking', 'commandOfArea']
        : player.positionGroup == 'DEF'
            ? const ['tackling', 'marking', 'heading', 'strength', 'pace', 'positioning']
            : player.positionGroup == 'MID'
                ? const ['passing', 'dribbling', 'vision', 'stamina', 'firstTouch', 'decisions']
                : const ['finishing', 'pace', 'dribbling', 'offTheBall', 'composure', 'longShots'];
    return {
      for (final key in keys)
        if (labels[key] != null) labels[key]!: (player.attributeValue(key) ?? 0).toDouble(),
    };
  }

  int _scoutConfidenceStars(ScoutRecommendation rec) {
    final spread = (rec.estimatedMax - rec.estimatedMin).clamp(0, 59);
    final confidence = 1.0 - spread / 59.0;
    return (confidence * 5).round().clamp(1, 5);
  }

  Widget _buildAcademyPath(int youthCount, int graduates) {
    Widget step(String label, String value, Color color, bool done, bool last) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 20,
            child: Column(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: done ? 0.22 : 0.10),
                    border: Border.all(color: color.withValues(alpha: 0.75)),
                  ),
                  child: Icon(done ? Icons.check_rounded : Icons.circle, size: done ? 9 : 4, color: color),
                ),
                if (!last) Container(width: 2, height: 22, color: color.withValues(alpha: 0.35)),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.text),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    value,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: color),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Container(
      key: const ValueKey('academy-path'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          step(ArbStrings.academyStageU18, '$youthCount', AppColors.accent, youthCount > 0, false),
          step(ArbStrings.academyStageU21, '$graduates', AppColors.teal, graduates > 0, false),
          step(ArbStrings.academyStageFirst, '$graduates', AppColors.gold, graduates > 0, true),
        ],
      ),
    );
  }

  Widget _buildAcademyTab() {
    final players = _academySquad;
    final graduates = widget.career.newPlayers.where((p) {
      final ps = widget.career.players[p.id];
      return ps != null && ps.clubId == widget.career.clubId && !ps.isYouth;
    }).length;
    final youthTable = YouthLeagueEngine.table(widget.data, widget.career);
    final userPlace = youthTable.indexWhere((row) => row.clubId == widget.career.clubId);
    final leagueRows = <int>[
      for (var i = 0; i < youthTable.length && i < 5; i++) i,
      if (userPlace >= 5) userPlace,
    ];
    return AdaptiveRow(
      breakpoint: 760,
      children: [
        Expanded(
          flex: 5,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle(ArbStrings.ui_674, icon: Icons.school_outlined),
                  const SizedBox(height: 6),
                  Text(
                    ArbStrings.ui_1092,
                    style: TextStyle(fontSize: 10.5, color: AppColors.textDim, height: 1.35),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      MetricPill(label: ArbStrings.ui_675, value: '${players.length}'),
                      MetricPill(label: ArbStrings.ui_676, value: '$graduates'),
                      if (players.isNotEmpty)
                        MetricPill(label: ArbStrings.ui_677, value: '${players.first.potential}'),
                      if (userPlace >= 0)
                        MetricPill(
                          label: ArbStrings.ui_678,
                          value: ArbStrings.ui_1093((userPlace + 1)),
                          valueColor: AppColors.accent,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _buildAcademyPath(players.length, graduates),
                  if (youthTable.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const SectionTitle(ArbStrings.ui_678, icon: Icons.emoji_events_outlined),
                    const SizedBox(height: 4),
                    Container(
                      key: const ValueKey('youth-league-table'),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          for (final index in leagueRows)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 1.5),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 18,
                                    child: Text(
                                      '${index + 1}',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: youthTable[index].clubId == widget.career.clubId
                                            ? AppColors.accent
                                            : AppColors.textMuted,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      widget.data.clubById(youthTable[index].clubId)?.shortName ??
                                          youthTable[index].clubId,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: youthTable[index].clubId == widget.career.clubId
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                        color: AppColors.text,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 26,
                                    child: Text(
                                      '${youthTable[index].played}',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 28,
                                    child: Text(
                                      '${youthTable[index].points}',
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.text,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ArbStrings.ui_1094,
                      style: TextStyle(fontSize: 9, color: AppColors.textMuted, height: 1.25),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    ArbStrings.ui_679,
                    style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.3),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 6,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle(ArbStrings.ui_1095((players.length)), icon: Icons.auto_awesome_outlined),
                const SizedBox(height: 3),
                Expanded(
                  child: players.isEmpty
                      ? Center(
                          child: Text(
                            ArbStrings.ui_680,
                            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                          ),
                        )
                      : _buildSquadList(players),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildScoutsTab() {
    final recommendations = ScoutingEngine.recommendations(widget.data, widget.career);
    final profile = SquadProfile.build(widget.data, widget.career, widget.career.clubId);
    final missions = widget.career.scoutingMissions;
    final active = missions.where((m) => m.isActive).toList();
    final completed = missions.where((m) => m.isCompleted).toList().reversed.take(3).toList();
    final needSlots = [for (final need in profile.needs.take(4)) need.slot];
    final availableSlots = [
      ...needSlots,
      ...ScoutingEngine.slotNamesRu.keys.where((s) => !needSlots.contains(s)),
    ];
    final selectedSlot = _scoutSlot != null && availableSlots.contains(_scoutSlot)
        ? _scoutSlot!
        : availableSlots.first;
    final rows = <Widget>[];
    if (active.isNotEmpty) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          ArbStrings.ui_1096((active.map((m) => ArbStrings.ui_1234((ScoutingEngine.slotNamesRu[m.slot] ?? m.slot), (m.daysLeft(widget.career.date)))).join(', '))),
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.accent),
        ),
      ));
    }
    for (final mission in completed) {
      rows.add(Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 3),
        child: Text(
          ArbStrings.ui_1097((ScoutingEngine.slotNamesRu[mission.slot] ?? mission.slot), (formatEuro(mission.budgetEur))),
          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.teal, letterSpacing: 0.4),
        ),
      ));
      for (final rec in mission.reports) {
        rows.add(Padding(padding: const EdgeInsets.only(bottom: 4), child: _buildScoutRow(rec)));
      }
      if (mission.reports.isEmpty) {
        rows.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(ArbStrings.ui_681, style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
        ));
      }
    }
    if (rows.isNotEmpty && recommendations.isNotEmpty) {
      rows.add(Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 3),
        child: Text(
          ArbStrings.ui_682,
          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.accent, letterSpacing: 0.4),
        ),
      ));
    }
    for (final rec in recommendations) {
      rows.add(Padding(padding: const EdgeInsets.only(bottom: 4), child: _buildScoutRow(rec)));
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_1098((recommendations.length)), icon: Icons.travel_explore_rounded),
          const SizedBox(height: 2),
          Text(
            ArbStrings.ui_1099,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.25),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: selectedSlot,
                    isDense: true,
                    dropdownColor: AppColors.surfaceHigh,
                    style: TextStyle(fontSize: 10.5, color: AppColors.text, fontWeight: FontWeight.w700),
                    items: [
                      for (final slot in availableSlots)
                        DropdownMenuItem(
                          value: slot,
                          child: Text(ScoutingEngine.slotNamesRu[slot] ?? slot, style: TextStyle(fontSize: 10.5, color: AppColors.text)),
                        ),
                    ],
                    onChanged: (value) => setState(() => _scoutSlot = value),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              for (final budget in ScoutingEngine.missionBudgets)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: SizedBox(
                      height: 28,
                      child: OutlinedButton(
                        key: ValueKey('scout-mission-start-$budget'),
                        onPressed: () => _startScoutMission(selectedSlot, budget),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(0, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          ArbStrings.ui_1100((budget >= 6000000 ? ArbStrings.ui_1235 : (budget >= 3000000 ? ArbStrings.ui_1236 : ArbStrings.ui_1237))),
                          style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            _scoutMessage ??
                ArbStrings.ui_1101((formatEuro(ScoutingEngine.missionCost(ScoutingEngine.missionBudgets.first))), (formatEuro(ScoutingEngine.missionCost(ScoutingEngine.missionBudgets.last))), (ScoutingEngine.missionDurationDays)),
            style: TextStyle(fontSize: 9, color: AppColors.textDim),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Text(
                      ArbStrings.ui_683,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                    ),
                  )
                : ListView(
                    padding: EdgeInsets.zero,
                    children: rows,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildScoutRow(ScoutRecommendation rec) {
    final player = widget.data.playerById(rec.playerId);
    if (player == null) return const SizedBox.shrink();
    final currentClubId = widget.career.playerState(rec.playerId)?.clubId;
    final currentClub = currentClubId == null ? null : widget.data.clubById(currentClubId);
    final posColor = positionColor(player.primaryPosition);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            padding: const EdgeInsets.symmetric(vertical: 2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: posColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              positionLabel(player.primaryPosition),
              style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: posColor),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        player.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        ArbStrings.ui_1263((ageText(player.age)), (currentClub?.name ?? ArbStrings.ui_684)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  rec.reason,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: AppColors.textDim),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    Text(
                      ArbStrings.ui_1102((rec.estimatedMin), (rec.estimatedMax)),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.teal),
                    ),
                    Text(
                      ArbStrings.ui_1103((rec.potentialMin ?? (player.potential - 3)), (rec.potentialMax ?? (player.potential + 3))),
                      style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                    ),
                    Text(
                      rec.askingPriceEur == 0 ? ArbStrings.ui_684 : ArbStrings.ui_1104((formatEuro(rec.askingPriceEur))),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.accent),
                    ),
                    Text(
                      ArbStrings.ui_1105((formatWage(rec.wageDemandEur))),
                      style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(width: 4),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RadarChart(
                      attributes: _playerRadar(player),
                      size: 54,
                      showLabels: false,
                      color: posColor,
                    ),
                    const SizedBox(height: 1),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < 5; i++)
                          Icon(
                            i < _scoutConfidenceStars(rec) ? Icons.star_rounded : Icons.star_border_rounded,
                            size: 9,
                            color: i < _scoutConfidenceStars(rec) ? AppColors.gold : AppColors.textDim,
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSquadList(List<Player> players) {
    if (players.isEmpty) {
      return Center(child: Text(ArbStrings.ui_685, style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)));
    }
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: players.length,
      itemBuilder: (context, index) => _buildPlayerRow(players[index]),
    );
  }

  Widget _buildPlayerRow(Player player) {
    final ps = widget.career.playerState(player.id);
    final progress = ((ps?.trainingProgress ?? 0) / 10).clamp(0.0, 1.0);
    final injured = (ps?.injuryWeeks ?? 0) > 0;
    final gains = ps?.trainingAttributeGains ?? 0;
    final hasProgram = _programKeyFor(player.id) != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: AppColors.surfaceHigh.withValues(alpha: injured ? 0.45 : 1),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: ValueKey('training-player-${player.id}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => _openProgramDialog(player),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: injured ? AppColors.danger.withValues(alpha: 0.35) : AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: positionColor(player.primaryPosition).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    positionLabel(player.primaryPosition),
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                      color: positionColor(player.primaryPosition),
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              player.shortName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: injured ? AppColors.textDim : AppColors.text,
                              ),
                            ),
                          ),
                          Text(
                            ArbStrings.ui_1106((player.age), (player.potential)),
                            style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          RingGauge(
                            value: injured ? 0 : progress,
                            size: 22,
                            strokeWidth: 3,
                            color: injured ? AppColors.textDim : AppColors.teal,
                            center: const SizedBox.shrink(),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: injured ? 0 : progress,
                                minHeight: 5,
                                backgroundColor: AppColors.surfaceHigher,
                                color: injured ? AppColors.textDim : AppColors.teal,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            injured ? ArbStrings.ui_1107((ps?.injuryWeeks ?? 0)) : '${(progress * 100).round()}% · +$gains/3',
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              color: injured ? AppColors.danger : AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _programLabel(player.id),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: hasProgram ? FontWeight.w700 : FontWeight.w400,
                          color: hasProgram ? AppColors.info : AppColors.textDim,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 5),
                RatingBadge(value: player.overall, size: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
