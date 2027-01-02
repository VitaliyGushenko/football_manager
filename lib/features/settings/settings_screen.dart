import 'package:material_ui/material_ui.dart';

import '../../app/match_view_settings_controller.dart';
import '../../app/news_settings_controller.dart';
import '../../app/ui/cutscene/cutscene_settings.dart';
import '../../app/theme.dart';
import '../../app/theme_controller.dart';
import '../../app/theme_picker.dart';
import '../../l10n/arb_consts.dart';
import '../../l10n/l10n.dart';
import '../../services/audio/audio_service.dart';
import '../../services/audio/ui_feedback.dart';
import '../../services/haptics.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../match/render3d/match_camera.dart';
import '../updates/updates_settings_section.dart';
import 'cloud_backup_section.dart';
import 'diagnostics_section.dart';

/// Экран настроек приложения: выбор темы оформления и управление звуком.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    this.datasetVersion,
    this.season,
  });

  final String? datasetVersion;
  final String? season;

  static const List<int> _transferFeeThresholds = [
    0,
    5000000,
    10000000,
    20000000,
    50000000,
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('settings-screen'),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: Listenable.merge([
            AppThemeController.instance,
            AudioService.instance,
            NewsSettingsController.instance,
            MatchViewSettingsController.instance,
            CutsceneSettingsController.instance,
            UiFeedback.instance,
            HapticsService.instance,
          ]),
          builder: (context, _) {
            final current = AppThemeController.instance.theme;
            final compact = MediaQuery.sizeOf(context).width < 860;
            final l10n = context.l10n;
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        key: const ValueKey('settings-back'),
                        onPressed: () => Navigator.of(context).maybePop(),
                        tooltip: l10n.back,
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.surfaceHigh,
                          side: BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          minimumSize: const Size(38, 38),
                          maximumSize: const Size(38, 38),
                          padding: EdgeInsets.zero,
                        ),
                        icon: Icon(
                          Icons.arrow_back_rounded,
                          size: 18,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppColors.accent.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Icon(
                          Icons.settings_outlined,
                          size: 20,
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.settings,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                height: 1.05,
                              ),
                            ),
                            Text(
                              l10n.settingsSubtitle,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: AdaptiveRow(
                      breakpoint: 760,
                      spacing: 10,
                      children: [
                        Expanded(
                          flex: 6,
                          child: Panel(
                            padding: EdgeInsets.fromLTRB(12, 10, 12, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SectionTitle(
                                  l10n.themeSection,
                                  icon: Icons.palette_outlined,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  l10n.themeHint,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.textMuted,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceHigh,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.brightness_auto_rounded, size: 16, color: AppColors.accent),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          l10n.followSystemTheme,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.text,
                                          ),
                                        ),
                                      ),
                                      Transform.scale(
                                        scale: 0.8,
                                        child: Switch(
                                          key: const ValueKey('settings-follow-system-theme'),
                                          value: AppThemeController.instance.followSystem,
                                          activeTrackColor: AppColors.accent,
                                          onChanged: (value) => AppThemeController.instance.setFollowSystem(
                                            value,
                                            brightness: MediaQuery.platformBrightnessOf(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Expanded(
                                  child: SingleChildScrollView(
                                    child: ThemePickerGrid(compact: compact),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 4,
                          child: Panel(
                            padding: EdgeInsets.fromLTRB(12, 10, 12, 10),
                            child: SingleChildScrollView(
                              padding: EdgeInsets.zero,
                              child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SectionTitle(
                                  l10n.activeThemeSection,
                                  icon: Icons.visibility_outlined,
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.bg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            current.isLight
                                                ? Icons.light_mode_rounded
                                                : Icons.dark_mode_rounded,
                                            size: 18,
                                            color: AppColors.accent,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              current.name,
                                              key: const ValueKey(
                                                'settings-current-theme',
                                              ),
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w900,
                                                color: AppColors.text,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        current.description,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textMuted,
                                          height: 1.25,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.surface,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border:
                                              Border.all(color: AppColors.border),
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    l10n.themeCardSample,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight: FontWeight.w800,
                                                      color: AppColors.text,
                                                    ),
                                                  ),
                                                  Text(
                                                    l10n.themeCardBody,
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color:
                                                          AppColors.textMuted,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 6,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppColors.accent,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                l10n.themeCardButton,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  color: AppColors.onAccent,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SectionTitle(
                                  l10n.soundSection,
                                  icon: Icons.volume_up_outlined,
                                ),
                                const SizedBox(height: 6),
                                _AudioToggleRow(
                                  label: l10n.backgroundMusic,
                                  value: AudioService.instance.musicEnabled,
                                  onChanged: (value) => AudioService.instance.setMusicEnabled(value),
                                  toggleKey: const ValueKey('settings-music-toggle'),
                                ),
                                Slider(
                                  key: const ValueKey('settings-music-volume'),
                                  value: AudioService.instance.musicVolume,
                                  min: 0,
                                  max: 1,
                                  divisions: 20,
                                  activeColor: AppColors.accent,
                                  onChanged: AudioService.instance.musicEnabled
                                      ? AudioService.instance.setMusicVolume
                                      : null,
                                ),
                                _AudioToggleRow(
                                  label: l10n.soundEffects,
                                  value: AudioService.instance.sfxEnabled,
                                  onChanged: (value) => AudioService.instance.setSfxEnabled(value),
                                  toggleKey: const ValueKey('settings-sfx-toggle'),
                                ),
                                Slider(
                                  key: const ValueKey('settings-sfx-volume'),
                                  value: AudioService.instance.sfxVolume,
                                  min: 0,
                                  max: 1,
                                  divisions: 20,
                                  activeColor: AppColors.teal,
                                  onChanged: AudioService.instance.sfxEnabled
                                      ? AudioService.instance.setSfxVolume
                                      : null,
                                ),
                                _AudioToggleRow(
                                  label: l10n.stadiumAtmosphere,
                                  value: AudioService.instance.ambienceEnabled,
                                  onChanged: (value) => AudioService.instance.setAmbienceEnabled(value),
                                  toggleKey: const ValueKey('settings-ambience-toggle'),
                                ),
                                Slider(
                                  key: const ValueKey('settings-ambience-volume'),
                                  value: AudioService.instance.ambienceVolume,
                                  min: 0,
                                  max: 1,
                                  divisions: 20,
                                  activeColor: AppColors.teal,
                                  onChanged: AudioService.instance.ambienceEnabled
                                      ? AudioService.instance.setAmbienceVolume
                                      : null,
                                ),
                                const SizedBox(height: 10),
                                SectionTitle(
                                  ArbStrings.uiFeedbackSection,
                                  icon: Icons.touch_app_rounded,
                                ),
                                const SizedBox(height: 4),
                                _AudioToggleRow(
                                  label: ArbStrings.uiSoundToggle,
                                  value: UiFeedback.instance.soundEnabled,
                                  onChanged: (value) => UiFeedback.instance.setSoundEnabled(value),
                                  toggleKey: const ValueKey('settings-ui-sound-toggle'),
                                ),
                                _AudioToggleRow(
                                  label: ArbStrings.hapticsToggle,
                                  value: HapticsService.instance.enabled,
                                  onChanged: (value) => HapticsService.instance.setEnabled(value),
                                  toggleKey: const ValueKey('settings-haptics-toggle'),
                                ),
                                const SizedBox(height: 12),
                                SectionTitle(
                                  ArbStrings.cutsceneSettingsSection,
                                  icon: Icons.movie_filter_rounded,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  ArbStrings.cutsceneSettingsHint,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.textMuted,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _CutsceneModeRow(
                                  selected: CutsceneSettingsController.instance.mode,
                                  onSelected: CutsceneSettingsController.instance.setMode,
                                ),
                                const SizedBox(height: 12),
                                SectionTitle(
                                  l10n.newsSettingsSection,
                                  icon: Icons.newspaper_rounded,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  l10n.newsSettingsHint,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.textMuted,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _AudioToggleRow(
                                  label: l10n.newsShowRumors,
                                  value: NewsSettingsController.instance.preferences.showRumors,
                                  onChanged: NewsSettingsController.instance.setShowRumors,
                                  toggleKey: const ValueKey('settings-news-rumors-toggle'),
                                ),
                                const SizedBox(height: 4),
                                Builder(
                                  builder: (context) {
                                    final prefs = NewsSettingsController.instance.preferences;
                                    final currentIndex = _nearestTransferThresholdIndex(
                                      prefs.minTransferFeeEur,
                                    );
                                    final label = currentIndex <= 0
                                        ? l10n.newsTransferMinAll
                                        : l10n.newsTransferMinFrom(
                                            formatEuro(_transferFeeThresholds[currentIndex]),
                                          );
                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                l10n.newsTransferMinTitle,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.text,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              label,
                                              key: const ValueKey('settings-news-transfer-min-label'),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.accent,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Slider(
                                          key: const ValueKey('settings-news-transfer-min'),
                                          value: currentIndex.toDouble(),
                                          min: 0,
                                          max: (_transferFeeThresholds.length - 1).toDouble(),
                                          divisions: _transferFeeThresholds.length - 1,
                                          activeColor: AppColors.accent,
                                          onChanged: (value) {
                                            final index = value.round();
                                            NewsSettingsController.instance.setMinTransferFeeEur(
                                              _transferFeeThresholds[index],
                                            );
                                          },
                                        ),
                                        Text(
                                          l10n.newsTransferMinHint,
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: AppColors.textMuted,
                                            height: 1.25,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 4),
                                _AudioToggleRow(
                                  label: l10n.newsStrongClubsTitle,
                                  value: NewsSettingsController.instance.preferences.strongClubsOnly,
                                  onChanged: NewsSettingsController.instance.setStrongClubsOnly,
                                  toggleKey: const ValueKey('settings-news-strong-clubs-toggle'),
                                ),
                                Text(
                                  l10n.newsStrongClubsHint,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textMuted,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SectionTitle(
                                  l10n.matchViewSection,
                                  icon: Icons.sports_soccer_rounded,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  l10n.matchViewHint,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.textMuted,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  l10n.matchCameraTitle,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _MatchCameraModeRow(
                                  selected: MatchViewSettingsController.instance.cameraMode,
                                  enabled: true,
                                  onSelected: MatchViewSettingsController.instance.setCameraMode,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  l10n.matchCameraHint,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textMuted,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  l10n.matchZoomTitle,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _MatchZoomRow(
                                  selected: MatchViewSettingsController.instance.zoom,
                                  enabled: true,
                                  onSelected: MatchViewSettingsController.instance.setZoom,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  l10n.matchZoomHint,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textMuted,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  l10n.matchEffectsTitle,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _MatchEffectQualityRow(
                                  selected: MatchViewSettingsController.instance.effectQuality,
                                  enabled: true,
                                  onSelected: MatchViewSettingsController.instance.setEffectQuality,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  l10n.matchEffectsHint,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textMuted,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                _AudioToggleRow(
                                  label: l10n.matchAutoReplayTitle,
                                  value: MatchViewSettingsController.instance.autoReplay,
                                  onChanged: MatchViewSettingsController.instance.setAutoReplay,
                                  toggleKey: const ValueKey('settings-match-auto-replay-toggle'),
                                ),
                                Text(
                                  l10n.matchAutoReplayHint,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textMuted,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _AudioToggleRow(
                                  label: l10n.matchReduceMotionTitle,
                                  value: MatchViewSettingsController.instance.reduceMotion,
                                  onChanged: MatchViewSettingsController.instance.setReduceMotion,
                                  toggleKey: const ValueKey('settings-match-reduce-motion-toggle'),
                                ),
                                Text(
                                  l10n.matchReduceMotionHint,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textMuted,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const CloudBackupSection(),
                                const SizedBox(height: 12),
                                const DiagnosticsSection(),
                                const SizedBox(height: 12),
                                UpdatesSettingsSection(
                                  datasetVersion: datasetVersion,
                                  season: season,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  l10n.themesCount(AppThemes.all.length),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.textDim,
                                    height: 1.25,
                                  ),
                                ),
                              ],
                            ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

int _nearestTransferThresholdIndex(int value) {
  var best = 0;
  var bestDiff = (value - SettingsScreen._transferFeeThresholds[0]).abs();
  for (var i = 1; i < SettingsScreen._transferFeeThresholds.length; i++) {
    final diff = (value - SettingsScreen._transferFeeThresholds[i]).abs();
    if (diff < bestDiff) {
      best = i;
      bestDiff = diff;
    }
  }
  return best;
}

class _CutsceneModeRow extends StatelessWidget {
  const _CutsceneModeRow({required this.selected, required this.onSelected});

  final CutsceneMode selected;
  final ValueChanged<CutsceneMode> onSelected;

  @override
  Widget build(BuildContext context) {
    final options = <(CutsceneMode, String, String)>[
      (CutsceneMode.key, ArbStrings.cutsceneModeKey, 'settings-cutscene-mode-key'),
      (CutsceneMode.all, ArbStrings.cutsceneModeAll, 'settings-cutscene-mode-all'),
      (CutsceneMode.off, ArbStrings.cutsceneModeOff, 'settings-cutscene-mode-off'),
    ];
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: InkWell(
              key: ValueKey(options[i].$3),
              onTap: () => onSelected(options[i].$1),
              borderRadius: BorderRadius.circular(9),
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected == options[i].$1 ? AppColors.accent : AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: selected == options[i].$1 ? AppColors.accent : AppColors.border,
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    options[i].$2,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: selected == options[i].$1 ? AppColors.onAccent : AppColors.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MatchCameraModeRow extends StatelessWidget {
  const _MatchCameraModeRow({
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  final Pitch3DCameraMode selected;
  final bool enabled;
  final ValueChanged<Pitch3DCameraMode> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final options = <(Pitch3DCameraMode, String, String)>[
      (Pitch3DCameraMode.auto, l10n.matchCameraAuto, 'settings-match-camera-auto'),
      (Pitch3DCameraMode.follow, l10n.matchCameraFollow, 'settings-match-camera-follow'),
      (Pitch3DCameraMode.wide, l10n.matchCameraWide, 'settings-match-camera-wide'),
      (Pitch3DCameraMode.behindGoal, l10n.matchCameraBehindGoal, 'settings-match-camera-behind'),
      (Pitch3DCameraMode.tactical, l10n.matchCameraTactical, 'settings-match-camera-tactical'),
    ];
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: Opacity(
              opacity: enabled ? 1.0 : 0.55,
              child: InkWell(
                key: ValueKey(options[i].$3),
                onTap: enabled ? () => onSelected(options[i].$1) : null,
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected == options[i].$1
                        ? AppColors.accent
                        : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: selected == options[i].$1
                          ? AppColors.accent
                          : AppColors.border,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      options[i].$2,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: selected == options[i].$1
                            ? AppColors.onAccent
                            : AppColors.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MatchZoomRow extends StatelessWidget {
  const _MatchZoomRow({
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  final double selected;
  final bool enabled;
  final ValueChanged<double> onSelected;

  @override
  Widget build(BuildContext context) {
    final options = <(double, String, String)>[
      (1.0, '1x', 'settings-match-zoom-1'),
      (1.3, '1.3x', 'settings-match-zoom-13'),
      (1.6, '1.6x', 'settings-match-zoom-16'),
      (2.0, '2x', 'settings-match-zoom-2'),
    ];
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: Opacity(
              opacity: enabled ? 1.0 : 0.55,
              child: InkWell(
                key: ValueKey(options[i].$3),
                onTap: enabled ? () => onSelected(options[i].$1) : null,
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: (selected - options[i].$1).abs() < 0.02
                        ? AppColors.accent
                        : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: (selected - options[i].$1).abs() < 0.02
                          ? AppColors.accent
                          : AppColors.border,
                    ),
                  ),
                  child: Text(
                    options[i].$2,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: (selected - options[i].$1).abs() < 0.02
                          ? AppColors.onAccent
                          : AppColors.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MatchEffectQualityRow extends StatelessWidget {
  const _MatchEffectQualityRow({
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  final MatchEffectQuality selected;
  final bool enabled;
  final ValueChanged<MatchEffectQuality> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final options = <(MatchEffectQuality, String, String)>[
      (MatchEffectQuality.auto, l10n.matchEffectsAuto, 'settings-match-effects-auto'),
      (MatchEffectQuality.high, l10n.matchEffectsHigh, 'settings-match-effects-high'),
      (MatchEffectQuality.low, l10n.matchEffectsLow, 'settings-match-effects-low'),
    ];
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Opacity(
              opacity: enabled ? 1.0 : 0.55,
              child: InkWell(
                key: ValueKey(options[i].$3),
                onTap: enabled ? () => onSelected(options[i].$1) : null,
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected == options[i].$1
                        ? AppColors.accent
                        : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: selected == options[i].$1
                          ? AppColors.accent
                          : AppColors.border,
                    ),
                  ),
                  child: Text(
                    options[i].$2,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: selected == options[i].$1
                          ? AppColors.onAccent
                          : AppColors.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _AudioToggleRow extends StatelessWidget {
  const _AudioToggleRow({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.toggleKey,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Key toggleKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
        ),
        Transform.scale(
          scale: 0.8,
          child: Switch(
            key: toggleKey,
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.accent,
          ),
        ),
      ],
    );
  }
}
