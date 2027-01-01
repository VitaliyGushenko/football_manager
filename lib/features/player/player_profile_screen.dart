import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';

import '../../l10n/arb_consts.dart';

/// Профиль персонажа: биография, атрибуты, статистика, контракт, тренировки.
class PlayerProfileScreen extends StatefulWidget {
  const PlayerProfileScreen({
    super.key,
    required this.data,
    required this.career,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final Future<void> Function()? onChanged;

  @override
  State<PlayerProfileScreen> createState() => _PlayerProfileScreenState();
}

class _PlayerProfileScreenState extends State<PlayerProfileScreen> {
  CareerState get career => widget.career;
  GameData get data => widget.data;

  String _focusLabel(String key) => switch (key) {
        'finishing' => ArbStrings.playerTrainingFinishing,
        'passing' => ArbStrings.playerTrainingPassing,
        'dribbling' => ArbStrings.playerTrainingDribbling,
        'physical' => ArbStrings.playerTrainingPhysical,
        'tactical' => ArbStrings.playerTrainingTactical,
        _ => ArbStrings.playerTrainingBalanced,
      };

  @override
  Widget build(BuildContext context) {
    final pc = career.playerCareer;
    final playerId = pc?.playerId ?? '';
    final player = data.playerById(playerId);
    final ps = career.players[playerId];
    final club = data.clubById(career.clubId);
    final overallDelta = ps == null || player == null ? 0 : ps.overallSeasonDelta(player.overall);
    final potentialDelta = ps == null || player == null ? 0 : ps.potentialSeasonDelta(player.potential);
    final valueGrowthPct = ps?.marketValueSeasonGrowthPct?.round();
    final overallDeltaText = overallDelta > 0 ? '+$overallDelta' : '$overallDelta';
    final potentialDeltaText = potentialDelta > 0 ? '+$potentialDelta' : '$potentialDelta';
    final valueDeltaText = valueGrowthPct == null
        ? '—'
        : (valueGrowthPct > 0 ? '+$valueGrowthPct%' : '$valueGrowthPct%');
    if (pc == null || player == null || ps == null) {
      return Scaffold(
        key: const ValueKey('player-profile-screen'),
        appBar: AppBar(title: const Text(ArbStrings.playerProfileTitle)),
        body: Center(child: Text(ArbStrings.playerProfileNoHistory)),
      );
    }
    return Scaffold(
      key: const ValueKey('player-profile-screen'),
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  IconButton(
                    key: const ValueKey('player-profile-back'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    tooltip: ArbStrings.back,
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    child: Text(
                      '${ArbStrings.playerProfileTitle}: ${player.shortName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
                children: [
                  _card(
                    ArbStrings.playerProfileBio,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${player.name} · #${player.squadNumber ?? '—'} · ${positionLabel(player.primaryPosition)}',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.accent.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.accent.withValues(alpha: 0.5)),
                              ),
                              child: Text(
                                '${player.overall} / ${player.potential}',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _row(ArbStrings.playerProfileClub, club?.name ?? '—'),
                        _row(ArbStrings.playerProfileAge, ageText(player.age)),
                        _row(ArbStrings.playerProfileBirth, player.dateOfBirth ?? '—'),
                        _row(ArbStrings.playerProfileNationality, player.nationality.nameRu),
                        _row(ArbStrings.playerProfileHeight, formatHeight(player.heightCm)),
                        _row(ArbStrings.playerProfileWeight, '${player.weightKg}'),
                        _row(ArbStrings.playerProfileFoot, formatFoot(player.preferredFoot)),
                        _row(ArbStrings.playerProfileNumber, '${player.squadNumber ?? '—'}'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _card(
                    ArbStrings.playerProfileAttributes,
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final def in outfieldAttributeDefs)
                          Container(
                            width: 116,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceHigh,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    def.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                                  ),
                                ),
                                Text(
                                  '${player.attributes[def.key] ?? 0}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _card(
                    ArbStrings.playerProfileStats,
                    Column(
                      children: [
                        Wrap(
                          spacing: 14,
                          runSpacing: 8,
                          children: [
                            _stat(ArbStrings.playerProfileAppearances, '${ps.appearances}'),
                            _stat(ArbStrings.playerProfileGoals, '${ps.goals}'),
                            _stat(ArbStrings.playerProfileAssists, '${ps.assists}'),
                            _stat(ArbStrings.playerProfileMinutes, '${ps.minutesPlayed}'),
                            _stat(
                              ArbStrings.playerProfileAverageRating,
                              ps.averageRating > 0 ? ps.averageRating.toStringAsFixed(2) : '—',
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (ps.competitionStats.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          for (final entry in ps.competitionStats.entries)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      data.leagueById(entry.key)?.name ?? entry.key,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                                    ),
                                  ),
                                  Text(
                                    '${entry.value.appearances} · ${entry.value.goals}/${entry.value.assists}'
                                    ' · ${entry.value.ratingCount > 0 ? (entry.value.ratingSum / entry.value.ratingCount).toStringAsFixed(2) : '—'}',
                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _meter(ArbStrings.playerProfileTrust, pc.coachTrust),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _meter(ArbStrings.playerProfileFans, pc.fanAffinity),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _meter(ArbStrings.playerProfileMedia, pc.mediaReputation),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            ArbStrings.playerTrainingFocus,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final focus in PlayerTrainingFocus.values)
                              ChoiceChip(
                                key: ValueKey('player-training-focus-${focus.name}'),
                                label: Text(_focusLabel(focus.name)),
                                selected: pc.trainingFocus == focus.name,
                                onSelected: (_) async {
                                  final messenger = ScaffoldMessenger.of(context);
                                  PlayerCareerEngine.setTrainingFocus(
                                    career,
                                    focus,
                                  );
                                  setState(() {});
                                  await widget.onChanged?.call();
                                  if (!mounted) return;
                                  messenger.showSnackBar(
                                    const SnackBar(content: Text(ArbStrings.playerTrainingSaved)),
                                  );
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _card(
                    ArbStrings.playerProfileContract,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _row(ArbStrings.playerProfileContractUntil, formatDateRu(ps.contractUntil)),
                        _row(ArbStrings.playerProfileWage, formatWage(ps.weeklyWageEur)),
                        _row(ArbStrings.playerProfileMarketValue, formatEuro(ps.marketValueEur)),
                        _row(ArbStrings.playerProfileOverallSeasonDelta, overallDeltaText),
                        _row(ArbStrings.playerProfilePotentialSeasonDelta, potentialDeltaText),
                        _row(ArbStrings.playerProfileValueSeasonDelta, valueDeltaText),
                        _row(
                          ArbStrings.playerProfileAgent,
                          '${pc.agent.name} (${pc.agent.quality})',
                        ),
                        if (pc.offers.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          const Text(
                            ArbStrings.playerContractOffers,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 4),
                          for (final offer in pc.offers)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text(
                                '${data.clubById(offer.clubId)?.name ?? offer.clubId} — '
                                '${formatWage(offer.weeklyWageEur)}, '
                                '${formatDateRu(offer.contractUntil)}',
                                style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  if (pc.pressHistory.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _card(
                      ArbStrings.playerPressTitle,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final record in pc.pressHistory.reversed.take(8))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                record.skipped
                                    ? '${record.date} · ${ArbStrings.playerPressSkipped}'
                                    : '${record.date} · ${record.headline}',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (pc.achievements.isNotEmpty)
                    _card(
                      ArbStrings.playerProfileAchievements,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final item in pc.achievements.reversed.take(8))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text('• $item', style: const TextStyle(fontSize: 11.5)),
                            ),
                        ],
                      ),
                    ),
                  if (pc.achievements.isNotEmpty) const SizedBox(height: 10),
                  _card(
                    ArbStrings.playerProfileMatchHistory,
                    pc.matchLog.isEmpty
                        ? Text(
                            ArbStrings.playerProfileNoHistory,
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          )
                        : Column(
                            children: [
                              for (final log in pc.matchLog.reversed.take(15))
                                Container(
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  decoration: BoxDecoration(
                                    border: Border(bottom: BorderSide(color: AppColors.border)),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${log.date} · ${data.clubById(log.opponentClubId)?.shortName ?? log.opponentClubId} '
                                          '${log.home ? '' : '(${ArbStrings.playerMatchAway})'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      Text(
                                        '${log.minutes}′ · ${log.rating > 0 ? log.rating.toStringAsFixed(1) : '—'}'
                                        '${log.goals > 0 ? ' · ⚽${log.goals}' : ''}'
                                        '${log.assists > 0 ? ' · 🎯${log.assists}' : ''}'
                                        '${log.motm ? ' · ★' : ''}',
                                        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(String title, Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
          ),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        Text(label, style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
      ],
    );
  }

  Widget _meter(String label, int value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: $value', style: TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
        const SizedBox(height: 3),
        LinearProgressIndicator(
          value: (value / 100).clamp(0.0, 1.0),
          minHeight: 5,
          backgroundColor: AppColors.surfaceHigh,
          color: AppColors.accent,
        ),
      ],
    );
  }
}
