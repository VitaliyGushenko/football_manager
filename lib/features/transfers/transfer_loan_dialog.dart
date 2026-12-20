part of 'transfer_offer_dialog.dart';

class _LoanPlayerDialog extends StatefulWidget {
  const _LoanPlayerDialog({
    required this.data,
    required this.career,
    required this.playerId,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final String playerId;
  final Future<void> Function()? onChanged;

  @override
  State<_LoanPlayerDialog> createState() => _LoanPlayerDialogState();
}

class _LoanPlayerDialogState extends State<_LoanPlayerDialog> {
  int _share = 50;
  String _role = 'first_team';
  String? _message;
  bool _messageGood = false;
  bool _accepted = false;

  void _submit() {
    final result = TransferEngine.loanRequest(
      data: widget.data,
      state: widget.career,
      playerId: widget.playerId,
      loanWageSharePct: _share,
      rolePromise: _role,
    );
    setState(() {
      _message = result.message;
      _messageGood = result.accepted;
      if (result.accepted) _accepted = true;
    });
    if (result.accepted) {
      final callback = widget.onChanged;
      if (callback != null) unawaited(callback());
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.data.playerById(widget.playerId);
    final ps = widget.career.playerState(widget.playerId);
    if (player == null || ps == null) return const SizedBox.shrink();
    final seller = ps.clubId == null ? null : widget.data.clubById(ps.clubId!);
    final shareWage = (ps.weeklyWageEur * _share / 100).round();
    final wageRoom = math.max(
      0,
      (widget.career.clubState(widget.career.clubId)?.wageBudgetEurPerWeek ?? 0) -
          TransferEngine.wageBill(widget.career, widget.career.clubId),
    );

    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 430),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ArbStrings.ui_1144((player.shortName)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(_accepted),
                      tooltip: ArbStrings.close,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    MetricPill(label: ArbStrings.ui_177, value: seller?.name ?? '—'),
                    MetricPill(label: ArbStrings.ui_547, value: positionLabel(player.primaryPosition)),
                    MetricPill(label: ArbStrings.ui_755, value: ageText(player.age)),
                    MetricPill(label: ArbStrings.ui_756, value: formatWage(ps.weeklyWageEur)),
                    MetricPill(label: ArbStrings.ui_757, value: ArbStrings.ui_933((formatWage(shareWage))), valueColor: AppColors.accent),
                    MetricPill(label: ArbStrings.ui_758, value: ArbStrings.ui_933((formatEuro(wageRoom)))),
                  ],
                ),
                const SizedBox(height: 8),
                const SectionTitle(ArbStrings.ui_759, icon: Icons.percent_rounded),
                const SizedBox(height: 5),
                Row(
                  children: [
                    for (final value in const [50, 75, 100]) ...[
                      if (value != 50) const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          selected: _share == value,
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          selectedColor: AppColors.accent.withValues(alpha: 0.15),
                          backgroundColor: AppColors.surfaceHigh,
                          side: BorderSide(
                            color: _share == value ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border,
                          ),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                          label: SizedBox(
                            width: double.infinity,
                            child: Text(
                              '$value%',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: _share == value ? FontWeight.w800 : FontWeight.w600,
                                color: _share == value ? AppColors.accent : AppColors.textMuted,
                              ),
                            ),
                          ),
                          onSelected: _accepted ? null : (_) => setState(() => _share = value),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                if (!_accepted)
                  _DropdownBox<String>(
                    value: _role,
                    items: squadRoleLabelsRu.keys.toList(),
                    labelOf: (key) => ArbStrings.ui_1139((squadRoleLabelsRu[key] ?? key)),
                    onChanged: (value) => setState(() => _role = value),
                  ),
                if (_message != null) ...[
                  const SizedBox(height: 6),
                  _MessageBox(message: _message!, good: _messageGood),
                ],
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (!_accepted) ...[
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text(ArbStrings.cancel),
                      ),
                      FilledButton.icon(
                        onPressed: _submit,
                        icon: const Icon(Icons.send_rounded, size: 15),
                        label: const Text(ArbStrings.ui_760),
                      ),
                    ] else
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: const Text(ArbStrings.ui_437),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
