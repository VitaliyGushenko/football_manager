import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

class TrainingScreen extends StatefulWidget {
  const TrainingScreen({super.key, required this.data, required this.career});

  final GameData data;
  final CareerState career;

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> {
  late String _focus;
  late int _intensity;

  @override
  void initState() {
    super.initState();
    final career = widget.career;
    _focus = TrainingEngine.isValidFocus(career.trainingFocus) ? career.trainingFocus : 'balanced';
    _intensity = career.trainingIntensity.clamp(0, 2);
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

  void _save() {
    widget.career.trainingFocus = _focus;
    widget.career.trainingIntensity = _intensity;
    Navigator.of(context).pop(true);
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
    final focusInfo = TrainingEngine.focusInfo(_focus);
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
                        const Text('Тренировки', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05)),
                        Text(
                          '${club?.name ?? ''} · обновление каждую неделю, по понедельникам',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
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
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Row(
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
                                                    style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.25),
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
                                style: const TextStyle(fontSize: 10, color: AppColors.textDim, height: 1.3),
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
                            const Text(
                              'Шкала показывает накопленный прогресс до следующего улучшения атрибута. '
                              'Травмированные игроки не тренируются.',
                              style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.25),
                            ),
                            const SizedBox(height: 5),
                            Expanded(child: _buildPlayerList()),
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

  Widget _buildPlayerList() {
    final players = _squad;
    if (players.isEmpty) {
      return const Center(child: Text('В команде нет игроков', style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)));
    }
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: players.length,
      itemBuilder: (context, index) {
        final player = players[index];
        final ps = widget.career.playerState(player.id);
        final progress = ((ps?.trainingProgress ?? 0) / 10).clamp(0.0, 1.0);
        final injured = (ps?.injuryWeeks ?? 0) > 0;
        final gains = ps?.trainingAttributeGains ?? 0;
        return Container(
          margin: const EdgeInsets.only(bottom: 3),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh.withValues(alpha: injured ? 0.45 : 1),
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
                          style: const TextStyle(fontSize: 9, color: AppColors.textMuted),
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
                  ],
                ),
              ),
              const SizedBox(width: 5),
              RatingBadge(value: player.overall, size: 24),
            ],
          ),
        );
      },
    );
  }
}
