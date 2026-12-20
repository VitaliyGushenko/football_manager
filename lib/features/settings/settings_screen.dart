import 'package:material_ui/material_ui.dart';

import '../../app/news_settings_controller.dart';
import '../../app/theme.dart';
import '../../app/theme_controller.dart';
import '../../app/theme_picker.dart';
import '../../l10n/l10n.dart';
import '../../services/audio/audio_service.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../updates/updates_settings_section.dart';
import 'cloud_backup_section.dart';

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
                                const CloudBackupSection(),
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
