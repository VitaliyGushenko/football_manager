import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../services/meta/almanac_store.dart';
import '../world/world_widgets.dart';
import 'career_film_screen.dart';

import '../../l10n/arb_consts.dart';

/// «Зал славы»: локальный альманах эпох — лучшие карьеры, рекорды и фильмы.
class AlmanacScreen extends StatelessWidget {
  const AlmanacScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('almanac-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: AnimatedBuilder(
            animation: AlmanacStore.instance,
            builder: (context, _) {
              final store = AlmanacStore.instance;
              final eras = store.ranked;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WorldHeader(
                    title: ArbStrings.almanacTitle,
                    subtitle: ArbStrings.almanacSubtitle('${eras.length}', '${store.totalTrophies}'),
                    icon: Icons.emoji_events_rounded,
                    iconColor: AppColors.gold,
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: eras.isEmpty
                        ? Center(
                            child: Text(
                              ArbStrings.almanacEmpty,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                            ),
                          )
                        : ListView(
                            padding: EdgeInsets.zero,
                            children: [
                              _RecordStrip(eras: eras),
                              const SizedBox(height: 6),
                              for (var i = 0; i < eras.length; i++)
                                _EraCard(era: eras[i], rank: i + 1),
                            ],
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RecordStrip extends StatelessWidget {
  const _RecordStrip({required this.eras});

  final List<AlmanacEra> eras;

  @override
  Widget build(BuildContext context) {
    final best = eras.first;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(Icons.workspace_premium_rounded, size: 20, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              ArbStrings.almanacRecord(best.coachName, '${best.score}', best.gradeLabel),
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _EraCard extends StatelessWidget {
  const _EraCard({required this.era, required this.rank});

  final AlmanacEra era;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final scenario = ScenarioLibrary.byIdOrClassic(era.scenarioId);
    return Container(
      key: ValueKey('almanac-era-${era.key}'),
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.fromLTRB(11, 9, 8, 9),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
                ),
                child: Text(
                  era.gradeLabel,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.gold),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '№$rank · ${era.coachName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, height: 1.1),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${era.clubName} · ${scenario.title} · ${era.season}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${era.score}',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.accent, height: 1.05),
                  ),
                  Text(
                    ArbStrings.almanacPoints,
                    style: TextStyle(fontSize: 8.5, color: AppColors.textDim, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _chip(ArbStrings.almanacSeasons('${era.seasons}'), Icons.calendar_month_rounded, AppColors.info),
              _chip(ArbStrings.almanacTrophies('${era.trophies}'), Icons.emoji_events_rounded, AppColors.gold),
              InkWell(
                key: ValueKey('almanac-film-${era.key}'),
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CareerFilmScreen(
                        coachName: era.coachName,
                        clubName: era.clubName,
                        highlights: era.highlights,
                        seasons: era.seasons,
                        trophies: era.trophies,
                      ),
                    ),
                  );
                },
                child: _chip(ArbStrings.almanacWatchFilm, Icons.movie_filter_rounded, AppColors.accent),
              ),
            ],
          ),
          if (era.highlights.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              era.highlights.first,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.25),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(String text, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }
}
