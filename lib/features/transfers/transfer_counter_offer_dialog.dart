part of 'transfer_offer_dialog.dart';

Future<TransferNegotiationResult?> showCounterOfferDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required TransferOffer offer,
  Future<void> Function()? onChanged,
}) {
  return showDialog<TransferNegotiationResult>(
    context: context,
    builder: (_) => _CounterOfferDialog(
      data: data,
      career: career,
      offer: offer,
      onChanged: onChanged,
    ),
  );
}

class _CounterOfferDialog extends StatefulWidget {
  const _CounterOfferDialog({
    required this.data,
    required this.career,
    required this.offer,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final TransferOffer offer;
  final Future<void> Function()? onChanged;

  @override
  State<_CounterOfferDialog> createState() => _CounterOfferDialogState();
}

class _CounterOfferDialogState extends State<_CounterOfferDialog> {
  late final TextEditingController _controller;
  late final bool _isLoan;
  late final bool _isSwap;
  int _cashDirection = 0; // 1 — доплачиваем мы, -1 — доплачивает клуб ИИ
  int _share = 50;
  bool _valid = true;
  String? _message;
  bool _messageGood = false;
  bool _accepted = false;
  TransferNegotiationResult? _result;

  @override
  void initState() {
    super.initState();
    final offer = widget.offer;
    _isSwap = offer.isSwap;
    _isLoan = offer.isLoan;
    if (_isSwap) {
      final cash = offer.cashAdjustmentEur;
      if (cash > 0) {
        _cashDirection = -1;
        _controller = TextEditingController(text: formatNumber(cash));
      } else if (cash < 0) {
        _cashDirection = 1;
        _controller = TextEditingController(text: formatNumber(-cash));
      } else {
        _cashDirection = 0;
        _controller = TextEditingController(text: '0');
      }
    } else if (_isLoan) {
      _share = offer.loanWageSharePct.clamp(20, 100);
      _controller = TextEditingController(text: '$_share');
    } else {
      _controller = TextEditingController(text: formatNumber(offer.feeEur));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int get _feeStep {
    final base = widget.offer.feeEur;
    if (base >= 20000000) return 1000000;
    if (base >= 2000000) return 100000;
    return 10000;
  }

  void _changeFee(int delta) {
    final current = parseMoneyInput(_controller.text) ?? widget.offer.feeEur;
    final next = math.max(0, current + delta);
    setState(() {
      _controller.text = formatNumber(next);
      _valid = true;
    });
  }

  void _changeShare(int delta) {
    final current = int.tryParse(_controller.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? _share;
    final next = (current + delta).clamp(20, 100);
    setState(() {
      _share = next;
      _controller.text = '$next';
      _valid = true;
    });
  }

  void _submit() {
    if (_accepted) return;
    TransferNegotiationResult result;
    if (_isSwap) {
      if (_cashDirection == 0) {
        result = TransferEngine.counterIncomingOffer(
          data: widget.data,
          state: widget.career,
          offerId: widget.offer.id,
          cashAdjustmentEur: 0,
        );
      } else {
        final parsed = parseMoneyInput(_controller.text);
        if (parsed == null) {
          setState(() {
            _valid = false;
            _message = ArbStrings.transferCounterInvalidAmount;
            _messageGood = false;
          });
          return;
        }
        // В движке положительная доплата означает, что платит клуб ИИ.
        final demand = _cashDirection == 1 ? -parsed : parsed;
        result = TransferEngine.counterIncomingOffer(
          data: widget.data,
          state: widget.career,
          offerId: widget.offer.id,
          cashAdjustmentEur: demand,
        );
      }
    } else if (_isLoan) {
      final parsed = int.tryParse(_controller.text.replaceAll(RegExp(r'[^0-9]'), ''));
      if (parsed == null || parsed < 20 || parsed > 100) {
        setState(() {
          _valid = false;
          _message = ArbStrings.transferCounterInvalidShare;
          _messageGood = false;
        });
        return;
      }
      _share = parsed;
      result = TransferEngine.counterIncomingOffer(
        data: widget.data,
        state: widget.career,
        offerId: widget.offer.id,
        loanWageSharePct: parsed,
      );
    } else {
      final parsed = parseMoneyInput(_controller.text);
      if (parsed == null) {
        setState(() {
          _valid = false;
          _message = ArbStrings.transferCounterInvalidAmount;
          _messageGood = false;
        });
        return;
      }
      result = TransferEngine.counterIncomingOffer(
        data: widget.data,
        state: widget.career,
        offerId: widget.offer.id,
        feeEur: parsed,
      );
    }
    setState(() {
      _valid = true;
      _message = result.message;
      _messageGood = result.accepted;
      _result = result;
      if (result.accepted) {
        _accepted = true;
      }
      if (result.nextFeeEur != null) {
        _controller.text = formatNumber(result.nextFeeEur!);
      }
      if (result.nextLoanWageSharePct != null) {
        _share = result.nextLoanWageSharePct!;
        _controller.text = '$_share';
      }
      if (result.nextCashAdjustmentEur != null) {
        final next = result.nextCashAdjustmentEur!;
        if (next > 0) {
          _cashDirection = -1;
          _controller.text = formatNumber(next);
        } else if (next < 0) {
          _cashDirection = 1;
          _controller.text = formatNumber(-next);
        } else {
          _cashDirection = 0;
          _controller.text = '0';
        }
      }
    });
    if (result.accepted) {
      final callback = widget.onChanged;
      if (callback != null) unawaited(callback());
    }
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: _valid ? AppColors.border : AppColors.danger),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: _valid ? AppColors.accent : AppColors.danger, width: 1.4),
      ),
    );
  }

  Widget _amountRow({
    required Key minusKey,
    required Key inputKey,
    required Key plusKey,
    required String minusTooltip,
    required String plusTooltip,
    required String hint,
    required VoidCallback onMinus,
    required VoidCallback onPlus,
    bool share = false,
  }) {
    return Row(
      children: [
        IconButton(
          key: minusKey,
          onPressed: !_accepted ? onMinus : null,
          tooltip: minusTooltip,
          icon: const Icon(Icons.remove_circle_outline_rounded, size: 22),
        ),
        Expanded(
          child: TextField(
            key: inputKey,
            controller: _controller,
            enabled: !_accepted,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.center,
            onChanged: (value) {
              final parsed = share
                  ? int.tryParse(value.replaceAll(RegExp(r'[^0-9]'), ''))
                  : parseMoneyInput(value);
              setState(() => _valid = parsed != null);
            },
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.accent),
            decoration: _inputDecoration(hint),
          ),
        ),
        IconButton(
          key: plusKey,
          onPressed: !_accepted ? onPlus : null,
          tooltip: plusTooltip,
          icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final player = widget.data.playerById(offer.playerId);
    final buyer = widget.data.clubById(offer.fromClubId);
    final buyerName = buyer?.name ?? ArbStrings.ui_177;
    final playerName = player?.shortName ?? ArbStrings.ui_1240;
    final incoming = offer.incomingPlayerId == null ? null : widget.data.playerById(offer.incomingPlayerId!);
    final swapCashText = offer.cashAdjustmentEur > 0
        ? ArbStrings.ui_1129(formatEuro(offer.cashAdjustmentEur))
        : (offer.cashAdjustmentEur < 0
            ? ArbStrings.ui_1130(formatEuro(-offer.cashAdjustmentEur))
            : ArbStrings.ui_739);
    final currentText = offer.isSwap
        ? ArbStrings.ui_1131(buyerName, incoming?.shortName ?? ArbStrings.ui_1240, swapCashText, playerName)
        : (offer.isLoan
            ? ArbStrings.ui_1132(buyerName, offer.loanWageSharePct)
            : ArbStrings.ui_1133(buyerName, formatEuro(offer.feeEur), formatWage(offer.wageEur), offer.years));
    return Dialog(
      key: const ValueKey('counter-offer-dialog'),
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 460),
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
                        ArbStrings.transferCounterTitle(playerName),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(_result),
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
                    if (buyer != null) MetricPill(label: ArbStrings.ui_177, value: buyer.name),
                    if (player != null)
                      MetricPill(label: ArbStrings.ui_547, value: positionLabel(player.primaryPosition)),
                    if (player != null)
                      MetricPill(
                        label: ArbStrings.ui_700,
                        value: '${player.overall}',
                        valueColor: ratingColor(player.overall),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    '$currentText\n${ArbStrings.ui_1134(formatDateRu(offer.expiresDate), squadRoleLabelsRu[offer.rolePromise] ?? offer.rolePromise, '')}',
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
                  ),
                ),
                const SizedBox(height: 8),
                if (_isSwap) ...[
                  const SectionTitle(ArbStrings.ui_767, icon: Icons.payments_outlined),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      _CashDirectionChip(
                        key: const ValueKey('counter-cash-pay'),
                        label: ArbStrings.ui_768,
                        selected: _cashDirection == 1,
                        onTap: _accepted ? null : () => setState(() => _cashDirection = 1),
                      ),
                      _CashDirectionChip(
                        key: const ValueKey('counter-cash-receive'),
                        label: ArbStrings.ui_769,
                        selected: _cashDirection == -1,
                        onTap: _accepted ? null : () => setState(() => _cashDirection = -1),
                      ),
                      _CashDirectionChip(
                        key: const ValueKey('counter-cash-none'),
                        label: ArbStrings.ui_770,
                        selected: _cashDirection == 0,
                        onTap: _accepted ? null : () => setState(() => _cashDirection = 0),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  TextField(
                    key: const ValueKey('counter-cash-input'),
                    controller: _controller,
                    enabled: !_accepted && _cashDirection != 0,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    onChanged: (value) {
                      setState(() => _valid = value.trim().isEmpty || parseMoneyInput(value) != null);
                    },
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.accent),
                    decoration: _inputDecoration(ArbStrings.ui_771),
                  ),
                ] else if (_isLoan) ...[
                  const SectionTitle(ArbStrings.ui_759, icon: Icons.percent_rounded),
                  const SizedBox(height: 4),
                  _amountRow(
                    minusKey: const ValueKey('counter-share-minus'),
                    inputKey: const ValueKey('counter-share-input'),
                    plusKey: const ValueKey('counter-share-plus'),
                    minusTooltip: ArbStrings.ui_746,
                    plusTooltip: ArbStrings.ui_748,
                    hint: '20–100',
                    share: true,
                    onMinus: () => _changeShare(-5),
                    onPlus: () => _changeShare(5),
                  ),
                ] else ...[
                  const SectionTitle(ArbStrings.ui_745, icon: Icons.payments_outlined),
                  const SizedBox(height: 4),
                  _amountRow(
                    minusKey: const ValueKey('counter-fee-minus'),
                    inputKey: const ValueKey('counter-fee-input'),
                    plusKey: const ValueKey('counter-fee-plus'),
                    minusTooltip: ArbStrings.ui_746,
                    plusTooltip: ArbStrings.ui_748,
                    hint: ArbStrings.ui_747,
                    onMinus: () => _changeFee(-_feeStep),
                    onPlus: () => _changeFee(_feeStep),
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
                        onPressed: () => Navigator.of(context).pop(_result),
                        child: const Text(ArbStrings.cancel),
                      ),
                      FilledButton.icon(
                        key: const ValueKey('counter-offer-submit'),
                        onPressed: _submit,
                        icon: const Icon(Icons.send_rounded, size: 15),
                        label: const Text(ArbStrings.transferCounterSubmit),
                      ),
                    ] else
                      FilledButton(
                        key: const ValueKey('counter-offer-done'),
                        onPressed: () => Navigator.of(context).pop(_result),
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
