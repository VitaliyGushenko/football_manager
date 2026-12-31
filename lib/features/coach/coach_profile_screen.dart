import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/motion_kit.dart';
import '../common/format.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
/// Профиль тренера: карьера, титулы, рекорды, зал славы и достижения.
class CoachProfileScreen extends StatelessWidget {
  const CoachProfileScreen({
    super.key,
    required this.data,
    required this.career,
  });

  final GameData data;
  final CareerState career;

  @override
  Widget build(BuildContext context) {
    final legacy = CoachLegacyEngine.build(data, career);
    final clubName = legacy.currentClubName.isEmpty ? ArbStrings.ui_79 : legacy.currentClubName;
    return Scaffold(
      key: const ValueKey('coach-profile-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('coach-profile-back'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: ArbStrings.back,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surfaceHigh,
                      side: BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      minimumSize: const Size(44, 44),
                      maximumSize: const Size(44, 44),
                      padding: EdgeInsets.zero,
                    ),
                    icon: Icon(Icons.arrow_back_rounded, size: 18, color: AppColors.text),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
                    ),
                    child: Icon(Icons.person_rounded, size: 23, color: AppColors.accent),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          legacy.coachName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05),
                        ),
                        Text(
                          '${legacy.coachNationality} · ${ageText(legacy.coachAge)} · $clubName · ${legacy.currentSeason}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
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
                      _buildSummary(legacy),
                      const SizedBox(height: 8),
                      if (legacy.hallOfFame) ...[
                        _buildHallOfFame(legacy),
                        const SizedBox(height: 8),
                      ],
                      _buildCareerPanel(legacy),
                      const SizedBox(height: 8),
                      _buildTrophiesPanel(legacy),
                      const SizedBox(height: 8),
                      _buildAchievements(legacy),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummary(CoachLegacy legacy) {
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          _LegacyScoreTile(score: legacy.legacyScore),
          MetricPill(label: ArbStrings.ui_81, value: '${legacy.seasonsManaged}'),
          MetricPill(label: ArbStrings.ui_82, value: '${legacy.matches}'),
          MetricPill(label: ArbStrings.ui_83, value: '${legacy.wins}', valueColor: AppColors.teal),
          MetricPill(
            label: ArbStrings.ui_84,
            value: '${(legacy.winRate * 100).round()}%',
            valueColor: AppColors.accent,
          ),
          MetricPill(label: ArbStrings.ui_85, value: '${legacy.titles}', valueColor: AppColors.gold),
          MetricPill(label: ArbStrings.ui_49, value: '${legacy.reputation}'),
          MetricPill(label: ArbStrings.ui_86, value: '${legacy.boardConfidence}%'),
          if (legacy.bestFinish != null)
            MetricPill(label: ArbStrings.ui_87, value: ArbStrings.ui_929((legacy.bestFinish)), valueColor: AppColors.accent),
        ],
      ),
    );
  }

  Widget _buildHallOfFame(CoachLegacy legacy) {
    return Container(
      key: const ValueKey('coach-hall-of-fame'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.workspace_premium_rounded, color: AppColors.gold, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              ArbStrings.ui_934((legacy.titles), (_trophyWord(legacy.titles)), (legacy.seasonsManaged), (_seasonWord(legacy.seasonsManaged))),
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.gold, height: 1.25),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCareerPanel(CoachLegacy legacy) {
    final clubs = legacy.clubsManaged;
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle(ArbStrings.ui_88, icon: Icons.route_outlined),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              MetricPill(label: ArbStrings.ui_89, value: '${legacy.leagueTitles}', valueColor: AppColors.gold),
              MetricPill(label: ArbStrings.ui_90, value: '${legacy.cupTitles}', valueColor: AppColors.teal),
              MetricPill(label: ArbStrings.ui_91, value: '${legacy.euroTitles}', valueColor: AppColors.info),
              MetricPill(label: ArbStrings.ui_92, value: '${legacy.draws}'),
              MetricPill(label: ArbStrings.ui_93, value: '${legacy.losses}'),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            ArbStrings.ui_935((clubs.length)),
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.textMuted),
          ),
          const SizedBox(height: 4),
          if (clubs.isEmpty)
            Text(ArbStrings.ui_94, style: TextStyle(fontSize: 11, color: AppColors.textMuted))
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < clubs.length; i++)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 18,
                        child: Column(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              margin: const EdgeInsets.only(top: 3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: (i == clubs.length - 1 ? AppColors.accent : AppColors.teal)
                                    .withValues(alpha: 0.25),
                                border: Border.all(
                                  color: i == clubs.length - 1 ? AppColors.accent : AppColors.teal,
                                  width: 1.4,
                                ),
                              ),
                            ),
                            if (i < clubs.length - 1)
                              Container(width: 2, height: 18, color: AppColors.border),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceHigh,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                i == clubs.length - 1 ? Icons.shield_rounded : Icons.history_rounded,
                                size: 13,
                                color: i == clubs.length - 1 ? AppColors.accent : AppColors.textMuted,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  clubs[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          if (legacy.completedSeasons > 0) ...[
            const SizedBox(height: 8),
            Text(
              ArbStrings.ui_936((legacy.completedSeasons), (legacy.currentSeason)),
              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.25),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTrophiesPanel(CoachLegacy legacy) {
    final trophies = legacy.trophies.reversed.toList(growable: false);
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_937((legacy.titles)), icon: Icons.emoji_events_outlined),
          const SizedBox(height: 5),
          if (trophies.isEmpty)
            Text(
              ArbStrings.ui_95,
              style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.3),
            )
          else
            for (final trophy in trophies)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Container(
                  key: ValueKey('coach-trophy-${trophy.competitionId}-${trophy.season}'),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.emoji_events_rounded, size: 15, color: AppColors.gold),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${trophy.competitionName} · ${trophy.clubName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        trophy.season,
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.accent),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildAchievements(CoachLegacy legacy) {
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            ArbStrings.ui_938((legacy.achievements.where((a) => a.unlocked).length), (legacy.achievements.length)),
            icon: Icons.military_tech_outlined,
          ),
          const SizedBox(height: 6),
          for (final achievement in legacy.achievements)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Container(
                key: ValueKey('coach-achievement-${achievement.id}'),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: achievement.unlocked
                      ? AppColors.accent.withValues(alpha: 0.10)
                      : AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: achievement.unlocked
                        ? AppColors.accent.withValues(alpha: 0.45)
                        : AppColors.border,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      achievement.unlocked ? Icons.star_rounded : Icons.star_border_rounded,
                      size: 18,
                      color: achievement.unlocked ? AppColors.gold : AppColors.textDim,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            achievement.title,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: achievement.unlocked ? AppColors.accent : AppColors.text,
                            ),
                          ),
                          Text(
                            achievement.description,
                            style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.25),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      achievement.progress,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: achievement.unlocked ? AppColors.teal : AppColors.textDim,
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

  static String _trophyWord(int count) {
    if (count % 10 == 1 && count % 100 != 11) return ArbStrings.ui_96;
    if (count % 10 >= 2 && count % 10 <= 4 && (count % 100 < 12 || count % 100 > 14)) return ArbStrings.ui_97;
    return ArbStrings.ui_98;
  }

  static String _seasonWord(int count) {
    if (count % 10 == 1 && count % 100 != 11) return ArbStrings.ui_99;
    if (count % 10 >= 2 && count % 10 <= 4 && (count % 100 < 12 || count % 100 > 14)) return ArbStrings.ui_100;
    return ArbStrings.ui_101;
  }
}

/// Плитка наследия тренера с анимированным счётчиком (`CountUp`).
class _LegacyScoreTile extends StatelessWidget {
  const _LegacyScoreTile({required this.score});

  final int score;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${ArbStrings.ui_80}: $score',
      excludeSemantics: true,
      child: Container(
        key: const ValueKey('coach-legacy-score'),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(AppColors.surfaceHigh, AppColors.gold, 0.12)!,
              AppColors.surface,
            ],
          ),
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: Icon(Icons.auto_awesome_rounded, size: 15, color: AppColors.gold),
            ),
            const SizedBox(width: 7),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CountUp(
                  value: score,
                  duration: MotionTokens.dramatic,
                  style: AppTypography.title(size: 15, color: AppColors.gold),
                ),
                Text(
                  ArbStrings.ui_80,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption(size: 10, color: AppColors.textMuted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
