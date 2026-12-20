part of 'transfer_offer_dialog.dart';

class _BuyPlayerDialog extends StatefulWidget {
  const _BuyPlayerDialog({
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
  State<_BuyPlayerDialog> createState() => _BuyPlayerDialogState();
}

class _BuyPlayerDialogState extends State<_BuyPlayerDialog> {
  late int _asking;
  late int _demand;
  late int _fee;
  late int _wage;
  late int _years;
  late final TextEditingController _feeController;
  late final TextEditingController _wageController;
  int _negotiationRound = 0;
  int _installments = 0;
  int _sellOn = 0;
  int _bonusPct = 0;
  bool _feeValid = true;
  bool _wageValid = true;
  String _role = 'first_team';
  String? _message;
  bool _messageGood = false;
  bool _accepted = false;

  @override
  void initState() {
    super.initState();
    _asking = TransferEngine.askingPrice(widget.data, widget.career, widget.playerId);
    _demand = TransferEngine.wageDemand(widget.data, widget.career, widget.playerId, widget.career.clubId);
    _fee = _asking;
    _wage = _demand;
    _years = PlayerTalks.preferredContractYears(widget.data, widget.playerId);
    _feeController = TextEditingController(text: formatNumber(_fee));
    _wageController = TextEditingController(text: formatNumber(_wage));
  }

  @override
  void dispose() {
    _feeController.dispose();
    _wageController.dispose();
    super.dispose();
  }

  int get _feeStep {
    if (_asking >= 20000000) return 1000000;
    if (_asking >= 2000000) return 100000;
    return 10000;
  }

  int get _wageStep => math.max(500, ((_demand * 0.05) / 500).round() * 500);

  void _setFee(int value) {
    _fee = value < 0 ? 0 : value;
    _feeValid = true;
    _feeController.text = formatNumber(_fee);
  }

  void _setWage(int value) {
    _wage = value < 0 ? 0 : value;
    _wageValid = true;
    _wageController.text = formatNumber(_wage);
  }

  void _submit() {
    final feeParsed = parseMoneyInput(_feeController.text);
    final wageParsed = parseMoneyInput(_wageController.text);
    if (feeParsed == null || wageParsed == null) {
      setState(() {
        _feeValid = feeParsed != null;
        _wageValid = wageParsed != null;
        _message = ArbStrings.ui_744;
        _messageGood = false;
      });
      return;
    }
    _fee = feeParsed;
    _wage = wageParsed;
    final signingBonus = (_fee * _bonusPct / 100).round();
    final result = TransferEngine.bidForPlayer(
      data: widget.data,
      state: widget.career,
      playerId: widget.playerId,
      feeEur: _fee,
      wageEur: _wage,
      years: _years,
      rolePromise: _role,
      negotiationRound: _negotiationRound,
      installmentYears: _installments,
      sellOnPercent: _sellOn,
      signingBonusEur: signingBonus,
    );
    setState(() {
      _message = result.message;
      _messageGood = result.accepted;
      if (result.accepted) {
        _accepted = true;
      } else if (result.countered || result.nextFeeEur != null) {
        _negotiationRound++;
      }
      if (result.nextFeeEur != null) _setFee(result.nextFeeEur!);
      if (result.nextWageEur != null) _setWage(result.nextWageEur!);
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
    final buyingState = widget.career.clubState(widget.career.clubId);
    final wageRoom = math.max(
      0,
      (buyingState?.wageBudgetEurPerWeek ?? 0) - TransferEngine.wageBill(widget.career, widget.career.clubId),
    );
    final isFree = ps.clubId == null;
    final interest = TransferEngine.playerInterest(
      data: widget.data,
      state: widget.career,
      playerId: widget.playerId,
      buyingClubId: widget.career.clubId,
      offeredWageEur: _wage,
      rolePromise: _role,
    );
    final interestColor = interest.wantsMove
        ? AppColors.teal
        : (interest.refuses ? AppColors.danger : AppColors.warning);

    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 520),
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
                        isFree ? ArbStrings.ui_1135((player.shortName)) : ArbStrings.ui_1136((player.shortName)),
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
                    MetricPill(label: ArbStrings.ui_177, value: seller?.name ?? ArbStrings.ui_684),
                    MetricPill(label: ArbStrings.ui_547, value: positionLabel(player.primaryPosition)),
                    MetricPill(label: ArbStrings.ui_700, value: '${player.overall}', valueColor: ratingColor(player.overall)),
                    if (!isFree)
                      MetricPill(label: ArbStrings.ui_701, value: formatEuro(_asking), valueColor: AppColors.warning),
                    MetricPill(label: ArbStrings.ui_512, value: formatWage(_demand), valueColor: AppColors.teal),
                    MetricPill(label: ArbStrings.ui_205, value: formatEuro(buyingState?.transferBudgetEur ?? 0)),
                    MetricPill(label: ArbStrings.ui_496, value: ArbStrings.ui_1137((formatEuro(wageRoom)))),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  key: const ValueKey('transfer-interest'),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  decoration: BoxDecoration(
                    color: interestColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: interestColor.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        interest.wantsMove
                            ? Icons.thumb_up_alt_outlined
                            : (interest.refuses ? Icons.thumb_down_alt_outlined : Icons.help_outline_rounded),
                        size: 15,
                        color: interestColor,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ArbStrings.ui_1138((interest.headline)),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: interestColor,
                              ),
                            ),
                            if (interest.reasons.isNotEmpty)
                              Text(
                                interest.reasons.join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: AppColors.textMuted,
                                  height: 1.2,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isFree) ...[
                  const SizedBox(height: 7),
                  const SectionTitle(ArbStrings.ui_745, icon: Icons.payments_outlined),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      IconButton(
                        onPressed: !_accepted && _fee > _feeStep
                            ? () => setState(() => _setFee(_fee - _feeStep))
                            : null,
                        tooltip: ArbStrings.ui_746,
                        icon: const Icon(Icons.remove_circle_outline_rounded, size: 22),
                      ),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('transfer-fee-input'),
                          controller: _feeController,
                          enabled: !_accepted,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textAlign: TextAlign.center,
                          onChanged: (value) {
                            final parsed = parseMoneyInput(value);
                            setState(() {
                              _feeValid = parsed != null;
                              if (parsed != null) _fee = parsed;
                            });
                          },
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.accent),
                          decoration: InputDecoration(
                            hintText: ArbStrings.ui_747,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: _feeValid ? AppColors.border : AppColors.danger),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: _feeValid ? AppColors.accent : AppColors.danger, width: 1.4),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: !_accepted ? () => setState(() => _setFee(_fee + _feeStep)) : null,
                        tooltip: ArbStrings.ui_748,
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 4),
                const SectionTitle(ArbStrings.ui_496, icon: Icons.account_balance_wallet_outlined),
                const SizedBox(height: 4),
                Row(
                  children: [
                    IconButton(
                      onPressed: !_accepted && _wage > 500
                          ? () => setState(() => _setWage(_wage - _wageStep))
                          : null,
                      tooltip: ArbStrings.ui_515,
                      icon: const Icon(Icons.remove_circle_outline_rounded, size: 22),
                    ),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('transfer-wage-input'),
                        controller: _wageController,
                        enabled: !_accepted,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.center,
                        onChanged: (value) {
                          final parsed = parseMoneyInput(value);
                          setState(() {
                            _wageValid = parsed != null;
                            if (parsed != null) _wage = parsed;
                          });
                        },
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.accent),
                        decoration: InputDecoration(
                          hintText: ArbStrings.ui_749,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: _wageValid ? AppColors.border : AppColors.danger),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: _wageValid ? AppColors.accent : AppColors.danger, width: 1.4),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: !_accepted ? () => setState(() => _setWage(_wage + _wageStep)) : null,
                      tooltip: ArbStrings.ui_516,
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
                    ),
                  ],
                ),
                if (!_accepted) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: _DropdownBox<int>(
                          value: _years,
                          items: [for (var y = 1; y <= 5; y++) y],
                          labelOf: (y) => ArbStrings.ui_1051((y)),
                          onChanged: (value) => setState(() => _years = value),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 2,
                        child: _DropdownBox<String>(
                          value: _role,
                          items: squadRoleLabelsRu.keys.toList(),
                          labelOf: (key) => ArbStrings.ui_1139((squadRoleLabelsRu[key] ?? key)),
                          onChanged: (value) => setState(() => _role = value),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      SizedBox(
                        key: const ValueKey('transfer-installments'),
                        width: 170,
                        child: _DropdownBox<int>(
                          value: _installments,
                          items: const [0, 2, 3],
                          labelOf: (value) => value == 0 ? ArbStrings.ui_750 : ArbStrings.ui_1140((value)),
                          onChanged: (value) => setState(() => _installments = value),
                        ),
                      ),
                      if (!isFree)
                        SizedBox(
                          key: const ValueKey('transfer-sell-on'),
                          width: 155,
                          child: _DropdownBox<int>(
                            value: _sellOn,
                            items: const [0, 10, 20],
                            labelOf: (value) => value == 0 ? ArbStrings.ui_751 : ArbStrings.ui_1141((value)),
                            onChanged: (value) => setState(() => _sellOn = value),
                          ),
                        ),
                      SizedBox(
                        key: const ValueKey('transfer-signing-bonus'),
                        width: 155,
                        child: _DropdownBox<int>(
                          value: _bonusPct,
                          items: const [0, 5, 10],
                          labelOf: (value) => value == 0 ? ArbStrings.ui_752 : ArbStrings.ui_1142((value)),
                          onChanged: (value) => setState(() => _bonusPct = value),
                        ),
                      ),
                    ],
                  ),
                  if (_installments > 1 || _bonusPct > 0) ...[
                    const SizedBox(height: 5),
                    Text(
                      ArbStrings.ui_1143((formatEuro(TransferEngine.installmentUpfront(_fee, _installments) + (_fee * _bonusPct / 100).round())), (_installments > 1 ? ArbStrings.ui_1242((formatEuro(_fee - TransferEngine.installmentUpfront(_fee, _installments)))) : ''), (_sellOn > 0 ? ArbStrings.ui_1243((_sellOn)) : '')),
                      key: const ValueKey('transfer-upfront-hint'),
                      style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.25),
                    ),
                  ],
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
                        onPressed: _submit,
                        icon: const Icon(Icons.send_rounded, size: 15),
                        label: Text(isFree ? ArbStrings.ui_753 : ArbStrings.ui_754),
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
