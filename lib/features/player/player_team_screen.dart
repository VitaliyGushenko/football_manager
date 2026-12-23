import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart' hide TableRow;

import '../../app/theme.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';

/// Просмотр состава и таблицы в режиме карьеры игрока (без редактирования).
class PlayerTeamScreen extends StatelessWidget {
  const PlayerTeamScreen({
    super.key,
    required this.data,
    required this.career,
  });

  final GameData data;
  final CareerState career;

  @override
  Widget build(BuildContext context) {
    final club = data.clubById(career.clubId);
    final league = club == null ? null : data.leagueById(club.leagueId);
    final players = [...data.playersOfClub(career.clubId)]
      ..sort((a, b) => b.overall.compareTo(a.overall));
    final table = league == null ? const <TableRow>[] : LeagueTable.compute(data, career, league.id);
    return Scaffold(
      key: const ValueKey('player-team-screen'),
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  IconButton(
                    key: const ValueKey('player-team-back'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    tooltip: ArbStrings.back,
                  ),
                  Expanded(
                    child: Text(
                      '${ArbStrings.playerTeamTitle}: ${club?.name ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: AdaptiveRow(
                breakpoint: 760,
                children: [
                  Expanded(
                    flex: 6,
                    child: ListView(
                      padding: const EdgeInsets.all(10),
                      children: [
                        Text(
                          ArbStrings.playerTeamSquad,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 6),
                        for (final p in players)
                          Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              color: p.id == career.careerPlayerId
                                  ? AppColors.accent.withValues(alpha: 0.12)
                                  : AppColors.surface,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: p.id == career.careerPlayerId
                                    ? AppColors.accent
                                    : AppColors.border,
                              ),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 28,
                                  child: Text(
                                    '${p.squadNumber ?? '—'}',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
                                  ),
                                ),
                                SizedBox(
                                  width: 36,
                                  child: Text(
                                    positionLabel(p.primaryPosition),
                                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    p.shortName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Text(
                                  '${p.age} · ${p.overall}',
                                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 5,
                    child: ListView(
                      padding: const EdgeInsets.all(10),
                      children: [
                        Text(
                          '${ArbStrings.playerTeamTable}${league == null ? '' : ': ${league.name}'}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 6),
                        for (var i = 0; i < table.length; i++)
                          Container(
                            margin: const EdgeInsets.only(bottom: 3),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: table[i].clubId == career.clubId
                                  ? AppColors.accent.withValues(alpha: 0.12)
                                  : AppColors.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 22,
                                  child: Text(
                                    '${i + 1}',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    data.clubById(table[i].clubId)?.shortName ?? table[i].clubId,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Text(
                                  '${table[i].points} · ${table[i].goalDifference >= 0 ? '+' : ''}${table[i].goalDifference}',
                                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                      ],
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
