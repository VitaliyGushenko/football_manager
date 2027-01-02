import 'dart:async';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/theme_controller.dart';
import '../../app/ui/club_identity.dart';
import '../../app/ui/scenes/stadium_scene.dart';
import '../../l10n/l10n.dart';
import '../../services/audio/audio_service.dart';
import '../../services/audio/ui_feedback.dart';
import '../../services/save/save_repository.dart';
import '../common/widgets.dart';
import '../help/help_screen.dart';
import '../hub/hub_screen.dart';
import '../journal/almanac_screen.dart';
import '../../services/meta/almanac_store.dart';
import '../player/player_hub_screen.dart';
import '../onboarding/onboarding_screen.dart';
import '../saves/save_slots_screen.dart';
import '../settings/settings_screen.dart';
import '../updates/update_screen.dart';
import 'new_game_screen.dart';
import '../../l10n/arb_consts.dart';
import '../../services/update/update_models.dart';
import '../../services/update/update_service.dart';

/// Главное меню игры: новая игра, загрузка, настройки и информация.
class MainMenuScreen extends StatefulWidget {
  const MainMenuScreen({
    super.key,
    required this.data,
    this.repository,
  });

  final GameData data;
  final SaveRepository? repository;

  @override
  State<MainMenuScreen> createState() => _MainMenuScreenState();
}

class _FeatureSlide {
  const _FeatureSlide(this.title, this.body);
  final String title;
  final String body;
}

class _MainMenuScreenState extends State<MainMenuScreen> {
  late final SaveRepository _repository;
  final PageController _featureController = PageController(viewportFraction: 0.92);
  final ValueNotifier<Offset> _parallax = ValueNotifier(Offset.zero);
  Timer? _featureTimer;
  int _featurePage = 0;
  SaveSlotInfo? _latestSave;
  UpdateInfo? _availableUpdate;
  bool _continuing = false;

