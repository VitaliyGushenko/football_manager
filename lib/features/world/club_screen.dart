import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../advisor/advisor_screen.dart';
import '../board/board_screen.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../finance/finance_screen.dart';
import '../squad/squad_screen.dart';
import '../start/coach_profile.dart';
import '../tactics/tactics_screen.dart';
import '../training/training_screen.dart';
import '../transfers/transfers_screen.dart';
import '../trophy/trophy_room_screen.dart';
import 'match_centre_dialog.dart';
import 'player_screen.dart';
import 'world_helpers.dart';
import 'world_widgets.dart';

import '../../l10n/arb_consts.dart';
class _ClubTab {
  const _ClubTab(this.id, this.label);

  final String id;
  final String label;
}

/// Единый центр клуба: для своего клуба — полный набор вкладок управления,
/// для чужого — урезанный просмотр состава, календаря, статистики, трансферов,
/// трофеев и истории.
class ClubScreen extends StatefulWidget {
  const ClubScreen({
    super.key,
    required this.data,
    required this.career,
    required this.clubId,
    this.onChanged,
    this.initialTab,
  });

  final GameData data;
  final CareerState career;
  final String clubId;
  final Future<void> Function()? onChanged;

  /// Идентификатор вкладки, которую открыть сразу: squad, tactics, training,
  /// calendar, stats, transfers, trophies, finance, board, staff, history.
  final String? initialTab;

  @override
  State<ClubScreen> createState() => _ClubScreenState();
}

class _ClubScreenState extends State<ClubScreen> {
  static const List<_ClubTab> _ownTabs = [
    _ClubTab('squad', ArbStrings.ui_284),
    _ClubTab('tactics', ArbStrings.ui_280),
    _ClubTab('training', ArbStrings.ui_35),
    _ClubTab('calendar', ArbStrings.ui_810),
    _ClubTab('stats', ArbStrings.ui_384),
    _ClubTab('transfers', ArbStrings.ui_201),
    _ClubTab('trophies', ArbStrings.ui_811),
    _ClubTab('finance', ArbStrings.ui_188),
    _ClubTab('board', ArbStrings.ui_812),
    _ClubTab('staff', ArbStrings.ui_624),
    _ClubTab('history', ArbStrings.ui_689),
  ];

  static const List<_ClubTab> _viewTabs = [
    _ClubTab('squad', ArbStrings.ui_284),
    _ClubTab('calendar', ArbStrings.ui_810),
    _ClubTab('stats', ArbStrings.ui_384),
    _ClubTab('transfers', ArbStrings.ui_201),
    _ClubTab('trophies', ArbStrings.ui_811),
    _ClubTab('history', ArbStrings.ui_689),
  ];

  late String _tabId;
  final Set<String> _visitedTabs = {};
  String _positionFilter = 'ALL';

  bool get _isOwnClub => widget.clubId.isNotEmpty && widget.clubId == widget.career.clubId;

  List<_ClubTab> get _tabs => _isOwnClub ? _ownTabs : _viewTabs;

  @override
  void initState() {
    super.initState();
    final tabs = _isOwnClub ? _ownTabs : _viewTabs;
    final requested = widget.initialTab;
    _tabId = requested != null && tabs.any((tab) => tab.id == requested) ? requested : 'squad';
    _visitedTabs.add(_tabId);
  }

  Future<void> _onEmbeddedChanged() async {
    final callback = widget.onChanged;
    if (callback != null) await callback();
    if (mounted) setState(() {});
  }

