import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/arb_consts.dart';
import '../common/format.dart';
import '../common/widgets.dart';
import '../world/club_screen.dart';
import '../world/player_screen.dart';

/// Итоги закрывшегося трансферного окна: самые дорогие сделки со ссылками
/// на игрока и клубы.
Future<void> showTransferWindowRecapDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required String windowKey,
  Future<void> Function()? onChanged,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => TransferWindowRecapDialog(
      data: data,
      career: career,
      windowKey: windowKey,
      onChanged: onChanged,
    ),
  );
}

class TransferWindowRecapDialog extends StatelessWidget {
  const TransferWindowRecapDialog({
    super.key,
    required this.data,
    required this.career,
    required this.windowKey,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final String windowKey;
  final Future<void> Function()? onChanged;

  void _openPlayer(BuildContext context, String playerId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          data: data,
          career: career,
          playerId: playerId,
          onChanged: onChanged,
        ),
      ),
    );
  }

  void _openClub(BuildContext context, String clubId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClubScreen(
          data: data,
          career: career,
          clubId: clubId,
          onChanged: onChanged,
        ),
      ),
    );
  }

  String _feeText(TransferRecord record) {
    if (record.isLoan) {
      final fee = record.loanFeeEur;
      return fee > 0 ? formatEuro(fee) : ArbStrings.transferWindowRecapLoan;
    }
    if (record.isSwap) {
      return record.feeEur == 0
          ? ArbStrings.ui_710
          : ArbStrings.ui_1127(formatEuro(record.feeEur.abs()));
    }
    if (record.fromClubId == null) return ArbStrings.ui_684;
    return formatEuro(record.feeEur);
  }

  @override
  Widget build(BuildContext context) {
    final recap = TransferWindowRecap.forKey(career, windowKey);
    final phone = usePhoneLayout(context);
    final windowLabel = (recap?.isSummer ?? true)
        ? ArbStrings.transferWindowRecapSummer
        : ArbStrings.transferWindowRecapWinter;
    final season = recap?.season ?? '';
    final transfers = recap?.transfers ?? const <TransferRecord>[];
    return Dialog(
      key: const ValueKey('transfer-window-recap-dialog'),
      insetPadding: EdgeInsets.all(phone ? 8 : 16),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 680),
        child: Panel(
          variant: PanelVariant.hero,
          tint: AppColors.accent,
          radius: 18,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.accent.withValues(alpha: 0.45)),
                    ),
                    child: Icon(Icons.swap_horiz_rounded, size: 20, color: AppColors.accent),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          ArbStrings.transferWindowRecapTitle,
                          style: AppTypography.title(size: 16),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$windowLabel · $season · ${ArbStrings.transferWindowRecapTop}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption(size: 10.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('transfer-window-recap-close-x'),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: ArbStrings.close,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: transfers.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 22),
                        child: Center(
                          child: Text(
                            ArbStrings.transferWindowRecapEmpty,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: transfers.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 5),
                        itemBuilder: (context, index) {
                          final record = transfers[index];
                          return _RecapTransferTile(
                            data: data,
                            record: record,
                            rank: index + 1,
                            feeText: _feeText(record),
                            onOpenPlayer: _openPlayer,
                            onOpenClub: _openClub,
                          );
                        },
                      ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                key: const ValueKey('transfer-window-recap-close'),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(ArbStrings.continueGame),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecapTransferTile extends StatelessWidget {
  const _RecapTransferTile({
    required this.data,
    required this.record,
    required this.rank,
    required this.feeText,
    required this.onOpenPlayer,
    required this.onOpenClub,
  });

  final GameData data;
  final TransferRecord record;
  final int rank;
  final String feeText;
  final void Function(BuildContext context, String playerId) onOpenPlayer;
  final void Function(BuildContext context, String clubId) onOpenClub;

  @override
  Widget build(BuildContext context) {
    final player = data.playerById(record.playerId);
    final fromClub = record.fromClubId == null ? null : data.clubById(record.fromClubId!);
    final toClub = data.clubById(record.toClubId);
    final feeColor = (record.isLoan ? record.loanFeeEur : record.feeEur) > 0
        ? AppColors.gold
        : AppColors.textMuted;
    return Container(
      key: ValueKey('transfer-recap-row-${record.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: rank <= 3
                  ? AppColors.gold.withValues(alpha: 0.2)
                  : AppColors.surfaceHigh,
              shape: BoxShape.circle,
              border: Border.all(
                color: rank <= 3
                    ? AppColors.gold.withValues(alpha: 0.65)
                    : AppColors.border,
              ),
            ),
            child: Text(
              '$rank',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
                color: rank <= 3 ? AppColors.gold : AppColors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        key: ValueKey('transfer-recap-player-${record.id}'),
                        borderRadius: BorderRadius.circular(5),
                        onTap: player == null
                            ? null
                            : () => onOpenPlayer(context, record.playerId),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            player?.shortName ?? ArbStrings.ui_531,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: player == null ? AppColors.textMuted : AppColors.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      feeText,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: feeColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 4,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (record.fromClubId == null)
                      _FreeAgentLabel()
                    else
                      _ClubLink(
                        key: ValueKey('transfer-recap-from-${record.id}'),
                        club: fromClub,
                        onTap: fromClub == null
                            ? null
                            : () => onOpenClub(context, fromClub.id),
                      ),
                    Icon(Icons.arrow_forward_rounded, size: 13, color: AppColors.textDim),
                    _ClubLink(
                      key: ValueKey('transfer-recap-to-${record.id}'),
                      club: toClub,
                      onTap: toClub == null
                          ? null
                          : () => onOpenClub(context, toClub.id),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  formatDateRu(record.date),
                  style: TextStyle(fontSize: 9, color: AppColors.textDim),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FreeAgentLabel extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text(
        ArbStrings.ui_684,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textMuted),
      ),
    );
  }
}

class _ClubLink extends StatelessWidget {
  const _ClubLink({super.key, required this.club, required this.onTap});

  final Club? club;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final current = club;
    if (current == null) {
      return Text('—', style: TextStyle(fontSize: 10, color: AppColors.textMuted));
    }
    final primary = colorFromHex(current.colors.primary);
    final secondary = colorFromHex(current.colors.secondary);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 175),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClubBadge(
                asset: current.badgeAsset,
                name: current.name,
                primary: primary,
                secondary: secondary,
                size: 16,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  current.shortName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: onTap == null ? AppColors.textMuted : AppColors.text,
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
