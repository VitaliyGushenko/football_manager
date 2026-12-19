import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart' hide TableRow;

import '../../app/theme.dart';
import '../common/tournament_bracket.dart';
import '../common/widgets.dart';
import 'club_screen.dart';
import 'match_centre_dialog.dart';
import 'player_screen.dart';
import 'world_helpers.dart';
import 'world_widgets.dart';

import '../../l10n/arb_consts.dart';
/// Страница любого турнира: таблица, календарь и результаты, бомбардиры и
/// ассистенты; для кубка вместо таблицы — сетка по раундам.
class CompetitionScreen extends StatefulWidget {
  const CompetitionScreen({
    super.key,
    required this.data,
    required this.career,
    required this.competitionId,
    this.initialTab = 0,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final String competitionId;
  final int initialTab;
  final Future<void> Function()? onChanged;

  @override
  State<CompetitionScreen> createState() => _CompetitionScreenState();
}

class _CompetitionScreenState extends State<CompetitionScreen> {
  late int _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 3);
  }

  Future<void> _openClub(BuildContext context, String clubId) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClubScreen(
          data: widget.data,
          career: widget.career,
          clubId: clubId,
          onChanged: widget.onChanged,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openPlayer(BuildContext context, String playerId) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          data: widget.data,
          career: widget.career,
          playerId: playerId,
          onChanged: widget.onChanged,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  void _openMatch(BuildContext context, String fixtureId) {
    showMatchCentreDialog(
      context,
      data: widget.data,
      career: widget.career,
      fixtureId: fixtureId,
      onChanged: widget.onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ref = resolveCompetition(widget.data, widget.competitionId);
    return Scaffold(
      key: ValueKey('competition-screen-${widget.competitionId}'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WorldHeader(
                title: ref?.name ?? ArbStrings.ui_159,
                subtitle: ref == null
                    ? ArbStrings.ui_838
                    : ArbStrings.ui_1163((ref.kindLabel), (ref.country), (widget.career.season)),
                icon: switch (ref?.kind) {
                  CompetitionKind.cup => Icons.emoji_events_rounded,
                  CompetitionKind.euro => Icons.public_rounded,
                  _ => Icons.leaderboard_rounded,
                },
                iconColor: ref?.kind == CompetitionKind.cup ? AppColors.gold : AppColors.accent,
              ),
              const SizedBox(height: 6),
              if (ref != null) ...[
                WorldTabBar(
                  tabs: _tabsFor(ref),
                  selected: _tab,
                  onSelected: (index) => setState(() => _tab = index),
                  keyPrefix: 'competition',
                ),
                const SizedBox(height: 6),
                Expanded(child: _buildTab(context, ref)),
              ] else
                Expanded(
                  child: Center(
                    child: Text(ArbStrings.ui_838, style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<String> _tabsFor(CompetitionRef ref) => [
        ref.kind == CompetitionKind.cup ? ArbStrings.ui_839 : ArbStrings.ui_173,
        ArbStrings.ui_810,
        ArbStrings.ui_409,
        ArbStrings.ui_840,
      ];

  Widget _buildTab(BuildContext context, CompetitionRef ref) {
    if (_tab == 1) return _buildCalendar(context, ref);
    if (_tab == 2) return _buildStatsList(context, ref, byGoals: true);
    if (_tab == 3) return _buildStatsList(context, ref, byGoals: false);
    if (ref.kind == CompetitionKind.cup) return _buildCupBracket(context, ref);
    return _buildTable(context, ref);
  }

  Widget _buildTable(BuildContext context, CompetitionRef ref) {
    final data = widget.data;
    final career = widget.career;
    final table = competitionTable(data, career, ref);
    final league = ref.kind == CompetitionKind.league ? data.leagueById(ref.id) : null;
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            ref.kind == CompetitionKind.euro ? ArbStrings.ui_841 : ArbStrings.ui_842,
            icon: Icons.leaderboard_outlined,
          ),
          const SizedBox(height: 5),
          const _TableHeader(),
          const SizedBox(height: 2),
          Expanded(
            child: table.isEmpty
                ? Center(
                    child: Text(ArbStrings.ui_843, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: table.length,
                    itemBuilder: (context, index) {
                      final row = table[index];
                      final position = index + 1;
                      final topZone = ref.kind == CompetitionKind.euro
                          ? 8
                          : (league == null
                              ? 4
                              : (league.promotionSpots > 0 ? league.promotionSpots : 4));
                      final relegationZone = league != null &&
                          league.relegationSpots > 0 &&
                          position > table.length - league.relegationSpots;
                      final inTop = position <= topZone;
                      return _TableRow(
                        key: ValueKey('competition-table-row-${row.clubId}'),
                        position: position,
                        row: row,
                        club: data.clubById(row.clubId),
                        isUserClub: row.clubId == career.clubId,
                        inTopZone: inTop,
                        inRelegationZone: relegationZone,
                        onTap: () => _openClub(context, row.clubId),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendar(BuildContext context, CompetitionRef ref) {
    final fixtures = competitionFixtures(widget.data, widget.career, ref.id);
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_1165((fixtures.length)), icon: Icons.calendar_month_outlined),
          const SizedBox(height: 4),
          Expanded(
            child: fixtures.isEmpty
                ? Center(
                    child: Text(ArbStrings.ui_844, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: fixtures.length,
                    itemBuilder: (context, index) {
                      final fixture = fixtures[index];
                      return WorldFixtureTile(
                        data: widget.data,
                        career: widget.career,
                        fixture: fixture,
                        onClubTap: (clubId) => _openClub(context, clubId),
                        onMatchTap: () => _openMatch(context, fixture.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCupBracket(BuildContext context, CompetitionRef ref) {
    final fixtures = competitionFixtures(widget.data, widget.career, ref.id)
      ..sort((a, b) {
        final byRound = a.round.compareTo(b.round);
        if (byRound != 0) return byRound;
        final byDate = a.date.compareTo(b.date);
        if (byDate != 0) return byDate;
        return a.id.compareTo(b.id);
      });
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_946((fixtures.length)), icon: Icons.account_tree_outlined),
          const SizedBox(height: 4),
          Expanded(
            child: fixtures.isEmpty
                ? Center(
                    child: Text(ArbStrings.ui_845, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  )
                : TournamentBracketView(
                    data: widget.data,
                    career: widget.career,
                    rounds: buildCupBracketRounds(
                      data: widget.data,
                      career: widget.career,
                      fixtures: fixtures,
                    ),
                    onFixtureTap: (fixture) => _openMatch(context, fixture.id),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsList(BuildContext context, CompetitionRef ref, {required bool byGoals}) {
    final data = widget.data;
    final career = widget.career;
    final entries = byGoals
        ? StatisticsEngine.topScorers(data, career, competitionId: ref.id, limit: 50)
        : StatisticsEngine.topAssists(data, career, competitionId: ref.id, limit: 50);
    final rows = <(PlayerStatEntry, Player)>[
      for (final entry in entries)
        if (data.playerById(entry.playerId) != null) (entry, data.playerById(entry.playerId)!),
    ];
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            ArbStrings.ui_1263(
              (byGoals ? ArbStrings.ui_409 : ArbStrings.ui_840),
              (ref.shortName),
            ),
            icon: byGoals ? Icons.sports_soccer_rounded : Icons.assistant_rounded,
          ),
          const SizedBox(height: 4),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Text(
                      ArbStrings.ui_846,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final entry = rows[index].$1;
                      final player = rows[index].$2;
                      final club = entry.clubId == null ? null : data.clubById(entry.clubId!);
                      final value = byGoals ? entry.goals : entry.assists;
                      return WorldPlayerTile(
                        key: ValueKey('competition-scorer-${entry.playerId}'),
                        leadingNumber: index + 1,
                        player: player,
                        club: club,
                        onClubTap: club == null ? null : () => _openClub(context, club.id),
                        subtitle: club == null
                            ? ArbStrings.ui_1174((entry.appearances))
                            : ArbStrings.ui_1175((entry.appearances), (entry.averageRating > 0 ? entry.averageRating.toStringAsFixed(2) : '—')),
                        trailing: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$value',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.accent, height: 1),
                            ),
                            Text(
                              byGoals ? ArbStrings.ui_847 : ArbStrings.ui_848,
                              style: TextStyle(fontSize: 8, color: AppColors.textDim),
                            ),
                          ],
                        ),
                        onTap: () => _openPlayer(context, player.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: AppColors.textDim);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 5),
      child: Row(
        children: [
          SizedBox(width: 22, child: Text('#', textAlign: TextAlign.center, style: style)),
          Expanded(child: Text(ArbStrings.ui_270, style: style)),
          SizedBox(width: 22, child: Text(ArbStrings.ui_178, textAlign: TextAlign.center, style: style)),
          SizedBox(width: 20, child: Text(ArbStrings.ui_261, textAlign: TextAlign.center, style: style)),
          SizedBox(width: 20, child: Text(ArbStrings.ui_262, textAlign: TextAlign.center, style: style)),
          SizedBox(width: 20, child: Text(ArbStrings.ui_263, textAlign: TextAlign.center, style: style)),
          SizedBox(width: 30, child: Text(ArbStrings.ui_849, textAlign: TextAlign.center, style: style)),
          SizedBox(width: 28, child: Text(ArbStrings.ui_179, textAlign: TextAlign.center, style: style)),
        ],
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({
    super.key,
    required this.position,
    required this.row,
    required this.club,
    required this.isUserClub,
    required this.inTopZone,
    required this.inRelegationZone,
    required this.onTap,
  });

  final int position;
  final TableRow row;
  final Club? club;
  final bool isUserClub;
  final bool inTopZone;
  final bool inRelegationZone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final posColor = inRelegationZone ? AppColors.danger : (inTopZone ? AppColors.accent : AppColors.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: isUserClub ? AppColors.accent.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: isUserClub ? AppColors.accent.withValues(alpha: 0.4) : AppColors.border.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    '$position',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: posColor),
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
                          size: 17,
                        ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          club?.shortName ?? row.clubId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: isUserClub ? FontWeight.w800 : FontWeight.w600,
                            color: isUserClub ? AppColors.accent : AppColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 22, child: _num('${row.played}')),
                SizedBox(width: 20, child: _num('${row.won}')),
                SizedBox(width: 20, child: _num('${row.drawn}')),
                SizedBox(width: 20, child: _num('${row.lost}')),
                SizedBox(
                  width: 30,
                  child: _num(row.goalDifference > 0 ? '+${row.goalDifference}' : '${row.goalDifference}'),
                ),
                SizedBox(
                  width: 28,
                  child: Text(
                    '${row.points}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.text),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _num(String text) => Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 1,
        style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
      );
}