  Future<void> _onTrainingSaved() async {
    await _onEmbeddedChanged();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(ArbStrings.ui_813)));
  }

  CoachProfile _coachProfile() {
    final state = widget.career;
    final nationality = coachNationalityByName(state.coachNationality);
    return CoachProfile(
      name: state.coachName,
      nationalityName: nationality.nameRu,
      nationalityIso3: nationality.iso3,
      age: state.coachAge,
    );
  }

  Future<void> _openClub(BuildContext context, String clubId) async {
    if (clubId == widget.clubId) return;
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
    final data = widget.data;
    final career = widget.career;
    final club = data.clubById(widget.clubId);
    final tabs = _tabs;
    final selectedIndex = tabs.indexWhere((tab) => tab.id == _tabId);
    final phone = usePhoneLayout(context);
    final landscapePhone = usePhoneLandscapeLayout(context);
    if (club == null) {
      return Scaffold(
        key: ValueKey('club-screen-${widget.clubId}'),
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(phone ? 8 : 12, phone ? (landscapePhone ? 3 : 5) : 8, phone ? 8 : 12, phone ? (landscapePhone ? 4 : 6) : 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const WorldHeader(title: ArbStrings.ui_177, subtitle: ArbStrings.ui_224, icon: Icons.shield_outlined),
                Expanded(
                  child: Center(
                    child: Text(ArbStrings.ui_224, style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final league = data.leagueById(club.leagueId);
    final table = LeagueTable.compute(data, career, club.leagueId);
    final positionIndex = table.indexWhere((row) => row.clubId == club.id);
    final row = positionIndex >= 0 ? table[positionIndex] : null;
    final strength = dynamicSquadOverall(data, career, club.id);
    final roster = clubRoster(data, career, club.id);
    final clubState = career.clubState(club.id);
    final managerLine = ClubStrategyEngine.managerLine(data, career, club.id);
    final primary = colorFromHex(club.colors.primary);
    final secondary = colorFromHex(club.colors.secondary);
    final pills = <Widget>[
      MetricPill(label: ArbStrings.ui_815, value: row == null ? '—' : ArbStrings.ui_929((positionIndex + 1)), valueColor: AppColors.accent),
      SizedBox(width: phone ? 4 : 6),
      MetricPill(label: ArbStrings.ui_816, value: row == null ? '0' : '${row.points}'),
      SizedBox(width: phone ? 4 : 6),
      MetricPill(label: ArbStrings.ui_817, value: row == null ? '0' : '${row.played}'),
      SizedBox(width: phone ? 4 : 6),
      MetricPill(label: ArbStrings.ui_818, value: '$strength', valueColor: ratingColor(strength)),
      SizedBox(width: phone ? 4 : 6),
      MetricPill(label: ArbStrings.ui_192, value: '${roster.length}'),
      SizedBox(width: phone ? 4 : 6),
      MetricPill(
        label: ArbStrings.ui_49,
        value: (career.clubReputationChange[club.id] ?? 0) == 0
            ? '${club.reputation}'
            : '${club.reputation} ${(career.clubReputationChange[club.id] ?? 0) > 0 ? '▲' : '▼'}${(career.clubReputationChange[club.id] ?? 0).abs()}',
        valueColor: (career.clubReputationChange[club.id] ?? 0) > 0
            ? AppColors.accent
            : ((career.clubReputationChange[club.id] ?? 0) < 0 ? AppColors.danger : null),
      ),
      if (club.id == career.clubId && clubState != null) ...[
        SizedBox(width: phone ? 4 : 6),
        MetricPill(label: ArbStrings.ui_201, value: formatEuro(clubState.transferBudgetEur), valueColor: AppColors.accent),
      ],
    ];
    return Scaffold(
      key: ValueKey('club-screen-${club.id}'),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            phone ? 8 : 12,
            phone ? (landscapePhone ? 3 : 5) : 8,
            phone ? 8 : 12,
            phone ? (landscapePhone ? 4 : 6) : 10,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (landscapePhone)
                _buildLandscapeHeader(
                  context,
                  club: club,
                  league: league,
                  career: career,
                  primary: primary,
                  secondary: secondary,
                  pills: pills,
                )
              else ...[
                WorldHeader(
                  title: club.name,
                  subtitle: ArbStrings.ui_1163((league?.name ?? ''), (countryNameRu(club.country)), (career.season)),
                  icon: Icons.shield_outlined,
                  trailing: club.id == career.clubId
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            ArbStrings.ui_814,
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: AppColors.accent, letterSpacing: 0.4),
                          ),
                        )
                      : null,
                ),
                SizedBox(height: phone ? 4 : 6),
                Row(
                  children: [
                    ClubBadge(
                      asset: club.badgeAsset,
                      name: club.name,
                      primary: primary,
                      secondary: secondary,
                      size: phone ? 34 : 44,
                    ),
                    SizedBox(width: phone ? 6 : 8),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: pills),
                      ),
                    ),
                  ],
                ),
              ],
              Padding(
                padding: EdgeInsets.only(top: phone ? 2 : 4),
                child: Text(
                  managerLine,
                  key: const ValueKey('club-manager-line'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.15),
                ),
              ),
              SizedBox(height: phone ? (landscapePhone ? 2 : 4) : 6),
              WorldTabBar(
                tabs: tabs.map((tab) => tab.label).toList(),
                selected: selectedIndex < 0 ? 0 : selectedIndex,
                onSelected: (index) {
                  final tab = tabs[index];
                  setState(() {
                    _tabId = tab.id;
                    _visitedTabs.add(tab.id);
                  });
                },
                keyPrefix: 'club',
              ),
              SizedBox(height: phone ? (landscapePhone ? 3 : 4) : 6),
              Expanded(
                child: IndexedStack(
                  index: selectedIndex < 0 ? 0 : selectedIndex,
                  sizing: StackFit.expand,
                  children: [
                    for (final tab in tabs)
                      _visitedTabs.contains(tab.id)
                          ? _buildTabBody(context, club, tab.id)
                          : const SizedBox.shrink(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Компактная однострочная шапка клуба на телефоне в ландшафте: возврат,
  /// эмблема, название, отметка своего клуба и прокручиваемые метрики.
  Widget _buildLandscapeHeader(
    BuildContext context, {
    required Club club,
    required League? league,
    required CareerState career,
    required Color primary,
    required Color secondary,
    required List<Widget> pills,
  }) {
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          Tooltip(
            message: ArbStrings.back,
            child: Material(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(9),
              child: InkWell(
                key: const ValueKey('club-landscape-back'),
                onTap: () => Navigator.of(context).maybePop(),
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Icon(Icons.arrow_back_rounded, size: 17),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          ClubBadge(
            asset: club.badgeAsset,
            name: club.name,
            primary: primary,
            secondary: secondary,
            size: 30,
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  club.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, height: 1.05),
                ),
                Text(
                  '${league?.name ?? ''} · ${countryNameRu(club.country)} · ${career.season}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.1),
                ),
              ],
            ),
          ),
          if (club.id == career.clubId) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
              ),
              child: Text(
                ArbStrings.ui_814,
                style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: AppColors.accent, letterSpacing: 0.3),
              ),
            ),
          ],
          const SizedBox(width: 6),
          Expanded(
            flex: 6,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: pills),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBody(BuildContext context, Club club, String tabId) {
    switch (tabId) {
      case 'tactics':
        return TacticsScreen(
          data: widget.data,
          career: widget.career,
          embedded: true,
          onSaved: _onEmbeddedChanged,
        );
      case 'training':
        return TrainingScreen(
          data: widget.data,
          career: widget.career,
          embedded: true,
          onSaved: _onTrainingSaved,
        );
      case 'calendar':
        return _buildCalendar(context, club);
      case 'stats':
        return _buildStats(context, club);
      case 'transfers':
        if (_isOwnClub) {
          return TransfersScreen(
            data: widget.data,
            career: widget.career,
            onChanged: _onEmbeddedChanged,
            embedded: true,
          );
        }
        return _buildTransfers(context, club);
      case 'trophies':
        return TrophyRoomScreen(
          data: widget.data,
          career: widget.career,
          clubId: club.id,
          embedded: true,
        );
      case 'finance':
        return FinanceScreen(
          data: widget.data,
          career: widget.career,
          embedded: true,
          onChanged: _onEmbeddedChanged,
        );
      case 'board':
        return BoardScreen(
          data: widget.data,
          career: widget.career,
          embedded: true,
        );
      case 'staff':
        return AdvisorScreen(
          data: widget.data,
          career: widget.career,
          onChanged: _onEmbeddedChanged,
          embedded: true,
        );
      case 'history':
        return _buildHistory(context, club);
      default:
        if (_isOwnClub) {
          return SquadScreen(
            data: widget.data,
            club: club,
            coach: _coachProfile(),
            career: widget.career,
            onCareerChanged: _onEmbeddedChanged,
            embedded: true,
          );
        }
        return _buildSquad(context, club);
    }
  }

  Widget _buildSquad(BuildContext context, Club club) {
    final data = widget.data;
    final career = widget.career;
    final all = clubRoster(data, career, club.id);
    final players = _positionFilter == 'ALL'
        ? all
        : all.where((player) => player.positionGroup == _positionFilter).toList();
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_1164((players.length)), icon: Icons.groups_2_outlined),
          const SizedBox(height: 5),
          SizedBox(
            height: 28,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _filterChip('ALL', ArbStrings.ui_407),
                _filterChip('GK', ArbStrings.ui_519),
                _filterChip('DEF', ArbStrings.ui_520),
                _filterChip('MID', ArbStrings.ui_521),
                _filterChip('FWD', ArbStrings.ui_522),
              ],
            ),
          ),
          const SizedBox(height: 5),
          const _SquadHeader(),
          const SizedBox(height: 2),
          Expanded(
            child: players.isEmpty
                ? Center(
                    child: Text(ArbStrings.ui_536, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: players.length,
                    itemBuilder: (context, index) {
                      final player = players[index];
                      final ps = career.playerState(player.id);
                      return _SquadRow(
                        key: ValueKey('club-player-${player.id}'),
                        player: player,
                        ps: ps,
                        onTap: () => _openPlayer(context, player.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String key, String label) {
    final selected = _positionFilter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 5),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _positionFilter = key),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.55) : AppColors.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? AppColors.accent : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCalendar(BuildContext context, Club club) {
    final fixtures = clubFixtures(widget.data, widget.career, club.id);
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
                    child: Text(ArbStrings.ui_819, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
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
                        showCompetition: true,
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

  Widget _buildStats(BuildContext context, Club club) {
    final data = widget.data;
    final career = widget.career;
    final stats = StatisticsEngine.clubSeasonStats(data, career, club.id);
    final players = StatisticsEngine.clubPlayerStats(data, career, club.id)
        .where((entry) => entry.appearances > 0)
        .toList();
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_820, icon: Icons.bar_chart_rounded),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              MetricPill(label: ArbStrings.ui_821, value: '${stats.players}'),
              MetricPill(label: ArbStrings.ui_822, value: '${stats.appearances}'),
              MetricPill(label: ArbStrings.ui_322, value: '${stats.goals}', valueColor: AppColors.accent),
              MetricPill(label: ArbStrings.ui_557, value: '${stats.assists}', valueColor: AppColors.teal),
              MetricPill(label: ArbStrings.ui_558, value: '${stats.yellowCards}', valueColor: AppColors.warning),
              MetricPill(label: ArbStrings.ui_559, value: '${stats.redCards}', valueColor: AppColors.danger),
              MetricPill(
                label: ArbStrings.ui_556,
                value: stats.averageRating > 0 ? stats.averageRating.toStringAsFixed(2) : '—',
              ),
            ],
          ),
          const SizedBox(height: 7),
          const SectionTitle(ArbStrings.ui_823, icon: Icons.star_outline_rounded),
          const SizedBox(height: 4),
          Expanded(
            child: players.isEmpty
                ? Center(
                    child: Text(
                      ArbStrings.ui_824,
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: players.length,
                    itemBuilder: (context, index) {
                      final entry = players[index];
                      final player = data.playerById(entry.playerId);
                      if (player == null) return const SizedBox.shrink();
                      return WorldPlayerTile(
                        leadingNumber: index + 1,
                        player: player,
                        subtitle: ArbStrings.ui_1166((entry.appearances), (entry.goals), (_goalsWord(entry.goals)), (entry.assists), (_assistsWord(entry.assists))),
                        trailing: Text(
                          entry.averageRating > 0 ? entry.averageRating.toStringAsFixed(2) : '—',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: ratingColor((entry.averageRating * 10).round()),
                          ),
                        ),
                        onTap: () => _openPlayer(context, entry.playerId),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransfers(BuildContext context, Club club) {
    final data = widget.data;
    final career = widget.career;
    final records = career.transferHistory
        .where((record) => record.fromClubId == club.id || record.toClubId == club.id)
        .toList()
        .reversed
        .toList();
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_1167((records.length)), icon: Icons.swap_horiz_rounded),
          const SizedBox(height: 4),
          Expanded(
            child: records.isEmpty
                ? Center(
                    child: Text(ArbStrings.ui_825, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: records.length,
                    itemBuilder: (context, index) {
                      final record = records[index];
                      final player = data.playerById(record.playerId);
                      final incoming = record.toClubId == club.id;
                      final fromName = record.fromClubId == null
                          ? ArbStrings.ui_684
                          : (data.clubById(record.fromClubId!)?.shortName ?? '—');
                      final toName = data.clubById(record.toClubId)?.shortName ?? '—';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Material(
                          color: AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: player == null ? null : () => _openPlayer(context, player.id),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 64,
                                    child: Text(
                                      formatDateRu(record.date),
                                      style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                                    ),
                                  ),
                                  Icon(
                                    record.isLoan
                                        ? Icons.swap_horiz_rounded
                                        : (incoming ? Icons.login_rounded : Icons.logout_rounded),
                                    size: 15,
                                    color: record.isLoan ? AppColors.info : (incoming ? AppColors.accent : AppColors.danger),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          player?.shortName ?? ArbStrings.ui_531,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                                        ),
                                        Text(
                                          '$fromName → $toName',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    record.isLoan
                                        ? ArbStrings.ui_734
                                        : (record.fromClubId == null ? ArbStrings.ui_684 : formatEuro(record.feeEur)),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: record.isLoan ? AppColors.info : AppColors.accent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistory(BuildContext context, Club club) {
    final archives = widget.career.seasonHistory.reversed.toList();
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_1168((archives.length)), icon: Icons.emoji_events_outlined),
          const SizedBox(height: 4),
          Expanded(
            child: archives.isEmpty
                ? Center(
                    child: Text(
                      ArbStrings.ui_826,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: archives.length,
                    itemBuilder: (context, index) {
                      final archive = archives[index];
                      final lines = <String>[];
                      for (final comp in archive.competitions.values) {
                        for (final row in comp.standings) {
                          if (row.clubId == club.id) {
                            lines.add(ArbStrings.ui_1169((comp.name), (row.position), (row.points), (row.won), (row.drawn), (row.lost), (row.goalsFor), (row.goalsAgainst)));
                            break;
                          }
                        }
                        if (comp.winnerClubId == club.id) {
                          lines.add(ArbStrings.ui_1170((comp.name)));
                        }
                      }
                      final awards = archive.awards;
                      if (awards.playerOfSeasonClubId == club.id && awards.playerOfSeasonName.isNotEmpty) {
                        lines.add(ArbStrings.ui_1171((awards.playerOfSeasonName)));
                      }
                      if (awards.topScorerClubId == club.id && awards.topScorerName.isNotEmpty) {
                        lines.add(ArbStrings.ui_1172((awards.topScorerName), (awards.topScorerGoals)));
                      }
                      if (awards.youngPlayerClubId == club.id && awards.youngPlayerName.isNotEmpty) {
                        lines.add(ArbStrings.ui_1173((awards.youngPlayerName)));
                      }
                      if (lines.isEmpty) lines.add(ArbStrings.ui_827);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 5),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              archive.season,
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: AppColors.accent),
                            ),
                            for (final line in lines)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(line, style: TextStyle(fontSize: 10.5, height: 1.25, color: AppColors.text)),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

String _goalsWord(int value) {
  final mod10 = value % 10;
  final mod100 = value % 100;
  if (mod10 == 1 && mod100 != 11) return ArbStrings.ui_368;
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return ArbStrings.ui_828;
  return ArbStrings.ui_829;
}

String _assistsWord(int value) {
  final mod10 = value % 10;
  final mod100 = value % 100;
  if (mod10 == 1 && mod100 != 11) return ArbStrings.ui_830;
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return ArbStrings.ui_831;
  return ArbStrings.ui_832;
}

class _SquadHeader extends StatelessWidget {
  const _SquadHeader();

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: AppColors.textDim);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 5),
      child: Row(
        children: [
          SizedBox(width: 36, child: Text(ArbStrings.ui_833, style: style)),
          Expanded(child: Text(ArbStrings.ui_834, style: style)),
          SizedBox(width: 30, child: Text(ArbStrings.ui_835, textAlign: TextAlign.center, style: style)),
          SizedBox(width: 28, child: Text(ArbStrings.ui_178, textAlign: TextAlign.center, style: style)),
          SizedBox(width: 28, child: Text(ArbStrings.ui_836, textAlign: TextAlign.center, style: style)),
          SizedBox(width: 28, child: Text(ArbStrings.ui_837, textAlign: TextAlign.center, style: style)),
          SizedBox(width: 16),
        ],
      ),
    );
  }
}

class _SquadRow extends StatelessWidget {
  const _SquadRow({super.key, required this.player, required this.ps, required this.onTap});

  final Player player;
  final PlayerState? ps;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final injured = (ps?.injuryWeeks ?? 0) > 0;
    final suspended = (ps?.suspensionMatches ?? 0) > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                PositionPill(position: player.primaryPosition, width: 36),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        player.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        ArbStrings.ui_1268(
                          (ageText(player.age)),
                          (player.nationality.nameRu),
                          (injured ? ArbStrings.ui_1255 : ''),
                          (suspended ? ArbStrings.ui_1256 : ''),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9,
                          color: injured || suspended ? AppColors.danger : AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 30,
                  child: Text(
                    '${player.overall}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: ratingColor(player.overall)),
                  ),
                ),
                SizedBox(width: 28, child: _num('${ps?.appearances ?? 0}')),
                SizedBox(width: 28, child: _num('${ps?.goals ?? 0}')),
                SizedBox(width: 28, child: _num('${ps?.assists ?? 0}')),
                const SizedBox(width: 12),
                Icon(Icons.chevron_right_rounded, size: 15, color: AppColors.textDim),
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
        style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
      );
}
