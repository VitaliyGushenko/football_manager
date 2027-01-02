import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../world/player_screen.dart';
import '../world/world_widgets.dart';

import '../../l10n/arb_consts.dart';

/// «Дневник карьеры»: хроника ключевых событий, сгруппированная по сезонам.
class ChronicleScreen extends StatelessWidget {
  const ChronicleScreen({super.key, required this.data, required this.career});

  final GameData data;
  final CareerState career;

  @override
  Widget build(BuildContext context) {
    final entries = career.chronicle.reversed.toList(growable: false);
    final seasons = <String, List<ChronicleEntry>>{};
    for (final entry in entries) {
      final season = entry.season.isEmpty ? '—' : entry.season;
      seasons.putIfAbsent(season, () => <ChronicleEntry>[]).add(entry);
    }
    final seasonKeys = seasons.keys.toList()..sort((a, b) => b.compareTo(a));
    final paper = ChronicleEngine.newspaper(data, career);
    return Scaffold(
      key: const ValueKey('chronicle-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WorldHeader(
                title: ArbStrings.journalScreenTitle,
                subtitle: ArbStrings.journalSubtitle(career.coachName, entries.length),
                icon: Icons.menu_book_rounded,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: entries.isEmpty
                    ? Center(
                        child: Text(
                          ArbStrings.journalEmpty,
                          style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                        ),
                      )
                    : ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          _NewspaperCard(paper: paper),
                          const SizedBox(height: 6),
                          for (final season in seasonKeys) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 6, bottom: 4),
                              child: Text(
                                ArbStrings.journalSeason(season),
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                              ),
                            ),
                            for (final entry in seasons[season]!)
                              _ChronicleCard(data: data, career: career, entry: entry),
                            const SizedBox(height: 6),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Газета сезона»: первая полоса с главным заголовком и ключевыми сюжетами.
class _NewspaperCard extends StatelessWidget {
  const _NewspaperCard({required this.paper});

  final SeasonNewspaper paper;

  @override
  Widget build(BuildContext context) {
    final stories = paper.stories.take(4).toList(growable: false);
    return Container(
      key: const ValueKey('newspaper-card'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.newspaper_rounded, size: 15, color: AppColors.gold),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  ArbStrings.newspaperTitle.toUpperCase(),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.4, color: AppColors.gold),
                ),
              ),
              Text(
                ArbStrings.newspaperSeason(paper.season),
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            paper.headline,
            style: const TextStyle(fontFamily: AppTypography.displayFamily, fontSize: 17, height: 1.12),
          ),
          if (paper.lead.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              paper.lead,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
            ),
          ],
          if (stories.isNotEmpty) ...[
            const SizedBox(height: 7),
            Container(height: 1, color: AppColors.border),
            for (final story in stories) ...[
              const SizedBox(height: 5),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(color: AppColors.gold, shape: BoxShape.circle),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      story.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, fontWeight: story.weight >= 3 ? FontWeight.w900 : FontWeight.w700, height: 1.2),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ChronicleCard extends StatelessWidget {
  const _ChronicleCard({required this.data, required this.career, required this.entry});

  final GameData data;
  final CareerState career;
  final ChronicleEntry entry;

  IconData get _icon => switch (entry.kind) {
        'trophy' => Icons.emoji_events_rounded,
        'promotion' => Icons.trending_up_rounded,
        'relegation' => Icons.trending_down_rounded,
        'transfer' => Icons.swap_horiz_rounded,
        'arc' => Icons.auto_stories_rounded,
        'board' => Icons.business_center_rounded,
        'takeover' => Icons.handshake_rounded,
        'stadium' => Icons.stadium_rounded,
        'award' => Icons.military_tech_rounded,
        'goal' => Icons.flag_rounded,
        'debut' => Icons.auto_awesome_rounded,
        'record' => Icons.workspace_premium_rounded,
        'season' => Icons.calendar_month_rounded,
        'event' => Icons.bolt_rounded,
        _ => Icons.circle_rounded,
      };

  Color get _color => switch (entry.kind) {
        'trophy' || 'award' || 'record' => AppColors.gold,
        'promotion' || 'goal' || 'debut' => AppColors.teal,
        'relegation' => AppColors.danger,
        'transfer' || 'arc' => AppColors.accent,
        'board' || 'takeover' || 'stadium' => AppColors.warning,
        'season' => AppColors.textMuted,
        _ => AppColors.info,
      };

  @override
  Widget build(BuildContext context) {
    final player = entry.playerId == null ? null : data.playerById(entry.playerId!);
    final key = _color;
    final weight = entry.weight.clamp(1, 3);
    final card = Container(
      key: ValueKey('chronicle-${entry.id}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: weight >= 3 ? key.withValues(alpha: 0.10) : AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: weight >= 3 ? key.withValues(alpha: 0.55) : AppColors.border,
          width: weight >= 3 ? 1.4 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: key.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: key.withValues(alpha: 0.4)),
            ),
            child: Icon(_icon, size: 15, color: key),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.title,
                        style: TextStyle(
                          fontSize: weight >= 3 ? 12.5 : 12,
                          fontWeight: FontWeight.w900,
                          height: 1.15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      formatShortDate(parseIsoDate(entry.date)),
                      style: TextStyle(fontSize: 9.5, color: AppColors.textDim, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                if (entry.text.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    entry.text,
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.25),
                  ),
                ],
                if (player != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    player.shortName,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: key),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    if (player == null) return card;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PlayerScreen(
              data: data,
              career: career,
              playerId: player.id,
            ),
          ),
        );
      },
      child: card,
    );
  }
}
