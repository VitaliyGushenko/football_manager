import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';

import '../../l10n/arb_consts.dart';

enum PlayerMatchCardAction { play, simulate }

/// Карточка матча игрока: соперник, турнир, решение тренера и состояние
/// персонажа. Без тренерской установки и редактирования тактики.
class PlayerMatchCardScreen extends StatelessWidget {
  const PlayerMatchCardScreen({
    super.key,
    required this.data,
    required this.career,
    required this.fixture,
    required this.coachPlan,
  });

  final GameData data;
  final CareerState career;
  final Fixture fixture;
  final CoachPlanResult coachPlan;

  @override
  Widget build(BuildContext context) {
    final club = data.clubById(career.clubId);
    final home = fixture.homeClubId == career.clubId;
    final opponent = data.clubById(home ? fixture.awayClubId : fixture.homeClubId);
    final league = data.leagueById(fixture.leagueId);
    final pc = career.playerCareer;
    final ps = pc == null ? null : career.players[pc.playerId];
    final player = pc == null ? null : data.playerById(pc.playerId);
    final decisionText = switch (coachPlan.decision) {
      PlayerCoachDecision.starter => ArbStrings.playerHubDecisionStarter,
      PlayerCoachDecision.bench => ArbStrings.playerHubDecisionBench,
      PlayerCoachDecision.outOfSquad => ArbStrings.playerHubDecisionOut,
    };
    final canPlay = coachPlan.decision != PlayerCoachDecision.outOfSquad &&
        (ps?.isAvailable ?? false);
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        );
    return Scaffold(
      key: const ValueKey('player-match-card-screen'),
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  key: const ValueKey('player-match-card-back'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  tooltip: ArbStrings.back,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ArbStrings.playerHubNextMatch,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                      ),
                      Text(
                        '${league?.name ?? fixture.leagueId} · ${formatDateRu(fixture.date)}',
                        style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${club?.name ?? ''} — ${opponent?.name ?? ''}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        home ? ArbStrings.playerMatchHome : ArbStrings.playerMatchAway,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 12),
                      row(ArbStrings.playerHubCoachDecision, decisionText),
                      if (coachPlan.reason.isNotEmpty)
                        Text(
                          coachPlan.reason,
                          style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                        ),
                      const SizedBox(height: 10),
                      if (player != null && ps != null) ...[
                        row(
                          ArbStrings.playerProfileBio,
                          '${player.shortName} · ${positionLabel(player.primaryPosition)} · #${player.squadNumber ?? '—'}',
                        ),
                        row(ArbStrings.playerHubForm, ps.form.toStringAsFixed(2)),
                        row(ArbStrings.playerMatchStamina, '${(ps.fitness).round()}%'),
                        row(ArbStrings.playerMatchMorale, (ps.morale).round().toString()),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              key: const ValueKey('player-match-card-play'),
                              onPressed: canPlay
                                  ? () => Navigator.of(context).pop(PlayerMatchCardAction.play)
                                  : null,
                              icon: const Icon(Icons.play_arrow_rounded, size: 19),
                              label: const Text(ArbStrings.playerMatchPlay),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const ValueKey('player-match-card-simulate'),
                              onPressed: () => Navigator.of(context).pop(PlayerMatchCardAction.simulate),
                              icon: const Icon(Icons.fast_forward_rounded, size: 18),
                              label: const Text(ArbStrings.playerMatchSimulate),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
