import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/debounce.dart';
import '../../app/theme.dart';
import '../../app/ui/club_identity.dart';
import '../../app/ui/motion_kit.dart';
import '../../l10n/l10n.dart';
import '../../services/save/save_repository.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../hub/hub_screen.dart';
import '../player/player_hub_screen.dart';
import '../saves/save_slots_screen.dart';
import 'coach_profile.dart';

import '../../l10n/arb_consts.dart';
/// Выбор клуба для новой карьеры. Открывается после выбора страны и лиги
/// на экране «Новая игра».
class StartScreen extends StatefulWidget {
  const StartScreen({
    super.key,
    required this.data,
    this.repository,
    this.initialLeagueId,
    this.onBack,
  });

  final GameData data;
  final SaveRepository? repository;
  final String? initialLeagueId;
  final VoidCallback? onBack;

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  final TextEditingController _nameController = TextEditingController(text: ArbStrings.ui_570);
  final TextEditingController _searchController = TextEditingController();
  final Debouncer _searchDebouncer = Debouncer(const Duration(milliseconds: 50));
  late final SaveRepository _repository;

  bool _starting = false;
  String _nationalityName = ArbStrings.ui_561;
  int _age = 35;
  int _leagueIndex = 0;
  String? _selectedClubId;
  String _search = '';
  String _sort = 'reputation';

