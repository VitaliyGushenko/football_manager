part of 'transfer_offer_dialog.dart';

Future<bool?> showSwapPlayerDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required String targetPlayerId,
  Future<void> Function()? onChanged,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _SwapPlayerDialog(
      data: data,
      career: career,
      targetPlayerId: targetPlayerId,
      onChanged: onChanged,
    ),
  );
}

class _SwapPlayerDialog extends StatefulWidget {
  const _SwapPlayerDialog({
    required this.data,
    required this.career,
    required this.targetPlayerId,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final String targetPlayerId;
  final Future<void> Function()? onChanged;

  @override
  State<_SwapPlayerDialog> createState() => _SwapPlayerDialogState();
}

class _SwapPlayerDialogState extends State<_SwapPlayerDialog> {
  String? _outgoingPlayerId;
  int _cashDirection = 0; // 1 — доплачивает пользователь, -1 — доплачивает клуб ИИ
  final TextEditingController _cashController = TextEditingController(text: '0');
  String _role = 'first_team';
  int _negotiationRound = 0;
  bool _cashValid = true;
  bool _accepted = false;
  String? _message;
  bool _messageGood = false;

  @override
  void dispose() {
    _cashController.dispose();
    super.dispose();
  }

  List<Player> get _squad {
    final result = <Player>[];
    for (final entry in widget.career.players.entries) {
      if (entry.value.clubId != widget.career.clubId) continue;
      if (entry.value.loanParentClubId != null) continue;
      final player = widget.data.playerById(entry.key);
      if (player != null) result.add(player);
    }
    result.sort((a, b) => b.overall.compareTo(a.overall));
    return result;
  }

  void _selectOutgoing(String? playerId) {
    setState(() {
      _outgoingPlayerId = playerId;
      if (playerId != null) {
        final targetAsking = TransferEngine.askingPrice(widget.data, widget.career, widget.targetPlayerId);
        final outgoingValue = TransferEngine.askingPrice(widget.data, widget.career, playerId);
        final diff = targetAsking - outgoingValue;
        if (diff > 0) {
          _cashDirection = 1;
          _cashController.text = formatNumber(diff);
        } else if (diff < 0) {
          _cashDirection = -1;
          _cashController.text = formatNumber(-diff);
        } else {
          _cashDirection = 0;
          _cashController.text = '0';
        }
        _cashValid = true;
        _message = null;
        _negotiationRound = 0;
      }
    });
  }

  void _submit() {
    final outgoingId = _outgoingPlayerId;
    if (outgoingId == null) {
      setState(() {
        _message = ArbStrings.ui_763;
        _messageGood = false;
      });
      return;
    }
    final amount = parseMoneyInput(_cashController.text);
    if (amount == null) {
      setState(() {
        _cashValid = false;
        _message = ArbStrings.ui_764;
        _messageGood = false;
      });
      return;
    }
    _cashValid = true;
    final result = TransferEngine.proposeSwap(
      data: widget.data,
      state: widget.career,
      targetPlayerId: widget.targetPlayerId,
      userPlayerId: outgoingId,
      cashAdjustmentEur: _cashDirection * amount,
      rolePromise: _role,
      negotiationRound: _negotiationRound,
    );
    setState(() {
      _message = result.message;
      _messageGood = result.accepted;
      if (result.accepted) {
        _accepted = true;
      } else if (result.countered || result.nextCashAdjustmentEur != null) {
        _negotiationRound++;
      }
      if (result.nextCashAdjustmentEur != null) {
        final next = result.nextCashAdjustmentEur!;
        if (next > 0) {
          _cashDirection = 1;
          _cashController.text = formatNumber(next);
        } else if (next < 0) {
          _cashDirection = -1;
          _cashController.text = formatNumber(-next);
        } else {
          _cashDirection = 0;
          _cashController.text = '0';
        }
      }
    });
    if (result.accepted) {
      final callback = widget.onChanged;
      if (callback != null) unawaited(callback());
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.data.playerById(widget.targetPlayerId);
    final targetPs = widget.career.playerState(widget.targetPlayerId);
    if (target == null || targetPs == null) return const SizedBox.shrink();
    final sellerId = targetPs.clubId;
    final seller = sellerId == null ? null : widget.data.clubById(sellerId);
    final squad = _squad;
    final outgoing = _outgoingPlayerId == null ? null : widget.data.playerById(_outgoingPlayerId!);
    final outgoingValue = _outgoingPlayerId == null
        ? 0
        : TransferEngine.askingPrice(widget.data, widget.career, _outgoingPlayerId!);
    final targetAsking = TransferEngine.askingPrice(widget.data, widget.career, widget.targetPlayerId);
    final targetInterest = TransferEngine.playerInterest(
      data: widget.data,
      state: widget.career,
      playerId: widget.targetPlayerId,
      buyingClubId: widget.career.clubId,
      offeredWageEur: TransferEngine.wageDemand(widget.data, widget.career, widget.targetPlayerId, widget.career.clubId),
      rolePromise: _role,
    );
    final outgoingInterest = _outgoingPlayerId == null || sellerId == null
        ? null
        : TransferEngine.playerInterest(
            data: widget.data,
            state: widget.career,
            playerId: _outgoingPlayerId!,
            buyingClubId: sellerId,
            rolePromise: 'first_team',
          );

    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 520),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              key: const ValueKey('swap-player-dialog'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ArbStrings.ui_1145((target.shortName)),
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
                    MetricPill(label: ArbStrings.ui_547, value: positionLabel(target.primaryPosition)),
                    MetricPill(label: ArbStrings.ui_700, value: '${target.overall}', valueColor: ratingColor(target.overall)),
                    MetricPill(label: ArbStrings.ui_702, value: formatEuro(targetAsking), valueColor: AppColors.warning),
                    MetricPill(label: ArbStrings.ui_704, value: formatWage(TransferEngine.wageDemand(widget.data, widget.career, widget.targetPlayerId, widget.career.clubId)), valueColor: AppColors.teal),
                  ],
                ),
                const SizedBox(height: 7),
                _swapInterestLine(targetInterest),
                const SizedBox(height: 7),
                const SectionTitle(ArbStrings.ui_765, icon: Icons.swap_horiz_rounded),
                const SizedBox(height: 4),
                Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const ValueKey('swap-outgoing-dropdown'),
                      value: _outgoingPlayerId,
                      isExpanded: true,
                      hint: Text(
                        squad.isEmpty ? ArbStrings.ui_766 : ArbStrings.ui_537,
                        style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                      ),
                      dropdownColor: AppColors.surfaceHigh,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.text),
                      items: [
                        for (final player in squad)
                          DropdownMenuItem<String>(
                            value: player.id,
                            child: Text(
                              '${player.shortName} · ${positionLabel(player.primaryPosition)} · ${player.overall} · '
                              '${formatEuro(TransferEngine.askingPrice(widget.data, widget.career, player.id))}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _accepted ? null : _selectOutgoing,
                    ),
                  ),
                ),
                if (outgoing != null && outgoingInterest != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    ArbStrings.ui_1146((outgoing.shortName), (formatEuro(outgoingValue)), (outgoingInterest.headline)),
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.2),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _DropdownBox<String>(
                        value: _role,
                        items: squadRoleLabelsRu.keys.toList(),
                        labelOf: (key) => ArbStrings.ui_1139((squadRoleLabelsRu[key] ?? key)),
                        onChanged: (value) => setState(() => _role = value),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const SectionTitle(ArbStrings.ui_767, icon: Icons.payments_outlined),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    _CashDirectionChip(
                      key: const ValueKey('swap-cash-pay'),
                      label: ArbStrings.ui_768,
                      selected: _cashDirection == 1,
                      onTap: _accepted ? null : () => setState(() => _cashDirection = 1),
                    ),
                    _CashDirectionChip(
                      key: const ValueKey('swap-cash-receive'),
                      label: ArbStrings.ui_769,
                      selected: _cashDirection == -1,
                      onTap: _accepted ? null : () => setState(() => _cashDirection = -1),
                    ),
                    _CashDirectionChip(
                      key: const ValueKey('swap-cash-none'),
                      label: ArbStrings.ui_770,
                      selected: _cashDirection == 0,
                      onTap: _accepted ? null : () => setState(() => _cashDirection = 0),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                TextField(
                  key: const ValueKey('swap-cash-input'),
                  controller: _cashController,
                  enabled: !_accepted && _cashDirection != 0,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.center,
                  onChanged: (value) {
                    final parsed = parseMoneyInput(value);
                    setState(() => _cashValid = parsed != null);
                  },
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.accent),
                  decoration: InputDecoration(
                    hintText: ArbStrings.ui_771,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: _cashValid ? AppColors.border : AppColors.danger),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: _cashValid ? AppColors.accent : AppColors.danger, width: 1.4),
                    ),
                  ),
                ),
                if (_cashDirection != 0 && squad.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      key: const ValueKey('swap-suggest-cash'),
                      onPressed: _accepted
                          ? null
                          : () {
                              final diff = targetAsking - outgoingValue;
                              setState(() {
                                if (diff > 0) {
                                  _cashDirection = 1;
                                  _cashController.text = formatNumber(diff);
                                } else if (diff < 0) {
                                  _cashDirection = -1;
                                  _cashController.text = formatNumber(-diff);
                                } else {
                                  _cashDirection = 0;
                                  _cashController.text = '0';
                                }
                                _cashValid = true;
                              });
                            },
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.accent,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 24),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        ArbStrings.ui_772,
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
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
                        key: const ValueKey('swap-submit'),
                        onPressed: _submit,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                        label: const Text(ArbStrings.ui_773),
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

Widget _swapInterestLine(TransferInterest interest) {
  final color = interest.wantsMove
      ? AppColors.teal
      : (interest.refuses ? AppColors.danger : AppColors.warning);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          interest.wantsMove
              ? Icons.thumb_up_alt_outlined
              : (interest.refuses ? Icons.thumb_down_alt_outlined : Icons.help_outline_rounded),
          size: 15,
          color: color,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ArbStrings.ui_1138((interest.headline)),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
              ),
              if (interest.reasons.isNotEmpty)
                Text(
                  interest.reasons.join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.2),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _CashDirectionChip extends StatelessWidget {
  const _CashDirectionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selectedColor: AppColors.accent.withValues(alpha: 0.15),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: selected ? AppColors.accent : AppColors.textMuted,
        ),
      ),
      onSelected: onTap == null ? null : (_) => onTap!(),
    );
  }
}
