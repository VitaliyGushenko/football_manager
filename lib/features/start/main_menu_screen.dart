import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/theme_controller.dart';
import '../../services/audio/audio_service.dart';
import '../../services/save/save_repository.dart';
import '../common/widgets.dart';
import '../hub/hub_screen.dart';
import '../saves/save_slots_screen.dart';
import '../settings/settings_screen.dart';
import '../updates/about_updates_dialog.dart';
import 'new_game_screen.dart';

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

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SaveRepository(data: widget.data);
    AudioService.instance.playMusic('menu');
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
        builder: (_) => HubScreen(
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

  Future<void> _openAbout() async {
    await showAboutUpdatesDialog(
      context,
      datasetVersion: widget.data.datasetVersion,
      season: widget.data.season,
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
                final compact = constraints.maxWidth < 760;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 6,
                        child: _buildBrandPanel(compact),
                      ),
                      SizedBox(width: compact ? 12 : 20),
                      Expanded(
                        flex: 4,
                        child: _buildMenuPanel(compact),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildBrandPanel(bool compact) {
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
                      'Футбольный менеджер · сезон ${widget.data.season}',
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
                    'Возглавьте клуб, постройте тактику, пройдите путь от тура к туру и впишите своё имя в историю футбола.',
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
                      _StatPill(label: 'Лиги', value: '$leagues'),
                      _StatPill(label: 'Клубы', value: '$clubs'),
                      _StatPill(label: 'Игроки', value: '$players'),
                      _StatPill(label: 'Сезон', value: widget.data.season),
                    ],
                  ),
                  SizedBox(height: compact ? 8 : 12),
                  Text(
                    'Реальные составы 2025/26 · 2D-матч · тактика · трансферы · еврокубки',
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

  Widget _buildMenuPanel(bool compact) {
    final gap = compact ? 7.0 : 10.0;
    return Panel(
      padding: EdgeInsets.fromLTRB(compact ? 10 : 16, compact ? 9 : 18, compact ? 10 : 16, compact ? 9 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Главное меню',
            style: TextStyle(
              fontSize: compact ? 10.5 : 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppColors.textMuted,
            ),
          ),
          SizedBox(height: compact ? 7 : 16),
          _MenuButton(
            key: const ValueKey('main-menu-new-game'),
            icon: Icons.play_arrow_rounded,
            title: 'Новая игра',
            subtitle: 'Выбрать страну, лигу и клуб',
            primary: true,
            compact: compact,
            onTap: _newGame,
          ),
          SizedBox(height: gap),
          _MenuButton(
            key: const ValueKey('main-menu-load'),
            icon: Icons.folder_open_rounded,
            title: 'Загрузить',
            subtitle: 'Продолжить сохранённую карьеру',
            compact: compact,
            onTap: _loadGame,
          ),
          SizedBox(height: gap),
          _MenuButton(
            key: const ValueKey('main-menu-settings'),
            icon: Icons.settings_outlined,
            title: 'Настройки',
            subtitle: 'Тема оформления и параметры игры',
            compact: compact,
            onTap: _openSettings,
          ),
          SizedBox(height: gap),
          _MenuButton(
            key: const ValueKey('main-menu-about'),
            icon: Icons.info_outline_rounded,
            title: 'Об игре и обновления',
            subtitle: 'Версия, датасет и проверка обновлений',
            compact: compact,
            onTap: _openAbout,
          ),
          if (!compact) ...[
            const Spacer(),
            Text(
              'Версия датасета ${widget.data.datasetVersion}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: AppColors.textDim,
              ),
            ),
          ],
        ],
      ),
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

class _MenuButton extends StatelessWidget {
  const _MenuButton({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool primary;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final bg = primary
        ? AppColors.accent
        : AppColors.surfaceHigh;
    final fg = primary ? AppColors.onAccent : AppColors.text;
    final sub = primary
        ? AppColors.onAccent.withValues(alpha: 0.78)
        : AppColors.textMuted;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 7 : 10),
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
                        fontSize: compact ? 9 : 10,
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
    );
  }
}
