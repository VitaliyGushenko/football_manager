import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';

/// Трофейная комната клуба: реальная история из датасета и игровые титулы.
class TrophyRoomScreen extends StatelessWidget {
  const TrophyRoomScreen({
    super.key,
    required this.data,
    required this.career,
  });

  final GameData data;
  final CareerState career;

  static String _trophyWord(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'титул';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'титула';
    return 'титулов';
  }

  @override
  Widget build(BuildContext context) {
    final club = data.clubById(career.clubId);
    final clubId = career.clubId;
    final honours = clubId.isEmpty ? const <String, int>{} : TrophyEngine.clubHonours(data, career, clubId);
    final total = honours.values.fold<int>(0, (sum, value) => sum + value);
    final current = clubId.isEmpty ? const <String>[] : TrophyEngine.currentSeasonHonours(data, career, clubId);
    final coachTotal = TrophyEngine.coachHonours(data, career);
    final catalog = clubId.isEmpty
        ? const <TrophyCompetition>[]
        : TrophyEngine.clubCatalog(data, career, clubId);

    return Scaffold(
      key: const ValueKey('trophy-room-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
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
                    icon: Icon(Icons.arrow_back_rounded, size: 18, color: AppColors.text),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                    ),
                    child: Icon(Icons.emoji_events_rounded, size: 20, color: AppColors.gold),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Трофейная комната',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05),
                        ),
                        Text(
                          '${club?.name ?? 'Клуб'} · сезон ${career.season}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Row(
                        children: [
                          MetricPill(
                            label: 'Трофеи клуба',
                            value: '$total',
                            icon: Icons.emoji_events_outlined,
                            valueColor: AppColors.gold,
                          ),
                          const SizedBox(width: 6),
                          MetricPill(
                            label: 'Ваши трофеи',
                            value: '$coachTotal',
                            icon: Icons.workspace_premium_outlined,
                            valueColor: AppColors.accent,
                          ),
                          const SizedBox(width: 6),
                          MetricPill(
                            label: 'В этом сезоне',
                            value: '+${current.length}',
                            icon: Icons.auto_awesome_outlined,
                            valueColor: current.isNotEmpty ? AppColors.teal : AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Panel(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth > 1000
                          ? 4
                          : (constraints.maxWidth > 620 ? 3 : 2);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SectionTitle(
                            'Витрина трофеев · ${catalog.length} турниров',
                            icon: Icons.museum_outlined,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Только трофеи вашего клуба: реальная история на начало сезона 2025/26 и победы в вашей карьере.',
                            style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.25),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Изображения трофеев: Images by Woopicx.com',
                            key: const ValueKey('trophy-credits'),
                            style: TextStyle(fontSize: 9.5, color: AppColors.textDim, height: 1.2),
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: catalog.isEmpty
                                ? const _EmptyTrophyRoom()
                                : GridView.builder(
                                    padding: EdgeInsets.zero,
                                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      mainAxisExtent: 154,
                                      crossAxisSpacing: 8,
                                      mainAxisSpacing: 8,
                                    ),
                                    itemCount: catalog.length,
                                    itemBuilder: (context, index) {
                                      final comp = catalog[index];
                                      final count = honours[comp.id] ?? 0;
                                      final wonThisSeason = current.contains(comp.id);
                                      return _TrophyCard(
                                        key: ValueKey('trophy-card-${comp.id}'),
                                        competition: comp,
                                        count: count,
                                        wonThisSeason: wonThisSeason,
                                        trophyWord: _trophyWord,
                                      );
                                    },
                                  ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyTrophyRoom extends StatelessWidget {
  const _EmptyTrophyRoom();

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const ValueKey('trophy-empty-state'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Icon(
                Icons.emoji_events_outlined,
                size: 30,
                color: AppColors.textDim,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'У клуба пока нет трофеев',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              'Выиграйте чемпионат, национальный кубок или еврокубок — и они появятся здесь.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrophyCard extends StatelessWidget {
  const _TrophyCard({
    super.key,
    required this.competition,
    required this.count,
    required this.wonThisSeason,
    required this.trophyWord,
  });

  final TrophyCompetition competition;
  final int count;
  final bool wonThisSeason;
  final String Function(int) trophyWord;

  @override
  Widget build(BuildContext context) {
    final accent = wonThisSeason
        ? AppColors.gold
        : (count > 0 ? AppColors.accent : AppColors.textDim);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: wonThisSeason
              ? AppColors.gold.withValues(alpha: 0.65)
              : (count > 0 ? AppColors.border : AppColors.border.withValues(alpha: 0.6)),
          width: wonThisSeason ? 1.5 : 1,
        ),
      ),
      child: Column(
        children: [
          Expanded(
            child: Image.asset(
              TrophyEngine.trophyAssetPath(competition.id),
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              errorBuilder: (context, error, stackTrace) => Icon(
                Icons.emoji_events_rounded,
                size: 44,
                color: accent,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            competition.shortName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, height: 1.1),
          ),
          const SizedBox(height: 1),
          Text(
            count > 0 ? '$count ${trophyWord(count)}' : 'Пока без титулов',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: count > 0 ? 12 : 9.5,
              fontWeight: count > 0 ? FontWeight.w900 : FontWeight.w500,
              color: accent,
            ),
          ),
          if (wonThisSeason)
            Container(
              margin: const EdgeInsets.only(top: 3),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'В ЭТОМ СЕЗОНЕ',
                style: TextStyle(fontSize: 7.5, fontWeight: FontWeight.w900, color: AppColors.gold, letterSpacing: 0.3),
              ),
            ),
        ],
      ),
    );
  }
}
