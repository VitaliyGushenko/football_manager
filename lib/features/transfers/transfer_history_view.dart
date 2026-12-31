import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/broadcast_widgets.dart';
import '../../l10n/arb_consts.dart';
import '../common/format.dart';
import '../common/widgets.dart';

/// История трансферов клуба, сгруппированная по трансферным окнам.
/// Внутри каждого окна переходы разделены на «Пришли» и «Ушли».
class TransferHistoryView extends StatelessWidget {
  const TransferHistoryView({
    super.key,
    required this.data,
    required this.clubId,
    required this.records,
    required this.onOpenPlayer,
    required this.onOpenClub,
  });

  final GameData data;
  final String clubId;
  final List<TransferRecord> records;
  final ValueChanged<String> onOpenPlayer;
  final ValueChanged<String> onOpenClub;

  @override
  Widget build(BuildContext context) {
    final groups = _groupByWindow(records);
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: groups.length,
      itemBuilder: (context, index) {
        final group = groups[index];
        final incoming = group.records.where((record) => record.toClubId == clubId).toList();
        final outgoing = group.records.where((record) => record.fromClubId == clubId).toList();
        return Padding(
          padding: EdgeInsets.only(bottom: index == groups.length - 1 ? 0 : 6),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: Material(
              key: ValueKey('transfer-window-${group.key}'),
              color: AppColors.surfaceHigh.withValues(alpha: 0.35),
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
                side: BorderSide(color: AppColors.border),
              ),
              child: ExpansionTile(
                key: PageStorageKey('transfer-window-tile-$clubId-${group.key}'),
                initiallyExpanded: index == 0,
                maintainState: true,
                dense: true,
                visualDensity: VisualDensity.compact,
                tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                childrenPadding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                title: Row(
                  children: [
                    Icon(Icons.event_note_rounded, size: 15, color: AppColors.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        group.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _HistoryCountPill(count: incoming.length + outgoing.length, color: AppColors.textMuted),
                  ],
                ),
                children: [
                  _HistoryGroupHeader(
                    key: ValueKey('transfer-group-in-${group.key}'),
                    label: ArbStrings.ui_1327,
                    count: incoming.length,
                    color: AppColors.accent,
                    icon: Icons.login_rounded,
                  ),
                  for (final record in incoming)
                    _HistoryEntry(
                      data: data,
                      clubId: clubId,
                      record: record,
                      onOpenPlayer: onOpenPlayer,
                      onOpenClub: onOpenClub,
                    ),
                  const SizedBox(height: 4),
                  _HistoryGroupHeader(
                    key: ValueKey('transfer-group-out-${group.key}'),
                    label: ArbStrings.ui_1328,
                    count: outgoing.length,
                    color: AppColors.danger,
                    icon: Icons.logout_rounded,
                  ),
                  for (final record in outgoing)
                    _HistoryEntry(
                      data: data,
                      clubId: clubId,
                      record: record,
                      onOpenPlayer: onOpenPlayer,
                      onOpenClub: onOpenClub,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<_TransferWindowGroup> _groupByWindow(List<TransferRecord> source) {
    final grouped = <String, List<TransferRecord>>{};
    final labels = <String, String>{};
    for (final record in source) {
      final date = DateTime.tryParse(record.date);
      final descriptor = _windowDescriptor(date);
      grouped.putIfAbsent(descriptor.key, () => <TransferRecord>[]).add(record);
      labels[descriptor.key] = descriptor.label;
    }
    final groups = [
      for (final entry in grouped.entries)
        _TransferWindowGroup(
          key: entry.key,
          label: labels[entry.key]!,
          records: entry.value,
        ),
    ];
    DateTime latest(_TransferWindowGroup group) {
      var result = DateTime.fromMillisecondsSinceEpoch(0);
      for (final record in group.records) {
        final date = DateTime.tryParse(record.date);
        if (date != null && date.isAfter(result)) result = date;
      }
      return result;
    }

    groups.sort((a, b) => latest(b).compareTo(latest(a)));
    for (final group in groups) {
      group.records.sort((a, b) {
        final dateA = DateTime.tryParse(a.date) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final dateB = DateTime.tryParse(b.date) ?? DateTime.fromMillisecondsSinceEpoch(0);
        return dateB.compareTo(dateA);
      });
    }
    return groups;
  }

  ({String key, String label}) _windowDescriptor(DateTime? date) {
    if (date == null) {
      return (key: 'unknown', label: ArbStrings.ui_1331);
    }
    final startYear = date.month >= 7 ? date.year : date.year - 1;
    final season = '$startYear/${((startYear + 1) % 100).toString().padLeft(2, '0')}';
    if (date.month == 7 || date.month == 8) {
      return (key: 'summer-$season', label: '${ArbStrings.ui_1329} $season');
    }
    if (date.month == 1 || (date.month == 2 && date.day == 1)) {
      return (key: 'winter-$season', label: '${ArbStrings.ui_1330} $season');
    }
    return (key: 'outside-$season', label: '${ArbStrings.ui_1331} $season');
  }
}

class _TransferWindowGroup {
  _TransferWindowGroup({
    required this.key,
    required this.label,
    required this.records,
  });

  final String key;
  final String label;
  final List<TransferRecord> records;
}

class _HistoryCountPill extends StatelessWidget {
  const _HistoryCountPill({required this.count, required this.color});

  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        '$count',
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

class _HistoryGroupHeader extends StatelessWidget {
  const _HistoryGroupHeader({
    super.key,
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
  });

  final String label;
  final int count;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 3),
      child: Row(
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            '$label ($count)',
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );
  }
}

class _HistoryEntry extends StatelessWidget {
  const _HistoryEntry({
    required this.data,
    required this.clubId,
    required this.record,
    required this.onOpenPlayer,
    required this.onOpenClub,
  });

  final GameData data;
  final String clubId;
  final TransferRecord record;
  final ValueChanged<String> onOpenPlayer;
  final ValueChanged<String> onOpenClub;

  @override
  Widget build(BuildContext context) {
    final player = data.playerById(record.playerId);
    final incoming = record.toClubId == clubId;
    final otherClubId = incoming ? record.fromClubId : record.toClubId;
    final otherClub = otherClubId == null ? null : data.clubById(otherClubId);
    final fromName = record.fromClubId == null
        ? ArbStrings.ui_684
        : (data.clubById(record.fromClubId!)?.shortName ?? '—');
    final toName = data.clubById(record.toClubId)?.shortName ?? '—';
    final direction = record.isSwap ? '$fromName ↔ $toName' : '$fromName → $toName';
    final feeText = record.isSwap
        ? ArbStrings.ui_710
        : record.isLoan
            ? ArbStrings.ui_734
            : (record.fromClubId == null ? ArbStrings.ui_684 : formatEuro(record.feeEur));
    final detailText = record.isSwap
        ? (record.feeEur == 0 ? ArbStrings.ui_735 : ArbStrings.ui_1127((formatEuro(record.feeEur.abs()))))
        : record.isLoan
            ? ArbStrings.ui_1128((record.loanWageSharePct))
            : (record.fromClubId == null ? ArbStrings.ui_736 : ArbStrings.ui_1051((record.years)));
    final directionColor = record.isSwap || record.isLoan
        ? AppColors.info
        : (incoming ? AppColors.accent : AppColors.danger);
    final dealStamp = record.isSwap
        ? 'SWAP'
        : record.isLoan
            ? 'LOAN'
            : (record.fromClubId == null ? 'FREE' : 'DONE');

    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 7),
                child: SizedBox(
                  width: 48,
                  child: Text(
                    _shortDate(record.date),
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                  ),
                ),
              ),
              _ClubBadgeButton(club: otherClub, recordId: record.id, onOpenClub: onOpenClub),
              Expanded(
                child: InkWell(
                  key: ValueKey('transfer-history-${record.id}'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: player == null ? null : () => onOpenPlayer(record.playerId),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                player?.shortName ?? ArbStrings.ui_531,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                direction,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              feeText,
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: directionColor,
                              ),
                            ),
                            Text(
                              detailText,
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: TextStyle(fontSize: 9, color: AppColors.textDim),
                            ),
                            const SizedBox(height: 2),
                            Stamp(label: dealStamp, color: directionColor, fontSize: 7.5, angle: 0),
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
      ),
    );
  }

  String _shortDate(String iso) {
    final date = DateTime.tryParse(iso);
    if (date == null) return iso;
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final yy = (date.year % 100).toString().padLeft(2, '0');
    return '$dd.$mm.$yy';
  }
}

class _ClubBadgeButton extends StatelessWidget {
  const _ClubBadgeButton({
    required this.club,
    required this.recordId,
    required this.onOpenClub,
  });

  final Club? club;
  final String recordId;
  final ValueChanged<String> onOpenClub;

  @override
  Widget build(BuildContext context) {
    final current = club;
    if (current == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
        child: Icon(Icons.person_off_outlined, size: 18, color: AppColors.textDim),
      );
    }
    final badge = ClubBadge(
      asset: current.badgeAsset,
      name: current.name,
      primary: colorFromHex(current.colors.primary),
      secondary: colorFromHex(current.colors.secondary),
      size: 23,
    );
    return Tooltip(
      message: current.name,
      child: InkWell(
        key: ValueKey('transfer-history-club-$recordId'),
        borderRadius: BorderRadius.circular(7),
        onTap: () => onOpenClub(current.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
          child: badge,
        ),
      ),
    );
  }
}