  /// Сценарий мира и плотность событий для новой карьеры.
  String _scenarioId = ScenarioLibrary.classicId;
  String _density = 'standard';

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SaveRepository(data: widget.data);
    final initialId = widget.initialLeagueId;
    if (initialId != null) {
      final index = widget.data.leagues.indexWhere((l) => l.id == initialId);
      if (index >= 0) _leagueIndex = index;
    }
  }

  @override
  void dispose() {
    _searchDebouncer.cancel();
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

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
    HapticFeedback.selectionClick();
    final random = math.Random();
    final club = widget.data.clubs[random.nextInt(widget.data.clubs.length)];
    final leagueIndex = widget.data.leagues.indexWhere((l) => l.id == club.leagueId);
    setState(() {
      _leagueIndex = leagueIndex < 0 ? _leagueIndex : leagueIndex;
      _selectedClubId = club.id;
      _search = '';
      _searchDebouncer.cancel();
      _searchController.clear();
    });
  }

  Future<void> _startCareer() async {
    if (_starting) return;
    final club = _selectedClub;
    if (club == null) return;
    final nationality = coachNationalityByName(_nationalityName);
    final rawName = _nameController.text.trim();
    final profile = CoachProfile(
      name: rawName.isEmpty ? ArbStrings.ui_570 : rawName,
      nationalityName: nationality.nameRu,
      nationalityIso3: nationality.iso3,
      age: _age,
    );
    setState(() => _starting = true);
    try {
      // Новая игра не должна молча затирать автосохранение предыдущей карьеры.
      if (await _repository.hasAutosave()) {
        if (!mounted) return;
        final overwrite = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            key: const ValueKey('start-overwrite-dialog'),
            backgroundColor: AppColors.surface,
            title: const Text(
              ArbStrings.newGameOverwriteTitle,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            content: Text(
              ArbStrings.newGameOverwriteBody,
              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            ),
            actions: [
              TextButton(
                key: const ValueKey('start-overwrite-cancel'),
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text(ArbStrings.cancel),
              ),
              FilledButton(
                key: const ValueKey('start-overwrite-confirm'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(ArbStrings.newGameOverwriteConfirm),
              ),
            ],
          ),
        );
        if (overwrite != true) {
          if (mounted) setState(() => _starting = false);
          return;
        }
      }
      // Карьера получает собственный клон датасета: трансферы, прогресс игроков
      // и составы лиг не должны менять базовые данные для новых карьер.
      final careerData = widget.data.cloneForCareer();
      final state = CareerState.create(
        data: careerData,
        clubId: club.id,
        coachName: profile.name,
        coachNationality: profile.nationalityName,
        coachAge: profile.age,
        scenarioId: _scenarioId,
      );
      state.eventDensity = CareerState.normalizeDensity(_density);
      await _repository.autosave(state);
      if (!mounted) return;
      setState(() => _starting = false);
      _openHub(state, careerData);
    } catch (error) {
      if (mounted) {
        setState(() => _starting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.saveFailed('$error'))),
        );
      }
    }
  }

  void _openHub(CareerState state, GameData careerData) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => state.mode == CareerMode.player
            ? PlayerHubScreen(
                data: careerData,
                baseData: widget.data,
                initialCareer: state,
                repository: _repository,
              )
            : HubScreen(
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
    try {
      final careerData = widget.data.cloneForCareer();
      SeasonEngine.applyLoadedState(careerData, state);
      _openHub(state, careerData);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.saveFailed('$error'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedClub;
    final reduceMotion = MotionScope.reduceMotionOf(context);
    final identity = selected == null ? null : ClubIdentity.fromClub(selected);
    final scaffold = Scaffold(
      body: TweenAnimationBuilder<Color?>(
        tween: Tween<Color?>(end: identity?.primary ?? AppColors.accent),
        duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 400),
        curve: MotionTokens.enter,
        builder: (context, tint, child) => AppBackground(accent: tint, child: child ?? const SizedBox.shrink()),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kAppMaxContentWidth),
                child: Column(
                  children: [
                    _buildTopBar(context),
                    const SizedBox(height: 8),
                    _buildLeagueTabs(context),
                    const SizedBox(height: 8),
                    Expanded(
                      child: AdaptiveRow(
                        breakpoint: 760,
                        children: [
                          Expanded(flex: 6, child: _buildClubList(context)),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 5,
                            child: AnimatedSwitcher(
                              duration: reduceMotion ? Duration.zero : AppMotion.normal,
                              switchInCurve: AppMotion.curve,
                              switchOutCurve: Curves.easeIn,
                              transitionBuilder: (child, animation) => FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(
                                  scale: Tween<double>(begin: 0.985, end: 1).animate(animation),
                                  child: child,
                                ),
                              ),
                              child: KeyedSubtree(
                                key: ValueKey('club-detail-${selected?.id ?? 'none'}'),
                                child: _buildClubDetail(context, selected),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (identity == null) return scaffold;
    return ClubIdentityScope(identity: identity, child: scaffold);
  }

  Widget _buildTopBar(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 820;
        final narrow = constraints.maxWidth < 560;
        final backButton = widget.onBack == null
            ? null
            : IconButton(
                key: const ValueKey('start-back-button'),
                onPressed: widget.onBack,
                tooltip: ArbStrings.ui_580,
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.surfaceHigh,
                  side: BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  minimumSize: Size.square(compact ? 38 : 44),
                  maximumSize: Size.square(compact ? 38 : 44),
                  padding: EdgeInsets.zero,
                ),
                icon: Icon(Icons.arrow_back_rounded, size: compact ? 16 : 18, color: AppColors.text),
              );
        final logo = Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
          ),
          child: Icon(Icons.sports_soccer, color: AppColors.accent, size: 20),
        );
        final nameField = TextField(
          controller: _nameController,
          maxLength: 22,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: ArbStrings.ui_581,
            counterText: '',
            prefixIcon: Icon(Icons.person_outline, size: 15, color: AppColors.textMuted),
            prefixIconConstraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          ),
        );
        final nationalityField = Container(
          height: narrow ? 44 : 38,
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
        );
        final ageField = Container(
          height: narrow ? 44 : 38,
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
        );
        final randomButton = IconButton(
          onPressed: _randomClub,
          tooltip: ArbStrings.ui_582,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surfaceHigh,
            side: BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            minimumSize: Size.square(narrow ? 44 : (compact ? 38 : 44)),
            maximumSize: Size.square(narrow ? 44 : (compact ? 38 : 44)),
            padding: EdgeInsets.zero,
          ),
          icon: Icon(Icons.casino_outlined, size: compact ? 18 : 20, color: AppColors.accent),
        );
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (backButton != null) ...[backButton, const SizedBox(width: 6)],
                  logo,
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Text(
                      'COACH CAREER',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 0.9),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(flex: 4, child: SizedBox(height: 44, child: nameField)),
                  const SizedBox(width: 5),
                  Expanded(flex: 5, child: nationalityField),
                  const SizedBox(width: 5),
                  SizedBox(width: 58, child: ageField),
                  const SizedBox(width: 5),
                  randomButton,
                ],
              ),
            ],
          );
        }
        return Row(
          children: [
            if (backButton != null) ...[backButton, SizedBox(width: compact ? 4 : 6)],
            logo,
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
                      ArbStrings.ui_1062((widget.data.season), (widget.data.leagues.length), (widget.data.clubs.length)),
                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            if (compact) const Spacer(),
            SizedBox(
              width: compact ? 84 : 132,
              child: nameField,
            ),
            SizedBox(width: compact ? 4 : 6),
            SizedBox(width: compact ? 98 : 138, child: nationalityField),
            SizedBox(width: compact ? 4 : 6),
            SizedBox(width: compact ? 48 : 60, child: ageField),
            SizedBox(width: compact ? 4 : 6),
            randomButton,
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
                    onChanged: (value) => _searchDebouncer.run(() {
                      if (mounted) setState(() => _search = value);
                    }),
                    style: const TextStyle(fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: ArbStrings.ui_583,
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
                      DropdownMenuItem(value: 'reputation', child: Text(ArbStrings.ui_584, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'overall', child: Text(ArbStrings.ui_585, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'value', child: Text(ArbStrings.ui_527, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'budget', child: Text(ArbStrings.ui_586, overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'name', child: Text(ArbStrings.ui_587, overflow: TextOverflow.ellipsis)),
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
                      ArbStrings.ui_588,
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
                ArbStrings.ui_589,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 3),
              Text(
                ArbStrings.ui_590,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 34,
                child: OutlinedButton.icon(
                  onPressed: _loadCareer,
                  icon: Icon(Icons.folder_open_rounded, size: 16, color: AppColors.accent),
                  label: const Text(ArbStrings.loadSaveTooltip, style: TextStyle(fontSize: 12)),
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
    final identity = ClubIdentity.fromClub(club);

    return Panel(
      variant: PanelVariant.hero,
      tint: primary,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.md),
              gradient: AppGradients.club(primary, secondary),
              border: Border.all(color: primary.withValues(alpha: 0.42)),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: KitPatternOverlay(
                    identity: identity,
                    opacity: 0.16,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                ),
                Positioned(
                  right: -6,
                  top: -12,
                  child: CrestWatermark(
                    asset: club.badgeAsset,
                    size: 96,
                    opacity: 0.10,
                    alignment: Alignment.topRight,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(9),
                  child: Row(
              children: [
                ClubBadge(
                  asset: club.badgeAsset,
                  name: club.name,
                  primary: primary,
                  secondary: secondary,
                  size: 56,
                  ring: true,
                  glow: true,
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
                        style: AppTypography.title(size: 17, color: AppColors.text),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${league?.name ?? ''} · ${countryNameRu(club.country)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption(size: 10.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: primary.withValues(alpha: 0.55)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${club.reputation}',
                        style: AppTypography.display.copyWith(fontSize: 16, color: AppColors.accent, height: 1),
                      ),
                      Text(ArbStrings.ui_591, style: AppTypography.caption(size: 8.5, color: AppColors.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
              ),
            ],
          ),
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
                        label: ArbStrings.ui_284,
                        value: '${club.squadOverall}',
                        icon: Icons.groups_outlined,
                        valueColor: ratingColor(club.squadOverall),
                      ),
                      MetricPill(
                        label: ArbStrings.ui_548,
                        value: formatEuro(club.squadValueEur),
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                      MetricPill(
                        label: ArbStrings.ui_201,
                        value: formatEuro(club.transferBudgetEur),
                        icon: Icons.swap_horiz_rounded,
                        valueColor: AppColors.accent,
                      ),
                      MetricPill(
                        label: ArbStrings.ui_202,
                        value: ArbStrings.ui_933((formatEuro(club.wageBudgetEurPerWeek))),
                        icon: Icons.payments_outlined,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const SectionTitle(ArbStrings.ui_592),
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
                  const SizedBox(height: 10),
                  Text(
                    ArbStrings.startScenarioTitle,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: 30,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.zero,
                      children: [
                        for (final scenario in ScenarioLibrary.all)
                          Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: _StartChoiceChip(
                              key: ValueKey('start-scenario-${scenario.id}'),
                              label: scenario.title,
                              selected: _scenarioId == scenario.id,
                              onTap: () => setState(() => _scenarioId = scenario.id),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ScenarioLibrary.byIdOrClassic(_scenarioId).description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ArbStrings.startDensityTitle,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final option in const [
                        ('calm', ArbStrings.densityCalm),
                        ('standard', ArbStrings.densityStandard),
                        ('dramatic', ArbStrings.densityDramatic),
                      ])
                        _StartChoiceChip(
                          key: ValueKey('start-density-${option.$1}'),
                          label: option.$2,
                          selected: _density == option.$1,
                          onTap: () => setState(() => _density = option.$1),
                        ),
                    ],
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
                    onPressed: _starting ? null : _startCareer,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text(ArbStrings.ui_593),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                onPressed: _loadCareer,
                tooltip: ArbStrings.loadSaveTooltip,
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

/// Компактный чип выбора сценария мира / плотности событий.
class _StartChoiceChip extends StatelessWidget {
  const _StartChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: selected ? AppColors.accent : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: selected ? AppColors.onAccent : AppColors.text,
          ),
        ),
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
    final primary = colorFromHex(club.colors.primary);
    final secondary = colorFromHex(club.colors.secondary);
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: selected ? primary.withValues(alpha: 0.14) : AppColors.surface.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(0, 5, 7, 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? primary.withValues(alpha: 0.70) : AppColors.border.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 34,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [primary, secondary],
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                ClubBadge(
                  asset: club.badgeAsset,
                  name: club.name,
                  primary: primary,
                  secondary: secondary,
                  size: 32,
                  ring: selected,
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
                        ArbStrings.ui_1063((club.squadOverall), (club.reputation), (formatEuro(club.squadValueEur))),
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
                      ArbStrings.ui_594,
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
