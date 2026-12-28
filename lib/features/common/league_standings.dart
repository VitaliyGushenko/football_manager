import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart' hide TableRow;

import '../../app/theme.dart';
import '../../l10n/arb_consts.dart';
import 'widgets.dart';

/// Панель турнирной таблицы лиги: одинаковая для хаба тренера и хаба игрока.
class LeagueStandingsPanel extends StatelessWidget {
  const LeagueStandingsPanel({
    super.key,
    required this.data,
    required this.league,
    required this.table,
    required this.userClubId,
    required this.rowKeyPrefix,
    required this.onClubTap,
    required this.onAllCompetitions,
  });

  final GameData data;
  final League? league;
  final List<TableRow> table;
  final String userClubId;
  final String rowKeyPrefix;
  final ValueChanged<String> onClubTap;
  final VoidCallback onAllCompetitions;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            ArbStrings.ui_987(league?.shortName ?? ''),
            icon: Icons.leaderboard_outlined,
            trailing: TextButton(
              key: const ValueKey('hub-all-competitions'),
              onPressed: onAllCompetitions,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                minimumSize: const Size(0, 26),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                ArbStrings.ui_257,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 5),
          const LeagueStandingsHeader(),
          const SizedBox(height: 2),
          Expanded(
            child: table.isEmpty
                ? Center(
                    child: Text(
                      ArbStrings.ui_258,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: table.length,
                    itemBuilder: (context, index) {
                      final row = table[index];
                      final rowClub = data.clubById(row.clubId);
                      final position = index + 1;
                      final topZone = league == null
                          ? 4
                          : (league!.promotionSpots > 0
                                ? league!.promotionSpots
                                : 4);
                      final inTopZone = position <= topZone;
                      final inRelegationZone =
                          league != null &&
                          league!.relegationSpots > 0 &&
                          position > table.length - league!.relegationSpots;
                      return LeagueStandingsRow(
                        key: ValueKey('$rowKeyPrefix-${row.clubId}'),
                        position: position,
                        row: row,
                        club: rowClub,
                        isUserClub: row.clubId == userClubId,
                        inTopZone: inTopZone,
                        inRelegationZone: inRelegationZone,
                        onTap: () => onClubTap(row.clubId),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Заголовок таблицы лиги: одинаковый для хаба тренера и хаба игрока.
class LeagueStandingsHeader extends StatelessWidget {
  const LeagueStandingsHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          SizedBox(width: 22, child: _StandingsCell('#', center: true)),
          Expanded(child: _StandingsCell(ArbStrings.ui_177)),
          SizedBox(
            width: 22,
            child: _StandingsCell(ArbStrings.ui_178, center: true),
          ),
          SizedBox(
            width: 20,
            child: _StandingsCell(ArbStrings.ui_261, center: true),
          ),
          SizedBox(
            width: 20,
            child: _StandingsCell(ArbStrings.ui_262, center: true),
          ),
          SizedBox(
            width: 20,
            child: _StandingsCell(ArbStrings.ui_263, center: true),
          ),
          SizedBox(
            width: 28,
            child: _StandingsCell(ArbStrings.ui_264, center: true),
          ),
          SizedBox(
            width: 28,
            child: _StandingsCell(ArbStrings.ui_179, center: true),
          ),
          SizedBox(
            width: 46,
            child: _StandingsCell(ArbStrings.ui_265, center: true),
          ),
        ],
      ),
    );
  }
}

class _StandingsCell extends StatelessWidget {
  const _StandingsCell(this.text, {this.center = false});

  final String text;
  final bool center;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: center ? TextAlign.center : TextAlign.left,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
        color: AppColors.textDim,
      ),
    );
  }
}

/// Строка турнирной таблицы лиги.
class LeagueStandingsRow extends StatelessWidget {
  const LeagueStandingsRow({
    super.key,
    required this.position,
    required this.row,
    required this.club,
    required this.isUserClub,
    required this.inTopZone,
    required this.inRelegationZone,
    this.onTap,
  });

  final int position;
  final TableRow row;
  final Club? club;
  final bool isUserClub;
  final bool inTopZone;
  final bool inRelegationZone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final posColor = inRelegationZone
        ? AppColors.danger
        : (inTopZone ? AppColors.accent : AppColors.textMuted);
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        decoration: BoxDecoration(
          color: isUserClub
              ? AppColors.accent.withValues(alpha: 0.10)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: isUserClub
                ? AppColors.accent.withValues(alpha: 0.35)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: Text(
                '$position',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: posColor,
                ),
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  if (club != null)
                    ClubBadge(
                      asset: club!.badgeAsset,
                      name: club!.name,
                      primary: colorFromHex(club!.colors.primary),
                      secondary: colorFromHex(club!.colors.secondary),
                      size: 16,
                    ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      club?.shortName ?? row.clubId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: isUserClub
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isUserClub ? AppColors.accent : AppColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 22, child: _StandingsNumber('${row.played}')),
            SizedBox(width: 20, child: _StandingsNumber('${row.won}')),
            SizedBox(width: 20, child: _StandingsNumber('${row.drawn}')),
            SizedBox(width: 20, child: _StandingsNumber('${row.lost}')),
            SizedBox(
              width: 28,
              child: _StandingsNumber(
                row.goalDifference > 0
                    ? '+${row.goalDifference}'
                    : '${row.goalDifference}',
              ),
            ),
            SizedBox(
              width: 28,
              child: Text(
                '${row.points}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: AppColors.text,
                ),
              ),
            ),
            SizedBox(
              width: 46,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (row.lastFive.isEmpty)
                    Text(
                      '—',
                      style: TextStyle(fontSize: 10, color: AppColors.textDim),
                    )
                  else
                    for (final result in row.lastFive)
                      Container(
                        width: 6.5,
                        height: 6.5,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: result == 'W'
                              ? AppColors.accent
                              : (result == 'D'
                                    ? AppColors.warning
                                    : AppColors.danger),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StandingsNumber extends StatelessWidget {
  const _StandingsNumber(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
    );
  }
}
