import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/theme_controller.dart';
import '../../l10n/l10n.dart';
import '../../services/audio/audio_service.dart';
import '../../services/save/save_repository.dart';
import '../common/widgets.dart';
import '../help/help_screen.dart';
import '../hub/hub_screen.dart';
import '../player/player_hub_screen.dart';
import '../onboarding/onboarding_screen.dart';
import '../saves/save_slots_screen.dart';
import '../settings/settings_screen.dart';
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

class _MainMenuScreenState extends State<MainMenuScreen> {
  late final SaveRepository _repository;
  SaveSlotInfo? _latestSave;
  bool _continuing = false;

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
      final result = await service.check(force: false);
      if (!mounted) return;
      final update = result.status == UpdateCheckStatus.available ? result.update : null;
      if (update == null || !update.isForcedFor(result.current)) return;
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
                      builder: (_) => SettingsScreen(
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('main-menu-screen'),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: AppThemeController.instance,
          builder: (context, _) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 760 || usePhoneLayout(context);
                return Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                  child: AdaptiveSplit(
                    breakpoint: 760,
                    firstFlex: 6,
                    secondFlex: 4,
                    spacing: compact ? 12 : 20,
                    first: _buildBrandPanel(context, compact),
                    second: _buildMenuPanel(context, compact),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildBrandPanel(BuildContext context, bool compact) {
    final l10n = context.l10n;
    final leagues = widget.data.leagues.length;
    final clubs = widget.data.clubs.length;
    final players = widget.data.allPlayers.length;
    return Container(
      padding: EdgeInsets.fromLTRB(compact ? 18 : 28, compact ? 16 : 24, compact ? 18 : 28, compact ? 14 : 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.surfaceHigh,
            Color.lerp(AppColors.surface, AppColors.accent, 0.08)!,
          ],
        ),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: compact ? 58 : 72,
                height: compact ? 58 : 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.accent.withValues(alpha: 0.16),
                  border: Border.all(
                    color: AppColors.accent.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.22),
                      blurRadius: 22,
                    ),
                  ],
                ),
                child: Icon(
                  Icons.sports_soccer_rounded,
                  size: compact ? 32 : 40,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'COACH CAREER',
                      style: TextStyle(
                        fontSize: compact ? 24 : 34,
                        fontWeight: FontWeight.w900,
                        letterSpacing: compact ? 1.2 : 2.0,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      l10n.brandSubtitle(widget.data.season),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 11.5 : 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 10 : 20),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.brandTagline,
                    style: TextStyle(
                      fontSize: compact ? 11.5 : 14,
                      color: AppColors.textMuted,
                      height: 1.35,
                    ),
                  ),
                  SizedBox(height: compact ? 12 : 20),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _StatPill(label: l10n.statLeagues, value: '$leagues'),
                      _StatPill(label: l10n.statClubs, value: '$clubs'),
                      _StatPill(label: l10n.statPlayers, value: '$players'),
                      _StatPill(label: l10n.statSeason, value: widget.data.season),
                    ],
                  ),
                  SizedBox(height: compact ? 8 : 12),
                  Text(
                    l10n.featuresLine,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 10 : 11,
                      color: AppColors.textDim,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuPanel(BuildContext context, bool compact) {
    final l10n = context.l10n;
    final gap = compact ? 7.0 : 10.0;
    final padding = EdgeInsets.fromLTRB(compact ? 10 : 16, compact ? 9 : 18, compact ? 10 : 16, compact ? 9 : 18);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          Text(
            l10n.mainMenu,
            style: TextStyle(
              fontSize: compact ? 10.5 : 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppColors.textMuted,
            ),
          ),
          SizedBox(height: compact ? 7 : 16),
          _MenuButton(
            key: const ValueKey('main-menu-continue'),
            icon: Icons.play_circle_fill_rounded,
            title: l10n.continueGame,
            subtitle: _continuing
                ? l10n.loadingSave
                : (_latestSave == null
                    ? l10n.noSavesYet
                    : '${_latestSave!.clubName} · ${_latestSave!.season} · ${_latestSave!.date}'),
            primary: _latestSave != null,
            compact: compact,
            enabled: _latestSave != null && !_continuing,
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
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.datasetVersion(widget.data.datasetVersion),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              color: AppColors.textDim,
            ),
          ),
        ],
    );
    return Panel(
      padding: padding,
      child: SingleChildScrollView(child: content),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label.toLowerCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textMuted,
            ),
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
        child: Material(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              AudioService.instance.playClick();
              onTap();
            },
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Icon(icon, size: 19, color: AppColors.accent),
            ),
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
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool primary;
  final bool compact;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final bg = primary
        ? AppColors.accent
        : AppColors.surfaceHigh;
    final fg = primary ? AppColors.onAccent : AppColors.text;
    final sub = primary
        ? AppColors.onAccent.withValues(alpha: 0.78)
        : AppColors.textMuted;
    return Semantics(
      button: true,
      enabled: enabled,
      label: '$title. $subtitle',
      child: Opacity(
        opacity: enabled ? 1.0 : 0.55,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: enabled
                ? () {
                    AudioService.instance.playClick();
                    onTap();
                  }
                : null,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 8 : 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: primary
                      ? AppColors.accent
                      : AppColors.border,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: compact ? 29 : 34,
                    height: compact ? 29 : 34,
                    decoration: BoxDecoration(
                      color: primary
                          ? AppColors.onAccent.withValues(alpha: 0.16)
                          : AppColors.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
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
                            fontSize: compact ? 12.5 : 13.5,
                            fontWeight: FontWeight.w900,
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
                            fontSize: compact ? 9.5 : 10.5,
                            color: sub,
                            height: 1.15,
                          ),
                        ),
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
          ),
        ),
      ),
    );
  }
}
