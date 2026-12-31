import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/charts.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../start/coach_profile.dart';
import 'player_actions_dialog.dart';

import '../../l10n/arb_consts.dart';
class SquadScreen extends StatefulWidget {
  const SquadScreen({
    super.key,
    required this.data,
    required this.club,
    required this.coach,
    this.career,
    this.onCareerChanged,
    this.embedded = false,
  });

  final GameData data;
  final Club club;
  final CoachProfile coach;
  final CareerState? career;
  final Future<void> Function()? onCareerChanged;

  /// Встроенный режим: без собственного Scaffold, шапки и кнопки «Назад».
  final bool embedded;

  @override
  State<SquadScreen> createState() => _SquadScreenState();
}

class _SquadScreenState extends State<SquadScreen> {
  final TextEditingController _searchController = TextEditingController();

  String? _selectedPlayerId;
  String _positionFilter = 'ALL';
  String _sort = 'overall';
  String _search = '';
  bool _expiringOnly = false;
  bool _showPhoneDetail = false;

  @override
  void initState() {
    super.initState();
    final players = _filteredPlayers;
    if (players.isNotEmpty) _selectedPlayerId = players.first.id;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Player> get _allPlayers {
    final career = widget.career;
    if (career == null) return widget.data.playersOfClub(widget.club.id);
    final result = <Player>[];
    for (final entry in career.players.entries) {
      if (entry.value.clubId != widget.club.id) continue;
      final player = widget.data.playerById(entry.key);
      if (player != null) result.add(player);
    }
    return result;
  }

  Future<void> _openPlayerActions(Player player) async {
    final career = widget.career;
    if (career == null) return;
    await showPlayerActionsDialog(
      context,
      data: widget.data,
      career: career,
      playerId: player.id,
      onChanged: widget.onCareerChanged,
    );
    if (!mounted) return;
    setState(() {
      final availableIds = _allPlayers.map((p) => p.id).toSet();
      if (_selectedPlayerId == null || !availableIds.contains(_selectedPlayerId)) {
        final visible = _filteredPlayers;
        _selectedPlayerId = visible.isNotEmpty ? visible.first.id : null;
      }
    });
  }

  List<Player> get _filteredPlayers {
    var list = [..._allPlayers];
    if (_positionFilter != 'ALL') {
      list = list.where((p) => p.positionGroup == _positionFilter).toList();
    }
    if (_expiringOnly) {
      list = list.where(_isExpiring).toList();
    }
    final query = _search.trim().toLowerCase();
    if (query.isNotEmpty) {
      list = list
          .where((p) =>
              p.name.toLowerCase().contains(query) ||
              p.shortName.toLowerCase().contains(query))
          .toList();
    }
    list.sort((a, b) {
      switch (_sort) {
        case 'name':
          return a.shortName.compareTo(b.shortName);
        case 'age':
          return a.age.compareTo(b.age);
        case 'value':
          return b.marketValueEur.compareTo(a.marketValueEur);
        case 'wage':
          return b.weeklyWageEur.compareTo(a.weeklyWageEur);
        case 'contract':
          final aUntil = _playerState(a)?.contractUntil ?? a.contractUntil;
          final bUntil = _playerState(b)?.contractUntil ?? b.contractUntil;
          return aUntil.compareTo(bUntil);
        default:
          return b.overall.compareTo(a.overall);
      }
    });
    return list;
  }

  String _contractUntilOf(Player player) =>
      _playerState(player)?.contractUntil ?? player.contractUntil;

  bool _isExpiring(Player player) {
    final career = widget.career;
    if (career == null) return false;
    return ContractEngine.isExpiring(career.date, _contractUntilOf(player));
  }

  String? _expiringStatus(Player player) {
    final career = widget.career;
    if (career == null) return null;
    final until = _contractUntilOf(player);
    if (!ContractEngine.isExpiring(career.date, until)) return null;
    return ContractEngine.statusLabel(career.date, until);
  }

  Player? get _selectedPlayer {
    final id = _selectedPlayerId;
    if (id == null) return null;
    return widget.data.playerById(id);
  }

  PlayerState? _playerState(Player player) => widget.career?.playerState(player.id);

  void _ensureSelection() {
    final visible = _filteredPlayers;
    if (visible.isEmpty) return;
    if (_selectedPlayerId == null || !visible.any((p) => p.id == _selectedPlayerId)) {
      _selectedPlayerId = visible.first.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedPlayer;
    final phone = usePhoneLayout(context);
    final Widget body;
    if (phone) {
      // На телефоне список и карточка игрока занимают весь экран по очереди:
      // касание по строке открывает подробную карточку с кнопкой возврата.
      if (_showPhoneDetail && selected != null) {
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Material(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    key: const ValueKey('squad-phone-back'),
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => setState(() => _showPhoneDetail = false),
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.arrow_back_rounded, size: 16, color: AppColors.accent),
                          const SizedBox(width: 5),
                          Text(
                            ArbStrings.ui_284,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    selected.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Expanded(child: _buildPlayerPanel(context, selected)),
          ],
        );
      } else {
        body = _buildSquadPanel(context);
      }
    } else {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 6, child: _buildSquadPanel(context)),
          const SizedBox(width: 10),
          Expanded(flex: 5, child: _buildPlayerPanel(context, selected)),
        ],
      );
    }
    if (widget.embedded) return body;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(phone ? 8 : 12, phone ? 6 : 8, phone ? 8 : 12, phone ? 8 : 10),
          child: Column(
            children: [
              _buildHeader(context),
              SizedBox(height: phone ? 6 : 8),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }

  /// Динамическая сила состава: средний рейтинг лучших 11 игроков клуба
  /// по текущему состоянию карьеры (с учётом трансферов и развития).
  int _squadOverall(Club club) {
    final career = widget.career;
    if (career == null) return club.squadOverall;
    final players = <Player>[];
    for (final entry in career.players.entries) {
      if (entry.value.clubId != club.id) continue;
      final player = widget.data.playerById(entry.key);
      if (player != null) players.add(player);
    }
    if (players.isEmpty) return club.squadOverall;
    players.sort((a, b) => b.overall.compareTo(a.overall));
    final top = players.take(11).toList();
    return (top.fold<int>(0, (sum, p) => sum + p.overall) / top.length).round();
  }

  Widget _buildHeader(BuildContext context) {
    final club = widget.club;
    final league = widget.data.leagueById(club.leagueId);
    final primary = colorFromHex(club.colors.primary);
    final secondary = colorFromHex(club.colors.secondary);
    final career = widget.career;
    final clubState = career?.clubState(club.id);
    final transferBudget = clubState?.transferBudgetEur ?? club.transferBudgetEur;
    final wageBudget = clubState?.wageBudgetEurPerWeek ?? club.wageBudgetEurPerWeek;
    final wageBill = career == null ? null : TransferEngine.wageBill(career, club.id);
    final squadOverall = _squadOverall(club);
    final coachName = career?.coachName ?? widget.coach.name;
    return Row(
      children: [
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: ArbStrings.back,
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
        ClubBadge(
          asset: club.badgeAsset,
          name: club.name,
          primary: primary,
          secondary: secondary,
          size: 42,
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                club.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, height: 1.05),
              ),
              const SizedBox(height: 2),
              Text(
                ArbStrings.ui_1052((league?.name ?? ''), (coachName)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 4,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Row(
              children: [
                MetricPill(
                  label: ArbStrings.ui_284,
                  value: '$squadOverall',
                  icon: Icons.groups_outlined,
                  valueColor: ratingColor(squadOverall),
                ),
                const SizedBox(width: 6),
                MetricPill(
                  label: ArbStrings.ui_201,
                  value: formatEuro(transferBudget),
                  icon: Icons.swap_horiz_rounded,
                  valueColor: AppColors.accent,
                ),
                const SizedBox(width: 6),
                MetricPill(
                  label: ArbStrings.ui_202,
                  value: wageBill == null
                      ? ArbStrings.ui_933((formatEuro(wageBudget)))
                      : '${formatEuro(wageBill)}/${formatEuro(wageBudget)}',
                  icon: Icons.payments_outlined,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSquadPanel(BuildContext context) {
    final phone = usePhoneLayout(context);
    final players = _filteredPlayers;
    final expiringCount = widget.career == null
        ? 0
        : _allPlayers.where(_isExpiring).length;
    return Panel(
      padding: EdgeInsets.fromLTRB(phone ? 8 : 10, phone ? 7 : 8, phone ? 8 : 10, phone ? 7 : 8),
      child: Column(
        children: [
          SizedBox(
            height: phone ? 36 : 30,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _filterChip('ALL', ArbStrings.ui_407),
                const SizedBox(width: 5),
                _filterChip('GK', ArbStrings.ui_519),
                const SizedBox(width: 5),
                _filterChip('DEF', ArbStrings.ui_520),
                const SizedBox(width: 5),
                _filterChip('MID', ArbStrings.ui_521),
                const SizedBox(width: 5),
                _filterChip('FWD', ArbStrings.ui_522),
                if (widget.career != null) ...[
                  const SizedBox(width: 5),
                  _expiringChip(expiringCount),
                ],
              ],
            ),
          ),
          SizedBox(height: phone ? 5 : 6),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: phone ? 38 : 34,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) {
                      setState(() {
                        _search = value;
                        _ensureSelection();
                      });
                    },
                    style: const TextStyle(fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: ArbStrings.ui_523,
                      prefixIcon: Icon(Icons.search, size: 16, color: AppColors.textMuted),
                      prefixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: phone ? 116 : 138,
                height: phone ? 38 : 34,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _sort,
                    isDense: true,
                    isExpanded: true,
                    dropdownColor: AppColors.surfaceHigh,
                    icon: Icon(Icons.swap_vert, size: 15, color: AppColors.textMuted),
                    style: TextStyle(fontSize: phone ? 12 : 11.5, color: AppColors.text, fontWeight: FontWeight.w600),
                    items: const [
                      DropdownMenuItem(value: 'overall', child: Text(ArbStrings.ui_524, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'name', child: Text(ArbStrings.ui_525, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'age', child: Text(ArbStrings.ui_526, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'value', child: Text(ArbStrings.ui_527, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'wage', child: Text(ArbStrings.ui_528, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'contract', child: Text(ArbStrings.ui_529, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _sort = value;
                        _ensureSelection();
                      });
                    },
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: phone ? 5 : 6),
          if (!phone) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  SizedBox(width: 20, child: _HeaderCell('#')),
                  SizedBox(width: 34, child: _HeaderCell(ArbStrings.ui_530)),
                  SizedBox(width: 14),
                  Expanded(child: _HeaderCell(ArbStrings.ui_531)),
                  SizedBox(width: 24, child: _HeaderCell(ArbStrings.ui_532, center: true)),
                  SizedBox(width: 30, child: _HeaderCell(ArbStrings.ui_533, center: true)),
                  SizedBox(width: 46, child: _HeaderCell(ArbStrings.ui_534, right: true)),
                  SizedBox(width: 52, child: _HeaderCell(ArbStrings.ui_535, right: true)),
                ],
              ),
            ),
            const SizedBox(height: 2),
          ],
          Expanded(
            child: players.isEmpty
                ? Center(
                    child: Text(
                      ArbStrings.ui_536,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: players.length,
                    itemBuilder: (context, index) {
                      final player = players[index];
                      return _PlayerRow(
                        player: player,
                        squadNumber: _playerState(player)?.squadNumber,
                        morale: _playerState(player)?.morale ?? player.morale,
                        expiringLabel: _expiringStatus(player),
                        selected: player.id == _selectedPlayerId,
                        onTap: () => setState(() {
                          _selectedPlayerId = player.id;
                          if (phone) _showPhoneDetail = true;
                        }),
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
    final phone = usePhoneLayout(context);
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: phone ? MaterialTapTargetSize.padded : MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.symmetric(horizontal: phone ? 6 : 4),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      selectedColor: AppColors.accent.withValues(alpha: 0.15),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(
        color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      label: Text(
        label,
        style: TextStyle(
          fontSize: phone ? 12 : 11,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: selected ? AppColors.accent : AppColors.textMuted,
        ),
      ),
      onSelected: (_) {
        setState(() {
          _positionFilter = key;
          _ensureSelection();
        });
      },
    );
  }

  Widget _expiringChip(int count) {
    final selected = _expiringOnly;
    final phone = usePhoneLayout(context);
    return ChoiceChip(
      key: const ValueKey('squad-filter-expiring'),
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: phone ? MaterialTapTargetSize.padded : MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.symmetric(horizontal: phone ? 6 : 4),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      selectedColor: AppColors.warning.withValues(alpha: 0.18),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(
        color: selected ? AppColors.warning : AppColors.border,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.event_busy_rounded,
            size: 12,
            color: count > 0 ? AppColors.warning : AppColors.textDim,
          ),
          const SizedBox(width: 3),
          Text(
            ArbStrings.ui_1053((count)),
            style: TextStyle(
              fontSize: phone ? 12 : 11,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              color: selected ? AppColors.warning : AppColors.textMuted,
            ),
          ),
        ],
      ),
      onSelected: (_) {
        setState(() {
          _expiringOnly = !_expiringOnly;
          _ensureSelection();
        });
      },
    );
  }

  Widget _buildPlayerPanel(BuildContext context, Player? player) {
    if (player == null) {
      return Panel(
        child: Center(
          child: Text(
            ArbStrings.ui_537,
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ),
      );
    }

    final club = widget.club;
    final primary = colorFromHex(club.colors.primary);
    final secondary = colorFromHex(club.colors.secondary);
    final ps = _playerState(player);
    final morale = ps?.morale ?? player.morale;
    final fitness = ps?.fitness ?? player.fitness;
    final form = ps?.form ?? player.form;
    final marketValue = ps?.marketValueEur ?? player.marketValueEur;
    final weeklyWage = ps?.weeklyWageEur ?? player.weeklyWageEur;
    final contractUntil = ps?.contractUntil ?? player.contractUntil;
    final contractExpiring = widget.career != null &&
        ContractEngine.isExpiring(widget.career!.date, contractUntil);
    final contractStatus = contractExpiring
        ? ContractEngine.statusLabel(widget.career!.date, contractUntil)
        : null;
    final squadNumber = ps?.squadNumber ?? player.squadNumber;
    final groupTitles = <AttributeGroup, String>{
      AttributeGroup.goalkeeping: ArbStrings.ui_538,
      AttributeGroup.technical: ArbStrings.ui_539,
      AttributeGroup.mental: ArbStrings.ui_540,
      AttributeGroup.physical: ArbStrings.ui_541,
    };
    final groups = <AttributeGroup>[
      if (player.isGoalkeeper) AttributeGroup.goalkeeping,
      AttributeGroup.technical,
      AttributeGroup.mental,
      AttributeGroup.physical,
    ];

    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PlayerAvatar(
                  seed: player.id,
                  primary: primary,
                  secondary: secondary,
                  size: 78,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        player.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, height: 1.05),
                      ),
                      if (player.name != player.shortName) ...[
                        const SizedBox(height: 1),
                        Text(
                          player.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textDim),
                        ),
                      ],
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          FlagIcon(iso3: player.nationality.iso3, size: 17),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '${player.nationality.nameRu} · ${ageText(player.age)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 7,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          RatingBadge(value: player.overall, size: 34),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(ArbStrings.ui_542, style: TextStyle(fontSize: 9, color: AppColors.textDim)),
                              Text(
                                '${player.potential}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: ratingColor(player.potential),
                                ),
                              ),
                            ],
                          ),
                          if (player.isGenerated)
                            _Tag(text: ArbStrings.ui_543, color: AppColors.warning),
                          if (ps?.loanParentClubId != null)
                            _Tag(text: ArbStrings.ui_544, color: AppColors.info),
                          if (contractExpiring)
                            _Tag(text: ArbStrings.ui_545, color: AppColors.warning),
                          if (ps?.promisedRole == 'starter')
                            _Tag(text: ArbStrings.ui_546, color: AppColors.accent),
                          if ((ps?.injuryWeeks ?? 0) > 0)
                            _Tag(text: ArbStrings.ui_500, color: AppColors.danger),
                          if ((ps?.suspensionMatches ?? 0) > 0)
                            _Tag(text: ArbStrings.ui_501, color: AppColors.danger),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                MetricPill(label: ArbStrings.ui_547, value: positionLabel(player.primaryPosition)),
                MetricPill(label: ArbStrings.ui_548, value: formatEuro(marketValue)),
                MetricPill(label: ArbStrings.ui_496, value: formatWage(weeklyWage)),
                MetricPill(
                  label: ArbStrings.ui_497,
                  value: _contractYear(contractUntil),
                  valueColor: contractExpiring ? AppColors.warning : null,
                ),
                if (contractStatus != null)
                  MetricPill(
                    label: ArbStrings.ui_549,
                    value: contractStatus,
                    icon: Icons.event_busy_rounded,
                    valueColor: AppColors.warning,
                  ),
                MetricPill(label: ArbStrings.ui_550, value: formatHeight(player.heightCm)),
                MetricPill(label: ArbStrings.ui_551, value: ArbStrings.ui_1054((player.weightKg))),
                MetricPill(label: ArbStrings.ui_552, value: formatFoot(player.preferredFoot)),
                MetricPill(label: ArbStrings.ui_553, value: '${squadNumber ?? '—'}'),
                MetricPill(label: ArbStrings.ui_408, value: '${ps?.appearances ?? 0}'),
                MetricPill(label: ArbStrings.ui_554, value: '${ps?.starts ?? 0}'),
                MetricPill(label: ArbStrings.ui_555, value: '${ps?.minutesPlayed ?? 0}'),
                MetricPill(
                  label: ArbStrings.ui_556,
                  value: (ps?.ratingCount ?? 0) > 0 ? ps!.averageRating.toStringAsFixed(2) : '—',
                  valueColor: (ps?.ratingCount ?? 0) > 0
                      ? ratingColor((ps!.averageRating * 10).round())
                      : AppColors.textMuted,
                ),
                MetricPill(label: ArbStrings.ui_322, value: '${ps?.goals ?? 0}'),
                MetricPill(label: ArbStrings.ui_557, value: '${ps?.assists ?? 0}'),
                MetricPill(label: ArbStrings.ui_558, value: '${ps?.yellowCards ?? 0}'),
                MetricPill(label: ArbStrings.ui_559, value: '${ps?.redCards ?? 0}'),
                if ((ps?.injuryWeeks ?? 0) > 0)
                  MetricPill(
                    label: ArbStrings.ui_500,
                    value: ArbStrings.ui_1048((ps!.injuryWeeks)),
                    icon: Icons.medical_services_outlined,
                    valueColor: AppColors.danger,
                  ),
                if ((ps?.suspensionMatches ?? 0) > 0)
                  MetricPill(
                    label: ArbStrings.ui_501,
                    value: ArbStrings.ui_1049((ps!.suspensionMatches)),
                    icon: Icons.block_outlined,
                    valueColor: AppColors.danger,
                  ),
              ],
            ),
            Builder(
              builder: (context) {
                final labels = {for (final def in player.displayAttributes) def.key: def.label};
                final keys = player.isGoalkeeper
                    ? const ['reflexes', 'handling', 'oneOnOnes', 'aerialReach', 'kicking', 'commandOfArea']
                    : player.positionGroup == 'DEF'
                        ? const ['tackling', 'marking', 'heading', 'strength', 'pace', 'positioning']
                        : player.positionGroup == 'MID'
                            ? const ['passing', 'dribbling', 'vision', 'stamina', 'firstTouch', 'decisions']
                            : const ['finishing', 'pace', 'dribbling', 'offTheBall', 'composure', 'longShots'];
                final radar = <String, double>{
                  for (final key in keys)
                    if (labels[key] != null) labels[key]!: (player.attributeValue(key) ?? 0).toDouble(),
                };
                if (radar.length < 3) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Center(child: RadarChart(attributes: radar, size: 140)),
                );
              },
            ),
            if (contractExpiring) ...[
              const SizedBox(height: 7),
              Container(
                key: const ValueKey('squad-contract-warning'),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.event_busy_rounded, size: 15, color: AppColors.warning),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        ArbStrings.ui_1055((contractStatus ?? ArbStrings.ui_1230), (ContractEngine.formatDateRu(contractUntil))),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (widget.career != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  height: 32,
                  child: OutlinedButton.icon(
                    onPressed: () => _openPlayerActions(player),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                    icon: Icon(Icons.forum_outlined, size: 15, color: AppColors.accent),
                    label: const Text(ArbStrings.ui_560),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            StatusBar(
              label: ArbStrings.ui_495,
              value: morale,
              color: moraleColor(morale),
              suffix: moraleText(morale),
            ),
            const SizedBox(height: 4),
            StatusBar(
              label: ArbStrings.ui_541,
              value: fitness,
              color: fitnessColor(fitness),
              suffix: '${fitness.round()}%',
            ),
            const SizedBox(height: 4),
            StatusBar(
              label: ArbStrings.ui_265,
              value: (form + 1) * 50,
              color: formColor(form),
              suffix: formText(form),
            ),
            const SizedBox(height: 10),
            for (final group in groups) ...[
              Builder(
                builder: (context) {
                  final defs = player.displayAttributes
                      .where((def) => def.group == group)
                      .toList(growable: false);
                  if (defs.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionTitle(groupTitles[group]!),
                      const SizedBox(height: 3),
                      for (final def in defs)
                        AttributeBar(
                          label: def.label,
                          value: player.attributeValue(def.key) ?? 0,
                          highlight: group == AttributeGroup.goalkeeping,
                        ),
                      const SizedBox(height: 8),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _contractYear(String contractUntil) {
    if (contractUntil.length >= 4) return contractUntil.substring(0, 4);
    return contractUntil.isEmpty ? '—' : contractUntil;
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell(this.text, {this.center = false, this.right = false});

  final String text;
  final bool center;
  final bool right;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      textAlign: center ? TextAlign.center : (right ? TextAlign.right : TextAlign.left),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        color: AppColors.textDim,
      ),
    );
  }
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({
    required this.player,
    required this.morale,
    required this.selected,
    required this.onTap,
    this.expiringLabel,
    this.squadNumber,
  });

  final int? squadNumber;
  final Player player;
  final double morale;
  final bool selected;
  final VoidCallback onTap;
  final String? expiringLabel;

  @override
  Widget build(BuildContext context) {
    final phone = usePhoneLayout(context);
    final posColor = positionColor(player.primaryPosition);
    return Padding(
      padding: EdgeInsets.only(bottom: phone ? 4 : 2),
      child: Material(
        color: selected ? AppColors.accent.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: phone ? 4 : 4, vertical: phone ? 7 : 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: selected ? AppColors.accent.withValues(alpha: 0.45) : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: phone ? 20 : 20,
                  child: Text(
                    '${squadNumber ?? player.squadNumber ?? '-'}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: phone ? 11.5 : 10.5,
                      color: AppColors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                SizedBox(
                  width: phone ? 36 : 34,
                  child: Container(
                    padding: EdgeInsets.symmetric(vertical: phone ? 3 : 2),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: posColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      positionLabel(player.primaryPosition),
                      style: TextStyle(
                        fontSize: phone ? 10 : 8.5,
                        fontWeight: FontWeight.w800,
                        color: posColor,
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: moraleColor(morale),
                  ),
                ),
                Expanded(
                  child: Text(
                    player.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: phone ? 13 : 12,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? AppColors.accent : AppColors.text,
                    ),
                  ),
                ),
                if (expiringLabel != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 2),
                    child: Tooltip(
                      message: ArbStrings.ui_1056((expiringLabel)),
                      child: Icon(
                        Icons.event_busy_rounded,
                        size: 13,
                        color: AppColors.warning,
                      ),
                    ),
                  ),
                SizedBox(
                  width: phone ? 24 : 24,
                  child: Text(
                    '${player.age}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: phone ? 11.5 : 11, color: AppColors.textMuted),
                  ),
                ),
                SizedBox(
                  width: phone ? 32 : 30,
                  child: Center(child: RatingBadge(value: player.overall, size: phone ? 29 : 26)),
                ),
                SizedBox(
                  width: phone ? 45 : 46,
                  child: Text(
                    formatEuro(player.marketValueEur),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: phone ? 11 : 10.5, fontWeight: FontWeight.w600),
                  ),
                ),
                SizedBox(
                  width: phone ? 46 : 52,
                  child: Text(
                    formatEuro(player.weeklyWageEur),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: phone ? 11 : 10.5, color: AppColors.textMuted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}
