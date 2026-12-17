import 'dart:async';
import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/theme_controller.dart';
import '../../app/theme_picker.dart';
import '../../services/save/save_repository.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../hub/hub_screen.dart';
import '../saves/save_slots_screen.dart';
import '../updates/about_updates_dialog.dart';
import 'coach_profile.dart';

class StartScreen extends StatefulWidget {
  const StartScreen({super.key, required this.data, this.repository});

  final GameData data;
  final SaveRepository? repository;

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  final TextEditingController _nameController = TextEditingController(text: 'Тренер');
  final TextEditingController _searchController = TextEditingController();
  late final SaveRepository _repository;

  String _nationalityName = 'Россия';
  int _age = 35;
  int _leagueIndex = 0;
  String? _selectedClubId;
  String _search = '';
  String _sort = 'reputation';

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SaveRepository(data: widget.data);
    AppThemeController.instance.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    AppThemeController.instance.removeListener(_onThemeChanged);
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _openThemePicker() => showThemePickerDialog(context);

  League get _league => widget.data.leagues[_leagueIndex];

  Club? get _selectedClub {
    final id = _selectedClubId;
    return id == null ? null : widget.data.clubById(id);
  }

  List<Club> get _visibleClubs {
    var clubs = widget.data.clubsOfLeague(_league.id);
    final query = _search.trim().toLowerCase();
    if (query.isNotEmpty) {
      clubs = clubs
          .where((club) =>
              club.name.toLowerCase().contains(query) ||
              club.shortName.toLowerCase().contains(query))
          .toList();
    }
    final sorted = [...clubs];
    sorted.sort((a, b) {
      switch (_sort) {
        case 'overall':
          return b.squadOverall.compareTo(a.squadOverall);
        case 'value':
          return b.squadValueEur.compareTo(a.squadValueEur);
        case 'budget':
          return b.transferBudgetEur.compareTo(a.transferBudgetEur);
        case 'name':
          return a.name.compareTo(b.name);
        default:
          return b.reputation.compareTo(a.reputation);
      }
    });
    return sorted;
  }

  void _selectLeague(int index) {
    if (index == _leagueIndex) return;
    setState(() {
      _leagueIndex = index;
      final clubs = widget.data.clubsOfLeague(widget.data.leagues[index].id);
      if (_selectedClubId != null && !clubs.any((c) => c.id == _selectedClubId)) {
        _selectedClubId = null;
      }
    });
  }

  void _randomClub() {
    final random = math.Random();
    final club = widget.data.clubs[random.nextInt(widget.data.clubs.length)];
    final leagueIndex = widget.data.leagues.indexWhere((l) => l.id == club.leagueId);
    setState(() {
      _leagueIndex = leagueIndex < 0 ? _leagueIndex : leagueIndex;
      _selectedClubId = club.id;
      _search = '';
      _searchController.clear();
    });
  }

  Future<void> _openAbout() async {
    await showAboutUpdatesDialog(
      context,
      datasetVersion: widget.data.datasetVersion,
      season: widget.data.season,
    );
  }

  Future<void> _startCareer() async {
    final club = _selectedClub;
    if (club == null) return;
    final nationality = coachNationalityByName(_nationalityName);
    final rawName = _nameController.text.trim();
    final profile = CoachProfile(
      name: rawName.isEmpty ? 'Тренер' : rawName,
      nationalityName: nationality.nameRu,
      nationalityIso3: nationality.iso3,
      age: _age,
    );
    // Карьера получает собственный клон датасета: трансферы, прогресс игроков
    // и составы лиг не должны менять базовые данные для новых карьер.
    final careerData = widget.data.cloneForCareer();
    final state = CareerState.create(
      data: careerData,
      clubId: club.id,
      coachName: profile.name,
      coachNationality: profile.nationalityName,
      coachAge: profile.age,
    );
    unawaited(_repository.autosave(state));
    _openHub(state, careerData);
  }

