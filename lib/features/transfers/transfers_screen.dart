import 'dart:async';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../world/player_screen.dart';
import 'transfer_offer_dialog.dart';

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
  late int _tab;
  String _search = '';
  String _positionFilter = 'ALL';
  String? _marketSelectedId;
  String? _squadSelectedId;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 4);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Club? get _club => widget.data.clubById(widget.career.clubId);
  ClubState? get _clubState => widget.career.clubState(widget.career.clubId);
  bool get _windowOpen => TransferCalendar.isOpen(widget.career.date);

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
      _snack('${player.shortName} — игрок вашего клуба!');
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
      _snack('${player.shortName} переходит в ваш клуб на правах аренды.');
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
      _snack('Обмен с участием ${player.shortName} оформлен!');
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

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTabs(),
          const SizedBox(height: 6),
          Expanded(child: _buildBody()),
        ],
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(),
              const SizedBox(height: 6),
              _buildTabs(),
              const SizedBox(height: 6),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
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
          tooltip: 'Назад',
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
              const Text('Трансферы', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05)),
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
                  label: 'Трансферы',
                  value: formatEuro(clubState?.transferBudgetEur ?? 0),
                  icon: Icons.swap_horiz_rounded,
                  valueColor: AppColors.accent,
                ),
                const SizedBox(width: 6),
                MetricPill(
                  label: 'Зарплаты',
                  value: '${formatEuro(wageBill)} / ${formatEuro(clubState?.wageBudgetEurPerWeek ?? 0)}',
                  icon: Icons.payments_outlined,
                ),
                const SizedBox(width: 6),
                MetricPill(
                  label: 'Заявка',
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
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _tabChip('Рынок', 0),
          const SizedBox(width: 6),
          _tabChip('Мои игроки', 1),
          const SizedBox(width: 6),
          _tabChip('Рекомендации', 4),
          const SizedBox(width: 6),
          _tabChip(offers > 0 ? 'Предложения ($offers)' : 'Предложения', 2),
          const SizedBox(width: 6),
          _tabChip('История', 3),
        ],
      ),
    );
  }

  Widget _tabChip(String label, int index) {
    final selected = _tab == index;
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      selectedColor: AppColors.accent.withValues(alpha: 0.15),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: selected ? AppColors.accent : AppColors.textMuted,
        ),
      ),
      onSelected: (_) => setState(() => _tab = index),
    );
  }

  Widget _buildBody() {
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
    _searchController.clear();
    setState(() {
      _search = '';
      _positionFilter = 'ALL';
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
          SectionTitle('Рекомендации штаба · ${recommendations.length}', icon: Icons.travel_explore_rounded),
          const SizedBox(height: 3),
          Text(
            'Цели подобраны под потребности состава, трансферный и зарплатный бюджеты и репутацию клуба. '
            'Оценка скаута — примерный диапазон рейтинга. Нажмите на игрока, чтобы открыть его на рынке.',
            style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.25),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              MetricPill(label: 'Трансферный бюджет', value: formatEuro(budget), valueColor: AppColors.accent),
              MetricPill(label: 'Свободно в зарплатах', value: '${formatEuro(wageRoom)}/нед', valueColor: AppColors.teal),
            ],
          ),
          const SizedBox(height: 5),
          Expanded(
            child: recommendations.isEmpty
                ? Center(
                    child: Text(
                      'Скауты не нашли доступных усилений под текущие задачи и бюджет.',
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
                            '${ageText(player.age)} · ${currentClub?.name ?? 'Свободный агент'}',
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
                          'Оценка скаута: ${rec.estimatedMin}–${rec.estimatedMax}',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.teal),
                        ),
                        Text(
                          'Потенциал: до ${player.potential}',
                          style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                        ),
                        Text(
                          rec.askingPriceEur == 0 ? 'Свободный агент' : 'Цена: ${formatEuro(rec.askingPriceEur)}',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.accent),
                        ),
                        Text(
                          'Зарплата: ${formatWage(rec.wageDemandEur)}',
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
    return Panel(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle('Рынок · ${players.length}', icon: Icons.public_rounded),
          const SizedBox(height: 5),
          SizedBox(
            height: 34,
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _search = value),
              style: const TextStyle(fontSize: 12),
              decoration: InputDecoration(
                hintText: 'Поиск игрока',
                prefixIcon: Icon(Icons.search, size: 15, color: AppColors.textMuted),
                prefixIconConstraints: BoxConstraints(minWidth: 30, minHeight: 30),
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _filterChip('ALL', 'Все'),
                const SizedBox(width: 4),
                _filterChip('GK', 'ВРТ'),
                const SizedBox(width: 4),
                _filterChip('DEF', 'ЗАЩ'),
                const SizedBox(width: 4),
                _filterChip('MID', 'ПОЛ'),
                const SizedBox(width: 4),
                _filterChip('FWD', 'НАП'),
                const SizedBox(width: 4),
                _filterChip('FREE', 'Свободные'),
                const SizedBox(width: 4),
                _filterChip('WATCH', 'Наблюдение'),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: players.isEmpty
                ? Center(
                    child: Text('Игроки не найдены', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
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
                        onTap: () => setState(() => _marketSelectedId = player.id),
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
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      labelPadding: const EdgeInsets.symmetric(horizontal: 1),
      selectedColor: AppColors.accent.withValues(alpha: 0.15),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: selected ? AppColors.accent : AppColors.textMuted,
        ),
      ),
      onSelected: (_) => setState(() => _positionFilter = key),
    );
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
                Text('Выберите игрока', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                SizedBox(height: 4),
                Text(
                  'Поиск и фильтры слева. Свободных агентов можно подписывать даже при закрытом окне.',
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
                      if (player.name != player.shortName)
                        Text(
                          player.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 9.5, color: AppColors.textDim),
                        ),
                      const SizedBox(height: 3),
                      if (widget.career.isWatched(player.id)) ...[
                        _MiniTag(text: 'В НАБЛЮДЕНИИ', color: AppColors.info),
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
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                MetricPill(label: 'Рейтинг', value: '${player.overall}', valueColor: ratingColor(player.overall)),
                MetricPill(label: 'Потенциал', value: '${player.potential}', valueColor: ratingColor(player.potential)),
                MetricPill(label: 'Клуб', value: club?.name ?? 'Свободный агент'),
                MetricPill(label: 'Стоимость', value: formatEuro(ps.marketValueEur)),
                MetricPill(label: 'Зарплата', value: formatWage(ps.weeklyWageEur)),
                MetricPill(
                  label: 'Контракт',
                  value: ps.contractUntil.length >= 4 ? ps.contractUntil.substring(0, 4) : '—',
                ),
                MetricPill(
                  label: isFree ? 'Цена' : 'Цена клуба',
                  value: isFree ? 'бесплатно' : formatEuro(asking),
                  valueColor: isFree ? AppColors.accent : AppColors.warning,
                ),
                MetricPill(label: 'Запросит', value: formatWage(demand), valueColor: AppColors.teal),
              ],
            ),
            const SizedBox(height: 7),
            _buildVerdictCard(player.id),
            const SizedBox(height: 7),
            _NoteBox(
              key: const ValueKey('transfer-interest-panel'),
              text: 'Желание игрока: ${interest.headline}'
                  '${interest.reasons.isEmpty ? '' : ' — ${interest.reasons.join(' · ')}'}.',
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
                text: 'Игрок находится в аренде — переход невозможен до окончания аренды.',
                color: AppColors.info,
                icon: Icons.swap_horiz_rounded,
              ),
            ],
            if (!isLoaned && !isFree && !_windowOpen) ...[
              const SizedBox(height: 7),
              _NoteBox(
                text: 'Трансферное окно закрыто. Доступны только свободные агенты.',
                color: AppColors.warning,
                icon: Icons.lock_clock_outlined,
              ),
            ],
            if (!isLoaned && squadSize >= 30) ...[
              const SizedBox(height: 7),
              _NoteBox(
                text: 'Заявка заполнена (30 игроков). Сначала продайте или отпустите игрока.',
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
                    label: Text(isFree ? 'Подписать' : 'Купить'),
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
                    label: const Text('Арендовать'),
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
                      label: const Text('Обмен'),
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
                label: const Text('Открыть профиль игрока'),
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
                  widget.career.isWatched(player.id) ? 'Убрать из наблюдения' : 'В список наблюдения',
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
      title: 'Штаб: ${verdict.headline}',
      icon: icon,
      color: color,
      evidence: [
        ...verdict.reasons,
        for (final risk in verdict.risks) 'Риск: $risk',
      ],
      conclusion: switch (verdict.kind) {
        TransferVerdictKind.notNeeded => 'Лучше искать более подходящую цель на эту позицию.',
        TransferVerdictKind.blocked => 'Сделка станет возможной после устранения причин выше.',
        TransferVerdictKind.strengthen => 'Игрок сразу займёт место в основе и поднимет уровень позиции.',
        TransferVerdictKind.depth => 'Добавит конкуренцию и глубину состава на позиции.',
        TransferVerdictKind.prospect => 'Вложение в будущее: со временем может вырасти в основного игрока.',
        TransferVerdictKind.ownPlayer => 'Управление игроком доступно в разделе «Состав».',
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
          SectionTitle('Мои игроки · ${players.length}', icon: Icons.groups_2_outlined),
          const SizedBox(height: 5),
          Expanded(
            child: players.isEmpty
                ? Center(
                    child: Text('В клубе нет игроков', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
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
                        onTap: () => setState(() => _squadSelectedId = player.id),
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
                Text('Выберите игрока', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                SizedBox(height: 4),
                Text(
                  'Выставляйте игроков на трансфер или в аренду — клубы пришлют предложения во вкладке «Предложения».',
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
                          if (isTransferListed) _MiniTag(text: 'НА ТРАНСФЕРЕ', color: AppColors.warning),
                          if (isLoanListed) _MiniTag(text: 'В АРЕНДУ', color: AppColors.info),
                          if (isLoanedIn) _MiniTag(text: 'В АРЕНДЕ', color: AppColors.info),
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
                MetricPill(label: 'Стоимость', value: formatEuro(ps.marketValueEur)),
                MetricPill(label: 'Зарплата', value: formatWage(ps.weeklyWageEur)),
                MetricPill(
                  label: 'Контракт',
                  value: ps.contractUntil.length >= 4 ? ps.contractUntil.substring(0, 4) : '—',
                ),
                MetricPill(label: 'Мораль', value: moraleText(ps.morale), valueColor: moraleColor(ps.morale)),
                MetricPill(label: 'Матчи', value: '${ps.appearances}'),
                MetricPill(label: 'Голы', value: '${ps.goals}'),
                if (!isLoanedIn) MetricPill(label: 'Цена клуба', value: formatEuro(asking), valueColor: AppColors.warning),
              ],
            ),
            if (ps.loanParentClubId != null) ...[
              const SizedBox(height: 7),
              _NoteBox(
                text: 'Игрок арендован у ${widget.data.clubById(ps.loanParentClubId!)?.name ?? 'другого клуба'} '
                    'до ${ps.loanEndDate ?? 'конца сезона'}. Выставлять его на трансфер или в аренду нельзя.',
                color: AppColors.info,
                icon: Icons.swap_horiz_rounded,
              ),
            ],
            if ((ps.injuryWeeks > 0) || (ps.suspensionMatches > 0)) ...[
              const SizedBox(height: 7),
              _NoteBox(
                text: [
                  if (ps.injuryWeeks > 0) 'Травма: ${ps.injuryWeeks} нед.',
                  if (ps.suspensionMatches > 0) 'Дисквалификация: ${ps.suspensionMatches} матч(а).',
                ].join(' '),
                color: AppColors.danger,
                icon: Icons.medical_services_outlined,
              ),
            ],
            if (offers.isNotEmpty) ...[
              const SizedBox(height: 7),
              _NoteBox(
                text: 'Есть предложения по игроку: ${offers.length}. Откройте вкладку «Предложения».',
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
                    label: Text(isTransferListed ? 'Снять с трансфера' : 'Выставить на трансфер'),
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
                    label: Text(isLoanListed ? 'Снять с аренды' : 'Выставить в аренду'),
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
                label: const Text('Открыть профиль игрока'),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _windowOpen
                  ? 'Окно открыто до ${TransferCalendar.closesRu(widget.career.date)}. Предложения по выставленным игрокам появляются при продвижении дней.'
                  : 'Трансферное окно закрыто. Выставить игрока можно, но предложения клубов появятся после открытия окна.',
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
          SectionTitle('Предложения по вашим игрокам · ${offers.length}', icon: Icons.inbox_outlined),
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
                          const Text('Предложений пока нет', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(
                            _windowOpen
                                ? 'Выставьте игроков на трансфер или в аренду во вкладке «Мои игроки» и продвигайте дни — клубы сделают предложения.'
                                : 'Трансферное окно закрыто. Предложения появятся после открытия окна (1 января).',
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
        .toList()
        .reversed
        .toList();
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle('История трансферов · ${records.length}', icon: Icons.history_rounded),
          const SizedBox(height: 5),
          Expanded(
            child: records.isEmpty
                ? Center(
                    child: Text('Сделок пока нет', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: records.length,
                    separatorBuilder: (_, index) => Divider(height: 10, color: AppColors.border),
                    itemBuilder: (context, index) {
                      final record = records[index];
                      final player = widget.data.playerById(record.playerId);
                      final incoming = record.toClubId == clubId;
                      final fromName = record.fromClubId == null
                          ? 'Свободный агент'
                          : (widget.data.clubById(record.fromClubId!)?.name ?? '—');
                      final toName = widget.data.clubById(record.toClubId)?.name ?? '—';
                      return InkWell(
                        key: ValueKey('transfer-history-${record.id}'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: player == null ? null : () => _openPlayerProfile(record.playerId),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                        children: [
                          SizedBox(
                            width: 60,
                            child: Text(
                              _shortDate(record.date),
                              style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                            ),
                          ),
                          Icon(
                            record.isLoan || record.isSwap
                                ? Icons.swap_horiz_rounded
                                : (incoming ? Icons.login_rounded : Icons.logout_rounded),
                            size: 15,
                            color: record.isLoan || record.isSwap
                                ? AppColors.info
                                : (incoming ? AppColors.accent : AppColors.danger),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  player?.shortName ?? 'Игрок',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  record.isSwap ? '$fromName ↔ $toName' : '$fromName → $toName',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                record.isSwap
                                    ? 'Обмен'
                                    : record.isLoan
                                        ? 'Аренда'
                                        : (record.fromClubId == null ? 'Свободный агент' : formatEuro(record.feeEur)),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: record.isSwap
                                      ? AppColors.info
                                      : (record.isLoan ? AppColors.info : AppColors.accent),
                                ),
                              ),
                              Text(
                                record.isSwap
                                    ? (record.feeEur == 0
                                        ? 'без доплаты'
                                        : 'доплата ${formatEuro(record.feeEur.abs())}')
                                    : record.isLoan
                                        ? '${record.loanWageSharePct}% зарплаты'
                                        : (record.fromClubId == null ? 'без компенсации' : '${record.years} лет'),
                                style: TextStyle(fontSize: 9.5, color: AppColors.textDim),
                              ),
                            ],
                          ),
                        ],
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

  String _shortDate(String iso) {
    final date = DateTime.tryParse(iso);
    if (date == null) return iso;
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final yy = (date.year % 100).toString().padLeft(2, '0');
    return '$dd.$mm.$yy';
  }
}

class _MarketRow extends StatelessWidget {
  const _MarketRow({
    super.key,
    required this.player,
    required this.ps,
    required this.club,
    required this.selected,
    required this.onTap,
  });

  final Player player;
  final PlayerState ps;
  final Club? club;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final posColor = positionColor(player.primaryPosition);
    final clubText = ps.clubId == null ? 'Свободный' : (club?.shortName ?? '—');
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? AppColors.accent.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.45) : Colors.transparent),
            ),
            child: Row(
              children: [
                Container(
                  width: 28,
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
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    player.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                      color: selected ? AppColors.accent : AppColors.text,
                    ),
                  ),
                ),
                SizedBox(
                  width: 78,
                  child: Text(
                    clubText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      color: ps.clubId == null ? AppColors.teal : AppColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                RatingBadge(value: player.overall, size: 24),
                const SizedBox(width: 4),
                SizedBox(
                  width: 44,
                  child: Text(
                    formatEuro(ps.marketValueEur),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600),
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

class _SquadRow extends StatelessWidget {
  const _SquadRow({
    required this.player,
    required this.ps,
    required this.hasOffers,
    required this.selected,
    required this.onTap,
  });

  final Player player;
  final PlayerState ps;
  final bool hasOffers;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final posColor = positionColor(player.primaryPosition);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? AppColors.accent.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.45) : Colors.transparent),
            ),
            child: Row(
              children: [
                Container(
                  width: 28,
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
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    player.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                      color: selected ? AppColors.accent : AppColors.text,
                    ),
                  ),
                ),
                SizedBox(
                  width: 30,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (ps.loanParentClubId != null)
                        _MiniTag(text: 'АР', color: AppColors.info)
                      else if (hasOffers)
                        _MiniTag(text: '!', color: AppColors.accent)
                      else if ((ps.injuryWeeks > 0) || (ps.suspensionMatches > 0))
                        _MiniTag(text: '+', color: AppColors.danger),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                RatingBadge(value: player.overall, size: 24),
                const SizedBox(width: 4),
                SizedBox(
                  width: 44,
                  child: Text(
                    formatEuro(ps.marketValueEur),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600),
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

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.offer,
    required this.data,
    required this.career,
    required this.onAccept,
    required this.onReject,
  });

  final TransferOffer offer;
  final GameData data;
  final CareerState career;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final player = data.playerById(offer.playerId);
    final buyer = data.clubById(offer.fromClubId);
    final ps = career.playerState(offer.playerId);
    final incoming = offer.incomingPlayerId == null ? null : data.playerById(offer.incomingPlayerId!);
    final swapCashText = offer.cashAdjustmentEur > 0
        ? ' + доплата ${formatEuro(offer.cashAdjustmentEur)} от клуба'
        : (offer.cashAdjustmentEur < 0
            ? ' (вы доплачиваете ${formatEuro(-offer.cashAdjustmentEur)})'
            : ' без доплаты');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          if (buyer != null)
            ClubBadge(
              asset: buyer.badgeAsset,
              name: buyer.name,
              primary: colorFromHex(buyer.colors.primary),
              secondary: colorFromHex(buyer.colors.secondary),
              size: 32,
            ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        player?.shortName ?? 'Игрок',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _MiniTag(
                      text: offer.isSwap ? 'ОБМЕН' : (offer.isLoan ? 'АРЕНДА' : 'ТРАНСФЕР'),
                      color: offer.isSwap
                          ? AppColors.info
                          : (offer.isLoan ? AppColors.info : AppColors.accent),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  offer.isSwap
                      ? '${buyer?.name ?? 'Клуб'} предлагает ${incoming?.shortName ?? 'игрока'}$swapCashText за ${player?.shortName ?? 'игрока'}'
                      : offer.isLoan
                          ? '${buyer?.name ?? 'Клуб'} берёт в аренду до конца сезона · доля зарплаты ${offer.loanWageSharePct}%'
                          : '${buyer?.name ?? 'Клуб'} предлагает ${formatEuro(offer.feeEur)} · зарплата ${formatWage(offer.wageEur)} · ${offer.years} лет',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.25),
                ),
                const SizedBox(height: 1),
                Text(
                  'Действует до ${formatDateRu(offer.expiresDate)} · роль: ${squadRoleLabelsRu[offer.rolePromise] ?? offer.rolePromise}'
                  '${ps != null && !offer.isLoan && !offer.isSwap ? ' · сейчас ${formatWage(ps.weeklyWageEur)}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: AppColors.textDim),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 30,
            child: FilledButton(
              onPressed: onAccept,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
              child: const Text('Принять'),
            ),
          ),
          const SizedBox(width: 5),
          SizedBox(
            height: 30,
            child: OutlinedButton(
              onPressed: onReject,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
              child: const Text('Отклонить'),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900, color: color, letterSpacing: 0.3),
      ),
    );
  }
}

class _NoteBox extends StatelessWidget {
  const _NoteBox({super.key, required this.text, required this.color, required this.icon});

  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color, height: 1.25),
            ),
          ),
        ],
      ),
    );
  }
}
