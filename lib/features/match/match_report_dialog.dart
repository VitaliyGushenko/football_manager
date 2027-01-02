import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/broadcast_widgets.dart';
import '../../app/ui/club_identity.dart';
import '../common/format.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
Future<void> showMatchReportDialog(
  BuildContext context, {
  required GameData data,
  required MatchReport report,
  required String userClubId,
  int attendance = 0,
  String closeLabel = ArbStrings.continueGame,
  Key? closeButtonKey,
  bool showSavePlanToggle = false,
  bool saveTactics = false,
  ValueChanged<bool>? onSaveTacticsChanged,
  VoidCallback? onReplay,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _MatchReportDialog(
      data: data,
      report: report,
      userClubId: userClubId,
      attendance: attendance > 0 ? attendance : report.attendance,
      closeLabel: closeLabel,
      closeButtonKey: closeButtonKey,
      showSavePlanToggle: showSavePlanToggle,
      saveTactics: saveTactics,
      onSaveTacticsChanged: onSaveTacticsChanged,
      onReplay: onReplay,
    ),
  );
}

class _MatchReportDialog extends StatefulWidget {
  const _MatchReportDialog({
    required this.data,
    required this.report,
    required this.userClubId,
    required this.attendance,
    this.closeLabel = ArbStrings.continueGame,
    this.closeButtonKey,
    this.showSavePlanToggle = false,
    this.saveTactics = false,
    this.onSaveTacticsChanged,
    this.onReplay,
  });

  final GameData data;
  final MatchReport report;
  final String userClubId;
  final int attendance;
  final String closeLabel;
  final Key? closeButtonKey;
  final bool showSavePlanToggle;
  final bool saveTactics;
  final ValueChanged<bool>? onSaveTacticsChanged;
  final VoidCallback? onReplay;

  @override
  State<_MatchReportDialog> createState() => _MatchReportDialogState();
}