  void _openHub(CareerState state, GameData careerData) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HubScreen(
          data: careerData,
          baseData: widget.data,
          initialCareer: state,
          repository: _repository,
        ),
      ),
    );
  }

  Future<void> _loadCareer() async {
    final state = await Navigator.of(context).push<CareerState>(
      MaterialPageRoute<CareerState>(
        builder: (_) => SaveSlotsScreen(repository: _repository),
      ),
    );
    if (!mounted || state == null) return;
    final careerData = widget.data.cloneForCareer();
    SeasonEngine.applyLoadedState(careerData, state);
    _openHub(state, careerData);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedClub;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          child: Column(
            children: [
              _buildTopBar(context),
              const SizedBox(height: 8),
              _buildLeagueTabs(context),
              const SizedBox(height: 8),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 6, child: _buildClubList(context)),
                    const SizedBox(width: 10),
                    Expanded(flex: 5, child: _buildClubDetail(context, selected)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 820;
        return Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
              ),
              child: Icon(Icons.sports_soccer, color: AppColors.accent, size: 20),
            ),
            const SizedBox(width: 9),
            if (compact)
              Text(
                'COACH CAREER',
                style: TextStyle(
                  fontSize: compact && constraints.maxWidth < 700 ? 11 : 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: compact && constraints.maxWidth < 700 ? 0.6 : 1.1,
                ),
              )
            else
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'COACH CAREER',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 1.2),
                    ),
                    Text(
                      'Сезон ${widget.data.season} · ${widget.data.leagues.length} лиг · ${widget.data.clubs.length} клубов',
                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            if (compact) const Spacer(),
            SizedBox(
              width: compact ? 84 : 132,
              child: TextField(
                controller: _nameController,
                maxLength: 22,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  hintText: 'Имя тренера',
                  counterText: '',
                  prefixIcon: Icon(Icons.person_outline, size: 15, color: AppColors.textMuted),
                  prefixIconConstraints: BoxConstraints(minWidth: 30, minHeight: 30),
                  contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                ),
              ),
            ),
            SizedBox(width: compact ? 4 : 6),
            Container(
              width: compact ? 98 : 138,
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _nationalityName,
                  isDense: true,
                  isExpanded: true,
                  dropdownColor: AppColors.surfaceHigh,
                  icon: Icon(Icons.expand_more, size: 16, color: AppColors.textMuted),
                  style: TextStyle(fontSize: 12, color: AppColors.text, fontWeight: FontWeight.w600),
                  items: [
                    for (final item in coachNationalities)
                      DropdownMenuItem<String>(
                        value: item.nameRu,
                        child: Row(
                          children: [
                            FlagIcon(iso3: item.iso3, size: 17),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                item.nameRu,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: AppColors.text),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _nationalityName = value);
                  },
                ),
              ),
            ),
            SizedBox(width: compact ? 4 : 6),
            Container(
              width: compact ? 48 : 60,
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: _age,
                  isDense: true,
                  isExpanded: true,
                  dropdownColor: AppColors.surfaceHigh,
                  icon: Icon(Icons.expand_more, size: 15, color: AppColors.textMuted),
                  style: TextStyle(fontSize: 12, color: AppColors.text, fontWeight: FontWeight.w600),
                  items: [
                    for (var value = 25; value <= 65; value += 5)
                      DropdownMenuItem<int>(
                        value: value,
                        child: Text('$value', style: TextStyle(fontSize: 12, color: AppColors.text)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _age = value);
                  },
                ),
              ),
            ),
            SizedBox(width: compact ? 4 : 6),
            IconButton(
              onPressed: _randomClub,
              tooltip: 'Случайный клуб',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceHigh,
                side: BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                minimumSize: Size.square(compact ? 34 : 38),
                maximumSize: Size.square(compact ? 34 : 38),
                padding: EdgeInsets.zero,
              ),
              icon: Icon(Icons.casino_outlined, size: compact ? 16 : 18, color: AppColors.accent),
            ),
            SizedBox(width: compact ? 4 : 6),
            IconButton(
              key: const ValueKey('start-theme-button'),
              onPressed: _openThemePicker,
              tooltip: 'Тема оформления',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceHigh,
                side: BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                minimumSize: Size.square(compact ? 34 : 38),
                maximumSize: Size.square(compact ? 34 : 38),
                padding: EdgeInsets.zero,
              ),
              icon: Icon(Icons.palette_outlined, size: compact ? 16 : 18, color: AppColors.accent),
            ),
            SizedBox(width: compact ? 4 : 6),
            IconButton(
              onPressed: _openAbout,
              tooltip: 'О программе и обновления',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceHigh,
                side: BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                minimumSize: Size.square(compact ? 34 : 38),
                maximumSize: Size.square(compact ? 34 : 38),
                padding: EdgeInsets.zero,
              ),
              icon: Icon(Icons.info_outline_rounded, size: compact ? 16 : 18, color: AppColors.textMuted),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLeagueTabs(BuildContext context) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: widget.data.leagues.length,
        separatorBuilder: (_, index) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          final league = widget.data.leagues[index];
          final selected = index == _leagueIndex;
          return ChoiceChip(
            selected: selected,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            labelPadding: const EdgeInsets.symmetric(horizontal: 2),
            selectedColor: AppColors.accent.withValues(alpha: 0.15),
            backgroundColor: AppColors.surfaceHigh,
            side: BorderSide(
              color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border,
            ),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            label: Text(
              '${league.name} · ${league.clubIds.length}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                color: selected ? AppColors.accent : AppColors.textMuted,
              ),
            ),
            onSelected: (_) => _selectLeague(index),
          );
        },
      ),
    );
  }

  Widget _buildClubList(BuildContext context) {
    final clubs = _visibleClubs;
    return Panel(
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _search = value),
                    style: const TextStyle(fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: 'Поиск клуба',
                      prefixIcon: Icon(Icons.search, size: 16, color: AppColors.textMuted),
                      prefixIconConstraints: BoxConstraints(minWidth: 30, minHeight: 30),
                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 144,
                height: 36,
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
                    style: TextStyle(fontSize: 11.5, color: AppColors.text, fontWeight: FontWeight.w600),
                    items: const [
                      DropdownMenuItem(value: 'reputation', child: Text('По репутации', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'overall', child: Text('По составу', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'value', child: Text('По стоимости', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'budget', child: Text('По бюджету', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'name', child: Text('По названию', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _sort = value);
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: clubs.isEmpty
                ? Center(
                    child: Text(
                      'Клубы не найдены',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: clubs.length,
                    itemBuilder: (context, index) => _ClubRow(
                      club: clubs[index],
                      selected: clubs[index].id == _selectedClubId,
                      onTap: () => setState(() => _selectedClubId = clubs[index].id),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildClubDetail(BuildContext context, Club? club) {
    if (club == null) {
      return Panel(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.touch_app_outlined, size: 34, color: AppColors.textDim),
              const SizedBox(height: 6),
              const Text(
                'Выберите клуб',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 3),
              Text(
                'Любой из 120 клубов — старт карьеры без ограничений',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 34,
                child: OutlinedButton.icon(
                  onPressed: _loadCareer,
                  icon: Icon(Icons.folder_open_rounded, size: 16, color: AppColors.accent),
                  label: const Text('Загрузить сохранение', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final league = widget.data.leagueById(club.leagueId);
    final players = [...widget.data.playersOfClub(club.id)]
      ..sort((a, b) => b.overall.compareTo(a.overall));
    final topPlayers = players.take(5).toList(growable: false);
    final primary = colorFromHex(club.colors.primary);
    final secondary = colorFromHex(club.colors.secondary);

    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ClubBadge(
                asset: club.badgeAsset,
                name: club.name,
                primary: primary,
                secondary: secondary,
                size: 50,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      club.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, height: 1.05),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${league?.name ?? ''} · ${countryNameRu(club.country)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${club.reputation}',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.accent, height: 1),
                    ),
                    Text('репутация', style: TextStyle(fontSize: 8.5, color: AppColors.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      MetricPill(
                        label: 'Состав',
                        value: '${club.squadOverall}',
                        icon: Icons.groups_outlined,
                        valueColor: ratingColor(club.squadOverall),
                      ),
                      MetricPill(
                        label: 'Стоимость',
                        value: formatEuro(club.squadValueEur),
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                      MetricPill(
                        label: 'Трансферы',
                        value: formatEuro(club.transferBudgetEur),
                        icon: Icons.swap_horiz_rounded,
                        valueColor: AppColors.accent,
                      ),
                      MetricPill(
                        label: 'Зарплаты',
                        value: '${formatEuro(club.wageBudgetEurPerWeek)}/нед',
                        icon: Icons.payments_outlined,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const SectionTitle('Лучшие игроки'),
                  const SizedBox(height: 3),
                  for (final player in topPlayers)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          RatingBadge(value: player.overall, size: 26),
                          const SizedBox(width: 6),
                          Container(
                            width: 32,
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: positionColor(player.primaryPosition).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              positionLabel(player.primaryPosition),
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                color: positionColor(player.primaryPosition),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              player.shortName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            ageText(player.age),
                            style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: FilledButton.icon(
                    onPressed: _startCareer,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Начать карьеру'),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                onPressed: _loadCareer,
                tooltip: 'Загрузить сохранение',
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.surfaceHigh,
                  side: BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  minimumSize: const Size(38, 38),
                  maximumSize: const Size(38, 38),
                  padding: EdgeInsets.zero,
                ),
                icon: Icon(Icons.folder_open_rounded, size: 18, color: AppColors.accent),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ClubRow extends StatelessWidget {
  const _ClubRow({required this.club, required this.selected, required this.onTap});

  final Club club;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: selected ? AppColors.accent.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? AppColors.accent.withValues(alpha: 0.55) : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                ClubBadge(
                  asset: club.badgeAsset,
                  name: club.name,
                  primary: colorFromHex(club.colors.primary),
                  secondary: colorFromHex(club.colors.secondary),
                  size: 32,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        club.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                          color: selected ? AppColors.accent : AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Состав ${club.squadOverall} · Реп. ${club.reputation} · ${formatEuro(club.squadValueEur)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatEuro(club.transferBudgetEur),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.accent,
                      ),
                    ),
                    Text(
                      'бюджет',
                      style: TextStyle(fontSize: 9, color: AppColors.textDim),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
