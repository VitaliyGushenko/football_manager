import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import 'club_screen.dart';
import 'player_screen.dart';
import 'world_helpers.dart';
import 'world_widgets.dart';

import '../../l10n/arb_consts.dart';
/// Матч-центр: счёт, авторы голов, карточки и составы (для подробных матчей
/// пользователя). Клубы и игроки кликабельны.
Future<void> showMatchCentreDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required String fixtureId,
  Future<void> Function()? onChanged,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _MatchCentreDialog(
      data: data,
      career: career,
      fixtureId: fixtureId,
      onChanged: onChanged,
    ),
  );
}

class _MatchCentreDialog extends StatelessWidget {
  const _MatchCentreDialog({
    required this.data,
    required this.career,
    required this.fixtureId,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final String fixtureId;
  final Future<void> Function()? onChanged;

  @override
  Widget build(BuildContext context) {
    final fixture = fixtureById(data, fixtureId);
    if (fixture == null) {
      return _shell(
        context,
        Text(ArbStrings.ui_850, style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
      );
    }
    final summary = career.matchSummaries[fixtureId];
    final result = career.results[fixtureId];
    final home = data.clubById(fixture.homeClubId);
    final away = data.clubById(fixture.awayClubId);
    final homeName = home?.name ?? fixture.homeClubId;
    final awayName = away?.name ?? fixture.awayClubId;
    final competition = resolveCompetition(data, fixture.leagueId);
    final homeScore = result?.homeScore ?? summary?.homeScore ?? 0;
    final awayScore = result?.awayScore ?? summary?.awayScore ?? 0;
    final played = result != null || summary != null;
    final shootoutHome = result?.shootoutHome ?? summary?.shootoutHome;
    final shootoutAway = result?.shootoutAway ?? summary?.shootoutAway;
    final attendance = !played
        ? 0
        : (summary != null && summary.attendance > 0
            ? summary.attendance
            : MatchdayEngine.attendanceFor(
                data: data,
                state: career,
                homeClubId: fixture.homeClubId,
                fixtureId: fixture.id,
              ));

    return _shell(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _clubButton(context, home, fixture.homeClubId, homeName, alignEnd: true),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 10),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  played
                      ? '$homeScore : $awayScore'
                          '${shootoutHome != null && shootoutAway != null ? ArbStrings.ui_954(shootoutHome, shootoutAway) : ''}'
                      : '— : —',
                  key: const ValueKey('match-centre-score'),
                  style: TextStyle(
                    fontSize: shootoutHome != null && shootoutAway != null ? 18 : 22,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
              ),
              Expanded(
                child: _clubButton(context, away, fixture.awayClubId, awayName),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            [
              competition?.name ?? fixture.leagueId,
              formatDateRu(fixture.date),
              if (fixture.roundLabel.isNotEmpty) fixture.roundLabel,
              if (attendance > 0) ArbStrings.matchAttendance(formatNumber(attendance)),
            ].join(' · '),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: !played
                ? Center(
                    child: Text(
                      ArbStrings.ui_851,
                      style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                    ),
                  )
                : AdaptiveRow(
                    breakpoint: 760,
                    spacing: 10,
                    children: [
                      Expanded(
                        flex: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SectionTitle(ArbStrings.ui_852, icon: Icons.timeline_rounded),
                            const SizedBox(height: 4),
                            Expanded(
                              child: summary == null
                                  ? Center(
                                      child: Text(
                                        ArbStrings.ui_853,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                                      ),
                                    )
                                  : _EventTimeline(data: data, summary: summary),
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
                            const SectionTitle(ArbStrings.ui_854, icon: Icons.groups_2_outlined),
                            const SizedBox(height: 4),
                            Expanded(
                              child: summary == null ||
                                      (summary.homeLineup.isEmpty && summary.awayLineup.isEmpty)
                                  ? Center(
                                      child: Text(
                                        ArbStrings.ui_855,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                                      ),
                                    )
                                  : _Lineups(data: data, career: career, summary: summary, homeName: homeName, awayName: awayName, onChanged: onChanged),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _shell(BuildContext context, Widget child) {
    final phone = usePhoneLayout(context);
    return Dialog(
      insetPadding: EdgeInsets.all(phone ? 6 : 12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 760,
          maxHeight: phone ? MediaQuery.sizeOf(context).height * 0.86 : 470,
        ),
        child: Panel(
          padding: EdgeInsets.fromLTRB(phone ? 10 : 14, 10, phone ? 10 : 14, 10),
          color: AppColors.surface,
          radius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: child),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(ArbStrings.close),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _clubButton(BuildContext context, Club? club, String clubId, String name, {bool alignEnd = false}) {
    final content = Row(
      mainAxisAlignment: alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        if (alignEnd) ...[
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 8),
          ClubBadge(
            asset: club?.badgeAsset ?? '',
            name: name,
            primary: colorFromHex(club?.colors.primary ?? '#1B5E20'),
            secondary: colorFromHex(club?.colors.secondary ?? '#FFFFFF'),
            size: 32,
          ),
        ] else ...[
          ClubBadge(
            asset: club?.badgeAsset ?? '',
            name: name,
            primary: colorFromHex(club?.colors.primary ?? '#1B5E20'),
            secondary: colorFromHex(club?.colors.secondary ?? '#FFFFFF'),
            size: 32,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ],
    );
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ClubScreen(data: data, career: career, clubId: clubId, onChanged: onChanged),
          ),
        );
      },
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4), child: content),
    );
  }
}

class _EventTimeline extends StatelessWidget {
  const _EventTimeline({required this.data, required this.summary});

  final GameData data;
  final MatchSummary summary;

  @override
  Widget build(BuildContext context) {
    final rows = <_TimelineRow>[];
    for (final goal in summary.goals) {
      final scorer = goal.playerId == null ? null : data.playerById(goal.playerId!);
      final assist = goal.assistPlayerId == null ? null : data.playerById(goal.assistPlayerId!);
      final clubName = data.clubById(goal.clubId)?.shortName ?? goal.clubId;
      rows.add(_TimelineRow(
        minute: goal.minute,
        order: 0,
        icon: Icons.sports_soccer_rounded,
        color: AppColors.accent,
        title: ArbStrings.ui_1177((scorer?.shortName ?? '—'), (clubName)),
        subtitle: assist == null ? null : ArbStrings.ui_1178((assist.shortName)),
      ));
    }
    for (final card in summary.cards) {
      final player = card.playerId == null ? null : data.playerById(card.playerId!);
      final clubName = data.clubById(card.clubId)?.shortName ?? card.clubId;
      rows.add(_TimelineRow(
        minute: card.minute,
        order: 1,
        icon: Icons.square_rounded,
        color: card.red ? AppColors.danger : AppColors.warning,
        title: ArbStrings.ui_1266(
          (card.red ? ArbStrings.ui_1257 : ArbStrings.ui_1258),
          (player?.shortName ?? ArbStrings.ui_1259),
          (clubName),
        ),
      ));
    }
    if (rows.isEmpty) {
      return Center(
        child: Text(ArbStrings.ui_856, style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
      );
    }
    rows.sort((a, b) {
      final byMinute = a.minute.compareTo(b.minute);
      if (byMinute != 0) return byMinute;
      return a.order.compareTo(b.order);
    });
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        for (final row in rows)
          Container(
            margin: const EdgeInsets.only(bottom: 3),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    "${row.minute}'",
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                  ),
                ),
                Icon(row.icon, size: 13, color: row.color),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(row.title, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, height: 1.2)),
                      if (row.subtitle != null)
                        Text(row.subtitle!, style: TextStyle(fontSize: 9.5, color: AppColors.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TimelineRow {
  const _TimelineRow({
    required this.minute,
    required this.order,
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
  });

  final int minute;
  final int order;
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
}

class _Lineups extends StatelessWidget {
  const _Lineups({
    required this.data,
    required this.career,
    required this.summary,
    required this.homeName,
    required this.awayName,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final MatchSummary summary;
  final String homeName;
  final String awayName;
  final Future<void> Function()? onChanged;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        if (summary.homeLineup.isNotEmpty) ...[
          Text(homeName, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted)),
          const SizedBox(height: 2),
          for (final id in summary.homeLineup) _playerLine(context, id),
          const SizedBox(height: 6),
        ],
        if (summary.awayLineup.isNotEmpty) ...[
          Text(awayName, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted)),
          const SizedBox(height: 2),
          for (final id in summary.awayLineup) _playerLine(context, id),
        ],
      ],
    );
  }

  Widget _playerLine(BuildContext context, String playerId) {
    final player = data.playerById(playerId);
    if (player == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 1),
        child: Text(playerId, style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(5),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PlayerScreen(data: data, career: career, playerId: playerId, onChanged: onChanged),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
        child: Row(
          children: [
            PositionPill(position: player.primaryPosition, width: 28),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                player.shortName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
