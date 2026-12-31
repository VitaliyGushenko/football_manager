import 'dart:async';
import 'dart:math';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/debounce.dart';
import '../../app/theme.dart';
import '../../app/ui/charts.dart';
import '../../app/ui/motion_kit.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../world/club_screen.dart';
import '../world/player_screen.dart';
import 'transfer_history_view.dart';
import 'transfer_offer_dialog.dart';

import '../../l10n/arb_consts.dart';
part 'transfers_widgets.dart';

const int _marketAgeFloor = 15;
const int _marketAgeCeil = 45;
const int _marketOverallFloor = 40;
const int _marketOverallCeil = 99;

class TransfersScreen extends StatefulWidget {
  const TransfersScreen({
    super.key,
    required this.data,
    required this.career,
    this.onChanged,
    this.initialTab = 0,
    this.embedded = false,
  });

  final GameData data;
  final CareerState career;
  final Future<void> Function()? onChanged;
  final int initialTab;

  /// Встроенный режим: без собственного Scaffold, шапки и кнопки «Назад».
  final bool embedded;

  @override
  State<TransfersScreen> createState() => _TransfersScreenState();
}

class _TransfersScreenState extends State<TransfersScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Debouncer _searchDebouncer = Debouncer(const Duration(milliseconds: 50));
  late int _tab;
  String _search = '';
  String _positionFilter = 'ALL';
  int? _minAge;
  int? _maxAge;
  int? _minOverall;
  int? _maxOverall;
  String? _marketSelectedId;
  String? _squadSelectedId;
  bool _phoneDetail = false;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 4);
  }

  @override
  void dispose() {
    _searchDebouncer.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Club? get _club => widget.data.clubById(widget.career.clubId);
  ClubState? get _clubState => widget.career.clubState(widget.career.clubId);
  bool get _windowOpen => TransferCalendar.isOpen(widget.career.date);
  bool get _hasAgeFilter => _minAge != null || _maxAge != null;
  bool get _hasOverallFilter => _minOverall != null || _maxOverall != null;
  int get _activeMarketFilters => (_hasAgeFilter ? 1 : 0) + (_hasOverallFilter ? 1 : 0);

  String _filterRangeLabel(int? min, int? max) {
    if (min != null && max != null) return '$min–$max';
    if (min != null) return ArbStrings.newsTransferMinFrom('$min');
    if (max != null) return ArbStrings.ui_1333('$max');
    return ArbStrings.ui_1325;
  }

  Future<void> _openMarketFilters() async {
    final result = await showDialog<_MarketFilterResult>(
      context: context,
      builder: (_) => _MarketFilterDialog(
        minAge: _minAge,
        maxAge: _maxAge,
        minOverall: _minOverall,
        maxOverall: _maxOverall,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _minAge = result.minAge;
      _maxAge = result.maxAge;
      _minOverall = result.minOverall;
      _maxOverall = result.maxOverall;
      _phoneDetail = false;
    });
  }

  void _clearMarketFilters() {
    setState(() {
      _minAge = null;
      _maxAge = null;
      _minOverall = null;
      _maxOverall = null;
      _phoneDetail = false;
    });
  }

  Future<void> _openClubProfile(String clubId) async {
    if (clubId == widget.career.clubId) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClubScreen(
          data: widget.data,
          career: widget.career,
          clubId: clubId,
          onChanged: _notify,
        ),
      ),
    );
    if (!mounted) return;
    await _notify();
    if (mounted) setState(() {});
  }

  Future<void> _notify() async {
    final callback = widget.onChanged;
    if (callback != null) await callback();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openPlayerProfile(String playerId) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          data: widget.data,
          career: widget.career,
          playerId: playerId,
          onChanged: _notify,
        ),
      ),
    );
    if (!mounted) return;
    await _notify();
    if (mounted) setState(() {});
  }

  List<Player> get _marketPlayers {
    final career = widget.career;
    final query = _search.trim().toLowerCase();
    final result = <Player>[];
    for (final player in widget.data.allPlayers) {
      final ps = career.playerState(player.id);
      if (ps == null) continue;
      if (ps.clubId == career.clubId) continue;
      if (_positionFilter == 'WATCH') {
        if (!career.isWatched(player.id)) continue;
      } else if (_positionFilter == 'FREE') {
        if (ps.clubId != null) continue;
      } else if (_positionFilter != 'ALL' && player.positionGroup != _positionFilter) {
        continue;
      }
      if (query.isNotEmpty &&
          !player.shortName.toLowerCase().contains(query) &&
          !player.name.toLowerCase().contains(query)) {
        continue;
      }
      if (_minAge != null && player.age < _minAge!) continue;
      if (_maxAge != null && player.age > _maxAge!) continue;
      if (_minOverall != null && player.overall < _minOverall!) continue;
      if (_maxOverall != null && player.overall > _maxOverall!) continue;
      result.add(player);
    }
    result.sort((a, b) {
      final byOverall = b.overall.compareTo(a.overall);
      if (byOverall != 0) return byOverall;
      return a.shortName.compareTo(b.shortName);
    });
    return result;
  }

  List<Player> get _squadPlayers {
    final career = widget.career;
    final result = <Player>[];
    for (final entry in career.players.entries) {
      if (entry.value.clubId != career.clubId) continue;
      final player = widget.data.playerById(entry.key);
      if (player != null) result.add(player);
    }
    result.sort((a, b) => b.overall.compareTo(a.overall));
    return result;
  }

  Future<void> _openBuyDialog(Player player) async {
    final bought = await showBuyPlayerDialog(
      context,
      data: widget.data,
      career: widget.career,
      playerId: player.id,
      onChanged: _notify,
    );
    if (!mounted) return;
    if (bought == true) {
      setState(() => _marketSelectedId = null);
      _snack(ArbStrings.ui_1108((player.shortName)));
    } else {
      setState(() {});
    }
  }

  Future<void> _openLoanDialog(Player player) async {
    final loaned = await showLoanPlayerDialog(
      context,
      data: widget.data,
      career: widget.career,
      playerId: player.id,
      onChanged: _notify,
    );
    if (!mounted) return;
    if (loaned == true) {
      setState(() => _marketSelectedId = null);
      _snack(ArbStrings.ui_1109((player.shortName)));
    } else {
      setState(() {});
    }
  }

  Future<void> _openSwapDialog(Player player) async {
    final swapped = await showSwapPlayerDialog(
      context,
      data: widget.data,
      career: widget.career,
      targetPlayerId: player.id,
      onChanged: _notify,
    );
    if (!mounted) return;
    if (swapped == true) {
      setState(() => _marketSelectedId = null);
      _snack(ArbStrings.ui_1110((player.shortName)));
    } else {
      setState(() {});
    }
  }

  void _toggleTransferListed(Player player) {
    final result = TransferEngine.toggleTransferListed(widget.career, player.id);
    setState(() {});
    _snack(result.message);
    if (result.success) _notify();
  }

  void _toggleLoanListed(Player player) {
    final result = TransferEngine.toggleLoanListed(widget.career, player.id);
    setState(() {});
    _snack(result.message);
    if (result.success) _notify();
  }

  void _respondOffer(TransferOffer offer, bool accept) {
    final result = TransferEngine.respondToOffer(
      widget.data,
      widget.career,
      offer.id,
      accept: accept,
    );
    setState(() {});
    _snack(result.message);
    if (result.success) _notify();
  }

  Future<void> _negotiateOffer(TransferOffer offer) async {
    final result = await showCounterOfferDialog(
      context,
      data: widget.data,
      career: widget.career,
      offer: offer,
      onChanged: _notify,
    );
    if (!mounted) return;
    setState(() {});
    if (result != null) {
      if (result.accepted) _snack(result.message);
      await _notify();
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = usePhoneLayout(context);
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildDeadlineBanner(),
          _buildTabs(),
          SizedBox(height: phone ? 5 : 6),
          Expanded(child: _buildBody()),
        ],
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(phone ? 8 : 12, phone ? 5 : 8, phone ? 8 : 12, phone ? 6 : 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(),
              SizedBox(height: phone ? 5 : 6),
              _buildDeadlineBanner(),
              _buildTabs(),
              SizedBox(height: phone ? 5 : 6),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  int? _deadlineDaysLeft() {
    final date = widget.career.date;
    final now = DateTime(date.year, date.month, date.day);
    DateTime? close;
    if (now.month == 7 || now.month == 8) {
      close = DateTime(now.year, 8, 31);
    } else if (now.month == 1 || (now.month == 2 && now.day == 1)) {
      close = DateTime(now.year, 2, 1);
    }
    if (close == null) return null;
    final days = close.difference(now).inDays;
    return days < 0 ? 0 : days;
  }

  /// Сцена дедлайн-дня: обратный отсчёт до закрытия трансферного окна.
  Widget _buildDeadlineBanner() {
    if (widget.embedded || !_windowOpen) return const SizedBox.shrink();
    final days = _deadlineDaysLeft();
    if (days == null) return const SizedBox.shrink();
    final urgent = days <= 3;
    final tint = urgent ? AppColors.danger : AppColors.warning;
    return Container(
      key: const ValueKey('transfer-deadline-banner'),
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [tint.withValues(alpha: 0.18), AppColors.surfaceHigh],
        ),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: tint.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, size: 16, color: tint),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  days == 0 ? ArbStrings.transferDeadlineTitle : ArbStrings.transferDeadlineDays,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                    color: tint,
                  ),
                ),
                Text(
                  TransferCalendar.labelRu(widget.career.date),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          CountUp(
            value: days,
            duration: MotionTokens.dramatic,
            style: AppTypography.display.copyWith(fontSize: 18, color: tint),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final club = _club;
    final clubState = _clubState;
    final wageBill = TransferEngine.wageBill(widget.career, widget.career.clubId);
    final squadSize = TransferEngine.squadSize(widget.career, widget.career.clubId);
    final open = _windowOpen;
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
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(ArbStrings.ui_201, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05)),
              Text(
                '${club?.name ?? ''} · ${TransferCalendar.shortLabelRu(widget.career.date)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  color: open ? AppColors.textMuted : AppColors.warning,
                  fontWeight: open ? FontWeight.w400 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 3,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Row(
              children: [
                MetricPill(
                  label: ArbStrings.ui_201,
                  value: formatEuro(clubState?.transferBudgetEur ?? 0),
                  icon: Icons.swap_horiz_rounded,
                  valueColor: AppColors.accent,
                ),
                const SizedBox(width: 6),
                MetricPill(
                  label: ArbStrings.ui_202,
                  value: '${formatEuro(wageBill)} / ${formatEuro(clubState?.wageBudgetEurPerWeek ?? 0)}',
                  icon: Icons.payments_outlined,
                ),
                const SizedBox(width: 6),
                MetricPill(
                  label: ArbStrings.ui_686,
                  value: '$squadSize/30',
                  icon: Icons.groups_outlined,
                  valueColor: squadSize >= 30 ? AppColors.danger : AppColors.text,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabs() {
    final offers = widget.career.incomingOffers.length;
    final phone = usePhoneLayout(context);
    final chips = <Widget>[
      _tabChip(ArbStrings.ui_30, 0),
      _tabChip(ArbStrings.ui_34, 1),
      _tabChip(ArbStrings.ui_687, 4),
      _tabChip(offers > 0 ? ArbStrings.ui_1111((offers)) : ArbStrings.ui_688, 2),
      _tabChip(ArbStrings.ui_689, 3),
    ];
    if (phone) {
      // На узком экране все вкладки видны сразу в две строки — без скрытой
      // горизонтальной прокрутки.
      return Wrap(spacing: 5, runSpacing: 5, children: chips);
    }
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (var i = 0; i < chips.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            chips[i],
          ],
        ],
      ),
    );
  }

  Widget _tabChip(String label, int index) {
    final selected = _tab == index;
    final phone = usePhoneLayout(context);
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.symmetric(horizontal: phone ? 8 : 6),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      selectedColor: AppColors.accent.withValues(alpha: 0.15),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      label: Text(
        label,
        style: TextStyle(
          fontSize: phone ? 12 : 11.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: selected ? AppColors.accent : AppColors.textMuted,
        ),
      ),
      onSelected: (_) => setState(() {
        _tab = index;
        _phoneDetail = false;
      }),
    );
  }

  Widget _phoneDetailBar(String title, VoidCallback onBack) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Material(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(9),
            child: InkWell(
              key: const ValueKey('transfer-phone-back'),
              borderRadius: BorderRadius.circular(9),
              onTap: onBack,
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
                    Text(ArbStrings.back, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final phone = usePhoneLayout(context);
    if (phone && (_tab == 0 || _tab == 1)) {
      final market = _tab == 0;
      final selectedId = market ? _marketSelectedId : _squadSelectedId;
      final selectedPlayer = selectedId == null ? null : widget.data.playerById(selectedId);
      if (_phoneDetail && selectedPlayer != null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _phoneDetailBar(
              selectedPlayer.shortName,
              () => setState(() => _phoneDetail = false),
            ),
            Expanded(child: market ? _buildMarketDetail() : _buildSquadDetail()),
          ],
        );
      }
      return market ? _buildMarketList() : _buildSquadList();
    }
    switch (_tab) {
      case 0:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 6, child: _buildMarketList()),
            const SizedBox(width: 10),
            Expanded(flex: 5, child: _buildMarketDetail()),
          ],
        );
      case 1:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 6, child: _buildSquadList()),
            const SizedBox(width: 10),
            Expanded(flex: 5, child: _buildSquadDetail()),
          ],
        );
      case 2:
        return _buildOffers();
      case 4:
        return _buildRecommendations();
      default:
        return _buildHistory();
    }
  }

  void _openRecommendationOnMarket(ScoutRecommendation rec) {
    _searchDebouncer.cancel();
    _searchController.clear();
    setState(() {
      _search = '';
      _positionFilter = 'ALL';
      _minAge = null;
      _maxAge = null;
      _minOverall = null;
      _maxOverall = null;
      _marketSelectedId = rec.playerId;
      _tab = 0;
    });
  }

  Widget _buildRecommendations() {
    final recommendations = ScoutingEngine.recommendations(widget.data, widget.career);
    final clubState = _clubState;
    final budget = clubState?.transferBudgetEur ?? 0;
    final wageBill = TransferEngine.wageBill(widget.career, widget.career.clubId);
    final wageBudget = clubState?.wageBudgetEurPerWeek ?? 0;
    final wageRoom = wageBudget > wageBill ? wageBudget - wageBill : 0;
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_1112((recommendations.length)), icon: Icons.travel_explore_rounded),
          const SizedBox(height: 3),
          Text(
            ArbStrings.ui_1113,
            style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.25),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              MetricPill(label: ArbStrings.ui_54, value: formatEuro(budget), valueColor: AppColors.accent),
              MetricPill(label: ArbStrings.ui_690, value: ArbStrings.ui_933((formatEuro(wageRoom))), valueColor: AppColors.teal),
            ],
          ),
          const SizedBox(height: 5),
          Expanded(
            child: recommendations.isEmpty
                ? Center(
                    child: Text(
                      ArbStrings.ui_683,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: recommendations.length,
                    separatorBuilder: (_, index) => const SizedBox(height: 4),
                    itemBuilder: (context, index) => _buildRecommendationRow(recommendations[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendationRow(ScoutRecommendation rec) {
    final player = widget.data.playerById(rec.playerId);
    if (player == null) return const SizedBox.shrink();
    final currentClubId = widget.career.playerState(rec.playerId)?.clubId;
    final currentClub = currentClubId == null ? null : widget.data.clubById(currentClubId);
    final posColor = positionColor(player.primaryPosition);
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: ValueKey('scout-rec-${rec.playerId}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => _openRecommendationOnMarket(rec),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                padding: const EdgeInsets.symmetric(vertical: 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: posColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  positionLabel(player.primaryPosition),
                  style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: posColor),
                ),
              ),
              const SizedBox(width: 7),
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
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 5),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 170),
                          child: Text(
                            ArbStrings.ui_1263((ageText(player.age)), (currentClub?.name ?? ArbStrings.ui_684)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      rec.reason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9.5, color: AppColors.textDim),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      children: [
                        Text(
                          ArbStrings.ui_1102((rec.estimatedMin), (rec.estimatedMax)),
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.teal),
                        ),
                        Text(
                          ArbStrings.ui_1114((player.potential)),
                          style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                        ),
                        Text(
                          rec.askingPriceEur == 0 ? ArbStrings.ui_684 : ArbStrings.ui_1104((formatEuro(rec.askingPriceEur))),
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.accent),
                        ),
                        Text(
                          ArbStrings.ui_1105((formatWage(rec.wageDemandEur))),
                          style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textDim),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMarketList() {
    final players = _marketPlayers;
    final phone = usePhoneLayout(context);
    return Panel(
      padding: EdgeInsets.fromLTRB(phone ? 8 : 8, phone ? 7 : 8, phone ? 8 : 8, phone ? 7 : 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_1115((players.length)), icon: Icons.public_rounded),
          SizedBox(height: phone ? 5 : 5),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: phone ? 38 : 34,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) => _searchDebouncer.run(() {
                      if (mounted) setState(() => _search = value);
                    }),
                    style: TextStyle(fontSize: phone ? 13 : 12),
                    decoration: InputDecoration(
                      hintText: ArbStrings.ui_523,
                      prefixIcon: Icon(Icons.search, size: 15, color: AppColors.textMuted),
                      prefixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              _marketFilterButton(phone),
            ],
          ),
          SizedBox(height: phone ? 5 : 4),
          SizedBox(
            height: phone ? 38 : 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                if (_hasAgeFilter) ...[
                  _activeFilterChip(
                    key: const ValueKey('market-filter-age-chip'),
                    label: '${ArbStrings.ui_755}: ${_filterRangeLabel(_minAge, _maxAge)}',
                    onTap: _openMarketFilters,
                  ),
                  const SizedBox(width: 4),
                ],
                if (_hasOverallFilter) ...[
                  _activeFilterChip(
                    key: const ValueKey('market-filter-overall-chip'),
                    label: '${ArbStrings.ui_700}: ${_filterRangeLabel(_minOverall, _maxOverall)}',
                    onTap: _openMarketFilters,
                  ),
                  const SizedBox(width: 4),
                ],
                if (_activeMarketFilters > 0) ...[
                  _clearFiltersChip(),
                  const SizedBox(width: 4),
                ],
                _filterChip('ALL', ArbStrings.ui_407),
                const SizedBox(width: 4),
                _filterChip('GK', ArbStrings.ui_691),
                const SizedBox(width: 4),
                _filterChip('DEF', ArbStrings.ui_692),
                const SizedBox(width: 4),
                _filterChip('MID', ArbStrings.ui_693),
                const SizedBox(width: 4),
                _filterChip('FWD', ArbStrings.ui_694),
                const SizedBox(width: 4),
                _filterChip('FREE', ArbStrings.ui_695),
                const SizedBox(width: 4),
                _filterChip('WATCH', ArbStrings.ui_696),
              ],
            ),
          ),
          SizedBox(height: phone ? 5 : 4),
          Expanded(
            child: players.isEmpty
                ? Center(
                    child: Text(ArbStrings.ui_697, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: players.length,
                    itemBuilder: (context, index) {
                      final player = players[index];
                      final ps = widget.career.playerState(player.id)!;
                      return _MarketRow(
                        key: ValueKey('market-row-${player.id}'),
                        player: player,
                        ps: ps,
                        club: ps.clubId == null ? null : widget.data.clubById(ps.clubId!),
                        selected: player.id == _marketSelectedId,
                        onTap: () => setState(() {
                          _marketSelectedId = player.id;
                          if (usePhoneLayout(context)) _phoneDetail = true;
                        }),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _marketFilterButton(bool phone) {
    final active = _activeMarketFilters;
    return SizedBox(
      height: phone ? 38 : 34,
      child: OutlinedButton.icon(
        key: const ValueKey('market-filters-button'),
        onPressed: _openMarketFilters,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          minimumSize: Size(0, phone ? 38 : 34),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          side: BorderSide(
            color: active > 0 ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border,
          ),
          backgroundColor: active > 0
              ? AppColors.accent.withValues(alpha: 0.10)
              : AppColors.surfaceHigh,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: TextStyle(fontSize: phone ? 10.5 : 10, fontWeight: FontWeight.w700),
        ),
        icon: Icon(
          Icons.tune_rounded,
          size: 14,
          color: active > 0 ? AppColors.accent : AppColors.textMuted,
        ),
        label: Text(active > 0 ? '${ArbStrings.ui_1332} · $active' : ArbStrings.ui_1332),
      ),
    );
  }

  Widget _activeFilterChip({Key? key, required String label, required VoidCallback onTap}) {
    final phone = usePhoneLayout(context);
    return ActionChip(
      key: key,
      label: Text(label),
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: phone ? MaterialTapTargetSize.padded : MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.symmetric(horizontal: phone ? 6 : 3),
      labelPadding: const EdgeInsets.symmetric(horizontal: 1),
      backgroundColor: AppColors.accent.withValues(alpha: 0.15),
      side: BorderSide(color: AppColors.accent.withValues(alpha: 0.65)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      labelStyle: TextStyle(
        fontSize: phone ? 11.5 : 10.5,
        fontWeight: FontWeight.w800,
        color: AppColors.accent,
      ),
    );
  }

  Widget _clearFiltersChip() {
    final phone = usePhoneLayout(context);
    return ActionChip(
      key: const ValueKey('market-filters-clear'),
      label: Text(ArbStrings.ui_1326),
      onPressed: _clearMarketFilters,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: phone ? MaterialTapTargetSize.padded : MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.symmetric(horizontal: phone ? 6 : 3),
      labelPadding: const EdgeInsets.symmetric(horizontal: 1),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      labelStyle: TextStyle(
        fontSize: phone ? 11.5 : 10.5,
        fontWeight: FontWeight.w700,
        color: AppColors.textMuted,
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
      padding: EdgeInsets.symmetric(horizontal: phone ? 6 : 3),
      labelPadding: const EdgeInsets.symmetric(horizontal: 1),
      selectedColor: AppColors.accent.withValues(alpha: 0.15),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      label: Text(
        label,
        style: TextStyle(
          fontSize: phone ? 11.5 : 10.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: selected ? AppColors.accent : AppColors.textMuted,
        ),
      ),
      onSelected: (_) => setState(() {
        _positionFilter = key;
        _phoneDetail = false;
      }),
    );
  }

  Map<String, double> _playerRadar(Player player) {
    final labels = {for (final def in player.displayAttributes) def.key: def.label};
    final keys = player.isGoalkeeper
        ? const ['reflexes', 'handling', 'oneOnOnes', 'aerialReach', 'kicking', 'commandOfArea']
        : player.positionGroup == 'DEF'
            ? const ['tackling', 'marking', 'heading', 'strength', 'pace', 'positioning']
            : player.positionGroup == 'MID'
                ? const ['passing', 'dribbling', 'vision', 'stamina', 'firstTouch', 'decisions']
                : const ['finishing', 'pace', 'dribbling', 'offTheBall', 'composure', 'longShots'];
    return {
      for (final key in keys)
        if (labels[key] != null) labels[key]!: (player.attributeValue(key) ?? 0).toDouble(),
    };
  }

  Widget _buildMarketDetail() {
    final id = _marketSelectedId;
    final player = id == null ? null : widget.data.playerById(id);
    final ps = id == null ? null : widget.career.playerState(id);
    if (player == null || ps == null) {
      return Panel(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.travel_explore_rounded, size: 34, color: AppColors.textDim),
                SizedBox(height: 8),
                Text(ArbStrings.ui_537, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                SizedBox(height: 4),
                Text(
                  ArbStrings.ui_698,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final club = ps.clubId == null ? null : widget.data.clubById(ps.clubId!);
    final isFree = ps.clubId == null;
    final isLoaned = ps.loanParentClubId != null;
    final squadSize = TransferEngine.squadSize(widget.career, widget.career.clubId);
    final asking = isFree ? 0 : TransferEngine.askingPrice(widget.data, widget.career, player.id);
    final demand = TransferEngine.wageDemand(widget.data, widget.career, player.id, widget.career.clubId);
    final interest = TransferEngine.playerInterest(
      data: widget.data,
      state: widget.career,
      playerId: player.id,
      buyingClubId: widget.career.clubId,
      offeredWageEur: demand,
      rolePromise: 'first_team',
    );
    final primary = colorFromHex(club?.colors.primary ?? '#1B5E20');
    final secondary = colorFromHex(club?.colors.secondary ?? '#FFFFFF');

    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: AppGradients.club(primary, secondary),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: primary.withValues(alpha: 0.45)),
              ),
              child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PlayerAvatar(seed: player.id, primary: primary, secondary: secondary, size: 56),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        player.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, height: 1.05),
                      ),
                      if (player.name != player.shortName)
                        Text(
                          player.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 9.5, color: AppColors.textDim),
                        ),
                      const SizedBox(height: 3),
                      if (widget.career.isWatched(player.id)) ...[
                        _MiniTag(text: ArbStrings.ui_699, color: AppColors.info),
                        const SizedBox(height: 3),
                      ],
                      Row(
                        children: [
                          FlagIcon(iso3: player.nationality.iso3, size: 16),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '${player.nationality.nameRu} · ${ageText(player.age)} · ${positionLabel(player.primaryPosition)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              ),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                MetricPill(label: ArbStrings.ui_700, value: '${player.overall}', valueColor: ratingColor(player.overall)),
                MetricPill(label: ArbStrings.ui_542, value: '${player.potential}', valueColor: ratingColor(player.potential)),
                MetricPill(label: ArbStrings.ui_177, value: club?.name ?? ArbStrings.ui_684),
                MetricPill(label: ArbStrings.ui_548, value: formatEuro(ps.marketValueEur)),
                MetricPill(label: ArbStrings.ui_496, value: formatWage(ps.weeklyWageEur)),
                MetricPill(
                  label: ArbStrings.ui_497,
                  value: ps.contractUntil.length >= 4 ? ps.contractUntil.substring(0, 4) : '—',
                ),
                MetricPill(
                  label: isFree ? ArbStrings.ui_701 : ArbStrings.ui_702,
                  value: isFree ? ArbStrings.ui_703 : formatEuro(asking),
                  valueColor: isFree ? AppColors.accent : AppColors.warning,
                ),
                MetricPill(label: ArbStrings.ui_704, value: formatWage(demand), valueColor: AppColors.teal),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                RadarChart(attributes: _playerRadar(player), size: 116, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        ArbStrings.ui_542,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 3),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (player.potential / 99).clamp(0.0, 1.0),
                          minHeight: 7,
                          backgroundColor: AppColors.surfaceHigher,
                          color: ratingColor(player.potential),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        ArbStrings.ui_548,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                      ),
                      CountUp(
                        value: ps.marketValueEur,
                        formatter: (value) => formatEuro(value.round()),
                        duration: MotionTokens.dramatic,
                        style: AppTypography.title(size: 16, color: AppColors.accent),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            _buildVerdictCard(player.id),
            const SizedBox(height: 7),
            _NoteBox(
              key: const ValueKey('transfer-interest-panel'),
              text: ArbStrings.ui_1116((interest.headline), (interest.reasons.isEmpty ? '' : ' — ${interest.reasons.join(' · ')}')),
              color: interest.wantsMove
                  ? AppColors.teal
                  : (interest.refuses ? AppColors.danger : AppColors.warning),
              icon: interest.wantsMove
                  ? Icons.thumb_up_alt_outlined
                  : (interest.refuses ? Icons.thumb_down_alt_outlined : Icons.help_outline_rounded),
            ),
            if (isLoaned) ...[
              const SizedBox(height: 7),
              _NoteBox(
                text: ArbStrings.ui_705,
                color: AppColors.info,
                icon: Icons.swap_horiz_rounded,
              ),
            ],
            if (!isLoaned && !isFree && !_windowOpen) ...[
              const SizedBox(height: 7),
              _NoteBox(
                text: ArbStrings.ui_706,
                color: AppColors.warning,
                icon: Icons.lock_clock_outlined,
              ),
            ],
            if (!isLoaned && squadSize >= 30) ...[
              const SizedBox(height: 7),
              _NoteBox(
                text: ArbStrings.ui_707,
                color: AppColors.warning,
                icon: Icons.groups_outlined,
              ),
            ],
            if (!isLoaned) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 6,
                children: [
                  FilledButton.icon(
                    onPressed: (!_windowOpen && !isFree) ? null : () => _openBuyDialog(player),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                    icon: const Icon(Icons.shopping_cart_checkout_rounded, size: 15),
                    label: Text(isFree ? ArbStrings.ui_198 : ArbStrings.ui_708),
                  ),
                  OutlinedButton.icon(
                    onPressed: (!_windowOpen || isFree) ? null : () => _openLoanDialog(player),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                    label: const Text(ArbStrings.ui_709),
                  ),
                  if (!isFree)
                    OutlinedButton.icon(
                      key: const ValueKey('transfer-swap-button'),
                      onPressed: (!_windowOpen || _squadPlayers.isEmpty)
                          ? null
                          : () => _openSwapDialog(player),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(0, 34),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      icon: const Icon(Icons.compare_arrows_rounded, size: 15),
                      label: const Text(ArbStrings.ui_710),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('transfer-profile-market'),
                onPressed: () => _openPlayerProfile(player.id),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                icon: const Icon(Icons.person_search_outlined, size: 15),
                label: const Text(ArbStrings.ui_711),
              ),
            ),
            const SizedBox(height: 2),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('transfer-watchlist-toggle'),
                onPressed: () {
                  setState(() => widget.career.toggleWatchlist(player.id));
                  _notify();
                },
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.gold,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                icon: Icon(
                  widget.career.isWatched(player.id) ? Icons.star_rounded : Icons.star_border_rounded,
                  size: 15,
                ),
                label: Text(
                  widget.career.isWatched(player.id) ? ArbStrings.ui_712 : ArbStrings.ui_713,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVerdictCard(String playerId) {
    final verdict = TransferAdvisor.evaluate(widget.data, widget.career, playerId);
    final color = switch (verdict.kind) {
      TransferVerdictKind.strengthen => AppColors.teal,
      TransferVerdictKind.depth => AppColors.accent,
      TransferVerdictKind.prospect => AppColors.info,
      TransferVerdictKind.notNeeded => AppColors.textMuted,
      TransferVerdictKind.blocked => AppColors.danger,
      TransferVerdictKind.ownPlayer => AppColors.accent,
    };
    final icon = switch (verdict.kind) {
      TransferVerdictKind.blocked => Icons.block_outlined,
      TransferVerdictKind.notNeeded => Icons.info_outline_rounded,
      _ => Icons.fact_check_outlined,
    };
    return ExplainCard(
      key: const ValueKey('transfer-verdict'),
      title: ArbStrings.ui_1117((verdict.headline)),
      icon: icon,
      color: color,
      evidence: [
        ...verdict.reasons,
        for (final risk in verdict.risks) ArbStrings.ui_1118((risk)),
      ],
      conclusion: switch (verdict.kind) {
        TransferVerdictKind.notNeeded => ArbStrings.ui_714,
        TransferVerdictKind.blocked => ArbStrings.ui_715,
        TransferVerdictKind.strengthen => ArbStrings.ui_716,
        TransferVerdictKind.depth => ArbStrings.ui_717,
        TransferVerdictKind.prospect => ArbStrings.ui_718,
        TransferVerdictKind.ownPlayer => ArbStrings.ui_719,
      },
    );
  }

  Widget _buildSquadList() {
    final players = _squadPlayers;
    return Panel(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_1119((players.length)), icon: Icons.groups_2_outlined),
          const SizedBox(height: 5),
          Expanded(
            child: players.isEmpty
                ? Center(
                    child: Text(ArbStrings.ui_720, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: players.length,
                    itemBuilder: (context, index) {
                      final player = players[index];
                      final ps = widget.career.playerState(player.id)!;
                      final hasOffers = widget.career.incomingOffers.any((offer) => offer.playerId == player.id);
                      return _SquadRow(
                        player: player,
                        ps: ps,
                        hasOffers: hasOffers,
                        selected: player.id == _squadSelectedId,
                        onTap: () => setState(() {
                          _squadSelectedId = player.id;
                          if (usePhoneLayout(context)) _phoneDetail = true;
                        }),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSquadDetail() {
    final id = _squadSelectedId;
    final player = id == null ? null : widget.data.playerById(id);
    final ps = id == null ? null : widget.career.playerState(id);
    if (player == null || ps == null || ps.clubId != widget.career.clubId) {
      return Panel(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.swap_horiz_rounded, size: 34, color: AppColors.textDim),
                SizedBox(height: 8),
                Text(ArbStrings.ui_537, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                SizedBox(height: 4),
                Text(
                  ArbStrings.ui_721,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final club = _club;
    final primary = colorFromHex(club?.colors.primary ?? '#1B5E20');
    final secondary = colorFromHex(club?.colors.secondary ?? '#FFFFFF');
    final isTransferListed = widget.career.transferListed.contains(player.id);
    final isLoanListed = widget.career.loanListed.contains(player.id);
    final isLoanedIn = ps.loanParentClubId != null;
    final offers = widget.career.incomingOffers.where((offer) => offer.playerId == player.id).toList();
    final asking = isLoanedIn ? 0 : TransferEngine.askingPrice(widget.data, widget.career, player.id);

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
                PlayerAvatar(seed: player.id, primary: primary, secondary: secondary, size: 56),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        player.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900, height: 1.05),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${positionLabel(player.primaryPosition)} · ${ageText(player.age)} · ${player.nationality.nameRu}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          RatingBadge(value: player.overall, size: 30),
                          if (isTransferListed) _MiniTag(text: ArbStrings.ui_722, color: AppColors.warning),
                          if (isLoanListed) _MiniTag(text: ArbStrings.ui_723, color: AppColors.info),
                          if (isLoanedIn) _MiniTag(text: ArbStrings.ui_724, color: AppColors.info),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                MetricPill(label: ArbStrings.ui_548, value: formatEuro(ps.marketValueEur)),
                MetricPill(label: ArbStrings.ui_496, value: formatWage(ps.weeklyWageEur)),
                MetricPill(
                  label: ArbStrings.ui_497,
                  value: ps.contractUntil.length >= 4 ? ps.contractUntil.substring(0, 4) : '—',
                ),
                MetricPill(label: ArbStrings.ui_495, value: moraleText(ps.morale), valueColor: moraleColor(ps.morale)),
                MetricPill(label: ArbStrings.ui_408, value: '${ps.appearances}'),
                MetricPill(label: ArbStrings.ui_322, value: '${ps.goals}'),
                if (!isLoanedIn) MetricPill(label: ArbStrings.ui_702, value: formatEuro(asking), valueColor: AppColors.warning),
              ],
            ),
            if (ps.loanParentClubId != null) ...[
              const SizedBox(height: 7),
              _NoteBox(
                text: ArbStrings.ui_1120((widget.data.clubById(ps.loanParentClubId!)?.name ?? ArbStrings.ui_1238), (ps.loanEndDate ?? ArbStrings.ui_1239)),
                color: AppColors.info,
                icon: Icons.swap_horiz_rounded,
              ),
            ],
            if ((ps.injuryWeeks > 0) || (ps.suspensionMatches > 0)) ...[
              const SizedBox(height: 7),
              _NoteBox(
                text: [
                  if (ps.injuryWeeks > 0) ArbStrings.ui_1121((ps.injuryWeeks)),
                  if (ps.suspensionMatches > 0) ArbStrings.ui_1122((ps.suspensionMatches)),
                ].join(' '),
                color: AppColors.danger,
                icon: Icons.medical_services_outlined,
              ),
            ],
            if (offers.isNotEmpty) ...[
              const SizedBox(height: 7),
              _NoteBox(
                text: ArbStrings.ui_1123((offers.length)),
                color: AppColors.accent,
                icon: Icons.inbox_outlined,
              ),
            ],
            if (!isLoanedIn) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 6,
                children: [
                  FilledButton.icon(
                    onPressed: () => _toggleTransferListed(player),
                    style: FilledButton.styleFrom(
                      backgroundColor: isTransferListed ? AppColors.surfaceHigher : AppColors.accent,
                      foregroundColor: isTransferListed ? AppColors.text : AppColors.onAccent,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                    icon: Icon(
                      isTransferListed ? Icons.close_rounded : Icons.sell_outlined,
                      size: 15,
                      color: isTransferListed ? AppColors.text : AppColors.onAccent,
                    ),
                    label: Text(isTransferListed ? ArbStrings.ui_725 : ArbStrings.ui_726),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _toggleLoanListed(player),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                    label: Text(isLoanListed ? ArbStrings.ui_727 : ArbStrings.ui_728),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('transfer-profile-squad'),
                onPressed: () => _openPlayerProfile(player.id),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                icon: const Icon(Icons.person_search_outlined, size: 15),
                label: const Text(ArbStrings.ui_711),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _windowOpen
                  ? ArbStrings.ui_1124((TransferCalendar.closesRu(widget.career.date)))
                  : ArbStrings.ui_729,
              style: TextStyle(fontSize: 10, color: AppColors.textDim, height: 1.25),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOffers() {
    final offers = widget.career.incomingOffers;
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_1125((offers.length)), icon: Icons.inbox_outlined),
          const SizedBox(height: 5),
          Expanded(
            child: offers.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.inbox_outlined, size: 36, color: AppColors.textDim),
                          const SizedBox(height: 8),
                          const Text(ArbStrings.ui_730, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(
                            _windowOpen
                                ? ArbStrings.ui_731
                                : ArbStrings.ui_732,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted, height: 1.3),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: offers.length,
                    separatorBuilder: (_, index) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final offer = offers[index];
                      return _OfferCard(
                        offer: offer,
                        data: widget.data,
                        career: widget.career,
                        onAccept: () => _respondOffer(offer, true),
                        onReject: () => _respondOffer(offer, false),
                        onNegotiate: () => _negotiateOffer(offer),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistory() {
    final clubId = widget.career.clubId;
    final records = widget.career.transferHistory
        .where((record) => record.fromClubId == clubId || record.toClubId == clubId)
        .toList();
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_1126((records.length)), icon: Icons.history_rounded),
          const SizedBox(height: 5),
          Expanded(
            child: records.isEmpty
                ? Center(
                    child: Text(ArbStrings.ui_733, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  )
                : TransferHistoryView(
                    data: widget.data,
                    clubId: clubId,
                    records: records,
                    onOpenPlayer: _openPlayerProfile,
                    onOpenClub: _openClubProfile,
                  ),
          ),
        ],
      ),
    );
  }
}

