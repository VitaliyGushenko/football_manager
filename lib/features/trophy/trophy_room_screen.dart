import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/atmosphere.dart';
import '../common/format.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
/// Трофейная комната клуба: реальная история из датасета и игровые титулы.
class TrophyRoomScreen extends StatelessWidget {
  const TrophyRoomScreen({
    super.key,
    required this.data,
    required this.career,
    this.clubId,
    this.embedded = false,
  });

  final GameData data;
  final CareerState career;

  /// Клуб, чью трофейную комнату показываем; по умолчанию — клуб тренера.
  final String? clubId;

  /// Встроенный режим: без собственного Scaffold, шапки и кнопки «Назад».
  final bool embedded;

  static String _trophyWord(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return ArbStrings.ui_96;
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return ArbStrings.ui_97;
    return ArbStrings.ui_98;
  }

  Future<void> _showTrophyDetail(
    BuildContext context, {
    required TrophyCompetition competition,
    required int count,
    required bool wonThisSeason,
    required String clubName,
    required String targetClubId,
  }) async {
    final history = TrophyEngine.history(data, career, targetClubId, competition.id);
    await showDialog<void>(
      context: context,
      builder: (context) {
        final height = MediaQuery.sizeOf(context).height;
        return Dialog(
          insetPadding: const EdgeInsets.all(12),
          backgroundColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 500, maxHeight: height * 0.86),
            child: Panel(
              key: const ValueKey('trophy-detail-dialog'),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: SingleChildScrollView(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.emoji_events_rounded, color: AppColors.gold, size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                competition.name,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                              ),
                              Text(
                                ArbStrings.ui_1263(
                                  (clubName),
                                  (competition.kind == 'league'
                                      ? ArbStrings.ui_1249
                                      : (competition.kind == 'cup' ? ArbStrings.ui_1250 : ArbStrings.ui_1251)),
                                ),
                                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('trophy-detail-close'),
                          onPressed: () => Navigator.of(context).pop(),
                          tooltip: ArbStrings.close,
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        MetricPill(label: ArbStrings.ui_85, value: '${history.wins}', valueColor: AppColors.gold),
                        MetricPill(label: ArbStrings.ui_774, value: '${history.finals}', valueColor: AppColors.accent),
                        MetricPill(label: ArbStrings.ui_775, value: '${history.runnerUp}', valueColor: AppColors.teal),
                        if (wonThisSeason) const MetricPill(label: ArbStrings.ui_776, value: ArbStrings.ui_777),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const SectionTitle(ArbStrings.ui_778, icon: Icons.workspace_premium_outlined),
                    const SizedBox(height: 4),
                    if (history.winYears.isEmpty)
                      Text(ArbStrings.ui_779, style: TextStyle(fontSize: 11, color: AppColors.textMuted))
                    else
                      Text(
                        history.winYears.reversed.join(' · '),
                        key: const ValueKey('trophy-detail-win-years'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.35),
                      ),
                    const SizedBox(height: 8),
                    const SectionTitle(ArbStrings.ui_780, icon: Icons.stadium_outlined),
                    const SizedBox(height: 4),
                    if (history.finalYears.isEmpty)
                      Text(ArbStrings.ui_781, style: TextStyle(fontSize: 11, color: AppColors.textMuted))
                    else
                      Text(
                        '${history.finalYears.reversed.join(' · ')}'
                        '${history.runnerUp > 0 ? ArbStrings.ui_1274((history.runnerUp)) : ''}',
                        key: const ValueKey('trophy-detail-finals'),
                        style: TextStyle(fontSize: 11.5, color: AppColors.text, height: 1.35),
                      ),
                    if (history.wins > 0 && history.winYears.any((year) => year <= 2025)) ...[
                      const SizedBox(height: 8),
                      Text(
                        ArbStrings.ui_782,
                        style: TextStyle(fontSize: 9.5, color: AppColors.textDim, height: 1.25),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showClubRecordsDialog(BuildContext context, String clubName, ClubRecords records) async {
    final height = MediaQuery.sizeOf(context).height;
    Widget line(String label, String value, String keyName) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Container(
            key: ValueKey(keyName),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(label, style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        );
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 480, maxHeight: height * 0.86),
          child: Panel(
            key: const ValueKey('club-records-dialog'),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(Icons.history_rounded, color: AppColors.accent, size: 21),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          ArbStrings.ui_1147((clubName.isEmpty ? ArbStrings.ui_1244 : clubName)),
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('club-records-close'),
                        onPressed: () => Navigator.of(context).pop(),
                        tooltip: ArbStrings.close,
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  line(ArbStrings.ui_783, '${records.titles}', 'club-record-titles'),
                  line(
                    ArbStrings.ui_784,
                    records.bestFinish == null
                        ? '—'
                        : ArbStrings.ui_1148((records.bestFinish), (records.bestFinishSeason != null ? ' (${records.bestFinishSeason})' : '')),
                    'club-record-best-finish',
                  ),
                  line(
                    ArbStrings.ui_785,
                    records.biggestWin == null
                        ? '—'
                        : ArbStrings.ui_1149((records.biggestWin!.scoreline), (records.biggestWin!.opponentName), (records.biggestWin!.competitionName), (formatDateRu(records.biggestWin!.date))),
                    'club-record-biggest-win',
                  ),
                  line(
                    ArbStrings.ui_786,
                    records.biggestDefeat == null
                        ? '—'
                        : ArbStrings.ui_1150((records.biggestDefeat!.scoreline), (records.biggestDefeat!.opponentName), (records.biggestDefeat!.competitionName), (formatDateRu(records.biggestDefeat!.date))),
                    'club-record-biggest-defeat',
                  ),
                  line(
                    ArbStrings.ui_787,
                    records.topScorerName == null
                        ? '—'
                        : ArbStrings.ui_1151((records.topScorerName), (records.topScorerGoals), (records.topScorerSeason != null ? ' (${records.topScorerSeason})' : '')),
                    'club-record-top-scorer',
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ArbStrings.ui_788,
                    style: TextStyle(fontSize: 9.5, color: AppColors.textDim, height: 1.25),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final targetClubId = clubId ?? career.clubId;
    final club = data.clubById(targetClubId);
    final isOwnClub = targetClubId.isNotEmpty && targetClubId == career.clubId;
    final honours = targetClubId.isEmpty
        ? const <String, int>{}
        : TrophyEngine.clubHonours(data, career, targetClubId);
    final total = honours.values.fold<int>(0, (sum, value) => sum + value);
    final current = targetClubId.isEmpty
        ? const <String>[]
        : TrophyEngine.currentSeasonHonours(data, career, targetClubId);
    final coachTotal = isOwnClub ? TrophyEngine.coachHonours(data, career) : 0;
    final catalog = targetClubId.isEmpty
        ? const <TrophyCompetition>[]
        : TrophyEngine.clubCatalog(data, career, targetClubId);
    final records = targetClubId.isEmpty
        ? null
        : ClubRecordsEngine.build(data, career, targetClubId);

    final metrics = Row(
      children: [
        MetricPill(
          label: ArbStrings.ui_789,
          value: '$total',
          icon: Icons.emoji_events_outlined,
          valueColor: AppColors.gold,
        ),
        if (isOwnClub) ...[
          const SizedBox(width: 6),
          MetricPill(
            label: ArbStrings.ui_790,
            value: '$coachTotal',
            icon: Icons.workspace_premium_outlined,
            valueColor: AppColors.accent,
          ),
        ],
        const SizedBox(width: 6),
        MetricPill(
          label: ArbStrings.ui_791,
          value: '+${current.length}',
          icon: Icons.auto_awesome_outlined,
          valueColor: current.isNotEmpty ? AppColors.teal : AppColors.textMuted,
        ),
      ],
    );

    final showcase = Panel(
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
                ArbStrings.ui_1152((catalog.length)),
                icon: Icons.museum_outlined,
                trailing: records == null
                    ? null
                    : TextButton.icon(
                        key: const ValueKey('trophy-club-records'),
                        onPressed: () => _showClubRecordsDialog(context, club?.name ?? '', records),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.accent,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                          minimumSize: const Size(0, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.history_rounded, size: 14),
                        label: const Text(ArbStrings.ui_792, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                      ),
              ),
              const SizedBox(height: 4),
              Text(
                isOwnClub
                    ? ArbStrings.ui_793
                    : ArbStrings.ui_1153((club?.name ?? '')),
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.25),
              ),
              const SizedBox(height: 2),
              Text(
                ArbStrings.ui_794,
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
                            onTap: targetClubId.isEmpty
                                ? null
                                : () => _showTrophyDetail(
                                      context,
                                      competition: comp,
                                      count: count,
                                      wonThisSeason: wonThisSeason,
                                      clubName: club?.name ?? '',
                                      targetClubId: targetClubId,
                                    ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );

    if (embedded) {
      return KeyedSubtree(
        key: const ValueKey('trophy-room-screen'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: metrics),
            const SizedBox(height: 6),
            Expanded(child: showcase),
          ],
        ),
      );
    }

    return Scaffold(
      key: const ValueKey('trophy-room-screen'),
      body: AtmosphereScene(
        kind: AtmosphereKind.trophyHall,
        child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: ArbStrings.back,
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
                          ArbStrings.ui_795,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.05),
                        ),
                        Text(
                          ArbStrings.ui_1154((club?.name ?? ArbStrings.ui_177), (career.season)),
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
                      child: metrics,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(child: showcase),
            ],
          ),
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
              ArbStrings.ui_796,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              ArbStrings.ui_797,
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
    this.onTap,
  });

  final TrophyCompetition competition;
  final int count;
  final bool wonThisSeason;
  final String Function(int) trophyWord;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = wonThisSeason
        ? AppColors.gold
        : (count > 0 ? AppColors.accent : AppColors.textDim);
    return Semantics(
      button: onTap != null,
      label: ArbStrings.ui_1265(
        (competition.shortName),
        (count > 0 ? '$count ${trophyWord(count)}' : ArbStrings.ui_1252),
      ),
      child: Material(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
            decoration: BoxDecoration(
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
            count > 0 ? '$count ${trophyWord(count)}' : ArbStrings.ui_798,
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
                ArbStrings.ui_799,
                style: TextStyle(fontSize: 7.5, fontWeight: FontWeight.w900, color: AppColors.gold, letterSpacing: 0.3),
              ),
            ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}
