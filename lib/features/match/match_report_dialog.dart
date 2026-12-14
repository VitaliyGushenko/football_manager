import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

Future<void> showMatchReportDialog(
  BuildContext context, {
  required GameData data,
  required MatchReport report,
  required String userClubId,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _MatchReportDialog(data: data, report: report, userClubId: userClubId),
  );
}

class _MatchReportDialog extends StatelessWidget {
  const _MatchReportDialog({required this.data, required this.report, required this.userClubId});

  final GameData data;
  final MatchReport report;
  final String userClubId;

  @override
  Widget build(BuildContext context) {
    final home = data.clubById(report.homeClubId);
    final away = data.clubById(report.awayClubId);
    final stats = report.stats;
    final userIsHome = report.homeClubId == userClubId;
    final userLineup = userIsHome ? report.homeLineup : report.awayLineup;
    final rated = userLineup
        .where((id) => report.ratings.containsKey(id))
        .map((id) => MapEntry(id, report.ratings[id]!))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Dialog(
      insetPadding: const EdgeInsets.all(10),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 440),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          color: AppColors.surface,
          radius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Text(
                            report.homeClubName,
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ClubBadge(
                          asset: home?.badgeAsset ?? '',
                          name: report.homeClubName,
                          primary: colorFromHex(home?.colors.primary ?? '#1B5E20'),
                          secondary: colorFromHex(home?.colors.secondary ?? '#FFFFFF'),
                          size: 34,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      '${report.homeScore} : ${report.awayScore}',
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, height: 1.1),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        ClubBadge(
                          asset: away?.badgeAsset ?? '',
                          name: report.awayClubName,
                          primary: colorFromHex(away?.colors.primary ?? '#1B5E20'),
                          secondary: colorFromHex(away?.colors.secondary ?? '#FFFFFF'),
                          size: 34,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            report.awayClubName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'Матч завершён${report.motmPlayerName != null ? ' · Лучший игрок: ${report.motmPlayerName}' : ''}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SectionTitle('События', icon: Icons.timeline_rounded),
                          const SizedBox(height: 3),
                          Expanded(
                            child: ListView.builder(
                              padding: EdgeInsets.zero,
                              itemCount: report.events.length,
                              itemBuilder: (context, index) => _EventRow(event: report.events[index]),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SectionTitle('Статистика', icon: Icons.bar_chart_rounded),
                          const SizedBox(height: 3),
                          Expanded(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.zero,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _StatRow(label: 'Владение', home: '${stats.homePossession}%', away: '${stats.awayPossession}%'),
                                  _StatRow(label: 'Удары', home: '${stats.homeShots}', away: '${stats.awayShots}'),
                                  _StatRow(label: 'В створ', home: '${stats.homeShotsOnTarget}', away: '${stats.awayShotsOnTarget}'),
                                  _StatRow(label: 'xG', home: stats.homeXg.toStringAsFixed(2), away: stats.awayXg.toStringAsFixed(2)),
                                  _StatRow(label: 'Угловые', home: '${stats.homeCorners}', away: '${stats.awayCorners}'),
                                  _StatRow(label: 'Фолы', home: '${stats.homeFouls}', away: '${stats.awayFouls}'),
                                  _StatRow(label: 'Жёлтые', home: '${stats.homeYellowCards}', away: '${stats.awayYellowCards}'),
                                  _StatRow(label: 'Красные', home: '${stats.homeRedCards}', away: '${stats.awayRedCards}'),
                                  if (rated.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    const SectionTitle('Оценки', icon: Icons.star_outline_rounded),
                                    const SizedBox(height: 3),
                                    for (final entry in rated) _RatingRow(player: data.playerById(entry.key), rating: entry.value),
                                  ],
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
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  height: 36,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Продолжить'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final MatchEvent event;

  @override
  Widget build(BuildContext context) {
    final isGoal = event.type == MatchEventType.goal;
    final isInfo = event.type == MatchEventType.halftime || event.type == MatchEventType.fulltime;
    final color = switch (event.type) {
      MatchEventType.goal => AppColors.accent,
      MatchEventType.yellowCard => AppColors.warning,
      MatchEventType.redCard => AppColors.danger,
      MatchEventType.injury => AppColors.info,
      MatchEventType.substitution => AppColors.teal,
      MatchEventType.halftime || MatchEventType.fulltime => AppColors.textMuted,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Text(
              "${event.minute}'",
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: isGoal ? AppColors.accent : AppColors.textMuted),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              switch (event.type) {
                MatchEventType.goal => Icons.sports_soccer,
                MatchEventType.yellowCard || MatchEventType.redCard => Icons.square,
                MatchEventType.injury => Icons.medical_services_outlined,
                MatchEventType.substitution => Icons.swap_horiz_rounded,
                MatchEventType.halftime || MatchEventType.fulltime => Icons.flag_outlined,
              },
              size: 12,
              color: color,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              event.text.replaceFirst(RegExp(r"^\d+' "), ''),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isGoal || event.type == MatchEventType.substitution ? FontWeight.w800 : FontWeight.w500,
                color: isGoal
                    ? AppColors.text
                    : (event.type == MatchEventType.substitution
                        ? AppColors.teal
                        : (isInfo ? AppColors.textMuted : AppColors.text)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.label, required this.home, required this.away});

  final String label;
  final String home;
  final String away;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 42,
            child: Text(home, textAlign: TextAlign.right, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          ),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
            ),
          ),
          SizedBox(
            width: 42,
            child: Text(away, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

class _RatingRow extends StatelessWidget {
  const _RatingRow({required this.player, required this.rating});

  final Player? player;
  final double rating;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        children: [
          Container(
            width: 34,
            padding: const EdgeInsets.symmetric(vertical: 2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ratingColor((rating * 10).round()).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              rating.toStringAsFixed(1),
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: ratingColor((rating * 10).round())),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              player?.shortName ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ),
          if (player != null)
            Text(
              positionLabel(player!.primaryPosition),
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: positionColor(player!.primaryPosition)),
            ),
        ],
      ),
    );
  }
}
