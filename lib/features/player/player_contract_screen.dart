import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';

import '../../l10n/arb_consts.dart';

/// Контракт, агент и предложения персонажу: продление, переход, запрос трансфера.
class PlayerContractScreen extends StatefulWidget {
  const PlayerContractScreen({
    super.key,
    required this.data,
    required this.career,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final Future<void> Function()? onChanged;

  @override
  State<PlayerContractScreen> createState() => _PlayerContractScreenState();
}

class _PlayerContractScreenState extends State<PlayerContractScreen> {
  bool _busy = false;

  Future<void> _accept(PlayerCareerOffer offer) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = PlayerCareerEngine.acceptOffer(widget.data, widget.career, offer.id);
    await widget.onChanged?.call();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(ArbStrings.playerContractAccepted)),
      );
    }
  }

  Future<void> _decline(PlayerCareerOffer offer) async {
    if (_busy) return;
    setState(() => _busy = true);
    PlayerCareerEngine.declineOffer(widget.career, offer.id);
    await widget.onChanged?.call();
    if (!mounted) return;
    setState(() => _busy = false);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(ArbStrings.playerContractDeclined)),
      );
    }
  }

  Future<void> _requestTransfer() async {
    if (_busy) return;
    PlayerCareerEngine.requestTransfer(widget.data, widget.career);
    await widget.onChanged?.call();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(ArbStrings.playerContractTransferRequested)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final career = widget.career;
    final pc = career.playerCareer;
    final player = pc == null ? null : widget.data.playerById(pc.playerId);
    final ps = pc == null ? null : career.players[pc.playerId];
    if (pc == null || player == null || ps == null) {
      return Scaffold(
        key: const ValueKey('player-contract-screen'),
        appBar: AppBar(title: const Text(ArbStrings.playerContractTitle)),
        body: Center(child: Text(ArbStrings.playerProfileNoHistory)),
      );
    }
    final club = ps.clubId == null ? null : widget.data.clubById(ps.clubId!);
    return Scaffold(
      key: const ValueKey('player-contract-screen'),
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
                    key: const ValueKey('player-contract-back'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    tooltip: ArbStrings.back,
                  ),
                  Expanded(
                    child: Text(
                      ArbStrings.playerContractTitle,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  _card(
                    ArbStrings.playerProfileContract,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _row(ArbStrings.playerProfileClub, club?.name ?? ArbStrings.playerContractFreeAgent),
                        _row(ArbStrings.playerProfileContractUntil, formatDateRu(ps.contractUntil)),
                        _row(ArbStrings.playerProfileWage, formatWage(ps.weeklyWageEur)),
                        _row(ArbStrings.playerProfileMarketValue, formatEuro(ps.marketValueEur)),
                        _row(ArbStrings.playerProfileAgent, '${pc.agent.name} (${pc.agent.quality})'),
                        _row(
                          ArbStrings.playerProfileTrust,
                          '${pc.coachTrust}',
                        ),
                        if (pc.transferRequested) ...[
                          const SizedBox(height: 4),
                          Text(
                            ArbStrings.playerContractTransferRequested,
                            style: TextStyle(fontSize: 11.5, color: AppColors.warning, fontWeight: FontWeight.w700),
                          ),
                        ],
                        if (club != null && !pc.transferRequested) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            key: const ValueKey('player-contract-request-transfer'),
                            onPressed: _busy ? null : _requestTransfer,
                            icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                            label: const Text(ArbStrings.playerContractRequestTransfer),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _card(
                    ArbStrings.playerContractOffers,
                    pc.offers.isEmpty
                        ? Text(
                            ArbStrings.playerContractNoOffers,
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          )
                        : Column(
                            children: [
                              for (final offer in pc.offers)
                                Container(
                                  key: ValueKey('player-offer-${offer.id}'),
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceHigh,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              widget.data.clubById(offer.clubId)?.name ?? offer.clubId,
                                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                                            ),
                                          ),
                                          Text(
                                            offer.kind == PlayerOfferKind.transfer
                                                ? ArbStrings.playerContractRequestTransfer
                                                : ArbStrings.playerContractRenew,
                                            style: TextStyle(fontSize: 10, color: AppColors.accent),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${formatWage(offer.weeklyWageEur)} · ${ArbStrings.playerProfileContractUntil}: ${formatDateRu(offer.contractUntil)}',
                                        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: FilledButton(
                                              key: ValueKey('player-offer-accept-${offer.id}'),
                                              onPressed: _busy ? null : () => _accept(offer),
                                              child: const Text(ArbStrings.playerContractAccept),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: OutlinedButton(
                                              key: ValueKey('player-offer-decline-${offer.id}'),
                                              onPressed: _busy ? null : () => _decline(offer),
                                              child: const Text(ArbStrings.playerContractDecline),
                                            ),
                                          ),
                                        ],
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
          Expanded(child: Text(label, style: TextStyle(fontSize: 11.5, color: AppColors.textMuted))),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
