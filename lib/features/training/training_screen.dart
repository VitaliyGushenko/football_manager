import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';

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
    final result = _squad.where((player) => player.age <= 20).toList()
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
    return key == null ? 'Как в команде' : 'Индивидуально: ${TrainingEngine.focusLabel(key)}';
  }

  Future<void> _openProgramDialog(Player player) async {
    final current = _programKeyFor(player.id);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Индивидуальная программа · ${player.shortName}',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _programOption(context, '__team__', 'Как в команде', 'Игрок тренируется по общему фокусу команды.', current == null),
                for (final focus in TrainingEngine.focuses)
                  _programOption(context, focus.key, focus.label, focus.description, current == focus.key),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Отмена')),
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
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
    );
  }

  String get _intensityHint {
    switch (_intensity) {
      case 0:
        return 'Лёгкая нагрузка: игроки быстрее восстанавливают физику, но прогрессируют медленнее.';
      case 2:
        return 'Интенсивная нагрузка: тренировочный прогресс выше, но физика снижается быстрее.';
      default:
        return 'Обычная нагрузка: сбалансированное соотношение прогресса и восстановления.';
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
        label: const Text('Сохранить', style: TextStyle(fontSize: 12.5)),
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
                    const Text('Тренировки', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05)),
                    Text(
                      '${club?.name ?? ''} · обновление каждую неделю, по понедельникам',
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
            _tabChip('Тренировки', 0),
            const SizedBox(width: 6),
            _tabChip('Академия', 1),
            const SizedBox(width: 6),
            _tabChip('Скауты', 2),
            if (widget.embedded) ...[
              const Spacer(),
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
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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

  Widget _buildTrainingTab() {
    final focusInfo = TrainingEngine.focusInfo(_focus);
    final advice = TacticsAdvisor.trainingAdvice(widget.data, widget.career);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  const SectionTitle('Фокус тренировок', icon: Icons.fitness_center_rounded),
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
                  const SectionTitle('Интенсивность', icon: Icons.speed_rounded),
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
                    title: 'Совет штаба',
                    icon: Icons.support_agent_rounded,
                    color: AppColors.info,
                    evidence: [
                      'Рекомендуемый фокус: ${TrainingEngine.focusLabel(advice.focusKey)} — ${advice.reason}',
                      'Текущий фокус: ${TrainingEngine.focusLabel(_focus)}.',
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
                          label: Text('Выбрать «${TrainingEngine.focusLabel(advice.focusKey)}»'),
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
                SectionTitle('Прогресс игроков · $focusInfo', icon: Icons.trending_up_rounded),
                const SizedBox(height: 2),
                Text(
                  'Шкала показывает накопленный прогресс до следующего улучшения атрибута. '
                  'Травмированные игроки не тренируются. Нажмите на игрока, чтобы назначить индивидуальную программу.',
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

  Widget _buildAcademyTab() {
    final players = _academySquad;
    final graduates = widget.career.newPlayers.where((p) => p.clubId == widget.career.clubId).length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  const SectionTitle('Академия и молодёжь', icon: Icons.school_outlined),
                  const SizedBox(height: 6),
                  Text(
                    'Игроки до 20 лет — ближайший резерв клуба. Футболисты до 19 лет регулярно набирают '
                    'игровой опыт в молодёжной команде, даже если редко выходят в основе, и поэтому быстрее '
                    'прогрессируют. Индивидуальная программа помогает точечно развивать их сильные качества.',
                    style: TextStyle(fontSize: 10.5, color: AppColors.textDim, height: 1.35),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      MetricPill(label: 'Игроков до 20', value: '${players.length}'),
                      MetricPill(label: 'Выпускников академии', value: '$graduates'),
                      if (players.isNotEmpty)
                        MetricPill(label: 'Лучший потенциал', value: '${players.first.potential}'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Нажмите на игрока справа, чтобы выбрать индивидуальную программу развития.',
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
                SectionTitle('Молодёжь · ${players.length}', icon: Icons.auto_awesome_outlined),
                const SizedBox(height: 3),
                Expanded(
                  child: players.isEmpty
                      ? Center(
                          child: Text(
                            'В клубе нет игроков до 20 лет',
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
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle('Отчёт скаутов · ${recommendations.length}', icon: Icons.travel_explore_rounded),
          const SizedBox(height: 2),
          Text(
            'Цели подобраны под потребности состава, трансферный и зарплатный бюджеты и репутацию клуба. '
            'Оценка скаута — примерный диапазон рейтинга. Открыть цели и перейти к игроку можно на экране «Трансферы» — '
            'вкладка «Рекомендации».',
            style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.25),
          ),
          const SizedBox(height: 5),
          Expanded(
            child: recommendations.isEmpty
                ? Center(
                    child: Text(
                      'Скауты не нашли доступных усилений под текущие задачи и бюджет.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: recommendations.length,
                    separatorBuilder: (_, index) => const SizedBox(height: 4),
                    itemBuilder: (context, index) => _buildScoutRow(recommendations[index]),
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
                    Text(
                      '${ageText(player.age)} · ${currentClub?.name ?? 'Свободный агент'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9, color: AppColors.textMuted),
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
                      'Оценка скаута: ${rec.estimatedMin}–${rec.estimatedMax}',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.teal),
                    ),
                    Text(
                      'Потенциал: до ${player.potential}',
                      style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                    ),
                    Text(
                      rec.askingPriceEur == 0 ? 'Свободный агент' : 'Цена: ${formatEuro(rec.askingPriceEur)}',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.accent),
                    ),
                    Text(
                      'Зарплата: ${formatWage(rec.wageDemandEur)}',
                      style: TextStyle(fontSize: 10, color: AppColors.textMuted),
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
      return Center(child: Text('В команде нет игроков', style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)));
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
                            '${player.age} л. · пот. ${player.potential}',
                            style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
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
                            injured ? 'Травма ${ps?.injuryWeeks ?? 0} нед.' : '${(progress * 100).round()}% · +$gains/3',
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