  static const List<_FeatureSlide> _featureSlides = [
    _FeatureSlide(ArbStrings.onboardingPage1Title, ArbStrings.onboardingPage1Body),
    _FeatureSlide(ArbStrings.onboardingPage2Title, ArbStrings.onboardingPage2Body),
    _FeatureSlide(ArbStrings.onboardingPage3Title, ArbStrings.onboardingPage3Body),
    _FeatureSlide(ArbStrings.onboardingPage4Title, ArbStrings.onboardingPage4Body),
    _FeatureSlide(ArbStrings.onboardingPage5Title, ArbStrings.onboardingPage5Body),
  ];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SaveRepository(data: widget.data);
    AudioService.instance.playMusic('menu');
    _refreshLatestSave();
    if (widget.repository == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowOnboarding());
    }
    _maybeCheckForcedUpdate();
    _scheduleFeatureTick();
  }

  void _scheduleFeatureTick() {
    _featureTimer?.cancel();
    _featureTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      if (MotionController.instance.reduceMotion) {
        _scheduleFeatureTick();
        return;
      }
      if (_featureController.hasClients) {
        final next = (_featurePage + 1) % _featureSlides.length;
        _featureController.animateToPage(
          next,
          duration: AppMotion.slow,
          curve: AppMotion.curve,
        );
      }
      _scheduleFeatureTick();
    });
  }

  @override
  void dispose() {
    _featureTimer?.cancel();
    _featureController.dispose();
    _parallax.dispose();
    super.dispose();
  }

  void _updateParallax(Offset position) {
    final size = MediaQuery.sizeOf(context);
    if (size.width <= 0 || size.height <= 0) return;
    final nx = ((position.dx / size.width) - 0.5) * 2;
    final ny = ((position.dy / size.height) - 0.5) * 2;
    final next = Offset(nx.clamp(-1.0, 1.0), ny.clamp(-1.0, 1.0));
    if ((next - _parallax.value).distanceSquared < 0.0004) return;
    _parallax.value = next;
  }

  Future<void> _maybeShowOnboarding() async {
    if (!mounted) return;
    final seen = await AppFlags.isOnboardingSeen();
    if (!mounted || seen) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const OnboardingScreen()),
    );
  }

  Future<void> _maybeCheckForcedUpdate() async {
    final service = UpdateService();
    try {
      final result = await service.check(force: true);
      if (!mounted) return;
      final update = result.status == UpdateCheckStatus.available ? result.update : null;
      if (update == null) return;
      if (!update.isForcedFor(result.current)) {
        setState(() => _availableUpdate = update);
        return;
      }
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => PopScope(
          canPop: false,
          child: AlertDialog(
            key: const ValueKey('forced-update-dialog'),
            backgroundColor: AppColors.surface,
            title: const Text(
              ArbStrings.forcedUpdateTitle,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            content: Text(
              '${ArbStrings.forcedUpdateBody}\n${update.versionName}',
              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            ),
            actions: [
              FilledButton(
                key: const ValueKey('forced-update-open-settings'),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => UpdateScreen(
                        datasetVersion: widget.data.datasetVersion,
                        season: widget.data.season,
                      ),
                    ),
                  );
                },
                child: const Text(ArbStrings.openSettings),
              ),
            ],
          ),
        ),
      );
    } catch (_) {
      // Проверка обновлений при старте не должна мешать запуску игры.
    } finally {
      service.dispose();
    }
  }

  Future<void> _openUpdates() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UpdateScreen(
          datasetVersion: widget.data.datasetVersion,
          season: widget.data.season,
        ),
      ),
    );
  }

  Future<void> _openHelp() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const HelpScreen()),
    );
  }

  Future<void> _openAbout() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AboutScreen(
          datasetVersion: widget.data.datasetVersion,
          season: widget.data.season,
          leagues: widget.data.leagues.length,
          clubs: widget.data.clubs.length,
          players: widget.data.allPlayers.length,
        ),
      ),
    );
  }

  Future<void> _refreshLatestSave() async {
    final slots = await _repository.listSlots();
    SaveSlotInfo? latest;
    for (final slot in slots) {
      if (slot == null) continue;
      if (latest == null || slot.savedAt.isAfter(latest.savedAt)) latest = slot;
    }
    if (mounted) setState(() => _latestSave = latest);
  }

  Future<void> _continueGame() async {
    if (_continuing) return;
    final save = _latestSave;
    if (save == null) return;
    setState(() => _continuing = true);
    try {
      final state = await _repository.load(save.slot);
      if (!mounted) return;
      if (state == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_repository.lastError ?? context.l10n.couldNotLoadSave)),
        );
        await _refreshLatestSave();
        return;
      }
      final careerData = widget.data.cloneForCareer();
      SeasonEngine.applyLoadedState(careerData, state);
      await Navigator.of(context).push(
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
      await _refreshLatestSave();
    } finally {
      if (mounted) setState(() => _continuing = false);
    }
  }

  Future<void> _newGame() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NewGameScreen(
          data: widget.data,
          repository: _repository,
        ),
      ),
    );
  }

  Future<void> _loadGame() async {
    final state = await Navigator.of(context).push<CareerState>(
      MaterialPageRoute<CareerState>(
        builder: (_) => SaveSlotsScreen(repository: _repository),
      ),
    );
    if (!mounted || state == null) return;
    final careerData = widget.data.cloneForCareer();
    SeasonEngine.applyLoadedState(careerData, state);
    await Navigator.of(context).push(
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

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          datasetVersion: widget.data.datasetVersion,
          season: widget.data.season,
        ),
      ),
    );
  }

  /// Запуск «Сценария недели»: детерминированный челлендж с фиксированным
  /// клубом, сценарием и сидом (одинаков для всех устройств на этой неделе).
  Future<void> _startChallenge() async {
    if (_continuing) return;
    setState(() => _continuing = true);
    try {
      final def = ChallengeEngine.weekly(widget.data, DateTime.now());
      final created = ChallengeEngine.createCareer(widget.data, def);
      final repository = SaveRepository(data: created.data);
      await repository.autosave(created.state);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => HubScreen(
            data: created.data,
            baseData: widget.data,
            initialCareer: created.state,
            repository: repository,
          ),
        ),
      );
      await _refreshLatestSave();
    } finally {
      if (mounted) setState(() => _continuing = false);
    }
  }

  Future<void> _openAlmanac() async {
    await AlmanacStore.instance.load();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AlmanacScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('main-menu-screen'),
      body: MouseRegion(
        onHover: (event) => _updateParallax(event.position),
        child: Listener(
          onPointerMove: (event) => _updateParallax(event.position),
          onPointerDown: (event) => _updateParallax(event.position),
          child: AppBackground(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ValueListenableBuilder<Offset>(
                  valueListenable: _parallax,
                  builder: (context, offset, _) => StadiumParallax(parallax: offset),
                ),
                SafeArea(
                  child: AnimatedBuilder(
                    animation: AppThemeController.instance,
                    builder: (context, _) {
                      return LayoutBuilder(
                        builder: (context, constraints) {
                          final compact = constraints.maxWidth < 760 || usePhoneLayout(context);
                          return Padding(
                            padding: EdgeInsets.fromLTRB(compact ? 12 : 20, compact ? 8 : 14, compact ? 12 : 20, compact ? 8 : 14),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: kAppMaxContentWidth),
                                child: AdaptiveSplit(
                                  breakpoint: 760,
                                  firstFlex: 6,
                                  secondFlex: 4,
                                  spacing: compact ? 10 : 20,
                                  first: _buildBrandPanel(context, compact),
                                  second: _buildMenuPanel(context, compact),
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrandPanel(BuildContext context, bool compact) {
    final l10n = context.l10n;
    final leagues = widget.data.leagues.length;
    final clubs = widget.data.clubs.length;
    final players = widget.data.allPlayers.length;
    final short = useShortLayout(context, maxHeight: 520);
    return Panel(
      variant: PanelVariant.hero,
      padding: EdgeInsets.fromLTRB(compact ? 14 : 26, compact ? 12 : 22, compact ? 14 : 26, compact ? 10 : 20),
      glow: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppLogoMark(size: compact ? 44 : 68),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'COACH CAREER',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.display.copyWith(
                        fontSize: compact ? 21 : 34,
                        letterSpacing: compact ? 1.0 : 1.9,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.brandSubtitle(widget.data.season),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption(
                        size: compact ? 10.5 : 12.5,
                        color: AppColors.accent,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 8 : 14),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!short)
                    StadiumIllustration(
                      height: compact ? 70 : 118,
                      accent: AppColors.accent,
                    ),
                  if (!short) SizedBox(height: compact ? 8 : 12),
                  _buildFeatureCarousel(context, compact),
                  SizedBox(height: compact ? 8 : 12),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      _StatPill(label: l10n.statLeagues, value: '$leagues', icon: Icons.public_rounded),
                      _StatPill(label: l10n.statClubs, value: '$clubs', icon: Icons.shield_outlined),
                      _StatPill(label: l10n.statPlayers, value: '$players', icon: Icons.groups_rounded),
                      _StatPill(label: l10n.statSeason, value: widget.data.season, icon: Icons.calendar_month_rounded),
                    ],
                  ),
                  SizedBox(height: compact ? 6 : 10),
                  Text(
                    l10n.featuresLine,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption(size: compact ? 9.5 : 10.5, color: AppColors.textDim),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureCarousel(BuildContext context, bool compact) {
    final height = compact ? 94.0 : 110.0;
    final reduce = MotionScope.reduceMotionOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: height,
          child: AnimatedBuilder(
            animation: _featureController,
            builder: (context, _) {
              double page = _featurePage.toDouble();
              if (_featureController.hasClients && _featureController.position.hasContentDimensions) {
                page = _featureController.page ?? page;
              }
              return PageView.builder(
                key: const ValueKey('main-menu-features'),
                controller: _featureController,
                padEnds: false,
                itemCount: _featureSlides.length,
                onPageChanged: (index) => setState(() => _featurePage = index),
                itemBuilder: (context, index) {
                  final slide = _featureSlides[index];
                  final delta = (page - index).clamp(-1.0, 1.0);
                  final tilt = reduce ? 0.0 : delta * 0.045;
                  final scale = reduce ? 1.0 : (1 - delta.abs() * 0.07).clamp(0.88, 1.0);
                  return Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.diagonal3Values(scale, scale, 1)
                      ..setEntry(3, 2, 0.0012)
                      ..rotateZ(tilt),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Panel(
                        variant: PanelVariant.accent,
                        padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 12, vertical: compact ? 6 : 9),
                        child: Row(
                          children: [
                            SizedBox(
                              width: compact ? 54 : 68,
                              height: height,
                              child: OnboardingIllustration(index: index, height: height),
                            ),
                            SizedBox(width: compact ? 8 : 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: AppColors.accent.withValues(alpha: 0.16),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          '0${index + 1}/${_featureSlides.length}',
                                          style: AppTypography.caption(
                                            size: 8,
                                            color: AppColors.accent,
                                            weight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          slide.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.title(size: compact ? 11 : 12.5, color: AppColors.text),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    slide.body,
                                    maxLines: compact ? 2 : 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.body(size: compact ? 9 : 10, color: AppColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < _featureSlides.length; i++)
              AnimatedContainer(
                duration: reduce ? Duration.zero : AppMotion.normal,
                curve: AppMotion.curve,
                width: i == _featurePage ? 16 : 6,
                height: 5,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: i == _featurePage ? AppColors.accent : AppColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildMenuPanel(BuildContext context, bool compact) {
    final l10n = context.l10n;
    final gap = compact ? 6.0 : 10.0;
    final padding = EdgeInsets.fromLTRB(compact ? 10 : 16, compact ? 9 : 18, compact ? 10 : 16, compact ? 9 : 18);
    final save = _latestSave;
    final saveClub = save == null ? null : widget.data.clubById(save.clubId);
    final saveIdentity = saveClub == null ? null : ClubIdentity.fromClub(saveClub);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 14,
                decoration: BoxDecoration(
                  gradient: AppGradients.accent(),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  l10n.mainMenu.toUpperCase(),
                  style: AppTypography.caption(
                    size: compact ? 10 : 11.5,
                    color: AppColors.textMuted,
                    weight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 14),
          if (_availableUpdate != null) ...[
            _UpdateBanner(
              update: _availableUpdate!,
              compact: compact,
              onOpen: _openUpdates,
              onDismiss: () => setState(() => _availableUpdate = null),
            ),
            SizedBox(height: gap),
          ],
          _MenuButton(
            key: const ValueKey('main-menu-continue'),
            icon: Icons.play_circle_fill_rounded,
            leading: saveClub == null
                ? null
                : Hero(
                    tag: 'club-badge-${saveClub.id}',
                    child: ClubBadge(
                      asset: saveClub.badgeAsset,
                      name: saveClub.name,
                      primary: colorFromHex(saveClub.colors.primary),
                      secondary: colorFromHex(saveClub.colors.secondary),
                      size: compact ? 32 : 38,
                      ring: true,
                    ),
                  ),
            title: l10n.continueGame,
            subtitle: _continuing
                ? l10n.loadingSave
                : (save == null
                    ? l10n.noSavesYet
                    : '${save.clubName} · ${save.season} · ${save.date}'),
            detail: save == null ? null : '${save.coachName} · ${_formatSavedAt(save.savedAt)}',
            primary: save != null,
            compact: compact,
            enabled: save != null && !_continuing,
            identity: saveIdentity,
            onTap: _continueGame,
          ),
          SizedBox(height: gap),
          _MenuButton(
            key: const ValueKey('main-menu-new-game'),
            icon: Icons.play_arrow_rounded,
            title: l10n.newGame,
            subtitle: l10n.newGameSubtitle,
            compact: compact,
            onTap: _newGame,
          ),
          SizedBox(height: gap),
          Builder(
            builder: (context) {
              final challenge = ChallengeEngine.weekly(widget.data, DateTime.now());
              return _MenuButton(
                key: const ValueKey('main-menu-challenge'),
                icon: Icons.emoji_events_rounded,
                title: ArbStrings.mainMenuChallengeTitle,
                subtitle: ArbStrings.mainMenuChallengeSubtitle(challenge.clubName),
                detail: '${ScenarioLibrary.byIdOrClassic(challenge.scenarioId).title} · ${challenge.objectiveText}',
                compact: compact,
                enabled: !_continuing,
                onTap: _startChallenge,
              );
            },
          ),
          SizedBox(height: gap),
          _MenuButton(
            key: const ValueKey('main-menu-load'),
            icon: Icons.folder_open_rounded,
            title: l10n.loadGame,
            subtitle: l10n.loadGameSubtitle,
            compact: compact,
            onTap: _loadGame,
          ),
          SizedBox(height: gap),
          _MenuButton(
            key: const ValueKey('main-menu-settings'),
            icon: Icons.settings_outlined,
            title: l10n.settings,
            subtitle: l10n.settingsSubtitle,
            compact: compact,
            onTap: _openSettings,
          ),
          SizedBox(height: gap),
          Row(
            children: [
              Expanded(
                child: _MenuIconButton(
                  key: const ValueKey('main-menu-onboarding'),
                  icon: Icons.school_outlined,
                  label: ArbStrings.onboardingTitle,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<bool>(builder: (_) => const OnboardingScreen()),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _MenuIconButton(
                  key: const ValueKey('main-menu-help'),
                  icon: Icons.menu_book_outlined,
                  label: ArbStrings.helpTitle,
                  onTap: _openHelp,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _MenuIconButton(
                  key: const ValueKey('main-menu-about'),
                  icon: Icons.info_outline_rounded,
                  label: ArbStrings.aboutTitle,
                  onTap: _openAbout,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _MenuIconButton(
                  key: const ValueKey('main-menu-almanac'),
                  icon: Icons.workspace_premium_rounded,
                  label: ArbStrings.mainMenuAlmanac,
                  onTap: _openAlmanac,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.datasetVersion(widget.data.datasetVersion),
            textAlign: TextAlign.center,
            style: AppTypography.caption(size: 9.5, color: AppColors.textDim),
          ),
        ],
    );
    return Panel(
      padding: padding,
      variant: PanelVariant.normal,
      child: SingleChildScrollView(child: content),
    );
  }

  String _formatSavedAt(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(time.day)}.${two(time.month)} ${two(time.hour)}:${two(time.minute)}';
  }
}

class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner({
    required this.update,
    required this.compact,
    required this.onOpen,
    required this.onDismiss,
  });

  final UpdateInfo update;
  final bool compact;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      key: const ValueKey('main-menu-update-banner'),
      padding: EdgeInsets.fromLTRB(compact ? 8 : 10, compact ? 6 : 8, compact ? 6 : 8, compact ? 6 : 8),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(Icons.system_update_alt_rounded, size: compact ? 16 : 18, color: AppColors.accent),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              l10n.updateAvailable(update.versionName),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 10.5 : 11.5,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
                height: 1.2,
              ),
            ),
          ),
          const SizedBox(width: 4),
          TextButton(
            key: const ValueKey('main-menu-update-dismiss'),
            onPressed: onDismiss,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textMuted,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              l10n.later,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
            ),
          ),
          FilledButton(
            key: const ValueKey('main-menu-update-open'),
            onPressed: onOpen,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              l10n.downloadUpdate,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.accent),
          const SizedBox(width: 5),
          Text(
            value,
            style: AppTypography.title(size: 11.5, color: AppColors.accent),
          ),
          const SizedBox(width: 4),
          Text(
            label.toLowerCase(),
            style: AppTypography.caption(size: 9.5, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _MenuIconButton extends StatelessWidget {
  const _MenuIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: PressableScale(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            UiFeedback.instance.tap();
            onTap();
          },
          child: Container(
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Icon(icon, size: 19, color: AppColors.accent),
          ),
        ),
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
    this.compact = false,
    this.enabled = true,
    this.leading,
    this.detail,
    this.identity,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool primary;
  final bool compact;
  final bool enabled;
  final Widget? leading;
  final String? detail;
  final ClubIdentity? identity;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? AppColors.onAccent : AppColors.text;
    final sub = primary
        ? AppColors.onAccent.withValues(alpha: 0.82)
        : AppColors.textMuted;
    final radius = BorderRadius.circular(AppRadii.md);
    final ticketTint = identity?.primary;
    final content = Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: primary ? AppGradients.accent(color: ticketTint) : null,
        color: primary ? null : AppColors.surface.withValues(alpha: 0.55),
        border: Border.all(
          color: primary ? AppColors.accent : AppColors.border,
        ),
        boxShadow: primary ? AppShadows.glow(ticketTint, AppColors.isLight ? 0.18 : 0.24) : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            if (primary && identity != null)
              Positioned.fill(
                child: KitPatternOverlay(
                  identity: identity!,
                  opacity: 0.14,
                  borderRadius: radius,
                ),
              ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 12, vertical: compact ? 7 : 9),
              child: Row(
                children: [
          Container(
            width: compact ? 30 : 36,
            height: compact ? 30 : 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: primary
                  ? AppColors.onAccent.withValues(alpha: 0.16)
                  : AppColors.accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: leading ??
                Icon(
                  icon,
                  size: compact ? 17 : 19,
                  color: primary ? AppColors.onAccent : AppColors.accent,
                ),
          ),
          SizedBox(width: compact ? 8 : 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.bodyFamily,
                    fontSize: compact ? 12.5 : 13.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.bodyFamily,
                    fontSize: compact ? 9.5 : 10.5,
                    color: sub,
                    height: 1.15,
                  ),
                ),
                if (detail != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.bodyFamily,
                      fontSize: compact ? 8.5 : 9.5,
                      fontWeight: FontWeight.w600,
                      color: primary
                          ? AppColors.onAccent.withValues(alpha: 0.7)
                          : AppColors.textDim,
                      height: 1.15,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: primary
                ? AppColors.onAccent.withValues(alpha: 0.8)
                : AppColors.textDim,
          ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final animated = Appear(
      child: Semantics(
        button: true,
        enabled: enabled,
        label: '$title. $subtitle',
        child: Opacity(
          opacity: enabled ? 1.0 : 0.55,
          child: PressableScale(
            borderRadius: radius,
            onTap: enabled
                ? () {
                    UiFeedback.instance.tap();
                    onTap();
                  }
                : null,
            child: content,
          ),
        ),
      ),
    );
    return animated;
  }
}