class _MatchReportDialogState extends State<_MatchReportDialog> {
  int _tab = 0; // 0 — отчёт, 1 — разбор матча
  bool _motmDismissed = false;
  late bool _saveTactics = widget.saveTactics;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final report = widget.report;
    final userClubId = widget.userClubId;
    final home = data.clubById(report.homeClubId);
    final away = data.clubById(report.awayClubId);
    final stats = report.stats;
    final review = report.review;
    final userIsHome = report.homeClubId == userClubId;
    final userLineup = userIsHome ? report.homeLineup : report.awayLineup;
    final shootoutSuffix = report.decidedOnPenalties
        ? ArbStrings.ui_954(report.shootoutHome, report.shootoutAway)
        : '';
    // В отчёт попадают и вышедшие на замену игроки, а не только стартовый состав.
    final userSubIds = <String>[
      for (final event in report.events)
        if (event.clubId == userClubId && event.playerInId != null) event.playerInId!,
    ];
    final userRatedIds = {...userLineup, ...userSubIds};
    final rated = userRatedIds
        .where((id) => report.ratings.containsKey(id))
        .map((id) => MapEntry(id, report.ratings[id]!))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final phone = usePhoneLayout(context);
    final userClub = data.clubById(userClubId);
    final headerClub = userClub ?? home ?? away;
    final identity = headerClub == null ? null : ClubIdentity.fromClub(headerClub);
    final dialog = Dialog(
      insetPadding: EdgeInsets.all(phone ? 6 : 10),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 780,
          maxHeight: phone ? MediaQuery.sizeOf(context).height * 0.88 : 440,
        ),
        child: Panel(
          padding: EdgeInsets.fromLTRB(phone ? 10 : 14, 10, phone ? 10 : 14, 10),
          variant: PanelVariant.hero,
          radius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  gradient: AppGradients.club(
                    colorFromHex(home?.colors.primary ?? '#1B5E20'),
                    colorFromHex(away?.colors.primary ?? '#4FA3FF'),
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colorFromHex(home?.colors.primary ?? '#1B5E20').withValues(alpha: 0.42),
                  ),
                ),
                child: Stack(
                  children: [
                    if (identity != null)
                      Positioned.fill(
                        child: KitPatternOverlay(
                          identity: identity,
                          opacity: 0.14,
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    if (identity != null)
                      Positioned(
                        right: -10,
                        top: -14,
                        child: CrestWatermark(
                          asset: identity.crestAsset,
                          size: 96,
                          opacity: 0.10,
                          alignment: Alignment.topRight,
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                      child: Column(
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
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ClubBadge(
                                asset: home?.badgeAsset ?? '',
                                name: report.homeClubName,
                                primary: colorFromHex(home?.colors.primary ?? '#1B5E20'),
                                secondary: colorFromHex(home?.colors.secondary ?? '#FFFFFF'),
                                size: 38,
                                ring: true,
                                glow: true,
                              ),
                            ],
                          ),
                        ),
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.bg.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
                            boxShadow: AppShadows.glow(null, 0.22),
                          ),
                          child: Text(
                            '${report.homeScore} : ${report.awayScore}$shootoutSuffix',
                            key: const ValueKey('report-score'),
                            style: AppTypography.scoreboard.copyWith(
                              fontSize: report.decidedOnPenalties ? 20 : 26,
                              color: AppColors.text,
                            ),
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
                                size: 38,
                                ring: true,
                                glow: true,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  report.awayClubName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ArbStrings.ui_1012((report.motmPlayerName != null ? ArbStrings.ui_1227((report.motmPlayerName)) : '')),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                    ),
                    if (widget.attendance > 0) ...[
                      const SizedBox(height: 1),
                      Text(
                        ArbStrings.matchAttendance(formatNumber(widget.attendance)),
                        key: const ValueKey('report-attendance'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 10, color: AppColors.textDim),
                      ),
                    ],
                  ],
                ),
                    ),
                  ],
                ),
              ),
              if (!_motmDismissed && report.motmPlayerName != null && report.motmPlayerName!.isNotEmpty) ...[
                const SizedBox(height: 5),
                SwipeDismissible(
                  onDismissed: () => setState(() => _motmDismissed = true),
                  child: LowerThird(
                    title: ArbStrings.matchBestPlayer,
                    subtitle: report.motmPlayerName,
                    icon: Icons.star_rounded,
                    color: AppColors.gold,
                  ),
                ),
              ],
              if (review != null) ...[
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _reportTab(ArbStrings.ui_382, 0, const ValueKey('report-tab-main')),
                    const SizedBox(width: 6),
                    _reportTab(ArbStrings.ui_310, 1, const ValueKey('report-tab-review')),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              Expanded(
                child: review != null && _tab == 1
                    ? _buildReviewBody(review)
                    : AdaptiveRow(
                        breakpoint: 760,
                        spacing: 10,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SectionTitle(ArbStrings.ui_383, icon: Icons.timeline_rounded),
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
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SectionTitle(ArbStrings.ui_384, icon: Icons.bar_chart_rounded),
                                const SizedBox(height: 3),
                                Expanded(
                                  child: SingleChildScrollView(
                                    padding: EdgeInsets.zero,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        _StatRow(label: ArbStrings.ui_325, home: '${stats.homePossession}%', away: '${stats.awayPossession}%'),
                                        _StatRow(label: ArbStrings.ui_323, home: '${stats.homeShots}', away: '${stats.awayShots}'),
                                        _StatRow(label: ArbStrings.ui_324, home: '${stats.homeShotsOnTarget}', away: '${stats.awayShotsOnTarget}'),
                                        _StatRow(
                                            label: 'xG',
                                            home: formatMetricNumber(stats.homeXg),
                                            away: formatMetricNumber(stats.awayXg)),
                                        if (stats.homePasses + stats.awayPasses > 0) ...[
                                          _StatRow(
                                            label: ArbStrings.ui_385,
                                            home: '${stats.homeCompletedPasses}/${stats.homePasses}',
                                            away: '${stats.awayCompletedPasses}/${stats.awayPasses}',
                                          ),
                                          _StatRow(
                                            label: ArbStrings.ui_386,
                                            home: '${stats.homeCompletedLongPasses}/${stats.homeLongPasses}',
                                            away: '${stats.awayCompletedLongPasses}/${stats.awayLongPasses}',
                                          ),
                                          _StatRow(
                                            label: ArbStrings.ui_387,
                                            home: '${stats.homeSuccessfulDribbles}/${stats.homeDribbles}',
                                            away: '${stats.awaySuccessfulDribbles}/${stats.awayDribbles}',
                                          ),
                                          _StatRow(
                                            label: ArbStrings.ui_388,
                                            home: '${stats.homeInterceptions}',
                                            away: '${stats.awayInterceptions}',
                                          ),
                                        ],
                                        _StatRow(label: ArbStrings.ui_333, home: '${stats.homeCorners}', away: '${stats.awayCorners}'),
                                        _StatRow(label: ArbStrings.ui_330, home: '${stats.homeFouls}', away: '${stats.awayFouls}'),
                                        _StatRow(label: ArbStrings.ui_331, home: '${stats.homeYellowCards}', away: '${stats.awayYellowCards}'),
                                        _StatRow(label: ArbStrings.ui_332, home: '${stats.homeRedCards}', away: '${stats.awayRedCards}'),
                                        if (rated.isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          const SectionTitle(ArbStrings.ui_389, icon: Icons.star_outline_rounded),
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
              if (widget.showSavePlanToggle) ...[
                const SizedBox(height: 4),
                InkWell(
                  key: const ValueKey('save-plan-toggle'),
                  onTap: () {
                    setState(() => _saveTactics = !_saveTactics);
                    widget.onSaveTacticsChanged?.call(_saveTactics);
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: _saveTactics ? AppColors.accent : AppColors.surfaceHigh,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: _saveTactics ? AppColors.accent : AppColors.border,
                            ),
                          ),
                          child: _saveTactics
                              ? Icon(Icons.check_rounded, size: 14, color: AppColors.onAccent)
                              : null,
                        ),
                        const SizedBox(width: 7),
                        const Expanded(
                          child: Text(
                            ArbStrings.ui_312,
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, height: 1.15),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (widget.onReplay != null)
                    SizedBox(
                      height: 36,
                      child: OutlinedButton.icon(
                        key: const ValueKey('fulltime-replay'),
                        onPressed: widget.onReplay,
                        icon: const Icon(Icons.replay_rounded, size: 15),
                        label: const Text(ArbStrings.ui_311),
                      ),
                    ),
                  SizedBox(
                    height: 36,
                    child: FilledButton(
                      key: widget.closeButtonKey,
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(widget.closeLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (identity == null) return dialog;
    return ClubIdentityScope(identity: identity, child: dialog);
  }

  Widget _reportTab(String label, int index, Key key) {
    final selected = _tab == index;
    return InkWell(
      key: key,
      onTap: () => setState(() => _tab = index),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9.8,
            fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
            color: selected ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildReviewBody(MatchReview review) {
    return AdaptiveRow(
      breakpoint: 760,
      spacing: 10,
      children: [
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle(ArbStrings.ui_310, icon: Icons.insights_rounded),
              const SizedBox(height: 3),
              Expanded(
                child: review.timeline.isEmpty
                    ? Center(
                        child: Padding(
                          padding: EdgeInsets.all(10),
                          child: Text(
                            ArbStrings.ui_390,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.3),
                          ),
                        ),
                      )
                    : review.episodes.isNotEmpty
                        ? ListView.builder(
                            padding: EdgeInsets.zero,
                            itemCount: review.episodes.length,
                            itemBuilder: (context, index) => _EpisodeRow(episode: review.episodes[index]),
                          )
                        : ListView.builder(
                            padding: EdgeInsets.zero,
                            itemCount: review.timeline.length,
                            itemBuilder: (context, index) => _ReviewRow(entry: review.timeline[index]),
                          ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle(ArbStrings.ui_391, icon: Icons.fact_check_outlined),
              const SizedBox(height: 3),
              Expanded(
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: review.findings.length + review.lessons.length,
                  itemBuilder: (context, index) {
                    final isLesson = index >= review.findings.length;
                    final text = isLesson ? ArbStrings.ui_1013((review.lessons[index - review.findings.length])) : review.findings[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                      decoration: BoxDecoration(
                        color: isLesson ? AppColors.teal.withValues(alpha: 0.08) : AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: isLesson ? AppColors.teal.withValues(alpha: 0.3) : AppColors.border),
                      ),
                      child: Text(
                        text,
                        style: TextStyle(fontSize: 10.5, height: 1.28, color: isLesson ? AppColors.teal : AppColors.text),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({required this.episode});

  final ReviewEpisode episode;

  @override
  Widget build(BuildContext context) {
    final verdict = episode.verdict;
    final (vColor, vIcon) = switch (verdict) {
      AssistantVerdict.worked => (AppColors.accent, Icons.check_circle_rounded),
      AssistantVerdict.partial => (AppColors.warning, Icons.timelapse_rounded),
      AssistantVerdict.noEffect => (AppColors.warning, Icons.cancel_rounded),
      AssistantVerdict.worse => (AppColors.danger, Icons.trending_down_rounded),
      AssistantVerdict.reset => (AppColors.textMuted, Icons.restart_alt_rounded),
      AssistantVerdict.insufficient => (AppColors.teal, Icons.hourglass_empty_rounded),
      null => (AppColors.textMuted, null),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.fromLTRB(7, 5, 7, 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                episode.endMinute > episode.startMinute
                    ? '${episode.startMinute}\'–${episode.endMinute}\''
                    : '${episode.startMinute}\'',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted),
              ),
              const SizedBox(width: 5),
              Icon(Icons.auto_awesome_rounded, size: 12, color: AppColors.teal),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  episode.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.teal, height: 1.15),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            episode.detail,
            style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.22),
          ),
          if (verdict != null && episode.verdictDetail != null) ...[
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
              decoration: BoxDecoration(
                color: vColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: vColor.withValues(alpha: 0.25)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(vIcon, size: 13, color: vColor),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          episode.verdictTitle ?? '',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: vColor, height: 1.15),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          episode.verdictDetail!,
                          style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.22),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ] else if (verdict == null) ...[
            const SizedBox(height: 2),
            Text(
              ArbStrings.ui_392,
              style: TextStyle(fontSize: 10, color: AppColors.textDim, height: 1.2),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.entry});

  final ReviewTimelineEntry entry;

  @override
  Widget build(BuildContext context) {
    late final IconData icon;
    late final Color color;
    switch (entry.kind) {
      case ReviewEntryKind.change:
        icon = Icons.tune_rounded;
        color = AppColors.accent;
        break;
      case ReviewEntryKind.assistantAction:
        icon = Icons.auto_awesome_rounded;
        color = AppColors.teal;
        break;
      case ReviewEntryKind.opponentChange:
        icon = Icons.swap_horiz_rounded;
        color = AppColors.warning;
        break;
      case ReviewEntryKind.verdict:
        switch (entry.verdict) {
          case AssistantVerdict.worked:
            icon = Icons.check_circle_rounded;
            color = AppColors.accent;
            break;
          case AssistantVerdict.partial:
            icon = Icons.timelapse_rounded;
            color = AppColors.warning;
            break;
          case AssistantVerdict.noEffect:
            icon = Icons.cancel_rounded;
            color = AppColors.warning;
            break;
          case AssistantVerdict.worse:
            icon = Icons.trending_down_rounded;
            color = AppColors.danger;
            break;
          case AssistantVerdict.reset:
          case null:
            icon = Icons.restart_alt_rounded;
            color = AppColors.textMuted;
            break;
          case AssistantVerdict.insufficient:
            icon = Icons.hourglass_empty_rounded;
            color = AppColors.teal;
            break;
        }
        break;
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(6, 4, 7, 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '${entry.minute}\'',
              style: TextStyle(fontSize: 8.6, fontWeight: FontWeight.w800, color: AppColors.textMuted, height: 1.3),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 12, color: color),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.8,
                    fontWeight: FontWeight.w800,
                    color: color == AppColors.textMuted ? AppColors.text : color,
                    height: 1.15,
                  ),
                ),
                if (entry.detail != null && entry.detail!.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    entry.detail!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 8.8, color: AppColors.textMuted, height: 1.2),
                  ),
                ],
              ],
            ),
          ),
        ],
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
      MatchEventType.penaltyMissed => AppColors.warning,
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
                MatchEventType.penaltyMissed => Icons.block_rounded,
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

  double? _number(String raw) {
    final cleaned = raw.replaceAll('%', '').split('/').first.trim();
    return double.tryParse(cleaned);
  }

  @override
  Widget build(BuildContext context) {
    final h = _number(home);
    final a = _number(away);
    final showBar = h != null && a != null && (h + a) > 0;
    final hf = showBar ? h / (h + a) : 0.5;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 42,
                child: Text(home, textAlign: TextAlign.right, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
              ),
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
              ),
              SizedBox(
                width: 42,
                child: Text(away, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          if (showBar) ...[
            const SizedBox(height: 3),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: hf),
                duration: MotionScope.reduceMotionOf(context) ? Duration.zero : AppMotion.slow,
                curve: AppMotion.curve,
                builder: (context, value, _) => SizedBox(
                  height: 4,
                  child: Row(
                    children: [
                      Expanded(flex: (value * 1000).round().clamp(1, 999), child: ColoredBox(color: AppColors.accent)),
                      const SizedBox(width: 2),
                      Expanded(flex: ((1 - value) * 1000).round().clamp(1, 999), child: ColoredBox(color: AppColors.info.withValues(alpha: 0.7))),
                    ],
                  ),
                ),
              ),
            ),
          ],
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
